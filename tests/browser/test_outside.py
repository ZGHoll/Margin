"""The mouse over nothing (12/29/2026, an error a visitor's browser reported: "closest is not a function"): with the button held
and dragged out of the window, browsers say the mouse is over the page itself, which isn't an element. Nothing that listens to
the whole page may trip over that, and what those listeners are for still works."""
from playwright.sync_api import sync_playwright
from common import *

R = Results("the mouse over nothing"); ok = R.ok
FIRE = """kinds => { for (const k of kinds) document.dispatchEvent(new (k === 'focusin' ? FocusEvent : k.startsWith('pointer') ? PointerEvent : MouseEvent)(k, { bubbles: true, pointerType: 'mouse' })); }"""

with sync_playwright() as p:
    b = p.chromium.launch()
    c = b.new_context(viewport=dict(width=1280, height=900)); serve_site(c)
    c.add_init_script("try{localStorage.setItem('margin-landed2','1');localStorage.setItem('forever-region-yes','1')}catch(e){}")
    pg = c.new_page(); errs = []; pg.on("pageerror", lambda e: errs.append(str(e)))
    for sec in ("plan", "crafting", "prices", "raid"):
        pg.goto("https://margintools.app/" + sec, wait_until="domcontentloaded")
        pg.wait_for_function("() => document.body.dataset.page && !document.documentElement.classList.contains('opening')", timeout=20000)
        pg.wait_for_timeout(500); errs.clear()
        pg.evaluate("window.zz = 0; document.addEventListener('mouseover', e => { if (e.target === document) zz++; }, true)")
        pg.mouse.move(600, 420); pg.mouse.down(); pg.mouse.move(500, 300); pg.mouse.move(-40, -30); pg.mouse.move(-60, 200); pg.mouse.up(); pg.mouse.move(400, 300); pg.wait_for_timeout(150)
        ok(f"{sec}: dragged out of the window and back", not errs, (pg.evaluate("zz"), errs[:1])); errs.clear()
        pg.evaluate(FIRE, ["mouseover", "pointerover", "focusin", "click", "pointerdown"]); pg.wait_for_timeout(150)
        ok(f"{sec}: the page itself under the mouse, focused, clicked", not errs, errs[:2])
    b.close()
R.done()
