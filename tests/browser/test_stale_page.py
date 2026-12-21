"""A page cached from an older build runs today's app.js (the page links app.js?v=<old build>, the server sends the
current file). 12/20/2026: a page from build 7385988 had no Leaderboards tab (#dBoards), and every render stopped with
"Cannot set properties of null (setting 'hidden')" on /crafting#p=Leatherworking. That old page, with today's
script, should still show Crafting and Dungeons without a script error."""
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
    ctx.route(re.compile(r"^https://margintools\.app/(%s)?([?#].*)?$" % "|".join(SECTIONS)),
              lambda r: r.fulfill(body=old, content_type="text/html"))   # ... under the old page
    pg = ctx.new_page()
    errs = []
    pg.on("pageerror", lambda e: errs.append(str(e)[:150]))
    pg.goto("https://margintools.app/crafting#p=Leatherworking", wait_until="networkidle", timeout=60000)
    say_yes(pg)
    pg.wait_for_timeout(500)
    ok("Crafting: Leatherworking's rankings show", "Leatherworking" in pg.locator("main").inner_text())
    ok("Crafting: no script errors", not errs, errs[:2])
    pg.goto("https://margintools.app/dungeons", wait_until="networkidle", timeout=60000)
    pg.wait_for_timeout(500)
    ok("Dungeons: full clears show", pg.locator("#dClears").is_visible())
    ok("Dungeons: no script errors", not errs, errs[:2])
    ctx.close()
    b.close()
R.done()
