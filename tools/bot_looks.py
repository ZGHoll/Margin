#!/usr/bin/env python3
"""Tries out how the Discord bot's replies could look: posts one design, with live prices, in the private #bot-testing.

    python3 tools/bot_looks.py price1 best2      post them in that order (run by GitHub: deploy-bot.yml with "look" filled in)
    python3 tools/bot_looks.py show price1       print what would be sent; needs no token

Designs: price1 to price6, best1 to best5. The drawn ones show a sample picture (design/bot-samples). The one Zach picks goes into cloudflare/bot.js.
"""
import base64, json, os, sys, urllib.request
from pathlib import Path
import discord_bot as bot

SITE, GOLD = "https://margintools.app", 0xD6B26A
QUALITY = [0x9D9D9D, 0xFFFFFF, 0x1EFF00, 0x0070DD, 0xA335EE, 0xFF8000]
KINDS = ["PvP", "Normal", "RP", "RP PvP"]
HOUSES = {"Horde": [113, 114, 120, 124], "Alliance": [110, 111, 119, 123], "Blackwater": [116, 117, 121, 125]}
EMOJI = {}


def site(path):
    with urllib.request.urlopen(urllib.request.Request(f"{SITE}/{path}", headers={"User-Agent": "margin-routes"}), timeout=30) as r:
        return json.load(r)


def emojis(send=True):
    """Margin's own coins and section icons, put on the bot once."""
    files = sorted((bot.ROOT / "design" / "bot-emoji").glob("*.png"))
    if not send:
        EMOJI.update({f.stem: f":{f.stem}:" for f in files})
        return
    app = bot.discord("GET", "/applications/@me")["id"]
    have = {e["name"]: e["id"] for e in bot.discord("GET", f"/applications/{app}/emojis")["items"]}
    for f in files:
        if f.stem not in have:
            image = "data:image/png;base64," + base64.b64encode(f.read_bytes()).decode()
            have[f.stem] = bot.discord("POST", f"/applications/{app}/emojis", {"name": f.stem, "image": image})["id"]
        EMOJI[f.stem] = f"<:{f.stem}:{have[f.stem]}>"


def coins(copper, plain=False):
    copper = max(0, round(copper))
    g, s, c = copper // 10000, copper // 100 % 100, copper % 100
    parts = [(g, "gold")] + ([(s, "silver")] if s and g < 100 else []) if g else [(s, "silver")] + ([(c, "copper")] if c else []) if s else [(c, "copper")]
    return " ".join(f"{n:,}{k[0]}" if plain else f"**{n:,}**{EMOJI[k]}" for n, k in parts)


def now(series, today):
    """Today's price and the usual one, as priceNow in bot.js."""
    days = [(series[0] + i, p) for i, p in enumerate(series[1]) if p > 0] if series else []
    if not days or days[-1][0] < today - 1:
        return None
    past = [p for d, p in days if today - 14 <= d < today]
    past = sorted(past if len(past) > 1 else [p for _, p in days])
    return days[-1][1], past[(len(past) - 1) // 2]


def text(t): return {"type": 10, "content": t}
def line(): return {"type": 14, "divider": True, "spacing": 1}
def section(t, picture): return {"type": 9, "components": [text(t)], "accessory": {"type": 11, "media": {"url": picture}}}
def picture(name, words):
    at = os.environ.get("GITHUB_SHA", "main")   # the commit in the address: a redrawn sample isn't served from Discord's memory
    return {"type": 12, "items": [{"media": {"url": f"https://raw.githubusercontent.com/ZGHoll/Margin/{at}/design/bot-samples/{name}.png"}, "description": words}]}
def links(*rows): return {"type": 1, "components": [{"type": 2, "style": 5, "label": a, "url": b} for a, b in rows]}
def card(color, *parts): return {"type": 17, "accent_color": color, "components": list(parts)}
def message(title, *parts): return {"flags": 1 << 15, "components": [text(title), *parts]}


def ago(iso):
    import datetime
    return f"<t:{int(datetime.datetime.fromisoformat(iso.replace('Z', '+00:00')).timestamp())}:R>"


def price(n, item="13468"):
    index, names, icons = site("history/index.json"), site("history/names.json")["items"], site("icons.json")
    name, quality, slug = names[item]
    series = site(f"history/{int(item) % index['shards']}.json")["items"][item]
    P = {(side, k): now(series.get(f"1:{h}"), index["today"]) for side, hs in HOUSES.items() for k, h in zip(KINDS, hs)}
    listed = {k: v for k, v in P.items() if v}
    (side, kind), (low, usual) = min(listed.items(), key=lambda x: x[1][0])
    (hside, hkind), (high, _) = max(listed.items(), key=lambda x: x[1][0])
    off = round((low / usual - 1) * 100)
    usually = f"-# {'▼' if off < 0 else '▲'} {abs(off)}% {'below' if off < 0 else 'above'} its usual price there" if abs(off) >= 10 else "-# About its usual price there"
    icon, more = icons["host"] + icons["icons"][item], links(("Price history", f"{SITE}/item/{slug}"))
    top = section(f"## {name}\n{coins(low)} at {side} {kind}, the cheapest\n{usually}", icon)
    updated = text(f"-# Updated {ago(index['updated'])}")
    if n == 1:      # one table, the cheapest in green
        G, W, X = "\x1b[1;32m", "\x1b[1;37m", "\x1b[0m"
        rows = [W + f"{'':<7}{'Horde':<8}{'Alliance':<9}Blackwater" + X]
        for k in KINDS:
            row = f"{k:<7}"
            for s, w in (("Horde", 8), ("Alliance", 9), ("Blackwater", 0)):
                t = coins(P[s, k][0], True) if P[s, k] else "-"
                row += (G + t + X if (s, k) == (side, kind) else t) + " " * max(0, w - len(t))
            rows.append(row.rstrip())
        return message("### /price, option 1: one table", card(QUALITY[quality], top, line(), text("```ansi\n" + "\n".join(rows) + "\n```"), updated), more)
    if n == 2:      # by ruleset, with each side's icon (Blizzard's crests; Blackwater's is ours)
        rows = [text(f"**{k}**\n" + "\u2003".join(f"{EMOJI[s.lower()]} {coins(P[s, k][0]) if P[s, k] else 'none'}" for s in HOUSES)) for k in KINDS]
        return message("### /price, option 2: by ruleset, an icon per side",
                       card(QUALITY[quality], top, line(), *rows, line(),
                            text("-# " + "\u2002".join(f"{EMOJI[s.lower()]} {s}" for s in HOUSES) + f"\n-# Updated {ago(index['updated'])}")), more)
    if n > 3:       # drawn like /best's picture: the bot would draw it from the prices when someone asks
        what = {4: "a drawn table", 5: "a drawn card per side", 6: "drawn, with the last 2 weeks"}[n]
        return message(f"### /price, option {n}: {what}", card(QUALITY[quality], top, picture(f"price{n}", f"{name}'s price at every auction house"), updated), more)
    return message("### /price, option 3: just the answer",   # the rest is a click away
                   card(QUALITY[quality], section(f"## {name}\nCheapest: {coins(low)} at {side} {kind}\nHighest: {coins(high)} at {hside} {hkind}\n{usually.replace('there', f'at {side} {kind}')}", icon), updated),
                   links(("All 12 auction houses", f"{SITE}/item/{slug}")))


def best(n, house=113, name="Horde PvP"):
    data, icons, art = site("best.json"), site("icons.json"), site("art/dungeons.json")
    h, picks = data["houses"][f"1:{house}"], []
    icon = lambda i: icons["host"] + icons["icons"][str(i)]
    c, f, d, r = (h.get(k) for k in ("craft", "flip", "dungeon", "route"))
    if c: picks.append(("craft", "Craft", c[0], f"+{coins(c[1])} each", f"{c[2]} {c[3] or ''}".strip(), icon(c[5]), 0xA335EE))
    if f: picks.append(("flip", "Flip", f[0], f"+{coins(f[1])}" + (" for both" if f[8] == 2 else f" for all {f[8]}" if f[8] > 1 else ""), f"Buy {f[8]} for about {coins(f[9] if f[8] > 1 else f[5], True)}", icon(f[4]), 0x4E9BE6))
    if d: picks.append(("dungeon", "Dungeon", d[0], f"{coins(d[1] // 10000 * 10000)} an hour each", f"{d[2]} players · level {d[3]}", f"{SITE}/art/{art['files'][d[0].split(':')[0]]}", 0xC8553D))
    if r: picks.append(("route", "Farm route", f"{r[1]} {'ore' if r[2] == 'Mining' else 'herbs'}", f"{coins(r[3] // 10000 * 10000)} an hour", f"{r[2]} {r[4]}+", f"{SITE}/art/{art['zones'][r[1]]}", 0x6FAE5C))
    title, foot, more = f"## Today's best at {name}", text(f"-# Estimates · updated {ago(data['updated'])}"), links(("Open Margin", SITE))
    if n == 1:      # a row with a picture for each
        parts = [text(title)]
        for key, label, what, gold, small, picture, _ in picks:
            parts += [line(), section(f"-# {label}\n**{what}**\n{gold}\n-# {small}", picture)]
        return message("### /best, option 1: a picture for each", card(GOLD, *parts, line(), foot), more)
    if n == 2:      # short
        rows = [f"{EMOJI[key]} **{what}**\n{gold} · {small}" for key, label, what, gold, small, _, _ in picks]
        return message("### /best, option 2: short", card(GOLD, text(title), line(), text("\n\n".join(rows)), foot), more)
    if n == 4:      # two columns: only an old-style embed has them, and a blank third field ends each row
        cell = lambda p: {"name": f"{EMOJI[p[0]]} {p[1]}", "value": f"**{p[2]}**\n{p[3]}\n-# {p[4]}", "inline": True}
        blank, fields = {"name": "\u200b", "value": "\u200b", "inline": True}, []
        for i in range(0, len(picks), 2):
            fields += [cell(p) for p in picks[i:i + 2]] + [blank]
        return {"content": "### /best, option 4: 2x2 with icons", "embeds": [{"title": title[3:], "url": SITE, "color": GOLD, "fields": fields,
                "footer": {"text": "Estimates. Updated"}, "timestamp": data["updated"]}]}
    if n == 5:      # one picture (a sample drawn by hand; the real one would be drawn with the hourly prices)
        return message("### /best, option 5: 2x2 picture", card(GOLD, picture("best5", ". ".join(f"{p[1]}: {p[2]}" for p in picks)), foot), more)
    return message("### /best, option 3: four colored cards", text(title),
                   *[card(color, section(f"{EMOJI[key]} {label}\n### {what}\n{gold}\n-# {small}", picture)) for key, label, what, gold, small, picture, color in picks], foot, more)


if __name__ == "__main__":
    args = sys.argv[1:]
    show = args[:1] == ["show"]
    looks = args[show:]
    if not looks or any(x not in [f"price{i}" for i in range(1, 7)] + [f"best{i}" for i in range(1, 6)] for x in looks):
        sys.exit(__doc__)
    emojis(not show)
    where = None if show else bot.channel("bot-testing")
    for look in looks:
        body = (price if look[:-1] == "price" else best)(int(look[-1]))
        if show:
            print(json.dumps(body, indent=1, ensure_ascii=False))
        else:
            head = lambda m: m.get("content") or str(next(iter(m.get("components") or []), {}).get("content", ""))
            start = head(body).split(":")[0]   # "### /price, option 2": already there, so change that one
            old = next((m["id"] for m in bot.discord("GET", f"/channels/{where}/messages?limit=50") if m["author"].get("bot")
                        and head(m).startswith(start + ":")), None)
            bot.discord("PATCH" if old else "POST", f"/channels/{where}/messages" + (f"/{old}" if old else ""), {"allowed_mentions": {"parse": []}, **body})
            print("#bot-testing: " + ("changed" if old else "posted"), look)
