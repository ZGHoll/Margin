"""Changing pages (the new look, 12/28/2026): every tab opens its page whole, quick clicks end on the last one with nothing
half faded, the browser's Back and Forward work, and so does the keyboard."""
import sys, time
from common import Results, say_yes, serve_site
from playwright.sync_api import sync_playwright

R = Results("tab speed"); ok = R.ok
WHOLE = """() => { const v = [...document.querySelectorAll('.k-page')].filter(x => !x.hidden), old = document.getElementById('top');
  return [MarginLook.page, v.length + (old.hidden ? 0 : 1), v.concat(old.hidden ? [] : [old]).every(x => getComputedStyle(x).opacity === '1' && !/k-(go|out|come)/.test(x.className))]; }"""
HOME = {"plan": "plan", "crafting": "crafting", "gathering": "routes", "prices": "prices", "dungeons": "dungeons", "raid": "raid"}
with sync_playwright() as p:
    b = p.chromium.launch()
    for w, h, phone in ((1280, 900, False), (390, 844, True)):
        c = b.new_context(viewport={"width": w, "height": h}, is_mobile=phone, has_touch=phone); serve_site(c)
        pg = c.new_page(); errors = []
        pg.on("pageerror", lambda e: errors.append(str(e)[:200]))
        pg.goto("https://margintools.app/", wait_until="domcontentloaded")
        say_yes(pg)
        pg.wait_for_function("() => document.querySelectorAll('.k-page:not([hidden]) ul.a li').length > 2", timeout=30000)
        tab = lambda t: pg.evaluate("t => document.querySelector(`.grp[data-group=${t}]`).click()", t)
        slow = []
        for t in ("crafting", "gathering", "prices", "dungeons", "raid", "plan"):
            at = time.time(); tab(t)
            pg.wait_for_function("t => MarginLook.page === t", arg=HOME[t], timeout=8000)
            slow.append((t, round(time.time() - at, 2)))
            pg.wait_for_timeout(450)
            st = pg.evaluate(WHOLE)
            ok(f"{w}: {t} opens whole", st == [HOME[t], 1, True], st)
            ok(f"{w}: {t}'s tab is the lit one", pg.evaluate("[...document.querySelectorAll('.grp.on')].map(x => x.dataset.group).join()") == t)
        ok(f"{w}: each within a second", max(x[1] for x in slow) < 1, slow)
        # quick clicks, one before the last has settled
        for t in ("raid", "prices", "crafting", "gathering", "dungeons", "prices"):
            tab(t); pg.wait_for_timeout(45)
        pg.wait_for_timeout(900)
        st = pg.evaluate(WHOLE)
        ok(f"{w}: quick clicks end on the last one", st == ["prices", 1, True], st)
        # small tabs that keep their old drawing, and back
        pg.evaluate("[...document.querySelectorAll('.sections .sec')].find(x => x.offsetParent && x.textContent === 'Disenchant').click()")
        pg.wait_for_timeout(900)
        st = pg.evaluate(WHOLE)
        ok(f"{w}: Disenchant opens whole", st == [None, 1, True] and pg.locator("#sec-disenchant").is_visible(), st)
        tab("raid"); pg.wait_for_timeout(700)
        pg.go_back(); pg.wait_for_timeout(900)
        ok(f"{w}: Back", pg.locator("#sec-disenchant").is_visible() and pg.evaluate(WHOLE)[1:] == [1, True], pg.evaluate(WHOLE))
        pg.go_forward(); pg.wait_for_timeout(900)
        ok(f"{w}: Forward", pg.evaluate(WHOLE) == ["raid", 1, True], pg.evaluate(WHOLE))
        pg.focus(".grp[data-group=crafting]"); pg.keyboard.press("Enter"); pg.wait_for_timeout(900)
        ok(f"{w}: from the keyboard", pg.evaluate(WHOLE) == ["crafting", 1, True], pg.evaluate(WHOLE))
        ok(f"{w}: no script errors", not errors, errors)
        c.close()
    b.close()
R.done()
