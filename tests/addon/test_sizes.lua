-- Margin Tools: every window you drag by its corner has its own size (Zach, 01/01/2027: "Resizing the route runner resizes the
-- entire Margin window. Needs to be unique."); the slider in Settings still makes all of them bigger or smaller. From the repo root.
dofile((arg and arg[0] or ""):match("^(.*[/\\])") and (arg[0]:match("^(.*[/\\])") .. "setup.lua") or "tests/addon/setup.lua")
local A = (ROOT and ROOT .. "/addon/MarginScanner/") or ADDON
for _, f in ipairs({ "MarginHub", "MarginHubFan", "MarginHubPages", "MarginHubPlan" }) do if not MarginTools.MarginHub or f ~= "MarginHub" then dofile(A .. f .. ".lua") end end
local G, d = MarginGold, MarginGold.db()
d.startDone = true
local function keeps(f) f.SetScale = function(self, v) self.size = v end f.GetEffectiveScale = function(self) return self.size or 1 end f.GetLeft = function() return 100 end f.GetTop = function() return 800 end f.GetWidth = function() return 300 end return f end
MarginHub.toggle()
local hub, run = keeps(MarginToolsHome), nil
G.show() run = keeps(MarginToolsGold)
G.setScale(0.9)
check("the slider: both", hub.size == 0.9 and run.size == 1.08, tostring(hub.size) .. " " .. tostring(run.size))
-- the runner (it stands in the gold per hour window) by its corner
local real = GetCursorPosition
UIParent.GetEffectiveScale = function() return 1 end
local function drag(f, to)   -- to: how big it gets
  local eff = f:GetEffectiveScale()
  f.grip.scripts.OnMouseDown(f.grip)
  GetCursorPosition = function() return 100 * eff + 300 * to, 0 end
  f.grip.scripts.OnUpdate(f.grip)
  f.grip.scripts.OnMouseUp(f.grip)
  GetCursorPosition = real
end
drag(run, 1.35)
check("the runner gets bigger", run.size == 1.35 and G.sizeOf(run) == 1.35, run.size)
check("Margin's window stays as it is", hub.size == 0.9 and G.sizeOf(hub) == 0.9 and G.scale() == 0.9, hub.size)
drag(hub, 1.1)
check("and the other way round", hub.size == 1.1 and run.size == 1.35 and G.scale() == 0.9, run.size)
G.setScale(1.8)
check("the slider: both twice as big, each at its own", run.size == 2.5 and math.abs(hub.size - 2.2) < 0.01, run.size .. " " .. hub.size)
G.setScale(0.9)
check("and back", run.size == 1.35 and hub.size == 1.1, run.size .. " " .. hub.size)
drag(run, 1.08)
check("dragged to the size of the others: nothing kept", d.sizes.MarginToolsGold == nil and run.size == 1.08, run.size)
drag(run, 9) check("never off the screen", run.size == 2.5, run.size)
MarginUI.resetWindows()
check("Reset: all at one size", d.sizes == nil and run.size == 1.08 and hub.size == 0.9, tostring(run.size))
G.setScale(1)
-- places saved before the small windows grew: the same spot, once
d.biggerAt, d.point, d.pos = nil, { "TOPRIGHT", "TOPRIGHT", -240, -120 }, { ledger = { "TOPLEFT", "BOTTOMLEFT", 600, 480 }, hub = { "TOPLEFT", "BOTTOMLEFT", 600, 480 } }
G.samePlaces() G.samePlaces()
check("the small windows stay where they were", d.point[3] == -200 and d.point[4] == -100 and d.pos.ledger[3] == 500 and d.pos.hub[3] == 600, d.point[3])
done()
