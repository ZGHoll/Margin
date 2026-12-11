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
if hist.get("method") == 3:   # the corrected count became the main one on 12/10/2026: the trial file is old
    v3 = {}
v3s = (v3.get("houses") or {}).get(key) or {}
try:   # the count with stack relists, run beside the main one until it takes over (12/10/2026)
    v4 = json.load(open(f"{cache}/sales_v4.json"))
except (OSError, ValueError):
    v4 = {}
v4s = (v4.get("houses") or {}).get(key) or {}
v4h = sum(v4.get("hours") or [])
data = json.load(open(f"{site}/data.json"))
names = data.get("names") or {}
series = (hist.get("houses") or {}).get(key) or {}
hours = hist.get("hours") or []
days = hist.get("days") or []
watched = sum(hours[-7:])
listed = (state.get("prev") or {}).get(key) or {}

# Real sales players reported from their mail (Margin Tools upload codes' s=, 12/09/2026): each sale once,
# whichever of a player's uploads carried it. Market letter + ruleset -> this house; item names -> ids.
import glob
import time as _time
rs_key, house_id = key.split(":")
fac = {"Horde": "H", "Alliance": "A", "Blackwater": "B"}
market = "?"
for h in data.get("houses") or []:
    if str(h.get("id")) == house_id:
        market = next((v for k, v in fac.items() if k in str(h.get("name") or "")), "?")
by_name = {str(v).lower(): str(k) for k, v in names.items()}
reported, reporters = {}, {}
in_window = {}   # reported sales inside the hours the count covers: the count there can't be lower than these
from datetime import datetime as _dt
try:
    _upd = _dt.fromisoformat(str(hist.get("updated")).replace("Z", "+00:00")).timestamp()
except ValueError:
    _upd = _time.time()
window_start = _upd - sum(hours) * 3600
seen = set()
week_ago = _time.time() - 7 * 86400
for path in glob.glob(f"{cache}/uploads/scan_*.json"):
    try:
        scan = json.load(open(path))
    except (OSError, ValueError):
        continue
    who = scan.get("who") or scan.get("key")
    for t, rs, mk, item, qty, each in scan.get("sales") or []:
        if str(rs) != rs_key or mk != market or t < week_ago:
            continue
        iid = item if str(item).isdigit() else by_name.get(str(item).lower())
        if not iid or (who, t, iid, qty, each) in seen:
            continue
        seen.add((who, t, iid, qty, each))
        reported[iid] = reported.get(iid, 0) + qty
        if t >= window_start:
            in_window[iid] = in_window.get(iid, 0) + qty
        reporters.setdefault(iid, set()).add(who)

rows = []
for item in set(reported) - set(series):
    series[item] = []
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
        "reported_7d": reported.get(item, 0), "reported_window": in_window.get(item, 0), "counted_window": sum(s), "reported_players": len(reporters.get(item, ())),
        "v3_per_day": round(sum(s3[-k3:]) / w3 * 24, 1) if k3 and w3 >= 6 else None,
        "live_same_days": round(sum(s[-k3:]) / w3 * 24, 1) if k3 and w3 >= 6 else None,
        "id": item, "name": names.get(item) or names.get(str(item)) or "",
        "per_day": round(per_day, 1) if per_day is not None else None,
        "new_per_day": round(sum(v4s.get(item) or []) / v4h * 24, 1) if v4h >= 1 else None,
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
          "reported": [r for r in rows if r["reported_7d"]],
          "watch": [r for r in rows if r["reported_7d"] or r["name"] in ("Crimson Silk Robe", "Sageblade", "Belt of the Archmage",
                    "Felcloth Gloves", "Demon Forged Breastplate", "Blue Overalls", "Star Belt", "Runecloth",
                    "Brilliant Wizard Oil", "Brilliant Mana Oil")]}
json.dump(report, open(out, "w"), indent=1)
print(f"{len(series)} items; top: " + ", ".join(f"{r['name']} {r['per_day']}/day ({r['listings_now']} up)" for r in rows[:10]))
if v4h:
    print(f"Stack relists, beside the main count for {v4h:.1f} hours (sales a day, main -> new):")
    for r in sorted(rows, key=lambda r: -(r["per_day"] or 0))[:25] + [r for r in report["watch"] if r not in rows[:25]]:
        print(f"  {r['name']}: {r['per_day']} -> {r['new_per_day']} ({r['listings_now']} up)")
print(f"Count window: {sum(hours):.1f} hours. Reported sales inside it vs the count (the count should be at least as high):")
low = 0
for r in sorted(report["watch"], key=lambda r: -(r["reported_window"] or 0)):
    flag = "  << COUNT LOWER" if r["counted_window"] < r["reported_window"] else ""
    low += bool(flag)
    print(f"  {r['name']}: counted {r['counted_window']} ({r['per_day']}/day), reported {r['reported_window']} "
          f"(7 days: {r['reported_7d']}), {r['listings_now']} up{flag}")
print(f"{low} items counted lower than one player's own sales")
