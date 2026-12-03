"""
Disenchant or sell: what green, blue and purple gear disenchants into, and what that's worth at each auction house.

The outcomes follow WoW Classic's disenchanting rules (by quality, item level and armor or weapon). Forever's
enchanting is reported to be mostly unchanged; the page marks the odds as Vanilla's until players' recorded
disenchants (Margin Tools) confirm them.

Writes site/disenchant.json:
  bands  : [[[material id, chance, min, max], ...], ...]   outcome lists, shared by many items
  mats   : {material id: [name, quality]}
  items  : {item id: [name, quality, item level, band, vendor copper, enchanting skill, "a"rmor / "w"eapon]}
  houses : {"ruleset:house": {"mats": {id: copper each}, "ah": {item id: copper each}, "cheap": [[item id, copper each,
           listings at that price or below], ...]}}
The page works out each item's expected value from bands and mats, so the file stays small.
"""

# Materials (Classic item ids).
STRANGE, SOUL, VISION, DREAM, ILLUSION = 10940, 11083, 11137, 11176, 16204
LME, GME, LAE, GAE, LMYE, GMYE, LNE, GNE, LEE, GEE = 10938, 10939, 10998, 11082, 11134, 11135, 11174, 11175, 16202, 16203
SGLIM, LGLIM, SGLOW, LGLOW, SRAD, LRAD, SBRIL, LBRIL, NEXUS = 10978, 11084, 11138, 11139, 11177, 11178, 14343, 14344, 20725

MATS = {
    STRANGE: ["Strange Dust", 1], SOUL: ["Soul Dust", 1], VISION: ["Vision Dust", 1], DREAM: ["Dream Dust", 1],
    ILLUSION: ["Illusion Dust", 1],
    LME: ["Lesser Magic Essence", 2], GME: ["Greater Magic Essence", 2], LAE: ["Lesser Astral Essence", 2],
    GAE: ["Greater Astral Essence", 2], LMYE: ["Lesser Mystic Essence", 2], GMYE: ["Greater Mystic Essence", 2],
    LNE: ["Lesser Nether Essence", 2], GNE: ["Greater Nether Essence", 2], LEE: ["Lesser Eternal Essence", 2],
    GEE: ["Greater Eternal Essence", 2],
    SGLIM: ["Small Glimmering Shard", 3], LGLIM: ["Large Glimmering Shard", 3], SGLOW: ["Small Glowing Shard", 3],
    LGLOW: ["Large Glowing Shard", 3], SRAD: ["Small Radiant Shard", 3], LRAD: ["Large Radiant Shard", 3],
    SBRIL: ["Small Brilliant Shard", 3], LBRIL: ["Large Brilliant Shard", 3], NEXUS: ["Nexus Crystal", 4],
}

# Green (uncommon) items: (highest item level, dust (id, min, max), essence (id, min, max), shard id or None).
GREEN = [
    (15, (STRANGE, 1, 2), (LME, 1, 2), None),
    (20, (STRANGE, 2, 3), (GME, 1, 2), SGLIM),
    (25, (STRANGE, 4, 6), (LAE, 1, 2), SGLIM),
    (30, (SOUL, 1, 2), (GAE, 1, 2), LGLIM),
    (35, (SOUL, 2, 5), (LMYE, 1, 2), SGLOW),
    (40, (VISION, 1, 2), (GMYE, 1, 2), LGLOW),
    (45, (VISION, 2, 5), (LNE, 1, 2), SRAD),
    (50, (DREAM, 1, 2), (GNE, 1, 2), LRAD),
    (55, (DREAM, 2, 5), (LEE, 1, 2), SBRIL),
    (60, (ILLUSION, 1, 2), (GEE, 1, 2), LBRIL),
    (65, (ILLUSION, 2, 5), (GEE, 2, 3), LBRIL),
]
# Blue (rare) items: one shard (a small chance of a Nexus Crystal from level 56).
BLUE = [(25, SGLIM), (30, LGLIM), (35, SGLOW), (40, LGLOW), (45, SRAD), (50, LRAD), (55, SBRIL), (65, LBRIL)]
# Purple (epic) items.
EPIC = [(45, [[SRAD, 1, 2, 4]]), (50, [[LRAD, 1, 2, 4]]), (55, [[SBRIL, 1, 2, 4]]), (60, [[NEXUS, 1, 1, 1]]),
        (80, [[NEXUS, 1, 1, 2]])]

# Enchanting skill needed, by item level.
SKILL = [(20, 1), (25, 25), (30, 50), (35, 75), (40, 100), (45, 125), (50, 150), (55, 175), (60, 200), (999, 225)]

NOT_DISENCHANTABLE_SLOTS = {"INVTYPE_BODY", "INVTYPE_TABARD", "INVTYPE_BAG", "INVTYPE_QUIVER", "INVTYPE_AMMO",
                            "INVTYPE_NON_EQUIP", "INVTYPE_NON_EQUIP_IGNORE", ""}


def outcomes(quality, level, weapon):
    """[[material id, chance, min, max], ...] for an item, or None if it can't be disenchanted (or is out of range)."""
    if quality == 2:
        if level < 5:
            return None
        for top, dust, ess, shard in GREEN:
            if level <= top:
                shard_chance = 0.05 if shard else 0
                if weapon:
                    dust_chance, ess_chance = 0.20, 0.75 if shard else 0.80
                else:
                    dust_chance, ess_chance = (0.75, 0.20) if shard else (0.80, 0.20)
                out = [[dust[0], dust_chance, dust[1], dust[2]], [ess[0], ess_chance, ess[1], ess[2]]]
                if shard:
                    out.append([shard, shard_chance, 1, 1])
                return out
        return None
    if quality == 3:
        if level < 11:
            return None
        for top, shard in BLUE:
            if level <= top:
                if level >= 56:
                    return [[shard, 0.995, 1, 1], [NEXUS, 0.005, 1, 1]]
                return [[shard, 1, 1, 1]]
        return None
    if quality == 4:
        if level < 40:
            return None
        for top, out in EPIC:
            if level <= top:
                return out
    return None


def skill_for(level):
    for top, skill in SKILL:
        if level <= top:
            return skill
    return 225


def build(game_items, listings, snapshot, house_cut, min_profit=2000, per_house=75):
    """game_items: {id (str): [vendor, quality, item level, class, subclass, slot, name]} (the addon's scans).
    listings: {"ruleset:house": [(auction id, item id, quantity, buyout, version), ...]}.
    snapshot(rows) -> {item id: (market price each, listings)}.  house_cut(key) -> auction house cut."""
    bands, band_index, items = [], {}, {}
    for sid, row in game_items.items():
        try:
            vendor, quality, level, cls, _sub, slot, name = row[:7]
        except ValueError:
            continue
        if cls not in (2, 4) or slot in NOT_DISENCHANTABLE_SLOTS or not level:
            continue
        out = outcomes(quality, level, cls == 2)
        if not out:
            continue
        key = repr(out)
        if key not in band_index:
            band_index[key] = len(bands)
            bands.append(out)
        items[sid] = [name, quality, level, band_index[key], int(vendor or 0), skill_for(level), "w" if cls == 2 else "a"]

    houses, cheap_total = {}, 0
    for key, rows in listings.items():
        snap = snapshot(rows)
        mats = {str(m): int(round(snap[m][0])) for m in MATS if m in snap}
        ah = {str(i): int(round(snap[i][0])) for i in snap if str(i) in items}
        cut = house_cut(key)
        # Expected value of each item's disenchant at this house, after the auction cut on the materials.
        ev_cache = {}

        def ev(sid):
            if sid not in ev_cache:
                total, known = 0.0, True
                for mat, chance, lo, hi in bands[items[sid][3]]:
                    price = mats.get(str(mat))
                    if price is None:
                        known = False
                        continue
                    total += chance * (lo + hi) / 2 * price
                ev_cache[sid] = (total * (1 - cut), known)
            return ev_cache[sid]

        best = {}
        for _aid, item_id, quantity, buyout, *_ in rows:
            sid = str(item_id)
            if sid not in items:
                continue
            each = buyout / max(quantity, 1)
            value, known = ev(sid)
            if not known or value - each < min_profit:
                continue
            b = best.setdefault(sid, [each, 0])
            b[0] = min(b[0], each)
            b[1] += 1
        cheap = sorted(([int(sid), int(round(b[0])), b[1]] for sid, b in best.items()),
                       key=lambda r: -(ev(str(r[0]))[0] - r[1]))[:per_house]
        cheap_total += len(cheap)
        houses[key] = {"mats": mats, "ah": ah, "cheap": cheap}
    return {"bands": bands, "mats": {str(k): v for k, v in MATS.items()}, "items": items, "houses": houses}, cheap_total
