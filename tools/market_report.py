"""Daily market report (18 Dec): one photo for TikTok, the 10 biggest moves since yesterday in whichever group of
items moved most at the busiest auction house (herbs, ore, leather, cloth, enchanting, elemental, potions and
food, gems), a headline written from the move, and one "so what" line for crafters.

    python3 tools/market_report.py <site dir> <out dir> [--skip-title "<last night's report title>"]

--skip-title leaves out any group named in that title (yesterday's Drive file name), so the same group isn't the
story two nights running; the next biggest group is used instead.

<site dir> is the published site (github-pages artifact). Writes <out dir>/market-report.png and
market-report.json (headline, rows, so-what line, a suggested caption). On a quiet day (no group with 5+ items
moving 10%+ the same way) it writes no image and the json says "quiet": true, so nothing gets posted.

Prices are the market price (cheapest 20%) from the site's daily history; the same thin-market rules as Big Movers.
"""
import json
import os
import sys
import urllib.request
from datetime import datetime, timezone

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, ROOT)
sys.path.insert(0, os.path.join(ROOT, "tools"))
import big_movers as bm  # noqa: E402

# group: (class, subclass or None), word for "THE GREAT ___ CRASH", plural for "___ ARE CLIMBING", is/are
GROUPS = {
    "herbs": ((7, 9), "HERB", "HERBS", "are"),
    "ore": ((7, 7), "ORE", "ORE AND BARS", "are"),
    "leather": ((7, 6), "LEATHER", "LEATHER", "is"),
    "cloth": ((7, 5), "CLOTH", "CLOTH", "is"),
    "enchanting": ((7, 12), "ENCHANTING", "ENCHANTING MATS", "are"),
    "elemental": ((7, 10), "ELEMENTAL", "ELEMENTALS", "are"),
    "potions": ((0, {1, 2, 3}), "FLASK & POTION", "FLASKS & POTIONS", "are"),
    "food": ((0, {5}), "FOOD", "FOOD", "is"),
    "gems": ((3, None), "GEM", "GEMS", "are"),
}
MIN_LISTED, MIN_PRICE, CHEAP, CHEAP_LISTED = 10, 50, 500, 20   # under 5s needs 20+ listed
MIN_MOVE, MIN_ITEMS, ROWS = 0.10, 5, 10
MIN_VALUE = 200000   # 20g of it listed (price x listed): a 1s food doubling isn't news
FULL_VALUE = 5000000  # 500g listed counts in full when picking the group; smaller markets count less


def game_items():
    try:
        import update_data
        game, _ = update_data.load_game_items()
        return game
    except Exception as err:   # noqa: BLE001
        print(f"(no game scan: {err})")
        return {}


def daily(site):
    """item id -> (name, quality, before, now, listed now, usual listed) at the busiest house, 1 day."""
    hist = bm.load(os.path.join(site, "history.json"), {}) or {}
    house = f"{hist.get('ruleset', 1)}:{hist.get('house')}"
    idx = bm.load(os.path.join(site, "history", "index.json"), {}) or {}
    today = int(idx.get("today") or 0)
    names = (bm.load(os.path.join(site, "history", "names.json"), {}) or {}).get("items") or {}
    out = {}
    shards = int(idx.get("shards") or 0) or len([f for f in os.listdir(os.path.join(site, "history")) if f[0].isdigit()])
    for n in range(shards):
        for item_id, by_house in ((bm.load(os.path.join(site, "history", f"{n}.json"), {}) or {}).get("items") or {}).items():
            ser = by_house.get(house)
            if not ser or item_id not in names:
                continue
            start, prices, counts = ser
            t = min(today - start, len(prices) - 1)
            if t < 1:
                continue
            p1, n1, p0, n0 = prices[t], counts[t], prices[t - 1], counts[t - 1]
            if not (p1 and p0) or min(p1, p0) < MIN_PRICE:
                continue
            need = CHEAP_LISTED if min(p1, p0) < CHEAP else MIN_LISTED
            if n1 < need or n0 < need:
                continue
            ch = p1 / p0 - 1
            if ch > bm.MAX_UP or ch < bm.MAX_DOWN:
                continue
            usual = sorted(c for c in counts[max(0, t - 10):t] if c)
            out[item_id] = {"id": int(item_id), "name": names[item_id][0], "quality": names[item_id][1], "before": p0,
                            "now": p1, "change": round(ch, 4), "listed": n1, "usual_listed": usual[len(usual) // 2] if usual else 0}
    return house, idx.get("updated"), out


def skipped(title):
    """Groups named in a title (yesterday's report: "Market report - 12-18 - The Great Flask & Potion Crash.png"),
    so the same story isn't posted two nights running (Zach, 12/19)."""
    import re
    t = (title or "").upper()
    return {key for key, (_c, word, plural, _v) in GROUPS.items()
            if any(re.search(r"\b" + re.escape(w) + r"\b", t) for w in (word, plural))}


def pick(moves, game, skip=()):
    """The group that moved most (sum of the 10 biggest moves in its main direction), or None on a quiet day."""
    best = None
    for key, ((cls, sub), *_rest) in GROUPS.items():
        if key in skip:
            continue
        items = [m for i, m in moves.items() if i in game and game[i][3] == cls and (sub is None or game[i][4] in (sub if isinstance(sub, set) else {sub}))
                 and abs(m["change"]) >= MIN_MOVE and m["before"] * m["listed"] >= MIN_VALUE]
        if len(items) < MIN_ITEMS:
            continue
        downs = sorted([m for m in items if m["change"] < 0], key=lambda m: m["change"])
        ups = sorted([m for m in items if m["change"] > 0], key=lambda m: -m["change"])
        for side, rows in (("down", downs), ("up", ups)):
            if len(rows) < MIN_ITEMS:
                continue
            score = sum(abs(m["change"]) * min(1.0, m["before"] * m["listed"] / FULL_VALUE) ** 0.5 for m in rows[:ROWS])
            if best is None or score > best[0]:
                best = (score, key, side, rows[:ROWS])
    return best


def headline(key, side, rows):
    _cls, word, plural, verb = GROUPS[key]
    mid = sorted(abs(m["change"]) for m in rows)[len(rows) // 2]
    if side == "down":
        # Zach, 12/19: "just got cheaper" (in gold) over "are sliding": the buyer's good news
        return ("THE GREAT", f"{word} CRASH") if mid >= 0.30 else (f"{plural}", "JUST GOT CHEAPER")
    return (f"{plural}", f"{verb.upper()} SURGING") if mid >= 0.30 else (f"{plural}", f"{verb.upper()} CLIMBING")


def week_change(site, house, ids, days=7):
    """item id -> price change over the last `days` days at the house (items with a price both ends)."""
    idx = bm.load(os.path.join(site, "history", "index.json"), {}) or {}
    today, out, want = int(idx.get("today") or 0), {}, {str(i) for i in ids}
    shards = int(idx.get("shards") or 0) or len([f for f in os.listdir(os.path.join(site, "history")) if f[0].isdigit()])
    for n in range(shards):
        for item_id, by_house in ((bm.load(os.path.join(site, "history", f"{n}.json"), {}) or {}).get("items") or {}).items():
            if item_id in want and by_house.get(house):
                start, prices, _c = by_house[house]
                t = min(today - start, len(prices) - 1)
                if t - days >= 0 and prices[t] and prices[t - days]:
                    out[item_id] = prices[t] / prices[t - days] - 1
    return out


def so_what(site, rows, moves, side, house=None):
    """Crafts made from today's movers whose own price didn't follow (the gap crafters watch), or for crafted
    items, the materials that moved first this week."""
    rec = bm.load(os.path.join(site, "recipes.json"), {}) or {}
    made = {}
    for prof in rec.get("professions") or []:
        for r in prof.get("recipes") or []:
            if r.get("item_id"):
                made.setdefault(r["item_id"], r)
    if house and any(m["id"] in made for m in rows[:5]):
        top = sorted(rows, key=lambda m: -m["before"])[:3]
        mats = {}
        for m in top:
            for g in (made.get(m["id"]) or {}).get("reagents") or []:
                mats[g["id"]] = g.get("name")
        wk = week_change(site, house, mats)
        moved = sorted(((v, mats[int(k)]) for k, v in wk.items() if (v < -0.2 if side == "down" else v > 0.2)), key=lambda x: x[0] if side == "down" else -x[0])
        if moved:
            v, name = moved[0]
            word = "fell" if side == "down" else "rose"
            return f"The materials moved first: {name} {word} {abs(v) * 100:.0f}% this week. The crafts followed."

    moved = {m["id"] for m in rows[:5]}
    outs = {}
    for prof in rec.get("professions") or []:
        for r in prof.get("recipes") or []:
            if any(g.get("id") in moved for g in r.get("reagents") or []) and r.get("item_id"):
                m = moves.get(str(r["item_id"]))
                if m and m["now"] >= 10000:
                    outs[m["id"]] = m
    if not outs:
        return None
    top = sorted(outs.values(), key=lambda m: -m["now"])[:3]
    avg = sum(m["change"] for m in top) / len(top)
    mats = sum(m["change"] for m in rows[:5]) / min(5, len(rows))
    if house:
        # 12/19: crafts that already moved yesterday aren't a gap: the materials are catching up to them (two days,
        # not a week: a flask that spiked early in the week and then crashed read as "up" over seven)
        wk = week_change(site, house, [m["id"] for m in top], days=2)
        if wk and sum(wk.values()) / len(wk) * (1 if side == "up" else -1) >= abs(mats):
            return f"The crafts {'rose' if side == 'up' else 'fell'} first, yesterday. Today the materials followed."
    names = ", ".join(m["name"].replace("Flask of the ", "").replace("Flask of ", "") for m in top)
    if side == "down" and avg > mats / 2:
        word = "flat" if abs(avg) < 0.05 else ("down only {:.0f}%".format(-avg * 100) if avg < 0 else "up {:.0f}%".format(avg * 100))
        return f"Made from them: {names} are {word}. That's the gap to watch."
    if side == "up" and avg < mats / 2:
        return f"Made from them: {names} haven't caught up yet."
    return None


def icon(site, item_id, cache):
    path = os.path.join(cache, f"{item_id}.jpg")
    if os.path.exists(path):
        return path
    ic = bm.load(os.path.join(site, "icons.json"), {}) or {}
    rel = (ic.get("icons") or {}).get(str(item_id))
    if not rel:
        return None
    try:
        os.makedirs(cache, exist_ok=True)
        with urllib.request.urlopen((ic.get("host") or "https://render.worldofwarcraft.com/") + rel, timeout=15) as r:
            open(path, "wb").write(r.read())
        return path
    except Exception:   # noqa: BLE001
        return None


def draw(site, report, out):
    import content_cards as cc
    from PIL import Image, ImageDraw, ImageFilter
    # centred on the image (Zach, 12/18: the safe-area centre looked left-heavy); the % pills reach under
    # TikTok's buttons a little on the right, like other report boards do
    W, H = cc.W, cc.H
    L, R = 150, 930
    down = report["side"] == "down"
    RED, PILL_RED = cc.TOK.get("neg", (235, 110, 98)), (78, 28, 30)
    accent = RED if down else cc.GREEN
    img = Image.new("RGB", (W, H), cc.NAVY)
    glow = Image.new("L", (W, H), 0)
    ImageDraw.Draw(glow).ellipse([L - 160, 420, R + 80, 1500], fill=150)
    img = cc.smooth_blend(img, cc.GLOW, glow.filter(ImageFilter.GaussianBlur(170)))
    d = ImageDraw.Draw(img)
    when = report["date"]
    # tag line, headline, sub line
    # header: the logo and "MARGIN MARKET REPORT", centred as one block over the headline
    tf = cc.font("title", 40)
    title = "MARGIN MARKET REPORT"
    tw = d.textlength(title, font=tf)
    cx = (L + R) / 2
    x0 = cx - (56 + 14 + tw) / 2
    logo = os.path.join(ROOT, "addon/MarginScanner/Media/Logo.tga")
    if os.path.exists(logo):
        lg = Image.open(logo).convert("RGBA").resize((56, 56), Image.LANCZOS)
        img.paste(lg, (int(x0), 244), lg)
    d.text((x0 + 70, 272), title, font=tf, fill=cc.GOLD_HI, anchor="lm")
    h1, h2 = report["headline"]
    f1 = cc.name_font(d, h1, "title", 92, R - L, 56)
    f2 = cc.name_font(d, h2, "title", 116, R - L, 64)
    d.text(((L + R) / 2, 358), h1, font=f1, fill=cc.TEXT, anchor="mm")
    d.text(((L + R) / 2, 458), h2, font=f2, fill=cc.GOLD_HI if h2 == "JUST GOT CHEAPER" else accent, anchor="mm")
    d.text(((L + R) / 2, 528), f"{when}  \u00b7  since yesterday  \u00b7  busiest auction house", font=cc.font("text", 28), fill=cc.GREY, anchor="mm")
    # rows
    # each row: the name and its prices as one block, centred in the box with room above and below (12/18:
    # the price line sat on the box's bottom edge)
    y, rh = 562, 84
    bh = rh - 8
    cache = os.path.join(out, "icons")
    for i, m in enumerate(report["rows"]):
        d.rounded_rectangle([L - 10, y, R, y + bh], radius=14, fill=(19, 25, 44), outline=cc.LINE, width=2)
        d.text((L + 22, y + bh / 2), str(i + 1), font=cc.font("bold", 30), fill=cc.GOLD_HI, anchor="mm")
        ip = icon(site, m["id"], cache)
        x = L + 48
        iy = y + (bh - 54) // 2
        if ip:
            ic = Image.open(ip).convert("RGB").resize((54, 54), Image.LANCZOS)
            img.paste(ic, (x, iy))
            d.rectangle([x, iy, x + 53, iy + 53], outline=cc.LINE, width=1)
        x += 68
        pct = f"{'\u2212' if m['change'] < 0 else '+'}{abs(m['change']) * 100:.0f}%"
        pf = cc.font("bold", 34)
        pw = d.textlength(pct, font=pf)
        d.rounded_rectangle([R - pw - 34, y + bh / 2 - 21, R - 8, y + bh / 2 + 21], radius=21, fill=PILL_RED if m["change"] < 0 else cc.PILL_GREEN)
        d.text((R - 25, y + bh / 2), pct, font=pf, fill=RED if m["change"] < 0 else cc.GREEN, anchor="rm")
        room = R - pw - 64 - x
        nf = cc.name_font(d, m["name"], "bold", 32, room, 24)
        d.text((x, y + 35), cc.fit(d, m["name"], nf, room), font=nf, fill=cc.QUALITY.get(m["quality"], cc.TEXT), anchor="ls")
        d.text((x, y + 63), f"{cc.coins(m['before'])}  \u2192  {cc.coins(m['now'])}", font=cc.font("text", 23), fill=cc.GREY, anchor="ls")
        y += rh
    # the so-what line
    if report.get("so_what"):
        sw = report["so_what"]
        f = cc.font("text", 30)
        words, lines, cur = sw.split(), [], ""
        for w in words:
            t = (cur + " " + w).strip()
            if d.textlength(t, font=f) > R - L - 40 and cur:
                lines.append(cur)
                cur = w
            else:
                cur = t
        lines.append(cur)
        y += 4
        d.rounded_rectangle([L - 10, y, R, y + 30 + 40 * len(lines)], radius=14, fill=cc.BTN, outline=cc.GOLD_HI, width=2)
        for k, t in enumerate(lines):
            d.text((L + 14, y + 43 + 40 * k), t, font=f, fill=cc.GOLD_HI, anchor="ls")
        y += 42 + 40 * len(lines)
    fy = y + 4
    f1 = cc.font("bold", 30)
    line = "Free: margintools.app  \u00b7  Margin Tools addon on CurseForge"
    d.text(((L + R) / 2, fy), line, font=cc.name_font(d, line, "bold", 30, R - L, 22), fill=cc.GOLD_HI, anchor="mt")
    d.text(((L + R) / 2, fy + 42), "Prices: market price (cheapest 20%), updated hourly", font=cc.font("text", 24), fill=cc.GREY, anchor="mt")
    p = os.path.join(out, "market-report.png")
    img.save(p)
    return p


def build(site, out, skip_title=None):
    os.makedirs(out, exist_ok=True)
    house, updated, moves = daily(site)
    game = game_items()
    best = pick(moves, game, skipped(skip_title))
    try:
        date = datetime.fromisoformat(str(updated).replace("Z", "+00:00")).strftime("%m/%d/%Y")
    except ValueError:
        date = datetime.now(timezone.utc).strftime("%m/%d/%Y")
    if not best:
        report = {"quiet": True, "date": date, "house": house}
        json.dump(report, open(os.path.join(out, "market-report.json"), "w"), indent=1)
        return report, None
    _s, key, side, rows = best
    report = {"quiet": False, "date": date, "house": house, "group": key, "side": side,
              "headline": headline(key, side, rows), "rows": rows, "so_what": so_what(site, rows, moves, side, house)}
    top = max(rows, key=lambda m: abs(m["before"] - m["now"]))   # the biggest move in gold leads the caption
    verb = "crashing" if side == "down" else "climbing"
    report["caption"] = (f"{' '.join(report['headline']).title()} \U0001F4C9 " if side == "down" else f"{' '.join(report['headline']).title()} \U0001F4C8 ") + \
        f"The 10 biggest {GROUPS[key][1].lower()} moves since yesterday on WoW: Forever's busiest auction house. " + \
        f"{top['name']} {'fell' if side == 'down' else 'rose'} from about {bm_coins(top['before'])} to {bm_coins(top['now'])}. Every price, every hour: margintools.app\n" + \
        "#wowforever #worldofwarcraft #wowgold #goldmaking"
    json.dump(report, open(os.path.join(out, "market-report.json"), "w"), indent=1)
    return report, draw(site, report, out)


def bm_coins(c):
    import content_cards as cc
    return cc.coins(c)


if __name__ == "__main__":
    if len(sys.argv) < 3:
        print(__doc__)
        sys.exit(1)
    skip = sys.argv[sys.argv.index("--skip-title") + 1] if "--skip-title" in sys.argv[3:-1] else None
    rep, png = build(sys.argv[1], sys.argv[2], skip)
    if skip:
        print("skipped (posted last night):", ", ".join(sorted(skipped(skip))) or "nothing matched")
    if rep.get("quiet"):
        print("quiet day: nothing moved enough, no report")
    else:
        print(png)
        print(" / ".join(rep["headline"]), "|", rep["group"], rep["side"])
        for m in rep["rows"]:
            print(f"  {m['name']:30} {m['change'] * 100:+5.0f}%  {m['before'] / 1e4:.2f}g -> {m['now'] / 1e4:.2f}g  listed {m['listed']}")
        print("so what:", rep.get("so_what"))
        print(rep["caption"])
