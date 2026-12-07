-- The minimap button's right-click opens what you pick in Settings (default: the gold per hour window).
dofile((arg[0]:match("^(.*)/") or ".") .. "/setup.lua")
fireAll("PLAYER_LOGIN")
local MM, d = MarginMinimap, MarginGold.db()
check("default: gold per hour", MM.rightChoice()[1] == "gold")
MarginSettings.open()
local row
for _, r in ipairs(MarginToolsSettings.rows) do if r.spec.kind == "cycle" then row = r end end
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
done()
