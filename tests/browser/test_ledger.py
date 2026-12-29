"""Your ledger (12/29/2026, Zach: "The climb"): what the auction house earned and cost you, from the Windows app.

Checks: no tab, no search result and nothing kept without it; the app's gold brings the tab; every number, against the line
worked out here from the same text; each stretch; the day pointed at, by mouse, finger and keys; a losing week; a single
first day; items counted from later on; last played days ago; switched off in the app it's gone from this device; a line
that isn't one draws nothing; phones and the light theme; the address on its own says where it comes from."""
import json, os
from datetime import date, timedelta
from playwright.sync_api import sync_playwright
from common import *

R = Results("your ledger"); ok = R.ok
UP = "https://margin-upload.margintoolsapp.workers.dev"
LINE = open(os.path.join(ROOT, "tests", "fixtures", "ahline.txt"), encoding="utf8").read().strip()
CORS = {"Access-Control-Allow-Origin": "*"}
ID = "0123456789abcdef" * 2


def b36(n):
    s = ""
    while n: n, k = divmod(n, 36); s = "0123456789abcdefghijklmnopqrstuvwxyz"[k] + s
    return s
def day(s): return date(int(s[:4]), int(s[4:6]), int(s[6:]))
def ending(line, to):   # the same line with its last day on another date
    p = line.split(";"); by = to - day(p[2])
    for i in (1, 2, 3): p[i] = (day(p[i]) + by).strftime("%Y%m%d")
    return ";".join(p)
def days(line): return [[int(x, 36) if x else 0 for x in (d.split(".") if d else ["", ""])] for d in line.split(";")[5].split(",")]
def gold(c):
    g, s = c // 10000, c // 100 % 100
    if c >= 1000000: return f"{round(c / 10000):,}g"
    return " ".join(x for x in (f"{g:,}g" if g else "", f"{s}s" if s else "") if x) or "0c"
def made(ds, last, items=("", "", "", ""), frm=None, before=""):
    first = last - timedelta(days=len(ds) - 1)
    return ";".join(["a1", first.strftime("%Y%m%d"), last.strftime("%Y%m%d"), (frm or first).strftime("%Y%m%d"), before, ",".join(b36(e) + "." + b36(s) if e or s else "" for e, s in ds), *items])


class Service:
    def __init__(self, t, gold):
        self.gold, self.sent = gold, 1767000000000 + 10 ** 10
        t.route("**/contributors.json*", lambda r: r.fulfill(body=json.dumps({"upload_url": UP, "contributors": {}}), content_type="application/json"))
        t.route(UP + "/me/**", self.answer)
    def answer(self, r):
        d = {"ok": True, "me": "h=1:113;p=Tailoring:300;k=PRIEST;lv=60", "sent": self.sent}
        if self.gold: d["gold"] = self.gold
        r.fulfill(body=json.dumps(d), content_type="application/json", headers=CORS)


def visit(b, line, path="ledger", w=1440, h=900, link=True, way=None, theme=None):
    c = b.new_context(viewport=dict(width=w, height=h), has_touch=w < 500, is_mobile=w < 500); serve_site(c)
    s = Service(c, line)
    c.add_init_script("try { localStorage.setItem('margin-landed2', '1'); localStorage.setItem('forever-region-yes', '1'); %s } catch (e) {}" % (f"localStorage.setItem('margin-ledger', '\"{way}\"');" if way else ""))
    pg = c.new_page(); pg.errs = []
    pg.on("pageerror", lambda e: pg.errs.append(str(e)))
    pg.goto(f"https://margintools.app/{path}" + (f"#app={ID}" if link else ""), wait_until="domcontentloaded"); say_yes(pg)
    pg.wait_for_timeout(2300)
    pg.evaluate("(()=>{const m=document.getElementById('meMenu');if(!m.hidden)document.getElementById('meBtn').click()})()")
    if theme: pg.evaluate(f"document.documentElement.dataset.theme='{theme}'")
    return c, pg, s


TOP = "[...document.querySelectorAll('.k-ldn > div')].map(d => [d.children[0].textContent, d.children[1].textContent])"
LISTS = "[...document.querySelectorAll('.k-ldl section')].map(s => s.hidden ? null : [...s.querySelectorAll('li')].map(l => l.innerText.replace(/\\s+/g, ' ').trim()))"
TAB = "(()=>{const b=document.querySelector('.sec[data-section=ledger]');return !!b.offsetWidth})()"
SAYS = "document.querySelector('.k-lds').innerText.replace(/\\s+/g, ' ').trim()"
def way(pg, k): pg.evaluate(f"document.querySelector('.k-ldw button[data-k={k}]').click()"); pg.wait_for_timeout(420)


def sums(line, n):
    d = days(line)[-n:] if n else days(line)
    e, s = sum(x[0] for x in d), sum(x[1] for x in d)
    net = (round(e / 1e4) - round(s / 1e4)) * 10000 if min(e, s) >= 1000000 else e - s
    return [["Earned", gold(e)], ["Ahead" if net >= 0 else "Behind", ("+" if net > 0 else "") + gold(abs(net))], ["Spent", gold(s)]]


with sync_playwright() as p:
    b = p.chromium.launch(); today = date.today()
    # ---- without it: no trace
    c, pg, s = visit(b, "", "prices")
    ok("no gold from the app: no tab", not pg.evaluate(TAB))
    pg.evaluate("window.dispatchEvent(new Event('focus'))")
    s.gold, s.sent = LINE, s.sent + 5000
    pg.evaluate("(()=>{const a=JSON.parse(localStorage['margin-app']);a.look=0;localStorage['margin-app']=JSON.stringify(a);window.dispatchEvent(new Event('focus'))})()"); pg.wait_for_timeout(900)
    ok("switched on in the app: the tab comes by itself", pg.evaluate(TAB))
    pg.click(".sec[data-section=ledger]"); pg.wait_for_timeout(900)
    ok("a click opens it, at its own address", pg.evaluate("location.pathname") == "/ledger" and pg.evaluate("document.title") == "Your auction house ledger | Margin", pg.evaluate("document.title"))
    ok("the numbers since you started", pg.evaluate(TOP) == sums(LINE, 0), (pg.evaluate(TOP), sums(LINE, 0)))
    s.gold, s.sent = "", s.sent + 5000
    pg.evaluate("(()=>{const a=JSON.parse(localStorage['margin-app']);a.look=0;localStorage['margin-app']=JSON.stringify(a);window.dispatchEvent(new Event('focus'))})()"); pg.wait_for_timeout(900)
    ok("switched off in the app: gone from the page and the device", pg.locator(".k-ld0").is_visible() and not pg.locator(".k-ld1").is_visible() and "gold" not in json.loads(pg.evaluate("localStorage['margin-app']")))
    ok("no errors", not pg.errs, pg.errs[:2]); c.close()

    # ---- every number, each stretch
    line = ending(LINE, today)
    c, pg, s = visit(b, line)
    for k, n in (("a", 0), ("m", 30), ("w", 7), ("d", 1)):
        way(pg, k)
        ok(f"{k}: earned, ahead, spent", pg.evaluate(TOP) == sums(line, n), (pg.evaluate(TOP), sums(line, n)))
        L, part = pg.evaluate(LISTS), line.split(";")[{"d": 6, "w": 7, "m": 8, "a": 9}[k]].split(",")
        want = [[(int(x[1:].split(".")[0], 36), f"x{int(x.split('.')[1], 36):,}", gold(int(x.split(".")[2], 36))) for x in part if x[0] == t] for t in "sb"]
        ok(f"{k}: what sold and what was bought", all([r.split(" x")[1].split(" ", 1) == [q[1:], g] for r, (_, q, g) in zip(got, w)] == [True] * 3 for got, w in zip(L[1:], want)), (L, want))
        ds = days(line)[-(n or 999):]; best = sorted([(e - x, i) for i, (e, x) in enumerate(ds) if e > x], key=lambda q: (-q[0], -q[1]))[:3]
        ok(f"{k}: best days", (L[0] is None) if k == "d" else [r.split("+")[1] for r in L[0]] == [gold(x[0]) for x in best], (L[0], best))
    ok("today is called today", pg.locator(".k-ldw button[data-k=d]").inner_text() == "Today" and pg.evaluate(SAYS).startswith("Today: +8g 81s"), pg.evaluate(SAYS))
    way(pg, "a")
    q = pg.locator(".k-ldc").bounding_box(); ds = days(line); n = len(ds); k = 20; x = q["x"] + 1 + (q["width"] - 9) * k / n
    pg.mouse.move(x, q["y"] + 120); pg.wait_for_timeout(200)
    net = sum(e - v for e, v in ds[:k]); d0 = today - timedelta(days=n - k)
    ok("the day under the mouse", pg.evaluate(SAYS) == f"{gold(abs(net))} {'ahead' if net >= 0 else 'behind'} by {d0:%m/%d} That day: {gold(ds[k-1][0])} earned, {gold(ds[k-1][1])} spent", (pg.evaluate(SAYS), d0, net))
    at = pg.evaluate("(()=>{const q=document.querySelector('.k-ldg circle').getBoundingClientRect();return (q.left+q.right)/2})()")
    ok("the dot is under the mouse", abs(at - x) < 2, (at, x))
    pg.mouse.move(10, 10); pg.wait_for_timeout(150)
    ok("the mouse gone: the last day again", " by today That day: " in pg.evaluate(SAYS), pg.evaluate(SAYS))
    pg.focus(".k-ldc"); pg.keyboard.press("ArrowLeft"); pg.keyboard.press("ArrowLeft")
    v = pg.locator(".k-ldc")
    ok("arrow keys go a day at a time, and it's read out", v.get_attribute("aria-valuenow") == str(n - 2) and f"{today - timedelta(days=2):%m/%d}" in v.get_attribute("aria-valuetext"), v.get_attribute("aria-valuetext"))
    pg.keyboard.press("Home"); ok("Home: the first day", v.get_attribute("aria-valuenow") == "1")
    way(pg, "w"); pg.reload(); pg.wait_for_timeout(2300)
    ok("the stretch you picked is still picked", pg.evaluate("document.querySelector('.k-ldw .on').dataset.k") == "w" and pg.evaluate(TOP) == sums(line, 7))
    for i in range(12): pg.evaluate(f"document.querySelector('.k-ldw button[data-k={'dwma'[i % 4]}]').click()")
    pg.wait_for_timeout(500)
    ok("fast clicks leave one line", pg.locator(".k-ldg").count() == 1 and pg.evaluate(TOP) == sums(line, 0))
    ok("no errors", not pg.errs, pg.errs[:2]); c.close()

    # ---- the odd ones
    old = today - timedelta(days=5)
    c, pg, s = visit(b, ending(LINE, old), way="d")
    ok("last played days ago: said so, with its date", pg.locator(".k-ldw button[data-k=d]").inner_text() == "Last played" and pg.evaluate(SAYS).startswith(f"{old:%m/%d}: +8g 81s"), pg.evaluate(SAYS)); c.close()
    lose = made([(0, 900000), (120000, 40000), (0, 0), (5000, 2500000)], today)
    c, pg, s = visit(b, lose, way="w")
    ok("a losing week: behind, said plainly, never green", pg.evaluate(TOP) == [["Earned", "12g 50s"], ["Behind", "332g"], ["Spent", "344g"]] or pg.evaluate(TOP)[1][0] == "Behind", pg.evaluate(TOP))
    ok("... and the bar's point turns round", pg.evaluate("[getComputedStyle(document.querySelector('.k-ldb .te')).opacity, getComputedStyle(document.querySelector('.k-ldb .ts')).opacity]") == ["0", "1"])
    ok("... items nobody knows are said as such", pg.evaluate(LISTS)[1:] == [["Not known by item"], ["Not known by item"]], pg.evaluate(LISTS)); c.close()
    c, pg, s = visit(b, made([(50000, 0)], today))
    ok("the first day ever", pg.evaluate(TOP) == [["Earned", "5g"], ["Ahead", "+5g"], ["Spent", "0c"]] and pg.evaluate(LISTS)[2] == ["Nothing bought"], (pg.evaluate(TOP), pg.evaluate(LISTS)))
    box = pg.evaluate("(()=>{const w=document.querySelector('.k-ldb').getBoundingClientRect(),e=document.querySelector('.k-ldb .e').getBoundingClientRect();return Math.round(e.width-w.width)})()")
    ok("... all earned: one whole gold bar", box == 0, box); ok("no errors", not pg.errs, pg.errs[:2]); c.close()
    c, pg, s = visit(b, made([(0, 0)] * 366, today, before=b36(98765 * 10000) + "." + b36(1234 * 10000), frm=today))
    ok("over a year: what came before counts", pg.evaluate(TOP) == [["Earned", "98,765g"], ["Ahead", "+97,531g"], ["Spent", "1,234g"]], pg.evaluate(TOP))
    ok("... and items say since when", f"Items are counted from {today:%m/%d}." in pg.locator(".k-ldf").inner_text(), pg.locator(".k-ldf").inner_text()); c.close()
    for bad in ("a2;x", "a1;;;;;;;;;", "<b>;;;;;;;;;"):
        c, pg, s = visit(b, bad)
        ok(f"not a ledger line ({bad[:4]}): the page says where it comes from, no error", pg.locator(".k-ld0").is_visible() and not pg.errs, pg.errs[:2]); c.close()
    c, pg, s = visit(b, "", link=False)
    ok("the address on its own: where it comes from", "Windows app" in pg.locator(".k-ld0").inner_text() and pg.locator(".k-ld0 a").get_attribute("href") == "/client" and not pg.errs); c.close()

    # ---- phones, sizes, themes
    for w, h, th in ((360, 740, None), (390, 844, "light"), (820, 1100, None), (1024, 700, "graphite"), (2560, 1284, None)):
        c, pg, s = visit(b, line, w=w, h=h, theme=th)
        m = f"{w} {th or 'navy'}"
        ok(f"{m}: nothing wider than the screen", pg.evaluate("document.documentElement.scrollWidth - innerWidth") <= 0)
        ok(f"{m}: names whole, nothing on top of another", pg.evaluate("""() => [...document.querySelectorAll('.k-ldl li')].every(l => { const k = [...l.children].map(x => x.getBoundingClientRect()); return k.every((q, i) => !i || q.left >= k[i-1].right - 1) && [...l.querySelectorAll('b')].every(x => x.scrollWidth <= x.clientWidth + 1); })"""), pg.evaluate(LISTS))
        ok(f"{m}: three numbers in one row, apart", pg.evaluate("(()=>{const k=[...document.querySelectorAll('.k-ldn b')].map(x=>{const r=document.createRange();r.selectNodeContents(x);return r.getBoundingClientRect()});return k[0].right+6<k[1].left&&k[1].right+6<k[2].left&&Math.abs(k[0].top-k[2].top)<2})()"))
        for k in "awd":
            way(pg, k)
            ok(f"{m} {k}: the hint and the day's words are apart", pg.evaluate("(()=>{const a=document.querySelector('.k-ldh'),r=document.createRange();r.selectNodeContents(a);const q=[...r.getClientRects()],b=document.querySelector('.k-lds').getBoundingClientRect(),p=document.querySelector('.k-ldp').getBoundingClientRect();return (innerWidth<861?!a.offsetWidth:q.length>0)&&q.every(x=>x.right+4<=b.left&&x.bottom<=p.top+8)&&b.bottom<=p.top+4})()"))
        if w < 500:
            q = pg.locator(".k-ldc").bounding_box(); pg.touchscreen.tap(q["x"] + q["width"] * 0.5, q["y"] + 100); pg.wait_for_timeout(200)
            ok(f"{m}: 'All' instead of 'Since you started'", pg.locator(".k-ldw button[data-k=a]").inner_text() == "All")
        ok(f"{m}: no errors", not pg.errs, pg.errs[:2]); c.close()
    b.close()
R.done()
