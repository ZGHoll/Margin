"""The new look's own pages (12/28/2026): Plan, Crafting, Market, Call tomorrow, Full clears, Routes, Raid and the addon's
page. The numbers they show are the ones the site's sums give, pointing and tapping do what they say, what you pick is
remembered, and the arrow sits on its row. The month file is a frozen one (fixtures/month.json); prices are the live site's.

Run one part:  python3 tests/browser/test_newlook.py desk"""
# parts: desk phone graphite light
import re, sys
from common import Results, serve_site, say_yes
from playwright.sync_api import sync_playwright

PART = sys.argv[1] if len(sys.argv) > 1 else "desk"
PHONE = PART == "phone"
R = Results("new look, " + PART)
ok = R.ok
HELP = """
window.T = {
  // a coin amount as copper, read from the page the way it's drawn (number, then a coin)
  money(e) { let v = 0, n = ""; e.childNodes.forEach(x => { if (x.nodeType === 3) n += x.data; else { const k = x.className || ""; const f = /\\bg\\b/.test(k) ? 1e4 : /\\bs\\b/.test(k) ? 100 : 1; v += (parseInt(n.replace(/[^\\d]/g, ""), 10) || 0) * f; n = ""; } }); return v; },
  q(s) { return document.querySelector(".k-page:not([hidden]) " + s); },
  all(s) { return [...document.querySelectorAll(".k-page:not([hidden]) " + s)]; },
  off() { const l = T.q(".k-lf"), a = l && l.querySelector(".k-ptr"), r = l && l.querySelector("li .on"); if (!a || !r || getComputedStyle(a).opacity === "0" || getComputedStyle(a).display === "none") return null; return Math.abs(a.getBoundingClientRect().top - r.closest("li").getBoundingClientRect().top); }
};
"""


def go(pg, name, wait=900):
    pg.evaluate("s => MarginApp.go(...s.split('/'))", name)
    pg.wait_for_timeout(wait)


def tap(pg, sel, n=0, **kw):
    el = pg.locator(".k-page:not([hidden]) " + sel).nth(n)
    (el.tap if PHONE else el.click)(timeout=8000, **kw)


def fine(pg, where):
    w = pg.evaluate("document.documentElement.scrollWidth - innerWidth")
    ok(f"{where}: nothing wider than the screen", w <= 0, w)
    bad = pg.evaluate("(document.querySelector('#look').innerText.match(/NaN|undefined|Infinity|\\[object/g) || []).join()")
    ok(f"{where}: no broken values", not bad, bad)
    off = pg.evaluate("T.off()")
    ok(f"{where}: the arrow is on its row", off is None or off < 1, off)


with sync_playwright() as p:
    b = p.chromium.launch()
    c = b.new_context(viewport={"width": 390, "height": 844} if PHONE else {"width": 1440, "height": 900}, has_touch=PHONE, is_mobile=PHONE, permissions=["clipboard-read", "clipboard-write"])
    serve_site(c)
    theme = {"graphite": "graphite", "light": "light"}.get(PART, "dark")
    c.add_init_script(f"try{{localStorage.setItem('forever-theme','{theme}')}}catch(e){{}}" + HELP)
    pg = c.new_page()
    errs = []
    pg.on("pageerror", lambda e: errs.append(str(e)[:200]))
    pg.goto("https://margintools.app/")
    say_yes(pg)
    pg.wait_for_function("() => T.all('ul.a li').length > 2 && T.all('ul.b li').length > 1", timeout=30000)
    pg.wait_for_timeout(900)

    # ------------------------------------------------------------ Plan
    fine(pg, "Plan")
    rows = pg.evaluate("T.all('ul.a li').map(l => [l.querySelector('b').textContent, T.money(l.querySelector('.k-v'))])")
    ok("Plan: gold an hour, best first", [r[1] for r in rows] == sorted((r[1] for r in rows), reverse=True) and rows[0][1] > 1e4, rows)
    dung = pg.evaluate("""async () => { const [d, v] = await Promise.all([MarginApp.dungeons(), MarginApp.verified()]), r = MarginApp.dungeonRows(d, MarginApp.key(), 60, 0, v) || []; const x = r.filter(o => o.d && o.gph).sort((a, b) => b.gph - a.gph)[0]; return x ? [x.d.name, Math.round(x.gph)] : null; }""")
    if dung:
        mine = dict(rows).get(dung[0])
        ok("Plan: the best dungeon is the one the site's sums give", mine is not None, (dung, rows[:3]))
    first = pg.evaluate("T.q('.k-ly.on h2').textContent")
    ok("Plan: the stage shows the first row", first == rows[0][0], (first, rows[0]))
    if PHONE:
        tap(pg, "ul.b li:nth-child(1) .k-row")
        pg.wait_for_timeout(700)
        ok("Plan, phone: a tap brings up its sheet, and it stays", pg.evaluate("document.querySelector('.k-sheet').classList.contains('up') && document.querySelector('.k-sh-b').innerText.length > 40"))
        pg.locator(".k-grip").tap()
        pg.wait_for_timeout(700)
        ok("and the grip closes it", not pg.evaluate("document.querySelector('.k-sheet').classList.contains('on')"))
    else:
        pg.locator(".k-page:not([hidden]) ul.b li:nth-child(1) .k-row").hover()
        pg.wait_for_timeout(700)
        ok("Plan: pointing at a craft shows it", pg.evaluate("T.q('.k-ly.on h2').textContent === T.q('ul.b li b').textContent"))
        ok("Plan: and it's the one lit", pg.evaluate("T.all('.k-row.on').length === 1 && T.q('.k-row.on') === T.q('ul.b li .k-row')"))
    # yours: professions, level, on your own; remembered
    tap(pg, ".k-you")
    pg.wait_for_timeout(300)
    pg.evaluate("[...T.all('.k-prof')].find(x => /Herbalism/.test(x.textContent)).querySelector('input[type=checkbox]').click()")
    tap(pg, "[data-done]")
    pg.wait_for_timeout(900)
    ok("Plan: Make it yours says whose it is", "Herbalism 300" in pg.evaluate("T.q('.k-for').textContent"), pg.evaluate("T.q('.k-for').textContent"))
    ok("Plan: only what you can make is left", pg.evaluate("T.all('ul.b li .k-soft').every(x => !/^(Tailoring|Alchemy|Blacksmithing|Leatherworking|Engineering|Enchanting|Cooking) /.test(x.textContent))"))
    fine(pg, "Plan, yours")

    # ------------------------------------------------------------ Crafting
    go(pg, "crafting", 1300)
    fine(pg, "Crafting")
    got = pg.evaluate("""() => { const s = MarginApp.settings(), R = MarginApp.computeRows(MarginApp.data, Object.assign({}, s, { rankBy: 'profit', search: '', tier: '' })), by = {}; R.forEach(r => { by[r.name] = Math.round(r.profit * 1e4); });
      return T.all('ul.bars li').slice(0, 10).map(l => { const n = l.querySelector('b .k-tip').textContent, v = T.money(l.querySelector('.k-v')); return [n, v, by[n]]; }); }""")
    off = [g for g in got if g[2] is None or abs(g[1] - abs(g[2])) > max(100, abs(g[2]) * 0.01)]
    ok("Crafting: every profit is the site's own sum", len(got) >= 3 and not off, off or got)
    ok("Crafting: best first", [g[2] for g in got] == sorted((g[2] for g in got), reverse=True), got)
    ok("Crafting: the parts of a bar add up to what it sells for", pg.evaluate("""() => { const s = MarginApp.settings(), R = MarginApp.computeRows(MarginApp.data, Object.assign({}, s, { rankBy: 'profit' }));
      // the longest bar is the dearest of everything shown, which can be the last one
      const of = l => R.find(x => x.name === l.querySelector('b .k-tip').textContent), all = T.all('ul.bars li:not(.out)').filter(of);
      const max = Math.max(...all.map(l => { const r = of(l); return Math.max(r.sell * r.qty, r.cost + r.sell * r.qty * s.cut); }));
      return all.length >= 3 && all.slice(0, 8).every(l => { const r = of(l), w = [...l.querySelectorAll('.k-bar i')].reduce((a, i) => a + parseFloat(i.style.width), 0); return Math.abs(w - 100 * r.sell * r.qty / max) < 0.6; }); }"""))
    n0 = pg.evaluate("T.all('ul.bars li:not(.out)').length")
    pg.evaluate("[...T.all('.k-seg button')].find(x => x.textContent === 'Everything').click()")
    pg.wait_for_timeout(700)
    ok("Crafting: Everything shows as many or more", pg.evaluate("T.all('ul.bars li:not(.out)').length") >= n0)
    pg.locator(".k-page:not([hidden]) .k-ctl .k-in").fill("bag")
    pg.wait_for_timeout(900)
    names = pg.evaluate("T.all('ul.bars li:not(.out) b').map(x => x.querySelector('.k-tip').textContent)")
    ok("Crafting: the search finds by name", names and all("bag" in n.lower() for n in names), names)
    pg.locator(".k-page:not([hidden]) .k-ctl .k-in").fill("")
    pg.wait_for_timeout(700)
    if PHONE:
        tap(pg, "ul.bars li:nth-child(1) .k-row")
        pg.wait_for_timeout(700)
        box = ".k-sh-b"
    else:
        box = ".k-page:not([hidden]) .k-ly.on"
    ok("Crafting: opened, it says what you keep", re.search(r"You (keep|lose)", pg.locator(box).inner_text()) is not None)
    pg.locator(box + " .k-step button").nth(1).click()
    pg.locator(box + " .k-btn[data-craft]").click()
    pg.wait_for_timeout(300)
    ok("Crafting: two go on the shopping list", pg.evaluate("Object.values(JSON.parse(localStorage.getItem('forever-list') || '{}')).join()") == "2", pg.evaluate("localStorage.getItem('forever-list')"))
    pg.locator(box + " .k-copy").click()
    pg.wait_for_timeout(300)
    code = pg.evaluate("navigator.clipboard.readText()")
    ok("Crafting: Copy for the addon gives its code", code.startswith("MARGIN1;") and "x2" in code, code[:80])
    if PHONE:
        pg.locator(".k-grip").tap()
        pg.wait_for_timeout(600)
    # filters
    tap(pg, ".k-filt")
    pg.wait_for_timeout(300)
    pg.evaluate("[...T.all('.k-fil .k-seg button')].find(x => x.textContent === 'Return').click()")
    pg.wait_for_timeout(800)   # (the rows glide to their places; the page's own order follows a moment later, so this goes by where they are on screen)
    order = pg.evaluate("""() => { const R = MarginApp.computeRows(MarginApp.data, Object.assign({}, MarginApp.settings(), { rankBy: 'profit' })); return T.all('ul.bars li:not(.out)').sort((a, b) => a.getBoundingClientRect().top - b.getBoundingClientRect().top).slice(0, 6).map(l => { const r = R.find(x => x.name === l.querySelector('b .k-tip').textContent); return r.profit / r.cost; }); }""")
    ok("Crafting: ordered by return when asked", order == sorted(order, reverse=True), order)
    pg.evaluate("[...T.all('.k-fil .k-seg button')].find(x => x.textContent === 'Profit').click()")
    pg.keyboard.press("Escape")

    # ------------------------------------------------------------ Market
    go(pg, "prices", 1500)
    fine(pg, "Market")
    look = "T.all('.k-mkt li:not(.out)').map(l => [l.dataset.k, l.querySelector('.k-v').textContent])"
    day = "+T.q('.k-ch').getAttribute('aria-valuenow')"
    d0 = pg.evaluate(day)
    pg.locator(".k-page:not([hidden]) .k-ch").focus()
    for _ in range(6):
        pg.keyboard.press("ArrowLeft")
    pg.wait_for_timeout(900)
    d1 = pg.evaluate(day)
    ok("Market: the arrow keys pull the day back", d1 == max(0, d0 - 6), (d0, d1))
    wrong = pg.evaluate("""async d => { const m = await MarginKit.month(); return T.all('.k-mkt li:not(.out)').map(l => { const x = m.by.get(l.dataset.k); return [x.name, l.querySelector('.k-v').textContent, x.line[m.n] / x.line[d] - 1]; }).filter(x => Math.abs(parseFloat(x[1].replace(/[^\\d.-]/g, '')) - Math.round(x[2] * 100)) > 1); }""", d1)
    ok("Market: every change is that day's price against today's", not wrong, wrong[:3])
    for f, sign in (("Up", "+"), ("Down", "-")):
        pg.evaluate("f => [...T.all('.k-which button')].find(x => x.textContent === f).click()", f)
        pg.wait_for_timeout(600)
        L = pg.evaluate(look)
        ok(f"Market: {f} is only what went that way", L and all(x[1].startswith(sign) for x in L), L[:4])
    pg.evaluate("[...T.all('.k-which button')].find(x => x.textContent === 'Moves').click()")
    pg.wait_for_timeout(700)
    tap(pg, ".k-more2 .w")
    who = pg.evaluate("T.q('.k-px h2').textContent")
    pg.wait_for_timeout(300)
    pg.evaluate("[...T.all('.k-which button')].find(x => x.textContent === 'Watching').click()")
    pg.wait_for_timeout(700)
    ok("Market: what you watch is listed", who in pg.evaluate("T.all('.k-mkt li:not(.out) b').map(x => x.textContent)"), who)
    pg.evaluate("[...T.all('.k-which button')].find(x => x.textContent === 'Moves').click()")
    pg.locator(".k-page:not([hidden]) .k-find").fill("mooncloth bag")
    pg.wait_for_timeout(1800)
    ok("Market: any item can be found", "Mooncloth Bag" in pg.evaluate("T.all('.k-mkt li:not(.out) b').map(x => x.textContent)"), pg.evaluate("T.all('.k-mkt li:not(.out) b').map(x => x.textContent)"))
    pg.locator(".k-page:not([hidden]) .k-find").fill("")
    pg.wait_for_timeout(600)
    if not PHONE:
        pg.evaluate("[...T.all('button')].find(x => x.textContent === 'Play the month').click()")
        pg.wait_for_timeout(1400)
        a = pg.evaluate(day)
        pg.wait_for_timeout(1500)
        ok("Market: Play the month moves the days on", pg.evaluate(day) > a, (a, pg.evaluate(day)))
        pg.evaluate("[...T.all('button')].find(x => x.textContent === 'Stop').click()")

    # ------------------------------------------------------------ Call tomorrow
    go(pg, "call", 1300)
    fine(pg, "Call tomorrow")
    five = pg.evaluate("T.all('.k-c5 h2').map(x => x.textContent)")
    ok("Call: five items", len(five) == 5 and len(set(five)) == 5, five)
    pg.evaluate("T.q('.k-c5 [data-v=\"1\"]').click()")
    pg.evaluate("T.all('.k-c5')[1].querySelector('[data-v=\"-1\"]').click()")
    pg.wait_for_timeout(500)
    ok("Call: says how many are left", "3 left" in pg.evaluate("T.q('.k-sub').textContent"), pg.evaluate("T.q('.k-sub').textContent"))
    # the five hold still all day: prices change every hour, and a house's items with them
    kept = pg.evaluate("""() => { const f = JSON.parse(localStorage.getItem('margin-five')), k = Object.keys(f)[0]; return [k, f[k][1].length]; }""")
    ok("Call: today's five are kept", kept[1] == 5 and kept[0].endswith(pg.evaluate("MarginApp.key()")), kept)
    ok("Call: never says dearer (Zach)", "earer" not in pg.evaluate("document.body.innerText"))

    # ------------------------------------------------------------ Full clears
    go(pg, "dungeons", 1500)
    fine(pg, "Full clears")
    for mins in (60, 180):
        pg.evaluate("m => T.q('.k-time button[data-k=\"' + m + '\"]').click()", mins)
        pg.wait_for_timeout(900)
        says = pg.evaluate("T.q('.k-ans').textContent")
        best = pg.evaluate("""async m => { const [d, v] = await Promise.all([MarginApp.dungeons(), MarginApp.verified()]); let best = null; (MarginApp.dungeonRows(d, MarginApp.key(), 60, 0, v) || []).forEach(r => { const t = r.minutes || r.min || 0, c = t ? Math.floor(m / t) : 0; if (c && (!best || c * r.each > best[1])) best = [r.d.name, c * r.each]; }); return best; }""", mins)
        if best:
            ok(f"Full clears: the answer for {mins} minutes is what pays most", says.startswith(best[0]), (says[:80], best))
        ok(f"Full clears: it fits in {mins} minutes", re.search(r"(minutes|minute|hour).*spare|fills it", says) is not None, says[:120])
    at = {"x": 60, "y": 25} if PHONE else {"x": 40, "y": 60}
    tap(pg, ".k-hl", 2, position=at)
    pg.wait_for_timeout(900)
    ok("Full clears: a slice opens", pg.evaluate("T.all('.k-hl')[2].getAttribute('aria-pressed')") == "true")
    if PHONE:
        ok("and its drops come up", "Best drops" in pg.locator(".k-sh-b").inner_text())
        pg.locator(".k-grip").tap()
        pg.wait_for_timeout(600)
    pg.evaluate("T.all('.k-seg button').find(x => x.textContent === 'All yours').click()")
    pg.wait_for_timeout(900)
    pg.reload()
    pg.wait_for_timeout(2500)
    ok("Full clears: your split is remembered", pg.evaluate("T.all('.k-seg button.on').map(x => x.textContent)").count("All yours") == 1, pg.evaluate("T.all('.k-seg button.on').map(x => x.textContent)"))
    pg.evaluate("T.all('.k-seg button').find(x => x.textContent === 'Usual group').click()")

    # ------------------------------------------------------------ Routes
    go(pg, "routes", 1500)
    fine(pg, "Routes")
    pay = "T.all('.k-far li:not(.out)').map(l => [l.querySelector('b').textContent, T.money(l.querySelector('.k-v')), +(l.innerText.match(/skill (\\d+)/i) || [0, 0])[1]])"
    L = pg.evaluate(pay)
    ok("Routes: best first", len(L) > 4 and [x[1] for x in L] == sorted((x[1] for x in L), reverse=True), L)
    pg.evaluate("() => { const e = T.q('.k-far input[type=range]'); e.value = 150; e.dispatchEvent(new Event('input')); }")
    pg.wait_for_timeout(900)
    L = pg.evaluate(pay)
    ok("Routes: only what your skill can gather", L and all(x[2] <= 150 for x in L), L)
    ok("Routes: says what opens next", "Next up" in pg.evaluate("T.q('.k-next').textContent"))
    pg.evaluate("() => { const e = T.q('.k-far input[type=range]'); e.value = 300; e.dispatchEvent(new Event('input')); }")
    pg.wait_for_timeout(700)
    ok("Routes: the loop is drawn", pg.evaluate("""() => { const c = T.q('.k-ly.on canvas'); const d = c.getContext('2d').getImageData(0, 0, c.width, c.height).data; let n = 0; for (let i = 3; i < d.length; i += 4) if (d[i] > 100) n++; return n > 400; }"""))
    if PHONE:   # a map narrower than the screen, or shifted off it, had a hard edge there (12/29/2026)
        hard = []
        for i in range(pg.locator(".k-far .k-row").count()):
            pg.evaluate("i => T.all('.k-far .k-row')[i].dispatchEvent(new FocusEvent('focusin', { bubbles: true }))", i)
            pg.wait_for_timeout(300)
            hard += pg.evaluate("""() => { const l = T.q('.k-far .k-ly.on'), z = l && l.querySelector('.k-zone'); if (!z) return []; const a = z.getBoundingClientRect(), b = l.getBoundingClientRect();
              const m = getComputedStyle(z).maskImage; return ((a.left > b.left + 1 || a.right < b.right - 1) && !/90deg/.test(m)) || (a.bottom < b.bottom - 1 && !/64px/.test(m)) ? [l.querySelector('h2').textContent] : []; }""")
        ok("Routes: no map ends in a hard edge", not hard, hard)
    if not PHONE:
        pg.locator(".k-page:not([hidden]) .k-ly.on [data-copy^='/margin route']").click()
        pg.wait_for_timeout(300)
        ok("Routes: the route is copied for the game", pg.evaluate("navigator.clipboard.readText()").startswith("/margin route "))

    # ------------------------------------------------------------ Raid
    go(pg, "raid", 1500)
    fine(pg, "Raid")
    n = pg.evaluate("T.all('.k-raid li').length")
    whole = pg.evaluate("T.money(T.q('.k-pur b'))")
    tap(pg, ".k-raid li:nth-child(1) .k-row")
    pg.wait_for_timeout(1700)
    left = pg.evaluate("T.money(T.q('.k-pur b'))")
    price = pg.evaluate("T.money(T.q('.k-raid li:nth-child(1) .k-v'))")
    ok("Raid: packing one takes its price off", abs(whole - left - price) <= 200, (whole, left, price))
    ok("Raid: the bag counts it", f"1 of {n}" in pg.evaluate("T.q('.k-bag h2').textContent"), pg.evaluate("T.q('.k-bag h2').textContent"))
    pg.evaluate("T.q('.k-act .add').click()")
    pg.wait_for_timeout(400)
    ok("Raid: the rest go on the shopping list", pg.evaluate("Object.keys(JSON.parse(localStorage.getItem('margin-buy-items') || '{}')).length") >= n - 2, pg.evaluate("Object.keys(localStorage).join()"))
    pg.reload()
    pg.wait_for_timeout(2500)
    ok("Raid: your bag is remembered", f"1 of {n}" in pg.evaluate("T.q('.k-bag h2').textContent"), pg.evaluate("T.q('.k-bag h2').textContent"))
    # every class and spec
    classes = pg.evaluate("T.all('.k-cls button').length")
    bad = []
    for k in range(classes):
        pg.evaluate("k => T.all('.k-cls button')[k].click()", k)
        pg.wait_for_timeout(120)
        rows = pg.evaluate("[T.all('.k-raid li:not(.out)').length, T.q('.k-bag h2').textContent, /NaN|undefined/.test(T.q('.k-raid').innerText)]")
        if not rows[0] or rows[2]:
            bad.append((k, rows))
    ok("Raid: every class has its list", classes == 9 and not bad, bad)

    # ------------------------------------------------------------ the addon's page, the header, the search
    go(pg, "addon", 1200)
    fine(pg, "The addon")
    ok("The addon: both places to get it", pg.evaluate("['curseforge.com', 'wago.io'].every(x => T.all('a').some(a => a.href.includes(x)))"))
    pg.keyboard.press("/")
    pg.wait_for_timeout(400)
    ok("Search: / opens it", pg.evaluate("document.activeElement.id") == "siteSearch")
    pg.keyboard.type("mooncloth")
    pg.wait_for_timeout(900)
    pg.keyboard.press("Enter")
    pg.wait_for_timeout(1600)
    ok("Search: Enter opens the item's prices", pg.evaluate("MarginApp.section") == "prices" and "Mooncloth" in pg.evaluate("T.q('.k-px h2').textContent"), pg.evaluate("[MarginApp.section, (T.q('.k-px h2') || {}).textContent]"))
    grp = pg.locator(".grp[data-group='crafting']")
    (grp.tap if PHONE else grp.click)()
    pg.wait_for_timeout(900)
    ok("A tab changes the page", pg.evaluate("MarginLook.page") == "crafting" and pg.evaluate("document.querySelectorAll('.k-page:not([hidden])').length") == 1)
    ok("and leaves nothing half faded", pg.evaluate("[...document.querySelectorAll('.k-page:not([hidden])')].every(x => getComputedStyle(x).opacity === '1' && !/k-(go|out|come)/.test(x.className))"))
    ok("no script errors", not errs, errs[:4])
    c.close()

    # calm: with less motion everything lands at once
    if PART == "desk":
        c = b.new_context(viewport={"width": 1440, "height": 900}, reduced_motion="reduce")
        serve_site(c)
        c.add_init_script(HELP)
        pg = c.new_page()
        pg.goto("https://margintools.app/")
        say_yes(pg)
        pg.wait_for_function("() => T.all('ul.a li').length > 2", timeout=30000)
        pg.wait_for_timeout(600)
        pg.evaluate("MarginApp.go('crafting')"); pg.wait_for_function("() => T.all('ul.bars li').length > 3", timeout=30000); pg.wait_for_timeout(600)
        pg.locator(".k-page:not([hidden]) ul.bars li:nth-child(3) .k-row").hover()
        pg.wait_for_timeout(150)
        ok("Less motion: the arrow is there at once", pg.evaluate("T.off()") < 1)
        pg.evaluate("MarginLook.leave(() => MarginApp.go('dungeons'))")
        pg.wait_for_timeout(400)
        ok("Less motion: so is the next page", pg.evaluate("MarginLook.page") == "dungeons" and pg.evaluate("document.querySelectorAll('.k-page:not([hidden])').length") == 1)
        c.close()
    b.close()
R.done()
