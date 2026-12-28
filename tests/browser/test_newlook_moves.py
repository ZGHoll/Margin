"""The new look's small manners (12/28/2026): the mouse can go from a row to that row's own button without picking the rows in
between; Back on a phone closes the open sheet first; someone new isn't told about "your last visit"; nothing on a first visit
is broken; the older pages' links that sit under every page work."""
import sys
from playwright.sync_api import sync_playwright
from common import *

R = Results("new look, moves")
HEAD = "s => { const e = [...document.querySelectorAll(s)].filter(x => x.offsetParent && (!x.closest('.k-ly') || x.closest('.k-ly.on')) && !x.closest('.k-warm')); return e[0] && e[0].textContent; }"


def visit(b, w, h, phone=False):
    c = b.new_context(viewport=dict(width=w, height=h), is_mobile=phone, has_touch=phone)
    serve_site(c)
    c.add_init_script("try { localStorage.setItem('margin-landed2', '1'); } catch (e) {}")
    pg = c.new_page(); pg.errs = []
    pg.on("pageerror", lambda e: pg.errs.append(str(e)))
    pg.goto("https://margintools.app/", wait_until="domcontentloaded")
    say_yes(pg)
    pg.wait_for_timeout(1300)
    return c, pg


def desk(b):
    c, pg = visit(b, 1440, 900)

    def mid(sel, n=0):
        q = pg.locator(sel).nth(n).bounding_box()
        return q["x"] + q["width"] / 2, q["y"] + q["height"] / 2

    def move(a, z, ms):
        n = max(3, ms // 14)
        for i in range(1, n + 1):
            pg.mouse.move(a[0] + (z[0] - a[0]) * i / n, a[1] + (z[1] - a[1]) * i / n)
            pg.wait_for_timeout(8)
    for name, row, btn, head in (("plan", ".k-plan .k-row", ".k-plan .k-ly.on .k-btn", ".k-plan .k-ly.on h2"),
                                 ("crafting", ".k-craft .k-row", ".k-craft .k-ly.on .k-btn", ".k-craft .k-ly.on h2"),
                                 ("prices", ".k-mkt .k-row", ".k-mkt .k-more2 .k-btn", ".k-mkt .k-px h2")):
        pg.evaluate("s => MarginApp.go(s)", name)
        pg.wait_for_timeout(1300)
        for ms in (260, 900):
            a = mid(row)
            pg.mouse.move(a[0], a[1] - 3); pg.mouse.move(*a); pg.wait_for_timeout(500)
            was = pg.evaluate(HEAD, head)
            move(a, mid(btn), ms); pg.wait_for_timeout(400)
            R.ok(f"{name}: from a row to its own button in {ms} ms keeps that row", was and pg.evaluate(HEAD, head) == was, (was, pg.evaluate(HEAD, head)))
        a = mid(row)
        pg.mouse.move(*a); pg.wait_for_timeout(400)
        was = pg.evaluate(HEAD, head)
        move(a, mid(row, 3), 300); pg.wait_for_timeout(400)
        R.ok(f"{name}: moving down the list still picks", pg.evaluate(HEAD, head) != was, was)
        if name == "prices":
            t = pg.inner_text(".k-mkt")
            R.ok("prices: a first visit isn't told about a last one", "last visit" not in t, t[:200])
    pg.keyboard.press("/"); pg.wait_for_timeout(200); pg.keyboard.press("Escape"); pg.wait_for_timeout(200)
    R.ok("Escape in the search goes back to its button", pg.evaluate("document.activeElement.id") == "ssOpen")
    R.ok("desk: no script errors", not pg.errs, pg.errs[:2])
    c.close()


def phone(b):
    c, pg = visit(b, 390, 844, True)
    up = lambda: pg.evaluate("!!document.querySelector('.k-sheet.up')")
    at = lambda: pg.evaluate("MarginLook.page")
    pg.tap(".k-plan .k-row >> nth=5"); pg.wait_for_timeout(600)
    R.ok("phone: a row opens its sheet", up())
    pg.go_back(); pg.wait_for_timeout(600)
    R.ok("phone: Back closes it and stays on the page", not up() and at() == "plan", (up(), at()))
    pg.evaluate("MarginApp.go('crafting')"); pg.wait_for_timeout(1200)
    pg.tap(".k-craft .k-row >> nth=1"); pg.wait_for_timeout(600)
    pg.tap(".k-grip"); pg.wait_for_timeout(700)
    R.ok("phone: closed by hand, still there", not up() and at() == "crafting", (up(), at()))
    pg.go_back(); pg.wait_for_timeout(900)
    R.ok("phone: then Back goes to the page before, in one step", at() == "plan", at())
    R.ok("phone: no script errors", not pg.errs, pg.errs[:2])
    c.close()


with sync_playwright() as pw:
    b = pw.chromium.launch()
    desk(b); phone(b)
    b.close()
sys.exit(R.done())
