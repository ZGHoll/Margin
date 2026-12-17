"""Sell speed (12/17/2026): a run within half an hour of the last one has nothing new to compare, but it still
writes site/turnover.json. One that didn't published a site without the file, and Plan's best craft lost its
sell-speed check for an hour."""
import json, pathlib, sys, tempfile, time
sys.path.insert(0, str(pathlib.Path(__file__).resolve().parents[2]))
import update_data as u

tmp = pathlib.Path(tempfile.mkdtemp())
u.SITE_DIR, u.CACHE_DIR = tmp / "site", tmp / "cache"
u.SITE_DIR.mkdir(parents=True); u.CACHE_DIR.mkdir(parents=True)
u.TURNOVER_FILE = u.CACHE_DIR / "turnover.json"
u.save_json(u.TURNOVER_FILE, {"at": time.time() - 600, "prev": {}, "stats": {"1:113": {"2996": [4.0, 0.5, 30], "2997": [1.0, 0.0, 30], "2998": [3.0, 1.0, 5]}}})
data = {"professions": [{"recipes": [{"item_id": 2996}, {"item_id": 2997}, {"item_id": 2998}]}]}
u.track_turnover({"1:113": [[1, 2996], [2, 2996]]}, data, "now")
site = tmp / "site" / "turnover.json"
fails = 0
def check(name, ok, extra=""):
    global fails
    if not ok:
        fails += 1
        print("FAIL", name, extra)
check("a run 10 minutes after the last still writes the site file", site.exists())
out = json.loads(site.read_text())["houses"]["1:113"] if site.exists() else {}
check("from the saved stats", out == {"2996": 8.0, "2997": 999}, out)
check("the saved state is left alone", json.loads(u.TURNOVER_FILE.read_text())["stats"]["1:113"]["2996"] == [4.0, 0.5, 30])
print("turnover file tests: " + ("all passed" if not fails else f"{fails} failed"))
sys.exit(1 if fails else 0)
