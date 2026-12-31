"""Dungeons farmed alone (12/29/2026): what counts as farming, the numbers per house and class, and the addon's price file."""
import json, pathlib, sys, tempfile, subprocess, shutil
ROOT = pathlib.Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT)); sys.path.insert(0, str(ROOT / "addon"))
import update_data as u
import prices_lua

fails = 0
def check(what, ok, extra=""):
    global fails
    print(("ok   " if ok else "FAIL ") + what, "" if ok else extra)
    fails += 0 if ok else 1

ZF = ["Antu'sul", "Theka the Martyr", "Witch Doctor Zum'rah"]
def run(start, secs=600, size=1, items=None, money=0, b=ZF, i="Zul'Farrak", **more):
    return dict({"i": i, "id": 209, "start": start, "secs": secs, "size": size, "items": items or {}, "money": money, "b": b}, **more)
def scan(who, *runs): return {"who": who, "key": who, "runs": list(runs)}
tmp = pathlib.Path(tempfile.mkdtemp())
u.SITE_DIR = tmp
u.build_leaderboards = lambda *a, **k: None

# what counts as farming
W = lambda rows: u.solo_farms([dict(r, _who="a") for r in rows]).get("a")
check("once isn't a farm", W([run(1000)]) is None)
check("a group's runs aren't", W([run(1000, size=5), run(2000, size=5), run(3000)]) is None)
check("walking in and out isn't a run", W([run(1000, secs=70), run(2000, secs=90), run(3000)]) is None)
check("nothing looted isn't one", W([run(1000), run(2000)]) is None)
rows = W([run(5000, money=1), run(1000, money=1), run(1690, money=1)])
check("oldest first, the walk back in noted", [(r["start"], r["_gap"]) for r in rows] == [(1000, 0), (1690, 90), (5000, 0)], rows)
check("longer outside counts as five minutes", W([run(1000, money=1), run(1960, money=1)])[1]["_gap"] == 300)
check("a quarter of an hour still does", W([run(1000, money=1), run(2500, money=1)])[1]["_gap"] == 300)
check("longer than that and they had stopped", W([run(1000, money=1), run(2501, money=1)])[1]["_gap"] == 0)
check("exactly five still counts", W([run(1000, money=1), run(1900, money=1)])[1]["_gap"] == 300)
check("the same second twice (a bad clock) doesn't go negative", W([run(1000, money=1), run(1100, money=1)])[1]["_gap"] == 0)

two = u.solo_farms([dict(run(1000 + k * 900, money=1), _who=w) for w, ks in (("home", range(0, 5)), ("work", range(3, 9)), ("else", (20, 21))) for k in ks])
check("two files that share runs are one player, each run once", sorted(len(v) for v in two.values()) == [2, 9], {k: len(v) for k, v in two.items()})

# the numbers
gold = lambda r: r["money"]
A = u.solo_farms([dict(run(1000 + k * 720, money=100000, cls="MAGE"), _who="a") for k in range(4)]
                 + [dict(run(90000 + k * 1800, secs=1200, money=60000, cls="WARRIOR"), _who="b") for k in range(2)])
n = u.solo_numbers(A, gold)
# a: 10g in 600 + 90 s on average (three gaps of 120 s, four runs) = 5.2 an hour, held to 5: 50g; b: 6g in 1200 + 150 s (ten minutes outside count as five) = 16g
check("each player once, at most five an hour", n[0] == (500000 + 160000) // 2, n)
check("a run, minutes, runs, players", n[1:] == [80000, 15, 6, 2], n)
check("one player isn't enough to say", u.solo_numbers({"a": A["a"]}, gold) == [0, 0, 0, 4, 1], u.solo_numbers({"a": A["a"]}, gold))
lucky = u.solo_farms([dict(run(1000 + k * 3600 + 7 * (w == "b"), money=100 if k else 1000000), _who=w) for w in "ab" for k in range(4)])
check("one lucky epic counts as four middle runs", u.solo_numbers(lucky, gold)[1] == (400 + 300) // 4, u.solo_numbers(lucky, gold))
check("no runs: nothing", u.solo_numbers({}, gold) == [0, 0, 0, 0, 0])

# what they kill
K = u.solo_kills(u.solo_farms([dict(run(k * 3600, money=1, b=ZF[:2] if k % 2 else ZF[:1]), _who="a") for k in range(1, 5)]
                              + [dict(run(k * 3600, money=1, b=ZF[:1] + ["Jefe"]), _who="b") for k in range(1, 3)]), set(ZF))
check("percent of runs, every player the same, a stray name left out", K == [["Antu'sul", 100], ["Theka the Martyr", 25]], K)

# all the way: uploads, values at a house, the addon's file
scans = [scan("p1", *[run(1000 + k * 720, items={"4306": 20}, cls="MAGE") for k in range(3)]),
         scan("p2", *[run(9000 + k * 720, items={"4306": 20, "999999991": 1}, cls="MAGE") for k in range(2)], run(20000, size=5, items={"4306": 500})),
         scan("p3", *[run(1000 + k * 900, i="Dire Maul", b=[], money=9, id=429) for k in range(3)]),
         scan("p4", *[run(1000 + k * 900, i="Dire Maul", w="Dire Maul: East", b=[], money=9, id=429) for k in range(3)])]
u.build_verified(scans, "now")
check("a dungeon with wings only once the wing is known", set(u.SOLO_RUNS) == {"Zul'Farrak", "Dire Maul: East"}, set(u.SOLO_RUNS))
silk = [[1, 4306, 20, 20000, 5]] * 5   # Silk Cloth: 10s each (whatever columns market_snapshot reads)
u.market_snapshot = lambda rows, **k: {4306: (1000, 500)}
u.build_dungeons({"1:113": silk, "1:114": silk}, {"ah_cut": 0.05}, "now")
dj = json.loads((tmp / "dungeons.json").read_text(encoding="utf8"))
zf = [m["name"] for m in dj["solo"]].index("Zul'Farrak")
row = dj["solo_houses"]["1:113"][zf]
check("20 silk at 10s after the cut", row[1] == 19000, row)
check("an hour, minutes, runs, players", row[0] > 19000 * 4.9 and row[2:5] == [10, 5, 2], row)
check("the same for the class", row[5].get("MAGE", [])[1:] == row[1:5], row)
check("too few runs: no number, still counted", dj["solo_houses"]["1:113"][1 - zf][:5] == [0, 0, 0, 3, 1], dj["solo_houses"]["1:113"])
solo = u.addon_solo({"1:113": {}})
check("the addon's: only houses it has, the best first", list(solo["rows"]) == ["1:113"] and [r[0] for r in solo["rows"]["1:113"]] == ["Zul'Farrak", "Dire Maul: East"], solo)
check("and what they kill", solo["kills"] == {"Zul'Farrak": [[b, 100] for b in sorted(ZF)]}, solo["kills"])
text = prices_lua.lua_text({"updated": "2026-12-29T00:00:00Z", "houses": [], "prices": {}, "solo": solo}) if hasattr(prices_lua, "lua_text") else None
if text is None:
    name = next(k for k, v in vars(prices_lua).items() if callable(v) and getattr(v, "__code__", None) and "MarginPrices = {" in v.__code__.co_consts)
    text = getattr(prices_lua, name)({"updated": "2026-12-29T00:00:00Z", "houses": [], "prices": {}, "solo": solo})
check("written for the addon", "solo = {" in text and "MAGE={" in text and "soloKills = {" in text, text[-600:])
lua = shutil.which("lua") or shutil.which("lua5.1")
if lua:
    f = tmp / "p.lua"
    f.write_text(text + '\nlocal r = MarginPrices.solo["1:113"][1]\nprint(r[1], r[3], r[4], r[5], r[6], r[7].MAGE[3], MarginPrices.soloKills["Zul\'Farrak"][1][2])\n', encoding="utf8")
    out = subprocess.run([lua, str(f)], capture_output=True, text=True)
    check("and Lua reads it", out.stdout.split() == ["Zul'Farrak", "19000", "10", "5", "2", "10", "100"], out.stdout + out.stderr)
(tmp / "dungeons.json").write_text("{}", encoding="utf8")
check("no solo runs anywhere: nothing in the file", u.addon_solo({"1:113": {}}) == {})
saved = '["runs"] = {\n{\n["i"] = "Zul\'Farrak",\n["secs"] = 600,\n["items"] = {\n[4306] = 20,\n[4338] = ' + "9" * 400 + ',\n[14047] = 3,\n},\n},\n},'
check("a count nobody could loot is left out of a file", u.parse_runs(saved)[0]["items"] == {"4306": 20, "14047": 3}, u.parse_runs(saved))
u.SOLO_RUNS.clear()
u.SOLO_RUNS["Zul'Farrak"] = {"a": [dict(run(1, items={"4306": 10 ** 400}), _gap=0)] * 3, "b": [dict(run(1, items={"4306": 1}), _gap=0)]}
u.build_dungeons({"1:113": silk}, {"ah_cut": 0.05}, "now")
check("and never costs the dungeons their table", json.loads((tmp / "dungeons.json").read_text(encoding="utf8")).get("dungeons"))
print(f"test_solo_farms.py: {'all passed' if not fails else str(fails) + ' failed'}")
sys.exit(1 if fails else 0)
