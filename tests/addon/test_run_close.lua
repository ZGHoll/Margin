-- 1.9.6: a run that's over closes in time to be in the next save (12/20/2026: a Lower Blackrock Spire clear waited,
-- open, through a walk-out and two /reloads, because only a zone change 10 minutes later closed it).
dofile((arg[0]:match("^(.*)/") or ".") .. "/setup.lua")
fireAll("PLAYER_LOGIN")
local d = MarginGold.db()
d.house = "1:113"
local inside = false
IsInInstance = function() return inside, inside and "party" or "none" end
GetInstanceInfo = function() return "Blackrock Spire", "party", 1, "Normal", 5, 0, false, 229 end
local now = 1800000000
time = function() return now end

local function enter() inside = true fireAll("PLAYER_ENTERING_WORLD") end
local function leave() inside = false fireAll("PLAYER_ENTERING_WORLD") end
local function loot(r) r.money = (r.money or 0) + 5000 r.loots = (r.loots or 0) + 1 end

-- 1. Cleared, then walked out: closed at once
d.runs, d.run = {}, nil
enter()
check("a run starts inside", d.run ~= nil)
now = now + 3000 loot(d.run)
d.run.b = { "Overlord Wyrmthalak" } d.run.clear = 3000 d.run.clearAt = now d.run.cv = 5000
now = now + 60
leave()
check("a cleared run closes as you walk out", d.run == nil and #d.runs == 1, #d.runs)
check("keeping its clear time", d.runs[1] and d.runs[1].clear == 3000)

-- 2. Not cleared, walked out: still open (you may go back in), then closed at logout once 10 minutes have passed
d.runs, d.run = {}, nil
enter() now = now + 900 loot(d.run)
leave()
check("an unfinished run stays open just outside", d.run ~= nil and #d.runs == 0)
now = now + 120 enter()
check("and carries on when you go back in", d.run ~= nil and #d.runs == 0)
leave() now = now + 601
fireAll("PLAYER_LOGOUT")
check("closed at logout after 10 minutes outside", d.run == nil and #d.runs == 1, #d.runs)

-- 3. /reload inside, not cleared: carries on
d.runs, d.run = {}, nil
enter() now = now + 600 loot(d.run)
fireAll("PLAYER_LOGOUT")
check("a /reload mid-dungeon doesn't close the run", d.run ~= nil and #d.runs == 0)
enter()
check("it carries on after the reload", d.run ~= nil and d.run.inAt == now)

-- 4. /reload inside, cleared: within the 5 minutes of loot it stays open; after, it closes
d.run.b = { "Overlord Wyrmthalak" } d.run.clear = 900 d.run.clearAt = now
now = now + 120
fireAll("PLAYER_LOGOUT")
check("cleared 2 minutes ago: still open for its loot", d.run ~= nil)
enter() now = now + 400
fireAll("PLAYER_LOGOUT")
check("cleared over 5 minutes ago: closed at logout", d.run == nil and #d.runs == 1, #d.runs)

-- 5. Cleared, walked out, then logged out (the case on 12/20): nothing left open
d.runs, d.run = {}, nil
enter() now = now + 1500 loot(d.run)
d.run.b = { "Overlord Wyrmthalak" } d.run.clear = 1500 d.run.clearAt = now
leave() fireAll("PLAYER_LOGOUT")
check("nothing left open at logout", d.run == nil and #d.runs == 1)

-- 6. A short visit with nothing in it is still not a run
d.runs, d.run = {}, nil
enter() now = now + 30 leave() now = now + 700 fireAll("PLAYER_LOGOUT")
check("an empty visit saves nothing", d.run == nil and #d.runs == 0)
done()
