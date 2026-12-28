"""Opening the page (12/23/2026): one finished screen, not three half-drawn ones; prices that arrive before app.js or
after it; and never a covered page for good."""
import os, sys, time
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from common import Results, serve_site, site
from playwright.sync_api import sync_playwright

R = Results("opening")
# every different screen that shows, once a frame: what's under the tabs, where, and which auction house the header says
WATCH = """window.__seen=[];(function w(){const m=document.querySelector('main');
if(m&&!document.documentElement.classList.contains('opening')){const g=document.querySelector('.k-page:not([hidden])'),o=document.getElementById('top');
const k=(g&&g.offsetParent?'page '+[...g.querySelectorAll('ul')].map(u=>u.children.length).join('+'):o.offsetParent?'old '+[...o.children].filter(e=>e.offsetParent).map(e=>e.id||e.className).join('|'):'nothing')+' @'+document.getElementById('houseBarName').textContent+(window.MarginLook?' '+MarginLook.page:'');
if(window.__seen[window.__seen.length-1]!==k)window.__seen.push(k)}requestAnimationFrame(w)})()"""
BEFORE = """localStorage.setItem('margin-visited','1');localStorage.setItem('margin-landed','1');
localStorage.setItem('forever-settings',JSON.stringify({profession:'Tailoring',house:'113',houseConfirmed:true,ruleset:1}))"""
OPEN = "document.documentElement.classList.contains('opening')"

with sync_playwright() as p:
    b = p.chromium.launch()
    first = b.new_context(); serve_site(first); g = first.new_page(); g.goto("https://margintools.app/about-nothing", wait_until="commit")
    VERSION = g.evaluate("fetch('/data.json').then(r => r.json()).then(j => j.recipes_v)"); first.close()   # (the publish run writes it in)

    def page(path="/", before=True, slow=(), broken=(), wait=True):
        """slow: files that come half a second late. broken: files that never come."""
        c = b.new_context(viewport={"width": 390, "height": 844}); serve_site(c); asked, errors = [], []
        html = site("index.html").replace('name="recipes-v" content=""', 'name="recipes-v" content="%s"' % VERSION)
        c.route("https://margintools.app" + path, lambda r: r.fulfill(body=html, content_type="text/html"))
        c.on("request", lambda r: asked.append(r.url.split("margintools.app")[-1]))
        def late(r): time.sleep(0.5); r.fallback()
        for f in slow: c.route("**/" + f + "*", late)
        for f in broken: c.route("**/" + f + "*", lambda r: r.abort())
        c.add_init_script(WATCH)
        if before: c.add_init_script(BEFORE)
        pg = c.new_page(); pg.on("pageerror", lambda e: errors.append(str(e)))
        pg.goto("https://margintools.app" + path, timeout=60000)
        if wait: pg.wait_for_selector("html:not(.opening)", state="attached")
        return pg, asked, errors

    pg, asked, errors = page()
    pg.wait_for_timeout(1200)
    seen = pg.evaluate("window.__seen")
    R.ok("one screen, from the first moment it shows", len(seen) == 1, seen)
    R.ok("it's Plan, with your auction house", seen[0].endswith("plan") and "Horde" in seen[0], seen)
    for f in ("/data.json", "/icons.json", "/recipes.json", "/turnover.json", "/flips.json"):
        n = [a for a in asked if a.split("?")[0] == f]
        R.ok(f + " is asked for once", len(n) == 1, n)
    R.ok("no script errors", not errors, errors)

    # the prices beat app.js (a slow phone): 12/23/2026, caught before it went live, this read "Could not load the price data"
    pg, asked, errors = page(slow=("app.js",))
    R.ok("prices first, app.js after: the page works", "Could not load" not in pg.inner_text("#updatedBox") and not errors, (pg.inner_text("#updatedBox"), errors))
    R.ok("Plan's rows show", pg.locator(".k-page:not([hidden]) ul.a li").count() > 2)

    # sell speed and sales late: the page doesn't wait for ever, and they're drawn when they come
    pg, asked, errors = page(slow=("turnover.json", "sales/"))
    pg.wait_for_timeout(900)
    R.ok("late sales: no errors, nothing covered", not errors and not pg.evaluate(OPEN), errors)

    # nothing comes: the reason shows, uncovered
    pg, asked, errors = page(broken=("data.json",))
    R.ok("no prices: the page says so", "The prices didn't load" in pg.inner_text("main") and pg.locator(".k-none button").is_visible())
    pg, asked, errors = page(broken=("app.js",), wait=False)
    R.ok("no app.js: covered at first", pg.evaluate(OPEN))
    pg.wait_for_selector("html:not(.opening)", state="attached", timeout=7000)
    R.ok("and shown after 5 seconds all the same", pg.locator("main").is_visible() and pg.locator(".topbar").is_visible())

    # a tab left open: back after two hours with old prices, it gets the new ones by itself, where you were
    pg, asked, errors = page("/dungeons")
    away = """([mins, old]) => { window.__here = 1; const real = Date.now, set = v => { Object.defineProperty(document, 'visibilityState', { value: v, configurable: true }); document.dispatchEvent(new Event('visibilitychange')); };
      MarginApp.data.updated = new Date(real() - old * 6e4).toISOString(); set('hidden'); Date.now = () => real() + mins * 6e4; set('visible'); }"""
    pg.evaluate(away, [10, 10]); pg.wait_for_timeout(300)
    R.ok("back after 10 minutes: nothing happens", pg.evaluate("window.__here") == 1)
    pg.evaluate(away, [120, 10]); pg.wait_for_function("() => !window.__here && !!window.MarginLook && MarginLook.page === 'dungeons'", timeout=9000)
    R.ok("back after 2 hours: new prices, on the same page", pg.url.split("margintools.app")[1].startswith("/dungeons"), pg.url)
    pg.wait_for_selector("html:not(.opening)", state="attached")
    pg.evaluate("() => { const i = document.getElementById('siteSearch'); document.getElementById('ssOpen').click(); i.focus(); i.value = 'rune'; }"); pg.wait_for_timeout(200)
    pg.evaluate("() => document.getElementById('siteSearch').focus()"); pg.evaluate(away, [120, 10]); pg.wait_for_timeout(500)
    R.ok("never while something is typed", pg.evaluate("window.__here") == 1)

    # a section's own address, and someone's first visit
    pg, asked, errors = page("/dungeons")
    pg.wait_for_timeout(700)
    R.ok("a section opens as itself", all(s.endswith("dungeons") for s in pg.evaluate("window.__seen")) and pg.locator(".k-hall").is_visible(), pg.evaluate("window.__seen"))
    pg, asked, errors = page(before=False)
    R.ok("a first visit works too", pg.locator(".k-page:not([hidden]) ul.a li").count() > 2 and not errors, errors)
    b.close()
R.done()
