-- Windows opened from the home window come up in front of it, every time (Zach, 12/19/2026), and go back low after.
dofile((arg[0]:match("^(.*)/") or ".") .. "/setup.lua")
fireAll("PLAYER_LOGIN")
local combat = false
InCombatLockdown = function() return combat end
local UP, LOW = "FULLSCREEN_DIALOG", "MEDIUM"
local function layer(f) return f:GetFrameStrata() end
if MarginToolsHome and MarginToolsHome:IsShown() then MarginToolsHome:Hide() end

local CASES = {
  { "Disenchant", MarginDEQueue.toggle, function() return MarginToolsDisenchant end, true },
  { "Gold per hour", MarginGold.show, function() return MarginToolsGold end, false },
  { "Cooldowns", MarginCooldowns.toggle, function() return MarginToolsCooldowns end, true },
  { "Sticky note", MarginNote.toggle, function() return MarginToolsNote end, true },
}
for _, c in ipairs(CASES) do
  local name, open, win, toggles = c[1], c[2], c[3], c[4]
  if win() and win():IsShown() then win():Hide() end
  open()
  check(name .. ": low on its own", win():IsShown() and layer(win()) == LOW, layer(win()))
  MarginHome.toggle()
  check(name .. ": home is up", MarginToolsHome:IsShown() == true)
  open()   -- already open, under home: the click brings it up instead of closing it
  check(name .. ": a click brings it in front", win():IsShown() and layer(win()) == UP, layer(win()))
  if toggles then
    open()
    check(name .. ": the next click closes it", not win():IsShown())
    open()
    check(name .. ": opened from home, in front", win():IsShown() and layer(win()) == UP, layer(win()))
  end
  MarginToolsHome:Hide()
  check(name .. ": home closed, low again", win():IsShown() and layer(win()) == LOW, layer(win()))
  win():Hide()
end

-- in combat a window with a secure button can't change layer: nothing is tried
MarginDEQueue.toggle() MarginHome.toggle()
local w, calls = MarginToolsDisenchant, 0
rawset(w, "IsProtected", function() return true end)
local real = w.SetFrameStrata
rawset(w, "SetFrameStrata", function(...) calls = calls + 1 return real(...) end)
combat = true
MarginUI.surface(w) MarginToolsHome:Hide()
check("no layer change on a secure window in combat", calls == 0, calls)
done()
