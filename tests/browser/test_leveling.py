"""Leveling (12/27/2026): 50 recipes and the rest on a button, nothing cut off on phones, sorting sorts all of them. And the
dungeon and zone pictures: none on a first visit, fetched as a tab is about to be opened."""
import json, re
from playwright.sync_api import sync_playwright
from common import serve_site, Results
R = Results("leveling")
ok = R.ok
ROWS = """() => [...document.querySelectorAll('#lvlBody tbody tr')].map(t => ({ name: t.querySelector('.rname').firstChild.textContent,
  sub: (t.querySelector('.rtier') || {}).innerText || '', small: t.querySelector('.rk-sm').innerText, cost: t.cells[1].innerText, resale: t.cells[2].innerText, net: t.cells[3].innerText }))"""

with sync_playwright() as p:
    b = p.chromium.launch()

    def visit(w, h, path, theme="dark"):
        ctx = b.new_context(viewport={"width": w, "height": h}, reduced_motion="reduce")
        serve_site(ctx)
        saved = {"ruleset": 1, "houses": {"1": "113"}, "confirmed": {"1": True}, "profession": "Tailoring"}
        ctx.add_init_script("localStorage.setItem('forever-settings', %s); localStorage.setItem('forever-theme', '%s');" % (json.dumps(json.dumps(saved)), theme))
        pg = ctx.new_page()
        pg.errs, pg.art = [], []
        pg.on("pageerror", lambda e: pg.errs.append(str(e)[:150]))
        pg.on("request", lambda r: pg.art.append(r.url.split("/")[-1]) if re.search(r"/art/.*\.(webp|jpg|png)", r.url) else None)
        pg.goto("https://margintools.app" + path, wait_until="networkidle", timeout=60000)
        pg.wait_for_selector("html:not(.opening)", state="attached")
        return ctx, pg

    for w, h in ((1280, 900), (390, 844), (340, 700)):
        ctx, pg = visit(w, h, "/crafting")
        pg.evaluate("() => document.querySelector('[data-ctab=lvl]').click()")
        rows = pg.evaluate(ROWS)
        ok(f"{w}: 50 to start with", len(rows) == 50, len(rows))
        ok(f"{w}: nothing that needs 300", not [r for r in rows if "Skill 300" in r["sub"]], [r["name"] for r in rows if "Skill 300" in r["sub"]][:3])
        ok(f"{w}: the table isn't cut off", pg.evaluate("() => { const t = document.querySelector('#lvlBody table'); return t.scrollWidth <= t.parentElement.clientWidth + 1; }"))
        ok(f"{w}: no sideways scrolling", pg.evaluate("document.documentElement.scrollWidth <= innerWidth + 1"))
        phone = w < 700
        ok(f"{w}: what it costs to make shows once", pg.locator("#lvlBody tbody .rk-sm").first.is_visible() == phone and pg.locator("#lvlBody tbody tr td:nth-child(2)").first.is_visible() != phone)
        if phone: ok(f"{w}: in words under the name", rows[0]["small"].endswith("to make") and re.search(r"\d", rows[0]["small"]), rows[0])
        more = pg.locator("#lvlBody .more-wrap")
        ok(f"{w}: says how many there are", re.match(r"Showing the 50 cheapest of \d+ recipes\.", more.inner_text()), more.inner_text())
        more.locator("button").click()
        ok(f"{w}: the button brings 50 more", len(pg.evaluate(ROWS)) == 100, len(pg.evaluate(ROWS)))
        ok(f"{w}: no script errors", not pg.errs, pg.errs)
        if not phone:
            uncounted = [r for r in pg.evaluate(ROWS) if "isn't counted" in r["sub"]]
            ok("resale left out: a dash, and why", all(r["resale"] == "-" and r["net"] == r["cost"] for r in uncounted), uncounted[:2])
            pg.locator("#lvlBody th").nth(1).click()
            every = pg.evaluate(ROWS)
            total = len(every)
            pg.locator("#lvlBody th").nth(1).click()
            ok("sorting brings in all of them", total > 100 and not more.is_visible(), total)
            pg.evaluate("() => { const h = document.getElementById('house'); h.dispatchEvent(new Event('change', { bubbles: true })); }")
            pg.wait_for_timeout(300)
            ok("drawn again: still sorted, still all of them", len(pg.evaluate(ROWS)) == total, len(pg.evaluate(ROWS)))
        ctx.close()

    # pictures
    ctx, pg = visit(1280, 900, "/")
    pg.wait_for_timeout(1500)
    ok("a first visit fetches no pictures", not pg.art, pg.art[:4])
    box = pg.locator('.grp[data-group="dungeons"]').bounding_box()
    pg.mouse.move(box["x"] + 30, box["y"] + 12)
    pg.mouse.move(box["x"] + 30, box["y"] - 200)
    pg.wait_for_timeout(500)
    ok("passing over the tab fetches none", not pg.art, pg.art[:4])
    pg.mouse.move(box["x"] + 30, box["y"] + 12)
    pg.wait_for_timeout(900)
    n = len(pg.art)
    ok("the mouse resting on Dungeons: its pictures", n >= 10 and not [a for a in pg.art if a.startswith("zone")], pg.art[:6])
    pg.mouse.click(box["x"] + 30, box["y"] + 12)
    pg.wait_for_selector("#dungeonsBody tr.route-row.dng-art")
    pg.wait_for_timeout(500)
    ok("opened: they were all there already", set(pg.art[n:]) <= set(pg.art[:n]), pg.art[n:])
    pg.locator('.grp[data-group="gathering"]').hover()
    pg.wait_for_timeout(900)
    ok("Gathering: the zones' maps", len(set(pg.art)) > len(set(pg.art[:n])), len(set(pg.art)))
    ok("no script errors", not pg.errs, pg.errs)
    ctx.close()
    ctx, pg = visit(1280, 900, "/", "light")
    pg.locator('.grp[data-group="dungeons"]').hover()
    pg.wait_for_timeout(900)
    ok("the light theme shows none and fetches none", not pg.art, pg.art[:4])
    ctx.close()
    b.close()
R.done()
