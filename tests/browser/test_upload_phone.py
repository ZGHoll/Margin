"""Upload on a phone (touch only): codes only. No file sync card or file picker; a short note says where automatic
sync runs. A desktop stays as it was."""
from playwright.sync_api import sync_playwright
from common import site, Results
R = Results("upload on a phone")
def serve(f, ct):
    body = site(f)
    return lambda r: r.fulfill(body=body, content_type=ct)
with sync_playwright() as p:
    b = p.chromium.launch()
    for label, phone in (("phone", True), ("desktop", False)):
        ctx = b.new_context(viewport={"width": 390 if phone else 1280, "height": 800}, is_mobile=phone, has_touch=phone)
        pg = ctx.new_page()
        errs = []
        pg.on("pageerror", lambda e: errs.append(str(e)[:150]))
        pg.route("**/static.cloudflareinsights.com/**", lambda r: r.abort())
        pg.route("**/margin-upload.margintoolsapp.workers.dev/error*", lambda r: r.abort())   # never report a check's errors to the live alerts
        for f, ct in (("upload.html", "text/html"), ("upload.js", "application/javascript"), ("sync.js", "application/javascript"), ("theme.js", "application/javascript"),
                      ("style.css", "text/css"), ("c.css", "text/css"), ("doc.css", "text/css")):
            pg.route("**/" + f + "*", serve(f, ct))
        pg.goto("https://margintools.app/upload.html", wait_until="networkidle")
        pg.wait_for_timeout(400)
        vis = lambda sel: pg.locator(sel).is_visible()
        if phone:
            R.ok("phone: the note shows", vis("#phoneCard") and "on your phone" in pg.locator("#phoneCard").inner_text().lower())
            R.ok("phone: no file sync card", not vis("#autoCard"))
            R.ok("phone: no file picker link", not vis("#choose"))
            R.ok("phone: the lead and the box talk about codes only", "MarginScanner.lua" not in pg.locator("#lead").inner_text()
                 and "drop" not in pg.locator("#code").get_attribute("placeholder"))
            R.ok("phone: the hint", pg.locator("#hint").inner_text() == "Paste your code.", pg.locator("#hint").inner_text())
            pg.fill("#code", "not a code")
            R.ok("phone: typing still works (Upload wakes up or says why)", vis("#go"))
            R.ok("phone: no sideways scrolling", pg.evaluate("document.documentElement.scrollWidth") <= 391)
        else:
            R.ok("desktop: file sync card as before", vis("#autoCard") and not vis("#phoneCard"))
            R.ok("desktop: file picker link as before", vis("#choose"))
            R.ok("desktop: the hint as before", "drop your file" in pg.locator("#hint").inner_text())
        R.ok(f"{label}: no script errors", not errs, errs[:2])
        ctx.close()
    b.close()
R.done()
