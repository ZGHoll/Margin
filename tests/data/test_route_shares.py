"""Where a spot can hold several veins, each counts as often as it's really the one up there (not an even share)."""
import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "routes"))
import build_routes as br

failed = 0


def check(name, ok):
    global failed
    failed += not ok
    print(("ok   " if ok else "FAIL ") + name)


nodes = {"Mithril Deposit": ["Mining", 175, 1, 2], "Truesilver Deposit": ["Mining", 230, 2, 1]}
types = list(nodes)
spots = [(i % 6 * 200.0, i // 6 * 200.0, [0, 1], 0.5) for i in range(36)]
r = br.build_route([s + ([0.95, 0.05],) for s in spots], types, nodes)
check("the usual vein has 95% of the mix", r["mix"] == {"Mithril Deposit": 0.95, "Truesilver Deposit": 0.05})
check("a rare vein doesn't raise the skill", r["skill"] == 175 and r["skill_all"] == 230)
check("points are named after the usual vein", set(r["point_nodes"]) == {"Mithril Deposit"})
r = br.build_route(spots, types, nodes)
check("no shares given (players' own spots): an even split", r["mix"]["Mithril Deposit"] == 0.5)

data = json.loads((ROOT / "routes" / "node_spawns.json").read_text(encoding="utf-8"))
many = [s for s in data["spawns"] if len(s[3]) > 1]
check("every spot with several kinds has their shares", many and all(len(s) == 6 and len(s[5]) == len(s[3]) and abs(sum(s[5]) - 1) < 0.02 for s in many))
routes = json.loads((ROOT / "site" / "routes.json").read_text(encoding="utf-8"))["routes"]
check("Truesilver is a rare find on every route", max(x["mix"].get("Truesilver Deposit", 0) for x in routes) < 0.12)
sys.exit(1 if failed else 0)
