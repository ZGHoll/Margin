"""Dungeon loading screens and zone maps (1.9): dim behind each row, in full when a row opens, then faded back so the
text reads; none in the light theme; credited to Blizzard; no sideways scrolling. Desktop and phone.
MARGIN_SHOTS=<folder> also saves screenshots there."""
import json
import os
from playwright.sync_api import sync_playwright
from common import serve_site, say_yes, Results, SITE
R = Results("art")
ok = R.ok
SHOTS = os.environ.get("MARGIN_SHOTS")


def local(name):
    with open(os.path.join(SITE, name), "rb") as f:
        return f.read()


with sync_playwright() as p:
    b = p.chromium.launch()
    for w, theme in [(1280, "dark"), (375, "dark"), (1280, "light")]:
        ctx = b.new_context(viewport={"width": w, "height": 900}, is_mobile=(w < 500), has_touch=(w < 500))
        if theme == "light":
            ctx.add_init_script("try{localStorage.setItem('forever-theme','light')}catch(e){}")
        serve_site(ctx)
        got = []

        def picture(r):
            name = r.request.url.split("/art/")[1].split("?")[0]
            got.append(name)
            r.fulfill(body=local("art/" + name), content_type="application/json" if name.endswith(".json") else "image/webp")
        ctx.route("**/art/*", picture)
        ctx.route("**/routes.json*", lambda r: r.fulfill(body=local("routes.json"), content_type="application/json"))
        for page, box, prefix in [("dungeons", "#dungeonsBody", "dungeon-"), ("routes", "#routesBody", "zone-")]:
            label = f"{page} {w}px {theme}"
            pg = ctx.new_page()
            errs = []
            pg.on("pageerror", lambda e: errs.append(str(e)[:150]))
            got.clear()
            pg.goto("https://margintools.app/" + page, wait_until="networkidle", timeout=60000)
            say_yes(pg)
            pg.wait_for_selector(box + " tr.route-row", timeout=15000)
            rows, dim = pg.locator(box + " tr.route-row").count(), pg.locator(box + " tr.route-row.dng-art").count()
            # a dungeon only players' runs know (a raid like Onyxia's Lair) may have no loading screen in site/art yet: never drawn
            bare = pg.eval_on_selector_all(box + " tr.route-row:not(.dng-art)", "rs => rs.map(r => r.dataset.dungeon || r.innerText.split('\\n')[0])")
            art = json.loads(local("art/dungeons.json"))
            missing = [n for n in bare if page != "dungeons" or n.split(":")[0] in art["files"] or "The " + n.split(":")[0] in art["files"]]
            ok(f"{label}: every row with a picture shows it", rows > 5 and dim >= rows - len(bare) and not missing and dim >= rows - 3, (dim, rows, bare))
            back = pg.locator(box + " tr.route-row").first.evaluate("e => getComputedStyle(e).backgroundImage")
            if theme == "light":
                ok(f"{label}: no pictures", back == "none" and not [g for g in got if g.endswith(".webp")], (back[:80], got[:4]))
            else:
                ok(f"{label}: drawn behind the row", prefix in back, back[:200])
                ok(f"{label}: pictures load", any(g.startswith(prefix) for g in got), got[:4])
            ok(f"{label}: credited to Blizzard", "\u00a9 Blizzard Entertainment" in pg.locator(box).inner_text())
            if SHOTS: pg.locator(box).scroll_into_view_if_needed(); pg.screenshot(path=os.path.join(SHOTS, f"{page}-{w}-{theme}.png"))
            first = pg.locator(box + " tr.route-row").first
            first.click()
            pg.wait_for_selector(box + " td.dng-open.dng-faded", timeout=5000)
            if SHOTS: pg.wait_for_timeout(60); pg.screenshot(path=os.path.join(SHOTS, f"{page}-{w}-{theme}-opening.png"))
            pg.wait_for_timeout(1000)
            ok(f"{label}: the details come up", pg.locator(box + " td.dng-open > *").first.evaluate("e => getComputedStyle(e).opacity") == "1")
            if SHOTS: pg.screenshot(path=os.path.join(SHOTS, f"{page}-{w}-{theme}-open.png"))
            ok(f"{label}: no sideways scrolling", pg.evaluate("document.documentElement.scrollWidth <= innerWidth + 1"))
            ok(f"{label}: no script errors", not errs, errs)
            pg.close()
        ctx.close()
    b.close()
R.done()
