"""Item pages keep their address for good (12/13/2026): no 404s for search engines when two items share a name and
come back in another order, or an item stops being listed for a while."""
import io, json, pathlib, sys, tempfile, time
from datetime import datetime, timezone
sys.path.insert(0, str(pathlib.Path(__file__).resolve().parents[2]))
import update_data as u

fails = 0
def check(name, ok, extra=""):
    global fails
    if not ok:
        fails += 1
        print("FAIL", name, extra)

tmp = pathlib.Path(tempfile.mkdtemp())
u.SITE_DIR, u.CACHE_DIR, u.PRICE_HISTORY_DIR = tmp / "site", tmp / "cache", tmp / "hist"
for d in (u.SITE_DIR / "history", u.CACHE_DIR, u.PRICE_HISTORY_DIR):
    d.mkdir(parents=True, exist_ok=True)
now = int(time.time())
today = u.day_number(now)
live_slugs = {"101": "nomad-sandals", "202": "nomad-sandals-202", "303": "arena-bands"}
class _R(io.BytesIO):
    def __enter__(self): return self
    def __exit__(self, *a): return False
u.urllib.request.urlopen = lambda url, timeout=0: _R(json.dumps({"items": {k: ["x", 2, v] for k, v in live_slugs.items()}}).encode())

def run(listed):
    """listed: item ids listed today; the rest have history but nothing lately"""
    names = {"101": ["Nomad Sandals", 2], "202": ["Nomad Sandals", 2], "303": ["Arena Bands", 3], "404": ["New Thing", 1]}
    u.save_json(u.SITE_DIR / "history" / "names.json", {"items": names})
    items = {}
    for iid in names:
        ps = [500] * 5 + ([600] if iid in listed else [0] * 5)
        items[iid] = {"1:110": [today - len(ps) + 1, ps, [3] * len(ps)]}
    # the shard order puts 202 before 101 this time (the order that used to swap their addresses)
    order = {k: items[k] for k in ("202", "101", "303", "404")}
    for n in range(u.PRICE_HISTORY_SHARDS):
        u.save_json(u.PRICE_HISTORY_DIR / f"{n}.json", {"items": order if n == 0 else {}})
    data = {"ruleset": 1, "default_house": 110, "prices": {}, "names": {}}
    u.build_item_pages(data, {1: [{"id": 110, "name": "PvP"}]}, [], {}, {"site_url": "https://m.test"}, now=now)
    return sorted(p.name for p in (u.SITE_DIR / "item").glob("*.html")), (u.SITE_DIR / "sitemap.xml").read_text()

files, sm = run({"101", "202", "303", "404"})
check("live addresses kept (no swap when the order changes)", "nomad-sandals.html" in files and "nomad-sandals-202.html" in files, files)
reg = u.load_json(u.CACHE_DIR / "item_pages.json")["slugs"]
check("registry: same addresses as the live site", reg["101"] == "nomad-sandals" and reg["202"] == "nomad-sandals-202", reg)
check("a new item gets an address", reg.get("404") == "new-thing", reg)
files, sm = run({"101", "404"})   # 202 and 303 not listed lately
check("not listed lately: page still there", "arena-bands.html" in files and "nomad-sandals-202.html" in files, files)
rest = (u.SITE_DIR / "item" / "arena-bands.html").read_text()
check("its short page asks not to be listed, and says why", 'name="robots" content="noindex"' in rest and "Not listed at any market" in rest)
check("short pages aren't in the sitemap", "arena-bands" not in sm and "nomad-sandals-202" not in sm and "nomad-sandals<" in sm.replace("</loc>", "<"), sm)
full = (u.SITE_DIR / "item" / "nomad-sandals.html").read_text()
check("listed items keep the full page (no noindex)", "noindex" not in full)
files, sm = run({"101", "202", "303", "404"})   # back again
check("back on the market: full page at the same address, in the sitemap", "arena-bands" in sm and "noindex" not in (u.SITE_DIR / "item" / "arena-bands.html").read_text())
# a month on: its price history has run out (not in names.json): the short page keeps its real name
real_save = u.save_json
def run_without_303():
    names = {"101": ["Nomad Sandals", 2], "202": ["Nomad Sandals", 2], "404": ["New Thing", 1]}
    u.save_json(u.SITE_DIR / "history" / "names.json", {"items": names})
    items = {k: {"1:110": [today, [600], [3]]} for k in names}
    for n in range(u.PRICE_HISTORY_SHARDS):
        u.save_json(u.PRICE_HISTORY_DIR / f"{n}.json", {"items": items if n == 0 else {}})
    u.build_item_pages({"ruleset": 1, "default_house": 110, "prices": {}, "names": {}}, {1: [{"id": 110, "name": "PvP"}]}, [], {}, {"site_url": "https://m.test"}, now=now)
run_without_303()
old = (u.SITE_DIR / "item" / "arena-bands.html")
check("history gone: the page is still there, with its name", old.exists() and "Arena Bands" in old.read_text() and "noindex" in old.read_text())
run({"101", "202", "303", "404"})
names = u.load_json(u.SITE_DIR / "history" / "names.json")["items"]
check("the Prices tab links each item to its page", names["202"][2] == "nomad-sandals-202" and names["303"][2] == "arena-bands", names)
# a market whose only listing was taken out as inflated shows on the page as "left out", struck through
u.INFLATED_INFO.clear()
u.INFLATED_INFO["1:113"] = {101: (200000, 1)}
run({"101", "202", "303", "404"})
pg = (u.SITE_DIR / "item" / "nomad-sandals.html").read_text()
check("left-out market shown, struck through, with the reason", 'class="out"' in pg and "<s>20<i class=\"cn g\">g</i></s>" in pg and "far above every other market" in pg, pg[pg.find("<tbody>"):pg.find("</tbody>")][:600])
other = (u.SITE_DIR / "item" / "arena-bands.html").read_text()
check("other items: no left-out rows", 'class="out"' not in other)
u.INFLATED_INFO.clear()

# The new top (12/17/2026): price big against its normal, cheapest market, listed here and in all, sold a day,
# MM/DD/YYYY, commas, coins, the item's icon, a search box, and the chart's hover data
def run_top(now_price, normal_price, sold_per_day=None, icons=True, second_market=True):
    names = {"909": ["Runecloth", 1]}
    u.save_json(u.SITE_DIR / "history" / "names.json", {"items": names})
    ps = [normal_price] * 14 + [now_price]
    by = {"1:110": [today - len(ps) + 1, ps, [286] * len(ps)]}
    if second_market:
        by["1:111"] = [today, [now_price - 13], [1846]]
    for n in range(u.PRICE_HISTORY_SHARDS):
        u.save_json(u.PRICE_HISTORY_DIR / f"{n}.json", {"items": {"909": by} if n == 0 else {}})
    if icons:
        u.save_json(u.SITE_DIR / "icons.json", {"host": "https://render.worldofwarcraft.com/", "icons": {"909": "forever-us/icons/56/1.jpg"}})
    elif (u.SITE_DIR / "icons.json").exists():
        (u.SITE_DIR / "icons.json").unlink()
    if sold_per_day:
        u.save_json(u.SITE_DIR / "sales.json", {"hours": [24] * 7, "houses": {"1:110": {"909": [sold_per_day] * 7}}})
    elif (u.SITE_DIR / "sales.json").exists():
        (u.SITE_DIR / "sales.json").unlink()
    u.build_item_pages({"ruleset": 1, "default_house": 110, "prices": {}, "names": {}},
                       {1: [{"id": 110, "name": "Horde Auction House", "label": "PvP"}, {"id": 111, "name": "Alliance Auction House", "label": "RP PvP"}]},
                       [], {}, {"site_url": "https://m.test"}, now=now)
    return (u.SITE_DIR / "item" / "runecloth.html").read_text()

pg = run_top(516, 502, sold_per_day=62506)
check("top: the price big, with coins", '<div class="ibig">5<i class="cn s">s</i> 16<i class="cn c">c</i></div>' in pg, pg[pg.find('class="inow"'):][:300])
check("top: 3% above its normal price", "<b>3% above</b> its normal price of 5<i" in pg)
check("top: market price at your market", "Market price at Horde · PvP" in pg)
check("top: cheapest market today", "Cheapest market today</small><b>5<i class=\"cn s\">s</i> 3<i class=\"cn c\">c</i></b><em>Alliance · RP PvP</em>" in pg)
check("top: listed here, and in all markets with a comma", "<small>Listed here</small><b>286</b><em>across all 2 markets: 2,132</em>" in pg)
check("top: sold a day with a comma", "about 62,506" in pg, pg[pg.find("Sold a day"):][:120])
check("top: the item's icon", 'class="ii q1b iicon"><img src="https://render.worldofwarcraft.com/forever-us/icons/56/1.jpg"' in pg)
check("its link shows the item's own icon, small", 'og:image" content="https://render.worldofwarcraft.com/forever-us/icons/56/1.jpg"' in pg and 'twitter:card" content="summary"' in pg)
check("date: MM/DD/YYYY", datetime.fromtimestamp(now, timezone.utc).strftime("%m/%d/%Y") in pg and " Dec 20" not in pg)
check("a search box that goes to Margin", '<form class="isearch" action="../" method="get"' in pg and 'name="find"' in pg)
check("chart: hover data for each day", 'data-pts="[[' in pg and '&quot;5s 16c&quot;,286]' in pg, pg[pg.find("data-pts"):][:200])
check("the shared script, versioned", '<script src="../item.js?v=' in pg and (u.SITE_DIR / "item.js").read_text().startswith("(function(){"))
check("no stray braces from the template", "{{" not in pg.replace("{{", "", 0) and "{name}" not in pg and "{script}" not in pg)
pg = run_top(500, 502, icons=False, second_market=False)
check("right at normal", "right at its normal price of" in pg)
check("one market: no 'cheapest' box, no 'across all'", "Cheapest market today" not in pg and "across all" not in pg)
check("no sales: no sold a day", "Sold a day" not in pg)
check("no icon file: no icon, no broken image", "iicon\"><img" not in pg)
check("no icon file: its link shows the Prices card", 'og:image" content="https://m.test/og/prices.jpg' in pg and 'twitter:card" content="summary_large_image"' in pg)
# (on the server the pages come before this run's icons.json, so the icon is always the cache's: until 12/29/2026 none was found there)
u.ICON_CACHE = u.CACHE_DIR / "icons.json"
u.save_json(u.ICON_CACHE, {"icons": {"909": ["https://render.worldofwarcraft.com/forever-us/icons/56/7.jpg", 1], "910": ["", 1]}})
check("the kept lookups: only icons that were found, without the server's name", u.icon_addresses() == {"909": "forever-us/icons/56/7.jpg"}, u.icon_addresses())
pg = run_top(500, 502, icons=False, second_market=False)
check("no icons.json yet: the icon comes from the kept lookups", 'iicon"><img src="https://render.worldofwarcraft.com/forever-us/icons/56/7.jpg"' in pg and 'og:image" content="https://render.worldofwarcraft.com/forever-us/icons/56/7.jpg"' in pg)
u.ICON_CACHE.unlink()
pg = run_top(400, 502, icons=False)
check("below normal", "<b>20% below</b>" in pg)
repo_js = (pathlib.Path(__file__).resolve().parents[2] / "site" / "item.js").read_text()
check("site/item.js in the repo matches the script the pages are built with", repo_js == u.ITEM_SCRIPT)
print("item page tests: " + ("all passed" if not fails else f"{fails} failed"))
sys.exit(1 if fails else 0)
