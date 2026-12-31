-- 1.5.1 speed and feel: text set only when it changes, remembered window positions, /margin perf, one tooltip pass.
dofile((arg[0]:match("^(.*)/") or ".") .. "/setup.lua")
fireAll("PLAYER_LOGIN")
local UI = MarginUI
local d = MarginGold.db()
d.house = "1:113"

-- text only when it changes
local fs = CreateFrame("Frame"):CreateFontString()
local sets = 0
local orig = fs.SetText
fs.SetText = function(self, t) sets = sets + 1 self.text = t end
UI.setText(fs, "A") UI.setText(fs, "A") UI.setText(fs, "B")
check("same text isn't set again", sets == 2, sets)
fs.text = "C"   -- something else changed it directly
UI.setText(fs, "B")
check("still right after a direct change", fs.text == "B")

-- remembered positions: dragging saves, building again restores
local f = CreateFrame("Frame")
local hooked = {}
f.HookScript = function(self, name, fn) hooked[name] = fn end
f.GetPoint = function() return "TOPLEFT", nil, "TOPLEFT", 120.4, -80.6 end
UI.place(f, "test")
hooked.OnDragStop(f)
check("position saved", d.pos and d.pos.test and d.pos.test[1] == "TOPLEFT" and d.pos.test[3] == 120 and d.pos.test[4] == -81, d.pos and d.pos.test)
local g = CreateFrame("Frame")
local placed
g.SetPoint = function(_, p, _, rp, x, y) placed = { p, rp, x, y } end
UI.place(g, "test")
check("position restored", placed and placed[1] == "TOPLEFT" and placed[3] == 120 and placed[4] == -81)

-- windows beside the auction house and profession window: start on their anchor, drag anywhere, remembered
d.pos.auction = nil
local a = CreateFrame("Frame")
local anchoredTo
a.SetPoint = function(_, p, rel) anchoredTo = rel end
a.SetPoint(a, "TOPLEFT", "AH")
UI.movable(a, "auction")
check("first time: stays on its anchor", anchoredTo == "AH", anchoredTo)
check("can be dragged", a.scripts.OnDragStart ~= nil and a.scripts.OnDragStop ~= nil)
a.GetPoint = function() return "TOPLEFT", nil, "BOTTOMLEFT", 600, 700 end
a.scripts.OnDragStop(a)
a.hooks.OnDragStop(a)
check("drag saves where it is", d.pos.auction and d.pos.auction[3] == 600 and d.pos.auction[4] == 700, d.pos.auction)
local a2 = CreateFrame("Frame")
local at
a2.SetPoint = function(_, p, rel, rp, x, y) at = { p, x, y } end
UI.movable(a2, "auction")
check("opens where you left it", at and at[2] == 600 and at[3] == 700)
-- Dock (the Settings button and /margin dock): back on the anchor, now and next time
local back
a2.ClearAllPoints = function() end
a2.SetPoint = function(_, p, rel) back = rel end
UI.dock()
check("dock forgets the saved spot", d.pos.auction == nil and d.pos.profession == nil)
d.pos.profession = { "TOPLEFT", "BOTTOMLEFT", 1, 2 }
SlashCmdList.MARGINSCANNER("dock")
check("/margin dock works too", d.pos.profession == nil and tostring(CHAT[#CHAT]):find("usual spot") ~= nil, CHAT[#CHAT])
local S = MarginSettings
local dockRow
for _, g in ipairs(S.GROUPS) do for _, sp in ipairs(g[2]) do if sp.kind == "button" and sp.text == "Reset positions" then dockRow = sp end end end
check("Settings has a Reset positions button", dockRow ~= nil)
d.pos.auction = { "TOPLEFT", "BOTTOMLEFT", 5, 5 }
dockRow.run()
check("the Reset button forgets every saved place", d.pos == nil)
d.pos = {}
for _, file in ipairs({ "MarginAuction.lua", "MarginProfession.lua" }) do
  local src = io.open("addon/MarginScanner/" .. file):read("*a")
  check(file .. " panel is movable", src:find("MarginUI.movable%(") ~= nil)
end

-- /margin perf
local n = 0
debugprofilestop = debugprofilestop or function() n = n + 1 return n end
UI.timed("something", function() return 1 end)
SlashCmdList.MARGINSCANNER("perf")
check("perf lists what it timed", CHAT[#CHAT - 1] and (CHAT[#CHAT - 1]):find("something") ~= nil or (CHAT[#CHAT]):find("something") ~= nil, CHAT[#CHAT])
SlashCmdList.MARGINSCANNER("perf reset")
check("perf reset", next(UI.perf) == nil)

-- one tooltip pass: price line and disenchant line, one redraw
local lines, shows = {}, 0
local tip = { GetItem = function() return "x", "|Hitem:10620::|h" end, AddDoubleLine = function(_, l) lines[#lines + 1] = l end,
  AddLine = function(_, l) lines[#lines + 1] = l end, Show = function() shows = shows + 1 end }
UI.itemTooltip(tip)
check("price line added", lines[1] and lines[1]:find("Margin", 1, true) ~= nil, lines[1])
check("one redraw", shows == 1, shows)
UI.itemTooltip(tip, true)
check("while the game builds it: no redraw of Margin's own (the game shows it right after)", shows == 1 and #lines >= 2, shows)
-- /margin lag: the game's own measuring, only for the slow frames
do
  Enum = Enum or {} Enum.AddOnProfilerMetric = { LastTime = 3 }
  local took = { MarginScanner = 1, Other = 30 }
  C_AddOns = C_AddOns or {}
  C_AddOns.GetNumAddOns = function() return 3 end
  C_AddOns.GetAddOnInfo = function(i) return ({ "MarginScanner", "Other", "Off" })[i] end
  C_AddOns.IsAddOnLoaded = function(i) return i < 3 end
  C_AddOnProfiler = { IsEnabled = function() return true end, GetAddOnMetric = function(name) return took[name] end, GetOverallMetric = function() return 31 end }
  SlashCmdList.MARGINSCANNER("lag")
  local f = UI.lagFrame
  for i = 1, 1000 do if f.shown == false then break end f.scripts.OnUpdate(f, i % 10 == 0 and 0.1 or 0.02) end
  check("lag: names who took the slow frames", CHAT[#CHAT]:find("Other 30%%, MarginScanner 1%%") ~= nil and CHAT[#CHAT]:find("the worst 100 ms", 1, true) ~= nil, CHAT[#CHAT])
  check("lag: says what else was in them", CHAT[#CHAT]:find("had a new tooltip, 0 fetched items (0 fetched in all)", 1, true) ~= nil, CHAT[#CHAT])
  check("lag: with and without Margin's lines", CHAT[#CHAT]:find("With Margin's lines on tooltips: 28 ms a frame", 1, true) ~= nil and CHAT[#CHAT]:find("Without them (every other 2 seconds): 28 ms", 1, true) ~= nil, CHAT[#CHAT])
  local before = #lines
  UI.itemTooltip(tip, true)
  check("lag: Margin's lines are back after it", #lines > before)
  check("lag: kept in the save", MarginScannerDB.lagLog and #MarginScannerDB.lagLog == 1)
  C_AddOnProfiler = nil
  SlashCmdList.MARGINSCANNER("lag")
  check("lag: a game without it says so", CHAT[#CHAT]:find("can't measure", 1, true) ~= nil, CHAT[#CHAT])
end
-- a row of Margin's with lines of its own: it draws the tooltip itself, so they stay
do
  local times, asked = 0, 0
  GameTooltip.RefreshDataNextUpdate = function() asked = asked + 1 end
  local wasOwner, wasItem, wasShown = rawget(GameTooltip, "GetOwner"), rawget(GameTooltip, "GetItem"), rawget(GameTooltip, "IsShown")
  local row = CreateFrame("Button") row.redrawTip = function(s) if s == row then times = times + 1 end end
  GameTooltip.GetOwner = function() return row end GameTooltip.GetItem = function() return "x", "|Hitem:10620::|h" end GameTooltip.IsShown = function() return true end
  UI.shiftWatch.scripts.OnEvent(UI.shiftWatch, "MODIFIER_STATE_CHANGED", "LSHIFT", 1)
  check("Shift on a row with its own lines", times == 1 and asked == 0, times .. " " .. asked)
  row.redrawTip = nil
  UI.shiftWatch.scripts.OnEvent(UI.shiftWatch, "MODIFIER_STATE_CHANGED", "LSHIFT", 1)
  check("Shift on anything else: the game's way", times == 1 and asked == 1)
  GameTooltip.GetOwner, GameTooltip.GetItem, GameTooltip.IsShown = wasOwner, wasItem, wasShown
end
-- Shift: the game redraws the tooltip that's up, once a press; never in a fight, never for another key
local again = 0
GameTooltip.RefreshDataNextUpdate = function() again = again + 1 end
GameTooltip.GetItem = function() return "x", "|Hitem:10620::|h" end
GameTooltip.IsShown = function() return true end
local press = UI.shiftWatch.scripts.OnEvent
press(UI.shiftWatch, "MODIFIER_STATE_CHANGED", "LSHIFT", 1)
check("Shift redraws the tooltip", again == 1, again)
press(UI.shiftWatch, "MODIFIER_STATE_CHANGED", "LCTRL", 1)
check("another key doesn't", again == 1, again)
local fight = InCombatLockdown
InCombatLockdown = function() return true end
press(UI.shiftWatch, "MODIFIER_STATE_CHANGED", "LSHIFT", 1)
check("nor in a fight", again == 1, again)
InCombatLockdown = fight
GameTooltip.IsShown = function() return false end

-- the click sound: on with Animations and sounds, as its switch in Settings says (until 12/23/2026 it stayed off by itself)
local played, when = 0, GetTime
PlaySound = function() played = played + 1 end
local at = GetTime()
GetTime = function() at = at + 1 return at end
d.clickSound, d.fade = nil, nil
UI.click()
check("sound from the start", played == 1, played)
d.fade = false
UI.click()
check("none when switched off", played == 1, played)
d.fade, d.clickSound = true, true
UI.click()
check("sound when switched on again", played == 2, played)
GetTime = function() return at + 1 end
UI.click() UI.click()
check("one click, one sound", played == 3, played)
GetTime, d.fade, d.clickSound = when, nil, nil
-- Esc: closes the Margin window opened last, one per press
local w1, w2 = CreateFrame("Frame"), CreateFrame("Frame")
UI.escapable(w1) UI.escapable(w2)
w1:Show() w2:Show()
local proxy = _G.MarginToolsEscape
check("Esc stand-in is in the game's Esc list", proxy ~= nil and (function() for _, n in ipairs(UISpecialFrames or {}) do if n == "MarginToolsEscape" then return true end end end)())
check("stand-in shown while a window is open", proxy and proxy:IsShown())
proxy:Hide()
check("first Esc closes the last-opened window only", not w2:IsShown() and w1:IsShown())
proxy:Show() proxy:Hide()
check("next Esc closes the other", not w1:IsShown())
done()
