"""What players use Margin Tools for (Margin Tools 1.7.23): the counts uploads carry (["usage"] = "ah:12,gold:5"),
added up per week, each player once a week, no names kept. Run with: python3 tests/data/test_usage.py"""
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

text = 'MarginScannerDB = {\n["fromCode"] = 1,\n["usage"] = "ah:12,gold:5",\n["gold"] = {\n["nodes"] = {\n},\n},\n}\n'
p = u.parse_scan_text(text)
check("parsed from an upload", p.get("usage") == {"ah": 12, "gold": 5}, p.get("usage"))
check("odd text: nothing", u.parse_scan_text('["usage"] = "<b>"').get("usage") == {})

tmp = pathlib.Path(tempfile.mkdtemp())
u.USAGE_FILE = tmp / "addon_usage.json"
ms = 1796700000000   # 8 Dec 2026
scans = [
    {"key": f"scan:{ms:014d}-a", "who": "p1", "usage": {"ah": 3, "gold": 1}},
    {"key": f"scan:{ms + 3600000:014d}-b", "who": "p1", "usage": {"ah": 12, "gold": 5}},   # p1's newest this week
    {"key": f"scan:{ms + 7200000:014d}-c", "who": "p2", "usage": {"ah": 2, "de": 4}},
    {"key": f"scan:{ms:014d}-d", "who": "p3", "items": {}},                                 # no usage: not counted
]
u.build_usage_report(scans, "now")
r = json.load(open(u.USAGE_FILE))
w = list(r["weeks"].values())[0]
check("two players this week", w["players"] == 2, w)
check("each player once (newest upload)", w["features"]["ah"] == {"uses": 14, "players": 2}, w["features"].get("ah"))
check("a feature one player used", w["features"]["de"] == {"uses": 4, "players": 1}, w["features"].get("de"))
check("no names kept", "p1" not in json.dumps(r) and "p2" not in json.dumps(r))
print(f"test_usage.py: {'ok' if fails == 0 else str(fails) + ' failed'}")
sys.exit(1 if fails else 0)
