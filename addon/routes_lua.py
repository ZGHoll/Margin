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
    lines = ["-- Margin Tools farm routes, made by Margin (margintools.app) from CMaNGOS spawn data (GPL-3.0).",
             "-- Do not edit: each release replaces it. Points are zone map coordinates (0-100), in route order.",
             "MarginRoutes = {"]
    count = 0
    for r in data.get("routes") or []:
        pts = r.get("waypoints") or []
        if not r.get("zone_id") or len(pts) < 2:
            continue
        mix = sorted((r.get("mix") or {}).items(), key=lambda kv: -kv[1])
        top = ", ".join(name for name, _ in mix[:3])
        flat = ",".join(f"{x:.1f},{y:.1f}" for x, y in pts)
        lines.append(f"  {{ id = {lua_string(r['id'])}, zone = {lua_string(r['zone'])}, map = {int(r['zone_id'])}, "
                     f"prof = {lua_string(r['profession'])}, skill = {int(r.get('skill') or 0)}, "
                     f"mins = {float(r.get('loop_minutes') or 0):.1f}, nph = {int(r.get('nodes_per_hour') or 0)}, "
                     f"top = {lua_string(top)}, pts = {{ {flat} }} }},")
        count += 1
    lines.append("}")
    return "\n".join(lines) + "\n", count


def write_routes(source=SOURCE):
    try:
        data = json.loads(Path(source).read_text(encoding="utf-8"))
    except (OSError, ValueError) as err:
        print(f"Routes: could not read {source} ({err}); keeping the old Routes.lua.")
        return False
    text, count = to_lua(data)
    OUT.write_text(text, encoding="utf-8")
    print(f"Routes: wrote {OUT.name} with {count} routes ({len(text) // 1024} KB).")
    return True


if __name__ == "__main__":
    write_routes()
