"""Makes the textures of Margin's "Lit" look (Zach, 12/21/2026): light from the top on windows, tabs and buttons.
White or grey images, tinted in game by the theme's colours (MarginUI.paint, MarginUI.lit), with the same 6 px corner as
Media/Round6. Run from the repo root: python3 tools/lit_textures.py"""
from PIL import Image
M = "addon/MarginScanner/Media/"
fill, edge = (Image.open(M + n + ".tga").convert("RGBA").split()[3] for n in ("Round6", "RoundEdge6"))
lerp = lambda a, b, t: a + (b - a) * max(0, min(1, t))
def save(name, h, px):
    im = Image.new("RGBA", (32, h))
    for y in range(h):
        for x in range(32): im.putpixel((x, y), tuple(int(round(max(0, min(255, v)))) for v in px(x, y)))
    im.save(M + name + ".tga")
# where image row y lands (0 top to 1 bottom) on a 20 px button cut 8 / stretch / 8, and column x on a wide one
def down(y): return ((y + .5) if y < 8 else 8 + (y - 7.5) / 4 if y < 24 else 12 + y - 23.5) / 20
A = lambda m, x, y: m.getpixel((x, y))
# buttons: a little darker toward the bottom, with a dark last row as its shadow
def lit(x, y):
    v = 255 * lerp(1, .70, down(y)) * (.72 if y == 31 else 1)
    return v, v, v, A(fill, x, y)
save("Lit", 32, lit)
# the main button: the logo's gold, light at the top left to deep at the bottom right (LitSoft: the same for Graphite)
def across(x): return .04 * x / 8 if x < 8 else .04 + .92 * (x - 8) / 16 if x < 24 else .96 + .04 * (x - 24) / 7
def slope(x, y): return .7 * across(x) + .3 * down(y)
save("LitGold", 32, lambda x, y: (*(255 * lerp(1, k, slope(x, y)) * (.8 if y == 31 else 1) for k in (.85, .735, .54)), A(fill, x, y)))
save("LitSoft", 32, lambda x, y: (*(255 * lerp(1, .84, slope(x, y)) * (.8 if y == 31 else 1) for _ in range(3)), A(fill, x, y)))
# the lit line along a button's top, gone a few pixels down its sides
save("LitEdge", 32, lambda x, y: (255, 255, 255, A(edge, x, y) * lerp(1, 0, y / 7) if y < 8 else 0))
# windows, 64 rows cut 12 / stretch: a glow under the top edge, and the edge itself catching the light
corner = lambda m, x, y: A(m, x, min(y, 15))
save("WindowLit", 64, lambda x, y: (255, 255, 255, corner(fill, x, y) * lerp(1, 0, (y if y < 12 else 12 + (y - 12) * 40 / 51) / 52)))
save("WindowEdge", 64, lambda x, y: (255, 255, 255, corner(edge, x, y) * lerp(1, 0, (y if y < 12 else 12 + (y - 12) * 22 / 51) / 34)))
