"""Big Movers (tools/big_movers.py): which moves make the list, and the card builds."""
import json
import os
import sys
import tempfile

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
sys.path.insert(0, os.path.join(ROOT, "tools"))
import big_movers as bm  # noqa: E402

fails = 0


def check(ok, what):
    global fails
    if not ok:
        fails += 1
        print("FAIL:", what)


TODAY = 20800
H = "1:113"
# item id -> (daily prices oldest first, daily listings), 12 days ending today
steady = [10000, 10100, 9950, 10050, 10000, 10020, 9980, 10010, 10000, 9990, 10010, 10000]
series = {
    "1": ([*steady[:-1], 5000], [50] * 11 + [60]),            # crash, -50%
    "2": ([*steady[:-1], 20000], [50] * 12),                  # spike, +100%
    "3": ([*steady[:-1], 5000], [50] * 11 + [200]),           # crash while listings quadruple: a dump
    "4": ([*steady[:-1], 5000], [50] * 11 + [4]),             # thin today: out
    "5": ([1500] * 11 + [700], [50] * 12),                    # under 20s: out
    "6": ([*steady[:-1], 10300], [50] * 12),                  # +3%: under its own swing, out
    "7": ([*steady[:-1], 60000], [50] * 12),                  # +500%: one odd listing, out
    "8": ([*steady[:-1], 5000], [50] * 12),                   # gear (class 2): out
    "9": ([*steady[:-1], 5000], [50] * 12),                   # no name: out
}
start = TODAY - 11
with tempfile.TemporaryDirectory() as site:
    os.makedirs(os.path.join(site, "history"))
    json.dump({"house": 113, "ruleset": 1}, open(os.path.join(site, "history.json"), "w"))
    json.dump({"today": TODAY, "shards": 1, "updated": "2026-12-18T17:00:00Z"}, open(os.path.join(site, "history", "index.json"), "w"))
    json.dump({"items": {k: {H: [start, p, c], "1:110": [start, p[::-1], c]} for k, (p, c) in series.items()}},
              open(os.path.join(site, "history", "0.json"), "w"))
    json.dump({"items": {k: [f"Item {k}", 1, f"item-{k}"] for k in series if k != "9"}},
              open(os.path.join(site, "history", "names.json"), "w"))
    bm.item_classes = lambda: {k: (2 if k == "8" else 7) for k in series}
    mv = bm.movers(site, 1)
    down = [m["id"] for m in mv["down"]]
    up = [m["id"] for m in mv["up"]]
    check(mv["house"] == H, "busiest house read from history.json")
    check(set(down) == {1, 3}, f"drops are 1 and 3, got {down}")
    check(up == [2], f"the only rise is 2, got {up}")
    check([m for m in mv["down"] if m["id"] == 3][0]["dump"], "3 is a dump (listings 4x)")
    check(not [m for m in mv["down"] if m["id"] == 1][0]["dump"], "1 is not a dump")
    check(abs(mv["down"][0]["change"] + 0.5) < 0.001, "change is -50%")
    wk = bm.movers(site, 7)
    check({m["id"] for m in wk["down"]} == {1, 3}, "7-day list finds the same drops")
    out = os.path.join(site, "out")
    png = bm.card(mv, out)
    check(os.path.exists(png) and png.endswith("big-movers-1d.png"), "card written")
    empty = dict(mv, down=[], up=[])
    check(os.path.exists(bm.card(empty, out)), "card builds with nothing to show")

print(f"big movers: fails={fails}")
sys.exit(1 if fails else 0)
