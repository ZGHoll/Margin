"""
Packages Margin Scanner and uploads it to CurseForge. Run by .github/workflows/release-scanner.yml.

Needs the GitHub secret CURSEFORGE_API_TOKEN (made on CurseForge: account settings > API tokens).
Settings live in addon/curseforge.json; the changelog shown on CurseForge is addon/RELEASE_NOTES.md.

DRY_RUN=1 builds the zip and looks up the game version, but uploads nothing.
"""

import json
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


def build_zip(version):
    out = HERE.parent / f"MarginTools-{version}.zip"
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


def upload(settings, token, zip_path, version, version_id):
    notes_file = HERE / "RELEASE_NOTES.md"
    notes = notes_file.read_text(encoding="utf-8") if notes_file.exists() else f"Margin Scanner {version}"
    metadata = {
        "changelog": notes,
        "changelogType": "markdown",
        "displayName": f"Margin Tools {version}",
        "gameVersions": [version_id],
        "releaseType": settings.get("release_type") or "release",
    }
    boundary = uuid.uuid4().hex
    parts = [
        f"--{boundary}\r\nContent-Disposition: form-data; name=\"metadata\"\r\n\r\n".encode() + json.dumps(metadata).encode() + b"\r\n",
        (f"--{boundary}\r\nContent-Disposition: form-data; name=\"file\"; filename=\"{zip_path.name}\"\r\n"
         "Content-Type: application/zip\r\n\r\n").encode() + zip_path.read_bytes() + b"\r\n",
        f"--{boundary}--\r\n".encode(),
    ]
    result = api(f"/projects/{settings['project_id']}/upload-file", token, b"".join(parts),
                 f"multipart/form-data; boundary={boundary}")
    print(f"Uploaded to CurseForge: file id {result.get('id')}. It may wait for CurseForge's review before players see it.")


def main():
    settings = json.loads((HERE / "curseforge.json").read_text(encoding="utf-8"))
    version = toc_version()
    tag = os.environ.get("RELEASE_TAG", "")
    if tag and tag != f"scanner-v{version}":
        fail(f"The tag is {tag}, but MarginScanner.toc says version {version} (expected tag scanner-v{version}).")
    from prices_lua import write_prices
    write_prices()  # today's prices for Margin Tools; keeps the old Prices.lua if the site can't be reached
    from routes_lua import write_routes
    write_routes()  # farm routes for /margin route, from site/routes.json
    zip_path = build_zip(version)
    token = os.environ.get("CURSEFORGE_API_TOKEN", "").strip()
    if not token:
        fail("The GitHub secret CURSEFORGE_API_TOKEN is not set.")
    version_id = game_version_id(settings, token)
    if os.environ.get("DRY_RUN", "") in ("1", "true"):
        print(f"Dry run: would upload {zip_path.name} as Margin Tools {version} for game version id {version_id}. Nothing was uploaded.")
        return
    if not int(settings.get("project_id") or 0):
        fail("Fill in project_id in addon/curseforge.json (the 'Project ID' on the CurseForge project page).")
    upload(settings, token, zip_path, version, version_id)


if __name__ == "__main__":
    main()
