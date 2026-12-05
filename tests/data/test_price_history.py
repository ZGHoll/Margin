"""Price history: daily points per item per house from hourly runs (cache/price_history -> site/history).
Run with: python3 tests/data/test_price_history.py (from the repo root)."""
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

tmp = pathlib.Path(tempfile.mkdtemp())
u.CACHE_DIR, u.SITE_DIR = tmp / "cache", tmp / "site"
u.PRICE_HISTORY_DIR = u.CACHE_DIR / "price_history"
u.HISTORY_FILE = u.CACHE_DIR / "history.json"
u.CACHE_DIR.mkdir(parents=True)
# the default house's old 6-hourly history: Copper Ore at 20c then 24c on day D-2
D = 20000
u.save_json(u.HISTORY_FILE, {"house": "113", "ruleset": 1, "times": [(D - 2) * 86400 + 3600, (D - 2) * 86400 + 7200],
                             "items": {"2770": [20, 24]}})
config = {"ruleset": 1}

def listings(price, n=3, extra=None):
    rows = [(i, 2770, 10, price * 10, "") for i in range(n)]
    rows.append((99, 12345, 1, 50000, "b1234"))   # a random-suffix version: left out
    return {"1:113": rows, "1:114": [(7, 2770, 5, 5000, "")] + (extra or [])}

def shard(item):
    return json.load(open(u.SITE_DIR / "history" / f"{item % u.PRICE_HISTORY_SHARDS}.json"))["items"].get(str(item), {})

def point(series, day):
    start, prices, counts = series
    i = day - start
    return [prices[i], counts[i]] if 0 <= i < len(prices) else None

# day D: two runs an hour apart (average 25c), one run 10 minutes later (not counted)
u.build_price_history(listings(20), config, "x", now=D * 86400 + 3600)
u.build_price_history(listings(30), config, "x", now=D * 86400 + 7200)
u.build_price_history(listings(999), config, "x", now=D * 86400 + 7800)
h = shard(2770)
check("seeded from the old history", h["1:113"][0] == D - 2 and point(h["1:113"], D - 2) == [22, 0], h["1:113"])
check("a day with no data is 0", point(h["1:113"], D - 1) == [0, 0], h["1:113"])
check("today's point so far (average of counted runs)", point(h["1:113"], D) == [25, 3], h["1:113"])
check("other houses too", point(h["1:114"], D) == [1000, 1], h["1:114"])
check("random-suffix versions left out", shard(12345) == {})
idx = json.load(open(u.SITE_DIR / "history" / "index.json"))
check("index lists houses", idx["houses"] == ["1:113", "1:114"] and idx["today"] == D, idx["houses"])
# next day: yesterday stays as it was, today starts again
u.build_price_history(listings(40), config, "x", now=(D + 1) * 86400 + 3600)
h = shard(2770)
check("yesterday kept", point(h["1:113"], D) == [25, 3], h["1:113"])
check("new day started", point(h["1:113"], D + 1) == [40, 3], h["1:113"])
# a damaged file is started again, not fatal
(u.PRICE_HISTORY_DIR / f"{2770 % u.PRICE_HISTORY_SHARDS}.json").write_text("{broken")
u.build_price_history(listings(50), config, "x", now=(D + 1) * 86400 + 9000)
check("damaged file: starts again, update goes on", point(shard(2770)["1:113"], D + 1) == [50, 3], shard(2770))
# 40 days later: old days dropped, houses with nothing left dropped
u.build_price_history({"1:113": [(1, 2770, 10, 500, "")]}, config, "x", now=(D + 40) * 86400)
h = shard(2770)
check("only recent days kept", h["1:113"][0] >= D + 40 - 29, h)
check("house with nothing recent dropped", "1:114" not in h, h)
print("price history tests: " + ("all passed" if not fails else f"{fails} failed"))
sys.exit(1 if fails else 0)
