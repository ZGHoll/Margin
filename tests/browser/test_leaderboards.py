"""Dungeon leaderboards (1.9): All dungeons shows each dungeon's record holders; picking one shows its three boards,
This week / All-time, medals, "A Margin player" for players who didn't opt in, and your own row from this device's
runs. Desktop and phone, dark and light, no script errors, no sideways scrolling."""
import json, time
from playwright.sync_api import sync_playwright
from common import serve_site, serve_c, say_yes, Results
R = Results("leaderboards")
ok = R.ok
now = int(time.time())
LB = {"updated": "x", "week": now - 86400, "next": now + 5 * 86400, "dungeons": {
    "Blackrock Spire: Lower": {"week": {
        "fast": [["Thornwick", "ROGUE", 5, "Gold Market", 1122, now - 3600], ["", "WARRIOR", 5, "Gold Market", 1231, now - 7200],
                 ["Velaine", "MAGE", 5, "Silver Market", 6960, now - 9000], ["", "PRIEST", 5, "Gold Market", 1450, 1800000123]],
        "gph": [["Velaine", "MAGE", 5, "Silver Market", 2120000, now - 9000]],
        "gold": [["", "WARRIOR", 5, "Gold Market", 880000, now - 7200]]},
        "all": {"fast": [["Thornwick", "ROGUE", 5, "Gold Market", 1100, now - 900000]], "gph": [], "gold": []}}}}
with sync_playwright() as p:
    b = p.chromium.launch()
    for w, theme in [(1280, "dark"), (375, "dark"), (1280, "light")]:
        label = f"{w}px {theme}"
        ctx = b.new_context(viewport={"width": w, "height": 900}, is_mobile=(w < 500), has_touch=(w < 500))
        ctx.add_init_script("try{localStorage.setItem('margin-myruns', JSON.stringify([1800000123]))%s}catch(e){}" %
                            (";localStorage.setItem('forever-theme','light')" if theme == "light" else ""))
        serve_site(ctx)
        serve_c(ctx)
        ctx.route("**/leaderboards.json*", lambda r: r.fulfill(body=json.dumps(LB), content_type="application/json"))
        pg = ctx.new_page()
        errs = []
        pg.on("pageerror", lambda e: errs.append(str(e)[:150]))
        pg.goto("https://margintools.app/dungeons", wait_until="networkidle", timeout=60000)
        say_yes(pg)
        pg.locator('.sec.dtab[data-dtab="boards"]').click()
        pg.wait_for_selector("#boardsBody .lb-bar", timeout=15000)
        ok(f"{label}: Leaderboards tab opens on All dungeons", pg.locator("#boardsBody select.lb-pick").input_value() == "")
        txt = pg.locator("#boardsBody").inner_text()
        ok(f"{label}: record holders", "Thornwick" in txt and "18:42" in txt and "Velaine" in txt, txt[:300])
        if w > 500: ok(f"{label}: a player who didn't opt in", "A Margin player" in txt)   # (phones hide the third column)
        ok(f"{label}: dungeons without clears say so", "No full clears yet this week" in txt)
        ok(f"{label}: reset countdown", "Resets Tuesday" in txt and "5 days left" in txt, txt[:200])
        pg.locator("#boardsBody tr.route-row", has_text="Blackrock Spire: Lower").click()   # rows follow live dungeon values
        pg.wait_for_selector("#boardsBody .lb-tabs", timeout=5000)
        ok(f"{label}: a dungeon's board", pg.locator("#boardsBody select.lb-pick").input_value() == "Blackrock Spire: Lower")
        ok(f"{label}: over an hour reads h:mm:ss", "1:56:00" in pg.locator("#boardsBody").inner_text() and "116:00" not in pg.locator("#boardsBody").inner_text())
        ok(f"{label}: medals for the top three", pg.locator("#boardsBody .lb-medal").count() == 3)
        ok(f"{label}: your own row", pg.locator("#boardsBody tr.lb-me").count() == 1 and "You" in pg.locator("#boardsBody tr.lb-me").inner_text())
        pg.locator(".lb-tab", has_text="Gold per hour").click()
        ok(f"{label}: gold per hour tab", "212" in pg.locator("#boardsBody").inner_text())
        pg.locator(".seg-b", has_text="All-time").click()
        pg.locator(".lb-tab", has_text="Fastest clear").click()
        ok(f"{label}: all-time board", "18:20" in pg.locator("#boardsBody").inner_text())
        pg.locator(".lb-tab", has_text="Gold in one run").click()
        ok(f"{label}: empty board says so", "No full clears of Blackrock Spire: Lower recorded yet" in pg.locator("#boardsBody").inner_text())
        # 12/20/2026: a reload went back to Full clears, and a picked dungeon had no way back to all of them
        ok(f"{label}: the address keeps the board", "d=boards" in pg.url and "b=Blackrock" in pg.url, pg.url)
        pg.reload(wait_until="networkidle")
        pg.wait_for_selector("#boardsBody .lb-tabs", timeout=15000)
        ok(f"{label}: a reload comes back to the same board", pg.locator("#dBoards").is_visible()
           and pg.locator("#boardsBody select.lb-pick").input_value() == "Blackrock Spire: Lower")
        pg.locator("#boardsBody .lb-back").click()
        pg.wait_for_selector("#boardsBody tr.route-row", timeout=5000)
        ok(f"{label}: < All dungeons goes back", pg.locator("#boardsBody select.lb-pick").input_value() == ""
           and pg.locator("#boardsBody .lb-back").count() == 0 and "b=" not in pg.url, pg.url)
        pg.locator("#boardsBody tr.route-row", has_text="Blackrock Spire: Lower").click()
        pg.wait_for_selector("#boardsBody .lb-tabs", timeout=5000)
        sw = pg.evaluate("document.documentElement.scrollWidth")
        ok(f"{label}: no sideways scrolling", sw <= w + 1, sw)
        ok(f"{label}: no script errors", not errs, errs[:2])
        if w == 1280 and theme == "dark":
            pg.locator(".seg-b", has_text="This week").click()
            pg.locator(".lb-tab", has_text="Fastest clear").click()
            pg.wait_for_timeout(200)
            pg.locator("#dBoards").screenshot(path="/tmp/lb-shot.png")
            pg.screenshot(path=__import__("os").environ.get("LB_SHOT", "/tmp/lb-page.png"))
        ctx.close()
    b.close()
R.done()
