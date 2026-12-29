"""margintools.app/tiktok, /youtube and /instagram (12/29/2026, Zach: "Add them"): the front page under a name of its own, so the
traffic report can say which profile brought someone.

Checks, with a stand-in for Cloudflare's counter that notes the address when it's told to count: the visit goes under the link's
own name; the address is the normal one right after, so no later page is counted as TikTok's; the page is the front page, as
quick as it; Back, a click before the count, an ad blocker, automated browsers and phones; the front page itself as it was."""
import re
from playwright.sync_api import sync_playwright
from common import *

R = Results("links for each profile"); ok = R.ok
# sends when the page has loaded, and again for every page after it, as the real one does (seen 12/29/2026)
BEACON = """(function () { var go = function () { window.zzSent.push(location.pathname); };
  if (document.readyState === 'complete') setTimeout(go, 50); else addEventListener('load', function () { setTimeout(go, 50); });
  var p = history.pushState; history.pushState = function () { p.apply(history, arguments); setTimeout(go, 0); }; })();"""


def until(pg, js, ms=8000):
    for _ in range(ms // 100):
        if pg.evaluate(js): return True
        pg.wait_for_timeout(100)
    return False


def visit(b, path, w=1280, blocked=False, automated=False):
    c = b.new_context(viewport=dict(width=w, height=900), has_touch=w < 500, is_mobile=w < 500); serve_site(c)
    c.route("**/count.js*", lambda r: r.fulfill(body=site("count.js"), content_type="text/javascript"))
    c.route("**/static.cloudflareinsights.com/**", (lambda r: r.abort()) if blocked else (lambda r: r.fulfill(body=BEACON, content_type="text/javascript")))
    c.add_init_script("window.zzSent=[];" + ("" if automated else "Object.defineProperty(navigator,'webdriver',{get:()=>false});") + "try{localStorage.setItem('margin-landed2','1');localStorage.setItem('forever-region-yes','1')}catch(e){}")
    pg = c.new_page(); pg.errs = []; pg.on("pageerror", lambda e: pg.errs.append(str(e)))
    pg.goto("https://margintools.app/" + path, wait_until="domcontentloaded")
    until(pg, "document.body.dataset.page && !document.documentElement.classList.contains('opening')", 20000)
    return c, pg


AT = "location.pathname"
with sync_playwright() as p:
    b = p.chromium.launch()
    c, pg = visit(b, ""); pg.wait_for_timeout(1500)
    front = pg.evaluate("[document.title, document.body.dataset.page, location.pathname, location.hash]"); ok("the front page is as it was", front[1:3] == ["plan", "/plan"], front); c.close()
    for n in ("tiktok", "youtube", "instagram"):
        c, pg = visit(b, n)
        until(pg, "location.pathname === '/plan'", 8000)
        ok(f"/{n}: counted under its own name, once", pg.evaluate("zzSent") == [f"/{n}"], pg.evaluate("zzSent"))
        ok(f"/{n}: then it's the front page in every way", pg.evaluate("[document.title, document.body.dataset.page, location.pathname, location.hash]") == front, pg.evaluate("[document.title, location.href]"))
        if n == "tiktok":
            pg.evaluate("MarginApp.go('crafting')"); pg.wait_for_timeout(700)
            ok("the next page is counted as itself", pg.evaluate("zzSent") == ["/tiktok", "/crafting"], pg.evaluate("zzSent"))
            pg.go_back(); pg.wait_for_timeout(700)
            ok("Back goes to Plan, not off the site", pg.evaluate(AT) == "/plan" and pg.evaluate("document.body.dataset.page") == "plan", pg.evaluate(AT))
        ok(f"/{n}: no errors", not pg.errs, pg.errs[:2]); c.close()
    c, pg = visit(b, "tiktok"); pg.evaluate("window.marginCounted = false; MarginApp.go('dungeons')"); pg.wait_for_timeout(500)
    ok("a page opened before the count: its own address", pg.evaluate(AT) == "/dungeons", pg.evaluate(AT)); pg.wait_for_timeout(1500)
    ok("... and it stays there", pg.evaluate(AT) == "/dungeons" and not pg.errs, pg.errs[:2]); c.close()
    c, pg = visit(b, "youtube", w=390, blocked=True); until(pg, "location.pathname === '/plan'", 8000)
    ok("an ad blocker, on a phone: the normal address all the same", not pg.errs and pg.evaluate("document.documentElement.scrollWidth - innerWidth") <= 0, pg.errs[:2]); c.close()
    c, pg = visit(b, "instagram", automated=True); pg.wait_for_timeout(800)
    ok("automated: not counted, the normal address", pg.evaluate("[zzSent.length, location.pathname]") == [0, "/plan"], pg.evaluate("[zzSent, location.pathname]")); c.close()
    c, pg = visit(b, "tiktok#r=1&h=114"); until(pg, "location.pathname === '/plan'", 8000)
    ok("a link with a house in it keeps it", "h=114" in pg.evaluate("location.hash"), pg.evaluate("location.hash")); c.close()
    b.close()
R.done()
