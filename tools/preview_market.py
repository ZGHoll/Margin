"""
Private preview of Market flips: runs the market-flip check on the current auctions with a lower history
requirement (MIN_DAYS, default 1.5) and writes preview/market.json. Nothing is published and the saved learning
data is not changed (the preview workflow only restores the cache, it never saves it back).
"""
import json
import os
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT))
import update_data as u  # noqa: E402


def main():
    config = json.loads((ROOT / "config.json").read_text(encoding="utf-8"))
    region = config.get("region", "us")
    token = u.get_token(os.environ["BLIZZARD_CLIENT_ID"], os.environ["BLIZZARD_CLIENT_SECRET"])
    listings = {}
    for rs in config.get("rulesets") or [{"id": config.get("ruleset", 1)}]:
        try:
            u.get_auction_prices(token, region, rs["id"], set(), listings)
        except Exception as err:
            print(f"Ruleset {rs['id']}: {err}")
    compare_realm_types(listings)
    find = os.environ.get("FIND", "").strip()   # "item id:total buyout in copper", e.g. "2589:777777"
    if find:
        item_id, price = (int(x) for x in find.split(":"))
        hits = sorted(key for key, rows in listings.items()
                      for _a, i, _q, buyout, *_ in rows if i == item_id and buyout == price)
        print(f"FIND {find}: found in {hits or 'no house'}")
        if not os.environ.get("MARKET", ""):
            return
    same = sum(1 for k, v in listings.items() if k.startswith("1:") and listings.get("2:" + k[2:]) == v)
    print(f"Diagnostics: {same} houses have identical listings in realm types 1 and 2 "
          f"({len([k for k in listings if k.startswith('1:')])} houses in realm type 1).")
    settings = dict(config.get("market") or {}, min_days=float(os.environ.get("MIN_DAYS", "1.5")))
    names = (u.load_json(u.ITEM_CACHE, {}) or {}).get("items") or {}
    for pct in (os.environ.get("DISCOUNTS") or "").split(","):   # e.g. "20,30,40": how many deals at each threshold
        if pct.strip():
            h, _st = u.market_flips(listings, names, config, dict(settings, min_discount=float(pct)))
            rows = [r for v in h.values() for r in v]
            profits = sorted(r[1] * r[3] * 0.95 - r[2] for r in rows)
            mine = h.get("1:113") or []
            print(f"DISCOUNT {pct}%: {len(rows)} deals across {len(h)} houses (house 113: {len(mine)}); "
                  f"profit each: median {profits[len(profits)//2] / 10000 if rows else 0:.2f}g, "
                  f"top {profits[-1] / 10000 if rows else 0:.2f}g")
    names = (u.load_json(u.ITEM_CACHE, {}) or {}).get("items") or {}
    houses, status = u.market_flips(listings, names, config, settings)
    items = {}
    for rows in houses.values():
        for r in rows:
            info = names.get(str(r[0]))
            if info:
                items[str(r[0])] = [info[2], info[1]]
    out = ROOT / "preview"
    out.mkdir(exist_ok=True)
    (out / "market.json").write_text(json.dumps({"houses": houses, "status": status, "items": items}), encoding="utf-8")
    print(f"Preview: {sum(len(v) for v in houses.values())} market flips across {len(houses)} houses; status {status}")
    # Diagnostics: how the current median compares with the learned normal price, and sample deals.
    known = (u.load_json(u.MARKET_FILE, {}) or {}).get("items") or {}
    for key in ("1:113", "2:113"):
        snap = u.market_snapshot(listings.get(key, []))
        ratios = []
        for item_id, (med, n) in snap.items():
            e = known.get(f"{key}:{item_id}")
            if e and e[0] > 0 and e[1] >= 24:
                ratios.append(med / e[0])
        ratios.sort()
        if ratios:
            q = lambda f: round(ratios[int(f * (len(ratios) - 1))], 2)
            print(f"{key}: {len(ratios)} items; current market price / normal: 10% {q(.1)}, 25% {q(.25)}, 50% {q(.5)}, 75% {q(.75)}, 90% {q(.9)}")
        for r in (houses.get(key) or [])[:12]:
            e = known.get(f"{key}:{r[0]}")
            nm = (names.get(str(r[0])) or [None, None, "?"])[2]
            print(f"  {nm} ({r[0]}): {r[1]} for {r[2]/10000:.2f}g = {r[2]/max(r[1],1)/10000:.4f}g each; normal {r[3]/10000:.4f}g; "
                  f"usual listings {r[4]}; runs {e and e[1]}; market now {snap.get(r[0], (0,0))[0]/10000:.4f}g")


def compare_realm_types(listings):
    """Do realm types share auction houses? Compares each house's auction ids with the same house in realm type 1,
    and shows when Blizzard made each copy (a mismatch with different times is just a snapshot taken at another moment)."""
    by_house = {}
    for key, rows in listings.items():
        rs, house = key.split(":")
        by_house.setdefault(house, {})[int(rs)] = {r[0] for r in rows}
    print("REALM TYPES: house | realm types | auction ids shared with realm type 1 | data times")
    for house in sorted(by_house, key=int):
        sets = by_house[house]
        base = sets.get(1)
        parts = []
        for rs in sorted(sets):
            if rs == 1 or base is None:
                continue
            both = len(base & sets[rs])
            parts.append(f"{rs}: {both}/{max(len(base), len(sets[rs]))} ({100 * both / max(len(base | sets[rs]), 1):.1f}%)")
        times = {rs: (u.AUCTION_HEADERS.get(f"/data/wow/ruleset/{rs}/auctions/{house}") or "?")[-12:] for rs in sorted(sets)}
        print(f"  {house} ({u.HOUSE_NAMES.get('1:' + house) or u.HOUSE_NAMES.get(next(iter(f'{r}:{house}' for r in sets)), '')}): "
              f"types {sorted(sets)} | {'; '.join(parts) or '-'} | {times}")


if __name__ == "__main__":
    main()
