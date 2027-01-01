# Third-party notices

`data/skill_requirements.json` (skill requirements and where-to-get-it information for recipes) is derived from the WoW Forever data in **LibProfessionDB** (https://www.curseforge.com/wow/addons/libprofessiondb), version 1.10.1, by Pimptasty. It is used under the MIT licence below.


Per LibProfessionDB, its recipe source data (trainers, vendors, quests, containers, drops and NPC names) is compiled from the TrinityCore and AzerothCore world databases, and Forever's own vendor data was captured in game with TOGTools by the library's author. It is borrowed from Vanilla where Forever has none, and Margin marks those entries with a ?.

```
MIT License

Copyright (c) 2026 Pimptasty

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```

## QuestieDB (NPC zone names)

The zone names shown next to trainers and vendors (for example "Stormwind City") come from the
NPC data in [QuestieDB](https://github.com/Questie/QuestieDB), the database behind the
[Questie](https://github.com/Questie/Questie) addon. Only the zone name for about 350 NPCs was
used, looked up once and stored in `npc_zones.json`. The Questie team describes this data's
licensing as unsettled and welcomes copying under GPLv3 terms; credit goes to the Questie
contributors. If you maintain that data and want it removed, please open an issue and it will be taken out.

Creature names and zones for "Drops from" entries come from the same sources above (LibProfessionDB names, QuestieDB zones).

## Wowhead (links only)

NPC names in "Where to get it" link to the matching page in Wowhead's WoW Forever database (wowhead.com/forever). Margin only links to those pages; it does not copy or fetch any Wowhead content. Margin is not affiliated with or endorsed by Wowhead.

## Efficient Games / EG Link (herb and ore spots, beasts and what they gave, seen by players; what trainers ask, which items exist; what bosses give in Real Quick)

Since 22 Dec 2026 `routes/seen_spots.json` and the object numbers added to `routes/node_entries.json` contain data from
[Efficient Games](https://efficient.games) ([eg-link-output-wowf](https://github.com/JIVESCORP/eg-link-output-wowf)), licensed under
[CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). Changed: only herbs and ore, turned into zone map positions, spots close
together merged (`tools/eg_link_nodes.py`). The routes on the site and in Margin Tools use them.
Since 29 Dec 2026 `routes/skins.json` too (`tools/skin_data.py`): only skinnable beasts, what a skin of each gave on average, and where
Forever's new ones stand. `addon/MarginScanner/Skins.lua` (where to skin) is made from it.

Since 31 Dec 2026 `data/recipe_fixes.json` has the skill trainers ask for a craft and which crafted items don't exist, from the same data.
Changed: only where our own recipe data was wrong or unconfirmed (`tools/recipe_check.py`).

Since 01 Jan 2027 how many Undermine Reals each boss gives in `addon/MarginReals/Data.lua` comes from the same data (kills players recorded).
Changed: only the bosses, their fight numbers and the usual number of Reals.

## Everloot (herb and ore spots picked by players)

Since 22 Dec 2026 `routes/everloot_spots.json` contains data from [Everloot](https://everloot.app), licensed under
[CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/); that file is under the same license. Changed: only herbs and ore,
spots close together merged, nothing about any player (`tools/everloot_nodes.py`). The routes on the site and in Margin Tools use them.

## ForeverCore (herb and ore spots from captures of the Forever servers)

Since 22 Dec 2026 `routes/captured_spots.json` is derived from the world data of [ForeverCore](https://github.com/Karrz1/ForeverCore) and,
through it, the Azeroth project ([Sakhwoow/WoWForever](https://github.com/Sakhwoow/WoWForever)), both built on
[TrinityCore](https://github.com/TrinityCore/TrinityCore) and licensed under the GNU GPL v2.0 or (at your option) any later version, used
here under the GPL v3.0. Changed: only herbs and ore, from the files made from packet captures, turned into zone map positions, spots
close together merged (`tools/forever_captures.py`). The routes on the site and in Margin Tools use them.

## VMaNGOS world database (herb and ore spawn points for Farm routes)

Since 3 Dec 2026, `routes/node_spawns.json` (where herb and ore nodes can appear, and how often a spot has a node)
is derived from the gameobject and pool tables of the [VMaNGOS](https://github.com/vmangos/core) world database
(release `db_latest`), licensed under the GNU GPL v2.0 or (at your option) any later version, used here under
the GPL v3.0. It replaced CMaNGOS classic-db for spawn points because classic-db has almost no Thorium veins.
The routes on the site and in Margin Tools are built from it, so they are shared under the GPL v3.0. Credit goes
to the VMaNGOS contributors (and the MaNGOS, Nostalrius and Elysium projects before them).
`tools/vmangos_spawns.py` and the "VMaNGOS spawn data" workflow extract it.
Since 22 Dec 2026 `data/vendor_stock.json` (what vendors always stock, item ids and prices) comes from its vendor and item tables too.

## CMaNGOS classic-db (dungeon loot; formerly spawn points)

Until 3 Dec 2026 the spawn points came from [CMaNGOS classic-db](https://github.com/cmangos/classic-db)
(`ClassicDB_1_12_1_z2815`, GNU GPL v3.0, `routes/extract_spawns.py`). Credit goes to the CMaNGOS contributors.
World of Warcraft names and game data belong to Blizzard Entertainment. The zone map used to sort spawn points
into zones was recorded in WoW Forever with Margin Tools (`/margin mapdump`).

`dungeons/dungeon_loot.json` (what each dungeon's mobs and chests drop, with drop chances and looted gold) is
derived from the same CMaNGOS classic-db (creature, loot and item tables) under the GPL v3.0.
So are the beasts in `routes/skins.json` (where they stand, their levels, what they drop and what skinning them gives).

## Cinzel font (Margin Tools title font)

`addon/MarginScanner/Fonts/Cinzel-Margin.ttf` is a trimmed copy (letters, digits and a few symbols) of Cinzel Bold,
Copyright 2020 The Cinzel Project Authors (https://github.com/NDISCOVER/Cinzel), licensed under the SIL Open Font
License 1.1. The licence is included next to it as `Fonts/OFL.txt`.


## Disenchant odds
The disenchant outcomes in `disenchant.py` follow WoW Classic's published disenchanting rules (game facts, as documented by the community), until Margin Tools players' recorded disenchants confirm or correct them for Forever.
