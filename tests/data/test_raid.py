"""Raid consumables (12/11/2026): durations and effects read from the game's own Use text, counts for a 4-hour
night, names checked against the game's, prices at every house."""
import pathlib
import sys
import tempfile

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parents[2]))
import update_data as u  # noqa: E402

fails = 0


def check(name, ok, got=None):
    global fails
    if not ok:
        fails += 1
        print(f"FAIL: {name} ({got!r})")


m = u.raid_minutes
check("elixir: 30 min, its cooldown ignored", m("Drink to increase your Strength by 25 and chance to critically hit by 2%. Lasts for 30 min. (3 Sec Cooldown)") == 30)
check("food: the Well Fed time, not the eating time", m("Restores 2585 health over 30 sec. Must remain seated while eating. If you spend at least 10 sec eating, you will become well fed and gain 1% Critical Strike chance for 15 min.") == 15)
check("flask: 2 hours", m("Increases the player's maximum health by 1200 for 2 hours. You can only have the effect of one flask at a time.") == 120)
check("seconds", m("Increases your Spirit by 10. Lasts for 1800 sec.") == 30)
check("a potion has no buff time", m("Restores 1350 to 2250 mana. (2 Min Cooldown)") is None, m("Restores 1350 to 2250 mana. (2 Min Cooldown)"))
e = u.raid_effect("Drink to increase your Strength by 25 and chance to critically hit by 2%. Lasts for 30 min. (3 Sec Cooldown)")
check("effect: short, no cooldown or duration", e == "Increase your Strength by 25 and chance to critically hit by 2%.", e)
e = u.raid_effect("Restores 2585 health over 30 sec. Must remain seated while eating. If you spend at least 10 sec eating, you will become well fed and gain 1% Critical Strike chance for 15 min. Additionally, experience gained from kills is increased by 5%.")
check("food effect: the Well Fed part", e == "Well Fed: 1% Critical Strike chance.", e)
e = u.raid_effect("Use: Increases the player's maximum health by 1,200 for 2 hrs. You can only have the effect of one flask at a time. This effect persists through death.")
check("flask effect: no Use:, duration or flask rules", e == "Increases the player's maximum health by 1,200.", e)
e = u.raid_effect("Use: Drink to increase your Strength by 25 and chance to critically hit by 2%.")
check("Blizzard's 'Use: Drink to' trimmed", e == "Increase your Strength by 25 and chance to critically hit by 2%.", e)
e = u.raid_effect("Use: Increases Rage by 45 to 75 and increases Strength by 60 for 20 sec.")
check("a potion's own seconds trimmed", e == "Increases Rage by 45 to 75 and increases Strength by 60.", e)
check("count: 4 hours of a 30-minute elixir", u.raid_count([1], 30, 4) == 8)
check("count: a 20-minute one", u.raid_count([1], 20, 4) == 12)
check("count: a stone on both weapons", u.raid_count([1, None, 2], 30, 4) == 16)
check("count: a fixed number for potions", u.raid_count([1, 6], None, 4) == 6)
check("count: no duration known, nothing guessed", u.raid_count([1], None, 4) is None)

# the whole build, with the game's answers faked
tmp = pathlib.Path(tempfile.mkdtemp())
u.RAID_FILE, u.RAID_CACHE, u.SITE_DIR = tmp / "specs.json", tmp / "cache.json", tmp
u.DELAY = 0
u.save_json(u.RAID_FILE, {"hours": 4, "items": {"1": ["Flask A", "flask"], "2": ["Elixir B", "elixir"], "3": ["Potion C", "potion"],
                                               "4": ["Gone D", "elixir"]},
                          "subs": {"Elixir B": ["Lesser B", "Minor B", "Not On Forever", "Greater B"]},
                          "specs": [{"class": "Warrior", "spec": "Fury", "role": "Strength melee", "items": [[1], [2], [3, 6], [4]]}]})
GAME = {"1": {"name": "Flask A", "quality": {"type": "COMMON"}, "preview_item": {"spells": [{"description": "Increases health by 1200 for 2 hours."}]}},
        "2": {"name": "Elixir B (renamed)", "quality": {"type": "UNCOMMON"}, "preview_item": {"spells": [{"description": "Increases Strength by 25. Lasts for 20 min."}]}},
        "3": {"name": "Potion C", "preview_item": {"binding": {"type": "ON_ACQUIRE"}, "spells": [{"description": "Restores 1350 to 2250 mana. (2 Min Cooldown)"}]}}}
GAME.update({"21": {"name": "Lesser B", "preview_item": {"spells": [{"description": "Increases Strength by 15. Lasts for 20 min."}]}},
             "22": {"name": "Minor B", "preview_item": {"spells": [{"description": "Increases Strength by 4. Lasts for 20 min."}]}},
             "23": {"name": "Greater B", "preview_item": {"spells": [{"description": "Increases Strength by 20. Lasts for 30 min."}]}}})
u.api_get = lambda path, *a: GAME.get(path.rsplit("/", 1)[1])
u.load_game_items = lambda: ({}, 0)
rows = [(0, 1, 1, 400000, ""), (0, 1, 1, 420000, ""), (0, 2, 5, 15000, ""), (0, 3, 20, 60000, "")]
u.build_raid("t", "us", {"1:113": rows}, "x", {"21": "Lesser B", "22": "Minor B", "23": "Greater B"})
out = u.load_json(tmp / "raid.json")
sp = out["specs"][0]["items"]
check("rows: from the duration (0) or a fixed count for the night", sp == [[1, 0, 1], [2, 0, 1], [3, 6, 1]], sp)
check("durations carried for the site to count with", out["items"]["1"][3] == 120 and out["items"]["2"][3] == 20, out["items"])
check("the game's name wins over the file's", out["items"]["2"][0] == "Elixir B (renamed)", out["items"]["2"])
check("an item the game doesn't have is left out", "4" not in out["items"])
check("effect from the game", out["items"]["1"][2].startswith("Increases health by 1200"), out["items"]["1"][2])
check("lower ranks: found by name, most effective first (by the game's own numbers), unknown names left out",
      out["subs"].get("2") == [23, 21, 22], out.get("subs"))
check("lower ranks get their own effect and duration", out["items"]["21"][3] == 20 and "15" in out["items"]["21"][2], out["items"].get("21"))
check("soulbound when picked up is marked (farmed, not bought)", out["items"]["3"][5] == 1 and out["items"]["1"][5] == 0, out["items"]["3"])
check("prices: market price each at the house", out["houses"]["1:113"]["2"][0] == 3000 and out["houses"]["1:113"]["1"][1] == 2, out["houses"])
# suggestions: new ones go to Discord once, with text that can't ping anyone or break out of its code span
import io, json as _json, os as _os
posts = []
class _R(io.BytesIO):
    def __enter__(self): return self
    def __exit__(self, *a): return False
def fake_open(req, timeout=0):
    if getattr(req, "data", None):
        posts.append(_json.loads(req.data.decode()))
        return _R(b"{}")
    return _R(_json.dumps({"suggestions": [{"sig": "a1", "item": "Juju `Power`", "spec": "Fury Warrior", "note": "@everyone", "count": 2, "first": 5},
                                            {"sig": "b2", "item": "Elixir of Ferocity", "spec": "Survival Hunter", "first": 6, "posted": 1}]}).encode())
u.urllib.request.urlopen = fake_open
u.CACHE_DIR = tmp
_os.environ["MARGIN_PULL_KEY"], _os.environ["DISCORD_ALERT_WEBHOOK_URL"] = "k", "https://hook.test/x"
u.check_raid_suggestions({"uploads": {"url": "https://w.test"}})
check("a new suggestion is posted once", len(posts) == 1 and 'Missing raid consumable request: \u201cJuju Power\u201d for \u201cFury Warrior\u201d. Under review! (2 people)' in posts[0]["content"] and "(2 people)" in posts[0]["content"], posts)
check("one the worker already posted is skipped", "Ferocity" not in posts[0]["content"], posts)
check("it can't ping anyone", posts and posts[0]["allowed_mentions"] == {"parse": []})
u.check_raid_suggestions({"uploads": {"url": "https://w.test"}})
check("not posted again", len(posts) == 1, len(posts))
# approved on the review page: added to the lists at the build (by id, or by name), never twice, unknown names skipped
u.save_json(u.RAID_FILE, {"hours": 4, "items": {"1": ["Flask A", "flask"]},
                          "specs": [{"class": "Hunter", "spec": "Survival", "role": "", "items": [[1]]},
                                    {"class": "Hunter", "spec": "Marksmanship", "role": "", "items": [[1]]},
                                    {"class": "Mage", "spec": "Frost", "role": "", "items": [[1]]}]})
GAME.update({"30": {"name": "Elixir F", "preview_item": {"spells": [{"description": "Increases Agility by 10. Lasts for 1 hour."}]}},
             "31": {"name": "Potion G", "preview_item": {"spells": [{"description": "Restores 900 mana. (2 Min Cooldown)"}]}}})
extra = [{"name": "Elixir F", "id": 30, "kind": "elixir", "spec": "Hunter|*", "per": 0},
         {"name": "Potion G", "id": 0, "kind": "potion", "spec": "Mage|Frost", "per": 3},
         {"name": "Flask A", "id": 1, "kind": "flask", "spec": "Mage|Frost", "per": 0},
         {"name": "Made Up Thing", "id": 0, "kind": "food", "spec": "Mage|Frost", "per": 0}]
u.build_raid("t", "us", {"1:113": rows}, "x", {"31": "Potion G"}, extra=extra)
out = u.load_json(tmp / "raid.json")
by = {(s["class"], s["spec"]): s["items"] for s in out["specs"]}
check("approved: for all Hunter specs, from its duration", by[("Hunter", "Survival")] == [[1, 0, 1], [30, 0, 1]] and by[("Hunter", "Marksmanship")] == [[1, 0, 1], [30, 0, 1]], by)
check("approved: a potion by name, with its count a night; an item already there isn't added twice; unknown names skipped",
      by[("Mage", "Frost")] == [[1, 0, 1], [31, 3, 1]], by[("Mage", "Frost")])
check("approved: its effect and price come like any other", "Agility" in out["items"]["30"][2] and "30" not in out["houses"]["1:113"], out["items"].get("30"))
check("approved: the file on disk isn't changed", u.load_json(u.RAID_FILE)["specs"][0]["items"] == [[1]])
def fake_list(req, timeout=0):
    return _R(_json.dumps({"suggestions": [
        {"sig": "a", "status": "approved", "add": {"name": "Elixir F", "id": 30, "kind": "elixir", "spec": "Hunter|*"}},
        {"sig": "b", "status": "rejected", "add": {"name": "X", "id": 9, "kind": "elixir", "spec": "Hunter|*"}},
        {"sig": "c", "status": "approved", "add": {"name": "Y", "id": 9, "kind": "bad", "spec": "Hunter|*"}},
        {"sig": "d"}]}).encode())
u.urllib.request.urlopen = fake_list
adds = u.approved_raid_adds({"uploads": {"url": "https://w.test"}})
check("approved list: only approved ones with a good kind", adds == [{"name": "Elixir F", "id": 30, "kind": "elixir", "spec": "Hunter|*", "per": 0}], adds)
def boom(req, timeout=0): raise OSError("down")
u.urllib.request.urlopen = boom
check("approved list: service down: nothing added, no crash", u.approved_raid_adds({"uploads": {"url": "https://w.test"}}) == [])
b = lambda t: {"preview_item": {"binding": {"type": t}}}
check("can't be traded: soulbound, quest, account, conjured", all(u.cant_trade(x) for x in (b("ON_ACQUIRE"), b("QUEST"), b("TO_ACCOUNT"), b("TO_BNETACCOUNT"), {"preview_item": {"conjured_item": "Conjured Item"}})))
check("can be traded: no binding, bound when equipped or used", not any(u.cant_trade(x) for x in ({}, {"preview_item": {}}, b("ON_EQUIP"), b("ON_USE"))))
print("raid tests: " + ("all passed" if not fails else f"{fails} failed"))
sys.exit(1 if fails else 0)
