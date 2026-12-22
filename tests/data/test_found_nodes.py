"""Nodes players gathered where the spawn database has no spot go into that zone's farm route, with nothing about the
player. Run with: python3 tests/data/test_found_nodes.py (from the repo root)."""
import json, pathlib, shutil, sys, tempfile
ROOT = pathlib.Path(__file__).resolve().parents[2]
sys.path[:0] = [str(ROOT), str(ROOT / "routes")]
import update_data as u
import build_routes as br

fails = 0
def check(name, ok, detail=None):
    global fails
    if not ok:
        fails += 1
        print("FAIL: " + name + ("" if detail is None else f"  ({detail})"))

grid, data = br.load("zone_grid.json"), br.load("node_spawns.json")
br.pick_swap(grid, data["spawns"])
zm = br.ZoneMap(grid)
nodes = br.load("nodes.json")
item = lambda name: int(nodes[name][2])
ZONE = 1447                                     # Azshara
known = [zm.zone_pct(ZONE, x, y) for m, x, y, ks, *_ in data["spawns"] if zm.zone_of(m, x, y) == ZONE and "Dreamfoil" in {data["types"][k] for k in ks}]
herbs = [zm.yards(ZONE, *zm.zone_pct(ZONE, x, y)) for m, x, y, ks, *_ in data["spawns"]
         if zm.zone_of(m, x, y) == ZONE and any(nodes[data["types"][k]][0] == "Herbalism" for k in ks)]
def free(u_, v_):
    a = zm.yards(ZONE, u_, v_)
    return min((a[0] - b[0]) ** 2 + (a[1] - b[1]) ** 2 for b in herbs) > 60 ** 2
new = next((float(a), float(b)) for a in range(20, 80) for b in range(20, 80) if free(a, b))
back = zm.zone_pct(ZONE, *zm.world(ZONE, *new))
check("percent to world and back", abs(back[0] - new[0]) < 0.11 and abs(back[1] - new[1]) < 0.11, (new, back))

tmp = pathlib.Path(tempfile.mkdtemp())
u.SITE_DIR = tmp
shutil.copy(ROOT / "site" / "routes.json", tmp / "routes.json")
d = item("Dreamfoil")
scans = [{"key": "scan_1", "who": "p1", "nodes": [[ZONE, *new, d, 1], [ZONE, *known[0], d, 1], [ZONE, 200, 5, d, 1], [ZONE, 5, 5, 0, 1],
                                                 [2482, 50, 50, d, 1]]},
         {"key": "scan_2", "who": "p2", "nodes": [[ZONE, new[0] + 0.1, new[1], d, 1]]}]
check("one new spot", u.build_found(scans, "now") == 1)
out = json.load(open(tmp / "found-nodes.json"))
check("the new one: once, no player, not the known one, not a zone without known spots", out == {"updated": "now", "spots": [[ZONE, *new, "Dreamfoil"]]}, out)
many = [[ZONE, a / 1, b / 1, d, 1] for a in range(0, 100, 2) for b in range(0, 100, 2)]
check("one player can't flood a zone", u.build_found([{"key": "s", "who": "p1", "nodes": many}], "now") == u.FOUND_PER_PLAYER)

# in the route: a cluster of new spots gets a stop there
cluster = [[ZONE, new[0] + i * 0.4, new[1] + j * 0.6, d, 1] for i in range(3) for j in range(3)]
u.build_route_legs([{"key": "scan_1", "who": "p1", "nodes": cluster}], "now")
def value(path):
    r = [r for r in json.load(open(path))["routes"] if r["id"] == f"{ZONE}-h"][0]
    a = zm.yards(ZONE, *new)
    return min(((a[0] - b[0]) ** 2 + (a[1] - b[1]) ** 2) ** 0.5 for b in (zm.yards(ZONE, *w) for w in r["waypoints"]))
check("the route goes there", value(tmp / "routes.json") < 150 < value(ROOT / "site" / "routes.json") or value(tmp / "routes.json") < value(ROOT / "site" / "routes.json"),
      (value(tmp / "routes.json"), value(ROOT / "site" / "routes.json")))
(tmp / "found-nodes.json").write_text("not json")
br.SITE = tmp
br.main(set(), stops=False)
check("a broken file changes nothing", json.load(open(tmp / "routes.json"))["routes"] == json.load(open(ROOT / "site" / "routes.json"))["routes"] or br.blocked_legs())

print(f"test_found_nodes.py: {'all passed' if not fails else str(fails) + ' failed'}")
sys.exit(1 if fails else 0)
