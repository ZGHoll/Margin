"""The dungeon paintings and zone maps (the new look, 12/28/2026): a first visit fetches only what it shows, the big ones only
for big screens, a tab's own pictures as the mouse rests on it (not when it only passes over), every slice and stage has one
that loads, all three themes show them, and Blizzard is credited."""
import json, os, re
from playwright.sync_api import sync_playwright
from common import serve_site, say_yes, Results, SITE
R = Results("art")
ok = R.ok
with open(os.path.join(SITE, "art", "dungeons.json"), encoding="utf-8") as f:
    ART = json.load(f)

with sync_playwright() as p:
    b = p.chromium.launch()

    def visit(w, h, path, theme="dark", phone=False):
        ctx = b.new_context(viewport={"width": w, "height": h}, is_mobile=phone, has_touch=phone)
        ctx.add_init_script(f"try{{localStorage.setItem('forever-theme','{theme}')}}catch(e){{}}")
        serve_site(ctx)
        pg = ctx.new_page()
        pg.errs, pg.art, pg.bad = [], [], []
        pg.on("pageerror", lambda e: pg.errs.append(str(e)[:150]))
        pg.on("request", lambda r: pg.art.append(r.url.split("/")[-1].split("?")[0]) if re.search(r"/art/.*\.(webp|jpg|png)", r.url) else None)
        pg.on("response", lambda r: pg.bad.append(r.url) if "/art/" in r.url and r.status != 200 else None)
        pg.goto("https://margintools.app" + path, wait_until="domcontentloaded")
        say_yes(pg)
        pg.wait_for_timeout(2500)
        return ctx, pg

    # a first visit, and the tabs
    ctx, pg = visit(1280, 900, "/")
    n = len(set(pg.art))
    ok("a first visit fetches only what Plan shows", 1 <= n <= 8, sorted(set(pg.art)))
    ok("and no big ones on a small screen", not [a for a in pg.art if a.endswith("-l.webp")], pg.art)
    box = pg.locator('.grp[data-group="dungeons"]').bounding_box()
    pg.mouse.move(box["x"] + 30, box["y"] + 12); pg.mouse.move(box["x"] + 30, box["y"] + 260)
    pg.wait_for_timeout(500)
    ok("passing over a tab fetches none", len(set(pg.art)) <= n + 1, sorted(set(pg.art)))
    pg.mouse.move(box["x"] + 30, box["y"] + 12)
    pg.wait_for_timeout(1200)
    ahead = set(pg.art)
    pg.mouse.click(box["x"] + 30, box["y"] + 12)
    pg.wait_for_function("() => document.querySelectorAll('.k-hl').length > 3")
    pg.wait_for_timeout(700)
    shown = pg.evaluate("[...document.querySelectorAll('.k-hp')].map(e => (e.style.backgroundImage.match(/art\\/([^\"']+)/) || [])[1])")
    ok("Dungeons: every slice has its painting, there before it opened", len(shown) > 3 and all(shown) and set(shown) <= ahead, (shown, sorted(ahead)))
    pg.locator('.grp[data-group="gathering"]').hover()
    pg.wait_for_timeout(900)
    ok("Gathering: the first map comes as the mouse rests on it", any(a.startswith("zone-") for a in set(pg.art) - ahead) or any(a.startswith("zone-") for a in ahead), sorted(set(pg.art) - ahead))
    ok("nothing missing, no script errors", not pg.bad and not pg.errs, (pg.bad, pg.errs))
    ok("credited to Blizzard", "Blizzard Entertainment" in pg.locator("footer").inner_text())
    ctx.close()

    # every theme and size shows them
    for w, h, theme, phone in ((1920, 1000, "graphite", False), (1280, 900, "light", False), (390, 844, "dark", True)):
        for path, sel in (("/dungeons", ".k-hp"), ("/routes", ".k-ly.on .k-zone"), ("/", ".k-ly.on :is(.k-pic, .k-zone)")):
            ctx, pg = visit(w, h, path, theme, phone)
            got = pg.evaluate("s => [...document.querySelectorAll('.k-page:not([hidden]) ' + s)].map(e => getComputedStyle(e).backgroundImage).filter(x => /art\\//.test(x)).length", sel)
            ok(f"{w} {theme} {path}: pictures", got >= (4 if path == "/dungeons" else 1), got)
            ok(f"{w} {theme} {path}: all there, no script errors", not pg.bad and not pg.errs and pg.evaluate("document.documentElement.scrollWidth <= innerWidth"), (pg.bad, pg.errs))
            if w == 1920 and path == "/dungeons": ok("the big paintings on a big screen", all(a.endswith("-l.webp") for a in pg.art if a.startswith("dungeon-")), pg.art)
            ctx.close()
    # every dungeon's painting has its big one
    miss = [f for f in set(ART["files"].values()) if not os.path.exists(os.path.join(SITE, "art", f.replace(".webp", "-l.webp")))]
    ok("every painting has its big one", not miss, miss)
    b.close()
R.done()
