"""Totals of gathered items in uploads that Margin has no node for, and what the finds add (branch check; no player, no position)."""
import json, sys
from collections import Counter, defaultdict
from pathlib import Path
ROOT = Path(__file__).resolve().parent.parent
sys.path[:0] = [str(ROOT), str(ROOT / "routes")]
import build_routes as br, update_data as u
scans = [json.loads(f.read_text(encoding="utf-8")) for f in (ROOT / "cache" / "uploads").glob("*.json")]
nodes = {k: v for k, v in br.load("nodes.json").items() if k[0] != "_"}
known = {int(v[2]): k for k, v in nodes.items()}
grid = br.load("zone_grid.json"); name = lambda z: (grid["zones"].get(str(z)) or {}).get("name", f"map {z}")
c, who, kn = Counter(), defaultdict(set), Counter()
for w, s in u.newest_scans(scans).items():
    for m, x, y, item, _ in s.get("nodes") or []:
        if item in known: kn[item] += 1
        else: c[item, name(m)] += 1; who[item].add(w)
print("known-item finds", sum(kn.values()))
for (item, z), n in c.most_common(80): print(f"  item {item} in {z}: {n} finds; {len(who[item])} players in all")
hy = defaultdict(Counter)
for s in u.newest_scans(scans).values():
    for m, x, y, item, _ in s.get("nodes") or []:
        if m in (2482, 2521, 2665, 2548, 2652): hy[name(m)][known.get(item, item)] += 1
for z, k in hy.items(): print(z, dict(k))
u.SITE_DIR = Path("out"); u.SITE_DIR.mkdir(exist_ok=True)
print(u.build_found(scans, "now"))
f = Counter((name(z), nodes[n][0]) for z, _x, _y, n in json.load(open("out/found-nodes.json"))["spots"]); print(f.most_common(30))
Path("out/found-nodes.json").unlink()
