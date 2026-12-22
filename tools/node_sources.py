"""
Scores open databases' herb and ore spawns against what players really gathered on WoW: Forever (12/22/2026, Zach: "as
accurate as possible before uploads"). Prints totals per zone only: never a player, never a position.

  python tools/node_sources.py name=folder [name=folder ...]     each folder: CREATE TABLE and INSERTs of gameobject and
                                                                 gameobject_template, cut out of the dump by the workflow
Writes out/<name>.json: [map, x, y, node name] for every spawn, for review.
"""
import json, re, sys
from collections import Counter, defaultdict
from pathlib import Path
import numpy as np

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "routes"))
import build_routes as br
from extract_spawns import table_rows

NODES = {k: v for k, v in br.load("nodes.json").items() if not k.startswith("_")}
grid, OURS = br.load("zone_grid.json"), br.load("node_spawns.json")
br.pick_swap(grid, OURS["spawns"])
zm = br.ZoneMap(grid)
SAME = {2665: 2521}


def yards(z, u, v):
    r = zm.zones[z]
    return u / 100 * abs(r["by"] - r["ay"]), v / 100 * abs(r["bx"] - r["ax"])


def place(spawns):
    """[map, x, y, names] -> {(zone, profession): [[x yd, y yd, names]]}"""
    out = defaultdict(list)
    for m, x, y, names in spawns:
        z = zm.zone_of(m, x, y)
        if z:
            for prof in {NODES[n][0] for n in names if n in NODES}:
                out[z, prof].append((*yards(z, *zm.zone_pct(z, x, y)), names))
    return out


def near(a, b):
    if not len(a): return np.zeros(0)
    if not len(b): return np.full(len(a), 9e9)
    a, b = np.array([p[:2] for p in a], float), np.array([p[:2] for p in b], float)
    return np.concatenate([np.sqrt(((c[:, None] - b[None]) ** 2).sum(2)).min(1) for c in np.array_split(a, max(1, len(a) // 400))])


def players():
    """Players' finds, one per 12 yards: {(zone, profession): [[x, y, item]]}"""
    by_item = {int(v[2]): v[0] for v in NODES.values()}
    latest = {}
    for f in (ROOT / "cache" / "uploads").glob("*.json"):
        try: s = json.loads(f.read_text(encoding="utf-8"))
        except ValueError: continue
        who = s.get("who") or s.get("key") or f.name
        if who not in latest or str(s.get("key", "")) > str(latest[who].get("key", "")): latest[who] = s
    out, other = defaultdict(list), Counter()
    for s in latest.values():
        for n in s.get("nodes") or []:
            m, x, y, item = SAME.get(n[0], n[0]), n[1], n[2], n[3]
            if m not in zm.zones: other[m] += 1; continue
            prof = by_item.get(item)
            if not prof: continue
            p = yards(m, x, y)
            if all((p[0] - q[0]) ** 2 + (p[1] - q[1]) ** 2 > 144 for q in out[m, prof]): out[m, prof].append((*p, item))
    print("Finds on maps we don't know:", dict(other))
    return out


def read(folder):
    sql = "\n".join(p.read_text(encoding="utf-8", errors="replace") for p in sorted(Path(folder).glob("*.sql")))
    def cols(t):
        m = re.search(r"CREATE TABLE `%s` \((.*?)\n\)" % t, sql, re.S)
        return {c: i for i, c in enumerate(re.findall(r"^\s*`([^`]+)`", m.group(1), re.M))} if m else {}
    t, g = cols("gameobject_template"), cols("gameobject")
    names = {}
    for r in table_rows(sql, "gameobject_template"):
        try:
            if r[t["type"]] in ("3", "50") and r[t["name"]] in NODES: names[int(r[t["entry"]])] = r[t["name"]]
        except (KeyError, IndexError, ValueError): pass
    entries = defaultdict(set)                      # CMaNGOS: a spot that can be several nodes has id 0 and a list here
    for r in table_rows(sql, "gameobject_spawn_entry"):
        if int(r[1]) in names: entries[int(r[0])].add(names[int(r[1])])
    spots, idc = defaultdict(set), g.get("id", g.get("id1", 1))
    for r in table_rows(sql, "gameobject"):
        try:
            e, guid = int(r[idc]), int(r[g["guid"]])
            ns = {names[e]} if e in names else entries.get(guid) or set()
            if ns: spots[int(r[g["map"]]), round(float(r[g["position_x"]]), 1), round(float(r[g["position_y"]]), 1)] |= ns
        except (KeyError, IndexError, ValueError): pass
    return [[m, x, y, sorted(n)] for (m, x, y), n in spots.items() if m in (0, 1)]


FAR = 30
ours = place([[m, x, y, [OURS["types"][k] for k in ks]] for m, x, y, ks, *_ in OURS["spawns"]])
finds = players()
name = lambda z: zm.zones[z]["name"]
tot = Counter()
print(f"\n== Players' finds against ours ({FAR} yd)")
for (z, p), f in sorted(finds.items(), key=lambda kv: -len(kv[1])):
    hit = int((near(f, ours.get((z, p), [])) <= FAR).sum()); tot[p, "n"] += len(f); tot[p, "hit"] += hit
    print(f"  {name(z)} {p}: {len(f)} finds, {hit} near one of our {len(ours.get((z, p), []))} spots ({hit / len(f):.0%})")
for p in ("Herbalism", "Mining"): print(f"  ALL {p}: {tot[p, 'hit']} of {tot[p, 'n']}")
Path("out").mkdir(exist_ok=True)
for arg in sys.argv[1:]:
    label, folder = arg.split("=")
    raw = read(folder); db = place(raw)
    Path(f"out/{label}.json").write_text(json.dumps(raw))
    print(f"\n== {label}: {len(raw)} spots on the two continents")
    for p in ("Herbalism", "Mining"):
        c = Counter(); rows = []
        for z in {k[0] for k in list(db) + list(ours) + list(finds) if k[1] == p}:
            d, o, f = db.get((z, p), []), ours.get((z, p), []), finds.get((z, p), [])
            extra = [q for q, far in zip(d, near(d, o)) if far > FAR]
            miss = [q for q, far in zip(f, near(f, o)) if far > FAR]
            got = int((near(miss, extra) <= FAR).sum())
            c["db"] += len(d); c["extra"] += len(extra); c["miss"] += len(miss); c["got"] += got
            c["f"] += len(f); c["dbhit"] += int((near(f, d) <= FAR).sum())
            if len(f) >= 10:      # how often a spot has a find on it, where players have been
                c["o_n"] += len(o); c["o_h"] += int((near(o, f) <= FAR).sum()); c["e_n"] += len(extra); c["e_h"] += int((near(extra, f) <= FAR).sum())
            if len(extra) >= 15 or got: rows.append((len(extra), name(z), len(d), len(o), len(miss), got))
        print(f" {p}: {c['db']} spots; near a find: {c['dbhit']}/{c['f']} finds. Extra to ours: {c['extra']}; they explain {c['got']} of the {c['miss']} finds we miss.")
        print(f"   Spots with a find on them: ours {c['o_h']}/{c['o_n']}, extras {c['e_h']}/{c['e_n']}")
        for e, n_, d, o, miss, got in sorted(rows, reverse=True)[:14]: print(f"   {n_}: theirs {d}, ours {o}, extra {e}; missed finds {miss}, explained {got}")
