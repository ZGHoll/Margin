"""Margin's recipes against the game's own tables: what Blizzard's web data gets wrong goes into data/recipe_fixes.json,
which update_data.py puts right every hour.

    python3 tools/recipe_check.py            # after a patch that changes recipes: read the diff, then commit it

Blizzard's web data is behind or off in four ways (found 12/31/2026): a material that isn't needed any more is still
listed, with no amount; bombs that come out as 2 to 4 are listed as 1; about 250 recipes are left over from Season of
Discovery, for items this game doesn't have; and some skill numbers changed on the recipe item since they were read.
Facts only, from the game's tables on wago.tools. Every fix says what the web data shows now and what's right: it does
nothing once Blizzard's own data is, so nothing has to be taken out by hand."""
import csv
import gzip
import io
import json
import re
import sys
import tempfile
import urllib.request
from collections import Counter, defaultdict
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "data/recipe_fixes.json"
BUILD = "1.60.1.71619"
SITE = "https://margintools.app/"
LINES = {"171": "Alchemy", "164": "Blacksmithing", "333": "Enchanting", "202": "Engineering", "165": "Leatherworking",
         "197": "Tailoring", "185": "Cooking"}
# Item numbers Season of Discovery used. Older and newer ones can be missing from the table and still be real
# (Demon Forged Breastplate is), so only these are ever called leftovers.
LEFTOVER = range(200000, 245000)
ABOUT = ("Written by tools/recipe_check.py: what Blizzard's web data gets wrong about recipes, checked against the game's own tables. "
         "By recipe id. made: [name, what it says, [fewest, most]]. materials: [name, {item id: [item, what it says, what's right (0: not needed)]}]. "
         "skills: [name, what we had, what the recipe item says]. gone: recipes for items the game doesn't have, left out unless one is for sale.")


def get(url):
    req = urllib.request.Request(url, headers={"User-Agent": "margin-tools", "Accept-Encoding": "gzip"})
    with urllib.request.urlopen(req, timeout=120) as r:
        body = r.read()
        return gzip.decompress(body) if r.headers.get("Content-Encoding") == "gzip" else body


def table(name):
    at = Path(tempfile.gettempdir()) / ("margin_%s_%s.csv" % (name, BUILD))
    if not at.exists():
        at.write_bytes(get("https://wago.tools/db2/%s/csv?build=%s" % (name, BUILD)))
    return list(csv.DictReader(io.StringIO(at.read_text(encoding="utf8"))))


def check(professions, t, for_sale, trainer):
    """What's wrong, as in data/recipe_fixes.json. t: the game's tables by name; for_sale: item ids seen at an auction
    house; trainer(profession, recipe): True when its skill was read at a trainer in game (nothing is truer)."""
    ability = {x["ID"]: x for x in t["SkillLineAbility"]}
    items = {int(x["ID"]): x for x in t["ItemSparse"]}
    name = lambda i: items[i]["Display_lang"] if i in items else str(i)
    needs, makes, taught = {}, {}, defaultdict(list)
    for x in t["SpellReagents"]:
        sums = Counter()
        for n in range(8):
            if int(x["Reagent_%d" % n]) > 0:
                sums[int(x["Reagent_%d" % n])] += int(x["ReagentCount_%d" % n])
        needs[x["SpellID"]] = sums
    for x in t["SpellEffect"]:
        if int(x["EffectItemType"] or 0) > 0 and x["Effect"] in ("24", "157"):
            makes.setdefault(x["SpellID"], (float(x["EffectBasePointsF"] or 0), float(x["Variance"] or 0)))
    effect = {x["ID"]: x["SpellID"] for x in t["ItemEffect"]}
    for x in t["ItemXItemEffect"]:
        if x["ItemEffectID"] in effect:
            taught[effect[x["ItemEffectID"]]].append(int(x["ItemID"]))
    out = {"made": {}, "materials": {}, "skills": {}, "gone": {}}
    for prof in professions:
        for r in prof["recipes"]:
            row = ability.get(str(r["id"]))
            if not row or LINES.get(row["SkillLine"]) != prof["name"]:
                continue
            spell, rid, item = row["Spell"], str(r["id"]), r.get("item_id")
            teachers = [i for i in taught.get(spell, []) if i in items and "OLD" not in items[i]["Display_lang"]]
            if item and item in LEFTOVER and item not in items and not r.get("src") and not any(i in for_sale for i in [item, *teachers]):
                out["gone"][rid] = r["name"]
                continue
            base, spread = makes.get(spell, (0, 0))
            low, high = round(base - base * spread / 2), round(base + base * spread / 2)
            if base > 0 and (low != high or low != r["qty"]) and low >= 1 and not r.get("made") == [low, high]:
                out["made"][rid] = [r["name"], r["qty"], [low, high]]
            if spell in needs:
                ours, theirs = Counter(), needs[spell]
                for g in r["reagents"]:
                    ours[g["id"]] += g["qty"]
                wrong = {str(i): [name(i), ours.get(i, 0), theirs.get(i, 0)] for i in sorted(set(ours) | set(theirs)) if ours.get(i, 0) != theirs.get(i, 0)}
                if wrong:
                    out["materials"][rid] = [r["name"], wrong]
            ranks = sorted({int(items[i]["RequiredSkillRank"]) for i in teachers if int(items[i]["RequiredSkill"] or 0) and int(items[i]["RequiredSkillRank"] or 0)})
            if ranks and r.get("skill") not in ranks and not trainer(prof["name"], r):
                out["skills"][rid] = [r["name"], r.get("skill"), ranks[0]]
    return out


def merge(old, new):
    """The site's recipes already have the last fixes in them, so a second run can't see those: they stay, and do
    nothing once Blizzard's own data is right."""
    for part in ("made", "materials", "skills", "gone"):
        for rid, fix in (old.get(part) or {}).items():
            new[part].setdefault(rid, fix)
    return {part: dict(sorted(new[part].items(), key=lambda kv: int(kv[0]))) for part in ("made", "materials", "skills", "gone")}


def main():
    sys.path.insert(0, str(ROOT))
    import update_data as u
    professions = json.loads(get(SITE + "recipes.json"))["professions"]
    prices = json.loads(get(SITE + "data.json"))["prices"]
    for_sale = {int(i) for house in prices.values() for i in house} | {int(i) for i in re.findall(r'"(\d{3,6})":', get(SITE + "sales.json").decode("utf8"))}
    seen = u.load_game_skills()

    def trainer(prof, r):
        found = seen.get(("i", str(r.get("item_id")))) or seen.get(("n", u.normalize_name(r["name"])))
        return bool(found and found[0] == prof and found[2] == "trainer")
    t = {n: table(n) for n in ("SkillLineAbility", "SpellReagents", "SpellEffect", "ItemSparse", "ItemEffect", "ItemXItemEffect")}
    old = json.loads(OUT.read_text(encoding="utf8")) if OUT.exists() else {}
    fixes = merge(old, check(professions, t, for_sale, trainer))
    lines = ['{', ' "_about": %s,' % json.dumps(ABOUT), ' "build": "%s",' % BUILD]
    for n, part in enumerate(("made", "materials", "skills", "gone")):
        rows = ['  %s: %s' % (json.dumps(k), json.dumps(v, ensure_ascii=False)) for k, v in fixes[part].items()]
        lines += [' "%s": {' % part, ",\n".join(rows), " }" + ("," if n < 3 else "")]
    OUT.write_text("\n".join(lines) + "\n}\n", encoding="utf8", newline="\n")
    print({k: len(v) for k, v in fixes.items()}, "of", sum(len(p["recipes"]) for p in professions), "recipes")


if __name__ == "__main__":
    main()
