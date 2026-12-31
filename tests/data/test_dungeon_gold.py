"""A dungeon's gold and time come from the same clears (12/30/2026, Zach: "Strat live pulling 92 an hour seems off"): what groups
brought home once there are enough of them, else the drop table's full clear in its own time, brought down by how far it is off.
Run with: python3 tests/data/test_dungeon_gold.py (from the repo root)."""
import json, pathlib, sys, tempfile
ROOT = pathlib.Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT))
import update_data as u

fails = 0
def check(what, ok, extra=""):
    global fails
    if not ok:
        fails += 1
        print("FAIL " + what, extra)

# one dungeon's numbers from its runs
price = lambda i: {"1": (100, True), "2": (10, False), "9": (1000000, True)}[i]
run = lambda money=0, **items: {"money": money, "items": {k[1:]: v for k, v in items.items()}}
n = u.group_numbers({"a": [run(500, i1=10, i2=5), run(500, i1=10, i2=5)], "b": [run(550, i1=20, i2=0)]}, 5, price)
check("what one brings home, times the group: a 1550, b 2550", n[0] == 2050 * 5, n)
check("the parts add up", abs(sum(n[1:4]) - n[0]) <= 3 and n[1] > n[3] > n[2], n)
check("the drops, for the whole group, each player the same", n[4][0] == [1, 75.0, 7500], n[4])
n = u.group_numbers({"a": [run(1000)] * 5 + [run(1000, i9=1)], "b": [run(1000)] * 6}, 5, price)
check("one lucky epic counts as four runs", n[0] == int((1000 + (5000 + 4000) / 6) / 2 * 5), n)
check("and isn't listed as what the dungeon drops", n[4] == [], n[4])
n = u.group_numbers({"a": [run(100)] * 40, "b": [run(300)], "c": [run(200)]}, 5, price)
check("one player running it all day doesn't set it", n[0] == 200 * 5, n)
check("runs with nothing in them: no error", u.group_numbers({"a": [run()], "b": [run(), run()]}, 5, price)[0] == 0)

# all the way: uploads, then the site's file
tmp = pathlib.Path(tempfile.mkdtemp())
u.SITE_DIR = u.CACHE_DIR = tmp
u.build_leaderboards = lambda *a, **k: None
LIVE = ["The Unforgiven", "Hearthsinger Forresten", "Malor the Zealous", "Cannon Master Willey", "Archivist Galford"]
clear = lambda start, mins, size=5, b=LIVE, i="Stratholme", id=329, cloth=30: {"i": i, "id": id, "start": start, "secs": mins * 60, "clear": mins * 60, "size": size, "money": 30000, "b": b, "items": {"14047": cloth}}
RUNECLOTH = [[k, 14047, 20, 10000, 3, 0] for k in range(1, 9)]   # 5 silver each
def build(*scans):
    u.REAL_DUNGEON_MINUTES.clear()
    u.build_verified([{"who": w, "key": w, "runs": runs} for w, runs in scans], "now")
    u.build_dungeons({"1:113": RUNECLOTH, "1:116": []}, {"default_house": 113}, "now")
    d = json.loads((tmp / "dungeons.json").read_text(encoding="utf-8"))
    return {m["name"]: (m, d["houses"]["1:113"][k], d["houses"]["1:116"][k]) for k, m in enumerate(d["dungeons"])}
none = build(("a", [clear(1, 30), clear(2, 32)]))
m, table, _ = none["Stratholme: Live"]
check("two clears by one player: the table, in the time all its mobs take", m["real"] is False and m["minutes"] > 60 and table[0] > 10 * 10000, (m, table))
few = build(("a", [clear(1, 30), clear(2, 32), clear(9, 12, size=1, cloth=500)]), ("b", [clear(3, 40)]))
m, row, empty = few["Stratholme: Live"]
each = row[0] / 5
check("three by two: their time and their gold", m["real"] is True and m["minutes"] == 36 and 30000 < each < 30000 + 30 * 500, (m, row))
check("the coins and the cloth", abs(row[3] - 150000) < 5 and row[4][0][:2] == [14047, 150.0], row)
check("at a house with nothing listed: coins and vendors", empty[3] >= 150000 and empty[1] == 0 and empty[2] > 0, empty)
check("every number is a whole one the site can read", all(isinstance(x, int) for x in row[:4]))
check("one real dungeon says nothing about the others", few["Scholomance"][1] == none["Scholomance"][1])
UND = ["Baroness Anastari", "Nerub'enkan", "Maleki the Pallid", "Magistrate Barthilas", "Baron Rivendare"]
LOW = ["Highlord Omokk", "War Master Voone", "Mother Smolderweb", "Overlord Wyrmthalak"]
three = lambda b, **k: [("a", clear(100, 35, b=b, **k)), ("a", clear(200, 35, b=b, **k)), ("b", clear(300, 35, b=b, **k))]
rows = three(LIVE) + three(UND) + three(LOW, i="Blackrock Spire", id=229)
rows = [(w, dict(r, start=r["start"] + k)) for k, (w, r) in enumerate(rows)]
many = build(*[(w, [r for x, r in rows if x == w]) for w in "ab"])
a, b = many["Scholomance"][1], none["Scholomance"][1]
check("three that are off bring the estimates down with them", 0 < a[0] < b[0] * 0.9 and many["Scholomance"][0]["real"] is False, (a[:4], b[:4]))
check("all of it, by the same share", abs(a[3] / b[3] - a[0] / b[0]) < 0.01 and a[4][0][0] == b[4][0][0] and a[4][0][1] < b[4][0][1], (a, b))
check("a dungeon with its own clears isn't touched by that", many["Stratholme: Live"][1][3] == row[3], many["Stratholme: Live"][1])
# ...the ones nearest its level: a farm at 60 worth little says nothing about the 20s, when there are enough of its own
u.REAL_DUNGEON_MINUTES.clear()
def at(name, id, bosses, gold, start): return [(w, {"i": name, "id": id, "start": start + k, "secs": 1800, "clear": 1800, "size": 5, "money": gold, "b": bosses, "items": {}}) for k, w in enumerate("aab")]
D = {d["name"]: d for d in json.load(open(ROOT / "dungeons" / "dungeon_loot.json", encoding="utf-8"))["dungeons"]}
low, high = ["Ragefire Chasm", "Wailing Caverns", "The Deadmines", "Shadowfang Keep", "Blackfathom Deeps"], ["Stratholme: Live", "Stratholme: Undead", "Blackrock Spire: Lower", "Scholomance", "Blackrock Spire: Upper"]
rows = [x for k, n in enumerate(low) for x in at(n, D[n]["map"], D[n]["bosses"], 10 ** 6, k * 100)] + [x for k, n in enumerate(high) for x in at(n.split(":")[0], D[n]["map"], D[n]["bosses"], 100, 5000 + k * 100)]
both = build(*[(w, [r for x, r in rows if x == w]) for w in "ab"])
check("low levels that pay well: the Stockade's estimate stays", both["The Stockade"][1][0] == none["The Stockade"][1][0], (both["The Stockade"][1][:4], none["The Stockade"][1][:4]))
check("60s that don't: Dire Maul's comes down", both["Dire Maul: North"][1][0] < none["Dire Maul: North"][1][0] * 0.1, (both["Dire Maul: North"][1][:4], none["Dire Maul: North"][1][:4]))
# Forever's own dungeons were worth one player's loot for the whole group
new = lambda start: {"i": "Blackmaw Hold", "id": 2974, "start": start, "secs": 1500, "clear": 1500, "size": 5, "lvl": 60, "money": 30000, "b": ["A"], "items": {}}
own = build(("a", [new(1), new(2)]), ("b", [new(3)]))["Blackmaw Hold"]
check("a dungeon the table doesn't have: the whole group's", own[1][0] == 150000 and own[0]["players"] == 5, own)
print("dungeon gold:", "FAILED" if fails else "ok")
sys.exit(1 if fails else 0)
