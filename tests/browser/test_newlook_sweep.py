"""What the last sweep of the new look found before it went live (12/28/2026): an error in one place never freezes the rest, the
empty Crafting list's button works, quick picks on Dungeons leave nothing behind, another auction house while the month plays,
one slow file never holds a page up, old links and touch screens."""
import sys
from playwright.sync_api import sync_playwright
from common import *

R = Results("new look, last sweep")
SLOW = "(() => { const f = window.fetch; window.fetch = (u, o) => /%s/.test(String(u)) ? new Promise(r => setTimeout(r, %d)).then(() => f(u, o)) : f(u, o); })();"


def visit(b, path="/", slow=None, wait=1300, w=1280, h=900, **k):
    c = b.new_context(viewport=dict(width=w, height=h), **k)
    serve_site(c)
    c.add_init_script("try { localStorage.setItem('margin-landed2', '1'); localStorage.setItem('forever-region-yes', '1'); } catch (e) {}")
    if slow: c.add_init_script(SLOW % slow)
    pg = c.new_page(); pg.errs = []
    pg.on("pageerror", lambda e: pg.errs.append(str(e)))
    pg.goto("https://margintools.app" + path, wait_until="domcontentloaded")
    pg.wait_for_timeout(wait)
    return c, pg


def prices(b):
    c, pg = visit(b, "/prices", ("names\\.json", 2500))
    say_yes(pg)
    pg.wait_for_selector(".k-mkt .k-ul li"); pg.wait_for_timeout(500)
    pg.fill(".k-page .k-find", "runecloth"); pg.wait_for_timeout(300)
    q = pg.locator(".k-ch[role=slider]").bounding_box()
    pg.mouse.move(q["x"] + 300, q["y"] + 100); pg.mouse.down(); pg.mouse.move(q["x"] + 100, q["y"] + 100, steps=6); pg.mouse.up()
    pg.wait_for_timeout(3300)
    R.ok("prices: moving the day before the names are in breaks nothing", not pg.errs, pg.errs[:2])
    R.ok("prices: and the search still answers", "Runecloth" in pg.inner_text(".k-mkt .k-ul"), pg.inner_text(".k-mkt .k-ul")[:80])
    # one spring that breaks stops alone
    got = pg.evaluate("""async () => { const S = MarginLook.Spring; let y = 0; const a = new S(() => { throw new Error('on purpose'); }), z = new S(v => { y = v; });
      a.go(10); z.go(10); await new Promise(r => setTimeout(r, 1200)); return [y, MarginLook.moving.has(a)]; }""")
    R.ok("motion: an error in one thing never stops the others", abs(got[0] - 10) < .1 and not got[1], got)
    R.ok("motion: and it's still reported", any("on purpose" in e for e in pg.errs), pg.errs[:3])
    c.close()
    c, pg = visit(b, "/prices")
    say_yes(pg)
    pg.wait_for_selector(".k-mkt .k-ul li"); pg.wait_for_timeout(500)
    pg.click(".k-play"); pg.wait_for_timeout(1300)
    pg.click("#houseChange"); pg.wait_for_timeout(300)
    pg.locator("#housePop button", has_text="PvP").nth(1).click(); pg.wait_for_timeout(2200)
    R.ok("prices: another auction house while the month plays", not pg.errs and pg.locator(".k-mkt .k-ul li:not(.out)").count() >= 5 and pg.inner_text(".k-play") == "Play the month",
         (pg.errs[:1], pg.locator(".k-mkt .k-ul li:not(.out)").count(), pg.inner_text(".k-play")))
    c.close()


def crafting(b):
    c, pg = visit(b, "/crafting")
    say_yes(pg)
    pg.wait_for_selector(".k-craft .k-ul li")
    pg.fill(".k-craft .k-in", "zzzqq"); pg.wait_for_timeout(500)
    R.ok("crafting: nothing matches, and it says so", "Clear the search" in pg.inner_text(".k-craft .k-more"), pg.inner_text(".k-craft .k-more"))
    pg.click(".k-craft .k-more"); pg.wait_for_timeout(500)
    R.ok("crafting: one press clears the search", pg.input_value(".k-craft .k-in") == "" and pg.locator(".k-craft .k-ul li:not(.out)").count() > 3, pg.locator(".k-craft .k-ul li:not(.out)").count())
    pg.evaluate("() => { const i = document.getElementById('minListings'); i.value = 99999999; i.dispatchEvent(new Event('change')); }"); pg.wait_for_timeout(500)
    R.ok("crafting: filters that hide everything", "Clear them" in pg.inner_text(".k-craft .k-more"), pg.inner_text(".k-craft .k-more"))
    pg.click(".k-craft .k-more"); pg.wait_for_timeout(500)
    n = pg.locator(".k-craft .k-ul li:not(.out)").count()
    R.ok("crafting: one press clears them too", n > 3, n)
    if pg.locator(".k-craft .k-more").is_visible():
        pg.click(".k-craft .k-more"); pg.wait_for_timeout(500)
        R.ok("crafting: and it shows more again", pg.locator(".k-craft .k-ul li:not(.out)").count() > n, n)
    R.ok("crafting: no errors", not pg.errs, pg.errs[:2])
    c.close()


def dungeons(b):
    c, pg = visit(b, "/dungeons")
    say_yes(pg)
    pg.wait_for_selector(".k-hl")
    for lv in ("50", "40", "30", "20"):
        pg.locator(f".k-lvl button[data-k='{lv}']").click(); pg.wait_for_timeout(110)
    pg.wait_for_timeout(700)
    layers, seen = pg.locator(".k-hin").count(), pg.evaluate("[...document.querySelectorAll('.k-hl')].map(e => e.getAttribute('aria-label'))")
    R.ok("dungeons: quick picks leave one set of pictures", layers == 1 and len(seen) == len(set(seen)), (layers, seen))
    c2, p2 = visit(b, "/dungeons"); say_yes(p2); p2.wait_for_selector(".k-hl"); p2.locator(".k-lvl button[data-k='20']").click(); p2.wait_for_timeout(700)
    slow = p2.evaluate("[...document.querySelectorAll('.k-hl')].map(e => e.getAttribute('aria-label'))")
    R.ok("dungeons: the same ones as a slow pick", seen == slow, (seen, slow))
    R.ok("dungeons: no errors", not pg.errs, pg.errs[:2])
    c.close(); c2.close()


def slow(b):
    for what, path, row in (("leaderboards", "/plan", ".k-plan .k-row"), ("month-", "/raid", ".k-raid .k-row"), ("leaderboards", "/dungeons", ".k-hl")):
        c, pg = visit(b, path, (what, 5000), wait=2600)
        early = pg.locator(row).count()
        R.ok(f"{path}: doesn't wait for a slow extra ({what})", early > 2, early)
        if path == "/dungeons":
            pg.locator(".k-hl").nth(1).focus(); pg.keyboard.press("ArrowRight"); pg.wait_for_timeout(700)
            was = pg.evaluate("document.querySelector('.k-dd').textContent")
        pg.wait_for_timeout(3600)
        if path == "/plan": R.ok("/plan: and has it once it's there", pg.evaluate("() => MarginApp.boards().then(b => !b || !!document.querySelector('.k-plan'))") and pg.locator(row).count() >= early, early)
        if path == "/dungeons":
            now = pg.evaluate("document.querySelector('.k-dd').textContent")
            R.ok("/dungeons: what you had open stays open", now[:14] == was[:14], (was[:40], now[:40]))
        R.ok(f"{path}: no errors", not pg.errs, pg.errs[:2])
        c.close()
    c, pg = visit(b, "/plan", ("data\\.json", 4500), wait=7000)
    R.ok("slow prices: no errors", not pg.errs, pg.errs[:2])
    c.close()


def rest(b):
    c, pg = visit(b, "/#addon", wait=2200)
    R.ok("the old #addon link opens its page at the top", pg.evaluate("MarginLook.page") == "addon" and pg.evaluate("scrollY") < 5, (pg.evaluate("MarginLook.page"), pg.evaluate("scrollY")))
    c.close()
    c, pg = visit(b, "/raid", w=1180, h=820, has_touch=True, is_mobile=True, wait=1800)
    R.ok("raid: a wide touch screen sees Change", pg.evaluate("getComputedStyle(document.querySelector('.k-raid .k-ed')).opacity") == "1")
    c.close()
    c, pg = visit(b, "/call", wait=1800)
    if pg.locator(".k-c5 button").count():
        pg.locator(".k-c5 button").first.click()
        keys = pg.evaluate("Object.keys(JSON.parse(localStorage['margin-calls']))")
        R.ok("call: kept by region, so Europe and the US never mix", keys and all(k[:3] in ("us|", "eu|") for k in keys), keys)
    c.close()


PARTS = dict(prices=prices, crafting=crafting, dungeons=dungeons, slow=slow, rest=rest)
with sync_playwright() as p:
    b = p.chromium.launch()
    for name, f in PARTS.items():
        if len(sys.argv) < 2 or name in sys.argv[1:]: f(b)
    b.close()
sys.exit(R.done())
