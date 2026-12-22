-- A new dungeon run without leaving (12/22/2026): Lower then Upper, Live then Undead. "Start Undead" after a cleared wing
-- is a full run of its own; "Start over" partway never counts as one; a clock can't start after you began clearing.
dofile((arg[0]:match("^(.*)/") or ".") .. "/setup.lua")
local guid
UnitGUID = function() return guid end
local area = ""
GetSubZoneText = function() return area end
GetMinimapZoneText = function() return "" end
local id, name = 329, "Stratholme"
GetInstanceInfo = function() return name, "party", 1, "", 5, 0, false, id end
fireAll("PLAYER_LOGIN")
local d = MarginGold.db()
local LIVE = { "The Unforgiven", "Timmy the Cruel", "Malor the Zealous", "Cannon Master Willey", "Archivist Galford", "Balnazzar" }
local UNDEAD = { "Magistrate Barthilas", "Nerub'enkan", "Baroness Anastari", "Maleki the Pallid", "Ramstein the Gorger", "Baron Rivendare" }
local function pass(s) NOW = NOW + s GT = GT + s end
local function go(inside) IsInInstance = function() return inside, inside and "party" or "none" end fireAll("ZONE_CHANGED_NEW_AREA") end
local function kill(list, s) for i, b in ipairs(list) do pass(s) d.run.loots = 1 fireAll("BOSS_KILL", i, b) end end
local function fights(where, n) local was = area area = where for _ = 1, n or 3 do fireAll("PLAYER_REGEN_DISABLED") end area = was end
local function see(copy) guid = "Creature-0-1-" .. id .. "-" .. copy .. "-1-" .. math.random(1, 1e6) fireAll("PLAYER_TARGET_CHANGED") end
local function fresh(copy) go(false) d.run, d.part, d.runs, d.runBest = nil, nil, {}, nil pass(100) go(true) see(copy) end
local function W() return MarginToolsRun end

-- Live, then the button, then Undead
fresh("5")
check("no button before the clear", MarginRun.nextLabel(d.run) == nil)
MarginRun.show(true)
check("Start over shows during a run", W().over:IsShown())
kill(LIVE, 100)
MarginRun.refresh()
check("cleared: Start Undead", MarginRun.nextLabel(d.run) == "Start Undead" and W().next:IsShown() and not W().over:IsShown(), MarginRun.nextLabel(d.run))
pass(200)
W().next.scripts.OnClick(W().next)
check("Live saved as a full clear", #d.runs == 1 and d.runs[1].w == "Stratholme: Live" and d.runs[1].clear == 600, d.runs[1] and d.runs[1].clear)
check("a new clock from now, named Undead", MarginRun.secs(d.run) == 0 and MarginRun.name(d.run) == "Stratholme: Undead", MarginRun.name(d.run))
check("nothing carried over", d.run.money == 0 and next(d.run.items) == nil and d.run.b == nil)
check("the party's clock is from now too", d.run.pin == NOW)
pass(50) fireAll("BOSS_KILL", 9, "Timmy the Cruel")
check("a boss of the finished wing changes nothing", d.run.b == nil and #d.runs == 1)
kill(UNDEAD, 100)
check("Undead cleared on its own clock", d.run.clear == 650, d.run.clear)
check("best time kept for each", d.runBest["Stratholme: Live"] == 600 and d.runBest["Stratholme: Undead"] == 650)
MarginRun.refresh()
check("nothing left to start", MarginRun.nextLabel(d.run) == nil and not W().next:IsShown())
go(false)
check("both saved, no working notes", #d.runs == 2 and d.runs[2].clear == 650 and not (d.runs[2].past or d.runs[2].fought or d.runs[2].pinned or d.runs[2].re))

-- Undead's streets cleared before Live's last boss, then the button: the clock goes back to the first of those fights
fresh("6")
kill({ LIVE[1], LIVE[2] }, 100)
fights("Slaughter Square")   -- at 200 seconds
pass(400) kill({ LIVE[3], LIVE[4], LIVE[5], LIVE[6] }, 100)
pass(60) MarginRun.next()
check("cleared ahead: that time counts", MarginRun.secs(d.run) == 860, MarginRun.secs(d.run))
check("the party's clock too", d.run.pin == NOW - 860, NOW - d.run.pin)
-- the same without the button: the next wing's first boss tells
fresh("7")
fights("Slaughter Square") pass(100) kill(LIVE, 100) pass(30) fireAll("BOSS_KILL", 1, UNDEAD[1])
check("without the button as well", MarginRun.secs(d.run) == 730 and MarginRun.name(d.run) == "Stratholme: Undead", MarginRun.secs(d.run))
-- one stray pull doesn't
fresh("8")
fights("Slaughter Square", 1) pass(100) kill(LIVE, 100) MarginRun.next()
check("a stray pull doesn't count", MarginRun.secs(d.run) == 0, MarginRun.secs(d.run))

-- Start over partway: two clicks, saved, and never a full clear
fresh("9")
kill({ LIVE[1] }, 300)
MarginRun.show(true)
W().over.scripts.OnClick(W().over)
check("the first click only asks", #d.runs == 0 and W().over.t.text == "Save it and start over?", W().over.t.text)
W().over.scripts.OnClick(W().over)
check("the second starts over", #d.runs == 1 and d.runs[1].clear == nil and MarginRun.secs(d.run) == 0)
local pin = d.run.pin
check("the party's clock doesn't", pin == NOW - 300, NOW - pin)
kill({ LIVE[2], LIVE[3], LIVE[4], LIVE[5], LIVE[6] }, 100)
d.run.clear = d.run.clear or 500
check("no best time from it", not (d.runBest and d.runBest["Stratholme: Live"]))
MarginRun.next()
check("saved without a clear", #d.runs == 2 and d.runs[2].clear == nil and d.runs[2].re == true)
check("the next wing after it is a full run", d.run.re == nil and MarginRun.name(d.run) == "Stratholme: Undead", MarginRun.name(d.run))

-- no button: the last boss's loot stays with its wing, what drops after your next fight goes with the next one
fresh("12")
kill(LIVE, 100)
d.run.items[111] = 1 d.run.money = 500 MarginRun.changed()
pass(30) fireAll("PLAYER_REGEN_DISABLED")
d.run.items[222] = 2 d.run.money = 700 MarginRun.changed()
pass(30) fireAll("BOSS_KILL", 1, UNDEAD[1])
check("Balnazzar's loot is Live's", d.runs[#d.runs].items[111] == 1 and d.runs[#d.runs].money == 500 and d.run.items[111] == nil, d.runs[#d.runs].money)
check("the next trash is Undead's", d.run.items[222] == 2 and d.run.money == 200, d.run.money)

-- Start over before the first fight: only the clock, still a full run; after one fight, not
id, name = 289, "Scholomance"
fresh("40") pass(45) MarginRun.next()
check("nothing fought: still a full run", d.run.re == nil and MarginRun.secs(d.run) == 0 and d.run.pin == NOW, NOW - d.run.pin)
check("nothing saved for it", #d.runs == 0)
fireAll("PLAYER_REGEN_DISABLED") pass(1200) d.run.loots = 1 fireAll("BOSS_KILL", 1, "Darkmaster Gandling")
check("its clear counts", d.run.clear == 1200, d.run.clear)
go(false)
check("saved with it", d.runs[1].clear == 1200 and d.runs[1].hit == nil, d.runs[1].clear)
fresh("41") fireAll("PLAYER_REGEN_DISABLED") pass(45) MarginRun.next()
check("one fight in: marked", d.run.re == true)
id, name = 329, "Stratholme"

-- a trip outside, or a /reload, between the wings: still known, once the copy is
fresh("10")
kill(LIVE, 100) local at = NOW
go(false) pass(300) go(true)
check("back inside: the copy isn't known yet", d.run.past == nil)
see("10")
check("the same copy: it's Undead", MarginRun.name(d.run) == "Stratholme: Undead", MarginRun.name(d.run))
check("its party clock runs from Live's last boss", d.run.pin == at, d.run.pin - at)
go(false) d.run = nil pass(300) go(true) see("11")
check("another copy starts clean", d.run.past == nil and d.run.pin == NOW)

-- Blackrock Spire, and Dire Maul with two wings to go
id, name = 229, "Blackrock Spire"
fresh("20")
kill({ "Highlord Omokk", "Overlord Wyrmthalak" }, 100)
check("Lower ends at Wyrmthalak: Start Upper", MarginRun.nextLabel(d.run) == "Start Upper", MarginRun.nextLabel(d.run))
MarginRun.next()
check("Upper from here", MarginRun.name(d.run) == "Blackrock Spire: Upper")
id, name = 429, "Dire Maul"
fresh("30")
kill({ "King Gordok" }, 100)
check("two to go: Start next wing", MarginRun.nextLabel(d.run) == "Start next wing", MarginRun.nextLabel(d.run))
MarginRun.next()
fireAll("BOSS_KILL", 1, "Hydrospawn")
check("the boss says which", MarginRun.name(d.run) == "Dire Maul: East" and d.run.re == nil)
check("/margin tracker new", pcall(MarginRun.command, "new") and d.run.re == true)
go(false) d.run = nil
check("not in a dungeon: says so", MarginGold.nextRun() == false)
done()
