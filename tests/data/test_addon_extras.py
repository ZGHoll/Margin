"""1.9 addon extras: Moving today / tooltip moves with each item's own swing, the item search's 10-day lines, names,
and the dungeon list, through to Prices.lua. Run with: python3 tests/data/test_addon_extras.py (from the repo root)."""
import json, pathlib, re, sys, tempfile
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
check("busiest by gold, best sellers, then the moves, each once", got == ["13468", "2447", "2589", "2770"], got)
check("a best seller's sold a day", h2["1:1"].split(";")[1].startswith("2447:9000:"), h2["1:1"])
check("its name goes along", 2447 in ids2)
check("no sales known: as before", u.addon_item_extras(normal, order, ["1:1"], {}, now=NOW, classes=classes)[1]["1:1"].startswith("13468::"))

# every item in moves, flips and crafts has a line too, on top of those (12/21/2026, for 2.0)
put(6000, "1:1", ser([700, 800]))            # a flip with two days of history
put(6001, "1:1", ser([900] * 10))            # a craft
put(6002, "1:1", ser([900] * 10))            # a flip of "... of the Eagle": the history is of the plain item
put(6003, "1:2", ser([900] * 10))            # a craft only ever listed at the other market
put(6004, "1:1", [D - 25, [900] * 5, [5] * 5])   # last listed three weeks ago
for n, data in shards.items():
    u._save_atomic(u.PRICE_HISTORY_DIR / f"{n}.json", data)
def flip(i): return ["F", 1, 30, 1, i, 1, 2, 9, 1, 1]
def craft(i): return ["C", 1, "Tailoring", 1, 1, i, 1, 2, [], 5]
today_best = {"1:1": {"flips": [flip(i) for i in (6000, 6002, 13468, 0, 6004)], "crafts": [craft(i) for i in (6001, 6003, 6001, 0, 88888)]},
              "1:2": {"dungeon": ["D", 1, 5, ""]}, "1:3": {}}
picked = u.addon_pick_ids(today_best, {"1:1:6002", "1:2:6000"})
check("picked: flips and crafts once each, no id 0, no random-suffix flip", picked == {"1:1": [6000, 13468, 6004, 6001, 6003, 88888], "1:2": [], "1:3": []}, picked)
check("picked: nothing without best.json", u.addon_pick_ids({}) == {} and u.addon_pick_ids(None) == {})
u.ADDON_HIST_ITEMS, u.ADDON_HIST_SOLD = 1, 1
m3, h3, ids3 = u.addon_item_extras(normal, order, ["1:1", "1:2"], units, now=NOW, classes=classes, picked=picked)
m4, h4, _i = u.addon_item_extras(normal, order, ["1:1", "1:2"], units, now=NOW, classes=classes)
u.ADDON_HIST_ITEMS, u.ADDON_HIST_SOLD = keep
got = [r.split(":")[0] for r in h3["1:1"].split(";")]
check("busiest, best seller, moves, flips, crafts; none twice, none without data", got == ["13468", "2447", "2770", "6000", "6001"], got)
check("moves don't change with it; every move has a line", m3 == m4 and {c.split(":")[0] for c in m3["1:1"].split(",")} <= set(got), m3)
check("no picks: the moves still get theirs", [r.split(":")[0] for r in h4["1:1"].split(";")] == got[:3], h4)
check("two days of history: the days before are 0", "6000::5:5:1:800:0/0/0/0/0/0/0/0/700/800" in h3["1:1"].split(";"), h3["1:1"])
check("every row reads as the addon reads it", all(re.fullmatch(r"\d+:\d*:\d+:\d+:\d*:\d*:[\d/]+", r) for t in h3.values() for r in t.split(";")), h3)
check("their names go along", {6000, 6001} <= ids3 and not {6002, 6003, 6004, 88888} & ids3, ids3)
check("a market with no picks keeps its rows", h3["1:2"] == h4["1:2"], h3.get("1:2"))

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
two = {"prices": {"1:1": {}}, "best": {"1:1": {"craft": ["Bag", 5, "Tailoring", 260, 1, 9],
    "crafts": [["Say \"Hi\" Bag", 5, "Tailoring", 260, 1, 9, 10, 15, [[2, "Cloth", 3, 10]], 1234]],
    "flip": ["Odd Potion", 7, 40, 1, 50, 100, 200, 9, 3, 300], "flips": [["Odd Potion", 7, 40, 1, 50, 100, 200, 9, 3, 300]]}}}
two, two_old = prices_lua.to_lua(two), prices_lua.to_lua(two, extras=False)
check("crafts in Lua, materials and quotes", 'crafts = {{"Say \\"Hi\\" Bag",5,"Tailoring",260,1,9,10,15,{{2,"Cloth",3,10}},1234}}' in two, two)
check("flips in Lua", 'flips = {{"Odd Potion",7,40,1,50,100,200,9,3,300}}' in two, two)
check("the headline flip in full", 'flip = { "Odd Potion", 7, 40, 1, 50, 100, 200, 9, 3, 300 }' in two, two)
check("1.8's rows stay as they were", 'flip = { "Odd Potion", 7, 40, 1, 50 }' in two_old and 'flips = {{"Odd Potion",7,40,1,50,100,200,9}}' in two_old
      and '{{2,"Cloth",3,10}}}}' in two_old, two_old)
check("a market with no picks at all", '["1:9"] = {  },' in prices_lua.to_lua({"prices": {"1:9": {}}, "best": {"1:9": {}}}, extras=False))

# ---- today's best keeps its dungeon list out of "best" but the file carries it

# ---- raid consumables for 2.0's Raid page (12/21/2026)
for text, want in {
        "Increases the player's maximum health by 1,200.": "1,200 health",
        "Increase your Strength by 25 and chance to critically hit by 2%.": "25 Strength, 2% crit",
        "Increases Agility by 25 and chance to get a critical hit by 2%.": "25 Agility, 2% crit",
        "Increase your Strength and Agility by 18.": "18 Strength and Agility",
        "Increases your melee attack power by 35 and size.": "35 attack power",
        "Increases spell shadow damage by up to 40.": "40 shadow damage",
        "Regenerate 20 mana every 5 sec.": "20 mana every 5 sec",
        "Regenerate 12 mana per 5 sec.": "12 mana every 5 sec",
        "Gain 400 Maximum Health and 500 Armor.": "400 health, 500 armor",
        "Gain 25 Agility and Intellect.": "25 Agility and Intellect",
        "Well Fed: 44 Healing Power.": "44 Healing Power",
        "Increases Rage by 45 to 75 and increases Strength by 60.": "45 to 75 Rage, 60 Strength",
        "Restores 900 to 1,500 mana at the cost of 600 to 1,000 life.": "900 to 1,500 mana, costs 600 to 1,000 life",
        "Absorbs 1,950 to 3,250 fire damage.": "absorbs 1,950 to 3,250 fire damage",
        "While applied to target weapon it restores 15 mana to the caster every 5 seconds and increases the effect of healing spells by up to 30.": "15 mana every 5 sec, 30 healing",
        "While applied to target weapon it increases spell damage and healing by up to 36 and increases Spell Critical chance by 1%.": "36 spell damage and healing, 1% spell crit",
        "Turns you into a sheep for 5 sec.": "Turns you into a sheep for 5 sec", "": ""}.items():
    check(f"raid effect: {text[:40]}", u.raid_short(text).lower() == want.lower(), u.raid_short(text))
(u.SITE_DIR / "raid.json").unlink(missing_ok=True)
check("no raid file: nothing in the price file", u.addon_raid() is None and "raid =" not in prices_lua.to_lua({"prices": {}, "raid": u.addon_raid()}))
u._save_atomic(u.SITE_DIR / "raid.json", {"hours": 4, "items": {
    "13444": ["Major \"Mana\" Potion", 1, "Restores 1,350 to 2,250 mana.", None, "potion", 0], "13443": ["Superior Mana Potion", 1, "Restores 900 to 1,500 mana.", None, "potion", 0],
    "7": ["Tea", 1, "Well Fed: 20 Agility.", 0.5, "food", 0], "12662": ["Demonic Rune", 2, "", None, "rune", 1]},
    "specs": [{"class": "Priest", "spec": "Holy", "role": "Healer", "items": [[13444, 10, 1], [7, 0, 2], [12662, 6, 1]]}, {"class": "Mage", "spec": "Frost", "role": "", "items": []}],
    "subs": {"13444": [13443]}, "houses": {"1:113": {"13444": [12599, 228], "7": [0, 0]}}})
r = u.addon_raid()
check("raid: a spec with no items is left out; an item nobody lists has no price", len(r["specs"]) == 1 and r["prices"] == {"1:113": "13444:12599"}, r)
lua = prices_lua.to_lua({"prices": {}, "raid": r})
check("raid: written to Prices.lua", '[13444] = { "Major \\"Mana\\" Potion", 1, "1,350 to 2,250 mana", 0, "potion", 0 },' in lua and "[7] = { \"Tea\", 1, \"20 Agility\", 0.5," in lua
      and '{ "Priest", "Holy", "Healer", {{13444,10,1},{7,0,2},{12662,6,1}} },' in lua and "subs = {[13444]={13443}}" in lua and '["1:113"] = "13444:12599",' in lua, lua[-900:])
r["prices"]["1:114"] = 'os.exit()'
made = u.raid_recipes({"13444": 1, "7": 1, "8": 1}, [
    {"item_id": 13444, "qty": 1.0, "reagents": [{"id": 13463, "qty": 2}, {"id": 13467, "qty": 1}, {"id": 8925, "qty": 1}]},
    {"item_id": 7, "qty": 2, "reagents": [{"id": 1, "qty": 5}, {"id": 2, "qty": 1}]}, {"item_id": 7, "qty": 1, "reagents": [{"id": 3, "qty": 4}]},
    {"item_id": 99, "qty": 1, "reagents": [{"id": 1, "qty": 1}]}, {"item_id": None, "reagents": [{"id": 1, "qty": 1}]}, {"item_id": 8, "reagents": []}])
check("raid recipes: only the page's own items, the shortest of two, none without materials", made == {"13444": "1:13463*2+13467*1+8925*1", "7": "1:3*4"}, made)
lua = prices_lua.to_lua({"prices": {}, "raid": {**r, "recipes": {**made, "8": "1:2*3}, os.exit()"}}})
check("raid recipes: in Prices.lua, a bad one left out", 'recipes = {[7]="1:3*4",[13444]="1:13463*2+13467*1+8925*1"},' in lua and "os.exit" not in lua, lua[lua.find("recipes"):][:120])
check("no recipes handed over: an empty list, never an error", u.addon_raid()["recipes"] == {})
check("raid: a bad price line is left out", "os.exit" not in prices_lua.to_lua({"prices": {}, "raid": r}))
check("raid: 1.8's file doesn't carry it", "raid =" not in prices_lua.to_lua({"prices": {}, "raid": r}, extras=False))
# what vendors stock (12/22/2026): Forever's price over the file's; nothing a vendor doesn't sell
u.ADDON_VENDOR = {2880: 90, 765: 40}
st = u.addon_stock()
check("stock: Forever's own price wins, the file's fills in", st[2880] == 90 and st[3371] == 4, (st.get(2880), st.get(3371)))
check("stock: a purchase price alone isn't stock (Silverleaf), nor Red Dye", 765 not in st and 2604 not in st)
check("stock: written to Prices.lua", ",2880:90," in prices_lua.to_lua({"prices": {}, "stock": st}) and "stock =" not in prices_lua.to_lua({"prices": {}}))
# the price right now for the tooltip (12/28/2026): only items with a normal price, in the normal prices' own order
cells = prices_lua.to_lua({"updated": "2026-12-29T01:20:06Z", "prices": {}, "normal": {"1:113": {"2770": "20f", "765": 9, "10620": 1638}},
                           "now": {"1:113": {"10620": 1455, "2770": 24, "99": 5}}})
check("now: same order as normal, a gap where none is listed", '["1:113"] = "765:9,2770:20f,10620:1638",' in cells and '["1:113"] = ",24,1455,",' in cells, cells[cells.find("now ="):][:80])
check("now: when, as Unix time", "  time = 1798507206," in cells, cells[cells.find("time ="):][:30])
old = prices_lua.to_lua({"updated": "2026-12-29", "prices": {}})
check("now: only a date, no time written", "time =" not in old and "now = {" in old)
_snap = u.market_snapshot
u.market_snapshot = lambda rows, by_version=False: {10620: (1455.4, 30), 5: (7, 2)}
got = u.addon_now({"1:113": {"10620": 1638, "2770": 20}}, {"1:113": [1]})
u.market_snapshot = _snap
check("now: priced items that are listed, nothing else", got == {"1:113": {"10620": 1455}}, got)
# the cheapest one listed, for the addon's own look at the auction house (12/28/2026)
low = u.addon_low({"1:113": {"10620": 1455, "2770": 24}}, {"1:113": [(1, 10620, 5, 6500), (2, 10620, 1, 1400), (3, 2770, 20, 480), (4, 99, 1, 5), (5, 10620, 1, 0)]})
check("low: the cheapest per item, only priced ones, no bids", low == {"1:113": {"10620": 1300, "2770": 24}}, low)
import prices_lua
cells = prices_lua.to_lua({"updated": "2026-12-28", "houses": [], "prices": {}, "normal": {"1:113": {"10620": 1638, "2770": 20, "765": 9}},
                           "now": {"1:113": {"10620": 1455, "2770": 24}}, "low": low}, True)
row = cells[cells.find("  low = {"):].split('"')[3]
check("low: a letter an item in the same order, a dot when unknown", len(row) == 3 and row[0] == "." and row[1] == "0" and row[2] == "3", row)
back = 1455 / 1.035 ** prices_lua.LETTERS.index(row[2])
check("low: back within 2%", abs(back / 1300 - 1) < 0.02, back)
check("low: never off the scale", prices_lua._step(1, 10 ** 9) == "_" and prices_lua._step(10, 5) == "0")
# gear that comes in versions ("of the Bear", 12/29/2026): a price a version, by every other item's rule
_t = 1798507206
_old, _new = _t - 9 * 86400, _t - 86400
mk = {"1:113:15210~b12722": [105000.4, 200, _old, 2.4, _t], "1:113:15210~b12739": [80000, 200, _old, 2.0, _t],
      "1:113:15210~b12700": [80000, 200, _old, 1.9, _t],        # one at a time: no price
      "1:113:15210~b12701": [80000, 23, _old, 3, _t], "1:113:15210~b12702": [80000, 50, _new, 3, _t],   # not seen long enough
      "1:113:15211~b12722": [900, 200, _old, 9, _t],            # under 10 silver
      "1:113:15212~b12722": [11000, 200, _old, 9, _t],          # a vendor pays 1g
      "1:113:15210~b1.2": [80000, 200, _old, 9, _t], "1:113:15210~r5": [80000, 200, _old, 9, _t],       # another kind of version
      "1:113:2770": [20, 200, _old, 9, _t], "1:999:15210~b12722": [80000, 200, _old, 9, _t]}            # no version; not a house of ours
rows = [(1, 15210, 1, 60000, "b12722"), (2, 15210, 1, 99000, "b12722"), (3, 15210, 1, 5, ""), (4, 2770, 20, 480, "")]
ver = u.addon_versions(mk, {"1:113": rows}, {"1:113": {}}, {"15212": [10000, 2, "x", 0]}, _t)
check("versions: only those that earn a price", ver == {"1:113": {"15210~12722": [105000, 60000], "15210~12739": [80000, 0]}}, ver)
_most, u.VERSION_MOST = u.VERSION_MOST, 1
check("versions: the most gold first when there are too many", list(u.addon_versions(mk, {}, {"1:113": {}}, {}, _t)["1:113"]) == ["15210~12722"])
u.VERSION_MOST = _most
cells = prices_lua.to_lua({"prices": {}, "versions": {"1:113": {**ver["1:113"], "99~12739": [150, 100]}, "1:111": {"15210~12722": [10 ** 9, 1]}}}, True)
check("versions: the list of kinds, each once", '  versionIds = "12722,12739",' in cells, cells[cells.find("versionIds"):][:60])
row = cells[cells.find("  versions = {"):].split('"')
us, high = row[7], row[3]   # Horde PvP's, and the other house's
L = prices_lua.LETTERS
back = lambda two: 100 * 2.718281828459045 ** (0.004 * (L.index(two[0]) * 64 + L.index(two[1])))
check("versions: item, then six letters a version", us[:3] == "99:" and us[9:16] == ";15210:" and len(us) == 16 + 12, us)
one = us[16:22]
check("versions: which kind, usual, now", one[:2] == "00" and abs(back(one[2:4]) / 105000 - 1) < 0.0021 and abs(back(one[4:]) / 60000 - 1) < 0.0021, one)
check("versions: none listed now", us[22:24] == "01" and us[26:28] == "..", us)
check("versions: never off the scale", high[:8] == "15210:00" and len(high) == 12 and back(high[8:10]) > 10 ** 9 * 0.9 and high[10:] == "00", high)
check("versions: an older addon's file doesn't carry it, nor one without any", "versionIds" not in prices_lua.to_lua({"prices": {}, "versions": ver}, extras=False) and "versionIds" not in prices_lua.to_lua({"prices": {}}))
print("addon extras: " + ("all passed" if not fails else f"{fails} failed"))
sys.exit(1 if fails else 0)
