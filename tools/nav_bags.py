"""The "Your bags" icon of the addon's sidebar (Media/NavBags.tga), drawn in the other icons' line: 64 px, white, round ends."""
from pathlib import Path

from PIL import Image, ImageDraw

S, W = 8, 4.3   # drawn 8 times as big, the line's width at 64 px
OUT = Path(__file__).resolve().parent.parent / "addon/MarginScanner/Media/NavBags.tga"


def main():
    im = Image.new("L", (64 * S, 64 * S), 0)
    d = ImageDraw.Draw(im)
    w = round(W * S)

    def line(pts):
        pts = [(x * S, y * S) for x, y in pts]
        d.line(pts, fill=255, width=w, joint="curve")
        for x, y in pts:
            d.ellipse((x - w / 2, y - w / 2, x + w / 2, y + w / 2), fill=255)

    d.rounded_rectangle((10 * S, 21 * S, 54 * S, 56 * S), radius=9 * S, outline=255, width=w)      # the bag
    d.arc((21 * S, 6 * S, 43 * S, 32 * S), 180, 360, fill=255, width=w)                              # its handle
    line([(12.3, 35), (26, 35)])                                                                     # the flap
    line([(38, 35), (51.7, 35)])
    d.rounded_rectangle((26 * S - w / 2, 30 * S, 38 * S + w / 2, 42 * S), radius=3 * S, outline=255, width=w)   # the clasp
    a = im.resize((64, 64), Image.LANCZOS)
    out = Image.merge("RGBA", [Image.new("L", (64, 64), 255)] * 3 + [a])
    out.save(OUT)


if __name__ == "__main__":
    main()
