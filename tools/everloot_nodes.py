"""
Herb and ore spots WoW: Forever players picked, from Everloot's open loot records (https://everloot.app, CC BY-SA 4.0)
-> routes/everloot_spots.json. Only what was picked, where: the records' player and event ids are dropped on arrival.
(12/22/2026, Zach: as accurate as possible before uploads.)

  python tools/everloot_nodes.py <folder>     folder: keeps the pages, so a stopped download goes on where it was

Without a key Everloot allows 30 requests an hour, so a first download takes hours; pages already there aren't asked again.
then: python routes/build_routes.py, and the tests.
"""
import json, sys, time, urllib.error, urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "routes"))
import build_routes as br

URL = "https://everloot.app/api/corpus/public?kinds=loot&limit=500&offset="
PAGE, PAUSE = 500, 128          # records a page, seconds between two
SAME_ZONE = {2665: 2521}        # Zephras Isle's second map


def download(folder):
    offset = 0
    while True:
        out = folder / f"{offset}.json"
        if not out.exists() or json.loads(out.read_text(encoding="utf-8"))["rows"] < PAGE:
            try:
                with urllib.request.urlopen(urllib.request.Request(URL + str(offset), headers={"User-Agent": "margin-routes"}), timeout=60) as r:
                    records = json.load(r)["records"]
            except urllib.error.HTTPError as e:
                if e.code != 429:
                    raise
                time.sleep(min(int(e.headers.get("Retry-After") or 600), 3600) + 5)
                continue
            if len(records) < PAGE:      # the last page is still growing: used now, not kept
                return [r for r in records if r.get("lootType") == "gather"]
            keep = [{k: v for k, v in r.items() if k not in ("installId", "eventId")} for r in records if r.get("lootType") == "gather"]
            out.write_text(json.dumps({"rows": len(records), "gather": keep}), encoding="utf-8")
            time.sleep(PAUSE)
        offset += PAGE


def spots(picks, zm, nodes, ids):
    """[[zone, x, y, node]], a spot picked several times once. The node comes from the object's id: names are in the
    player's own language."""
    kept, out = {}, []
    for r in sorted(picks, key=lambda r: (r.get("mapId") or 0, r.get("x") or 0, r.get("y") or 0)):
        name = ids.get(str(r.get("sourceObjectId"))) or r.get("sourceObjectName")
        zone = SAME_ZONE.get(r.get("mapId"), r.get("mapId"))
        if name not in nodes or zone not in zm.zones or r.get("x") is None or r.get("y") is None:
            continue
        at, near = zm.yards(zone, r["x"], r["y"]), kept.setdefault((zone, name), br.Near())
        if not near.within(at, br.FOUND_SAME):
            near.add(at)
            out.append([zone, round(r["x"], 1), round(r["y"], 1), name])
    return sorted(out)


def main(folder):
    last = download(folder)
    picks = last + [r for f in folder.glob("*.json") for r in json.loads(f.read_text(encoding="utf-8")).get("gather", [])]
    grid = br.load("zone_grid.json")
    br.pick_swap(grid, br.load("node_spawns.json")["spawns"])
    out = spots(picks, br.ZoneMap(grid), {k for k in br.load("nodes.json") if not k.startswith("_")}, br.load("node_entries.json")["entries"])
    (ROOT / "routes" / "everloot_spots.json").write_text(json.dumps({
        "_about": "Herbs and ore players picked on WoW: Forever [zone, map x, map y, node]. Data from Everloot (https://everloot.app), "
                  "licensed under CC BY-SA 4.0 (https://creativecommons.org/licenses/by-sa/4.0/), and so is this file; changed: only "
                  "herbs and ore, spots closer than 12 yards merged. Made by tools/everloot_nodes.py.",
        "date": max((r["capturedAt"][:10] for r in picks), default=""), "spots": out}, separators=(",", ":"), ensure_ascii=False) + "\n", encoding="utf-8")
    print(f"{len(out)} spots in {len({s[0] for s in out})} zones, from {len(picks)} picks")


if __name__ == "__main__":
    if len(sys.argv) < 2:
        raise SystemExit(__doc__)
    folder = Path(sys.argv[1])
    folder.mkdir(parents=True, exist_ok=True)
    main(folder)
