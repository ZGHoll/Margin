-- Sticky note (1.7.21): opens with /margin note, keeps its text, stays until its x, back after a reload.
dofile((arg[0]:match("^(.*)/") or ".") .. "/setup.lua")
CHAT = {}
SlashCmdList.MARGINSCANNER("note")
local W = MarginNote.window()
check("/margin note opens it", W and W.shown)
SlashCmdList.MARGINSCANNER("note buy 20 Runecloth")
SlashCmdList.MARGINSCANNER("note check the mail")
check("adds lines", W.edit:GetText() == "buy 20 Runecloth\ncheck the mail", W.edit:GetText())
check("text kept", MarginScannerDB.gold.note.text == "buy 20 Runecloth\ncheck the mail")
check("open remembered", MarginScannerDB.gold.note.open == true)
W.edit.scripts.OnEscapePressed(W.edit)
check("Escape doesn't close it", W.shown)
W.close.scripts.OnClick(W.close)
check("x closes it", not W.shown and MarginScannerDB.gold.note.open == false)
check("text still there for next time", MarginScannerDB.gold.note.text:find("Runecloth", 1, true) ~= nil)
MarginScannerDB.gold.note.open = true
fireAll("PLAYER_LOGIN")
check("back after a reload when it was up", W.shown)
check("in /margin help", (function() CHAT = {} SlashCmdList.MARGINSCANNER("help all") for _, l in ipairs(CHAT) do if tostring(l):find("/margin note", 1, true) then return true end end return false end)())
-- resizing always stops when the mouse button is up, even if it's let go off the grip
local stopped = 0
W.StopMovingOrSizing = function() stopped = stopped + 1 end
W.grip.scripts.OnMouseDown(W.grip)
check("resizing", W.sizing == true)
IsMouseButtonDown = function() return false end
W.sizeWatch.scripts.OnUpdate(W.sizeWatch, 0.01)
check("stops once the button is up", not rawget(W, "sizing") and stopped == 1, tostring(rawget(W, "sizing")) .. " " .. stopped)
check("watcher off again", rawget(W.sizeWatch.scripts, "OnUpdate") == nil)
done()
