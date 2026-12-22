"""Makes the textures of Margin's "Lit" look (Zach, 12/21/2026): light from the top on windows, and flat arrow buttons.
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
A = lambda m, x, y: m.getpixel((x, y))
# a button (flat since 12/21/2026): its body, square at the right, and its point, a 16 x 32 triangle, smoothed, drawn 8 px
# wide at the button's height. Tabs, chips and tags use Round6 itself.
def point(x, y):
    n = 8
    return 255 * sum((x + (i + .5) / n) / 16 <= 1 - abs((y + (j + .5) / n) / 16 - 1) for i in range(n) for j in range(n)) / n / n
save("ButtonBody", 32, lambda x, y: (255, 255, 255, A(fill, min(x, 15), y)))
save("ButtonTip", 32, lambda x, y: (255, 255, 255, point(x, y)), 16)
# a button behind another one (side by side): square at both ends, and the notch the other's point sits in
save("ButtonMid", 32, lambda x, y: (255, 255, 255, 255))
save("ButtonNotch", 32, lambda x, y: (255, 255, 255, 255 - point(x, y)), 16)
# windows, 64 rows cut 12 / stretch: a glow under the top edge, and the edge itself catching the light
corner = lambda m, x, y: A(m, x, min(y, 15))
save("WindowLit", 64, lambda x, y: (255, 255, 255, corner(fill, x, y) * lerp(1, 0, (y if y < 12 else 12 + (y - 12) * 40 / 51) / 52)))
save("WindowEdge", 64, lambda x, y: (255, 255, 255, corner(edge, x, y) * lerp(1, 0, (y if y < 12 else 12 + (y - 12) * 22 / 51) / 34)))
