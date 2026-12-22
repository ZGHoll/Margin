"""The planner goes round mountains, and the addon's stops, Short loops and mountain map come out right."""
import json
import math
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent.parent
sys.path[:0] = [str(ROOT / "routes"), str(ROOT / "addon")]
import build_routes as br
import routes_lua

bad = 0


def check(name, ok):
    global bad
    print(("ok   " if ok else "FAIL ") + name)
    bad += not ok


# a ridge down the middle, open at the bottom
r = br.Ridges()
r.cols, r.rows = 10, 10
r.zones = {1: [[1 if x == 5 and y < 8 else 0 for x in range(10)] for y in range(10)]}
check("open ground costs what it is", r.factor(1, (10, 10), (40, 10)) == 1)
check("a ridge costs more", r.factor(1, (45, 20), (65, 20)) > 2)
check("round the end of it is free", r.factor(1, (45, 95), (65, 95)) == 1)
check("a zone without a map: no change", r.factor(2, (45, 20), (65, 20)) == 1)
check("a leg off the map's edge doesn't fail", r.factor(1, (100, 100), (0, 0)) >= 1)

# two pockets far apart: the Short loop stays in one
pts = [(x * 150 + off, y * 150, [0], 0.5) for off in (0, 9000) for x in range(8) for y in range(5)]
s = br.build_stops(pts, "Herbalism")
xs = [s["stops"][i][0] for i in s["short"]]
check("Short stays in one pocket", max(xs) - min(xs) < 2000)
check("Short is short", br.SHORT_MINUTES["Herbalism"][0] <= s["short_minutes"] <= br.SHORT_MINUTES["Herbalism"][1])
check("Short finds more an hour", s["short_per_hour"] > s["per_hour"])
check("every Short stop once", len(set(s["short"])) == len(s["short"]))
check("too few spots: no loop", br.build_stops(pts[:3], "Mining") is None)
tiny = br.build_stops(pts[:12], "Herbalism")
check("a zone already short has only its one loop", tiny and "short" not in tiny)

# the real files
stops = json.loads((ROOT / "routes" / "stops.json").read_text(encoding="utf-8"))["routes"]
routes = json.loads((ROOT / "site" / "routes.json").read_text(encoding="utf-8"))
check("every route has its stops", {x["id"] for x in routes["routes"]} == set(stops))
check("no Short loop much worse than Full", all(v.get("short_per_hour", 9e9) >= 0.85 * v["per_hour"] for v in stops.values()))
check("Short loops keep to their length", all(8 <= v.get("short_minutes", 10) <= 20 for v in stops.values()))
check("every stop has something growing", all(q[2] and -1 <= q[0] <= 101 and -1 <= q[1] <= 101 for v in stops.values() for q in v["stops"]))

text, count = routes_lua.to_lua(routes, stops)
old, _ = routes_lua.to_lua(routes)
def pts(t):
    return [x.split("pts = ")[1] for x in t.splitlines() if x.startswith("  { id")]


check("older addons get the same points as before", len(pts(text)) == count == 73 and pts(text) == pts(old))
with tempfile.TemporaryDirectory() as d:
    (Path(d) / "r.lua").write_text(text + '''
for _, r in ipairs(MarginRoutes) do
  local n, kinds = 0, {}
  for k in r.ks:gmatch("%d+") do kinds[#kinds + 1] = MarginRouteNodes[tonumber(k)] end
  for part in r.st:gmatch("[^;]+") do
    n = n + 1
    assert(part:match("^[%d.]+,[%d.]+%l"), part)
    for l in part:gmatch("%l") do assert(kinds[l:byte() - 96], r.id .. l) end
  end
  for i in (r.sh or ""):gmatch("%d+") do assert(tonumber(i) >= 1 and tonumber(i) <= n, r.id) end
end
assert(#MarginRouteItems == #MarginRouteNodes)
local z = 0
for _, t in pairs(MarginRouteRidges) do z = z + 1; assert(#t == 15 * 39 and not t:find("%X")) end
print(z)
''', encoding="utf-8")
    p = subprocess.run(["lua", str(Path(d) / "r.lua")], capture_output=True, text=True)
check("the addon's file loads and adds up " + p.stderr[:200], p.returncode == 0 and p.stdout.strip() == "38")
sys.exit(1 if bad else 0)
