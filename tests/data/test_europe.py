"""Europe's prices beside the US ones (tools/europe.py): the two never mix, and nothing that goes wrong in Europe
reaches the US files. Runs the real steps on a small made-up copy of the repo, with a stand-in for update_data.py."""
import importlib.util, json, os, pathlib, subprocess, sys, tempfile, time
ROOT = pathlib.Path(__file__).resolve().parent.parent.parent
passed = failed = 0
def check(name, ok, got=""):
    global passed, failed
    if ok: passed += 1
    else: failed += 1; print("FAIL:", name, got)

# what the hourly update does, as far as europe.py can tell: reads its settings and cache, writes files beside itself
STAND_IN = '''
import json, os, pathlib, sys, time
R = pathlib.Path(__file__).resolve().parent
c = json.loads((R / "config.json").read_text(encoding="utf-8"))
mode = (R / "mode.txt").read_text().strip()
if mode == "error": sys.exit("Blizzard said no")
def put(p, d):
    p = R / p; p.parent.mkdir(parents=True, exist_ok=True); p.write_text(d if isinstance(d, str) else json.dumps(d), encoding="utf-8")
seen = R / "cache" / "market.json"
hours = json.loads(seen.read_text())["hours"] + 1 if seen.exists() else 1
put("cache/market.json", {"hours": hours, "region": c["region"]})
items = json.loads((R / "cache" / "items.json").read_text())
items["items"]["900"] = [5, 1, "Only in Europe", 1]; items["items"]["1"] = ["changed"]
put("cache/items.json", items)
ids = [110, 113, 116, 111, 114, 117, 119, 120] if mode != "few" else [110, 113]
put("site/data.json", {"region": c["region"], "ruleset": 1, "default_house": 113, "recipes_v": "eu-own",
    "updated": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(time.time() - (9999 if mode == "old" else 5))),
    "names": {"1": "One", "900": "Only in Europe"}, "prices": {str(i): {"1": [i * 100, i, i, 9]} for i in ids},
    "houses": [{"id": i, "name": "Horde", "label": c["house_labels"][str(i)], "listings": 5000} for i in ids]})
put("site/recipes.json", {"professions": ["must not come back"]})
put("site/verified.json", {"must": "not come back"})
for f in ("flips", "dungeons", "sales", "best", "addon-prices"): put(f"site/{f}.json", {"region": c["region"], "hours": hours})
put("site/history/names.json", {"items": {"1": ["One", 1], "900": ["Only in Europe", 1]}})
put("site/history/0.json", {"region": c["region"]})
put("site/addon-prices.lua", "MarginPrices = {}")
put("said.txt", json.dumps({"site": c["site_url"], "pages": c["item_pages"], "discord": c["discord"], "shared": c["shared_files"],
    "key": os.environ.get("MARGIN_PULL_KEY"), "hook": os.environ.get("DISCORD_WEBHOOK_URL"), "secret": os.environ.get("BLIZZARD_CLIENT_ID")}))
'''
CONFIG = {"region": "us", "site_url": "https://margintools.app", "house_labels": {str(i): "PvP" for i in (110, 113, 116, 111, 114, 117, 119, 120)},
          "discord": {"enabled": True}, "refresh_recipes_hours": 24}
US = {"region": "us", "ruleset": 1, "default_house": 113, "recipes_v": "us-own", "upload_url": "https://up", "contributors": [1], "updated": "x",
      "names": {"1": "One", "2": "Two"}, "prices": {"113": {"1": [1, 1, 1, 1]}}, "houses": [{"id": 113, "name": "Horde", "label": "PvP", "listings": 9, "extra": 1}]}

with tempfile.TemporaryDirectory() as tmp:
    repo, work = pathlib.Path(tmp) / "repo", pathlib.Path(tmp) / "work"
    def put(p, d):
        p = repo / p; p.parent.mkdir(parents=True, exist_ok=True); p.write_text(d if isinstance(d, str) else json.dumps(d), encoding="utf-8")
    def got(p):
        return json.loads((repo / p).read_text(encoding="utf-8"))
    (repo / "tools").mkdir(parents=True)
    (repo / "tools" / "europe.py").write_text((ROOT / "tools" / "europe.py").read_text(encoding="utf-8"), encoding="utf-8")
    put("update_data.py", STAND_IN); put("config.json", CONFIG); put("mode.txt", "fine")
    put("site/competition.json", {"dungeon": "Scholomance"})
    put("cache/items.json", {"items": {"1": [1, 1, "One", 1]}}); put("cache/market.json", {"hours": 500, "region": "us"})
    put("cache/uploads/scan_1.json", {"who": "a"}); put("cache/sales_state.json", {"region": "us"})
    def us():   # the US run, over last hour's files
        put("site/data.json", US); put("site/flips.json", {"region": "us"}); put("site/history/names.json", {"items": {"1": ["One", 1, "one"]}})
    env = dict(os.environ, MARGIN_EU_WORK=str(work), MARGIN_PULL_KEY="k", DISCORD_WEBHOOK_URL="h", BLIZZARD_CLIENT_ID="id")
    def step(*a):
        return subprocess.run([sys.executable, "tools/europe.py", *a], cwd=repo, env=env, capture_output=True, text=True)
    def hour(mode="fine", ran=True):
        put("mode.txt", mode); us()
        before = {p: (repo / p).read_bytes() for p in ("site/flips.json", "site/history/names.json", "cache/market.json", "cache/sales_state.json", "config.json")}
        a = step("prepare"); b = step("run") if ran else None
        during = got("site/data.json") == US and not (repo / "site/eu").exists() if mode == "first" else True
        c = step("finish", "0")
        same = all((repo / p).read_bytes() == v for p, v in before.items())
        return a, b, c, same

    a, b, c, same = hour()
    check("the first hour works", a.returncode == 0 and b.returncode == 0 and c.returncode == 0, a.stderr + b.stderr + c.stderr)
    check("the US files and histories are untouched", same)
    said = json.loads((work / "said.txt").read_text())
    check("Europe's own history address, no item pages, no Discord, no reports or name lookups",
          said["site"] == "https://margintools.app/eu" and said["pages"]["enabled"] is False and said["discord"] == {"enabled": False} and said["shared"] is False, said)
    check("no upload key and no Discord address in Europe's run", said["key"] is None and said["hook"] is None and said["secret"] == "id", said)
    check("the US history isn't Europe's start", json.loads((work / "cache/market.json").read_text()) == {"hours": 1, "region": "eu"} and not (work / "cache/sales_state.json").exists())
    check("the US competition isn't Europe's", not (work / "site/competition.json").exists() and (repo / "site/competition.json").exists())
    check("players' uploads come along", (work / "cache/uploads/scan_1.json").exists())
    d, e = got("site/data.json"), got("site/eu/data.json")
    check("only other_houses is new in the US data", {k: v for k, v in d.items() if k != "other_houses"} == US, d)
    check("the picker's list: EU names, nothing else", d["other_houses"]["eu"][1] == {"id": 113, "name": "Horde", "label": "EU PvP", "listings": 5000} and len(d["other_houses"]["eu"]) == 8, d["other_houses"])
    check("and the US ones for a European visitor", e["other_houses"] == {"us": [{"id": 113, "name": "Horde", "label": "PvP", "listings": 9}]})
    check("Europe's prices are Europe's", e["region"] == "eu" and e["prices"]["113"]["1"] == [11300, 113, 113, 9])
    check("one set of recipes, uploads and contributors", e["recipes_v"] == "us-own" and e["upload_url"] == "https://up" and e["contributors"] == [1])
    check("names from both", e["names"] == {"1": "One", "2": "Two", "900": "Only in Europe"}, e["names"])
    check("files without prices don't come back", not (repo / "site/eu/recipes.json").exists() and not (repo / "site/eu/verified.json").exists() and not (repo / "site/recipes.json").exists())
    check("an item only Europe has is learned, a known one isn't changed", got("cache/items.json")["items"] == {"1": [1, 1, "One", 1], "900": [5, 1, "Only in Europe", 1]})

    hour()
    check("its history goes on from hour to hour", got("cache/eu/market.json") == {"hours": 2, "region": "eu"} and got("site/eu/flips.json")["hours"] == 2)
    for mode, word in (("error", "stopped with an error"), ("few", "only 2 houses"), ("old", "too old")):
        import shutil; shutil.rmtree(repo / "site/eu")
        a, b, c, same = hour(mode)
        check(f"{mode}: last hour's prices stay, and it says why", c.returncode == 0 and word in c.stdout and got("site/eu/flips.json")["hours"] == 2 and got("cache/eu/market.json")["hours"] == 2, c.stdout + c.stderr)
        check(f"{mode}: the US files are fine, the picker still has Europe", same and len(got("site/data.json")["other_houses"]["eu"]) == 8)
    a, b, c, same = hour(ran=False)
    check("never started: last hour's, without waiting", "didn't start" in c.stdout and got("site/eu/flips.json")["hours"] == 2)
    shutil.rmtree(repo / "site/eu"); shutil.rmtree(repo / "cache/eu")
    a, b, c, same = hour("error")
    check("nothing yet and an error: no Europe, no picker entry, no failure", c.returncode == 0 and same and got("site/data.json") == US and not (repo / "site/eu").exists(), c.stdout + c.stderr)

flow = (ROOT / ".github/workflows/update.yml").read_text(encoding="utf-8")
step = flow[flow.index("- name: Europe's prices"):flow.index("- uses: actions/configure-pages")]
check("Europe can't fail the hourly run, nor hold it up", "continue-on-error: true" in step and "timeout-minutes: 3" in step)
main = (ROOT / "update_data.py").read_text(encoding="utf-8")
check("Europe skips what the US run makes for both", all(f"if shared: {f}(" in main for f in ("build_mapping", "build_route_legs", "build_error_report", "build_usage_report"))
      and "CHARACTER_LOOKUP = None if not shared" in main and 'listings, config) if shared else None' in main and 'config.get("shared_files", True)' in main)
check("the US update comes first in the log and isn't waited on", flow.index("europe.py run") < flow.index("python3 -u update_data.py") < flow.index("europe.py finish") and "2>&1 &)" in flow)
page = (ROOT / ".github/workflows/deploy-site.yml").read_text(encoding="utf-8")
check("a page change keeps Europe's prices", "cp -r /tmp/hourly/eu site/" in page and 'copy("eu/data.json", False)' in page)
spec = importlib.util.spec_from_file_location("europe", ROOT / "tools" / "europe.py"); eu = importlib.util.module_from_spec(spec); spec.loader.exec_module(eu)
real = json.loads((ROOT / "config.json").read_text(encoding="utf-8")); mine = eu.settings(real)
check("the real settings: EU PvP, EU Normal, EU RP, EU RP PvP", sorted(set(mine["house_labels"].values())) == ["EU Normal", "EU PvP", "EU RP", "EU RP PvP"] and mine["region"] == "eu" and real["region"] == "us")
# the addon's file: Europe's prices behind a line that leaves them alone anywhere else
sys.path[:0] = [str(ROOT / "addon"), str(ROOT)]
import contextlib, io, shutil
import prices_lua
with tempfile.TemporaryDirectory() as tmp:
    src, out = pathlib.Path(tmp) / "addon-prices.json", pathlib.Path(tmp) / "PricesEU.lua"
    prices_lua.OUT_EU, before = out, prices_lua.OUT.read_bytes()
    toc = pathlib.Path(tmp) / "MarginScanner.toc"
    toc.write_text("## Version: 2.0.7\nPrices.lua\nMarginGold.lua\n", encoding="utf-8")
    def write(hours_old, prices={"1:113": {"2589": 77}}):
        src.write_text(json.dumps({"updated": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(time.time() - hours_old * 3600)),
                                   "houses": [{"key": "1:113", "name": "Horde \u00b7 EU PvP"}], "prices": prices}), encoding="utf-8")
        with contextlib.redirect_stdout(io.StringIO()) as said:
            return prices_lua.write_europe(str(src)), said.getvalue()
    ok, said = write(1)
    check("a released addon from before: no file it wouldn't read", ok is False and not out.exists() and "doesn't read it" in said, said)
    toc.write_text("## Version: 2.0.8\nPrices.lua\nPricesEU.lua\nMarginGold.lua\n", encoding="utf-8")
    ok, said = write(30)
    text = out.read_text(encoding="utf-8")
    check("written, a day-old one too", ok and "PricesEU.lua: 1 houses" in said and "EU PvP" in text and "[2589]=77" in text, said)
    check("the line that guards it comes first", text.index('MarginUI.region() == "eu") then return end') < text.index("MarginPrices = {"))
    check("the US file isn't touched", prices_lua.OUT.read_bytes() == before)
    check("begins like any price file (the Windows app looks at that)", text.startswith("-- Margin Tools price file") and "\nMarginPrices = {\n" in text and text.endswith("\n}\n"))
    # the hourly run writes the same file for the Windows app, with the same line in it
    import update_data as u
    u.SITE_DIR = pathlib.Path(tmp)
    (pathlib.Path(tmp) / "addon-prices.json").write_text(src.read_text(encoding="utf-8"), encoding="utf-8")
    guard, hourly = 'MarginUI.region() == "eu") then return end', pathlib.Path(tmp) / "addon-prices.lua"
    u.write_addon_lua("eu"); eu_text = hourly.read_text(encoding="utf-8")
    u.write_addon_lua("us"); us_text = hourly.read_text(encoding="utf-8")
    u.write_addon_lua(); check("the hourly files: Europe's is guarded, the US one isn't", guard in eu_text and guard not in us_text and hourly.read_text(encoding="utf-8") == us_text)
    check("a page change writes Europe's with it too", '(site / "eu/addon-prices.json").read_text(encoding="utf-8")), True, True)' in (ROOT / ".github/workflows/deploy-site.yml").read_text(encoding="utf-8"))
    lua = shutil.which("lua")
    if lua:
        run = lambda r: subprocess.run([lua, "-e", f'MarginUI = {{ region = function() return "{r}" end }} MarginPrices = "the US ones" dofile("{out.as_posix()}") '
                                        'print(type(MarginPrices) == "table" and MarginPrices.prices["1:113"][2589] or MarginPrices)'], capture_output=True, text=True).stdout.strip()
        check("read in Europe only", run("eu") == "77" and run("us") == "the US ones", [run("eu"), run("us")])
    out.unlink()
    for name, args in (("three days old", (72,)), ("no prices", (0, {}))):
        ok, said = write(*args)
        check(f"{name}: no file, a warning, the release goes on", ok is False and not out.exists() and "could not update PricesEU.lua" in said, said)
stub = (ROOT / "addon/MarginScanner/PricesEU.lua").read_text(encoding="utf-8")
check("the repo's own copy is empty", not [l for l in stub.splitlines() if l.strip() and not l.startswith("--")])
toc = (ROOT / "addon/MarginScanner/MarginScanner.toc").read_text(encoding="utf-8").split()
check("loaded after the US file and MarginUI, before what reads them", toc.index("MarginUI.lua") < toc.index("Prices.lua") < toc.index("PricesEU.lua") < toc.index("MarginGold.lua"))
print(f"test_europe.py: {passed} passed, {failed} failed")
sys.exit(1 if failed else 0)
