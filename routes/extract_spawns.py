"""
Builds routes/node_spawns.json (every herb and ore node spawn point) from a CMaNGOS classic-db dump.

Source: CMaNGOS classic-db (https://github.com/cmangos/classic-db), GPL-3.0. Run by hand when the source changes:
  python routes/extract_spawns.py ClassicDB_1_12_1_z2815.sql.gz
"""
import gzip, json, re, sys
from collections import defaultdict
from pathlib import Path

HERE = Path(__file__).resolve().parent


def table_rows(sql, table):
    out = []
    for m in re.finditer(r"INSERT INTO `%s` (?:\([^)]*\) )?VALUES (.*?);\n" % re.escape(table), sql, re.S):
        body, i, n = m.group(1), 0, len(m.group(1))
        while i < n:
            if body[i] != "(":
                i += 1
                continue
            j, vals, cur, quoted = i + 1, [], "", False
            while j < n:
                c = body[j]
                if quoted:
                    if c == "\\":
                        cur += body[j + 1]; j += 2; continue
                    if c == "'":
                        quoted = False
                    else:
                        cur += c
                elif c == "'":
                    quoted = True
                elif c == ",":
                    vals.append(cur); cur = ""
                elif c == ")":
                    vals.append(cur); break
                else:
                    cur += c
                j += 1
            out.append(vals)
            i = j + 1
    return out


def main(path):
    opener = gzip.open if path.endswith(".gz") else open
    with opener(path, "rt", encoding="utf-8", errors="replace") as f:
        sql = f.read()
    nodes = json.loads((HERE / "nodes.json").read_text(encoding="utf-8"))
    names = [n for n in nodes if not n.startswith("_")]
    templates = {int(r[0]): r[3] for r in table_rows(sql, "gameobject_template") if r[1] == "3"}
    entries = defaultdict(list)
    for r in table_rows(sql, "gameobject_spawn_entry"):
        entries[int(r[0])].append(int(r[1]))
    # Not every spawn point has a node at once: pools keep only max_limit of their members up.
    # Chance a point is up = product of (max_limit / members) for its pool and any mother pools.
    limit = {int(r[0]): int(r[1]) for r in table_rows(sql, "pool_template")}
    pool_of = {int(r[0]): int(r[1]) for r in table_rows(sql, "pool_gameobject")}
    members = defaultdict(int)
    for p in pool_of.values():
        members[p] += 1
    mother = {}
    for r in table_rows(sql, "pool_pool"):
        mother[int(r[0])] = int(r[1])
        members[int(r[1])] += 1

    def up_chance(guid):
        chance, pool, seen = 1.0, pool_of.get(guid), set()
        while pool and pool not in seen:
            seen.add(pool)
            if limit.get(pool) and members[pool]:
                chance *= min(1.0, limit[pool] / members[pool])
            pool = mother.get(pool)
        return round(chance, 2)

    spawns = []
    for r in table_rows(sql, "gameobject"):
        guid, entry, map_id = int(r[0]), int(r[1]), int(r[2])
        kinds = sorted({names.index(templates[e]) for e in (entries.get(guid) or [entry])
                        if templates.get(e) in names})
        if kinds:
            spawns.append([map_id, round(float(r[4]), 1), round(float(r[5]), 1), kinds, up_chance(guid)])
    out = {"source": "CMaNGOS classic-db (GPL-3.0), " + Path(path).name, "types": names,
           "columns": ["map", "x", "y", "node type indexes", "chance the point has a node at any time"], "spawns": spawns}
    (HERE / "node_spawns.json").write_text(json.dumps(out, separators=(",", ":")), encoding="utf-8")
    print(f"{len(spawns)} node spawn points written to routes/node_spawns.json")


if __name__ == "__main__":
    main(sys.argv[1])
