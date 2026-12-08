"""
Packages Margin Tools: Cultivate (addon/MarginCultivate) and uploads it to CurseForge, with Margin Tools as a required
dependency. Run by .github/workflows/release-cultivate.yml. Same secret and game version lookup as release.py.
DRY_RUN=1 builds the zip and checks the game version, but uploads nothing.
"""

import json
import os
import re
import zipfile
from pathlib import Path

import release

HERE = Path(__file__).resolve().parent
ADDON = HERE / "MarginCultivate"


def toc_version():
    found = re.search(r"^## Version:\s*(\S+)", (ADDON / "MarginCultivate.toc").read_text(encoding="utf-8"), re.M)
    if not found:
        release.fail("MarginCultivate.toc has no '## Version:' line.")
    return found.group(1)


def build_zip(version):
    out = HERE.parent / f"MarginCultivate-{version}.zip"
    with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED) as z:
        for path in sorted(ADDON.rglob("*")):
            if path.is_file() and path.name != "RELEASE_NOTES.md":
                z.write(path, Path("MarginCultivate") / path.relative_to(ADDON))
    print(f"Built {out.name} ({out.stat().st_size:,} bytes).")
    return out


def main():
    settings = json.loads((HERE / "curseforge-cultivate.json").read_text(encoding="utf-8"))
    version = toc_version()
    zip_path = build_zip(version)
    token = os.environ.get("CURSEFORGE_API_TOKEN", "").strip()
    if not token:
        release.fail("The GitHub secret CURSEFORGE_API_TOKEN is not set.")
    version_id = release.game_version_id(settings, token)
    display = f"Margin Tools: Cultivate {version}"
    if os.environ.get("DRY_RUN", "") in ("1", "true"):
        print(f"Dry run: would upload {zip_path.name} as {display} for game version id {version_id}. Nothing was uploaded.")
        return
    if not int(settings.get("project_id") or 0):
        release.fail("Fill in project_id in addon/curseforge-cultivate.json (the 'Project ID' on its CurseForge page).")
    notes = (ADDON / "RELEASE_NOTES.md").read_text(encoding="utf-8")
    release.upload(settings, token, zip_path, version, version_id, display, notes,
                   relations=[{"slug": settings.get("requires", "margintools"), "type": "requiredDependency"}])


if __name__ == "__main__":
    main()
