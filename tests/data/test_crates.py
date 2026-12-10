"""Waylaid crates: data/crates.json is complete and build_crates prices buying and crafting (site/crates.json).
Run with: python3 tests/data/test_crates.py (from the repo root)."""
import json, pathlib, sys, tempfile
ROOT = pathlib.Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT))
import update_data as u

fails = 0
def check(name, ok, detail=None):
    global fails
    if not ok:
        fails += 1
        print("FAIL: " + name + ("" if detail is None else f"  ({detail})"))

src = json.load(open(ROOT / "data" / "crates.json"))
crates = src["crates"]
check("30 crates", len(crates) == 30, len(crates))
check("names unique", len({c["name"] for c in crates}) == 30)
favor = {"Apprentice": 5, "Journeyman": 10, "Expert": 15, "Artisan": 20}
for c in crates:
    want = favor[c["tier"]] * (2 if c["kind"] == "crafted" else 1)
    check(c["name"] + " favor", c["favor"] == want, c["favor"])
    check(c["name"] + " bundles have ids", all(isinstance(b[0], int) and b[0] > 0 and b[1] > 0 for b in c["bundles"]))

u.SITE_DIR = pathlib.Path(tempfile.mkdtemp())
ore, bar = 2770, 2840   # Copper Ore, Copper Bar
listings = {"2:1": [(1, ore, 20, 20 * 500, ""), (2, ore, 5, 5 * 900, ""), (3, bar, 10, 10 * 3000, "")]}
gather = {"smelting": [{"out": bar, "qty": 1, "reagents": [{"id": ore, "qty": 1}]}]}
u.build_crates(listings, [], gather, {}, "now")
out = json.load(open(u.SITE_DIR / "crates.json"))
names = [c["name"] for c in out["crates"]]
ingots = out["houses"]["2:1"][names.index("Apprentice Ingots")]
check("bars bought: 20 at the market price", ingots[0][0] == 20 * 3000, ingots[0])
check("bars crafted from ore: 20 x 500", ingots[0][1] == 20 * 500, ingots[0])
check("units listed counted", ingots[0][2] == 10, ingots[0])
check("unlisted bundle has no price", ingots[1] == [None, None, 0], ingots[1])
ore_row = out["houses"]["2:1"][names.index("Apprentice Ore")]
check("ore bought", ore_row[0][0] == 20 * 500 and ore_row[0][2] == 25, ore_row[0])

# Market movers and out of stock (flips.json "movers")
import time
now = int(time.time())
old = now - 5 * 86400
known = {"1:113:100": [10000, 30, old, 6, now], "1:113:200": [10000, 30, old, 6, now], "1:113:300": [50000, 30, old, 8, now - 3600],
         "1:113:400": [10000, 30, old, 6, now], "1:113:500~b1": [10000, 30, old, 6, now], "1:113:600": [1000, 30, old, 6, now],
         "1:113:700": [10000, 30, old, 6, now - 5 * 86400], "1:113:800": [10000, 5, old, 6, now]}
snap = {"1:113": {100: (20000, 4), 200: (5000, 3), 400: (11000, 5), 600: (5000, 4), 800: (30000, 5)}}
m = u.market_movers(snap, known, {"100": [1, 2, "A"]}, now, 2)["1:113"]
check("price up 100%", m["up"] == [[100, 10000, 20000, 4]], m["up"])
check("price down 50%", m["down"] == [[200, 10000, 5000, 3]], m["down"])
check("out of stock: recently seen only", m["out"] == [[300, 50000, 8]], m["out"])

# one odd listing (over +400% or under -95%) isn't a move, and doesn't push believable moves out of the top 20
known2 = {"1:113:%d" % i: [10000, 30, old, 6, now] for i in range(1, 31)}
known2["1:113:99"] = [10000, 30, old, 6, now]
snap2 = {"1:113": dict([(i, (10000 * 60, 3)) for i in range(1, 31)] + [(99, (25000, 4))])}
m2 = u.market_movers(snap2, known2, {}, now, 2)["1:113"]
check("odd listings dropped, believable up kept", m2["up"] == [[99, 10000, 25000, 4]], m2["up"])
snap3 = {"1:113": {1: (400, 3), 2: (3000, 3)}}
m3 = u.market_movers(snap3, known2, {}, now, 2)["1:113"]
check("-96% dropped, -70% kept", m3["down"] == [[2, 10000, 3000, 3]], m3["down"])

print("crates tests: " + ("all passed" if not fails else f"{fails} failed"))
sys.exit(1 if fails else 0)
