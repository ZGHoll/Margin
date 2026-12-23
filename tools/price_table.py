#!/usr/bin/env python3
"""Makes cloudflare/price-table.bin: everything the Discord bot needs to draw /price's table (Zach's pick, 12/23/2026)
in a few milliseconds: the empty table, the cheapest price's frame, the digits and the coins, all in one set of 256
colours, so bot.js only copies pieces. Run again after changing the look: python3 tools/price_table.py

The file: 4 bytes (how long the next part is), JSON (sizes, places, colours), then one byte per dot.
"""
import base64, hashlib, json, struct
from pathlib import Path
from PIL import Image, ImageDraw
from best_pictures import GOLD, GREY, WHITE, emblem, font
from discord_bot import ROOT

BACK, LINE, MARK = (17, 28, 43), (38, 54, 76), (36, 54, 80)
W, LEFT, COL, HEAD, ROW = 860, 146, 236, 84, 66
SIDES, KINDS = ("Horde", "Alliance", "Blackwater"), ("PvP", "Normal", "RP", "RP PvP")
H = HEAD + ROW * len(KINDS) + 10
SIZE, COIN, TALL = 37, 29, 44
DIGIT = max(round(font(SIZE).getlength(c)) for c in "0123456789")   # every digit as wide as the widest: columns line up


def table():
    im = Image.new("RGB", (W, H), BACK)
    d = ImageDraw.Draw(im)
    for i, side in enumerate(SIDES):   # the emblem and the name, centred over their column
        f, mark = font(28), 38
        wide = mark + 9 + f.getlength(side)
        x = LEFT + i * COL + (COL - wide) / 2
        im.paste(emblem(side.lower(), mark), (round(x), HEAD // 2 - mark // 2 + 2), emblem(side.lower(), mark))
        d.text((x + mark + 9, HEAD // 2 + 2), side, GOLD, f, anchor="lm")
    for i, kind in enumerate(KINDS):
        y = HEAD + i * ROW
        d.line((22, y, W - 23, y), LINE, 2)
        d.text((24, y + ROW // 2 + 1), kind, GREY, font(28), anchor="lm")
    return im


def frame():   # behind the cheapest price
    w, h = COL - 30, ROW - 12
    big = Image.new("RGB", (w * 4, h * 4), BACK)
    ImageDraw.Draw(big).rounded_rectangle((2, 2, w * 4 - 3, h * 4 - 3), 40, fill=MARK, outline=GOLD, width=10)
    return big.resize((w, h), Image.LANCZOS)


def pieces(back):   # digits, coins and "none", ready on the colour they'll stand on
    out = {}
    for c in "0123456789,":
        w = DIGIT if c != "," else round(font(SIZE).getlength(",")) + 1
        im = Image.new("RGB", (w, TALL), back)
        ImageDraw.Draw(im).text((w / 2, TALL / 2), c, WHITE, font(SIZE), anchor="mm")
        if c == ",":   # sits on the line the digits stand on
            im = Image.new("RGB", (w, TALL), back)
            foot = TALL / 2 + font(SIZE).getbbox("0", anchor="mm")[3]
            ImageDraw.Draw(im).text((w / 2, foot), ",", WHITE, font(SIZE), anchor="ms")
        out[c] = im
    for name in ("gold", "silver", "copper"):
        im = Image.new("RGB", (COIN, TALL), back)
        im.paste(emblem(name, COIN), (0, (TALL - COIN) // 2 + 1), emblem(name, COIN))
        out[name] = im
    f = font(27)
    im = Image.new("RGB", (round(f.getlength("none")) + 2, TALL), back)
    ImageDraw.Draw(im).text((im.width / 2, TALL / 2), "none", (120, 134, 156), f, anchor="mm")
    out["none"] = im
    return out


def look():   # which version of this file the table was made with (the test compares it; the same on every machine)
    return hashlib.sha256(Path(__file__).read_bytes().replace(b"\r\n", b"\n")).hexdigest()[:16]


def build():
    parts = {"table": table(), "frame": frame(), **pieces(BACK), **{"*" + k: v for k, v in pieces(MARK).items()}}
    wide, y, at = max(p.width for p in parts.values()), 0, {}
    for name, p in parts.items():
        at[name] = y
        y += p.height
    sheet = Image.new("RGB", (wide, y), BACK)
    for name, p in parts.items():
        sheet.paste(p, (0, at[name]))
    flat = sheet.quantize(256, method=Image.Quantize.MEDIANCUT, kmeans=4, dither=Image.Dither.NONE)
    colours, data, places = flat.getpalette()[:768], b"", {}
    colours += [0] * (768 - len(colours))
    for name, p in parts.items():
        places[name] = [len(data), p.width, p.height]
        data += flat.crop((0, at[name], p.width, at[name] + p.height)).tobytes()
    pair, gap = 2 * DIGIT + 3 + COIN, 13   # "94" and its coin; two of those, centred in the column
    first = (COL - 2 * pair - gap) // 2
    head = json.dumps({"width": W, "height": H, "left": LEFT, "col": COL, "top": HEAD, "row": ROW, "digit": DIGIT, "coin": COIN,
                       "ends": [first + 2 * DIGIT, first + pair + gap + 2 * DIGIT],   # where each number ends; its coin follows
                       "look": look(), "colours": base64.b64encode(bytes(colours)).decode(), "parts": places}, separators=(",", ":")).encode()
    return struct.pack("<I", len(head)) + head + data


if __name__ == "__main__":
    blob = build()
    (ROOT / "cloudflare" / "price-table.bin").write_bytes(blob)
    print(f"cloudflare/price-table.bin: {len(blob) // 1024} KB, table {W}x{H}")
