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
check("price line added", lines[1] and lines[1]:find("Margin: usually") ~= nil, lines[1])
check("one redraw", shows == 1, shows)

-- click sound only when switched on
local played = 0
PlaySound = function() played = played + 1 end
UI.click()
check("no sound by default", played == 0)
d.clickSound = true
UI.click()
check("sound when on", played == 1)
done()
