"""Plan's first screen (12/17/2026): today's best craft at your market as the hero, the flips beside it, the house
question as one line above it, and the one-time arrow moment. Also: a search typed on an item page (?find=) opens
the header search. Phone and desktop, dark and light, reduced motion."""
import re
from playwright.sync_api import sync_playwright
from common import serve_site, Results

R = Results("home")
ok = R.ok
MONEY = re.compile(r"^\+\d[\d,]*g( \d+s)?( \d+c)?$|^\+\d+s( \d+c)?$|^\+\d+c$")


def visit(b, w, theme="dark", init="", reduced=False):
    ctx = b.new_context(viewport={"width": w, "height": 900 if w > 500 else 844}, is_mobile=w < 500, has_touch=w < 500,
                        reduced_motion="reduce" if reduced else "no-preference")
    ctx.add_init_script("try{localStorage.setItem('forever-theme','%s');%s}catch(e){}" % (theme, init))
    serve_site(ctx)
    pg = ctx.new_page()
    errs = []
    pg.on("pageerror", lambda e: errs.append(str(e)[:160]))
    return ctx, pg, errs


def hero_ready(pg):
    pg.wait_for_selector("#bestCraft:not([hidden]) .bc-profit", timeout=60000)
    pg.wait_for_timeout(1800)   # the first-visit moment is over by then


with sync_playwright() as p:
    b = p.chromium.launch()
    for w, theme in [(1280, "dark"), (390, "dark"), (1280, "light"), (390, "light"), (1280, "graphite")]:
        label = f"{w}px {theme}"
        ctx, pg, errs = visit(b, w, theme)
        pg.goto("https://margintools.app/", wait_until="domcontentloaded")
        hero_ready(pg)
        try: pg.wait_for_function("!document.querySelector('.bc-fly, .bc-counting')", timeout=20000)   # (GitHub's machine is slow: 12/22/2026)
        except Exception: pass   # still there: the check below says so
        H = pg.evaluate("""() => { const h = document.getElementById('bestCraft'), q = s => h.querySelector(s);
          const r = e => e ? e.getBoundingClientRect() : null;
          return { name: q('.bc-h a') && q('.bc-h a').textContent, profit: q('.bc-profit').textContent.replace(/\\s+/g, ' ').trim(),
            coins: h.querySelectorAll('.bc-profit .cn').length, kick: q('.bc-kick').textContent,
            cap: q('.bc-cap').textContent, ledger: [...h.querySelectorAll('.bc-ledger small')].map(x => x.textContent),
            side: [...h.querySelectorAll('.bc-row .bc-t')].map(x => x.textContent), go: !!q('.bc-go'), plan: !!q('.bc-plan'),
            icon: !!q('.bc-name .ii'), top: r(h).top, line: r(document.getElementById('houseNotice')),
            lineShown: !document.getElementById('houseNotice').hidden && getComputedStyle(document.getElementById('houseNotice')).display !== 'none',
            picker: document.querySelector('.picker').classList.contains('slim'),
            rowHidden: document.querySelector('.picker-row').hidden, strip: document.getElementById('bestNow').hidden,
            scrollW: document.documentElement.scrollWidth, layer: !!document.querySelector('.bc-fly'),
            profitColor: getComputedStyle(q('.bc-profit')).color, profitSize: parseFloat(getComputedStyle(q('.bc-profit')).fontSize) }; }""")
        ok(f"{label}: no script errors", not errs, errs[:2])
        ok(f"{label}: the hero names a craft", bool(H["name"]) and not re.match(r"^Item \d+$", H["name"]), H["name"])
        ok(f"{label}: the profit reads as money", bool(MONEY.match(H["profit"])), H["profit"])
        ok(f"{label}: with coins", H["coins"] >= 1, H["coins"])
        ok(f"{label}: says which market", "Horde · " in H["kick"] and "Market" not in H["kick"] and "right now" in H["kick"], H["kick"])
        ok(f"{label}: says it's after the cut, at today's prices", "auction cut, at today's prices." in H["cap"], H["cap"])
        ok(f"{label}: materials, sells for, listed", H["ledger"][:1] == ["Materials"] and any(x.startswith("Sells for") for x in H["ledger"]), H["ledger"])
        ok(f"{label}: buttons", H["go"] and H["plan"])
        ok(f"{label}: icon box", H["icon"])
        ok(f"{label}: flips beside it", len(H["side"]) >= 1, H["side"])
        ok(f"{label}: the old strip is hidden", H["strip"])
        ok(f"{label}: the house question as one line, above the hero", H["picker"] and H["rowHidden"] and H["lineShown"] and H["line"]["bottom"] <= H["top"] + 1, (H["line"], H["top"]))
        ok(f"{label}: no sideways scrolling", H["scrollW"] <= w + 1, H["scrollW"])
        ok(f"{label}: the arrow layer is gone", not H["layer"])
        ok(f"{label}: the profit is the big thing", H["profitSize"] >= (48 if w < 500 else 60), H["profitSize"])
        # Yes: the line goes, the hero stays
        pg.click("#confirmHouse")
        pg.wait_for_timeout(300)
        st = pg.evaluate("[document.getElementById('houseNotice').hidden, document.querySelector('.picker').classList.contains('slim'), document.getElementById('bestCraft').hidden, document.querySelector('.picker').hidden]")
        ok(f"{label}: Yes: line gone, picker folded, hero stays", st[0] and not st[1] and not st[2] and st[3], st)
        ctx.close()

    # Change: the full picker; picking a house closes it and the hero follows the house
    ctx, pg, errs = visit(b, 1280)
    pg.goto("https://margintools.app/", wait_until="domcontentloaded")
    hero_ready(pg)
    pg.click("#findHouseBtn")
    pg.wait_for_timeout(300)
    st = pg.evaluate("[document.querySelector('.picker').classList.contains('slim'), document.getElementById('houseBlock').hidden, document.querySelector('.picker-row').hidden]")
    ok("Change: the full house picker opens", not st[0] and not st[1] and not st[2], st)
    other = pg.evaluate("""() => { const s = document.getElementById('house'); const o = [...s.options].find(o => o.value !== s.value && /Alliance/.test(o.textContent)) || [...s.options].find(o => o.value !== s.value); return o.value; }""")
    pg.select_option("#house", other)
    pg.wait_for_timeout(1500)
    st = pg.evaluate("[document.querySelector('.picker').hidden, document.getElementById('bestCraft').hidden, document.querySelector('#bestCraft .bc-kick') && document.querySelector('#bestCraft .bc-kick').textContent, document.getElementById('house').selectedOptions[0].textContent]")
    ok("picked: the picker folds again", st[0], st)
    ok("picked: the hero is for the new house", not st[1] and st[2] and st[2].split(" right now")[0].split(" at ")[-1].strip().split(" · ")[0] in st[3], st)
    ok("Change and pick: no script errors", not errs, errs[:2])
    # See the recipe: Crafting, with the recipe open
    name = pg.evaluate("document.querySelector('#bestCraft .bc-h a').textContent")
    pg.click("#bestCraft .bc-go")
    pg.wait_for_timeout(800)
    st = pg.evaluate("[document.body.getAttribute('data-page'), document.getElementById('bestCraft').hidden]")
    ok("See the recipe: opens Crafting", st[0] == "crafting" and st[1], st)
    st = pg.evaluate("[document.activeElement && document.activeElement.tagName, document.activeElement && document.activeElement.innerText.slice(0, 80)]")
    ok("See the recipe: its row is open and in focus", st[0] == "TR" and name in (st[1] or ""), (name, st))
    # back to Plan: the hero is there again, without replaying the moment
    pg.click('.grp[data-group="plan"]')
    pg.wait_for_timeout(600)
    st = pg.evaluate("[document.getElementById('bestCraft').hidden, !!document.querySelector('.bc-fly'), localStorage.getItem('margin-landed')]")
    ok("back on Plan: hero, no replay", not st[0] and not st[1] and st[2] == "1", st)
    # a flip row opens Flips
    if pg.locator("#bestCraft .bc-row").count():
        pg.click("#bestCraft .bc-row >> nth=0")
        pg.wait_for_timeout(600)
        ok("a flip row opens Flips", pg.evaluate("document.body.getAttribute('data-page')") == "flips")
    ctx.close()

    # someone Plan knows (professions set): their list, no hero
    ctx, pg, errs = visit(b, 1280, init="localStorage.setItem('margin-plan', JSON.stringify({skills:{Tailoring:300}}));")
    pg.goto("https://margintools.app/", wait_until="networkidle")
    pg.wait_for_timeout(1200)
    ok("Plan knows you: no hero", pg.evaluate("document.getElementById('bestCraft').hidden"))
    ok("Plan knows you: no errors", not errs, errs[:2])
    ctx.close()

    # other sections: no hero
    ctx, pg, errs = visit(b, 1280)
    for sec in ["crafting", "gathering", "prices", "raid"]:
        pg.goto("https://margintools.app/" + sec, wait_until="networkidle")
        pg.wait_for_timeout(500)
        ok(f"{sec}: no hero", pg.evaluate("document.getElementById('bestCraft').hidden"))
    ctx.close()

    # the moment: plays once, counts to the right number, cleans up; never with reduced motion
    for w in (1280, 390):
        ctx, pg, errs = visit(b, w)
        # every frame, from inside the page: the count starts the moment the page shows, so looking in now and then missed it
        ctx.add_init_script("""window.__m={fly:false,values:[]};(function w(){const n=document.querySelector('#bestCraft:not([hidden]) .bc-profit');
            if(n&&!document.documentElement.classList.contains('opening')){if(document.querySelector('.bc-fly'))window.__m.fly=true;
            if(!window.__m.values.includes(n.textContent))window.__m.values.push(n.textContent)}requestAnimationFrame(w)})()""")
        pg.goto("https://margintools.app/", wait_until="domcontentloaded")
        pg.wait_for_selector("#bestCraft:not([hidden]) .bc-profit", timeout=60000)
        pg.wait_for_timeout(4400)
        seen, values = pg.evaluate("[window.__m.fly, window.__m.values]")
        final = pg.evaluate("[document.querySelector('.bc-profit').textContent, document.querySelector('.bc-profit').getAttribute('data-gold'), !!document.querySelector('.bc-fly'), document.querySelector('.bc-profit').className, document.querySelectorAll('.bc-profit .cn').length]")
        ok(f"moment {w}px: the arrow flew", seen)
        ok(f"moment {w}px: the number counted up", len(values) >= 3, list(values)[:5])
        ok(f"moment {w}px: ends on the right number, with coins", MONEY.match(final[0]) and final[3] == "bc-profit pos" and final[4] >= 1 and not final[2], final)
        ok(f"moment {w}px: no errors", not errs, errs[:2])
        pg.reload(wait_until="domcontentloaded")
        pg.wait_for_selector("#bestCraft:not([hidden]) .bc-profit", timeout=60000)
        seen = False
        for _ in range(20):
            seen = seen or pg.evaluate("!!document.querySelector('.bc-fly')")
            pg.wait_for_timeout(60)
        ok(f"moment {w}px: not again on the next visit", not seen)
        ctx.close()
    ctx, pg, errs = visit(b, 1280, reduced=True)
    pg.goto("https://margintools.app/", wait_until="domcontentloaded")
    pg.wait_for_selector("#bestCraft:not([hidden]) .bc-profit", timeout=60000)
    seen = False
    for _ in range(40):
        seen = seen or pg.evaluate("!!document.querySelector('.bc-fly') || document.querySelector('.bc-profit').classList.contains('bc-counting')")
        pg.wait_for_timeout(50)
    ok("reduced motion: no moment", not seen)
    ctx.close()
    # scrolled away while it plays: cleaned up at once
    ctx, pg, errs = visit(b, 1280)
    pg.goto("https://margintools.app/", wait_until="domcontentloaded")
    pg.wait_for_selector("#bestCraft:not([hidden]) .bc-profit", timeout=60000)
    for _ in range(40):
        if pg.evaluate("!!document.querySelector('.bc-fly')"):
            break
        pg.wait_for_timeout(40)
    pg.mouse.wheel(0, 600)
    pg.wait_for_timeout(200)
    ok("scrolling during the moment clears the arrow", not pg.evaluate("!!document.querySelector('.bc-fly')"))
    pg.wait_for_timeout(1200)
    ok("and the number still ends right", bool(MONEY.match(pg.evaluate("document.querySelector('.bc-profit').textContent"))))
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
