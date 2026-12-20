"""The weekly dungeon competition (12/19/2026): nothing shows while it's off, over or half filled in. While it runs, a
popup on a visit until it's closed (any way), once per competition and device; the rules on the Leaderboards page."""
import json, time, datetime
from playwright.sync_api import sync_playwright
from common import serve_site, site, Results
R = Results("competition")
ok = R.ok
iso = lambda days: (datetime.datetime.now(datetime.timezone.utc) + datetime.timedelta(days=days)).strftime("%Y-%m-%dT%H:%M:%SZ")
ON = {"on": True, "dungeon": "Stratholme: Live", "prize": "500 gold", "open_to": "Horde PvP parties for now", "starts": iso(-1), "ends": iso(4), "rules": ["Rule <b>one</b>", "Rule two"]}
off = json.loads(site("competition.json"))
ok("the repo's file is valid", set(off) >= {"on", "dungeon", "prize", "starts", "ends", "rules"})
with sync_playwright() as p:
    b = p.chromium.launch()

    def visit(ctx, comp, url="https://margintools.app/", wait=3200):
        ctx.unroute("**/competition.json*")
        ctx.route("**/competition.json*", lambda r: r.fulfill(body=json.dumps(comp), content_type="application/json") if comp is not None else r.fulfill(status=404, body=""))
        pg = ctx.new_page()
        pg.errs = []
        pg.on("pageerror", lambda e: pg.errs.append(str(e)[:150]))
        pg.goto(url, wait_until="networkidle", timeout=60000)
        try:
            pg.wait_for_selector("dialog.cp[open]", timeout=wait)
        except Exception:
            pass
        return pg

    def fresh(w=1280, h=800, theme="dark"):
        ctx = b.new_context(viewport={"width": w, "height": h}, is_mobile=w < 500, has_touch=w < 500)
        ctx.add_init_script("try{localStorage.setItem('forever-theme','%s')}catch(e){}" % theme)
        serve_site(ctx)
        return ctx

    # nothing to show
    for why, comp in (("off", dict(ON, on=False)), ("over", dict(ON, starts=iso(-9), ends=iso(-2))), ("not started", dict(ON, starts=iso(1))),
                      ("no prize yet", dict(ON, prize="")), ("a date that can't be read", dict(ON, ends="Tuesday")), ("no file", None)):
        ctx = fresh()
        pg = visit(ctx, comp)
        ok(f"{why}: no popup", pg.locator("dialog.cp").count() == 0)
        ok(f"{why}: no script errors", not pg.errs, pg.errs[:2])
        ctx.close()
    # running: every size and theme, every way of closing it
    ways = {"x": lambda pg: pg.click(".cp-x"), "Not now": lambda pg: pg.click(".cp-go >> text=Not now"), "Esc": lambda pg: pg.keyboard.press("Escape"),
            "outside": lambda pg: pg.mouse.click(6, 6)}
    for (way, close), (w, h, theme) in zip(ways.items(), ((1280, 800, "dark"), (390, 800, "dark"), (1280, 800, "light"), (320, 480, "graphite"))):
        L = f"{w}px {theme}"
        ctx = fresh(w, h, theme)
        pg = visit(ctx, ON, wait=9000)
        ok(f"{L}: popup shows", pg.locator("dialog.cp[open]").count() == 1)
        ok(f"{L}: no ring round the x when it opens", pg.evaluate("document.activeElement.className") == "cp")
        txt = pg.locator("dialog.cp").inner_text()
        ok(f"{L}: says the prize, dungeon and end", "500 gold" in txt and "Stratholme: Live" in txt and "Ends " in txt, txt)
        ok(f"{L}: says who it's open to", "Open to Horde PvP parties for now" in txt, txt)
        box = pg.locator("dialog.cp").bounding_box()
        ok(f"{L}: fits the screen", box["x"] >= 0 and box["y"] >= 0 and box["x"] + box["width"] <= w + 1 and box["y"] + box["height"] <= h + 1, box)
        ok(f"{L}: no sideways scrolling", pg.evaluate("document.documentElement.scrollWidth") <= w + 1 and pg.evaluate("(d => d.scrollWidth <= d.clientWidth)(document.querySelector('.cp'))"))
        pg.screenshot(path=f"{__import__('tempfile').gettempdir()}/comp-{w}-{theme}.png")
        close(pg)
        pg.wait_for_timeout(200)
        ok(f"{L}: {way} closes it", pg.locator("dialog.cp").count() == 0)
        ok(f"{L}: no script errors", not pg.errs, pg.errs[:2])
        pg2 = visit(ctx, ON)
        ok(f"{L}: closed for good on this device", pg2.locator("dialog.cp").count() == 0)
        pg3 = visit(ctx, dict(ON, ends=iso(5)), wait=9000)
        ok(f"{L}: the next competition shows once more", pg3.locator("dialog.cp[open]").count() == 1)
        # How to enter: the Leaderboards page with the rules
        pg3.click(".cp-go >> text=How to enter")
        pg3.wait_for_selector("#boardsBody .comp", timeout=9000)
        card = pg3.locator("#boardsBody .comp")
        ok(f"{L}: How to enter opens the rules", card.is_visible() and "500 gold" in card.inner_text() and pg3.locator(".lb-bar").count() == 1)
        pg3.wait_for_timeout(300)
        top = card.bounding_box()["y"]
        ok(f"{L}: and lands on them, clear of the header", 60 <= top <= 260, top)
        pg3.click(".comp summary")
        ok(f"{L}: full rules as plain text", "Rule <b>one</b>" in card.inner_text())
        ok(f"{L}: rules page: no sideways scrolling", pg3.evaluate("document.documentElement.scrollWidth") <= w + 1)
        pg3.screenshot(path=f"{__import__('tempfile').gettempdir()}/compb-{w}-{theme}.png")
        ctx.close()
    # already on the Leaderboards: no popup over the rules
    ctx = fresh()
    pg = visit(ctx, ON, wait=9000)
    pg.close()
    ctx2 = fresh()
    ctx2.add_init_script("document.addEventListener('DOMContentLoaded', () => { const t = setInterval(() => { const x = document.querySelector('.sec[data-dtab=boards]'); if (x && !x.hidden && document.querySelector('.sec.dtab.on')) { x.click(); clearInterval(t); } }, 50); })")
    pg = visit(ctx2, ON, "https://margintools.app/dungeons")
    ok("on the Leaderboards: no popup, the rules are there", pg.locator("dialog.cp").count() == 0 and pg.locator(".comp").count() == 1,
       (pg.locator("dialog.cp").count(), pg.locator(".comp").count()))
    ctx.close(); ctx2.close()
    b.close()
R.done()
