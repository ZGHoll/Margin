-- Time to finish (1.7.13): a bar that adds up the time left on a batch of crafts.
dofile((arg[0]:match("^(.*)/") or ".") .. "/setup.lua")
fireAll("PLAYER_LOGIN")
local MC = MarginCraftTime
local CAST = nil   -- what UnitCastingInfo returns
UnitCastingInfo = function() if CAST then return CAST.name, nil, nil, CAST.s, CAST.e end end
local function cast(len)
  CAST = { name = "Red Mageweave Bag", s = GT * 1000, e = (GT + len) * 1000 }
  MC.castStart(9999)
end
local function succeed() CAST = nil MC.castDone(9999) end

check("times read well", MC.fmt(45) == "45s" and MC.fmt(185) == "3m 05s" and MC.fmt(3720) == "1h 02m",
  MC.fmt(45) .. " " .. MC.fmt(185) .. " " .. MC.fmt(3720))

-- one craft: no bar
MC.started(1, "Bolt of Silk Cloth")
cast(5)
check("one craft: no bar", not (MarginToolsCraftTime and MarginToolsCraftTime:IsShown()))
succeed()

-- twelve bags at 5 s each
GT = 2000
MC.started(12, "Red Mageweave Bag")
check("a batch shows the bar", MarginToolsCraftTime and MarginToolsCraftTime:IsShown())
cast(5)
local total = MC.left()
check("12 crafts at 5 s: 60 s to go", math.abs(total - 60) < 0.01, total)
GT = GT + 2
total = MC.left()
check("2 s into the first: 58 s", math.abs(total - 58) < 0.01, total)
MC.refresh()
check("says how long", MarginToolsCraftTime.total:GetText() == "58s left", MarginToolsCraftTime.total:GetText())
check("and which one", MarginToolsCraftTime.count:GetText() == "1 of 12", MarginToolsCraftTime.count:GetText())
GT = GT + 3 succeed()
for _ = 1, 5 do cast(5) GT = GT + 5 succeed() end
cast(5)
total = MC.left()
check("halfway: 30 s", math.abs(total - 30) < 0.01, total)
MC.refresh()
check("7 of 12", MarginToolsCraftTime.count:GetText() == "7 of 12", MarginToolsCraftTime.count:GetText())
-- someone else's spell in the middle doesn't count
MC.castDone(1234)
check("another spell isn't a craft", MC.job().done == 6, MC.job().done)
for _ = 1, 6 do GT = GT + 5 succeed() if MC.job() and MC.job().done < 12 then cast(5) end end
check("all done: the bar is cleared", MC.job() == nil and not MarginToolsCraftTime:IsShown())

-- stopped part way (moved): the bar says so and goes
MC.started(5, "Red Mageweave Bag")
cast(5)
local seen
local realAfter = C_Timer.After
C_Timer.After = function(_, f) seen = MarginToolsCraftTime.now:GetText() f() end
MC.castStopped(9999)
check("stopped part way", seen == "Stopped" and MC.job() == nil, seen)
C_Timer.After = realAfter

-- stopped with no event at all (the window was closed mid-cast): the bar notices nothing is casting and goes
C_Timer.After = function(_, f) f() end
MC.started(5, "Red Mageweave Bag")
cast(5)
GT = GT + 1 MC.refresh()
check("still crafting: stays", MC.job() ~= nil and MarginToolsCraftTime:IsShown())
CAST = nil
GT = GT + 1 MC.refresh()
check("just stopped: waits a moment", MC.job() ~= nil)
GT = GT + 3 MC.refresh()
check("nothing casting for a few seconds: gone", MC.job() == nil and not MarginToolsCraftTime:IsShown())
C_Timer.After = realAfter
-- turned off in Settings
MarginScannerDB.gold.craftTimer = false
MC.started(5, "Red Mageweave Bag")
check("off: no bar", not MarginToolsCraftTime:IsShown())
MarginScannerDB.gold.craftTimer = nil
done()
