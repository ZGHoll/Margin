"""margintools.app/item/<number> goes to the item's own page; an unknown number stays on Page not found."""
from playwright.sync_api import sync_playwright
from common import site, Results
R = Results("item by number")
with sync_playwright() as p:
    b = p.chromium.launch()
    pg = b.new_context().new_page()
    errs = []
    pg.on("pageerror", lambda e: errs.append(str(e)[:150]))
    for path in ("/item/13468", "/item/999999999", "/item/13468x"):
        pg.route("https://margintools.app" + path, lambda r: r.fulfill(status=404, body=site("404.html"), content_type="text/html"))
    pg.route("**/404.js*", lambda r: r.fulfill(body=site("404.js"), content_type="application/javascript"))
    pg.route("**/static.cloudflareinsights.com/**", lambda r: r.abort())   # a check is never counted as a visit (12/20/2026:
    # /item/999999999 and /item/13468x were 140 of the week's 342 visits)
    pg.route("**/margin-upload.margintoolsapp.workers.dev/error*", lambda r: r.abort())   # never report a check's errors to the live alerts
    pg.route("**/history/names.json*", lambda r: r.fulfill(body='{"items":{"13468":["Black Lotus",2,"black-lotus"],"5":["Bad",1,"../x"]}}', content_type="application/json"))
    pg.route("https://margintools.app/item/black-lotus", lambda r: r.fulfill(body="<title>Black Lotus</title>ok", content_type="text/html"))
    pg.goto("https://margintools.app/item/13468", wait_until="networkidle"); pg.wait_for_timeout(500)
    R.ok("a known number goes to the item's page", pg.url.endswith("/item/black-lotus"), pg.url)
    pg.goto("https://margintools.app/item/999999999", wait_until="networkidle"); pg.wait_for_timeout(400)
    R.ok("an unknown number stays on Page not found", pg.url.endswith("/item/999999999") and "not found" in pg.title().lower(), pg.url)
    pg.goto("https://margintools.app/item/13468x", wait_until="networkidle"); pg.wait_for_timeout(300)
    R.ok("only whole numbers are looked up", pg.url.endswith("/item/13468x"))
    R.ok("no script errors", not errs, errs[:2])
    b.close()
R.done()
