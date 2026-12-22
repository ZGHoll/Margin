"""Zones players are mapping (build_mapping): Zephras Isle counts (12/22/2026: its nodes were thrown away, Margin didn't
know the zone), under both of the game's map numbers; 40 spots make a route."""
import json, shutil, sys, tempfile
from pathlib import Path
ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT))
import update_data as u
n = [0, 0]
def ok(name, good, got=""):
    n[0 if good else 1] += 1
    print(("ok: " if good else "FAIL: ") + name + ("" if good else f"  ({got})"))
tmp = Path(tempfile.mkdtemp())
# as if nothing was known of the island yet: its routes come from Forever's open data (tests/data/test_found_nodes.py)
routes = json.loads((ROOT / "site" / "routes.json").read_text(encoding="utf-8"))
routes["routes"] = [r for r in routes["routes"] if r["zone_id"] != 2521]
(tmp / "routes.json").write_text(json.dumps(routes), encoding="utf-8")
sys.path.insert(0, str(ROOT / "routes"))
import build_routes
build_routes.forever_spots = lambda: []
u.SITE_DIR = tmp
read = lambda f: json.loads((tmp / f).read_text(encoding="utf-8"))
HERB, ORE = 13463, 10620   # Dreamfoil, Thorium Ore
spot = lambda m, i, item: [m, 10 + (i % 8) * 9, 10 + (i // 8) * 9, item, 0]
def run(scans):
    u.build_mapping(scans, {}, "2026-12-22T00:00:00Z")
    return {z["id"]: z for z in read("mapping.json")["zones"]}, read("community-routes.json")
z, c = run([])
ok("Zephras Isle is on the list, as a new zone", z.get(2521, {}).get("name") == "Zephras Isle" and z[2521]["new"] and set(z[2521]["needs"]) == {"Herbalism", "Mining"}, z.get(2521))
z, c = run([{"who": "a", "key": "1", "nodes": [spot(2521, i, HERB) for i in range(10)]},
            {"who": "b", "key": "2", "nodes": [spot(2665, i, HERB) for i in range(5, 12)] + [spot(2665, 1, ORE)]}])
h = z[2521]["needs"]
ok("nodes there count, under both map numbers, the same spot once", h["Herbalism"] == {"spots": 12, "players": 2} and h["Mining"]["spots"] == 1, h)
ok("not enough for a route yet", c["routes"] == [])
z, c = run([{"who": "a", "key": "1", "nodes": [spot(2521, i, HERB) for i in range(48)]}])
r = c["routes"][0] if c["routes"] else {}
ok("40 spots make its route, inside the zone", r.get("id") == "2521-h" and r["zone"] == "Zephras Isle" and r["loop_minutes"] > 0
   and all(9 <= p[0] <= 74 and 9 <= p[1] <= 56 for p in r["waypoints"]), str(r)[:200])
ok("and it says so", z[2521]["needs"]["Herbalism"].get("route") == "2521-h")
shutil.rmtree(tmp)
print(f"mapping: {n[0]} passed, {n[1]} failed")
sys.exit(1 if n[1] else 0)
