-- Margin Tools: Real Quick (its own addon, needs Margin Tools): counting Reals, whose they were, the road to your item, the windows.
dofile((arg[0]:match("^(.*)/") or ".") .. "/setup.lua")
for _, f in ipairs({ "MarginHub", "MarginHubFan", "MarginHubPages", "MarginHubPlan", "MarginHubTrade", "MarginHubWhere", "MarginHubRaid", "MarginRaidList", "MarginRequests" }) do dofile(ROOT .. "/addon/MarginScanner/" .. f .. ".lua") end
MarginTools = MarginTools or _G
local DIR = ROOT .. "/addon/MarginReals/"

-- ---- the game: a purse, a clock with a daily reset, a dungeon to stand in
local HAVE, LEFT, WHO = 62, 6 * 3600 + 720, "Lina"
local INSIDE, MAP = false, 329
UnitName = function() return WHO end
UnitLevel = function() return 60 end
UnitClass = function() return "Priest", "PRIEST" end
C_CurrencyInfo = { GetCurrencyInfo = function(id) return id == 3469 and { quantity = HAVE, maxQuantity = 165 } or nil end }
C_DateAndTime = { GetSecondsUntilDailyReset = function() return LEFT end }
IsInInstance = function() return INSIDE, INSIDE and "party" or "none" end
GetInstanceInfo = function() return "x", "party", 1, "", 5, 0, false, MAP end
GetServerTime = function() return NOW end
LATER = {}
C_Timer.After = function(s, f) LATER[#LATER + 1] = f end
C_Item.GetItemNameByID = function(id) return NAMES[id] end
C_Item.GetItemIconByID = function(id) return id end
C_Item.RequestLoadItemDataByID = function() end
MarginPrices.dungeons = { ["1:113"] = {
  { "Scholomance", 0, 0, 46, "58-60", 5, 1, {} }, { "Stratholme: Live", 0, 0, 32, "58-60", 5, 1, {} }, { "Sunken Temple", 0, 0, 26, "50-56", 5, 1, {} },
  { "Blackrock Spire: Lower", 0, 0, 60, "55-60", 5, 1, {} }, { "Stratholme: Undead", 0, 0, 35, "58-60", 5, 1, {} }, { "Blackrock Depths", 0, 0, 158, "52-60", 5, 0, {} } },
  ["1:114"] = { { "Blackrock Spire: Upper", 0, 0, 48, "55-60", 10, 1, {} } } }
MarginScannerDB.gold.house = "1:113"
for _, f in ipairs({ "Data", "MarginReals", "Plan", "Window", "Minimal" }) do dofile(DIR .. f .. ".lua") end
local R = REALS
local function ev(...) R.frame.scripts.OnEvent(R.frame, ...) end
local function gain(n) HAVE = HAVE + n ev("CURRENCY_DISPLAY_UPDATE", 3469, HAVE, n) end
local function kill(id, name) ev("ENCOUNTER_END", id, name, 1, 5, 1) ev("BOSS_KILL", id, name) end
local function enter(map) INSIDE, MAP = map ~= nil, map or 0 ev("PLAYER_ENTERING_WORLD") end
local D = R.DUNGEON

-- ---- the data
local sums = { Scholomance = 13, ["Stratholme: Live"] = 8, ["Stratholme: Undead"] = 7, ["Blackrock Spire: Lower"] = 10, ["Blackrock Spire: Upper"] = 6, ["Sunken Temple"] = 6,
  ["Blackrock Depths"] = 11, ["Dire Maul: East"] = 5, ["Dire Maul: West"] = 5, ["Dire Maul: North"] = 3, ["The Shaper's Terrace"] = 10, ["Blackmaw Hold"] = 7 }
local n, ids, twice = 0, {}, 0
for _, d in ipairs(R.DUNGEONS) do
  n = n + 1
  check("Reals in " .. d.key, R.total(d) == sums[d.key], R.total(d))
  for _, b in ipairs(d.bosses) do if ids[b.id] then twice = twice + 1 end ids[b.id] = true end
end
check("twelve dungeons, no boss twice", n == 12 and twice == 0)
for _, cls in ipairs({ "PRIEST", "MAGE", "WARLOCK", "ROGUE", "DRUID", "HUNTER", "SHAMAN", "WARRIOR", "PALADIN" }) do
  local belts, all = 0, R.items(cls)
  for _, x in ipairs(all) do if x[3] == "Belt" then belts = belts + 1 end end
  check("a belt for a " .. cls, belts >= 1 and #all >= 13, belts .. " " .. #all)
end
check("a mage sees no priest's belt", #R.items("MAGE") == 13)

-- ---- what you had before isn't earned; what comes after is
enter(nil)
local c, today = R.me()
check("what you carry at login isn't earned", c.have == 62 and c.total == 0 and next(c.days) == nil)
gain(3)
check("a quest in town: earned, no dungeon", c.total == 3 and c.days[today] == 3 and next(c.got) == nil and next(c.loose) == nil)
HAVE = 62 ev("CURRENCY_DISPLAY_UPDATE", 3469, 62, -3)
check("spending isn't earning", c.spent == 3 and c.total == 3 and c.have == 62)
ev("CURRENCY_DISPLAY_UPDATE", 1191, 5, 5)
check("another currency changes nothing", c.have == 62 and c.total == 3)

-- ---- bosses
enter(329)
kill(480, "Nerub'enkan")
check("killed, nothing yet: still there", not R.has(c, R.BOSS[480]) and R.left(c, D["Stratholme: Undead"]) == 7 and #R.kills() == 1)
gain(1)
check("its Real came: done for today", c.got[480] == 1 and R.left(c, D["Stratholme: Undead"]) == 6 and #R.kills() == 0)
kill(479, "Baroness Anastari") kill(481, "Maleki the Pallid")
gain(1)
check("two dead, one looted: the newest", c.got[481] == 1 and not c.got[479])
gain(1)
check("then the other", c.got[479] == 1 and R.left(c, D["Stratholme: Undead"]) == 4)
kill(482, "Magistrate Barthilas") kill(484, "Baron Rivendare")
gain(3)
check("both looted at once: three Reals for two bosses", c.got[482] == 1 and c.got[484] == 2 and R.left(c, D["Stratholme: Undead"]) == 1, c.got[484])
gain(1)
check("nobody died for this one: it counts for the dungeon", c.loose["Stratholme: Undead"] == 1 and R.left(c, D["Stratholme: Undead"]) == 0)
R.toggle(R.BOSS[483])
check("and your click says whose it was", c.got[483] == 1 and c.loose["Stratholme: Undead"] == nil and R.left(c, D["Stratholme: Undead"]) == 0)
R.toggle(R.BOSS[483])
check("a second click takes it back", not c.got[483] and R.left(c, D["Stratholme: Undead"]) == 1)
-- a boss that gives none: no Reals of its own, and one Real there is no proof
enter(229)
kill(267, "Highlord Omokk") kill(272, "Quartermaster Zigris")
gain(1)
check("Zigris gives none: the Real is Omokk's", c.got[267] == 1 and R.total(D["Blackrock Spire: Lower"]) == 10)
kill(3999, "Somebody New") gain(1)
check("a new boss once: not believed yet, counted for the dungeon", R.total(D["Blackrock Spire: Lower"]) == 10 and c.loose["Blackrock Spire: Lower"] == 1)
-- the Reals first, the kill a moment later
enter(nil) enter(229)
gain(1)
check("Reals before the kill: the dungeon's for now", c.loose["Blackrock Spire: Lower"] == 2)
kill(269, "War Master Voone")
check("and the boss's when it says so", c.got[269] == 1 and c.loose["Blackrock Spire: Lower"] == 1)
enter(nil) enter(229)
R.toggle(R.BOSS[270]) kill(270, "Mother Smolderweb") gain(1)
check("checked off by hand, then it gave one: not counted twice", c.got[270] == 1 and c.loose["Blackrock Spire: Lower"] == nil)
c.loose["Blackrock Spire: Lower"] = 1
enter(nil) enter(229)
kill(268, "Shadow Hunter Vosh'gajin") gain(1)
GT = GT + 30
kill(3999, "Somebody New") gain(1)
check("twice: it's one of them from now on", R.total(D["Blackrock Spire: Lower"]) == 11 and c.got[3999] == 1)
R.db().more, R.db().maybe = {}, {} c.got[3999] = nil R.BOSS[3999] = nil
check("(and forgotten again)", R.total(D["Blackrock Spire: Lower"]) == 10)
-- a boss that gives another number now
enter(429)
kill(368, "King Gordok") gain(4)
check("another number once: had today, the number stays", c.got[368] == 4 and R.worth(R.BOSS[368]) == 3)
c.got[368] = nil enter(nil) enter(429)
kill(368, "King Gordok") gain(4)
check("the second time it's believed", R.worth(R.BOSS[368]) == 4 and R.total(D["Dire Maul: North"]) == 4)
c.got[368] = nil enter(nil) enter(429)
kill(368, "King Gordok") gain(3) c.got[368] = nil enter(nil) enter(429) kill(368, "King Gordok") gain(3)
check("and back to what it was", R.worth(R.BOSS[368]) == 3 and R.db().worth[368] == nil)
-- a wipe is no kill; a fight's number from another place means nothing here
enter(289)
ev("ENCOUNTER_END", 2801, "Darkmaster Gandling", 1, 5, 0)
check("a wipe isn't a kill", #R.kills() == 0)
kill(480, "Nerub'enkan")
gain(1)
check("a number that isn't from here gives nobody a Real", not c.got[2801] and c.loose["Scholomance"] == 1)
c.loose = {}

-- you die before looting, run back in, and /reload on the way: still that boss's
enter(329) c.got = {}
kill(481, "Maleki the Pallid")
enter(nil) NOW = NOW + 400 enter(329) gain(1)
check("looted after running back in: still his", c.got[481] == 1 and next(c.loose) == nil)
kill(479, "Baroness Anastari")
enter(289) enter(329) gain(1)
check("but not once you've been in another dungeon", not c.got[479] and c.loose["Stratholme: Undead"] == 1)
c.loose = {} enter(nil) enter(329)
kill(479, "Baroness Anastari") NOW = NOW + 3700 gain(1)
check("nor an hour later", not c.got[479] and c.loose["Stratholme: Undead"] == 1)
c.loose, c.got = {}, {} NOW = NOW - 4100 enter(nil) enter(329)
check("nothing in it that can't be saved", (function() kill(479, "Baroness Anastari") for _, k in ipairs(c.kills) do for _, v in pairs(k) do if type(v) == "table" then return false end end end return #c.kills == 1 end)())
c.kills = nil
-- a full purse takes only part of it: nothing to learn from
local had = HAVE
for _ = 1, 2 do
  HAVE = 164 ev("PLAYER_ENTERING_WORLD") c.got[484] = nil
  kill(484, "Baron Rivendare") gain(1)
end
check("full up: the Baron counts, and still gives two", c.got[484] == 1 and R.worth(R.BOSS[484]) == 2 and R.db().maybe[484] == nil)
HAVE = had ev("PLAYER_ENTERING_WORLD")
-- an item given back isn't earned
local all, spent = c.total, c.spent
c.spent = 100 gain(100)
check("given back: not earned", c.total == all and c.spent == 0 and next(c.loose) == nil)
HAVE = had ev("PLAYER_ENTERING_WORLD") c.spent, c.got = spent, { [480] = 1 }

-- ---- beside the bosses in the tracker
local r = { id = 329, i = "Stratholme" }
check("had today: no coin, a coin is one still to get", R.note(r, { name = "Nerub'enkan", killed = true }) == nil)
check("still there: a coin each", R.note(r, { name = "Ramstein the Gorger" }) == R.COIN)
c.got[484] = nil
check("the Baron has two", R.note(r, { name = "Baron Rivendare" }) == R.COIN .. R.COIN)
enter(329) kill(484, "Baron Rivendare")
check("dead, and nothing came", R.note(r, { name = "Baron Rivendare", killed = true }):find("none yet", 1, true) ~= nil)
check("a boss that gives none says nothing", R.note(r, { name = "Hearthsinger Forresten" }) == nil and R.note(r, { name = "Stonespine", rare = true }) == nil)
check("a hidden name is never read", (function() issecretvalue = function(v) return v == "Nerub'enkan" end local t = R.note(r, { name = "Nerub'enkan" }) issecretvalue = nil return t == nil end)())
check("the tracker asks us", MarginRun.noteFor(r, { name = "Ramstein the Gorger" }) == R.COIN)
R.db().tracker = false
check("switched off: nothing", MarginRun.noteFor(r, { name = "Ramstein the Gorger" }) == "")
R.db().tracker = nil
C_EncounterJournal = { GetInstanceForGameMap = function(m) return m == 289 and 7 or nil end }
EJ_GetEncounterInfoByIndex = function(i) if i == 1 then return "Dunkelmeister Gandling", "", 1, 1, "", 7, 2801, 289 end end
check("in another language by the fight's number", R.note({ id = 289 }, { name = "Dunkelmeister Gandling" }) == R.COIN)
-- the real tracker draws it
MarginScannerDB.gold.run = { i = "Stratholme", id = 329, start = NOW - 600, inAt = NOW - 600, secs = 0, money = 0, items = {}, b = { "Nerub'enkan" }, size = 5, max = 5 }
enter(329)
GetNumGroupMembers = function() return 5 end
MarginRun.open()
local coins, band = 0, MarginToolsRun.band
for _, o in ipairs(ALLOBJS) do local t = rawget(o, "text") if type(t) == "string" then if t == R.COIN or t == R.COIN .. R.COIN then coins = coins + 1 end end end
check("the dungeon tracker shows them beside the bosses", coins >= 2, coins)
check("its band: how many you've had", band.shown and band.l.text == R.COIN .. " Reals today" and band.v.text == "1 of 7" and band.done == false, tostring(band.l.text) .. " " .. tostring(band.v.text))
do
  local c, was = R.me(), nil
  was, c.got = c.got, {}
  for _, b in ipairs(R.DUNGEON["Stratholme: Undead"].bosses) do c.got[b.id] = R.worth(b) end
  MarginRun.refresh()
  check("all of them: green, and it says you're done here", band.done == true and band.l.text:find("ReadyCheck", 1, true) ~= nil and band.l.text:find("Done with Reals here|r", 1, true) ~= nil and band.v.text:find("7 of 7", 1, true) ~= nil, band.l.text)
  coins = 0 for _, x in ipairs(MarginToolsRun.bossRows) do if x.l.shown and tostring(x.v.text):find("Coin", 1, true) then coins = coins + 1 end end
  check("...and no coin is left standing", coins == 0, coins)
  for _, d in ipairs(R.DUNGEONS) do for _, b in ipairs(R.bosses(d)) do c.got[b.id] = R.worth(b) end end
  MarginRun.refresh()
  check("nothing left anywhere: done for today", band.l.text:find("Done with Reals for today", 1, true) ~= nil and band.v.text == "" and band.done == true, band.l.text)
  c.got = {}
  local lv = c.level c.level = 20 MarginRun.refresh()
  check("too low for its Reals: no band", not band.shown and not band.l.shown) c.level = lv
  R.db().tracker = false MarginRun.refresh()
  check("switched off: no band", not band.shown) R.db().tracker = nil
  c.got = was
end
MarginScannerDB.gold.run = nil
MarginRun.hide()

-- ---- the reset
enter(nil)
NOW = NOW + LEFT + 5 LEFT = 86400 - 5
c = R.me()
check("after the reset every boss is back", next(c.got) == nil and R.left(c, D["Stratholme: Undead"]) == 7 and (R.today()) == today + 1)
check("what you earned yesterday is kept", c.days[today] > 0 and c.days[today + 1] == nil)
local was = today + 1
LEFT = 3600 NOW = NOW + 86400 - 5 - 3600
check("the same day all day", (R.today()) == was)
C_DateAndTime = nil
check("no reset time from the game: still a day", type((R.today())) == "number")
C_DateAndTime = { GetSecondsUntilDailyReset = function() return LEFT end }

-- the game naming a wrong time doesn't end the day
c = R.me() c.got[479] = 1
for _, bad in ipairs({ 0, 100, 86400, 90000, -5 }) do LEFT = bad R.me() end
check("a wrong reset time: today's bosses stay, and so does the countdown", c.got[479] == 1 and (R.today()) == was and select(2, R.today()) == 3600, select(2, R.today()))
LEFT = 3600
-- after midnight the next day starts on this same date
local realdate, realtime = date, time
time = function(t) return t and realtime(t) or NOW end
date = function(f, t) return os.date("!" .. f, (t or NOW)) end
local at = NOW
NOW = 1798855200   -- a Saturday, 02:00
R.db().clock = {} LEFT = 6 * 3600
check("2 in the morning: the next day is still this date", R.dayName(1) == "Today" and R.dayName(2) == "After the reset" and R.dayName(3) == "Tomorrow" and R.dayName(4) == "Monday", R.dayName(2) .. R.dayName(3) .. R.dayName(4))
NOW, LEFT = NOW + 18 * 3600, 12 * 3600
check("8 in the evening: tomorrow is tomorrow", R.dayName(2) == "Tomorrow" and R.dayName(3) == "Monday", R.dayName(3))
NOW, LEFT, date, time = at, 3600, realdate, realtime
R.db().clock = {}
UnitLevel = function() return 5 end R.count()
c.level = 5
check("a low character has none left today", R.leftAll(c, (R.today())) == 0)
c.level = 60 UnitLevel = function() return 60 end

-- ---- the road (the mockup's own example: 62 of 100, Upper Spire done, half of Undead done)
HAVE = 62 enter(nil)
c, today = R.me()
c.have = 62
for _, id in ipairs({ 3062, 3063, 3068, 3069, 479, 480, 481 }) do c.got[id] = R.worth(R.BOSS[id]) end
R.save(272394)
local road = R.road(c)
check("38 to go", road.need == 38 and road.cost == 100 and road.name == "Penitent's Cinch")
check("by itself: the soonest at two hours a day or less", road.days == 2 and road.plan.enough, road.days)
local p = road.plan
local function days(q) local o = {} for i, d in ipairs(q.days) do local t = {} for _, x in ipairs(d.runs) do t[#t + 1] = x.x.d.key end o[i] = table.concat(t, "+") end return table.concat(o, " | ") end
check("Scholomance and Sunken Temple, both days", days(p) == "Scholomance+Sunken Temple | Scholomance+Sunken Temple", days(p))
check("1 h 12 min a day, exactly 100", p.days[1].mins == 72 and p.days[2].mins == 72 and p.days[2].after == 100 and R.time(72) == "1 h 12 min")
check("today: five runs, 3 h 19 min", road.now and road.now.runs == 5 and R.time(road.now.mins) == "3 h 19 min", road.now and R.time(road.now.mins))
check("no times: not in the plan, but in the list", (function() for _, x in ipairs(road.list) do if x.d.key == "Blackmaw Hold" then return x.mins == nil and x.left == 7 end end end)())
check("a time another market's list has", (R.minutes(D["Blackrock Spire: Upper"])) == 48)
check("best for your time first, done last", road.list[1].d.key == "Scholomance" and road.list[#road.list].d.key == "Blackrock Spire: Upper")
R.by(1)
check("today is today", R.road(c).days == 1)
R.by(2)
NOW = NOW + LEFT + 5 LEFT = 86400 - 5
c = R.me() c.by = c.by
check("tomorrow, a day later, is today", R.road(c).days == 1)
NOW = NOW + 5 * 86400 R.db().clock = {}
c = R.me() c.by = c.by
check("a day that's long past: the soonest that fits again", R.road(c).days == 2, R.road(c).days)
c.by = nil
R.skip(D["Scholomance"], true)
check("a skipped dungeon isn't in the road", not days(R.road(c).plan):find("Scholomance", 1, true) and R.leftAll(c, (R.today())) == 78, R.leftAll(c, (R.today())))
R.skip(nil)
check("and back", next(c.skip) == nil)
-- your own time wins over other players'
MarginScannerDB.gold.runs = { { id = 289, i = "Scholomance", clear = 30 * 60 }, { id = 289, i = "Scholomance", clear = 40 * 60 }, { id = 289, i = "Scholomance", clear = 90 * 60, re = true }, { id = 329, w = "Stratholme: Live", clear = 20 * 60 } }
local m, whose = R.minutes(D.Scholomance)
check("your own usual time", m == 35 and whose == "yours", m)
check("one clear isn't a usual time", (R.minutes(D["Stratholme: Live"])) == 32)
MarginScannerDB.gold.runs = {}
UnitLevel = function() return 51 end R.count()
check("too low for it: not in the road", (function() for _, x in ipairs(R.list(c)) do if x.d.key == "Scholomance" then return x.low end end end)())
UnitLevel = function() return 60 end R.count()

check("nothing new: the same road, not worked out again", R.road(c) == R.road(c))
-- the plan against every possible choice, on small random lists
math.randomseed(7)
local wrong = 0
for _ = 1, 400 do
  local list = {}
  for i = 1, math.random(1, 4) do
    local t = math.random(1, 13)
    list[i] = { i = i, d = { key = "d" .. i }, total = t, left = math.random() < 0.4 and math.random(0, t) or t, mins = math.random(10, 90) }
  end
  local ds, need = math.random(1, 2), math.random(1, 40)
  local units = {}
  for day = 1, ds do for _, x in ipairs(list) do local v = day == 1 and x.left or x.total if v > 0 then units[#units + 1] = { v, x.mins + 5 } end end end
  local best
  for mask = 0, 2 ^ #units - 1 do
    local sum, cost, k = 0, 0, mask
    for _, u in ipairs(units) do if k % 2 == 1 then sum, cost = sum + u[1], cost + u[2] end k = math.floor(k / 2) end
    if sum >= need and (not best or cost < best) then best = cost end
  end
  local q = R.plan(list, need, ds, 0)
  local seen, ok = {}, true
  for i, d in ipairs(q.days) do for _, x in ipairs(d.runs) do
    if seen[i .. x.x.d.key] or x.n > (i == 1 and x.x.left or x.x.total) then ok = false end
    seen[i .. x.x.d.key] = true
  end end
  if (best ~= nil) ~= q.enough or best and (q.mins + 5 * q.runs ~= best or q.sum < need) or not ok then wrong = wrong + 1 end
end
check("the plan is always the quickest there is, each dungeon once a day", wrong == 0, wrong)

-- ---- bought, the shop's own prices, crates
R.save(272394)
HAVE = 104 ev("CURRENCY_DISPLAY_UPDATE", 3469, 104, 42)
check("enough", R.road(c).done == true)
HAVE = 4 ev("CURRENCY_DISPLAY_UPDATE", 3469, 4, -100)
BAG[272394] = 1 ev("BAG_UPDATE_DELAYED")
check("bought: the goal is done", c.goal == nil and c.bought == 272394)
UnitGUID = function() return "Creature-0-1-0-1-227853-000" end
GetMerchantNumItems = function() return 3 end
GetMerchantItemLink = function(i) return ({ "|Hitem:272394::|h[x]|h", "|Hitem:272406::|h[x]|h", "|Hitem:293714::|h[x]|h" })[i] end
GetMerchantItemCostInfo = function() return 1 end
GetMerchantItemCostItem = function(i) return 1, ({ 90, 75, 5 })[i], "|cffffffff|Hcurrency:3469:0|h[Real]|h|r" end
ev("MERCHANT_SHOW")
check("his own price wins", R.cost(272394) == 90 and R.cost(272406) == 75 and R.db().cost[272406] == nil and R.cost(293714) == 5)
R.db().cost = {}
check("no crates yet: no number", R.crateWorth() == nil)
BAG[293714] = 3 ev("BAG_UPDATE_DELAYED")
GetNumLootItems = function() return 1 end
GetLootSourceInfo = function() return "Item-1-0-400" end
GetLootSlotLink = function() return "|Hitem:2447::|h[Peacebloom]|h" end
GetLootSlotInfo = function() return 1, "Peacebloom", 4 end
for k = 2, 0, -1 do ev("LOOT_READY") BAG[293714] = k ev("BAG_UPDATE_DELAYED") end
local worth, from = R.crateWorth()
check("three crates of four herbs: what four herbs are worth", from == 3 and worth == 4 * MarginGold.valueOf(2447) and worth > 0, worth)
BAG[293714] = 2 ev("BAG_UPDATE_DELAYED") BAG[293714] = 1 ev("BAG_UPDATE_DELAYED")
check("a crate that just left your bags wasn't opened", select(2, R.crateWorth()) == 3)

-- ---- the windows, every page in every state
local function text(f) local t = {} for _, o in ipairs(f) do t[#t + 1] = tostring(o.text or "") end return table.concat(t, "\n") end
HAVE = 62 c.have = 62 c.bought = nil R.save(272394) c.got = {}
R.open("road")
local win, small, P = R.windows()
check("it opens", win and win:IsShown())
check("your item on top", win.card.name.text:find("Penitent's Cinch", 1, true) and win.card.sub.text:find("62 of 100", 1, true))
check("the first step", P.road.steps[1]:IsShown() and P.road.steps[1].name.text == "Scholomance" and P.road.steps[1].n.text == "+13" and P.road.steps[1].after.text == "75 of 100", P.road.steps[1].after.text)
for _, k in ipairs({ 1, 2, 3, 7 }) do R.by(k) end
check("three runs in a week: each as a picture", P.road.steps[3]:IsShown() and not P.road.steps[4]:IsShown() and not rawget(P.road.rests, 1))
c.have = 0 R.save(272437) R.by(7)
check("more than four: the first day as pictures, the rest a line a day", P.road.steps[1]:IsShown() and P.road.rests[1]:IsShown() and P.road.rests[1].name.text == "Tomorrow")
R.by(1) HAVE = 0 c.have = 0
R.save(272437) R.by(1)
check("too much for one day says so", P.road.last.t.text:find("Give it more days", 1, true) ~= nil, P.road.last.t.text)
R.page("dungeons")
P = select(3, R.windows())
P.dungeons.rows[1].scripts.OnClick(P.dungeons.rows[1])
check("a click shows its bosses", P.dungeons.bosses[13] and P.dungeons.bosses[13]:IsShown())
local b1 = P.dungeons.bosses[1]
b1.scripts.OnClick(b1)
check("a click on a boss checks it off", c.got[b1.b.id] == 1 and P.dungeons.rows[1].x.left <= 13)
P.dungeons.rows[1].scripts.OnClick(P.dungeons.rows[1])
R.page("spend")
P = select(3, R.windows())
check("fourteen things a priest can use, and no item in mind", P.spend.cells[15]:IsShown() and P.spend.cells[15].id == "most" and not rawget(P.spend.cells, 16))
P.spend.cells[3].scripts.OnClick(P.spend.cells[3])
check("a click picks it and shows the road", c.goal == P.spend.cells[3].id and select(4, R.windows()) == "road")
R.save("most")
check("no item: the road to a full purse", R.road(c).cost == 165)
R.save(nil)
P = select(3, R.windows())
check("nothing picked: it asks", P.road.none:IsShown() and P.road.none.text:find("each one once a day", 1, true) and P.road.pick:IsShown())
WHO = "Bram" HAVE = 158 enter(nil)
R.page("earned")
P = select(3, R.windows())
check("your characters, this one first", P.earned.rows[1].name.text:find("Bram", 1, true) and P.earned.rows[2].name.text:find("Lina", 1, true) and P.earned.rows[1].sub.text:find("close to full", 1, true), P.earned.rows[2] and P.earned.rows[2].name.text)
WHO = "Lina" HAVE = 62 enter(nil)
R.save(272394)
R.small(true)
win, small = R.windows()
check("small: the big one goes", small:IsShown() and not win:IsShown() and R.me().small == true)
check("today's runs in it", small.what.text == "Today" and small.rows[1]:IsShown() and small.n.text == "62")
small.fold.scripts.OnClick(small.fold)
check("folded to a line", R.db().fold == true and not small.rows[1]:IsShown() and small.go.text:find("38 to go", 1, true))
small.fold.scripts.OnClick(small.fold)
small:Hide()
enter(nil)
check("still up after a /reload", small:IsShown())
R.open()
check("Everything: the big one again", select(1, R.windows()):IsShown() and not small:IsShown() and R.me().small == nil)
-- the ways in
check("/margin reals", MarginCommands.reals ~= nil)
-- which of the two: asked once
win:Hide()
MarginCommands.reals.run("")
local mini, ask = R.minimal()
check("the first time it asks", ask and ask:IsShown() and not win:IsShown() and not mini and R.db().mode == nil)
MarginCommands.reals.run("")
check("the command closes the question, nothing picked", not ask:IsShown() and R.db().mode == nil)
MarginCommands.reals.run("small")
check("also for the small one", ask:IsShown())
ask.deep.go.scripts.OnClick(ask.deep.go)
check("In depth: the big window, kept", win:IsShown() and not ask:IsShown() and R.db().mode == "deep" and select(4, R.windows()) == "road")
MarginCommands.reals.run("")
check("the command closes it too", not win:IsShown())
MarginCommands.reals.run("")
check("and opens it without asking", win:IsShown() and not ask:IsShown())

-- ---- Minimal
c, today = R.me()
c.got, c.loose, c.hand, c.first = {}, {}, nil, today - 3
win.min.scripts.OnClick(win.min)
mini = R.minimal()
check("the word beside the x: Minimal, the big one goes", mini:IsShown() and not win:IsShown() and not small:IsShown() and R.db().mode == "min" and c.small == true)
local function rows() local t = {} for _, b in ipairs(mini.rows) do if b:IsShown() then t[#t + 1] = b end end return t end
local function bosses() local t = {} for _, b in ipairs(mini.bosses) do if b:IsShown() then t[#t + 1] = b end end return t end
local function find(k) for _, b in ipairs(rows()) do if b.key == k then return b end end end
local function click(b) b.scripts.OnClick(b) end
local function sum() local n = 0 for _, b in ipairs(rows()) do n = n + (tonumber(b.n.text) or 0) end return n end
check("all twelve, adding up to what it says", #rows() == 12 and sum() == R.leftAll(c, today) and mini.left.text:find(tostring(sum()), 1, true) and mini.n.text == "62", #rows() .. " " .. sum())
check("the best for your time first, no bosses, no dungeon's line", rows()[1].key == "Scholomance" and #bosses() == 0 and not mini.line:IsShown() and not mini.all:IsShown() and not mini.hint:IsShown())
local order = {}
for i, b in ipairs(rows()) do order[i] = b.key end
click(find("Stratholme: Undead"))
check("a click shows its bosses under it", #bosses() == 6 and bosses()[6].name.text == "Baron Rivendare" and #rows() == 12)
for i = 1, 5 do click(bosses()[i]) end
local same = true
for i, b in ipairs(rows()) do if order[i] ~= b.key then same = false end end
check("checking bosses off moves no row", same and find("Stratholme: Undead").n.text == "2" and sum() == R.leftAll(c, today))
click(bosses()[6])
local function ticked(k) local b = find(k) return b ~= nil and b.done:IsShown() and b.n.text == "" and not b.coin:IsShown() end
local checks = 0
for _, b in ipairs(bosses()) do if b.done:IsShown() and not (b.coins[1] and b.coins[1]:IsShown()) then checks = checks + 1 end end
check("all six: a green check each, and one for the dungeon", ticked("Stratholme: Undead") and checks == 6 and not rows()[1].done:IsShown())
click(bosses()[6])
check("so a wrong click can be taken back", find("Stratholme: Undead").n.text == "2" and not find("Stratholme: Undead").done:IsShown() and not bosses()[6].done:IsShown() and bosses()[6].coins[2]:IsShown())
click(bosses()[6])
click(find("Stratholme: Undead"))
same = #rows() == 12
for i, b in ipairs(rows()) do if order[i] ~= b.key then same = false end end
check("closed: it stays where it was, with its check", same and ticked("Stratholme: Undead") and #bosses() == 0)
-- in a dungeon
enter(289)
check("in Scholomance: only that, its bosses, the rest in a line", #rows() == 1 and rows()[1].name.text == "Scholomance" and #bosses() == 13 and mini.more:IsShown()
  and mini.more.text:find(tostring(R.leftAll(c, today) - 13), 1, true) and mini.all:IsShown() and not mini.only:IsShown(), mini.more.text)
kill(2804, "Jandice Barov") gain(1)
check("looted: checked off by itself", rows()[1].n.text == "12" and bosses()[2].name.text:find("Jandice Barov", 1, true) and c.got[2804] == 1 and mini.n.text == "63")
click(mini.all)
check("Show all: the whole list, and back", #rows() == 12 and #bosses() == 0 and mini.only:IsShown() and not mini.more:IsShown())
click(mini.only)
check("only this one again", #rows() == 1 and #bosses() == 13)
click(mini.all) enter(nil)
check("outside: the whole list, no line under it", #rows() == 12 and not mini.line:IsShown() and not mini.only:IsShown())
-- a place with several dungeons, before it's known which one this is
c.last, c.lastAt = nil, nil
enter(429)
check("Dire Maul, which part isn't known yet: its three", #rows() == 3 and find("Dire Maul: East") and find("Dire Maul: North") and #bosses() == 0 and mini.all:IsShown())
check("nothing found out yet", R.miniMoved() == false)
c.last, c.lastAt = "Dire Maul: West", NOW
check("found out: the clock sees it", R.miniMoved() == true)
R.changed()
check("that part by itself", #rows() == 1 and rows()[1].key == "Dire Maul: West" and #bosses() == 5 and not R.miniMoved())
c.loose["Dire Maul: West"] = 2
R.changed()
check("Reals nobody was found for: it asks whose", mini.note:IsShown() and mini.note.text:find("2 Reals", 1, true) and rows()[1].n.text == "3")
c.loose = {} c.skip["Dire Maul: West"] = true
enter(nil)
check("one you left out of your road still gives Reals: it's in the list and counted", find("Dire Maul: West") and sum() == R.leftAll(c, today, true) and sum() == R.leftAll(c, today) + 5
  and mini.left.text:find(tostring(sum()), 1, true))
c.skip = {}
-- done with one part, on to the next
c.got = {} for _, b in ipairs(D["Stratholme: Live"].bosses) do c.got[b.id] = R.worth(b) end
c.last, c.lastAt = "Stratholme: Live", NOW
MarginScannerDB.gold.run = nil
enter(329)
check("Live is finished: both parts, so Undead is there", #rows() == 2 and find("Stratholme: Undead") and ticked("Stratholme: Live") and mini.all:IsShown(), #rows())
MarginScannerDB.gold.run = { id = 329, w = "Stratholme: Undead" }
R.changed()
check("the dungeon tracker has you in Undead: that one", #rows() == 1 and rows()[1].key == "Stratholme: Undead" and #bosses() == 6)
MarginScannerDB.gold.run = nil
for _, b in ipairs(D["Stratholme: Undead"].bosses) do c.got[b.id] = R.worth(b) end
R.changed()
check("both finished: the last one, ticked", #rows() == 1 and ticked("Stratholme: Live"))
enter(nil)
-- folded, nearly full, full, nothing left, too low, the first day
mini.fold.scripts.OnClick(mini.fold)
check("Minimal folded to a line", #rows() == 0 and mini.left.text:find("left today", 1, true) ~= nil and not mini.reset:IsShown())
mini.fold.scripts.OnClick(mini.fold)
HAVE = 158 ev("CURRENCY_DISPLAY_UPDATE", 3469, 158, 95)
check("nearly full: said instead of the clock", mini.reset.text:find("165 at most", 1, true) ~= nil)
HAVE = 165 ev("CURRENCY_DISPLAY_UPDATE", 3469, 165, 7)
check("full", mini.reset.text:find("full, spend some", 1, true) ~= nil)
HAVE = 62 ev("CURRENCY_DISPLAY_UPDATE", 3469, 62, -103)
c.first = today R.changed()
check("the first day: how to say what you ran before", mini.hint:IsShown()) c.first = today - 3
local was = c.got
c.got = {} for _, d in ipairs(R.DUNGEONS) do for _, b in ipairs(R.bosses(d)) do c.got[b.id] = R.worth(b) end end
R.changed()
local all12 = #rows() == 12
for _, b in ipairs(rows()) do if not b.done:IsShown() then all12 = false end end
check("everything done: twelve checks, and it says so", all12 and not mini.note:IsShown() and mini.left.text:find("All done today", 1, true) ~= nil)
c.got = was
local lvl = UnitLevel
UnitLevel = function() return 30 end R.count() R.changed()
check("too low: from where on", #rows() == 0 and not mini.left.text:find("All done", 1, true) and mini.note.text:find("Sunken Temple", 1, true) and mini.note.text:find("level 48", 1, true), mini.note.text)
-- in between: what you can do is done, others are still to come
c.got = {} for _, d in ipairs(R.DUNGEONS) do for _, b in ipairs(R.bosses(d)) do c.got[b.id] = R.worth(b) end end
UnitLevel = function() return 54 end R.count() R.changed()
check("level 54, all done: says so, not a later dungeon", mini.left.text:find("All done today", 1, true) ~= nil and not mini.note:IsShown() and #rows() > 0 and #rows() < 12, mini.left.text)
c.got = {} R.changed()
local before = #rows()
UnitLevel = lvl ev("PLAYER_LEVEL_UP", 60)
check("a level up while it's open: the list and the number go together", #rows() > before and sum() == R.leftAll(c, today) and mini.left.text:find(tostring(sum()), 1, true))
R.count() R.changed()
-- dropped somewhere else: held by its top, so a dungeon that opens grows down
mini.GetLeft, mini.GetTop = function() return 300.4 end, function() return 500.2 end
mini.scripts.OnDragStop(mini) mini.hooks.OnDragStop(mini)
local p = MarginScannerDB.gold.pos.realsMinimal
check("held and kept by its top left", p and p[1] == "TOPLEFT" and p[2] == "BOTTOMLEFT" and p[3] == 300 and p[4] == 500)
-- up after a /reload, closed by the command, switched back
mini:Hide() enter(nil)
check("still up after a /reload", mini:IsShown() and not win:IsShown() and not small:IsShown())
MarginCommands.reals.run("")
check("the command closes it, and it stays closed", not mini:IsShown() and c.small == nil)
enter(nil)
check("closed after a /reload too", not mini:IsShown())
MarginCommands.reals.run("small")
check("small is Minimal here", mini:IsShown() and not small:IsShown())
mini.fold.scripts.OnClick(mini.fold)
mini.deep.scripts.OnClick(mini.deep)
check("In depth: the other way", win:IsShown() and not mini:IsShown() and R.db().mode == "deep" and c.small == nil)
R.small(true)
check("made small, the in-depth one stays the in-depth one, not folded", small:IsShown() and not mini:IsShown() and R.db().fold == nil)
small.min.scripts.OnClick(small.min)
check("never two at once", mini:IsShown() and not small:IsShown() and not win:IsShown())
R.mode("deep") win:Hide()
local inMenu, inSet = false, false
for _, x in ipairs(MarginMinimap.MENU) do if x and x[1] == "Real Quick" then inMenu = true end end
for _, g in ipairs(MarginSettings.GROUPS) do for _, x in ipairs(g[2]) do if x.label == "Reals beside the bosses" then inSet = x end end end
check("in the minimap menu and in Settings", inMenu and inSet)
inSet.set(nil, false) check("the switch", inSet.get() == false and MarginRun.noteFor({ id = 329 }, { name = "Ramstein the Gorger" }) == "") inSet.set(nil, true)
MarginCommands.reals.run("small") MarginCommands.reals.run("small")
local broke = 0
for i = 1, math.min(40, #LATER) do if not pcall(LATER[i]) then broke = broke + 1 end end
check("the countdown runs", broke == 0)

-- ---- the card a finished dungeon leaves (01/01/2027): all of them with a check, or how many and whose are missing
do
  local c, run = R.me(), { id = 329, w = "Stratholme: Undead", wing = "Stratholme: Undead", clear = 1502 }
  local name = MarginRun.name
  MarginRun.name = function(r) return r.as or "Stratholme: Undead" end
  local keepGot, keepKills, keepLoose = c.got, c.kills, c.loose
  c.got, c.kills, c.loose = {}, {}, {}
  local BOSSES = R.DUNGEON["Stratholme: Undead"].bosses
  for _, b in ipairs(BOSSES) do c.got[b.id] = R.worth(b) end
  local t, under = MarginRun.cardNote(run)
  check("card: every one of them, with a check", t:find("ReadyCheck", 1, true) ~= nil and t:find("All 7 Reals", 1, true) ~= nil and under == "", t)
  c.got[BOSSES[6].id] = nil
  t, under = MarginRun.cardNote(run)
  check("card: one boss short, and which", t:find("5 of 7 Reals", 1, true) ~= nil and not t:find("ReadyCheck", 1, true) and under == "Still there: Baron Rivendare", t .. " / " .. tostring(under))
  c.got[BOSSES[1].id], c.got[BOSSES[2].id] = nil, nil
  t, under = MarginRun.cardNote(run)
  check("card: three short", t:find("3 of 7 Reals", 1, true) ~= nil and under == "Still there: Baroness Anastari, Nerub'enkan and 1 more", under)
  local was, inst = IsInInstance, GetInstanceInfo
  IsInInstance = function() return true, "party" end
  GetInstanceInfo = function() return "Stratholme", "party", 1, "", 5, 0, false, 329 end
  c.kills = { { id = BOSSES[6].id, name = "Baron Rivendare", map = 329, at = GetServerTime and GetServerTime() or time() } }
  t, under = MarginRun.cardNote(run)
  check("card: dead but not looted comes first", under == "Not looted yet: Baron Rivendare", under)
  IsInInstance, GetInstanceInfo = was, inst
  check("card: a dungeon without any says nothing", MarginRun.cardNote({ as = "The Deadmines", clear = 900 }) == nil)
  inSet.set(nil, false) check("card: switched off with the coins", MarginRun.cardNote(run) == nil) inSet.set(nil, true)
  c.got, c.kills, c.loose = keepGot, keepKills, keepLoose
  MarginRun.name = name
end

-- ---- how big its windows are (01/01/2027: "pretty small on 1440p")
do
  local w = R.windows()
  local at, got = 1, {}
  w.GetScale = function() return at end
  w.SetScale = function(_, v) at = v got[#got + 1] = v end
  w.GetLeft, w.GetTop = function() return 100 end, function() return 500 end
  local tall = UIParent.GetHeight
  UIParent.GetHeight = function() return 1200 end
  check("a quarter bigger than the rest of Margin", R.size("reals") == 1.25 * MarginGold.scale(), R.size("reals"))
  MarginGold.setScale(1.2)
  check("the size in Margin's settings moves it at once", math.abs(at - 1.5) < 1e-9, at)
  check("held by its top left corner", w.point[1] == "TOPLEFT" and math.abs(w.point[4] * at - 100) < 1e-6 and math.abs(w.point[5] * at - 500) < 1e-6, tostring(w.point[4]))
  MarginGold.setScale(1)
  R.db().size = { reals = 2 }
  check("its own size, from its corner", R.size("reals") == 1200 / 640 and R.size("realsSmall") == 1.15, R.size("reals"))
  UIParent.GetHeight = function() return 768 end
  check("never taller than the screen", R.size("reals") == 768 / 640, R.size("reals"))
  R.db().size = nil
  UIParent.GetHeight = tall
  w.GetScale, w.SetScale, w.GetLeft, w.GetTop = nil, nil, nil, nil
end

-- ---- with an older Margin Tools: one line, and nothing breaks
local keep = MarginTools
MarginTools = nil REALS = nil
CHAT = {}
for _, f in ipairs({ "Data", "MarginReals", "Plan", "Window", "Minimal" }) do dofile(DIR .. f .. ".lua") end
fireAll("PLAYER_LOGIN")
local told = false
for _, t in ipairs(CHAT) do if t:find("needs Margin Tools 2.1", 1, true) then told = true end end
check("an older Margin Tools: it says so", told and REALS.off == true)
MarginTools = keep
done()
