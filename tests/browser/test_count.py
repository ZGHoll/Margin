"""Who gets counted (site/count.js): visitors are; a browser left out on /not-me and automated ones aren't."""
import glob, os, re, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from common import SITE, site
from playwright.sync_api import sync_playwright

passed = failed = 0
def check(name, ok, got=""):
    global passed, failed
    if ok: passed += 1
    else: failed += 1; print("FAIL:", name, got)

for f in glob.glob(os.path.join(SITE, "*.html")):
    page = os.path.basename(f); html = site(page)
    check(page + " counts through count.js only", "beacon.min.js" not in html)
    if page == "testers.html":   # its address holds the key to it, which the counter could pass on
        check(page + " isn't counted", "count.js" not in html)
    elif page not in ("review.html", "app.html", "discord.html"):   # the last two only send people on
        check(page + " loads count.js", '/count.js"' in html)

with sync_playwright() as p:
    b = p.chromium.launch()
    def browser(automated):
        c = b.new_context(viewport={"width": 390, "height": 800}); pg = c.new_page(); hits = []
        if not automated:
            pg.add_init_script("Object.defineProperty(navigator, 'webdriver', { get: () => false })")
        def files(r):
            name = r.request.url.split("margintools.app/")[1].split("?")[0] or "404.html"
            f = os.path.join(SITE, name if "." in name else name + ".html")
            r.fulfill(path=f) if os.path.isfile(f) else r.abort()
        pg.route("https://margintools.app/**", files)
        pg.route("**/static.cloudflareinsights.com/**", lambda r: (hits.append(r.request.url), r.abort()))
        return pg, hits
    def visit(pg, hits, path=""):
        hits.clear(); pg.goto("https://margintools.app/" + path); pg.wait_for_timeout(150); return len(hits)

    pg, hits = browser(False)
    check("a visitor is counted once", visit(pg, hits) == 1, hits)
    check("the script gets its site token", pg.evaluate("JSON.parse(document.querySelector('[data-cf-beacon]').dataset.cfBeacon).token.length") == 32)
    check("the not-me page itself isn't counted", visit(pg, hits, "not-me") == 0, hits)
    over = pg.evaluate("document.documentElement.scrollWidth - document.documentElement.clientWidth")
    check("it fits a phone", over <= 0, over)
    check("it says you're counted", pg.inner_text("#notme-state") == "Visits from this browser are counted.")
    pg.click("#notme")
    check("one click and you aren't", pg.inner_text("#notme-state") == "Visits from this browser aren't counted.")
    if os.environ.get("SHOT"): pg.screenshot(path=os.environ["SHOT"])
    check("a browser left out isn't counted", visit(pg, hits) == 0, hits)
    visit(pg, hits, "not-me"); pg.click("#notme")
    check("counted again after changing back", visit(pg, hits) == 1, hits)
    pg, hits = browser(True)
    check("an automated browser isn't counted", visit(pg, hits) == 0, hits)
    b.close()

print(f"Count tests: {passed} passed, {failed} failed")
sys.exit(1 if failed else 0)
