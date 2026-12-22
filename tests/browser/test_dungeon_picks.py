"""Dungeons keeps your picks (12/22/2026): the group you split with and your level stay as you left them on every visit
and between sections. The first time: the usual group (a 5-man) and your level from the last sync, else Plan's. Plan's
"Solo" no longer sets the split. A new level from a sync replaces the old one, the same level leaves what you typed."""
import json
from playwright.sync_api import sync_playwright
from common import serve_site, Results

R = Results("dungeon picks"); ok = R.ok
URL = "https://margintools.app/dungeons"
PICKS = "[document.getElementById('dSplit').value, document.getElementById('dLevel').value]"
SOLO = {"skills": {"Tailoring": 300}, "level": 53, "group": "solo"}


def start(pg, plan=None, settings=None):
    pg.goto(URL, wait_until="networkidle", timeout=60000)
    pg.evaluate("([p, s]) => { localStorage.removeItem('forever-settings'); if (p) localStorage.setItem('margin-plan', p); if (s) localStorage.setItem('forever-settings', s); }",
                [json.dumps(plan) if plan else None, json.dumps(settings) if settings else None])


def again(pg):
    pg.reload(wait_until="networkidle", timeout=60000)
    pg.wait_for_selector("#dungeonsBody table", timeout=30000)
    return pg.evaluate(PICKS)


with sync_playwright() as p:
    b = p.chromium.launch()
    ctx = b.new_context(viewport={"width": 1280, "height": 900})
    pg = ctx.new_page(); errs = []
    pg.on("pageerror", lambda e: errs.append(str(e)))
    serve_site(pg)
    start(pg, SOLO)
    got = again(pg)
    ok("first time: the usual group though Plan says solo, Plan's level", got == ["", "53"], got)
    pg.select_option("#dSplit", "3"); pg.fill("#dLevel", "48"); pg.wait_for_timeout(500)
    got = again(pg)
    ok("your picks stay on the next visit", got == ["3", "48"], got)
    pg.fill("#dLevel", ""); pg.wait_for_timeout(500)
    got = again(pg)
    ok("Any level stays too", got == ["3", ""], got)
    start(pg, SOLO, {"myLevel": 60, "dunLevel": "60", "dunSplit": "1"})
    got = again(pg)
    ok("a synced level is used, and solo stays when you picked it", got == ["1", "60"], got)
    # a sync while the page is open (what sync.js does: settings, then the event)
    pg.evaluate("() => { MarginSync.rememberHouse(null, {Tailoring: 300}, 'MAGE', 58); window.dispatchEvent(new CustomEvent('margin:synced')); }")
    pg.wait_for_timeout(800)
    got = pg.evaluate(PICKS)
    ok("a level-up comes in without a reload", got == ["1", "58"], got)
    ok("Plan has it too", pg.evaluate("JSON.parse(localStorage.getItem('margin-plan')).level") == 58)
    pg.fill("#dLevel", "40"); pg.wait_for_timeout(500)
    pg.evaluate("() => { MarginSync.rememberHouse(null, {Tailoring: 300}, 'MAGE', 58); window.dispatchEvent(new CustomEvent('margin:synced')); }")
    pg.wait_for_timeout(800)
    got = again(pg)
    ok("the same level synced again leaves what you typed", got == ["1", "40"], got)
    ok("no script errors", not errs, errs)
    ctx.close(); b.close()
R.done()
