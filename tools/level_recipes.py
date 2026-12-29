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
            if not (colors and learn and x.get("reagents")) or item in COOLDOWN or colors[1] <= learn:
                continue
            taught = 1 if src.get("t") or src.get("a") else int(x.get("pattern") or 0)   # else the recipe's own item
            mats = "+".join("%d*%d" % (g["id"], g["qty"]) for g in x["reagents"])
            name = "" if item else x["name"]
            rows.append((learn, "%d:%d:%d:%d:%d:%d:%d:%s:%s" % (item, int(x.get("qty") or 1), learn, max(colors[0], learn), colors[1], vendor.get(item, 0), taught, mats, name)))
        rows.sort()
        out[prof["name"]] = "|".join(r[1] for r in rows)
        taught = [r[1].split(":")[6] for r in rows]
        counts[prof["name"]] = (len(rows), taught.count("1"), sum(1 for t in taught if t not in "01"))
    return out, counts


def write(out):
    text = ["-- Written by tools/level_recipes.py: don't edit by hand. Each recipe: item (0: an enchant), how many it makes, the skill",
            "-- to learn it, to turn yellow, to turn gray, what a vendor pays for one, 1 when a trainer teaches it (else the item that",
            "-- does, or 0), materials, an enchant's name.",
            "MarginLevelRecipes = {"]
    for prof in sorted(out):
        text.append('  ["%s"] = "%s",' % (prof, out[prof].replace('"', "'")))
    text.append("}")
    OUT.write_text("\n".join(text) + "\n", encoding="utf8", newline="\n")


def main():
    data = json.loads(get("https://margintools.app/recipes.json"))
    items = {int(i["ID"]): int(i["SellPrice"] or 0) for i in table("ItemSparse")}
    out, counts = build(data["professions"], table("SkillLineAbility"), table("SpellEffect", "&filter[Effect]=24"),
                        {s["ID"]: s["Name_lang"] for s in table("SpellName")}, items)
    write(out)
    for prof, (n, taught, sold) in sorted(counts.items()):
        print("%-15s %4d recipes, %3d from trainers, %3d from a recipe item" % (prof, n, taught, sold))
    print("%d bytes" % OUT.stat().st_size)


if __name__ == "__main__":
    sys.exit(main())
