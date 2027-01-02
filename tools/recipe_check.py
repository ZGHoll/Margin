"""Margin's recipes against the game's own tables: what Blizzard's web data gets wrong goes into data/recipe_fixes.json,
which update_data.py puts right every hour.

    python3 tools/recipe_check.py            # after a patch that changes recipes: read the diff, then commit it

Blizzard's web data is behind or off in four ways (found 12/31/2026): a material that isn't needed any more is still
listed, with no amount; bombs that come out as 2 to 4 are listed as 1; about 250 recipes are for items this game doesn't
have (left over from Season of Discovery, or not out yet); and it has no skill levels: Forever's trainers teach many
crafts 25 points earlier than vanilla's, where our numbers came from.
Facts only. What a craft takes and makes: the game's tables on wago.tools. What trainers ask, and which items Blizzard's
servers know: what players' games were sent, from EG Link's open data (github.com/JIVESCORP/eg-link-output-wowf, CC BY
4.0, by Efficient Games). A trainer's number beats a recipe item's: the Gilded Slippers' pattern says 140, trainers teach
them at 150. Every fix says what we show without it and what's right: it does nothing once the first has changed."""
import csv
import gzip
import io
import json
import re
import sys
import tempfile
import urllib.request
from collections import Counter, defaultdict
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "data/recipe_fixes.json"
BUILD = "1.60.1.71619"
SITE = "https://margintools.app/"
LINES = {"171": "Alchemy", "164": "Blacksmithing", "333": "Enchanting", "202": "Engineering", "165": "Leatherworking",
         "197": "Tailoring", "185": "Cooking"}
EG = "JIVESCORP/eg-link-output-wowf"
LIVE_FROM = 70790       # the first version after the beta: trainers changed before that
ITEMS_FROM = 71346      # item answers: the newest versions are enough
ABOUT = ("Written by tools/recipe_check.py: what Blizzard's web data gets wrong about recipes, checked against the game's own tables. "
         "By recipe id. made: [name, what it says, [fewest, most]]. materials: [name, {item id: [item, what it says, what's right (0: not needed)]}]. "
         "skills: [name, what we had, what a trainer (else the recipe item) asks]. gone: [name, item id], recipes for items Blizzard's servers say don't exist, "
         "left out unless one is for sale. bound: materials that bind when picked up, so nobody can sell you one. Trainers and item answers: Efficient Games (https://efficient.games), CC BY 4.0.")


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


def eg_live():
    """({spell id: the skill trainers ask}, {item id: True when Blizzard's servers know it, False when they say no}), each
    from the newest version of the game that has it."""
    tree = json.loads(get("https://api.github.com/repos/%s/git/trees/HEAD?recursive=1" % EG))["tree"]
    found = {}
    for x in tree:
        m = re.match(r"data/wowf/1\.60\.1\.(\d+)/(trainers|item_hotfixes\.enUS)\.json$", x["path"])
        if m and int(m[1]) >= (LIVE_FROM if m[2] == "trainers" else ITEMS_FROM):
            found[(int(m[1]), m[2])] = "https://raw.githubusercontent.com/%s/HEAD/%s" % (EG, x["path"])
    order = sorted(found)
    with ThreadPoolExecutor(6) as pool:
        files = dict(zip(order, pool.map(lambda k: json.loads(get(found[k])), order)))
    rank, item = {}, {}
    for key in order:   # (oldest first: a newer version's answer replaces an older one's)
        if key[1] == "trainers":
            for trainer in files[key]["trainers"].values():
                for spell, s in trainer["services"].items():
                    if s.get("skillRank"):
                        rank[spell] = s["skillRank"]
        else:
            for i, x in files[key]["items"].items():
                item[int(i)] = x["status"] == "valid"
    return rank, item


PARTS = ("made", "materials", "skills", "gone", "bound")


def check(professions, t, for_sale, trainer, rank, known):
    """What's wrong, as in data/recipe_fixes.json. t: the game's tables by name; for_sale: item ids seen at an auction
    house; trainer(profession, recipe): True when its skill was read at a trainer in Zach's game; rank, known: eg_live()."""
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
    out = {"made": {}, "materials": {}, "skills": {}, "gone": {}, "bound": {}}
    for prof in professions:   # materials that bind when picked up (or are a quest's): nobody can sell you one
        for g in (g for r in prof["recipes"] for g in r["reagents"]):
            if g["id"] in items and items[g["id"]].get("Bonding") in ("1", "4") and g["id"] not in for_sale:
                out["bound"][str(g["id"])] = name(g["id"])
    for prof in professions:
        for r in prof["recipes"]:
            row = ability.get(str(r["id"]))
            if not row or LINES.get(row["SkillLine"]) != prof["name"]:
                continue
            spell, rid, item = row["Spell"], str(r["id"]), r.get("item_id")
            teachers = [i for i in taught.get(spell, []) if i in items and "OLD" not in items[i]["Display_lang"]]
            none = lambda i: i not in items and known.get(i) is False and i not in for_sale   # (missing from the table alone proves nothing: Demon Forged Breastplate is)
            if item and none(item) or any(none(g["id"]) for g in r["reagents"]) and item not in for_sale:
                out["gone"][rid] = [r["name"], item or 0]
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
            if spell in rank:
                if r.get("skill") != rank[spell] or r.get("skill_note"):   # (the same number: no "?" on the site any more)
                    out["skills"][rid] = [r["name"], r.get("skill"), rank[spell]]
            elif ranks and r.get("skill") not in ranks and not trainer(prof["name"], r):
                out["skills"][rid] = [r["name"], r.get("skill"), ranks[0]]
    return out


def merge(old, new, real=()):
    """The site's recipes already have the last fixes in them, so a second run can't see those: they stay, and do nothing
    once our own data is right. One that changed again keeps what we'd show without it. real: item ids the game has by now."""
    for part in ("made", "materials", "skills", "gone"):
        for rid, fix in (old.get(part) or {}).items():
            now = new[part].get(rid)
            if part == "gone" and fix[1] in real:
                continue
            if now is None:
                new[part][rid] = fix
            elif part in ("made", "skills"):
                new[part][rid] = [now[0], fix[1], now[2]]
            elif part == "materials":
                new[part][rid] = [now[0], {**fix[1], **{i: [x[0], fix[1][i][1] if i in fix[1] else x[1], x[2]] for i, x in now[1].items()}}]
    return {part: dict(sorted(new.get(part, {}).items(), key=lambda kv: int(kv[0]))) for part in PARTS}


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
    rank, known = eg_live()
    old = json.loads(OUT.read_text(encoding="utf8")) if OUT.exists() else {}
    real = {int(x["ID"]) for x in t["ItemSparse"]} | {i for i, yes in known.items() if yes}
    fixes = merge(old, check(professions, t, for_sale, trainer, rank, known), real)
    lines = ['{', ' "_about": %s,' % json.dumps(ABOUT), ' "build": "%s",' % BUILD]
    for n, part in enumerate(PARTS):
        rows = ['  %s: %s' % (json.dumps(k), json.dumps(v, ensure_ascii=False)) for k, v in fixes[part].items()]
        lines += [' "%s": {' % part, ",\n".join(rows), " }" + ("," if n < len(PARTS) - 1 else "")]
    OUT.write_text("\n".join(lines) + "\n}\n", encoding="utf8", newline="\n")
    print({k: len(v) for k, v in fixes.items()}, "of", sum(len(p["recipes"]) for p in professions), "recipes")


if __name__ == "__main__":
    main()
