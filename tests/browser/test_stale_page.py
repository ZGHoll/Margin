"""A page cached from an older build runs today's app.js (the page links app.js?v=<old build>, the server sends the
current file). 12/20/2026: a page from build 7385988 had no Leaderboards tab (#dBoards), and every render stopped with
"Cannot set properties of null (setting 'hidden')" on /crafting#p=Leatherworking. That old page, with today's
script, asks for the new page, once (12/23/2026: the auction house picker moved, an old page can't be drawn whole any
more). Still old after that, as in the minutes a new version goes live: a message, never half a page or a loop."""
import re, subprocess, os
from playwright.sync_api import sync_playwright
from common import serve_site, say_yes, Results, SECTIONS
R = Results("stale page")
ok = R.ok
ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
old = subprocess.run(["git", "show", "7385988:site/index.html"], cwd=ROOT, capture_output=True, text=True, encoding="utf-8").stdout
ok("the old page is in git", "id=\"dClears\"" in old and "id=\"dBoards\"" not in old)
with sync_playwright() as p:
    b = p.chromium.launch()
    ctx = b.new_context(viewport={"width": 1280, "height": 900})
    serve_site(ctx)   # today's app.js, style.css, ...
    asked, always = [], [False]
    def page(r):   # ... under the old page: the browser's old copy first, the real one when it's asked for again
        asked.append(r.request.url)
        if always[0] or len(asked) == 1: r.fulfill(body=old, content_type="text/html")
        else: r.fallback()
    ctx.route(re.compile(r"^https://margintools\.app/(%s)?([?#].*)?$" % "|".join(SECTIONS)), page)
    pg = ctx.new_page()
    errs = []
    pg.on("pageerror", lambda e: errs.append(str(e)[:150]))
    pg.goto("https://margintools.app/crafting#p=Leatherworking", wait_until="networkidle", timeout=60000)
    pg.wait_for_function("() => document.querySelectorAll('.k-craft ul.bars li').length > 5", timeout=30000)
    say_yes(pg)
    ok("Crafting: the new page came, Leatherworking's rankings show", len(asked) == 2 and "Leatherworking" in pg.locator(".k-craft .k-seg.ic button.on").first.inner_text(), len(asked))
    ok("Crafting: no script errors", not errs, errs[:2])
    pg.goto("https://margintools.app/dungeons", wait_until="networkidle", timeout=60000)
    pg.wait_for_timeout(500)
    ok("Dungeons: full clears show", pg.locator(".k-hall .k-hl").count() > 3)
    ok("Dungeons: no script errors", not errs, errs[:2])
    always[0], n = True, len(asked)
    pg.evaluate("() => sessionStorage.removeItem('margin-new-page')")
    pg.goto("https://margintools.app/dungeons", wait_until="networkidle", timeout=60000)
    pg.wait_for_timeout(1500)
    ok("still old: asked for once more, then a message", len(asked) == n + 2 and pg.is_visible("#errors") and "just updated" in pg.inner_text("#errors"), [len(asked) - n, pg.inner_text("#errors")[:80]])
    ok("still old: no script errors", not errs, errs[:2])
    ctx.close()
    b.close()
R.done()
