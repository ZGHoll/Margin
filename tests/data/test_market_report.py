"""Daily market report (tools/market_report.py): the group it picks, the headline, quiet days, the card builds."""
import json
import os
import sys
import tempfile

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
sys.path.insert(0, os.path.join(ROOT, "tools"))
import market_report as mr  # noqa: E402

fails = 0


def check(ok, what):
    global fails
    if not ok:
        fails += 1
        print("FAIL:", what)


TODAY, H = 20800, "1:113"
start = TODAY - 11


def site_with(series, game, names_out=()):
    site = tempfile.mkdtemp()
    os.makedirs(os.path.join(site, "history"))
    json.dump({"house": 113, "ruleset": 1}, open(os.path.join(site, "history.json"), "w"))
    json.dump({"today": TODAY, "shards": 1, "updated": "2026-12-18T17:00:00Z"}, open(os.path.join(site, "history", "index.json"), "w"))
    json.dump({"items": {k: {H: [start, p, c]} for k, (p, c) in series.items()}}, open(os.path.join(site, "history", "0.json"), "w"))
    json.dump({"items": {k: [f"Item {k}", 1, f"item-{k}"] for k in series if k not in names_out}},
              open(os.path.join(site, "history", "names.json"), "w"))
    json.dump({"professions": [{"name": "Alchemy", "recipes": [
        {"item_id": 900, "reagents": [{"id": 101, "name": "Item 101", "qty": 3}]}]}]}, open(os.path.join(site, "recipes.json"), "w"))
    json.dump({"host": "http://127.0.0.1:9/", "icons": {}}, open(os.path.join(site, "icons.json"), "w"))
    mr.game_items = lambda: game
    return site


flat = [10000] * 11
# herbs (7, 9): six items down 40-60%; ore (7, 7): five up 15%; a 1s food item doubling (too little gold listed)
series, game = {}, {}
for k, drop in zip(range(101, 107), (0.6, 0.55, 0.5, 0.45, 0.4, 0.4)):
    series[str(k)] = (flat + [int(10000 * (1 - drop))], [100] * 12)
    game[str(k)] = [0, 1, 0, 7, 9, 0, f"Item {k}"]
for k in range(201, 206):
    series[str(k)] = (flat + [11500], [100] * 12)
    game[str(k)] = [0, 1, 0, 7, 7, 0, f"Item {k}"]
series["301"] = ([100] * 11 + [400], [500] * 12)
game["301"] = [0, 1, 0, 0, 5, 0, "Item 301"]
# the flask made from herb 101 held its price
series["900"] = ([350000] * 12, [80] * 12)
game["900"] = [0, 1, 0, 0, 3, 0, "Item 900"]

site = site_with(series, game)
house, _u, moves = mr.daily(site)
best = mr.pick(moves, game)
check(best is not None and best[1] == "herbs" and best[2] == "down", f"herbs crashing is the story, got {best and best[1:3]}")
check(len(best[3]) == 6 and best[3][0]["id"] == 101, "six herb rows, biggest drop first")
check(mr.headline("herbs", "down", best[3]) == ("THE GREAT", "HERB CRASH"), "a 40%+ crash is 'The Great Herb Crash'")
check(mr.headline("ore", "up", [{"change": 0.15}] * 5) == ("ORE AND BARS", "ARE CLIMBING"), "a small rise is 'climbing'")
sw = mr.so_what(site, best[3], moves, "down", house)
check(sw and "Item 900" in sw and "gap to watch" in sw, f"the flask that didn't follow is the so-what line, got {sw}")
out = os.path.join(site, "out")
rep, png = mr.build(site, out)
check(not rep["quiet"] and png and os.path.exists(png), "the board is drawn (icons can't load: drawn without them)")
check(rep["caption"].endswith("#wowforever #worldofwarcraft #wowgold #goldmaking") and "fell from about" in rep["caption"], "caption wording")
check("Gold Market" not in rep["caption"] and "busiest auction house" in rep["caption"], "says busiest auction house")

# 12/19: a smaller drop "just got cheaper" (not "sliding"), drawn in gold
check(mr.headline("herbs", "down", [{"change": -0.2}] * 5) == ("HERBS", "JUST GOT CHEAPER"), "a small drop is 'just got cheaper'")
check(mr.headline("cloth", "down", [{"change": -0.15}] * 5) == ("CLOTH", "JUST GOT CHEAPER"), "no is/are needed")
check("SLIDING" not in " ".join(mr.headline(k, "down", [{"change": -0.2}] * 5)[1] for k in mr.GROUPS), "never 'sliding'")
smallrep = dict(rep, headline=("HERBS", "JUST GOT CHEAPER"))
os.makedirs(os.path.join(site, "out2"), exist_ok=True)
check(mr.draw(site, smallrep, os.path.join(site, "out2")), "'just got cheaper' draws")

# 12/19: last night's group is skipped; the next biggest is the story
check(mr.skipped("Market report - 12-18 - The Great Flask & Potion Crash.png") == {"potions"}, "crash title names potions")
check(mr.skipped("Market report - 12-19 - Flasks & Potions Are Sliding.png") == {"potions"}, "plural title names potions")
check(mr.skipped("Market report - 12-19 - Herbs Just Got Cheaper.png") == {"herbs"}, "herbs title")
check(mr.skipped("Market report - 12-20 - Ore And Bars Are Climbing.png") == {"ore"}, "ore title")
check(mr.skipped("More gems") == {"gems"} and mr.skipped("") == set() and mr.skipped(None) == set(), "ORE not found inside MORE; empty titles skip nothing")
best2 = mr.pick(moves, game, mr.skipped("Market report - 12-18 - The Great Herb Crash.png"))
check(best2 is not None and best2[1] == "ore" and best2[2] == "up", f"herbs skipped: ore is the story, got {best2 and best2[1:3]}")
rep3, _p3 = mr.build(site, os.path.join(site, "out3"), "Market report - 12-18 - The Great Herb Crash.png")
check(rep3["group"] == "ore", "build skips last night's group")

# 12/19: crafts that already fell yesterday aren't "the gap to watch": the materials caught up to them
series_b = dict(series)
series_b["900"] = ([350000] * 10 + [150000] + [145000], [80] * 12)
site_b = site_with(series_b, game)
_h, _u, moves_b = mr.daily(site_b)
sw_b = mr.so_what(site_b, mr.pick(moves_b, game)[3], moves_b, "down", house)
check(sw_b and "gap" not in sw_b and "fell first, yesterday" in sw_b, f"crafts fell first, got {sw_b}")
mr.game_items = lambda: game

# a quiet day: nothing moved 10%
quiet = {str(k): (flat + [10500], [100] * 12) for k in range(101, 110)}
site2 = site_with(quiet, {k: [0, 1, 0, 7, 9, 0, k] for k in quiet})
rep2, png2 = mr.build(site2, os.path.join(site2, "out"))
check(rep2["quiet"] and png2 is None and not os.path.exists(os.path.join(site2, "out", "market-report.png")), "quiet day: no board")

print(f"market report: fails={fails}")
sys.exit(1 if fails else 0)
