"""Sold per day: counting sales between hourly runs and keeping the daily history (site/sales.json).
Run with: python3 tests/data/test_sales.py (from the repo root)."""
import pathlib, sys, tempfile
ROOT = pathlib.Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT))
import update_data as u

fails = 0
def check(name, ok, detail=None):
    global fails
    if not ok:
        fails += 1
        print("FAIL: " + name + ("" if detail is None else f"  ({detail})"))

# count_sold: gone = sold unless it was about to expire; commodity stacks that shrank sold the difference
before = {"1": [5, "LONG"], "2": [20, "VERY_LONG"], "3": [3, "SHORT"], "4": [10, "MEDIUM"], "5": [1, ""]}
check("gone listings sold, expiring ones not, partial buys counted",
      u.count_sold(before, {"2": 12, "4": 10}) == 5 + 8 + 1, u.count_sold(before, {"2": 12, "4": 10}))
check("nothing changed: nothing sold", u.count_sold({"1": [5, "LONG"]}, {"1": 5}) == 0)
# cancel-and-relist isn't a sale: buyers take the cheapest first, so a pricier listing that vanished while a cheaper
# one sat untouched was cancelled
b = {"a": [20, "LONG", 100], "b": [20, "LONG", 120], "c": [20, "LONG", 150]}
check("pricier listing gone while a cheaper one is untouched: not a sale",
      u.count_sold(b, {"a": 20, "b": 20}) == 0, u.count_sold(b, {"a": 20, "b": 20}))
check("the cheapest bought out: a sale", u.count_sold(b, {"b": 20, "c": 20}) == 20, u.count_sold(b, {"b": 20, "c": 20}))
check("cheapest partly bought, a pricier one cancelled: only the buy counts",
      u.count_sold(b, {"a": 5, "b": 20}) == 15, u.count_sold(b, {"a": 5, "b": 20}))
check("everything touched: all of it counts", u.count_sold(b, {"a": 10}) == 10 + 20 + 20)
# gear (every listing a single piece, random suffixes share one ID): a pricier piece gone is still a sale
g = {"m": [1, "LONG", 500], "t": [1, "LONG", 9000]}
check("gear: pricier piece of another suffix gone counts as sold", u.count_sold(g, {"m": 1}) == 1, u.count_sold(g, {"m": 1}))
# a listing priced exactly at the cheapest untouched one counts as a sale
tie = {"a": [20, "LONG", 100], "b": [20, "LONG", 100]}
check("tie at the cutoff counts as sold", u.count_sold(tie, {"a": 20}) == 20, u.count_sold(tie, {"a": 20}))

tmp = pathlib.Path(tempfile.mkdtemp())
u.SALES_STATE, u.SALES_FILE, u.SITE_DIR = tmp / "state.json", tmp / "sales.json", tmp / "site"
u.SITE_DIR.mkdir()
cfg = {"site_url": ""}
t0 = 1801000000  # a fixed moment, so the days are known
u.LISTING_TIME_LEFT = {"1:113": {11: "LONG", 12: "LONG", 13: "SHORT"}}
u.track_sales({"1:113": [(11, 4306, 20, 1000, ""), (12, 4306, 5, 500, ""), (13, 2589, 10, 100, ""), (14, 999, 1, 1, "")]},
              {4306, 2589}, cfg, "x", now=t0)
h = u.load_json(u.SALES_FILE)
check("first run only remembers the listings", h["days"] == [] and h["houses"] == {}, h)
u.LISTING_TIME_LEFT = {"1:113": {11: "LONG", 15: "LONG"}}
u.track_sales({"1:113": [(11, 4306, 15, 750, ""), (15, 4306, 5, 400, "")]}, {4306, 2589}, cfg, "x", now=t0 + 3600)
h = u.load_json(u.SALES_FILE)
check("one day recorded", len(h["days"]) == 1 and h["hours"] == [1.0], h)
check("4306: 5 from the stack + 5 gone", h["houses"]["1:113"]["4306"] == [10], h["houses"])
check("2589 expired: not counted", "2589" not in h["houses"]["1:113"], h["houses"])
check("unwanted items ignored", "999" not in h["houses"]["1:113"])
check("published to the site", u.load_json(u.SITE_DIR / "sales.json")["houses"] == h["houses"])
u.track_sales({"1:113": []}, {4306}, cfg, "x", now=t0 + 3600 + 600)
check("run 10 minutes later changes nothing", u.load_json(u.SALES_FILE)["houses"]["1:113"]["4306"] == [10])
u.track_sales({"1:113": []}, {4306}, cfg, "x", now=t0 + 86400)
h = u.load_json(u.SALES_FILE)
check("after a long gap: no new counts", h["houses"]["1:113"]["4306"] == [10], h)
u.LISTING_TIME_LEFT = {"1:113": {21: "LONG"}}
u.track_sales({"1:113": [(21, 4306, 2, 1, "")]}, {4306}, cfg, "x", now=t0 + 86400 + 3600)
u.track_sales({"1:113": []}, {4306}, cfg, "x", now=t0 + 86400 + 7200)
h = u.load_json(u.SALES_FILE)
check("next day gets its own count", len(h["days"]) == 2 and h["houses"]["1:113"]["4306"] == [10, 2], h)

print("Sales tests: " + ("all passed" if not fails else f"{fails} failed"))
sys.exit(1 if fails else 0)
