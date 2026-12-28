"""Full clears keeps your picks (12/22/2026; the new page 12/28/2026): how long you have, how you split and your level stay
as you left them on every visit. The first time: the usual group (a 5-man) and your level from the last sync, else
Plan's. Plan's "On my own" doesn't set the split. A new level from a sync replaces the old one, the same level leaves
what you picked."""
import json
from playwright.sync_api import sync_playwright
from common import serve_site, Results

R = Results("dungeon picks"); ok = R.ok
URL = "https://margintools.app/dungeons"
PICKS = "['.k-time', '.k-spl', '.k-lvl'].map(s => document.querySelector('.k-dun ' + s + ' button.on').textContent)"
SOLO = {"skills": {"Tailoring": 300}, "level": 53, "group": "solo", "set": 1}


def ready(pg):
    pg.wait_for_function("() => { const a = document.querySelector('.k-dun .k-ans'); return a && a.textContent.length > 20; }", timeout=30000)
    pg.wait_for_timeout(300)
    return pg.evaluate(PICKS)


def start(pg, plan=None, settings=None):
    pg.goto(URL, wait_until="domcontentloaded"); ready(pg)
    pg.evaluate("([p, s]) => { ['forever-settings', 'margin-look', 'margin-plan'].forEach(k => localStorage.removeItem(k)); if (p) localStorage.setItem('margin-plan', p); if (s) localStorage.setItem('forever-settings', s); }",
                [json.dumps(plan) if plan else None, json.dumps(settings) if settings else None])


def again(pg):
    pg.reload(wait_until="domcontentloaded")
    return ready(pg)


def pick(pg, where, text):
    pg.evaluate("([w, t]) => [...document.querySelectorAll('.k-dun ' + w + ' button')].find(b => b.textContent === t).click()", [where, text])
    pg.wait_for_timeout(300)


with sync_playwright() as p:
    b = p.chromium.launch()
    ctx = b.new_context(viewport={"width": 1280, "height": 900})
    pg = ctx.new_page(); errs = []
    pg.on("pageerror", lambda e: errs.append(str(e)))
    serve_site(pg)
    start(pg, SOLO)
    got = again(pg)
    ok("first time: the usual group though Plan says on your own, Plan's level", got == ["2 hours", "Usual group", "53"], got)
    pick(pg, ".k-time", "1 hour"); pick(pg, ".k-spl", "3 ways"); pick(pg, ".k-lvl", "40")
    got = again(pg)
    ok("your picks stay on the next visit", got == ["1 hour", "3 ways", "40"], got)
    start(pg, None, {"myLevel": 57})
    got = again(pg)
    ok("a synced level is used", got == ["2 hours", "Usual group", "57"], got)
    sync = "l => { MarginSync.rememberHouse(null, {Tailoring: 300}, 'MAGE', l); window.dispatchEvent(new CustomEvent('margin:synced')); }"
    pg.evaluate(sync, 58); pg.wait_for_timeout(900)
    got = pg.evaluate(PICKS)
    ok("a level-up comes in without a reload", got[2] == "58", got)
    pick(pg, ".k-lvl", "30")
    pg.evaluate(sync, 58); pg.wait_for_timeout(900)
    got = again(pg)
    ok("the same level synced again leaves what you picked", got[2] == "30", got)
    pg.evaluate(sync, 59); pg.wait_for_timeout(900)
    got = pg.evaluate(PICKS)
    ok("a new one replaces it", got[2] == "59", got)
    ok("Plan has it too", pg.evaluate("MarginApp.planPrefs().level") == 59, pg.evaluate("MarginApp.planPrefs()"))
    ok("no script errors", not errs, errs)
    ctx.close(); b.close()
R.done()
