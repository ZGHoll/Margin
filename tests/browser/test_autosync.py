"""Auto sync (12/17/2026, Chrome and Edge): the MarginScanner.lua chosen once on the Upload page is read again whenever
Margin opens or you come back to it. The chosen file is faked with the browser's own private file storage (a real file
handle, already allowed), the upload service is answered by the check, never called.

Checks: the setup card; a first visit syncs you and sends the trimmed file once (no ledger, no names, no sync line);
opening again sends nothing new; a new save syncs you at once but waits for the hour to send; Sync now sends at once;
a browser that wants a click shows the one Sync button and nothing else; a refused or too-soon upload stays quiet;
Stop syncing; the main page takes in the synced house and professions; phones fit."""
import re, json
from playwright.sync_api import sync_playwright
from common import site, serve_site, block_extras, Results

R = Results("autosync"); ok = R.ok
UP = "https://margin-upload.margintoolsapp.workers.dev"
html, js, syncjs = site("upload.html"), site("upload.js"), site("sync.js")


def lua(house="1:113", extra=""):
    return ("MarginScannerDB = {\n"
            '["sync"] = "h=%s;p=Tailoring:300,Enchanting:250;k=PRIEST",\n' % house +
            '["scanned"] = 1800000000,\n'
            '["gold"] = {\n'
            '["ledger"] = {\n["2026-12-17"] = {\n["Norilline Fyrwen"] = { ["ah"] = 120000, },\n},\n},\n'
            '["nodes"] = {\n"1411,52.1,70.2,2447,1800000000",\n%s},\n' % extra +
            "},\n}\n")


def setup(pg, posts, answer):
    pg.route(re.compile(r"^https://margintools\.app/upload(\.html)?$"), lambda r: r.fulfill(body=html, content_type="text/html"))
    pg.route("**/upload.js*", lambda r: r.fulfill(body=js, content_type="application/javascript"))
    pg.route("**/sync.js*", lambda r: r.fulfill(body=syncjs, content_type="application/javascript"))
    pg.route("**/contributors.json*", lambda r: r.fulfill(body=json.dumps({"upload_url": UP, "contributors": {}}), content_type="application/json"))

    def up(r):
        if r.request.method == "POST":
            posts.append(r.request.post_data or "")
        st, body = answer[0]
        r.fulfill(status=st, body=json.dumps(body), content_type="application/json",
                  headers={"Access-Control-Allow-Origin": "*", "Access-Control-Allow-Headers": "*"})
    pg.route(UP + "/**", up)
    block_extras(pg)


WRITE = """async (text) => {
  const root = await navigator.storage.getDirectory();
  const h = await root.getFileHandle("MarginScanner.lua", { create: true });
  const w = await h.createWritable(); await w.write(text); await w.close();
  await new Promise((res, rej) => { const q = indexedDB.open("margin-upload", 1);
    q.onupgradeneeded = () => q.result.createObjectStore("files");
    q.onsuccess = () => { const tx = q.result.transaction("files", "readwrite"); tx.objectStore("files").put(h, "scan");
      tx.oncomplete = res; tx.onerror = rej; }; q.onerror = rej; });
  return (await h.getFile()).lastModified;
}"""
STATE = "JSON.parse(localStorage.getItem('margin-autosync')||'{}')"
SETTINGS = "JSON.parse(localStorage.getItem('forever-settings')||'{}')"

with sync_playwright() as p:
    b = p.chromium.launch()

    # ---- the Upload page
    ctx = b.new_context(viewport={"width": 1280, "height": 900}); pg = ctx.new_page()
    errs = []; pg.on("pageerror", lambda e: errs.append(str(e)))
    posts, answer = [], [(200, {"ok": True, "nodes": 1})]
    setup(pg, posts, answer)
    pg.goto("https://margintools.app/upload"); pg.wait_for_timeout(1200)
    ok("no file yet: the setup card shows", pg.locator("#autoCard").is_visible())
    ok("no file yet: no Sync button in the header", not pg.locator("#autoSync").is_visible())
    ok("no file yet: nothing sent", len(posts) == 0)
    mt = pg.evaluate(WRITE, lua())

    pg.reload(); pg.wait_for_timeout(1800)
    ok("first visit with the file: sent once", len(posts) == 1, len(posts))
    sent = posts[0] if posts else ""
    ok("sent: the trimmed file (spots kept)", sent.startswith("MarginScannerDB = {") and "1411,52.1,70.2,2447,1800000000" in sent, sent)
    ok("sent: no ledger, no names, no sync line", all(x not in sent for x in ("ledger", "Norilline", '["sync"]', "PRIEST", "Tailoring")), sent)
    s = pg.evaluate(SETTINGS)
    ok("synced on this device: house", (s.get("houses") or {}).get("1") == "113", s)
    ok("synced on this device: professions and class", (s.get("mySkills") or {}).get("Tailoring") == 300 and s.get("myClass") == "PRIEST", s)
    chip = pg.locator("#syncedChip")
    ok("header: Synced with the time", chip.is_visible() and re.search(r"Synced \d{1,2}:\d{2}", chip.inner_text()), chip.inner_text())
    ok("the setup card goes, the auto line and Sync now show", not pg.locator("#autoCard").is_visible() and pg.locator("#autoOn").is_visible()
       and pg.locator("#again").inner_text() == "Sync now" and pg.locator("#forget").inner_text() == "Stop syncing")
    st = pg.evaluate(STATE)
    ok("remembered: this save was sent", st.get("sent") == mt and st.get("read") == mt, st)

    pg.reload(); pg.wait_for_timeout(1500)
    ok("opening again: nothing new, nothing sent", len(posts) == 1, len(posts))
    ok("opening again: still Synced", "Synced" in pg.locator("#syncedChip").inner_text())

    # a new save (a /reload in game): synced here at once, sent only after the hour
    mt2 = pg.evaluate(WRITE, lua(house="1:114", extra='"1412,40.0,40.0,2447,1800000100",\n'))
    pg.wait_for_timeout(4200)   # past the 4-second guard between looks
    pg.evaluate("window.dispatchEvent(new Event('focus'))"); pg.wait_for_timeout(1200)
    s = pg.evaluate(SETTINGS)
    ok("new save + back to the tab: synced at once", (s.get("houses") or {}).get("1") == "114", s.get("houses"))
    ok("new save within the hour: not sent yet", len(posts) == 1, len(posts))
    ok("new save: read, not marked sent", pg.evaluate(STATE).get("read") == mt2 and pg.evaluate(STATE).get("sent") == mt)

    pg.click("#again"); pg.wait_for_timeout(1500)
    ok("Sync now: sends the new save at once", len(posts) == 2 and "1412,40.0,40.0" in posts[-1], len(posts))
    ok("Sync now: says so", "Synced and uploaded" in pg.locator("#result").inner_text(), pg.locator("#result").inner_text())
    pg.keyboard.press("Escape"); pg.wait_for_timeout(400)
    pg.click("#again"); pg.wait_for_timeout(1200)
    ok("Sync now again, nothing new: nothing sent, says you're synced", len(posts) == 2 and "Nothing new" in pg.locator("#result").inner_text(),
       pg.locator("#result").inner_text())

    # too soon (the service's 10-minute limit): quiet, tries later
    answer[0] = (429, {"ok": False, "error": "Thanks! You uploaded a file a few minutes ago."})
    pg.evaluate(WRITE, lua(extra='"1413,41.0,41.0,2447,1800000200",\n'))
    pg.evaluate("localStorage.setItem('margin-autosync', JSON.stringify(Object.assign(%s, {tryAt: 0})))" % STATE)
    pg.wait_for_timeout(4200); pg.evaluate("window.dispatchEvent(new Event('focus'))"); pg.wait_for_timeout(1200)
    st = pg.evaluate(STATE)
    ok("too soon: tried once", len(posts) == 3, len(posts))
    ok("too soon: not marked sent, tries again in about 10 minutes", st.get("sent") != st.get("read") and 8 * 60000 < st.get("tryAt", 0) - pg.evaluate("Date.now()") <= 10 * 60000, st)
    ok("too soon: the header stays calm", "Synced" in pg.locator("#syncedChip").inner_text() and not pg.locator("#autoSync").is_visible())

    pg.click("#forget"); pg.wait_for_timeout(400)
    ok("Stop syncing: the setup card is back, Sync now gone", pg.locator("#autoCard").is_visible() and not pg.locator("#again").is_visible())
    pg.reload(); pg.wait_for_timeout(1500)
    ok("Stop syncing: nothing read or sent after", len(posts) == 3 and pg.locator("#autoCard").is_visible())
    ok("upload page: no script errors", not errs, errs)
    ctx.close()

    # ---- the browser wants a click (Chrome after a restart, until "Allow on every visit")
    ctx = b.new_context(viewport={"width": 1280, "height": 900})
    ctx.add_init_script("""(() => { const P = window.FileSystemHandle && FileSystemHandle.prototype; if (!P) return;
      window.__asked = 0; P.queryPermission = function () { return Promise.resolve(window.__allowed ? "granted" : "prompt"); };
      P.requestPermission = function () { window.__asked++; window.__allowed = true; return Promise.resolve("granted"); }; })();""")
    pg = ctx.new_page(); errs = []; pg.on("pageerror", lambda e: errs.append(str(e)))
    posts, answer = [], [(200, {"ok": True, "nodes": 1})]
    setup(pg, posts, answer)
    pg.goto("https://margintools.app/upload"); pg.wait_for_timeout(500)
    pg.evaluate(WRITE, lua())
    pg.reload(); pg.wait_for_timeout(1500)
    pill = pg.locator("#autoSync")
    ok("wants a click: one Sync button in the header", pill.is_visible() and pill.inner_text() == "Sync")
    ok("wants a click: nothing read or sent yet, no prompt by itself", len(posts) == 0 and pg.evaluate("window.__asked") == 0)
    pill.click(); pg.wait_for_timeout(1500)
    ok("Sync clicked: the browser asked once, then it synced and sent", pg.evaluate("window.__asked") == 1 and len(posts) == 1)
    ok("Sync clicked: the button goes", not pill.is_visible() and "Synced" in pg.locator("#syncedChip").inner_text())
    ok("wants a click: no script errors", not errs, errs)
    ctx.close()

    # ---- the main page: the synced house and professions come in without a reload
    for label, w in [("desktop", 1280), ("phone", 390)]:
        ctx = b.new_context(viewport={"width": w, "height": 900}); pg = ctx.new_page()
        errs = []; pg.on("pageerror", lambda e: errs.append(str(e)))
        serve_site(pg)
        posts, answer = [], [(200, {"ok": True, "nodes": 1})]
        pg.route("**/contributors.json*", lambda r: r.fulfill(body=json.dumps({"upload_url": UP, "contributors": {}}), content_type="application/json"))
        pg.route(UP + "/**", lambda r: (posts.append(1) if r.request.method == "POST" else None, r.fulfill(
            status=200, body='{"ok":true}', content_type="application/json", headers={"Access-Control-Allow-Origin": "*", "Access-Control-Allow-Headers": "*"})))
        pg.goto("https://margintools.app/"); pg.wait_for_selector("#house option", state="attached", timeout=30000); pg.wait_for_timeout(800)
        opts = pg.evaluate("[...document.querySelectorAll('#house option')].map(o=>o.value)")
        cur = pg.evaluate("document.getElementById('house').value")
        rs = pg.evaluate("(JSON.parse(localStorage.getItem('forever-settings')||'{}').ruleset)")
        want = [o for o in opts if o != cur][0]
        rid = str(rs if rs is not None else 1)
        pg.evaluate(WRITE, lua(house="%s:%s" % (rid, want)))
        pg.wait_for_timeout(4200); pg.evaluate("window.dispatchEvent(new Event('focus'))"); pg.wait_for_timeout(2000)
        ok(f"{label} main page: the house switched to the synced one", pg.evaluate("document.getElementById('house').value") == want,
           (want, pg.evaluate("document.getElementById('house').value"), rid))
        ok(f"{label} main page: the header says Synced with the time", pg.locator("#meBtn").is_visible() and
           re.search(r"Synced \d{1,2}:\d{2}", pg.locator("#meBtn .me-ok").inner_text()), pg.locator("#meBtn").inner_text())
        s = pg.evaluate(SETTINGS)
        ok(f"{label} main page: kept after the page saves its settings", (s.get("houses") or {}).get(rid) == want and (s.get("mySkills") or {}).get("Enchanting") == 250, s.get("houses"))
        ok(f"{label} main page: sent once", len(posts) == 1, len(posts))
        if w < 500:
            sw = pg.evaluate("document.documentElement.scrollWidth")
            ok(f"{label}: nothing wider than the screen", sw <= w, sw)
        ok(f"{label} main page: no script errors", not errs, errs)
        ctx.close()
    b.close()
R.done()
