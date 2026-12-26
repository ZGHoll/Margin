"""Dungeon leaderboards (1.9): full clears only, best run per player, weekly + all-time, opt-in names through the
name rules, impossible runs left out, and the addon's copy. Run with: python3 tests/data/test_leaderboards.py"""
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

# the week: Tuesday 16:00 UTC
from datetime import datetime, timezone
t = int(datetime(2026, 12, 18, 18, 0, tzinfo=timezone.utc).timestamp())   # a Friday
ws = u.board_week_start(t)
check("week starts Tuesday 12/15 16:00 UTC", datetime.fromtimestamp(ws, timezone.utc) == datetime(2026, 12, 15, 16, 0, tzinfo=timezone.utc),
      datetime.fromtimestamp(ws, timezone.utc))
tue_early = int(datetime(2026, 12, 22, 15, 0, tzinfo=timezone.utc).timestamp())
check("Tuesday before 16:00 is still last week", u.board_week_start(tue_early) == ws)
tue_late = int(datetime(2026, 12, 22, 16, 0, tzinfo=timezone.utc).timestamp())
check("Tuesday 16:00 starts the new week", u.board_week_start(tue_late) == ws + 7 * 86400)

# the file side: a run's clear, value, class, house and the board name are read from an upload
text = '''MarginScannerDB = { ["items"] = {}, ["gold"] = { ["board"] = "Thornwick", ["runs"] = {
  { ["i"] = "Scholomance", ["id"] = 289, ["secs"] = 2000, ["clear"] = 1800, ["value"] = 900000, ["start"] = 1800000000,
    ["size"] = 5, ["cls"] = "ROGUE", ["house"] = "1:113", ["items"] = { [13468] = 1 }, ["b"] = { "Darkmaster Gandling" } },
} } }'''
scan = u.parse_scan_text(text)
r = (scan.get("runs") or [{}])[0]
check("run: clear, value, class, house", r.get("clear") == 1800 and r.get("value") == 900000 and r.get("cls") == "ROGUE" and r.get("house") == "1:113", r)
check("board name read", scan.get("board") == "Thornwick", scan.get("board"))

tmp = pathlib.Path(tempfile.mkdtemp())
u.SITE_DIR = tmp / "site"
u.SITE_DIR.mkdir(parents=True)
u.BOARD_BEST_FILE = tmp / "best.json"
def run(start, clear, value, cls="MAGE", size=5, name="Scholomance", house="1:113", full=True):
    x = {"i": name, "start": start, "secs": clear + 60, "value": value, "cls": cls, "size": size, "house": house}
    if full:
        x["clear"] = clear
    return x
scans = [
    {"key": "scan:1", "who": "a", "board": "Thornwick", "runs": [run(t - 3600, 1500, 600000, "ROGUE"), run(t - 7200, 1700, 900000, "ROGUE")]},
    {"key": "scan:2", "who": "b", "board": "Fuckface", "runs": [run(t - 3600, 1600, 500000)]},          # blocked name
    {"key": "scan:3", "who": "c", "board": None, "runs": [run(t - 3600, 1650, 700000, "WARRIOR")]},     # didn't opt in
    {"key": "scan:4", "who": "d", "board": "Blizzard", "runs": [run(t - 3600, 2000, 400000)]},              # reserved name
    {"key": "scan:5", "who": "e", "board": "Velaine", "runs": [run(ws - 86400, 1200, 300000)]},         # last week
    {"key": "scan:6", "who": "f", "board": "Quick", "runs": [run(t - 100, 120, 100000)]},               # under 3 minutes
    {"key": "scan:7", "who": "g", "board": "Partial", "runs": [run(t - 100, 1000, 100000, full=False)]},  # not a full clear
]
out = u.build_leaderboards(scans, "x", {"1:113": "PvP"}, None, now=t)
sch = out.get("Scholomance") or {}
fast = sch.get("week", {}).get("fast") or []
check("fastest this week first", fast and fast[0][0] == "Thornwick" and fast[0][4] == 1500, fast[:2])
check("each player once (their best)", sum(1 for x in fast if x[0] == "Thornwick") == 1, fast)
check("blocked and reserved names show as blank", [x[0] for x in fast].count("") >= 3, [x[0] for x in fast])
check("last week's run not in this week", all(x[4] != 1200 for x in fast), fast)
check("last week's run in all-time", any(x[4] == 1200 for x in sch["all"]["fast"]), sch["all"]["fast"])
check("under 3 minutes left out", all(x[4] != 120 for x in sch["all"]["fast"]))
check("only full clears", all(x[4] != 1000 for x in sch["all"]["fast"]))
check("a run saved under the old name shows the new one", u.market_now("Horde · Iron Market") == "Horde · RP PvP" and u.market_now("Horde · RP PvP Market") == "Horde · RP PvP" and u.market_now("PvP") == "PvP" and u.market_now("") == "")
check("market and class", fast[0][3] == "PvP" and fast[0][1] == "ROGUE", fast[0])
gold = sch["week"]["gold"]
check("gold in one run: biggest first (player's best)", gold[0][0] == "Thornwick" and gold[0][4] == 900000, gold[:2])
gph = sch["week"]["gph"]
check("gold per hour: value per hour of clear", gph[0][4] == round(900000 * 3600 / 1700) or gph[0][4] == round(600000 * 3600 / 1500), gph[:2])
check("gold per hour: the player's best rate", gph[0][4] == max(round(900000 * 3600 / 1700), round(600000 * 3600 / 1500)), gph[0])
# all-time records stay when the run has dropped out of the player's file (or their upload is gone), and a player
# who turns their name off is blank from then on
later = [{"key": "scan:9", "who": "c", "board": None, "runs": [run(t - 600, 1900, 100000, "WARRIOR")]},
         {"key": "scan:8", "who": "a", "board": None, "runs": []}]
out_later = u.build_leaderboards(later, "x", {"1:113": "PvP"}, None, now=t)
allf = out_later["Scholomance"]["all"]["fast"]
check("all-time: last week's record is still there", any(x[4] == 1200 for x in allf), allf)
check("all-time: a player's earlier best beats their newer, slower run", any(x[4] == 1650 for x in allf) and not any(x[4] == 1900 for x in allf), allf)
check("all-time: a name turned off goes blank", all(x[0] != "Thornwick" for x in allf), allf)
check("all-time: a player without a new upload keeps the name they chose", any(x[0] == "Velaine" for x in allf), allf)
u.BOARD_BEST_FILE.unlink(missing_ok=True)

# 12/26/2026: a player whose address changes (home, a phone, a new modem) had the same record on a board three times
one = lambda who, board, key, *runs: {"key": key, "who": who, "board": board, "runs": list(runs)}
rec, slower = run(t - 9000, 1500, 600000), run(t - 5000, 1700, 500000)
for n, (who, board) in enumerate((("home", ""), ("phone", ""), ("cafe", "Velaine"))):   # an hour each, from another address
    out4 = u.build_leaderboards([one(who, board, f"scan:{n}", rec), one("other", "", f"scan:o{n}", run(t - 9001, 1501, 600000, "ROGUE"))], "x", {}, None, now=t)
for kind in ("fast", "gph", "gold"):
    rows = out4["Scholomance"]["all"][kind]
    check(f"all-time {kind}: one run, one row, with the name chosen now", len(rows) == 2 and sorted((x[0], x[1]) for x in rows) == [("", "ROGUE"), ("Velaine", "MAGE")], rows)
out4 = u.build_leaderboards([one("train", "Velaine", "scan:9", slower)], "x", {}, None, now=t)
rows = out4["Scholomance"]["all"]["fast"]
check("all-time: the same name's better run only", [x[4] for x in rows if x[0] == "Velaine"] == [1500] and len(rows) == 2, rows)
kept = json.loads(u.BOARD_BEST_FILE.read_text(encoding="utf-8"))["Scholomance"]["fast"]
check("and the doubles are gone from what's kept", len(kept) == 2, kept)
u.BOARD_BEST_FILE.unlink(missing_ok=True)

# a too-fast clear against a known median is left out
many = [{"key": f"scan:m{i}", "who": f"m{i}", "runs": [run(t - 3600, 1800 + i, 500000)]} for i in range(6)]
many.append({"key": "scan:z", "who": "z", "board": "Speedy", "runs": [run(t - 3600, 400, 500000)]})       # 22% of the median
many.append({"key": "scan:y", "who": "y", "board": "Rich", "runs": [run(t - 3600, 1800, 9000000)]})      # 18x the median
out2 = u.build_leaderboards(many, "x", {}, None, now=t)
f2 = out2["Scholomance"]["all"]["fast"]
check("impossibly fast left out", all(x[0] != "Speedy" for x in f2), f2[:2])
check("impossibly rich left out", all(x[0] != "Rich" for x in out2["Scholomance"]["all"]["gold"]))
check("top 10 at most", len(out2["Scholomance"]["all"]["fast"]) <= 10)

# audit 12/20/2026: an all-time record let in before the medians existed leaves once they say it's impossible
u.BOARD_BEST_FILE.unlink(missing_ok=True)
u.build_leaderboards([{"key": "scan:x0", "who": "x", "board": "Early", "runs": [run(t - 3600, 400, 9000000)]}], "x", {}, None, now=t)
out3 = u.build_leaderboards(many, "x", {}, None, now=t)
check("all-time: an early impossible clear is taken out later", all(x[0] != "Early" for x in out3["Scholomance"]["all"]["fast"]), out3["Scholomance"]["all"]["fast"][:3])
check("all-time: an early impossible gold run is taken out later", all(x[0] != "Early" for x in out3["Scholomance"]["all"]["gold"]))
u.BOARD_BEST_FILE.unlink(missing_ok=True)
# a start in the future is not this week's (it stayed on "this week" for good)
fut = u.build_leaderboards([{"key": "scan:f0", "who": "f", "board": "Later", "runs": [run(t + 400 * 86400, 1500, 500000)]}], "x", {}, None, now=t)
check("a start in the future is left out", not (fut.get("Scholomance") or {}).get("week", {}).get("fast"), fut)
u.BOARD_BEST_FILE.unlink(missing_ok=True)
# the same run sent from two addresses (home and phone) counts once
twice = u.build_leaderboards([{"key": "scan:h1", "who": "home", "board": "Twice", "runs": [run(t - 3600, 1500, 500000)]},
                              {"key": "scan:h2", "who": "phone", "board": "Twice", "runs": [run(t - 3600, 1500, 500000)]}], "x", {}, None, now=t)
check("the same run from two addresses counts once", len(twice["Scholomance"]["week"]["fast"]) == 1, twice["Scholomance"]["week"]["fast"])
u.BOARD_BEST_FILE.unlink(missing_ok=True)
# one player's many runs can't set the medians: 20 fake runs at 200 s and 1,000,000g against 6 honest players
fake = [{"key": "scan:fk", "who": "fk", "board": "Faker", "runs": [run(t - 3600 - i, 200, 100000000) for i in range(20)]}]
honest = [{"key": f"scan:o{i}", "who": f"o{i}", "runs": [run(t - 3600, 1800 + i, 500000)]} for i in range(6)]
fk = u.build_leaderboards(fake + honest, "x", {}, None, now=t)
check("one player's runs don't set the median", all(x[0] != "Faker" for x in fk["Scholomance"]["all"]["fast"]), fk["Scholomance"]["all"]["fast"][:2])
u.BOARD_BEST_FILE.unlink(missing_ok=True)
# a dungeon name that isn't one (a CR, a link) never becomes a board
odd = u.build_leaderboards([{"key": "scan:q", "who": "q", "runs": [run(t - 3600, 1500, 500000, name="Deadmines\rwww.x.gg")]}], "x", {}, None, now=t)
check("a name with a control character isn't a board", not any("\r" in k for k in odd), list(odd))
u.BOARD_BEST_FILE.unlink(missing_ok=True)
# the gold boards use the clear's value (loot to 5 minutes after the last boss), not farming on after it
cvr = run(t - 3600, 1500, 900000); cvr["cv"] = 300000
cvb = u.build_leaderboards([{"key": "scan:cv", "who": "cv", "board": "Farmer", "runs": [cvr]}], "x", {}, None, now=t)
check("gold board uses the clear's value", cvb["Scholomance"]["week"]["gold"][0][4] == 300000, cvb["Scholomance"]["week"]["gold"])
check("gold per hour uses the clear's value", cvb["Scholomance"]["week"]["gph"][0][4] == round(300000 * 3600 / 1500), cvb["Scholomance"]["week"]["gph"])
check("cv read from the file", u.parse_runs('["runs"] = {\n{\n["i"] = "Scholomance",\n["secs"] = 1000,\n["clear"] = 900,\n["cv"] = 4200,\n},\n}\n')[0].get("cv") == 4200)
u.BOARD_BEST_FILE.unlink(missing_ok=True)
# hostile uploads: huge numbers, a broken node, a CR in a name, free text in an error
bad = u.parse_scan_text('''MarginScannerDB = { ["errors"] = { "1|1.9.0|1800000000|buy gold at www.x.gg", "2|1.9.0|1800000000|MarginShop.lua:12: attempt to index nil" },
 ["gold"] = { ["nodes"] = { "1429,1.2.3,40,2770,1797000000", "1429,40.5,60.25,2770,1797000000" }, ["runs"] = {
  { ["i"] = "Scholomance", ["secs"] = 99999999999999999999999999999999999999, ["clear"] = 1800, ["start"] = 1800000000 },
} } }''')
check("a broken node is skipped, a good one kept", bad.get("nodes") == [[1429, 40.5, 60.25, 2770, 1797000000]], bad.get("nodes"))
check("a huge number is not read", "secs" not in ((bad.get("runs") or [{}])[0]), bad.get("runs"))
check("only error-shaped text from error reports", [e[3] for e in bad.get("errors") or []] == ["MarginShop.lua:12: attempt to index nil"], bad.get("errors"))
check("Prices.lua strings carry no control characters", prices_lua.lua_string("Dead\rmines\n") == '"Dead mines "', prices_lua.lua_string("Dead\rmines\n"))

# the addon's copy: this week's boards, into Prices.lua
u.build_leaderboards(scans, "x", {"1:113": "PvP"}, None, now=t)
boards = u.addon_boards()
check("addon boards: this week, name and value", boards.get("Scholomance", {}).get("fast", [[None]])[0] == ["Thornwick", 1500], boards)
lua = prices_lua.to_lua({"prices": {"1:113": {}}, "boards": boards})
check("boards in Prices.lua", '["Scholomance"] = { fast = {{"Thornwick",1500}' in lua, lua[-300:])

print("leaderboards: " + ("all passed" if not fails else f"{fails} failed"))
sys.exit(1 if fails else 0)
