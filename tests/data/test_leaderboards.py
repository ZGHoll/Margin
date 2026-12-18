"""Dungeon leaderboards (1.9): full clears only, best run per player, weekly + all-time, opt-in names through the
name rules, impossible runs left out, and the addon's copy. Run with: python3 tests/data/test_leaderboards.py"""
import pathlib, sys, tempfile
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
    {"key": "scan:4", "who": "d", "board": "Suln", "runs": [run(t - 3600, 2000, 400000)]},              # reserved name
    {"key": "scan:5", "who": "e", "board": "Velaine", "runs": [run(ws - 86400, 1200, 300000)]},         # last week
    {"key": "scan:6", "who": "f", "board": "Quick", "runs": [run(t - 100, 120, 100000)]},               # under 3 minutes
    {"key": "scan:7", "who": "g", "board": "Partial", "runs": [run(t - 100, 1000, 100000, full=False)]},  # not a full clear
]
out = u.build_leaderboards(scans, "x", {"1:113": "Gold Market"}, None, now=t)
sch = out.get("Scholomance") or {}
fast = sch.get("week", {}).get("fast") or []
check("fastest this week first", fast and fast[0][0] == "Thornwick" and fast[0][4] == 1500, fast[:2])
check("each player once (their best)", sum(1 for x in fast if x[0] == "Thornwick") == 1, fast)
check("blocked and reserved names show as blank", [x[0] for x in fast].count("") >= 3, [x[0] for x in fast])
check("last week's run not in this week", all(x[4] != 1200 for x in fast), fast)
check("last week's run in all-time", any(x[4] == 1200 for x in sch["all"]["fast"]), sch["all"]["fast"])
check("under 3 minutes left out", all(x[4] != 120 for x in sch["all"]["fast"]))
check("only full clears", all(x[4] != 1000 for x in sch["all"]["fast"]))
check("market and class", fast[0][3] == "Gold Market" and fast[0][1] == "ROGUE", fast[0])
gold = sch["week"]["gold"]
check("gold in one run: biggest first (player's best)", gold[0][0] == "Thornwick" and gold[0][4] == 900000, gold[:2])
gph = sch["week"]["gph"]
check("gold per hour: value per hour of clear", gph[0][4] == round(900000 * 3600 / 1700) or gph[0][4] == round(600000 * 3600 / 1500), gph[:2])
check("gold per hour: the player's best rate", gph[0][4] == max(round(900000 * 3600 / 1700), round(600000 * 3600 / 1500)), gph[0])
# all-time records stay when the run has dropped out of the player's file (or their upload is gone), and a player
# who turns their name off is blank from then on
later = [{"key": "scan:9", "who": "c", "board": None, "runs": [run(t - 600, 1900, 100000, "WARRIOR")]},
         {"key": "scan:8", "who": "a", "board": None, "runs": []}]
out_later = u.build_leaderboards(later, "x", {"1:113": "Gold Market"}, None, now=t)
allf = out_later["Scholomance"]["all"]["fast"]
check("all-time: last week's record is still there", any(x[4] == 1200 for x in allf), allf)
check("all-time: a player's earlier best beats their newer, slower run", any(x[4] == 1650 for x in allf) and not any(x[4] == 1900 for x in allf), allf)
check("all-time: a name turned off goes blank", all(x[0] != "Thornwick" for x in allf), allf)
check("all-time: a player without a new upload keeps the name they chose", any(x[0] == "Velaine" for x in allf), allf)
u.BOARD_BEST_FILE.unlink()

# a too-fast clear against a known median is left out
many = [{"key": f"scan:m{i}", "who": f"m{i}", "runs": [run(t - 3600, 1800 + i, 500000)]} for i in range(6)]
many.append({"key": "scan:z", "who": "z", "board": "Speedy", "runs": [run(t - 3600, 400, 500000)]})       # 22% of the median
many.append({"key": "scan:y", "who": "y", "board": "Rich", "runs": [run(t - 3600, 1800, 9000000)]})      # 18x the median
out2 = u.build_leaderboards(many, "x", {}, None, now=t)
f2 = out2["Scholomance"]["all"]["fast"]
check("impossibly fast left out", all(x[0] != "Speedy" for x in f2), f2[:2])
check("impossibly rich left out", all(x[0] != "Rich" for x in out2["Scholomance"]["all"]["gold"]))
check("top 10 at most", len(out2["Scholomance"]["all"]["fast"]) <= 10)

# the addon's copy: this week's boards, into Prices.lua
u.build_leaderboards(scans, "x", {"1:113": "Gold Market"}, None, now=t)
boards = u.addon_boards()
check("addon boards: this week, name and value", boards.get("Scholomance", {}).get("fast", [[None]])[0] == ["Thornwick", 1500], boards)
lua = prices_lua.to_lua({"prices": {"1:113": {}}, "boards": boards})
check("boards in Prices.lua", '["Scholomance"] = { fast = {{"Thornwick",1500}' in lua, lua[-300:])

print("leaderboards: " + ("all passed" if not fails else f"{fails} failed"))
sys.exit(1 if fails else 0)
