"""Dungeon loot: thrown weapons drop one at a time in Forever (the old database gives stacks of up to 200), in
dungeons/dungeon_loot.json, in the extractor that builds it, and in what build_dungeons makes of it.
Run with: python3 tests/data/test_dungeon_loot.py (from the repo root)."""
import json, pathlib, sys, tempfile
ROOT = pathlib.Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT))
sys.path.insert(0, str(ROOT / "dungeons"))
import update_data as u
import extract_dungeons as x

fails = 0
def check(name, ok, detail=None):
    global fails
    if not ok:
        fails += 1
        print("FAIL: " + name + ("" if detail is None else f"  ({detail})"))

AXE = "13173"   # Flightblade Throwing Axe: 137.5 a clear made Lower Blackrock Spire read 816g (12/20/2026)
src = json.load(open(ROOT / "dungeons" / "dungeon_loot.json", encoding="utf-8"))
game, _ = u.load_game_items()
check("the game scan knows the axe", game[AXE][5] == "INVTYPE_THROWN" and game[AXE][0] > 10000, game.get(AXE))

# The data: nothing you wear or wield drops by the stack (ammo does: it still sells for copper each)
places = src["dungeons"] + [f for f in src["farms"] if f.get("drops")]
seen = 0
for d in places:
    for item_id, count in d["drops"].items():
        row = game.get(item_id)
        slot = str(row[5]) if row else ""
        if slot == "INVTYPE_THROWN":
            seen += 1
            check(f"{d['name']}: {row[6]} is at most one a clear", count <= 1, count)
        elif slot and slot not in ("INVTYPE_AMMO", "INVTYPE_NON_EQUIP_IGNORE", "INVTYPE_NON_EQUIP", "INVTYPE_BAG"):
            check(f"{d['name']}: {row[6]} isn't counted by the stack", count <= 10, count)
check("the axe is in the dungeon and the solo farm", seen == 2, seen)

# The extractor: a stack of a thrown weapon is one, straight from a creature or through a reference; ammo stays a stack
def row(item, chance, group, low, high):
    return {"item": item, "chance": chance, "group": group, "min": low, "max": high}
tables = {"single": {1}, "reference": {7: [row(1, 50.0, 0, 75, 200)]},
          "creature": {5: [row(1, 100.0, 0, 75, 200), row(2, 100.0, 0, 10, 20)], 6: [row(99, 100.0, 0, -7, 1)]}}
check("thrown one, ammo a stack", dict(x.loot_ev(tables, "creature", 5)) == {1: 1.0, 2: 15.0}, dict(x.loot_ev(tables, "creature", 5)))
check("thrown through a reference", dict(x.loot_ev(tables, "creature", 6)) == {1: 0.5}, dict(x.loot_ev(tables, "creature", 6)))

# What the site shows: with nothing listed, Lower Blackrock Spire is worth its vendor loot and gold, the axe once
u.SITE_DIR = pathlib.Path(tempfile.mkdtemp())
u.build_dungeons({"1:113": []}, {}, "now")
out = json.load(open(u.SITE_DIR / "dungeons.json", encoding="utf-8"))
for kind, house, name, most in (("dungeons", "houses", "Blackrock Spire: Lower", 200), ("farms", "farm_houses", "Lower Blackrock Spire bosses and chests", 40)):
    i = [d["name"] for d in out[kind]].index(name)
    total, _ah, _vendor, _gold, top = out[house]["1:113"][i]
    check(f"{name}: believable with no listings", 0 < total < most * 10000, total)
    check(f"{name}: the axe counts once", all(v <= game[AXE][0] for item, _n, v in top if str(item) == AXE), top)

print("dungeon loot:", "FAILED" if fails else "ok")
sys.exit(1 if fails else 0)
