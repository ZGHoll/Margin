"""
Clean section addresses: margintools.app/crafting, /prices, /routes ...

At publish, writes a copy of site/index.html for each section (site/crafting.html and so on). GitHub Pages serves
/crafting from crafting.html with no redirect, so a section link loads exactly like the home page. Each copy gets
its own title, description and canonical address for search engines; the page itself is the same, and app.js reads
the section from the address. Run before the "Version the script links" step so the copies get versioned too.
"""
import html, json, re, sys
from pathlib import Path

SITE = Path(__file__).resolve().parent.parent / "site"
URL = "https://margintools.app"
try:
    URL = json.loads((SITE.parent / "config.json").read_text()).get("site_url", URL).rstrip("/")
except Exception:
    pass

CARD_V = 3   # bump when the share cards change, so Discord and X fetch the new ones

# section -> (title, description)
SECTIONS = {
    "plan": ("What to do with your next hour in WoW Forever | Margin",
             "Every way to make gold in WoW Forever ranked for you: crafting, farm routes, flips and dungeons, with your auction house's prices this hour."),
    "crafting": ("WoW Forever crafting profits | Margin",
                 "Every WoW Forever recipe ranked by profit at your auction house, updated hourly: skill needed, where to learn it, craft vs buy and shopping lists."),
    "gathering": ("WoW Forever herb, ore, leather and cloth prices | Margin",
                  "What herbs, ore, leather and cloth are worth at every WoW Forever auction house this hour, whether refining pays, and gold per hour."),
    "routes": ("WoW Forever farm routes: herbs and ore by gold per hour | Margin",
               "Herb and ore farm routes for every WoW Forever zone, ranked by gold per hour at your auction house, with maps. Margin Tools follows them in game."),
    "flips": ("WoW Forever auction house flips | Margin",
              "WoW Forever auction listings priced under what a vendor pays, or far under their normal price, right now at your auction house."),
    "dungeons": ("WoW Forever dungeon gold per hour | Margin",
                 "What a full clear of each WoW Forever dungeon is worth at your auction house, gold per hour, and the best solo farms."),
    "disenchant": ("WoW Forever: disenchant or sell? | Margin",
                   "Whether WoW Forever gear is worth more sold or disenchanted at your auction house, and gear listed for less than it disenchants into."),
    "crates": ("WoW Forever Waylaid crates: cheapest fill | Margin",
               "The cheapest way to fill each WoW Forever Waylaid crate at your auction house, updated hourly."),
    "prices": ("WoW Forever price history for every item | Margin",
               "30 days of prices for any WoW Forever item at every auction house, updated hourly."),
    "call": ("Will it go up or down tomorrow? WoW Forever prices | Margin",
             "Five WoW Forever items a day from your auction house: call whether each one is up or down tomorrow, and see how you did."),
    "ledger": ("Your auction house ledger | Margin",
               "What the WoW Forever auction house earned and cost you, day by day, from Margin's Windows app."),
    "addon": ("Margin Tools, the free WoW Forever gold addon | Margin",
              "Prices, crafting profits, farm routes, shopping lists and one-click buying and selling inside WoW Forever. Free, on CurseForge and Wago."),
    "raid": ("WoW Forever raid consumables by class and spec, with costs | Margin",
             "Every WoW Forever class and spec's raid-night flasks, elixirs, food and potions, with what they cost at your auction house and a shopping list."),
}

# margintools.app/tiktok ...: the front page under a name of its own, one for each profile's link, so tools/traffic.py can say
# where visitors come from (12/29/2026). Search engines are told it's the front page (its canonical address); not in the sitemap.
FROM = ("tiktok", "youtube", "instagram")
PRIVATE = {"ledger"}   # only something to see for the one it belongs to: not for search engines

def page_for(src, name, title, desc):
    t, d, u = html.escape(title), html.escape(desc, quote=True), f"{URL}/{name}"
    out = re.sub(r"<title>.*?</title>", f"<title>{t}</title>", src, count=1, flags=re.S)
    out = re.sub(r'(<meta name="description" content=")[^"]*(")', lambda m: m.group(1) + d + m.group(2), out, count=1)
    out = re.sub(r'(<link rel="canonical" href=")[^"]*(")', lambda m: m.group(1) + u + m.group(2), out, count=1)
    out = re.sub(r'(<meta property="og:url" content=")[^"]*(")', lambda m: m.group(1) + u + m.group(2), out, count=1)
    out = re.sub(r'(<meta property="og:title" content=")[^"]*(")', lambda m: m.group(1) + t + m.group(2), out, count=1)
    out = re.sub(r'(<meta name="twitter:title" content=")[^"]*(")', lambda m: m.group(1) + t + m.group(2), out, count=1)
    if name in PRIVATE:
        out = out.replace("</head>", '<meta name="robots" content="noindex">\n</head>', 1)
    # its own share card (site/og/<section>.jpg, drawn by tools/share_cards.py and kept in the repo)
    if (SITE / "og" / f"{name}.jpg").exists():
        img = f"{URL}/og/{name}.jpg?v={CARD_V}"
        alt = html.escape(f"Margin: {title.split(' | ')[0]}", quote=True)
        for tag in ('property="og:image"', 'name="twitter:image"'):
            out = re.sub(r'(<meta ' + tag + r' content=")[^"]*(")', lambda m: m.group(1) + img + m.group(2), out, count=1)
        for tag in ('property="og:image:alt"', 'name="twitter:image:alt"'):
            out = re.sub(r'(<meta ' + tag + r' content=")[^"]*(")', lambda m: m.group(1) + alt + m.group(2), out, count=1)
        for tag in ('property="og:description"', 'name="twitter:description"'):
            out = re.sub(r'(<meta ' + tag + r' content=")[^"]*(")', lambda m: m.group(1) + d + m.group(2), out, count=1)
    return out

def stamp_recipes_version():
    """Write the recipes' version into index.html (<meta name="recipes-v">), so the page can ask for recipes.json at
    the same time as data.json instead of waiting for data.json to say which version to fetch."""
    try:
        v = json.loads((SITE / "data.json").read_text(encoding="utf-8")).get("recipes_v") or ""
    except Exception:
        v = ""
    p = SITE / "index.html"
    src = p.read_text(encoding="utf-8")
    tag = f'<meta name="recipes-v" content="{html.escape(str(v), quote=True)}">'
    if re.search(r'<meta name="recipes-v" content="[^"]*">', src):
        src = re.sub(r'<meta name="recipes-v" content="[^"]*">', lambda m: tag, src, count=1)
    else:
        src = src.replace("</head>", tag + "\n</head>", 1)
    p.write_text(src, encoding="utf-8")
    return v

def main():
    v = stamp_recipes_version()
    print(f"Recipes version in the page: {v or '(none)'}")
    src = (SITE / "index.html").read_text(encoding="utf-8")
    for name, (title, desc) in SECTIONS.items():
        (SITE / f"{name}.html").write_text(page_for(src, name, title, desc), encoding="utf-8")
    for name in FROM:
        (SITE / f"{name}.html").write_text(src, encoding="utf-8")
    # the sitemap lists them too (added once, before the item pages)
    sm = SITE / "sitemap.xml"
    if sm.exists():
        x = sm.read_text(encoding="utf-8")
        add = "".join(f"<url><loc>{URL}/{n}</loc></url>" for n in SECTIONS if n not in PRIVATE and f"<loc>{URL}/{n}</loc>" not in x)
        if add:
            x = x.replace("</urlset>", add + "</urlset>", 1)
            sm.write_text(x, encoding="utf-8")
    print(f"Section pages: {len(SECTIONS)} written ({', '.join(SECTIONS)}), and the front page as {', '.join(FROM)}.")

if __name__ == "__main__":
    sys.exit(main())
