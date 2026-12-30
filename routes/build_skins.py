"""
Where to skin: routes/skins.json (tools/skin_data.py) and what players' uploads add (site/found-skins.json, from the
hourly update) -> addon/MarginScanner/Skins.lua, the hunting grounds on Gathering's Skins pick. release.py runs it.

  python routes/build_skins.py

A ground is a place with many skinnable beasts close together and a loop round it. Which ones pay best is up to the
prices of the day, so the addon ranks them; this takes each zone's best places by about what things are worth, at most
GROUNDS of them, far apart.
"""
import json, math, re
from collections import Counter, defaultdict
from pathlib import Path

import build_routes as br

HERE = Path(__file__).resolve().parent
OUT = HERE.parent / "addon" / "MarginScanner" / "Skins.lua"
SITE = HERE.parent / "site" / "skins.json"      # the same grounds for the website
FOUND = HERE.parent / "site" / "found-skins.json"

RADIUS, APART = 380, 760        # yards: how far a ground reaches, and how far apart two of a zone's are
MIN_BEASTS, GROUNDS = 14, 3     # fewer beasts than that isn't worth a trip
LONGEST = 30                    # minutes: a crowded place gets a loop round its fullest stops, not an hour's worth
TOWNS = {1453, 1454, 1455, 1456, 1457, 1458, 1450}   # the cities and Moonglade
STOP, CLOSE_STOP = 70, 45       # beasts within that many yards are one stop; the smaller one for a tight place
# The same numbers as MarginLoop.lua: on foot, with a fight, the loot and the skinning for each beast. About 90 an hour,
# which is also what guides count with; the addon goes by your own pace once it has seen it.
SPEED, PATH, EACH, UP = 7.0, 1.3, 32.0, 0.8
FOUND_NEED = 20                 # players' skins of a beast nobody had data for, before it counts
FOUND_BETTER = 60               # and before they replace what's known of one
QUEST = 11512                   # Patch of Tainted Skin: only for a quest, nobody can sell it

FAMILY = {1: "Wolves", 2: "Cats", 3: "Spiders", 4: "Bears", 5: "Boars", 6: "Crocolisks", 7: "Carrion birds", 8: "Crabs", 9: "Gorillas", 11: "Raptors",
          12: "Tallstriders", 20: "Scorpids", 21: "Turtles", 24: "Bats", 25: "Hyenas", 26: "Owls", 27: "Wind serpents"}
# Forever's own and the old ones without a family: by what their name says.
WORDS = [("thunderhead", "Hippogryphs"), ("fey dragon", "Faerie dragons"), ("sprite dragon", "Faerie dragons"), ("blink dragon", "Faerie dragons"), ("dragonkin", "Dragonkin"),
         ("buck", "Stags"), ("lightning hide", "Thunder lizards"), ("owatanka", "Thunder lizards"), ("cliff stormer", "Thunder lizards"),
         ("frostsaber", "Frostsabers"), ("moonstalker", "Moonstalkers"), ("chimaer", "Chimaeras"), ("hippogryph", "Hippogryphs"), ("frayfeather", "Hippogryphs"),
         ("gryphon", "Gryphons"), ("whelp", "Whelps"), ("broodling", "Whelps"), ("hatchling", "Whelps"), ("dragonspawn", "Dragonspawn"), ("scalebane", "Dragonkin"), ("wyrmkin", "Dragonkin"),
         ("flamescale", "Dragonkin"), ("scalding", "Whelps"), ("firemane", "Dragonkin"), ("drake", "Drakes"), ("basilisk", "Basilisks"), ("crystalhide", "Basilisks"), ("gazer", "Basilisks"), ("petrifier", "Basilisks"),
         ("yeti", "Yetis"), ("rage scar", "Yetis"), ("feral scar", "Yetis"), ("kodo", "Kodos"), ("stag", "Stags"), ("deer", "Stags"), ("courser", "Stags"), ("dredge", "Dredges"), ("worm", "Worms"),
         ("darter", "Sprite darters"), ("thunder lizard", "Thunder lizards"), ("stormhide", "Thunder lizards"), ("stormsnout", "Thunder lizards"), ("diemetradon", "Diemetradons"), ("stomper", "Gorillas"), ("thunderer", "Gorillas"),
         ("pterrordax", "Pterrordax"), ("threshadon", "Threshadons"), ("ravasaur", "Ravasaurs"), ("hound", "Hounds"), ("felbeast", "Felbeasts"), ("helboar", "Boars"), ("goretusk", "Boars"), ("zhevra", "Zhevras"), ("giraffe", "Giraffes"),
         ("antelope", "Antelopes"), ("gazelle", "Gazelles"), ("bison", "Bison"), ("elk", "Elk"), ("rhino", "Rhinos"), ("silithid", "Silithids"), ("hive'", "Silithids"), ("coyote", "Coyotes"), ("chillwind", "Chimaeras"), ("pridewing", "Wyverns"), ("razorbeak", "Gryphons"), ("owlbeast", "Owlbeasts"),
         ("snake", "Snakes"), ("thresher", "Threshers")]


def what(name, family):
    """'Frostsaber Stalker' -> 'Frostsabers': what a row calls them."""
    low = name.lower()
    if low == "thunderhead":   # (the Barrens' lizard, not Azshara's hippogryphs)
        return "Thunder lizards"
    if "ram" in low.split():
        return "Rams"
    for word, says in WORDS:
        if word in low:
            return says
    if family in FAMILY:
        return FAMILY[family]
    last = name.split()[-1]
    return last if last.endswith("s") else last[:-1] + "ies" if last.endswith("y") else last + "s"


def skill(level):
    """The Skinning it takes: nothing up to level 10, ten a level up to 20, then five times the level."""
    return 1 if level <= 10 else (level - 10) * 10 if level <= 20 else level * 5


def load():
    """skins.json with players' finds in it: {beast: {...}}, {zone: [(beast, x, y)]}"""
    d = json.loads((HERE / "skins.json").read_text(encoding="utf-8"))
    beasts = {int(k): dict(zip(("name", "low", "high", "family", "back", "seen", "skin", "own"), v)) for k, v in d["beasts"].items()}
    places = {int(z): [tuple(p) for p in l] for z, l in d["places"].items()}
    try:
        found = json.loads(FOUND.read_text(encoding="utf-8"))
    except (OSError, ValueError):
        found = {}
    if not isinstance(found, dict):
        found = {}
    leather = {i for b in beasts.values() for i in b["skin"]}
    for k, f in (found.get("beasts") or {}).items():
        e, n = int(k), f["n"]
        if f.get("players", 0) < 2:   # (as the Upload page says: a value counts once two players agree on it)
            continue
        # (what's known to come from skins, or comes often: not somebody's odd quest item)
        got = {i: round(q / n, 3) for i, q in f["items"].items() if q / n >= (0.004 if i in leather else 0.15)}
        if e in beasts:
            if n >= FOUND_BETTER and n > beasts[e]["seen"]:
                beasts[e]["skin"], beasts[e]["seen"] = got, n
        elif n >= FOUND_NEED and k in d["new"]:
            name, low, high, family = d["new"][k]
            low, high = f.get("low") or low, f.get("high") or high
            if high:
                beasts[e] = {"name": name, "low": low or high, "high": high, "family": family, "back": 300, "seen": n, "skin": got, "own": []}
    for zone, x, y, e in found.get("spots") or []:
        if e in beasts:
            places.setdefault(zone, []).append((e, x, y))
    worth = {int(i): c for i, c in d["worth"].items()}
    for b in beasts.values():
        b["skin"] = {i: q for i, q in b["skin"].items() if int(i) != QUEST}
        b["worth"] = sum(q * worth.get(int(i), 0) for i, q in b["skin"].items()) + sum(q * max(v, worth.get(i, 0)) for i, q, v in b["own"])
    return beasts, places


def stops_of(pts, reach):
    left, out = list(pts), []
    while left:
        def near(c):
            return [p for p in left if (p[0] - c[0]) ** 2 + (p[1] - c[1]) ** 2 <= reach * reach]
        best = max(left, key=lambda c: (len(near(c)), -c[0], -c[1]))
        group = near(best)
        left = [p for p in left if p not in group]
        out.append((sum(p[0] for p in group) / len(group), sum(p[1] for p in group) / len(group), Counter(p[2] for p in group)))
    return out


def rate(yards, up, back):
    secs = yards * PATH / SPEED + up * EACH
    return secs / 60, up * min(1, secs / back) / secs * 3600


def grounds():
    beasts, places = load()
    grid = br.load("zone_grid.json")
    br.pick_swap(grid, br.load("node_spawns.json")["spawns"])
    zm = br.ZoneMap(grid)
    out = []
    for zone, spots in sorted(places.items()):
        if zone in TOWNS or zone not in zm.zones:
            continue
        pts = [(*zm.yards(zone, x, y), e) for e, x, y in spots if e in beasts]
        wide, high = zm.yards(zone, 100, 100)
        cells = defaultdict(list)
        for p in pts:
            cells[int(p[0] // RADIUS), int(p[1] // RADIUS)].append(p)
        found = []
        for cx, cy, _ in pts:
            gx, gy = int(cx // RADIUS), int(cy // RADIUS)
            near = [p for i in (-1, 0, 1) for j in (-1, 0, 1) for p in cells.get((gx + i, gy + j), []) if (p[0] - cx) ** 2 + (p[1] - cy) ** 2 <= RADIUS * RADIUS]
            # its fullest kind of beasts, within ten levels of each other: a level 25 bear isn't on the way of a 40
            if len(near) >= MIN_BEASTS:
                top = Counter(beasts[p[2]]["high"] for p in near).most_common(1)[0][0]
                near = [p for p in near if abs(beasts[p[2]]["high"] - top) <= 5]
            if len(near) >= MIN_BEASTS:
                n = len(near)   # (about how far round: the real loop comes after)
                per_hour = rate(0.75 * math.sqrt(math.pi * RADIUS * RADIUS * n / 4), n * UP, sum(beasts[p[2]]["back"] for p in near) / n)[1]
                found.append((round(per_hour * sum(beasts[p[2]]["worth"] for p in near) / n), n, cx, cy, near))
        found.sort(key=lambda f: (-f[0], -f[1], f[2], f[3]))   # best gold an hour first, by about today's prices
        kept = []
        for f in found:
            if len(kept) < GROUNDS and all(math.dist(f[2:4], k[2:4]) >= APART for k in kept):
                kept.append(f)
        for *_, near in kept:
            stops = stops_of(near, STOP)
            if len(stops) < 5:
                stops = stops_of(near, CLOSE_STOP)
            while True:
                if len(stops) < 3:
                    break
                order = br.tour([(s[0], s[1]) for s in stops])
                left = {(s[0], s[1]): s for s in stops}
                stops = [left[p] if p in left else stops[p] for p in order]
                yards = sum(math.dist(stops[i][:2], stops[(i + 1) % len(stops)][:2]) for i in range(len(stops)))
                kinds = Counter()
                for s in stops:
                    kinds.update(s[2])
                up = kinds.total() * UP
                back = sum(beasts[e]["back"] * n for e, n in kinds.items()) / kinds.total()
                mins, per_hour = rate(yards, up, back)
                if mins <= LONGEST or len(stops) <= 5:
                    break
                stops.remove(min(stops, key=lambda s: (s[2].total(), s[0], s[1])))
            if len(stops) < 3:
                continue
            main = [e for e, n in kinds.most_common() if n >= max(2, 0.12 * kinds.total())] or [kinds.most_common(1)[0][0]]
            says = Counter()
            for e, n in kinds.items():
                says[what(beasts[e]["name"], beasts[e]["family"])] += n
            words = [w for w, n in says.most_common(2) if n >= 0.25 * kinds.total()]
            out.append({"zone": zone, "name": zm.zones[zone]["name"], "what": " and ".join([words[0], *(w.lower() for w in words[1:])]),
                        "low": min(beasts[e]["low"] for e in main), "high": max(beasts[e]["high"] for e in main), "skill": most(kinds, beasts),
                        "stops": [(100 * s[0] / wide, 100 * s[1] / high, s[2]) for s in stops], "minutes": round(mins, 1), "per_hour": round(per_hour),
                        "back": round(back), "spots": sorted({(round(100 * p[0] / wide, 1), round(100 * p[1] / high, 1)) for p in near}), "kinds": kinds})
    # Named by where it is (1428-s6034: around 60, 34), never by its rank: the website's are made each hour and the addon's
    # with each release, so "the second best of the zone" could be another place in each. The addon takes the nearest one
    # when a place moved a little since (MarginRoute's byId).
    for g in out:
        xs, ys = zip(*g["spots"])
        g["id"] = f"{g['zone']}-s{min(99, round(sum(xs) / len(xs))):02d}{min(99, round(sum(ys) / len(ys))):02d}"
    return out, beasts


def most(kinds, beasts, part=0.85):
    """The skill that takes nearly all of a ground's beasts."""
    have = 0
    for e in sorted(kinds, key=lambda e: beasts[e]["high"]):
        have += kinds[e]
        if have >= part * kinds.total():
            return skill(beasts[e]["high"])


def tell_apart(out):
    """Two or three grounds of a zone with the same beasts: which is which ("Turtles (north)")."""
    same = {}
    for g in out:
        same.setdefault((g["zone"], g["what"]), []).append(g)
    for group in same.values():
        if len(group) < 2:
            continue
        at = {g["id"]: [sum(p[i] for p in g["spots"]) / len(g["spots"]) for i in (0, 1)] for g in group}
        axis = max((0, 1), key=lambda i: max(p[i] for p in at.values()) - min(p[i] for p in at.values()))
        names = (("west", "middle", "east"), ("north", "middle", "south"))[axis]
        for g, name in zip(sorted(group, key=lambda g: at[g["id"]][axis]), names if len(group) == 3 else names[::2]):
            g["where"] = name


def lua(out, beasts):
    q = lambda t: '"' + str(t).replace("\\", "\\\\").replace('"', '\\"') + '"'
    num = lambda v: re.sub(r"\.?0+$", "", f"{v:.3f}") if v else "0"
    used = sorted({e for g in out for e in g["kinds"]})
    index = {e: 1000 + i + 1 for i, e in enumerate(used)}   # (BASE in MarginSkins.lua: beasts are numbered above the herbs and veins)
    lines = ["-- Margin Tools hunting grounds: where to skin, made by Margin (margintools.app) from CMaNGOS classic-db (GPL-3.0), what players",
             "-- skinned and data from Efficient Games (https://efficient.games), licensed under CC BY 4.0, changed. Do not edit: each release",
             "-- replaces it (routes/build_skins.py). MarginSkins.lua puts them with the other routes.",
             "-- beasts: { creature, name, low, high, \"item:one skin gives\", \"item:it drops itself:vendor price\" }",
             "-- grounds: st = the stops in loop order, x,y then a letter (which of ks: 1000 + its place in beasts) and the beasts there, in",
             "-- hundredths; fm, fn = minutes a loop and beasts an hour; back = seconds until they're back; sp = where they stand.",
             "MarginSkinData = {", "beasts = {"]
    for e in used:
        b = beasts[e]
        lines.append(f'{{ {e}, {q(b["name"])}, {b["low"]}, {b["high"]}, {q(",".join(f"{i}:{num(v)}" for i, v in b["skin"].items()))}, '
                     f'{q(",".join(f"{i}:{num(v)}:{s}" for i, v, s in b["own"]))} }},')
    lines += ["},", "grounds = {"]
    for g in out:
        ks = [e for e, _ in sorted(g["kinds"].items(), key=lambda t: (-t[1], t[0]))]
        assert len(ks) <= 26, g["id"]
        st = ";".join(f"{x:.1f},{y:.1f}" + "".join(f"{chr(97 + ks.index(e))}{round(n * UP * 100)}" for e, n in sorted(k.items(), key=lambda t: ks.index(t[0]))) for x, y, k in g["stops"])
        sp = ";".join(f"{x:.1f},{y:.1f}" for x, y in g["spots"])
        lines.append(f'{{ id = {q(g["id"])}, map = {g["zone"]}, zone = {q(g["name"])}, what = {q(g["what"])}, ' + (f'where = "{g["where"]}", ' if g.get("where") else "") + f'low = {g["low"]}, high = {g["high"]}, skill = {g["skill"]}, back = {g["back"]}, '
                     f'fm = {g["minutes"]}, fn = {g["per_hour"]}, ks = "{",".join(str(index[e]) for e in ks)}", st = "{st}", sp = "{sp}" }},')
    return "\n".join([*lines, "} }", ""])


def site(out, beasts):
    """The same grounds for margintools.app (site/skins.json), as routes: Gathering's Skins pick."""
    used = sorted({e for g in out for e in g["kinds"]})
    rows = []
    for g in out:
        ks = [e for e, _ in sorted(g["kinds"].items(), key=lambda t: (-t[1], t[0]))]
        total = g["kinds"].total()
        rows.append({"id": g["id"], "zone": g["name"], "zone_id": g["zone"], "profession": "Skinning", "what": g["what"], **({"where": g["where"]} if g.get("where") else {}),
                     "low": g["low"], "high": g["high"], "skill": g["skill"], "loop_minutes": g["minutes"], "nodes_per_hour": g["per_hour"],
                     "waypoints": [[round(x, 1), round(y, 1)] for x, y, _ in g["stops"]], "stands": [[round(x, 1), round(y, 1)] for x, y in g["spots"]],
                     "beasts": [[e, round(g["kinds"][e] / total, 3)] for e in ks]})
    return {"beasts": {str(e): {"skin": {str(i): q for i, q in beasts[e]["skin"].items()}, "own": [list(o) for o in beasts[e]["own"]]} for e in used}, "grounds": rows}


def hauls():
    """How many of each item the busiest ground gives in an hour: {item: how many}. More than sells in a day can't all go
    at the auction house's price (update_data.py's addon_skin_sold)."""
    out, beasts = grounds()
    most_of = {}
    for g in out:
        total, here = g["kinds"].total(), Counter()
        for e, n in g["kinds"].items():
            for i, q in beasts[e]["skin"].items():
                here[int(i)] += q * n / total
            for i, q, _v in beasts[e]["own"]:
                here[int(i)] += q * n / total
        for i, q in here.items():
            most_of[i] = max(most_of.get(i, 0), q * g["per_hour"])
    return most_of


def write_site(path=None):
    """site/skins.json, each hour with the newest uploads (update_data.py) and when the site is published. Keeps the one
    there is when something is wrong."""
    path = Path(path or SITE)
    try:
        out, beasts = grounds()
        if len(out) < 40:
            raise ValueError(f"only {len(out)} grounds")
        tell_apart(out)
        text = json.dumps(site(out, beasts), separators=(",", ":"), ensure_ascii=False)
    except Exception as err:   # (never stops the update)
        print(f"Skins: could not build the website's hunting grounds ({err}); keeping the old {path.name}.")
        return False
    path.write_text(text, encoding="utf-8", newline="\n")
    print(f"Skins: wrote {path.name} with {len(out)} grounds ({len(text) // 1024} KB).")
    return True


def learn():
    """What players skinned since: the site's found-skins.json, from the hourly update."""
    import time
    import urllib.request
    try:
        site = json.loads((HERE.parent / "config.json").read_text(encoding="utf-8")).get("site_url")
    except (OSError, ValueError):
        site = None
    try:
        request = urllib.request.Request(f"{(site or 'https://margintools.app').rstrip('/')}/{FOUND.name}?t={int(time.time())}", headers={"User-Agent": "margin-release"})
        with urllib.request.urlopen(request, timeout=30) as response:
            body = response.read()
        json.loads(body)
        FOUND.write_bytes(body)
    except Exception as err:   # what's in the repo still applies
        print(f"Skins: no {FOUND.name} ({err}).")


def write(fresh=False):
    """For release.py (fresh: with the newest uploads): keeps the Skins.lua there is when something is wrong."""
    if fresh:
        learn()
    try:
        out, beasts = grounds()
        if len(out) < 40:
            raise ValueError(f"only {len(out)} grounds")
        tell_apart(out)
        text = lua(out, beasts)
    except Exception as err:   # (never stops a release)
        print(f"Skins: could not build the hunting grounds ({err}); keeping the old Skins.lua.")
        return False
    OUT.write_text(text, encoding="utf-8", newline="\n")
    print(f"Skins: wrote {OUT.name} with {len(out)} grounds in {len({g['zone'] for g in out})} zones ({len(text) // 1024} KB).")
    return True


if __name__ == "__main__":
    import sys
    write_site()
    if "site" in sys.argv[1:]:   # (deploy-site.yml: the website only)
        sys.exit()
    write()
    for g in sorted(grounds()[0], key=lambda g: (-g["high"], g["name"])):
        print(f"{g['id']:9} {g['name']:22} {g['what']:34} {g['low']}-{g['high']} skill {g['skill']:3} {len(g['stops']):2} stops {g['minutes']:5} min {g['per_hour']:3}/h {g['kinds'].total()} beasts")
