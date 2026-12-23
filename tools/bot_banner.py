#!/usr/bin/env python3
"""Draws the Discord bot's profile banner (design/bot-banner.png). Needs Playwright.

Discord shows it about 300 px wide, puts the profile picture over its lower left third and a round button over its top
right corner, so the words keep clear of both. Drawn at 1360x480, twice the size Discord asks for.
"""
from pathlib import Path
from playwright.sync_api import sync_playwright

ROOT = Path(__file__).resolve().parent.parent
FONT = lambda f: (ROOT / f).as_uri()
rings = "".join(f'<circle cx="254" cy="466" r="{r}" stroke-width="{w}"/>' for r, w in ((262, 20), (322, 16), (386, 12), (454, 9)))
row = lambda y, cls, cmd, text: f'<div class="row" style="top:{y}px"><b class="{cls}">{cmd}</b><span>{text}</span></div>'
HTML = f"""<style>
@font-face {{ font-family: C; src: url("{FONT('site/fonts/cinzel-margin.woff')}"); font-weight: 400 900 }}
@font-face {{ font-family: I; src: url("{FONT('addon/MarginScanner/Fonts/Inter-Margin.ttf')}"); font-weight: 400 900 }}
* {{ margin: 0; box-sizing: border-box }}
body {{ width: 1360px; height: 480px; background: #0e1220; position: relative; overflow: hidden; font-family: I }}
svg {{ position: absolute; inset: 0; -webkit-mask: linear-gradient(90deg, #000 300px, transparent 505px) }}
h1 {{ position: absolute; left: 516px; top: 34px; font: 700 124px/1 C; letter-spacing: 4px; text-transform: uppercase; color: #f0d48c }}
p {{ position: absolute; left: 520px; top: 168px; font-size: 40px; font-weight: 500; color: #aeb6cc }}
.row {{ position: absolute; left: 520px; display: flex; align-items: center; gap: 24px; height: 84px }}
b {{ width: 188px; height: 84px; display: flex; align-items: center; padding-left: 26px; font-size: 45px; font-weight: 700;
  clip-path: polygon(0 0, calc(100% - 28px) 0, 100% 50%, calc(100% - 28px) 100%, 0 100%) }}
.gold {{ background: #ecd08a; color: #14182a }} .navy {{ background: #2b3658; color: #f0d48c }}
span {{ font-size: 39px; font-weight: 600; color: #f3f1ea; white-space: nowrap }}
</style><svg width="1360" height="480" fill="none" stroke="#1b2238">{rings}</svg>
<h1>Margin</h1><p>Free tools for WoW: Forever</p>
{row(252, 'gold', '/price', "Any item, every auction house")}{row(354, 'navy', '/best', "Today's best ways to make gold")}"""

if __name__ == "__main__":
    page_file = ROOT / "design" / "bot-banner.html"
    page_file.write_text(HTML, encoding="utf-8")
    try:
        with sync_playwright() as p:
            b = p.chromium.launch()
            page = b.new_page(viewport={"width": 1360, "height": 480})
            page.goto(page_file.as_uri())
            page.evaluate("document.fonts.ready")
            page.wait_for_timeout(300)
            page.screenshot(path=str(ROOT / "design" / "bot-banner.png"))
            print("words end at", page.evaluate("[...document.querySelectorAll('h1,p,span')].map(e=>Math.round(e.getBoundingClientRect().right))"))
            b.close()
    finally:
        page_file.unlink()
