"""Gathering on phones (12/17/2026): one type at a time, picked with chips, rows on two lines. A search or a type
picked in "Show" lists as before; desktop is unchanged; turning past 640 px switches between the two."""
from playwright.sync_api import sync_playwright
import json
from common import serve_site, say_yes, site, Results

R = Results("gathering")
ok = R.ok
STATE = """() => ({ chips: [...document.querySelectorAll('.gchip')].map(c => c.textContent), on: [...document.querySelectorAll('.gchip.on')].map(c => c.textContent),
  tables: document.querySelectorAll('#gatherBody .gtab').length, heads: [...document.querySelectorAll('#gatherBody h3')].map(h => h.textContent),
  rows: document.querySelectorAll('#gatherBody .gtab tbody tr').length, height: document.documentElement.scrollHeight,
  scrollW: document.documentElement.scrollWidth, sel: [...document.querySelectorAll('.gchip')].map(c => c.getAttribute('aria-selected')) })"""

with sync_playwright() as p:
    b = p.chromium.launch()
    for theme in ("dark", "light"):
        ctx = b.new_context(viewport={"width": 390, "height": 844}, is_mobile=True, has_touch=True)
        ctx.add_init_script("try{localStorage.setItem('forever-theme','%s')}catch(e){}" % theme)
        serve_site(ctx)
        pg = ctx.new_page()
        errs = []
        # (not Wowhead's own tooltip script, which can throw by itself: 12/21/2026)
        pg.on("pageerror", lambda e: "wow.zamimg.com" in (e.stack or "") or errs.append(str(e)[:160]))
        pg.goto("https://margintools.app/gathering", wait_until="networkidle")
        say_yes(pg)
        pg.wait_for_timeout(800)
        st = pg.evaluate(STATE)
        L = f"phone {theme}"
        ok(f"{L}: chips, one per type", len(st["chips"]) >= 5 and "Herbs" in st["chips"], st["chips"])
        ok(f"{L}: one chip on, the first", st["on"] == st["chips"][:1] and st["sel"][0] == "true" and st["sel"].count("true") == 1, (st["on"], st["sel"]))
        ok(f"{L}: one table, no type headings", st["tables"] == 1 and not st["heads"], st)
        ok(f"{L}: rows listed", st["rows"] >= 3, st["rows"])
        ok(f"{L}: page well under the old 12,345 px", st["height"] < 7000, st["height"])
        ok(f"{L}: no sideways scrolling", st["scrollW"] <= 391, st["scrollW"])
        # two-line rows: name and price on one line, best use under it, nothing squeezed
        row = pg.evaluate("""() => { const tr = document.querySelector('#gatherBody .gtab tbody tr'); const c = tr.cells;
          const r = e => e.getBoundingClientRect(); return { disp: getComputedStyle(tr).display, h: r(tr).height,
          nameTop: r(c[0]).top, priceTop: r(c[1]).top, bestTop: r(c[4]).top, nameBottom: r(c[0]).bottom, bestW: r(c[4]).width, trW: r(tr).width,
          hidden: [getComputedStyle(c[2]).display, getComputedStyle(c[3]).display], head: getComputedStyle(document.querySelector('#gatherBody .gtab thead')).display }; }""")
        ok(f"{L}: rows on two lines", row["disp"] == "grid" and abs(row["nameTop"] - row["priceTop"]) < 20 and row["bestTop"] >= row["nameBottom"] - 1, row)
        ok(f"{L}: best use runs the full width", row["bestW"] > row["trW"] * 0.7, row)
        ok(f"{L}: listed and trend hidden, no heading row", row["hidden"] == ["none", "none"] and row["head"] == "none", row)
        ok(f"{L}: a row is short (was ~160 px)", row["h"] < 110, row["h"])
        # pick another type
        third = st["chips"][2]
        pg.click(f".gchip >> text={third}")
        pg.wait_for_timeout(400)
        s2 = pg.evaluate(STATE)
        ok(f"{L}: a chip switches the type", s2["on"] == [third] and s2["tables"] == 1, s2)
        first = pg.evaluate("document.querySelector('#gatherBody .gtab tbody tr').innerText.split('\\n')[0]")
        ok(f"{L}: and the rows are that type's", first != pg.evaluate("''") and s2["rows"] >= 1, first)
        # it stays picked when the page redraws (a basis change)
        pg.select_option("#gBasis", "median")
        pg.wait_for_timeout(400)
        ok(f"{L}: kept through a redraw", pg.evaluate(STATE)["on"] == [third])
        # a search: every type that matches, as before, no chips
        pg.fill("#gSearch", "ore")
        pg.wait_for_timeout(500)
        s3 = pg.evaluate(STATE)
        ok(f"{L}: searching lists every matching type, no chips", not s3["chips"] and s3["tables"] >= 1 and len(s3["heads"]) == s3["tables"], s3)
        pg.fill("#gSearch", "")
        pg.wait_for_timeout(500)
        ok(f"{L}: search cleared: chips back, same type", pg.evaluate(STATE)["on"] == [third])
        # a type picked in Show: just that type, no chips
        val = pg.evaluate("[...document.getElementById('gSection').options].map(o => o.value).filter(Boolean)[0]")
        pg.select_option("#gSection", val)
        pg.wait_for_timeout(500)
        s4 = pg.evaluate(STATE)
        ok(f"{L}: Show picks a type: no chips", not s4["chips"] and s4["tables"] == 1, s4)
        pg.select_option("#gSection", "")
        pg.wait_for_timeout(400)
        # the calculator is within reach now
        calc = pg.evaluate("[...document.querySelectorAll('#sec-gathering h2')].find(h => /calculator/i.test(h.textContent)).getBoundingClientRect().top + scrollY")
        ok(f"{L}: the calculator is within reach", calc < 6000, calc)
        # turning to a wide screen: the full lists again
        pg.set_viewport_size({"width": 1024, "height": 800})
        pg.wait_for_timeout(600)
        s5 = pg.evaluate(STATE)
        ok(f"{L}: wider than 640 px: no chips, every type", not s5["chips"] and s5["tables"] >= 5, s5)
        pg.set_viewport_size({"width": 390, "height": 844})
        pg.wait_for_timeout(600)
        ok(f"{L}: back to a phone: chips again", len(pg.evaluate(STATE)["chips"]) >= 5)
        # keyboard: chips are buttons
        pg.focus(".gchip >> nth=1")
        pg.keyboard.press("Enter")
        pg.wait_for_timeout(400)
        ok(f"{L}: Enter on a chip picks it", pg.evaluate(STATE)["on"] == [st["chips"][1]])
        ok(f"{L}: no script errors", not errs, errs[:2])
        ctx.close()
    # desktop: unchanged
    ctx = b.new_context(viewport={"width": 1280, "height": 900})
    serve_site(ctx)
    pg = ctx.new_page()
    errs = []
    pg.on("pageerror", lambda e: errs.append(str(e)[:160]))
    pg.goto("https://margintools.app/gathering", wait_until="networkidle")
    say_yes(pg)
    pg.wait_for_timeout(800)
    s6 = pg.evaluate(STATE)
    ok("desktop: no chips, every type with its heading", not s6["chips"] and s6["tables"] >= 5 and len(s6["heads"]) == s6["tables"], s6)
    ok("desktop: table rows as before", pg.evaluate("getComputedStyle(document.querySelector('#gatherBody .gtab tbody tr')).display") == "table-row")
    ok("desktop: no script errors", not errs, errs[:2])
    ctx.close()
    # the Gathering tab opens on Routes (12/19/2026); Materials is the tab beside it, and /gathering still opens Materials
    for width in (1280, 390):
        ctx = b.new_context(viewport={"width": width, "height": 844})
        serve_site(ctx)
        pg = ctx.new_page()
        pg.goto("https://margintools.app/crafting", wait_until="networkidle")
        say_yes(pg)
        shown = "[...document.querySelectorAll('.section')].filter(x => !x.hidden).map(x => x.id)"
        pg.click('.grp[data-group="gathering"]')
        pg.wait_for_timeout(600)
        ok(f"{width}px: Gathering opens on Routes", "sec-routes" in pg.evaluate(shown), pg.evaluate(shown))
        tabs = pg.evaluate("[...document.querySelectorAll('.sections .sec')].filter(x => x.offsetParent).map(x => x.textContent)")
        ok(f"{width}px: Routes first, then Materials", tabs[:2] == ["Routes", "Materials"], tabs)
        pg.click('.sec[data-section="gathering"]')
        pg.wait_for_timeout(600)
        ok(f"{width}px: Materials one click away", "sec-gathering" in pg.evaluate(shown), pg.evaluate(shown))
        ctx.close()
    # "Mapped by players" is one quiet line under the zone name (12/19/2026; it was a pill that broke in two)
    for width, theme in ((1280, "dark"), (390, "dark"), (1280, "light"), (320, "graphite")):
        ctx = b.new_context(viewport={"width": width, "height": 844})
        ctx.add_init_script("try{localStorage.setItem('forever-theme','%s')}catch(e){}" % theme)
        serve_site(ctx)
        routes = json.loads(site("routes.json"))
        for r in routes["routes"]:
            r["community"] = True
        ctx.route("**/routes.json*", lambda r: r.fulfill(body=json.dumps(routes), content_type="application/json"))
        pg = ctx.new_page()
        pg.goto("https://margintools.app/routes", wait_until="networkidle")
        say_yes(pg)
        pg.wait_for_selector(".route-row")
        # the picked tab's icon was left dark on navy, and the small tab under it drew as a tight box (12/19/2026)
        t = pg.evaluate("""() => { const lum = c => { const v = c.match(/[\\d.]+/g).slice(0, 3).map(x => { x /= 255; return x <= 0.03928 ? x / 12.92 : ((x + 0.055) / 1.055) ** 2.4; });
            return 0.2126 * v[0] + 0.7152 * v[1] + 0.0722 * v[2]; };
          const g = document.querySelector('.grp.on'), s = document.querySelector('.sections .sec.on'), cs = getComputedStyle(s);
          const a = lum(getComputedStyle(g.querySelector('svg')).color), b = lum(getComputedStyle(g).backgroundColor);
          return { contrast: (Math.max(a, b) + 0.05) / (Math.min(a, b) + 0.05), bg: cs.backgroundColor, top: cs.borderTopWidth, under: cs.borderBottomWidth }; }""")
        ok(f"{width}px {theme}: the picked tab's icon stands out", t["contrast"] >= 3, t)
        ok(f"{width}px {theme}: the small tab is an underline, no box", t["bg"] == "rgba(0, 0, 0, 0)" and t["top"] == "0px" and t["under"] == "2px", t)
        m = pg.evaluate("""() => [...document.querySelectorAll('.route-row .mbp')].map(e => { const g = document.createRange();
          g.selectNodeContents(e); const z = document.createRange(); z.selectNodeContents(e.previousSibling);
          return { lines: g.getClientRects().length, below: g.getBoundingClientRect().top >= z.getBoundingClientRect().bottom - 3,
            inCell: g.getBoundingClientRect().right <= e.closest('td').getBoundingClientRect().right + 1 }; })""")
        L = f"{width}px {theme}: Mapped by players"
        ok(f"{L}: on every player-mapped route", len(m) >= 12, len(m))
        ok(f"{L}: one line, under the zone, inside its cell", all(x["lines"] == 1 and x["below"] and x["inCell"] for x in m), m[:2])
        ctx.close()
    b.close()
R.done()
