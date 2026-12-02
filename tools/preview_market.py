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
    settings = dict(config.get("market") or {}, min_days=float(os.environ.get("MIN_DAYS", "1.5")))
    houses, status = u.market_flips(listings, {}, config, settings)
    names = (u.load_json(u.ITEM_CACHE, {}) or {}).get("items") or {}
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


if __name__ == "__main__":
    main()
