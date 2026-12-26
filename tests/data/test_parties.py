"""Party runs on the leaderboards (12/20/2026): one upload lists the party, uploads of the same run join up, the slowest
time counts, made-up people never show, and names stay off for whoever asked. python3 tests/data/test_parties.py"""
import hashlib, json, pathlib, sys, tempfile
ROOT = pathlib.Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT))
import update_data as u

fails = 0
def check(name, ok, detail=None):
    global fails
    if not ok:
        fails += 1
        print("FAIL: " + name + ("" if detail is None else f"  ({detail})"))

# the file side, as WoW writes it
text = '''MarginScannerDB = {
["gold"] = {
["runs"] = {
{
["i"] = "Scholomance",
["secs"] = 2000,
["clear"] = 1800,
["start"] = 1800000000,
["pin"] = 1799999990,
["pend"] = 1800001900,
["pt"] = {
"Ada Vale;MAGE;a", -- [1]
"Bo Reed;ROGUE;ah", -- [2]
"Cy O'Holt;WARRIOR;", -- [3]
"Di Marsh;DRUID;", -- [4]
"S\u00fa L\u00f1;PRIEST;a", -- [5]
},
["items"] = {
[13468] = 1,
},
},
},
},
}
'''
r = (u.parse_scan_text(text).get("runs") or [{}])[0]
check("the party is read", r.get("pt", [])[:1] == [["Ada Vale", "MAGE", "a"]] and len(r["pt"]) == 5 and r["pt"][4][0] == "S\u00fa L\u00f1", r.get("pt"))
check("its clock is read", r.get("pin") == 1799999990 and r.get("pend") == 1800001900, r)
check("and the loot still is", r.get("items") == {"13468": 1}, r.get("items"))

tmp = pathlib.Path(tempfile.mkdtemp())
u.SITE_DIR = tmp
now = 1800000000
week = u.board_week_start(now)
PEOPLE = {"Ada Vale": 8, "Bo Reed": 4, "Cy Holt": 1, "Di Marsh": 11, "Su Ln": 5, "Ed Fox": 3, "Flo Pike": 9}
CLS = {8: "MAGE", 4: "ROGUE", 1: "WARRIOR", 11: "DRUID", 5: "PRIEST", 3: "HUNTER", 9: "WARLOCK"}
GUILD = dict.fromkeys(PEOPLE, "Ashen Vow")
asked = []
def lookup(name):
    asked.append(name)
    if name not in PEOPLE:
        return None
    return {"character_class": {"id": PEOPLE[name]}, "faction": {"name": "Horde", "type": "HORDE"}, "ruleset": {"id": 1, "name": "PvP"},
            "guild": {"name": GUILD[name]} if GUILD[name] else None}
FIVE = ["Ada Vale", "Bo Reed", "Cy Holt", "Di Marsh", "Su Ln"]
def run(pin, secs, five=FIVE, flags={}, cls={}, clear=None, name="Scholomance", **more):
    return dict({"i": name, "start": pin, "secs": secs, "clear": clear or secs - 5, "value": 1, "size": 5, "pin": pin, "pend": pin + secs,
                 "pt": [[n, cls.get(n, CLS.get(PEOPLE.get(n), "MAGE")), flags.get(n, "")] for n in five]}, **more)
def build(*uploads, reset=True, when=now, look=lookup):
    if reset:
        n = len(list(tmp.glob("p*.json")))
        u.PARTY_FILE, u.CHARACTER_FILE, u.BOARD_BEST_FILE = tmp / f"p{n}.json", tmp / f"c{n}.json", tmp / f"b{n}.json"
        u.save_json(u.PARTY_FILE, {})
    u.CHARACTER_LOOKUP = look
    out = u.build_leaderboards([{"key": f"scan:{i}", "who": w, "runs": rs} for i, (w, rs) in enumerate(uploads)], "x", {}, None, now=when)
    return out.get("Scholomance", {}).get("week", {}), out.get("Scholomance", {}).get("all", {})

w, a = build(("a", [run(now - 5000, 1500, flags={"Bo Reed": "ah"})]))
check("one upload lists the party", len(w.get("party", [])) == 1, w)
p = w["party"][0]
check("guild, faction and ruleset from Blizzard", p[:3] == ["Ashen Vow", "Horde", "PvP"], p)
check("everyone by name, but \"Show me\" off by class only", sorted(p[3]) == sorted([["Ada Vale", "MAGE"], ["", "ROGUE"], ["Cy Holt", "WARRIOR"], ["Di Marsh", "DRUID"], ["Su Ln", "PRIEST"]]), p[3])
check("time, start and one upload", p[4:] == [1500, now - 5000, 1], p[4:])
check("the player boards are still there", len(w["fast"]) == 1 and w["fast"][0][0] == "", w["fast"])
site = (tmp / "leaderboards.json").read_text(encoding="utf-8")
check("saved for the site, the hidden name nowhere in it", "Ada Vale" in site and "Bo Reed" not in site)

# three members upload the same run: one row, the slowest time; one hour later from the saved copy, the same
w, a = build(("a", [run(now - 5000, 1500)]), ("b", [run(now - 4990, 1491)]), ("c", [run(now - 5040, 1541)]))
check("three uploads, one run", len(w["party"]) == 1 and w["party"][0][4] == 1541 and w["party"][0][6] == 3, w["party"])
# one person sending the same file from two addresses (same leaderboard name): one upload that agrees, not two
def buildn(*uploads):
    n = len(list(tmp.glob("p*.json")))
    u.PARTY_FILE, u.CHARACTER_FILE, u.BOARD_BEST_FILE = tmp / f"p{n}.json", tmp / f"c{n}.json", tmp / f"b{n}.json"
    u.save_json(u.PARTY_FILE, {})
    u.CHARACTER_LOOKUP = lookup
    out = u.build_leaderboards([{"key": f"scan:n{i}", "who": w, "board": b, "runs": rs} for i, (w, b, rs) in enumerate(uploads)], "x", {}, None, now=now)
    return out.get("Scholomance", {}).get("week", {})
w2 = buildn(("home", "Ada Vale", [run(now - 5000, 1500)]), ("phone", "Ada Vale", [run(now - 5000, 1500)]))
check("the same name from two addresses: one upload", w2["party"][0][6] == 1, w2["party"])
w2 = buildn(("home", "Ada Vale", [run(now - 5000, 1500)]), ("x2", "Bo Reed", [run(now - 4990, 1491)]))
check("two names: two uploads agree", w2["party"][0][6] == 2, w2["party"])
n = len(asked)
w, a = build(("z", []), reset=False)
check("still there once the uploads are gone, nobody asked again", len(w.get("party", [])) == 1 and len(asked) == n, w)
w, a = build(("z", []), reset=False, when=now + 8 * 86400)
check("next week: all-time only", not w.get("party") and len(a.get("party", [])) == 1, (w, a))

# the same party counts once, with its best; guilds count their clears; a mixed party has no guild
other = ["Ed Fox"] + FIVE[1:]
w, a = build(("a", [run(now - 9000, 1600), run(now - 5000, 1500), run(now - 20000, 1400, five=other)]))
check("each party once, fastest first", [x[4] for x in w["party"]] == [1400, 1500], w["party"])
check("a guild once, with its clears", len(w["guild"]) == 1 and w["guild"][0][0] == "Ashen Vow" and w["guild"][0][4] == 1400 and w["guild"][0][6] == 3, w["guild"])
GUILD["Di Marsh"] = ""
w, a = build(("a", [run(now - 5000, 1500)]))
check("not all in one guild: a mixed party", w["party"][0][0] == "" and w["guild"] == [], w)
GUILD["Di Marsh"] = "Ashen Vow"

# Europe (12/26/2026): its characters are other people, even by the same name, so they're looked up there and never mix
at = []
def both(name, side="us"):
    at.append((name, side))
    me = lookup(name)
    if side == "eu" and me:
        me = dict(me, guild={"name": "Ashen Vow"})
    return me
w, a = build(("a", [run(now - 5000, 1500, house="1:113")]), ("b", [run(now - 5000, 1450, house="eu:1:113")]), look=both)
check("the same names on both sides: two parties", [(p[2], p[4]) for p in w["party"]] == [("EU PvP", 1450), ("PvP", 1500)], w["party"])
check("two guilds by the same name, too", [(g[0], g[2], g[6]) for g in w["guild"]] == [("Ashen Vow", "EU PvP", 1), ("Ashen Vow", "PvP", 1)], w["guild"])
check("each asked on its own side, once", sorted(at) == sorted([(n, s) for n in FIVE for s in ("us", "eu")]), at)
at.clear()
w, a = build(("z", []), reset=False, look=both)
check("both kept, nobody asked again", len(w["party"]) == 2 and not at, w)
w, a = build(("a", [run(now - 5000, 1500, flags={"Bo Reed": "ah"}, house="1:113")]), ("b", [run(now - 4000, 1450, flags={"Bo Reed": "a"}, house="eu:1:113")]), ("c", [run(now - 3000, 1700, house="1:113")]), look=both)
hid = {p[2]: ["", "ROGUE"] in p[3] for p in w["party"]}
check("hiding on one side isn't undone by the other", hid == {"PvP": True, "EU PvP": False}, w["party"])
w, a = build(("a", [run(now - 5000, 1500, house="eu:avg")]), look=both)
check("no house picked in Europe: still looked up there", w["party"][0][2] == "EU PvP", w["party"])
r = u.parse_scan_text(text.replace('["secs"] = 2000,', '["secs"] = 2000,\n["house"] = "eu:1:113",'))["runs"][0]
check("the file's own mark is read", r.get("house") == "eu:1:113", r)
r = u.parse_scan_text('["runs"] = {\n{\n["i"] = "Scholomance",\n["secs"] = 5,\n["house"] = "eu:avg",\n},\n}')["runs"][0]
check("with no house too", r.get("house") == "eu:avg", r)

# never shown: people who don't exist, a wrong class, and times that can't be
def none(why, *runs, **kw):
    w, a = build(("a", list(runs)), **kw)
    check("not shown: " + why, not w.get("party") and not a.get("party"), w)
none("a made-up player", run(now - 5000, 1500, five=FIVE[:4] + ["Zed Nobody"]))
none("the wrong class", run(now - 5000, 1500, cls={"Su Ln": "WARRIOR"}))
none("four people", run(now - 5000, 1500, five=FIVE[:4]))
none("the same person twice", run(now - 5000, 1500, five=FIVE[:4] + ["ada vale"]))
none("under 3 minutes", run(now - 5000, 120))
none("shorter than the uploader's own clear", run(now - 5000, 600, clear=1500))
none("a last boss in the future", run(now - 100, 1500))
none("a name with a web address", run(now - 5000, 1500, five=FIVE[:4] + ["www.spam.com"]))
none("Blizzard can't be asked", run(now - 5000, 1500), look=lambda n: (_ for _ in ()).throw(RuntimeError("down")))
w, a = build(("a", []), reset=False)
check("and it shows once Blizzard answers again", len(w.get("party", [])) == 1, w)
w, a = build(("a", [run(now - 5000 - i * 4000, 1500 + i) for i in range(6)] + [run(now - 60000, 400, five=other)]))
check("not shown: far faster than anyone", [x[4] for x in w["party"]] == [1500], w["party"])

# someone asked to be taken off
u.HIDDEN_CHARACTERS = {hashlib.sha256(b"cy holt").hexdigest()}
w, a = build(("a", [run(now - 5000, 1500)]))
check("a player who asked: class only", ["", "WARRIOR"] in w["party"][0][3] and "Cy Holt" not in (tmp / "leaderboards.json").read_text(encoding="utf-8"), w["party"])
u.HIDDEN_CHARACTERS = set()

# a run from before party tracking changes nothing
w, a = build(("a", [{"i": "Scholomance", "start": now - 5000, "secs": 1500, "clear": 1500, "size": 5}]))
check("an older addon: players only", len(w["fast"]) == 1 and not w.get("party"), w)
# hidden in one run, not heard from in the next (the second wing of a visit): hidden in both, also from the saved copy
w, a = build(("a", [run(now - 9000, 1600, flags={"Bo Reed": "ah", "Ada Vale": "a"}), run(now - 5000, 1500)]))
site = (tmp / "leaderboards.json").read_text(encoding="utf-8")
check("hide my name counts where it wasn't heard", "Bo Reed" not in site and "Ada Vale" in site, w["party"])
w, a = build(("z", []), reset=False)
check("and later too", "Bo Reed" not in (tmp / "leaderboards.json").read_text(encoding="utf-8"))
w, a = build(("a", [run(now - 9000, 1500), run(now - 5000, 1600, flags={"Bo Reed": "ah"})]))
check("whichever run came first", "Bo Reed" not in (tmp / "leaderboards.json").read_text(encoding="utf-8"))

# two wings in one visit, from an addon before 2.0: both carry the zone-in as the party's start
def wing(w, start, secs, clear): return run(start, secs, clear=clear, name="Stratholme", w="Stratholme: " + w)
two = u.later_wings([wing("Undead", 1800000000, 4013, 2394), wing("Live", 1800000000, 1619, 1619)])
check("the second wing starts at the first one's last boss", two[0]["pend"] - two[0]["pin"] == 2394, two[0]["pend"] - two[0]["pin"])
check("the first keeps its zone-in", two[1]["pin"] == 1800000000)
apart = [wing("Live", 1800000000, 1619, 1619), wing("Undead", 1800009000, 2500, 2400)]
check("two visits: left alone", u.later_wings(apart) == apart)
check("one wing twice: left alone", [r["pin"] for r in u.later_wings([wing("Live", 1800000000, 1619, 1619), wing("Live", 1800000000, 4000, 2300)])] == [1800000000] * 2)

# the competition goes into the addon's price file only while there's one
sys.path.insert(0, str(ROOT / "addon"))
import prices_lua
C = {"on": True, "dungeon": "Stratholme: Live", "prize": "500 |cgold", "open_to": "Horde", "starts": "2027-01-01T16:00:00Z", "ends": "2027-01-19T16:00:00Z"}
def comp(**kw):
    u.save_json(tmp / "competition.json", dict(C, **kw))
    return u.addon_competition(now)
check("running: in the addon's file", (comp() or {}).get("ends") == 1800374400, comp())
check("its line, without colour codes", 'competition = { dungeon = "Stratholme: Live", prize = "500 cgold", open = "Horde", starts = ' in prices_lua.to_lua({"prices": {}, "competition": comp()}, True))
for why, kw in (("off", {"on": False}), ("over", {"ends": "2027-01-02T16:00:00Z"}), ("no prize", {"prize": ""}), ("a date that can't be read", {"ends": "Tuesday"})):
    check("none when " + why, comp(**kw) is None)
check("no line without one", "competition" not in prices_lua.to_lua({"prices": {}, "competition": None}, True).replace("weekly", ""))
print("test_parties.py:", "all passed" if not fails else f"{fails} failed")
sys.exit(1 if fails else 0)
