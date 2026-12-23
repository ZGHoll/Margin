"""The Discord bot's /best pictures (tools/best_pictures.py): every auction house drawn, the right words, nothing cut
off, and a missing icon, part or map never stops it."""
import json, sys, tempfile
from pathlib import Path
ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools"))
import best_pictures as B
from PIL import Image

passed = failed = 0
def check(name, ok, extra=""):
    global passed, failed
    if ok: passed += 1
    else:
        failed += 1
        print("FAIL", name, extra)

full = {"craft": ["Felblood Soul Bag", 215284, "Tailoring", 300, 1, 279271], "flip": ["Carved Centaur Totem", 81217, 44, 2, 254432, 361, 648, 104, 319, 115159],
        "dungeon": ["Blackrock Spire: Lower", 574026, 5, "55-60"], "route": ["1419-h", "Blasted Lands", "Herbalism", 315741, 250]}
art = {"files": {"Blackrock Spire": "d.webp"}, "zones": {}}
rows = B.picks(full, art)
check("four parts, in order", [r[1] for r in rows] == ["Craft", "Flip", "Dungeon", "Farm route"])
check("a flip says how many it's for and the cost", rows[1][3] == ("+", 81217, " for all 319") and rows[1][4] == "Buy 319 for about 11g 51s", rows[1])
one = B.picks({"flip": ["Simple Dagger", 16400, 40, 1, 5, 20000, 1, 1, 1, 20000]}, art)[0]
check("one of a kind", one[3] == ("+", 16400, "") and one[4] == "Buy it for 2g", one)
check("a wing has its dungeon's picture; an unknown zone has none", rows[2][5] == "d.webp" and rows[3][5] is None)
check("gold an hour without silver", rows[2][3][1] == 570000 and B.picks({"route": ["x", "Durotar", "Mining", 4200, 0]}, art)[0][3][1] == 4200)
check("coins as the bot writes them", [B.words(v) for v in (1234567, 30000, 250, 5, 0)] == ["123g", "3g", "2s 50c", "5c", "0c"])
for name in ("Recipe: Greater Stoneshield Potion of the Everlasting Mountain King", "W" * 60):
    text, f = B.fit(name, 36, 467, 27)
    check("a long name fits: " + name[:12], f.getlength(text) <= 467 and text.endswith("…"), text)

B.fetch = lambda url: None if "bad" in url else Image.new("RGB", (56, 56), (200, 30, 30))
with tempfile.TemporaryDirectory() as d:
    site = Path(d)
    (site / "art").mkdir()
    (site / "art" / "dungeons.json").write_text(json.dumps(art), encoding="utf-8")
    Image.new("RGB", (600, 300), (30, 200, 30)).save(site / "art" / "d.webp")
    three = {**full, "flip": None}
    (site / "best.json").write_text(json.dumps({"updated": "2026-12-23T17:23:45Z", "houses": {"1:113": full, "1:125": three, "1:110": {"craft": full["craft"]}, "1:111": {}}}), encoding="utf-8")
    (site / "icons.json").write_text(json.dumps({"icons": {"279271": "us/icons/56/a.jpg", "254432": "us/bad.jpg"}}), encoding="utf-8")
    B.main(site)
    made = json.loads((site / "best" / "index.json").read_text(encoding="utf-8"))
    check("says which prices and which houses", made == {"updated": "2026-12-23T17:23:45Z", "houses": [113, 114, 120, 124, 110, 111, 119, 123, 116, 117, 121, 125]} or
          (made["updated"] == "2026-12-23T17:23:45Z" and sorted(made["houses"]) == [110, 113, 125]), made)
    im = Image.open(site / "best" / "113.jpg")
    check("2x2", im.size == (1100, 668), im.size)
    red, green = im.getpixel((530, 230)), im.getpixel((530, 510))
    check("the icon and the dungeon's picture are in it", red[0] > red[1] + 60 and green[1] > green[0] + 60, (red, green))
    plain = im.getpixel((1060, 230))
    check("an icon that didn't load: a plain card", all(abs(a - b) < 8 for a, b in zip(plain, B.CARD)), plain)
    im = Image.open(site / "best" / "125.jpg")
    check("three parts: the last takes the whole line", im.size == (1100, 668) and all(abs(a - b) < 8 for a, b in zip(im.getpixel((550, 400)), B.CARD)), im.getpixel((550, 400)))
    check("one part: one line", Image.open(site / "best" / "110.jpg").size == (1100, 388), Image.open(site / "best" / "110.jpg").size)
    (site / "icons.json").unlink()
    B.main(site)
    check("no icon list yet: still drawn", (site / "best" / "113.jpg").exists())
print(f"{passed} passed, {failed} failed")
sys.exit(1 if failed else 0)
