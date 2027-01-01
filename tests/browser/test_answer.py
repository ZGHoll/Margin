"""Plan's one answer (01/01/2027, Zach's pick of four layouts): the best thing fills the page, and everything else that pays is a
row of joined arrows under it. The row fits at every width, a pick changes the page, the way up to the button picks nothing,
and phones keep their list."""
import re
from playwright.sync_api import sync_playwright
from common import *

R = Results("plan, one answer")
ROWS = """() => [...document.querySelectorAll('.k-plan .k-ul')].map(u => [...u.querySelectorAll('li:not(.out)')].map(l => { const q = l.getBoundingClientRect(), b = l.firstElementChild, n = b.querySelector('.k-nm b'), v = b.querySelector('.k-v').getBoundingClientRect(), t = n.getBoundingClientRect();
  const words = document.createRange(); words.selectNodeContents(n); const w = words.getBoundingClientRect();
  return { l: q.left, r: q.right, t: q.top, b: q.bottom, top: t.top, low: v.bottom, wide: w.right, name: n.textContent, on: b.classList.contains('on') }; }).sort((a, b) => a.l - b.l || a.t - b.t))"""
BOX = "s => { const e = document.querySelector(s); if (!e || !e.getBoundingClientRect().width) return null; const q = e.getBoundingClientRect(); return [q.left, q.top, q.right, q.bottom]; }"
ON = ".k-plan .k-ly.on "


def visit(b, w, h, plan=None, phone=False, yes=True):
    c = b.new_context(viewport=dict(width=w, height=h), is_mobile=phone, has_touch=phone)
    serve_site(c)
    c.add_init_script("try { localStorage.setItem('margin-landed2', '1'); %s if (%s) localStorage.setItem('margin-plan', %s); } catch (e) {}" % ("localStorage.setItem('forever-region-yes', '1');" if yes else "", json.dumps(bool(plan)), json.dumps(json.dumps(plan))))
    pg = c.new_page(); pg.errs = []
    pg.on("pageerror", lambda e: pg.errs.append(str(e)))
    pg.goto("https://margintools.app/plan", wait_until="domcontentloaded")
    if yes: say_yes(pg)
    pg.wait_for_function("() => document.querySelectorAll('.k-plan .k-row').length > 4 && document.querySelector('.k-plan .k-ly.on')", timeout=30000)
    pg.wait_for_timeout(900)
    return c, pg


def fits(pg, m, w, h):
    L = pg.evaluate(ROWS)
    R.ok(f"{m}: both kinds are there, Flips too", all(len(x) >= 1 for x in L) and sum(map(len, L)) >= 4, [len(x) for x in L])
    for x in L:
        R.ok(f"{m}: side by side, each joined to the next", all(abs(a["r"] - b["l"] - 17) < 1.5 for a, b in zip(x, x[1:])) and len({round(a["t"]) for a in x}) == 1, x[:3])
        R.ok(f"{m}: every name and number inside its arrow", all(a["top"] >= a["t"] - 1 and a["low"] <= a["b"] + 1 and a["wide"] <= a["r"] - 2 for a in x), [a for a in x if a["wide"] > a["r"] - 2 or a["low"] > a["b"] + 1][:2])
    left, right = L[0][0]["l"], L[-1][-1]["r"]
    R.ok(f"{m}: as much room left as right", abs(left - (w - right)) < 20, (left, w - right))
    R.ok(f"{m}: the whole row is on the screen", L[0][0]["b"] <= h, L[0][0]["b"])
    R.ok(f"{m}: no sideways scroll", pg.evaluate("document.documentElement.scrollWidth - innerWidth") <= 0)
    return L


def every(pg, m):
    """Each pick in turn: its name and its number are the page's, and its words stand clear of the heading, the bar and the row."""
    for k in range(pg.locator(".k-plan .k-row").count()):
        pg.evaluate("k => document.querySelectorAll('.k-plan .k-row')[k].click()", k); pg.wait_for_timeout(420)
        q = pg.evaluate("""() => { const r = document.querySelector('.k-plan .k-row.on'), l = document.querySelector('.k-plan .k-ly.on'); return [r.querySelector('b').textContent, l.querySelector('h2').textContent, r.querySelector('.k-v').textContent, l.querySelector('.k-ans b').textContent]; }""")
        cap, sub, row, bar = pg.evaluate(BOX, ON + ".k-cap"), pg.evaluate(BOX, ".k-plan .k-sub"), pg.evaluate(BOX, ".k-plan h3"), pg.evaluate(BOX, ON + ".k-stk")
        words = pg.evaluate("Math.max(...[...document.querySelectorAll('.k-plan .k-ly.on .k-cap > *')].map(e => { const g = document.createRange(); g.selectNodeContents(e); return g.getBoundingClientRect().right; }))")
        R.ok(f"{m}: {q[0]}: its own name and number", q[0] == q[1] and q[2] == q[3] and len(q[3]) > 0, q)
        R.ok(f"{m}: {q[0]}: its words stand clear", cap[1] >= sub[3] - 1 and cap[3] <= row[1] + 1 and (not bar or words <= bar[0]), (cap, sub, row, bar, words))


with sync_playwright() as p:
    b = p.chromium.launch()
    for w, h in ((1899, 900), (1440, 780), (1180, 720), (1000, 640), (861, 620)):
        c, pg = visit(b, w, h); m = f"{w}x{h}"
        fits(pg, m, w, h); every(pg, m)
        R.ok(f"{m}: no errors", not pg.errs, pg.errs[:2]); c.close()
    # a gatherer: a route's loop is drawn clear of the words
    c, pg = visit(b, 1440, 800, plan=dict(skills=dict(Herbalism=300), level=60, group="group", set=1))
    k = pg.evaluate("[...document.querySelectorAll('.k-plan .k-row')].findIndex(r => / herbs$/.test(r.querySelector('b').textContent))")
    R.ok("a gatherer has a herb route", k >= 0, k)
    if k >= 0:
        pg.evaluate("k => document.querySelectorAll('.k-plan .k-row')[k].click()", k); pg.wait_for_timeout(3400)
        q = pg.evaluate("""() => { const c = document.querySelector('.k-plan .k-ly.on canvas'), o = c.loop, X = o.pts.map(p => p[0]), Y = o.pts.map(p => p[1]); return [Math.min(...X), Math.max(...X), Math.min(...Y), Math.max(...Y), o.W, document.querySelector('.k-plan .k-ly.on .k-best').getBoundingClientRect().right]; }""")
        R.ok("its loop stands beside the words, inside the page", q[0] > q[5] and q[1] < q[4] and q[2] > 0 and q[3] < 800 - 72 - 140, q)
    # the mouse: resting on one picks it, going up to the button picks nothing on the way, sweeping along picks where it stops
    at = lambda s, n=0: (lambda q: (q["x"] + q["width"] / 2, q["y"] + q["height"] / 2))(pg.locator(s).nth(n).bounding_box())
    last = pg.locator(".k-plan .k-row").count() - 1
    name = lambda: pg.evaluate("document.querySelector('.k-plan .k-ly.on h2').textContent")
    def move(a, z, ms):
        n = max(3, ms // 14)
        for i in range(1, n + 1): pg.mouse.move(a[0] + (z[0] - a[0]) * i / n, a[1] + (z[1] - a[1]) * i / n); pg.wait_for_timeout(8)
    pg.mouse.move(*at(".k-plan .k-row", last), steps=3); pg.wait_for_timeout(700)
    R.ok("resting on the last one shows it", name() == "Flips", name())
    for ms in (300, 900):
        pg.mouse.move(*at(".k-plan .k-row", last), steps=3); pg.wait_for_timeout(600)
        move(at(".k-plan .k-row", last), at(ON + ".k-btn"), ms); pg.wait_for_timeout(450)
        R.ok(f"from the last one up to its button in {ms} ms: still that one", name() == "Flips", name())
    a = at(".k-plan .k-row", last); pg.mouse.move(*a); pg.wait_for_timeout(500)
    move(a, at(".k-plan ul.a .k-row", 0), 500); pg.wait_for_timeout(600)
    R.ok("sweeping along to the first one shows that", name() == pg.evaluate("document.querySelector('.k-plan ul.a .k-row.on b').textContent"), name())
    # the keyboard
    pg.evaluate("document.querySelectorAll('.k-plan .k-row')[1].focus()"); pg.wait_for_timeout(400)
    R.ok("the keyboard picks too", name() == pg.evaluate("document.activeElement.querySelector('b').textContent"), name())
    # made small and big again: a list, then the row, each one right
    pg.set_viewport_size(dict(width=390, height=844)); pg.wait_for_timeout(700)
    L = pg.evaluate(ROWS)
    R.ok("made phone size: a list, one under the other", all(abs(b_["t"] - a["t"]) > 50 for x in L for a, b_ in zip(sorted(x, key=lambda z: z["t"]), sorted(x, key=lambda z: z["t"])[1:])) and len({round(a["l"]) for x in L for a in x}) == 1, L[0][:2])
    pg.set_viewport_size(dict(width=1440, height=800)); pg.wait_for_timeout(700)
    fits(pg, "and big again", 1440, 800)
    R.ok("no errors", not pg.errs, pg.errs[:2]); c.close()
    # someone new: the line that asks for the auction house is above it, and it all still fits
    c, pg = visit(b, 1440, 800, yes=False)
    R.ok("with the question above it", pg.evaluate("!document.querySelector('.house-line').hidden")); fits(pg, "someone new", 1440, 800); c.close()
    # a phone: the answer on top, its list under it
    c, pg = visit(b, 390, 844, phone=True)
    q = pg.evaluate(BOX, ON + ".k-ans b"); r = pg.evaluate(BOX, ".k-plan .k-row")
    R.ok("phone: the number is on the first screen, the list under it", q and r and q[3] < r[1] and q[3] < 500 and r[1] < 844, (q, r))
    R.ok("phone: no errors", not pg.errs, pg.errs[:2]); c.close()
    b.close()
R.done()
