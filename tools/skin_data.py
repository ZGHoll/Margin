"""
What each skinnable beast gives, and where they stand -> routes/skins.json, for the Skins pages in Gathering
(12/29/2026, Zach: "We need to add skinning.").

  python tools/skin_data.py ClassicDB_1_12_1_z2815.sql.gz [folder]     folder: keeps EG Link's files (default: a temporary one)
then: python routes/build_skins.py, and the tests.

Two sources, both free to use with credit:
- CMaNGOS classic-db (GPL-3.0): where the old zones' beasts stand, how fast they come back, what they drop.
- EG Link's open data (github.com/JIVESCORP/eg-link-output-wowf, CC BY 4.0, by Efficient Games): real skinnings and
  corpses looted on the live game, by beast, with the spot. Aggregated before it's published: nothing about any player.
Where players skinned a beast often enough, what they got counts instead of the old table (12/29/2026: the two are
within a few percent of each other). Beasts that are new in Forever have only the second. Nothing is guessed for a beast
nobody has skinned: it's left out until players' uploads bring it (routes/build_skins.py).
"""
import gzip, json, re, sys, tempfile
from collections import Counter, defaultdict
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
from statistics import median

ROOT = Path(__file__).resolve().parent.parent
sys.path[:0] = [str(ROOT / "routes"), str(ROOT / "dungeons"), str(ROOT / "tools")]
import build_routes as br
from extract_spawns import table_rows
from extract_dungeons import loot_ev
from eg_link_nodes import REPO, SAME_ZONE, get

SKINNING = {"8613", "8617", "8618", "10768"}     # the four ranks of the spell
BEAST, DRAGON = "1", "2"
SPIDER = 3                                       # the old table lets two kinds be skinned; nobody ever has
NEVER = 8                                        # looted alone that often and never skinned: it can't be, whatever the old table says
LIVE_SKINS, LIVE_CORPSES, NEW_SKINS = 40, 40, 15  # so many, and what players got counts
SAME_SPOT = 20                                   # yards: two sightings of the same kind this close are one place
# New in Forever: Pristine Leather, Hide and Scale. 7,684 recorded skins say about 1 in 40, whichever beast; which of the
# three goes by its level, and scale only from scaled beasts of 50 and up.
PRISTINE, P_LEATHER, P_HIDE, P_SCALE = 0.025, 249427, 249428, 249429
SCALES = {8154, 8167, 15408, 15412, 15413, 15414, 15415, 15416, 8165, 7286, 7392, 15423}   # Chimera Leather too
NEW = 200000                                     # Forever's own creatures are numbered from here


def pristine(high, items):
    if high < 10:
        return {}
    if high <= 27:
        return {P_LEATHER: PRISTINE}
    return {P_SCALE if high >= 50 and SCALES & set(items) else P_HIDE: PRISTINE}


def columns(sql, table):
    m = re.search(r"CREATE TABLE `%s` \((.*?)\) ENGINE" % table, sql, re.S)
    return {c: i for i, c in enumerate(re.findall(r"^\s*`(\w+)`", m.group(1), re.M))}


def old(path):
    """The old game's beasts: {id: {...}}, their places by zone [(id, zone map %)], and what a vendor pays for items."""
    with (gzip.open if str(path).endswith(".gz") else open)(path, "rt", encoding="utf-8", errors="replace") as f:
        sql = f.read()

    def loot(name):
        t = defaultdict(list)
        for r in table_rows(sql, name):
            t[int(r[0])].append({"item": int(r[1]), "chance": float(r[2]), "group": int(r[3]), "min": int(r[4]), "max": int(r[5])})
        return t
    tables = {"skin": loot("skinning_loot_template"), "reference": loot("reference_loot_template"), "creature": loot("creature_loot_template")}
    c, beasts = columns(sql, "creature_template"), {}
    for r in table_rows(sql, "creature_template"):
        if r[c["SkinningLootId"]] == "0" or r[c["Rank"]] != "0" or r[c["CreatureType"]] not in (BEAST, DRAGON):
            continue
        if r[c["LootId"]] == "0" or int(r[c["NpcFlags"]]) & ~3 or int(r[c["Family"]]) == SPIDER:   # someone's mount or pet, a townsman
            continue
        own = {}
        for row in tables["creature"].get(int(r[c["LootId"]]), []):   # what it drops itself: only what it often does
            if row["chance"] >= 3 and row["min"] > 0:
                own[row["item"]] = own.get(row["item"], 0) + row["chance"] / 100 * (row["min"] + max(row["min"], row["max"])) / 2
        beasts[int(r[0])] = {"name": r[c["Name"]], "low": int(r[c["MinLevel"]]), "high": int(r[c["MaxLevel"]]), "family": int(r[c["Family"]]),
                             "skin": dict(loot_ev(tables, "skin", int(r[c["SkinningLootId"]]))), "own": own}
    i = columns(sql, "item_template")
    sell = {int(r[0]): int(r[i["SellPrice"]]) for r in table_rows(sql, "item_template")}
    grid = br.load("zone_grid.json")
    br.pick_swap(grid, br.load("node_spawns.json")["spawns"])
    zm = br.ZoneMap(grid)
    choices = defaultdict(list)   # some places pick their creature from a list: each gets its share of them
    for r in table_rows(sql, "creature_spawn_entry"):
        choices[int(r[0])].append(int(r[1]))
    s, places, back, turn = columns(sql, "creature"), defaultdict(list), defaultdict(list), Counter()
    for r in table_rows(sql, "creature"):
        e, m, some = int(r[s["id"]]), int(r[s["map"]]), sorted(choices.get(int(r[s["guid"]]), []))
        if some:
            turn[tuple(some)] += 1
            e = some[turn[tuple(some)] % len(some)]
        if e not in beasts or m not in (0, 1):
            continue
        x, y = float(r[s["position_x"]]), float(r[s["position_y"]])
        zone = zm.zone_of(m, x, y)
        if zone:
            places[zone].append((e, *zm.zone_pct(zone, x, y)))
            back[e].append(int(r[s["spawntimesecsmin"]]))
    for e, t in back.items():
        beasts[e]["back"] = int(median(t)) or 300
    return beasts, places, sell, zm


def live(folder):
    """EG Link: {id: {"skins", "skin" items, "corpses", "own" items, "spots", "levels", "name", "type", "family"}}"""
    sha = json.loads(get(f"https://api.github.com/repos/{REPO}/commits/HEAD"))["sha"]
    tree = json.loads(get(f"https://api.github.com/repos/{REPO}/git/trees/{sha}?recursive=1"))
    paths = [t["path"] for t in tree["tree"] if re.search(r"^data/wowf/[^/]+/(npcs|loot|creature_details\.enUS)\.json$", t["path"])]

    def one(path):
        out = folder / path.replace("data/wowf/", "").replace("/", "_")
        if not out.exists():
            out.write_bytes(get(f"https://raw.githubusercontent.com/{REPO}/{sha}/{path}"))
        return out
    with ThreadPoolExecutor(6) as pool:
        files = sorted(pool.map(one, paths))
    by = defaultdict(lambda: {"skins": 0, "skin": Counter(), "corpses": 0, "own": Counter(), "drops": Counter(), "spots": [], "levels": set(), "name": None})
    for f in files:
        d = json.loads(f.read_text(encoding="utf-8"))
        if f.name.endswith("_creature_details.enUS.json"):
            for k, v in (d.get("creatures") or {}).items():
                b = by[int(k)]
                b["name"], b["type"], b["family"], b["rank"] = v.get("name") or b["name"], v.get("type"), v.get("family") or 0, v.get("classification")
            continue
        for k, v in (d.get("npcs") or {}).items():
            if k.isdigit():
                by[int(k)]["levels"].update(x for x in v.get("levels") or [] if x and x > 0)
        for k, v in (d.get("kills") or {}).items():
            if (m := re.match(r"npc:(\d+)", k)):
                by[int(m[1])]["levels"].update(int(x) for x in v.get("levels") or {} if int(x) > 0)
        for k, v in (d.get("sources") or {}).items():
            m = re.match(r"npc:(\d+)(?:\|spell:(\d+))?(\|group)?$", k)
            if not m:
                continue
            b, n = by[int(m[1])], v.get("windows") or 0
            if not m[2] or m[2] in SKINNING:
                b["spots"] += [(SAME_ZONE.get(p["uiMap"], p["uiMap"]), round(p["mapX"] * 100, 1), round(p["mapY"] * 100, 1))
                               for p in v.get("positions") or [] if p.get("uiMap") and "mapX" in p]
            if m[2] in SKINNING:
                b["skins"] += n
                for i, x in (v.get("items") or {}).items():
                    b["skin"][int(i)] += x.get("quantity") or 0
            elif not m[2] and not m[3]:   # looted alone: in a group you only see your share
                b["corpses"] += n
                for i, x in (v.get("items") or {}).items():
                    b["own"][int(i)] += x.get("quantity") or 0
                    b["drops"][int(i)] += x.get("drops") or 0
    return by


def main(dump, folder):
    beasts, places, sell, zm = old(dump)
    print(f"Old game: {len(beasts)} skinnable beasts, {sum(map(len, places.values()))} places in {len(places)} zones.")
    seen = live(folder)
    prices = re.findall(r'\["\d+:\d+"\] = "(\d+:[\d:f,]+)"', get("https://margintools.app/addon-prices.lua").decode("utf-8"))
    known = defaultdict(list)   # what has a price somewhere, and about how much
    for t in prices:
        for i, c in re.findall(r"(?:^|,)(\d+):(\d+)", t):
            known[int(i)].append(int(c))

    out = {}
    for e, b in beasts.items():
        if e not in {p[0] for z in places.values() for p in z}:
            continue
        s = seen.get(e) or {"skins": 0, "corpses": 0}
        n = s["skins"]
        if b.get("back", 300) > 3600 or not n and s["corpses"] >= NEVER:   # (a rare, or no skin on it)
            continue
        skin = {i: q / n for i, q in s["skin"].items() if i not in (P_LEATHER, P_HIDE, P_SCALE)} if n >= LIVE_SKINS else dict(b["skin"])
        skin.update(pristine(b["high"], b["skin"]))
        own = {i: q / s["corpses"] for i, q in s["own"].items() if s["drops"][i] >= 3} if s["corpses"] >= LIVE_CORPSES else b["own"]
        out[e] = {**b, "skin": skin, "own": own, "seen": n}
    # Forever's own beasts: only players' records, and only where enough of them have been skinned
    fresh = {e: s for e, s in seen.items() if e >= NEW and str(s.get("type")) in (BEAST, DRAGON) and s.get("rank") in (0, None) and s["name"] and s["spots"]}
    pool = defaultdict(lambda: [0, Counter()])   # zone -> what one gives there, for the kinds with few skins of their own
    home = {}
    for e, s in fresh.items():
        home[e] = Counter(p[0] for p in s["spots"]).most_common(1)[0][0]
        pool[home[e]][0] += s["skins"]
        pool[home[e]][1].update(s["skin"])
    names = {}
    for e, s in fresh.items():
        names[e] = [s["name"], min(s["levels"], default=0), max(s["levels"], default=0), s["family"]]
        n, items = (s["skins"], s["skin"]) if s["skins"] >= NEW_SKINS else pool[home[e]]
        if n < LIVE_SKINS and s["skins"] < NEW_SKINS or not s["levels"]:
            continue
        out[e] = {"name": s["name"], "low": min(s["levels"]), "high": max(s["levels"]), "family": s["family"], "back": 300, "seen": s["skins"],
                  "skin": {i: q / n for i, q in items.items() if q / n >= 0.01},
                  "own": {i: q / s["corpses"] for i, q in s["own"].items() if s["drops"][i] >= 3} if s["corpses"] >= 10 else {}}
        near = {}
        for zone, x, y in s["spots"]:
            if zone not in zm.zones:
                continue
            at = zm.yards(zone, x, y)
            if not near.setdefault(zone, br.Near()).within(at, SAME_SPOT):
                near[zone].add(at)
                places[zone].append((e, x, y))
    # (old and new beasts in one zone are both kept: a zone's own list decides nothing here)
    lines = []
    for e in sorted(out):
        b = out[e]
        own = [[i, round(q, 3), sell.get(i, 0)] for i, q in sorted(b["own"].items(), key=lambda t: -t[1] * max(1, sell.get(t[0], 0))) if sell.get(i, 0) > 0 or i in known]
        lines.append(f'"{e}": ' + json.dumps([b["name"], b["low"], b["high"], b["family"], b.get("back", 300), b["seen"],
                                               {str(i): round(q, 3) for i, q in sorted(b["skin"].items(), key=lambda t: -t[1]) if q >= 0.004}, own], ensure_ascii=False))
    worth = {str(i): int(median(known[i])) for i in sorted({i for b in out.values() for i in [*b["skin"], *b["own"]]}) if i in known}
    spots = [f'"{z}": ' + json.dumps(sorted([e, x, y] for e, x, y in l if e in out), separators=(",", ":")) for z, l in sorted(places.items())]
    text = ("{\n\"_about\": " + json.dumps("Made by tools/skin_data.py from CMaNGOS classic-db (GPL-3.0) and data from Efficient Games (https://efficient.games), licensed under "
            "CC BY 4.0, changed. beasts: name, low and high level, family, seconds to come back, recorded skins, what one skin gives, what it drops itself [item, how many, vendor price]. "
            "places: by zone [beast, x, y] in zone map percent. worth: about what an item sells for, only to choose each zone's best places. new: Forever's own beasts, name, levels and family, for players' uploads.")
            + ",\n\"beasts\": {\n" + ",\n".join(lines) + "\n},\n\"places\": {\n" + ",\n".join(spots) + "\n},\n\"worth\": " + json.dumps(worth) + ",\n\"new\": {\n"
            + ",\n".join(f'"{e}": ' + json.dumps(v, ensure_ascii=False) for e, v in sorted(names.items())) + "\n}\n}\n")
    json.loads(text)
    (ROOT / "routes" / "skins.json").write_text(text, encoding="utf-8", newline="\n")
    print(f"Wrote routes/skins.json: {len(out)} beasts ({sum(1 for e in out if e >= NEW)} new in Forever), {len(names)} new ones known by name, {len(text) // 1024} KB.")
    print("New zones:", {zm.zones[z].get("name", z): c.total() for z, c in ((z, Counter(1 for e, *_ in l if e >= NEW)) for z, l in places.items()) if c.total()})


if __name__ == "__main__":
    if len(sys.argv) < 2:
        raise SystemExit(__doc__)
    if len(sys.argv) > 2:
        Path(sys.argv[2]).mkdir(parents=True, exist_ok=True)
        main(sys.argv[1], Path(sys.argv[2]))
    else:
        with tempfile.TemporaryDirectory() as t:
            main(sys.argv[1], Path(t))
