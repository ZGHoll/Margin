"""Party and guild boards (12/20/2026): the switch shows only once there's a party or a competition; names in class
colours, class only for someone hidden, names as plain text; desktop, phone, every theme."""
import json, tempfile, time
from playwright.sync_api import sync_playwright
from common import serve_site, serve_c, say_yes, Results
R = Results("parties")
ok = R.ok
now = int(time.time())
D = "Stratholme: Live"
FIVE = [["Ada Vale", "MAGE"], ["", "ROGUE"], ["Cy Holt", "WARRIOR"], ["Di <b>Marsh</b>", "DRUID"], ["Su Ln", "PRIEST"]]
row = lambda g, secs, n, five=FIVE: [g, "Horde", "PvP", five, secs, now - 7200, n]
EMPTY = {"fast": [], "gph": [], "gold": []}
PLAYERS = {"fast": [["Thornwick", "ROGUE", 5, "PvP", 2400, now - 3600]], "gph": [], "gold": []}
LB = {"updated": "x", "week": now - 86400, "next": now + 3 * 86400, "dungeons": {D: {
    "week": dict(PLAYERS, party=[row("Ashen Vow", 2292, 2), row("", 2507, 1), row("Ironbrew", 4290, 1), row("", 4300, 1)], guild=[row("Ashen Vow", 2292, 14)]),
    "all": dict(PLAYERS, party=[row("Night Market", 2100, 1)], guild=[])}}}
OLD = {"updated": "x", "week": now - 86400, "next": now + 3 * 86400, "dungeons": {D: {"week": PLAYERS, "all": PLAYERS}}}
with sync_playwright() as p:
    b = p.chromium.launch()
    def visit(w, theme, lb, comp=None):
        ctx = b.new_context(viewport={"width": w, "height": 900}, is_mobile=w < 500, has_touch=w < 500)
        ctx.add_init_script("try{localStorage.setItem('forever-theme','%s')}catch(e){}" % theme)
        serve_site(ctx); serve_c(ctx)
        ctx.route("**/leaderboards.json*", lambda r: r.fulfill(body=json.dumps(lb), content_type="application/json"))
        if comp:
            ctx.route("**/competition.json*", lambda r: r.fulfill(body=json.dumps(comp), content_type="application/json"))
            # its popup closed already (test_competition.py checks it): on a busy PC it opened over the tab this clicks
            ctx.add_init_script("try{localStorage.setItem('%s', %s)}catch(e){}" % ("margin-competition", json.dumps(comp["dungeon"] + "|" + comp["ends"])))
        pg = ctx.new_page(); pg.errs = []
        pg.on("pageerror", lambda e: pg.errs.append(str(e)[:150]))
        pg.goto("https://margintools.app/dungeons", wait_until="networkidle", timeout=60000)
        say_yes(pg)
        pg.locator('.sec.dtab[data-dtab="boards"]').click()
        pg.wait_for_selector("#boardsBody .lb-bar", timeout=15000)
        pg.wait_for_function("() => !document.querySelector('#top.k-come') && !document.getElementById('top').getAnimations().length")   # (it rises 7px as it fades in)
        return ctx, pg
    for w, theme in ((1280, "dark"), (390, "dark"), (1280, "light"), (320, "graphite")):
        L = f"{w}px {theme}"
        ctx, pg = visit(w, theme, LB)
        body = pg.locator("#boardsBody")
        ok(f"{L}: opens on Parties", pg.locator(".lb-who .on").inner_text() == "Parties")
        ok(f"{L}: each dungeon's fastest party", "<Ashen Vow>" in body.inner_text() and "38:12" in body.inner_text())
        pg.locator("#boardsBody tr.route-row", has_text=D).locator("td").first.click()   # (the names in the row are armory links)
        pg.wait_for_selector("#boardsBody .lb-medal", timeout=5000)
        ok(f"{L}: a dungeon's parties", pg.locator("#boardsBody tbody tr").count() == 4 and "Mixed party" in body.inner_text() and "1:11:30" in body.inner_text())
        first = pg.locator("#boardsBody .lb-party").first
        ok(f"{L}: five names, class only for the hidden one", first.locator(".lb-p").count() == 5 and first.locator(".lb-hid").inner_text() == "Rogue")
        ok(f"{L}: names are plain text", "Di <b>Marsh</b>" in first.inner_text())
        links = first.locator("a.lb-p")
        ok(f"{L}: named characters open their armory page", links.count() == 4 and first.locator("span.lb-hid").count() == 1
           and links.first.get_attribute("target") == "_blank"
           and links.first.get_attribute("href").startswith("https://worldofwarcraft.blizzard.com/en-us/forever/us/armory/character/"),
           links.first.get_attribute("href"))
        ok(f"{L}: a name with markup can't break its link", "%3Cb%3E" in (first.locator("a.lb-p", has_text="Marsh").get_attribute("href") or ""))
        ok(f"{L}: names keep their class colour", first.locator("a.lb-p.c-warrior, a.lb-p.c-priest, a.lb-p.c-mage, a.lb-p.c-shaman, a.lb-p.c-warlock, a.lb-p.c-druid, a.lb-p.c-hunter, a.lb-p.c-paladin").count() >= 1
           and all(first.locator("a.lb-p").nth(i).evaluate("e => getComputedStyle(e).color") != "rgb(243, 220, 154)" for i in range(links.count())))
        ok(f"{L}: one board, no gold tabs", pg.locator(".lb-tabs").count() == 0)
        ok(f"{L}: who can win is on the row", "Horde \u00b7 PvP \u00b7 2 uploads agree" == pg.locator("#boardsBody tbody tr").first.get_attribute("title"))
        pick = pg.evaluate("(() => { const e = document.querySelector('.lb-who .on'), c = getComputedStyle(e); return [c.color, c.backgroundColor] })()")
        lum = lambda t: sum(float(x) for x in t[t.index("(") + 1:-1].split(",")[:3]) / 3
        ok(f"{L}: the picked view can be read", abs(lum(pick[0]) - lum(pick[1])) > 100, pick)
        pg.screenshot(path=f"{tempfile.gettempdir()}/party-{w}-{theme}.png")
        ok(f"{L}: no sideways scrolling", pg.evaluate("document.documentElement.scrollWidth") <= w + 1)
        pg.locator(".lb-who .seg-b", has_text="Guilds").click()
        ok(f"{L}: guilds, with their clears", pg.locator("#boardsBody tbody tr").count() == 1 and (w < 700 or "14" in body.inner_text()))
        pg.locator(".seg-b", has_text="All-time").click()
        ok(f"{L}: an empty board says so", "No guild clears of" in body.inner_text())
        pg.locator(".lb-who .seg-b", has_text="Players").click()
        ok(f"{L}: players as before", "Thornwick" in body.inner_text() and pg.locator(".lb-tabs").count() == 1)
        ok(f"{L}: no script errors", not pg.errs, pg.errs[:2])
        ctx.close()
    # 12/22/2026 (Zach's recording): Parties/Guilds/Players jumped sideways between This week and All-time
    soon = json.loads(json.dumps(LB)); soon["next"] = now + 7 * 3600 - 60
    ctx, pg = visit(1180, "dark", soon)
    ok("the last day counts in hours", "Resets Tuesday \u00b7 7 hours left" in pg.locator(".lb-reset").inner_text(), pg.locator(".lb-reset").inner_text())
    where = "() => [...document.querySelectorAll('.lb-bar .seg, .lb-pick, #boardsBody table')].map(e => { const r = e.getBoundingClientRect(); return [Math.round(r.left), Math.round(r.top + scrollY)] })"
    for w in (1180, 1000, 940, 800, 640, 390, 320):
        pg.set_viewport_size({"width": w, "height": 900})
        got = []
        for name in ("This week", "All-time", "This week"):
            pg.locator(".seg-b", has_text=name).click()
            got.append(pg.evaluate(where))
        ok(f"{w}px: nothing moves between This week and All-time", got[0] == got[1] == got[2] and len(got[0]) >= 3, got[:2])
        ok(f"{w}px: it fits", pg.evaluate("document.documentElement.scrollWidth") <= w + 1)
        if w in (1180, 390): pg.locator(".lb-bar").screenshot(path=f"{tempfile.gettempdir()}/lbbar-{w}.png")
    ctx.close()
    ctx, pg = visit(1280, "dark", OLD)
    ok("no parties yet: players only, no switch", pg.locator(".lb-who").count() == 0 and "Thornwick" in pg.locator("#boardsBody").inner_text())
    ctx.close()
    iso = lambda s: time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(now + s))
    ctx, pg = visit(1280, "dark", OLD, {"on": True, "dungeon": D, "prize": "500 gold", "open_to": "Horde PvP parties for now", "starts": iso(-9999), "ends": iso(99999), "rules": []})
    ok("a competition: the party board is there before the first run", pg.locator(".lb-who").count() == 1 and "No full clears yet this week" in pg.locator("#boardsBody").inner_text())
    ok("its rules say names are shown", "Entering shows your party's character names" in pg.locator(".comp").inner_text())
    ctx.close()
    b.close()
R.done()
