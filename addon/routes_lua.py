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


def to_lua(data):
    lines = ["-- Margin Tools farm routes, made by Margin (margintools.app) from VMaNGOS spawn data (GPL).",
             "-- Do not edit: each release replaces it. Points are zone map coordinates (0-100), in route order;",
             "-- ni = the node at each point (index into MarginRouteNodes); mix = {item id, items per node gathered}.",
             "-- pts and ni are text, unpacked only for the route you start (keeps memory low: every route loads at login)."]
    node_names, node_index = [], {}

    def ni(name):
        if name not in node_index:
            node_names.append(name)
            node_index[name] = len(node_names)
        return node_index[name]

    nodes = data.get("nodes") or {}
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
                    f"top = {lua_string(top)}, mix = {{ {mix} }}, ni = \"{idx}\", pts = \"{flat}\" }},")
        count += 1
    lines.append("MarginRouteNodes = { " + ", ".join(lua_string(n) for n in node_names) + " }")
    # Game object ID -> node name (VMaNGOS): the route sparkle recognises the node the game soft-targets by its ID,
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
        site = (json.loads((HERE.parent / "config.json").read_text(encoding="utf-8")).get("site_url") or "https://margintools.app").rstrip("/")
        request = urllib.request.Request(f"{site}/blocked-legs.json?t={int(time.time())}", headers={"User-Agent": "margin-release"})
        with urllib.request.urlopen(request, timeout=30) as response:
            body = response.read()
        json.loads(body)
        (HERE.parent / "site" / "blocked-legs.json").write_bytes(body)
    except Exception as err:   # the drawn walls in the repo still apply
        print(f"Routes: no learned blocked legs ({err}).")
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
    text, count = to_lua(data)
    OUT.write_text(text, encoding="utf-8")
    print(f"Routes: wrote {OUT.name} with {count} routes ({len(text) // 1024} KB).")
    return True


if __name__ == "__main__":
    write_routes()
