"""Makes the textures of Margin's "Lit" look (Zach, 12/21/2026): light from the top on windows, tabs and buttons.
White or grey images, tinted in game by the theme's colours (MarginUI.paint, MarginUI.lit), with the same 6 px corner as
Media/Round6. Run from the repo root: python3 tools/lit_textures.py"""
from PIL import Image
M = "addon/MarginScanner/Media/"
fill, edge = (Image.open(M + n + ".tga").convert("RGBA").split()[3] for n in ("Round6", "RoundEdge6"))
lerp = lambda a, b, t: a + (b - a) * max(0, min(1, t))
def save(name, h, px, w=32):
    im = Image.new("RGBA", (w, h))
    for y in range(h):
        for x in range(w): im.putpixel((x, y), tuple(int(round(max(0, min(255, v)))) for v in px(x, y)))
    im.save(M + name + ".tga")
# where image row y lands (0 top to 1 bottom) on a 20 px button cut 8 / stretch / 8, and column x on a wide one
def down(y): return ((y + .5) if y < 8 else 8 + (y - 7.5) / 4 if y < 24 else 12 + y - 23.5) / 20
A = lambda m, x, y: m.getpixel((x, y))
# Calmer since the first Lit (Zach, 12/21/2026: "something is off"): a gentle fade, no shadow row.
FADE = {"Lit": (.88, .88, .885), "Gold": (.93, .893, .80), "Soft": (.94, .94, .94)}   # each colour at the bottom
def shade(kind, t): return tuple(255 * lerp(1, k, t) for k in FADE[kind])
# LitEdge: the lit line along a button's top, gone a few pixels down its sides
line = lambda x, y: A(edge, x, y) * lerp(1, 0, y / 7) if y < 8 else 0
save("LitEdge", 32, lambda x, y: (255, 255, 255, line(x, y)))
save("ArrowEdge", 32, lambda x, y: (255, 255, 255, line(min(x, 15), y)))
# the arrow's point: a 16 x 32 triangle, smoothed, drawn 8 px wide at the button's height
def point(x, y):
    n = 8
    return 255 * sum((x + (i + .5) / n) / 16 <= 1 - abs((y + (j + .5) / n) / 16 - 1) for i in range(n) for j in range(n)) / n / n
for kind, whole in (("Lit", "Lit"), ("Gold", "LitGold"), ("Soft", "LitSoft")):
    save(whole, 32, lambda x, y: (*shade(kind, down(y)), A(fill, x, y)))                 # rounded: tabs, chips, tags
    save("Arrow" + kind, 32, lambda x, y: (*shade(kind, down(y)), A(fill, min(x, 15), y)))   # a button's body: square at the right
    save("Tip" + kind, 32, lambda x, y: (*shade(kind, (y + .5) / 32), point(x, y)), 16)      # and its point
# windows, 64 rows cut 12 / stretch: a glow under the top edge, and the edge itself catching the light
corner = lambda m, x, y: A(m, x, min(y, 15))
save("WindowLit", 64, lambda x, y: (255, 255, 255, corner(fill, x, y) * lerp(1, 0, (y if y < 12 else 12 + (y - 12) * 40 / 51) / 52)))
save("WindowEdge", 64, lambda x, y: (255, 255, 255, corner(edge, x, y) * lerp(1, 0, (y if y < 12 else 12 + (y - 12) * 22 / 51) / 34)))
