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


# how much of a row lies under another one while both can be read, at worst (0 to 1)
# (two pictures in a row, or one bad one: a busy computer can show a single one where a fading name is still a little too clear,
# 0.33 once in three runs on GitHub, 12/29/2026)
PILE = """s => { window.PILE = 0; window.PILING = true; const f = () => {
  const L = [...document.querySelectorAll(s + ' .k-ul li')].map(l => [l.getBoundingClientRect().top, +getComputedStyle(l).opacity, l.offsetHeight]).filter(x => x[1] > .3).sort((a, b) => a[0] - b[0]);
  let now = 0; for (let i = 1; i < L.length; i++) now = Math.max(now, (L[i - 1][0] + L[i - 1][2] - L[i][0]) / L[i][2] * Math.min(L[i][1], L[i - 1][1]));
  PILE = Math.max(PILE, now > .6 ? now : Math.min(now, window.PILED || 0)); window.PILED = now;
  if (window.PILING) requestAnimationFrame(f); }; requestAnimationFrame(f); }"""


def piles(pg, mid):
    """The day dragged through the month: the rows hold still, then find their order once, never on top of each other."""
    chart, hold = pg.locator(".k-page .k-ch").bounding_box(), pg.locator(".k-page .k-hold").bounding_box()
    y = hold["y"] + hold["height"] - 12
    x = lambda t: chart["x"] + chart["width"] * t
    names = lambda: pg.evaluate("[...document.querySelectorAll('.k-mkt li:not(.out)')].sort((a, b) => a.getBoundingClientRect().top - b.getBoundingClientRect().top).map(l => l.querySelector('b').textContent)")
    held, item = names(), pg.evaluate(HEAD, ".k-mkt .k-px h2")
    pg.evaluate(PILE, ".k-mkt")
    pg.mouse.move(hold["x"] + hold["width"] / 2, y); pg.mouse.down()
    for i in range(1, 41):
        pg.mouse.move(x(.95 - .8 * i / 40), y); pg.wait_for_timeout(9)
        if i == 25: R.ok("prices: the rows hold still while the day moves", names() == held, (held[:4], names()[:4]))
    pg.wait_for_timeout(900)
    R.ok("prices: and find their order when it rests", names() != held and len(names()) == len(held), names())
    R.ok("prices: the item you're looking at stays", pg.evaluate(HEAD, ".k-mkt .k-px h2") == item and item in names(), (item, names()))
    pg.mouse.up(); pg.wait_for_timeout(500)
    worst = pg.evaluate("() => { PILING = false; return PILE; }")
    R.ok("prices: no name on top of another", worst < .3, round(worst, 2))
    pg.keyboard.press("End"); pg.wait_for_timeout(200)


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
            piles(pg, mid)
            t = pg.evaluate("T => document.querySelector(T).innerText", ".k-page:not([hidden])")
            R.ok("prices: a first visit isn't told about a last one", "last visit" not in t, t[:200])
    # the skill slider: the list follows, and once it rests it stays put (it blinked when the rows were put in order, 12/28/2026)
    pg.evaluate("MarginApp.go('routes')"); pg.wait_for_timeout(1500)
    q = pg.locator(".k-far input[type=range]").bounding_box()
    y, at = q["y"] + q["height"] / 2, lambda t: q["x"] + 9 + (q["width"] - 18) * t
    pg.mouse.move(at(1), y); pg.mouse.down()
    for i in range(1, 51): pg.mouse.move(at(1 - .5 * i / 50), y); pg.wait_for_timeout(9)
    pg.wait_for_timeout(500)
    for i in range(1, 31): pg.mouse.move(at(.5 + .3 * i / 30), y); pg.wait_for_timeout(9)
    pg.mouse.up(); pg.wait_for_timeout(800)
    low = pg.evaluate("""() => new Promise(done => { let low = 1; const t = performance.now(), f = () => { document.querySelectorAll('.k-far .k-ul li').forEach(l => { low = Math.min(low, +getComputedStyle(l).opacity); });
      if (performance.now() - t < 1300) requestAnimationFrame(f); else done(low); }; f(); })""")
    R.ok("gathering: the list doesn't blink after the slider rests", low > .98, low)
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
