"""Auction sales players' uploads carry (12/09/2026, ["sales"] = { "time,ruleset,market,item,qty,each", ... }): read
from the file text the upload code becomes, odd entries dropped. Run with: python3 tests/data/test_reported_sales.py"""
import pathlib, sys
ROOT = pathlib.Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT))
import update_data as u

fails = 0
def check(name, ok, detail=None):
    global fails
    if not ok:
        fails += 1
        print("FAIL: " + name + ("" if detail is None else f"  ({detail})"))

text = ('MarginScannerDB = {\n["fromCode"] = 1,\n["sales"] = {\n"1800000000,1,H,7054,1,60000",\n'
        '"1800000100,1,B,Bolt of Silk Cloth,20,90",\n"1800000200,1,X,1,1,1",\n"1800000300,1,H,a\\"b,1,1",\n},\n'
        '["gold"] = {\n["nodes"] = {\n},\n},\n}\n')
p = u.parse_scan_text(text)
check("sales read, odd ones dropped", p.get("sales") == [[1800000000, 1, "H", "7054", 1, 60000], [1800000100, 1, "B", "Bolt of Silk Cloth", 20, 90]], p.get("sales"))
check("no sales block: an empty list", u.parse_scan_text('MarginScannerDB = {\n}\n').get("sales") == [])
# the addon's own file keeps them inside ["gold"] (MarginGold's saved table): read there too
inner = 'MarginScannerDB = {\n["gold"] = {\n["sales"] = {\n"1800000000,1,A,7054,2,500",\n},\n["nodes"] = {\n},\n},\n}\n'
check("read from inside the gold table", u.parse_scan_text(inner).get("sales") == [[1800000000, 1, "A", "7054", 2, 500]])
print("Reported sales tests: " + ("all passed" if not fails else f"{fails} failed"))
sys.exit(1 if fails else 0)
