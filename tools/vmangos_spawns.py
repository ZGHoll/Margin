"""
Reads a VMaNGOS world database dump (GPL-2.0-or-later, github.com/vmangos/core, release "db_latest") and reports
or extracts herb and ore node spawn points, to fill gaps in routes/node_spawns.json (CMaNGOS classic-db has almost
no Thorium or Ooze Covered veins).

  python tools/vmangos_spawns.py explore world.sql      # table layouts and how many of each node it has
  python tools/vmangos_spawns.py extract world.sql      # writes routes/node_spawns_vmangos.json

Run by the "VMaNGOS spawn data" workflow (.github/workflows/vmangos-spawns.yml); read-only on the dump.
"""
import json
import re
import sys
from collections import Counter, defaultdict
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "routes"))


def create_columns(sql, table):
    m = re.search(r"CREATE TABLE `%s` \((.*?)\n\)" % re.escape(table), sql, re.S)
    if not m:
        return None
    return re.findall(r"^\s*`([^`]+)`", m.group(1), re.M)


def rows(sql, table):
    """Rows of every INSERT INTO `table` (with or without a column list). Returns (columns or None, rows)."""
    import extract_spawns as ex
    cols = None
    m = re.search(r"INSERT INTO `%s` \(([^)]*)\) VALUES" % re.escape(table), sql)
    if m:
        cols = [c.strip(" `") for c in m.group(1).split(",")]
    return cols, ex.table_rows(sql, table)


def vendors(sql):
    """Prints what vendors always stock (no limited supply): consumables, reagents, trade goods and recipes' odds and
    ends, as "id:copper each:vendors:name". The addon's Shopping list needs it: the game lists a purchase price for things no
    vendor sells (Silverleaf), so a price alone doesn't say it's sold. Kept in data/vendor_stock.json (ids only)."""
    cols = create_columns(sql, "item_template") or []
    at = {c: i for i, c in enumerate(cols)}
    items = {}
    for r in rows(sql, "item_template")[1]:
        try:
            items[int(r[at["entry"]])] = (int(r[at["class"]]), int(r[at["buy_price"]]), max(1, int(r[at["buy_count"]])), r[at["name"]])
        except (KeyError, IndexError, ValueError):
            pass
    sold = defaultdict(set)
    for table in ("npc_vendor", "npc_vendor_template"):
        cols = create_columns(sql, table) or []
        at = {c: i for i, c in enumerate(cols)}
        print(f"{table}: {cols}")
        if "item" not in at:
            continue
        for r in rows(sql, table)[1]:
            if int(r[at["maxcount"]]) == 0:
                sold[int(r[at["item"]])].add((table, r[at["entry"]]))
    n = 0
    for i in sorted(sold):
        cls, price, each, name = items.get(i, (None, 0, 1, "?"))
        if cls in (0, 5, 7, 15) and price > 0:
            n += 1
            print(f"STOCK {i}:{round(price / each)}:{len(sold[i])}:{cls}:{name}")
    print(f"Always in stock: {n} items (items known: {len(items)})")


def main(mode, path):
    sql = Path(path).read_text(encoding="utf-8", errors="replace")
    if mode == "vendors":
        return vendors(sql)
    tables = ["gameobject", "gameobject_template", "pool_gameobject", "pool_template", "pool_pool", "gameobject_spawn_entry"]
    layout = {}
    for t in tables:
        layout[t] = create_columns(sql, t)
        print(f"{t}: {layout[t]}")
    nodes = {k: v for k, v in json.loads((ROOT / "routes" / "nodes.json").read_text()).items() if not k.startswith("_")}
    names = list(nodes)
    extra = ["Ooze Covered Thorium Vein", "Ooze Covered Rich Thorium Vein", "Ooze Covered Mithril Deposit",
             "Ooze Covered Truesilver Deposit", "Ooze Covered Silver Vein", "Ooze Covered Gold Vein", "Hakkari Thorium Vein"]

    tcols = layout["gameobject_template"] or []
    _, trows = rows(sql, "gameobject_template")
    ti = {c: i for i, c in enumerate(tcols)}
    entry_i, type_i, name_i = ti.get("entry", 0), ti.get("type", 2), ti.get("name", 4)
    templates = {}
    for r in trows:
        try:
            if r[type_i] == "3":
                templates[int(r[entry_i])] = r[name_i]
        except (IndexError, ValueError):
            pass
    wanted = {e: n for e, n in templates.items() if n in names or n in extra}
    print(f"Node templates: {len(wanted)} ({', '.join(sorted(set(wanted.values())))})")

    gcols = layout["gameobject"] or []
    gi = {c: i for i, c in enumerate(gcols)}
    _, grows = rows(sql, "gameobject")
    gid, gmap = gi.get("id", 1), gi.get("map", 2)
    gx, gy = gi.get("position_x", 3), gi.get("position_y", 4)
    pmin, pmax = gi.get("patch_min"), gi.get("patch_max")
    print(f"gameobject rows: {len(grows)}")

    # Pools: a pool keeps max_limit of its members up. A pool of one rolls its members' own chances first (a rare vein
    # in place of the usual one: "chance" in percent); members without one share what's left equally. Up the pool chain.
    _, ptrows = rows(sql, "pool_template")
    pcols = layout["pool_template"] or ["entry", "max_limit"]
    pi = {c: i for i, c in enumerate(pcols)}
    limit = {}
    for r in ptrows:
        try:
            limit[int(r[pi.get("entry", 0)])] = int(r[pi.get("max_limit", 1)])
        except (IndexError, ValueError):
            pass
    pgcols = layout["pool_gameobject"] or ["guid", "pool_entry"]
    pgi = {c: i for i, c in enumerate(pgcols)}
    _, pgrows = rows(sql, "pool_gameobject")
    pool_of, own = {}, {}          # own: ("go" or "pool", id) -> its own chance, 0-1
    for r in pgrows:
        try:
            pool_of[int(r[pgi.get("guid", 0)])] = int(r[pgi.get("pool_entry", 1)])
            if "chance" in pgi:
                own["go", int(r[pgi.get("guid", 0)])] = float(r[pgi["chance"]]) / 100
        except (IndexError, ValueError):
            pass
    members = Counter(pool_of.values())
    mother = {}
    ppcols = layout["pool_pool"] or ["pool_id", "mother_pool"]
    ppi = {c: i for i, c in enumerate(ppcols)}
    _, pprows = rows(sql, "pool_pool")
    for r in pprows:
        try:
            child, mom = int(r[ppi.get("pool_id", 0)]), int(r[ppi.get("mother_pool", 1)])
            mother[child] = mom
            members[mom] += 1
            if "chance" in ppi:
                own["pool", child] = float(r[ppi["chance"]]) / 100
        except (IndexError, ValueError):
            pass

    given, unset = Counter(), Counter()   # pool -> its members' own chances added up, members without one
    for kind, group in (("go", pool_of), ("pool", mother)):
        for member, pool in group.items():
            c = own.get((kind, member), 0)
            given[pool] += c
            unset[pool] += c <= 0
    print(f"Pool members with a chance of their own: {sum(1 for v in own.values() if v > 0)} of {len(own)}")

    def share(kind, member, pool):
        """Chance this member is one of those up in its pool."""
        if limit[pool] == 1 and given[pool] > 0:
            c = own.get((kind, member), 0)
            return c / max(given[pool], 1) if c > 0 else max(0.0, 1 - given[pool]) / unset[pool]
        return min(1.0, limit[pool] / members[pool])

    def chance(guid):
        c, kind, member, pool, seen = 1.0, "go", guid, pool_of.get(guid), set()
        while pool and pool not in seen:
            seen.add(pool)
            if limit.get(pool) and members[pool]:
                c *= share(kind, member, pool)
            kind, member, pool = "pool", pool, mother.get(pool)
        return round(c, 4)

    all_names = names + [n for n in extra if n not in names]
    spawns, count, back = [], Counter(), defaultdict(Counter)
    seen_guid = set()
    for r in grows:
        try:
            guid, entry = int(r[0]), int(r[gid])
        except (IndexError, ValueError):
            continue
        if entry not in wanted or guid in seen_guid:
            continue
        if pmax is not None:
            try:
                if int(r[pmax]) < 10:   # spawns removed before the last patch
                    continue
            except (IndexError, ValueError):
                pass
        seen_guid.add(guid)
        name = wanted[entry]
        count[name] += 1
        if "spawntimesecsmin" in gi:
            back[name][f"{int(r[gi['spawntimesecsmin']]) / 60:g}-{int(r[gi['spawntimesecsmax']]) / 60:g}"] += 1
        spawns.append([int(r[gmap]), round(float(r[gx]), 1), round(float(r[gy]), 1), [all_names.index(name)], chance(guid)])
    print("Spawns per node:", dict(sorted(count.items())))
    for name, times in sorted(back.items()):
        print(f"  Back after (minutes) {name}: {dict(times.most_common(4))}")

    # Per zone, with our zone map: where the ore is.
    import build_routes as br
    grid = br.load("zone_grid.json")
    br.pick_swap(grid, spawns)
    zm = br.ZoneMap(grid)
    per_zone = defaultdict(Counter)
    for m, x, y, kinds, _c in spawns:
        z = zm.zone_of(m, x, y)
        per_zone[zm.zones[z]["name"] if z else "(outside mapped zones)"][all_names[kinds[0]]] += 1
    for zone in ["Eastern Plaguelands", "Western Plaguelands", "Felwood", "Un'Goro Crater", "Burning Steppes",
                 "Swamp of Sorrows", "Silithus", "Blasted Lands", "Deadwind Pass", "Searing Gorge", "Winterspring"]:
        print(f"  {zone}: {dict(per_zone.get(zone, {}))}")

    if mode == "extract":
        # Spots where several node kinds can spawn are one row per kind here: merge them into one point.
        # A point with more than one kind also says how much of its chance each kind has (0-1, in the same order).
        merged = {}
        for m, x, y, kinds, c in spawns:
            pt = merged.setdefault((m, round(x), round(y)), [m, x, y, Counter()])
            pt[3][kinds[0]] += c
        spawns = []
        for m, x, y, by in merged.values():
            kinds, up = sorted(by), sum(by.values())
            row = [m, x, y, kinds, round(min(1.0, up), 2)]
            if len(kinds) > 1:
                row.append([round(by[k] / up, 3) if up else round(1 / len(kinds), 3) for k in kinds])
            spawns.append(row)
        for combo, n in Counter(tuple(all_names[k] for k in s[3]) for s in spawns if len(s[3]) > 1).most_common(12):
            same = [s for s in spawns if tuple(all_names[k] for k in s[3]) == combo]
            print(f"  {n} spots: " + ", ".join(f"{name} {sum(s[5][i] for s in same) / n:.0%}" for i, name in enumerate(combo)))
        out = {"source": "VMaNGOS world database (GPL-2.0-or-later), " + Path(path).name, "types": all_names,
               # game object ID -> node name, so the addon can recognise a node from its soft-target GUID
               "entries": {str(e): n for e, n in sorted(wanted.items())},
               "columns": ["map", "x", "y", "node type indexes", "chance the point has a node at any time",
                           "each kind's share of that chance (points with more than one kind)"],
               "spawns": spawns}
        (ROOT / "routes" / "node_spawns_vmangos.json").write_text(json.dumps(out, separators=(",", ":")), encoding="utf-8")
        print(f"Wrote routes/node_spawns_vmangos.json with {len(spawns)} spawn points.")


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
