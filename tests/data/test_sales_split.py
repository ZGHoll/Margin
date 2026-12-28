"""Sold per day is published whole (sales.json) and one market at a time (sales/<ruleset>-<house>.json).
Run with: python3 tests/data/test_sales_split.py"""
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
u.SITE_DIR = pathlib.Path(tempfile.mkdtemp())
hist = {"days": ["2026-12-17", "2026-12-18"], "hours": [24, 12], "method": 4, "updated": "x", "timezone": "tz",
        "houses": {"1:113": {"2770": [5, 6]}, "1:114": {"2771": [1, 2]}, "1:112": {}, "../x": {"1": [1]}}}
u.publish_sales(hist)
whole = json.loads((u.SITE_DIR / "sales.json").read_text())
check("the whole file is still written", whole["houses"]["1:114"] == {"2771": [1, 2]})
one = json.loads((u.SITE_DIR / "sales" / "1-113.json").read_text())
check("one market: its rows only", list(one["houses"]) == ["1:113"] and one["houses"]["1:113"]["2770"] == [5, 6], one)
check("one market: days and hours come along", one["days"] == hist["days"] and one["hours"] == [24, 12] and one["method"] == 4)
check("empty markets get no file", not (u.SITE_DIR / "sales" / "1-112.json").exists())
check("odd keys never become file names", sorted(p.name for p in (u.SITE_DIR / "sales").iterdir()) == ["1-113.json", "1-114.json"],
      sorted(p.name for p in (u.SITE_DIR / "sales").iterdir()))
long = {"days": [f"2026-12-{d:02d}" for d in range(1, 21)], "hours": [24] * 20, "method": 4, "houses": {"1:113": {"2770": list(range(20)), "9": [1, 2]}}}
u.publish_sales(long)
one = json.loads((u.SITE_DIR / "sales" / "1-113.json").read_text())
check("one market: the last 14 days", one["days"] == long["days"][-14:] and len(one["hours"]) == 14 and one["houses"]["1:113"]["2770"] == list(range(6, 20)), one)
check("one market: a row of another length is left as it is", one["houses"]["1:113"]["9"] == [1, 2])
check("the whole file keeps every day", json.loads((u.SITE_DIR / "sales.json").read_text()) == long and long["houses"]["1:113"]["2770"] == list(range(20)))
print("sales split: " + ("all passed" if not fails else f"{fails} failed"))
sys.exit(1 if fails else 0)
