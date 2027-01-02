"""What Blizzard's web data gets wrong about recipes (data/recipe_fixes.json, tools/recipe_check.py)."""
import copy, contextlib, io, json, pathlib, sys
ROOT = pathlib.Path(__file__).resolve().parents[2]
sys.path[:0] = [str(ROOT), str(ROOT / "tools")]
import update_data as u
import recipe_check as rc

fails = 0
def check(name, ok, extra=""):
    global fails
    if not ok:
        fails += 1
        print("FAIL", name, extra)

F = u.load_json(u.RECIPE_FIXES)
check("the file reads", set(F) == {"_about", "build", "made", "materials", "skills", "gone", "bound"} and len(F["gone"]) > 200 and len(F["materials"]) == 31, {k: len(v) for k, v in F.items()})
check("never a craft we know is real", not {"Demon Forged Breastplate", "Mooncloth", "Felcloth Gloves", "Runecloth Bag", "Ez-Thro Radiation Bomb"} & {v[0] for v in F["gone"].values()})
check("the ones trainers settled: the slippers and sashes keep their number, blacksmiths' go down by 25",
      not {"Gilded Slippers", "Novice Ardent's Sash"} & {v[0] for v in F["skills"].values() if v[1] != v[2]} and F["skills"].get("55481", [0, 150, 150])[2] == 150
      and next(v for v in F["skills"].values() if v[0] == "Green Iron Bracers")[1:] == [165, 140])
def quiet(f, *a):
    with contextlib.redirect_stdout(io.StringIO()):
        return f(*a)
data = [{"name": "Tailoring", "recipes": [
            {"id": 55455, "name": "Pristine Circlet", "item_id": 253955, "qty": 1.0, "reagents": [{"id": 4305, "name": "Bolt of Silk Cloth", "qty": 6}, {"id": 11082, "name": "Greater Astral Essence", "qty": 1}]},
            {"id": 6622, "name": "White Wedding Dress", "item_id": 10040, "qty": 1.0, "reagents": [{"id": 4339, "name": "Bolt of Mageweave", "qty": 5}, {"id": 8343, "name": "Heavy Silken Thread", "qty": 3}]},
            {"id": 9001, "name": "Green Iron Bracers", "item_id": 1, "qty": 1.0, "skill": 165, "skill_note": "unconfirmed", "reagents": []},
            {"id": 9002, "name": "Sure Thing", "item_id": 2, "qty": 1.0, "skill": 100, "skill_note": "unconfirmed", "reagents": []}]},
        {"name": "Engineering", "recipes": [
            {"id": 2456, "name": "Iron Grenade", "item_id": 4390, "qty": 1.0, "reagents": [{"id": 3575, "name": "Iron Bar", "qty": 1}]},
            {"id": 1, "name": "Rough Dynamite", "item_id": 4358, "qty": 2.0, "reagents": [{"id": 4357, "name": "Rough Blasting Powder", "qty": 2}]}]}]
raw = copy.deepcopy(data)
check("four put right", quiet(u.fix_recipes, data, F) == 3)
t, e = data[0]["recipes"], data[1]["recipes"]
check("a material that isn't needed any more is gone", [r["name"] for r in t[0]["reagents"]] == ["Bolt of Silk Cloth"], t[0])
check("one that was missing is there", t[1]["reagents"][-1] == {"id": 2324, "name": "Bleach", "qty": 1}, t[1])
check("a bomb that comes out as 2 to 4 counts as 3, and says so", e[0]["qty"] == 3 and e[0]["made"] == [2, 4], e[0])
check("everything else is left alone", e[1] == raw[1]["recipes"][1])
quiet(u.fix_recipes, data, F)
check("twice changes nothing more", len(t[1]["reagents"]) == 3 and len(t[0]["reagents"]) == 1 and e[0]["qty"] == 3)
later = copy.deepcopy(raw); later[0]["recipes"][0]["reagents"][1]["qty"] = 3; later[0]["recipes"][1]["reagents"].append({"id": 2324, "name": "Bleach", "qty": 2})
quiet(u.fix_recipes, later, F)
check("Blizzard's data says something new: it wins", later[0]["recipes"][0]["reagents"][1]["qty"] == 3 and later[0]["recipes"][1]["reagents"][-1]["qty"] == 2)
SK = {"skills": {"9001": ["Green Iron Bracers", 165, 140], "9002": ["Sure Thing", 100, 100]}}
check("the skill trainers ask", quiet(u.fix_recipe_skills, data, SK) == 1 and t[2]["skill"] == 140 and "skill_note" not in t[2], t[2])
check("one that was right loses its question mark", t[3]["skill"] == 100 and "skill_note" not in t[3], t[3])
t[2]["skill"] = 145
check("a newer number from the game stays", quiet(u.fix_recipe_skills, data, SK) == 0 and t[2]["skill"] == 145)

rid, (name, _) = next(iter(F["gone"].items()))
left = [{"name": "Tailoring", "recipes": [{"id": int(rid), "name": name, "item_id": 217000}, {"id": 5, "name": "Mooncloth", "item_id": 14342}]}]
one = copy.deepcopy(left)
check("a recipe for an item the game doesn't have is left out", quiet(u.drop_missing_recipes, one, {14342}, F) == 1 and [r["name"] for r in one[0]["recipes"]] == ["Mooncloth"])
one = copy.deepcopy(left)
check("unless somebody is selling one", quiet(u.drop_missing_recipes, one, {217000}, F) == 0 and len(one[0]["recipes"]) == 2)

# what nobody can sell you (Persuader was missing from the site over its Skin of Shadow: Zach, 01/01/2027)
check("Skin of Shadow and Demonic Rune can't be traded, Dark Runes can", F["bound"].get("12753") == "Skin of Shadow" and F["bound"].get("12662") == "Demonic Rune" and "20520" not in F["bound"], F["bound"])
weapons = [{"name": "Blacksmithing", "recipes": [
    {"id": 1, "name": "Persuader", "reagents": [{"id": 12360, "name": "Arcanite Bar", "qty": 15}, {"id": 12753, "name": "Skin of Shadow", "qty": 2}]},
    {"id": 2, "name": "Sageblade", "reagents": [{"id": 12360, "name": "Arcanite Bar", "qty": 12, "bound": 1}]}, {"id": 3, "name": "Odd"}]}]
check("marked in the recipe, and only there", quiet(u.mark_bound_materials, weapons, F) == 1 and weapons[0]["recipes"][0]["reagents"][1].get("bound") == 1
      and not any("bound" in g for g in (weapons[0]["recipes"][0]["reagents"][0], weapons[0]["recipes"][1]["reagents"][0])), weapons)
T = {"SkillLineAbility": [], "SpellReagents": [], "SpellEffect": [], "ItemEffect": [], "ItemXItemEffect": [],
     "ItemSparse": [{"ID": str(i), "Display_lang": n, "Bonding": b} for i, n, b in ((12360, "Arcanite Bar", "0"), (12753, "Skin of Shadow", "1"), (7, "Quest Bit", "4"), (8, "Sold After All", "1"))]}
odd = [{"name": "Blacksmithing", "recipes": [{"id": 1, "name": "X", "reagents": [{"id": i, "name": "", "qty": 1} for i in (12360, 12753, 7, 8)]}]}]
check("the check finds them in the game's table, never one that's for sale", rc.check(odd, T, {8}, lambda *a: False, {}, {})["bound"] == {"12753": "Skin of Shadow", "7": "Quest Bit"})

# where it came from: a material listed with an amount of 0 was read as 1
u.api_get = lambda *a: {"name": "Gown", "crafted_item": {"id": 20, "name": "Gown"}, "reagents": [
    {"reagent": {"id": 10, "name": "Cloth"}, "quantity": 2}, {"reagent": {"id": 11, "name": "Essence"}, "quantity": 0}, {"reagent": {"id": 12, "name": "Thread"}}]}
check("an amount of 0 isn't a material", [(g["id"], g["qty"]) for g in u.read_recipe(1, "", "", "t", "us", "n")["reagents"]] == [(10, 2), (12, 1)])

# the check itself, on a tiny copy of the game's tables
sla = lambda i, spell, line="197": {"ID": str(i), "Spell": str(spell), "SkillLine": line}
def need(spell, *mats):
    row = {"SpellID": str(spell)}
    for n in range(8):
        row["Reagent_%d" % n], row["ReagentCount_%d" % n] = (str(mats[n][0]), str(mats[n][1])) if n < len(mats) else ("0", "0")
    return row
item = lambda i, name, skill=0: {"ID": str(i), "Display_lang": name, "RequiredSkill": "197" if skill else "0", "RequiredSkillRank": str(skill)}
make = lambda spell, it, base="0", var="0": {"SpellID": str(spell), "Effect": "24", "EffectItemType": str(it), "EffectBasePointsF": base, "Variance": var}
T = {"SkillLineAbility": [sla(1, 101), sla(2, 102), sla(3, 103), sla(4, 104), sla(5, 105), sla(6, 106)],
     "SpellReagents": [need(101, (10, 2), (11, 0)), need(102, (10, 1)), need(103, (10, 1)), need(104, (10, 1)), need(105, (10, 1)), need(106, (99, 1))],
     "SpellEffect": [make(101, 20), make(102, 21, "3", "0.66666668653"), make(103, 217000), make(104, 12628), make(105, 22, "2"), make(106, 20)],
     "ItemSparse": [item(10, "Cloth"), item(11, "Essence"), item(20, "Gown"), item(21, "Bomb"), item(22, "Pair"), item(30, "Pattern: Gown", 140), item(31, "Pattern: Gown OLD", 90)],
     "ItemEffect": [{"ID": "1", "SpellID": "101"}], "ItemXItemEffect": [{"ItemEffectID": "1", "ItemID": "30"}, {"ItemEffectID": "1", "ItemID": "31"}]}
rec = lambda i, name, it, qty=1.0, mats=((10, 1),), **k: dict({"id": i, "name": name, "item_id": it, "qty": qty, "reagents": [{"id": a, "name": "", "qty": b} for a, b in mats]}, **k)
P = [{"name": "Tailoring", "recipes": [rec(1, "Gown", 20, mats=((10, 2), (11, 1)), skill=150), rec(2, "Bomb", 21), rec(3, "Leftover", 217000), rec(4, "Breastplate", 12628), rec(5, "Pair", 22, 2.0), rec(6, "Tinker", 20, mats=((99, 1),))]}]
no, known = lambda *a: False, {217000: False, 99: False, 12628: True}
got = rc.check(P, T, set(), no, {}, known)
check("finds every kind, and only those", got == {"made": {"2": ["Bomb", 1.0, [2, 4]]}, "materials": {"1": ["Gown", {"11": ["Essence", 1, 0]}]}, "skills": {"1": ["Gown", 150, 140]},
      "gone": {"3": ["Leftover", 217000], "6": ["Tinker", 20]}, "bound": {}}, got)
check("missing from the table alone proves nothing", rc.check(P, T, set(), no, {}, {})["gone"] == {})
check("one for sale is never called gone", "3" not in rc.check(P, T, {217000}, no, {}, known)["gone"])
check("a number read at a trainer in game beats the recipe item", rc.check(P, T, set(), lambda *a: True, {}, known)["skills"] == {})
check("...and live trainers beat everything", rc.check(P, T, set(), no, {"101": 150}, known)["skills"] == {} and rc.check(P, T, set(), no, {"101": 125}, known)["skills"] == {"1": ["Gown", 150, 125]})
P[0]["recipes"][0]["skill_note"] = "unconfirmed"
check("a borrowed number that's right is written down too", rc.check(P, T, set(), no, {"101": 150}, known)["skills"] == {"1": ["Gown", 150, 150]})
empty = lambda **k: dict({"made": {}, "materials": {}, "skills": {}, "gone": {}}, **k)
check("a run on the site's fixed recipes keeps the fixes", rc.merge(got, empty()) == got)
check("changed again: from what we'd show without a fix to what's right now", rc.merge(got, empty(skills={"1": ["Gown", 140, 130]}))["skills"]["1"] == ["Gown", 150, 130])
check("an item the game has by now: its recipe is back", list(rc.merge(got, empty(), {217000})["gone"]) == ["6"])
print("FAILED" if fails else "ok   recipe fixes")
sys.exit(1 if fails else 0)
