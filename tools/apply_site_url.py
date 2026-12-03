"""
Puts the site address from config.json ("site_url") into the page files before they are published.

The pages are written with https://margintools.app (suln.live until 2 Dec 2026). If config.json names another address (after a domain move),
this swaps it in, so the link preview, canonical link and so on follow. Run by both publish workflows.
"""
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
WRITTEN_AS = "https://margintools.app"


def main():
    config = json.loads((ROOT / "config.json").read_text(encoding="utf-8"))
    site = (config.get("site_url") or WRITTEN_AS).rstrip("/")
    if site == WRITTEN_AS:
        print(f"Site address: {site} (no change needed).")
        return
    changed = 0
    for page in (ROOT / "site").glob("*.html"):
        text = page.read_text(encoding="utf-8")
        if WRITTEN_AS in text:
            page.write_text(text.replace(WRITTEN_AS, site), encoding="utf-8")
            changed += 1
    print(f"Site address: {site} (updated {changed} page files).")


if __name__ == "__main__":
    main()
