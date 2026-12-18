"""
Uploads the Margin Tools zip that addon/release.py just built to Wago Addons (12/18/2026). Run by
release-scanner.yml and daily-prices.yml right after release.py, as its own step, so a Wago problem never stops or
repeats the CurseForge release: the workflows carry on and tell Discord instead.

Needs the GitHub secret WAGO_API_TOKEN (made on addons.wago.io: account > API keys) and project_id in addon/wago.json
(the project's ID on https://addons.wago.io/developers). Until both are there it says so and does nothing.

Reads release-info.json (written by release.py: the zip, its name and its notes). DRY_RUN=1 checks the settings and
Wago's list of game versions and uploads nothing.
"""

import json
import os
import sys
import urllib.error
import urllib.request
import uuid
from pathlib import Path

HERE = Path(__file__).resolve().parent
API = os.environ.get("WAGO_API_URL", "https://addons.wago.io/api")  # can be pointed elsewhere for testing


def fail(message):
    print(f"ERROR: {message}", file=sys.stderr)
    sys.exit(1)


def skip(message):
    print(f"Wago: {message} Nothing uploaded.")
    sys.exit(0)


def call(path, token=None, data=None, content_type=None):
    headers = {"Accept": "application/json", "User-Agent": "margin-release"}   # (without Accept, errors come as HTML)
    if token:
        headers["Authorization"] = f"Bearer {token}"
    if content_type:
        headers["Content-Type"] = content_type
    request = urllib.request.Request(API + path, data=data, headers=headers, method="POST" if data is not None else "GET")
    try:
        with urllib.request.urlopen(request, timeout=120) as response:
            body = response.read()
            try:
                return response.status, (json.loads(body) if body.strip() else {})
            except ValueError:   # a success that isn't JSON (Wago once answered an upload this way): still a success
                text = body.decode("utf-8", "replace").strip()
                return response.status, {"text": text[:200]}
    except urllib.error.HTTPError as err:
        body = err.read().decode("utf-8", "replace")[:500]
        hint = {401: " (the WAGO_API_TOKEN secret is wrong or was deleted)",
                403: " (that key's account isn't a member of this Wago project)",
                404: " (check project_id in addon/wago.json)",
                422: " (Wago didn't accept the release: see the message)",
                429: " (too many requests: Wago allows 60 a minute)"}.get(err.code, "")
        fail(f"Wago answered HTTP {err.code} for {path}{hint}: {body}")
    except urllib.error.URLError as err:
        fail(f"Could not reach Wago for {path}: {err.reason}")


def patches(settings):
    """The patches to list, checked against Wago's own list for the game type (forever: WoW: Forever)."""
    game = settings.get("game_type") or "forever"
    want = [str(p) for p in settings.get("patches") or []]
    _, data = call("/data/game")
    known = [str(p) for p in ((data.get("patches") or {}).get(game) or [])]
    live = (data.get("live_patches") or {}).get(f"supported_{game}_patches") or []
    if not known:
        fail(f"Wago lists no patches for the game type '{game}'. Set game_type in addon/wago.json.")
    if not want:   # none set: the live patch for that game type
        want = [str(p) for p in (live if isinstance(live, list) else [live]) if p] or known[:1]
    unknown = [p for p in want if p not in known]
    if unknown:
        fail(f"Wago doesn't know patch {', '.join(unknown)} for {game}. It knows: {', '.join(known)}.")
    print(f"Wago: game type {game}, patch {', '.join(want)}.")
    return game, want


def main():
    settings = json.loads((HERE / "wago.json").read_text(encoding="utf-8"))
    info_file = HERE.parent / "release-info.json"
    if not info_file.exists():
        fail("release-info.json is missing: run addon/release.py first.")
    info = json.loads(info_file.read_text(encoding="utf-8"))
    zip_path = HERE.parent / info["zip"]
    if not zip_path.exists():
        fail(f"{zip_path.name} is missing.")
    project = str(settings.get("project_id") or "").strip()
    token = os.environ.get("WAGO_API_TOKEN", "").strip()
    dry = os.environ.get("DRY_RUN", "") in ("1", "true")
    if not project and not token:
        skip("not set up yet (no project_id in addon/wago.json, no WAGO_API_TOKEN secret).")
    if not project:
        skip("no project_id in addon/wago.json yet.")
    game, want = patches(settings)
    if not token:
        if dry:
            print("Wago: the WAGO_API_TOKEN secret isn't set yet.")
        skip("the WAGO_API_TOKEN secret isn't set.")
    metadata = {
        "label": info["label"][:255],
        "stability": settings.get("stability") or "stable",
        "changelog": info.get("notes") or info["label"],
        f"supported_{game}_patches": want,
    }
    if dry:
        print(f"Dry run: would upload {zip_path.name} to Wago project {project} as \"{metadata['label']}\". Nothing was uploaded.")
        return
    boundary = uuid.uuid4().hex
    body = b"".join([
        f"--{boundary}\r\nContent-Disposition: form-data; name=\"metadata\"\r\n\r\n".encode() + json.dumps(metadata).encode() + b"\r\n",
        (f"--{boundary}\r\nContent-Disposition: form-data; name=\"file\"; filename=\"{zip_path.name}\"\r\n"
         "Content-Type: application/zip\r\n\r\n").encode() + zip_path.read_bytes() + b"\r\n",
        f"--{boundary}--\r\n".encode(),
    ])
    status, result = call(f"/projects/{project}/version", token, body, f"multipart/form-data; boundary={boundary}")
    extra = ""
    if isinstance(result, dict):
        data = result.get("data") if isinstance(result.get("data"), dict) else {}
        rid = result.get("id") or data.get("id")
        extra = f", id {rid}" if rid else (f", Wago said: {result['text']}" if result.get("text") else "")
    print(f"Uploaded to Wago: HTTP {status}, \"{metadata['label']}\"{extra}.")


if __name__ == "__main__":
    main()
