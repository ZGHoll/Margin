"""
Herb and ore spots from captures of Blizzard's own Forever servers, collected by the ForeverCore project
(github.com/Karrz1/ForeverCore, GPL-2.0) -> routes/captured_spots.json. Only the files listed here: each says it was
made from packet captures. Its other files copy Wowhead or were placed by hand, and are never read.
(12/22/2026, Zach: as accurate as possible before uploads. How they were checked: HANDOFF.md, "Nodes".)

  python tools/forever_captures.py        reads the files from GitHub; nothing from the project is run
then: python routes/build_routes.py, and the tests.
"""
import json, re, sys, urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path[:0] = [str(ROOT / "routes")]
import build_routes as br

REPO, FOLDER = "Karrz1/ForeverCore", "sql/custom/world/"
FILES = [
    "2026_10_01_03_world_forever_sniff.sql",                          # Zephras Isle, beta
    "2026_10_03_00_world_forever_sniff_maps.sql",                     # the starter zones' new nodes, beta
    "2026_10_27_72_world_azeroth_objects_node_pools.sql",             # Sakhwoow/WoWForever's captures, beta
    "2026_11_10_60_world_forever_live_sniffs_1107_1110.sql",          # live from here on
    "2026_11_10_61_world_forever_live_sniff_1110b.sql",
    "2026_11_11_10_world_forever_live_sniff_zephras_1110c.sql",
    "2026_11_11_60_world_forever_live_sniff_teldrassil_1111.sql",
    "2026_11_11_62_world_forever_live_sniffs_zephras_1111.sql",
]
ISLAND = {2991: 2521}      # Zephras Isle is a world map of its own


def get(url):
    with urllib.request.urlopen(urllib.request.Request(url, headers={"User-Agent": "margin-routes"}), timeout=60) as r:
        return r.read().decode("utf-8", "replace")


def rows(sql):
    """Every row put into `gameobject`: (object id, map, x, y)"""
    sql = re.sub(r"(?m)^--.*$", "", sql)
    for m in re.finditer(r"(?:INSERT(?: IGNORE)?(?: INTO)?|REPLACE INTO)\s+`gameobject`\s*\(([^)]*)\)(.*?);\s*(?:\n|$)", sql, re.S | re.I):
        cols = [c.strip(" `\n") for c in m[1].split(",")]
        for r in re.finditer(r"\(((?:[^()']|'[^']*')*)\)|SELECT ([^()\n]*?)(?: FROM|\n| WHERE)", m[2]):
            values = [v.strip().strip("'") for v in re.findall(r"'[^']*'|[^,]+", r[1] or r[2] or "")]
            if len(values) < len(cols):
                continue
            d = dict(zip(cols, values))
            try:
                yield int(d["id"]), int(d["map"]), float(d["position_x"]), float(d["position_y"])
            except (KeyError, ValueError):
                pass


def main():
    sha = json.loads(get(f"https://api.github.com/repos/{REPO}/commits/forever"))["sha"]
    ids = {int(k): v for k, v in br.load("node_entries.json")["entries"].items()}
    grid = br.load("zone_grid.json")
    br.pick_swap(grid, br.load("node_spawns.json")["spawns"])
    zm = br.ZoneMap(grid)
    spots, kept = [], {}
    for name in FILES:
        n = 0
        for i, m, x, y in rows(get(f"https://raw.githubusercontent.com/{REPO}/{sha}/{FOLDER}{name}")):
            zone = ISLAND.get(m) or (zm.zone_of(m, x, y) if m in (0, 1) else 0)
            if i not in ids or not zone:
                continue
            u, v = zm.zone_pct(zone, x, y)
            at, near = zm.yards(zone, u, v), kept.setdefault((zone, ids[i]), br.Near())
            if 0 <= u <= 100 and 0 <= v <= 100 and not near.within(at, br.FOUND_SAME):
                near.add(at)
                spots.append([zone, u, v, ids[i]])
                n += 1
        print(f"  {name}: {n}")
        if not n:
            raise SystemExit("Nothing in that file: it was changed or moved. Nothing written.")
    (ROOT / "routes" / "captured_spots.json").write_text(json.dumps({
        "_about": "Herb and ore spots from captures of the Forever servers [zone, map x, map y, node]: ForeverCore "
                  "(https://github.com/Karrz1/ForeverCore) and the Azeroth project (https://github.com/Sakhwoow/WoWForever), GPL-2.0, "
                  "built on TrinityCore. Changed: only herbs and ore, spots closer than 12 yards merged. Made by tools/forever_captures.py.",
        "commit": sha, "spots": sorted(spots)}, separators=(",", ":")) + "\n", encoding="utf-8")
    print(f"{len(spots)} spots in {len({s[0] for s in spots})} zones")


if __name__ == "__main__":
    main()
