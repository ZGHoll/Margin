"""Prints Blizzard API responses for exploring (manual workflow 'Explore Blizzard API'). Read-only; prints JSON
only, never the token. PATHS: comma-separated 'kind:/path' items (kind = dynamic or static),
e.g. 'dynamic:/data/wow/realm/index'."""
import json, os, sys
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
import update_data as u

token = u.get_token(os.environ["BLIZZARD_CLIENT_ID"].strip(), os.environ["BLIZZARD_CLIENT_SECRET"].strip())
region = "us"
for item in (os.environ.get("PATHS") or "").split(","):
    item = item.strip()
    if not item:
        continue
    kind, path = item.split(":", 1)
    ns = f"{kind}-forever-{region}"
    try:
        data = u.api_get(path, token, region, ns)
        text = json.dumps(data, indent=1)
        print(f"===== {ns} {path} ({len(text)} chars)")
        print(text[:8000])
    except Exception as err:
        print(f"===== {ns} {path}: ERROR {err}")

# IDRANGES=1: auction ID ranges per house (do houses use separate ID ranges? Could the addon tell its house from
# the auction IDs it sees?)
if os.environ.get("IDRANGES"):
    dyn = f"dynamic-forever-{region}"
    index = u.api_get("/data/wow/ruleset/1/auctions/", token, region, dyn)
    for house in (index or {}).get("auctions") or []:
        hid = house["id"]
        for part in ("", "/commodities"):
            data = u.api_get(f"/data/wow/ruleset/1/auctions/{hid}{part}", token, region, dyn) or {}
            ids = sorted(a.get("id") or 0 for a in data.get("auctions") or [])
            if ids:
                q = lambda f: ids[int(f * (len(ids) - 1))]
                print(f"house {hid}{part or ' items'}: {len(ids)} ids, min {ids[0]}, 5% {q(.05)}, median {q(.5)}, 95% {q(.95)}, max {ids[-1]}")
            else:
                print(f"house {hid}{part or ' items'}: no auctions")
