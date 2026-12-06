"""Route legs (Margin Tools 1.7.6): uploads carry legs players found slow or clear; the hourly update marks a leg
blocked once runs keep finding it slow, and rebuilds the routes so the loop goes round it.
Run with: python3 tests/data/test_route_legs.py (from the repo root)."""
import json, pathlib, shutil, sys, tempfile
ROOT = pathlib.Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT))
import update_data as u

fails = 0
def check(name, ok, detail=None):
    global fails
    if not ok:
        fails += 1
        print("FAIL: " + name + ("" if detail is None else f"  ({detail})"))

# a saved file (or a code turned into one) with legs
text = ('MarginScannerDB = {\n["gold"] = {\n["legs"] = {\n["1423-h,34.1,40.6,35.3,42.2"] = "2,0",\n'
        '["1423-h,1.0,2.0,3.0,4.0"] = "0,3",\n["junk"] = "1,1",\n},\n["nodes"] = {\n},\n},\n}\n')
scan = u.parse_scan_text(text)
check("legs read from a file", scan["legs"] == {"1423-h,34.1,40.6,35.3,42.2": [2, 0], "1423-h,1.0,2.0,3.0,4.0": [0, 3]}, scan["legs"])

routes = json.load(open(ROOT / "site" / "routes.json"))
w = [r for r in routes["routes"] if r["id"] == "1423-h"][0]["waypoints"]
a, b = w[10], w[11]
key = f"1423-h,{a[0]:.1f},{a[1]:.1f},{b[0]:.1f},{b[1]:.1f}"

tmp = pathlib.Path(tempfile.mkdtemp())
u.SITE_DIR = tmp
shutil.copy(ROOT / "site" / "routes.json", tmp / "routes.json")
# one player, one slow run: not enough
u.build_route_legs([{"key": "scan_1", "who": "p1", "legs": {key: [1, 0]}}], "now")
out = json.load(open(tmp / "blocked-legs.json"))
check("one slow run isn't enough", key not in out["legs"], out["legs"])
# two players' slow runs, one clear: blocked, and the route goes round it
scans = [{"key": "scan_1", "who": "p1", "legs": {key: [1, 0]}}, {"key": "scan_2", "who": "p2", "legs": {key: [1, 0]}},
         {"key": "scan_3", "who": "p3", "legs": {key: [0, 1]}}]
u.build_route_legs(scans, "now")
out = json.load(open(tmp / "blocked-legs.json"))
check("two slow, one clear: blocked", key in out["legs"] and out["reports"][key][:2] == [2, 1], out)
w2 = [r for r in json.load(open(tmp / "routes.json"))["routes"] if r["id"] == "1423-h"][0]["waypoints"]
adj = any({tuple(w2[i]), tuple(w2[(i + 1) % len(w2)])} == {tuple(a), tuple(b)} for i in range(len(w2)))
check("the route no longer takes that leg", not adj)
check("same points, only reordered", sorted(map(tuple, w2)) == sorted(map(tuple, w)))
# clear runs outweigh the slow ones: not blocked
scans.append({"key": "scan_4", "who": "p4", "legs": {key: [0, 3]}})
u.build_route_legs(scans, "now")
check("mostly clear: not blocked", key not in json.load(open(tmp / "blocked-legs.json"))["legs"])
# a player's newest upload replaces their older one (totals, not additions)
u.build_route_legs([{"key": "scan_1", "who": "p1", "legs": {key: [1, 0]}}, {"key": "scan_9", "who": "p1", "legs": {key: [1, 0]}}], "now")
check("newest upload per player", json.load(open(tmp / "blocked-legs.json"))["reports"][key][:2] == [1, 0])
check("the repo's routes.json untouched", json.load(open(ROOT / "site" / "routes.json")) == routes)

print(f"test_route_legs.py: {'all passed' if not fails else str(fails) + ' failed'}")
sys.exit(1 if fails else 0)
