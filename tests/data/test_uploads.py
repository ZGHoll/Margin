"""Stored uploads are pruned (each player's newest kept), and site error alerts (where, what's marked as told).
Run with: python3 tests/data/test_uploads.py (from the repo root)."""
import io, json, os, pathlib, sys, tempfile
ROOT = pathlib.Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT))
import update_data as u

fails = 0
def check(name, ok, detail=None):
    global fails
    if not ok:
        fails += 1
        print("FAIL: " + name + ("" if detail is None else f"  ({detail})"))

# --- prune_uploads
DAY = 86400000
now = 1800000000000
tmp = pathlib.Path(tempfile.mkdtemp())
def scan(who, days_ago):
    key = "scan:" + str(now - days_ago * DAY).zfill(14) + "-" + who
    p = tmp / (key.replace(":", "_") + ".json")
    p.write_text("{}")
    return {"key": key, "who": who, "items": {}, "_path": p}
s = [scan("a", 100), scan("a", 60), scan("a", 2), scan("b", 200), scan("c", 10)]
kept, removed = u.prune_uploads(s, now)
keys = {(x["who"], round((now - int(x["key"][5:19])) / DAY)) for x in kept}
check("old scans removed", removed == 2, removed)
check("recent ones and each player's newest kept", keys == {("a", 2), ("b", 200), ("c", 10)}, keys)
check("removed files are gone from the folder", len(list(tmp.glob("*.json"))) == 3)

# --- error_place
e = {"src": "https://margintools.app/app.js?v=d95acc6", "line": 812, "col": 14, "v": "d95acc6"}
check("place with a link to the line", u.error_place(e) == "[app.js:812:14](<https://github.com/ZGHoll/Margin/blob/d95acc6/site/app.js#L812>)", u.error_place(e))
e = {"src": "", "line": 0, "stack": "TypeError\n at f (https://margintools.app/app.js?v=abc1234:2451:9)", "v": "abc1234"}
check("no line given: taken from the stack", "app.js:2451:9" in u.error_place(e), u.error_place(e))
check("nothing known", u.error_place({}) == "page:0", u.error_place({}))

# --- check_site_errors: only what was posted is marked as told; gone kinds are dropped
u.CACHE_DIR = tmp
(tmp / "site_errors_seen.json").write_text(json.dumps({"old-gone": 3}))
errors = [{"sig": f"s{i}", "msg": f"error {i}", "count": 20 - i, "src": "x/app.js", "line": i + 1} for i in range(10)]
posted = []
class Resp(io.BytesIO):
    def __enter__(self): return self
    def __exit__(self, *a): return False
def fake_urlopen(req, timeout=0):
    if req.full_url.endswith("/errors"):
        return Resp(json.dumps({"errors": errors}).encode())
    posted.append(json.loads(req.data))
    return Resp(b"")
u.urllib.request.urlopen = fake_urlopen
os.environ.update(MARGIN_PULL_KEY="k", DISCORD_ALERT_WEBHOOK_URL="https://hook.test/x")
u.check_site_errors({"uploads": {"url": "https://up.test"}})
seen = json.loads((tmp / "site_errors_seen.json").read_text())
check("one post with 8 errors", len(posted) == 1 and posted[0]["content"].count("\n- ") == 8, posted and posted[0]["content"])
check("no pings from report text", posted and posted[0].get("allowed_mentions") == {"parse": []})
check("only the 8 posted are marked as told", len(seen) == 8 and "s8" not in seen, sorted(seen))
check("kinds no longer reported are dropped", "old-gone" not in seen)
u.check_site_errors({"uploads": {"url": "https://up.test"}})
check("the other 2 go out next time", len(posted) == 2 and posted[1]["content"].count("\n- ") == 2, posted[-1]["content"])

print("Upload tests: " + ("all passed" if not fails else f"{fails} failed"))
sys.exit(1 if fails else 0)
