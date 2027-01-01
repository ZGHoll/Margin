"""Plan, the first page (the new look, 12/28/2026): what pays right now at your auction house, the house question as one line
above it, the first visit's arrow (once, on the right number, never with less motion), your own professions, and the way from
a craft to its recipe. Also: a search typed on an item page (?find=) opens the header search."""
import json, re
from playwright.sync_api import sync_playwright
from common import serve_site, Results

R = Results("home")
ok = R.ok
Q = """window.Q = s => document.querySelector(".k-page:not([hidden]) " + s);"""


def visit(b, w, theme="dark", init="", reduced=False):
    ctx = b.new_context(viewport={"width": w, "height": 900 if w > 500 else 844}, is_mobile=w < 500, has_touch=w < 500,
                        reduced_motion="reduce" if reduced else "no-preference")
    ctx.add_init_script(Q + "try{localStorage.setItem('forever-theme','%s');%s}catch(e){}" % (theme, init))
    serve_site(ctx)
    pg = ctx.new_page()
    errs = []
    pg.on("pageerror", lambda e: errs.append(str(e)[:160]))
    return ctx, pg, errs


def ready(pg, path=""):
    pg.goto("https://margintools.app/" + path, wait_until="domcontentloaded")
    pg.wait_for_function("() => document.querySelectorAll('.k-page:not([hidden]) ul.a li, .k-page:not([hidden]) ul.b li').length > 2", timeout=60000)


with sync_playwright() as p:
    b = p.chromium.launch()
    for w, theme in [(1280, "dark"), (390, "dark"), (1280, "light"), (390, "graphite")]:
        label = f"{w}px {theme}"
        ctx, pg, errs = visit(b, w, theme)
        ready(pg)
        pg.wait_for_timeout(1900)
        H = pg.evaluate(r"""() => { const n = document.getElementById('houseNotice'), r = e => e.getBoundingClientRect();
          return { h1: Q('h1').textContent, who: Q('.k-for').textContent, hours: [...document.querySelectorAll('.k-page:not([hidden]) ul.a li b')].map(x => x.textContent),
            once: [...document.querySelectorAll('.k-page:not([hidden]) ul.b li b')].map(x => x.textContent), coins: document.querySelectorAll('.k-page:not([hidden]) li .cn').length,
            asks: n.textContent.replace(/\s+/g, ' ').trim(), line: !n.hidden && r(n).bottom <= r(Q('h1')).top + 1, panel: document.getElementById('housePop').hidden,
            over: document.documentElement.scrollWidth, fly: document.querySelectorAll('.k-land, .bc-fly').length, ads: (document.getElementById('look').innerText.match(/addon/gi) || []).length }; }""")
        ok(f"{label}: no script errors", not errs, errs[:2])
        ok(f"{label}: what pays, in gold an hour and per craft", len(H["hours"]) >= 3 and len(H["once"]) >= 2 and len(H["hours"]) + len(H["once"]) >= (7 if w > 500 else 8) and H["once"][-1] == "Flips" and H["coins"] >= 10, H)
        ok(f"{label}: real names", not [x for x in H["hours"] + H["once"] if re.match(r"^Item \d+$", x)], H)
        ok(f"{label}: says who it's for", H["who"].startswith("For a group at level 60"), H["who"])
        ok(f"{label}: the house question as one line above it", H["asks"].startswith("Showing Horde \u00b7 PvP, US. Is that yours?") and H["line"] and H["panel"], H["asks"])
        ok(f"{label}: not an ad for the addon (Zach, 12/28/2026)", H["ads"] == 0, H["ads"])
        ok(f"{label}: no sideways scrolling, nothing left of the arrow's flight", H["over"] <= w + 1 and not H["fly"], H)
        pg.click("#confirmHouse"); pg.wait_for_timeout(300)
        ok(f"{label}: Yes: the line goes, Plan stays", pg.evaluate("document.getElementById('houseNotice').hidden && MarginLook.page === 'plan'"))
        ctx.close()

    # Change: every house in one panel; picking one closes it and Plan follows the house
    ctx, pg, errs = visit(b, 1280)
    ready(pg); pg.wait_for_timeout(1500)
    was = pg.evaluate("[...document.querySelectorAll('.k-page:not([hidden]) li .k-v')].map(x => x.textContent).join()")
    pg.click("#findHouseBtn"); pg.wait_for_timeout(200)
    ok("Change: the panel opens", pg.is_visible("#housePop") and pg.is_visible("#houseDim"))
    pg.click('#hpHouses button[aria-label="Alliance, Normal"]')
    pg.wait_for_timeout(1800)
    st = pg.evaluate("[document.getElementById('housePop').hidden, document.getElementById('houseNotice').hidden, document.getElementById('houseBarName').textContent, [...document.querySelectorAll('.k-page:not([hidden]) li .k-v')].map(x => x.textContent).join()]")
    ok("picked: the panel and the question are gone, the header says it", st[0] and st[1] and st[2] == "Alliance \u00b7 Normal", st[:3])
    ok("picked: Plan has that house's prices", st[3] != was)
    # a craft's own button: Crafting, with that recipe on the stage
    craft = pg.locator(".k-page:not([hidden]) ul.b li[data-k^='c:']").first
    craft.hover(); pg.wait_for_timeout(600)
    name = craft.locator("b").inner_text()
    pg.locator(".k-page:not([hidden]) .k-ly.on [data-to='crafting']").click()
    pg.wait_for_timeout(1300)
    ok("Open in Crafting: that recipe is on the stage", pg.evaluate("MarginLook.page") == "crafting" and pg.evaluate("Q('.k-ly.on h2').textContent") == name, (name, pg.evaluate("Q('.k-ly.on h2').textContent")))
    pg.click('.grp[data-group="plan"]'); pg.wait_for_timeout(700)
    ok("back on Plan, no arrow in flight again", pg.evaluate("MarginLook.page") == "plan" and not pg.evaluate("document.querySelectorAll('.k-land').length"))
    ok("no script errors", not errs, errs[:2])
    ctx.close()

    # someone Plan knows
    ctx, pg, errs = visit(b, 1280, init="localStorage.setItem('margin-plan', JSON.stringify({skills:{Tailoring:300,Herbalism:200},level:60}));")
    ready(pg); pg.wait_for_timeout(900)
    subs = pg.evaluate("[...document.querySelectorAll('.k-page:not([hidden]) li .k-nm .k-soft')].map(x => x.textContent)")
    ok("Plan knows you: says so", pg.evaluate("Q('.k-for').textContent") == "For Tailoring 300, Herbalism 200, level 60, in a group.", pg.evaluate("Q('.k-for').textContent"))
    ok("Plan knows you: your crafts and routes only", not [x for x in subs if re.match(r"(Alchemy|Blacksmithing|Leatherworking|Engineering|Enchanting|Cooking|Mining) \d", x)], subs)
    ok("Plan knows you: routes within your skill", not [x for x in subs if re.match(r"Herbalism (2[0-9][1-9]|2[1-9]0|300)", x)], subs)
    ok("Plan knows you: no errors", not errs, errs[:2])
    ctx.close()

    # the first visit's arrow: out of the logo, round to the big number, which counts up to what it was; once
    WATCH = """window.__m=[];(function w(){const f=document.querySelector('.k-land svg'),n=document.querySelector('.k-page:not([hidden]) .k-ly.on .k-ans b');
        if(f&&n)window.__m.push([f.getBoundingClientRect().right,n.textContent]);requestAnimationFrame(w)})()"""
    for w in (1280, 390):
        ctx, pg, errs = visit(b, w)
        ctx.add_init_script(WATCH)
        ready(pg); pg.wait_for_timeout(3000)
        seen = pg.evaluate("window.__m")
        end = pg.evaluate("[Q('.k-ly.on .k-ans b').textContent, Q('.k-ly.on .k-ans b').querySelectorAll('.cn').length, document.querySelectorAll('.k-land').length, Q('.k-ly.on .k-ans b').style.minWidth]")
        ok(f"first visit {w}px: the arrow flew", len(seen) >= 5, len(seen))
        ok(f"first visit {w}px: the number counted up, and ends right", len({x[1] for x in seen}) >= 3 and seen[-1][1] == end[0] and end[1] in (1, 2) and end[2:] == [0, ""], (seen[-1:], end))
        ok(f"first visit {w}px: no errors", not errs, errs[:2])
        pg.reload(wait_until="domcontentloaded"); pg.wait_for_timeout(2500)
        ok(f"first visit {w}px: not again on the next one", not pg.evaluate("window.__m.length"))
        ctx.close()
    ctx, pg, errs = visit(b, 1280, reduced=True)
    ctx.add_init_script(WATCH)
    ready(pg); pg.wait_for_timeout(2000)
    ok("less motion: no flight", not pg.evaluate("window.__m.length"))
    ctx.close()

    # ?find= from an item page: the header search opens with it, and the address is cleaned up
    for w in (1280, 390):
        ctx, pg, errs = visit(b, w)
        pg.goto("https://margintools.app/?find=runecloth", wait_until="networkidle")
        pg.wait_for_timeout(1200)
        st = pg.evaluate("[document.getElementById('siteSearch').value, !document.getElementById('siteResults').hidden, document.getElementById('siteResults').innerText.slice(0, 200), location.search]")
        ok(f"?find= {w}px: the search opens with it", st[0] == "runecloth" and st[1] and "Runecloth" in st[2], st)
        ok(f"?find= {w}px: the address is cleaned up", st[3] == "", st[3])
        ok(f"?find= {w}px: no errors", not errs, errs[:2])
        ctx.close()
    ctx, pg, errs = visit(b, 1280)
    pg.goto("https://margintools.app/?find=%3Cimg%20src=x%20onerror=alert(1)%3E", wait_until="networkidle")
    pg.wait_for_timeout(800)
    ok("?find= with markup: shown as text, nothing runs", pg.evaluate("!document.querySelector('#siteResults img')") and not errs, errs)
    ctx.close()
    b.close()
R.done()
