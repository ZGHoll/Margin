-- Dungeon tracker: opens on entering a dungeon (full view), counts raw gold plus looted items at their price,
-- shows the bosses, can be closed for the run, and ends with a chat line.
dofile((arg[0]:match("^(.*)/") or ".") .. "/setup.lua")
fireAll("PLAYER_LOGIN")
-- Forever: only C_Item.GetItemInfo exists (the old global is gone)
C_Item = C_Item or {}
C_Item.GetItemInfo = C_Item.GetItemInfo or GetItemInfo
GetItemInfo = nil
local d = MarginGold.db()
d.house = "1:113"
-- the game's journal knows this dungeon's bosses
EJ_GetInstanceForMap = function(map) return map == 36 and 63 or 0 end
local BOSSES = { "Rhahk'Zor", "Sneed", "Gilnid", "Mr. Smite", "Captain Greenskin", "Edwin VanCleef" }
EJ_GetEncounterInfoByIndex = function(i, inst) if inst == 63 then return BOSSES[i] end end
IsInInstance = function() return true, "party" end
GetInstanceInfo = function() return "Deadmines", "party", 1, "Normal", 5, 0, false, 36 end
fireAll("PLAYER_ENTERING_WORLD")
local W = MarginToolsRun
local function plain(t) return (tostring(t or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
check("opens when you enter a dungeon", W and W.shown)
check("full view by default", d.runCompact == nil and W.cut[1].shown and W.cut[2].shown)
check("title is the dungeon", W.title.text == "DEADMINES", W.title.text)
-- loot: 1g 06s raw gold, 3 Peacebloom (15s each at 1:113 before the cut), 2 grey Rabbit's Feet (40c vendor)
d.run.money = 10600
d.run.items[2447] = 3
d.run.items[3300] = 2
fireAll("BOSS_KILL", 1, "Rhahk'Zor")
fireAll("BOSS_KILL", 2, "Sneed")
local w = MarginRun.worth()
local each = MarginGold.valueOf(2447)
check("items at their price, greys at vendor", w.itemsTotal == each * 3 + 80, w.itemsTotal)
check("gold earned = raw gold + items", w.total == 10600 + each * 3 + 80, w.total)
check("what you made under the loot, and how much of it in items", W.tot.shown and W.tot.text == MarginGold.coins(w.total, true) and plain(W.items.text) == plain(MarginGold.coins(w.itemsTotal, true)) .. " in items", W.items.text)
check("bosses, loot and gold, one under the other, a fading line between", W.cut[1].point[3] > W.itemRows[1].v.point[3] and W.itemRows[2].v.point[3] > W.cut[2].point[3] and W.cut[2].point[3] > W.tot.point[3])
local list, total = MarginRun.bosses()
check("all six bosses listed, two killed", total == 6 and list[1].killed and list[2].killed and not list[3].killed)
check("greys folded into one row, ranked by value", tostring(W.itemRows[2] and W.itemRows[2].l.text):find("Grey items") ~= nil)
-- lots of greys: their line moves up; the leftover "N more" are the cheapest
d.run.items[3300] = 400            -- 160s of greys
for _, id in ipairs({ 2770, 2840, 2318, 6303, 3358 }) do d.run.items[id] = 1 end
MarginRun.refresh()
check("greys worth the most: listed first", tostring(W.itemRows[1].l.text):find("Grey items") ~= nil, W.itemRows[1].l.text)
check("then N more for the rest", tostring(W.itemRows[5].l.text):find("more") ~= nil, W.itemRows[5].l.text)
d.run.items[3300] = 2
for _, id in ipairs({ 2770, 2840, 2318, 6303, 3358 }) do d.run.items[id] = nil end
MarginRun.refresh()
check("back to normal", tostring(W.itemRows[2] and W.itemRows[2].l.text):find("Grey items") ~= nil)
do   -- a vendor's price is grey, without a word that takes the name's room; an auction house one isn't
  local ah, vendor = W.itemRows[1].v.text, W.itemRows[2].v.text
  check("what a vendor pays: grey", vendor:find(MarginUI.S.grey, 1, true) == 1 and not vendor:find("vendor", 1, true) and not ah:find(MarginUI.S.grey, 1, true), vendor)
  -- the two lines are one dot of the screen each, also in a window of an odd size
  local seen = {}
  local size = GetPhysicalScreenSize
  GetPhysicalScreenSize = function() return 2560, 1440 end
  for i, t in ipairs(W.cut) do t.SetHeight = function(_, h) seen[i] = h end end
  W.GetEffectiveScale = function() return 0.71 end
  MarginRun.refresh()
  local dot = 768 / 1440 / 0.71
  check("both lines as thick as each other: one dot", seen[1] and math.abs(seen[1] - dot) < 1e-9 and seen[1] == seen[2], tostring(seen[1]) .. " " .. dot)
  W.GetEffectiveScale = function() return 1.6 end
  MarginRun.refresh()
  check("three in a big window", math.abs(seen[1] * 1.6 / (768 / 1440) - 3) < 1e-9, seen[1])
  GetPhysicalScreenSize, W.GetEffectiveScale = size, nil
end
-- a long name stops before its price (12/20/2026: "Plate of the Shaman King" ran under "3g 48s vendor")
do
  local long, names = "Plate of the Shaman King of the Very Long Names", C_Item.GetItemInfo
  local hub = MarginTools.MarginHub
  MarginTools.MarginHub = setmetatable({ wide = function(t) return #(plain(t):gsub("|T.-|t", "xx")) * 6 end }, { __index = hub })   -- (the mock measures a coin's code as letters)
  C_Item.GetItemInfo = function(id) if id == 2447 or id == 2770 then return long, nil, 2 end return names(id) end
  d.run.items[2770] = 1
  MarginRun.refresh()
  local a, b for _, r in ipairs(W.itemRows) do if r.l.shown and r.l.text:find(long, 1, true) then if a then b = r else a = r end end end
  check("two long names", a ~= nil and b ~= nil)
  local one, two = a.q.text ~= "" and a or b, a.q.text ~= "" and b or a
  check("every long name ends at the same spot, short of its price", two.l:GetWidth() == 160 and one.l:GetWidth() < 160, two.l:GetWidth())
  check("...and how many there are stays beside it", plain(one.q.text) == "x3" and one.q.point[2] == one.l and one.q.point[3] == "RIGHT" and two.q.text == "", one.q.text)
  C_Item.GetItemInfo = names
  d.run.items[2770] = nil
  MarginTools.MarginHub = hub
  MarginRun.refresh()
  check("a short name: only as wide as it is", W.itemRows[1].l:GetWidth() < 160, W.itemRows[1].l:GetWidth())
end
check("killed bosses use the game's check texture", tostring(W.bossRows[1].v.text):find("ReadyCheck%-Ready") ~= nil, W.bossRows[1].v.text)
-- nothing worth nothing in the loot (01/01/2027: a Scourgestone at "0 silver vendor")
do
  local keep, was = d.run.items, MarginGold.valueOf
  d.run.items = { [12840] = 1 }
  MarginGold.valueOf = function(id) if id == 12840 then return 0, "vendor" end return was(id) end
  MarginRun.refresh()
  check("only things worth nothing: said, not listed", plain(W.itemRows[1].l.text) == "Nothing worth gold yet" and W.itemRows[1].v.text == "" and W.items.text == "", W.itemRows[1].l.text)
  d.run.items = {} MarginRun.refresh()
  check("nothing at all", plain(W.itemRows[1].l.text) == "Nothing looted yet", W.itemRows[1].l.text)
  d.run.items, MarginGold.valueOf = keep, was
  -- another addon's word about the run, on a band
  local bands, say = MarginRun.bands, nil
  MarginRun.bands = { function() error("broken") end, function() return say end }
  MarginRun.refresh() local y0 = W.bossLine.point[3]
  say = "Something" MarginRun.refresh()
  check("its words end before what's at its right", W.band.l.point[1] == "RIGHT" and W.band.l.point[2] == W.band.v and W.band.l.point[3] == "LEFT")
  check("a band: between the clock and the bosses, which move down for it", W.band.shown and W.band.l.text == "Something" and W.bossLine.point[3] < W.band.point[3] and W.bossLine.point[3] < y0 - 20, W.bossLine.point[3] .. " " .. y0)
  MarginRun.bands = bands MarginRun.refresh()
  check("gone: they move back", not W.band.shown and not W.band.l.shown and W.bossLine.point[3] == y0)
end
-- its own size: the corner grip changes only this window
local before = MarginGold.scale()
MarginRun.setScale(W, 1.4)
check("resized on its own", d.runScale == 1.4 and MarginRun.scale() == 1.4 and MarginGold.scale() == before)
MarginRun.setScale(W, 5)
check("size kept within limits", MarginRun.scale() == 2)
check("has a resize corner", W.grip ~= nil)
-- compact view
W.size.scripts.OnClick(W.size)
check("compact: boss count, both numbers, no names and no loot", plain(W.bossLine.text) == "2 of 6 bosses" and W.time.shown and W.tot.shown and not W.bossRows[1].l.shown and not W.itemRows[1].l.shown and not W.cut[1].shown and W.over.shown, W.bossLine.text)
W.size.scripts.OnClick(W.size)
check("back to full", d.runCompact == nil and W.cut[1].shown)
do   -- your best time: across from the clock, and under it at the left in the small size (01/01/2027: it slid over to the items)
  local side
  W.best.SetJustifyH = function(_, j) side = j end
  MarginRun.refresh()
  local full = side
  d.runCompact = true MarginRun.refresh()
  check("the best time: right in full, left in small", full == "RIGHT" and side == "LEFT", tostring(full) .. " " .. tostring(side))
  d.runCompact = nil MarginRun.refresh()
end
-- closed: stays closed for this run, even after a zone change inside
W.close.scripts.OnClick(W.close)
fireAll("ZONE_CHANGED_NEW_AREA")
check("closed stays closed for the run", not W.shown)
SlashCmdList.MARGINSCANNER("tracker")
check("/margin tracker opens it again", W.shown)
-- the timer: running, then stopped at the last boss with a best time kept
check("the clock shows while running, no band without anything to say", W.time.shown and W.time.text:find("^%d+:%d%d$") ~= nil and not W.band.shown, W.time.text)
d.run.secs, d.run.inAt = 1500, time()
for i = 3, 6 do fireAll("BOSS_KILL", i, BOSSES[i]) end
check("last boss down: clear time taken", d.run.clear == 1500, d.run.clear)
check("first clear is the best", d.runBest and d.runBest["Deadmines"] == 1500)
check("cleared: its card in place of the clock and the bosses", W.card.shown and tostring(W.card.word.text):find("cleared") ~= nil and not W.time.shown and not W.bossLine.shown and not W.bar.shown and not W.over.shown)
check("...your first full clear, and the loot stays under it", tostring(W.card.how.text):find("your first full clear", 1, true) ~= nil and not W.tot.shown and W.itemRows[1].l.shown and plain(W.items.text):find("raw gold, ", 1, true) ~= nil, W.items.text)
d.run.secs = 1800   -- time inside keeps counting, the clear time doesn't
MarginRun.refresh()
check("clear time stays put", W.card.time.text == "25:00", W.card.time.text)
d.run.newBest, d.run.oldBest = true, 1630
MarginRun.refresh()
check("your fastest, by how much", tostring(W.card.how.text):find("your fastest, by 2:10", 1, true) ~= nil, W.card.how.text)
d.run.newBest, d.run.oldBest, d.runBest["Deadmines"] = nil, nil, 1440
MarginRun.refresh()
check("slower: by how much", tostring(W.card.how.text):find("1:00 over your fastest", 1, true) ~= nil, W.card.how.text)
d.run.re = true MarginRun.refresh()
check("started over: no best time claimed", W.card.how.text == "" and tostring(W.card.word.text):find("started over") ~= nil)
d.run.re, d.runBest["Deadmines"] = nil, 1500
d.runCompact = true MarginRun.refresh()
check("small: just the card", W.card.shown and not W.tot.shown and not W.itemRows[1].l.shown and not W.items.shown)
d.runCompact = nil MarginRun.refresh()
-- leaving hides it; the chat line when the run is saved
IsInInstance = function() return false, "none" end
fireAll("ZONE_CHANGED_NEW_AREA")
check("hidden outside", not W.shown)
-- (1.9.6) a cleared run is saved as you walk out, not 10 minutes later
local saved = d.runs[#d.runs]
check("the cleared run is saved on leaving", d.run == nil and saved and saved.clear == 1500)
saved.loots, saved.secs = 5, 1800
local line = MarginRun.summary(saved)
check("chat line: clear time, bosses, gold", line:find("Deadmines cleared in 25:00, 6 of 6 bosses") ~= nil and line:find("raw gold") ~= nil, line)
-- a faster clear next time is a new best
local r2 = { i = "Deadmines", id = 36, secs = 1200, items = {}, money = 0, b = {} }
MarginRun.checkClear(r2, 6, 6)
check("faster clear: new best", r2.newBest and r2.oldBest == 1500 and d.runBest["Deadmines"] == 1200)
check("chat line says so", MarginRun.summary(r2):find("new best, was 25:00") ~= nil, MarginRun.summary(r2))
local r3 = { i = "Deadmines", id = 36, secs = 1300, items = {}, money = 0, b = {} }
MarginRun.checkClear(r3, 6, 6)
check("slower clear: best kept", not r3.newBest and d.runBest["Deadmines"] == 1200)
-- 12/20: a dungeon without wings is cleared at its final boss, optional bosses left standing
local bd = { i = "Blackrock Depths", id = 230, secs = 3700, items = {}, money = 0, b = { "High Interrogator Gerstahn", "Lord Roccor" } }
MarginRun.checkClear(bd, 2, 21)
check("BRD: not cleared before the Emperor", bd.clear == nil, bd.clear)
bd.b[#bd.b + 1] = "Emperor Dagran Thaurissan"
MarginRun.checkClear(bd, 3, 21)
check("BRD: the Emperor ends the clear, 3 of 21 down", bd.clear == 3700, bd.clear)
local bd2 = { i = "Blackrock Depths", id = 230, secs = 900, items = {}, money = 0, b = { "Emperor Dagran Thaurissan" } }
MarginRun.checkClear(bd2, 1, nil)
check("the final boss counts even with no boss list from the game", bd2.clear == 900, bd2.clear)
local jail = { i = "Stormwind Stockade", id = 34, secs = 600, items = {}, money = 0, b = { "Hamhock" } }
MarginRun.checkClear(jail, 1, 6)
check("The Stockade isn't over before Bazil Thredd", jail.clear == nil)
jail.b = { "Hamhock", "Bazil Thredd" } MarginRun.checkClear(jail, 2, 6)
check("The Stockade ends with Bazil Thredd, whatever the game calls it", jail.clear == 600, jail.clear)
local rfc = { i = "Ragefire Chasm", id = 389, secs = 700, items = {}, money = 0, b = { "Oggleflint", "Taragaman the Hungerer", "Bazzalan" } }
MarginRun.checkClear(rfc, 3, nil)
check("Ragefire Chasm: all four main bosses", rfc.clear == nil, rfc.clear)
rfc.b[#rfc.b + 1] = "Jergosh the Invoker"
MarginRun.checkClear(rfc, 4, nil)
check("Ragefire Chasm: cleared with the fourth", rfc.clear == 700, rfc.clear)
local other = { i = "Somewhere New", id = 9999, secs = 600, items = {}, money = 0, b = { "A" } }
MarginRun.checkClear(other, 1, 3)
check("a dungeon not listed still needs every boss", other.clear == nil, other.clear)
MarginRun.checkClear(other, 3, 3)
check("... and clears with them all", other.clear == 600, other.clear)
-- turned off: doesn't open
SlashCmdList.MARGINSCANNER("tracker off")
d.run = nil
IsInInstance = function() return true, "party" end
fireAll("PLAYER_ENTERING_WORLD")
check("off: doesn't open", not W.shown)
-- 8 Dec: wings. Blackrock Spire: the first boss tells Lower from Upper; its own bosses, clear and best time.
do
  if d.run then d.run.outAt = 0 d.run.inAt = nil end
  GetInstanceInfo = function() return "Blackrock Spire", "party", 1, "Normal", 10, 0, false, 229 end
  d.run = nil
  fireAll("PLAYER_ENTERING_WORLD")
  MarginRun.show(true)
  MarginRun.refresh()
  check("before a kill: the instance's name", W.title.text == "BLACKROCK SPIRE", W.title.text)
  local _, t0 = MarginRun.bosses()
  check("before a kill: no total (the wing isn't known)", t0 == nil, t0)
  fireAll("BOSS_KILL", 1, "Pyroguard Emberseer")
  MarginRun.refresh()
  check("Upper from its first boss", W.title.text == "UPPER SPIRE", W.title.text)
  local list, total = MarginRun.bosses()
  check("Upper's own six bosses", total == 6 and list[1].killed, total)
  fireAll("BOSS_KILL", 2, "Gyth")   -- an extra kill: listed, not counted toward the six
  local _, t2 = MarginRun.bosses()
  check("extras don't change the total", t2 == 6, t2)
  for _, n in ipairs({ "Solakar Flamewreath", "Goraluk Anvilcrack", "Warchief Rend Blackhand", "The Beast", "General Drakkisath" }) do
    fireAll("BOSS_KILL", 3, n)
  end
  MarginRun.refresh()
  check("cleared at Drakkisath, best kept per wing", d.run.clear ~= nil and d.runBest["Blackrock Spire: Upper"] ~= nil)
  -- Dire Maul North ends at King Gordok, even with the guards standing (a tribute run)
  d.run.outAt = 0 d.run.inAt = nil
  GetInstanceInfo = function() return "Dire Maul", "party", 1, "Normal", 5, 0, false, 429 end
  d.run = nil
  fireAll("PLAYER_ENTERING_WORLD")
  fireAll("BOSS_KILL", 1, "King Gordok")
  MarginRun.refresh()
  check("Dire Maul: North, cleared at King Gordok", W.title.text == "DIRE MAUL: NORTH" and d.run.clear ~= nil, W.title.text)
  check("the run's name in lists", MarginGold.runName(d.run) == "Dire Maul: North")
end
-- 8 Dec: the wing before any boss: by where you're standing, then by what's been learned
do
  d.run.outAt = 0 d.run.inAt = nil
  GetInstanceInfo = function() return "Dire Maul", "party", 1, "Normal", 5, 0, false, 429 end
  d.run = nil
  GetSubZoneText = function() return "Warpwood Quarter" end
  C_Map = C_Map or {}
  C_Map.GetBestMapForUnit = function() return 239 end
  C_Map.GetMapInfo = function() return { name = "Dire Maul" } end
  fireAll("PLAYER_ENTERING_WORLD")
  MarginRun.show(true) MarginRun.refresh()
  check("East from the area's name, before a boss", W.title.text == "DIRE MAUL: EAST", W.title.text)
  local _, t = MarginRun.bosses()
  check("and East's own bosses", t == 4, t)
  -- a boss in another wing wins (and teaches this map)
  fireAll("BOSS_KILL", 1, "Tendris Warpwood")
  MarginRun.refresh()
  check("a boss wins over the area", W.title.text == "DIRE MAUL: WEST", W.title.text)
  check("learned: this map is West", d.wingMaps and d.wingMaps[239] == "Dire Maul: West")
  -- next time, no area name: the learned map says West
  d.run.outAt = 0 d.run.inAt = nil
  d.run = nil
  GetSubZoneText = function() return "" end
  fireAll("PLAYER_ENTERING_WORLD")
  MarginRun.show(true) MarginRun.refresh()
  check("learned map: West as you walk in", W.title.text == "DIRE MAUL: WEST", W.title.text)
end
-- 8 Dec failsafes: a boss seen (by creature id) says the wing; a boss of another wing splits the run; another copy
-- of the dungeon (reset) starts a new run
do
  local guids = {}
  UnitGUID = function(u) return guids[u] end
  local function see(npc, zone)
    guids.target = "Creature-0-1-429-" .. (zone or "77") .. "-" .. npc .. "-" .. math.random(1, 1e6)
    fireAll("PLAYER_TARGET_CHANGED")
  end
  d.run.outAt = 0 d.run.inAt = nil
  d.run = nil
  d.wingMaps = nil
  GetSubZoneText = function() return "" end
  fireAll("PLAYER_ENTERING_WORLD")
  see(11496)   -- Immol'thar, alive
  MarginRun.show(true) MarginRun.refresh()
  check("a West boss seen: West, before a kill", W.title.text == "DIRE MAUL: WEST", W.title.text)
  -- loot something, kill a West boss, then (same visit) a North boss: the West run ends, North starts
  d.run.money = 5000 d.run.loots = 3 d.run.secs = 600
  fireAll("BOSS_KILL", 1, "Prince Tortheldrin")
  local before = #d.runs
  fireAll("BOSS_KILL", 2, "King Gordok")
  check("another wing's boss: the West run is saved", #d.runs == before + 1 and d.runs[#d.runs].w == "Dire Maul: West",
    d.runs[#d.runs] and d.runs[#d.runs].w)
  check("and a new North run starts with that boss", d.run and d.run.b and d.run.b[1] == "King Gordok" and MarginRun.name(d.run) == "Dire Maul: North")
  -- a reset: creatures from another copy, three in a row
  d.run.money = 100 d.run.loots = 1 d.run.secs = 400
  see(14326, "77")
  local n0 = #d.runs
  see(14326, "88") see(14322, "88")
  check("two odd reads: same run", #d.runs == n0)
  see(14321, "88")
  check("never without leaving: same run (no false split mid-run)", #d.runs == n0)
  -- you leave and come back into a reset copy
  IsInInstance = function() return false, "none" end
  fireAll("ZONE_CHANGED_NEW_AREA")
  IsInInstance = function() return true, "party" end
  fireAll("ZONE_CHANGED_NEW_AREA")
  see(14326, "88") see(14322, "88") see(14321, "88")
  check("left and back, three from another copy: a new run", #d.runs == n0 + 1 and d.run and d.run.money == 0, #d.runs - n0)
  -- left and back into the same copy: the run goes on
  d.run.money = 50 d.run.loots = 1
  IsInInstance = function() return false, "none" end
  fireAll("ZONE_CHANGED_NEW_AREA")
  IsInInstance = function() return true, "party" end
  fireAll("ZONE_CHANGED_NEW_AREA")
  local n1 = #d.runs
  see(14326, "99") see(14322, "88") see(14321, "88") see(14323, "88")
  check("same copy after a trip out: same run", #d.runs == n1 and d.run.money == 50)
  -- a wing's boss of another wing while the tracker's name hasn't been worked out (window closed, Quiet mode)
  d.run.outAt = 0 d.run.inAt = nil
  d.run = nil
  fireAll("PLAYER_ENTERING_WORLD")
  d.run.money = 900 d.run.loots = 2 d.run.secs = 300
  table.insert(d.run.b or {}, "x")   -- (no-op guard)
  d.run.b = { "Zevrim Thornhoof" }   -- an East kill, name not worked out (no r.w)
  d.run.w = nil
  local n2 = #d.runs
  fireAll("BOSS_KILL", 9, "Immol'thar")
  check("split even before the name was worked out", #d.runs == n2 + 1 and d.runs[#d.runs].w == "Dire Maul: East"
    and MarginRun.name(d.run) == "Dire Maul: West", d.runs[#d.runs] and d.runs[#d.runs].w)
  -- a client in another language: the instance by its map id
  local r2 = { i = "La Hache-Tripes", id = 429, b = { "King Gordok" } }
  check("by map id, any language", MarginRun.name(r2) == "Dire Maul: North", MarginRun.name(r2))
end
-- a map where two wings' bosses died (one map for the whole dungeon) is never trusted
do
  d.wingMaps = { [500] = "Dire Maul: East" }
  C_Map.GetBestMapForUnit = function() return 500 end
  IsInInstance = function() return true, "party" end
  MarginRun.wingOf({ i = "Dire Maul", id = 429, b = { "Tendris Warpwood" } })
  check("shared map: not trusted", d.wingMaps[500] == false, tostring(d.wingMaps[500]))
  GetSubZoneText = function() return "" end
  local r3 = { i = "Dire Maul", id = 429 }
  check("and no guess from it", MarginRun.name(r3) == "Dire Maul", MarginRun.name(r3))
end
-- a saved run without a boss kill isn't named from where you stand now
do
  GetSubZoneText = function() return "Capital Gardens" end   -- you're in West now
  C_Map.GetBestMapForUnit = function() return 600 end
  local old = { i = "Dire Maul", id = 429, secs = 300 }
  check("saved run: not guessed from here", MarginRun.name(old) == "Dire Maul" and old.wg == nil, MarginRun.name(old))
  local kept = { i = "Dire Maul", id = 429, wg = "Dire Maul: East" }
  check("saved run: keeps its own last guess", MarginRun.name(kept) == "Dire Maul: East")
end
-- the dungeon's own picture behind it while you run (01/01/2027): dark by 190 down, not with the finished card, no lines anywhere
do
  local IT, art = MarginItems, MarginItems and MarginItems.art
  MarginItems = MarginItems or {}
  local crop = MarginItems.artCrop
  MarginItems.art = function(name) return name and "pic:" .. name or nil end
  local shape MarginItems.artCrop = function(_, _, s) shape = s end
  local g = MarginGold.db()
  local was = g.run
  g.run = { i = "Zul'Farrak", id = 209, size = 5, max = 5, start = time() - 60, inAt = time() - 60, money = 0, items = {}, b = {} }
  MarginRun.refresh()
  local seen = {}
  W.scene.SetHeight = function(_, h) seen.h = h end
  W.sceneFile = false
  W.GetHeight = function() return 400 end
  MarginRun.refresh()
  check("the picture is behind it, no taller than 190", W.scene.shown and W.dusk.shown and seen.h == 190 and shape and shape > 1, seen.h)
  W.GetHeight = function() return 120 end
  MarginRun.refresh()
  check("a small window: no taller than it is", seen.h == 116, seen.h)
  g.run.clear = 900
  MarginRun.refresh()
  check("cleared: the card has the picture, not both", W.card.shown and not W.scene.shown and not W.dusk.shown)
  g.run.clear = nil
  MarginItems.art = function() return nil end
  MarginRun.refresh()
  check("a dungeon without one: plain", not W.scene.shown and not W.dusk.shown)
  MarginItems.art, MarginItems.artCrop, g.run, W.GetHeight = art, crop, was, nil
end
done()
