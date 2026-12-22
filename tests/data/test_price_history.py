"""Price history: daily points per item per house from hourly runs (cache/price_history -> site/history).
Run with: python3 tests/data/test_price_history.py (from the repo root)."""
import io, json, pathlib, sys, tempfile
ROOT = pathlib.Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT))
import update_data as u

fails = 0
def check(name, ok, detail=None):
    global fails
    if not ok:
        fails += 1
        print("FAIL: " + name + ("" if detail is None else f"  ({detail})"))

# the live site's addresses (a first run starts from them): two of them, not its 6,000 over the internet
class _R(io.BytesIO):
    def __enter__(self): return self
    def __exit__(self, *a): return False
u.urllib.request.urlopen = lambda url, timeout=0: _R(json.dumps({"items": {"2770": ["Copper Ore", 1, "copper-ore"], "55": ["Old Thing", 1, "old-thing"]}}).encode())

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
# item pages: one per item with recent prices, in the sitemap, linked from the search index
data = {"ruleset": 1, "default_house": 113, "ah_cut": 0.05, "prices": {"113": {"2770": [0.002, 0.0025, 0.003, 10]}}, "vendor": {}}
u.build_item_pages(data, {1: [{"id": 113, "name": "Horde Auction House", "label": "PvP Market"}]}, [],
                   [{"name": "Mining", "recipes": [{"name": "Smelt Copper", "item": "Copper Bar", "item_id": 2840, "qty": 1, "reagents": [{"id": 2770, "qty": 1}]}]}],
                   {"site_url": "https://margintools.app"}, now=(D + 40) * 86400)
json.dump({"items": {"2770": ["Copper Ore", 1]}}, open(u.SITE_DIR / "history" / "names.json", "w"))
u.build_item_pages(data, {1: [{"id": 113, "name": "Horde Auction House", "label": "PvP Market"}]}, [],
                   [{"name": "Mining", "recipes": [{"name": "Smelt Copper", "item": "Copper Bar", "item_id": 2840, "qty": 1, "reagents": [{"id": 2770, "qty": 1}]}]}],
                   {"site_url": "https://margintools.app"}, now=(D + 40) * 86400)
page = (u.SITE_DIR / "item" / "copper-ore.html")
check("item page written", page.exists())
txt = page.read_text() if page.exists() else ""
check("page title for search", "<title>Copper Ore price in WoW Forever | Margin</title>" in txt)
check("crafts into listed", "Copper Bar" in txt)
check("an item not listed lately keeps its address, out of the sitemap", (u.SITE_DIR / "item" / "old-thing.html").exists()
      and "old-thing" not in (u.SITE_DIR / "sitemap.xml").read_text())
check("in the sitemap", "https://margintools.app/item/copper-ore" in (u.SITE_DIR / "sitemap.xml").read_text())
check("search index knows the page", json.load(open(u.SITE_DIR / "history" / "names.json"))["items"]["2770"][2] == "copper-ore")

# pages link to each other: the ore's "Used to craft" links the bar's page, the bar's page says what it's made from
u.build_price_history({"1:113": [(1, 2770, 10, 500, ""), (2, 2840, 5, 900, "")]}, config, "x", now=(D + 40) * 86400 + 3600)
json.dump({"items": {"2770": ["Copper Ore", 1], "2840": ["Copper Bar", 1]}}, open(u.SITE_DIR / "history" / "names.json", "w"))
u.build_item_pages(data, {1: [{"id": 113, "name": "Horde Auction House", "label": "PvP Market"}]}, [],
                   [{"name": "Mining", "recipes": [{"name": "Smelt Copper", "item": "Copper Bar", "item_id": 2840, "qty": 1, "reagents": [{"id": 2770, "name": "Copper Ore", "qty": 1}]}]}],
                   {"site_url": "https://margintools.app"}, now=(D + 40) * 86400 + 3600)
ore = (u.SITE_DIR / "item" / "copper-ore.html").read_text()
bar = (u.SITE_DIR / "item" / "copper-bar.html").read_text()
check("ore page links the bar's page", 'href="copper-bar"' in ore, ore[-1500:])
check("bar page: made from the ore, linked", "Made from" in bar and 'href="copper-ore"' in bar)
import re as _re
ld = _re.search(r'<script type="application/ld\+json">(.*?)</script>', bar)
check("breadcrumb data is valid", ld and json.loads(ld.group(1))["itemListElement"][2]["name"] == "Copper Bar")

print("price history tests: " + ("all passed" if not fails else f"{fails} failed"))
sys.exit(1 if fails else 0)
