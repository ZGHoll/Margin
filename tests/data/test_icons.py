"""Item icons (site/icons.json): build_icons looks up every item the page can show, including every item in the
price history (the Market search), several at a time, and stops cleanly if Blizzard fails.
Run with: python3 tests/data/test_icons.py (from the repo root)."""
import json, pathlib, sys, tempfile, threading
ROOT = pathlib.Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT))
import update_data as u

fails = 0
def check(name, ok, detail=None):
    global fails
    if not ok:
        fails += 1
        print("FAIL: " + name + ("" if detail is None else f"  ({detail})"))

tmp = pathlib.Path(tempfile.mkdtemp())
(tmp / "site" / "history").mkdir(parents=True)
(tmp / "cache").mkdir()
u.SITE_DIR, u.ICON_CACHE, u.ITEM_CACHE = tmp / "site", tmp / "cache" / "icons.json", tmp / "cache" / "items.json"
u.load_game_items = lambda: ({}, None)
u.save_json(tmp / "site" / "history" / "names.json", {"items": {"900": ["Market only", 1, "market-only"], "901": ["No icon", 1, "x"]}})
data = {"professions": [{"recipes": [{"item_id": 10, "reagents": [{"id": 11}]}]}], "gather": {"sections": []}}

calls, lock = [], threading.Lock()
def fake_get(path, token, region, namespace):
    item = int(path.rsplit("/", 1)[1])
    with lock:
        calls.append(item)
    if item == 901:
        return None   # Blizzard has no media for it
    return {"assets": [{"key": "icon", "value": f"{u.ICON_HOST}forever-us/icons/56/{item}.jpg"}]}
u.api_get = fake_get
u.build_icons("t", "us", {}, data)
out = json.load(open(tmp / "site" / "icons.json"))
check("crafting items get icons", "10" in out["icons"] and "11" in out["icons"], out["icons"])
check("Market-only items get icons too", out["icons"].get("900") == "forever-us/icons/56/900.jpg", out["icons"])
check("an item with no media is left out", "901" not in out["icons"])
check("each item looked up once", sorted(calls) == [10, 11, 900, 901], sorted(calls))

# Rarities (12/28/2026): the in-game scan first, then the game's own files (data/item_quality.json), then Blizzard's answer.
# An item Blizzard didn't know was saved as "common" with no name: every raid piece showed white. Unknown stays unknown.
game = {"10": [5, 2, 0, 0, 0, "", "Scanned"]}
cache = {"10": [5, 1, "Scanned", 0], "273940": [None, 1, "", 0], "999999990": [None, 1, "", 0], "999999991": [7, 3, "Named", 0]}
check("the scan's rarity wins", u.item_quality(10, game, cache) == 2)
check("the raid gear is epic", all(u.item_quality(i, game, cache) == 4 for i in (273940, 273907, 273934)), u.item_quality(273940, game, cache))
check("a named answer from Blizzard counts", u.item_quality("999999991", game, cache) == 3)
check("a guess doesn't", u.item_quality("999999990", game, cache) is None)
known = json.load(open(ROOT / "data" / "item_quality.json"))["q"]
check("each item has one rarity", sum(map(len, known.values())) == len({i for ids in known.values() for i in ids}))
u.save_json(u.ITEM_CACHE, {"items": {"900": [None, 1, "", 0], "10": [7, 3, "Named", 0]}})
u.build_icons("t", "us", {}, data)
out = json.load(open(tmp / "site" / "icons.json"))
check("icons.json leaves out a rarity nobody knows", "900" not in out["q"] and out["q"].get("10") == 3, out["q"])
calls.clear()

# Blizzard fails partway: what came back is kept, the rest waits for the next run
u.ICON_CACHE.unlink()
calls.clear()
def failing_get(path, token, region, namespace):
    item = int(path.rsplit("/", 1)[1])
    if item == 11:
        raise u.UpdateError("boom")
    return fake_get(path, token, region, namespace)
u.api_get = failing_get
u.build_icons("t", "us", {"icons": {"lookup_threads": 1}}, data)
cache = json.load(open(u.ICON_CACHE))["icons"]
check("a failure stops the lookups without crashing", "10" in cache and "11" not in cache, sorted(cache))
print(f"test_icons.py: {'ok' if fails == 0 else str(fails) + ' failed'}")
sys.exit(1 if fails else 0)
