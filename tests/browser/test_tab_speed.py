"""Changing tabs: the pictures of Dungeons and Routes are asked for as the mouse rests on their tab (12/27/2026; before that on
every visit, 1.7 MB), so they're there when it opens, and a recipe's details are built when it's opened, with the same content and coins."""
import os, re, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from common import SITE, say_yes, serve_site
from playwright.sync_api import sync_playwright

passed = failed = 0
def check(name, ok, got=""):
    global passed, failed
    if ok: passed += 1
    else: failed += 1; print("FAIL:", name, got)

GO = """t => [...document.querySelectorAll('.grp,.sec')].find(x => x.offsetParent && x.textContent.trim().toLowerCase().startsWith(t)).click()"""
with sync_playwright() as p:
    b = p.chromium.launch()
    def page(theme="dark"):
        c = b.new_context(viewport={"width": 1280, "height": 900}); serve_site(c); pics, errors = [], []
        c.add_init_script(f"localStorage.setItem('forever-theme', '{theme}')")
        def art(r):
            f = os.path.join(SITE, "art", r.request.url.split("/art/")[1].split("?")[0])
            if f.endswith(".webp"): pics.append(os.path.basename(f))
            r.fulfill(path=f)
        c.route("**/art/*", art)
        pg = c.new_page(); pg.on("pageerror", lambda e: errors.append(str(e)))
        pg.goto("https://margintools.app/", timeout=60000); pg.wait_for_selector(".grp"); say_yes(pg)
        return pg, pics, errors

    pg, pics, errors = page()
    pg.wait_for_timeout(2500)
    check("a visit alone fetches no pictures", not pics, sorted(set(pics)))
    shown = "() => [...document.querySelectorAll('tr.dng-art')].filter(t => t.offsetParent).map(t => t.style.getPropertyValue('--art').match(/art\\/([^\"]+)/)[1])"
    for tab in ("dungeons", "gathering"):
        had, before = set(pics), len(pics)
        pg.locator(f'.grp[data-group="{tab}"]').hover()
        for _ in range(40):
            n = len(pics); pg.wait_for_timeout(250)
            if n > before and n == len(pics): break
        ahead = set(pics)
        check(tab + ": they come before it's opened", len(ahead - had) >= 5, sorted(ahead - had))
        pg.evaluate(GO, tab); pg.wait_for_function("document.querySelectorAll('tr.dng-art').length && [...document.querySelectorAll('tr.dng-art')].some(t => t.offsetParent)")
        now = set(pg.evaluate(shown))
        check(tab + ": every picture was already there", now and now <= ahead, sorted(now - ahead))
    # (the test tool turns the browser's cache off, so "once" can't be counted here: checked by hand 12/21/2026)

    pg.evaluate(GO, "crafting"); pg.wait_for_selector("#rows tr.main")
    check("closed recipes hold no details yet", pg.evaluate("[...document.querySelectorAll('#rows tr.detail')].every(d => d.hidden && !d.textContent)"))
    pg.locator("#rows tr.main").first.click()
    d = pg.locator("#rows tr.detail").first
    check("opened: its materials are there", d.locator(".reag span").count() > 0 and d.locator(".sendrow input").count() <= 1)
    pg.wait_for_timeout(50)
    check("opened: with the game's coins", d.locator(".reag i.cn").count() > 0)
    html = d.locator(".reag").inner_html()
    pg.locator("#rows tr.main").first.click(); check("closes again", d.is_hidden())
    pg.locator("#rows tr.main").first.click(); check("opens again, built once", d.locator(".reag").count() == 1 and d.locator(".reag").inner_html() == html)
    pg.evaluate(GO, "plan"); pg.evaluate(GO, "crafting")
    pg.locator("#rows tr.main").nth(1).focus(); pg.keyboard.press("Enter")
    check("opens from the keyboard", pg.locator("#rows tr.detail").nth(1).locator(".reag").count() == 1)
    check("prices in the list have their coins", pg.locator("#rows tr.main i.cn").count() > 50)
    check("no script errors", not errors, errors)

    pg, pics, errors = page("light")
    pg.locator('.grp[data-group="dungeons"]').hover()
    pg.wait_for_timeout(2500)
    check("light theme: no pictures fetched", not pics and not errors, (pics, errors))
    b.close()

print(f"Tab speed tests: {passed} passed, {failed} failed")
sys.exit(1 if failed else 0)
