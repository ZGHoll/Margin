"""The daily recipe and vendor price downloads (12/23/2026): several requests at a time, one profession an hour, and
yesterday's recipes when Blizzard doesn't answer. One by one they held the hourly prices back 4 to 15 minutes.
Run with: python3 tests/data/test_recipe_refresh.py (from the repo root)."""
import contextlib, io, pathlib, sys, tempfile, threading, time
ROOT = pathlib.Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT))
import update_data as u

fails = 0
def check(name, ok, detail=None):
    global fails
    if not ok:
        fails += 1
        print("FAIL: " + name + ("" if detail is None else f"  ({detail})"))

u.CACHE_DIR = pathlib.Path(tempfile.mkdtemp())
u.ITEM_CACHE = u.CACHE_DIR / "items.json"
u.DELAY = 0
lock, now_on, most, calls, down = threading.Lock(), [0], [0], [], [False]
N = 40
def fake_get(path, token, region, namespace):
    with lock:
        calls.append(path); now_on[0] += 1; most[0] = max(most[0], now_on[0])
    try:
        if down[0]:
            time.sleep(0.01)   # (a real request takes a moment too: instant ones raced past before the rest could be stopped)
            raise u.UpdateError("Gave up after repeated errors.")
        part = path.strip("/").split("/")
        n = int(part[-1]) if part[-1].isdigit() else 0
        if "recipe" in part:
            time.sleep(0.02 if n % 3 else 0.001)   # (answers come back out of order)
            if n % 10 == 7:
                return None
            return {"name": f"Recipe {n}", "crafted_item": {"id": 1000 + n, "name": f"Thing {n}"}, "reagents": [{"reagent": {"id": n, "name": f"Mat {n}"}, "quantity": 2}]}
        if "skill-tier" in part:
            return {"categories": [{"recipes": [{"id": i, "name": f"Recipe {i}"} for i in range(1, N + 1)]}]}
        if "item" in part:
            time.sleep(0.01)
            return {"purchase_price": n * 500, "purchase_quantity": 5, "sell_price": n, "name": f"Item {n}", "quality": {"type": "RARE"}} if n % 2 else None
        if part[-1] == "index":
            return {"professions": [{"id": 5, "name": "Alchemy"}, {"id": 6, "name": "Tailoring"}, {"id": 7, "name": "Cooking"}]}
        return {"skill_tiers": [{"id": 1, "name": "Forever"}]}
    finally:
        with lock:
            now_on[0] -= 1
u.api_get = fake_get
CONFIG = {"refresh_recipes_hours": 24}
def recipes(name, **age):
    with contextlib.redirect_stdout(io.StringIO()), contextlib.redirect_stderr(io.StringIO()) as err:
        out = u._get_recipes("t", "us", CONFIG, {"name": name})
    return out, err.getvalue()
def age(name, hours):
    f = u.CACHE_DIR / f"recipes-{u.slug(name)}.json"
    c = u.load_json(f); c["fetched"] = time.time() - hours * 3600; u.save_json(f, c)
def downloaded():
    n = sum("/recipe/" in c for c in calls); calls.clear(); return n

first, _ = recipes("Alchemy")
check("every recipe, in the list's order", [r["id"] for r in first] == [i for i in range(1, N + 1) if i % 10 != 7], [r["id"] for r in first][:12])
check("read right", first[1] == {"id": 2, "name": "Recipe 2", "item": "Thing 2", "item_id": 1002, "tier": "Forever", "qty": 1, "reagents": [{"id": 2, "name": "Mat 2", "qty": 2}]}, first[1])
check("several at a time, never more than allowed", 1 < most[0] <= u.AT_ONCE, most[0])
check("a profession with nothing saved is downloaded even after another", len(recipes("Tailoring")[0]) == len(first) and downloaded() == 2 * N)
check("the same day: from the cache", recipes("Alchemy")[0] == first and downloaded() == 0)

u.RECIPES_REFRESHED.clear()   # the next day's run
age("Alchemy", 25), age("Tailoring", 25)
recipes("Alchemy"), recipes("Tailoring")
check("a day later: one profession a run", downloaded() == N)
u.RECIPES_REFRESHED.clear()
recipes("Alchemy"), recipes("Tailoring")
check("the other in the next run", downloaded() == N and u.RECIPES_REFRESHED == ["Tailoring"], u.RECIPES_REFRESHED)
age("Alchemy", 49)
recipes("Alchemy")
check("never more than two days old", downloaded() == N)

u.RECIPES_REFRESHED.clear(); age("Alchemy", 30); down[0] = True
kept, said = recipes("Alchemy")
check("Blizzard doesn't answer: yesterday's recipes, and a warning in the log", kept == first and "WARNING" in said, said)
age("Alchemy", 24 * 15)
for name, why in (("Alchemy", "two weeks old"), ("Cooking", "none saved")):
    try:
        recipes(name); check(f"{why}: the profession is reported", False)
    except u.UpdateError:
        pass
n = len(calls)
try:
    u.in_parallel(lambda i: u.api_get(f"/x/item/{i}", "", "", ""), range(500))
except u.UpdateError:
    pass
check("the first error stops the rest", len(calls) - n < 100, len(calls) - n)
down[0] = False

with contextlib.redirect_stdout(io.StringIO()):
    v = u.get_vendor_prices("t", "us", CONFIG, [3, 1, 2])
    check("vendor prices: each for one, none for an item without", v == {1: round(500 / 5 / u.COPPER_PER_GOLD, 6), 2: 0, 3: round(1500 / 5 / u.COPPER_PER_GOLD, 6)}, v)
    items, known, left = u.get_item_info("t", "us", [5, 4, 9], 2)
check("item info: as many as allowed, the right answers", items["5"][:3] == [5, 3, "Item 5"] and items["4"][:3] == [None, 1, ""] and "9" not in items and (known, left) == (1, 1), items)
print(f"test_recipe_refresh.py: {'all passed' if not fails else str(fails) + ' failed'}")
sys.exit(1 if fails else 0)
