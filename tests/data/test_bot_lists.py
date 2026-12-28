"""The Discord bot's list pictures (tools/bot_lists.py): movers, best dungeons and the week's records, with only the
names players chose to show, and nothing missing ever stops them."""
import json, sys, tempfile
from pathlib import Path
ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools"))
import best_pictures as B
import bot_lists as L
from PIL import Image

passed = failed = 0
def check(name, ok, extra=""):
    global passed, failed
    if ok: passed += 1
    else:
        failed += 1
        print("FAIL", name, extra)

names = {str(i): [f"Item {i}", 1, f"item-{i}"] for i in range(1, 20)}
up, down = L.moves("1:100:250,2:100:50,99:100:900,3:1000:1002,4:0:50,5:100:140,bad,6:10:20,7:10:20,8:10:20,9:10:20", names)
check("up and down, biggest first, at most five", [r[0] for r in up] == [1, 5, 6, 7, 8] and down == [(2, "Item 2", 50, -50)], (up, down))
check("an unknown item, no change and a price of 0 are left out", not {99, 3, 4} & {r[0] for r in up + down})
check("no moves", L.moves(None, names) == ([], []) and L.moves("", names) == ([], []))
rows = L.dungeons([["Dire Maul: East", 424394, 622445, 88, "55-60", 5, 0, []], ["Blackrock Spire: Lower", 574026, 650563, 68, "55-60", 5, 1, []], ["Empty", 0, 0, 10, "1-2", 5, 0, []]])
check("dungeons: the best first, none without gold", rows == [("Blackrock Spire: Lower", 574026, 650563, "5 players · level 55-60 · 68 min"),
      ("Dire Maul: East", 424394, 622445, "5 players · level 55-60 · 88 min")], rows)
check("clear times", [L.clock(s) for s in (59, 1298, 3723)] == ["0:59", "21:38", "1:02:03"])
boards = {"week": 1797955200, "next": 1798560000, "dungeons": {
    "Scholomance": {"week": {"fast": [["", "DRUID", 5, "PvP", 3342, 1]], "gph": [["", "DRUID", 5, "PvP", 151544, 1]]}, "all": {}},
    "Stratholme: Live": {"week": {"fast": [["", "DRUID", 5, "PvP", 1298, 1], ["Tester", "PRIEST", 5, "PvP", 1619, 1]], "gph": [["Tester", "PRIEST", 5, "PvP", 314439, 1]],
                                  "gold": [["Tester", "PRIEST", 5, "PvP", 141410, 1]], "party": [["Guild", "Horde", "PvP", [["Hidden One", "MAGE"]], 1200, 1]]}, "all": {}},
    "Maraudon": {"week": {}, "all": {"fast": [["Old Hero", "MAGE", 5, "PvP", 900, 1]]}}}}
week = L.week(boards)
check("the week: this week's leaders only, the best gold per hour first", week == [
      ("Stratholme: Live", (1298, "A Margin player"), (314439, "Tester"), (141410, "Tester")), ("Scholomance", (3342, "A Margin player"), (151544, "A Margin player"), None)], week)
check("no boards", L.week({}) == [])

prices = {"updated": "2026-12-23T17:23:45Z", "moves": {"1:113": "1:100:250,2:100:50", "1:110": "1:100:250"},
          "dungeons": {"1:113": [["Blackrock Spire: Lower", 574026, 650563, 68, "55-60", 5, 1, []], ["Dire Maul: East", 424394, 622445, 88, "55-60", 5, 0, []]]}}
B.fetch = L.fetch = lambda url: None if "bad" in url else Image.new("RGB", (56, 56), (200, 30, 30))
near = lambda a, b, d=10: all(abs(x - y) < d for x, y in zip(a, b))
with tempfile.TemporaryDirectory() as d:
    site = Path(d)
    (site / "art").mkdir(); (site / "history").mkdir()
    write = lambda name, what: (site / name).write_text(json.dumps(what), encoding="utf-8")
    write("art/dungeons.json", {"files": {"Blackrock Spire": "d.webp", "The Stockade": "d.webp"}, "zones": {}})
    Image.new("RGB", (600, 300), (30, 200, 30)).save(site / "art" / "d.webp")
    write("addon-prices.json", prices); write("leaderboards.json", boards)
    write("history/names.json", {"items": names}); write("icons.json", {"icons": {"1": "a.jpg", "2": "bad.jpg"}})
    L.main(site)
    says = json.loads((site / "best" / "lists.json").read_text(encoding="utf-8"))
    check("says which there are", sorted(says["movers"]) == ["110", "113"] and list(says["dungeons"]) == ["113"] and says["updated"] == prices["updated"], says)
    check("the movers in words", says["movers"]["113"] == "Up: Item 1 +150% to 2s 50c. Down: Item 2 -50% to 50c", says["movers"])
    check("the week in words, without hidden names or the party", says["week"]["start"] == 1797955200 and "fastest 21:38 by A Margin player" in says["week"]["says"]
          and "31g 44s an hour by Tester" in says["week"]["says"] and "Hidden" not in json.dumps(says) and "Old Hero" not in json.dumps(says), says["week"])
    im = Image.open(site / "best" / "113-movers.jpg")
    check("movers: the icon is in it, a missing one is a plain card", im.size[0] == 1100 and im.getpixel((80, 217))[0] > 150 and near(im.getpixel((613, 217)), B.CARD), (im.getpixel((80, 217)), im.getpixel((613, 217))))
    im = Image.open(site / "best" / "113-dungeons.jpg")
    check("dungeons: a wing has its dungeon's picture", im.size == (1100, 100 + 200 + 26) and im.getpixel((160, 152))[1] > 150 and near(im.getpixel((160, 248)), B.CARD), (im.size, im.getpixel((160, 152))))
    check("the week is drawn", Image.open(site / "best" / "week.jpg").size == (1100, 100 + 62 + 2 * 96 + 8 + 26))
    drawn = {}
    draw, L.draw_week = L.draw_week, lambda records, arts: drawn.update(arts) or draw(records, arts)
    write("leaderboards.json", {**boards, "dungeons": {"Stormwind Stockade": boards["dungeons"]["Scholomance"]}})
    L.main(site); L.draw_week = draw
    check("the game's own name for The Stockade has its picture too", "Stormwind Stockade" in drawn, list(drawn))
    for name in ("leaderboards.json", "icons.json", "history/names.json", "art/dungeons.json"): (site / name).unlink()
    L.main(site)
    says = json.loads((site / "best" / "lists.json").read_text(encoding="utf-8"))
    check("files missing: what's left is still drawn", says["week"] is None and says["movers"] == {} and list(says["dungeons"]) == ["113"], says)

for text, size, width in (("Recipe: Greater Stoneshield Potion of the Everlasting Mountain King", 28, 300), ("W" * 60, 28, 264)):
    t, f = B.fit(text, size, width, 20)
    check("a long name fits", f.getlength(t) <= width, t)
print(f"{passed} passed, {failed} failed")
sys.exit(1 if failed else 0)
