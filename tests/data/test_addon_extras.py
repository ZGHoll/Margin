"""1.9 addon extras: Moving today / tooltip moves with each item's own swing, the item search's 10-day lines, names,
and the dungeon list, through to Prices.lua. Run with: python3 tests/data/test_addon_extras.py (from the repo root)."""
import json, pathlib, sys, tempfile
ROOT = pathlib.Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT))
sys.path.insert(0, str(ROOT / "addon"))
import update_data as u
import prices_lua

fails = 0
def check(name, ok, detail=None):
    global fails
    if not ok:
        fails += 1
        print("FAIL: " + name + ("" if detail is None else f"  ({detail})"))

# ---- the threshold: 2.5 x the median day-to-day change, at least 5%; 10% with under 5 changes
check("steady item: floor 5%", abs(u.move_threshold([100, 101, 100, 101, 100, 101, 100], 6) - 0.05) < 1e-9,
      u.move_threshold([100, 101, 100, 101, 100, 101, 100], 6))
swingy = [100, 120, 100, 120, 100, 120, 100, 120]
t = u.move_threshold(swingy, 7)
check("swingy item: 2.5x its swing", t > 0.4, t)
check("too little history: 10%", u.move_threshold([100, 100, 100], 2) == 0.10)
check("gaps (0) don't count as swings", u.move_threshold([100, 0, 100, 0, 100, 0, 100, 0], 7) == 0.10)

# ---- moves and history from the shards
tmp = pathlib.Path(tempfile.mkdtemp())
u.CACHE_DIR, u.SITE_DIR = tmp / "cache", tmp / "site"
u.PRICE_HISTORY_DIR = u.CACHE_DIR / "price_history"
u.PRICE_HISTORY_DIR.mkdir(parents=True)
(u.SITE_DIR / "history").mkdir(parents=True)
D = 20000
NOW = D * 86400 + 5000
def ser(prices, counts=None):   # ending today
    return [D - len(prices) + 1, list(prices), list(counts or [5] * len(prices))]
shards = {}
def put(item, house, s):
    shards.setdefault(item % u.PRICE_HISTORY_SHARDS, {"items": {}})["items"].setdefault(str(item), {})[house] = s
steady = [10000, 10100, 10000, 10100, 10000, 10100, 10000, 10100, 10000]
put(13468, "1:1", ser(steady + [9400]))          # Black Lotus: -6% on a steady item -> flagged (its swing is ~1%)
put(13468, "1:2", ser(steady + [9000], [9] * 10))  # cheaper at the other market today
put(14047, "1:1", ser([x * 100 for x in swingy] + [10000, 11500]))     # Runecloth: +15% on an item that swings 20% a day -> not flagged
put(2770, "1:1", ser([10000, 10000, 11200]))          # Copper Ore: +12% with little history -> flagged (10% default)
put(2771, "1:1", ser([10000, 10000, 10800]))          # Tin Ore: +8% with little history -> not flagged
put(2772, "1:1", ser([10000, 30000, 30000], [5, 5, 1]))   # one listed today: never flagged
put(2773, "1:1", ser([10000, 10000, 60000]))          # +500%: one odd listing, not a move
put(4000, "1:1", ser([0, 0, 50]))               # nothing yesterday: no move
put(4001, "1:1", ser([500, 500, 1500]))         # a 5s item tripling: too cheap to be news
for n, data in shards.items():
    u._save_atomic(u.PRICE_HISTORY_DIR / f"{n}.json", data)
normal = {"1:1": {13468: 1000, 14047: 110, 2770: 100, 2771: 100, 2772: 100, 2773: 100, 4000: 50, 4001: 500, 5000: 100, 5001: "100f", 5002: 100},
          "1:2": {13468: 950}}
put(5000, "1:1", ser([10000, 10000, 30000]))      # gear (class 4) tripling: not a move
put(5001, "1:1", ser([10000, 10000, 30000]))      # Fair price: not a move
put(5002, "1:1", ser([10000, 10000, 30000], [3, 3, 9]))   # 3 listed yesterday: not a move
for n, data in shards.items():
    u._save_atomic(u.PRICE_HISTORY_DIR / f"{n}.json", data)
classes = {"13468": 7, "14047": 7, "2770": 7, "2771": 7, "2772": 7, "2773": 7, "4000": 7, "4001": 7, "5000": 4, "5001": 7, "5002": 7}
order = {"1:1": [13468, 14047, 2770, 99999], "1:2": [13468]}
sales = {"hours": [24] * 7, "houses": {"1:1": {"13468": [40] * 7}}}
moves, hist, ids = u.addon_item_extras(normal, order, ["1:1", "1:2"], sales, now=NOW, classes=classes)
m = moves.get("1:1", "")
check("steady item's small move flagged", "13468:10000:9400" in m, m)
check("swingy item's usual move not flagged", "14047:" not in m, m)
check("little history: 12% flagged", "2770:10000:11200" in m, m)
check("little history: 8% not flagged", "2771:" not in m, m)
check("one listed: not flagged", "2772:" not in m, m)
check("odd +500% left out", "2773:" not in m, m)
check("gear isn't a move", "5000:" not in m, m)
check("under 20s isn't a move", "4001:" not in m, m)
check("a Fair price isn't a move", "5001:" not in m, m)
check("few listed yesterday isn't a move", "5002:" not in m, m)
check("biggest move first", m.split(",")[0].startswith("2770:"), m)
h = hist.get("1:1", "")
row = next((r for r in h.split(";") if r.startswith("13468:")), "")
parts = row.split(":")
check("hist row has 7 fields", len(parts) == 7, row)
check("sold a day", parts[1] == "40", parts)
check("listed here / everywhere", parts[2] == "5" and parts[3] == "14", parts)
check("cheapest market is the other (index 2) at 9000", parts[4] == "2" and parts[5] == "9000", parts)
check("10 days, today last", len(parts[6].split("/")) == 10 and parts[6].split("/")[-1] == "9400", parts[6])
check("unknown sales leave sold blank", any(r.startswith("14047::") for r in h.split(";")), h)
check("items with no history aren't in hist", "99999:" not in h)
check("ids cover moves and hist", {13468, 2770, 14047} <= ids, ids)

# the items that sell the most units get a line too, however cheap (12/19/2026: Runecloth had none)
put(2447, "1:1", ser([50] * 10))          # Peacebloom: under 1s, so it has no normal price
put(2589, "1:1", ser([300] * 10))
for n, data in shards.items():
    u._save_atomic(u.PRICE_HISTORY_DIR / f"{n}.json", data)
units = {"hours": [24] * 7, "houses": {"1:1": {"13468": [40] * 7, "2447": [9000] * 7, "2589": [50] * 7, "900~3": [99999] * 7, "2771": [0] * 7}}}
keep = u.ADDON_HIST_ITEMS, u.ADDON_HIST_SOLD
u.ADDON_HIST_ITEMS, u.ADDON_HIST_SOLD = 1, 2
_m, h2, ids2 = u.addon_item_extras(normal, order, ["1:1", "1:2"], units, now=NOW, classes=classes)
u.ADDON_HIST_ITEMS, u.ADDON_HIST_SOLD = keep
got = [r.split(":")[0] for r in h2["1:1"].split(";")]
check("busiest by gold, then best sellers, each once", got == ["13468", "2447", "2589"], got)
check("a best seller's sold a day", h2["1:1"].split(";")[1].startswith("2447:9000:"), h2["1:1"])
check("its name goes along", 2447 in ids2)
check("no sales known: as before", u.addon_item_extras(normal, order, ["1:1"], {}, now=NOW, classes=classes)[1]["1:1"].startswith("13468::"))

# ---- names and the Lua file
u.save_json(u.SITE_DIR / "history" / "names.json", {"items": {"990001": ["Test Lotus", 2], "990002": ["Odd | Ore", 1]}})
names = u.addon_names({13468, 990001, 990002, 990003})
check("names from the game scan", "13468^2^Black Lotus" in names, names)
check("names from history when the scan lacks one", "990001^2^Test Lotus" in names, names)
check("a | in a name can't break the list", "Odd / Ore" in names, names)
check("unnamed items left out", "990003" not in names, names)
lua = prices_lua.to_lua({"updated": "2026-12-18", "prices": {"1:1": {"2770": 100}}, "moves": moves, "hist": hist, "names": names,
                         "dungeons": {"1:1": [["BRS Lower", 1010000, 360000, 22, "55-60", 5, 1, [["Briarwood \"Reed\"", 140000]]]]}})
check("moves in Lua", '["1:1"] = "' + m + '"' in lua)
check("hist in Lua", 'hist = {' in lua and h[:20] in lua)
check("names in Lua", 'names = "' in lua and "Black Lotus" in lua)
check("dungeons in Lua, quotes escaped", '{"BRS Lower",1010000,360000,22,"55-60",5,1,{{"Briarwood \\"Reed\\"",140000}}}' in lua, lua[-400:])
plain = prices_lua.to_lua({"updated": "2026-12-18", "prices": {"1:1": {"2770": 100}}, "moves": moves, "names": names}, extras=False)
check("an addon without MarginItems.lua gets no extras", "moves" not in plain and "names" not in plain and plain.rstrip().endswith("}"))
check("this addon has MarginItems.lua", prices_lua.wants_extras() == (ROOT / "addon" / "MarginScanner" / "MarginItems.lua").exists())
bad = prices_lua.to_lua({"prices": {"1:1": {}}, "moves": {"1:1": '1:2:3",os.exit()--'}})
check("odd text in moves never reaches the file", "os.exit" not in bad)
try:
    import subprocess
    out = tmp / "Prices.lua"
    out.write_text(lua)
    r = subprocess.run(["texluac", "-p", str(out)], capture_output=True, text=True)
    check("Prices.lua parses", r.returncode == 0, r.stderr)
except FileNotFoundError:
    pass

# ---- 2.0's lists: the best crafts with their materials, and the best flips
two = prices_lua.to_lua({"prices": {"1:1": {}}, "best": {"1:1": {"craft": ["Bag", 5, "Tailoring", 260, 1, 9],
    "crafts": [["Say \"Hi\" Bag", 5, "Tailoring", 260, 1, 9, 10, 15, [[2, "Cloth", 3, 10]]]], "flips": [["Odd Potion", 7, 40, 1, 50, 100, 200, 9]]}}})
check("crafts in Lua, materials and quotes", 'crafts = {{"Say \\"Hi\\" Bag",5,"Tailoring",260,1,9,10,15,{{2,"Cloth",3,10}}}}' in two, two)
check("flips in Lua", 'flips = {{"Odd Potion",7,40,1,50,100,200,9}}' in two, two)

# ---- today's best keeps its dungeon list out of "best" but the file carries it
print("addon extras: " + ("all passed" if not fails else f"{fails} failed"))
sys.exit(1 if fails else 0)
