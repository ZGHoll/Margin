"""Big Movers (18 Dec): the biggest price moves at the busiest auction house, from the site's own price history,
and a 1080x1920 card for a TikTok story (daily) or the weekly carousel (7 days).

    python3 tools/big_movers.py <site dir> <out dir> [days=1]

<site dir> is the published site (the github-pages artifact, or a local build): it reads history.json (which
house is busiest), history/index.json, history/<n>.json (daily price and listings per item and house) and
history/names.json. Writes <out dir>/big-movers-<days>d.json and big-movers-<days>d.png.

Which moves count uses the same rules as the addon's price moves (update_data.py, addon_item_extras):
materials and consumables only (game scan classes 0, 3, 5, 7), listed 5+ both days, 20s+ both days, nothing over
+400% or under -95% (one odd listing), and over the 1-day list a move must beat the item's own usual daily swing.
A "dump" is a drop while the listings are at least double the item's usual count.
"""
import json
import os
import sys
from datetime import datetime, timezone

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, ROOT)
sys.path.insert(0, os.path.join(ROOT, "tools"))

MIN_LISTED, MIN_PRICE = 10, 2000   # 10 listed (the addon uses 5): a story names the item, so thin markets are out
MAX_UP, MAX_DOWN = 4.0, -0.95
CLASSES = {0, 3, 5, 7}
DUMP_TIMES = 2.0
SHOW = 3   # per side on the card


def load(p, default=None):
    try:
        with open(p, encoding="utf-8") as fh:
            return json.load(fh)
    except (OSError, ValueError):
        return default


def item_classes():
    """item id -> class id, from the game scans in game-data/ (None if they can't be read: then no class filter)."""
    try:
        import update_data
        game, _ = update_data.load_game_items()
        return {k: v[3] for k, v in game.items()}
    except Exception as err:   # noqa: BLE001
        print(f"(no item classes: {err})")
        return None


def threshold(prices, i):
    """2.5x the item's median day-to-day change over the 10 days before day i, at least 5%; 10% if under 5 swings."""
    sw = [abs(prices[k] / prices[k - 1] - 1) for k in range(max(1, i - 9), i) if prices[k] and prices[k - 1]]
    if len(sw) < 5:
        return 0.10
    sw.sort()
    m = len(sw) // 2
    med = sw[m] if len(sw) % 2 else (sw[m - 1] + sw[m]) / 2
    return max(0.05, 2.5 * med)


def movers(site, days=1):
    hist = load(os.path.join(site, "history.json"), {}) or {}
    house = f"{hist.get('ruleset', 1)}:{hist.get('house')}"
    idx = load(os.path.join(site, "history", "index.json"), {}) or {}
    today = int(idx.get("today") or 0)
    names = (load(os.path.join(site, "history", "names.json"), {}) or {}).get("items") or {}
    classes = item_classes()
    out = []
    n_shards = int(idx.get("shards") or 0) or len([f for f in os.listdir(os.path.join(site, "history")) if f[0].isdigit()])
    for n in range(n_shards):
        shard = (load(os.path.join(site, "history", f"{n}.json"), {}) or {}).get("items") or {}
        for item_id, by_house in shard.items():
            ser = by_house.get(house)
            if not ser or item_id not in names:
                continue
            if classes is not None and classes.get(item_id) not in CLASSES:
                continue
            start, prices, counts = ser
            t = today - start
            if t >= len(prices):
                t = len(prices) - 1          # the newest day there is
            b = t - days
            if b < 0:
                continue
            p1, n1, p0, n0 = prices[t], counts[t], prices[b], counts[b]
            if not (p1 and p0) or n1 < MIN_LISTED or n0 < MIN_LISTED or p1 < MIN_PRICE or p0 < MIN_PRICE:
                continue
            ch = p1 / p0 - 1
            if ch > MAX_UP or ch < MAX_DOWN:
                continue
            if days == 1 and abs(ch) < threshold(prices, t):
                continue
            if days > 1 and abs(ch) < 0.15:
                continue
            usual = sorted(c for c in counts[max(0, t - 10):t] if c)
            usual_n = usual[len(usual) // 2] if usual else 0
            name, quality = names[item_id][0], names[item_id][1]
            out.append({"id": int(item_id), "name": name, "quality": quality, "before": p0, "now": p1,
                        "change": round(ch, 4), "listed": n1, "usual_listed": usual_n,
                        "dump": bool(ch < 0 and usual_n and n1 >= DUMP_TIMES * usual_n)})
    down = sorted([m for m in out if m["change"] < 0], key=lambda m: m["change"])
    up = sorted([m for m in out if m["change"] > 0], key=lambda m: -m["change"])
    when = idx.get("updated") or datetime.now(timezone.utc).isoformat()
    return {"house": house, "days": days, "updated": when, "down": down[:10], "up": up[:10]}


def card(mv, out):
    import content_cards as cc
    from PIL import ImageDraw
    try:
        when = datetime.fromisoformat(str(mv["updated"]).replace("Z", "+00:00")).strftime("%m/%d/%Y")
    except ValueError:
        when = datetime.now().strftime("%m/%d/%Y")
    img, d = cc.canvas("BIG MOVERS", when)
    span = "since yesterday" if mv["days"] == 1 else f"over {mv['days']} days"
    d.text((cc.LEFT, cc.TOP + 150), f"Busiest auction house \u00b7 {span}", font=cc.font("text", 34), fill=cc.GREY)
    RED, PILL_RED = cc.TOK.get("neg", (235, 110, 98)), (66, 26, 28)
    NAME_W = cc.RIGHT - cc.LEFT

    def pill(x_right, y, text, fg, bg, size=38):
        f = cc.font("bold", size)
        w = d.textlength(text, font=f)
        d.rounded_rectangle([x_right - w - 32, y - 6, x_right, y + size + 10], radius=(size + 16) // 2, fill=bg)
        d.text((x_right - 16, y), text, font=f, fill=fg, anchor="ra")
        return w + 32

    def section(title, items, y, fg, bg, arrow):
        d.text((cc.LEFT, y), title, font=cc.font("title", 46), fill=cc.GOLD_HI)
        y += 70
        if not items:
            d.text((cc.LEFT, y), "Nothing big today", font=cc.font("text", 38), fill=cc.GREY)
            return y + 90
        for i, m in enumerate(items):
            pct = f"{arrow}{abs(m['change']) * 100:.0f}%"
            w = pill(cc.RIGHT, y + 4, pct, fg, bg)
            nf = cc.name_font(d, m["name"], "bold", 46, NAME_W - w - 24, 34)
            d.text((cc.LEFT, y), cc.fit(d, m["name"], nf, NAME_W - w - 24), font=nf, fill=cc.QUALITY.get(m["quality"], cc.TEXT))
            sub = f"{cc.coins(m['before'])}  \u2192  {cc.coins(m['now'])}"
            d.text((cc.LEFT, y + 64), sub, font=cc.font("text", 36), fill=cc.TEXT)
            if m.get("dump"):
                tw = d.textlength(sub, font=cc.font("text", 36))
                tag = "DUMPED"
                tf = cc.font("bold", 26)
                x0 = cc.LEFT + tw + 22
                d.rounded_rectangle([x0, y + 66, x0 + d.textlength(tag, font=tf) + 28, y + 106], radius=20, fill=bg)
                d.text((x0 + 14, y + 86), tag, font=tf, fill=fg, anchor="lm")
            y += 118
            if i < len(items) - 1:
                d.line([cc.LEFT, y - 16, cc.RIGHT, y - 16], fill=cc.LINE, width=2)
        return y + 30

    y = cc.TOP + 230
    y = section("CRASHING", mv["down"][:SHOW], y, RED, PILL_RED, "\u2212")
    y = section("CLIMBING", mv["up"][:SHOW], y + 10, cc.GREEN, cc.PILL_GREEN, "+")
    os.makedirs(out, exist_ok=True)
    p = os.path.join(out, f"big-movers-{mv['days']}d.png")
    img.save(p)
    return p


if __name__ == "__main__":
    if len(sys.argv) < 3:
        print(__doc__)
        sys.exit(1)
    days = int(sys.argv[3]) if len(sys.argv) > 3 else 1
    mv = movers(sys.argv[1], days)
    os.makedirs(sys.argv[2], exist_ok=True)
    with open(os.path.join(sys.argv[2], f"big-movers-{days}d.json"), "w", encoding="utf-8") as fh:
        json.dump(mv, fh, indent=1)
    print(card(mv, sys.argv[2]))
    for side in ("down", "up"):
        for m in mv[side][:SHOW]:
            print(f"{side:4} {m['name']:32} {m['change'] * 100:+6.0f}%  {m['before'] / 1e4:.2f}g -> {m['now'] / 1e4:.2f}g  listed {m['listed']} (usual {m['usual_listed']}){'  DUMP' if m['dump'] else ''}")
