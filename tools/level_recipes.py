"""The addon's leveling data (addon/MarginScanner/MarginLevels.lua): for every recipe with a known skill, when it can be
learned, when it turns yellow and gray, what it takes and what a vendor pays for what it makes.

    python3 tools/level_recipes.py            # after a big patch, or when recipes changed: read the diff

Facts only: the recipes are margintools.app's own list, the skill colors are the game's own table (SkillLineAbility) and
vendor prices the item table, both read from wago.tools. No guide's route or text is used: the addon works the way out
itself from today's prices."""
import csv
import gzip
import io
import json
import os
import sys
import tempfile
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "addon/MarginScanner/MarginLevels.lua"
BUILD = "1.60.1.71619"
WAGO = "https://wago.tools/db2/%s/csv?build=" + BUILD
LINES = {"171": "Alchemy", "164": "Blacksmithing", "333": "Enchanting", "202": "Engineering", "165": "Leatherworking",
         "197": "Tailoring", "185": "Cooking"}
# One craft every day or two: never a way to level.
COOLDOWN = {14342, 12360, 3577, 6037, 7068, 7076, 7078, 7080, 7082, 12803, 12808, 15846, 17771}


def get(url):
    req = urllib.request.Request(url, headers={"User-Agent": "margin-tools", "Accept-Encoding": "gzip"})
    with urllib.request.urlopen(req, timeout=120) as r:
        body = r.read()
        return gzip.decompress(body) if r.headers.get("Content-Encoding") == "gzip" else body


def table(name, extra=""):
    """A game table, kept for a day so a second run doesn't fetch it again."""
    at = Path(tempfile.gettempdir()) / ("margin_%s_%s.csv" % (name, BUILD))
    if not at.exists():
        at.write_bytes(get(WAGO % name + extra))
    return list(csv.DictReader(io.StringIO(at.read_text(encoding="utf8"))))


def build(recipes, ability, effect, names, vendor):
    makes = {e["SpellID"]: int(e["EffectItemType"]) for e in effect if int(e["EffectItemType"] or 0) > 0}
    out, counts = {}, {}
    for prof in recipes:
        line = next((k for k, v in LINES.items() if v == prof["name"]), None)
        if not line:
            continue
        by_item, by_name = {}, {}
        for s in ability:
            low, high = int(s["TrivialSkillLineRankLow"]), int(s["TrivialSkillLineRankHigh"])
            if s["SkillLine"] == line and high > 0:
                if s["Spell"] in makes:
                    by_item.setdefault(makes[s["Spell"]], (low, high))
                by_name.setdefault(names.get(s["Spell"], ""), (low, high))
        rows = []
        for x in prof["recipes"]:
            item = x.get("item_id") or 0
            colors = by_name.get(x["name"]) or by_item.get(item)
            learn, src = x.get("skill"), x.get("src") or {}
            taught = 1 if src.get("t") or src.get("a") else int(x.get("pattern") or 0)   # else the recipe's own item
            if not x.get("reagents"):
                continue
            if not (colors and learn) or item in COOLDOWN or colors[1] <= learn:   # no way to level, but its tooltip needs it
                if not item:
                    continue
                learn, colors = learn or 0, (0, 0)
            mats = "+".join("%d*%d" % (g["id"], g["qty"]) for g in x["reagents"])
            name = "" if item else x["name"]
            rows.append((learn, "%d:%d:%d:%d:%d:%d:%d:%s:%s" % (item, int(x.get("qty") or 1), learn, max(colors[0], learn) if colors[1] else 0, colors[1], vendor.get(item, 0), taught, mats, name)))
        rows.sort()
        out[prof["name"]] = "|".join(r[1] for r in rows)
        taught = [r[1].split(":")[6] for r in rows]
        counts[prof["name"]] = (len(rows), taught.count("1"), sum(1 for t in taught if t not in "01"))
    return out, counts


def teachers(recipes, out, effect, item_effect, item_x):
    """Which item teaches a craft, for the recipe items the recipes themselves don't name (Hyjal's plans): the item's "learn"
    effect is a spell, and that spell makes the craft. Left out where a craft can be made in two ways: which one isn't known."""
    makes = {e["SpellID"]: int(e["EffectItemType"] or 0) for e in effect}
    learns = {e["ID"]: e["SpellID"] for e in item_effect if e["TriggerType"] == "6"}
    known, ways = set(), {}
    for prof in recipes:
        if prof["name"] not in out:
            continue
        for x in prof["recipes"]:
            known.add(int(x.get("pattern") or 0))
            if x.get("item_id") and x.get("reagents"):
                mats = tuple(sorted((g["id"], g["qty"]) for g in x["reagents"]))
                ways.setdefault(x["item_id"], {})[(int(x.get("qty") or 1), mats)] = prof["name"]
    found = {}
    for x in item_x:
        item, craft = int(x["ItemID"]), makes.get(learns.get(x["ItemEffectID"]), 0)
        if craft and item not in known and len(ways.get(craft, ())) == 1:
            found.setdefault(next(iter(ways[craft].values())), set()).add((item, craft))
    return {prof: "+".join("%d*%d" % pair for pair in sorted(pairs)) for prof, pairs in found.items()}


def crates():
    """The Waylaid Crates (data/crates.json), a line each: name:favor:what fills it (one of them)."""
    src = json.loads((ROOT / "data/crates.json").read_text(encoding="utf8"))["crates"]
    return "|".join("%s:%d:%s" % (c["name"], c["favor"], "+".join("%d*%d" % (b[0], b[1]) for b in c["bundles"])) for c in src)


def write(out, taught):
    text = ["-- Written by tools/level_recipes.py: don't edit by hand. Each recipe: item (0: an enchant), how many it makes, the skill",
            "-- to learn it, to turn yellow, to turn gray (0: no way to level, a cooldown or its skill isn't known), what a vendor pays for one, 1 when a trainer teaches it (else the item that",
            "-- does, or 0), materials, an enchant's name.",
            "local ns = select(2, ...)", "ns.MarginLevelRecipes = {"]
    for prof in sorted(out):
        text.append('  ["%s"] = "%s",' % (prof, out[prof].replace('"', "'")))
    text.append("}")
    text.append("-- More recipe items and the craft each teaches (item*craft), from the game's own tables.")
    text.append("ns.MarginRecipeItems = {")
    for prof in sorted(taught):
        text.append('  ["%s"] = "%s",' % (prof, taught[prof]))
    text.append("}")
    text.append("-- Waylaid Crates, from data/crates.json: name, its Favor, and what fills it (one of them).")
    text.append('ns.MarginCrateList = "%s"' % crates())
    OUT.write_text("\n".join(text) + "\n", encoding="utf8", newline="\n")


def main():
    data = json.loads(get("https://margintools.app/recipes.json"))
    items = {int(i["ID"]): int(i["SellPrice"] or 0) for i in table("ItemSparse")}
    effect = table("SpellEffect", "&filter[Effect]=24")
    out, counts = build(data["professions"], table("SkillLineAbility"), effect,
                        {s["ID"]: s["Name_lang"] for s in table("SpellName")}, items)
    more = teachers(data["professions"], out, effect, table("ItemEffect"), table("ItemXItemEffect"))
    write(out, more)
    for prof, (n, taught, sold) in sorted(counts.items()):
        print("%-15s %4d recipes, %3d from trainers, %3d from a recipe item" % (prof, n, taught, sold))
    print("%d more recipe items" % sum(t.count("*") for t in more.values()))
    print("%d bytes" % OUT.stat().st_size)


if __name__ == "__main__":
    sys.exit(main())
