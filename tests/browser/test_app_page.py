"""The Windows app's download page (site/client.html; the old /app sends people there): fits every width, in every theme, with working links."""
import json, os, re, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from common import SITE, block_extras, site
from playwright.sync_api import sync_playwright

passed = failed = 0
def check(name, ok, got=""):
    global passed, failed
    if ok: passed += 1
    else: failed += 1; print("FAIL:", name, got)

inv = re.findall(r"https://discord\.gg/[A-Za-z0-9]+", site("discord.html"))
check("/discord sends people to one invite", len(inv) == 2 and len(set(inv)) == 1 and 'http-equiv="refresh" content="0; url=' + inv[0] in site("discord.html"), inv)
check("the site's Discord links all go through it", site("index.html").count('href="/discord"') == 3 and "discord.gg" not in site("index.html"))
app = json.loads(site("app.json"))
check("app.json opens this page", app["url"] == "https://margintools.app/client")
check("its fingerprint, if any, is a SHA-256", "sha256" not in app or __import__("re").fullmatch("[0-9a-f]{64}", app["sha256"]) is not None)
check("its note fits the app", len(app.get("note", "")) <= 100)
from PIL import Image
card = re.search(r'og:image" content="https://margintools\.app/([^"?]+)', site("client.html"))[1]
check("the link preview is its own card, 1200 x 630", card == "client-card.png" and Image.open(os.path.join(SITE, card)).size == (1200, 630))
with sync_playwright() as p:
    b = p.chromium.launch()
    pg = b.new_page()
    errors = []
    pg.on("pageerror", lambda e: errors.append(str(e)))
    pg.on("console", lambda m: errors.append(m.text) if m.type == "error" and "ERR_FAILED" not in m.text else None)
    def files(r):
        f = os.path.join(SITE, r.request.url.split("margintools.app/")[1].split("?")[0])
        r.fulfill(path=f) if os.path.isfile(f) else r.abort()
    pg.route("https://margintools.app/**", files)
    pg.route(re.compile(r"^https://margintools\.app/app$"), lambda r: r.fulfill(body=site("app.html"), content_type="text/html"))
    pg.route(re.compile(r"^https://margintools\.app/client$"), lambda r: r.fulfill(body=site("client.html"), content_type="text/html"))
    block_extras(pg)
    for theme in ("", "light", "graphite"):
        for w in (320, 390, 768, 821, 1180):
            pg.set_viewport_size({"width": w, "height": 800})
            pg.goto("https://margintools.app/client")
            pg.evaluate("t => { if (t) document.documentElement.dataset.theme = t }", theme)
            over = pg.evaluate("document.documentElement.scrollWidth - document.documentElement.clientWidth")
            check(f"fits {w} px {theme}", over <= 0, over)
    pg.goto("https://margintools.app/app"); pg.wait_for_url("https://margintools.app/client", timeout=5000)
    check("the old address opens the new one", pg.locator("#download").count() == 1)
    check("a link to the old address shows the same card", re.findall(r'og:image".*', site("app.html"))[0] in site("client.html"))
    check("the version is the one app.json says", pg.inner_text("#version") == app["version"])
    check("says how to update by hand, and from which version it does it itself", pg.inner_text("#update").startswith("Updating from 0.1.7? Quit Margin"))
    check("bugs go to Margin's Discord", pg.locator('main a[href="/discord"]').count() == 1 and pg.locator('main a[href*="issues/new"]').count() == 0)
    check("the picture loads", pg.evaluate("document.querySelector('.shot').naturalWidth") > 0)
    check("the picture isn't stretched", pg.evaluate("(() => { const i = document.querySelector('.shot'), r = i.getBoundingClientRect(); return Math.abs(r.width / r.height - i.naturalWidth / i.naturalHeight) < 0.02 })()"))
    check("the download is the newest release", pg.get_attribute("#download", "href").endswith("/releases/latest/download/MarginTools.zip"))
    links = pg.eval_on_selector_all("main a", "a => a.map(x => x.getAttribute('href'))")
    check("no empty links", all(l and l != "#" for l in links), links)
    check("What gets sent is a real place", 'id="what"' in site("upload.html"))
    check("no errors", not errors, errors)
    b.close()
print(f"test_app_page.py: {passed} passed, {failed} failed")
sys.exit(1 if failed else 0)
