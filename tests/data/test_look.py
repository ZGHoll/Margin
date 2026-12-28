"""The new look: the separate pages (doc.css) have the same colours as the site (look.css), the pages Zach's rules cover
say what they should, and every page loads its styles in the right order.
Run with: python3 tests/data/test_look.py (from the repo root)."""
import pathlib, re, sys
ROOT = pathlib.Path(__file__).resolve().parents[2]
SITE = ROOT / "site"
fails = 0
def check(name, ok, detail=None):
    global fails
    if not ok:
        fails += 1
        print("FAIL: " + name + ("" if detail is None else f"  ({detail})"))
read = lambda f: (SITE / f).read_text(encoding="utf-8")

def blocks(css):
    out = {}
    for sel, body in re.findall(r"(?m)^(:root(?:\[data-theme=\"\w+\"\])?) \{(.*?)\}", css, re.S):
        out.setdefault(sel, dict(re.findall(r"(--[\w-]+):\s*([^;]+);", body)))
    return out
a, b = blocks(read("look.css")), blocks(read("doc.css"))
check("three themes in each", len(a) == 3 and list(a) == list(b), (list(a), list(b)))
for t in a:
    diff = [k for k in set(a[t]) | set(b.get(t, {})) if a[t].get(k) != b.get(t, {}).get(k)]
    check(f"the same colours on the separate pages: {t}", not diff, diff)
for f in ("upload.html", "client.html", "whats-new.html", "404.html"):
    s = read(f)
    check(f"{f}: doc.css comes last", s.index("/c.css") < s.index("/doc.css"))
    check(f"{f}: the six sections are in its header", all(f'href="/{x}"' in s for x in ("plan", "crafting", "routes", "prices", "dungeons", "raid")))
item = (ROOT / "update_data.py").read_text(encoding="utf-8")
check("item pages load it too", 'href="../doc.css"' in item)
index = read("index.html")
check("the site's own: style, c, look", index.index("style.css") < index.index("c.css") < index.index("look.css"))
check("and its scripts in order", index.index("app.js") < index.index("look.js") < index.index("pages.js") < index.index("places.js"))
# words (Zach, 12/28/2026: "Dearer as a word won't work")
for f in ("app.js", "look.js", "pages.js", "places.js", "index.html"):
    hits = [x for x in re.findall(r"[^\n]*[Dd]earer[^\n]*", read(f)) if not re.match(r"\s*(//|\*|/\*)", x.strip()) and "//" not in x.split("earer")[0]]
    check(f"{f} never says dearer", not hits, [h.strip()[:90] for h in hits][:2])
# what moves is moved, not re-laid out
look = read("look.css")
slow = [x for x in re.findall(r"transition:([^;}]*)", look) if re.search(r"\b(left|top|right|bottom|height|margin|padding)\b", x)]
check("nothing animates its place or height", not slow, slow[:3])
print("test_look.py: " + ("all passed" if not fails else f"{fails} failed"))
sys.exit(1 if fails else 0)
