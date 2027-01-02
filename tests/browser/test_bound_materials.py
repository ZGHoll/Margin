"""A craft that needs something nobody can sell (Persuader's Skin of Shadow) is in Crafting's list like any other, and says so; one with a
material that isn't listed right now stands at the end of Everything (Zach, 01/01/2027: "continue to show recipes even if an item can't
be bought"). Prices and sales are made up here."""
import json, os, re
from playwright.sync_api import sync_playwright
from common import serve_site, site, Results
R = Results("materials that can't be bought")
ok = R.ok


def recipe(i, name, item, mats, skill=300):
    return {"id": i, "name": name, "item": name, "item_id": item, "tier": "Blacksmithing", "qty": 1, "skill": skill, "src": {"t": 1},
            "reagents": [dict({"id": m[0], "name": m[1], "qty": m[2]}, **({"bound": 1} if len(m) > 3 else {})) for m in mats]}


BAR, SKIN, ORB = (12360, "Arcanite Bar", 10), (12753, "Skin of Shadow", 2, True), (12811, "Righteous Orb", 1)
MINE = [recipe(1, "Persuader", 22384, [BAR, SKIN]), recipe(2, "Sageblade", 22383, [BAR]), recipe(3, "Orbless Mace", 12784, [BAR, ORB]),
        recipe(4, "Nobody's Axe", 12798, [BAR]), recipe(5, "Serenity", 12781, [BAR])]
PRICES = {"12360": [20, 20, 20, 90], "22384": [640, 640, 640, 13], "22383": [470, 470, 470, 15], "12784": [300, 300, 300, 4], "12781": [215, 215, 215, 6]}

with sync_playwright() as p:
    b = p.chromium.launch()
    for w, h in ((1280, 900), (390, 844)):
        c = b.new_context(viewport={"width": w, "height": h}, reduced_motion="reduce")
        serve_site(c)

        def data(r):
            d = r.fetch().json()
            d["prices"]["113"] = {**{k: v for k, v in d["prices"]["113"].items() if k not in ("12753", "12811", "12798")}, **PRICES}
            d["vendor"]["12753"] = 0.24   # (a price the game has for it, though no vendor sells one)
            d["vendor"].pop("12811", None)
            r.fulfill(json=d)

        def recipes(r):
            d = r.fetch().json()
            for x in d["professions"]:
                if x["name"] == "Blacksmithing": x["recipes"] = MINE
            r.fulfill(json=d)
        c.route(re.compile(r"margintools\.app/data\.json"), data)
        c.route(re.compile(r"/recipes\.json"), recipes)
        saved = {"ruleset": 1, "houses": {"1": "113"}, "confirmed": {"1": True}, "profession": "Blacksmithing", "mySkills": {"Blacksmithing": 300}}
        c.add_init_script("localStorage.setItem('forever-settings', %s); localStorage.setItem('margin-landed2', '1');" % json.dumps(json.dumps(saved)))
        pg = c.new_page(); errs = []
        pg.on("pageerror", lambda e: errs.append(str(e)[:150]))
        pg.goto("https://margintools.app/crafting", wait_until="networkidle", timeout=60000)
        pg.wait_for_selector("html:not(.opening)", state="attached"); pg.wait_for_timeout(700)
        at = "phone: " if w < 500 else "desktop: "
        pg.evaluate("() => { const x = [...document.querySelectorAll('.k-craft .k-seg button')].find(b => b.textContent === 'Everything'); x.click(); }"); pg.wait_for_timeout(700)
        rows = pg.evaluate("() => [...document.querySelectorAll('.k-craft ul.bars li:not(.out)')].sort((a, b) => a.getBoundingClientRect().top - b.getBoundingClientRect().top).map(l => l.innerText.replace(/\\s+/g, ' '))")
        names = [next((m["name"] for m in MINE if m["name"] in r), r) for r in rows]
        ok(at + "every recipe is there, by profit, and what can't be worked out last", names == ["Persuader", "Sageblade", "Serenity", "Orbless Mace", "Nobody's Axe"], names)
        ok(at + "Persuader says what you get yourself, and its profit leaves that out", ("+ 2 soulbound" if w < 500 else "also needs 2 Skin of Shadow") in rows[0] and "408" in rows[0], rows[0])
        ok(at + "one with a material that isn't listed says that", ("no price now" if w < 500 else "a material has no price now") in rows[3] and "none listed" in rows[4], rows[3:])
        pg.click(".k-craft ul.bars li:has-text('Persuader') .k-row"); pg.wait_for_timeout(700)
        d = pg.evaluate("() => { const d = [...document.querySelectorAll('.k-det')].filter(x => x.offsetParent && (!x.closest('.k-ly') || x.closest('.k-ly.on'))).pop(); return d ? d.innerText.replace(/\\s+/g, ' ') : ''; }")
        ok(at + "opened: why, and which material", "Also needs 2 Skin of Shadow. Those can't be traded, so you get them yourself" in d and ("can't be traded" in d or w < 500) and "You keep 408g" in d, d)
        if w > 500:
            got = pg.evaluate("() => [{}, { buyable: true }].map(o => MarginApp.computeRows(MarginApp.data, Object.assign({}, MarginApp.settings(), { profession: 'Blacksmithing', hideIncomplete: true }, o)).map(r => r.name))")
            ok("only a headline leaves it out", "Persuader" in got[0] and "Persuader" not in got[1] and "Sageblade" in got[1], got)
            code = pg.evaluate("() => { const c = MarginApp.code(113, [{ itemId: 22384, qty: 1 }], [{ id: 12360, qty: 10, source: 'auction' }, { id: 12753, qty: 2, source: 'own' }]); return c; }")
            ok("the code for the addon buys the bars, never the skins", "buy=12360x10" in code and "12753" not in code, code)
        # Plan has it too, with an asterisk and the footnote
        pg.evaluate("localStorage.setItem('margin-plan', JSON.stringify({ skills: { Blacksmithing: 300 }, level: 60, group: 'solo' }))")
        pg.goto("https://margintools.app/plan", wait_until="networkidle", timeout=60000)
        pg.wait_for_selector("html:not(.opening)", state="attached"); pg.wait_for_timeout(900)
        tile = pg.locator(".k-plan .k-row:has-text('Persuader')").first
        ok(at + "Plan: it's there, with an asterisk", tile.count() == 1 and "*" in tile.inner_text(), pg.evaluate("() => document.querySelector('.k-plan') && document.querySelector('.k-plan').innerText.slice(0, 400)"))
        if tile.count():
            tile.click(); pg.wait_for_timeout(900)
            d = pg.evaluate("() => { const d = [...document.querySelectorAll('.k-cap')].filter(x => x.offsetParent && (!x.closest('.k-ly') || x.closest('.k-ly.on'))).pop(); return d ? d.innerText.replace(/\\s+/g, ' ') : ''; }")
            ok(at + "Plan: the footnote", "* Also needs 2 Skin of Shadow." in d, d)
            if os.environ.get("SHOTS"): pg.screenshot(path=os.environ["SHOTS"] + "/plan%d.png" % w)
            if w > 500:   # a low window: the footnote's two lines used to run up into the heading (01/01/2027)
                for lw, lh in ((861, 620), (1024, 600), (1280, 640)):
                    pg.set_viewport_size({"width": lw, "height": lh}); pg.wait_for_timeout(700)
                    tops = pg.evaluate("() => { const c = [...document.querySelectorAll('.k-plan .k-ly.on .k-cap')].pop(), s = document.querySelector('.k-plan .k-sub'); return [c.getBoundingClientRect().top, s.getBoundingClientRect().bottom]; }")
                    ok("Plan at %dx%d: clear of the heading" % (lw, lh), tops[0] >= tops[1] - 1, tops)
                pg.set_viewport_size({"width": w, "height": h})
        ok(at + "no sideways scroll, no errors", pg.evaluate("document.documentElement.scrollWidth <= innerWidth + 1") and not errs, errs)
        c.close()
    b.close()
raise SystemExit(R.done())
