"""Crafting's list and the auction house panel (12/23/2026): one bar, a line a recipe, "Sells every day" on top; US or Europe
first, then every house at once."""
import json, re
from playwright.sync_api import sync_playwright
from common import serve_site, site, Results
R = Results("crafting")
ok = R.ok
ROWS = """() => [...document.querySelectorAll('#rows tr.main')].map(t => { const c = t.cells, q = s => t.querySelector(s); return {
  name: q('.rname').firstChild.textContent, h: Math.round(t.getBoundingClientRect().height), listed: +c[5].textContent, thin: c[5].classList.contains('thin'),
  sold: c[6].textContent, few: c[6].classList.contains('few'), scarce: c[7].classList.contains('thin'), why: c[7].title,
  right: Math.round(c[2].getBoundingClientRect().right), left: Math.round(q('.rname').getBoundingClientRect().left), small: q('.rk-sm').innerText, end: Math.round(q('.rname').getBoundingClientRect().right), pl: Math.round(c[2].getBoundingClientRect().left) }; })"""
QUICK = "() => document.getElementById('quick').hidden ? null : [...document.querySelectorAll('.cq-b')].map(b => [b.querySelector('b').textContent, b.querySelector('small').textContent])"

with sync_playwright() as p:
    b = p.chromium.launch()

    def visit(w=1280, h=900, path="/crafting", said=True, sales=None, page=None):
        ctx = b.new_context(viewport={"width": w, "height": h}, reduced_motion="reduce")
        serve_site(ctx)
        if sales:
            def change(r):
                got = r.fetch()
                r.fulfill(response=got, json=sales(got.json()))
            ctx.route(re.compile(r"/sales/1-113\.json"), change)
        if page: page(ctx)
        saved = {"ruleset": 1, "houses": {"1": "113"}, "confirmed": {"1": said}, "profession": "Tailoring", "mySkills": {"Tailoring": 300}}
        ctx.add_init_script("if (!sessionStorage.seeded) { sessionStorage.seeded = 1; localStorage.setItem('forever-settings', %s); }" % json.dumps(json.dumps(saved)))
        pg = ctx.new_page()
        pg.errs = []
        pg.on("pageerror", lambda e: pg.errs.append(str(e)[:150]))
        pg.goto("https://margintools.app" + path, wait_until="networkidle", timeout=60000)
        pg.wait_for_selector("html:not(.opening)", state="attached")
        return ctx, pg

    ctx, pg = visit()
    rows = pg.evaluate(ROWS)
    ok("a line a recipe", rows and max(r["h"] for r in rows[:30]) <= 48, sorted({r["h"] for r in rows}))
    ok("the first recipe is on the first screen", pg.evaluate("() => document.querySelector('#rows tr.main').getBoundingClientRect().top") < 420)
    ok("orange: fewer than 3 listed, nothing else", all(r["thin"] == (r["listed"] < 3) for r in rows), [r for r in rows if r["thin"] != (r["listed"] < 3)][:3])
    ok("orange materials say which", all(bool(r["why"]) == r["scarce"] for r in rows) and all("Fewer than 3 listed: " in r["why"] for r in rows if r["scarce"]))
    ok("grey: under one sold a day", all(r["few"] == (r["sold"] in ("0", "<1", "-")) for r in rows), [r["sold"] for r in rows][:9])
    ok("how many, and in what order", re.fullmatch(r"\d+ recipes, best profit first", pg.inner_text("#heroText")), pg.inner_text("#heroText"))
    pg.select_option("#rankBy", "roi")
    ok("another order says so", pg.inner_text("#heroText").endswith("best return first"), pg.inner_text("#heroText"))
    pg.select_option("#rankBy", "profit")
    ok("no labels, bars or cards left", pg.evaluate("() => document.querySelectorAll('#tab-rank .badge, #tab-rank .spd, #tab-rank .bar, .medal').length") == 0)
    # a recipe opened says in words what the colours mean
    n = next((i for i, r in enumerate(rows) if r["thin"] and r["scarce"]), None)
    if n is not None:
        pg.locator("#rows tr.main").nth(n).click()
        say = pg.locator("#rows tr.detail").nth(n).locator(".rk-say").inner_text()
        ok("opened: why it's orange", re.match(r"Only [12] listed, so the price may not hold\. Hard to buy right now, fewer than 3 listed: .+\.", say), say)
        boxes = pg.evaluate("i => [...document.querySelectorAll('#rows tr.detail')][i].querySelectorAll('.reag .nw').length && [...[...document.querySelectorAll('#rows tr.detail')][i].querySelectorAll('.reag .nw')].map(e => [getComputedStyle(e).whiteSpace, getComputedStyle(e).borderTopWidth])", n)
        ok("a price stays with its coin, without a box of its own", boxes and all(x == ["nowrap", "0px"] for x in boxes), boxes)
        ok("computers: the row's own buttons, not twice", not pg.locator("#rows tr.detail").nth(n).locator(".rk-acts").is_visible())
    # Filters
    edge = "() => [...document.querySelectorAll('#tab-rank th')].map(t => Math.round(t.getBoundingClientRect().right))"
    was = pg.evaluate(edge)
    pg.locator("#rows tr.main").nth(2).click()
    ok("opening a recipe moves no column", pg.evaluate(edge) == was, [was, pg.evaluate(edge)])
    ok("Filters: closed and unlit", not pg.is_visible("#advBody") and "on" not in pg.get_attribute("#advBtn", "class").split())
    pg.click("#advBtn")
    ok("Filters: opens", pg.is_visible("#minListings") and pg.get_attribute("#advBtn", "aria-expanded") == "true")
    ok("Filters: no empty Skill tier", pg.is_visible("#tierField") == (pg.evaluate("() => document.getElementById('tier').options.length") > 2))
    pg.fill("#minListings", "20"); pg.dispatch_event("#minListings", "change")
    ok("Filters: lit while it hides something", "on" in pg.get_attribute("#advBtn", "class").split() and all(r["listed"] >= 20 for r in pg.evaluate(ROWS)))
    pg.fill("#minListings", "0"); pg.dispatch_event("#minListings", "change")
    pg.click("#advBtn")
    pg.fill("#search", "conviction")
    ok("a search: no strip, and the count follows", pg.evaluate(QUICK) is None and re.match(r"\d+ recipes?", pg.inner_text("#heroText")) and all("onviction" in r["name"] for r in pg.evaluate(ROWS)))
    pg.fill("#search", "")
    ok("no script errors", not pg.errs, pg.errs[:2])
    ctx.close()

    # Sells every day: three best profits that sell; hidden when it would only repeat the list, or nothing sells
    def only(names_at):   # sold per day set by hand: recipe number -> a day
        def change(d):
            days, hours = len(d["days"]), d.get("hours") or []
            for house in d["houses"].values():
                for k in list(house): house[k] = [0] * days
                for k, v in names_at.items(): house[k] = [v] * days
            d["hours"] = [24] * days
            return d
        return change
    ids = None
    ctx, pg = visit()
    ids = pg.evaluate("() => [...document.querySelectorAll('#rows tr.main .rname')].map(a => [a.firstChild.textContent, (a.href.match(/item=(\\d+)/) || [])[1]])")
    ctx.close()
    at = lambda *n: {ids[i][1]: 3 for i in n}
    ctx, pg = visit(sales=only(at(4, 6, 9, 12)))
    ok("the three best that sell", pg.evaluate(QUICK) == [[ids[i][0], "3.0 sold a day"] for i in (4, 6, 9)], pg.evaluate(QUICK))
    pg.locator(".cq-b").nth(1).click()
    st = pg.evaluate("() => [document.activeElement.tagName, document.activeElement.innerText, document.activeElement.getAttribute('aria-expanded')]")
    ok("a click opens it in the list", st[0] == "TR" and ids[6][0] in st[1] and st[2] == "true", st)
    ctx.close()
    ctx, pg = visit(sales=only(at(7)))
    ok("one that sells: just that one", pg.evaluate(QUICK) == [[ids[7][0], "3.0 sold a day"]], pg.evaluate(QUICK))
    ctx.close()
    for name, which in (("nothing sells daily: no strip", {}), ("the list's own first three: no strip", at(0, 1, 2))):
        ctx, pg = visit(sales=only(which))
        ok(name, pg.evaluate(QUICK) is None, pg.evaluate(QUICK))
        ctx.close()

    # a much wider font (Verdana): the headings still end where their numbers do
    LINED = """() => { const end = e => { const r = document.createRange(); r.selectNodeContents(e); return r.getBoundingClientRect().right; };
        const tr = document.querySelector('#rows tr.main'); return [...document.querySelectorAll('#tab-rank th.num')].map((h, i) => [h.innerText, h.offsetWidth ? Math.round(end(h) - end(tr.cells[h.cellIndex])) : 0]).filter(x => Math.abs(x[1]) > 4); }"""
    for w in (1280, 820):
        ctx, pg = visit(w)
        ok(f"{w}: headings over their numbers", pg.evaluate(LINED) == [], pg.evaluate(LINED))
        pg.add_style_tag(content=":root { --sans: Verdana, 'DejaVu Sans', sans-serif !important; }")
        ok(f"{w}: with a wide font too", pg.evaluate(LINED) == [], pg.evaluate(LINED))
        ctx.close()

    # in between: still a line a recipe, long names shortened
    ctx, pg = visit(820)
    rows = pg.evaluate(ROWS)
    ok("820: a line a recipe, nothing under the next column", max(r["h"] for r in rows) <= 48 and all(r["end"] <= r["pl"] for r in rows) and pg.evaluate("() => document.documentElement.scrollWidth - innerWidth") <= 0, [r for r in rows if r["h"] > 48 or r["end"] > r["pl"]][:2])
    ctx.close()

    # phones
    for w in (700, 390, 320):
        ctx, pg = visit(w, 844)
        rows = pg.evaluate(ROWS)
        ok(f"{w}: nothing off the side", pg.evaluate("() => document.documentElement.scrollWidth - innerWidth") <= 0 and all(r["right"] <= w and r["end"] <= r["pl"] for r in rows), [r for r in rows if r["right"] > w or r["end"] > r["pl"]][:2])
        ok(f"{w}: listed and sold under the name", all(re.match(r"\d+ listed( · (under 1|[\d,.]+) sold a day)?$", r["small"].strip()) for r in rows), [r["small"] for r in rows][:4])
        ok(f"{w}: one bar", len({round(y) for y in pg.evaluate("() => ['#profBtn', '#skillField', '#advBtn'].map(s => { const r = document.querySelector(s).getBoundingClientRect(); return r.top + r.height / 2; })")}) == 1 and not pg.is_visible("#search") and not pg.is_visible("#rankBy"))
        pg.click("#advBtn")
        ok(f"{w}: Filters has the search and the order", pg.is_visible("#search") and pg.is_visible("#rankBy") and pg.evaluate("() => document.documentElement.scrollWidth - innerWidth") <= 0)
        pg.fill("#search", "manaflare")
        pg.click("#advBtn")
        ok(f"{w}: a search stays in sight with Filters closed", pg.is_visible("#search") and not pg.is_visible("#rankBy"))
        pg.fill("#search", "")
        ok(f"{w}: cleared: out of the way again", not pg.is_visible("#search"))
        pg.locator("#rows tr.main").nth(1).click()
        d = pg.locator("#rows tr.detail").nth(1)
        ok(f"{w}: opened, with its two buttons", d.locator(".rk-acts .navbtn").count() == 2 and d.locator(".rk-acts").is_visible())
        d.locator(".rk-acts .navbtn").nth(1).click()
        ok(f"{w}: a favorite is on top, with its star", pg.evaluate(ROWS)[0]["name"] == rows[1]["name"] and pg.locator("#rows tr.main").first.locator(".rk-fav").is_visible(), pg.evaluate(ROWS)[0])
        ok(f"{w}: no script errors", not pg.errs, pg.errs[:2])
        ctx.close()

    # the auction house panel
    for w in (1280, 390):
        ctx, pg = visit(w, 700, path="/dungeons", said=False)
        ok(f"{w}: one line asks", re.sub(r"\s+", " ", pg.inner_text("#houseNotice p")).startswith("Showing Horde · PvP") and pg.is_visible("#confirmHouse"), pg.inner_text("#houseNotice p"))
        pg.click("#houseChange")
        box = pg.evaluate("() => { const r = document.getElementById('housePop').getBoundingClientRect(); return [r.left, r.right, r.top - document.getElementById('houseChange').getBoundingClientRect().bottom, r.bottom, document.getElementById('housePop').scrollHeight - document.getElementById('housePop').clientHeight]; }")
        ok(f"{w}: the panel is right under it, all in view", box[0] >= 0 and box[1] <= w and 4 <= box[2] <= 12 and box[3] <= 700 and box[4] <= 0, box)
        ok(f"{w}: twelve houses, yours lit and in focus", pg.locator("#hpHouses button").count() == 12 and pg.locator("#hpHouses .on").count() == 1
           and pg.evaluate("() => document.activeElement.getAttribute('aria-label')") == "Horde, PvP", pg.evaluate("() => document.activeElement.outerHTML"))
        ok(f"{w}: the three crests are there", pg.evaluate("() => Promise.all([...document.querySelectorAll('#hpHouses img')].map(i => i.decode().then(() => i.naturalWidth)))") == [56] * 3)
        ok(f"{w}: a mouse click underlines nothing", not pg.evaluate("() => document.activeElement.matches(':focus-visible')"))
        foot = lambda: re.sub(r"\s+", " ", pg.inner_text("#housePop .hp-foot")) if pg.is_visible("#hpFoot") else None
        at_home = foot()
        pg.click("#hpSides button >> text=Europe")
        ok(f"{w}: the way to find yours: the addon or by price; Europe, from here: the addon", at_home == "Not sure? The Margin Tools addon tells you, or find it by price." and foot() == "Not sure? The Margin Tools addon tells you.", [at_home, foot()])
        pg.keyboard.press("Escape")
        ok(f"{w}: Escape closes it, back to the button", not pg.is_visible("#housePop") and not pg.is_visible("#houseDim") and pg.evaluate("() => document.activeElement.id") == "houseChange")
        pg.click("#houseChange"); pg.mouse.click(w // 2, 690)
        ok(f"{w}: a click beside it closes it", not pg.is_visible("#housePop"))
        pg.click("#houseChange"); pg.click("#houseChange")
        ok(f"{w}: the button closes it too", not pg.is_visible("#housePop"))
        pg.click("#findHouseBtn")
        ok(f"{w}: Change opens it", pg.is_visible("#housePop"))
        pg.click('#hpHouses button[aria-label="Blackwater, RP"]')
        pg.wait_for_timeout(400)
        st = pg.evaluate("() => [document.getElementById('house').value, document.getElementById('houseBarName').textContent, document.getElementById('picker').hidden, document.getElementById('housePop').hidden, JSON.parse(localStorage.getItem('forever-settings')).confirmed['1']]")
        ok(f"{w}: one click picks it", st == ["121", "Blackwater · RP", True, True, True], st)
        pg.click("#houseChange"); pg.click("#houseLinkBtn")
        pg.wait_for_timeout(500)
        ok(f"{w}: find it by price", pg.is_visible("#findItem1") and not pg.is_visible("#housePop") and pg.evaluate("() => document.activeElement.id") == "findItem1")
        pg.click("#closeFinder")
        ok(f"{w}: and it closes again", not pg.is_visible("#findItem1") and pg.evaluate("() => document.getElementById('picker').hidden"))
        ok(f"{w}: panel, no script errors", not pg.errs, pg.errs[:2])
        ctx.close()

    # an older copy of the page with this script: the new page is asked for, once
    for name, keeps in (("an old page: the new one is fetched", False), ("the same old page again: no endless reloading", True)):
        n = []
        def old(ctx):
            def go(r):
                n.append(1)
                html = site("index.html")
                r.fulfill(body=html.replace('id="housePop"', 'id="housePopOld"') if keeps or len(n) == 1 else html, content_type="text/html")
            ctx.route(re.compile(r"^https://margintools\.app/crafting$"), go)
        ctx, pg = visit(page=old)
        pg.wait_for_timeout(300)
        ok(name, len(n) == 2 and not pg.errs and (pg.is_visible("#errors") if keeps else pg.locator("#rows tr.main").count() > 9), [len(n), pg.errs[:1]])
        ctx.close()
    b.close()
R.done()
