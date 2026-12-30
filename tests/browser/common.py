"""Shared bits for the browser checks.

The pages load at https://margintools.app/... but every code file (html, js, css) is served from this repo's site/
folder, so the checks test the code as it is here, not what's live. Prices, names and sales still come from the live
site (they change hourly; the checks only look at how they're shown). Raid uses a frozen raid.json from fixtures/ so
its counts are fixed.

Run one file:  python3 tests/browser/test_raid.py      (needs: pip install playwright && playwright install chromium)
"""
import json, os, re, sys, tempfile, time, urllib.error, urllib.request

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SITE = os.path.join(ROOT, "site")
FIX = os.path.join(os.path.dirname(os.path.abspath(__file__)), "fixtures")
SECTIONS = ["plan", "crafting", "gathering", "routes", "flips", "dungeons", "raid", "disenchant", "crates", "prices", "call", "ledger", "addon"]


def read(path):
    with open(path, encoding="utf-8") as f:
        return f.read()


def site(name):
    return read(os.path.join(SITE, name))


def fixture(name):
    return read(os.path.join(FIX, name))


def live(route):
    """A file from the live site, fetched once and kept 15 minutes for every check (they share it): the same prices
    all the way through, without downloading them again at every page load."""
    url = route.request.url.split("#")[0].split("?")[0]
    # not on GitHub: its machines start with nothing kept, and one download at a time there ran pages into their time
    # limit (12/21/2026); the browser fetches them side by side
    if route.request.method != "GET" or os.environ.get("GITHUB_ACTIONS"):
        return route.fallback()
    folder = os.path.join(tempfile.gettempdir(), "margin-live")
    path = os.path.join(folder, re.sub(r"[^A-Za-z0-9._-]", "_", url.split("://")[1]))
    if not (os.path.exists(path) and time.time() - os.path.getmtime(path) < 900):
        try:
            with urllib.request.urlopen(urllib.request.Request(url, headers={"User-Agent": "margin-tests"}), timeout=30) as r:
                status, kind, body = r.status, r.headers.get("Content-Type", ""), r.read()
        except urllib.error.HTTPError as e:
            status, kind, body = e.code, e.headers.get("Content-Type", ""), e.read()
        except OSError:
            return route.fallback()   # let the browser try (and the check fail) as it would have
        os.makedirs(folder, exist_ok=True)
        mine = f"{path}.{os.getpid()}"
        with open(mine, "wb") as f:   # the first line says what it is
            f.write(json.dumps([status, kind]).encode() + b"\n" + body)
        try:
            os.replace(mine, path)
        except OSError:   # another check is reading it: theirs is as good
            try:
                os.remove(mine)
            except OSError:   # (Windows can still be looking at it: a stray file in the temp folder harms nothing)
                pass
    else:
        with open(path, "rb") as f:
            head, body = f.read().split(b"\n", 1)
        status, kind = json.loads(head)
    route.fulfill(status=status, body=body, content_type=kind)


def serve_site(target, pages=r"(%s)?" % "|".join(SECTIONS + ["tiktok", "youtube", "instagram"])):
    """Serve index.html, app.js, style.css and theme.js from the repo. target: a page or a browser context."""
    target.route(re.compile(r"^https://margintools\.app/"), live)   # first: everything below goes before it
    html, app, css, theme, sync = site("index.html"), site("app.js"), site("style.css"), site("theme.js"), site("sync.js")
    target.route(re.compile(r"^https://margintools\.app/%s([?#].*)?$" % pages), lambda r: r.fulfill(body=html, content_type="text/html"))
    target.route("**/app.js*", lambda r: r.fulfill(body=app, content_type="application/javascript"))
    target.route("**/style.css*", lambda r: r.fulfill(body=css, content_type="text/css"))
    target.route("**/theme.js*", lambda r: r.fulfill(body=theme, content_type="application/javascript"))
    target.route("**/sync.js*", lambda r: r.fulfill(body=sync, content_type="application/javascript"))
    target.route("**/art/side-*.webp*", lambda r: r.fulfill(path=os.path.join(SITE, "art", r.request.url.split("/")[-1].split("?")[0]), content_type="image/webp"))
    # the new look (12/28/2026): its scripts and styles, and its pictures and fonts, straight from the folder
    for name, kind in (("look.js", "application/javascript"), ("pages.js", "application/javascript"), ("places.js", "application/javascript"), ("look.css", "text/css"), ("doc.css", "text/css")):
        target.route(f"**/{name}*", (lambda body, kind: lambda r: r.fulfill(body=body, content_type=kind))(site(name), kind))
    target.route(re.compile(r"^https://margintools\.app/skins\.json"), lambda r: r.fulfill(body=site("skins.json"), content_type="application/json"))   # (where to skin: no prices in it)
    target.route(re.compile(r"^https://margintools\.app/(art|fonts)/[a-z0-9.-]+(\?.*)?$"), own)
    target.route(re.compile(r"^https://margintools\.app/(eu/)?history/month-\d+-\d+\.json"), lambda r: r.fulfill(body=fixture("month.json"), content_type="application/json"))
    serve_c(target)
    block_extras(target)


def own(route):
    path = os.path.join(SITE, *route.request.url.split("?")[0].split("/")[-2:])
    if os.path.exists(path):
        route.fulfill(path=path, content_type={"webp": "image/webp", "woff2": "font/woff2", "json": "application/json"}.get(path.rsplit(".", 1)[-1], "application/octet-stream"))
    else:
        route.fallback()


def serve_c(target):
    """The 1.9 look (c.css), loaded by every page after its own styles."""
    c = site("c.css")
    target.route("**/c.css*", lambda r: r.fulfill(body=c, content_type="text/css"))


def block_extras(target):
    """Analytics and Wowhead tooltips aren't part of Margin and can hang a check. (Also serves c.css, the 1.9 look.)"""
    serve_c(target)
    target.route("**/static.cloudflareinsights.com/**", lambda r: r.abort())
    count = site("count.js")
    target.route("**/count.js*", lambda r: r.fulfill(body=count, content_type="application/javascript"))
    target.route("**/nether.wowhead.com/**", lambda r: r.abort())
    # a check's own script errors stay in the check: never sent to the live alerts (12/20/2026: a test run without a
    # fix reported "Cannot set properties of null" from app.js:5080 to Discord as if a visitor had hit it)
    target.route("**/margin-upload.margintoolsapp.workers.dev/error*", lambda r: r.abort())


def say_yes(pg):
    """The first-visit question ('Is this your first time?') sits over the page: answer it if it's there."""
    pg.wait_for_selector("html:not(.opening)", state="attached")   # (covered until its first screen is done)
    y = pg.get_by_role("button", name="Yes")
    if y.count() and y.first.is_visible():
        try: y.first.click(timeout=3000)
        except Exception:   # (the Windows app's answer can close the question first, 12/29/2026; still there and not clickable is a real fault)
            if y.first.is_visible(): raise
            return
        pg.wait_for_timeout(340)   # (the page slides up into the line's place)


class Results:
    def __init__(self, name):
        self.name, self.passed, self.failed = name, 0, []

    def ok(self, label, cond, info=""):
        if cond:
            self.passed += 1
        else:
            self.failed.append((label, info))
            print("FAIL", label, info)

    def done(self):
        print(f"{self.name}: {self.passed} passed, {len(self.failed)} failed")
        sys.exit(1 if self.failed else 0)
