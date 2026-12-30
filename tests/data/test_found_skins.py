"""Beasts players skinned (uploads) -> site/found-skins.json -> the hunting grounds, with nothing about the player."""
import json, pathlib, sys, tempfile
ROOT = pathlib.Path(__file__).resolve().parents[2]
sys.path[:0] = [str(ROOT), str(ROOT / "routes")]
import update_data as u
import build_skins as bs

fails = 0
def check(name, ok, detail=None):
    global fails
    if not ok:
        fails += 1
        print("FAIL: " + name + ("" if detail is None else f"  ({detail})"))

tmp = pathlib.Path(tempfile.mkdtemp())
u.SITE_DIR = tmp
HYJAL, STAG, SABER = 2482, 248041, 7431        # a zone and a beast nobody has places for, and one in Winterspring that's known

# ---- as the game saves it, or an upload code makes it
text = '''MarginScannerDB = {
["gold"] = {
["skins"] = {
"2482,40.1,50.2,248041,57,1798600000,8170*2+249427*1",
"2482,40.2,50.2,248041,56,1798600040,8170*1",
"1452,52.4,14.9,7431,55,1798600100,8170*1",
"broken",
"2482,40.1,50.2,248041,57,1798600000,",
},
["nodes"] = {
"1411,52.1,70.2,2447,1800000000",
},
},
}
'''
scan = u.parse_scan_text(text)
check("read from a file, broken lines left out", len(scan["skins"]) == 3 and scan["skins"][0] == [2482, 40.1, 50.2, STAG, 57, 1798600000, [[8170, 2], [249427, 1]]], scan["skins"])
check("herb spots beside them still read", scan["nodes"] == [[1411, 52.1, 70.2, 2447, 1800000000]])
check("no skins: an empty list", u.parse_scan_text("MarginScannerDB = {\n}\n")["skins"] == [])

# ---- gathered
n = u.build_found_skins([{"key": "s1", "who": "p1", "skins": scan["skins"]}, {"key": "s0", "who": "p1", "skins": scan["skins"] * 5}, {"key": "s2", "who": "p2"}], "now")
out = json.loads((tmp / "found-skins.json").read_text())
check("a player's newest upload counts, once", n == 3 and out["beasts"][str(STAG)] == {"n": 2, "players": 1, "low": 56, "high": 57, "items": {"8170": 3, "249427": 1}}, out["beasts"])
check("one player's word isn't a place yet", out["spots"] == [], out["spots"])
u.build_found_skins([{"key": "s1", "who": "p1", "skins": scan["skins"]}, {"key": "s2", "who": "p2", "skins": scan["skins"]}], "now")
out = json.loads((tmp / "found-skins.json").read_text())
check("two players: a place nobody had, once; none for a beast whose places are known", out["spots"] == [[HYJAL, 40.1, 50.2, STAG]] and out["beasts"][str(STAG)]["players"] == 2, out["spots"])
check("nothing about who", "p1" not in json.dumps(out) and set(out) == {"updated", "beasts", "spots"})
flood = [[HYJAL, a / 1, b / 1, STAG, 57, 1, [[8170, 900]]] for a in range(1, 99, 2) for b in range(1, 99, 2)]
u.build_found_skins([{"key": "s", "who": "p1", "skins": flood}, {"key": "t", "who": "p2", "skins": flood[:1]}], "now")
out = json.loads((tmp / "found-skins.json").read_text())
check("one player can't flood a zone, nor a beast", len(out["spots"]) <= u.FOUND_PER_PLAYER and out["beasts"][str(STAG)]["n"] == u.SKINS_PER_PLAYER + 1 and out["beasts"][str(STAG)]["items"]["8170"] == 20 * (u.SKINS_PER_PLAYER + 1), len(out["spots"]))

# ---- in the grounds: enough skins of a new beast make Mount Hyjal one
patch = [[HYJAL, round(40 + i * 0.9, 1), round(50 + j * 1.3, 1), STAG, 57, 1, [[8170, 1]] + ([[999999, 1]] if i == j == 0 else [])] for i in range(5) for j in range(5)]
bs.FOUND = pathlib.Path("nothing here")
before, _ = bs.grounds()
bs.FOUND = tmp / "found-skins.json"
# one player alone changes nothing: no new zone, no beast moved somewhere, no made-up yield (what a fresh reader tried, 12/29/2026)
fake = patch + [[1411, 30 + i * 0.7, 40.0, 7432, 59, 1, [[8170, 1]]] for i in range(60)] + [[1411, 50.0, 40.0, 3100, 9, 1, [[15410, 20]]] for i in range(300)]
u.build_found_skins([{"key": "s", "who": "p1", "skins": fake}], "now")
check("one player alone changes nothing", bs.grounds()[0] == before)
u.build_found_skins([{"key": "s", "who": "p1", "skins": patch[:13]}, {"key": "t", "who": "p2", "skins": patch[13:]}], "now")
after, beasts = bs.grounds()
mine = [g for g in after if g["zone"] == HYJAL]
check("no ground in Mount Hyjal without players", not [g for g in before if g["zone"] == HYJAL])
check("25 skins make one", len(mine) == 1 and mine[0]["what"] == "Stags" and mine[0]["low"] == mine[0]["high"] == 57, [(g["what"], g["low"]) for g in mine])
check("somebody's odd item isn't what the beast gives", beasts[STAG]["skin"] == {"8170": 1.0}, beasts[STAG]["skin"])
check("every other ground as it was", [g for g in after if g["zone"] != HYJAL] == before)
for broken in ("not json", "[]", "{}"):
    bs.FOUND.write_text(broken)
    check("a broken file counts as none: " + broken, len(bs.grounds()[0]) == len(before))

print(f"test_found_skins.py: {'all passed' if not fails else str(fails) + ' failed'}")
sys.exit(1 if fails else 0)
