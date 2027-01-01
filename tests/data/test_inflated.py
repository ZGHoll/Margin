"""Inflated listings (gold sellers' laundering) come out before Margin prices anything (12/12/2026)."""
import pathlib, sys
sys.path.insert(0, str(pathlib.Path(__file__).resolve().parents[2]))
import update_data as u

fails = 0
def check(name, ok, extra=""):
    global fails
    if not ok:
        fails += 1
        print("FAIL", name, extra)

G = 10000
def row(item, gold, qty=1): return (0, item, qty, int(gold * G * qty), "")
normal = lambda item, gold, n=5: [row(item, gold) for _ in range(n)]
L = {
    "1:110": [row(10, 100)] + [row(20, 1), row(20, 150)] + [row(30, 150)] + normal(30, 2, 4) + [row(40, 50)] + [row(50, 40)] + [row(60, 0.5)]
             + [row(70, 1, 1), row(70, 100, 10)],
    "1:111": normal(10, 0.02) + normal(20, 1) + normal(30, 2) + normal(40, 2) + normal(50, 2) + normal(60, 0.01) + normal(70, 1),
    "1:113": normal(10, 0.02) + normal(20, 1) + normal(30, 2) + normal(40, 2) + normal(50, 2) + normal(60, 0.01) + normal(70, 1),
    "2:114": normal(10, 0.03) + normal(20, 1.2) + normal(30, 2) + normal(60, 0.01) + normal(70, 1),
}
info = {"40": [2000, 2, "Green Gloves", 0], "50": [2000, 4, "Epic Ring", 0]}
u.INFLATED_LOG.clear()
lim = u.find_inflated(L, info)
c = lim.get("1:110", {})
check("1 listed at 100g, other markets ~2c: inflated", 10 in c, c)
check("a cheap one listed too: left alone (the cheapest-20% price is fine)", 20 not in c)
check("5 listed: left alone", 30 not in c)
check("few markets have it: a green at 50x what a vendor pays is inflated", 40 in c and c[40] == 2000 * 50, c.get(40))
check("an epic isn't judged by its vendor price", 50 not in c)
check("under 1g: left alone", 60 not in c)
check("1 cheap unit and 10 at 100g: inflated (the 20% price was 100g)", 70 in c)
check("other markets untouched", set(lim) == {"1:110"}, set(lim))
check("logged with the reason", any("other markets" in l for l in u.INFLATED_LOG) and any("vendor pays" in l for l in u.INFLATED_LOG), u.INFLATED_LOG)

res = {1: ({"110": {"10": [100.0, 100.0, 100.0, 1], "70": [1.0, 100.0, 100.0, 2], "20": [1.0, 1.0, 150.0, 2]},
            "111": {"10": [0.02, 0.02, 0.02, 5]}}, [])}
n = u.drop_inflated(res, L, lim)
rows110 = L["1:110"]
check("its listings are gone from the rows (so they never count as sales either)", not any(r[1] == 10 for r in rows110))
check("only the inflated part of item 70 goes", [r for r in rows110 if r[1] == 70] == [row(70, 1, 1)], [r for r in rows110 if r[1] == 70])
check("price gone where nothing else is listed", "10" not in res[1][0]["110"])
check("price recomputed from what's left", res[1][0]["110"]["70"] == [1.0, 1.0, 1.0, 1], res[1][0]["110"]["70"])
check("untouched items keep their price", res[1][0]["110"]["20"] == [1.0, 1.0, 150.0, 2])
check("other houses untouched", res[1][0]["111"]["10"] == [0.02, 0.02, 0.02, 5] and len(L["1:111"]) == 35)
check("count of dropped listings", n == 3, n)   # item 10, item 40, item 70's stack of 10
# 4 to 10 listed, all far above every other market (12/19/2026: Runecloth and Homemade Cherry Pie, live listings)
def markets(item, gold, n, copies=20):
    return {f"1:{200 + i}": normal(item, gold, copies) for i in range(n)}
def judge(here, gold, n, item=80):
    return u.find_inflated({"1:121": here, **markets(item, gold, n)}).get("1:121", {})
cloth = [row(80, 7, 156), row(80, 8.99, 14), row(80, 8.99, 20), row(80, 10, 11)]
pie = [row(80, 8.9969)] * 3 + [row(80, 9.9969, 2), row(80, 9.9999, 2), row(80, 9.9999, 3), row(80, 10.04), row(80, 10.04, 8)]
check("Runecloth: 4 listed at 7-10g, 5s in 11 markets: inflated", 80 in judge(cloth, 0.0548, 11))
check("Homemade Cherry Pie: 8 listed at 9-10g, 3s in 9 markets: inflated", 80 in judge(pie, 0.03, 9))
check("4 listed at 20x: left alone", 80 not in judge(normal(80, 20, 4), 1, 11))
check("3 listed at 20x: still inflated (the old rule)", 80 in judge(normal(80, 20, 3), 1, 11))
check("4 listed at exactly 30x: inflated", 80 in judge(normal(80, 30, 4), 1, 11))
check("however many are listed (01/01/2027)", all(80 in judge(normal(80, 100, n), 1, 11) for n in (10, 11, 16, 300)))
check("16 listed at 20x: left alone", 80 not in judge(normal(80, 20, 16), 1, 11))
check("many parked ones and enough normal ones: left alone, the cheapest 20% are the price",
      80 not in judge(normal(80, 100, 12) + normal(80, 1, 4), 1, 11))
check("4 listed, only 4 other markets: left alone", 80 not in judge(normal(80, 100, 4), 1, 4))
check("under 1g too, from 10 silver on", 80 in judge(normal(80, 0.9, 4), 0.01, 11) and 80 in judge(normal(80, 0.9, 1), 0.01, 11)
      and 80 in judge(normal(80, 0.1, 4), 0.002, 11) and 80 not in judge(normal(80, 0.09, 4), 0.002, 11))
check("under 1g, 1 listed at 20x: left alone", 80 not in judge(normal(80, 0.9, 1), 0.045, 11))
check("under 1g, few other markets: left alone", 80 not in judge(normal(80, 0.9, 1), 0.01, 4))
stinger = {"1:121": [row(80, 0.99)] + normal(80, 1.99, 15), **markets(80, 0.025, 9)}
u.drop_inflated({}, stinger, u.find_inflated(stinger))
check("Scorpid Stinger: 16 listed at 1-2g, 2s in 9 markets: none left", stinger["1:121"] == [], stinger["1:121"])
check("4 listed, few markets: never judged by the vendor price",
      not u.find_inflated({"1:121": normal(40, 50, 4)}, info).get("1:121"))
one = {"1:121": [row(80, 100, 10)] * 4 + [row(80, 1.1)], **markets(80, 1, 11)}
u.drop_inflated({}, one, u.find_inflated(one))
check("a normal listing among them stays and sets the price", one["1:121"] == [row(80, 1.1)], one["1:121"])

# one house's parked price hides another's: gone, the middle is lower (01/01/2027: Small Leather Ammo Pouch, 38 times the rest)
def two():
    return {"1:121": normal(80, 1.2, 12), "1:122": normal(80, 9, 12), "1:123": normal(80, 9, 12), **markets(80, 0.03, 2), "1:210": normal(80, 0.05), "1:211": normal(80, 0.05)}
first, both = two(), two()
check("at first only the two far-off ones", set(u.find_inflated(first)) == {"1:122", "1:123"}, set(u.find_inflated(first)))
lim3, n3 = u.clear_inflated({}, both)
left = {k for k, rows in both.items() if rows}
check("they go; the third stands on its own with only 4 others to compare", left == {"1:121", "1:200", "1:201", "1:210", "1:211"} and n3 == 24, (left, n3))
both = {**two(), "1:212": normal(80, 0.03)}
lim3, n3 = u.clear_inflated({}, both)
check("looked at again without them: the third goes too", "1:121" in lim3 and not both["1:121"] and n3 == 36 and len(both["1:212"]) == 5, (lim3, n3))

# and the dungeons built from them
import json as _json, tempfile as _tf
src = _json.loads((u.ROOT / "dungeons" / "dungeon_loot.json").read_text(encoding="utf-8"))
L3 = {"1:121": [(0, 14047, r[2], r[3], "") for r in cloth], **markets(14047, 0.0548, 11)}
def brd():
    u.SITE_DIR = pathlib.Path(_tf.mkdtemp())
    u.build_dungeons(L3, {}, "x")
    d = u.load_json(u.SITE_DIR / "dungeons.json")
    n = [x["name"] for x in d["dungeons"]].index("Blackrock Depths")
    return d["houses"]["1:121"][n][0] / G, d["houses"]["1:200"][n][0] / G
before = brd()
u.drop_inflated({}, L3, u.find_inflated(L3))
after = brd()
check("Blackrock Depths: far too high with the listings in, no higher than elsewhere without them",
      before[0] > 5 * before[1] and 0 < after[0] <= after[1], (before, after))

# a listing that was there last hour and is only hidden now isn't a sale
import tempfile
tmp = pathlib.Path(tempfile.mkdtemp())
u.SALES_FILE, u.SALES4_FILE, u.SITE_DIR, u.CACHE_DIR = tmp / "sales.json", tmp / "s4.json", tmp, tmp
u.SALES_STATE = tmp / "state.json" if hasattr(u, "SALES_STATE") else None
u.INFLATED_DROPPED.clear()
rows1 = {"1:120": [(501, 99, 1, 150 * G, ""), (502, 98, 1, 2 * G, "")]}
u.track_sales(rows1, [99, 98], {}, "x", now=1_800_000_000)
lim2 = {"1:120": {99: 16 * G}}
rows2 = {"1:120": [(501, 99, 1, 150 * G, ""), (502, 98, 1, 2 * G, "")]}
u.drop_inflated({}, rows2, lim2)
u.track_sales(rows2, [99, 98], {}, "x", now=1_800_000_000 + 3600)
sales = u.load_json(tmp / "sales.json") or {}
got = ((sales.get("houses") or {}).get("1:120") or {}).get("99")
check("hidden as inflated, still listed: not counted as sold", not got or sum(got) == 0, sales)
check("the hidden id is remembered", "501" in u.INFLATED_DROPPED.get("1:120", set()))
print("inflated tests: " + ("all passed" if not fails else f"{fails} failed"))
sys.exit(1 if fails else 0)
