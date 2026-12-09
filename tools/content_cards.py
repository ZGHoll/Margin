"""Weekly content kit cards (9 Dec): week.json (tools/weekly_content.js) -> five 1080x1920 carousel images, in
Margin's navy and gold with its own fonts, for a TikTok photo post with a voiceover.

    python3 tools/content_cards.py <week.json> <out dir>

Content stays inside TikTok's safe area: clear of the caption at the bottom and the buttons down the right side.
"""
import json
import os
import sys
from datetime import datetime

from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
W, H = 1080, 1920
LEFT, RIGHT = 90, 900          # TikTok's buttons run down the right edge
TOP, BOTTOM = 230, 1480        # and its caption across the bottom
NAVY, BAND, LINE = (14, 21, 35), (23, 33, 58), (43, 58, 92)
GOLD, GOLD_HI, TEXT, GREY, GREEN = (214, 178, 106), (243, 220, 154), (235, 232, 223), (155, 162, 184), (107, 217, 120)
QUALITY = {0: (157, 157, 157), 1: TEXT, 2: (30, 255, 0), 3: (0, 112, 221), 4: (163, 53, 238), 5: (255, 128, 0)}


def font(kind, size):
    paths = {
        "title": [os.path.join(ROOT, "addon/MarginScanner/Fonts/Cinzel-Margin.ttf"), os.path.join(ROOT, "site/fonts/cinzel-margin.woff")],
        "text": ["/usr/share/fonts/truetype/inter/Inter-Regular.ttf", "/usr/share/fonts/opentype/inter/Inter-Regular.otf",
                 os.path.join(ROOT, "addon/MarginScanner/Fonts/Inter-Margin.ttf"), "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf"],
        "bold": ["/usr/share/fonts/truetype/inter/Inter-SemiBold.ttf", "/usr/share/fonts/opentype/inter/Inter-SemiBold.otf",
                 "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"],
    }[kind]
    for p in paths:
        if os.path.exists(p):
            return ImageFont.truetype(p, size)
    return ImageFont.load_default()


def coins(copper):
    copper = int(round(copper or 0))
    g, s = copper // 10000, (copper // 100) % 100
    if g >= 100:
        return f"{g:,}g"
    if g:
        return f"{g}g {s}s" if s else f"{g}g"
    return f"{s}s" if s else f"{copper % 100}c"


def name_font(draw, text, kind, size, width, smallest=36):
    """The biggest size (down to smallest) that fits the width."""
    while size > smallest and draw.textlength(text, font=font(kind, size)) > width:
        size -= 2
    return font(kind, size)


def fit(draw, text, fnt, width):
    """Shortened with ... to fit the width."""
    if draw.textlength(text, font=fnt) <= width:
        return text
    while text and draw.textlength(text + "...", font=fnt) > width:
        text = text[:-1]
    return text.rstrip() + "..."


def canvas(heading, when):
    img = Image.new("RGB", (W, H), NAVY)
    d = ImageDraw.Draw(img)
    # a soft band behind the heading, a hairline under it
    d.rectangle([0, TOP - 40, W, TOP + 110], fill=BAND)
    d.line([0, TOP + 110, W, TOP + 110], fill=LINE, width=2)
    logo = os.path.join(ROOT, "addon/MarginScanner/Media/Logo.tga")
    if os.path.exists(logo):
        lg = Image.open(logo).convert("RGBA").resize((64, 64), Image.LANCZOS)
        img.paste(lg, (LEFT, TOP - 8), lg)
    d.text((LEFT + 84, TOP + 35), heading, font=font("title", 52), fill=GOLD, anchor="lm")
    # footer, above TikTok's caption
    d.text((LEFT, BOTTOM - 40), f"margintools.app  ·  prices from {when}", font=font("text", 30), fill=GREY, anchor="lm")
    return img, d


def rows(d, items, y, render):
    for i, it in enumerate(items, 1):
        d.text((LEFT, y), str(i), font=font("title", 48), fill=GOLD, anchor="la")
        render(it, y)
        y += 190
        if i < len(items):
            d.line([LEFT, y - 40, RIGHT, y - 40], fill=LINE, width=2)
    return y


def build(week, out):
    os.makedirs(out, exist_ok=True)
    try:
        when = datetime.fromisoformat(str(week.get("updated", "")).replace("Z", "+00:00")).strftime("%m/%d/%Y")
    except ValueError:
        when = datetime.utcnow().strftime("%m/%d/%Y")
    house, faction = week.get("house") or "your auction house", week.get("faction") or ""
    files = []

    # 1 cover
    img, d = canvas("MARGIN", when)
    d.text((LEFT, 640), "THIS WEEK AT THE", font=font("title", 64), fill=GOLD_HI)
    hf = name_font(d, house.upper(), "title", 104, RIGHT - LEFT, 60)   # (clear of TikTok's buttons)
    d.text((LEFT, 730), fit(d, house.upper(), hf, RIGHT - LEFT), font=hf, fill=GOLD)
    if faction:
        d.text((LEFT, 880), faction, font=font("text", 48), fill=GREY)
    d.text((LEFT, 1040), "What to craft, what to flip,", font=font("text", 50), fill=TEXT)
    d.text((LEFT, 1110), "and where the gold is.", font=font("text", 50), fill=TEXT)
    files.append(save(img, out, 1))

    # 2 crafts
    if week.get("crafts"):
        img, d = canvas("TOP CRAFTS", when)
        d.text((LEFT, TOP + 150), "Ranked by the gold they actually sell for", font=font("text", 34), fill=GREY)
        def craft(c, y):
            name, profit, prof, skill, q = (c + [0, "", 0, 1])[:5]
            nf = name_font(d, name, "bold", 50, RIGHT - LEFT - 70)
            d.text((LEFT + 70, y), fit(d, name, nf, RIGHT - LEFT - 70), font=nf, fill=QUALITY.get(q, TEXT))
            money = f"+{coins(profit)} each"
            room = RIGHT - LEFT - 70 - d.textlength(money, font=font("bold", 42)) - 24
            d.text((LEFT + 70, y + 70), fit(d, f"{prof}" + (f" · skill {skill}" if skill else ""), font("text", 38), room), font=font("text", 38), fill=GREY)
            d.text((RIGHT, y + 70), money, font=font("bold", 42), fill=GREEN, anchor="ra")
        rows(d, week["crafts"][:5], TOP + 240, craft)
        files.append(save(img, out, 2))

    # 3 flips
    if week.get("flips"):
        img, d = canvas("FLIPS", when)
        d.text((LEFT, TOP + 150), "Buy under the normal price, relist at it", font=font("text", 34), fill=GREY)
        def flip(f, y):
            name, profit, below, q = (f + [0, 0, 1])[:4]
            nf = name_font(d, name, "bold", 50, RIGHT - LEFT - 70)
            d.text((LEFT + 70, y), fit(d, name, nf, RIGHT - LEFT - 70), font=nf, fill=QUALITY.get(q, TEXT))
            money = f"+{coins(profit)}"
            room = RIGHT - LEFT - 70 - d.textlength(money, font=font("bold", 42)) - 24
            d.text((LEFT + 70, y + 70), fit(d, f"{below}% under its normal price", font("text", 38), room), font=font("text", 38), fill=GREY)
            d.text((RIGHT, y + 70), money, font=font("bold", 42), fill=GREEN, anchor="ra")
        rows(d, week["flips"][:5], TOP + 240, flip)
        files.append(save(img, out, 3))

    # 4 dungeons and routes
    if week.get("dungeons") or week.get("routes"):
        img, d = canvas("FARMING", when)
        y = TOP + 190
        if week.get("dungeons"):
            d.text((LEFT, y), "Dungeons, gold per hour", font=font("text", 40), fill=GREY)
            y += 70
            for dn in week["dungeons"][:3]:
                name, gph, players, levels = (dn + [0, 0, ""])[:4]
                d.text((LEFT, y), fit(d, name, font("bold", 48), RIGHT - LEFT - 260), font=font("bold", 48), fill=TEXT)
                d.text((RIGHT, y), f"{coins(gph)}/hr", font=font("bold", 46), fill=GREEN, anchor="ra")
                d.text((LEFT, y + 58), (f"Levels {levels} · " if levels else "") + (f"{players} players" if players else ""), font=font("text", 34), fill=GREY)
                y += 120
            y += 20
        if week.get("routes"):
            d.line([LEFT, y, RIGHT, y], fill=LINE, width=2)
            y += 30
            d.text((LEFT, y), "Farm routes, gold per hour", font=font("text", 40), fill=GREY)
            y += 70
            for r in week["routes"][:3]:
                zone, prof, gph, skill = (r + ["", 0, 0])[:4]
                d.text((LEFT, y), fit(d, zone, font("bold", 48), RIGHT - LEFT - 260), font=font("bold", 48), fill=TEXT)
                d.text((RIGHT, y), f"{coins(gph)}/hr", font=font("bold", 46), fill=GREEN, anchor="ra")
                d.text((LEFT, y + 58), prof + (f" · skill {skill}" if skill else ""), font=font("text", 34), fill=GREY)
                y += 120
        files.append(save(img, out, 4))

    # 5 where to get it
    img, d = canvas("MARGIN", when)
    d.text((LEFT, 640), "Every price, every", font=font("text", 62), fill=TEXT)
    d.text((LEFT, 720), "auction house, hourly.", font=font("text", 62), fill=TEXT)
    d.text((LEFT, 900), "margintools.app", font=font("title", 86), fill=GOLD)
    d.text((LEFT, 1040), "Free. Plus the Margin Tools addon", font=font("text", 46), fill=GREY)
    d.text((LEFT, 1100), "on CurseForge.", font=font("text", 46), fill=GREY)
    files.append(save(img, out, 5))
    return files


def save(img, out, n):
    p = os.path.join(out, f"margin-week-{n}.png")
    img.save(p, optimize=True)
    return p


if __name__ == "__main__":
    if len(sys.argv) < 3:
        print(__doc__)
        sys.exit(1)
    with open(sys.argv[1], encoding="utf-8") as fh:
        wk = json.load(fh)
    for f in build(wk, sys.argv[2]):
        print(f)
