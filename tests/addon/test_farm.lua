-- Farming a dungeon alone (12/29/2026): your usual run and bosses, today with the walk back in, fresh copies, the reset, and
-- what the tracker shows inside, outside and once you've stopped. Then the Solo farms pages and Your runs.
local HERE = arg[0]:match("^(.*)/") or "."
dofile(HERE .. "/setup.lua")
local A = HERE .. "/../../addon/MarginScanner/"
for _, f in ipairs({ "MarginHub", "MarginHubFan", "MarginHubPages", "MarginHubPlan", "MarginHubTrade", "MarginHubWhere", "MarginHubRaid", "MarginRaidList", "MarginRequests", "MarginHubFarms" }) do dofile(A .. f .. ".lua") end
fireAll("PLAYER_LOGIN")
local MF, MR, HB, g = MarginFarm, MarginRun, MarginHub, MarginGold.db()
g.house = "1:113"
local T0 = 1800000000
local NOW2, CLOCK = T0, 1000
time = function(t) return NOW2 end
GetServerTime = function() return NOW2 end
GetTime = function() return CLOCK end
date = function(f, t) t = t or NOW2 local d = math.floor(t / 86400) return f == "%Y%m%d" and "D" .. d or os.date("!" .. f, t) end
local later = {}
C_Timer.After = function(s, fn) later[#later + 1] = { CLOCK + s, fn } end
local function pass(s)   -- seconds go by, timers due run
  NOW2, CLOCK = NOW2 + s, CLOCK + s
  local due = {}
  for i = #later, 1, -1 do if later[i][1] <= CLOCK then due[#due + 1] = table.remove(later, i)[2] end end
  for _, fn in ipairs(due) do fn() end
end
local GROUP, IN, WHERE, GHOST = 0, false, { "Zul'Farrak", 209 }, false
GetNumGroupMembers = function() return GROUP end
IsInInstance = function() return IN, IN and "party" or "none" end
GetInstanceInfo = function() return WHERE[1], "party", 1, "Normal", 5, 0, false, WHERE[2] end
UnitIsDeadOrGhost = function() return GHOST end
UnitClass = function() return "Mage", "MAGE" end
local ZF = { "Antu'sul", "Theka the Martyr", "Witch Doctor Zum'rah", "Nekrum Gutchewer", "Sergeant Bly", "Hydromancer Velratha", "Gahz'rilla", "Chief Ukorz Sandscalp" }
EJ_GetInstanceForMap = function(m) return m == 209 and 9 or 0 end
EJ_GetEncounterInfoByIndex = function(i, inst) if inst == 9 then return ZF[i] end end
local said = {}
DEFAULT_CHAT_FRAME = { AddMessage = function(_, t) said[#said + 1] = t end }
local resets = 0
ResetInstances = function() resets = resets + 1 end
local function enter(where) if where then WHERE = where end IN = true fireAll("PLAYER_ENTERING_WORLD") end
local function leave() IN = false fireAll("PLAYER_ENTERING_WORLD") end
local copy = 0
local function seen(new)   -- a creature tells which copy it is
  if new then copy = copy + 1 end
  g.run.zu = "Z" .. copy
  MarginParty.copy(g.run)
end
local function bosses(...) for _, b in ipairs({ ... }) do MarginGold.noteBoss(b) end end
local function reset(name) fireAll("CHAT_MSG_SYSTEM", (name or "Zul'Farrak") .. " has been reset.") end
local function gold(c) g.run.money = c g.run.loots = 3 end
local function strip(t) return (tostring(t or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|TInterface.MoneyFrame.UI%-(%a)%a+Icon.-|t", string.lower)) end
local function V() return MF.frame end
local function rows() local o = {} for _, r in ipairs(V().rows) do if r[1].shown then o[#o + 1] = strip(r[1].text) .. ": " .. strip(r[2].text) end end return table.concat(o, " / ") end
local function list() local o = {} for _, r in ipairs(V().bosses) do if r[1].shown then o[#o + 1] = (r[3].text:find("ReadyCheck", 1, true) and "x" or "-") .. strip(r[1].text) end end return table.concat(o, ",") end

-- ---------------------------------------------------------------- the first run alone
enter() seen(true)
local W = MarginToolsRun
check("alone in a dungeon: the farm view", W.shown and MF.view(g.run) == "in" and V().shown and V().kind == "in")
check("its own things only", not W.bossLine.l.shown and not W.time.l.shown and not W.tot.l.shown and not W.over.shown)
check("first time: says so", V().how.text == "your first run alone here" and V().note.text == "run 1", V().how.text)
check("no usual bosses yet: how many there are", V().more.shown and V().more.text.text == "8 bosses here", V().more.text.text)
V().more.scripts.OnClick(V().more)
check("a click shows them all", #V().bosses == 8 and V().more.text.text == "Show fewer")
V().more.scripts.OnClick(V().more)
gold(100000) pass(300)
bosses("Antu'sul", "Theka the Martyr", "Witch Doctor Zum'rah") pass(300)
check("what you kill shows as you kill it", list() == "xAntu'sul,xTheka the Martyr,xWitch Doctor Zum'rah", list())
check("the clock is the run's", MR.secs(g.run) == 600)
MR.refresh()
check("today, with this run in it", rows() == "Today, 1 run: 10g / With the walk back in: ~60g/hr / Fresh copies used: 1 of 5 this hour", rows())
-- the switch, remembered for this dungeon
V().full.scripts.OnClick(V().full)
check("Full clear: the tracker as it was, the switch above it", W.bossLine.l.shown and V().shown and V().full.on and not V().time.shown and g.farmFull["Zul'Farrak"] == true)
check("moved down for it", W.time.v.point and MF.room(g.run) == 28)
V().farm.scripts.OnClick(V().farm)
check("and back", V().kind == "in" and not W.bossLine.l.shown and g.farmFull["Zul'Farrak"] == nil)
-- outside
leave()
check("outside: it stays, with how the run went", W.shown and V().kind == "out" and V().word.text == "Run 1 done" and V().time.text == "10:00" and strip(V().gold.text) == "10g", V().word.text)
check("nothing to compare it with", V().how.text == "your first run alone here" and V().usual.text == "", V().usual.text)
check("Reset is ready", V().reset.shown and V().note.text == "" and not V().after.shown)
GHOST = true enter() leave()
W:Hide() fireAll("PLAYER_ENTERING_WORLD")
check("a corpse run doesn't open anything", not W.shown)
GHOST = false fireAll("PLAYER_UNGHOST")
check("alive again outside: back", W.shown and V().kind == "out")
V().reset.scripts.OnClick(V().reset)
check("one click asks the game", resets == 1)
V().reset.scripts.OnClick(V().reset)
pass(3)
check("the game says nothing: nothing to reset", V().note.text == "nothing to reset", V().note.text)
fireAll("CHAT_MSG_SYSTEM", "Cannot reset Zul'Farrak.  There are players still inside the instance.")
check("why it didn't work", V().note.text == "someone's still inside", V().note.text)
reset()
check("reset: saved, and go back in", g.run == nil and #g.runs == 1 and V().after.shown and V().after.text == "It's reset. Go back in." and not V().reset.shown and g.farm.reset == true, V().after.text)
check("the run it shows is the saved one", V().word.text == "Run 1 done" and V().time.text == "10:00", V().time.text)
local r1 = resets
V().reset.scripts.OnClick(V().reset)
check("only once", resets == r1)

-- ---------------------------------------------------------------- the second and third: your usual
pass(57) enter() seen(true)
check("back in: run 2, against the first", V().kind == "in" and V().note.text == "run 2" and V().how.text == "usually 10:00" and strip(V().usual.text) == "usually 10g", V().usual.text)
check("your bosses, in your order, and what you skip", list() == "-Antu'sul,-Theka the Martyr,-Witch Doctor Zum'rah" and V().more.text.text == "+ 5 you skip", list() .. V().more.text.text)
gold(130000) pass(540) bosses("Theka the Martyr", "Antu'sul", "Gahz'rilla")
check("one that isn't usual shows too", list() == "xAntu'sul,xTheka the Martyr,-Witch Doctor Zum'rah,xGahz'rilla", list())
-- 10g + 13g over 600 + 60 + 540 s; a whole one brings 10g, so five make 50g at most
MR.refresh()
check("the minute outside counts", rows():find("Today, 2 runs: 23g / With the walk back in: ~50g/hr", 1, true) ~= nil, rows())
leave()
check("quicker and richer than your usual", V().how.text == "1:00 faster than usual" and strip(V().usual.text) == "your best today", V().how.text .. V().usual.text)
reset() pass(600) enter() seen(true) gold(40000) pass(700) bosses("Antu'sul") leave() reset()
check("ten minutes outside count as five", rows():find("Today, 3 runs: 27g / With the walk back in: ~44g/hr", 1, true) ~= nil, rows())
check("over your usual, not the best", V().how.text == "2:10 slower than usual" and V().usual.text == "", V().how.text)
check("your usual: the middle one", (MF.usual("Zul'Farrak")) == 600 and select(2, MF.usual("Zul'Farrak")) == 100000)
check("your usual bosses: half your runs", table.concat((MF.usualBosses("Zul'Farrak")), ",") == "Antu'sul,Theka the Martyr", table.concat((MF.usualBosses("Zul'Farrak")), ","))
check("a day of it", #MF.days("Zul'Farrak") == 1 and MF.days("Zul'Farrak")[1].n == 3 and MF.days("Zul'Farrak")[1].best == 540)

-- ---------------------------------------------------------------- five an hour
local w0 = NOW2
pass(30) enter() seen(true) gold(90000) pass(400) leave() reset() pass(30) enter() seen(true) gold(90000) pass(400) leave()
local used, wait = MF.copies("Zul'Farrak")
check("five copies in the hour, and when the next one opens", used == 5 and wait == T0 + 3600 - NOW2, tostring(used) .. " " .. tostring(wait) .. " " .. (T0 + 3600 - NOW2))
check("the countdown, with the reset still to do", V().kind == "wait" and V().word.text == "All 5 copies used this hour" and V().time.text == MarginGold.clock(wait) and V().reset.shown, V().kind)
reset()
check("reset: only the countdown", not V().reset.shown and V().time.shown)
MarginBags = MarginBags or {}
local keep = MarginBags.answers
MarginBags.answers = function() return { sell = { total = 412000 } } end
C_Map = C_Map or {} local bm = C_Map.GetBestMapForUnit C_Map.GetBestMapForUnit = function() return 71 end
local ar, sk = MarginRoute.allRanked, MarginLoop and MarginLoop.skill
MarginRoute.allRanked = function() return { { route = { id = "x", map = 12, prof = "Mining", skill = 1, zone = "The Barrens" }, est = 990000 }, { route = { id = "t", map = 71, prof = "Mining", skill = 175, zone = "Tanaris" }, est = 310000 } } end
MarginLoop = MarginLoop or {} MarginLoop.skill = function() return 230 end
MR.refresh()
check("meanwhile: your bags, and a route right there", V().ways[1].shown and strip(V().ways[1].v.text) == "41g 20s >" and V().ways[2].shown and V().ways[2].l.text:find("Tanaris") ~= nil and strip(V().ways[2].v.text) == "~31g/hr >", tostring(V().ways[1].v.text) .. tostring(V().ways[2].l.text))
MarginLoop.skill = function() return 100 end MR.refresh()
check("not a route you can't farm", not V().ways[2].shown)
MarginRoute.allRanked, MarginBags.answers, C_Map.GetBestMapForUnit = ar, keep, bm
if sk then MarginLoop.skill = sk end
pass(wait + 1) V().scripts.OnUpdate(V(), 1.1)
check("open again: the ordinary view", V().kind == "out", V().kind)
-- more than the limit within the hour: then it isn't one here
local bk = MF.book("Zul'Farrak")
local kept = bk.at
bk.at = {} for i = 1, 6 do bk.at[i] = NOW2 - 200 - (7 - i) * 60 end
check("six in an hour: no limit here, nothing more said about it", MF.copies("Zul'Farrak") == nil and MF.noLimit() and MF.copies("The Stockade") == nil)
NOW2 = NOW2 + 90000
check("asked again a day later", not MF.noLimit() and (MF.copies("The Stockade")) == 0)
NOW2 = NOW2 - 90000
bk.at, g.farmNoLimit = kept, nil
MF.book("The Stockade").at = { NOW2 - 10 }
check("another dungeon's copies don't count", (MF.copies("The Stockade")) == 1)
do   -- each character has its own
  local mw = MarginUI.who MarginUI.who = function() return "Other" end
  check("nor another character's", (MF.copies("The Stockade")) == 0)
  MarginUI.who = mw
end

-- ---------------------------------------------------------------- you stop
said = {}
pass(200) V().ten = 11 V().scripts.OnUpdate(V(), 1.1)
check("not yet over: the copy has only just opened", V().kind == "out")
pass(math.max(150, 901 - (NOW2 - g.farm.out))) V().ten = 11 V().scripts.OnUpdate(V(), 1.1)
check("a quarter of an hour: the session's card", g.farm.done == true and W.card.shown and W.card.time.text == "5 runs" and strip(W.card.word.text) == "farm done" and not V().shown, W.card and W.card.time.text)
check("what it made, how long, the best run", strip(W.card.gold.text) == "45g" and strip(W.card.how.text):find("^in 51 min, best 6:40$") ~= nil, strip(W.card.gold.text) .. " " .. strip(W.card.how.text))
W.close.scripts.OnClick(W.close)
check("until you close it", g.farm == nil and not W.shown)
fireAll("PLAYER_ENTERING_WORLD") fireAll("ZONE_CHANGED_NEW_AREA")
check("and it stays closed", not W.shown)

-- ---------------------------------------------------------------- odd ways in and out
local n0 = #g.runs
pass(5000) enter() seen(true) gold(50000) pass(500) leave() pass(60) enter()   -- logged out, reset from another character, back in
g.run.zu = "Z" .. copy g.run.wasOut = true
local back = NOW2
pass(25)
UnitGUID = function() copyN = (copyN or 0) + 1 return "Creature-0-1-209-ZNEW-7" .. copyN .. "-000" .. copyN end
for i = 1, 3 do MR.seeUnit("target") end
check("another copy without a word from the game: a new run", #g.runs == n0 + 1 and g.run.zu == "ZNEW")
check("the time since you went back in is the new run's", g.runs[#g.runs].secs == 500 and g.run.start == back and MR.secs(g.run) == 25, g.runs[#g.runs].secs .. " " .. MR.secs(g.run))
check("run 7 of today", V().note.text == "run 7", V().note.text)
-- the x is for the whole session; /margin tracker brings it back
W.close.scripts.OnClick(W.close)
gold(50000) pass(400) leave()
check("closed: nothing outside", not W.shown)
reset() pass(20) enter()
check("nor in the next run", not W.shown and g.run.hideTracker == true)
MR.command("")
check("/margin tracker opens it again", W.shown and g.farm.closed == nil)
seen(true) gold(20000) pass(300)
-- someone joins: a group's tracker
GROUP = 2 fireAll("GROUP_ROSTER_UPDATE")
check("not alone any more: the tracker as it always was", V().kind == false and not V().shown and W.bossLine.l.shown and g.farm == nil)
g.run.size = 2 leave()
check("and nothing stays outside", not W.shown)
GROUP = 0 g.run, g.runs = nil, {}
-- into another dungeon before the card came: one line in chat
pass(4000) enter() seen(true) gold(50000) pass(500) leave() reset() pass(20) enter() seen(true) gold(50000) pass(500) leave() reset()
said = {} pass(100) enter({ "The Stockade", 34 })
check("another dungeon: how the farm went, in one line", #said == 1 and strip(said[1]):find("Zul'Farrak farm: 2 runs in 17 min, 10g", 1, true) ~= nil, tostring(said[1]))
check("and that one's first run alone", g.farm.id == 34 and V().how.text == "your first run alone here")
g.run = nil IN = false g.farm = nil WHERE = { "Zul'Farrak", 209 }
-- in alone just once: no card, and it's gone sooner
g.runs = {} enter() seen(true) gold(9000) pass(300) leave() pass(200) V().ten = 11 V().scripts.OnUpdate(V(), 1.1)
check("one visit isn't a farm: it goes by itself, no card", g.farm == nil and not W.shown)
g.run = nil
-- the tracker off: nothing
g.runTracker = false enter() seen(true) gold(9000) pass(300) leave()
check("tracker off: nothing inside or out", not W.shown)
g.runTracker, g.run, g.farm = nil, nil, nil
-- another character
enter() seen(true) gold(9000) pass(300) leave() reset()
MR.command("")
check("/margin tracker outside closes it", not W.shown and g.farm.closed == true)
MR.command("")
check("and opens it", W.shown and V().shown and g.farm.closed == nil)
local mw = MarginUI.who MarginUI.who = function() return "Other" end
check("another character's session isn't this one's", MF.state() == nil)
MarginUI.who = mw W:Hide() g.run, g.farm = nil, nil

-- ---------------------------------------------------------------- what counts
local function R(more) local r = { i = "Zul'Farrak", id = 209, size = 1, max = 5, start = NOW2 - 86400 * 3, secs = 600, value = 100000, items = {}, b = { "Antu'sul" } } for k, v in pairs(more or {}) do r[k] = v end return r end
check("a group's, a party's, a raid's or an old run without a size isn't alone", MF.solo(R()) and not MF.solo(R({ size = 5 })) and not MF.solo(R({ pt = {} })) and not MF.solo(R({ max = 40 })) and not MF.solo({ value = 1 }))
g.runs = { R({ cls = "ROGUE", secs = 60 }), R({ cls = "MAGE" }), R() }
check("an alt's runs aren't your usual, but they're yours", #MF.runs("Zul'Farrak", true) == 2 and #MF.runs("Zul'Farrak") == 3)
g.runs = { R({ start = T0 + 86400 - 300, secs = 600 }), R({ start = T0 + 86400 - 300 + 660 }) }
T0 = math.floor(T0 / 86400) * 86400
g.runs = { R({ start = T0 - 300, secs = 600 }), R({ start = T0 + 360, secs = 600 }) }
check("past midnight: one night", #MF.days("Zul'Farrak") == 1 and MF.days("Zul'Farrak")[1].secs == 1260)
g.runs = { R({ secs = 100, value = 1000 }), R({ start = NOW2 - 86400 * 3 + 200 }) }
check("one you gave up on isn't your best time", MF.days("Zul'Farrak")[1].best == 600)
check("an hour is at most five runs", MF.rate(100000, 60, 100000) == 500000 and MF.rate(100000, 3600, 100000) == 100000 and MF.rate(100000, 1800) == 200000 and MF.rate(5, 0, 1) == 0)
-- a dungeon with wings, before anything says which one
g.runs = { R({ i = "Dire Maul", w = "Dire Maul: East", id = 429 }) }
check("the wing you farmed last", MF.name({ i = "Dire Maul", id = 429, size = 1 }) == "Dire Maul: East")
MarginPrices.soloKills = { ["Zul'Farrak"] = { { "Antu'sul", 97 }, { "Chief Ukorz Sandscalp", 23 } } }
g.runs = {}
local ub, own = MF.usualBosses("Zul'Farrak")
check("no runs of your own: what most players kill", #ub == 1 and ub[1] == "Antu'sul" and own == false)

-- ---------------------------------------------------------------- the pages
MarginPrices.solo = { ["1:113"] = { { "Zul'Farrak", 846000, 176000, 11, 148, 31, { MAGE = { 861000, 178000, 11, 90, 20 } } }, { "Dire Maul: East", 655000, 150000, 14, 51, 9, {} }, { "Maraudon", 0, 0, 0, 2, 1, { MAGE = { 0, 0, 0, 2, 1 } } } } }
g.runs = { R(), R({ start = NOW2 - 86400 * 3 + 700 }), R({ i = "The Stockade", id = 34 }), R({ i = "The Stockade", id = 34, start = NOW2 - 86400 * 2 }), R({ i = "Scholomance", id = 289, size = 5, clear = 580 }) }
HB.open("farms")
local p = HB.pages.farms.frame
local function row(i) local b = p.rows[i] return b.shown and strip(b.name.text) .. "|" .. strip(b.mins.text) .. "|" .. strip(b.rate.text) .. "|" .. strip(b.you.text) or nil end
check("the best paid first, yours beside it", row(1) == "Zul'Farrak|11 min|~85g/hr|you: ~50g/hr", row(1))
check("theirs", row(2) == "Dire Maul: East|14 min|~66g/hr|51 runs by 9 players", row(2))
check("only yours yet: after the numbers", row(3) == "The Stockade||~50g/hr|yours, 2 runs", row(3))
check("too few runs to say", row(4) == "Maraudon||not enough runs yet|2 runs by 1 player", row(4))
check("the ones people talk about", tostring(row(5)):find("no players' runs yet") ~= nil, row(5))
check("said once: no dungeon twice", (function() local s = {} for _, e in ipairs(MF.list()) do if s[e.name] then return false end s[e.name] = true end return true end)())
p.me.scripts.OnClick(p.me)
check("only your class", row(1):find("~86g/hr") ~= nil and row(3) == "Maraudon||not enough runs yet|2 runs by 1 player" and p.rows[4].shown == false, tostring(row(1)) .. tostring(row(2)))
p.all.scripts.OnClick(p.all)
p.rows[1].scripts.OnClick(p.rows[1])
local q = HB.pages.farm.frame
check("a click opens that farm", HB.current() == "farm" and q.h.name.text == "Zul'Farrak, alone" and strip(q.h.sub.text) == "You: ~50g/hr over 2 runs, 10:00 on average" and q.h.under.text:find("^an hour .* by 31 players") ~= nil, q.h.sub.text .. " / " .. q.h.under.text)
check("what players kill", strip(q.k[1][1].text) == "Antu'sul" and q.k[1][4].text == "97% of runs" and q.k[2][1].shown and not q.k[3][1].shown, q.k[1][4].text)
check("your sessions", q.s[1][2].text == "2 runs in 22 min" and not q.s[2][1].shown, q.s[1][2].text)
HB.open("farm", "The Stockade")
check("a farm nobody else has: what you kill", q.kills.label.text == "What you kill" and q.k[1][4].text == "every run")
HB.open("farm", "Somewhere New")
check("a dungeon nobody has farmed", q.no.shown and q.none.shown and q.h.sub.text:find("no players' runs yet") ~= nil and q.h.big.text == "")
MarginPrices.solo, MarginPrices.soloKills = nil, nil
HB.open("farms")
check("an older price file: the known ones, and yours", p.rows[1].shown and p.note.text:find("once enough players") ~= nil, p.note.text)
-- Your runs: a session is one line
local e = MF.entries({ g.runs[5], g.runs[4], g.runs[3], g.runs[2], g.runs[1] })
check("two runs of one day are one line, the rest as they were", #e == 4 and e[1] == g.runs[5] and e[4].farm == "Zul'Farrak" and e[4].day.n == 2, #e)
HB.open("runs")
local u = HB.pages.runs.frame
check("said on the page", u.rows[3].name.text == "Zul'Farrak farm" and u.rows[3].when.text:find("runs") == nil and u.rows[3].time.text == "2 runs in 22 min" and u.rows[3].rate.text:sub(1, 1) == "~", u.rows[3].name.text)
u.rows[3].scripts.OnClick(u.rows[3])
check("and opens the farm", HB.current() == "farm" and q.h.name.text == "Zul'Farrak, alone")

-- ---------------------------------------------------------------- the review's findings (12/29/2026)
local function fresh(where) IN, GROUP, GHOST = false, 0, false g.run, g.farm, g.runs, g.fresh, g.farmNoLimit, g.farmFull = nil, nil, {}, nil, nil, nil WHERE = where or { "Zul'Farrak", 209 } W:Hide() if MF.frame then MF.frame.kind = false end later = {} pass(100000) end
local function go(secs, c, ...) enter() gold(c or 50000) bosses(...) pass(secs) leave() end
MarginPrices.solo, MarginPrices.soloKills = nil, nil
fresh() go(500) reset()
local it = IsInInstance
IsInInstance = function() return true, "pvp" end fireAll("PLAYER_ENTERING_WORLD")
check("into a battleground: the window goes", not W.shown and g.farm == nil)
IsInInstance = it
fresh() enter() pass(90) leave()
check("a first visit with nothing looted still shows outside", W.shown)
reset()
check("reset: nothing was saved, so no empty window", #g.runs == 0 and not W.shown)
-- yesterday's farm
fresh() go(500) reset() go(500) reset()
check("two runs, outside", W.shown and V().word.text == "Run 2 done")
fireAll("PLAYER_LOGOUT") W:Hide() pass(3000)
dofile(A .. "MarginFarm.lua") fireAll("PLAYER_ENTERING_WORLD")
check("logged in an hour later: it doesn't come back", g.farm == nil and not W.shown)
fresh() go(500) reset() enter() gold(50000) pass(500) fireAll("PLAYER_LOGOUT")
check("logged out inside: that's when you stopped", g.farm.out == NOW2)
g.run.inAt = nil pass(80000) dofile(A .. "MarginFarm.lua") fireAll("PLAYER_ENTERING_WORLD")
check("and the next day starts at run 1", V().note.text == "run 1", V().note.text)
-- Quiet mode, Full clear and the x
local q = MarginUI.quiet
fresh() go(500) reset() go(500) reset() MarginUI.quiet = function() return true end W:Hide() V().kind = false
pass(1000) fireAll("PLAYER_REGEN_ENABLED") fireAll("PLAYER_ENTERING_WORLD")
check("Quiet mode: no card by itself", not W.shown and g.farm == nil)
MarginUI.quiet = q
fresh() g.farmFull = { ["Zul'Farrak"] = true } go(500) reset() go(500) pass(1000) fireAll("PLAYER_REGEN_ENABLED") fireAll("PLAYER_ENTERING_WORLD")
check("nor for someone on Full clear", not W.shown)
fresh() enter() gold(50000) pass(500) W.close.scripts.OnClick(W.close) leave() pass(250) enter()
check("closed, and a slow walk back in: it stays closed", not W.shown and g.farm.closed == true)
leave() reset() pass(5000) enter()
check("but not into another session", W.shown and g.farm.closed == nil)
fresh() enter() gold(50000) W.close.scripts.OnClick(W.close)
HB.open("farm", "Zul'Farrak") local sw = HB.pages.farm.frame.win sw.scripts.OnClick(sw)
check("Small window after the x: the farm view, and its button works", W.shown and V().kind == "in", tostring(V().kind))
-- the second run, not reset yet
fresh() go(500) reset() pass(30) go(500) pass(300) V().ten = 11 V().scripts.OnUpdate(V(), 1.1)
check("two runs are a farm, reset or not", W.shown and V().kind == "out" and V().word.text == "Run 2 done", tostring(V().kind))
pass(400) V().scripts.OnUpdate(V(), 1.1) pass(300) V().ten = 11 V().scripts.OnUpdate(V(), 1.1)
check("and gets its card", g.farm and g.farm.done == true and W.card.time.text == "2 runs", g.farm and tostring(g.farm.done))
-- a group while you're outside
fresh() go(500) GROUP = 3 fireAll("GROUP_ROSTER_UPDATE")
check("in a group, outside: it's gone", not W.shown and g.farm == nil)
-- two in turn
fresh() go(300) reset() go(300) reset() WHERE = { "The Stockade", 34 } go(300) reset("The Stockade") go(300) reset("The Stockade")
said = {} for i = 1, 2 do WHERE = { "Zul'Farrak", 209 } enter() gold(5) pass(200) leave() reset() WHERE = { "The Stockade", 34 } enter() gold(5) pass(200) leave() reset("The Stockade") end
local lines = 0 for _, t in ipairs(said) do if t:find(" farm: ", 1, true) then lines = lines + 1 end end
check("two dungeons in turn: not a line at every swap", lines == 0, lines)
-- copies: the one you left isn't a new one until something resets it
fresh() go(200) pass(30) go(200)
check("back into the same one: still one copy", (MF.copies("Zul'Farrak")) == 1, (MF.copies("Zul'Farrak")))
pass(700) go(200)
check("ten minutes outside (a new run) and it's still that one", #g.runs >= 1 and (MF.copies("Zul'Farrak")) == 1, (MF.copies("Zul'Farrak")))
reset() go(200)
check("reset: a second", (MF.copies("Zul'Farrak")) == 2)
pass(1801) go(200)
check("half an hour empty: it was a third", (MF.copies("Zul'Farrak")) == 3, (MF.copies("Zul'Farrak")))
reset("The Stockade") go(200)
check("another dungeon's reset isn't this one's", (MF.copies("Zul'Farrak")) <= 3)
GROUP = 5 g.farm = nil reset() enter() leave()
check("with a group they count too", (MF.copies("Zul'Farrak")) == 4 or (MF.copies("Zul'Farrak")) == 3)
GROUP = 0
-- a wing nothing has named: under the one you farmed last, saved and not
fresh({ "Dire Maul", 429 })
local rn = MR.name
g.runs = { R({ i = "Dire Maul", w = "Dire Maul: East", id = 429, start = NOW2 - 700, secs = 500 }) }
enter() gold(50000)
check("inside: run 2 of that wing", V().note.text == "run 2", V().note.text)
pass(500) leave() reset()
check("saved: still run 2, under the same name", V().word.text == "Run 2 done" and #MF.runs("Dire Maul: East") == 2 and g.runs[2].w == nil, V().word.text .. #MF.runs("Dire Maul: East"))
-- Your runs
g.runs = { R({ clear = 580 }), R({ clear = 560, start = NOW2 - 86400 * 3 + 30000 }) }
check("two full clears of a day keep their own lines", #MF.entries({ g.runs[2], g.runs[1] }) == 2)
g.runs = { R({ clear = 580 }), R({ clear = 560, start = NOW2 - 86400 * 3 + 700 }), R({ clear = 560, start = NOW2 - 86400 * 3 + 1400 }) }
check("three are a farm", #MF.entries({ g.runs[3], g.runs[2], g.runs[1] }) == 1)
-- ---------------------------------------------------------------- alone, with a group that isn't in here (12/30/2026, a tester)
do
  local AT, ON, SEEN, LEAD = {}, {}, {}, true
  UnitIsConnected = function(u) return ON[u] ~= false end
  UnitIsVisible = function(u) return SEEN[u] == true end
  UnitPosition = function(u) if AT[u] then return 1, 2, 3, AT[u] end end
  UnitIsGroupLeader = function() return LEAD end
  IsInRaid = function() return false end
  local function wait(s) for _ = 1, s / 15 do pass(15) MF.watch.scripts.OnUpdate(MF.watch, 15) end end
  local function why() return strip(MF.why()) end
  leave() g.run, g.farm, g.runs, g.farmFull = nil, nil, {}, nil MR.hide()
  GROUP = 2 AT.party1 = 1   -- a friend in Tanaris
  enter({ "Zul'Farrak", 209 })
  check("in a group, just in: the tracker as it is", W.shown and MF.view(g.run) == nil and g.run.size == 2)
  check("the check says it's coming", why():find("your group is elsewhere: it opens after a minute", 1, true), why())
  wait(45)
  check("not before a minute: the others may be on their way", MF.view(g.run) == nil)
  wait(15)
  check("a minute with everybody elsewhere: the farm view", W.shown and MF.view(g.run) == "in" and V().kind == "in" and g.run.size == 1, why())
  check("the check says so", why():find("group of 2", 1, true) and why():find("farm view: yes", 1, true), why())
  AT.party1 = nil wait(15)
  check("not sure for a moment (a loading screen): it stays", MF.view(g.run) == "in")
  AT.party1 = 1 wait(15) AT.party1 = nil wait(15)
  check("...and that starts over", MF.view(g.run) == "in")
  AT.party1 = 1 gold(50000) pass(300)
  MarginGold.db().run.loots = 5
  leave()
  check("back outside: how it went", W.shown and MF.view(g.run) == "out", MF.view(g.run))
  fireAll("GROUP_ROSTER_UPDATE")
  check("the same group: it stays", g.farm ~= nil and W.shown)
  LEAD = false MR.refresh()
  check("only the leader can reset", MF.canReset() == false)
  LEAD = true reset()
  enter()
  check("in again: no minute to wait", MF.view(g.run) == "in" and V().note.text == "run 2" and g.run.size == 1, V().note.text)
  check("the first one is saved as a run alone", #g.runs == 1 and g.runs[1].size == 1 and MF.solo(g.runs[1]))
  AT.party1, SEEN.party1 = nil, true wait(30)
  check("the friend comes in: the tracker as it was", MF.view(g.run) == nil and g.run.size == 2 and g.farm == nil and W.shown)
  check("the check says who isn't", why():find("1 of your group may be in here with you", 1, true), why())
  SEEN.party1 = nil AT.party1 = 1 leave() g.run = nil MR.hide()
  ON.party1, AT.party1 = false, nil enter() wait(60)
  check("somebody offline isn't with you", MF.view(g.run) == "in")
  leave() g.run, g.farm = nil, nil MR.hide() ON.party1 = nil
  enter() wait(300)
  check("no telling where they are: a group, as before", MF.view(g.run) == nil and g.run.size == 2)
  leave() g.run, g.farm = nil, nil MR.hide()
  C_Map.GetMapInfo = function(m) return { mapType = m == 1446 and 3 or 4 } end
  local best = C_Map.GetBestMapForUnit
  C_Map.GetBestMapForUnit = function(u) return u == "party1" and 1446 or 219 end
  enter() wait(60)
  check("or by the map they're on", MF.view(g.run) == "in", why())
  C_Map.GetBestMapForUnit = best
  leave() g.run, g.farm = nil, nil MR.hide() GROUP = 0
  g.runTracker = false enter()
  check("the check names the switch", why():find("the dungeon tracker is off", 1, true), why())
  g.runTracker = nil leave() g.run, g.farm = nil, nil enter()
  W.close.scripts.OnClick(W.close)
  check("...and the x", why():find("you closed it with the x", 1, true), why())
  said = {} MR.command("check")
  check("/margin tracker check", #said == 1 and strip(said[1]):find("Zul'Farrak (209)", 1, true) and not said[1]:find("Suln", 1, true), said[1])
  leave() g.run, g.farm = nil, nil MR.hide()
end

-- ---------------------------------------------------------------- opened by hand: it stays (12/30/2026, a tester in Zul'Farrak: it didn't
-- open going in, was gone partway, and nothing showed outside)
for _, how in ipairs({ "the tracker's switch off", "Quiet mode" }) do
  local key = how == "Quiet mode" and "quiet" or "runTracker"
  local OFF = key == "quiet"
  local function set() g[key] = OFF end
  local function unset() g[key] = nil end
  g.run, g.farm, g.runs, g.fresh, GROUP = nil, nil, {}, nil, 0 MR.hide() set()
  local function is() return W.shown and (MF.view(g.run) or "tracker") or "gone" end
  enter() check(how .. ": nothing opens by itself", is() == "gone", is())
  MR.command("") check(how .. ": /margin tracker opens the farm view", is() == "in" and V().shown and V().kind == "in", is())
  said = {} MR.command("check") check(how .. ": the check says it's there", said[1]:find("farm view: yes", 1, true), said[1])
  pass(100) GHOST = true leave() pass(30) GHOST = false enter()
  check(how .. ": still there after dying", is() == "in", is())
  fireAll("PLAYER_LOGOUT") W.shown = false pass(5) enter()
  check(how .. ": and after a /reload", is() == "in", is())
  pass(120) gold(50000) leave() check(how .. ": outside, how it went", is() == "out", is())
  reset() check(how .. ": the reset stays in it", is() == "out" and #g.runs == 1 and g.runs[1].hand == nil, is())
  pass(30) enter() check(how .. ": the next run too", is() == "in" and V().note.text == "run 2", is())
  W.close.scripts.OnClick(W.close) pass(60) leave() check(how .. ": the x ends that, outside", is() == "gone", is())
  pass(20) enter() check(how .. ": and on the way back in", is() == "gone", is())
  MR.command("") MR.command("") check(how .. ": /margin tracker again closes it", is() == "gone" and not MF.state().hand and not g.run.hand, is())
  pass(60) leave() reset() enter() check(how .. ": and then it stays away", is() == "gone", is())
  MR.command("") pass(70) leave() check(how .. ": back by hand", is() == "out", is())
  pass(5000) g.run = nil enter() check(how .. ": hours later that's over", is() == "gone", is())
  leave() g.run, g.farm = nil, nil MR.hide() said = {} MR.command("check")
  check(how .. ": the check says so outside too", said[1]:find(key == "quiet" and "Quiet mode is on" or "tracker is off", 1, true), said[1])
  -- turned off while it's up
  enter() MR.command("") MR.command("off") check(how .. ": /margin tracker off closes it", is() == "gone" and not MF.state().hand, is())
  pass(60) leave() enter() check(how .. ": for good", is() == "gone", is())
  leave() g.run, g.farm = nil, nil MR.hide() g.runTracker = nil unset()
end
-- in a group: the tracker you opened is still there after a corpse run, gone outside
g.run, g.farm, g.runTracker, GROUP = nil, nil, false, 5
enter() check("a group, switched off: nothing opens", not W.shown)
MR.command("") check("a group: by hand", W.shown and MF.view(g.run) == nil)
GHOST = true leave() check("a group: not outside", not W.shown) GHOST = false enter() check("a group: back after dying", W.shown)
leave() g.run, g.farm = nil, nil enter() check("a group: the next run goes by the switch", not W.shown)
leave() g.run, g.farm, g.runTracker, GROUP = nil, nil, nil, 0 MR.hide()
MarginUI.setFeature("dungeons", true)
done()
