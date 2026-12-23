#!/usr/bin/env python3
"""The Discord bot's /best pictures: today's best craft, flip, dungeon and farm route at each auction house as a 2x2,
in the look of the addon's home cards (Zach's pick, 12/23/2026). Run by the hourly update once site/best.json is there:

    python3 tools/best_pictures.py site      ->  site/best/<house>.jpg and site/best/index.json

index.json says which prices the pictures show; cloudflare/bot.js uses a picture only when it matches best.json and
answers in words otherwise. A picture or icon that can't be had is left out, never a reason to stop. Needs Pillow.
"""
import io, json, sys, urllib.request
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
from PIL import Image, ImageDraw, ImageFilter, ImageFont
from discord_bot import ROOT, commands

W, PAD, GAP, TOP, HIGH = 1100, 26, 18, 100, 262
BACK, CARD, GOLD, WHITE, SOFT, GREY = (13, 23, 36), (23, 39, 59), (222, 186, 112), (255, 255, 255), (232, 236, 242), (185, 195, 209)
FONT = ROOT / "addon" / "MarginScanner" / "Fonts" / "Inter-Margin.ttf"
ICONS = "https://render.worldofwarcraft.com/"
font = lambda size: ImageFont.truetype(str(FONT), size)


def coins(copper):
    """[(12, "gold"), (50, "silver")], as coins() in bot.js."""
    copper = max(0, round(copper or 0))
    g, s, c = copper // 10000, copper // 100 % 100, copper % 100
    if g:
        return [(g, "gold")] + ([(s, "silver")] if s and g < 100 else [])
    return [(s, "silver")] + ([(c, "copper")] if c else []) if s else [(c, "copper")]


def words(copper):
    return " ".join(f"{n:,}{kind[0]}" for n, kind in coins(copper))


def picks(h, art):
    """One row per part that this auction house has: icon, label, name, [before, copper, after], small line, picture."""
    out, whole = [], lambda v: (v or 0) // 10000 * 10000 if (v or 0) >= 10000 else v
    c, f, d, r = (h.get(k) for k in ("craft", "flip", "dungeon", "route"))
    if c:
        out.append(("craft", "Craft", c[0], ("+", c[1], " each"), f"{c[2]} {c[3] or ''}".strip(), c[5]))
    if f:
        many = f[8] > 1
        after = " for both" if f[8] == 2 else f" for all {f[8]:,}" if many else ""
        out.append(("flip", "Flip", f[0], ("+", f[1], after), f"Buy {f[8]:,} for about {words(f[9])}" if many else f"Buy it for {words(f[5])}", f[4]))
    if d:
        out.append(("dungeon", "Dungeon", d[0], ("", whole(d[1]), " an hour each"), f"{d[2]} players · level {d[3]}", (art.get("files") or {}).get(d[0].split(":")[0])))
    if r:
        out.append(("route", "Farm route", f"{r[1]} {'ore' if r[2] == 'Mining' else 'herbs'}", ("", whole(r[3]), " an hour"),
                    f"{r[2]} {r[4]}+", (art.get("zones") or {}).get(r[1])))
    return out


def fit(text, size, width, least):
    while size > least and font(size).getlength(text) > width:
        size -= 1
    while font(size).getlength(text) > width and len(text) > 4:
        text = text[:-2].rstrip(" .") + "…" if not text.endswith("…") else text[:-2].rstrip() + "…"
    return text, font(size)


def cover(im, size):
    k = max(size[0] / im.width, size[1] / im.height)
    im = im.resize((max(size[0], round(im.width * k)), max(size[1], round(im.height * k))), Image.LANCZOS)
    x, y = (im.width - size[0]) // 2, (im.height - size[1]) // 2
    return im.crop((x, y, x + size[0], y + size[1]))


def emblem(name, size, seen={}):
    if (name, size) not in seen:
        seen[name, size] = Image.open(ROOT / "design" / "bot-emoji" / f"{name}.png").convert("RGBA").resize((size, size), Image.LANCZOS)
    return seen[name, size]


def card(pick, art, w):
    icon, label, name, (before, copper, after), small, _ = pick
    im = Image.new("RGB", (w, HIGH), CARD)
    if art:   # at the right, fading out to the left
        pw = HIGH if art.width == art.height else 300
        fade = Image.linear_gradient("L").rotate(90).resize((pw, HIGH)).point(lambda v: round(max(0, min(1, (v / 255 - .04) / .96)) ** .8 * 178))
        im.paste(cover(art, (pw, HIGH)), (w - pw, 0), fade)
    ink = Image.new("RGBA", im.size, (0, 0, 0, 0))
    d = ImageDraw.Draw(ink)
    ink.alpha_composite(emblem(icon, 30), (24, 23))
    d.text((61, 38), label, GOLD, font(27), anchor="lm")
    text, f = fit(name, 36, w - 48, 27)
    d.text((24, 88), text, WHITE, f, anchor="lm")
    x, f = 24, font(33)
    if before:
        d.text((x, 139), before, SOFT, f, anchor="lm")
        x += f.getlength(before)
    for i, (n, kind) in enumerate(coins(copper)):
        x += 11 if i else 0
        d.text((x, 139), f"{n:,}", WHITE, f, anchor="lm")
        x += f.getlength(f"{n:,}") + 3
        ink.alpha_composite(emblem(kind, 29), (round(x), 125))
        x += 31
    d.text((x, 139), after, SOFT, f, anchor="lm")
    text, f = fit(small, 26, w - 48, 20)
    d.text((24, 229), text, GREY, f, anchor="lm")
    shade = Image.new("RGBA", im.size, (0, 0, 0, 0))   # a soft dark edge, so words stay readable over snow
    shade.putalpha(ink.getchannel("A").filter(ImageFilter.GaussianBlur(4)).point(lambda v: round(v * .75)))
    im = im.convert("RGBA")
    im.alpha_composite(shade)
    im.alpha_composite(ink)
    return im.convert("RGB")


def draw(name, rows, arts):
    w = (W - 2 * PAD - GAP) // 2
    lines = (len(rows) + 1) // 2
    im = Image.new("RGB", (W, TOP + lines * (HIGH + GAP) - GAP + PAD), BACK)
    ImageDraw.Draw(im).text((PAD + 4, 54), f"Today's best at {name}", WHITE, font(44), anchor="lm")
    for i, row in enumerate(rows):
        cw = W - 2 * PAD if i == len(rows) - 1 and i % 2 == 0 else w   # an odd last one takes the whole line
        corner = Image.new("L", (cw * 4, HIGH * 4), 0)
        ImageDraw.Draw(corner).rounded_rectangle((0, 0, cw * 4 - 1, HIGH * 4 - 1), 56, fill=255)
        im.paste(card(row, arts.get(row[5]), cw), (PAD + i % 2 * (w + GAP), TOP + i // 2 * (HIGH + GAP)), corner.resize((cw, HIGH), Image.LANCZOS))
    return im


def fetch(url):
    try:
        with urllib.request.urlopen(urllib.request.Request(url, headers={"User-Agent": "margin-pictures"}), timeout=10) as r:
            return Image.open(io.BytesIO(r.read())).convert("RGB")
    except Exception as err:
        print(f"WARNING: no icon from {url}: {err}")


def main(site):
    read = lambda name: json.loads((site / name).read_text(encoding="utf-8"))
    best, art = read("best.json"), read("art/dungeons.json")
    icons = (read("icons.json") if (site / "icons.json").exists() else {}).get("icons") or {}
    names = {c["value"]: c["name"] for c in commands()[1]["options"][0]["choices"]}
    rows = {house: picks((best.get("houses") or {}).get(f"1:{house}") or {}, art) for house in names}
    wanted = {row[5] for r in rows.values() for row in r if row[5]}
    arts = {}
    for name in (x for x in wanted if isinstance(x, str)):
        if (site / "art" / name).exists():
            arts[name] = Image.open(site / "art" / name).convert("RGB")
    ids = [x for x in wanted if not isinstance(x, str) and str(x) in icons]
    with ThreadPoolExecutor(6) as pool:
        for item, im in zip(ids, pool.map(lambda x: fetch(ICONS + icons[str(x)]), ids)):
            if im:
                w, h = im.size   # without the icon's own dark frame
                arts[item] = im.crop((w // 14, h // 14, w - w // 14, h - h // 14))
    out = site / "best"
    out.mkdir(exist_ok=True)
    done = []
    for house, r in rows.items():
        if r:
            draw(names[house], r, arts).save(out / f"{house}.jpg", quality=90, subsampling=0, optimize=True)
            done.append(int(house))
    (out / "index.json").write_text(json.dumps({"updated": best["updated"], "houses": done}), encoding="utf-8")
    print(f"Best pictures: {len(done)} auction houses, {len(arts)} of {len(wanted)} pictures, {sum(f.stat().st_size for f in out.glob('*.jpg')) // 1024} KB")


if __name__ == "__main__":
    main(Path(sys.argv[1] if len(sys.argv) > 1 else ROOT / "site"))
