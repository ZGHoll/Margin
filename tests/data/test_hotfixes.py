"""Hotfixes the game's data doesn't show yet (data/hotfixes.json): applied only while the old value is still there."""
import copy, json, pathlib, sys, tempfile
sys.path.insert(0, str(pathlib.Path(__file__).resolve().parents[2]))
import update_data as u

fails = 0
def check(name, ok, extra=""):
    global fails
    if not ok:
        fails += 1
        print("FAIL", name, extra)

H = u.load_json(u.HOTFIX_FILE)
check("the file reads", isinstance(H.get("recipes"), dict) and len(H["recipes"]) == 26, len(H.get("recipes") or {}))
old = [{"item": "Flask of the Titans", "name": "Flask of the Titans", "reagents": [
          {"id": 8846, "name": "Gromsblood", "qty": 30}, {"id": 13423, "name": "Stonescale Oil", "qty": 10},
          {"id": 13468, "name": "Black Lotus", "qty": 1}, {"id": 8925, "name": "Crystal Vial", "qty": 1}]},
       {"item": "Elixir of the Owl", "name": "Elixir of the Owl", "reagents": [
          {"id": 13463, "name": "Dreamfoil", "qty": 4}, {"id": 13465, "name": "Mountain Silversage", "qty": 2},
          {"id": 18256, "name": "Imbued Vial", "qty": 1}]},
       {"item": "Elixir of Minor Strength", "name": "Elixir of Minor Strength", "reagents": [{"id": 2449, "name": "Earthroot", "qty": 1}]}]
r = copy.deepcopy(old)
n = u.apply_recipe_hotfixes(r, H)
check("flask: 30 -> 20 Gromsblood, 10 -> 6 Stonescale Oil, the rest as it was",
      [g["qty"] for g in r[0]["reagents"]] == [20, 6, 1, 1], r[0])
check("vial swapped (name and id), amount kept", r[1]["reagents"][2] == {"id": 8925, "name": "Crystal Vial", "qty": 1} and r[1]["reagents"][0]["qty"] == 3, r[1])
check("recipes not in the list untouched", r[2] == old[2])
check("count of changes", n == 4, n)
again = u.apply_recipe_hotfixes(r, H)
check("applied twice: nothing more changes", again == 0 and [g["qty"] for g in r[0]["reagents"]] == [20, 6, 1, 1], again)
# once Blizzard's own data has it (or changes it again), the file stays out of the way
newer = copy.deepcopy(old); newer[0]["reagents"][0]["qty"] = 25
u.apply_recipe_hotfixes(newer, H)
check("the game says something else: the game wins", newer[0]["reagents"][0]["qty"] == 25 and newer[0]["reagents"][1]["qty"] == 6, newer[0])

# raid durations: a 30-minute elixir reads 60 while the game's text still says 30; firewater 20 -> 30; others as the game says
tmp = pathlib.Path(tempfile.mkdtemp())
u.RAID_FILE, u.RAID_CACHE, u.SITE_DIR, u.DELAY = tmp / "s.json", tmp / "c.json", tmp, 0
u.save_json(u.RAID_FILE, {"hours": 4, "items": {"1": ["Elixir A", "elixir"], "2": ["Distilled Firewater", "elixir"], "3": ["Elixir C", "elixir"],
                                               "4": ["Food D", "food"], "5": ["Elixir E", "elixir"]},
                          "specs": [{"class": "Warrior", "spec": "Fury", "role": "", "items": [[1], [2], [3], [4], [5]]}]})
G = {"1": {"name": "Elixir A", "preview_item": {"spells": [{"description": "Increases Strength by 25. Lasts for 30 min."}]}},
     "2": {"name": "Distilled Firewater", "preview_item": {"spells": [{"description": "Increases attack power by 35. Lasts for 20 min."}]}},
     "3": {"name": "Elixir C", "preview_item": {"spells": [{"description": "Increases Agility by 25. Lasts for 1 hour."}]}},
     "4": {"name": "Food D", "preview_item": {"spells": [{"description": "Well Fed: Strength 20 for 30 min."}]}},
     "5": {"name": "Elixir E", "preview_item": {"spells": [{"description": "Increases armor by 450. Lasts for 1 hour."}]}}}
u.api_get = lambda path, *a: G.get(path.rsplit("/", 1)[1])
u.load_game_items = lambda: ({}, 0)
u.build_raid("t", "us", {}, "x", {})
it = u.load_json(tmp / "raid.json")["items"]
check("30-minute elixir counts as 1 hour", it["1"][3] == 60, it["1"])
check("Distilled Firewater 20 -> 30", it["2"][3] == 30, it["2"])
check("1-hour elixir unchanged", it["3"][3] == 60)
check("food (not an elixir) unchanged", it["4"][3] == 30, it["4"])
# the cache is looked up again once for the hotfix (v2), and not again after
c = u.load_json(u.RAID_CACHE)
check("cache entries marked v2", all(v.get("v") == 2 for v in c.values()), c)
calls = []
u.api_get = lambda path, *a: calls.append(path) or G.get(path.rsplit("/", 1)[1])
u.build_raid("t", "us", {}, "x", {})
check("v2 entries aren't looked up again", calls == [], calls)
old_cache = {k: {**v, "v": 1} for k, v in c.items()}
u.save_json(u.RAID_CACHE, old_cache)
u.build_raid("t", "us", {}, "x", {})
check("entries from before the hotfix are looked up again", len(calls) == 5, calls)
print("hotfix tests: " + ("all passed" if not fails else f"{fails} failed"))
sys.exit(1 if fails else 0)
