"""Item pages (12/17/2026), in a real browser: a page built by update_data.py from a small made-up history, opened at
phone and desktop width in both themes. The price big with coins, the facts row, the date in your own time as
MM/DD/YYYY, the chart's hover/tap label, the search box, and nothing wider than the screen."""
import json, os, pathlib, re, shutil, sys, tempfile, time
from playwright.sync_api import sync_playwright
from common import ROOT, Results
sys.path.insert(0, ROOT)
import update_data as u

R = Results("item page")
ok = R.ok
tmp = pathlib.Path(tempfile.mkdtemp())
u.SITE_DIR, u.CACHE_DIR, u.PRICE_HISTORY_DIR = tmp / "site", tmp / "cache", tmp / "hist"
for d in (u.SITE_DIR / "history", u.CACHE_DIR, u.PRICE_HISTORY_DIR):
    d.mkdir(parents=True, exist_ok=True)
for f in ("style.css", "c.css", "favicon.svg"):
    shutil.copy(os.path.join(ROOT, "site", f), u.SITE_DIR / f)
now = int(time.time())
today = u.day_number(now)
u.urllib.request.urlopen = lambda *a, **k: (_ for _ in ()).throw(OSError("offline"))
u.save_json(u.SITE_DIR / "history" / "names.json", {"items": {"14047": ["Runecloth", 1]}})
ps = [502, 499, 505, 501, 500, 510, 503, 498, 502, 504, 500, 501, 503, 502, 516]
ls = [300, 310, 290, 343, 280, 286, 270, 260, 250, 241, 260, 270, 280, 290, 286]
by = {"1:113": [today - len(ps) + 1, ps, ls], "1:120": [today, [503], [1846]]}
for n in range(u.PRICE_HISTORY_SHARDS):
    u.save_json(u.PRICE_HISTORY_DIR / f"{n}.json", {"items": {"14047": by} if n == 0 else {}})
u.save_json(u.SITE_DIR / "sales.json", {"hours": [24] * 7, "houses": {"1:113": {"14047": [62506] * 7}}})
u.build_item_pages({"ruleset": 1, "default_house": 113, "prices": {}, "names": {}},
                   {1: [{"id": 113, "name": "Horde Auction House", "label": "PvP Market"}, {"id": 120, "name": "Alliance Auction House", "label": "RP PvP Market"}]},
                   [], {}, {"site_url": "https://margintools.app"}, now=now)
page = (u.SITE_DIR / "item" / "runecloth.html").as_uri()
assert (u.SITE_DIR / "item.js").exists()

with sync_playwright() as p:
    b = p.chromium.launch()
    for w, theme in [(1280, "dark"), (390, "dark"), (1280, "light"), (390, "light"), (390, "graphite")]:
        L = f"{w}px {theme}"
        ctx = b.new_context(viewport={"width": w, "height": 900 if w > 500 else 844}, is_mobile=w < 500, has_touch=w < 500, timezone_id="America/Los_Angeles")
        ctx.add_init_script("try{localStorage.setItem('forever-theme','%s')}catch(e){}" % theme)
        ctx.route("**/static.cloudflareinsights.com/**", lambda r: r.abort())
        ctx.route("**/margin-upload.margintoolsapp.workers.dev/error*", lambda r: r.abort())   # never report a check's errors to the live alerts
        pg = ctx.new_page()
        errs = []
        pg.on("pageerror", lambda e: errs.append(str(e)[:160]))
        pg.goto(page, wait_until="load")
        pg.wait_for_timeout(200)
        st = pg.evaluate("""() => ({ big: document.querySelector('.ibig').textContent, coins: document.querySelectorAll('.ibig .cn').length,
          bigSize: parseFloat(getComputedStyle(document.querySelector('.ibig')).fontSize), coinW: document.querySelector('.ibig .cn').getBoundingClientRect().width,
          vs: document.querySelector('.ivs').textContent, facts: [...document.querySelectorAll('.ifacts small')].map(x => x.textContent),
          time: document.querySelector('time[data-ts]').textContent, scrollW: document.documentElement.scrollWidth,
          form: [document.querySelector('.isearch').getAttribute('action'), document.querySelector('.isearch input').name],
          search: document.querySelector('.isearch').getBoundingClientRect().right, theme: document.documentElement.getAttribute('data-theme') })""")
        ok(f"{L}: no script errors", not errs, errs)
        ok(f"{L}: the price big, with coins", st["big"].replace("\u00a0", " ") == "5s 16c" and st["coins"] == 2 and st["bigSize"] >= 38, st)
        ok(f"{L}: coins sized to the number, not huge", st["coinW"] < st["bigSize"] * 0.5, st["coinW"])
        ok(f"{L}: against its normal price", "3% above its normal price of 5s 2c" in st["vs"].replace("\u00a0", " "), st["vs"])
        ok(f"{L}: facts row", st["facts"] == ["Cheapest market today", "Listed here", "Sold a day"], st["facts"])
        ok(f"{L}: updated in your own time, MM/DD/YYYY", re.match(r"^\d\d/\d\d/\d{4} at \d{1,2}:\d\d (AM|PM)$", st["time"]) is not None, st["time"])
        ok(f"{L}: nothing wider than the screen", st["scrollW"] <= w + 1 and st["search"] <= w + 1, (st["scrollW"], st["search"]))
        ok(f"{L}: the search box goes to Margin", st["form"] == ["../", "find"], st["form"])
        # hover or tap on the chart: that day, its price and how many were listed
        box = pg.locator(".ichart").bounding_box()
        if w > 500:
            pg.mouse.move(box["x"] + box["width"] * 0.25, box["y"] + box["height"] / 2)
        else:
            pg.tap(".ichart", position={"x": box["width"] * 0.25, "y": box["height"] / 2})
        pg.wait_for_timeout(150)
        tip = pg.evaluate("[!document.querySelector('.itip').hidden, document.querySelector('.itip').innerText, document.querySelector('.itip').getBoundingClientRect().left, document.querySelector('.itip').getBoundingClientRect().right, document.querySelector('.hd').getAttribute('visibility')]")
        ok(f"{L}: chart label shows", tip[0] and re.search(r"\d\d/\d\d/\d{4}", tip[1]) and "listed" in tip[1] and tip[4] == "visible", tip)
        ok(f"{L}: chart label stays on screen", tip[2] >= 0 and tip[3] <= w + 1, tip)
        pg.mouse.move(box["x"] + box["width"] - 2, box["y"] + box["height"] / 2)
        pg.wait_for_timeout(100)
        last = pg.evaluate("document.querySelector('.itip').innerText")
        ok(f"{L}: right edge: today's price", "5s 16c" in last.replace("\u00a0", " ") and "286 listed" in last, last)
        pg.mouse.move(box["x"] + box["width"] / 2, box["y"] - 60)
        pg.wait_for_timeout(100)
        if w > 500:
            ok(f"{L}: leaving the chart hides the label", pg.evaluate("document.querySelector('.itip').hidden"))
        ok(f"{L}: still no errors", not errs, errs)
        # the search box: Enter goes to Margin's home page with ?find=
        hits = []
        pg.route("**/*", lambda r: (hits.append(r.request.url), r.abort()) if "find=" in r.request.url else r.continue_())
        pg.fill(".isearch input", "rune cloth")
        pg.press(".isearch input", "Enter")
        pg.wait_for_timeout(300)
        ok(f"{L}: Enter searches Margin", any(h.split("?")[1].startswith("find=rune+cloth") for h in hits), hits)
        ctx.close()
    # the table: coins and commas
    html = (u.SITE_DIR / "item" / "runecloth.html").read_text()
    ok("table: listed with a comma", ">1,846<" in html)
    ok("no '17 Dec' style dates left", not re.search(r"\d{1,2} (Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Oct|Nov|Dec) 20\d\d", html))
    b.close()
shutil.rmtree(tmp, ignore_errors=True)
R.done()
