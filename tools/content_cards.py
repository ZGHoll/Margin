"""Weekly content kit cards (9 Dec): week.json (tools/weekly_content.js) -> five 1080x1920 carousel images, in
Margin's navy and gold with its own fonts, for a TikTok photo post with a voiceover.

    python3 tools/content_cards.py <week.json> <out dir>

Content stays inside TikTok's safe area: clear of the caption at the bottom and the buttons down the right side.
"""
import json
import os
import sys
from datetime import datetime

try:
    import numpy as np
except ImportError:   # the cards still build, with a plain blend
    np = None
from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
W, H = 1080, 1920
# Safe area (17 Dec): a tall phone crops about 95 px off each side of a 9:16 video, and TikTok's buttons cover
# about x 875-970, so content stays between 130 and 870.
LEFT, RIGHT = 130, 870
TOP, BOTTOM = 230, 1480        # and its caption across the bottom
NAVY, BAND, LINE = (14, 21, 35), (23, 33, 58), (43, 58, 92)
GOLD, GOLD_HI, TEXT, GREY, GREEN = (224, 184, 102), (247, 224, 160), (240, 237, 228), (160, 168, 192), (112, 226, 126)
GLOW = (34, 52, 92)           # the soft light behind the content
PILL_GREEN = (24, 58, 40)     # behind a profit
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


def smooth_blend(img, colour, mask):
    """Blend colour over img through mask in floating point, then dither: a plain 8-bit blend of two close
    navies leaves visible steps (banding) across a wide soft glow."""
    if np is None:
        return Image.composite(Image.new("RGB", img.size, colour), img, mask)
    base = np.asarray(img, dtype=np.float32)
    # the mask's own 8-bit steps are smoothed by a second, small blur in float
    a = np.asarray(mask.filter(ImageFilter.GaussianBlur(4)), dtype=np.float32)[..., None] / 255.0
    out = base * (1 - a) + np.array(colour, dtype=np.float32) * a
    rng = np.random.default_rng(7)   # same noise every week: files only change when the content does
    out += rng.random(out.shape[:2], dtype=np.float32)[..., None] + rng.random(out.shape[:2], dtype=np.float32)[..., None] - 1.0
    return Image.fromarray(np.clip(np.rint(out), 0, 255).astype(np.uint8), "RGB")


def canvas(heading, when, credit=None):
    img = Image.new("RGB", (W, H), NAVY)
    # a soft glow behind the content (the eye goes there first), faded out well before the edges
    glow = Image.new("L", (W, H), 0)
    ImageDraw.Draw(glow).ellipse([LEFT - 120, TOP + 120, RIGHT + 40, TOP + 1000], fill=150)
    glow = glow.filter(ImageFilter.GaussianBlur(170))
    img = smooth_blend(img, GLOW, glow)
    d = ImageDraw.Draw(img)
    # the heading band: a gold accent on its left edge, a hairline under it
    d.rectangle([0, TOP - 40, W, TOP + 110], fill=BAND)
    d.rectangle([0, TOP - 40, 10, TOP + 110], fill=GOLD)
    d.line([0, TOP + 110, W, TOP + 110], fill=LINE, width=2)
    logo = os.path.join(ROOT, "addon/MarginScanner/Media/Logo.tga")
    if os.path.exists(logo):
        lg = Image.open(logo).convert("RGBA").resize((68, 68), Image.LANCZOS)
        img.paste(lg, (LEFT, TOP - 1), lg)
    d.text((LEFT + 88, TOP + 35), heading, font=font("title", 56), fill=GOLD, anchor="lm")
    if credit:
        end = LEFT + 88 + d.textlength(heading, font=font("title", 56))
        d.text((end + 22, TOP + 40), credit, font=font("text", 32), fill=GREY, anchor="lm")
    # footer, above TikTok's caption
    d.text((LEFT, BOTTOM - 40), f"margintools.app  \u00b7  prices from {when}", font=font("text", 30), fill=GREY, anchor="lm")
    return img, d


def badge(d, x, y, n):
    """A gold circle with the rank in navy."""
    d.ellipse([x, y + 2, x + 52, y + 54], fill=GOLD)
    d.text((x + 26, y + 28), str(n), font=font("bold", 32), fill=NAVY, anchor="mm")


def money(d, x_right, y, text, size=42):
    """A profit: green text on a dark green pill, right-aligned at x_right. Returns its width."""
    f = font("bold", size)
    w = d.textlength(text, font=f)
    d.rounded_rectangle([x_right - w - 36, y - 8, x_right, y + size + 12], radius=(size + 20) // 2, fill=PILL_GREEN)
    d.text((x_right - 18, y), text, font=f, fill=GREEN, anchor="ra")
    return w + 36


def rows(d, items, y, render):
    for i, it in enumerate(items, 1):
        badge(d, LEFT - 6, y, i)
        render(it, y)
        y += 190
        if i < len(items):
            d.line([LEFT, y - 36, RIGHT, y - 36], fill=LINE, width=2)
    return y


def build(week, out, credit="by Suln"):
    os.makedirs(out, exist_ok=True)
    try:
        when = datetime.fromisoformat(str(week.get("updated", "")).replace("Z", "+00:00")).strftime("%m/%d/%Y")
    except ValueError:
        when = datetime.utcnow().strftime("%m/%d/%Y")
    house, faction = week.get("house") or "your auction house", week.get("faction") or ""
    files = []
    NAME_W = RIGHT - LEFT - 76   # names start right of the rank badge

    # 1 cover: the house, and the week's headline number big (what the voiceover opens on)
    img, d = canvas("MARGIN", when, credit)
    # Not "Gold Market" in promo: outside Margin it reads as "the market for gold". Markets are named busiest
    # first, so say which one it is in plain words.
    rank = {"gold": "BUSIEST", "silver": "2ND BUSIEST", "copper": "3RD BUSIEST", "iron": "4TH BUSIEST"}
    which = rank.get(house.split()[0].lower()) if house.lower().endswith(" market") else None
    if which:
        d.text((LEFT, 470), "THIS WEEK AT WOW: FOREVER'S", font=name_font(d, "THIS WEEK AT WOW: FOREVER'S", "title", 52, RIGHT - LEFT), fill=GOLD_HI)
        lines = [which, "AUCTION HOUSE"]
    else:
        d.text((LEFT, 470), "THIS WEEK AT", font=font("title", 52), fill=GOLD_HI)
        lines = [house.upper()]
    hf = min((name_font(d, t, "title", 100, RIGHT - LEFT, 60) for t in lines), key=lambda f: f.size)   # (clear of TikTok's buttons)
    for i, t in enumerate(lines):
        d.text((LEFT, 540 + i * 108), fit(d, t, hf, RIGHT - LEFT), font=hf, fill=GOLD)
    if faction:
        d.text((LEFT, 540 + len(lines) * 108 + 14), f"{faction} side", font=font("text", 40), fill=GREY)
    top = max(week.get("crafts") or [[None, 0]], key=lambda c: c[1] or 0)
    if top and top[0]:
        d.text((LEFT, 860), "Top craft profit right now", font=font("text", 40), fill=GREY)
        g = int(round((top[1] or 0) / 10000))
        big = f"+{g:,}g" if g >= 1 else f"+{coins(top[1])}"   # whole gold: read at a glance
        d.text((LEFT, 920), big, font=font("bold", 150), fill=GREEN)
        nf = name_font(d, top[0], "bold", 50, RIGHT - LEFT)
        d.text((LEFT, 1110), fit(d, top[0], nf, RIGHT - LEFT), font=nf, fill=TEXT)
        d.text((LEFT, 1180), "per craft", font=font("text", 40), fill=GREY)
    else:
        d.text((LEFT, 900), "What to craft, what to flip,", font=font("text", 50), fill=TEXT)
        d.text((LEFT, 970), "and where the gold is.", font=font("text", 50), fill=TEXT)
    files.append(save(img, out, 1))

    # 2 crafts
    if week.get("crafts"):
        img, d = canvas("TOP CRAFTS", when)
        d.text((LEFT, TOP + 150), "Profit per craft at today's prices", font=font("text", 34), fill=GREY)
        def craft(c, y):
            c = list(c) + [0, "", 0, 1, None][len(c) - 1:] if len(c) < 6 else list(c)
            name, profit, prof, skill, q, per_day = c[:6]
            nf = name_font(d, name, "bold", 52, NAME_W)
            d.text((LEFT + 76, y), fit(d, name, nf, NAME_W), font=nf, fill=QUALITY.get(q, TEXT))
            w = money(d, RIGHT, y + 70, f"+{coins(profit)} each", 40)
            room = NAME_W - w - 20
            # how many sell a day explains the order (a dearer craft that rarely sells ranks lower)
            # (no "~N a day": the daily sales counts are being corrected, 12/09/2026)
            extra = f"skill {skill}" if skill else ""
            sub = prof + (f" \u00b7 {extra}" if extra else "")
            sf = name_font(d, sub, "text", 36, room, 32)
            if d.textlength(sub, font=sf) > room:
                sub, sf = prof, font("text", 36)   # no room for both: the profession says more
            d.text((LEFT + 76, y + 74), fit(d, sub, sf, room), font=sf, fill=GREY)

        rows(d, week["crafts"][:5], TOP + 240, craft)
        files.append(save(img, out, 2))

    # 3 flips
    if week.get("flips"):
        img, d = canvas("FLIPS", when)
        d.text((LEFT, TOP + 150), "Buy them cheap, resell at the usual price", font=font("text", 34), fill=GREY)
        def flip(f, y):
            name, profit, below, q, qty = (list(f) + [0, 0, 1, 1])[:5]
            nf = name_font(d, name, "bold", 52, NAME_W)
            d.text((LEFT + 76, y), fit(d, name, nf, NAME_W), font=nf, fill=QUALITY.get(q, TEXT))
            # The profit is for buying every cheap one, so say how many (12/14/2026): "+31g for 138", not a
            # figure that reads as per item. Whole gold with a count, to keep the pill short.
            if (qty or 1) > 1:
                p = int(round(profit or 0))
                label = f"+{coins(p - p % 10000) if p >= 10000 else coins(p)} for {int(qty):,}"
            else:
                label = f"+{coins(profit)}"
            w = money(d, RIGHT, y + 70, label, 40)
            room, sf = NAME_W - w - 20, font("text", 36)
            sub = next((t for t in (f"{below}% under the usual price", f"{below}% under usual", f"{below}% under")
                        if d.textlength(t, font=sf) <= room), f"{below}% under")   # shorter, never cut off
            d.text((LEFT + 76, y + 74), fit(d, sub, sf, room), font=sf, fill=GREY)
        rows(d, week["flips"][:5], TOP + 240, flip)
        files.append(save(img, out, 3))

    # 4 dungeons and routes
    if week.get("dungeons") or week.get("routes"):
        img, d = canvas("FARMING", when)
        y = TOP + 170

        def section(title, items, line2):
            nonlocal y
            d.text((LEFT, y), title, font=font("title", 40), fill=GOLD_HI)
            y += 70
            for it in items:
                name, gph = it[0], it[2] if title.startswith("FARM") else it[1]
                w = money(d, RIGHT, y + 2, f"{coins(gph)}/hr", 40)
                nf = name_font(d, name, "bold", 48, RIGHT - LEFT - w - 20, 38)
                d.text((LEFT, y), fit(d, name, nf, RIGHT - LEFT - w - 20), font=nf, fill=TEXT)
                d.text((LEFT, y + 60), line2(it), font=font("text", 34), fill=GREY)
                y += 122
        if week.get("dungeons"):
            section("DUNGEONS", week["dungeons"][:3],
                    lambda dn: (f"Levels {dn[3]} \u00b7 " if len(dn) > 3 and dn[3] else "") + (f"{dn[2]} players" if len(dn) > 2 and dn[2] else ""))
            y += 14
        if week.get("routes"):
            if week.get("dungeons"):
                d.line([LEFT, y, RIGHT, y], fill=LINE, width=2)
                y += 30
            section("FARM ROUTES", week["routes"][:3],
                    lambda r: r[1] + (f" \u00b7 skill {r[3]}" if len(r) > 3 and r[3] else ""))
        files.append(save(img, out, 4))

    # 5 where to get it
    img, d = canvas("MARGIN", when, credit)
    d.text((LEFT, 560), "Every price, every", font=font("text", 64), fill=TEXT)
    d.text((LEFT, 640), "auction house, hourly.", font=font("text", 64), fill=TEXT)
    # free on both, as two gold buttons of one width: the site and the addon
    d.text((LEFT, 790), "Free, on both:", font=font("text", 46), fill=GREY)
    f = font("title", 60)
    labels = ["margintools.app", "CurseForge"]
    bw = max(d.textlength(t, font=f) for t in labels) + 100
    for k, t in enumerate(labels):
        y0 = 870 + k * 150
        d.rounded_rectangle([LEFT, y0, LEFT + bw, y0 + 116], radius=58, fill=GOLD)
        d.text((LEFT + bw / 2, y0 + 58), t, font=f, fill=NAVY, anchor="mm")
    d.text((LEFT + 30, 870 + 150 + 116 + 24), "search \"Margin Tools\"", font=font("text", 36), fill=GREY)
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
