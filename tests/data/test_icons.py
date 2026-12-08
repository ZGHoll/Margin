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
