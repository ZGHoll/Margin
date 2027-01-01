"""Big monitors (12/28/2026, Zach at 4K: "looks... not great"): the page grows with the window (c.css, "grows"), fills it like a
normal one, and everything that follows the mouse or sits under a button is still in the right place."""
import re, time
from playwright.sync_api import sync_playwright
from common import *

R = Results("big monitors")
BOX = """s => { const e = [...document.querySelectorAll(s)].find(e => e.getBoundingClientRect().width && !e.closest('[hidden]')); if (!e) return null; const q = e.getBoundingClientRect(); return { l: q.left, t: q.top, r: q.right, b: q.bottom, w: q.width, h: q.height }; }"""
Z = "document.documentElement.currentCSSZoom || 1"


def visit(b, path, w, h, old=False, first=False):
    c = b.new_context(viewport=dict(width=w, height=h))
    serve_site(c)
    c.add_init_script("try { %slocalStorage.setItem('forever-region-yes', '1'); } catch (e) {}" % ("" if first else "localStorage.setItem('margin-landed2', '1'); "))
    if old: c.add_init_script("delete Element.prototype.currentCSSZoom")
    pg = c.new_page(); pg.errs = []
    pg.on("pageerror", lambda e: pg.errs.append(str(e)))
    pg.goto("https://margintools.app/" + path, wait_until="domcontentloaded")
    if not first: say_yes(pg); pg.wait_for_timeout(700)
    return c, pg


def near(a, b, by): return a is not None and b is not None and abs(a - b) <= by


def settled(pg, sel):
    """Where something ends up: it's looked at until it holds still (on a busy computer the arrow takes longer than any
    fixed wait; 12/28/2026: 2 pixels short, one run in a few). Given up on after 4 seconds, so one that never stops fails."""
    was = pg.evaluate(BOX, sel)
    same = 0
    for _ in range(27):
        pg.wait_for_timeout(150)
        now = pg.evaluate(BOX, sel)
        same = same + 1 if now == was else 0
        if same == 3: break   # (a busy computer can stop drawing for a moment, halfway there)
        was = now
    return was


with sync_playwright() as p:
    b = p.chromium.launch()
    # the page's letters come late, and the ones standing in for them are taller (12/29/2026): the arrow is still on its row
    c = b.new_context(viewport=dict(width=1440, height=900)); serve_site(c)
    late = site("look.css").replace('--sans: Barlow,', '--sans: Barlow, "Gabriola", "Noto Nastaliq Urdu", "DejaVu Sans",')
    c.route("**/look.css*", lambda r: r.fulfill(body=late, content_type="text/css"))
    c.route(re.compile(r"/fonts/barlow"), lambda r: (time.sleep(1.2), r.fallback()))
    c.add_init_script("try { localStorage.setItem('margin-landed2', '1'); localStorage.setItem('forever-region-yes', '1'); } catch (e) {}")
    pg = c.new_page(); pg.goto("https://margintools.app/crafting", wait_until="domcontentloaded"); say_yes(pg); pg.wait_for_timeout(4200)
    ptr = settled(pg, ".k-page .k-ptr"); on = pg.evaluate(BOX, ".k-page ul .on")
    R.ok("late letters: the arrow is on its row", bool(on and ptr) and near((on["t"] + on["b"]) / 2, (ptr["t"] + ptr["b"]) / 2, 0.6), (on, ptr)); c.close()
    # a small window made big, and the page never hears of it from the window (12/29/2026, Zach's screenshot: the price line kept the
    # small window's width, so its dot stood beside the marker and the dates): it goes by its own room
    LINE = """(() => { const c = document.querySelector('.k-mkt .k-ch[role=slider]'), m = s => { const q = c.querySelector(s).getBoundingClientRect(); return q.left + q.width / 2; }, r = c.getBoundingClientRect();
      return [m('.d') - c.querySelector('.k-hold').getBoundingClientRect().left, m('.e') - r.right, c.querySelector('.k-ax').lastElementChild.getBoundingClientRect().right - r.right].map(x => Math.round(x)); })()"""
    c = b.new_context(viewport=dict(width=1000, height=918)); serve_site(c)
    c.add_init_script("try { localStorage.setItem('margin-landed2', '1'); localStorage.setItem('forever-region-yes', '1'); } catch (e) {} window.addEventListener('resize', e => e.stopImmediatePropagation(), true)")
    pg = c.new_page(); pg.goto("https://margintools.app/prices", wait_until="domcontentloaded"); say_yes(pg); pg.wait_for_timeout(1500)
    for w, h in ((1000, 918), (2560, 1278), (1500, 900), (1500, 700), (390, 844)):
        pg.set_viewport_size(dict(width=w, height=h)); pg.wait_for_timeout(500)
        q = pg.locator(".k-mkt .k-ch[role=slider]").bounding_box(); pg.mouse.click(q["x"] + q["width"] * 0.8, q["y"] + q["height"] / 2); pg.wait_for_timeout(800)
        off = pg.evaluate(LINE)
        R.ok(f"prices, now {w}x{h}: the dot on its marker, the line and its dates to the edge", all(abs(x) <= 2 for x in off), off)
        ptr = settled(pg, ".k-mkt .k-ptr"); on = pg.evaluate(BOX, ".k-mkt ul .on")
        if ptr: R.ok(f"prices, now {w}x{h}: the arrow on its row", bool(on) and near((on["t"] + on["b"]) / 2, (ptr["t"] + ptr["b"]) / 2, 1), (on, ptr))
    # the heading takes a second line (a long day in a narrow window, 12/29/2026): the arrow goes down with its row
    pg.set_viewport_size(dict(width=1000, height=918)); pg.wait_for_timeout(500)
    tall = pg.evaluate("(() => { const u = document.querySelector('.k-mkt ul.k-ul'), a = u.offsetTop; document.querySelector('.k-mkt h1').textContent = 'Since a very long day in September'; return u.offsetTop - a; })()")
    ptr = settled(pg, ".k-mkt .k-ptr"); on = pg.evaluate(BOX, ".k-mkt ul .on")
    R.ok("prices, a heading of two lines: the arrow went along", tall > 20 and bool(on and ptr) and near((on["t"] + on["b"]) / 2, (ptr["t"] + ptr["b"]) / 2, 1), (tall, on, ptr))
    tops = set()
    for at in (0.05, 0.4, 0.8, 0.97):
        q = pg.locator(".k-mkt .k-ch[role=slider]").bounding_box(); pg.mouse.click(q["x"] + q["width"] * at, q["y"] + q["height"] / 2); pg.wait_for_timeout(500)
        tops.add(pg.evaluate("document.querySelector('.k-mkt ul.k-ul').offsetTop"))
    R.ok("prices, 1000 wide: the list stays put whatever the day", len(tops) == 1, tops)
    c.close()
    # a normal window: nothing is scaled
    c, pg = visit(b, "plan", 1920, 950)
    R.ok("1920: as it was", pg.evaluate(Z) == 1); c.close()
    # each big one: scaled, no sideways scroll, the arrow on its row, the first screen of Plan whole
    for w, h, want in ((2560, 1284, 1.4), (3840, 1950, 2.05), (3440, 1300, 1.6), (2560, 900, 1)):
        c, pg = visit(b, "plan", w, h)
        z, m = pg.evaluate(Z), f"{w}x{h}"
        R.ok(f"{m}: grows", near(z, want, 0.01), z)
        for n in ("plan", "crafting", "routes", "prices", "dungeons", "raid", "call", "addon"):
            if n != "plan": pg.goto("https://margintools.app/" + n, wait_until="domcontentloaded"); say_yes(pg); pg.wait_for_timeout(450)
            R.ok(f"{m} {n}: no sideways scroll", pg.evaluate("document.documentElement.scrollWidth - innerWidth") <= 0)
            bar = pg.evaluate(BOX, "header.topbar"); R.ok(f"{m} {n}: the header is the window's width", near(bar["w"], pg.evaluate("document.documentElement.clientWidth"), 1.5), bar)
            ptr = settled(pg, ".k-page .k-ptr"); on = pg.evaluate(BOX, ".k-page ul .on")
            if on and ptr and n != "call": R.ok(f"{m} {n}: the arrow is on its row", near((on["t"] + on["b"]) / 2, (ptr["t"] + ptr["b"]) / 2, 2), (on, ptr))
            if n == "plan" and z > 1:
                st = pg.evaluate(BOX, ".k-page .k-st"); R.ok(f"{m}: the picture ends with the window", near(st["b"], h, 2) and near(st["r"], w, 20), st)
                cap = pg.evaluate(BOX, ".k-page .k-cap"); R.ok(f"{m}: its details are in view", cap["b"] <= h and cap["t"] > st["t"], cap)
                ends = pg.evaluate("[...document.querySelectorAll('.k-plan .k-ul li')].map(l => l.getBoundingClientRect()).reduce((a, q) => [Math.min(a[0], q.left), Math.max(a[1], q.right)], [1e9, 0])")
                R.ok(f"{m}: most of the window is used, as much left as right", (ends[1] - ends[0]) / w > (0.5 if w == 3440 else 0.7) and near(ends[0], w - ends[1], 24), ends)
        R.ok(f"{m}: no errors", not pg.errs, pg.errs[:2]); c.close()

    # what follows the mouse, at Zach's size
    c, pg = visit(b, "crafting", 2560, 1284)
    z = pg.evaluate(Z)
    pg.click("#houseChange"); pg.wait_for_timeout(350)
    chip, pop = pg.evaluate(BOX, "#houseChange"), pg.evaluate(BOX, "#housePop")
    R.ok("the auction house panel opens under its button", pop and (near(pop["l"], chip["l"], 3) or near(pop["r"], 2560 - 12 * z, 3) and pop["l"] < chip["l"]) and 0 < pop["t"] - chip["b"] < 30 and pop["b"] <= 1284, (chip, pop))
    pg.keyboard.press("Escape"); pg.wait_for_timeout(250)
    ch = pg.evaluate(BOX, ".k-page .k-chart svg")
    gaps = pg.evaluate("[...document.querySelectorAll('.k-page .k-chart svg .a')].find(e => e.getBoundingClientRect().width && !e.closest('[hidden]')).getAttribute('d').split('L').length - 1")   # (a craft that's new here has only a few days, 12/29/2026)
    for f in (0.25, 0.8):
        x = ch["l"] + ch["w"] * f
        pg.mouse.move(x, ch["t"] + ch["h"] / 2, steps=3); pg.wait_for_timeout(120)
        dot = pg.evaluate(BOX, ".k-page .k-chart circle")
        R.ok(f"the profit line's dot is under the mouse at {f}", dot and near((dot["l"] + dot["r"]) / 2, x, ch["w"] / gaps / 2 + 6), (x, dot, gaps))
    row = pg.locator(".k-page ul li button").nth(4); q = row.bounding_box()
    pg.mouse.move(q["x"] + 60, q["y"] + q["height"] / 2, steps=4); pg.wait_for_timeout(700)
    ptr = settled(pg, ".k-page .k-ptr"); R.ok("the arrow follows to another row", near((ptr["t"] + ptr["b"]) / 2, q["y"] + q["height"] / 2, 2), (q, ptr))
    # a smaller window again: back to normal, everything still lined up
    pg.set_viewport_size(dict(width=1500, height=900)); pg.wait_for_timeout(900)
    on, ptr = pg.evaluate(BOX, ".k-page ul .on"), pg.evaluate(BOX, ".k-page .k-ptr")
    R.ok("made smaller: normal size, arrow on its row", pg.evaluate(Z) == 1 and near((on["t"] + on["b"]) / 2, (ptr["t"] + ptr["b"]) / 2, 2), (on, ptr))
    R.ok("no errors", not pg.errs, pg.errs[:2]); c.close()

    c, pg = visit(b, "prices", 2560, 1284)
    ch = pg.locator(".k-ch[role=slider]").bounding_box(); x = ch["x"] + ch["width"] * 0.4
    pg.mouse.move(ch["x"] + ch["width"] - 8, ch["y"] + 120); pg.mouse.down(); pg.mouse.move(x, ch["y"] + 120, steps=8); pg.wait_for_timeout(500)
    v = pg.locator(".k-ch[role=slider]"); now, top = float(v.get_attribute("aria-valuenow")), float(v.get_attribute("aria-valuemax"))
    pg.mouse.up()
    R.ok("the day pulled back is the one under the mouse", abs(now / top - 0.4) < 0.06, (now, top)); R.ok("no errors", not pg.errs, pg.errs[:2]); c.close()

    c, pg = visit(b, "raid", 2560, 1284)
    src, slot = pg.evaluate(BOX, ".k-raid ul li img"), pg.evaluate(BOX, ".k-raid .k-s[data-k]")
    fly = pg.evaluate("""() => new Promise(r => { new MutationObserver((m, o) => { const f = document.querySelector('.k-fly'); if (!f) return; o.disconnect(); f.getAnimations().forEach(a => a.pause()); requestAnimationFrame(() => {
      const an = f.getAnimations()[0]; an.currentTime = 0; const s = f.getBoundingClientRect(); an.currentTime = 379.9; const e = f.getBoundingClientRect(); an.play(); r([s.left, s.top, s.width, e.left, e.top, e.width]); }); }).observe(document.body, { childList: true });
      document.querySelector('.k-raid ul li .k-t, .k-raid ul li button').click(); setTimeout(() => r(null), 1500); })""")
    R.ok("an item packed flies from its row to its slot", fly and near(fly[0], src["l"], 4) and near(fly[1], src["t"], 4) and near(fly[3], slot["l"], 4) and near(fly[4], slot["t"], 4), (src, slot, fly))
    R.ok("no errors", not pg.errs, pg.errs[:2]); c.close()

    # the first visit's arrow comes round and hits the big number
    c, pg = visit(b, "plan", 2560, 1284, first=True)
    end = pg.evaluate("""() => new Promise(r => { const t = Date.now(), go = () => { const s = document.querySelector('.k-land svg'); const a = s && s.getAnimations()[0]; if (!a) { Date.now() - t > 9000 ? r(null) : requestAnimationFrame(go); return; }
      const f = a.effect.getKeyframes().pop().transform.match(/-?[\\d.]+/g).map(Number), z = document.documentElement.currentCSSZoom || 1, q = document.querySelector('.k-plan .k-ans b').getBoundingClientRect(); r([f[1] * z, f[2] * z, q.right + 14 * z, q.top + q.height / 2]); }; go(); })""")
    R.ok("the first arrow lands by the number", end and near(end[0], end[2], 8) and near(end[1], end[3], 6), end); c.close()

    # a browser that scales in its own way: left at its normal size
    c, pg = visit(b, "plan", 2560, 1284, old=True)
    R.ok("an older browser: normal size, no sideways scroll", pg.evaluate("getComputedStyle(document.documentElement).zoom") == "1" and pg.evaluate("document.documentElement.scrollWidth - innerWidth") <= 0); c.close()
    b.close()
R.done()
