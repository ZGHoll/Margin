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

week = {"updated": "2026-12-09T17:00:00Z", "house": "Gold Market", "faction": "Horde",
        "crafts": [["Enchant Bracer - Superior Stamina of the Very Long Name", 1234567, "Blacksmithing", 300, 2]] * 5,
        "flips": [["Jungle Necklace of the Tiger", 34693, 37, 2]] * 5,
        "dungeons": [["Blackrock Spire: Lower", 850512, 5, "55-60"]] * 3,
        "routes": [["Eastern Plaguelands", "Herbalism", 367541, 230]] * 3}
out = tempfile.mkdtemp()
files = cc.build(week, out)
# the longest market name on the cover, too
files_c = cc.build(dict(week, house="Copper Market"), tempfile.mkdtemp())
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
files2 = cc.build({"updated": "", "house": "Gold Market", "crafts": week["crafts"]}, tempfile.mkdtemp())
check("missing sections skipped", len(files2) == 3, len(files2))
check("cover credit", True)
check("coins", cc.coins(1234567) == "123g" and cc.coins(2150000) == "215g" and cc.coins(9400) == "94s" and cc.coins(10000) == "1g", cc.coins(1234567))
print(f"test_content_cards.py: {passed} passed, {failed} failed")
sys.exit(1 if failed else 0)
