"""
Packages Margin Scanner and uploads it to CurseForge. Run by .github/workflows/release-scanner.yml.

Needs the GitHub secret CURSEFORGE_API_TOKEN (made on CurseForge: account settings > API tokens).
Settings live in addon/curseforge.json; the changelog shown on CurseForge is addon/RELEASE_NOTES.md.

DRY_RUN=1 builds the zip and looks up the game version, but uploads nothing.
PRICES_ONLY=1 (the daily "Daily price release" workflow): the same addon code as the last approved release (the
branch addon-live, checked out by the workflow), with today's prices. Shown on CurseForge as
"Margin Tools 1.4.1 (prices 4 Dec)". After each approved release, move the branch to the released commit:
git push -f origin <commit>:refs/heads/addon-live.
"""

import json
from datetime import datetime, timezone
import os
import re
import sys
import urllib.error
import urllib.request
import uuid
import zipfile
from pathlib import Path

HERE = Path(__file__).resolve().parent
ADDON = HERE / "MarginScanner"
API = os.environ.get("CURSEFORGE_API_URL", "https://wow.curseforge.com/api")  # can be pointed elsewhere for testing


def fail(message):
    print(f"ERROR: {message}", file=sys.stderr)
    sys.exit(1)


def toc_version():
    text = (ADDON / "MarginScanner.toc").read_text(encoding="utf-8")
    found = re.search(r"^## Version:\s*(\S+)", text, re.M)
    if not found:
        fail("MarginScanner.toc has no '## Version:' line.")
    return found.group(1)


def build_zip(version, suffix=""):
    out = HERE.parent / f"MarginTools-{version}{suffix}.zip"
    with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED) as z:
        for path in sorted(ADDON.rglob("*")):
            if path.is_file():
                z.write(path, Path("MarginScanner") / path.relative_to(ADDON))
    print(f"Built {out.name} ({out.stat().st_size:,} bytes).")
    return out


def api(path, token, data=None, content_type=None):
    headers = {"X-Api-Token": token, "User-Agent": "margin-release"}
    if content_type:
        headers["Content-Type"] = content_type
    request = urllib.request.Request(API + path, data=data, headers=headers)
    try:
        with urllib.request.urlopen(request, timeout=120) as response:
            return json.load(response)
    except urllib.error.HTTPError as err:
        body = err.read().decode("utf-8", "replace")[:500]
        fail(f"CurseForge answered HTTP {err.code} for {path}: {body}")


def game_version_id(settings, token):
    if int(settings.get("game_version_id") or 0):
        print(f"Game version: using id {settings['game_version_id']} from curseforge.json.")
        return int(settings["game_version_id"])
    name = str(settings.get("game_version_name") or "").strip()
    versions = api("/game/versions", token)
    matches = [v for v in versions if str(v.get("name")) == name]
    print(f"Game versions named '{name}': " + (", ".join(f"id {v['id']} (type {v.get('gameVersionTypeID')}, slug {v.get('slug')})"
                                                    for v in matches) or "none"))
    if len(matches) != 1:
        close = [v for v in versions if name.split(".")[0] + "." in str(v.get("name"))][:30]
        print("Similar versions: " + ", ".join(f"{v['name']} = id {v['id']} (type {v.get('gameVersionTypeID')})" for v in close))
        fail("Could not pick exactly one game version. Put the right id in addon/curseforge.json as game_version_id.")
    return int(matches[0]["id"])


def latest_notes(text):
    """Just the newest version's notes (the top "## " section): CurseForge shows a file's changelog on its own page,
    so the whole history on every file repeats itself."""
    lines, out, seen = text.splitlines(), [], 0
    for line in lines:
        if line.startswith("## "):
            seen += 1
            if seen > 1:
                break
        out.append(line)
    return "\n".join(out).strip() + "\n"


# Under the notes of every Margin Tools file, prices-only ones too, on CurseForge and Wago (Zach, 12/30/2026: "Add them").
LINKS = "More from Margin: [Windows app](https://margintools.app/client) · [Discord](https://margintools.app/discord)"


def with_links(notes):
    return notes.strip() + "\n\n" + LINKS + "\n"


def upload(settings, token, zip_path, version, version_id, display=None, notes=None, relations=None):
    notes_file = HERE / "RELEASE_NOTES.md"
    if notes is None:
        notes = latest_notes(notes_file.read_text(encoding="utf-8")) if notes_file.exists() else f"Margin Tools {version}"
    metadata = {
        "changelog": notes,
        "changelogType": "markdown",
        "displayName": display or f"Margin Tools {version}",
        "gameVersions": [version_id],
        "releaseType": settings.get("release_type") or "release",
    }
    if relations:   # e.g. Margin Tools: Cultivate needs Margin Tools
        metadata["relations"] = {"projects": relations}
    boundary = uuid.uuid4().hex
    parts = [
        f"--{boundary}\r\nContent-Disposition: form-data; name=\"metadata\"\r\n\r\n".encode() + json.dumps(metadata).encode() + b"\r\n",
        (f"--{boundary}\r\nContent-Disposition: form-data; name=\"file\"; filename=\"{zip_path.name}\"\r\n"
         "Content-Type: application/zip\r\n\r\n").encode() + zip_path.read_bytes() + b"\r\n",
        f"--{boundary}--\r\n".encode(),
    ]
    try:
        result = api(f"/projects/{settings['project_id']}/upload-file", token, b"".join(parts),
                     f"multipart/form-data; boundary={boundary}")
    except (TimeoutError, OSError) as err:
        # The file went, but no answer came back: CurseForge may well have it. A failed run would let the next
        # automatic start upload it a second time, so this run ends as done, with a warning to check by hand.
        print(f"::warning::CurseForge didn't answer the upload ({type(err).__name__}). It may have arrived: check the "
              "project's Files page before releasing again.")
        print("Uploaded to CurseForge: result unknown (no answer).")
        return
    print(f"Uploaded to CurseForge: file id {result.get('id')}. It may wait for CurseForge's review before players see it.")


def write_info(zip_path, label, notes):
    """What addon/wago.py uploads next: the same zip, name and notes as CurseForge got."""
    if notes is None:
        notes_file = HERE / "RELEASE_NOTES.md"
        notes = latest_notes(notes_file.read_text(encoding="utf-8")) if notes_file.exists() else label
    (HERE.parent / "release-info.json").write_text(json.dumps({"zip": zip_path.name, "label": label, "notes": notes}),
                                                    encoding="utf-8")


def main():
    settings = json.loads((HERE / "curseforge.json").read_text(encoding="utf-8"))
    version = toc_version()
    tag = os.environ.get("RELEASE_TAG", "")
    if tag and tag != f"scanner-v{version}":
        fail(f"The tag is {tag}, but MarginScanner.toc says version {version} (expected tag scanner-v{version}).")
    prices_only = os.environ.get("PRICES_ONLY", "") in ("1", "true")
    from prices_lua import write_europe, write_prices
    if not write_prices() and prices_only:   # today's prices for Margin Tools
        fail("Could not get today's prices, so there is nothing new to release.")
    write_europe()   # PricesEU.lua, for players on the European servers
    from routes_lua import write_routes
    write_routes()  # farm routes for /margin route, from site/routes.json, reordered round legs players found blocked
    sys.path.insert(0, str(HERE.parent / "routes"))
    from build_skins import write as write_skins
    write_skins(fresh=True)   # where to skin (Skins.lua), with what players skinned since
    display, notes, suffix = None, None, ""
    if prices_only:
        today = datetime.now(timezone.utc)
        day = f"{today.day} {today.strftime('%b')}"
        display = f"Margin Tools {version} (prices {day})"
        suffix = "-p" + today.strftime("%Y%m%d")
        notes = (f"## Margin Tools {version}, prices of {day} {today.year}\n\nToday's auction house prices for the gold "
                 "per hour window, route estimates and smelting tips, and farm routes reordered round ridges players ran into. "
                 "No other changes.\n\nMargin Tools gets new prices "
                 "every day: keep it updated with the CurseForge app for current prices. Live prices any time: "
                 "margintools.app.")
    if notes is None:
        notes_file = HERE / "RELEASE_NOTES.md"
        notes = latest_notes(notes_file.read_text(encoding="utf-8")) if notes_file.exists() else f"Margin Tools {version}"
    notes = with_links(notes)
    zip_path = build_zip(version, suffix)
    if os.environ.get("SKIP_CURSEFORGE", "") in ("1", "true"):   # "Wago only" in daily-prices.yml
        write_info(zip_path, display or f"Margin Tools {version}", notes)
        print(f"Built {zip_path.name} for Wago only; CurseForge left alone.")
        return
    token = os.environ.get("CURSEFORGE_API_TOKEN", "").strip()
    if not token:
        fail("The GitHub secret CURSEFORGE_API_TOKEN is not set.")
    version_id = game_version_id(settings, token)
    if os.environ.get("DRY_RUN", "") in ("1", "true"):
        write_info(zip_path, display or f"Margin Tools {version}", notes)   # (so wago.py's dry run can check too)
        print(f"Dry run: would upload {zip_path.name} as {display or 'Margin Tools ' + version} for game version id {version_id}. Nothing was uploaded.")
        return
    if not int(settings.get("project_id") or 0):
        fail("Fill in project_id in addon/curseforge.json (the 'Project ID' on the CurseForge project page).")
    upload(settings, token, zip_path, version, version_id, display, notes)
    write_info(zip_path, display or f"Margin Tools {version}", notes)


if __name__ == "__main__":
    main()
