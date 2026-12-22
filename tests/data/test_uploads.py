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

# --- the item scan, with a dungeon run's loot written ahead of it (12/21/2026: the scan was lost)
RUN_FIRST = ('MarginScannerDB = {\n["gold"] = {\n["runs"] = {\n{\n["items"] = {\n[3669] = 1,\n[818] = 1,\n},\n["i"] = "Zul\'Farrak",\n'
             '["secs"] = 69,\n["start"] = 1800000000,\n},\n},\n},\n["items"] = {\nnil,\n"5,1,1,1,1,,Two",\n'
             '[25] = "7,1,2,2,7,INVTYPE_WEAPON,Worn Shortsword",\n},\n}\n')
got = u.parse_scan_text(RUN_FIRST)
check("item scan read past a run's loot", sorted(got["items"]) == ["2", "25"], got["items"])
check("the run keeps its own loot", got["runs"] and got["runs"][0]["items"] == {"3669": 1, "818": 1}, got["runs"])

# --- older copies of a player's file drop their item rows, on disk too; the newest keeps them
import json as _json, tempfile as _tf
with _tf.TemporaryDirectory() as _d:
    _now = 1_800_000_000_000
    _s = []
    for _i, _who in enumerate(["a", "a", "b"]):
        _p = pathlib.Path(_d) / f"scan_{_i}.json"
        _scan = {"key": f"scan:{_now - 1000 + _i}-x", "who": _who, "items": {"25": [1]}, "nodes": [1]}
        _p.write_text(_json.dumps(_scan))
        _s.append(dict(_scan, _path=_p))
    _kept, _ = u.prune_uploads(_s, _now)
    check("only the newest copy keeps its item rows", [bool(x["items"]) for x in _kept] == [False, True, True], _kept)
    _old = _json.loads((pathlib.Path(_d) / "scan_0.json").read_text())
    check("the older file is saved without them, the rest kept", _old["items"] == {} and _old["nodes"] == [1] and "_path" not in _old, _old)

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

# --- the Windows app sends no name (None): the one given on the Upload page stays; an empty one from the site clears it
_c = lambda *names: u.contributors([{"key": f"scan:{i}", "who": "a", "name": n} for i, n in enumerate(names)], [])
check("the app's uploads keep the credit name", _c("Ann", None, None)["names"] == ["Ann"], _c("Ann", None, None))
check("clearing the name on the site still works", _c("Ann", "", None)["names"] == [], _c("Ann", "", None))
_old = [{"key": "scan:00000000001000-a", "who": "a", "name": "Ann"}, {"key": "scan:00000000000900-a", "who": "a", "name": "An"}, {"key": "scan:09999999999999-a", "who": "a", "name": None}]
_kept, _gone = u.prune_uploads(_old, now_ms=9999999999999)
check("an old upload stays while it holds the credit name", [s["name"] for s in _kept] == ["Ann", None] and _gone == 1, _kept)
check("app only: counted, no name", _c(None) == {"players": 1, "scans": 1, "names": []}, _c(None))

print("Upload tests: " + ("all passed" if not fails else f"{fails} failed"))
sys.exit(1 if fails else 0)
