"""The traffic report (tools/traffic.py): how many came through each profile's own link, zero included, and the pages that carry them."""
import re, sys
from pathlib import Path
ROOT = Path(__file__).resolve().parent.parent.parent
sys.path.insert(0, str(ROOT / "tools"))
import section_pages as S, traffic as T
bad = 0
def check(label, cond, info=""):
    global bad
    if not cond: bad += 1; print("FAIL", label, info)
row = lambda path, v, n: {"count": v, "sum": {"visits": n}, "dimensions": {"requestPath": path}}
raw = {k: [] for k in ("total", "days", "devices", "countries", "referers")}
raw["pages"] = [row("/plan", 90, 40), row("/tiktok", 12, 11), row("/instagram.html", 2, 2), row("/item/tiktok", 5, 5)]
got = T.summarise(raw)
check("each link's own visits, none as 0", [(x["name"], x["visits"], x["views"]) for x in got["links"]] == [("tiktok", 11, 12), ("youtube", 0, 0), ("instagram", 2, 2)], got["links"])
app = (ROOT / "site" / "app.js").read_text(encoding="utf-8")
known = re.search(r"var FROM = /\\/\(([a-z|]+)\)", app)
check("the site, the pages and the report know the same links", known and tuple(known[1].split("|")) == S.FROM == T.FROM, (known and known[1], S.FROM, T.FROM))
check("no link has a section's name", not set(S.FROM) & set(S.SECTIONS))
print("test_traffic.py: " + ("all passed" if not bad else f"{bad} failed"))
sys.exit(1 if bad else 0)
