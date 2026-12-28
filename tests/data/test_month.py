"""The Prices page's month file (site/history/month-<ruleset>-<house>.json): what's in it and what's left out.
Run with: python3 tests/data/test_month.py (from the repo root)."""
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

T, H = 20000, "1:113"
def item(prices, counts=40, end=T):
    return {H: [end - len(prices) + 1, prices, [counts] * len(prices)]}
names = {str(i): [f"Item {i}", 1, f"item-{i}"] for i in range(1, 9)}
steady = [3000 + (k % 3) * 30 for k in range(28)]
shards = {0: {"items": {
    "1": item(steady),
    "2": item([0, 5000] + [5000] * 12 + [0] + [6000] * 13),      # a day nobody listed it, and nothing on the first
    "3": item([500] * 28),                                       # under 20 silver
    "4": item(steady, counts=4),                                 # hardly any listed
    "5": item(steady[:-1] + [0]),                                # not listed today
    "6": item([4000] * 10 + [0] * 12 + [4000] * 6),              # too many days without one
    "77": item(steady),                                          # no name known
    "7": item([9000] * 40, counts=90),                           # older than the month: only the month is kept
}}, 1: {"items": {"8": {"1:114": [T - 27, steady, [40] * 28]}}}}   # another auction house
m = u.month_rows(shards, names, H, T)
by = {str(r[0]): r for r in m["items"]}
check("only what trades steadily here", sorted(by) == ["1", "2", "7"], sorted(by))
check("28 days, ending today", m["days"] == 28 and m["first"] == T - 27, (m["first"], m["days"]))
check("every line has all the days", all(len(r[5]) == 28 for r in m["items"]))
check("a day nobody listed it carries the day before", by["2"][5][14] == 5000 and by["2"][5][15] == 6000 and by["2"][5][0] == 5000, by["2"][5])
check("today is the last point", by["1"][5][-1] == steady[-1])
check("names and quality come along", by["1"][1:3] == ["Item 1", 1], by["1"][:4])
check("the usual day-to-day move is small for a steady one", 0 <= by["1"][4] < 0.05, by["1"][4])
check("most gold up first", str(m["items"][0][0]) == "7", [r[0] for r in m["items"]])
check("no more than asked for", len(u.month_rows(shards, names, H, T, most=2)["items"]) == 2)
check("nothing for a house without history", u.month_rows(shards, names, "1:999", T) is None)
check("nothing from a single day", u.month_rows({0: {"items": {"1": item([3000])}}}, names, H, T) is None)
print("test_month.py: " + ("all passed" if not fails else f"{fails} failed"))
sys.exit(1 if fails else 0)
