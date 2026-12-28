#!/usr/bin/env python3
"""The Discord bot's list pictures, in the look of its /best pictures (tools/best_pictures.py). Run by the hourly update:

    python3 tools/bot_lists.py site      ->  site/best/<house>-movers.jpg, <house>-dungeons.jpg, week.jpg and lists.json

Movers: the addon's own Moving today list. Dungeons: the addon's best gold per hour list. Week: who leads each dungeon's
boards this week, only with the names players chose to show. lists.json says which pictures there are and what they say,
for cloudflare/bot.js. An icon that can't be had is left out, never a reason to stop.
"""
import json, sys
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
from PIL import Image, ImageDraw
from best_pictures import BACK, CARD, GAP, GOLD, GREY, ICONS, PAD, ROOT, TOP, W, WHITE, coins, commands, cover, emblem, fetch, fit, font, words

LINE = (38, 54, 76)
MOVERS, DUNGEONS, WEEK = 5, 6, 8   # rows at most
NOBODY = "A Margin player"


# ---------------------------------------------------------------- what they show
def moves(text, names, n=MOVERS):
    """"id:yesterday:today,..." (biggest first) -> (up, down), each [(id, name, copper now, percent)]."""
    up, down = [], []
    for cell in (text or "").split(","):
        if cell.count(":") != 2:
            continue
        item, before, now = cell.split(":")
        name = (names.get(item) or [None])[0]
        change = round((int(now) / int(before) - 1) * 100) if int(before) > 0 else 0
        side = up if change > 0 else down
        if name and change and len(side) < n:
            side.append((int(item), name, int(now), change))
    return up, down


def dungeons(rows, n=DUNGEONS):
    """[(name, copper an hour each, copper a run each, small line)], the best first."""
    rows = sorted((r for r in rows or [] if r[1] > 0), key=lambda r: -r[1])[:n]
    return [(r[0], r[1], r[2], f"{r[5]} players · level {r[4]} · {r[3]} min") for r in rows]


def clock(secs):
    h, m, s = secs // 3600, secs // 60 % 60, secs % 60
    return f"{h}:{m:02}:{s:02}" if h else f"{m}:{s:02}"


def week(boards, n=WEEK):
    """[(dungeon, (seconds, who), (copper an hour, who), (copper, who))], the best gold per hour first."""
    out = []
    for name, boards_ in (boards.get("dungeons") or {}).items():
        now = boards_.get("week") or {}
        lead = lambda kind: (now[kind][0][4], now[kind][0][0] or NOBODY) if now.get(kind) else None
        row = (name, lead("fast"), lead("gph"), lead("gold"))
        if any(row[1:]):
            out.append(row)
    return sorted(out, key=lambda r: -(r[2] or (0,))[0])[:n]


# ---------------------------------------------------------------- drawing
def money(im, x, y, copper, size, ink, whole=False, right=False):
    """Coins with their icons, middle at y; right: x is where they end. Returns where they end."""
    parts, f, icon = coins(copper // 10000 * 10000 if whole and copper >= 10000 else copper), font(size), round(size * .88)
    wide = sum(f.getlength(f"{n:,}") + 3 + icon for n, _ in parts) + 9 * (len(parts) - 1)
    x, end = (x - wide, x) if right else (x, x + wide)
    d = ImageDraw.Draw(im)
    for i, (n, kind) in enumerate(parts):
        x += 9 if i else 0
        d.text((x, y), f"{n:,}", ink, f, anchor="lm")
        x += f.getlength(f"{n:,}") + 3
        im.paste(emblem(kind, icon), (round(x), round(y - icon / 2)), emblem(kind, icon))
        x += icon
    return end


def rounded(im, size, corner=9):
    big = Image.new("L", (size[0] * 4, size[1] * 4), 0)
    ImageDraw.Draw(big).rounded_rectangle((0, 0, size[0] * 4 - 1, size[1] * 4 - 1), corner * 4, fill=255)
    return cover(im, size), big.resize(size, Image.LANCZOS)


def page(title, high, small=None):
    im = Image.new("RGB", (W, TOP + high + PAD), BACK)
    d = ImageDraw.Draw(im)
    room = W - 2 * PAD - 8 - (font(26).getlength(small) + 24 if small else 0)
    text, f = fit(title, 44, room, 30)
    d.text((PAD + 4, 54), text, WHITE, f, anchor="lm")
    if small:
        d.text((W - PAD - 4, 57), small, GREY, font(26), anchor="rm")
    return im


def panel(im, part, x, y):
    im.paste(part, (x, y), rounded(part, part.size, 14)[1])


def draw_moves(name, up, down, arts):
    w, tall = (W - 2 * PAD - GAP) // 2, 86
    high = 74 + max(len(up), len(down), 1) * tall + 8
    im = page(f"Biggest movers at {name}", high)
    for i, (label, rows) in enumerate((("Up since yesterday", up), ("Down since yesterday", down))):
        part = Image.new("RGB", (w, high), CARD)
        d = ImageDraw.Draw(part)
        d.text((24, 40), label, GOLD, font(29), anchor="lm")
        if not rows:
            d.text((24, 74 + tall // 2), "Nothing moved more than usual.", GREY, font(26), anchor="lm")
        for k, (item, what, now, change) in enumerate(rows):
            y = 74 + k * tall
            mid = y + tall // 2
            d.line((24, y, w - 25, y), LINE, 2)
            if arts.get(item):
                a, m = rounded(arts[item], (60, 60))
                part.paste(a, (24, mid - 29), m)
            pct = f"{'+' if change > 0 else '-'}{abs(change):,}%"
            d.text((w - 24, mid + 1), pct, WHITE, font(34), anchor="rm")
            text, f = fit(what, 28, w - 24 - 100 - font(34).getlength(pct) - 16, 21)
            d.text((100, mid - 14), text, WHITE, f, anchor="lm")
            money(part, 100, mid + 20, now, 24, GREY)
        panel(im, part, PAD + i * (w + GAP), TOP)
    return im


def draw_dungeons(name, rows, arts):
    w, tall = W - 2 * PAD, 96
    im = page(f"Best dungeons at {name}", len(rows) * tall + 8, "gold per hour, each")
    part = Image.new("RGB", (w, len(rows) * tall + 8), CARD)
    d = ImageDraw.Draw(part)
    for k, (what, hour, run, small) in enumerate(rows):
        y = 4 + k * tall
        mid = y + tall // 2
        if k:
            d.line((24, y, w - 25, y), LINE, 2)
        d.text((44, mid), str(k + 1), GOLD if k == 0 else GREY, font(32), anchor="mm")
        if arts.get(what):
            a, m = rounded(arts[what], (128, 72))
            part.paste(a, (74, mid - 36), m)
        text, f = fit(what, 32, w - 222 - 250, 24)
        d.text((222, mid - 17), text, WHITE, f, anchor="lm")
        d.text((222, mid + 20), small, GREY, font(24), anchor="lm")
        money(part, w - 28, mid - 17, hour, 34, WHITE, True, True)
        d.text((w - 28 - money_wide(run, 24) - 8, mid + 20), "a run", GREY, font(24), anchor="rm")
        money(part, w - 28, mid + 20, run, 24, GREY, True, True)
    panel(im, part, PAD, TOP)
    return im


def money_wide(copper, size):
    parts = coins(copper // 10000 * 10000 if copper >= 10000 else copper)
    return sum(font(size).getlength(f"{n:,}") + 3 + round(size * .88) for n, _ in parts) + 9 * (len(parts) - 1)


def draw_week(rows, arts):
    w, tall, head = W - 2 * PAD, 96, 62
    cols = (430, 638, 846)
    im = page("This week's dungeon records", head + len(rows) * tall + 8)
    part = Image.new("RGB", (w, head + len(rows) * tall + 8), CARD)
    d = ImageDraw.Draw(part)
    for x, label in zip(cols, ("Fastest clear", "Gold per hour", "Most gold")):
        d.text((x, 34), label, GOLD, font(25), anchor="lm")
    for k, (what, *leads) in enumerate(rows):
        y = head + k * tall
        mid = y + tall // 2
        d.line((24, y, w - 25, y), LINE, 2)
        if arts.get(what):
            a, m = rounded(arts[what], (112, 66))
            part.paste(a, (24, mid - 32), m)
        text, f = fit(what, 28, cols[0] - 152 - 14, 20)
        d.text((152, mid), text, WHITE, f, anchor="lm")
        for i, (x, lead) in enumerate(zip(cols, leads)):
            if not lead:
                d.text((x, mid), "-", GREY, font(28), anchor="lm")
                continue
            if i == 0:
                d.text((x, mid - 16), clock(lead[0]), WHITE, font(30), anchor="lm")
            else:
                money(part, x, mid - 16, lead[0], 30, WHITE, lead[0] >= 1000000)
            who, f = fit(lead[1], 22, 196, 18)
            d.text((x, mid + 21), who, GREY, f, anchor="lm")
    panel(im, part, PAD, TOP)
    return im


# ---------------------------------------------------------------- the hourly run
def main(site):
    def read(name):
        try:
            return json.loads((site / name).read_text(encoding="utf-8"))
        except (OSError, ValueError) as err:
            print(f"WARNING: no {name}: {err}")
            return {}
    prices, boards, art = read("addon-prices.json"), read("leaderboards.json"), read("art/dungeons.json").get("files") or {}
    names, icons = read("history/names.json").get("items") or {}, read("icons.json").get("icons") or {}
    houses = {c["value"]: c["name"] for c in commands()[1]["options"][0]["choices"]}
    moved = {h: moves((prices.get("moves") or {}).get(f"1:{h}"), names) for h in houses}
    best = {h: dungeons((prices.get("dungeons") or {}).get(f"1:{h}")) for h in houses}
    records = week(boards)
    ids = sorted({row[0] for up, down in moved.values() for row in up + down if str(row[0]) in icons})
    arts = {}
    with ThreadPoolExecutor(6) as pool:
        for item, im in zip(ids, pool.map(lambda x: fetch(ICONS + icons[str(x)]), ids)):
            if im:
                w, h = im.size
                arts[item] = im.crop((w // 14, h // 14, w - w // 14, h - h // 14))
    for name in {row[0] for rows in [*best.values(), records] for row in rows}:   # a wing has its dungeon's picture
        base = name.split(":")[0]   # (players' runs carry the game's names: "Deadmines", "Stormwind Stockade")
        file = art.get(name) or art.get(base) or art.get("The " + base.removeprefix("Stormwind "))
        if file and (site / "art" / file).exists():
            arts[name] = Image.open(site / "art" / file).convert("RGB")
    out = site / "best"
    out.mkdir(exist_ok=True)
    save = lambda im, name: im.save(out / name, quality=90, subsampling=0, optimize=True)
    says = {"updated": prices.get("updated"), "movers": {}, "dungeons": {}, "week": None}
    for h, name in houses.items():
        up, down = moved[h]
        if up or down:
            save(draw_moves(name, up, down, arts), f"{h}-movers.jpg")
            says["movers"][str(h)] = ". ".join(f"{label}: " + ", ".join(f"{r[1]} {r[3]:+,}% to {words(r[2])}" for r in rows)
                                              for label, rows in (("Up", up), ("Down", down)) if rows)
        if best[h]:
            save(draw_dungeons(name, best[h], arts), f"{h}-dungeons.jpg")
            says["dungeons"][str(h)] = ", ".join(f"{r[0]} about {words(r[1] // 10000 * 10000 or r[1])} an hour" for r in best[h])
    if records:
        save(draw_week(records, arts), "week.jpg")
        says["week"] = {"start": boards.get("week"), "next": boards.get("next"), "dungeons": len(records),
                        "says": ". ".join(f"{r[0]}: " + ", ".join(t for t in (
                            r[1] and f"fastest {clock(r[1][0])} by {r[1][1]}", r[2] and f"{words(r[2][0])} an hour by {r[2][1]}",
                            r[3] and f"{words(r[3][0])} in one run by {r[3][1]}") if t) for r in records)}
    (out / "lists.json").write_text(json.dumps(says, ensure_ascii=False), encoding="utf-8")
    print(f"List pictures: {len(says['movers'])} movers, {len(says['dungeons'])} dungeons, {len(records)} dungeons this week")


if __name__ == "__main__":
    main(Path(sys.argv[1] if len(sys.argv) > 1 else ROOT / "site"))
