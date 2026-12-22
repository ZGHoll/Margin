"""How many times players hit one herb or vein: finds of the same item on the same spot within seconds (branch check; totals only)."""
import json, sys
from collections import Counter, defaultdict
from pathlib import Path
ROOT = Path(__file__).resolve().parent.parent
sys.path[:0] = [str(ROOT), str(ROOT / "routes")]
import build_routes as br, update_data as u
scans = [json.loads(f.read_text(encoding="utf-8")) for f in (ROOT / "cache" / "uploads").glob("*.json")]
nodes = {k: v for k, v in br.load("nodes.json").items() if k[0] != "_"}
kind = {int(v[2]): (v[0], k) for k, v in nodes.items()}
hits, who = defaultdict(Counter), defaultdict(set)
for w, s in u.newest_scans(scans).items():
    last, n = None, 0
    def close():
        if last: hits[kind[last[3]]][n] += 1; who[kind[last[3]]].add(w)
    for x in sorted((x for x in s.get("nodes") or [] if x[3] in kind and x[4]), key=lambda x: x[4]):
        if last and x[0] == last[0] and x[3] == last[3] and abs(x[1] - last[1]) <= .2 and abs(x[2] - last[2]) <= .2 and x[4] - last[4] <= 15: n += 1
        else: close(); n = 1
        last = x
    close()
for k, c in sorted(hits.items()):
    t = sum(c.values())
    if t >= 5: print("HITS", *k, f"{t} nodes, {len(who[k])} players, {sum(a * b for a, b in c.items()) / t:.2f} hits each", dict(sorted(c.items())))
