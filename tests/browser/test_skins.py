"""Where to skin (12/29/2026): the Skins pick on Gathering's Routes, in Plan for a skinner, and in the search."""
from playwright.sync_api import sync_playwright
import json, re
from common import serve_site, say_yes, Results

R = Results("skins")
ok = R.ok
ROWS = r"[...document.querySelectorAll('%s .k-row')].filter(r => r.getClientRects().length).map(r => r.innerText.replace(/\n+/g, ' | '))"


def page(b, phone, store=None, theme="dark"):
    c = b.new_context(viewport={"width": 390, "height": 844} if phone else {"width": 1440, "height": 900}, is_mobile=phone, has_touch=phone, reduced_motion="reduce")
    c.add_init_script("try{const s=%s;for(const k in s)if(localStorage.getItem(k)===null)localStorage.setItem(k,s[k])}catch(e){}" % json.dumps({"forever-theme": theme, **(store or {})}))
    serve_site(c)
    pg = c.new_page()
    pg.set_default_timeout(9000)
    pg.errs = []
    pg.on("pageerror", lambda e: "wow.zamimg.com" in (e.stack or "") or pg.errs.append(str(e)[:160]))
    return pg


def opened(pg, path, at):
    pg.goto("https://margintools.app/" + path, wait_until="domcontentloaded")
    pg.wait_for_selector(at + " .k-row")
    say_yes(pg)
    pg.wait_for_timeout(500)


def rows(pg, at=".k-far"):
    return pg.evaluate(ROWS % at)


def skins(pg):
    pg.get_by_role("button", name="Skins", exact=True).first.click()
    pg.locator(".k-far .k-row", has_text=re.compile(r"level \d|Turtles|Scorpids|Boars")).first.wait_for()
    pg.wait_for_timeout(500)


def skill(pg, n):
    pg.evaluate("""n => { const g = document.querySelector('.k-far input[type=range]'); g.value = n; g.dispatchEvent(new Event('input', { bubbles: true })); g.dispatchEvent(new Event('change', { bubbles: true })); }""", n)
    pg.wait_for_timeout(700)


with sync_playwright() as p:
    b = p.chromium.launch()
    for phone, theme in ((False, "dark"), (True, "graphite")):
        L = f"{'phone' if phone else 'computer'} {theme}"
        pg = page(b, phone, theme=theme)
        opened(pg, "routes", ".k-far")
        herbs = rows(pg)
        skins(pg)
        got = rows(pg)
        ok(f"{L}: eight places, whole gold", len(got) == 8 and all(re.search(r"\| \d+g$|\| \d+$", r) or re.search(r"\d", r.split(" | ")[-1]) for r in got) and got != herbs, got)
        ok(f"{L}: a row says what lives there" + ("" if phone else " and its level"), all(re.search(r"[a-z]", r.split(" | ")[1]) and (phone or "level" in r) for r in got), got)
        gold = [int(re.match(r"\d+", r.split(" | ")[2])[0]) for r in got]
        ok(f"{L}: best first", gold == sorted(gold, reverse=True), gold)
        ok(f"{L}: fits", pg.evaluate("document.documentElement.scrollWidth") <= (391 if phone else 1441))
        if phone:
            pg.locator(".k-far .k-row").nth(1).click()
            pg.wait_for_timeout(700)
        what = pg.evaluate("[...document.querySelectorAll('.k-sheet, .k-far .k-ly.on')].filter(e => e.getClientRects().length).map(e => e.innerText).join(' ')")
        ok(f"{L}: what one gives, and what it drops itself", "One gives, on average" in what and "What it drops itself" in what and "Copy the route" in what and "Item " not in what, what[:300])
        ok(f"{L}: the route to paste", re.fullmatch(r"/margin route \d+-s\d{4}", pg.evaluate(r"[...document.querySelectorAll('[data-copy]')].map(e => e.dataset.copy).find(c => /-s\d{4}$/.test(c)) || ''")))
        if not phone:
            skill(pg, 100)
            low = rows(pg)
            skill(pg, 293)
            ok(f"{L}: 'opens every route' only when it does", "opens every route" not in pg.inner_text(".k-far .k-next"), pg.inner_text(".k-far .k-next"))
            skill(pg, 100)
            ok(f"{L}: with skill 100 only what it can skin, and what opens next", low and low != got and "at skill" in pg.inner_text(".k-far .k-next"), (low, pg.inner_text(".k-far .k-next")))
            skill(pg, 1)
            ok(f"{L}: a beginner has places too", len(rows(pg)) >= 1, rows(pg))
            pg.reload(wait_until="domcontentloaded")
            pg.wait_for_selector(".k-far .k-row")
            pg.wait_for_timeout(900)
            ok(f"{L}: Skins is still picked after a reload", "level" in rows(pg)[0] and pg.inner_text(".k-far .k-sk b") == "1", rows(pg)[:2])
        pg.keyboard.press("Escape")
        pg.wait_for_timeout(300)
        pg.get_by_role("button", name="Herbs", exact=True).first.click()
        pg.wait_for_timeout(700)
        ok(f"{L}: back to herbs", rows(pg) == herbs, rows(pg)[:2])
        ok(f"{L}: no script errors", not pg.errs, pg.errs)
        pg.context.close()

    # the search opens one, at a skill that can do it
    pg = page(b, False)
    opened(pg, "crafting", ".k-craft")
    pg.evaluate("document.querySelector('.ss-open').click()")
    pg.fill("#siteSearch", "winterspring skins")
    pg.wait_for_selector("#siteResults >> text=Winterspring skins")
    pg.keyboard.press("Enter")
    pg.wait_for_selector(".k-far .k-row")
    pg.wait_for_timeout(1200)
    ok("search: opens that place", "Winterspring" in pg.inner_text(".k-far .k-ly.on .k-cap h2") and "One gives" in pg.inner_text(".k-far .k-ly.on"), pg.inner_text(".k-far .k-ly.on")[:120])
    ok("search: no script errors", not pg.errs, pg.errs)
    pg.context.close()

    # Plan: only for someone with Skinning, beasts of about their level, two zones at most
    for have, level in (({"Skinning": 300}, 60), ({"Skinning": 300}, 30), ({"Herbalism": 300}, 60)):
        pg = page(b, False, {"margin-plan": json.dumps({"skills": have, "level": level, "group": "solo", "set": 1})})
        opened(pg, "plan", ".k-plan")
        pg.wait_for_timeout(900)
        r = [x for x in rows(pg, ".k-plan") if " skins |" in x]
        if "Skinning" in have:
            ok(f"Plan, Skinning at level {level}: one or two places, not the same zone twice", 1 <= len(r) <= 2 and len({x.split(" skins")[0] for x in r}) == len(r), r)
            pg.locator(".k-plan .k-row", has_text=" skins").first.click()
            pg.wait_for_timeout(600)
            cap = pg.inner_text(".k-plan .k-ly.on")
            top = int(re.search(r"level (?:\d+ to )?(\d+)", cap)[1])
            ok(f"Plan, level {level}: beasts within two levels", top <= level + 2, cap[:120])
        else:
            ok("Plan without Skinning: no hunting grounds", not r, r)
        ok(f"Plan {have} {level}: no script errors", not pg.errs, pg.errs)
        pg.context.close()

    # what one gives adds up to what the text says one is worth
    pg = page(b, False, {"margin-look": "{}"})
    opened(pg, "routes", ".k-far")
    skins(pg)
    off = []
    for i in range(pg.locator(".k-far .k-row").count()):
        pg.locator(".k-far .k-row").nth(i).hover()
        pg.wait_for_timeout(450)
        r = pg.evaluate(r"""() => { const l = document.querySelector('.k-far .k-ly.on'), c = e => [...e.querySelectorAll('*')].reduce((t, x) => t, 0), money = t => { const n = (t.match(/\d+/g) || []).map(Number); return n; };
          const cells = [...l.querySelectorAll('.k-tr .k-w')], sum = cells.reduce((t, e) => t + worth(e), 0), text = worth([...l.querySelectorAll('.k-cap > p:not(.k-one) .k-nb')].pop());
          function worth(e) { let v = 0; e.innerHTML.replace(/(\d+)<[^>]*class="[^"]*?\b([gsc])\b/g, (_, n, k) => { v += n * { g: 10000, s: 100, c: 1 }[k]; }); return v; }
          return { name: l.querySelector('h2').textContent, sum, text }; }""")
        if not r["text"] or abs(r["sum"] - r["text"]) > max(6, r["text"] * 0.01):
            off.append(r)
    ok("one gives: the rows add up to what one is worth", not off, off[:3])

    # another auction house whose sales come late: no wrong list in between, no other house's sales counted
    held = []
    pg.context.route("**/sales/1-114.json*", lambda r: held.append(r))
    key = pg.evaluate("MarginApp.key()")
    pg.evaluate("() => { const h = document.getElementById('house'); h.value = '114'; h.dispatchEvent(new Event('change', { bubbles: true })); }")
    pg.wait_for_timeout(2300)
    early = rows(pg)
    for r in held:
        r.fallback()
    pg.wait_for_timeout(2500)
    late = rows(pg)
    first = lambda x: int(re.match(r"\d+", x[0].split(" | ")[2])[0])
    ok("another house: never worth nothing while its sales are on the way", held and pg.evaluate("MarginApp.key()") != key and first(early) >= first(late) * 0.8, (early[:2], late[:2]))
    ok("another house: no script errors", not pg.errs, pg.errs)
    pg.context.close()

    # a slow file: the herbs don't stay under the Skins pick, and Plan doesn't wait for it
    for path, at in (("routes", ".k-far"), ("plan", ".k-plan")):
        pg = page(b, False, {"margin-plan": json.dumps({"skills": {"Skinning": 300, "Herbalism": 300}, "level": 60, "group": "solo", "set": 1})})
        late_file = []
        pg.context.route("**/skins.json*", lambda r: late_file.append(r))
        opened(pg, path, at)
        if path == "routes":
            pg.get_by_role("button", name="Skins", exact=True).first.click()
            pg.wait_for_timeout(700)
            ok("slow file: says it's getting them, no herbs under Skins", not rows(pg) and "Getting the places" in pg.inner_text(".k-far .k-next"), rows(pg)[:1])
        else:
            pg.wait_for_timeout(1500)
            ok("slow file: Plan is there without it", len(rows(pg, at)) >= 3, rows(pg, at))
        for r in late_file:
            r.fallback()
        pg.wait_for_timeout(1300)
        ok(f"slow file, {path}: there once it's in", any(" skins |" in x or "level" in x for x in rows(pg, at)), rows(pg, at)[:3])
        ok(f"slow file, {path}: no script errors", not pg.errs, pg.errs)
        pg.context.close()

    # the file doesn't come: it says so, and herbs still work
    pg = page(b, False)
    pg.context.route("**/skins.json*", lambda r: r.fulfill(status=404, body=""))
    opened(pg, "routes", ".k-far")
    pg.get_by_role("button", name="Skins", exact=True).first.click()
    pg.locator(".k-far .k-next", has_text="didn't load").wait_for()
    pg.get_by_role("button", name="Herbs", exact=True).first.click()
    pg.wait_for_timeout(700)
    ok("no file: herbs still there, no script errors", len(rows(pg)) >= 5 and not pg.errs, (rows(pg)[:1], pg.errs))
    b.close()
R.done()
