"""Item names (12/28/2026, Zach: "Tooltips need to work and item rarity colors need to be populated throughout"): on every page a name
wears its rarity's colour and is a link Wowhead's tooltip script can find, while a click still does what its row does. The
script itself is stood in for here (same rules: a link within five steps up, its box at the mouse, in window pixels)."""
from playwright.sync_api import sync_playwright
from common import *

R = Results("item names")
TIPS = """window.WH = { Tooltips: { hide() { box.style.display = 'none'; } } }; const box = document.createElement('div'); box.className = 'wowhead-tooltip'; box.innerHTML = '<table><tr><td>An item</td></tr></table>';
box.style.cssText = 'position:absolute;display:none;visibility:visible'; document.body.append(box);
document.addEventListener('mouseover', e => { let t = e.target; for (let k = 0; t && k < 5; k++, t = t.parentNode) if (t.nodeName === 'A' && /item=/.test(t.href)) { const put = m => { box.style.left = m.pageX + 15 + 'px'; box.style.top = m.pageY + 15 + 'px'; };
  box.style.display = 'block'; box.dataset.id = t.href.split('item=')[1]; put(e); t.onmousemove = put; t.onmouseout = () => WH.Tooltips.hide(); return; } });"""
TIP = "(() => { const b = document.querySelector('.wowhead-tooltip'); if (!b || getComputedStyle(b).display === 'none') return null; const q = b.getBoundingClientRect(); return { id: b.dataset.id, x: q.x, y: q.y }; })()"
# every name on the page: does it wear the colour icons.json says?
WRONG = """() => { const q = MarginApp.icons.q, out = []; document.querySelectorAll('.k-page:not([hidden]) .k-tip').forEach(a => { const id = a.href.split('item=')[1], c = +(a.className.match(/\\bq(\\d)\\b/) || [])[1]; if (q[id] !== undefined && c !== q[id]) out.push([id, a.textContent, c, q[id]]); }); return out; }"""
ROW = {"plan": ".k-lf ul.b li:nth-child(1)", "crafting": ".k-lf ul li:nth-child(2)", "prices": ".k-lf ul li:nth-child(3)", "raid": ".k-lf ul li:nth-child(2)"}


def visit(b, w, h, touch=False):
    c = b.new_context(viewport=dict(width=w, height=h), has_touch=touch, is_mobile=touch)
    serve_site(c)
    c.route("https://wow.zamimg.com/js/tooltips.js*", lambda r: r.fulfill(body=TIPS, content_type="application/javascript"))
    c.add_init_script("try { localStorage.setItem('margin-landed2', '1'); localStorage.setItem('forever-region-yes', '1'); } catch (e) {}")
    pg = c.new_page(); pg.errs = []
    pg.on("pageerror", lambda e: pg.errs.append(str(e)))
    return c, pg


def go(pg, name):
    pg.goto("https://margintools.app/" + name, wait_until="domcontentloaded"); say_yes(pg); pg.wait_for_timeout(700)


with sync_playwright() as p:
    b = p.chromium.launch()
    for w, h in ((1440, 900), (2560, 1284)):
        c, pg = visit(b, w, h); m = f"{w}: "
        for name, row in ROW.items():
            go(pg, name)
            a = pg.locator(f".k-page:not([hidden]) {row} .k-nm .k-tip").first
            R.ok(m + name + ": the names are there", a.count() == 1)
            if not a.count(): continue
            q, want = a.bounding_box(), a.get_attribute("href").split("item=")[1]
            x, y = q["x"] + min(20, q["width"] / 2), q["y"] + q["height"] / 2
            pg.mouse.move(x - 3, y - 2); pg.mouse.move(x, y); pg.wait_for_timeout(120)
            t = pg.evaluate(TIP)
            R.ok(m + name + ": pointing at a name shows its tooltip", t and t["id"] == want, (t, want))
            R.ok(m + name + ": right beside the mouse", t and abs(t["x"] - x - 15) < 3 and abs(t["y"] - y - 15) < 3, (t, x, y))
            i = pg.locator(f".k-page:not([hidden]) {row} .k-t").first.bounding_box()
            if not i: continue   # (Plan's row of arrows has no icons on a big screen)
            pg.mouse.move(i["x"] + i["width"] / 2, i["y"] + i["height"] / 2); pg.wait_for_timeout(80)
            t = pg.evaluate(TIP); R.ok(m + name + ": and at its icon", t and t["id"] == want, t)
            R.ok(m + name + ": every name in its rarity's colour", not pg.evaluate(WRONG), pg.evaluate(WRONG)[:4])
        # a click does what the row does: nothing opens, the row is the one picked, and it has the keyboard
        go(pg, "crafting")
        a = pg.locator(".k-page:not([hidden]) .k-lf ul li:nth-child(4) .k-nm .k-tip").first; name = a.text_content(); a.click(); pg.wait_for_timeout(500)
        R.ok(m + "a click on a name picks its row", pg.locator(".k-page:not([hidden]) .k-st .k-ly.on h2, .k-page:not([hidden]) .k-st h2").last.text_content() == name, name)
        R.ok(m + "and stays on the page", len(c.pages) == 1 and pg.url.startswith("https://margintools.app/"), pg.url)
        R.ok(m + "and the row has the keyboard", pg.evaluate("document.activeElement.classList.contains('k-row')"))
        # the page scrolling under a mouse that lies still isn't pointing at anything
        pg.mouse.move(5, h - 5); go(pg, "prices"); q = pg.locator(".k-page:not([hidden]) .k-lf ul li:nth-child(5) .k-nm .k-tip").first.bounding_box()
        pg.mouse.move(q["x"] + 10, q["y"] - 14); pg.wait_for_timeout(150); pg.evaluate("window.WH.Tooltips.hide()"); pg.mouse.wheel(0, 18); pg.wait_for_timeout(500)
        R.ok(m + "scrolling under a still mouse shows no tooltip", pg.evaluate(TIP) is None, pg.evaluate(TIP))
        # Plan's sentence about what you watch: a name there goes to that item on Prices
        pg.evaluate("localStorage.setItem('margin-watch', JSON.stringify({ 13468: 1 }))"); pg.goto("https://margintools.app/plan", wait_until="domcontentloaded"); pg.wait_for_timeout(2200)
        a = pg.locator(".k-since:not([hidden]) .k-tip").first
        if a.count():
            name = a.text_content(); a.click(); pg.wait_for_timeout(1200)
            R.ok(m + "Plan's sentence goes to the item on Prices", pg.locator(".k-page:not([hidden]) .k-px h2").text_content() == name, name)
            R.ok(m + "and no tooltip is left behind", pg.evaluate(TIP) is None)
        R.ok(m + "no script errors", not pg.errs, pg.errs[:3]); c.close()
    # drawn before the icons and rarities were in: they fill in when those arrive
    c, pg = visit(b, 1440, 900); held = []
    c.route("**/icons.json*", lambda r: held.append(r))
    go(pg, "crafting"); pg.wait_for_timeout(6000)
    before = pg.evaluate("document.querySelectorAll('.k-page:not([hidden]) .k-lf li img').length")
    for r in held: r.fallback()
    pg.wait_for_timeout(2500)
    R.ok("late icons: there once they're in", pg.evaluate("document.querySelectorAll('.k-page:not([hidden]) .k-lf li img').length") > 5, before)
    R.ok("late icons: the colours too", not pg.evaluate(WRONG), pg.evaluate(WRONG)[:4])
    R.ok("late icons: the picked row is still lit", pg.locator(".k-page:not([hidden]) .k-lf li .k-row.on").count() == 1); c.close()
    # a phone: a tap on a name opens the item as the row does, never Wowhead's own box
    c, pg = visit(b, 390, 844, True); go(pg, "crafting")
    a = pg.locator(".k-page:not([hidden]) .k-lf ul li:nth-child(2) .k-nm .k-tip").first
    R.ok("phone: the tooltip script leaves a row's tap alone", a.get_attribute("data-disable-wowhead-touch-tooltip") == "true")
    a.tap(); pg.wait_for_timeout(700)
    R.ok("phone: a tap opens its card", pg.locator(".k-sheet h2, .k-sh h2").first.is_visible() and len(c.pages) == 1); c.close()
    b.close()
R.done()
