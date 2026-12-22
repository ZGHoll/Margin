"""
Builds site/routes.json: a gathering route for each zone and profession, from the herb and ore spawn points
in node_spawns.json (VMaNGOS world database, GPL-2.0-or-later; see tools/vmangos_spawns.py) and the zone map from zone_grid.json (recorded in game with
/margin mapdump, converted by mapdump_to_grid.py).

Each route is a loop through the densest stretch of the zone's spawn points. The page values it at the chosen
auction house: estimated nodes per hour x what an average node on the route gives.

  python routes/build_routes.py
"""
import json
import math
from collections import defaultdict
from pathlib import Path

HERE = Path(__file__).resolve().parent
SITE = HERE.parent / "site"

MOUNT_SPEED = 11.0       # yards per second on a normal mount
GATHER_SECONDS = 4.0     # stopping, casting, looting
RESPAWN_SECONDS = 600    # rough node respawn time; a loop shorter than this finds fewer nodes up
PATH_FACTOR = 1.3        # real paths bend around hills and water
FOUND_SHARE = 0.6        # other gatherers and missed nodes: keep the estimate on the safe side
COVER = 0.75             # a route takes the densest cells holding this share of the zone's nodes
MAX_WAYPOINTS = 40
MIN_NODES = 12           # zones with fewer expected nodes up get no route


def load(name):
    return json.loads((HERE / name).read_text(encoding="utf-8"))


class ZoneMap:
    """Which zone a world position is in, from the in-game map dump."""

    def __init__(self, grid):
        self.zones = {int(k): v for k, v in grid["zones"].items()}
        self.conts = []
        for cid, c in grid["continents"].items():
            cells = []
            for row in c["rows"]:
                line = []
                for zone, count in row:
                    line.extend([zone] * count)
                cells.append(line)
            self.conts.append((int(cid), c, cells))
        self.swap = grid.get("swap", False)

    def api(self, x, y):
        """World position in the game API's terms (the dump's numbers)."""
        return (y, x) if self.swap else (x, y)

    @staticmethod
    def uv(rect, px, py):
        u = (py - rect["ay"]) / (rect["by"] - rect["ay"])
        v = (px - rect["ax"]) / (rect["bx"] - rect["ax"])
        return u, v

    def zone_of(self, map_id, x, y):
        px, py = self.api(x, y)
        for cid, c, cells in self.conts:
            if c["instance"] != map_id:
                continue
            u, v = self.uv(c, px, py)
            size = c["size"]
            if 0 <= u < 1 and 0 <= v < 1:
                z = cells[int(v * size)][int(u * size)] if int(v * size) < len(cells) else 0
                if z:
                    return z
        return 0

    def zone_pct(self, zone_id, x, y):
        px, py = self.api(x, y)
        u, v = self.uv(self.zones[zone_id], px, py)
        return round(u * 100, 1), round(v * 100, 1)

    def outline(self, zone_id):
        """The zone's shape as runs of map cells, in the zone's own percent coordinates: [[x, y, w, h], ...]."""
        z = self.zones[zone_id]
        cid = z["cont"]
        for c_id, c, cells in self.conts:
            if c_id != cid:
                continue
            size = c["size"]
            runs = []
            for r, line in enumerate(cells):
                start = None
                for col in range(len(line) + 1):
                    inside = col < len(line) and line[col] == zone_id
                    if inside and start is None:
                        start = col
                    elif not inside and start is not None:
                        runs.append((r, start, col))
                        start = None
            out = []
            for r, a, b in runs:
                # continent cell edges -> world -> zone percent
                cu0, cu1, cv0, cv1 = a / size, b / size, r / size, (r + 1) / size
                wy0 = c["ay"] + cu0 * (c["by"] - c["ay"])
                wy1 = c["ay"] + cu1 * (c["by"] - c["ay"])
                wx0 = c["ax"] + cv0 * (c["bx"] - c["ax"])
                wx1 = c["ax"] + cv1 * (c["bx"] - c["ax"])
                u0, v0 = self.uv(z, wx0, wy0)
                u1, v1 = self.uv(z, wx1, wy1)
                out.append([round(u0 * 100, 2), round(v0 * 100, 2), round((u1 - u0) * 100, 2), round((v1 - v0) * 100, 2)])
            return out
        return []


def pick_swap(grid, spawns):
    """The dump's world positions may list x and y the other way round from the database; use whichever way
    puts more spawn points inside zones."""
    best = None
    for swap in (False, True):
        grid["swap"] = swap
        zm = ZoneMap(grid)
        hits = sum(1 for s in spawns[::25] if zm.zone_of(s[0], s[1], s[2]))
        if best is None or hits > best[1]:
            best = (swap, hits)
    grid["swap"] = best[0]
    return best[0]


# Legs players found blocked (a ridge or cliff between two points next to each other on the loop; see
# blocked_legs()) cost this many times their straight-line length, so the loop goes round another way when it can.
BLOCKED_FACTOR = 25.0


def tour(points, blocked=None):
    """A short closed loop through the points: nearest neighbour, then 2-opt. blocked(i, j) -> True makes the leg
    between points i and j cost BLOCKED_FACTOR times its length."""
    if len(points) < 3:
        return list(range(len(points)))

    def leg(a, b):
        dist = math.dist(points[a], points[b])
        return dist * BLOCKED_FACTOR if blocked and blocked(a, b) else dist

    # every leg's cost, worked out once: 2-opt asks for the same ones millions of times
    cost = [[leg(a, b) for b in range(len(points))] for a in range(len(points))]

    if blocked:   # a loop round a blocked leg can hide from 2-opt: try several starts, keep the cheapest
        best = None
        for start in range(0, len(points), max(1, len(points) // 12)):
            order = _two_opt(cost, start)
            total = sum(cost[order[i]][order[(i + 1) % len(order)]] for i in range(len(order)))
            if best is None or total < best[0] - 1e-9:
                best = (total, order)
        order = best[1]
        while order[0] != 0:   # same starting point as before, whatever start won
            order = order[1:] + order[:1]
        return order
    return _two_opt(cost, 0)


def _two_opt(cost, start):
    """cost[a][b]: what the leg between points a and b costs."""
    left = set(range(len(cost))) - {start}
    order = [start]
    while left:
        last = order[-1]
        nxt = min(left, key=cost[last].__getitem__)
        order.append(nxt)
        left.remove(nxt)

    def d(i, j):
        return cost[order[i % len(order)]][order[j % len(order)]]

    improved = True
    while improved:
        improved = False
        for i in range(len(order) - 1):
            for j in range(i + 2, len(order)):
                if i == 0 and j == len(order) - 1:
                    continue
                if d(i, i + 1) + d(j, j + 1) > d(i, j) + d(i + 1, j + 1) + 1e-6:
                    order[i + 1:j + 1] = reversed(order[i + 1:j + 1])
                    improved = True
    return order


def loop_length(points, order):
    return sum(math.dist(points[order[i]], points[order[(i + 1) % len(order)]]) for i in range(len(order)))


# Area routes (3 Dec 2026): the route goes through every patch of spawn points in its areas. Spawn points within
# AREA_YARDS of each other form one stop, placed at their middle, so the arrow leads to the next patch where nodes
# can be and you sweep it with your tracking, instead of jumping hundreds of yards or insisting on one exact spot.
DENSE = True
AREA_YARDS = 70


def merge_close(spots, limit):
    groups = []
    for q in spots:
        for g in groups:
            if (g[0] - q[0]) ** 2 + (g[1] - q[1]) ** 2 <= limit * limit:
                g[3].append(q)
                g[0] = sum(p[0] for p in g[3]) / len(g[3])
                g[1] = sum(p[1] for p in g[3]) / len(g[3])
                break
        else:
            groups.append([q[0], q[1], None, [q]])
    return [(g[0], g[1], [k for p in g[3] for k in p[2]]) for g in groups]


SNAP = True   # each waypoint sits on a real spawn point (the one nearest the middle of its area), not between them


def build_route(pts, types, nodes, snap=None, blocked=None):
    """pts: [(x, y, kinds, chance, shares)] for one zone and profession; shares: how often each of the kinds is the one
    that's up there (left out: equally often). blocked((x1, y1), (x2, y2)) -> True for legs to go
    round. Returns the route dict or None."""
    snap = SNAP if snap is None else snap

    def likeliest(kinds):   # the node shown for a point: the one that's up there most often (then the higher skill)
        add = defaultdict(float)
        for k, c in kinds:
            add[k] += c
        return types[max(add, key=lambda k: (round(add[k], 6), nodes[types[k]][1]))]

    total = sum(p[3] for p in pts)
    if total < MIN_NODES:
        return None
    for cell in (120, 160, 220, 300, 400):
        cells = defaultdict(lambda: [0.0, 0.0, 0.0, defaultdict(float), []])
        for x, y, kinds, chance, *rest in pts:
            shares = rest[0] if rest and rest[0] else [1 / len(kinds)] * len(kinds)
            c = cells[(int(x // cell), int(y // cell))]
            c[4].append((x, y, [(k, chance * s) for k, s in zip(kinds, shares)]))
            c[0] += chance
            c[1] += x * chance
            c[2] += y * chance
            for k, s in zip(kinds, shares):
                c[3][k] += chance * s
        ranked = sorted(cells.values(), key=lambda c: -c[0])
        chosen, got = [], 0.0
        for c in ranked:
            if got >= total * COVER:
                break
            chosen.append(c)
            got += c[0]
        if len(chosen) <= MAX_WAYPOINTS:
            break
    chosen = [c for c in chosen if c[0] > 0][:MAX_WAYPOINTS * 2]
    points = [(c[1] / c[0], c[2] / c[0]) for c in chosen]
    point_kinds = [None] * len(points)
    if DENSE:   # every spawn point in the chosen areas, so the route passes each place a node can be
        spots = merge_close([q for c in chosen for q in c[4]], AREA_YARDS)
        points = [(q[0], q[1]) for q in spots]
        point_kinds = [likeliest(q[2]) for q in spots]
    elif snap:   # move each waypoint onto the real spawn point nearest the middle of its area
        spots = [min(c[4], key=lambda q, m=m: (q[0] - m[0]) ** 2 + (q[1] - m[1]) ** 2) for c, m in zip(chosen, points)]
        points = [(q[0], q[1]) for q in spots]
        point_kinds = [likeliest(q[2]) for q in spots]
    order = tour(points, (lambda i, j: blocked(points[i], points[j])) if blocked else None)
    length = loop_length(points, order) * PATH_FACTOR
    nodes_up = got
    loop_seconds = length / MOUNT_SPEED + nodes_up * GATHER_SECONDS
    found = nodes_up * min(1.0, loop_seconds / RESPAWN_SECONDS) * FOUND_SHARE
    per_hour = found * 3600 / max(loop_seconds, 60)
    mix = defaultdict(float)
    for c in chosen:
        for k, v in c[3].items():
            mix[types[k]] += v
    share = {n: round(v / got, 3) for n, v in sorted(mix.items(), key=lambda kv: -kv[1]) if v / got >= 0.01}
    common = [n for n, s in share.items() if s >= 0.10] or list(share)[:1]
    return {
        "waypoints": [points[i] for i in order],
        "point_nodes": [point_kinds[i] for i in order] if (snap or DENSE) else None,
        "length": round(length),
        "loop_minutes": round(loop_seconds / 60, 1),
        "nodes_per_hour": round(per_hour),
        "mix": share,
        "skill": max(nodes[n][1] for n in common),
        "skill_all": max(nodes[n][1] for n in share),
    }


def blocked_legs():
    """Legs to go round: the ones marked by hand (routes/blocked_legs.json) and the ones learned from players' runs
    (site/blocked-legs.json, written by the hourly update). Keys: "route,ax,ay,bx,by" in zone map percent."""
    keys = set()
    for path in (HERE / "blocked_legs.json", SITE / "blocked-legs.json"):
        try:
            keys.update(str(k) for k in (json.loads(path.read_text(encoding="utf-8")).get("legs") or []))
        except (OSError, ValueError):
            pass
    return keys


def walls():
    """Ridges and cliffs drawn by hand (routes/blocked_legs.json "walls"): {zone id: [[x1, y1, x2, y2, ...], ...]}
    in zone map percent. Any leg crossing one is blocked."""
    out = defaultdict(list)
    try:
        for w in json.loads((HERE / "blocked_legs.json").read_text(encoding="utf-8")).get("walls") or []:
            pts = [float(v) for v in w["line"]]
            out[int(w["zone"])].append(list(zip(pts[0::2], pts[1::2])))
    except (OSError, ValueError, KeyError, TypeError):
        pass
    return out


def crosses(a, b, line):
    """Does the leg a-b cross the polyline?"""
    def side(p, q, r):
        return (q[0] - p[0]) * (r[1] - p[1]) - (q[1] - p[1]) * (r[0] - p[0])
    for c, d in zip(line, line[1:]):
        if side(a, b, c) * side(a, b, d) < 0 and side(c, d, a) * side(c, d, b) < 0:
            return True
    return False


def main(blocked=None):
    blocked = blocked_legs() if blocked is None else set(blocked)
    drawn = walls()
    nodes = {k: v for k, v in load("nodes.json").items() if not k.startswith("_")}
    data = load("node_spawns.json")
    types = data["types"]
    grid = load("zone_grid.json")
    swap = pick_swap(grid, data["spawns"])
    zm = ZoneMap(grid)
    # Plaguebloom and Black Lotus aren't in spawn pools in the database, so every point looks like it always has a
    # node. Use a typical herb chance for Plaguebloom, and one Black Lotus up at a time per zone.
    POOL_FIX = {"Plaguebloom": 0.2}
    ONE_PER_ZONE = {"Black Lotus"}
    lotus_points = defaultdict(int)
    for map_id, x, y, kinds, *_ in data["spawns"]:
        if any(types[k] in ONE_PER_ZONE for k in kinds):
            lotus_points[zm.zone_of(map_id, x, y)] += 1
    groups = defaultdict(list)
    unplaced = 0
    for map_id, x, y, kinds, chance, *rest in data["spawns"]:
        shares = rest[0] if rest else [1 / len(kinds)] * len(kinds)
        zone = zm.zone_of(map_id, x, y)
        if not zone:
            unplaced += 1
            continue
        names = [types[k] for k in kinds]
        if chance >= 1:
            if all(n in ONE_PER_ZONE for n in names):
                chance = 1 / max(lotus_points[zone], 1)
            elif all(n in POOL_FIX for n in names):
                chance = POOL_FIX[names[0]]
        by_prof = defaultdict(list)
        for k, s in zip(kinds, shares):
            by_prof[nodes[types[k]][0]].append((k, s))
        for prof, ks in by_prof.items():
            part = sum(s for _, s in ks) or 1
            groups[(zone, prof)].append((x, y, [k for k, _ in ks], chance * part, [s / part for _, s in ks]))
    routes, shapes = [], {}
    for (zone, prof), pts in sorted(groups.items()):
        rid = f"{zone}-{prof[0].lower()}"
        mine = {k.split(",", 1)[1] for k in blocked if k.startswith(rid + ",")}
        lines = drawn.get(zone) or []

        def is_blocked(p, q, zone=zone, mine=mine, lines=lines):
            a, b = zm.zone_pct(zone, *p), zm.zone_pct(zone, *q)
            if any(crosses(a, b, line) for line in lines):
                return True
            ka, kb = f"{a[0]:.1f},{a[1]:.1f}", f"{b[0]:.1f},{b[1]:.1f}"
            return f"{ka},{kb}" in mine or f"{kb},{ka}" in mine

        r = build_route(pts, types, nodes, blocked=is_blocked if (mine or lines) else None)
        if not r:
            continue
        r["waypoints"] = [list(zm.zone_pct(zone, x, y)) for x, y in r["waypoints"]]
        r.update({"id": rid, "zone": zm.zones[zone]["name"], "zone_id": zone, "profession": prof})
        routes.append(r)
        if zone not in shapes:
            shapes[zone] = zm.outline(zone)
    out = {
        "source": "Node spawn points: VMaNGOS world database (GPL-2.0-or-later). Zone map: recorded in WoW Forever. Routes: Margin.",
        "speed_yards_per_second": MOUNT_SPEED,
        "nodes": {n: {"profession": v[0], "skill": v[1], "item": v[2], "yield": v[3]} for n, v in nodes.items()},
        "routes": routes,
        "shapes": {str(k): v for k, v in shapes.items()},
    }
    (SITE / "routes.json").write_text(json.dumps(out, separators=(",", ":")), encoding="utf-8")
    if blocked or drawn:
        print(f"Routes go round {len(blocked)} blocked legs and {sum(len(v) for v in drawn.values())} drawn walls.")
    print(f"{len(routes)} routes in {len(shapes)} zones written to site/routes.json "
          f"(axis swap: {swap}; {unplaced} of {len(data['spawns'])} spawn points outside the mapped zones).")


if __name__ == "__main__":
    main()
