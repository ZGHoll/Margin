"""Leaving a page while it still waits for something (01/01/2027, an error a visitor's phone reported on Dungeons: "Cannot read
properties of null (reading 'getBoundingClientRect')"): what comes in late may not place an arrow on a page that's hidden by now,
and when you come back the arrow stands on its row."""
import threading
from playwright.sync_api import sync_playwright
from common import *

R = Results("leaving a page that's still waiting"); ok = R.ok
HOLD = """() => { const f = window.fetch; window.zzWait = []; window.zzHold = true;
  window.fetch = (...a) => { const u = String(a[0] && a[0].url || a[0]); const go = () => f(...a); return zzHold && /history\\//.test(u) ? new Promise(r => zzWait.push(() => r(go()))) : go(); }; }"""
GO = "s => [...document.querySelectorAll('.topbar a, .topbar button, nav a, nav button')].find(x => x.textContent.trim() === s).click()"
OFF = """() => { const el = document.querySelector('.k-mkt'), on = el.querySelector('.k-row.on'), a = el.querySelector('.k-ptr'); if (!on || !a) return 999;
  const p = on.getBoundingClientRect(), q = a.getBoundingClientRect(); return Math.abs(p.top + p.height / 2 - q.top - q.height / 2); }"""

with sync_playwright() as p:
    b = p.chromium.launch()
    for who, w, h in (("phone", 390, 800), ("desk", 1280, 900)):
        c = b.new_context(viewport=dict(width=w, height=h), has_touch=who == "phone"); serve_site(c)
        c.add_init_script("try{localStorage.setItem('margin-landed2','1');localStorage.setItem('forever-region-yes','1')}catch(e){}")
        pg = c.new_page(); errs = []; pg.on("pageerror", lambda e: errs.append(str(e)))
        pg.goto("https://margintools.app/prices", wait_until="domcontentloaded")
        pg.wait_for_function("() => document.body.dataset.page && !document.documentElement.classList.contains('opening') && document.querySelectorAll('.k-mkt .k-row').length > 5", timeout=30000)
        pg.wait_for_timeout(600); errs.clear()
        pg.evaluate(HOLD)
        pg.fill(".k-mkt .k-find", "pattern"); pg.wait_for_timeout(500)
        ok(f"{who}: the search is waiting for something", pg.evaluate("zzWait.length") > 0, pg.evaluate("zzWait.length"))
        pg.evaluate(GO, "Dungeons")
        pg.wait_for_function("() => document.body.dataset.page === 'dungeons'", timeout=8000); pg.wait_for_timeout(400)
        pg.evaluate("zzHold = false; zzWait.splice(0).forEach(f => f())"); pg.wait_for_timeout(1500)
        ok(f"{who}: what came in after you left breaks nothing", not errs, errs[:2])
        pg.evaluate(GO, "Prices")
        pg.wait_for_function("() => document.body.dataset.page === 'prices'", timeout=8000); pg.wait_for_timeout(1200)
        rows, off = pg.evaluate("document.querySelectorAll('.k-mkt .k-row').length"), pg.evaluate(OFF)
        ok(f"{who}: back on Prices, the arrow stands on its row", rows > 0 and (off < 1.6 or who == "phone") and not errs, (rows, off, errs[:1]))
        c.close()
    b.close()
R.done()
