"""The card a pasted link shows (Discord, X, iMessage): one for every address on margintools.app, in the site's own look.

  python3 tools/share_cards.py            draws all of them into site/og/
  python3 tools/share_cards.py ledger     only these
  python3 tools/share_cards.py --to DIR   somewhere else (mockups)

Needs Playwright. The pages take a card by its name: tools/section_pages.py for the sections, a line of their own in the
others (client, upload, whats-new, discord). After a change, bump CARD_V there and ?v= in those, or Discord keeps the old one.
No prices and no dates in a card: it's a picture, and would go stale. Item icons come from Blizzard's own host, as on the site.
"""
import io, json, random, re, sys, urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SITE = ROOT / "site"
art = lambda n: (SITE / "art" / f"{n}.webp").as_uri()
LOGO = re.search(r'<svg viewBox="0 0 64 64".*?</svg>', (SITE / "index.html").read_text(encoding="utf-8"), re.S).group(0)


def icons():
    r = urllib.request.Request("https://margintools.app/icons.json", headers={"User-Agent": "Mozilla/5.0", "Accept-Encoding": "identity"})
    return json.loads(urllib.request.urlopen(r, timeout=30).read())


IC = {}
def ico(i, cls="", more=""):
    return f'<img class="ic {cls}" style="{more}" src="{IC["host"]}{IC["icons"][str(i)]}">'


def paint(name, at="center", more=""): return f'<div class="paint" style="background-image:url({art(name)});background-position:{at};{more}"></div>'
def shot(src, more=""): return f'<img class="shot" src="{src}" style="{more}">'


def line(points, w=560, h=330, area=True, marks=""):
    """A price's or a ledger's line, drawn from made-up heights (0 to 1)."""
    X = [(round(k * w / (len(points) - 1), 1), round(h - 16 - v * (h - 32), 1)) for k, v in enumerate(points)]
    d = "M" + "L".join(f"{x} {y}" for x, y in X)
    fill = f'<path d="{d}L{w} {h}L0 {h}Z" fill="url(#a)"/>' if area else ""
    return X, f'<defs><linearGradient id="a" x1="0" x2="0" y1="0" y2="1"><stop offset="0" stop-color="#ebcf8a" stop-opacity=".34"/><stop offset="1" stop-color="#ebcf8a" stop-opacity="0"/></linearGradient></defs>{fill}<path d="M0 {h}H{w}" stroke="#3a4468" stroke-width="2"/><path d="{d}" fill="none" stroke="#ebcf8a" stroke-width="6" stroke-linejoin="round" stroke-linecap="round"/>{marks}'


def svg(body, w, h, more=""): return f'<svg class="fig" viewBox="-14 -14 {w + 28} {h + 28}" width="{w + 28}" height="{h + 28}" style="{more}">{body}</svg>'
DOT = '<circle cx="{0}" cy="{1}" r="12" fill="#ebcf8a" stroke="#131929" stroke-width="6"/>'


def walk(seed, n, up, rough):
    r = random.Random(seed); v, out = 0.0, []
    for k in range(n): out.append(v); v += up + r.uniform(-rough, rough)
    lo, hi = min(out), max(out)
    return [(x - lo) / (hi - lo) for x in out]


def craft():
    rows = ""
    for i, (m, c, p) in ((14342, (44, 5, 51)), (12360, (58, 5, 37)), (13510, (66, 5, 29)), (13444, (74, 5, 21))):
        rows += f'<div class="cr">{ico(i)}<i style="flex:{m};background:#5a6a9f"></i><i style="flex:{c};background:#a6adc0"></i><i style="flex:{p};background:#ebcf8a"></i></div>'
    return f'<div class="crafts">{rows}</div>'


def bag():
    have = [13510, 13444, 12404, 20749, 13452, 13454, 18262, 9206, 20004, 13446, 14530, 13511]
    return '<div class="bag">' + "".join(f'<span{" class=gone" if k in (4, 7, 9) else ""}>{ico(i)}</span>' for k, i in enumerate(have)) + "</div>"


def route():
    w, h = 660, 630
    pts = [(214, 330), (262, 262), (340, 232), (430, 214), (512, 262), (560, 338), (520, 412), (430, 430), (352, 392), (276, 408)]
    d = "M" + "L".join(f"{x} {y}" for x, y in pts) + "Z"
    dots = "".join(f'<circle cx="{x}" cy="{y}" r="9" fill="#ebcf8a" stroke="#131929" stroke-width="4"/>' for x, y in pts)
    return paint("zone-the-hinterlands", "76% 46%", "background-size:auto 128%;") + f'<svg class="over" viewBox="0 0 {w} {h}"><path d="{d}" fill="none" stroke="#131929" stroke-width="13" stroke-linejoin="round" opacity=".75"/><path d="{d}" fill="none" stroke="#ebcf8a" stroke-width="6" stroke-linejoin="round"/>{dots}</svg>'


def price():
    v = [.42, .42, .4, .16, .18, .06, .4, .36, .52, .7, .74, .88, .3, .31, .3, .5, .36, .33, .42, .45, .54, .66, .85, .78, .8, .9, 1]
    X, b = line(v, 520, 330, False)
    mark = f'<path d="M{X[21][0]} -6V338" stroke="#d6b26a" stroke-width="3"/>' + DOT.format(*X[21]) + DOT.format(*X[-1])
    return svg(b + mark, 520, 330, "right:64px;top:134px")


def ledger():
    X, b = line(walk(5, 46, .045, .1), 520, 250)
    return f'<div class="led"><i class="e"></i><i class="s"></i></div>' + svg(b + DOT.format(*X[-1]), 520, 250, "right:64px;top:234px")


def call():
    X, b = line([.62, .5, .56, .4, .46, .34, .52, .48], 250, 190, False)
    x, y = X[-1]
    up = f'<path d="M{x + 26} {y - 14}L{x + 196} {y - 124}" stroke="#ebcf8a" stroke-width="6" stroke-dasharray="4 15" stroke-linecap="round"/><path d="M{x + 160} {y - 132}L{x + 210} {y - 133}L{x + 186} {y - 90}" fill="none" stroke="#ebcf8a" stroke-width="7" stroke-linejoin="round" stroke-linecap="round"/>'
    down = f'<path d="M{x + 26} {y + 14}L{x + 196} {y + 124}" stroke="#8494cf" stroke-width="6" stroke-dasharray="4 15" stroke-linecap="round"/><path d="M{x + 160} {y + 132}L{x + 210} {y + 133}L{x + 186} {y + 90}" fill="none" stroke="#8494cf" stroke-width="7" stroke-linejoin="round" stroke-linecap="round"/>'
    return f'<svg class="fig" viewBox="-14 -90 530 380" width="530" height="380" style="right:44px;top:125px">{b.replace("M0 190H250", "M0 0")}{up}{down}{DOT.format(x, y)}</svg>'


TO = '<svg class="to" width="92" height="70" viewBox="0 0 92 70"><path d="M4 35H74M52 12L78 35L52 58" fill="none" stroke="#ebcf8a" stroke-width="8" stroke-linejoin="round" stroke-linecap="round"/></svg>'


def dis():
    parts = "".join(ico(i, "sm") for i in (14344, 16204, 16203))
    return f'<div class="dis">{ico(12790, "xl")}{TO}<div>{parts}</div></div>'


def sync():
    f = "".join(f'<img class="ic" src="{IC["host"]}forever-us/icons/56/{n}.jpg">' for n in (136249, 136244, 136240, 136248, 136246, 133611))   # professions
    return f'<div class="sync"><div>{f}</div>{TO}{LOGO}</div>'


def flip():
    a = "".join(f'<div class="fr">{ico(i)}<span><i style="width:{lo}%"></i><u style="width:{hi}%"></u></span></div>' for i, lo, hi in ((13468, 46, 96), (12803, 34, 70), (20725, 52, 84), (7078, 22, 58)))
    return f'<div class="flips">{a}</div>'


def crates():
    c = json.loads((ROOT / "data" / "crates.json").read_text(encoding="utf-8"))["crates"]
    B = [b for x in c[-6:] for b in x["bundles"]][:16]
    seen = []
    for b in B:
        if b[0] not in seen and str(b[0]) in IC["icons"]: seen.append(b[0])
    return f'<div class="crate">{ico(248697, "xl")}<div class="fill">' + "".join(ico(i, "sm") for i in seen[:9]) + "</div></div>"


CARDS = {
    # name: (title, sentence, address, picture)
    "home": ("Every way to make gold", "Crafts, flips, farm routes and dungeons in WoW: Forever, ranked with this hour's prices.", "margintools.app", lambda: paint("dungeon-blackrock-spire-l", "62% 50%")),
    "plan": ("Your next hour", "What pays the most for the time you have, from crafts to dungeons.", "margintools.app/plan", lambda: paint("dungeon-stratholme-l", "45% 50%")),
    "crafting": ("Crafting profits", "Every recipe ranked by what's left after materials and the auction house's cut.", "margintools.app/crafting", craft),
    "gathering": ("Gathering prices", "What herbs, ore, leather and cloth are worth at your auction house.", "margintools.app/gathering", lambda: '<div class="grid">' + "".join(ico(i) for i in (13468, 13463, 13465, 10620, 12363, 13467, 14047, 8170, 13466)) + "</div>"),
    "routes": ("Farm routes", "Herb, ore and skinning loops for every zone, ranked by gold per hour.", "margintools.app/routes", route),
    "prices": ("Price history", "30 days of any item at every auction house. Pull the day back to see what moved.", "margintools.app/prices", price),
    "flips": ("Auction flips", "Listings far under their usual price, or under what a vendor pays.", "margintools.app/flips", flip),
    "disenchant": ("Disenchant or sell", "Which one gets you more for each piece of gear, at your auction house.", "margintools.app/disenchant", dis),
    "crates": ("Waylaid Crates", "The cheapest way to fill each crate at your auction house.", "margintools.app/crates", crates),
    "call": ("Up or down?", "Five items a day. Call where each price goes tomorrow and see how you did.", "margintools.app/call", call),
    "ledger": ("Your ledger", "What the auction house earned and cost you, day by day.", "margintools.app/ledger", ledger),
    "dungeons": ("Dungeon gold", "What a full clear is worth, gold per hour, and the best ones to run alone.", "margintools.app/dungeons", lambda: paint("dungeon-scholomance-l", "45% 50%")),
    "raid": ("Raid night", "What your class and spec should bring, what it costs, and what's still missing.", "margintools.app/raid", bag),
    "addon": ("Margin Tools", "Prices, crafts, routes and one-click buying and selling, inside the game. Free.", "margintools.app/addon", lambda: shot(art("addon-home"), "width:640px;right:-70px;top:72px")),
    "client": ("Margin for Windows", "Fresh prices in the addon every hour, and your scans sent by themselves.", "margintools.app/client", lambda: shot((SITE / "windows-app.webp").as_uri(), "width:430px;right:30px;top:66px")),
    "whats-new": ("What's new", "Every change to the site and the addon, newest first.", "margintools.app/whats-new", lambda: shot(art("addon-sell"), "width:560px;right:-40px;top:84px")),
    "upload": ("Sync your game", "Sets up your professions, class and auction house, so the prices you see are yours.", "margintools.app/upload", sync),
    "discord": ("Margin's Discord", "Help, bug reports and ideas. Come say hello.", "margintools.app/discord", lambda: '<div class="big">' + LOGO + "</div>"),
}
CSS = """
@font-face { font-family: Barlow; font-weight: 400; src: url(%s); } @font-face { font-family: Barlow; font-weight: 500; src: url(%s); } @font-face { font-family: Barlow; font-weight: 600 700; src: url(%s); } @font-face { font-family: Cz; font-weight: 700; src: url(%s); }
* { box-sizing: border-box; margin: 0; } body { width: 1200px; height: 630px; overflow: hidden; background: #131929; color: #ebe8df; font: 400 34px/1.32 Barlow; position: relative; }
.stage { position: absolute; inset: 0 0 0 auto; width: 660px; } .stage.flat { background: linear-gradient(90deg, #131929, #13192900 420px), linear-gradient(#1f2947, #131929 86%%); }
.paint { position: absolute; inset: 0; background-size: auto 104%%; background-repeat: no-repeat; -webkit-mask-image: linear-gradient(90deg, #0000 0, #000c 34%%, #000 60%%); }
.over { position: absolute; inset: 0; width: 100%%; height: 100%%; }
.logo { position: absolute; left: 64px; top: 52px; display: flex; align-items: center; gap: 14px; } .logo svg { width: 52px; height: 52px; transform: translateY(-5px); } .logo b { font: 700 39px/1 Cz; letter-spacing: .03em; color: #f3dc9a; }
.ptr { position: absolute; left: 0; top: 176px; height: 124px; filter: drop-shadow(0 14px 16px #050812a8) drop-shadow(0 3px 3px #05081270); }
.ptr i { position: absolute; inset: 0; } .ptr .sh { background: linear-gradient(#465485, #303b5c 50%%, #222b46); clip-path: polygon(0 0, calc(100%% - 56px) 0, 100%% 50%%, calc(100%% - 56px) 100%%, 0 100%%); -webkit-mask-image: linear-gradient(90deg, #0000 0, #0009 30%%, #000 72%%); }
.ptr .hd { left: auto; width: 62px; background: #e2c17c; clip-path: polygon(evenodd, 0 0, calc(100%% - 56px) 0, 100%% 50%%, calc(100%% - 56px) 100%%, 0 100%%, 0 0, 0 4px, calc(100%% - 57.8px) 4px, calc(100%% - 5.4px) 50%%, calc(100%% - 57.8px) calc(100%% - 4px), 0 calc(100%% - 4px), 0 4px); -webkit-mask-image: linear-gradient(#0000 6%%, #000 46%%, #000 54%%, #0000 94%%); }
.ptr h1 { position: relative; padding: 0 92px 0 64px; font: 600 65px/124px Barlow; letter-spacing: -.005em; color: #fff; white-space: nowrap; }
p { position: absolute; left: 64px; top: 336px; width: 500px; color: #d5d8e2; text-wrap: balance; } .url { position: absolute; left: 64px; bottom: 50px; font: 600 31px/1 Barlow; color: #ebcf8a; }
.ic { width: 104px; height: 104px; border-radius: 9px; display: block; box-shadow: 0 8px 18px #050812a8; } .ic.sm { width: 88px; height: 88px; } .ic.xl { width: 190px; height: 190px; border-radius: 14px; }
.fig { position: absolute; } .shot { position: absolute; border-radius: 12px; box-shadow: 0 22px 60px #050812, 0 0 0 1px #3a4468; }
.crafts { position: absolute; right: 64px; top: 92px; width: 470px; display: grid; gap: 22px; } .cr { display: flex; align-items: center; gap: 4px; } .cr .ic { width: 94px; height: 94px; margin-right: 20px; } .cr i { height: 34px; } .cr i:last-child { border-radius: 0 6px 6px 0; }
.grid, .bag { position: absolute; right: 84px; top: 131px; display: grid; grid-template-columns: repeat(3, 112px); gap: 16px; } .grid .ic { width: 112px; height: 112px; }
.bag { right: 64px; top: 133px; grid-template-columns: repeat(4, 100px); gap: 14px; padding: 18px; background: #0f1321; border-radius: 14px; box-shadow: 0 0 0 2px #2a3250; } .bag .ic { width: 100px; height: 100px; } .bag .gone { border-radius: 9px; box-shadow: 0 0 0 4px #d0605e; } .bag .gone .ic { filter: grayscale(1) brightness(.45); box-shadow: none; }
.dis { position: absolute; right: 70px; top: 163px; display: flex; align-items: center; gap: 26px; } .dis div { display: grid; gap: 20px; }
.flips { position: absolute; right: 64px; top: 92px; width: 460px; display: grid; gap: 22px; } .fr { display: flex; align-items: center; gap: 22px; } .fr .ic { width: 94px; height: 94px; } .fr span { flex: 1; display: grid; gap: 9px; } .fr i { height: 26px; background: #ebcf8a; border-radius: 0 5px 5px 0; } .fr u { height: 26px; background: #5a6a9f; border-radius: 0 5px 5px 0; }
.crate { position: absolute; right: 64px; top: 157px; display: flex; align-items: center; gap: 30px; } .fill { display: grid; grid-template-columns: repeat(3, 88px); gap: 14px; }
.led { position: absolute; right: 78px; top: 148px; width: 520px; height: 40px; } .led i { position: absolute; top: 0; bottom: 0; } .led .e { left: 0; width: 330px; background: linear-gradient(90deg, #ebcf8a55, #ebcf8a); clip-path: polygon(0 0, calc(100%% - 20px) 0, 100%% 50%%, calc(100%% - 20px) 100%%, 0 100%%); z-index: 1; } .led .s { left: 316px; right: 0; background: linear-gradient(90deg, #5a6a9f, #5a6a9f77); clip-path: polygon(0 0, 100%% 0, 100%% 100%%, 0 100%%, 20px 50%%); }
.sync { position: absolute; right: 56px; top: 169px; display: flex; align-items: center; gap: 22px; } .sync div { display: grid; grid-template-columns: 1fr 1fr; gap: 14px; } .sync .ic { width: 88px; height: 88px; } .sync .to { width: 74px; } .sync > svg:last-child { width: 176px; height: 176px; }
.big svg { position: absolute; right: 112px; top: 110px; width: 410px; height: 410px; }
""" % tuple((SITE / "fonts" / f).as_uri() for f in ("barlow-400.woff2", "barlow-500.woff2", "barlow-600.woff2", "cinzel-margin.woff"))


def page(name):
    t, s, u, pic = CARDS[name]
    body = pic()
    flat = "" if 'class="paint"' in body else " flat"
    return f'<!doctype html><meta charset="utf-8"><style>{CSS}</style><div class="stage{flat}">{body}</div><div class="logo">{LOGO}<b>MARGIN</b></div><div class="ptr"><i class="sh"></i><i class="hd"></i><h1>{t}</h1></div><p>{s}</p><div class="url">{u}</div>'


def main():
    global IC
    from playwright.sync_api import sync_playwright
    from PIL import Image
    args = sys.argv[1:]
    to = Path(args.pop(args.index("--to") + 1)) if "--to" in args else SITE / "og"
    names = [a for a in args if a != "--to"] or list(CARDS)
    to.mkdir(parents=True, exist_ok=True)
    IC = icons()
    bad = []
    with sync_playwright() as p:
        b = p.chromium.launch()
        pg = b.new_page(viewport=dict(width=1200, height=630))
        for n in names:
            tmp = to / f"_{n}.html"
            tmp.write_text(page(n), encoding="utf-8")
            pg.goto(tmp.as_uri(), wait_until="load"); pg.evaluate("document.fonts.ready"); pg.wait_for_timeout(120)
            # the words stay off the picture, inside the card and off each other; every picture arrived
            r = pg.evaluate("""() => { const q = s => document.querySelector(s).getBoundingClientRect(), a = q('.ptr'), t = q('p'), u = q('.url'), r = document.createRange(); r.selectNodeContents(document.querySelector('p')); const w = r.getBoundingClientRect();
              const pics = [...document.querySelectorAll('.stage .ic, .stage .fig, .stage .shot, .led, .big svg, .bag')].map(e => e.getBoundingClientRect().left);
              return { arrow: Math.round(a.right), text: Math.round(w.right), gap: Math.round(u.top - w.bottom), pic: Math.round(Math.min(1200, ...pics)), missing: [...document.images].filter(i => !i.naturalWidth).length }; }""")
            if r["missing"] or r["gap"] < 24 or (r["pic"] < 1200 and r["pic"] < max(r["text"], r["arrow"]) + 14): bad.append(n)
            print(f"{n:11} {r}{'   <-- look' if n in bad else ''}")
            Image.open(io.BytesIO(pg.screenshot())).convert("RGB").save(to / f"{n}.jpg", quality=88, optimize=True, progressive=True)
            tmp.unlink()
        b.close()
    print(f"{len(names)} cards in {to}, {sum((to / f'{n}.jpg').stat().st_size for n in names) // 1024} KB" + (f"; look at: {', '.join(bad)}" if bad else ""))
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
