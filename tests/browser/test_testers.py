"""The testers' page (site/testers.html): shut without the right link, open with it, and the file comes out as it went in.
Uses a made-up page and file, locked here with a made-up key."""
import base64, json, os, re, subprocess, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from common import SITE, block_extras, site
from playwright.sync_api import sync_playwright

passed = failed = 0
def check(name, ok, got=""):
    global passed, failed
    if ok: passed += 1
    else: failed += 1; print("FAIL:", name, got)

KEY, OTHER = (base64.urlsafe_b64encode(bytes([n] * 32)).decode().rstrip("=") for n in (7, 8))
FILE = b"PK" + bytes(range(256)) * 40
PAGE = {"title": "A made-up test", "lead": "A lead with <img src=x onerror=boom()> in it.", "button": "Download the test", "fact": "Version 9.9.9", "phone": "Open this on your PC.", "file": "made-up.zip", "stamp": "abc",
        "picture": "", "panels": [[{"title": "Set up", "steps": True, "items": ["Type `/some command that is quite long`.", "**Bold** words", "x" * 60]}, {"title": "Notes", "items": ["One"]}], [{"title": "Alone", "text": "Some words."}]]}
LOCK = """const [key, name, data] = JSON.parse(require('fs').readFileSync(0)), c = require('crypto').webcrypto, iv = c.getRandomValues(new Uint8Array(12));
(async () => { const k = await c.subtle.importKey('raw', Buffer.from(key, 'base64url'), 'AES-GCM', false, ['encrypt']);
process.stdout.write(Buffer.concat([iv, Buffer.from(await c.subtle.encrypt({ name: 'AES-GCM', iv, additionalData: Buffer.from(name) }, k, Buffer.from(data, 'base64')))])); })()"""
def lock(name, data):
    return subprocess.run(["node", "-e", LOCK], input=json.dumps([KEY, name, base64.b64encode(data).decode()]).encode(), capture_output=True, check=True).stdout
BINS = {"page": lock("page", json.dumps(PAGE).encode()), "build": lock("build", FILE)}

html = site("testers.html")
check("never listed, never says where a visitor came from", 'name="robots" content="noindex, nofollow"' in html and 'name="referrer" content="no-referrer"' in html)
check("no visit counter: its address holds the key", "count.js" not in html and "cloudflareinsights" not in html)
others = [f for f in os.listdir(SITE) if f.endswith((".html", ".js", ".txt")) and not f.startswith("testers.")]
check("nothing on the site links to it", not [f for f in others if re.search(r"testers\.html|/testers\b", site(f))])
for f in os.listdir(os.path.join(SITE, "t")):
    raw = open(os.path.join(SITE, "t", f), "rb").read()
    check(f"t/{f} is locked", f.endswith(".bin") and raw[:2] != b"PK" and raw[12:13] != b"{" and len(set(raw[:4000])) > 240 and b"MarginS" not in raw)

with sync_playwright() as p:
    b = p.chromium.launch()
    asked = []
    def page(w=1180, scheme="dark"):
        pg = b.new_context(viewport={"width": w, "height": 900}, color_scheme=scheme, accept_downloads=True).new_page()
        pg.on("pageerror", lambda e: asked.append("ERROR " + str(e)))
        def files(r):
            path = r.request.url.split("margintools.app/")[1].split("?")[0].split("#")[0]
            asked.append(path)
            if path == "testers": return r.fulfill(body=html, content_type="text/html")
            if path.startswith("t/"): return r.fulfill(body=BINS[path[2:-4]], content_type="application/octet-stream")
            f = os.path.join(SITE, path)
            r.fulfill(path=f) if os.path.isfile(f) else r.abort()
        block_extras(pg)
        pg.route("https://margintools.app/**", files)
        return pg
    U = "https://margintools.app/testers"
    pg = page()
    pg.goto(U)
    pg.wait_for_timeout(200)
    check("without a link: shut, and nothing is fetched", pg.is_visible("#locked") and not pg.is_visible("#open") and "the link you were sent" in pg.inner_text("#why") and not [a for a in asked if a.startswith("t/")], asked)
    for bad in (OTHER, KEY[:-1], "nonsense"):
        pg.goto("about:blank"); pg.goto(U + "#" + bad)
        pg.get_by_text("has ended").wait_for()
        check("a wrong link: shut, and it says so", not pg.is_visible("#open") and "made-up" not in pg.content(), bad)
    pg.evaluate("k => { location.hash = k }", KEY)   # (the right one pasted over it)
    pg.wait_for_selector("#open h1")
    check("the right link opens it", pg.inner_text("#open h1") == PAGE["title"] and not pg.is_visible("#locked"))
    check("its words are words, never code", pg.locator("#open img").count() == 0 and "<img src=x" in pg.inner_text("#open .lead"))
    check("steps, code and bold", pg.locator("#open ol li").count() == 3 and pg.inner_text("#open code") == "/some command that is quite long" and pg.inner_text("#open li b") == "Bold")
    with pg.expect_download() as d:
        pg.click("#open button")
    check("the file comes out as it went in, with its name", open(d.value.path(), "rb").read() == FILE and d.value.suggested_filename == "made-up.zip")
    BINS["build"] = BINS["build"][:-3] + b"xyz"   # (damaged on the way)
    pg.goto("about:blank"); pg.goto(U + "#" + KEY); pg.wait_for_selector("#open button"); pg.click("#open button")
    pg.get_by_text("try again").wait_for()
    check("a damaged file is refused, and can be tried again", pg.is_enabled("#open button"))
    for theme in ("", "light", "graphite"):
        for w in (320, 390, 821, 1180):
            pg = page(w)
            pg.goto(U + "#" + KEY)
            pg.evaluate("t => { if (t) document.documentElement.dataset.theme = t }", theme)
            pg.wait_for_selector("#open h1")
            wide = pg.evaluate("document.documentElement.scrollWidth")
            check(f"fits {w} wide {theme}", wide <= w, wide)
            check(f"{w} wide: the note for phones {theme}", pg.is_visible("#open .onphone") == (w < 821))
            pg.context.close()
    check("no errors on the page", not [a for a in asked if a.startswith("ERROR")], [a for a in asked if a.startswith("ERROR")])
    b.close()
print(f"test_testers.py: {passed} passed, {failed} failed")
sys.exit(1 if failed else 0)
