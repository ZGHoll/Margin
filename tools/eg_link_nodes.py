"""
Herb and ore spots WoW: Forever players opened or walked up to, from EG Link's open data (github.com/JIVESCORP/
eg-link-output-wowf, CC BY 4.0, by Efficient Games) -> routes/seen_spots.json, and the IDs of Forever's nodes ->
routes/node_entries.json. Aggregated by EG Link before it's published: nothing about any player.
(12/22/2026, Zach: as accurate as possible before uploads.)

  python tools/eg_link_nodes.py [folder]     folder: keeps the downloads (default: a temporary one)
then: python routes/build_routes.py, and the tests.
"""
import json, re, sys, tempfile, time, urllib.request
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "routes"))
import build_routes as br

REPO = "JIVESCORP/eg-link-output-wowf"
SAME_ZONE = {2665: 2521}      # Zephras Isle's second map


def get(url, tries=3):
    for n in range(tries):
        try:
            with urllib.request.urlopen(urllib.request.Request(url, headers={"User-Agent": "margin-routes"}), timeout=90) as r:
                return r.read()
        except OSError:
            if n == tries - 1:
                raise
            time.sleep(3)


def download(folder):
    commit = json.loads(get(f"https://api.github.com/repos/{REPO}/commits/HEAD"))
    sha = commit["sha"]
    tree = json.loads(get(f"https://api.github.com/repos/{REPO}/git/trees/{sha}?recursive=1"))
    if tree.get("truncated"):
        raise SystemExit("The file list came back cut short.")
    paths = [t["path"] for t in tree["tree"] if re.search(r"^data/wowf/[^/]+/(npcs|loot|object_details\.enUS)\.json$", t["path"])]

    def one(path):
        out = folder / path.replace("data/wowf/", "").replace("/", "_")
        out.write_bytes(get(f"https://raw.githubusercontent.com/{REPO}/{sha}/{path}"))
        return out
    with ThreadPoolExecutor(6) as pool:
        return sha, commit["commit"]["committer"]["date"][:10], sorted(pool.map(one, paths))


def sections(data):
    yield data
    for v in data.values():
        if isinstance(v, dict):
            yield v


def read(files):
    """{object id: name}, {object id: [(position, opened)]}"""
    names, spots = {}, {}
    for f in files:
        data = json.loads(f.read_text(encoding="utf-8"))
        if f.name.endswith("object_details.enUS.json"):
            for sect in sections(data):
                names.update({k: o["name"] for k, o in sect.items() if k.isdigit() and isinstance(o, dict) and o.get("name")})
        elif f.name.endswith("npcs.json"):
            for k, o in (data.get("approached") or {}).items():
                if o.get("name"):
                    names.setdefault(k, o["name"])
                spots.setdefault(k, []).extend((p, False) for p in o.get("positions") or [])
        else:
            for sect in sections(data):
                for k, o in sect.items():
                    m = re.match(r"object:(\d+)\|spell:", k)
                    if m and isinstance(o, dict):
                        spots.setdefault(m[1], []).extend((p, True) for p in o.get("positions") or [])
    return names, spots


def main(folder):
    sha, date, files = download(folder)
    names, seen = read(files)
    nodes = {k for k in br.load("nodes.json") if not k.startswith("_")}
    grid = br.load("zone_grid.json")
    br.pick_swap(grid, br.load("node_spawns.json")["spawns"])
    zm = br.ZoneMap(grid)
    groups, outside = {}, 0
    for k, positions in seen.items():
        name = names.get(k)
        if name not in nodes:
            continue
        for p, opened in positions:
            if p.get("mapX") is None:
                continue
            zone, x, y = SAME_ZONE.get(p["uiMap"], p["uiMap"]), p["mapX"] * 100, p["mapY"] * 100
            if zone not in zm.zones:           # read on the continent's map
                zone = zm.zone_of(p["instance"], p["worldX"], p["worldY"])
                if not zone:
                    outside += 1
                    continue
                x, y = zm.zone_pct(zone, p["worldX"], p["worldY"])
            groups.setdefault((zone, name), []).append((not opened, x, y))
    # The same spot in several builds or by several players: one. Opened ones first, they're the exact ones.
    spots = []
    for (zone, name), rows in groups.items():
        kept = br.Near()
        for _walked, x, y in sorted(rows):
            at = zm.yards(zone, x, y)
            if not kept.within(at, br.FOUND_SAME):
                kept.add(at)
                spots.append([zone, round(x, 1), round(y, 1), name])
    (ROOT / "routes" / "seen_spots.json").write_text(json.dumps({
        "_about": "Herbs and ore players saw on WoW: Forever [zone, map x, map y, node]. Data from Efficient Games "
                  "(https://efficient.games), licensed under CC BY 4.0 (https://creativecommons.org/licenses/by/4.0/); "
                  "changed: only herbs and ore, spots closer than 12 yards merged. Made by tools/eg_link_nodes.py.",
        "commit": sha, "date": date, "spots": sorted(spots)}, separators=(",", ":")) + "\n", encoding="utf-8")
    path = ROOT / "routes" / "node_entries.json"
    ids = json.loads(path.read_text(encoding="utf-8"))
    before = len(ids["entries"])
    ids["_about"] = ("Game object IDs of herb and ore nodes (VMaNGOS world database, GPL-2.0-or-later; Forever's own from Efficient Games, "
                     "https://efficient.games, CC BY 4.0): lets Margin Tools recognise the node the game soft-targets.")
    ids["entries"].update({k: n for k, n in names.items() if n in nodes})
    ids["entries"] = dict(sorted(ids["entries"].items(), key=lambda kv: int(kv[0])))
    path.write_text(json.dumps(ids, indent=0, ensure_ascii=False) + "\n", encoding="utf-8")
    print(f"{len(spots)} spots in {len({s[0] for s in spots})} zones ({outside} outside the maps); node IDs: {before} -> {len(ids['entries'])}; data to {date}")


if __name__ == "__main__":
    if len(sys.argv) > 1:
        Path(sys.argv[1]).mkdir(parents=True, exist_ok=True)
        main(Path(sys.argv[1]))
    else:
        with tempfile.TemporaryDirectory() as tmp:
            main(Path(tmp))
