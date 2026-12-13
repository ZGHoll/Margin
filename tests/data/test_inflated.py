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
