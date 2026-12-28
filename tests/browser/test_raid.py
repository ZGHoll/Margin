"""Raid (the new look, 12/28/2026): every spec, the length, packing, how many, a lower rank, leaving something out, adding a
consumable, the shopping list, the missing-item form (with the server answering ok / 429 / 500 / not at all) and remembering
all of it. Four runs: desktop, phone, light theme and reduced motion. The list is a frozen one (fixtures/raid.json)."""
# parts: desk phone light desk-rm
import json, re, sys
from playwright.sync_api import sync_playwright
from common import serve_site, fixture, say_yes, Results

rj = fixture("raid.json")
RJ = json.loads(rj)
R = Results("raid")
HELP = """window.T = { q: s => document.querySelector(":not(.k-warm) > .k-raid " + s), all: s => [...document.querySelectorAll(":not(.k-warm) > .k-raid " + s)],
  row: n => T.all("li:not(.out)").find(l => l.querySelector("b").textContent === n),
  money(e) { let v = 0, n = ""; e.childNodes.forEach(x => { if (x.nodeType === 3) n += x.data; else { const k = x.className || "", f = /\\bg\\b/.test(k) ? 1e4 : /\\bs\\b/.test(k) ? 100 : /\\bc\\b/.test(k) ? 1 : 0; v += (parseInt(n.replace(/[^\\d]/g, ""), 10) || 0) * f; n = ""; } }); return v; },
  n(name) { const r = T.row(name), t = r && (r.querySelector(".k-v small") || {}).textContent || ""; return /^one/.test(t) ? 1 : parseInt(t, 10) || t; } };"""


def run(pw, w, h, theme, label):
    ok = lambda name, good, got="": R.ok(f"{label}: {name}", good, got)
    phone = w < 500
    b = pw.chromium.launch()
    ctx = b.new_context(viewport={"width": w, "height": h}, reduced_motion="reduce" if label.endswith("rm") else "no-preference", is_mobile=phone, has_touch=phone)
    pg = ctx.new_page()
    errs, sent, mode = [], [], ["ok"]
    pg.on("pageerror", lambda e: errs.append(str(e)[:200]))

    def suggest(r):
        sent.append(r.request.post_data)
        cors = {"Access-Control-Allow-Origin": "*"}
        if mode[0] == "ok": r.fulfill(status=200, body='{"ok":true}', content_type="application/json", headers=cors)
        elif mode[0] == "429": r.fulfill(status=429, body='{"ok":false,"error":"That\'s plenty for today, thank you."}', content_type="application/json", headers=cors)
        elif mode[0] == "500": r.fulfill(status=500, body="oops", headers=cors)
        else: r.abort()
    serve_site(pg)
    pg.route("**/raid.json*", lambda r: r.fulfill(body=rj, content_type="application/json"))
    pg.route("**/suggest", suggest)
    pg.add_init_script(HELP + f"try{{localStorage.setItem('forever-theme','{theme}')}}catch(e){{}}")
    pg.goto("https://margintools.app/raid", wait_until="domcontentloaded")
    say_yes(pg)
    ready = lambda: pg.wait_for_function("() => T.all('li').length > 3", timeout=20000)
    ready()
    pg.wait_for_timeout(500)
    names = lambda: pg.evaluate("T.all('li:not(.out) b').map(x => x.textContent)")
    n = lambda name: pg.evaluate("x => T.n(x)", name)
    title = lambda: pg.evaluate("T.q('.k-bag h2').textContent")
    night = lambda: pg.evaluate("T.q('.k-night').textContent")

    def hours(v):
        pg.evaluate("v => { const i = T.q('.k-hrs input'); i.value = v; i.dispatchEvent(new Event('input')); i.dispatchEvent(new Event('change')); }", str(v))
        pg.wait_for_timeout(60)
        return pg.evaluate("T.q('.k-hrs b').textContent")

    def spec(c, s):
        pg.evaluate("c => T.all('.k-cls button').find(b => b.dataset.k === c).click()", c)
        pg.evaluate("s => { const b = T.all('.k-spec button').find(b => b.dataset.k === s); if (b) b.click(); }", s)
        pg.wait_for_timeout(50)

    def change(name):   # opens "how many, which rank, or not at all": beside the bag, or the phone's sheet
        pg.evaluate("x => T.row(x).querySelector('.k-ed').click()", name)
        pg.wait_for_timeout(450 if phone else 60)
        return pg.locator(".k-sh-b" if phone else ".k-raid .k-eff")
    settle = lambda: pg.wait_for_timeout(600 if phone else 300)

    # every spec: its own items, right numbers, no broken words
    bad = []
    for sp in RJ["specs"]:
        spec(sp["class"], sp["spec"])
        t, got = title(), names()
        want = [RJ["items"][str(x[0])][0] for x in sp["items"]]
        if sp["class"] not in t or (sp["spec"] != sp["class"] and sp["spec"] not in t): bad.append((sp["class"], sp["spec"], t))
        pg.wait_for_timeout(260)
        if sorted(names()) != sorted(want): bad.append((sp["spec"], len(got), len(want)))
        if re.search(r"undefined|NaN|null|\[object|Use:", pg.evaluate("document.querySelector(':not(.k-warm) > .k-raid').innerText")): bad.append((sp["spec"], "bad words"))
    ok(f"all {len(RJ['specs'])} specs", not bad, bad[:4])

    spec("Warrior", "Fury"); hours(4)
    pg.wait_for_timeout(300)
    ok("4 hours: 2 flasks, 16 stones, 6 rage potions", [n("Flask of the Titans"), n("Elemental Sharpening Stone"), n("Mighty Rage Potion")] == [2, 16, 6],
       [n("Flask of the Titans"), n("Elemental Sharpening Stone"), n("Mighty Rage Potion")])
    ok("says so", hours(4) == "4 hours" and hours(1) == "1 hour" and hours(0.5) == "half an hour" and hours(3.5) == "3½ hours")
    hours(12)
    ok("12 hours: 6 flasks, 18 rage potions", [n("Flask of the Titans"), n("Mighty Rage Potion")] == [6, 18], [n("Flask of the Titans"), n("Mighty Rage Potion")])
    seen = {hours(v) and night() for v in (2, 5, 9)}
    ok("the cost follows the length", len(seen) == 3, seen)
    hours(4)
    # how many, kept for this spec
    was = night()
    box = change("Distilled Firewater")
    k = n("Distilled Firewater")
    box.locator(".k-step button").nth(1).click(); box.locator(".k-step button").nth(1).click()
    ok("two more of one", box.locator(".k-step b").inner_text() == str(k + 2), box.locator(".k-step b").inner_text())
    box.locator(".ok").click(); settle()
    ok("the row and the night's cost follow", n("Distilled Firewater") == k + 2 and night() != was, (n("Distilled Firewater"), night(), was))
    hours(6)
    ok("a count you set stays when the length changes", n("Distilled Firewater") == k + 2)
    hours(4)
    # a lower rank instead
    box = change("Elixir of the Grizzly")
    alt = box.locator(".k-alt b").all_inner_texts()
    ok("lower ranks, the best first", [a for a in alt if a.startswith("Elixir of")][:2] == ["Elixir of Greater Strength", "Elixir of Strength"], alt)
    box.locator(".k-alt", has_text="Elixir of Greater Strength").click(); settle()
    ok("it takes its place, and says so", "Elixir of Greater Strength" in names() and "Elixir of the Grizzly" not in names()
       and "Instead of Elixir of the Grizzly" in pg.evaluate("T.row('Elixir of Greater Strength').innerText"), names())
    change("Elixir of Greater Strength").locator(".k-alt", has_text="Elixir of the Grizzly").click(); settle()
    ok("and back", "Elixir of the Grizzly" in names())
    # left out, and the usual list again
    change("Smoked Desert Dumplings").locator(".out").click(); settle()
    ok("left out", "Smoked Desert Dumplings" not in names() and "1 item left out" in pg.evaluate("T.q('.k-rnote').textContent"), pg.evaluate("T.q('.k-rnote').textContent"))
    pg.evaluate("T.q('.k-rnote .reset').click()"); pg.wait_for_timeout(300)
    ok("Back to the usual list", "Smoked Desert Dumplings" in names() and n("Distilled Firewater") == k, names())
    # a consumable of your own
    inp = pg.locator(".k-raid .k-radd .k-in")
    inp.fill("superior mana"); pg.wait_for_timeout(120)
    ok("found by name, with its price", "Superior Mana Potion" in pg.evaluate("T.q('.k-sug').innerText"))
    inp.press("Enter"); pg.wait_for_timeout(300)
    ok("Enter adds it, once", names().count("Superior Mana Potion") == 1, names())
    inp.fill("superior mana"); pg.wait_for_timeout(120)
    ok("one that's on the list isn't offered again", "Superior Mana Potion" not in pg.evaluate("T.q('.k-sug').innerText"))
    inp.fill("")
    # the bag
    pg.evaluate("T.row('Flask of the Titans').querySelector('.k-row').click()"); pg.wait_for_timeout(700)
    total = len(names())
    ok("packed: the bag says so", f"1 of {total}" in title() and pg.evaluate("T.row('Flask of the Titans').querySelector('.k-row').getAttribute('aria-pressed')") == "true", title())
    before = int(pg.locator("#listCount").inner_text() or 0)
    want = int(re.search(r"\d+", pg.evaluate("T.q('.add').textContent")).group())
    pg.evaluate("T.q('.add').click()"); pg.wait_for_timeout(200)
    ok("the rest go on the shopping list", int(pg.locator("#listCount").inner_text() or 0) - before == want and want in (total - 1, total - 2), (before, pg.locator("#listCount").inner_text(), want))
    for x in names():
        if pg.evaluate("x => T.row(x).querySelector('.k-row').getAttribute('aria-pressed')", x) != "true": pg.evaluate("x => T.row(x).querySelector('.k-row').click()", x)
    pg.wait_for_timeout(900)
    ok("everything packed", "Ready for raid night" in pg.evaluate("T.q('.k-bag').innerText") and pg.evaluate("!T.q('.add')"), pg.evaluate("T.q('.k-bag').innerText")[:200])
    pg.evaluate("T.q('.empty').click()"); pg.wait_for_timeout(200)
    ok("and emptied again", f"0 of {total}" in title(), title())
    # one you can only farm
    spec("Warlock", "Affliction"); pg.wait_for_timeout(300)
    change("Dark Rune").locator(".k-alt", has_text="Demonic Rune").click(); settle()
    ok("a farmed one: can't be traded, and isn't on the shopping list button", "can't be traded" in pg.evaluate("T.row('Demonic Rune').innerText")
       and str(len(names()) - 1) in pg.evaluate("T.q('.add').textContent"), pg.evaluate("T.q('.add').textContent"))
    ok("nothing wider than the screen", pg.evaluate("document.documentElement.scrollWidth") <= w + 1)
    # is something missing?
    spec("Priest", "Holy")
    pg.evaluate("T.q('.k-miss').click()"); pg.wait_for_timeout(100)
    form = pg.locator(".k-raid .k-mf")
    say = lambda: form.locator("[role=status]").inner_text()
    send = form.locator("button[type=submit]")
    send.click(); pg.wait_for_timeout(80)
    ok("no item: asks which", "Which item" in say(), say())
    form.locator("input[name=item]").fill("Juju Power")
    for m, words in (("429", "plenty"), ("500", "didn't send"), ("fail", "didn't send")):
        mode[0] = m; send.click(); pg.wait_for_timeout(250)
        ok(f"server {m}: says so, the button works again", words in say() and send.is_enabled(), say())
    mode[0] = "ok"; send.click(); pg.wait_for_timeout(300)
    last = json.loads(sent[-1]) if sent else {}
    ok("sent, with its spec", last.get("item") == "Juju Power" and last.get("spec") == "Holy Priest", last)
    ok("thanks, and an empty form", pg.locator(".rc-thx").count() == 1 and form.locator("input[name=item]").input_value() == "")
    pg.keyboard.press("Escape"); pg.wait_for_timeout(400)
    ok("Esc closes the thanks", pg.locator(".rc-thx").count() == 0)
    # all of it is still there next time
    spec("Druid", "Guardian"); hours(5)
    pg.reload(); ready(); pg.wait_for_timeout(500)
    ok("spec and length are kept", "Guardian Druid" in title() and pg.evaluate("T.q('.k-hrs b').textContent") == "5 hours", title())
    pg.goto("https://margintools.app/#t=cons", wait_until="domcontentloaded"); pg.reload(); ready()
    ok("an old link opens Raid", pg.evaluate("MarginLook.page") == "raid" and pg.evaluate("location.pathname").endswith("/raid"), pg.evaluate("location.pathname"))
    ok("no script errors", not errs, errs[:3])
    b.close()


with sync_playwright() as pw:
    for w, h, theme, label in ((1280, 900, "dark", "desk"), (390, 844, "dark", "phone"), (1280, 900, "light", "light"), (1280, 900, "dark", "desk-rm")):
        if not sys.argv[1:] or label in sys.argv[1:]: run(pw, w, h, theme, label)
R.done()
