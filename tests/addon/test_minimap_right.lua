-- The minimap button's right-click opens what you pick in Settings (default: the gold per hour window).
dofile((arg[0]:match("^(.*)/") or ".") .. "/setup.lua")
fireAll("PLAYER_LOGIN")
local MM, d = MarginMinimap, MarginGold.db()
check("default: gold per hour", MM.rightChoice()[1] == "gold")
MarginSettings.open()
local row
local shiftRow
for _, r in ipairs(MarginToolsSettings.rows) do if r.spec.kind == "cycle" then if r.spec.slot == "shift" then shiftRow = r elseif not row then row = r end end end
check("Settings has the row, showing the choice", row and tostring(row.ctl.text.text):find("Gold per hour") ~= nil, row and row.ctl.text.text)
row.ctl.scripts.OnClick(row.ctl, "LeftButton")
check("a click moves to the next choice", d.minimapRight == "de" and tostring(row.ctl.text.text):find("Disenchant queue") ~= nil, row.ctl.text.text)
row.ctl.scripts.OnClick(row.ctl, "RightButton")
check("right-click goes back (and the default isn't saved)", d.minimapRight == nil)
row.ctl.scripts.OnClick(row.ctl, "RightButton")
check("back from the first wraps to the last: Nothing", d.minimapRight == "none")
d.minimapRight = "de"
MM.refresh()
local opened = false
local real = MarginDEQueue.toggle
MarginDEQueue.toggle = function() opened = true end
MarginToolsMinimapButton.scripts.OnClick(MarginToolsMinimapButton, "RightButton")
check("right-clicking the minimap button opens the pick", opened)
MarginDEQueue.toggle = real
-- Shift+right-click: its own pick, Sticky note unless you choose another
check("Shift+right-click default: sticky note", MM.rightChoice("shift")[1] == "note")
check("Settings has its own row", shiftRow and tostring(shiftRow.ctl.text.text):find("Sticky note") ~= nil, shiftRow and shiftRow.ctl.text.text)
IsShiftKeyDown = function() return true end
MarginToolsMinimapButton.scripts.OnClick(MarginToolsMinimapButton, "RightButton")
check("Shift+right-click opens the sticky note", MarginNote.window() and MarginNote.window().shown)
shiftRow.ctl.scripts.OnClick(shiftRow.ctl, "LeftButton")
check("its pick changes on its own", d.minimapShiftRight == "none" and d.minimapRight == "de", d.minimapShiftRight)
IsShiftKeyDown = function() return false end
done()
