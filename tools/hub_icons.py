"""The 2.0 window's sidebar icons (addon/MarginScanner/Media/Nav*.tga, Check.tga): the site's own section icons, plus three for
"Yours" and Settings in the same line style. White on clear, so the addon colours them (grey, gold when picked).
Needs Playwright (as the browser tests do). Run from the repo root: python3 tools/hub_icons.py"""
import io, os, re
from PIL import Image
from playwright.sync_api import sync_playwright
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "addon", "MarginScanner", "Media")
SIZE = 64
with open(os.path.join(ROOT, "site", "index.html"), encoding="utf-8") as f:
    site = f.read()
icons = {}
for g in ("plan", "crafting", "gathering", "prices", "dungeons", "raid"):
    icons[g.capitalize()] = re.search(r'data-group="%s"[^>]*>(<svg.*?</svg>)' % g, site, re.S).group(1)
wrap = '<svg viewBox="0 0 32 32" fill="none" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round">%s</svg>'
icons["List"] = wrap % '<path d="M12 8h15M12 16h15M12 24h15"/><path d="M4 8l1.6 1.6L8.500 6.500M4 16l1.6 1.6 2.900-3.100M4 24l1.6 1.6 2.900-3.100"/>'
icons["Auctions"] = wrap % '<g transform="rotate(-40 13 12)"><rect x="8" y="7" width="11" height="9"/><path d="M6 5.5v12M21 5.500v12"/><path d="M13.500 16v13.500" stroke-width="2.800"/></g><path d="M4 28.500h11"/>'   # a gavel (Zach picked the outline, 12/22/2026)
icons["Gold"] = wrap % '<ellipse cx="16" cy="9" rx="10" ry="4"/><path d="M6 9v7c0 2.200 4.500 4 10 4s10-1.800 10-4V9"/><path d="M6 16v7c0 2.200 4.500 4 10 4s10-1.800 10-4v-7"/>'
icons["Check"] = '<svg viewBox="0 0 32 32" fill="none" stroke="currentColor" stroke-width="5" stroke-linecap="round" stroke-linejoin="round"><path d="M6 17l7 7L26 8"/></svg>'   # the Raid page's ticks
icons["Settings"] = wrap % '<path d="M4 9h13M25 9h3M4 23h3M15 23h13"/><circle cx="21" cy="9" r="3.600"/><circle cx="11" cy="23" r="3.600"/>'
with sync_playwright() as p:
    b = p.chromium.launch()
    q = b.new_page(viewport={"width": SIZE, "height": SIZE})
    for name, svg in icons.items():
        q.set_content('<style>*{margin:0}svg{display:block;width:%dpx;height:%dpx;color:#fff}</style>%s' % (SIZE, SIZE, svg))
        shot = Image.open(io.BytesIO(q.screenshot(omit_background=True))).convert("RGBA")
        white = Image.new("RGBA", shot.size, (255, 255, 255, 0))   # plain white under the soft edges: no dark rim
        white.putalpha(shot.getchannel("A"))
        white.save(os.path.join(OUT, ("%s.tga" if name == "Check" else "Nav%s.tga") % name))
    b.close()
print("icons:", ", ".join(sorted(icons)))
