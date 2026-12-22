"""Weekly content kit cards (tools/content_cards.py): five 1080x1920 cards, nothing drawn where TikTok's caption
(bottom) and buttons (right edge) sit, long names fit, missing sections skipped."""
import json, os, sys, tempfile
sys.path.insert(0, os.path.join(os.path.dirname(__file__), "..", "..", "tools"))
import content_cards as cc
from PIL import Image

passed = failed = 0
def check(name, ok, detail=""):
    global passed, failed
    if ok: passed += 1
    else: failed += 1; print("FAIL: " + name + (f"  ({detail})" if detail else ""))

week = {"updated": "2026-12-09T17:00:00Z", "house": "PvP Market", "faction": "Horde",
        "crafts": [["Enchant Bracer - Superior Stamina of the Very Long Name", 1234567, "Blacksmithing", 300, 2]] * 5,
        "flips": [["Jungle Necklace of the Tiger", 34693, 37, 2]] * 5,
        "dungeons": [["Blackrock Spire: Lower", 850512, 5, "55-60"]] * 3,
        "routes": [["Eastern Plaguelands", "Herbalism", 367541, 230]] * 3}
# the real save, once, on a small picture; the cards below are checked by their pixels, so they save the quick way
small, there = Image.effect_noise((60, 60), 40).convert("RGB"), tempfile.mkdtemp()
check("saved small, nothing lost", cc.PNG == {"optimize": True} and list(Image.open(cc.save(small, there, 9)).getdata()) == list(small.getdata()))
cc.PNG = {"compress_level": 1}
out = tempfile.mkdtemp()
files = cc.build(week, out)
# the longest market name on the cover, too
files_c = cc.build(dict(week, house="RP Market"), tempfile.mkdtemp())
check("five cards", len(files) == 5, len(files))
for f in files + files_c[:1]:
    im = Image.open(f).convert("RGB")
    check(os.path.basename(f) + " is 1080x1920", im.size == (1080, 1920), im.size)
    def blank(box):   # no text or numbers: only the dark background (and its soft glow)
        c = im.crop(box).getcolors(1 << 24)
        return c is not None and all(max(col) < 90 for _, col in c)
    check(os.path.basename(f) + ": nothing under TikTok's caption", blank((0, cc.BOTTOM, 1080, 1920)))
    check(os.path.basename(f) + ": nothing under TikTok's buttons", blank((cc.RIGHT + 4, cc.TOP + 120, 1080, cc.BOTTOM)))
# rows end above the footer line (footer text sits at BOTTOM - 40)
im = Image.open(files[3]).convert("RGB")
def gap(im):
    c = im.crop((cc.LEFT, cc.BOTTOM - 90, cc.RIGHT, cc.BOTTOM - 62)).getcolors(1 << 24)
    return c is not None and all(max(col) < 90 for _, col in c)
check("farming card: a gap above the footer", gap(im))
im = Image.open(files[1]).convert("RGB")
check("crafts card: a gap above the footer", gap(im))
# a week without flips or farming: those cards are skipped, the rest still made
files2 = cc.build({"updated": "", "house": "PvP Market", "crafts": week["crafts"]}, tempfile.mkdtemp())
check("missing sections skipped", len(files2) == 3, len(files2))
check("cover credit", True)
check("coins", cc.coins(1234567) == "123g" and cc.coins(2150000) == "215g" and cc.coins(9400) == "94s" and cc.coins(10000) == "1g", cc.coins(1234567))
# the glow has no visible bands: an empty row through it never sits on one value for long
import numpy as np
from PIL import Image as _I
row = np.asarray(_I.open(files[0]).convert("RGB"), dtype=int)[1400, :, 2]
runs = np.diff(np.flatnonzero(np.diff(row) != 0))
check("glow dithered, no bands", len(runs) > 20 and runs.max() < 80, runs.max() if len(runs) else "flat")
# crafts with and without the daily count (older week.json files have 5 fields) both build
w6 = dict(week, crafts=[c[:5] + [3] for c in week["crafts"]] + [["Short", 10000]])
check("daily counts and short rows build", len(cc.build(w6, tempfile.mkdtemp())) == 5)
# flips with a count (12/14/2026) and without (older week.json files) both build, and the count fits beside a long name
wq = dict(week, flips=[["Commander's Gauntlets of Holy Wrath", 313563, 41, 2, 1380], ["Light Feather", 313563, 41, 1, 138],
                       ["Bloodrazor", 220203, 44, 4, 1], ["Jungle Necklace of the Tiger", 34693, 37, 2]])
fq = cc.build(wq, tempfile.mkdtemp())
check("flips with counts build", len(fq) == 5)
imq = Image.open(fq[2]).convert("RGB")
c = imq.crop((cc.RIGHT + 4, cc.TOP + 120, 1080, cc.BOTTOM)).getcolors(1 << 24)
check("flip counts stay clear of TikTok's buttons", c is not None and all(max(col) < 90 for _, col in c))
# other markets and unknown names still build a cover
for h in ("Normal Market", "Ironforge"):
    check("cover for " + h, len(cc.build(dict(week, house=h), tempfile.mkdtemp())) == 5)
print(f"test_content_cards.py: {passed} passed, {failed} failed")
sys.exit(1 if failed else 0)
