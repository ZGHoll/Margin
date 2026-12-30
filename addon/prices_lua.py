"""
Turns Margin's addon price file (https://margintools.app/addon-prices.json, written by update_data.py every run)
into MarginScanner/Prices.lua for Margin Tools. release.py runs this before packaging, so each release carries
that day's prices. Europe's (site/eu/addon-prices.json, tools/europe.py) go into PricesEU.lua, the same table behind a
line that leaves it alone anywhere else.

Run by hand:  python addon/prices_lua.py [path or URL of addon-prices.json]
"""

import json
import math
import re
import sys
import urllib.request
from datetime import datetime
from pathlib import Path

HERE = Path(__file__).resolve().parent
OUT = HERE / "MarginScanner" / "Prices.lua"
try:  # the site address lives in config.json ("site_url")
    _SITE = (json.loads((HERE.parent / "config.json").read_text(encoding="utf-8")).get("site_url") or "https://margintools.app").rstrip("/")
except (OSError, ValueError):
    _SITE = "https://margintools.app"
DEFAULT_SOURCE = _SITE + "/addon-prices.json"
OUT_EU = HERE / "MarginScanner" / "PricesEU.lua"
SOURCE_EU = _SITE + "/eu/addon-prices.json"
# (a "return" and not an "if" round it all: Lua can't jump over a table this long)
ONLY_EU = ["-- Europe's prices: read only on the European servers, where they take the place of Prices.lua's.",
           'if not (MarginUI and MarginUI.region and MarginUI.region() == "eu") then return end']


def lua_string(text):
    # control characters (a CR from an uploaded name would end the string early) become spaces
    clean = "".join(" " if ord(c) < 32 or ord(c) == 127 else c for c in str(text))
    return '"' + clean.replace("\\", "\\\\").replace('"', '\\"') + '"'


def normal_cell(v):
    """A normal price in copper; "123f" marks a fair (thinner) price, plain numbers are solid."""
    text = str(v)
    return f"{int(text[:-1])}f" if text.endswith("f") else str(int(float(text)))


def _safe_cells(text, sep, parts):
    """Numbers only, in groups of `parts` joined by ":" (written into the file as is)."""
    return all(len(c.split(":")) == parts and all(x.isdigit() for x in c.split(":")) for c in str(text).split(sep) if c)


LETTERS = "0123456789abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ-_"


def _step(low, price):
    if not (low and price):
        return "."
    return LETTERS[min(63, max(0, round(math.log(price / low) / math.log(1.035))))]


def _two(n):
    return LETTERS[n // 64] + LETTERS[n % 64]


def _price(copper):
    """A price in two letters: steps of 0.4% from 1 silver up, ".." for none. The addon's MarginVersions.lua reads it."""
    if not copper:
        return ".."
    return _two(min(4094, max(0, round(math.log(max(copper, 100) / 100) / 0.004))))


def _made(updated):
    """"2026-12-29T01:20:06Z" as Unix time, None if it isn't one."""
    try:
        return int(datetime.fromisoformat(str(updated).replace("Z", "+00:00")).timestamp()) if "T" in str(updated) else None
    except ValueError:
        return None


def wants_extras(folder=None):
    """1.9's moves, item lines, names and dungeon list go only into an addon that reads them (it has MarginItems.lua),
    so 1.8's daily price releases don't carry ~800 KB they'd never use."""
    return ((folder or OUT.parent) / "MarginItems.lua").exists()


def _best_1_8(b):
    """Today's best without what 2.0 added to its rows (12/21/2026), for an addon that doesn't read it."""
    b = dict(b)
    if b.get("flip"):
        b["flip"] = b["flip"][:5]
    for kind, size in (("flips", 8), ("crafts", 9)):
        if b.get(kind):
            b[kind] = [row[:size] for row in b[kind]]
    return b


def to_lua(data, extras=True, europe=False):
    """The whole file. europe: PricesEU.lua, which does nothing anywhere else (the Windows app writes the same one)."""
    date = str(data.get("updated") or "")[:10]
    lines = ["-- Margin Tools price file, made by Margin (margintools.app). Do not edit: each release replaces it.",
             "-- Prices are auction house prices (market price: the cheapest 20% listed, in copper) on the date below.",
             *(ONLY_EU if europe else []),
             "MarginPrices = {",
             f"  date = {lua_string(date)},",
             "  houses = {"]
    for house in data.get("houses") or []:
        lines.append(f"    {{ key = {lua_string(house['key'])}, name = {lua_string(house['name'])}, "
                     f"ruleset = {lua_string(house.get('ruleset', ''))} }},")
    lines.append("  },")
    lines.append("  prices = {")
    for key, row in (data.get("prices") or {}).items():
        cells = ",".join(f"[{int(i)}]={int(v)}" for i, v in sorted(row.items(), key=lambda kv: int(kv[0])))
        lines.append(f"    [{lua_string(key)}] = {{{cells}}},")
    lines.append("  },")
    lines.append("  smelting = {")
    for s in data.get("smelting") or []:
        reagents = ",".join(f"{{{int(a)},{int(b)}}}" for a, b in s.get("reagents") or [])
        lines.append(f"    {{ out = {int(s['out'])}, qty = {int(s.get('qty') or 1)}, reagents = {{{reagents}}} }},")
    lines.append("  },")
    # Today's best per house, for the home screen: craft {name, profit, profession, skill, quality, item id},
    # flip {name, profit, % below normal, quality, item id, price each, normal price each, usually listed, how many,
    # total buyout}, dungeon {name, gold/hr, players, levels}, route {id, zone, profession, gold/hr, skill}.
    # 2.0's pages: crafts and flips, the 25 best each: a craft as above + materials cost, sells for after the cut,
    # {{item id, name, how many, cost}, ...}, units sold a day in tenths (-1 = not known); a flip exactly as above.
    # A flip's profit, how many and total buyout cover all the cheap listings of it; price each is the cheapest one's.
    cell = lambda x: ("{" + ",".join(cell(y) for y in x) + "}") if isinstance(x, (list, tuple)) else lua_string(x) if isinstance(x, str) else str(int(x))
    lines.append("  best = {")
    for key, b in sorted((data.get("best") or {}).items()):
        if not extras:
            b = _best_1_8(b)
        parts = []
        for kind in ("craft", "flip", "dungeon", "route"):
            v = b.get(kind)
            if v:
                parts.append(f"{kind} = {{ " + ", ".join(lua_string(x) if isinstance(x, str) else str(int(x)) for x in v) + " }")
        for kind in ("crafts", "flips"):
            if b.get(kind):
                parts.append(f"{kind} = {cell(b[kind])}")
        lines.append(f"    [{lua_string(key)}] = {{ " + ", ".join(parts) + " },")
    lines.append("  },")
    # Normal prices per house (copper) for deal highlights and the pricing helper at the auction house.
    # Kept as one string per house ("item:copper,item:copper"), read only when needed: thousands of separate
    # numbers would make the file slower to load and could hit Lua's limit on constants in one file.
    lines.append("  normal = {")
    for key, row in sorted((data.get("normal") or {}).items()):
        cells = ",".join(f"{int(i)}:{normal_cell(v)}" for i, v in sorted(row.items(), key=lambda kv: int(kv[0])))
        lines.append(f"    [{lua_string(key)}] = \"{cells}\",")
    lines.append("  },")
    # Recent auction IDs per house: seeing one of them at the auction house tells the addon which house is yours.
    lines.append("  ids = {")
    for key, ids in sorted((data.get("ids") or {}).items()):
        sigs = [str(i) for i in ids if all(part.isdigit() for part in str(i).split(":"))]
        lines.append(f"    [{lua_string(key)}] = \"{','.join(sigs)}\",")
    lines.append("  },")
    # Reagents a vendor sells, with their price ("item:copper,..."): the profession window counts them in the
    # material cost and leaves them off the shopping list unless the auction house has them, like the site does.
    vend = data.get("vendor") or {}
    if isinstance(vend, dict):   # item -> copper each
        cells = ",".join(f"{int(k)}:{int(v)}" for k, v in sorted(vend.items(), key=lambda kv: int(kv[0])) if str(k).isdigit())
    else:                        # older files: just the item IDs
        cells = ",".join(str(int(i)) for i in vend if str(i).isdigit())
    lines.append("  vendor = \"" + cells + "\",")
    # What vendors really keep in stock, with the price each: 2.0's Shopping list sends these to a vendor.
    stock = data.get("stock") or {}
    if stock:
        lines.append("  stock = \"" + ",".join(f"{int(k)}:{int(v)}" for k, v in sorted(stock.items(), key=lambda kv: int(kv[0]))) + "\",")
    lines.append("  realms = {")   # "Realm|Faction" -> house key, for picking the player's house by itself
    for key, house in sorted((data.get("realms") or {}).items()):
        lines.append(f"    [{lua_string(key)}] = {lua_string(house)},")
    lines.append("  },")
    # Waylaid crates: the cheapest way to fill each one at each house (crate tooltips):
    # [house] = { ["Crate name"] = {item id, qty, copper, "b" bought or "c" crafted} }, and the bundle items' names.
    lines.append("  crates = {")
    for key, crates in sorted((data.get("crates") or {}).items()):
        cells = ",".join(f"[{lua_string(name)}]={{{int(v[0])},{int(v[1])},{int(v[2])},{lua_string(v[3])}}}"
                         for name, v in sorted(crates.items()))
        lines.append(f"    [{lua_string(key)}] = {{{cells}}},")
    lines.append("  },")
    names = ",".join(f"[{int(i)}]={lua_string(n)}" for i, n in sorted((data.get("crate_items") or {}).items(), key=lambda kv: int(kv[0])))
    lines.append(f"  crateItems = {{{names}}},")
    if not extras:
        lines.append("}")
        return "\n".join(lines) + "\n"
    # What an hour of skinning gives more of than a day sells, with how many do (12/29/2026): Gathering's Skins pick.
    slow = {k: v for k, v in sorted((data.get("skin_sold") or {}).items()) if v and _safe_cells(v, ",", 2)}
    if slow:
        lines.append("  skinSold = {")
        for key, cells in slow.items():
            lines.append(f"    [{lua_string(key)}] = \"{cells}\",")
        lines.append("  },")
    # The price right now (12/28/2026), for the tooltip: per house one "copper," for every item of `normal`, in the same
    # order (empty = none listed), and when: Unix time. Without the ids it's half the size.
    made = _made(data.get("updated"))
    if made:
        lines.append(f"  time = {made},")
    lines.append("  now = {")
    for key, row in sorted((data.get("now") or {}).items()):
        order = sorted((data.get("normal") or {}).get(key) or {}, key=int)
        cells = "".join(f"{int(row[i])}," if row.get(i) else "," for i in order)
        lines.append(f"    [{lua_string(key)}] = \"{cells}\",")
    lines.append("  },")
    # How far under that the cheapest one listed is, a letter an item in the same order: each step is 3.5% ("0" the same,
    # "_" 89% under or more), "." when it isn't known.
    lines.append("  low = {")
    for key, row in sorted((data.get("low") or {}).items()):
        order = sorted((data.get("normal") or {}).get(key) or {}, key=int)
        prices = (data.get("now") or {}).get(key) or {}
        lines.append(f"    [{lua_string(key)}] = \"{''.join(_step(row.get(i), prices.get(i)) for i in order)}\",")
    lines.append("  },")
    # Gear that comes in versions ("of the Bear", 12/29/2026): what each usually costs and costs now. versionIds: the
    # game's bonus ids ("12688,12689,..."). Per house "item:" and six letters a version (which bonus of that list, usual,
    # now), items apart by ";". One string a house: there are 10,000 at the busy ones.
    kinds = data.get("versions") or {}
    ids = sorted({int(k.partition("~")[2]) for row in kinds.values() for k in row})
    if ids and len(ids) < 4096:
        at = {b: _two(i) for i, b in enumerate(ids)}
        lines.append(f"  versionIds = \"{','.join(map(str, ids))}\",")
        lines.append("  versions = {")
        for key, row in sorted(kinds.items()):
            items = {}
            for k, (usual, now) in row.items():
                item, _, bonus = k.partition("~")
                items.setdefault(int(item), []).append((int(bonus), _price(usual) + _price(now)))
            cells = ";".join(f"{i}:" + "".join(at[b] + p for b, p in sorted(v)) for i, v in sorted(items.items()))
            lines.append(f"    [{lua_string(key)}] = \"{cells}\",")
        lines.append("  },")
    # 1.9 (12/18/2026). Moving today and the tooltip move line: per house "id:yesterday:today,..." (copper), items
    # whose price moved more than their own usual swing since yesterday.
    lines.append("  moves = {")
    for key, text in sorted((data.get("moves") or {}).items()):
        if _safe_cells(text, ",", 3):
            lines.append(f"    [{lua_string(key)}] = \"{text}\",")
    lines.append("  },")
    # The item search's card for the busiest items and everything in moves, flips and crafts:
    # "id:sold:here:all:cheapest house:cheapest price:p1/.../p10;..."
    lines.append("  hist = {")
    for key, text in sorted((data.get("hist") or {}).items()):
        if all(c.isdigit() or c in ":;/" for c in str(text)):
            lines.append(f"    [{lua_string(key)}] = \"{text}\",")
    lines.append("  },")
    # Names of every priced item, for searching items you've never seen: "id^quality^name|...", one string (read
    # only when the search first needs it).
    lines.append(f"  names = {lua_string(data.get('names') or '')},")
    # The best dungeons per house: {name, gold/hr, per run, minutes, levels, players, real 1/0, {{drop, copper}, ...}}
    # This week's leaderboards per dungeon: { fast = {{name, secs}, ...}, gph = {{name, copper/hr}}, gold = {...} }
    lines.append("  boards = {")
    for dname, b in sorted((data.get("boards") or {}).items()):
        parts = []
        for kind in ("fast", "gph", "gold"):
            cells = ",".join(f"{{{lua_string(n)},{int(v)}}}" for n, v in (b.get(kind) or [])[:10])
            parts.append(f"{kind} = {{{cells}}}")
        lines.append(f"    [{lua_string(dname)}] = {{ " + ", ".join(parts) + " },")
    lines.append("  },")
    # The weekly dungeon competition, for the home window's one-line notice (12/20/2026); left out when there's none.
    c = data.get("competition")
    if isinstance(c, dict) and c.get("dungeon") and c.get("prize"):
        text = lambda k: lua_string(str(c.get(k) or "").replace("|", ""))
        lines.append(f"  competition = {{ dungeon = {text('dungeon')}, prize = {text('prize')}, open = {text('open_to')}, "
                     f"starts = {int(c['starts'])}, ends = {int(c['ends'])} }},")
    # Raid consumables by class and spec, for 2.0's Raid page (12/21/2026): see addon_raid in update_data.py.
    r = data.get("raid")
    if isinstance(r, dict) and r.get("items") and r.get("specs"):
        num = lambda x: f"{float(x):g}"
        lines.append(f"  raid = {{ hours = {num(r.get('hours') or 4)},")
        lines.append("    items = {")
        for iid, v in sorted(r["items"].items(), key=lambda kv: int(kv[0])):
            clean = lambda x: str(x or "").replace("|", "/")
            lines.append(f"      [{int(iid)}] = {{ {lua_string(clean(v[0]))}, {int(v[1])}, {lua_string(clean(v[2]))}, {num(v[3] or 0)}, {lua_string(v[4])}, {int(v[5])} }},")
        lines.append("    },")
        lines.append("    specs = {")
        for cls, spec, role, rows in r["specs"]:
            cells = ",".join(f"{{{int(a)},{int(b)},{int(c)}}}" for a, b, c in rows)
            lines.append(f"      {{ {lua_string(cls)}, {lua_string(spec)}, {lua_string(role)}, {{{cells}}} }},")
        lines.append("    },")
        cells = ",".join(f"[{int(k)}]={{{','.join(str(int(i)) for i in v)}}}" for k, v in sorted((r.get("subs") or {}).items(), key=lambda kv: int(kv[0])))
        lines.append(f"    subs = {{{cells}}},")
        # what each is made of, for craft requests: { [item] = "made:material*count+..." }
        made = {k: v for k, v in (r.get("recipes") or {}).items() if re.fullmatch(r"\d+:\d+\*\d+(\+\d+\*\d+)*", str(v))}
        cells = ",".join(f'[{int(k)}]="{v}"' for k, v in sorted(made.items(), key=lambda kv: int(kv[0])))
        lines.append(f"    recipes = {{{cells}}},")
        lines.append("    prices = {")
        for key, text in sorted((r.get("prices") or {}).items()):
            if _safe_cells(text, ",", 2):
                lines.append(f"      [{lua_string(key)}] = \"{text}\",")
        lines.append("    },")
        lines.append("  },")
    # Dungeons farmed alone, from players' own solo runs (12/29/2026): {name, copper/hr (0: too few runs), a run, minutes, runs,
    # players, { CLASS = {the same five} }}, and how many of those runs kill each boss, in percent.
    solo = data.get("solo") or {}
    if solo.get("rows"):
        five = lambda r: ",".join(str(int(x)) for x in r[:5])
        lines.append("  solo = {")
        for key, rows in sorted(solo["rows"].items()):
            cells = []
            for r in rows:
                by = ",".join(f"{c}={{{five(v)}}}" for c, v in sorted((r[6] or {}).items()) if re.fullmatch(r"[A-Z]{4,12}", c))
                cells.append(f"{{{lua_string(r[0])},{five(r[1:6])},{{{by}}}}}")
            lines.append(f"    [{lua_string(key)}] = {{{','.join(cells)}}},")
        lines.append("  },")
        lines.append("  soloKills = {")
        for name, kills in sorted((solo.get("kills") or {}).items()):
            lines.append(f"    [{lua_string(name)}] = {{{','.join(f'{{{lua_string(b)},{int(n)}}}' for b, n in kills)}}},")
        lines.append("  },")
    lines.append("  dungeons = {")
    for key, rows in sorted((data.get("dungeons") or {}).items()):
        cells = []
        for r in rows or []:
            drops = ",".join(f"{{{lua_string(n)},{int(v)}}}" for n, v in (r[7] if len(r) > 7 else []))
            cells.append(f"{{{lua_string(r[0])},{int(r[1])},{int(r[2])},{int(r[3])},{lua_string(r[4])},{int(r[5])},{int(r[6])},{{{drops}}}}}")
        lines.append(f"    [{lua_string(key)}] = {{{','.join(cells)}}},")
    lines.append("  },")
    lines.append("}")
    return "\n".join(lines) + "\n"


def load(source):
    if source.startswith("http"):
        # Ask past the site's cache for the newest file (GitHub Pages caches files for up to 10 minutes).
        import time
        url = source + ("&" if "?" in source else "?") + f"t={int(time.time())}"
        request = urllib.request.Request(url, headers={"User-Agent": "margin-release", "Cache-Control": "no-cache"})
        with urllib.request.urlopen(request, timeout=60) as response:
            return json.load(response)
    return json.loads(Path(source).read_text(encoding="utf-8"))


def write_europe(source=SOURCE_EU):
    """Writes PricesEU.lua. Without it (its part of the hourly update failed for days) the repo's empty file goes out and
    European players see the US prices: never a reason to hold a release back. Only into an addon that reads it: the daily
    price releases put today's prices in the last released version, which may be older than this script."""
    if OUT_EU.name not in (OUT_EU.parent / "MarginScanner.toc").read_text(encoding="utf-8").split():
        print(f"No {OUT_EU.name}: this version of the addon doesn't read it.")
        return False
    try:
        return write_prices(source, OUT_EU, True, 48)
    except Exception as err:
        print(f"WARNING: Europe's prices skipped: {err}")
        return False


def write_prices(source=DEFAULT_SOURCE, out=None, europe=False, hours=6):
    """Writes Prices.lua. Returns True when it worked; on failure the existing file is kept."""
    out = out or OUT
    try:
        data = load(source)
        if not data.get("prices"):
            raise ValueError("the price file has no prices")
        # a release labelled with today's date must carry today's prices: over 6 hours old means the hourly
        # update has stalled (the release waits and tries again on a later start)
        import datetime
        try:
            made = datetime.datetime.strptime(str(data.get("updated")), "%Y-%m-%dT%H:%M:%SZ").replace(tzinfo=datetime.timezone.utc)
        except ValueError:
            made = None
        if made and (datetime.datetime.now(datetime.timezone.utc) - made).total_seconds() > hours * 3600:
            raise ValueError(f"the prices are from {data.get('updated')}, over {hours} hours old")
    except Exception as err:
        print(f"WARNING: could not update {out.name} from {source}: {err}. Keeping the existing file.")
        return False
    out.write_text(to_lua(data, wants_extras(), europe), encoding="utf-8")
    print(f"{out.name}: {len(data.get('houses') or [])} houses, dated {str(data.get('updated'))[:10]} "
          f"({out.stat().st_size // 1024} KB).")
    return True


if __name__ == "__main__":
    if len(sys.argv) < 2:
        write_europe()
    sys.exit(0 if write_prices(sys.argv[1] if len(sys.argv) > 1 else DEFAULT_SOURCE) else 1)
