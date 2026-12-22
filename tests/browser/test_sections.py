"""Every section, at phone (375 px) and desktop (1,280 px) width, dark and light (40 page loads), with this repo's code:
- no script errors
- nothing wider than the screen (no sideways scrolling)
- no NaN, undefined or Infinity on screen
- every table's number headings end where their numbers do (the 12/16 fix: the sort arrow sits on the left)
These are the weekly audit's page checks, so they run on every push instead of once a week."""
# parts: 375-dark 1280-dark 375-light 1280-light
import sys
from playwright.sync_api import sync_playwright
from common import serve_site, say_yes, SECTIONS, Results

R = Results("sections")

CHECK = r"""() => {
  const W = innerWidth, out = {};
  out.scrollW = document.documentElement.scrollWidth;
  const sec = document.querySelector('.section:not([hidden])') || document.body;
  out.bad = ((sec.innerText || '').match(/\b(NaN|undefined|Infinity)\b/g) || []).slice(0, 5);
  out.wide = [];
  sec.querySelectorAll('*').forEach(e => {
    const r = e.getBoundingClientRect();
    if (!r.width || e.closest('.tablewrap') || getComputedStyle(e).position === 'fixed') return;
    if (r.right > W + 1) out.wide.push(e.tagName + '.' + e.className + ' ' + Math.round(r.right));
  });
  out.wide = out.wide.slice(0, 3);
  // number headings vs their first number cell: where the text ends (a range ignores padding)
  out.misaligned = [];
  sec.querySelectorAll('table').forEach(t => {
    const ths = [...t.querySelectorAll('thead th')], tr = t.querySelector('tbody tr');
    if (!tr || tr.cells.length !== ths.length) return;
    ths.forEach((h, i) => {
      if (!h.classList.contains('num') || !h.getBoundingClientRect().width) return;
      const td = tr.cells[i]; if (!td.textContent.trim()) return;
      const a = document.createRange(); a.selectNodeContents(h);
      const b = document.createRange(); b.selectNodeContents(td);
      const d = a.getBoundingClientRect().right - b.getBoundingClientRect().right;
      if (Math.abs(d) > 4) out.misaligned.push(h.textContent.trim() + ' ' + Math.round(d) + 'px');
    });
  });
  return out;
}"""

with sync_playwright() as p:
    b = p.chromium.launch()
    for w, theme in [(375, "dark"), (1280, "dark"), (375, "light"), (1280, "light")]:
        if sys.argv[1:] and f"{w}-{theme}" not in sys.argv[1:]:
            continue
        ctx = b.new_context(viewport={"width": w, "height": 900}, is_mobile=(w < 500), has_touch=(w < 500))
        if theme == "light":
            ctx.add_init_script("try{localStorage.setItem('forever-theme','light')}catch(e){}")
        serve_site(ctx)
        for sec in SECTIONS:
            pg = ctx.new_page()
            errs = []
            pg.on("pageerror", lambda e: errs.append(str(e)[:150]))
            label = f"{sec} {w}px {theme}"
            pg.goto("https://margintools.app/" + sec, wait_until="networkidle", timeout=60000)
            say_yes(pg)
            pg.wait_for_timeout(500)
            r = pg.evaluate(CHECK)
            R.ok(f"{label}: no script errors", not errs, errs[:2])
            R.ok(f"{label}: no sideways scrolling", r["scrollW"] <= w + 1, (r["scrollW"], r["wide"]))
            R.ok(f"{label}: no NaN/undefined on screen", not r["bad"], r["bad"])
            R.ok(f"{label}: number headings line up", not r["misaligned"], r["misaligned"])
            # opening a row (a farm route, a dungeon) shows its details without a script error (12/18/2026: a route
            # click failed after dungeon pictures were added)
            if sec in ("routes", "dungeons") and w == 1280 and theme == "dark":
                sel = "#routesBody tr.route-row" if sec == "routes" else "#dungeonsBody tr.route-row"
                if pg.locator(sel).count():
                    pg.locator(sel).first.click()
                    pg.wait_for_timeout(300)
                    R.ok(f"{label}: opening a row works", pg.locator(sel.replace("tr.route-row", "tr.route-detail-row")).count() == 1 and not errs, errs[:2])
                else:
                    R.ok(f"{label}: has rows to open", False)
            if sec == "prices":   # 12/17/2026: Most traded rows carry the item's icon, and counts have commas
                pr = pg.evaluate("[document.querySelectorAll('#pTop .mkt-list .plan-pick').length, document.querySelectorAll('#pTop .mkt-list .plan-pick .ii').length, [...document.querySelectorAll('#pTop .plan-s')].map(x => x.textContent).find(t => /~[0-9]{4,}/.test(t)) || '']")
                R.ok(f"{label}: Most traded has icons", pr[0] > 0 and pr[1] == pr[0], pr)
                R.ok(f"{label}: sold-a-day counts with commas", not pr[2], pr[2])
            pg.close()
        ctx.close()
    b.close()
R.done()
