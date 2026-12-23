"""
Turns Margin's farm routes (site/routes.json, made by routes/build_routes.py) into MarginScanner/Routes.lua for
Margin Tools' /margin route. release.py runs this before packaging.

Run by hand:  python addon/routes_lua.py
"""

import json
from pathlib import Path

HERE = Path(__file__).resolve().parent
SOURCE = HERE.parent / "site" / "routes.json"
OUT = HERE / "MarginScanner" / "Routes.lua"


def lua_string(text):
    return '"' + str(text).replace("\\", "\\\\").replace('"', '\\"').replace("\n", " ") + '"'


def stops_text(found, ni):
    """The 2.0 fields for one route, from routes/stops.json."""
    if not found:
        return ""
    kinds = sorted({k for q in found["stops"] for k in q[2]})
    text = ";".join(f"{x:.1f},{y:.1f}" + "".join(f"{chr(97 + kinds.index(k))}{round(c * 100)}" for k, c in sorted(ks.items()))
                    for x, y, ks in found["stops"])
    out = f"ks = \"{','.join(str(ni(k)) for k in kinds)}\", st = \"{text}\", fm = {found['minutes']}, fn = {found['per_hour']}, "
    if found.get("short"):
        out += (f"sh = \"{','.join(str(i + 1) for i in found['short'])}\", sm = {found['short_minutes']}, "
                f"sn = {found['short_per_hour']}, ")
    return out


def ridge_lines(zones):
    """routes/ridges.json at half the size: a cell is a ridge when at least two of its four are."""
    try:
        d = json.loads((HERE.parent / "routes" / "ridges.json").read_text(encoding="utf-8"))
    except (OSError, ValueError):
        return []
    out = []
    for z in sorted(zones):
        rows = [[int(c, 16) >> s & 3 == 1 for c in row for s in (2, 0)] for row in d["zones"].get(str(z), [])]
        if not rows:
            continue
        rows.append([False] * d["cols"])
        text = ""
        for y in range(39):
            bits = [sum((rows[2 * y][2 * x], rows[2 * y][2 * x + 1], rows[2 * y + 1][2 * x], rows[2 * y + 1][2 * x + 1])) >= 2
                    for x in range(58)] + [False, False]
            text += "".join(f"{sum(8 >> k for k in range(4) if bits[i + k]):x}" for i in range(0, 60, 4))
        out.append(f'  [{z}] = "{text}",')
    return ["MarginRouteRidges = {", *out, "}"] if out else []


def to_lua(data, stops=None):
    lines = ["-- Margin Tools farm routes, made by Margin (margintools.app) from VMaNGOS spawn data (GPL), nodes players found and",
             "-- data from Efficient Games (https://efficient.games), licensed under CC BY 4.0, and Everloot (https://everloot.app), CC BY-SA 4.0, changed.",
             "-- Do not edit: each release replaces it. Points are zone map coordinates (0-100), in route order;",
             "-- ni = the node at each point (index into MarginRouteNodes); mix = {item id, items per node gathered}.",
             "-- pts and ni are text, unpacked only for the route you start (keeps memory low: every route loads at login).",
             "-- Margin Tools 2.0: st = the stops in Full loop order, x,y then a letter (which of ks) and the nodes expected",
             "-- up there in hundredths; sh = the Short loop (stop numbers in running order); fm, fn, sm, sn = minutes and",
             "-- nodes an hour, Full and Short. MarginRouteItems = {item id, items per node, skill}. MarginRouteRidges = each",
             "-- zone's mountains, 58 x 39 cells, four to a hex digit."]
    node_names, node_index = [], {}

    def ni(name):
        if name not in node_index:
            node_names.append(name)
            node_index[name] = len(node_names)
        return node_index[name]

    nodes, stops, zones = data.get("nodes") or {}, stops or {}, set()
    body = []
    count = 0
    for r in data.get("routes") or []:
        pts = r.get("waypoints") or []
        if not r.get("zone_id") or len(pts) < 2:
            continue
        mix = sorted((r.get("mix") or {}).items(), key=lambda kv: -kv[1])
        top = ", ".join(name for name, _ in mix[:3])
        flat = ",".join(f"{x:.1f},{y:.1f}" for x, y in pts)
        names = r.get("point_nodes") or []
        idx = ",".join(str(ni(n)) for n in names) if len(names) == len(pts) else ""
        mix = ",".join(f"{{{int(nodes[n]['item'])},{share * float(nodes[n]['yield']):.3f}}}"
                       for n, share in (r.get("mix") or {}).items() if n in nodes and nodes[n].get("item"))
        body.append(f"  {{ id = {lua_string(r['id'])}, zone = {lua_string(r['zone'])}, map = {int(r['zone_id'])}, "
                    f"prof = {lua_string(r['profession'])}, skill = {int(r.get('skill') or 0)}, "
                    f"mins = {float(r.get('loop_minutes') or 0):.1f}, nph = {int(r.get('nodes_per_hour') or 0)}, "
                    f"top = {lua_string(top)}, mix = {{ {mix} }}, {stops_text(stops.get(r['id']), ni)}ni = \"{idx}\", pts = \"{flat}\" }},")
        zones.add(int(r["zone_id"]))
        count += 1
    lines.append("MarginRouteNodes = { " + ", ".join(lua_string(n) for n in node_names) + " }")
    lines.append("MarginRouteItems = { " + ", ".join(
        f"{{{int(nodes[n].get('item') or 0)},{float(nodes[n].get('yield') or 0):g},{int(nodes[n].get('skill') or 0)}}}" if n in nodes else "{0,0,0}"
        for n in node_names) + " }")
    lines.extend(ridge_lines(zones))
    # Game object ID -> node name (VMaNGOS, Efficient Games): the route sparkle recognises the node the game soft-targets by its ID,
    # since WoW: Forever doesn't give addons the name of a soft-targeted game object.
    entries_file = HERE.parent / "routes" / "node_entries.json"
    if entries_file.exists():
        entries = json.loads(entries_file.read_text(encoding="utf-8")).get("entries", {})
        lines.append("MarginRouteNodeIDs = { " + ", ".join(f"[{int(k)}] = {lua_string(v)}" for k, v in sorted(entries.items(), key=lambda kv: int(kv[0]))) + " }")
    lines.append("MarginRoutes = {")
    lines.extend(body)
    lines.append("}")
    return "\n".join(lines) + "\n", count


def add_community(data):
    """Adds community routes (built every hour from players' recorded node positions, for zones the spawn database
    doesn't cover) from the live site. Skipped quietly when the site can't be reached."""
    import time
    import urllib.request
    try:
        config = json.loads((HERE.parent / "config.json").read_text(encoding="utf-8"))
        site = (config.get("site_url") or "https://margintools.app").rstrip("/")
        request = urllib.request.Request(f"{site}/community-routes.json?t={int(time.time())}",
                                         headers={"User-Agent": "margin-release", "Cache-Control": "no-cache"})
        with urllib.request.urlopen(request, timeout=60) as response:
            extra = json.load(response)
    except Exception as err:
        print(f"Routes: no community routes added ({err}).")
        return
    ids = {r.get("id") for r in data.get("routes") or []}
    added = [r for r in extra.get("routes") or [] if r.get("id") not in ids]
    data.setdefault("routes", []).extend(added)
    for name, node in (extra.get("nodes") or {}).items():
        data.setdefault("nodes", {}).setdefault(name, node)
    if added:
        print(f"Routes: added {len(added)} community routes from players' node positions.")


def learn_blocked_legs():
    """Legs players found blocked (the site's blocked-legs.json, from the hourly update): fetch them and rebuild
    site/routes.json round them, so the release's routes match the site. Keeps the repo's routes if anything fails."""
    import time
    import urllib.request
    try:
        site = json.loads((HERE.parent / "config.json").read_text(encoding="utf-8")).get("site_url")
    except (OSError, ValueError):
        site = None
    for name in ("found-nodes.json", "blocked-legs.json"):   # and the spots players found that the database lacks
        try:
            request = urllib.request.Request(f"{(site or 'https://margintools.app').rstrip('/')}/{name}?t={int(time.time())}",
                                             headers={"User-Agent": "margin-release"})
            with urllib.request.urlopen(request, timeout=30) as response:
                body = response.read()
            json.loads(body)
            (HERE.parent / "site" / name).write_bytes(body)
        except Exception as err:   # the other one, and what's in the repo, still apply
            print(f"Routes: no {name} ({err}).")
    try:
        import sys
        sys.path.insert(0, str(HERE.parent / "routes"))
        import build_routes
        build_routes.main()
    except Exception as err:
        print(f"Routes: could not rebuild round blocked legs ({err}); using the repo's routes.")


def write_routes(source=SOURCE, learn=True):
    if learn and source == SOURCE:
        learn_blocked_legs()
    try:
        data = json.loads(Path(source).read_text(encoding="utf-8"))
    except (OSError, ValueError) as err:
        print(f"Routes: could not read {source} ({err}); keeping the old Routes.lua.")
        return False
    add_community(data)
    try:
        stops = json.loads((HERE.parent / "routes" / "stops.json").read_text(encoding="utf-8"))["routes"]
    except (OSError, ValueError, KeyError):
        stops = {}
    text, count = to_lua(data, stops)
    OUT.write_text(text, encoding="utf-8")
    print(f"Routes: wrote {OUT.name} with {count} routes ({len(text) // 1024} KB).")
    return True


if __name__ == "__main__":
    write_routes()
