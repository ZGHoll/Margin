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
