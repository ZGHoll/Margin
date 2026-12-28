"""Sold per day downloads one market's file, not all twelve; the whole file is the fallback where the split files
aren't published; another market's file is fetched when you switch to it."""
import json, re
from playwright.sync_api import sync_playwright
from common import serve_site, say_yes, Results
R = Results("sales split")
ok = R.ok
def lotus(pg):   # Market, one item: what it says about it
    find = pg.locator(".k-page:not([hidden]) .k-find")
    find.fill(""); pg.wait_for_timeout(300); find.fill("black lotus"); pg.wait_for_timeout(1900)
    return pg.locator(".k-page:not([hidden]) .k-px").inner_text()
def one(house):
    return json.dumps({"days": ["2026-12-17", "2026-12-18"], "hours": [24, 24], "houses": {"1:" + house: {"13468": [777, 777]}}})
with sync_playwright() as p:
    b = p.chromium.launch()
    for mode in ("split", "fallback"):
        ctx = b.new_context(viewport={"width": 1280, "height": 900})
        serve_site(ctx)
        asked = []
        def split(r):
            m = re.search(r"/sales/1-(\d+)\.json", r.request.url)
            asked.append("split:" + m.group(1))
            if mode == "split": r.fulfill(body=one(m.group(1)), content_type="application/json")
            else: r.fulfill(status=404, body="no")
        def whole(r):
            asked.append("whole")
            r.fulfill(body=json.dumps({"days": ["2026-12-17", "2026-12-18"], "hours": [24, 24],
                                       "houses": {"1:113": {"13468": [555, 555]}, "1:114": {"13468": [444, 444]}}}), content_type="application/json")
        ctx.route(re.compile(r".*/sales/1-\d+\.json.*"), split)
        ctx.route(re.compile(r".*/sales\.json.*"), whole)
        pg = ctx.new_page()
        errs = []
        pg.on("pageerror", lambda e: errs.append(str(e)[:150]))
        pg.goto("https://margintools.app/prices", wait_until="networkidle", timeout=60000)
        say_yes(pg)
        pg.wait_for_timeout(800)
        txt = lotus(pg)
        if mode == "split":
            ok("split: only your market's file is asked for", asked == ["split:113"], asked)
            ok("split: its numbers show (Black Lotus about 777 a day)", "777" in txt, txt[:200])
            pg.evaluate("() => { const h = document.getElementById('house'); h.value = '114'; h.dispatchEvent(new Event('change', { bubbles: true })); }")
            pg.wait_for_timeout(1200)
            ok("split: switching market fetches that market once", asked.count("split:114") == 1 and "whole" not in asked, asked)
        else:
            ok("fallback: the whole file is used once", asked.count("whole") == 1, asked)
            ok("fallback: numbers still show", "555" in txt, txt[:200])
        ok(f"{mode}: no script errors", not errs, errs[:2])
        ctx.close()
    # a market's own file has 14 days, the whole one more: an empty market falls back to the whole one, and they still line up
    ctx = b.new_context(viewport={"width": 1280, "height": 900})
    serve_site(ctx)
    days = ["2026-12-%02d" % d for d in range(1, 19)]
    long = lambda v: [9000] * 4 + [v] * 14
    ctx.route(re.compile(r".*/sales/1-113\.json.*"), lambda r: r.fulfill(body=json.dumps({"days": days[-14:], "hours": [24] * 14, "houses": {"1:113": {"13468": [777] * 14}}}), content_type="application/json"))
    ctx.route(re.compile(r".*/sales/1-114\.json.*"), lambda r: r.fulfill(status=404, body="no"))
    ctx.route(re.compile(r".*/sales\.json.*"), lambda r: r.fulfill(body=json.dumps({"days": days, "hours": [24] * 18, "houses": {"1:114": {"13468": [9000] * 11 + [333] * 7}}}), content_type="application/json"))
    pg = ctx.new_page()
    pg.goto("https://margintools.app/prices", wait_until="networkidle", timeout=60000)
    say_yes(pg)
    pg.wait_for_timeout(500)
    pg.evaluate("() => { const h = document.getElementById('house'); h.value = '114'; h.dispatchEvent(new Event('change', { bubbles: true })); }")
    pg.wait_for_timeout(1200)
    txt = lotus(pg)
    ok("14 and 18 days together: the last 7 are the last 7", "333" in txt, [l for l in txt.split("\n") if "a day" in l][:4])
    ctx.close()
    b.close()
R.done()
