-- Margin Tools dungeon tracker: opens when you enter a dungeon or raid and shows the run as it happens: a timer
-- that stops when the last boss dies (with your best clear time), bosses killed, and gold earned, which is the raw gold you looted plus what your looted items are worth (the
-- auction house price at your house after its cut, or what a vendor pays for greys and anything with no price).
-- It reads the run MarginGold already records for the site's Dungeons section; nothing extra is saved.
-- Click the title for the compact view. /margin tracker on|off (or Settings) stops it opening by itself.

local ns = select(2, ...)   -- Margin Tools' own table: what the files share, so none of it is global
local MR = {}
ns.MarginRun = MR

local S = ns.MarginUI.S
-- Forever has only C_Item.GetItemInfo (the old global is gone); older clients only the global.
local function GetInfo(id)
  local f = (C_Item and C_Item.GetItemInfo) or GetItemInfo
  if f then return f(id) end
end
local MAX_ITEMS = 4
local W = 248

local function gdb() return ns.MarginGold and ns.MarginGold.db and ns.MarginGold.db() end
local function run() local d = gdb() return d and d.run end
local function coins(c) return ns.MarginGold.coins(math.floor((c or 0) + 0.5), true) end
local function on() local d = gdb() return d and d.runTracker ~= false and (not ns.MarginUI.on or ns.MarginUI.on("dungeons")) end
MR.on = on
local function say(t) DEFAULT_CHAT_FRAME:AddMessage(S.gold .. "Margin Tools|r: " .. t) end

-- Seconds inside so far (time outside between visits doesn't count).
function MR.secs(r)
  r = r or run()
  if not r then return 0 end
  return (r.secs or 0) + (r.inAt and (time() - r.inAt) or 0)
end

-- ---------------------------------------------------------------- wings (8 Dec)
-- One instance, separate runs: Dire Maul East / West / North, Blackrock Spire Lower / Upper, Stratholme Live /
-- Undead. The first boss you kill tells which wing you're in; from then on the tracker shows that wing's bosses,
-- its own clear (at its last boss) and its own best time. Before the first kill it's just the instance's name.
-- (The site splits uploaded runs the same way, by bosses.)
local WINGS = {
  ["Dire Maul"] = {
    { "Dire Maul: East", { "Zevrim Thornhoof", "Hydrospawn", "Lethtendris", "Alzzin the Wildshaper" }, extra = { "Pusillin", "Isalien" },
      places = { "warpwood quarter", "shrine of eldretharr" } },
    { "Dire Maul: West", { "Tendris Warpwood", "Illyanna Ravenoak", "Magister Kalendris", "Immol'thar", "Prince Tortheldrin" },
      extra = { "Lord Hel'nurath", "Tsu'zee" }, places = { "capital gardens", "court of the highborne", "prison of immol'thar" } },
    { "Dire Maul: North", { "Guard Mol'dar", "Stomper Kreeg", "Guard Fengus", "Guard Slip'kik", "Captain Kromcrush", "King Gordok" },
      ends = "King Gordok", extra = { "Cho'Rush the Observer" },   -- (a tribute run leaves the guards standing)
      places = { "gordok commons", "halls of destruction" } },
  },
  ["Blackrock Spire"] = {
    { "Blackrock Spire: Lower", { "Highlord Omokk", "Shadow Hunter Vosh'gajin", "War Master Voone", "Mother Smolderweb",
      "Quartermaster Zigris", "Halycon", "Overlord Wyrmthalak" }, ends = "Overlord Wyrmthalak",
      extra = { "Gizrul the Slavener", "Urok Doomhowl", "Bannok Grimaxe", "Ghok Bashguud", "Spirestone Butcher",
        "Crystal Fang", "Spirestone Battle Lord", "Spirestone Lord Magus" },
      places = { "hordemar city", "tazz'alaor", "skitterweb tunnels", "mok'doom", "the storehouse", "halycon's lair",
        "chamber of battle", "spire throne" } },
    { "Blackrock Spire: Upper", { "Pyroguard Emberseer", "Solakar Flamewreath", "Goraluk Anvilcrack", "Warchief Rend Blackhand",
      "The Beast", "General Drakkisath" }, ends = "General Drakkisath", extra = { "Jed Runewatcher", "Gyth", "Lord Valthalak" },
      places = { "dragonspire hall", "hall of binding", "the rookery", "hall of blackhand", "blackrock stadium", "the furnace",
        "drakkisath's" } },
  },
  ["Stratholme"] = {
    { "Stratholme: Live", { "The Unforgiven", "Timmy the Cruel", "Malor the Zealous", "Cannon Master Willey", "Archivist Galford",
      "Balnazzar" }, ends = "Balnazzar", extra = { "Hearthsinger Forresten", "Skul", "Postmaster Malown" },
      places = { "king's square", "market row", "crusaders' square", "festival lane", "scarlet bastion", "hall of lights",
        "the hoard" } },
    { "Stratholme: Undead", { "Magistrate Barthilas", "Nerub'enkan", "Baroness Anastari", "Maleki the Pallid", "Ramstein the Gorger",
      "Baron Rivendare" }, ends = "Baron Rivendare", extra = { "Stonespine", "Black Guard Swordsmith" },
      places = { "elders' square", "the gauntlet", "slaughter square", "the slaughter house", "fras siabi" } },
  },
}
-- The same bosses (and rares) by creature id, which doesn't depend on the game's language or a boss's exact
-- spelling: seeing one (target, mouseover, nameplate) says which wing you're in, before any kill.
local WING_NPCS = {
  ["Dire Maul: East"] = { 11490, 13280, 14327, 11492, 14354, 16097 },
  ["Dire Maul: West"] = { 11489, 11488, 11487, 11496, 11486, 14506, 11467 },
  ["Dire Maul: North"] = { 14326, 14322, 14321, 14323, 14325, 11501, 14324 },
  ["Blackrock Spire: Lower"] = { 9196, 9236, 9237, 10596, 10584, 9736, 10220, 10268, 9568, 9596, 9718, 9219, 10376, 9218, 9217 },
  ["Blackrock Spire: Upper"] = { 9816, 10264, 10899, 10429, 10339, 10430, 10363, 10509, 16042 },
  ["Stratholme: Live"] = { 10516, 10808, 11032, 10997, 10811, 10813, 10558, 10393, 11143 },
  ["Stratholme: Undead"] = { 10435, 10437, 10436, 10438, 10439, 10440, 10809, 11121 },
}
-- The same three by the game's instance map id, whatever language the client shows their names in.
local WING_IDS = { [429] = "Dire Maul", [229] = "Blackrock Spire", [329] = "Stratholme" }
local function wingsFor(r)
  if not r then return nil end
  return (r.i and WINGS[r.i]) or (r.id and WINGS[WING_IDS[r.id] or ""]) or nil
end
MR.wingsFor = wingsFor
local NPC_WING = {}
for wing, ids in pairs(WING_NPCS) do for _, id in ipairs(ids) do NPC_WING[id] = wing end end
MR.NPC_WING = NPC_WING

local function wingOf(r)
  local wings = wingsFor(r)
  if not (wings and r.b and #r.b > 0) then return nil end
  local best, bestN
  for _, w in ipairs(wings) do
    local set = {}
    for _, n in ipairs(w[2]) do set[n] = true end
    for _, n in ipairs(w.extra or {}) do set[n] = true end
    local n = 0
    for _, k in ipairs(r.b) do if set[k] then n = n + 1 end end
    if n > 0 and (not bestN or n > bestN) then best, bestN = w, n end
  end
  return best
end
-- Before a boss (8 Dec): where you're standing. A map you've had a boss kill on is remembered (d.wingMaps:
-- inner map -> wing), so the next run there knows its wing as you walk in; else the area's name ("Warpwood
-- Quarter" is East). Bosses killed always win over this.
local function here()
  local mapID = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
  local names = {}
  if mapID and C_Map.GetMapInfo then
    local info = C_Map.GetMapInfo(mapID)
    if info and info.name then names[#names + 1] = info.name end
  end
  if GetSubZoneText then names[#names + 1] = GetSubZoneText() end
  if GetMinimapZoneText then names[#names + 1] = GetMinimapZoneText() end
  return mapID, names
end
-- The wings not cleared yet in this copy of the dungeon (r.past: the ones that are, { name = true }).
function MR.wingsLeft(r, also)
  local wings = wingsFor(r)
  if not wings or not (r.past or also) then return wings end
  local left = {}
  for _, w in ipairs(wings) do if not (r.past and r.past[w[1]]) and w[1] ~= also then left[#left + 1] = w end end
  return left
end
local function wingHere(r)
  local wings = MR.wingsLeft(r)
  if not wings then return nil end
  if r.past and #wings == 1 then r.wby = "left" return wings[1] end   -- the others are done: it's this one
  -- a boss or rare of one wing seen alive (by creature id): the strongest sign before a kill
  if r.wn then for _, w in ipairs(wings) do if w[1] == r.wn then r.wby = "npc" return w end end end
  -- where you stand only counts inside (a run finished after you've left keeps its last guess, r.wg)
  if not (IsInInstance and select(1, IsInInstance())) then return nil end
  local mapID, names = here()
  local d = gdb()
  local learned = d and type(d.wingMaps) == "table" and mapID and d.wingMaps[mapID]
  if type(learned) == "string" then for _, w in ipairs(wings) do if w[1] == learned then r.wby = "map" return w end end end
  for _, name in ipairs(names) do
    local low = type(name) == "string" and name:lower() or ""
    if low ~= "" then
      for _, w in ipairs(wings) do
        for _, p in ipairs(w.places or {}) do if low:find(p, 1, true) then r.wby = "place" return w end end
      end
    end
  end
  return nil
end
local bossWing = wingOf
wingOf = function(r)
  local w = bossWing(r)
  if w then
    -- learn: this inner map belongs to that wing
    local mapID = here()
    local d = gdb()
    local inside = IsInInstance and select(1, IsInInstance())
    if d and mapID and inside then
      d.wingMaps = type(d.wingMaps) == "table" and d.wingMaps or {}
      -- a map where bosses of two wings have died is shared (one map for the whole dungeon): never trusted again
      local had = d.wingMaps[mapID]
      if had == nil then d.wingMaps[mapID] = w[1]
      elseif had ~= w[1] then d.wingMaps[mapID] = false end
    end
    return w
  end
  local g = wingHere(r)
  if g and r then r.wg = g[1] end   -- (a guess: kept so the name stays after you walk on)
  if not g and r and r.wg then
    for _, x in ipairs(wingsFor(r) or {}) do if x[1] == r.wg then g = x end end
  end
  return g
end
MR.wingOf = wingOf
-- The name a run goes by: its wing once known ("Blackrock Spire: Upper"), else the instance ("Blackrock Spire").
function MR.name(r)
  if not r then return "Dungeon" end
  if r.w then return r.w end
  if bossWing(r) then r.w = bossWing(r)[1] r.wby = "boss" return r.w end   -- a boss said so: kept
  -- a saved run (not the one you're in): never guessed from where you stand now; its last guess, if any
  if r ~= run() then return r.wg or r.i or "Dungeon" end
  local w = wingOf(r)                                       -- where you are: shown, not kept yet
  if w then return w[1] end
  return r.i or "Dungeon"
end
-- A dungeon with wings and no boss killed yet: the bosses (and total) aren't known until the first kill.
function MR.hasWings(r) return wingsFor(r) ~= nil end
-- The wing the bosses killed say (nothing else, no side effects): MarginGold splits a run on it.
function MR.bossWing(r) local w = bossWing(r) return w and w[1] or nil end

-- Several wings in one visit (12/22/2026, Zach): each wing's clock may start when you say so, but never after you
-- began clearing it. Where each fight starts is noted by the area's name (three fights, so one stray pull or a wrong turn
-- doesn't count), and a wing's clock goes back to its first one. Not in "fras siabi": Live runs pass the shop.
function MR.fight()
  local r = run()
  if r and r.inAt then r.hit = true end   -- (nothing fought yet: starting over is still a full run)
  local wings = r and r.inAt and wingsFor(r)
  if not wings then return end
  if r.clear then r.after = true end
  local _, names = here()
  for _, name in ipairs(names) do
    local low = type(name) == "string" and not (issecretvalue and issecretvalue(name)) and name:lower() or ""
    for _, w in ipairs(low ~= "" and wings or {}) do
      for _, p in ipairs(w.places or {}) do
        if p ~= "fras siabi" and low:find(p, 1, true) then
          r.fought = r.fought or {}
          local f = r.fought[w[1]] or { at = time(), n = 0 }
          f.n = f.n + 1
          r.fought[w[1]] = f
          return
        end
      end
    end
  end
end
function MR.fair(r, wing)
  local f = r and wing and r.fought and r.fought[wing]
  if not (f and f.n >= 3 and r.start and f.at < r.start) then return end
  local early = r.start - f.at
  r.start, r.secs = f.at, (r.secs or 0) + early
  local pin = f.at + ((GetServerTime and GetServerTime() or time()) - time())
  if r.pin and pin < r.pin then r.pin = pin end
end

-- The run's timer. Runs from when you enter until the last boss dies, then stops: that's your clear time, and the
-- fastest one for each dungeon is kept (per character, by dungeon name). Time spent outside doesn't count.
local function bestFor(r)
  local d = gdb()
  return d and type(d.runBest) == "table" and r and r.i and d.runBest[MR.name(r)] or nil
end
MR.best = bestFor
-- A dungeon without wings is cleared when its final boss dies (12/20/2026, Zach): the game's own boss list counts
-- every optional boss and rare (about 20 in Blackrock Depths), so "every boss" was a clear nobody made. By the
-- instance's map id, so the game's language doesn't matter for which dungeon it is. Ragefire Chasm has no one
-- final boss: all four. A dungeon not listed keeps every boss of the game's list.
local FINAL = {
  [389] = { "Oggleflint", "Taragaman the Hungerer", "Jergosh the Invoker", "Bazzalan" },   -- Ragefire Chasm
  [36] = { "Edwin VanCleef" },                -- The Deadmines
  [43] = { "Mutanus the Devourer" },          -- Wailing Caverns
  [33] = { "Archmage Arugal" },               -- Shadowfang Keep
  [48] = { "Aku'mai" },                       -- Blackfathom Deeps
  [34] = { "Bazil Thredd" },                  -- The Stockade
  [90] = { "Mekgineer Thermaplugg" },         -- Gnomeregan
  [47] = { "Charlga Razorflank" },            -- Razorfen Kraul
  [129] = { "Amnennar the Coldbringer" },     -- Razorfen Downs
  [70] = { "Archaedas" },                     -- Uldaman
  [209] = { "Chief Ukorz Sandscalp" },        -- Zul'Farrak
  [349] = { "Princess Theradras" },           -- Maraudon
  [109] = { "Shade of Eranikus" },            -- Sunken Temple
  [230] = { "Emperor Dagran Thaurissan" },    -- Blackrock Depths
  [289] = { "Darkmaster Gandling" },          -- Scholomance
}
MR.FINAL = FINAL
local function finalDown(r)
  local need = r and r.id and FINAL[tonumber(r.id)]
  if not need then return false end
  local killed = {}
  for _, n in ipairs(r.b or {}) do killed[n] = true end
  for _, n in ipairs(need) do if not killed[n] then return false end end
  return true
end
function MR.checkClear(r, dead, total)
  r = r or run()
  if not r or r.clear then return end
  -- a wing ends at its last boss (Dire Maul North at King Gordok, even with the guards left standing)
  local w = wingOf(r)
  local ended = not MR.hasWings(r) and finalDown(r)
  if not ended and (not total or total == 0) then return end
  if w and w.ends then for _, n in ipairs(r.b or {}) do if n == w.ends then ended = true end end end
  if not ended and dead < total then return end
  r.clear = MR.secs(r)
  r.clearAt = time()   -- the boards' value is the loot up to 5 minutes from now (MR.changed)
  if ns.MarginGold and ns.MarginGold.runValue then r.cv = ns.MarginGold.runValue(r) end
  if ns.MarginParty then pcall(ns.MarginParty.clear, r) end   -- the party's clock stops too
  local d = gdb()
  if d and r.i and not r.re then   -- (started over partway: no full run, no best time)
    local key = MR.name(r)
    d.runBest = type(d.runBest) == "table" and d.runBest or {}
    local old = d.runBest[key]
    if not old or r.clear < old then d.runBest[key] = r.clear r.newBest = true r.oldBest = old end
  end
end
-- "23:41" while running, the clear time once the last boss is down.
function MR.timeText(r)
  r = r or run()
  if not r then return "" end
  if r.clear then return S.gold .. ns.MarginGold.clock(r.clear) .. "|r" end
  return ns.MarginGold.clock(MR.secs(r))
end

-- " · best 28:10" (or " · new best" once you've beaten it)
function MR.bestText(r)
  r = r or run()
  if not r then return "" end
  if r.newBest and r.oldBest then return "|cff6bd978 new best|r" end
  local b = bestFor(r)
  if r.newBest or not b then return "" end
  return S.grey .. "  best " .. ns.MarginGold.clock(b) .. "|r"
end

-- What the run is worth: raw gold, items (with each item's worth), the total.
function MR.worth(r)
  r = r or run()
  local items, itemsTotal, greys, greyQty = {}, 0, 0, 0
  for id, q in pairs((r and r.items) or {}) do
    local each, how = ns.MarginGold.valueOf(id)
    local _, _, quality = GetInfo(id)
    local v = (each or 0) * q
    itemsTotal = itemsTotal + v
    if quality == 0 then greys, greyQty = greys + v, greyQty + q
    else items[#items + 1] = { id = id, qty = q, value = v, vendor = how == "vendor" } end
  end
  table.sort(items, function(a, b) return a.value > b.value end)
  local money = (r and r.money) or 0
  return { money = money, items = items, itemsTotal = itemsTotal, greys = greys, greyQty = greyQty, total = money + itemsTotal }
end

-- ---------------------------------------------------------------- rares (12/29/2026, Zach)
-- Bosses that are only there on some runs. They sit under the others with the game's silver dragon, never count toward
-- "4 of 6", and say "here" once you've seen one. By creature id, from an open creature database's spawn lists: only the
-- ones that can be missing. The game marks a few more rare that always stand there (VanCleef, Timmy, Zigris); those
-- are ordinary bosses here. By the instance's map id, or the wing's name.
local RARES = {
  [36] = { { 3586, "Miner Johnson" } },                                              -- The Deadmines
  [43] = { { 5912, "Deviate Faerie Dragon" } },                                      -- Wailing Caverns
  [33] = { { 3872, "Deathsworn Captain" } },                                         -- Shadowfang Keep
  [34] = { { 1720, "Bruegal Ironknuckle" } },                                        -- The Stockade
  [90] = { { 6228, "Dark Iron Ambassador" } },                                       -- Gnomeregan
  [47] = { { 4425, "Blind Hunter" }, { 4842, "Earthcaller Halmgar" } },              -- Razorfen Kraul
  [129] = { { 7354, "Ragglesnout" } },                                               -- Razorfen Downs
  -- Scarlet Monastery's Graveyard: at most one of the three, and the other wings have none. So only once seen.
  [189] = { { 6489, "Ironspine" }, { 6490, "Azshir the Sleepless" }, { 6488, "Fallen Champion" }, seen = true },
  [209] = { { 10081, "Dustwraith" }, { 10080, "Sandarr Dunereaver" }, { 10082, "Zerillis" } },   -- Zul'Farrak
  [349] = { { 12237, "Meshlok the Harvester" } },                                    -- Maraudon
  [230] = { { 8923, "Panzor the Invincible" } },                                     -- Blackrock Depths
  ["Blackrock Spire: Lower"] = { { 9596, "Bannok Grimaxe" }, { 10376, "Crystal Fang" }, { 9718, "Ghok Bashguud" },
    { 9218, "Spirestone Battle Lord" }, { 9219, "Spirestone Butcher" }, { 9217, "Spirestone Lord Magus" } },
  ["Blackrock Spire: Upper"] = { { 10509, "Jed Runewatcher" } },
  ["Stratholme: Live"] = { { 10558, "Hearthsinger Forresten" }, { 10393, "Skul" } },
  ["Stratholme: Undead"] = { { 10809, "Stonespine" } },
  ["Dire Maul: West"] = { { 11467, "Tsu'zee" } },
}
MR.RARES = RARES
local RARE_AT = {}   -- creature id -> where it belongs
for at, list in pairs(RARES) do for _, x in ipairs(list) do RARE_AT[x[1]] = at end end
local function rareHere(r, npc)
  local at = r and npc and RARE_AT[npc]
  if not at then return false end
  if type(at) == "number" then return tonumber(r.id) == at end
  for _, w in ipairs(wingsFor(r) or {}) do if w[1] == at then return true end end
  return false
end
-- Inside a dungeon the game hides who a creature is (its number and its name come back secret: 12/29/2026, Zach stood in
-- front of Stonespine and it never said "here"). What it does say is the rare mark, the level, whether it has mana and
-- whether it's dead. That's enough for most: here is each one's level (and mana), and the ordinary ones that carry the
-- same mark there. Where two could be it, the row shows the name the game gives: it can be shown, only not read.
local TELL = {
  [3586] = { 19 }, [5912] = { 20 }, [3872] = { 25 }, [1720] = { 26 }, [6228] = { 33, true }, [4425] = { 32 }, [4842] = { 32, true },
  [7354] = { 40, true }, [6489] = { 33 }, [6490] = { 33, true }, [6488] = { 33 }, [10081] = { 45 }, [10080] = { 45 }, [10082] = { 45 },
  [12237] = { 48 }, [8923] = { 57 }, [9596] = { 59 }, [10376] = { 60 }, [9718] = { 59 }, [9218] = { 58 }, [9219] = { 57 },
  [9217] = { 58, true }, [10509] = { 59 }, [10558] = { 57 }, [10393] = { 58, true }, [10809] = { 60 }, [11467] = { 59 },
}
local ORDINARY = {
  [36] = { { 21 } },                                                -- Edwin VanCleef
  [47] = { { 29 }, { 30 } },                                        -- Razorfen Spearhide
  [230] = { { 51 }, { 52, true }, { 55 }, { 56, true } },           -- Lord Roccor, Loregrain, Verek, Stilgiss
  ["Blackrock Spire: Lower"] = { { 59 } },                          -- Quartermaster Zigris
  ["Stratholme: Live"] = { { 58 } },                                -- Timmy the Cruel
}
local function hidden(v) return issecretvalue ~= nil and issecretvalue(v) and true or false end
local function ask(fn, unit)   -- what the game says about a unit, or nil when it won't
  if not fn then return nil end
  local ok, v = pcall(fn, unit)
  if not ok or hidden(v) then return nil end
  return v
end
local function rareSet(r)
  local w = MR.hasWings(r) and MR.wingOf(r)
  local at = r and (w and w[1] or not MR.hasWings(r) and tonumber(r.id)) or false
  return RARES[at], at
end
local rages = false   -- something here had another power than mana: so mana says something
local NAMES = setmetatable({}, { __mode = "k" })   -- an unsure one -> its name as the game gives it: only shown, never kept
-- The rares a unit could be: their ids, or nil when it isn't one (or could be an ordinary boss).
local function couldBe(r, unit)
  if not ask(UnitExists, unit) then return nil end
  local power = ask(UnitPowerType, unit)
  if power and power ~= 0 then rages = true end
  local set, at = rareSet(r)
  local mark = set and ask(UnitClassification, unit)
  if mark ~= "rare" and mark ~= "rareelite" or ask(UnitPlayerControlled, unit) then return nil end
  local level, mana = ask(UnitLevel, unit), nil
  if type(level) ~= "number" or level < 1 then level = nil end   -- (a skull)
  if power and power ~= 0 then mana = false elseif power and rages then mana = true end
  local function fits(t) return (not level or t[1] == level) and (mana == nil or (t[2] or false) == mana) end
  local out = {}
  for _, x in ipairs(set) do if TELL[x[1]] and fits(TELL[x[1]]) then out[#out + 1] = x[1] end end
  for _, t in ipairs(ORDINARY[at] or {}) do if fits(t) then return nil end end
  if #out == 0 and not ORDINARY[at] then   -- (its level isn't what it was: it's still one of them)
    for _, x in ipairs(set) do out[#out + 1] = x[1] end
  end
  return #out > 0 and out or nil
end
-- One of several it could be: { k = which, dead }, at most as many as there are.
local function noteUnsure(r, ids, dead, unit)
  local key, n, alive = table.concat(ids, "+"), 0, nil
  r.ra = r.ra or {}
  for _, e in ipairs(r.ra) do if e.k == key then n = n + 1 if not e.dead then alive = e end end end
  local e = alive
  if dead then
    if alive then alive.dead = true elseif n > 0 then return end   -- (its corpse again)
  elseif alive and NAMES[alive] then return end
  if not e then
    if n >= #ids then return end
    e = { k = key, dead = dead or nil }
    r.ra[#r.ra + 1] = e
  end
  local ok, name = pcall(UnitName, unit)
  if ok and type(name) == "string" then NAMES[e] = { name } end   -- (in a table: a secret may not even be compared with nil)
  pcall(MR.changed)
end
-- Seen alive (its name as the game shows it, in the game's language) or dead: kept on the run until it ends.
local function noteRare(r, npc, dead, name)
  if not rareHere(r, npc) then return end
  if dead then
    if r.rk and r.rk[npc] then return end
    r.rk = r.rk or {}
    r.rk[npc] = true
  end
  r.rs = r.rs or {}
  if r.rs[npc] and not dead then return end
  r.rs[npc] = name or r.rs[npc] or true
  pcall(MR.changed)
end
-- Most of these have no entry in the game's own boss list, so no "boss killed" ever comes for them: the corpse tells.
-- Everything in the loot window came from something dead (several corpses at once when looting an area).
function MR.lootedFrom()
  local r = run()
  if not (r and r.inAt and GetLootSourceInfo and GetNumLootItems) then return end
  for slot = 1, GetNumLootItems() or 0 do
    local from = { GetLootSourceInfo(slot) }
    for i = 1, #from, 2 do
      local g = from[i]
      if type(g) == "string" and not (issecretvalue and issecretvalue(g)) then
        noteRare(r, tonumber(g:match("^Creature%-%d+%-%d+%-%d+%-%d+%-(%d+)")), true)
      end
    end
  end
end
-- A rare you've seen that isn't dead yet, as far as Margin knows.
local function rareOut(r)
  for npc in pairs(r and r.rs or {}) do if not (r.rk and r.rk[npc]) then return true end end
  for _, e in ipairs(r and r.ra or {}) do if not e.dead then return true end end
  return false
end
-- The rares of this run after its bosses: { name, killed, here, rare = true, extra = true (never counted) }. One the
-- game's own list had among the bosses moves here; how many of those there were comes back too.
local function withRares(r, list, whole)
  local set = rareSet(r)
  if not set then return list, 0 end
  local out, moved, down, unsure = {}, 0, {}, {}
  for _, e in ipairs(r.ra or {}) do for id in e.k:gmatch("%d+") do unsure[tonumber(id)] = true end end
  for _, b in ipairs(list) do
    local rare
    for _, x in ipairs(set) do if b.name == x[2] or (r.rs and b.name == r.rs[x[1]]) then rare = x[1] end end
    if not rare then out[#out + 1] = b
    else
      if b.killed then down[rare] = true end
      if whole and not b.extra then moved = moved + 1 end
    end
  end
  for _, x in ipairs(set) do
    local npc = x[1]
    local seen = r.rs and r.rs[npc]
    local dead = down[npc] or (r.rk and r.rk[npc]) or false
    if seen or dead or not set.seen and not unsure[npc] then
      out[#out + 1] = { name = type(seen) == "string" and seen or x[2], killed = dead, here = (seen and not dead) and true or false, rare = true, extra = true }
    end
  end
  for _, e in ipairs(r.ra or {}) do   -- (instead of the names it could be)
    out[#out + 1] = { name = "A rare", secret = NAMES[e], killed = e.dead or false, here = not e.dead, rare = true, extra = true }
  end
  return out, moved
end

-- The dungeon's bosses in order, each marked killed or not. From the game's dungeon journal where it has this one,
-- otherwise from your lockout (known after the first kill); failing both, just the bosses killed so far (total nil).
local function bossList(r)   -- list, total, whole (the game's own list, not just what died so far)
  local killed = {}
  for _, n in ipairs((r and r.b) or {}) do killed[n] = true end
  local list = {}
  -- a wing: its own bosses (plus any other boss you killed there), not the whole instance's
  if MR.hasWings(r) then
    local w = wingOf(r)
    if not w then
      for _, n in ipairs((r and r.b) or {}) do list[#list + 1] = { name = n, killed = true } end
      return list, nil
    end
    local seen = {}
    for _, n in ipairs(w[2]) do list[#list + 1] = { name = n, killed = killed[n] or false } seen[n] = true end
    for _, n in ipairs(r.b or {}) do if not seen[n] then list[#list + 1] = { name = n, killed = true, extra = true } end end
    return list, #w[2], true
  end
  if EJ_GetInstanceForMap and EJ_GetEncounterInfoByIndex and r and r.id then
    local ok, inst = pcall(EJ_GetInstanceForMap, r.id)
    if ok and inst and inst > 0 then
      for i = 1, 30 do
        local ok2, name = pcall(EJ_GetEncounterInfoByIndex, i, inst)
        if not (ok2 and name) then break end
        list[#list + 1] = { name = name, killed = killed[name] or false }
      end
    end
  end
  if #list == 0 and GetInstanceLockTimeRemaining and GetInstanceLockTimeRemainingEncounter then
    local ok, _, _, n = pcall(GetInstanceLockTimeRemaining)
    for i = 1, (ok and tonumber(n) or 0) do
      local name, _, dead = GetInstanceLockTimeRemainingEncounter(i)
      if name then list[#list + 1] = { name = name, killed = dead or killed[name] or false } end
    end
  end
  if #list == 0 then
    for _, n in ipairs((r and r.b) or {}) do list[#list + 1] = { name = n, killed = true } end
    return list, r and r.bt   -- the total seen earlier in the run, if any
  end
  return list, #list, true
end
function MR.bosses(r)
  r = r or run()
  local list, total, whole = bossList(r)
  if not r then return list, total end
  local out, moved = withRares(r, list, whole)
  if whole then total = total - moved r.bt = total end   -- bt: kept for the chat line after you've left
  return out, total
end

-- ---------------------------------------------------------------- the window
local win
local overSure   -- when "Start over" was first clicked
-- Its own size (drag the bottom-right corner), separate from the other Margin windows: 60% to 200%, starting at
-- the size the rest of Margin uses.
local MIN_SCALE, MAX_SCALE = 0.6, 2
function MR.scale()
  local d = gdb()
  local v = d and tonumber(d.runScale) or (ns.MarginGold.scale and ns.MarginGold.scale()) or 1
  return math.max(MIN_SCALE, math.min(MAX_SCALE, v))
end
function MR.setScale(f, v)
  local d = gdb()
  v = math.floor(math.max(MIN_SCALE, math.min(MAX_SCALE, v)) * 100 + 0.5) / 100
  if d then d.runScale = v end
  f:SetScale(v)
  return v
end
-- of: another window's own size instead of the tracker's: { get() -> its scale, set(f, scale) -> the one it got, done() } (Real Quick).
function MR.grip(f, of)
  local get, set = of and of.get or MR.scale, of and of.set or MR.setScale
  local g = CreateFrame("Button", nil, f)
  g:SetSize(14, 14)
  g:SetPoint("BOTTOMRIGHT", -2, 2)
  g:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
  g:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
  g:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
  local left, top
  g:SetScript("OnMouseDown", function()
    local eff = f:GetEffectiveScale()
    left, top = f:GetLeft() * eff, f:GetTop() * eff   -- the top-left corner stays put on screen
    g:SetScript("OnUpdate", function()
      local cx = GetCursorPosition()
      local parent = UIParent:GetEffectiveScale()
      local v = set(f, (cx - left) / f:GetWidth() / parent)
      f:ClearAllPoints()
      f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left / (v * parent), top / (v * parent))
    end)
  end)
  g:SetScript("OnMouseUp", function()
    g:SetScript("OnUpdate", nil)
    if of then of.done() return end
    local d = gdb()
    local point, _, rel, x, y = f:GetPoint()
    if d and point then
      d.pos = type(d.pos) == "table" and d.pos or {}
      d.pos.run = { point, rel, math.floor((x or 0) + 0.5), math.floor((y or 0) + 0.5) }
    end
  end)
  g:SetScript("OnEnter", function()
    GameTooltip:SetOwner(g, "ANCHOR_RIGHT")
    GameTooltip:SetText("Drag to resize")
    GameTooltip:AddLine(string.format("Size %d%%", math.floor(get() * 100 + 0.5)), ns.MarginUI.rgb("grey"))
    GameTooltip:Show()
  end)
  g:SetScript("OnLeave", function() GameTooltip:Hide() end)
  return g
end
local function fs(parent, size, template)
  local s = parent:CreateFontString(nil, "OVERLAY", template or "GameFontHighlightSmall")
  if size then local font, _, flags = s:GetFont() if font then s:SetFont(font, size, flags) end end
  s:SetJustifyH("LEFT")
  return s
end
-- A line of the tracker, in the windows' own letters.
local function words(f, size, right)
  if ns.MarginHub and ns.MarginHub.text then return ns.MarginHub.text(f, size, "white", right and "RIGHT" or nil) end
  local s = fs(f, size)
  s:SetWordWrap(false)
  if right then s:SetJustifyH("RIGHT") end
  return s
end
local function row(f) return { l = words(f, 12), v = words(f, 12, true) } end   -- (a long name ends in "..." before its price)

local function build()
  local f = CreateFrame("Frame", "MarginToolsRun", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
  f:SetSize(W, 120)
  f:SetPoint("RIGHT", -60, 120)
  f:SetFrameStrata("MEDIUM")
  if ns.MarginUI.overHome then ns.MarginUI.overHome(f, "MEDIUM") end
  f:SetClampedToScreen(true)
  f:SetScale(MR.scale())   -- its own size (before the saved position, which is in its own scale)
  ns.MarginUI.movable(f, "run")
  if f.SetBackdrop then
    f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
    f:SetBackdropColor(ns.MarginUI.rgb("navy", 1))
    f:SetBackdropBorderColor(ns.MarginUI.rgb("line", 1))
  end
  ns.MarginUI.round(f, 6)
  -- small/full switch beside the close button
  f.size = CreateFrame("Button", nil, f)
  f.size:SetSize(14, 14)
  f.size:SetPoint("TOPRIGHT", -26, -8)
  f.size.t = f.size:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  f.size.t:SetPoint("CENTER")
  f.size.t:SetTextColor(ns.MarginUI.rgb("gold"))
  f.size:SetScript("OnClick", function()
    local d = gdb()
    if d then d.runCompact = not d.runCompact or nil end
    MR.refresh()
  end)
  ns.MarginUI.press(f.size, f.size.t)
  ns.MarginUI.pad(f.size, 4)
  f.title = fs(f, 13, "GameFontNormal")
  if ns.MARGIN_TITLE_FONT then f.title:SetFont(ns.MARGIN_TITLE_FONT, 11, "") end
  f.title:SetPoint("TOPLEFT", 10, -8)
  -- the name runs right up to your best time (or the buttons): BLACKROCK DEPTHS fits whole
  f.title:SetJustifyH("LEFT")
  f.title:SetWordWrap(false)
  f.title:SetTextColor(ns.MarginUI.rgb("gold"))
  f.close = ns.MarginUI.close(f, function()
    local r = run()
    if r then r.hideTracker, r.hand = true, nil end   -- closed for this run; the next dungeon opens it again
    if ns.MarginFarm and ns.MarginFarm.close then ns.MarginFarm.close() end   -- (farming alone: for the whole session)
    f:Hide()
  end)
  -- the dungeon's own picture behind it all while you run, dark enough to read on (Zach, 01/01/2027); no lines on it
  f.scene, f.dusk, f.sceneFile, f.sceneTall, f.place = f:CreateTexture(nil, "BACKGROUND", nil, -5), f:CreateTexture(nil, "BACKGROUND", nil, -4), false, 0, false
  f.scene:SetVertexColor(0.55, 0.55, 0.55)
  for _, t in ipairs({ f.scene, f.dusk }) do
    t:SetPoint("TOPLEFT", 2, -2)   -- (clear of the window's round corners)
    t:SetPoint("TOPRIGHT", -2, -2)
    t:Hide()
  end
  ns.MarginUI.onTheme(function()
    local r, g, b = ns.MarginUI.rgb("navy")
    if f.dusk.SetGradient and CreateColor then
      f.dusk:SetColorTexture(1, 1, 1, 1)
      f.dusk:SetGradient("VERTICAL", CreateColor(r, g, b, 1), CreateColor(r, g, b, 0.38))
    else f.dusk:SetColorTexture(r, g, b, 0.75) end
  end)
  f.bossRows, f.itemRows = {}, {}
  f.bossLine = words(f, 12)   -- "4 of 6 bosses", the bar beside it
  f.bar = f:CreateTexture(nil, "ARTWORK")
  f.bar:SetHeight(3)
  f.fill = f:CreateTexture(nil, "OVERLAY")
  f.fill:SetHeight(3)
  f.fill:SetPoint("TOPLEFT", f.bar, "TOPLEFT")
  ns.MarginUI.onTheme(function() f.bar:SetColorTexture(ns.MarginUI.rgb("bar", 1)) f.fill:SetColorTexture(ns.MarginUI.rgb("gold", 1)) end)
  -- the clock at the top, your best time across from it; what you made under the loot, how much of it in items beside it (Zach,
  -- 01/01/2027: "gold below"). The small window has no loot: both numbers at the top.
  f.time, f.tot, f.items = words(f, 20), words(f, 20, true), words(f, 11)
  f.best = words(f, 11, true)
  f.cut = { ns.MarginUI.fadeLine(f), ns.MarginUI.fadeLine(f) }   -- bosses, loot and gold, set apart
  f.title:SetPoint("RIGHT", f.size, "LEFT", -6, 0)
  -- another addon's word about the whole run (MR.bands), on a band from side to side: green once there's nothing left to do
  f.band = f:CreateTexture(nil, "BORDER")
  f.band:SetHeight(24)
  f.band.l, f.band.v, f.band.done = words(f, 12), words(f, 12, true), nil
  -- a fresh run without leaving (12/22/2026): "Start Upper" once a wing is cleared, a small "Start over" before that
  f.next = ns.MarginAuction and ns.MarginAuction.goldButton and ns.MarginAuction.goldButton(f, "Start next wing", function() MR.next() end)
  if f.next then f.next:SetPoint("BOTTOMLEFT", 10, 9) f.next:Hide() end
  f.over = CreateFrame("Button", nil, f)
  f.over:SetHeight(16)
  f.over.t = words(f.over, 11)
  f.over.t:SetPoint("LEFT")
  f.over.t:SetTextColor(ns.MarginUI.rgb("gold"))
  f.over:SetScript("OnClick", function()
    if overSure and GetTime() - overSure < 5 then overSure = nil MR.next() return end   -- (it ends the run: two clicks)
    overSure = GetTime()
    MR.refresh()
    if C_Timer and C_Timer.After then C_Timer.After(5.1, function() if overSure and GetTime() - overSure >= 5 then overSure = nil MR.refresh() end end) end
  end)
  f.over:SetScript("OnEnter", function()
    GameTooltip:SetOwner(f.over, "ANCHOR_RIGHT")
    GameTooltip:SetText("Start over")
    local r0 = run()
    GameTooltip:AddLine((r0 and not (r0.hit or r0.b or r0.re)) and "Starts the clock again from now. Nothing has been fought yet, so it still counts as a full run."
      or "Saves this run and starts a new clock. The new run doesn't count for best times or the leaderboards, because part of the dungeon may be cleared already.", 1, 1, 1, true)
    GameTooltip:Show()
  end)
  f.over:SetScript("OnLeave", function() GameTooltip:Hide() end)
  ns.MarginUI.press(f.over, f.over.t)
  -- the clock ticks once a second, only while the window is shown
  local acc = 0
  f:SetScript("OnUpdate", function(_, dt)
    acc = acc + dt
    if acc < 1 then return end
    acc = 0
    if f.time:IsShown() then ns.MarginUI.setText(f.time, MR.timeText()) end
  end)
  f.grip = MR.grip(f)
  f.card = false
  f:Hide()
  return f
end

local EDGE, NAME_W = 11, 160   -- (from the window's side; the widest an item's name gets, its picture and how many with it)
local function place(r, y, l, v)
  r.l:ClearAllPoints() r.v:ClearAllPoints()
  r.v:SetPoint("TOPRIGHT", -EDGE, y)
  r.l:SetPoint("TOPLEFT", EDGE, y) r.l:SetPoint("RIGHT", r.v, "LEFT", -6, 0)
  r.l:SetText(l) r.v:SetText(v)
  r.l:Show() r.v:Show()
end
local function hideRow(r) r.l:Hide() r.v:Hide() if r.s then r.s:Hide() end if r.q then r.q:Hide() end end
local function at(t, right, y, s) t:ClearAllPoints() t:SetPoint(right and "TOPRIGHT" or "TOPLEFT", right and -EDGE or EDGE, y) ns.MarginUI.setText(t, s) t:Show() end
-- A name the game hides from addons, on a line of its own beside the row's mark: shown as it is, never read or measured.
local function secretName(r, name, grey)
  if not r.s then r.s = words(win, 12) end
  r.s:ClearAllPoints()
  r.s:SetPoint("TOPLEFT", r.l, "TOPLEFT")
  r.s:SetPoint("RIGHT", r.v, "LEFT", -6, 0)
  if grey then r.s:SetTextColor(ns.MarginUI.rgb("grey")) else r.s:SetTextColor(1, 1, 1) end
  pcall(r.s.SetText, r.s, name[1])
  r.s:Show()
end

local function itemIcon(id)
  local f = (C_Item and C_Item.GetItemIconByID) or GetItemIcon
  local icon = f and f(id)
  return icon and ("|T" .. icon .. ":13:13:0:0:64:64:5:59:5:59|t ") or ""
end
local function itemName(id)
  local name, _, quality = GetInfo(id)
  local hex = quality and ns.MarginUI.RARITY[quality] and ns.MarginUI.RARITY[quality].hex
  return (hex or S.text) .. (name or ("Item " .. id)) .. "|r"
end

-- The dungeon's own picture once it's cleared, with how it went, until you leave (Zach's pick, 12/29/2026). In place of the
-- clock and the bosses; the loot stays under it (the small window: just this).
local CARD_H = 104
local function card()
  if win.card then return win.card end
  local c = CreateFrame("Frame", nil, win)
  c:SetHeight(CARD_H)
  c:SetPoint("TOPLEFT", 1, -26)
  c:SetPoint("TOPRIGHT", -1, -26)
  c.art = c:CreateTexture(nil, "BACKGROUND", nil, 2)
  c.art:SetAllPoints()
  c.art:SetVertexColor(0.62, 0.62, 0.62)
  c.shade = c:CreateTexture(nil, "BORDER")
  c.shade:SetPoint("BOTTOMLEFT")
  c.shade:SetPoint("BOTTOMRIGHT")
  c.shade:SetHeight(CARD_H - 14)
  local r, g, b = ns.MarginUI.rgb("navy")
  if c.shade.SetGradient and CreateColor then
    c.shade:SetColorTexture(1, 1, 1, 1)
    c.shade:SetGradient("VERTICAL", CreateColor(r, g, b, 1), CreateColor(r, g, b, 0))
  else c.shade:SetColorTexture(r, g, b, 0.5) end
  c.word = words(c, 12, true)
  c.word:SetPoint("TOPRIGHT", -9, -7)
  c.time, c.gold = words(c, 20), words(c, 18, true)
  c.note, c.under = words(c, 13), words(c, 11)   -- another addon's word about the whole run (MR.cardNotes)
  c.note:SetPoint("TOPLEFT", 9, -6)
  c.note:SetPoint("RIGHT", c.word, "LEFT", -6, 0)
  c.under:SetPoint("TOPLEFT", 9, -24)
  c.under:SetPoint("RIGHT", -9, 0)
  function c.lift(k)
    c.time:SetPoint("BOTTOMLEFT", 9, 38 - k)
    c.gold:SetPoint("BOTTOMRIGHT", -9, 39 - k)
    c.how:SetPoint("BOTTOMLEFT", 9, 24 - k)
    c.rate:SetPoint("BOTTOMRIGHT", -9, 24 - k)
  end
  c.how, c.rate, c.drop = words(c, 11), words(c, 11, true), words(c, 11)
  c.lift(0)
  c.drop:SetPoint("BOTTOMLEFT", 9, 6)
  c.drop:SetPoint("RIGHT", -9, 0)
  c.pic = false
  win.card = c
  return c
end
-- { name, word, time, gold, rate (copper), how, drop = { id, qty, value }, alone = nothing under it }
MR.CARD_H = CARD_H
function MR.paintCard(t)
  local c = card()
  local file = ns.MarginItems and ns.MarginItems.art and ns.MarginItems.art(t.name) or ""
  if c.pic ~= file then
    c.pic = file
    c.art:SetShown(file ~= "")
    if file ~= "" then
      c.art:SetTexture(file)
      ns.MarginItems.artCrop(c.art, file, (W - 2) / CARD_H, 0.8, 0.485)
    end
  end
  ns.MarginUI.setText(c.word, S.gold .. t.word .. "|r")
  ns.MarginUI.setText(c.note, t.note or "")
  ns.MarginUI.setText(c.under, t.under or "")
  ns.MarginUI.setText(c.time, t.time)
  ns.MarginUI.setText(c.gold, coins(t.gold))
  ns.MarginUI.setText(c.rate, (t.mine and S.goldHi or S.grey) .. "~" .. ns.MarginGold.coinsRound(t.rate) .. "/hr|r")
  ns.MarginUI.setText(c.how, (t.how == "" or t.how:find("|c", 1, true)) and t.how or S.grey .. t.how .. "|r")
  local top = t.drop
  ns.MarginUI.setText(c.drop, top and S.grey .. "Best drop: |r" .. itemName(top.id) .. (top.qty > 1 and S.grey .. " x" .. top.qty .. "|r" or "") .. " " .. coins(top.value) or "")
  c.drop:SetShown(t.alone == true)
  c.lift(t.alone and 0 or 16)
  c:Show()
end
local function drawCard(r, w)
  local d = gdb()
  local best = d and type(d.runBest) == "table" and d.runBest[MR.name(r)]
  local how = r.re and "" or r.newBest and (r.oldBest and S.gold .. "your fastest, by " .. ns.MarginGold.clock(r.oldBest - r.clear) .. "|r" or "your first full clear")
    or best and (r.clear > best and ns.MarginGold.clock(r.clear - best) .. " over your fastest" or "as fast as your fastest") or ""
  local top
  for _, it in ipairs(w.items) do if not top or it.value > top.value then top = it end end
  local note, under = MR.cardNote(r)
  -- (with the loot under it, the best drop is its first line)
  MR.paintCard({ name = MR.name(r), word = r.re and "started over" or "cleared", time = ns.MarginGold.clock(r.clear), gold = w.total,
    note = note, under = under, rate = w.total * 3600 / math.max(r.clear, 60), how = how, drop = top and top.value > 0 and top or nil, alone = d and d.runCompact == true })
end

-- Names too long to stand beside your best time: said shorter in this window, so the wing is always readable.
local SHORT = { ["Blackrock Spire: Lower"] = "Lower Spire", ["Blackrock Spire: Upper"] = "Upper Spire",
  ["Stratholme: Live"] = "Strat: Live", ["Stratholme: Undead"] = "Strat: Undead" }
-- Another addon's word at a boss's right (Margin Tools: Real Quick): MR.notes[n] = function(run, boss) return text or nil end. Part of the
-- extension contract: boss has name, killed, rare. Kept short; drawn each time the tracker is.
MR.notes = {}
function MR.noteFor(r, b)
  local out = ""
  for _, fn in ipairs(MR.notes) do
    local ok, t = pcall(fn, r, b)
    if ok and type(t) == "string" and t ~= "" then out = out .. (out ~= "" and " " or "") .. t end
  end
  return out
end
-- The same for a finished run, on its card: MR.cardNotes[n] = function(run) return text, a smaller line under it (or nil) end. The first
-- that has something to say. Both on one line each, drawn each time the tracker is.
MR.cardNotes = {}
function MR.cardNote(r)
  for _, fn in ipairs(MR.cardNotes) do
    local ok, t, u = pcall(fn, r)
    if ok and type(t) == "string" and t ~= "" then return t, type(u) == "string" and u or "" end
  end
end
-- And about the whole run while you're in it, on a band under the clock: MR.bands[n] = function(run) return text, a shorter one at its right,
-- done (green: nothing left to do here) end, or nil. The first that has something to say.
MR.bands = {}
function MR.bandText(r)
  for _, fn in ipairs(MR.bands) do
    local ok, t, v, done = pcall(fn, r)
    if ok and type(t) == "string" and t ~= "" then return t, type(v) == "string" and v or "", done == true end
  end
end
-- Draws it at y and says where the next thing goes (the farm view has it too).
function MR.drawBand(r, y)
  local b = win.band
  local t, v, done = MR.bandText(r)
  for _, x in ipairs({ b, b.l, b.v }) do x:SetShown(t ~= nil) end
  if not t then return y end
  if b.done ~= done then
    b.done = done
    local r1, g1, b1 = ns.MarginUI.rgb("btn")
    if done then r1, g1, b1 = 0.42, 0.85, 0.47 end
    if b.SetGradient and CreateColor then
      b:SetColorTexture(1, 1, 1, 1)
      b:SetGradient("HORIZONTAL", CreateColor(r1, g1, b1, done and 0.34 or 0.9), CreateColor(r1, g1, b1, done and 0.04 or 0.1))
    else b:SetColorTexture(r1, g1, b1, done and 0.2 or 0.5) end
  end
  b:ClearAllPoints()
  b:SetPoint("TOPLEFT", 2, y)
  b:SetPoint("TOPRIGHT", -2, y)
  at(b.v, true, y - 6, v)
  at(b.l, false, y - 6, t)
  b.l:SetPoint("RIGHT", b.v, "LEFT", v ~= "" and -8 or 0, 0)   -- (they never touch: the game's letters are wider than they look on paper)
  return y - 24
end
local DRAGON = "|A:nameplates-icon-elite-silver:14:14|a"   -- the game's own mark for a rare
local CHECK = "|TInterface\\RaidFrame\\ReadyCheck-Ready:13:13:0:0|t"   -- (the font has no check mark)
function MR.title(name) win.place = name or false win.title:SetText(string.upper(SHORT[name] or name or "Dungeon")) end
-- Nothing of its own in the window (MarginFarm draws there instead). drawing: all but its buttons and the card, which the drawing shows or
-- hides itself (one that went away for a moment would lose the click you're in the middle of).
function MR.blank(drawing)
  for _, b in ipairs(win.bossRows) do hideRow(b) end
  for _, x in ipairs(win.itemRows) do hideRow(x) end
  for _, t in ipairs({ win.best, win.bar, win.fill, win.bossLine, win.time, win.tot, win.items, win.band, win.band.l, win.band.v, win.cut[1], win.cut[2] }) do t:Hide() end
  if drawing then return end
  win.over:Hide()
  if win.next then win.next:Hide() end
  if win.card then win.card:Hide() end
end
-- The picture behind it: as tall as the window, 190 at the most, and dark navy by there. Not with the finished card: that has its own.
local SCENE = 190
local function scene()
  local file = win.place and not (win.card and win.card:IsShown()) and ns.MarginItems and ns.MarginItems.art and ns.MarginItems.art(win.place) or false
  win.scene:SetShown(file ~= false)
  win.dusk:SetShown(file ~= false)
  if not file then return end
  local tall = math.min(SCENE, math.floor((win:GetHeight() or 0) + 0.5) - 4)
  if tall < 20 or file == win.sceneFile and tall == win.sceneTall then return end
  if file ~= win.sceneFile then win.scene:SetTexture(file) end
  win.sceneFile, win.sceneTall = file, tall
  win.scene:SetHeight(tall)
  win.dusk:SetHeight(tall)
  ns.MarginItems.artCrop(win.scene, file, (W - 4) / tall, 0.9, 0.46)
end
-- The clock and your best time, another addon's band, how many bosses are down, and which. Small: what you made beside the clock, no names.
local function header(r, w, bosses, dead, total, small, y)
  at(win.time, false, y, MR.timeText(r))
  local best = S.soft .. MR.bestText(r):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("^%s+", "") .. "|r"
  win.best:SetJustifyH(small and "LEFT" or "RIGHT")   -- (under the clock, or across from it)
  if small then
    at(win.tot, true, y, coins(w.total))
    at(win.best, false, y - 24, best)
    if w.itemsTotal > 0 then
      win.best:SetPoint("RIGHT", win.items, "LEFT", -6, 0)
      win.items:ClearAllPoints()
      win.items:SetPoint("TOPRIGHT", -EDGE, y - 24)
      ns.MarginUI.setText(win.items, S.soft .. (coins(w.itemsTotal):gsub("|r", "|r" .. S.soft)) .. " in items|r")
      win.items:Show()
    end
    y = y - 43
  else
    at(win.best, true, y - 7, best)
    y = y - 27
  end
  local under = MR.drawBand(r, y)
  y = under - (under ~= y and 11 or 5)
  at(win.bossLine, false, y, S.soft .. (total and dead .. " of " .. total .. " bosses" or dead == 0 and "No bosses killed yet" or dead .. (dead == 1 and " boss killed" or " bosses killed")) .. "|r")
  if total and total > 0 then
    local from = EDGE + math.ceil(win.bossLine:GetStringWidth() or 90) + 14
    win.bar:ClearAllPoints()
    win.bar:SetPoint("TOPLEFT", from, y - 6)
    win.bar:SetPoint("TOPRIGHT", -EDGE, y - 6)
    win.bar:Show()
    win.fill:SetWidth(math.max(1, (W - EDGE - from) * math.min(1, dead / total)))
    win.fill:SetShown(dead > 0)
  end
  y = y - 21
  if small then return y end
  -- the bosses, then the rares: the game's silver dragon at the right, grey until you've seen one, "here" once you have
  for i, b in ipairs(bosses) do
    local br = win.bossRows[i] or row(win)
    win.bossRows[i] = br
    local note = not b.rare and not b.secret and MR.noteFor(r, b) or ""
    local right = b.rare and (b.killed and CHECK or (b.here and S.gold .. "here|r " or "") .. DRAGON) or b.killed and (note ~= "" and note .. " " or "") .. CHECK or note
    place(br, y, b.secret and "" or (b.killed or b.rare and not b.here) and S.grey .. b.name .. "|r" or b.name, right)
    if b.secret then secretName(br, b.secret, b.killed) elseif br.s then br.s:Hide() end
    y = y - 16
  end
  return y
end
-- A line that fades out, between two parts.
local function cut(i, y)
  local t = win.cut[i]
  t:ClearAllPoints()
  t:SetPoint("TOPLEFT", EDGE, y - 6)
  t:SetPoint("TOPRIGHT", -EDGE, y - 6)
  t.sharp()
  t:Show()
  return y - 16
end
-- The loot: the most valuable first, all your greys as one line ranked by their total; anything past the top few is summed as "N more"
-- (always the cheapest ones). What's worth nothing isn't listed. A price in grey is what a vendor pays: the word "vendor" beside it cut
-- the names short (Zach's screenshot, 01/01/2027: "Emerald Brea...").
local function loot(w, y)
  local list = {}
  for _, it in ipairs(w.items) do if it.value > 0 then list[#list + 1] = it end end
  if w.greyQty > 0 and w.greys > 0 then list[#list + 1] = { grey = true, qty = w.greyQty, value = w.greys, vendor = true } end
  table.sort(list, function(a, b) return a.value > b.value end)
  local n = #list > MAX_ITEMS + 1 and MAX_ITEMS or #list   -- no "1 more": show it instead
  local function line(i, l, v, many)
    local xr = win.itemRows[i] or row(win)
    win.itemRows[i] = xr
    place(xr, y, l, v)
    if many then   -- an item: every long name ends at the same spot, and how many there are stays beside it (Zach, 01/01/2027: "a max width on item names?")
      if not xr.q then xr.q = words(win, 12) end
      ns.MarginUI.setText(xr.q, many)
      local wide = ns.MarginHub and ns.MarginHub.wide or function(t) return #t * 6 end
      local room = math.min(NAME_W, W - 2 * EDGE - wide(v) - 8) - (many ~= "" and wide(many) + 8 or 0)
      xr.l:ClearAllPoints()
      xr.l:SetPoint("TOPLEFT", EDGE, y)
      xr.l:SetWidth(math.max(40, math.min(room, math.ceil(wide(l)) + 2)))
      xr.q:ClearAllPoints()
      xr.q:SetPoint("LEFT", xr.l, "RIGHT", 6, 0)
      xr.q:Show()
    else xr.l:SetWidth(0) end   -- (as wide as it needs)
    y = y - 17
  end
  for i = 1, n do
    local it = list[i]
    line(i, (it.grey and "|cff9d9d9dGrey items|r" or itemIcon(it.id) .. itemName(it.id)),
      it.vendor and S.grey .. (coins(it.value):gsub("|r", "|r" .. S.grey)) .. "|r" or coins(it.value), it.qty > 1 and S.grey .. "x" .. it.qty .. "|r" or "")
  end
  if #list > n then
    local other = 0
    for i = n + 1, #list do other = other + list[i].value end
    line(n + 1, S.grey .. (#list - n) .. " more|r", coins(other))
  elseif n == 0 then line(1, S.grey .. (#w.items + w.greyQty > 0 and "Nothing worth gold yet" or "Nothing looted yet") .. "|r", "") end
  return y
end
-- "Start over" at the bottom, and how tall that makes the window.
local function startOver(y)
  ns.MarginUI.setText(win.over.t, overSure and "Save it and start over?" or "Start over")
  win.over:SetWidth(math.max(20, (win.over.t:GetStringWidth() or 50) + 4))
  win.over:ClearAllPoints()
  win.over:SetPoint("TOPLEFT", EDGE, y + 2)
  win.over:Show()
  win:SetHeight(-y + 24)
end
local draw
function MR.refresh()
  draw()
  if win then scene() end
end
function draw()
  local r = run()
  if not win then return end
  local d = gdb()
  local compact = d and d.runCompact
  win.size.t:SetText(compact and "+" or "\226\128\147")
  if ns.MarginFarm and ns.MarginFarm.draw and ns.MarginFarm.draw(win, r) then return end   -- (farming alone, or just back out)
  if not r then return end
  local w = MR.worth(r)
  local bosses, total = MR.bosses(r)
  local dead = 0
  for _, b in ipairs(bosses) do if b.killed and not b.extra then dead = dead + 1 end end
  MR.title(MR.name(r))
  MR.checkClear(r, dead, total)
  MR.blank(true)
  local nextUp = MR.nextLabel(r)
  local extra = 0
  if win.next then
    win.next:SetShown(nextUp ~= nil)
    if nextUp then win.next:SetLabel(nextUp) extra = 24 end
  end
  win.over:SetShown(not r.clear)
  if win.card and not r.clear then win.card:Hide() end
  local y = -26 - CARD_H - 4
  if r.clear then   -- cleared: its picture, how it went, and the loot under it (small: just the card)
    overSure = nil
    drawCard(r, w)
    if compact then win:SetHeight(-y + 24 + extra) return end
  else
    y = header(r, w, bosses, dead, total, compact, -31 - (ns.MarginFarm and ns.MarginFarm.room and ns.MarginFarm.room(r) or 0))
    if compact then startOver(y - 2) return end
    y = cut(1, y)
  end
  y = loot(w, y)
  -- what it comes to
  local function soft(c, after) return S.soft .. (c:gsub("|r", "|r" .. S.soft)) .. " " .. after .. "|r" end
  if r.clear then   -- (the card has the total: whole gold here, so both fit on a line)
    local round = ns.MarginGold.coinsRound
    at(win.items, false, y - 3, soft(round(w.money), "raw gold") .. (w.itemsTotal > 0 and S.soft .. ", |r" .. soft(round(w.itemsTotal), "in items") or ""))
    win:SetHeight(-y + 40 + extra)
    return
  end
  y = cut(2, y + 2)
  at(win.tot, true, y, coins(w.total))
  at(win.items, false, y - 6, w.itemsTotal > 0 and soft(coins(w.itemsTotal), "in items") or "")
  win.items:SetPoint("RIGHT", win.tot, "LEFT", -6, 0)   -- (never under the big number)
  startOver(y - 31)
end

-- "Start Upper" (or "Start next wing" with more than one to go), once this wing is cleared; nil otherwise.
function MR.nextLabel(r)
  if not (r and r.clear and r.inAt and MR.hasWings(r)) then return nil end
  local left = MR.wingsLeft(r, MR.name(r))
  if #left == 0 then return nil end
  return #left == 1 and ("Start " .. (left[1][1]:match(": (.+)$") or "next wing")) or "Start next wing"
end
function MR.next()
  if not (ns.MarginGold and ns.MarginGold.nextRun and ns.MarginGold.nextRun()) then say("no dungeon run going. Go into a dungeon first.") return end
  MR.show(true)
end

-- Shown when a run starts or you go back in (unless you closed it for this run or turned it off). force: you opened it yourself.
-- Then it stays with this run, and with the farm it's part of, also with the switch off or in Quiet mode: after dying, a /reload
-- or stepping out it was gone again (12/30/2026, a tester).
function MR.show(force)
  local r = run()
  if not r then return end
  if force then r.hand = true
  elseif r.hideTracker then return
  elseif not (r.hand or ns.MarginFarm and ns.MarginFarm.byHand and ns.MarginFarm.byHand(r)) and (not on() or ns.MarginUI.quiet and ns.MarginUI.quiet()) then MR.hide() return end   -- (nor the last farm's card)
  MR.open(force)
end
-- Turned off (its switch, /margin tracker off): one you opened yourself goes too.
function MR.off()
  local r = run()
  if r then r.hand = nil end
  if ns.MarginFarm and ns.MarginFarm.state and ns.MarginFarm.state() then ns.MarginFarm.state().hand = nil end
  MR.hide()
end
function MR.open(force)
  win = win or build()
  MR.refresh()
  win:Show()
  if force and ns.MarginUI.surface then ns.MarginUI.surface(win) end
end
function MR.hide() if win then win:Hide() end end
local CLEAR_LOOT = 300   -- seconds after the last boss that still count as the clear's loot
function MR.changed()
  local cr = run()
  if cr and cr.clearAt and time() - cr.clearAt <= CLEAR_LOOT and ns.MarginGold and ns.MarginGold.runValue then
    cr.cv = ns.MarginGold.runValue(cr)
    -- the last boss's own loot stays with its wing when the next one starts by itself: up to your next fight (12/22/2026)
    if cr.batItems and not cr.after then
      cr.batMoney, cr.batItems = cr.money or 0, {}
      for id, q in pairs(cr.items or {}) do cr.batItems[id] = q end
    end
  end
  if win and win:IsShown() then MR.refresh() return end
  local r = run()   -- closed: the clear time is still taken when the last boss dies
  if r and not r.clear and r.b and #r.b > 0 then
    local list, total = MR.bosses(r)
    local dead = 0
    for _, b in ipairs(list) do if b.killed and not b.extra then dead = dead + 1 end end
    MR.checkClear(r, dead, total)
  end
end
function MR.shown() return win ~= nil and win:IsShown() end
MR.window = function() return win end

-- The chat line when a run is saved: "Deadmines done in 31:05, 6 of 6 bosses. 6g 40s earned (...)".
function MR.summary(r)
  local w = MR.worth(r)
  local secs = math.max(r.secs or 0, 60)
  local bosses, total = MR.bosses(r)
  local dead = 0
  for _, b in ipairs(bosses) do if b.killed and not b.extra then dead = dead + 1 end end
  local parts = { r.clear and string.format("%s cleared in %s%s", MR.name(r), ns.MarginGold.clock(r.clear),
      r.newBest and (r.oldBest and (" (new best, was " .. ns.MarginGold.clock(r.oldBest) .. ")") or "") or "")
    or string.format("%s done in %s", MR.name(r), ns.MarginGold.clock(r.secs or 0)) }
  if dead > 0 then parts[1] = parts[1] .. ", " .. (total and (dead .. " of " .. total) or dead) .. (((total or dead) == 1) and " boss" or " bosses") end
  if r.re then parts[1] = parts[1] .. " (started over partway, so it isn't a full run)" end
  local text = parts[1] .. ". " .. coins(w.total) .. " earned (" .. coins(w.money) .. " raw gold + " .. coins(w.itemsTotal) ..
    " in items) \194\183 " .. coins(w.total * 3600 / secs) .. "/hr."
  local best = w.items[1]
  if best and best.value > 0 then
    local _, link = GetInfo(best.id)
    text = text .. " Best drop: " .. (link or itemName(best.id)) .. " " .. coins(best.value) .. "."
  end
  return text
end

-- /margin tracker new: a new run without leaving. /margin tracker [on|off]: no word opens or closes it in a dungeon.
function MR.command(rest)
  local d = gdb()
  if not d then return end
  local a = ((rest or ""):match("^(%S*)") or ""):lower()
  local r = run()
  if a == "on" then
    d.runTracker = nil
    if r then r.hideTracker = nil MR.show() end
    if ns.MarginFarm and ns.MarginFarm.reopen(true) and not (r and r.inAt) then ns.MarginFarm.outside() end
  elseif a == "off" then
    d.runTracker = false
    MR.off()
  elseif a == "new" or a == "next" then MR.next() return
  elseif a == "check" and ns.MarginFarm and ns.MarginFarm.why then say(ns.MarginFarm.why()) return
  elseif r and r.inAt then
    if MR.shown() then r.hideTracker = true MR.off() return end
    r.hideTracker = nil
    if ns.MarginFarm then ns.MarginFarm.reopen() end
    MR.show(true)
    return
  elseif a == "" and ns.MarginFarm and ns.MarginFarm.state() and ns.MarginFarm.state().out then   -- just back out of one you farm
    if MR.shown() then ns.MarginFarm.close() MR.hide() return end
    ns.MarginFarm.reopen()
    if ns.MarginFarm.view(r) then MR.open(true) return end
  end
  say("the dungeon tracker " .. (on() and "opens when you enter a dungeon" or "is OFF") .. ". /margin tracker on|off, /margin tracker new starts a fresh run")
end

-- Walking into another part of the dungeon: the wing (and its bosses) can show before the first kill.
local zev = CreateFrame("Frame")
for _, e in ipairs({ "ZONE_CHANGED", "ZONE_CHANGED_INDOORS", "ZONE_CHANGED_NEW_AREA" }) do pcall(zev.RegisterEvent, zev, e) end
zev:SetScript("OnEvent", function()
  if ns.MarginUI.on and not ns.MarginUI.on("dungeons") then return end   -- Settings > Features (1.9)
  local r = run()
  if r and MR.hasWings(r) and not r.w then pcall(MR.changed) pcall(MR.look) end
end)

-- ---------------------------------------------------------------- what's around you (8 Dec, failsafes)
-- A creature's GUID is "Creature-0-server-instance-zoneUID-npcID-spawnUID". The npc id tells a wing's boss or rare
-- apart from the rest; the zoneUID is one copy of the dungeon: a different one in the same dungeon means it was
-- reset and this is a new run (MarginGold.newCopy). Read from your target, mouseover and nameplates.
function MR.seeUnit(unit)
  local r = run()
  if not (r and unit and UnitGUID) then return end
  local ok, guid = pcall(UnitGUID, unit)
  if not ok or type(guid) ~= "string" or hidden(guid) then   -- (inside a dungeon, always: by its mark and level then)
    local ids = r.inAt and couldBe(r, unit)
    if not ids then return end
    local dead = ask(UnitIsDead, unit) and true or false
    if #ids == 1 then noteRare(r, ids[1], dead) else noteUnsure(r, ids, dead, unit) end
    if not dead then MR.watch(unit) end
    return
  end
  local parts = {}
  for x in (guid .. "-"):gmatch("([^-]*)-") do parts[#parts + 1] = x end
  local kind, inst, zone, npc = parts[1], parts[4], parts[5], parts[6]
  if kind ~= "Creature" and kind ~= "Vehicle" then return end
  npc, inst = tonumber(npc), tonumber(inst)
  if inst and r.id and inst ~= r.id then return end   -- (not this dungeon's)
  if zone and zone ~= "" then
    if not r.zu then r.zu = zone if ns.MarginGold and ns.MarginGold.samePart then pcall(ns.MarginGold.samePart, r) end if ns.MarginParty then pcall(ns.MarginParty.copy, r) end
    elseif r.zu == zone then r.zuNew, r.zuN, r.wasOut = nil, nil, nil   -- still the same copy
    elseif r.wasOut then   -- (only after you've zoned out: you can't be in a new copy without leaving)
      -- three different creatures in a row from another copy (not one odd read): it's a new instance
      if r.zuNew == zone then r.zuN = (r.zuN or 1) + (guid ~= r.zuLast and 1 or 0) else r.zuNew, r.zuN = zone, 1 end
      r.zuLast = guid
      if r.zuN >= 3 and ns.MarginGold and ns.MarginGold.newCopy then
        ns.MarginGold.newCopy()
        local r2 = run()
        if r2 then   -- the new run is in the copy that told us
          r2.zu = zone
          if ns.MarginParty then pcall(ns.MarginParty.copy, r2) end
        end
        return
      end
    end
  end
  if npc and RARE_AT[npc] then
    local okd, dead = pcall(UnitIsDeadOrGhost, unit)
    local okn, name = pcall(UnitName, unit)
    if hidden(dead) then dead = nil end
    if not okn or hidden(name) or type(name) ~= "string" or name == "" then name = nil end
    noteRare(r, npc, okd and dead and true or false, name)
  end
  local wing = npc and NPC_WING[npc]
  local mine = false
  for _, w in ipairs(wingsFor(r) or {}) do if w[1] == wing then mine = true end end
  if wing and mine then
    if r.w and r.w ~= wing then return end   -- a boss already settled it (a split only follows a kill: MarginGold)
    if r.wn ~= wing then r.wn = wing pcall(MR.changed) end
  end
end
local fev = CreateFrame("Frame")
pcall(fev.RegisterEvent, fev, "PLAYER_REGEN_DISABLED")
fev:SetScript("OnEvent", function(_, event) if event == "PLAYER_REGEN_DISABLED" and (not ns.MarginUI.on or ns.MarginUI.on("dungeons")) then pcall(MR.fight) end end)
-- The rare you've found, until it dies: its own health event says so, whoever has it targeted.
local hev = CreateFrame("Frame")
hev:SetScript("OnEvent", function(_, _, unit)
  if not ask(UnitIsDead, unit) then return end
  pcall(MR.seeUnit, unit)
  if not rareOut(run()) then hev:UnregisterAllEvents() end
end)
function MR.watch(unit)
  if unit == "mouseover" then return end   -- (it has no events of its own)
  pcall(hev.RegisterUnitEvent, hev, "UNIT_HEALTH", unit, "target")
end
-- Everything with a nameplate right now: a rare you saw before Margin knew which wing you're in.
function MR.look()
  for i = 1, 40 do
    local unit = "nameplate" .. i
    if ask(UnitExists, unit) then pcall(MR.seeUnit, unit) end
  end
end
local uev = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_TARGET_CHANGED", "UPDATE_MOUSEOVER_UNIT", "NAME_PLATE_UNIT_ADDED", "NAME_PLATE_UNIT_REMOVED", "PLAYER_REGEN_ENABLED" }) do pcall(uev.RegisterEvent, uev, e) end
uev:SetScript("OnEvent", function(_, event, unit)
  if ns.MarginUI.on and not ns.MarginUI.on("dungeons") then return end   -- Settings > Features (1.9)
  local d = gdb()
  if not (d and d.run) then return end
  if event == "NAME_PLATE_UNIT_REMOVED" or event == "PLAYER_REGEN_ENABLED" then   -- a rare may just have died: only then
    if not rareOut(d.run) then return end
    if event == "PLAYER_REGEN_ENABLED" then unit = "target" end
  elseif event == "PLAYER_TARGET_CHANGED" then unit = "target" elseif event == "UPDATE_MOUSEOVER_UNIT" then unit = "mouseover" end
  pcall(MR.seeUnit, unit)
end)
