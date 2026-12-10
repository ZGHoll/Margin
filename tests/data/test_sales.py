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
check("gear, one version: pricier piece gone while a cheaper one sits: cancelled", u.count_sold(g, {"m": 1}) == 0, u.count_sold(g, {"m": 1}))
# a listing priced exactly at the cheapest untouched one counts as a sale
tie = {"a": [20, "LONG", 100], "b": [20, "LONG", 100]}
check("tie at the cutoff counts as sold", u.count_sold(tie, {"a": 20}) == 20, u.count_sold(tie, {"a": 20}))

# gear and expiries (the corrected rules, the main count since 12/10/2026)
gear = {"a": [1, "LONG", 600], "b": [1, "LONG", 600], "c": [1, "VERY_LONG", 610]}
check("v3 gear: three gone, three new pieces up: relisted, not sold",
      u.count_sold(gear, {"x": 1, "y": 1, "z": 1}) == 0, u.count_sold(gear, {"x": 1, "y": 1, "z": 1}))
check("v3 gear: three gone, one new: two sold", u.count_sold(gear, {"x": 1}) == 2, u.count_sold(gear, {"x": 1}))
check("v3 gear: gone with nothing new: all sold", u.count_sold(gear, {}) == 3)
check("v3 gear: a pricier piece gone while cheaper ones sit: cancelled", u.count_sold(gear, {"a": 1, "b": 1}) == 0, u.count_sold(gear, {"a": 1, "b": 1}))
check("v3 gear: the cheapest gone, pricier still up: sold", u.count_sold(gear, {"b": 1, "c": 1}) == 1, u.count_sold(gear, {"b": 1, "c": 1}))
# versions (random suffixes) are separate: a cheap Monkey piece says nothing about a pricier Tiger piece
vers = {"m": [1, "LONG", 500, "b1"], "t": [1, "LONG", 9000, "b2"]}
check("v3 gear: another version's cheaper piece doesn't make it a cancel", u.count_sold(vers, {"m": 1}) == 1)
# with the new pieces' prices: an undercut repost cancels the sale, a pricier restock doesn't
robe = {"r1": [1, "LONG", 60000, ""], "r2": [1, "LONG", 60000, ""]}
undercut = {"n1": [1, "VERY_LONG", 59999, ""], "n2": [1, "VERY_LONG", 59999, ""]}
check("v3 gear: two gone, two reposted just under: relisted, not sold",
      u.count_sold(robe, {"n1": 1, "n2": 1}, undercut) == 0, u.count_sold(robe, {"n1": 1, "n2": 1}, undercut))
restock = {"n1": [1, "VERY_LONG", 75000, ""]}
check("v3 gear: two gone, one new well above: a restock, both sold",
      u.count_sold(robe, {"n1": 1}, restock) == 2, u.count_sold(robe, {"n1": 1}, restock))
other = {"n1": [1, "VERY_LONG", 100, "b9"]}
check("v3 gear: a new piece of another version doesn't cancel", u.count_sold(robe, {"n1": 1}, other) == 2)
check("v3: gone with under 2 hours left ran out", u.count_sold({"m": [1, "MEDIUM", 5], "s": [1, "SHORT", 5]}, {}) == 0)
check("v3 stacks: a partial buy of a MEDIUM listing still counts", u.count_sold({"m": [20, "MEDIUM", 5]}, {"m": 12}) == 8)
check("v3 stacks: new stacks don't cancel bought ones", u.count_sold({"a": [20, "LONG", 5]}, {"n": 20}) == 20,
      u.count_sold({"a": [20, "LONG", 5]}, {"n": 20}))
check("v3 stacks: the cheapest-first cancel rule still holds", u.count_sold(b, {"a": 20, "b": 20}) == 0)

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

check("method 3 recorded", h["method"] == 3, h.get("method"))

# switching from method 2: the trial history is taken over from its first day (only the hours it covered)
import json
from datetime import datetime
from zoneinfo import ZoneInfo
d0 = u.sales_day(u.SALES3_START)
dprev = u.sales_day(u.SALES3_START - 86400)
u.SALES3_FILE = tmp / "trial.json"
old = {"method": 2, "days": [dprev, d0], "hours": [24, 24], "houses": {"1:113": {"4306": [900, 700], "9": [5, 0]}}}
u.save_json(u.SALES3_FILE, {"method": 2, "rules": 2, "days": [dprev, d0], "hours": [24, 24],
                            "houses": {"1:113": {"4306": [0, 40], "9": [0, 0]}}})
got = u.adopt_trial_sales(old)
st = datetime.fromtimestamp(u.SALES3_START, ZoneInfo(u.SALES_TZ))
check("trial taken over from its first day", got and got["days"] == [d0] and got["houses"] == {"1:113": {"4306": [40]}}, got)
check("first day only for the hours it counted", got and got["hours"] == [round(24 - st.hour - st.minute / 60, 2)], got)
u.save_json(u.SALES3_FILE, {"method": 2, "rules": 1, "days": [dprev, d0], "houses": {}})
check("an older trial isn't taken over", u.adopt_trial_sales(old) is None)
u.SALES_STATE, u.SALES_FILE, u.SALES3_FILE = tmp / "s5.json", tmp / "h5.json", tmp / "t5.json"
u.save_json(u.SALES3_FILE, {"method": 2, "rules": 2, "days": [dprev, d0], "hours": [24, 24], "houses": {"1:113": {"4306": [0, 40]}}})
u.save_json(u.SALES_FILE, old)
u.save_json(u.SALES_STATE, {"at": u.SALES3_START + 20 * 3600 - 3600, "prev": {"1:113": {}}})
u.track_sales({"1:113": []}, {4306}, cfg, "x", now=u.SALES3_START + 20 * 3600)
h = u.load_json(u.SALES_FILE)
check("track_sales switches with the trial history", h["method"] == 3 and h["houses"]["1:113"]["4306"][0] == 40, h)

print("Sales tests: " + ("all passed" if not fails else f"{fails} failed"))
sys.exit(1 if fails else 0)
