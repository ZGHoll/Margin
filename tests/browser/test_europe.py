"""Europe's auction houses beside the US ones (12/23/2026): same numbers, other prices. A US visitor gets the US files
and nothing of Europe's; picking an EU house opens the page there; a first visit on European time starts there."""
import json, re, urllib.request
from playwright.sync_api import sync_playwright
from common import serve_site, site, Results
R = Results("europe")
ok = R.ok
SIDED = re.compile(r"margintools\.app/(eu/)?((data|flips|dungeons|crates|raid|disenchant|turnover|sales|history)\.json|(sales|history)/)")

def get(name):
    return json.load(urllib.request.urlopen(urllib.request.Request("https://margintools.app/" + name, headers={"User-Agent": "margin-tests"}), timeout=60))
us = get("data.json")
us.pop("other_houses", None)
brief = lambda d: [{k: h.get(k) for k in ("id", "name", "label", "listings")} for h in d["houses"]]
eu = json.loads(json.dumps(us))
eu["region"] = "eu"
for h in eu["houses"]:
    h["label"] = "EU " + h["label"]
for house in eu["prices"].values():
    for row in house.values():
        for i in (0, 1):   # the lowest and the market price: three times the US ones
            if isinstance(row, list) and len(row) > i and isinstance(row[i], (int, float)) and row[i]:
                row[i] *= 3
us["other_houses"], eu["other_houses"] = {"eu": brief(eu)}, {"us": brief(us)}

with sync_playwright() as p:
    b = p.chromium.launch()

    def visit(zone="America/Los_Angeles", path="/plan", saved=None, missing=False, old=False, early=False):
        ctx = b.new_context(viewport={"width": 1280, "height": 900}, timezone_id=zone)
        serve_site(ctx)
        theme = re.sub(r"var EU_FROM = [^;]+;", "var EU_FROM = %s;" % ("Infinity" if early else "0"), site("theme.js"))   # (its first days)
        ctx.route("**/theme.js*", lambda r: r.fulfill(body=theme, content_type="application/javascript"))
        asked = []
        def side(r):
            name = r.request.url.split("margintools.app/")[1].split("?")[0]
            asked.append(name)
            if name == "data.json":
                r.fulfill(body=json.dumps({k: v for k, v in us.items() if not (old and k == "other_houses")}), content_type="application/json")
            elif name.startswith("eu/"):
                if missing: r.fulfill(status=404, body="no")
                elif name == "eu/data.json": r.fulfill(body=json.dumps(eu), content_type="application/json")
                else: r.continue_(url=r.request.url.replace("/eu/", "/"))
            else: r.fallback()
        ctx.route(SIDED, side)
        if saved:
            ctx.add_init_script("if (!sessionStorage.seeded) { sessionStorage.seeded = 1; for (const [k, v] of Object.entries(%s)) localStorage.setItem(k, v); }" % json.dumps(saved))
        pg = ctx.new_page()
        pg.errs = []
        pg.on("pageerror", lambda e: pg.errs.append(str(e)[:150]))
        pg.goto("https://margintools.app" + path, wait_until="networkidle", timeout=60000)
        pg.wait_for_selector("html:not(.opening)", state="attached")
        return ctx, pg, asked

    state = """() => ({ house: document.getElementById('house').value, bar: document.getElementById('houseBarName').textContent,
        ask: document.getElementById('houseNotice').hidden ? null : document.getElementById('houseNoticeName').textContent, hash: location.hash, path: location.pathname,
        kept: localStorage.getItem('margin-region'), saved: JSON.parse(localStorage.getItem('forever-settings') || '{}'),
        errors: document.getElementById('errors').hidden ? '' : document.getElementById('errors').textContent })"""
    pick = "v => { const h = document.getElementById('house'); h.value = v; h.dispatchEvent(new Event('change', { bubbles: true })); }"

    def cross(pg, value):   # (the address changes just before the page opens again: only the new page's own region counts)
        pg.evaluate(pick, value)
        pg.wait_for_function("r => window.marginRegion === r && document.getElementById('houseBarName') && document.getElementById('houseBarName').textContent && "
                             "!document.documentElement.classList.contains('opening')", arg=value[:2], timeout=30000)
        pg.wait_for_load_state("networkidle")

    # a US visitor: as before, the EU houses only in the list
    ctx, pg, asked = visit()
    s = pg.evaluate(state)
    ok("US: the US files only", asked and not [a for a in asked if a.startswith("eu/")], asked)
    ok("US: a US house, as before", s["house"] == "113" and s["ask"] == "Horde \u00b7 PvP" and "g=" not in s["hash"] and s["kept"] is None, s)
    groups = pg.evaluate("() => [...document.querySelectorAll('#house optgroup')].map(g => [g.label, [...g.children].map(o => [o.value, o.getAttribute('data-short').split(' \u00b7 ')[0]])])")
    ok("the list: the same three headings", [g[0].split(" ")[0] for g in groups] == ["Alliance", "Horde", "Blackwater"], groups)
    ok("the list: US first, then EU, both in the same order", all([o[1] for o in g[1]] == ["PvP", "Normal", "RP", "RP PvP", "EU PvP", "EU Normal", "EU RP", "EU RP PvP"] for g in groups), groups)
    ok("the list: EU numbers say so", [o[0] for o in groups[1][1]] == ["113", "114", "120", "124", "eu:113", "eu:114", "eu:120", "eu:124"], groups[1])
    ok("no script errors", not pg.errs, pg.errs[:2])

    # picking an EU house: the page opens there, on the same tab
    asked.clear()
    pg.evaluate("() => document.querySelector('[data-section=\"prices\"]').click()")
    pg.wait_for_timeout(400)
    asked.clear()
    pg.click("#houseChange")
    pg.click("#hpSides button >> text=Europe")
    ok("the panel: Europe's houses, and the page still shows the US", pg.evaluate("() => [...document.querySelectorAll('#hpHouses button')].map(b => b.textContent).join(' ')") == " ".join(["PvP Normal RP RP PvP"] * 3)
       and pg.evaluate("() => [document.getElementById('house').value, !!document.querySelector('#hpHouses .on'), document.getElementById('hpFind').hidden]") == ["113", False, True])
    asked.clear()
    pg.click('#hpHouses button[aria-label="Horde, Europe, Normal"]')
    pg.wait_for_function("() => window.marginRegion === 'eu' && document.getElementById('houseBarName') && document.getElementById('houseBarName').textContent && !document.documentElement.classList.contains('opening')", timeout=30000)
    pg.wait_for_load_state("networkidle")
    s = pg.evaluate(state)
    ok("picked: the European house is yours", s["house"] == "114" and s["bar"].startswith("Horde \u00b7 EU Normal") and s["ask"] is None, s)
    ok("picked: the same tab, and the link says Europe", s["path"] == "/prices" and "h=114" in s["hash"] and "g=eu" in s["hash"], s)
    ok("picked: remembered beside your US house", s["kept"] == "eu" and s["saved"]["houses"] == {"1": "113", "eu:1": "114"} and s["saved"]["confirmed"] == {"1": False, "eu:1": True}, s["saved"])
    ok("picked: Europe's files only", asked and all(a.startswith("eu/") for a in asked), asked)
    asked.clear()
    pg.goto("https://margintools.app/crafting", wait_until="networkidle", timeout=60000)
    s = pg.evaluate(state)
    ok("next visit: still there, whatever the clock says", s["house"] == "114" and s["bar"].startswith("Horde \u00b7 EU Normal") and all(a.startswith("eu/") for a in asked), [s, asked])
    # an addon that only knows US houses syncs: the European one stays
    pg.evaluate("""() => { const s = JSON.parse(localStorage.getItem('forever-settings')); s.houses['1'] = '111'; s.confirmed['1'] = true; s.mySkills = { Tailoring: 300 };
        localStorage.setItem('forever-settings', JSON.stringify(s)); window.dispatchEvent(new CustomEvent('margin:synced', { detail: {} })); }""")
    s = pg.evaluate(state)
    ok("a sync: your professions, not another house", s["house"] == "114" and s["saved"]["houses"] == {"1": "111", "eu:1": "114"} and s["saved"]["mySkills"] == {"Tailoring": 300}, s["saved"])
    # and back
    asked.clear()
    cross(pg, "us:120")
    s = pg.evaluate(state)
    ok("back: the US house", s["house"] == "120" and s["bar"].startswith("Horde \u00b7 RP") and "EU" not in s["bar"] and "g=" not in s["hash"] and s["kept"] == "us", s)
    ok("back: the US files", asked and not [a for a in asked if a.startswith("eu/")], asked)
    ok("back: no script errors", not pg.errs, pg.errs[:2])
    ctx.close()

    # an addon that knows it's in Europe syncs while the page shows the US: it opens there
    ctx, pg, asked = visit(path="/dungeons")
    asked.clear()
    pg.evaluate("""() => { const s = JSON.parse(localStorage.getItem('forever-settings')); s.houses['eu:1'] = '119'; s.confirmed['eu:1'] = true;
        localStorage.setItem('forever-settings', JSON.stringify(s)); localStorage.setItem('margin-region', 'eu');
        window.dispatchEvent(new CustomEvent('margin:synced', { detail: { house: { ruleset: '1', house: '119', side: 'eu' } } })); }""")
    pg.wait_for_function("() => window.marginRegion === 'eu' && document.getElementById('houseBarName') && document.getElementById('houseBarName').textContent", timeout=30000)
    pg.wait_for_load_state("networkidle")
    s = pg.evaluate(state)
    ok("a European addon's sync opens Europe, on the same tab", s["house"] == "119" and s["bar"].startswith("Alliance \u00b7 EU RP") and s["path"] == "/dungeons" and all(a.startswith("eu/") for a in asked), [s, asked])
    ctx.close()

    # who starts where
    for label, kw, house, bar in (
        ("a first visit on European time", dict(zone="Europe/Berlin"), "113", "Horde \u00b7 EU PvP"),
        ("Europe's first days: a first visit still starts in the US", dict(zone="Europe/Berlin", early=True), "113", "Horde \u00b7 PvP"),
        ("European time, but a US house said to be yours", dict(zone="Europe/Berlin", saved={"forever-settings": json.dumps({"ruleset": 1, "houses": {"1": "111"}, "confirmed": {"1": True}})}), "111", "Alliance \u00b7 Normal"),
        ("European time and a link to a US house", dict(zone="Europe/Paris", path="/plan#r=1&h=117"), "117", "Blackwater \u00b7 Normal"),
        ("US time and a link to an EU house", dict(path="/plan#r=1&h=117&g=eu"), "117", "Blackwater \u00b7 EU Normal"),
        ("you picked Europe: an old link keeps you there", dict(path="/plan#r=1&h=117", saved={"margin-region": "eu"}), "117", "Blackwater \u00b7 EU Normal"),
        ("London too", dict(zone="Europe/London", path="/crafting"), "113", "Horde \u00b7 EU PvP"),
        ("Europe's files missing: the US ones, and it says so", dict(zone="Europe/Berlin", missing=True), "113", "Horde \u00b7 PvP"),
        ("prices from before Europe: the list as it was", dict(old=True), "113", "Horde \u00b7 PvP"),
    ):
        ctx, pg, asked = visit(**kw)
        pg.wait_for_timeout(300)
        s = pg.evaluate(state)
        name = pg.evaluate("() => document.getElementById('house').selectedOptions[0].textContent")
        ok(label, s["house"] == house and name.startswith(bar), [s, name])
        ok(label + ": not written down as your pick", s["kept"] in (None, (kw.get("saved") or {}).get("margin-region")), s["kept"])
        if kw.get("missing"):
            ok("missing: says so", "Europe's prices didn't load" in s["errors"], s)
        if kw.get("old"):
            ok("old: no region to pick", pg.evaluate("() => { document.getElementById('houseChange').click(); return document.getElementById('hpRegion').hidden && document.querySelectorAll('#hpHouses button').length; }") == len(us["houses"]))
            ok("old: only US houses", pg.evaluate("() => document.querySelectorAll('#house option').length") == len(us["houses"]))
        ok(label + ": no script errors", not pg.errs, pg.errs[:2])
        ctx.close()
    b.close()
R.done()
