"""Hunting grounds (routes/build_skins.py): every ground is somewhere real, its loop adds up, and players' finds get in."""
import json, math, re, sys, tempfile
from collections import Counter
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path[:0] = [str(ROOT / "routes")]
import build_skins as bs

fails = []


def ok(cond, what):
    if not cond:
        fails.append(what)
        print("FAIL:", what)


real = bs.FOUND
bs.FOUND = Path("nothing here")
out, beasts = bs.grounds()
ok(len(out) >= 90, f"grounds: {len(out)}")
ok(len({g["id"] for g in out}) == len(out), "every ground has its own id")
ok(all(re.fullmatch(r"\d+-s\d{4}", g["id"]) and len(g["id"]) <= 12 for g in out), "ids look like 1452-s6034: where it is")
ok(all(not {"Spiders"} & set(re.split(" and ", g["what"])) for g in out), "nobody skins a spider")
ok(all(g["zone"] not in bs.TOWNS for g in out), "no city")
bs.tell_apart(out)
names = Counter((g["zone"], g["what"], g.get("where")) for g in out)
ok(max(names.values()) == 1, f"no two grounds of a zone read the same: {names.most_common(2)}")
for g in out:
    can = sum(n for e, n in g["kinds"].items() if bs.skill(beasts[e]["high"]) <= g["skill"])
    ok(can >= 0.84 * g["kinds"].total(), f"{g['id']}: skill {g['skill']} takes nearly all of what's there ({can} of {g['kinds'].total()})")
for g in out:
    n = len(g["stops"])
    ok(3 <= n <= 26 or n <= 40, f"{g['id']}: {n} stops")
    ok(all(0 <= x <= 100 and 0 <= y <= 100 for x, y, _ in g["stops"]), f"{g['id']}: stops on the map")
    ok(g["minutes"] <= 40 and 40 <= g["per_hour"] <= 113, f"{g['id']}: {g['minutes']} min, {g['per_hour']} an hour")
    ok(1 <= g["low"] <= g["high"] <= 63 and 1 <= g["skill"] <= bs.skill(max(beasts[e]["high"] for e in g["kinds"])), f"{g['id']}: levels and skill")
    ok(len(g["kinds"]) <= 26, f"{g['id']}: more kinds than letters")
    ok(g["kinds"] == sum((s[2] for s in g["stops"]), Counter()), f"{g['id']}: the stops hold every beast")
ok([bs.skill(l) for l in (5, 10, 11, 20, 21, 40, 60)] == [1, 1, 10, 100, 105, 200, 300], "the skill a beast takes")
frost = [g for g in out if g["what"] == "Frostsabers"]
ok(frost and frost[0]["name"] == "Winterspring" and any(abs(x - 50) < 8 and abs(y - 18) < 8 for x, y, _ in frost[0]["stops"]), "frostsabers stand at Frostsaber Rock")
ok(any(g["name"] == "Riverglades" for g in out) and not any(g["name"] == "Mount Hyjal" for g in out), "Riverglades yes, Hyjal not before players bring it")
# pristine: Leather, then Hide, then Scale from scaled ones at 50 and up; never two, never on beasts under 10
for b in beasts.values():
    p = [i for i in ("249427", "249428", "249429") if i in b["skin"]]
    ok(len(p) <= 1 or b["seen"] >= 15, f"{b['name']}: {p}")
ok("249429" in beasts[2505]["skin"] and "249428" in beasts[7431]["skin"] and not any(i in beasts[113]["skin"] for i in ("249427", "249428")), "which Pristine one")

# the text the addon reads
text = bs.lua(out, beasts)
ok(text.count("{ id = ") == len(out) and text.rstrip().endswith("} }"), "the Lua holds every ground")
row = next(l for l in text.splitlines() if 'what = "Frostsabers"' in l)
st = re.search(r'st = "([^"]+)"', row)[1].split(";")
up = sum(int(n) for part in st for n in re.findall(r"[a-z](\d+)", part)) / 100
ok(abs(up - frost[0]["kinds"].total() * bs.UP) < 1, f"the stops add up to the beasts there: {up}")
ok((bs.OUT).read_text(encoding="utf-8").startswith("-- Margin Tools hunting grounds"), "Skins.lua is there")

# the website's file (site/skins.json): the same grounds, and the one in the repo is up to date
web = bs.site(out, beasts)
ok(len(web["grounds"]) == len(out) and [g["id"] for g in web["grounds"]] == [g["id"] for g in out], "the website has every ground")
ok(json.loads((ROOT / "site" / "skins.json").read_text(encoding="utf-8")) == json.loads(json.dumps(web)), "site/skins.json is what build_skins.py makes (run it)")
ok(all(str(bs.QUEST) not in b["skin"] for b in web["beasts"].values()) and f"{bs.QUEST}:" not in text, "no quest item among the skins")
ok({str(e) for g in web["grounds"] for e, _ in g["beasts"]} == set(web["beasts"]), "every beast of a ground is known, and no other")

# what an hour gives more of than a day sells: the addon's list
sys.path[:0] = [str(ROOT), str(ROOT / "addon")]
import update_data as u, prices_lua
haul = bs.hauls()
ok(haul[8170] > 30 and max(haul.values()) < 400, f"an hour of Rugged Leather: {haul.get(8170)}")
normal = {"1:1": {"8170": "1000", "4779": "20057f", "2673": "1893"}, "1:2": {"2673": "1106"}}
sales = {"days": ["a", "b"], "hours": [24, 24], "houses": {"1:1": {"8170": [9000, 9000], "2673": [2, 4]}, "1:2": {"2673": [900, 900]}}}
got = u.addon_skin_sold({}, normal, sales)
ok(got == {"1:1": "2673:3,4779:0"}, f"only what sells less in a day than an hour gives, unknown ones as 0: {got}")
ok(u.addon_skin_sold({}, normal, {}) == {} and u.addon_skin_sold({}, normal, {**sales, "hours": [0, 6]}) == {}, "no sales known yet: no list")
ok(u.addon_skin_sold({"1:1": {"4779": 9}, "1:3": {"731": 4000}}, {"1:1": {}}, sales) == {"1:1": "4779:0", "1:3": "731:0"}, "one with only today's price too")
price = prices_lua.to_lua({"updated": "2026-12-29T00:00:00Z", "houses": [], "prices": {}, "normal": {}, "skin_sold": {**got, "1:2": '1:2",x="'}}, True)
ok('skinSold = {\n    ["1:1"] = "2673:3,4779:0",\n  },' in price and 'x="' not in price, "in the price file, and nothing but numbers")
ok("skinSold" not in prices_lua.to_lua({"updated": "", "houses": [], "prices": {}, "normal": {}}, True), "none: nothing in it")

# players' finds: a new beast counts from FOUND_NEED skins on, and only one that Forever is known to have
new = next(k for k, v in json.loads((ROOT / "routes" / "skins.json").read_text(encoding="utf-8"))["new"].items() if v[0] == "Hyjal Stag")
with tempfile.TemporaryDirectory() as t:
    bs.FOUND = Path(t) / "found.json"

    def with_found(n, known=new):
        spots = [[2482, 40 + (i % 6), 40 + i // 6, int(known)] for i in range(30)]
        bs.FOUND.write_text(json.dumps({"beasts": {known: {"n": n, "players": 2, "low": 57, "high": 58, "items": {"248825": n, "8170": n // 4}}}, "spots": spots}))
        return bs.grounds()
    got, b = with_found(24)
    h = [g for g in got if g["name"] == "Mount Hyjal"]
    ok(h and h[0]["skill"] == 290 and b[int(new)]["skin"]["248825"] == 1, "24 skins of the Hyjal Stag make a ground of it")
    ok(not [g for g in with_found(19)[0] if g["name"] == "Mount Hyjal"], "19 don't")
    ok(not [g for g in with_found(50, "999999")[0] if g["name"] == "Mount Hyjal"], "a beast nobody knows doesn't")
    bs.FOUND.write_text("not json")
    ok(len(bs.grounds()[0]) == len(out), "a broken file changes nothing")
    keep, bs.OUT = bs.OUT, Path(t) / "Skins.lua"
    bs.FOUND = Path("nothing here")
    ok(bs.write() and bs.OUT.exists(), "written")
    page = Path(t) / "skins.json"
    ok(bs.write_site(page) and len(json.loads(page.read_text(encoding="utf-8"))["grounds"]) == len(out), "the website's too")
    bs.HERE = Path(t)   # nothing to build from: the file there stays
    before = bs.OUT.read_text(encoding="utf-8")
    ok(bs.write() is False and bs.OUT.read_text(encoding="utf-8") == before, "kept when it can't be built")
    before = page.read_text(encoding="utf-8")
    ok(bs.write_site(page) is False and page.read_text(encoding="utf-8") == before, "the website's too, kept")
print("test_skins.py:", "FAILED" if fails else "passed", f"({len(out)} grounds)")
sys.exit(1 if fails else 0)
