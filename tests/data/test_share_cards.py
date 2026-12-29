"""Every address on the site shows a card of its own when it's pasted (12/29/2026, Zach: "all url pages on the site (Ledger, DE,
etc) need embed cards"): a title, a sentence and a 1200 x 630 picture that's really there. A new page without one fails here."""
import re, sys
from pathlib import Path
from PIL import Image
ROOT = Path(__file__).resolve().parent.parent.parent
sys.path.insert(0, str(ROOT / "tools")); sys.path.insert(0, str(ROOT))
import section_pages as S

SITE, ok, bad = ROOT / "site", 0, 0
def check(label, cond, info=""):
    global ok, bad
    if cond: ok += 1
    else: bad += 1; print("FAIL", label, info)

NOT = {"404", "not-me", "review"}                    # nothing to share there
PLAIN = {"app": "client", "testers": "home"}         # /app is only the way to /client; the testers' page says nothing about itself
src = (SITE / "index.html").read_text(encoding="utf-8")
pages = {n: S.page_for(src, n, t, d) for n, (t, d) in S.SECTIONS.items()}
pages["home"] = src
for f in SITE.glob("*.html"):
    if f.stem not in NOT and f.stem not in S.SECTIONS and f.stem != "index": pages[f.stem] = f.read_text(encoding="utf-8")
seen = {}
for n, t in sorted(pages.items()):
    m = dict(re.findall(r'<meta (?:property|name)="((?:og|twitter):[a-z:]+)" content="([^"]*)"', t))
    img = re.fullmatch(r"https://margintools\.app/(og/([a-z-]+)\.jpg)\?v=\d+", m.get("og:image", ""))
    check(f"{n}: its own picture", img and img[2] == PLAIN.get(n, n), m.get("og:image"))
    if img: check(f"{n}: the picture is there, 1200 x 630, under 300 KB", (SITE / img[1]).exists() and Image.open(SITE / img[1]).size == (1200, 630) and (SITE / img[1]).stat().st_size < 300000)
    check(f"{n}: shown big", m.get("twitter:card") == "summary_large_image", m.get("twitter:card"))
    check(f"{n}: a title and a sentence of its own", m.get("og:title") and m.get("og:description") and (n in PLAIN or (m["og:title"], m["og:description"]) not in seen.values()), m.get("og:description"))
    if m.get("twitter:image"): check(f"{n}: the same picture on X", m["twitter:image"] == m["og:image"])
    if n not in PLAIN: seen[n] = (m.get("og:title"), m.get("og:description"))
check("a card is drawn for every page", {p.stem for p in (SITE / "og").glob("*.jpg")} == {PLAIN.get(n, n) for n in pages}, {p.stem for p in (SITE / "og").glob("*.jpg")} ^ {PLAIN.get(n, n) for n in pages})
cards = (ROOT / "tools" / "share_cards.py").read_text(encoding="utf-8")
check("... and the tool knows them all", all(f'"{p.stem}": (' in cards for p in (SITE / "og").glob("*.jpg")))
upd = (ROOT / "update_data.py").read_text(encoding="utf-8")
check("item pages: the item's own icon, small beside the words", 'property="og:image" content="{card}"' in upd and 'name="twitter:card" content="{cardkind}"' in upd)
print(f"test_share_cards.py: {ok} passed, {bad} failed")
sys.exit(1 if bad else 0)
