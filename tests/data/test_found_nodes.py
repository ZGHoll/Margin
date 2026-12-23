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
seen, captured, picked = br.load("seen_spots.json"), br.load("captured_spots.json"), br.load("everloot_spots.json")
open_spots = br.forever_spots
br.forever_spots = lambda: []     # only the uploads first
scans = [{"key": "scan_1", "who": "p1", "nodes": [[ZONE, *new, d, 1], [ZONE, *known[0], d, 1], [ZONE, 200, 5, d, 1], [ZONE, 5, 5, 0, 1],
                                                 [2482, 50, 50, d, 1]]},
         {"key": "scan_2", "who": "p2", "nodes": [[ZONE, new[0] + 0.1, new[1], d, 1]]}]
check("one new spot", u.build_found(scans, "now") == 1)
out = json.load(open(tmp / "found-nodes.json"))
check("the new one: once, no player, not the known one, not a zone without known spots", out == {"updated": "now", "spots": [[ZONE, *new, "Dreamfoil"]]}, out)
many = [[ZONE, a / 1, b / 1, d, 1] for a in range(0, 100, 2) for b in range(0, 100, 2)]
check("one player can't flood a zone", u.build_found([{"key": "s", "who": "p1", "nodes": many}], "now") == u.FOUND_PER_PLAYER)

# in the route: a dense patch of new spots changes that zone's route, and only that one
def routes(path):
    return {r["id"]: r for r in json.load(open(path))["routes"]}
br.SITE = tmp
(tmp / "found-nodes.json").write_text('{"spots": []}')
br.main(set(), stops=False)
before = routes(tmp / "routes.json")
step = 40 / zm.yards(ZONE, 1, 0)[0], 40 / zm.yards(ZONE, 0, 1)[1]
patch = [[ZONE, round(new[0] + i * step[0], 1), round(new[1] + j * step[1], 1), d, 1] for i in range(6) for j in range(6)]
u.build_route_legs([{"key": "scan_1", "who": "p1", "nodes": patch}], "now")
after = routes(tmp / "routes.json")
rid = f"{ZONE}-h"
check("the zone's route takes them in", after[rid] != before[rid])
check("and only that one", all(after[k] == before[k] for k in before if k != rid))
check("no player in either file", "p1" not in (tmp / "routes.json").read_text() + (tmp / "found-nodes.json").read_text())

# what Forever's open data knows, with no upload at all
br.forever_spots = open_spots
check("open spots: on the map, known nodes", len(seen["spots"]) > 3000 and len(captured["spots"]) > 700 and len(picked["spots"]) > 1500
      and all(z in zm.zones and 0 <= x <= 100 and 0 <= y <= 100 and n in nodes for z, x, y, n in br.forever_spots()))
check("herbs a node: 4 since the 12/17/2026 hotfix, not Black Lotus or the starter herbs", nodes["Dreamfoil"][3] == nodes["Peacebloom"][3] == 4
      and nodes["Black Lotus"][3] == nodes["Wilted Peacebloom"][3] == 1)
check("and credited", "CC BY 4.0" in seen["_about"] and "GPL-2.0" in captured["_about"] and "CC BY-SA 4.0" in picked["_about"])
check("nothing about a player in the picked spots", set(picked) == {"_about", "date", "spots"} and all(len(q) == 4 for q in picked["spots"]))
sys.path.insert(0, str(ROOT / "tools"))
import everloot_nodes as ev
pk = lambda x, i, name, zone=ZONE: {"mapId": zone, "x": x, "y": 50, "sourceObjectId": i, "sourceObjectName": name}
ivy = next(k for k, n in br.load("node_entries.json")["entries"].items() if n == "Dreamfoil")
got = ev.spots([pk(40, int(ivy), "Feuillerêve"), pk(40.01, int(ivy), "Dreamfoil"), pk(60, 1, "Old Chest"), {"sourceObjectId": int(ivy)}], zm, nodes, br.load("node_entries.json")["entries"])
check("Everloot: a French name counts by its id, the same spot once, chests and picks without a place don't", got == [[ZONE, 40, 50, "Dreamfoil"]], got)
check("they aren't counted as uploads", u.build_found([], "now") == 0)
br.main(set(), stops=False)
full = routes(tmp / "routes.json")
check("Zephras Isle and Riverglades get their herb and ore routes, Swamp of Sorrows its ore", {"2521-h", "2521-m", "2548-h", "2548-m", "1435-m"} <= set(full), set(full))
check("made of what grows there", "Copper Vein" in full["2521-m"]["mix"] and "Iron Deposit" in full["2548-m"]["mix"] and "Peacebloom" in full["2521-h"]["mix"], full["2548-m"]["mix"])
check("the starter zones' new nodes too", "Wilted Peacebloom" in full["1420-h"]["mix"] or "Stunted Silverleaf" in full["1420-h"]["mix"], full["1420-h"]["mix"])
check("the repo's routes have them", routes(ROOT / "site" / "routes.json").keys() == full.keys())
for text in ("not json", "[]", '{"spots": [[1]]}'):
    (tmp / "found-nodes.json").write_text(text)
    check("a broken file of finds counts as none", br.found_spots() == [], text)
u.build_mapping([], {}, "now")
needs = {z["id"]: z["needs"] for z in json.load(open(tmp / "mapping.json"))["zones"]}
check("zones with both routes need no mapping any more", 2521 not in needs and 2548 not in needs, set(needs))
check("Mount Hyjal's ore has its route now", "2482-m" in full and "Mining" not in needs.get(2482, {}), needs.get(2482))
check("Shen'dralas' herbs count towards its route, with nobody's upload", needs[2652]["Herbalism"]["spots"] >= 5 and needs[2652]["Herbalism"]["players"] == 0, needs[2652])

print(f"test_found_nodes.py: {'all passed' if not fails else str(fails) + ' failed'}")
sys.exit(1 if fails else 0)
