"""The Windows app keeps margintools.app up to date (12/28/2026, Zach: "Why does my own website say I last synced 7 days ago
when I have the companion app?"): the app opens Margin with a link (#app=<id>); the browser keeps the id, reads who you are
from the upload service (answered by this check, never called) and shows the app's time.

Checks: the id leaves the address at once; professions, level and house come in and the menu opens to show it; coming back
asks at most every 5 minutes and takes in what's newer; what this browser read itself later stays; not known yet, asked
again; turned off in the app, forgotten here; the Upload page says so and can stop it; a browser that was never connected
asks nothing and says whose time it is; a wrong id or a bad answer changes nothing; phones."""
import re, json
from playwright.sync_api import sync_playwright
from common import site, serve_site, serve_c, block_extras, Results

R = Results("app sync"); ok = R.ok
UP = "https://margin-upload.margintoolsapp.workers.dev"
ID = "0123456789abcdef" * 2
SETTINGS = "JSON.parse(localStorage.getItem('forever-settings')||'{}')"
APP = "JSON.parse(localStorage.getItem('margin-app')||'{}')"
CORS = {"Access-Control-Allow-Origin": "*", "Access-Control-Allow-Headers": "*"}


class Service:
    """The upload service: what it has for an id, and how often it was asked."""
    def __init__(self, target):
        self.me, self.asked, self.status, self.raw = None, [], 200, None
        target.route("**/contributors.json*", lambda r: r.fulfill(body=json.dumps({"upload_url": UP, "contributors": {}}), content_type="application/json"))
        target.route(UP + "/me/**", self.answer)

    def answer(self, r):
        self.asked.append((r.request.method, r.request.url, r.request.headers.get("authorization")))
        if self.raw is not None:
            r.fulfill(status=200, body=self.raw, content_type="application/json", headers=CORS)
        elif self.me is None:
            r.fulfill(status=404, body='{"ok":false}', content_type="application/json", headers=CORS)
        else:
            r.fulfill(status=self.status, body=json.dumps({"ok": True, "me": self.me[0], "sent": self.me[1]}), content_type="application/json", headers=CORS)


def back(pg, wait=900):
    pg.evaluate("window.dispatchEvent(new Event('focus'))"); pg.wait_for_timeout(wait)


def menu_text(pg):
    pg.evaluate("document.getElementById('meMenu').hidden && document.getElementById('meBtn').click()"); pg.wait_for_timeout(100)
    t = pg.locator("#meMenu").inner_text()
    pg.evaluate("document.getElementById('meBtn').click()")
    return t


def forget_look(pg):
    pg.evaluate("(()=>{const a=%s;a.look=0;localStorage.setItem('margin-app',JSON.stringify(a))})()" % APP)


with sync_playwright() as p:
    b = p.chromium.launch()
    for label, w in [("desktop", 1280), ("phone", 390)]:
        ctx = b.new_context(viewport={"width": w, "height": 900}, has_touch=w < 500, is_mobile=w < 500); pg = ctx.new_page()
        errs = []; pg.on("pageerror", lambda e: errs.append(str(e)))
        serve_site(pg)
        s = Service(pg)
        pg.goto("https://margintools.app/"); pg.wait_for_selector("#house option", state="attached", timeout=30000); pg.wait_for_timeout(1500)
        ok(f"{label}: never connected: nothing asked", not s.asked, s.asked)
        rid = str(pg.evaluate(SETTINGS + ".ruleset") or 1)
        cur = pg.evaluate("document.getElementById('house').value")
        want = [o for o in pg.evaluate("[...document.querySelectorAll('#house option')].map(o=>o.value)") if o != cur][0]
        now = pg.evaluate("Date.now()")
        # what this browser read itself a week ago (as Zach's had)
        pg.evaluate("(t)=>{const s=%s;s.mySkills={Tailoring:200};s.myClass='PRIEST';s.syncedAt=t;localStorage.setItem('forever-settings',JSON.stringify(s))}" % SETTINGS, now - 7 * 86400000)
        pg.reload(); pg.wait_for_selector("#meBtn", state="visible"); pg.wait_for_timeout(1200)
        pg.click("#meBtn")
        ok(f"{label}: not connected: says it's this browser's own time", "This browser last synced 7 days ago" in pg.locator("#meMenu").inner_text(), pg.locator("#meMenu").inner_text())

        ok(f"{label}: not connected: says how to be", "Using the Windows app? Turn on" in pg.locator("#meMenu").inner_text())
        # the app opens its link
        s.me = (f"h={rid}:{want};p=Tailoring:300,Enchanting:250;k=PRIEST;lv=57", now - 180000)
        pg.goto("about:blank"); pg.goto(f"https://margintools.app/#app={ID}")
        ok(f"{label}: the id leaves the address at once", ID not in pg.url, pg.url)
        pg.wait_for_selector("#meMenu:not([hidden])", timeout=15000); pg.wait_for_timeout(500)
        menu = pg.locator("#meMenu").inner_text()
        ok(f"{label}: the menu opens with what the app brought", "Tailoring" in menu and "300" in menu and "250" in menu, menu)
        ok(f"{label}: and says the app synced, when", "The Windows app synced 3 minutes ago" in menu and "Using the" not in menu, menu)
        ok(f"{label}: read with the id alone", s.asked and all(m == "GET" and u.endswith("/me/" + ID) and not au for m, u, au in s.asked), s.asked)
        ok(f"{label}: the header has the app's time", re.search(r"Synced \d{1,2}:\d{2}", pg.locator("#meBtn .me-ok").text_content()), pg.locator("#meBtn .me-ok").text_content())
        ok(f"{label}: the house switched to the app's", pg.evaluate("document.getElementById('house').value") == want)
        st = pg.evaluate(SETTINGS)
        ok(f"{label}: level and house kept", st.get("myLevel") == 57 and (st.get("houses") or {}).get(rid) == want, st)
        if w < 500:
            sw = pg.evaluate("document.documentElement.scrollWidth")
            ok(f"{label}: nothing wider than the screen", sw <= w, sw)

        pg.evaluate("document.getElementById('meBtn').click()"); pg.wait_for_timeout(150)
        n = len(s.asked)
        back(pg)
        ok(f"{label}: back within 5 minutes: not asked again", len(s.asked) == n, len(s.asked) - n)
        s.me = (f"h={rid}:{want};p=Tailoring:300,Enchanting:260;k=PRIEST;lv=58", now)
        forget_look(pg); back(pg)
        ok(f"{label}: back later: the newer level and skill come in", len(s.asked) == n + 1 and pg.evaluate(SETTINGS + ".myLevel") == 58
           and pg.evaluate(SETTINGS + ".mySkills.Enchanting") == 260, pg.evaluate(SETTINGS))
        ok(f"{label}: the menu doesn't open by itself again", pg.locator("#meMenu").is_hidden())

        # a house picked by hand stays until the app says something newer
        pg.evaluate("(h)=>{const e=document.getElementById('house');e.value=h;e.dispatchEvent(new Event('change',{bubbles:true}))}", cur); pg.wait_for_timeout(500)
        forget_look(pg); back(pg)
        ok(f"{label}: the same again changes nothing you picked", pg.evaluate("document.getElementById('house').value") == cur)

        # a code this browser read after the app did: newer, so it stays
        pg.evaluate("(t)=>{const s=%s;s.syncedAt=t;s.mySkills.Tailoring=301;localStorage.setItem('forever-settings',JSON.stringify(s))}" % SETTINGS, now + 60000)
        s.me = (f"h={rid}:{want};p=Tailoring:299;k=PRIEST;lv=58", now + 1000)
        forget_look(pg); back(pg)
        ok(f"{label}: what this browser read later stays", pg.evaluate(SETTINGS + ".mySkills.Tailoring") == 301, pg.evaluate(SETTINGS))

        # answers that make no sense, or none at all
        for raw in ["", "{", "null", "[]", '{"ok":true}', '{"ok":true,"me":"<img src=x onerror=alert(1)>","sent":9e15}', '{"ok":true,"me":5,"sent":"x"}']:
            s.raw = raw; forget_look(pg); back(pg, 350)
        s.raw = None
        ok(f"{label}: a bad answer changes nothing", pg.evaluate(APP + ".id") == ID and pg.evaluate(SETTINGS + ".mySkills.Tailoring") == 301, pg.evaluate(APP))

        s.me = None; forget_look(pg); back(pg)
        ok(f"{label}: turned off in the app: not connected here either", pg.evaluate("MarginSync.app()") is None and "The Windows app synced" not in menu_text(pg), pg.evaluate(APP))
        n = len(s.asked); back(pg)
        pg.evaluate("(()=>{const a=%s;a.look=Date.now()-3600000;localStorage.setItem('margin-app',JSON.stringify(a))})()" % APP); back(pg)
        ok(f"{label}: then asked once a day at most", len(s.asked) == n, len(s.asked) - n)
        # (gone because nothing was played for 90 days, and now there's a save again)
        s.me = (f"h={rid}:{want};p=Tailoring:300;k=PRIEST;lv=60", now + 120000)
        forget_look(pg); back(pg)
        ok(f"{label}: back in the app: connected again by itself", pg.evaluate("!!MarginSync.app()") and pg.evaluate(SETTINGS + ".myLevel") == 60, pg.evaluate(APP))
        ok(f"{label}: your professions stay", pg.evaluate(SETTINGS + ".mySkills.Tailoring") == 300)
        ok(f"{label}: no script errors", not errs, errs)
        ctx.close()

    # ---- the id isn't known everywhere yet: asked again a moment later, by itself
    ctx = b.new_context(viewport={"width": 1280, "height": 900}); pg = ctx.new_page()
    serve_site(pg); s = Service(pg)
    pg.goto(f"https://margintools.app/crafting#p=Tailoring&app={ID}"); pg.wait_for_timeout(2500)
    ok("not known yet: asked, still kept", len(s.asked) == 1 and pg.evaluate(APP + ".id") == ID, s.asked)
    ok("a link with more in it keeps the rest", "app=" not in pg.url and "p=Tailoring" in pg.url, pg.url)
    s.me = ("k=MAGE;p=Alchemy:120", pg.evaluate("Date.now()"))
    pg.wait_for_selector("#meMenu:not([hidden])", timeout=8000)
    ok("then it's there: asked again by itself", "Alchemy" in pg.locator("#meMenu").inner_text(), pg.locator("#meMenu").inner_text())
    # pasted into a tab that already shows Margin
    other = "f" * 32
    s.me = ("k=MAGE;p=Alchemy:130", pg.evaluate("Date.now()"))
    pg.evaluate("(id)=>{location.hash='app='+id}", other); pg.wait_for_timeout(1200)
    ok("a link pasted into an open tab works too", pg.evaluate(APP + ".id") == other and pg.evaluate(SETTINGS + ".mySkills.Alchemy") == 130 and other not in pg.url, pg.url)
    for bad in ["abc", "g" * 32, "f" * 31]:
        pg.evaluate("(id)=>{location.hash='app='+id}", bad); pg.wait_for_timeout(150)
    ok("a wrong id is ignored", pg.evaluate(APP + ".id") == other)
    ctx.close()

    # ---- the Upload page
    ctx = b.new_context(viewport={"width": 1280, "height": 900}); pg = ctx.new_page()
    errs = []; pg.on("pageerror", lambda e: errs.append(str(e)))
    html, js, syncjs, theme = site("upload.html"), site("upload.js"), site("sync.js"), site("theme.js")
    pg.route(re.compile(r"^https://margintools\.app/upload(\.html)?([?#].*)?$"), lambda r: r.fulfill(body=html, content_type="text/html"))
    for name, body in (("upload.js", js), ("sync.js", syncjs), ("theme.js", theme)):
        pg.route(f"**/{name}*", (lambda t: lambda r: r.fulfill(body=t, content_type="application/javascript"))(body))
    s = Service(pg); block_extras(pg)
    pg.goto("https://margintools.app/upload"); pg.wait_for_timeout(1200)
    ok("upload page, not connected: as it was", pg.locator("#autoCard").is_visible() and not pg.locator("#autoOn").is_visible() and not s.asked)
    s.me = ("k=MAGE;p=Alchemy:120", pg.evaluate("Date.now()"))
    pg.goto("about:blank"); pg.goto(f"https://margintools.app/upload#app={ID}"); pg.wait_for_timeout(1800)
    ok("upload page, connected: says the app does it, nothing to set up", "The Windows app keeps this browser up to date" in pg.locator("#autoOn").inner_text()
       and not pg.locator("#autoCard").is_visible() and not pg.locator("#again").is_visible(), pg.locator("#autoOn").inner_text())
    ok("upload page: the header says Synced", re.search(r"Synced \d", pg.locator("#syncedChip").inner_text()), pg.locator("#syncedChip").inner_text())
    pg.reload(); pg.wait_for_timeout(1000)
    ok("upload page, opened again: still says so", pg.locator("#autoOn").is_visible() and not pg.locator("#autoCard").is_visible())
    pg.click("#forget"); pg.wait_for_timeout(300)
    ok("Stop syncing: this browser forgets the app", not pg.evaluate(APP + ".id") and pg.locator("#autoCard").is_visible() and not pg.locator("#autoOn").is_visible())
    ok("Stop syncing: nothing is changed on the server from here", all(m == "GET" for m, u, a in s.asked))
    ok("upload page: no script errors", not errs, errs)
    ctx.close()
    b.close()
R.done()
