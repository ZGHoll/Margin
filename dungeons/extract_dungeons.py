"""
Builds dungeons/dungeon_loot.json from a CMaNGOS classic-db dump (GPL-3.0): for each 5-player dungeon (and wing),
what an average full clear drops (expected count of each item, from the loot tables and drop chances),
the gold looted from mobs, and the mobs' total health (for the time estimate).

  python dungeons/extract_dungeons.py ClassicDB_1_12_1_z2815.sql.gz
"""
import gzip
import json
import math
import sys
from collections import defaultdict
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / "routes"))
from extract_spawns import table_rows  # noqa: E402

# name, map id, level range, wing bosses (creature names; spawns go to the nearest listed boss's wing)
DUNGEONS = [
    ("Ragefire Chasm", 389, "13-18", None),
    ("Wailing Caverns", 43, "17-24", None),
    ("The Deadmines", 36, "17-26", None),
    ("Shadowfang Keep", 33, "22-30", None),
    ("Blackfathom Deeps", 48, "24-32", None),
    ("The Stockade", 34, "24-32", None),
    ("Gnomeregan", 90, "29-38", None),
    ("Razorfen Kraul", 47, "29-38", None),
    ("Scarlet Monastery", 189, "26-45", {
        "Graveyard": ["Interrogator Vishas", "Bloodmage Thalnos"],
        "Library": ["Houndmaster Loksey", "Arcanist Doan"],
        "Armory": ["Herod"],
        "Cathedral": ["Scarlet Commander Mograine", "High Inquisitor Whitemane", "High Inquisitor Fairbanks"]}),
    ("Razorfen Downs", 129, "37-46", None),
    ("Uldaman", 70, "41-51", None),
    ("Zul'Farrak", 209, "42-50", None),
    ("Maraudon", 349, "46-55", None),
    ("Sunken Temple", 109, "50-56", None),
    ("Blackrock Depths", 230, "52-60", None),
    ("Blackrock Spire", 229, "55-60", {
        "Lower": ["Highlord Omokk", "Shadow Hunter Vosh'gajin", "War Master Voone", "Mother Smolderweb",
                  "Urok Doomhowl", "Quartermaster Zigris", "Halycon", "Gizrul the Slavener", "Overlord Wyrmthalak"],
        "Upper": ["Pyroguard Emberseer", "Solakar Flamewreath", "Warchief Rend Blackhand", "Gyth", "The Beast",
                  "General Drakkisath", "Goraluk Anvilcrack", "Jed Runewatcher"]}),
    ("Dire Maul", 429, "55-60", {
        "East": ["Zevrim Thornhoof", "Hydrospawn", "Lethtendris", "Alzzin the Wildshaper"],
        "West": ["Tendris Warpwood", "Illyanna Ravenoak", "Magister Kalendris", "Immol'thar", "Prince Tortheldrin"],
        "North": ["Guard Mol'dar", "Stomper Kreeg", "Guard Fengus", "Guard Slip'kik", "Captain Kromcrush", "King Gordok"]}),
    ("Scholomance", 289, "58-60", None),
    ("Stratholme", 329, "58-60", {
        "Live": ["Timmy the Cruel", "Malor the Zealous", "Cannon Master Willey", "Archivist Galford", "Balnazzar",
                 "The Unforgiven", "Hearthsinger Forresten"],
        "Undead": ["Baroness Anastari", "Nerub'enkan", "Maleki the Pallid", "Magistrate Barthilas",
                   "Ramstein the Gorger", "Baron Rivendare"]}),
]


def loot_ev(tables, table, entry, depth=0):
    """Expected count of each item from one roll of a loot entry (CMaNGOS rules: ungrouped rows roll on their own;
    each group gives one item, explicit chances first, the rest split evenly; negative mincount = reference)."""
    out = defaultdict(float)
    if depth > 6:
        return out
    rows = tables[table].get(entry, [])
    groups = defaultdict(list)
    for r in rows:
        groups[r["group"]].append(r)

    def add(r, p):
        if p <= 0:
            return
        if r["min"] < 0:
            sub = loot_ev(tables, "reference", -r["min"], depth + 1)
            for k, v in sub.items():
                out[k] += v * p * max(1, r["max"])
        else:
            out[r["item"]] += p * (r["min"] + max(r["min"], r["max"])) / 2

    for g, rs in groups.items():
        if g == 0:
            for r in rs:
                if r["chance"] > 0:           # negative = quest item, only with the quest
                    add(r, r["chance"] / 100)
        else:
            explicit = [r for r in rs if r["chance"] > 0]
            equal = [r for r in rs if r["chance"] == 0]
            left = max(0.0, 1 - sum(r["chance"] for r in explicit) / 100)
            for r in explicit:
                add(r, r["chance"] / 100)
            for r in equal:
                add(r, left / len(equal))
    return out


def main(path):
    opener = gzip.open if path.endswith(".gz") else open
    with opener(path, "rt", encoding="utf-8", errors="replace") as f:
        sql = f.read()
    print("read dump")

    def loot_table(name):
        t = defaultdict(list)
        for r in table_rows(sql, name):
            t[int(r[0])].append({"item": int(r[1]), "chance": float(r[2]), "group": int(r[3]),
                                 "min": int(r[4]), "max": int(r[5])})
        return t

    tables = {"creature": loot_table("creature_loot_template"), "reference": loot_table("reference_loot_template"),
              "gameobject": loot_table("gameobject_loot_template")}
    cols = None
    import re
    m = re.search(r"CREATE TABLE `creature_template` \((.*?)\) ENGINE", sql, re.S)
    cols = re.findall(r"^\s*`(\w+)`", m.group(1), re.M)
    ci = {c: i for i, c in enumerate(cols)}
    templates = {}
    for r in table_rows(sql, "creature_template"):
        templates[int(r[0])] = {
            "name": r[ci["Name"]], "level": int(r[ci["MaxLevel"]]), "rank": int(r[ci["Rank"]]),
            "hp": int(float(r[ci["MaxLevelHealth"]])), "gold": (int(r[ci["MinLootGold"]]) + int(r[ci["MaxLootGold"]])) / 2,
            "loot": int(r[ci["LootId"]]), "npc": int(r[ci["NpcFlags"]]), "type": int(r[ci["CreatureType"]]),
            "civilian": int(r[ci["Civilian"]]) if "Civilian" in ci else 0}
    m = re.search(r"CREATE TABLE `item_template` \((.*?)\) ENGINE", sql, re.S)
    icols = {c: i for i, c in enumerate(re.findall(r"^\s*`(\w+)`", m.group(1), re.M))}
    items = {}
    for r in table_rows(sql, "item_template"):
        items[int(r[0])] = {"name": r[icols["name"]], "q": int(r[icols["Quality"]]), "bind": int(r[icols["bonding"]]),
                            "sell": int(r[icols["SellPrice"]]), "class": int(r[icols["class"]])}
    gtemplates = {int(r[0]): (int(r[1]), r[3], int(r[9])) for r in table_rows(sql, "gameobject_template")}  # type, name, data1
    maps = {d[1] for d in DUNGEONS}
    spawns = defaultdict(list)
    for r in table_rows(sql, "creature"):
        if int(r[2]) in maps:
            spawns[int(r[2])].append((int(r[1]), float(r[4]), float(r[5]), float(r[6])))
    chests = defaultdict(list)
    for r in table_rows(sql, "gameobject"):
        if int(r[2]) in maps:
            g = gtemplates.get(int(r[1]))
            if g and g[0] == 3 and g[2] and g[2] in tables["gameobject"]:
                chests[int(r[2])].append((g[2], g[1], float(r[4]), float(r[5]), float(r[6])))
    print("parsed tables")

    out, used_items = [], set()
    for name, map_id, levels, wings in DUNGEONS:
        mobs = []
        for entry, x, y, z in spawns[map_id]:
            t = templates.get(entry)
            if not t or (t["npc"] & ~1) or t["type"] == 8 or t["civilian"] or t["hp"] <= 1:
                continue       # vendors, quest givers, critters, friendly townsfolk
            mobs.append((t, x, y, z))
        parts = {name: mobs}
        chest_parts = {name: chests[map_id]}
        if wings:
            anchors = []
            for wing, bosses in wings.items():
                for t, x, y, z in mobs:
                    if t["name"] in bosses:
                        anchors.append((wing, x, y, z))
            parts = {f"{name}: {w}": [] for w in wings}
            chest_parts = {f"{name}: {w}": [] for w in wings}
            for mob in mobs:
                wing = min(anchors, key=lambda a: math.dist(a[1:], mob[1:]))[0]
                parts[f"{name}: {wing}"].append(mob)
            for c in chests[map_id]:
                wing = min(anchors, key=lambda a: math.dist(a[1:], c[2:]))[0]
                chest_parts[f"{name}: {wing}"].append(c)
        for pname, pmobs in parts.items():
            drops = defaultdict(float)
            gold = hp = 0.0
            bosses, level = [], 0
            for t, *_ in pmobs:
                gold += t["gold"]
                hp += t["hp"]
                level = max(level, t["level"])
                if t["rank"] == 3 or (wings and any(t["name"] in b for b in wings.values())) or (
                        not wings and t["rank"] >= 1 and sum(1 for u, *_ in pmobs if u is t) == 1 and t["loot"]):
                    bosses.append(t["name"])
                if t["loot"]:
                    for k, v in loot_ev(tables, "creature", t["loot"]).items():
                        drops[k] += v
            for lid, cname, *_ in chest_parts[pname]:
                for k, v in loot_ev(tables, "gameobject", lid).items():
                    drops[k] += v
            keep = {}
            for k, v in drops.items():
                it = items.get(k)
                if not it or v < 0.002 or it["class"] == 12 or it["bind"] == 4:
                    continue                       # quest items
                keep[str(k)] = round(v, 4)
                used_items.add(k)
            # typical mob level: the health-weighted median, so one odd high-level mob doesn't skew it
            by_level = sorted((t["level"], t["hp"]) for t, *_ in pmobs)
            half, acc, level = hp / 2, 0, 0
            for lvl, h in by_level:
                acc += h
                if acc >= half:
                    level = lvl
                    break
            out.append({"name": pname, "map": map_id, "levels": levels, "level": level, "mobs": len(pmobs),
                        "bosses": sorted(set(bosses)), "hp": int(hp), "gold": int(gold), "drops": keep,
                        "chests": len(chest_parts[pname])})
            print(f"{pname}: {len(pmobs)} mobs, {len(set(bosses))} bosses, {int(gold) // 10000}g looted, {len(keep)} items")
    meta = {str(k): [items[k]["name"], items[k]["q"], items[k]["bind"], items[k]["sell"]] for k in sorted(used_items)}
    result = {"source": "CMaNGOS classic-db (GPL-3.0), " + Path(path).name,
              "columns_items": ["name", "quality", "binding (1 = soulbound on pickup, 2 = on equip)", "vendor pays (copper)"],
              "dungeons": out, "items": meta}
    (HERE / "dungeon_loot.json").write_text(json.dumps(result, separators=(",", ":")), encoding="utf-8")
    print(f"{len(out)} dungeons and wings, {len(meta)} items -> dungeons/dungeon_loot.json")


if __name__ == "__main__":
    main(sys.argv[1])
