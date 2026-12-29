"""A recipe picked in the search on top opens with its materials, also one with nothing to sell: enchants make no item, so the
Crafting page's list leaves them out and picking one did nothing (Zach, 12/28/2026)."""
import sys
from playwright.sync_api import sync_playwright
from common import *

R = Results("a recipe from the search")
DET = "() => { const d = [...document.querySelectorAll('.k-det')].filter(x => x.offsetParent && (!x.closest('.k-ly') || x.closest('.k-ly.on'))).pop(); return d ? d.innerText : ''; }"
ROWS = "() => [...document.querySelectorAll('.k-craft .k-ul li')].filter(l => +getComputedStyle(l).opacity > .5).sort((a, b) => a.getBoundingClientRect().top - b.getBoundingClientRect().top).map(l => l.innerText)"


def find(pg, q, name):
    pg.evaluate("document.activeElement && document.activeElement.blur()")
    pg.keyboard.press("/"); pg.wait_for_timeout(250)
    pg.fill("#siteSearch", q); pg.wait_for_timeout(500)
    pg.get_by_text(name, exact=True).last.click(); pg.wait_for_timeout(1200)


with sync_playwright() as p:
    b = p.chromium.launch()
    for w, h, phone in ((1280, 860, False), (390, 844, True)):
        c = b.new_context(viewport=dict(width=w, height=h), is_mobile=phone, has_touch=phone)
        serve_site(c)
        c.add_init_script("try { localStorage.setItem('margin-landed2', '1'); } catch (e) {}")
        pg = c.new_page(); errs = []
        pg.set_default_timeout(8000)
        pg.on("pageerror", lambda e: errs.append(str(e)))
        pg.goto("https://margintools.app/#s=crafting", wait_until="domcontentloaded")
        say_yes(pg); pg.wait_for_timeout(1500)
        at = "phone: " if phone else "desktop: "
        find(pg, "enchant boots", "Enchant Boots - Speed")
        d = pg.evaluate(DET)
        R.ok(at + "an enchant opens with its materials", d.startswith("Enchant Boots - Speed") and "Large Radiant Shard" in d and "Materials cost" in d, d[:200])
        R.ok(at + "and says there's nothing to sell", "makes no item" in d and "You keep" not in d and "You lose" not in d, d[:200])
        pg.locator("[data-craft]:visible").last.click(); pg.wait_for_timeout(300)
        R.ok(at + "it goes on the shopping list", "Enchanting:" in (pg.evaluate("localStorage.getItem('forever-list')") or ""))
        R.ok(at + "its row is in the list", pg.evaluate(ROWS)[0].startswith("Enchant Boots - Speed"), pg.evaluate(ROWS)[:2])
        if not phone:
            q = pg.locator(".k-craft .k-in")
            q.fill("enchant boots"); pg.wait_for_timeout(1300)
            r = pg.evaluate(ROWS)
            R.ok("typed on the page: enchants are found too", len(r) > 5 and all("Enchant Boots" in x for x in r), r[:3])
            q.fill(""); pg.wait_for_timeout(1300)
            r = pg.evaluate(ROWS)
            R.ok("cleared: the usual list, without them", r and not any("Enchant Boots" in x for x in r), r[:3])
            find(pg, "runecloth bag", "Runecloth Bag")
            d = pg.evaluate(DET)
            R.ok("one that sells opens with its profit", d.startswith("Runecloth Bag") and ("You keep" in d or "You lose" in d), d[:200])
        R.ok(at + "no errors", not errs, errs)
        c.close()
    b.close()
sys.exit(R.done())
