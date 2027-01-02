"""Crafting's list (the new look, 12/28/2026): what sells daily first, Everything, the filters, every width. And the auction
house panel (12/23/2026): US or Europe first, then every house at once."""
import json, re
from playwright.sync_api import sync_playwright
from common import serve_site, site, Results
R = Results("crafting")
ok = R.ok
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
        pg.wait_for_timeout(700)
        return ctx, pg

    LIST = """() => [...document.querySelectorAll('.k-craft ul.bars li:not(.out)')].map(l => ({ name: l.querySelector('b .k-tip').textContent, k: l.dataset.k, text: l.innerText, h: Math.round(l.getBoundingClientRect().height) }))"""
    say = lambda t: pg.evaluate("t => [...document.querySelectorAll('.k-craft .k-seg button')].find(b => b.textContent === t).click()", t) or pg.wait_for_timeout(700)
    lit = lambda t: pg.evaluate("t => [...document.querySelectorAll('.k-craft .k-seg button')].find(b => b.textContent === t).classList.contains('on')", t)

    def filters(sel, value):   # one of the Filters' boxes
        if "on" not in pg.get_attribute(".k-craft .k-fil", "class").split(): pg.click(".k-craft .k-filt"); pg.wait_for_timeout(200)
        if value is None: pg.evaluate("s => document.querySelector('.k-craft .k-fil ' + s).click()", sel)
        else: pg.fill(".k-craft .k-fil " + sel, value); pg.dispatch_event(".k-craft .k-fil " + sel, "change")
        pg.wait_for_timeout(700)

    ctx, pg = visit()
    ok("Tailoring, as you left it", pg.locator(".k-craft .k-seg.ic button.on").first.inner_text().strip() == "Tailoring" and pg.evaluate("document.title") == "WoW Forever Tailoring profits | Margin")
    ok("Sells daily is on, and everything listed does", lit("Sells daily") and all("sold a day" in r["text"] or r["name"] in r["text"].split("materials")[0] and "materials" in r["text"] for r in pg.evaluate(LIST)), [r["text"] for r in pg.evaluate(LIST)][:3])
    say("Everything")
    whole = pg.evaluate(LIST)
    more = pg.locator(".k-craft .k-more")
    ok("Everything: more than the first screen, on a button", len(whole) >= 10 and more.is_visible(), len(whole))
    more.click(); pg.wait_for_timeout(500)
    ok("the button brings more", len(pg.evaluate(LIST)) > len(whole), (len(whole), len(pg.evaluate(LIST))))
    filters(".ml", "20")
    listed = pg.evaluate("n => { const s = MarginApp.settings(), R = MarginApp.computeRows(MarginApp.data, Object.assign({}, s, { minListings: 0 })); return n.map(x => (R.find(r => r.name === x) || {}).listings); }", [r["name"] for r in pg.evaluate(LIST)])
    ok("Filters: at least 20 listed", listed and min(listed) >= 20, listed)
    pg.keyboard.press("Escape")
    ok("Filters: lit while it hides something", "on" in pg.get_attribute(".k-craft .k-filt", "class").split())
    filters(".ml", "0"); filters(".sk", "150")
    ok("Filters: only what your skill makes", pg.evaluate("n => { const R = MarginApp.computeRows(MarginApp.data, Object.assign({}, MarginApp.settings(), { maxSkill: 0 })); return n.every(x => (R.find(r => r.name === x) || {}).skill <= 150); }", [r["name"] for r in pg.evaluate(LIST)]))
    filters(".sk", ""); pg.keyboard.press("Escape")
    ok("no script errors", not pg.errs, pg.errs[:2])
    ctx.close()

    # Sells daily, with sold per day set by hand: exactly those; with fewer than three it would hide too much, so it shows everything
    def only(names_at):   # recipe's item -> a day
        def change(d):
            days = len(d["days"])
            for house in d["houses"].values():
                for k in list(house): house[k] = [0] * days
                for k, v in names_at.items(): house[k] = [v] * days
            d["hours"] = [24] * days
            return d
        return change
    ctx, pg = visit()
    best = pg.evaluate("() => MarginApp.computeRows(MarginApp.data, MarginApp.settings()).filter(r => r.status === 'ok' && r.profit > 0).sort((a, b) => b.profit - a.profit).slice(0, 14).map(r => [r.name, String(r.itemId)])")
    ctx.close()
    at = lambda *n: {best[i][1]: 3 for i in n}
    ctx, pg = visit(sales=only(at(2, 5, 6, 9)))
    ok("Sells daily: the four that do, best first", [r["name"] for r in pg.evaluate(LIST)] == [best[i][0] for i in (2, 5, 6, 9)], ([r["name"] for r in pg.evaluate(LIST)], [best[i][0] for i in (2, 5, 6, 9)]))
    ctx.close()
    ctx, pg = visit(sales=only(at(3)))
    ok("only one does: everything is shown instead", lit("Everything") and len(pg.evaluate(LIST)) >= 10, len(pg.evaluate(LIST)))
    ctx.close()

    for w in (1100, 820, 390, 320):
        ctx, pg = visit(w, 844)
        ok(f"{w}: nothing off the side, every row as tall as the next", pg.evaluate("document.documentElement.scrollWidth - innerWidth") <= 0 and len({r["h"] for r in pg.evaluate(LIST)}) == 1, {r["h"] for r in pg.evaluate(LIST)})
        cut = pg.evaluate("() => [...document.querySelectorAll('.k-craft ul.bars li')].filter(l => { const n = l.querySelector('.k-nm b').getBoundingClientRect(), v = l.querySelector('.k-v').getBoundingClientRect(); return n.right > v.left + 1 || v.right > innerWidth; }).map(l => l.innerText)")
        ok(f"{w}: no name runs into its profit", not cut, cut[:2])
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
        ok(name, len(n) == 2 and not pg.errs and (pg.is_visible("#errors") if keeps else pg.locator(".k-craft ul.bars li").count() > 3), [len(n), pg.errs[:1]])
        ctx.close()
    # "My skill" is one profession's (01/01/2027): Tailoring's 240 hid Persuader and the rest of Blacksmithing above 240
    skill = "() => [MarginApp.settings().profession, MarginApp.settings().maxSkill]"
    low = lambda more: lambda ctx: ctx.add_init_script("if (!sessionStorage.seeded) { sessionStorage.seeded = 1; localStorage.setItem('forever-settings', %s); }" % json.dumps(json.dumps(dict({"ruleset": 1, "houses": {"1": "113"}, "confirmed": {"1": True}, "mySkills": {"Tailoring": 240}}, **more))))
    ctx, pg = visit(page=low({"profession": "Tailoring"}))
    at = lambda prof: pg.evaluate("p => MarginApp.setProfession(p)", prof) or pg.wait_for_timeout(300) or pg.evaluate(skill)
    got = [pg.evaluate(skill), at("Blacksmithing")]
    ok("another profession doesn't get Tailoring's skill", got == [["Tailoring", 240], ["Blacksmithing", 0]], got)
    pg.evaluate("() => { const i = document.getElementById('maxSkill'); i.value = '200'; i.dispatchEvent(new Event('change')); }")
    got = [at("Tailoring"), at("Blacksmithing")]
    ok("and back: each has its own", got == [["Tailoring", 240], ["Blacksmithing", 200]], got)
    pg.reload(wait_until="networkidle"); pg.wait_for_selector("html:not(.opening)", state="attached")
    ok("one you typed stays after a reload", pg.evaluate(skill) == ["Blacksmithing", 200], pg.evaluate(skill))
    ctx.close()
    for what, more, want in (("saved with Tailoring's number: put right", {"profession": "Blacksmithing", "maxSkill": 240}, 0),
                             ("saved with one of its own: kept", {"profession": "Blacksmithing", "maxSkill": 185}, 185)):
        ctx, pg = visit(page=low(more))
        ok(what, pg.evaluate(skill) == ["Blacksmithing", want] and not pg.errs, [pg.evaluate(skill), pg.errs[:1]])
        ctx.close()
    b.close()
R.done()
