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

    def world(self, zone_id, u, v):
        """Zone map percent -> world position (zone_pct the other way round)."""
        r = self.zones[zone_id]
        px, py = r["ax"] + v / 100 * (r["bx"] - r["ax"]), r["ay"] + u / 100 * (r["by"] - r["ay"])
        return (py, px) if self.swap else (px, py)

    def yards(self, zone_id, u, v):
        """Zone map percent -> yards from the map's top left corner."""
        r = self.zones[zone_id]
        return u / 100 * abs(r["by"] - r["ay"]), v / 100 * abs(r["bx"] - r["ax"])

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


RIDGE_FACTOR, FAR_FACTOR = 5.0, 1.6   # a yard over a ridge, or over ground far from any node, counts as this many


class Ridges:
    """Where each zone's mountains are (routes/ridges.json, from tools/ridge_maps.py)."""

    def __init__(self):
        try:
            d = load("ridges.json")
            self.cols, self.rows = d["cols"], d["rows"]
            self.zones = {int(z): [[int(c, 16) >> 2 * (1 - k) & 3 for c in row for k in (0, 1)] for row in rows]
                          for z, rows in d["zones"].items()}
        except (OSError, ValueError, KeyError):
            self.zones = {}

    def factor(self, zone, a, b, costs=(1.0, RIDGE_FACTOR, FAR_FACTOR, 1.0)):
        """How much longer the leg a-b (zone map percent) is than it looks: 1 = open ground all the way."""
        cells = self.zones.get(zone)
        if not cells:
            return costs[0]
        n = max(2, int(max(abs(a[0] - b[0]) * self.cols, abs(a[1] - b[1]) * self.rows) / 50) + 1)
        total = 0.0
        for i in range(n):
            t = (i + 0.5) / n
            x = min(self.cols - 1, max(0, int((a[0] + (b[0] - a[0]) * t) * self.cols / 100)))
            y = min(self.rows - 1, max(0, int((a[1] + (b[1] - a[1]) * t) * self.rows / 100)))
            total += costs[cells[y][x]]
        return total / n

    def over(self, zone, a, b):
        """The share of the leg a-b that's over mountains or water."""
        return self.factor(zone, a, b, (0.0, 1.0, 0.0, 0.0))


CROSS_YARDS = 200     # a leg with more than this over mountains or water: nobody runs it
CROSS_KEEP = 0.55     # but a route keeps at least this share of its nodes


def drop_far_off(points, worth, order, over, retour):
    """Leaves out the stretches of a loop that force a run over mountains or water (a player skips those too): the
    fewest nodes given up for each yard of it saved. over(i, j): how many such yards; retour(order): the best way
    round what's left."""
    def bad(a, b):
        y = over(a, b)
        return y if y > CROSS_YARDS else 0.0

    total = sum(worth[i] for i in order)
    for _ in range(12):
        n = len(order)
        legs = [bad(order[i], order[(i + 1) % n]) for i in range(n)]
        if not any(legs) or n < 8:
            break
        kept, best = sum(worth[i] for i in order), None
        for k in range(n):
            if not legs[k]:
                continue
            for step in (1, -1):   # the stretch after the crossing, and the one before it
                lost, saved, at = 0.0, legs[k], (k + 1 if step > 0 else k)
                for size in range(1, n - 5):
                    i = (at + step * (size - 1)) % n
                    lost += worth[order[i]]
                    if kept - lost < total * CROSS_KEEP:
                        break
                    saved += legs[i if step > 0 else (i - 1) % n]
                    near = order[k if step > 0 else (k + 1) % n]
                    gain = saved - bad(near, order[(i + step) % n])
                    if gain > 0 and (best is None or gain / (lost + 0.1) > best[0]):
                        best = (gain / (lost + 0.1), {(at + step * q) % n for q in range(size)})
        if not best:
            break
        order = retour([q for i, q in enumerate(order) if i not in best[1]])
    return order


def tour(points, blocked=None, factor=None):
    """A short closed loop through the points: nearest neighbour, then 2-opt. blocked(i, j) -> True makes the leg
    between points i and j cost BLOCKED_FACTOR times its length; factor(i, j): how many times its length it costs."""
    if len(points) < 3:
        return list(range(len(points)))

    def leg(a, b):
        dist = math.dist(points[a], points[b]) * (factor(a, b) if factor else 1)
        return dist * BLOCKED_FACTOR if blocked and blocked(a, b) else dist

    # every leg's cost, worked out once: 2-opt asks for the same ones millions of times
    cost = [[0.0] * len(points) for _ in points]
    for a in range(len(points)):
        for b in range(a):
            cost[a][b] = cost[b][a] = leg(a, b)

    if blocked or factor:   # a loop round a ridge can hide from 2-opt: try several starts, keep the cheapest
        best = None
        for start in range(0, len(points), max(1, len(points) // 6)):
            order = _move_runs(cost, _two_opt(cost, start))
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

    n = len(order)
    improved = True
    while improved:
        improved = False
        for i in range(n - 1):
            a, b = order[i], order[i + 1]
            row_a, row_b = cost[a], cost[b]
            ab = row_a[b]
            for j in range(i + 2, n - 1 if i == 0 else n):
                c, e = order[j], order[(j + 1) % n]
                if ab + cost[c][e] > row_a[c] + row_b[e] + 1e-6:
                    order[i + 1:j + 1] = reversed(order[i + 1:j + 1])
                    improved = True
                    b = order[i + 1]
                    row_b, ab = cost[b], row_a[b]
    return order


def _move_runs(cost, order):
    """After 2-opt: moves runs of one to three stops to where they add the least running."""
    better = True
    while better:
        better = False
        for size in (1, 2, 3):
            for i in range(len(order)):
                if len(order) - size < 3:
                    return order
                turned = order[i:] + order[:i]
                run, rest = turned[:size], turned[size:]
                gain = cost[rest[-1]][run[0]] + cost[run[-1]][rest[0]] - cost[rest[-1]][rest[0]]
                if gain < 1:
                    continue
                first, last = cost[run[0]], cost[run[-1]]
                add, at, flip = math.inf, 0, False
                a = rest[0]
                for j in range(1, len(rest)):
                    b = rest[j]
                    ab = cost[a][b]
                    if first[a] + last[b] - ab < add:
                        add, at, flip = first[a] + last[b] - ab, j - 1, False
                    if last[a] + first[b] - ab < add:
                        add, at, flip = last[a] + first[b] - ab, j - 1, True
                    a = b
                if add < gain - 1:
                    order = rest[:at + 1] + (run[::-1] if flip else run) + rest[at + 1:]
                    better = True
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


def build_route(pts, types, nodes, snap=None, blocked=None, factor=None, over=None):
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
    order = tour(points, (lambda i, j: blocked(points[i], points[j])) if blocked else None,
                 (lambda i, j: factor(points[i], points[j])) if factor else None)
    mix = defaultdict(float)
    for c in chosen:
        for k, v in c[3].items():
            mix[types[k]] += v
    if over and DENSE:
        def retour(some):
            sub = [points[i] for i in some]
            again = tour(sub, (lambda i, j: blocked(sub[i], sub[j])) if blocked else None,
                         (lambda i, j: factor(sub[i], sub[j])) if factor else None)
            return [some[i] for i in again]
        order = drop_far_off(points, [sum(c for _, c in q[2]) for q in spots], order,
                             lambda i, j: over(points[i], points[j]) * math.dist(points[i], points[j]), retour)
        if len(order) < len(points):
            mix = defaultdict(float)
            for i in order:
                for k, c in spots[i][2]:
                    mix[types[k]] += c
            got = sum(mix.values())
    length = loop_length(points, order) * PATH_FACTOR
    nodes_up = got
    loop_seconds = length / MOUNT_SPEED + nodes_up * GATHER_SECONDS
    found = nodes_up * min(1.0, loop_seconds / RESPAWN_SECONDS) * FOUND_SHARE
    per_hour = found * 3600 / max(loop_seconds, 60)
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


# The addon's loops (routes/stops.json, for Margin Tools 2.0): spawn points merged into stops, with what grows at each,
# so a player can pick a short loop or only some herbs and veins. The site and older addons use the routes above.
STOP_YARDS = 100
SHORT_MINUTES = {"Herbalism": (8, 15), "Mining": (10, 20)}   # ore comes back slower, so its loop is longer
# How long until a node is back. Herbs: our cautious guess. Ore is slower: 10 to 45 minutes in the VMaNGOS database.
BACK_SECONDS = {"Herbalism": 600, "Mining": 1200}


def rate(length, up, back):
    """(minutes, nodes an hour) for a loop of so many yards with so many nodes expected up."""
    seconds = length * PATH_FACTOR / MOUNT_SPEED + up * GATHER_SECONDS
    return seconds / 60, up * min(1.0, seconds / back) * FOUND_SHARE * 3600 / max(seconds, 60)


def build_stops(pts, prof, blocked=None, factor=None, over=None):
    """Every stop worth going to in Full loop order, and the Short loop through the best of them:
    {"stops": [(x, y, {kind: nodes expected up})], "short": [indexes, in running order], ...} or None."""
    back, (low, high) = BACK_SECONDS[prof], SHORT_MINUTES[prof]
    spots = merge_close([(x, y, [(k, chance * s) for k, s in zip(kinds, (rest[0] if rest and rest[0] else
                                                                         [1 / len(kinds)] * len(kinds)))])
                         for x, y, kinds, chance, *rest in pts], STOP_YARDS)
    stops = []
    for x, y, kinds in spots:
        add = defaultdict(float)
        for k, c in kinds:
            add[k] += c
        stops.append((x, y, dict(add)))
    # the stops with the most to find, up to COVER of the zone (as the routes above)
    stops.sort(key=lambda q: -sum(q[2].values()))
    total, got, n = sum(sum(q[2].values()) for q in stops), 0.0, 0
    while n < len(stops) and got < total * COVER:
        got += sum(stops[n][2].values())
        n += 1
    stops = stops[:max(n, 5)]
    if len(stops) < 5:
        return None
    P, W = [(q[0], q[1]) for q in stops], [sum(q[2].values()) for q in stops]
    full = tour(P, (lambda i, j: blocked(P[i], P[j])) if blocked else None,
                (lambda i, j: factor(P[i], P[j])) if factor else None)
    if over:
        def retour(some):
            sub = [P[i] for i in some]
            return [some[i] for i in tour(sub, (lambda i, j: blocked(sub[i], sub[j])) if blocked else None,
                                          (lambda i, j: factor(sub[i], sub[j])) if factor else None)]
        full = drop_far_off(P, W, full, lambda i, j: over(P[i], P[j]) * math.dist(P[i], P[j]), retour)
    stops, P, W = [stops[i] for i in full], [P[i] for i in full], [W[i] for i in full]
    n = len(P)
    cost = [[0.0] * n for _ in P]
    for a in range(n):
        for b in range(a):
            c = math.dist(P[a], P[b]) * (factor(P[a], P[b]) if factor else 1)
            cost[a][b] = cost[b][a] = c * BLOCKED_FACTOR if blocked and blocked(P[a], P[b]) else c
    f_minutes, f_rate = rate(loop_length(P, range(n)), sum(W), back)
    best = [(False, 0.0), 0.0, None]

    def clear(order):   # no long run over mountains or water
        return not over or all(over(P[a], P[b]) * math.dist(P[a], P[b]) <= CROSS_YARDS for a, b in zip(order, order[1:] + order[:1]))

    def shorten(order):
        """Leaves out the stop that saves the most running for each node it gives up, keeping the best loop seen."""
        dropped = 0
        while len(order) > 4:
            # (timed with the ways round: a run over a ridge isn't the short cut it looks)
            minutes, per_hour = rate(sum(cost[a][b] for a, b in zip(order, order[1:] + order[:1])), sum(W[i] for i in order), back)
            if minutes < low:
                break
            if minutes <= high and (True, per_hour) > best[0] and (clear(order), per_hour) > best[0]:
                best[:] = (clear(order), per_hour), minutes, list(order)
            m = len(order)
            j = max(range(m), key=lambda j: (cost[order[j - 1]][order[j]] + cost[order[j]][order[(j + 1) % m]]
                                             - cost[order[j - 1]][order[(j + 1) % m]]) / (W[order[j]] + 0.02))
            order.pop(j)
            dropped += 1
            if dropped % 10 == 0 and len(order) > 5:
                order = again(order)

    def again(order):
        sub = [[cost[a][b] for b in order] for a in order]
        return [order[k] for k in _move_runs(sub, _two_opt(sub, 0))]

    if f_minutes > high:
        shorten(list(range(n)))
        # A zone in two halves: trimming it all leaves a bit of both, with the long run between. So also start from the
        # stops round each of a few places (enough of them for about one and a half Short loops).
        size = max(6, min(n - 1, round(n * 1.5 * high / f_minutes)))
        for c in range(0, n, max(1, n // 10)):
            shorten(again(sorted(sorted(range(n), key=lambda i: cost[c][i])[:size])))
    out = {"stops": stops, "minutes": round(f_minutes, 1), "per_hour": round(f_rate)}
    if best[2]:
        out.update({"short": best[2], "short_minutes": round(best[1], 1), "short_per_hour": round(best[0][1])})
    return out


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


FOUND_NEAR = 30          # yards: a player's find this close to a known spot is that spot
NEW_ZONE_NEED = 40       # spots a zone the database knows nothing of needs for a route (as MAPPING_NEED for uploads)
NEW_ZONE_CHANCE = 0.35   # how often a spot there has a node: the usual for herbs and ore
FOUND_SAME = 12          # yards: two finds this close together are one new spot


class Near:
    """Points in 30-yard squares, so asking what's near one looks at the squares round it, not at every point."""
    SIDE = 30

    def __init__(self, points=()):
        self.cells = defaultdict(list)
        for at in points:
            self.add(at)

    def add(self, at):
        self.cells[int(at[0] // self.SIDE), int(at[1] // self.SIDE)].append(at)

    def within(self, at, yards):
        """yards: up to SIDE"""
        cx, cy = int(at[0] // self.SIDE), int(at[1] // self.SIDE)
        return any((at[0] - o[0]) ** 2 + (at[1] - o[1]) ** 2 <= yards * yards
                   for x in (cx - 1, cx, cx + 1) for y in (cy - 1, cy, cy + 1) for o in self.cells.get((x, y), ()))


def forever_spots():
    """Spots known from Forever itself [zone, x, y, node]: server captures (exact), then where players saw one."""
    return load("captured_spots.json")["spots"] + load("seen_spots.json")["spots"] + load("everloot_spots.json")["spots"]


def add_spots(groups, types, nodes, zm, spots, start=None):
    """Adds the spots [zone, x, y, node] that have no known spot of that profession near them to the zones' points.
    A zone the spawn database has nothing for starts with them if there are at least `start`; without start it's left
    alone. Returns the ones added."""
    known = {key: Near(zm.yards(key[0], *zm.zone_pct(key[0], p[0], p[1])) for p in pts) for key, pts in groups.items()}
    chances = defaultdict(list)
    for (zone, prof), pts in groups.items():
        for _x, _y, kinds, chance, _s in pts:
            chances[zone, prof].append(chance)
            for k in kinds:
                chances[zone, prof, types[k]].append(chance)
    new, near = defaultdict(list), defaultdict(Near)
    for zone, x, y, name in spots:
        if name not in nodes or zone not in zm.zones:
            continue
        key, at = (zone, nodes[name][0]), zm.yards(zone, x, y)
        if not (key in known and known[key].within(at, FOUND_NEAR)) and not near[key].within(at, FOUND_SAME):
            near[key].add(at)
            new[key].append([zone, x, y, name])
    added = []
    for (zone, prof), rows in sorted(new.items()):
        if (zone, prof) not in known and (start is None or len(rows) < start):
            continue
        for row in sorted(rows):
            _z, x, y, name = row
            if name not in types:
                types.append(name)
            # how often a node is up there isn't known: the middle value of that node's other spots in the zone
            usual = sorted(chances.get((zone, prof, name)) or chances.get((zone, prof)) or [NEW_ZONE_CHANCE])
            groups[zone, prof].append((*zm.world(zone, x, y), [types.index(name)], usual[len(usual) // 2], [1.0]))
            added.append(row)
    return added


def found_spots():
    """Spots Margin players gathered at that nothing else knows (site/found-nodes.json, from the hourly update)."""
    try:
        return [[int(z), float(x), float(y), str(n)] for z, x, y, n in
                json.loads((SITE / "found-nodes.json").read_text(encoding="utf-8"))["spots"]]
    except (OSError, ValueError, KeyError, TypeError):
        return []


def known_groups(data, nodes, zm):
    """{(zone, profession): [(x, y, [types], chance a node is up, [shares])]} from the spawn database and what's known
    of Forever itself; how many of the database's points are outside the maps, how many of Forever's were added."""
    types = data["types"]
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
    return groups, unplaced, len(add_spots(groups, types, nodes, zm, forever_spots(), NEW_ZONE_NEED))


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


def main(blocked=None, stops=True):
    """stops=False: only site/routes.json (the hourly update), without the addon's stops and Short loops."""
    blocked = blocked_legs() if blocked is None else set(blocked)
    drawn = walls()
    nodes = {k: v for k, v in load("nodes.json").items() if not k.startswith("_")}
    data = load("node_spawns.json")
    types = data["types"]
    grid = load("zone_grid.json")
    swap = pick_swap(grid, data["spawns"])
    zm = ZoneMap(grid)
    ridges = Ridges()
    groups, unplaced, open_spots = known_groups(data, nodes, zm)
    player_spots = len(add_spots(groups, types, nodes, zm, found_spots()))
    routes, shapes, loops = [], {}, {}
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

        def factor(p, q, zone=zone):
            return ridges.factor(zone, zm.zone_pct(zone, *p), zm.zone_pct(zone, *q))

        def over(p, q, zone=zone):
            return ridges.over(zone, zm.zone_pct(zone, *p), zm.zone_pct(zone, *q))

        go_round = is_blocked if (mine or lines) else None
        r = build_route(pts, types, nodes, blocked=go_round, factor=factor, over=over)
        if not r:
            continue
        found = build_stops(pts, prof, go_round, factor, over) if stops else None
        if found:
            found["stops"] = [[*zm.zone_pct(zone, x, y), {types[k]: max(0.01, round(c, 2)) for k, c in kinds.items()}]
                              for x, y, kinds in found["stops"]]
            loops[rid] = found
        r["waypoints"] = [list(zm.zone_pct(zone, x, y)) for x, y in r["waypoints"]]
        r.update({"id": rid, "zone": zm.zones[zone]["name"], "zone_id": zone, "profession": prof})
        routes.append(r)
        if zone not in shapes:
            shapes[zone] = zm.outline(zone)
    out = {
        "source": "Node spawn points: VMaNGOS world database (GPL-2.0-or-later), ForeverCore (GPL-2.0), Efficient Games (https://efficient.games, CC BY 4.0), Everloot (https://everloot.app, CC BY-SA 4.0), and nodes Margin players gathered. Zone map: recorded in WoW Forever. Routes: Margin.",
        "speed_yards_per_second": MOUNT_SPEED,
        "nodes": {n: {"profession": v[0], "skill": v[1], "item": v[2], "yield": v[3]} for n, v in nodes.items()},
        "routes": routes,
        "shapes": {str(k): v for k, v in shapes.items()},
    }
    if stops:
        (HERE / "stops.json").write_text(json.dumps({"_note": "Made by build_routes.py for the addon (addon/routes_lua.py).",
                                                     "routes": loops}, separators=(",", ":")), encoding="utf-8")
    (SITE / "routes.json").write_text(json.dumps(out, separators=(",", ":")), encoding="utf-8")
    print(f"{open_spots} spots from Forever's open data and {player_spots} from Margin players that the spawn database doesn't have.")
    if blocked or drawn:
        print(f"Routes go round {len(blocked)} blocked legs and {sum(len(v) for v in drawn.values())} drawn walls.")
    print(f"{len(routes)} routes in {len(shapes)} zones written to site/routes.json "
          f"(axis swap: {swap}; {unplaced} of {len(data['spawns'])} spawn points outside the mapped zones).")


if __name__ == "__main__":
    main()
