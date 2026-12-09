"""Sales-count check (12/09/2026): why do some crafted items read as selling 100+ a day?
Reads the hourly update's cache (sales.json history, sales_state.json = last run's listings) and the site's
data.json for names, and writes a JSON report: per item at one house, the daily counts, the listings up now,
how they split by time left, and their price spread. Reads only; changes nothing.
Usage: python3 tools/diag_sales.py <cache dir> <site dir with data.json> <house key, e.g. 1:113> <out.json>"""
import json
import sys
from collections import Counter

cache, site, key, out = sys.argv[1:5]
hist = json.load(open(f"{cache}/sales.json"))
state = json.load(open(f"{cache}/sales_state.json"))
try:   # the corrected count kept beside it since 12/09/2026 (count_sold_v3)
    v3 = json.load(open(f"{cache}/sales_v3.json"))
except (OSError, ValueError):
    v3 = {}
v3s = (v3.get("houses") or {}).get(key) or {}
data = json.load(open(f"{site}/data.json"))
names = data.get("names") or {}
series = (hist.get("houses") or {}).get(key) or {}
hours = hist.get("hours") or []
days = hist.get("days") or []
watched = sum(hours[-7:])
listed = (state.get("prev") or {}).get(key) or {}

rows = []
for item, s in series.items():
    units = sum(s[-7:])
    per_day = units / watched * 24 if watched >= 12 else None
    now = listed.get(item) or {}
    qtys = [v[0] for v in now.values()]
    prices = sorted(v[2] for v in now.values() if len(v) > 2 and v[2])
    s3 = v3s.get(item) or []
    # the corrected count only covers the days since it started: compare like with like (those days only)
    k = len([h for h in (v3.get("hours") or [])][-7:]) if v3 else 0
    k3 = min(k, len(s3))
    w3 = sum((v3.get("hours") or [])[-k3:]) if k3 else 0
    rows.append({
        "v3_per_day": round(sum(s3[-k3:]) / w3 * 24, 1) if k3 and w3 >= 6 else None,
        "live_same_days": round(sum(s[-k3:]) / w3 * 24, 1) if k3 and w3 >= 6 else None,
        "id": item, "name": names.get(item) or names.get(str(item)) or "",
        "per_day": round(per_day, 1) if per_day is not None else None,
        "last_days": s[-7:],
        "listings_now": len(now), "units_now": sum(qtys),
        "stackable": any(q > 1 for q in qtys),
        "time_left": dict(Counter(v[1] or "?" for v in now.values())),
        "price_min": prices[0] if prices else None,
        "price_median": prices[len(prices) // 2] if prices else None,
        "price_max": prices[-1] if prices else None,
    })
rows.sort(key=lambda r: -(r["per_day"] or 0))
report = {"house": key, "days": days[-7:], "hours": hours[-7:], "method": hist.get("method"),
          "items_tracked": len(series), "top": rows[:60],
          "watch": [r for r in rows if r["name"] in ("Crimson Silk Robe", "Sageblade", "Belt of the Archmage",
                    "Felcloth Gloves", "Demon Forged Breastplate", "Blue Overalls", "Star Belt", "Runecloth")]}
json.dump(report, open(out, "w"), indent=1)
print(f"{len(series)} items; top: " + ", ".join(f"{r['name']} {r['per_day']}/day ({r['listings_now']} up)" for r in rows[:10]))
for r in report["watch"]:
    print(f"  {r['name']}: live {r['live_same_days']}/day, corrected {r['v3_per_day']}/day, {r['listings_now']} up")
