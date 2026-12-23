"""
Works out where each zone's mountains are, from the zone maps (site/art) and the spawn points, and writes
routes/ridges.json for routes/build_routes.py. Run by hand when a map or the spawn data changes (needs Pillow, numpy):

  python tools/ridge_maps.py [folder]     # folder: also draw the zones with their ridges there, to check by eye

A ridge is a wide area the map draws with strong light and dark strokes, with no herb or vein growing near it: nodes
only grow where you can walk, so ground near one counts as open however rough it's drawn. The maps are paintings, so
this is a strong hint, not proof: a ridge makes a leg cost more, it never forbids it.
"""
import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "routes"))
import build_routes as br

SIZE = (467, 308)
COLS, ROWS = 116, 77       # cells of the grid written out
STROKES = 7.5              # how strong the strokes have to be; by eye for maps drawn stronger or weaker
BY_EYE = {"Silithus": 11, "Tanaris": 13, "The Barrens": 13, "Badlands": 9, "Thousand Needles": 99, "Westfall": 12,
          "Dustwallow Marsh": 13, "Durotar": 10, "Dun Morogh": 12, "Winterspring": 11, "Blasted Lands": 9,
          "Swamp of Sorrows": 10, "Silverpine Forest": 9, "Darkshore": 9}


# Lakes and sea that routes used to cut across, outlined by eye on the zone maps (map percent). The painted water is too
# close in colour to the ground to find by itself. Counted like a ridge; ground near a herb or vein stays open.
WATER = {
    "Azshara": [(51, 37), (57, 32), (70, 35), (74, 44), (70, 52), (70, 69), (64, 77), (55, 70), (49, 59), (49, 48)],
    "Feralas": [(34, 39), (43, 51), (44, 70), (40, 97), (33, 97), (33, 62)],
    "Loch Modan": [(41, 13), (52, 13), (62, 39), (62, 58), (54, 70), (45, 66), (41, 42)],
    "Redridge Mountains": [(28, 44), (35, 43), (49, 54), (55, 57), (51, 69), (35, 70), (28, 63)],
    "Zephras Isle": [(45, 41), (51, 39), (57, 43), (58, 50), (55, 56), (53, 53), (50, 49), (46, 50), (42, 51), (43, 46)],
    "Tirisfal Glades": [(66, 38), (72, 36), (73, 48), (70, 54), (66, 50)],
}

# Heights with herbs or veins on top, outlined by eye: nodes there would mark the whole height as open ground, and a
# loop ran straight over it. Closed whatever grows there (reaching those nodes is a climb, not a stop on a loop).
HILLS = {
    # the range north and west of Jintha'Alor; the city itself is walked into from the east (Zach, 12/22/2026)
    "The Hinterlands": [(51.0, 56.0), (53.5, 54.5), (58.0, 53.8), (62.5, 55.0), (65.0, 59.0), (64.5, 64.5), (59.5, 66.0), (57.5, 70.0), (57.5, 81.0), (54.0, 77.0), (52.0, 70.0)],
}


def blur(a, k):
    return np.asarray(Image.fromarray(np.clip(a, 0, 255).astype("uint8")).filter(ImageFilter.BoxBlur(k)), float)


def grow(mask, n):
    """Grown (n > 0) or shrunk (n < 0) by 2 pixels, n times."""
    im = Image.fromarray((mask * 255).astype("uint8"))
    for _ in range(abs(n)):
        im = im.filter(ImageFilter.MaxFilter(5) if n > 0 else ImageFilter.MinFilter(5))
    return np.asarray(im) > 0


def circles(spots, radius):
    im = Image.new("L", SIZE, 0)
    draw = ImageDraw.Draw(im)
    for x, y in spots:
        x, y = x * SIZE[0] / 100, y * SIZE[1] / 100
        draw.ellipse((x - radius, y - radius, x + radius, y + radius), fill=255)
    return np.asarray(im) > 0


def ridges(im, spots, name):
    g = np.asarray(im.convert("L"), float)
    strokes = np.sqrt(blur((blur(g, 1) - blur(g, 4)) ** 2 / 3, 6) * 3) > BY_EYE.get(name, STROKES)
    wide = grow(grow(grow(grow(strokes, 2), -2), -4), 4)      # small gaps closed, then only wide areas kept
    if name in WATER:
        im = Image.new("L", SIZE, 0)
        ImageDraw.Draw(im).polygon([(x * SIZE[0] / 100, y * SIZE[1] / 100) for x, y in WATER[name]], fill=255)
        wide = wide | (np.asarray(im) > 0)
    ridge = grow(grow(wide & ~circles(spots, 9), -1), 1)
    if name in HILLS:
        im = Image.new("L", SIZE, 0)
        ImageDraw.Draw(im).polygon([(x * SIZE[0] / 100, y * SIZE[1] / 100) for x, y in HILLS[name]], fill=255)
        ridge = ridge | (np.asarray(im) > 0)
    return ridge, ~circles(spots, 30)                          # and ground far from any node: nobody knows


def main(folder=None):
    grid, data = br.load("zone_grid.json"), br.load("node_spawns.json")
    br.pick_swap(grid, data["spawns"])
    zm = br.ZoneMap(grid)
    spots = {}
    for m, x, y, *_ in data["spawns"]:
        z = zm.zone_of(m, x, y)
        if z:
            spots.setdefault(z, []).append(zm.zone_pct(z, x, y))
    for z, x, y, _node in br.forever_spots():      # and what's known of Forever itself: the new zones have only these
        spots.setdefault(z, []).append((x, y))
    art = json.loads((ROOT / "site" / "art" / "dungeons.json").read_text(encoding="utf-8"))["zones"]
    out = {}
    for z, info in sorted(zm.zones.items()):
        if info["name"] not in art or z not in spots:
            continue
        im = Image.open(ROOT / "site" / "art" / art[info["name"]]).convert("RGB").resize(SIZE, Image.LANCZOS)
        ridge, far = ridges(im, spots[z], info["name"])
        cells = []
        for mask in (ridge, far):
            small = Image.fromarray((mask * 255).astype("uint8")).resize((COLS, ROWS), Image.BOX)
            cells.append(np.asarray(small) > 127)
        # one hex digit per two cells: 0 open, 1 ridge, 2 far from any node (a ridge wins)
        code = np.where(cells[0], 1, np.where(cells[1], 2, 0))
        out[str(z)] = ["".join(f"{row[i] * 4 + row[i + 1]:x}" for i in range(0, COLS, 2)) for row in code]
        if folder:
            red = Image.composite(Image.new("RGB", SIZE, (255, 40, 40)), im, Image.fromarray((ridge * 95).astype("uint8")))
            red.save(Path(folder) / f"{z}-{info['name']}.jpg".replace(" ", "-"))
    (ROOT / "routes" / "ridges.json").write_text(json.dumps({"_note": "From tools/ridge_maps.py. Rows top to bottom; each hex digit is two cells: 0 open, 1 ridge, 2 far from any node.",
                                                             "cols": COLS, "rows": ROWS, "zones": out}, separators=(",", ":")), encoding="utf-8")
    print(f"Ridges for {len(out)} zones written to routes/ridges.json.")


if __name__ == "__main__":
    main(*sys.argv[1:2])
