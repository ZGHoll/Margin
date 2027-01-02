-- Rare bosses in the dungeon tracker (12/29/2026, Zach): under the bosses with the game's silver dragon, never counted,
-- "here" once seen, checked off when killed, also the ones the game's boss list doesn't know.
dofile((arg[0]:match("^(.*)/") or ".") .. "/setup.lua")
fireAll("PLAYER_LOGIN")
local d, MR = MarginGold.db(), MarginRun
IsInInstance = function() return true, "party" end
local GUIDS, DEAD, NAMES = {}, {}, {}
UnitGUID = function(u) return GUIDS[u] end
UnitIsDeadOrGhost = function(u) return DEAD[u] or false end
UnitName = function(u) return NAMES[u] end
local function guid(npc, map) return "Creature-0-1-" .. map .. "-7-" .. npc .. "-0000A" end
local function find(list, name) for i, b in ipairs(list) do if b.name == name then return b, i end end end
local function start(i, id, b) d.run = { i = i, id = id, start = time(), inAt = time(), secs = 0, items = {}, money = 0, loots = 0, b = b } GUIDS, DEAD, NAMES = {}, {}, {} end
local function dead(list) local n = 0 for _, b in ipairs(list) do if b.killed and not b.extra then n = n + 1 end end return n end

-- the game's own list has the rare among the bosses: it moves out of the count
local JOURNAL = { [36] = { "Rhahk'Zor", "Miner Johnson", "Sneed", "Edwin VanCleef" }, [209] = { "Antu'sul", "Chief Ukorz Sandscalp" }, [189] = { "Herod" } }
EJ_GetInstanceForMap = function(m) return JOURNAL[m] and m or 0 end
EJ_GetEncounterInfoByIndex = function(i, inst) return JOURNAL[inst] and JOURNAL[inst][i] end
start("Deadmines", 36, { "Rhahk'Zor", "Miner Johnson" })
local list, total = MR.bosses()
check("a rare isn't counted", total == 3 and d.run.bt == 3 and dead(list) == 1, tostring(total) .. " " .. dead(list))
local mj, at = find(list, "Miner Johnson")
check("it's under the bosses, once, and checked off", mj and mj.rare and mj.killed and at == 4 and #list == 4, #list)
MR.checkClear(d.run, 3, total)
check("every boss but the rare is a clear", d.run.clear ~= nil)

-- one the game's list doesn't know: seen, then dead
start("Zul'Farrak", 209, { "Antu'sul" })
MR.show(true)
local W = MR.window()
local function rowOf(name) for _, r in ipairs(W.bossRows) do if r.l.shown and tostring(r.l.text):find(name, 1, true) then return r end end end
check("listed before you've seen it, with the dragon", rowOf("Zerillis") and rowOf("Zerillis").v.text:find("elite%-silver") ~= nil)
check("grey until then", rowOf("Zerillis").l.text:find(MarginUI.S.grey .. "Zerillis", 1, true) ~= nil and not rowOf("Zerillis").v.text:find("here", 1, true))
check("bosses have no dragon, a dead one its check", rowOf("Antu'sul") and not rowOf("Antu'sul").v.text:find("elite", 1, true) and rowOf("Antu'sul").v.text:find("ReadyCheck", 1, true) ~= nil)
check("the count is the bosses only", tostring(W.bossLine.text):find("1 of 2", 1, true) ~= nil, W.bossLine.text)
GUIDS.nameplate3 = guid(10082, 209) NAMES.nameplate3 = "Zerillis"
fireAll("NAME_PLATE_UNIT_ADDED", "nameplate3")
check("seen: here", rowOf("Zerillis").v.text:find("here", 1, true) ~= nil and not rowOf("Zerillis").l.text:find(MarginUI.S.grey .. "Zerillis", 1, true), rowOf("Zerillis").v.text)
fireAll("NAME_PLATE_UNIT_REMOVED", "nameplate3")
check("out of sight alive: still here", rowOf("Zerillis").v.text:find("here", 1, true) ~= nil)
DEAD.nameplate3 = true
fireAll("NAME_PLATE_UNIT_REMOVED", "nameplate3")
check("its nameplate went as it died: checked off", rowOf("Zerillis").v.text:find("ReadyCheck", 1, true) ~= nil and not rowOf("Zerillis").v.text:find("here", 1, true), rowOf("Zerillis").v.text)
check("the bosses' count didn't move", tostring(W.bossLine.text):find("1 of 2", 1, true) ~= nil)
-- your target is dead when the fight ends
GUIDS.target = guid(10081, 209) NAMES.target = "Dustwraith"
fireAll("PLAYER_TARGET_CHANGED")
DEAD.target = true
fireAll("PLAYER_REGEN_ENABLED")
check("a target that's dead as the fight ends", find((MR.bosses()), "Dustwraith").killed)
-- never seen, only looted: the corpse in the loot window tells, also among several
local n, s = GetNumLootItems, GetLootSourceInfo
GetNumLootItems = function() return 2 end
GetLootSourceInfo = function(slot) if slot == 2 then return guid(99999, 209), 1, guid(10080, 209), 1 end return guid(7274, 209), 1 end
fireAll("LOOT_OPENED")
check("looted from: checked off", find((MR.bosses()), "Sandarr Dunereaver").killed)
fireAll("LOOT_CLOSED")
GetNumLootItems, GetLootSourceInfo = n, s

-- another dungeon's rare says nothing here
GUIDS.mouseover = guid(3586, 209)
fireAll("UPDATE_MOUSEOVER_UNIT")
check("a rare of another dungeon isn't listed", find((MR.bosses()), "Miner Johnson") == nil)

-- the game's language: the name as the game shows it
start("Zul'Farrak", 209)
GUIDS.target = guid(10082, 209) NAMES.target = "Zerillis der Jaeger"
fireAll("PLAYER_TARGET_CHANGED")
check("its name in the game's language, once", find((MR.bosses()), "Zerillis der Jaeger") ~= nil and find((MR.bosses()), "Zerillis") == nil)
-- secret values: nothing breaks, nothing is said
issecretvalue = function(v) return v == "SECRET" end
start("Zul'Farrak", 209)
GUIDS.target = guid(10082, 209) NAMES.target = "SECRET" DEAD.target = "SECRET"
fireAll("PLAYER_TARGET_CHANGED")
local z = find((MR.bosses()), "Zerillis")
check("a secret name or state: here, not dead", z and z.here and not z.killed)
issecretvalue = nil

-- the Graveyard's three share one spot and the other wings have none: only the one you've seen
start("Scarlet Monastery", 189, { "Herod" })
check("Scarlet Monastery: none listed ahead", #(MR.bosses()) == 1)
GUIDS.target = guid(6490, 189) NAMES.target = "Azshir the Sleepless"
fireAll("PLAYER_TARGET_CHANGED")
check("then only the one that's there", #(MR.bosses()) == 2 and find((MR.bosses()), "Azshir the Sleepless").here)

-- wings: only their own, and a rare tells which wing you're in
start("Blackrock Spire", 229)
check("no wing yet: no rares", #(MR.bosses()) == 0)
MR.show(true)
check("and the window says so", W.bossLine.shown and W.bossLine.text:find("No bosses killed yet", 1, true) ~= nil and not W.bar.shown)
GUIDS.target = guid(9217, 229) NAMES.target = "Spirestone Lord Magus"
fireAll("PLAYER_TARGET_CHANGED")
list, total = MR.bosses()
check("one of Lower's rares: it's Lower, 7 bosses and 6 rares", MR.name(d.run) == "Blackrock Spire: Lower" and total == 7 and #list == 13, MR.name(d.run) .. " " .. #list)
check("the others wait in grey", not find(list, "Bannok Grimaxe").here and find(list, "Spirestone Lord Magus").here)
start("Blackrock Spire", 229, { "Pyroguard Emberseer" })
list, total = MR.bosses()
check("Upper has its own", total == 6 and #list == 7 and find(list, "Jed Runewatcher") and not find(list, "Crystal Fang"))
start("Stratholme", 329, { "The Unforgiven", "Skul", "Postmaster Malown" })
list, total = MR.bosses()
check("one with an entry of its own, once, checked, uncounted", total == 6 and dead(list) == 1 and find(list, "Skul").killed and find(list, "Skul").rare and #list == 9, #list)
check("a summoned boss is still listed as before", find(list, "Postmaster Malown").killed and not find(list, "Postmaster Malown").rare)

-- every rare is a real entry: an id once, a name, and the wing it belongs to knows it
do
  local ids, ok, why = {}, true, ""
  for at, l in pairs(MR.RARES) do for _, x in ipairs(l) do
    if ids[x[1]] or type(x[2]) ~= "string" then ok, why = false, x[2] end
    ids[x[1]] = true
    if type(at) == "string" and MR.NPC_WING[x[1]] ~= at then ok, why = false, x[2] end
  end end
  check("the list is sound", ok, why)
end
-- a run that ends keeps none of it: nothing new in what's saved or sent
start("Zul'Farrak", 209, { "Antu'sul" })
d.run.secs, d.run.loots = 700, 3
GUIDS.target = guid(10082, 209) NAMES.target = "Zerillis" DEAD.target = true
fireAll("PLAYER_TARGET_CHANGED")
check("noted while it runs", d.run.rk and d.run.rk[10082])
local before = #d.runs
MarginGold.newCopy()
local last = d.runs[#d.runs]
check("not saved with the run", #d.runs == before + 1 and last.rk == nil and last.rs == nil and #last.b == 1, #d.runs - before)

-- ---------------------------------------------------------------- the game hides who a creature is (12/29/2026: Stonespine, in game)
-- Inside a dungeon its number and name are secret; the rare mark, level, power and whether it's dead aren't.
local U = {}   -- unit -> { name, mark, level, power, dead }
local SECRET = {}
issecretvalue = function(v) return type(v) == "string" and SECRET[v] or false end
local function secret(t) local x = "\1" .. t SECRET[x] = true return x end
UnitExists = function(u) return U[u] ~= nil end
UnitGUID = function(u) return U[u] and secret("guid") end
UnitName = function(u) return U[u] and secret(U[u][1]) end
UnitClassification = function(u) return U[u] and U[u][2] or "normal" end
UnitLevel = function(u) return U[u] and U[u][3] or 0 end
UnitPowerType = function(u) return U[u] and U[u][4] or 0 end
UnitIsDead = function(u) return U[u] and U[u][5] or false end
UnitPlayerControlled = function(u) return U[u] and U[u][6] or false end
local function sees(u, ...) U[u] = { ... } fireAll("NAME_PLATE_UNIT_ADDED", u) end
local function rares() local o = {} for _, b in ipairs((MR.bosses())) do if b.rare then o[#o + 1] = (b.killed and "x" or b.here and "!" or "-") .. (b.secret and b.secret[1]:sub(2) .. "?" or b.name) end end return table.concat(o, ",") end
local FIRST = { ["Stratholme: Undead"] = "Nerub'enkan", ["Stratholme: Live"] = "The Unforgiven", ["Blackrock Spire: Lower"] = "Highlord Omokk" }
local function begin(i, id, w) U = {} start(i, id, w and { FIRST[w] } or nil) end

begin("Stratholme", 329, "Stratholme: Undead")
sees("nameplate1", "Ghoul Ravener", "elite", 57, 1)
check("trash isn't a rare", rares() == "-Stonespine", rares())
MR.show(true)
sees("nameplate2", "Stonespine", "rareelite", 60, 1)
check("Stonespine in front of you: here", rares() == "!Stonespine" and rowOf("Stonespine").v.text:find("here", 1, true) ~= nil, rares())
check("nothing secret is kept", not SECRET[tostring(d.run.rs[10809])] and d.run.rs[10809] == true)
U.nameplate2[5] = true
fireAll("UNIT_HEALTH", "nameplate2")
check("it dies: checked off", rares() == "xStonespine", rares())
begin("Stratholme", 329, "Stratholme: Undead")
sees("nameplate2", "Stonespine", "rareelite", 60, 1)
U.nameplate2[5] = true fireAll("NAME_PLATE_UNIT_REMOVED", "nameplate2")
check("or its nameplate goes as it dies", rares() == "xStonespine", rares())
begin("Stratholme", 329, "Stratholme: Undead")
sees("nameplate2", "Broken Tooth", "rareelite", 60, 1, false, true)
check("someone's tamed rare isn't it", rares() == "-Stonespine", rares())
sees("nameplate2", "Stonespine", "rareelite", -1, 1)
check("a skull instead of a level: there's only one it can be", rares() == "!Stonespine", rares())
begin("Stratholme", 329, "Stratholme: Undead") d.run.inAt = nil
sees("nameplate2", "Some Rare Outdoors", "rare", 60, 1)
check("outside: not from this dungeon", rares() == "-Stonespine", rares())

-- the ones that always stand there carry the mark too
begin("Stratholme", 329, "Stratholme: Live")
sees("nameplate1", "Timmy the Cruel", "rareelite", 58, 1)
check("Timmy isn't Skul", rares() == "-Hearthsinger Forresten,-Skul", rares())
sees("nameplate2", "Skul", "rareelite", 58, 0)
check("Skul has mana", rares() == "-Hearthsinger Forresten,!Skul", rares())
sees("nameplate3", "Hearthsinger Forresten", "rareelite", 57, 1)
check("and Forresten his level", rares() == "!Hearthsinger Forresten,!Skul", rares())
begin("The Deadmines", 36)
sees("target", "Edwin VanCleef", "rareelite", 21, 1) fireAll("PLAYER_TARGET_CHANGED")
check("VanCleef isn't the rare", rares() == "-Miner Johnson", rares())
begin("Blackrock Spire", 229, "Blackrock Spire: Lower")
sees("nameplate1", "Quartermaster Zigris", "rareelite", 59, 1)
check("one that could be an ordinary boss: nothing said", not rares():find("!", 1, true), rares())
sees("nameplate2", "Spirestone Lord Magus", "rareelite", 58, 0)
check("its level and mana say which", rares():find("!Spirestone Lord Magus", 1, true) ~= nil, rares())

-- three of a level in Zul'Farrak: the name the game gives, shown and never read
begin("Zul'Farrak", 209)
sees("nameplate1", "Zerillis", "rareelite", 45, 1)
check("one of three: only the one that's there, by the game's name", rares() == "!Zerillis?", rares())
local r1 for _, r in ipairs(W.bossRows) do if r.l.shown and tostring(r.v.text):find("here", 1, true) then r1 = r end end
check("on its own line beside the mark", r1 and r1.s and r1.s.shown and r1.s.text == secret("Zerillis") and not SECRET[r1.l.text], r1 and tostring(r1.l.text))
fireAll("NAME_PLATE_UNIT_ADDED", "nameplate1")
check("seen again: still one", rares() == "!Zerillis?", rares())
U.nameplate1[5] = true fireAll("UNIT_HEALTH", "nameplate1") fireAll("NAME_PLATE_UNIT_REMOVED", "nameplate1")
check("dead: checked off once", rares() == "xZerillis?", rares())
sees("nameplate4", "Dustwraith", "rareelite", 45, 1)
check("and another one after it", rares() == "xZerillis?,!Dustwraith?", rares())
local saved = d.run.ra
check("what's kept has no name in it", #saved == 2 and saved[1].name == nil and saved[1].k == "10081+10080+10082")
local again = {} for i, e in ipairs(saved) do again[i] = { k = e.k, dead = e.dead } end d.run.ra = again   -- (a /reload: the names are gone)
check("after a /reload: a rare", rares() == "xA rare,!A rare", rares())
MR.refresh()
check("drawn without a name of the game's", rowOf("A rare") ~= nil and not rowOf("A rare").s.shown)
sees("nameplate4", "Dustwraith", "rareelite", 45, 1)
check("seen again: its name is back", rares() == "xA rare,!Dustwraith?", rares())
-- farming it alone: the same in the farm view
d.run.inAt = nil d.run = nil
done()
