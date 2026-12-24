"""Europe's prices (12/23/2026, Zach: "Europe", "Build it"). Europe has its own auction houses, under the same numbers as
the US ones, so the two must never mix. The hourly update runs a second time beside the US one, in a copy of the repo
with its own cache, and only its finished files come back, into site/eu/:

    python3 tools/europe.py prepare        copies the repo to WORK, with Europe's cache and settings
    python3 tools/europe.py run            update_data.py in that copy (safe beside the US run: it writes nothing here)
    python3 tools/europe.py finish         after the US run: Europe's files into site/eu/, its history into cache/eu/

Whatever goes wrong here, the US run and its files are untouched, and Europe keeps last hour's files (cache/eu/site).
"""
import calendar, json, os, pathlib, shutil, subprocess, sys, tempfile, time

ROOT = pathlib.Path(__file__).resolve().parent.parent
WORK = pathlib.Path(os.environ.get("MARGIN_EU_WORK") or pathlib.Path(tempfile.gettempdir()) / "margin-eu")
BEGUN, DONE = WORK / "begun.txt", WORK / "done.txt"   # the run has started; its exit code, written last
REGION, MARK = "eu", "EU"

# Files Blizzard gives every region alike, and players' uploads (dungeon times, disenchants): taken along, never brought back.
SHARED = ("recipes*.json", "vendor.json", "items.json", "icons.json", "raid_items.json", "uploads",
          "leaderboard_best.json", "party_runs.json", "characters.json")
# What a region remembers from hour to hour: kept in cache/eu.
STATE = ("market.json", "flips_state.json", "turnover.json", "sales_state.json", "sales.json", "sales_v4.json",
         "snapshot_log.json", "history.json", "price_history")
# The files with prices in them: the site reads these from eu/ when a European house is picked.
FILES = ("data.json", "flips.json", "dungeons.json", "crates.json", "raid.json", "disenchant.json", "turnover.json",
         "sales.json", "sales", "history.json", "history", "best.json", "addon-prices.json", "addon-prices.lua",
         "addon-prices.txt", "snapshot-times.json")
NEEDED = ("data.json", "flips.json", "dungeons.json", "history", "addon-prices.lua")
MIN_HOUSES = 6                # fewer with prices: something's wrong at Blizzard's end, last hour's are better
OLDEST = 2 * 3600


def load(path, default=None):
    try:
        return json.loads(pathlib.Path(path).read_text(encoding="utf-8"))
    except (OSError, ValueError):
        return default


def save(path, data):
    path = pathlib.Path(path)
    path.parent.mkdir(parents=True, exist_ok=True)
    part = path.with_name(path.name + ".part")
    part.write_text(json.dumps(data, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")
    part.replace(path)


def take(src, dst):
    """Copies a file or folder over what's there. False when there's nothing to copy."""
    src, dst = pathlib.Path(src), pathlib.Path(dst)
    if not src.exists():
        return False
    if src.is_dir():
        if dst.exists():
            shutil.rmtree(dst)
        shutil.copytree(src, dst)
    else:
        dst.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(src, dst)
    return True


def settings(config):
    """The US settings with what differs in Europe."""
    c = dict(config, region=REGION)
    c["house_labels"] = {k: f"{MARK} {v}" for k, v in (config.get("house_labels") or {}).items()}
    # an empty cache takes its sales history back from the live site: from Europe's own files, never the US ones
    c["site_url"] = str(config.get("site_url") or "https://margintools.app").rstrip("/") + f"/{REGION}"
    c["refresh_recipes_hours"] = 24 * 60      # recipes and vendor prices: whatever the US run has
    c["item_pages"] = dict(config.get("item_pages") or {}, enabled=False)   # one set of item pages, the US run's
    c["discord"] = {"enabled": False}
    c["character_lookups"] = False            # the leaderboards are the US run's: names would be looked up in the wrong region
    return c


def prepare():
    if WORK.exists():
        shutil.rmtree(WORK)
    skip = shutil.ignore_patterns(".git", "cache", "app", "item", "__pycache__", REGION)
    shutil.copytree(ROOT, WORK, ignore=skip)
    (WORK / "cache").mkdir()
    for pattern in SHARED:
        for f in sorted((ROOT / "cache").glob(pattern)):
            take(f, WORK / "cache" / f.name)
    for name in STATE:
        take(ROOT / "cache" / REGION / name, WORK / "cache" / name)
    save(WORK / "config.json", settings(load(ROOT / "config.json", {})))
    print(f"Europe: ready in {WORK}, {sum(1 for n in STATE if (WORK / 'cache' / n).exists())} of {len(STATE)} histories from last time.")


def run():
    BEGUN.write_text(str(int(time.time())))
    env = {k: v for k, v in os.environ.items() if k not in ("MARGIN_PULL_KEY", "DISCORD_WEBHOOK_URL", "DISCORD_ALERT_WEBHOOK_URL")}
    code = subprocess.run([sys.executable, "-u", "update_data.py"], cwd=WORK, env=env).returncode
    DONE.write_text(str(code))
    return code


def wait(seconds):
    """The run's exit code, or None when it isn't done in time (or never started)."""
    if not BEGUN.exists():
        return None
    until = time.time() + seconds
    while True:
        try:
            return int(DONE.read_text())
        except (OSError, ValueError):
            pass
        if time.time() >= until:
            return None
        time.sleep(1)


def problem(site):
    """Why these files can't be used, or None."""
    for name in NEEDED:
        if not (site / name).exists():
            return f"no {name}"
    data = load(site / "data.json", {})
    if data.get("region") != REGION:
        return f"the region is {data.get('region')}"
    houses = [h for h in data.get("houses") or [] if (data.get("prices") or {}).get(str(h.get("id")))]
    if len(houses) < MIN_HOUSES:
        return f"only {len(houses)} houses have prices"
    if any(not str(h.get("label") or "").startswith(MARK + " ") for h in houses):
        return "a house without EU in its name"
    try:
        made = calendar.timegm(time.strptime(data["updated"], "%Y-%m-%dT%H:%M:%SZ"))
    except (KeyError, ValueError):
        return "no date"
    return "too old" if time.time() - made > OLDEST else None


def listed(data):
    """A region's houses as the other region's picker needs them."""
    return [{"id": h["id"], "name": h.get("name", ""), "label": h.get("label", ""), "listings": h.get("listings", 0)}
            for h in data.get("houses") or []]


def join(us, eu):
    """What the two sets of files know of each other. In the US files only "other_houses" is added to data.json."""
    here, there = load(us / "data.json", {}), load(eu / "data.json", {})
    if not here or not there:
        return
    there["recipes_v"] = here.get("recipes_v")           # one recipes.json, the US run's
    there["upload_url"], there["contributors"] = here.get("upload_url"), here.get("contributors")
    there["names"] = dict(there.get("names") or {}, **(here.get("names") or {}))
    there["other_houses"] = {"us": listed(here)}
    save(eu / "data.json", there)
    here["other_houses"] = {REGION: listed(there)}
    save(us / "data.json", here)
    names, known = load(eu / "history" / "names.json", {}), (load(us / "history" / "names.json", {}) or {}).get("items") or {}
    rows = (names or {}).get("items") or {}
    for item, row in rows.items():                       # the address of the item's page
        if isinstance(row, list) and len(row) == 2 and len(known.get(item) or []) > 2:
            row.append(known[item][2])
    if rows:
        save(eu / "history" / "names.json", names)


def learned(name, field):
    """Items and icons only Europe's listings needed: looked up once, then in the shared cache for good."""
    ours, theirs = load(ROOT / "cache" / name, {}), load(WORK / "cache" / name, {})
    if not isinstance((ours or {}).get(field), dict):
        return 0
    new = {k: v for k, v in ((theirs or {}).get(field) or {}).items() if k not in ours[field]}
    if new:
        ours[field].update(new)
        save(ROOT / "cache" / name, ours)
    return len(new)


def finish(seconds=240):
    site, keep = ROOT / "site" / REGION, ROOT / "cache" / REGION
    code = wait(seconds)
    why = "it didn't start, or didn't finish in time" if code is None else f"it stopped with an error ({code})" if code else problem(WORK / "site")
    if why is None:
        for name in FILES:
            take(WORK / "site" / name, site / name)
            take(WORK / "site" / name, keep / "site" / name)
        for name in STATE:
            take(WORK / "cache" / name, keep / name)
        new = [learned("items.json", "items"), learned("icons.json", "icons")]
        print(f"Europe: new prices in site/{REGION}; looked up {new[0]} items and {new[1]} icons the US run didn't have.")
    elif (keep / "site" / "data.json").exists():
        print(f"::warning::Europe keeps last hour's prices: {why}.")
        for name in FILES:
            take(keep / "site" / name, site / name)
    else:
        print(f"::warning::No prices for Europe yet: {why}.")
        return 0
    join(ROOT / "site", site)
    return 0


if __name__ == "__main__":
    step = sys.argv[1] if len(sys.argv) > 1 else ""
    if step == "prepare":
        prepare()
    elif step == "run":
        sys.exit(run())
    elif step == "finish":
        sys.exit(finish(int(sys.argv[2]) if len(sys.argv) > 2 else 240))
    else:
        sys.exit(__doc__)
