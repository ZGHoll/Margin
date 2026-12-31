"""Reading disenchants and dungeon runs from uploads, and combining them into site/verified.json.
Run with: python3 tests/data/test_verified.py (from the repo root)."""
import json
import pathlib, sys, tempfile
ROOT = pathlib.Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT))
import update_data as u

FILE = '''MarginScannerDB = {
["disenchant"] = {
["d:15287"] = "3;11174:5:3,11083:2:1",
},
["gold"] = {
["nodes"] = {
"1411,52.1,70.2,2447,1800000000",
},
["runs"] = {
{
["size"] = 5,
["items"] = {
[4306] = 22,
[10661] = 1,
},
["i"] = "Zul'Farrak",
["secs"] = 3900,
["start"] = 1800000000,
["id"] = 209,
},
{
["i"] = "Ragefire Chasm",
["secs"] = 600,
["items"] = {
},
["start"] = 1800001000,
},
},
},
}
'''
fails = 0
def check(name, ok, detail=None):
    global fails
    if not ok:
        fails += 1
        print(f"FAIL: {name}" + (f"  ({detail})" if detail is not None else ""))

r = u.parse_scan_text(FILE)
check("disenchant read", r["de"].get("15287") == [3, {"11174": [5, 3], "11083": [2, 1]}], r["de"])
check("two runs read", len(r["runs"]) == 2, r["runs"])
check("run loot", r["runs"][0]["items"] == {"4306": 22, "10661": 1} and r["runs"][0]["i"] == "Zul'Farrak", r["runs"][0])
u.SITE_DIR = pathlib.Path(tempfile.mkdtemp())
a = dict(r, who="p1", key="scan:1")
b = dict(r, who="p1", key="scan:2")   # the same player again: counted once
c = dict(u.parse_scan_text(FILE.replace("1800000000,\n[\"id\"]", "1800005000,\n[\"id\"]")), who="p2", key="scan:3")
out = u.build_verified([a, b, c], "now")
check("players", out["players"] == 2, out["players"])
check("disenchants once per player", out["disenchant"]["total"] == 6, out["disenchant"]["total"])
zf = out["dungeons"].get("Zul'Farrak") or {}
check("runs not double-counted", zf.get("runs") == 2 and zf.get("players") == 2, zf)
check("minutes", zf.get("mins") == 65.0, zf.get("mins"))
check("drops per run", zf.get("drops", {}).get("4306") == 22.0, zf.get("drops"))
# quiet error reports: read from a code upload, each player once, no names kept
ERR = 'MarginScannerDB = {\n["fromCode"] = 1,\n["errors"] = {\n"2|1.5.0|1800000000|MarginShop.lua:9: oops",\n"bad|x",\n},\n}\n'
e = u.parse_scan_text(ERR)
check("errors read, junk skipped", e["errors"] == [[2, "1.5.0", 1800000000, "MarginShop.lua:9: oops"]], e["errors"])
u.ERRORS_FILE = pathlib.Path(tempfile.mkdtemp()) / "addon_errors.json"
u.build_error_report([dict(e, who="p1", key="s:1"), dict(e, who="p1", key="s:2"), dict(e, who="p2", key="s:3")], "now")
rep = json.loads(u.ERRORS_FILE.read_text())["errors"]
check("error report per player", rep[0]["players"] == 2 and rep[0]["count"] == 4 and "who" not in rep[0], rep)
# real clear times: 3 runs by 2 players replace the estimate (REAL_DUNGEON_MINUTES feeds dungeons.json)
u.REAL_DUNGEON_MINUTES.clear()
RUNS = [{"who": "p1", "key": "r1", "runs": [{"i": "Stratholme", "id": 329, "start": 1, "secs": 2400, "clear": 2400, "size": 5, "items": {}},
                                            {"i": "Stratholme", "id": 329, "start": 2, "secs": 3000, "clear": 3000, "size": 5, "items": {}}]},
        {"who": "p2", "key": "r2", "runs": [{"i": "Stratholme", "id": 329, "start": 3, "secs": 2700, "clear": 2700, "size": 5, "items": {}},
                                            {"i": "Dire Maul", "id": 429, "start": 4, "secs": 1800, "clear": 1800, "size": 5, "items": {}}]}]
V = u.build_verified(RUNS, "now")
check("and the site is told so", V["dungeons"]["Stratholme"].get("real") is True and "real" not in V["dungeons"]["Dire Maul"], V["dungeons"])
check("real clear time from 3 runs by 2 players", u.REAL_DUNGEON_MINUTES.get("Stratholme") == 45, u.REAL_DUNGEON_MINUTES)
check("one run isn't enough", "Dire Maul" not in u.REAL_DUNGEON_MINUTES)
# 12/26/2026: one player farming a dungeon alone (20 quick solo clears of Zul'Farrak) counts once, not 20 times: it read 10 minutes
u.REAL_DUNGEON_MINUTES.clear()
zfb = ["Antu'sul", "Theka the Martyr", "Witch Doctor Zum'rah", "Hydromancer Velratha", "Chief Ukorz Sandscalp"]
farm = [{"i": "Zul'Farrak", "id": 209, "start": 100 + k, "secs": 640, "clear": 600 + k, "size": 1, "items": {}, "b": zfb} for k in range(20)]
grp = lambda who, st, clear: {"who": who, "key": who, "runs": [{"i": "Zul'Farrak", "id": 209, "start": st, "secs": clear, "clear": clear, "size": 5, "items": {}, "b": zfb}]}
Z = u.build_verified([{"who": "solo", "key": "solo", "runs": farm}, grp("g1", 1, 2100), grp("g2", 2, 2760)], "now")["dungeons"]["Zul'Farrak"]
check("two groups and a solo farmer aren't enough for a group's time", "Zul'Farrak" not in u.REAL_DUNGEON_MINUTES and "real" not in Z and "Zul'Farrak" not in u.GROUP_RUNS, Z)
Z2 = u.build_verified([{"who": "solo", "key": "solo", "runs": farm}, grp("g1", 1, 2100), grp("g2", 2, 2760), grp("g3", 3, 2400)], "now")["dungeons"]["Zul'Farrak"]
check("three groups are, and the solo runs don't count in it", Z2["mins"] == 40.0 and Z2.get("real") is True and u.REAL_DUNGEON_MINUTES.get("Zul'Farrak") == 40
      and sorted(u.GROUP_RUNS["Zul'Farrak"]) == ["g1", "g2", "g3"], Z2)
check("every clear is still counted", Z["clears"] == 22 and Z["players"] == 3, Z)
# 12/26/2026: a rush to the last boss skips what the dungeon's gold comes from, and one run sent from three addresses is one
u.REAL_DUNGEON_MINUTES.clear()
brd = lambda who, st, clear, b: {"who": who, "key": who, "runs": [{"i": "Blackrock Depths", "id": 230, "start": st, "secs": clear + 5, "clear": clear, "size": 5, "items": {}, "b": b}]}
most = ["Lord Roccor", "Houndmaster Grebmar", "Bael'Gar", "General Angerforge", "Golem Lord Argelmach", "Magmus", "Emperor Dagran Thaurissan"]
rush = ["Magmus", "Emperor Dagran Thaurissan"]
B = u.build_verified([brd("home", 1, 948, rush), brd("phone", 1, 948, rush), brd("cafe", 1, 948, rush), brd("x", 2, 9469, most)], "now")["dungeons"]["Blackrock Depths"]
check("rushes don't time a dungeon", "Blackrock Depths" not in u.REAL_DUNGEON_MINUTES and "real" not in B, B)
check("the same run from three addresses is one run", B["runs"] == 2 and B["clears"] == 2, B)
B = u.build_verified([brd("a", 1, 948, rush), brd("b", 2, 7200, most), brd("c", 3, 6000, most), brd("d", 4, 6600, most)], "now")["dungeons"]["Blackrock Depths"]
check("three whole clears do, the rush left out", B.get("real") is True and u.REAL_DUNGEON_MINUTES.get("Blackrock Depths") == 110 and B["clears"] == 4, B)
u.REAL_DUNGEON_MINUTES.clear()
u.build_verified([{"who": w, "key": w, "runs": [{"i": "The Shaper's Terrace", "start": n, "secs": 1500, "clear": 1500, "size": 5, "items": {}}]} for n, w in enumerate("abc", 1)], "now")
check("a dungeon with no boss list: every clear", u.REAL_DUNGEON_MINUTES.get("The Shaper's Terrace") == 25, u.REAL_DUNGEON_MINUTES)
# audit 12/20/2026: only full clears time a dungeon (two 1-minute zone-ins made Ragefire Chasm read 5 minutes)
u.REAL_DUNGEON_MINUTES.clear()
u.build_verified([{"who": "z1", "key": "z1", "runs": [{"i": "Ragefire Chasm", "id": 389, "start": 1, "secs": 66, "size": 5, "items": {}}]},
                  {"who": "z2", "key": "z2", "runs": [{"i": "Ragefire Chasm", "id": 389, "start": 2, "secs": 66, "size": 5, "items": {}},
                                                       {"i": "Ragefire Chasm", "id": 389, "start": 3, "secs": 1800, "size": 5, "items": {}}]}], "now")
check("zone-ins without a clear don't time a dungeon", "Ragefire Chasm" not in u.REAL_DUNGEON_MINUTES, u.REAL_DUNGEON_MINUTES)
# wings: a run counts for a wing when every boss it killed is from that wing
u.REAL_DUNGEON_MINUTES.clear()
mk = lambda who, st, secs, b: {"who": who, "key": who + str(st), "runs": [{"i": "Stratholme", "id": 329, "start": st, "secs": secs, "clear": secs, "size": 5, "items": {}, "b": b}]}
out = u.build_verified([mk("a", 1, 2400, ["Baron Rivendare", "Nerub'enkan"]), mk("a", 2, 3000, ["Maleki the Pallid", "Baron Rivendare"]), mk("b", 3, 2700, ["Baron Rivendare", "Baroness Anastari"]),
                        mk("b", 4, 3600, ["The Unforgiven", "Baron Rivendare"])], "now")
check("Undead wing gets its real time", u.REAL_DUNGEON_MINUTES.get("Stratholme: Undead") == 45, u.REAL_DUNGEON_MINUTES)
check("a run through both wings isn't given to one", "Stratholme: Live" not in u.REAL_DUNGEON_MINUTES)
check("bosses read from the saved file", u.parse_runs('["runs"] = {\n{\n["i"] = "Stratholme",\n["secs"] = 60,\n["b"] = {\n"Baron Rivendare", -- [1]\n},\n["items"] = {\n},\n},\n}\n')[0]["b"] == ["Baron Rivendare"])
# a dungeon new to Forever (not in the loot database) is listed from players' full clears: 3 clears by 2 players
nd = lambda who, st, clear: {"who": who, "key": who + str(st), "runs": [{"i": "Blackmaw Hold", "id": 2974, "start": st, "secs": clear + 60,
        "clear": clear, "size": 5, "lvl": 60, "money": 30000, "b": ["A", "B"], "items": {"13443": 1}}]}
u.build_verified([nd("a", 1, 1500), nd("a", 2, 1400)], "now")
check("two clears by one player: not listed yet", "Blackmaw Hold" not in u.PLAYER_DUNGEONS)
u.build_verified([nd("a", 1, 1500), nd("a", 2, 1400), nd("b", 3, 1600)], "now")
check("3 clears by 2 players: listed from their drops", u.PLAYER_DUNGEONS.get("Blackmaw Hold", {}).get("drops") == {"13443": 1.0}, u.PLAYER_DUNGEONS)
u.build_verified([mk("a", 1, 2400, ["Baron Rivendare"]), mk("b", 2, 2500, ["Baron Rivendare"]), mk("b", 3, 2600, ["Baron Rivendare"])], "now")
check("a dungeon the database has isn't added twice", not u.PLAYER_DUNGEONS, u.PLAYER_DUNGEONS)
print(f"test_verified.py: {'all passed' if not fails else str(fails) + ' failed'}")
sys.exit(1 if fails else 0)
