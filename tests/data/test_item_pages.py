"""Item pages keep their address for good (12/13/2026): no 404s for search engines when two items share a name and
come back in another order, or an item stops being listed for a while."""
import io, json, pathlib, sys, tempfile, time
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
    u.build_item_pages(data, {1: [{"id": 110, "name": "Gold Market"}]}, [], {}, {"site_url": "https://m.test"}, now=now)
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
    u.build_item_pages({"ruleset": 1, "default_house": 110, "prices": {}, "names": {}}, {1: [{"id": 110, "name": "Gold Market"}]}, [], {}, {"site_url": "https://m.test"}, now=now)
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
check("left-out market shown, struck through, with the reason", 'class="out"' in pg and "<s>20g</s>" in pg and "far above every other market" in pg, pg[pg.find("<tbody>"):pg.find("</tbody>")][:600])
other = (u.SITE_DIR / "item" / "arena-bands.html").read_text()
check("other items: no left-out rows", 'class="out"' not in other)
u.INFLATED_INFO.clear()
print("item page tests: " + ("all passed" if not fails else f"{fails} failed"))
sys.exit(1 if fails else 0)
