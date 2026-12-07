-- Dungeon tracker: opens on entering a dungeon (full view), counts raw gold plus looted items at their price,
-- shows the bosses, can be closed for the run, and ends with a chat line.
dofile((arg[0]:match("^(.*)/") or ".") .. "/setup.lua")
fireAll("PLAYER_LOGIN")
local d = MarginGold.db()
d.house = "1:113"
-- the game's journal knows this dungeon's bosses
EJ_GetInstanceForMap = function(map) return map == 36 and 63 or 0 end
local BOSSES = { "Rhahk'Zor", "Sneed", "Gilnid", "Mr. Smite", "Captain Greenskin", "Edwin VanCleef" }
EJ_GetEncounterInfoByIndex = function(i, inst) if inst == 63 then return BOSSES[i] end end
IsInInstance = function() return true, "party" end
GetInstanceInfo = function() return "Deadmines", "party", 1, "Normal", 5, 0, false, 36 end
fireAll("PLAYER_ENTERING_WORLD")
local W = MarginToolsRun
check("opens when you enter a dungeon", W and W.shown)
check("full view by default", d.runCompact == nil and W.raw.l.shown)
check("title is the dungeon", W.title.text == "Deadmines", W.title.text)
-- loot: 1g 06s raw gold, 3 Peacebloom (15s each at 1:113 before the cut), 2 grey Rabbit's Feet (40c vendor)
d.run.money = 10600
d.run.items[2447] = 3
d.run.items[3300] = 2
fireAll("BOSS_KILL", 1, "Rhahk'Zor")
fireAll("BOSS_KILL", 2, "Sneed")
local w = MarginRun.worth()
local each = MarginGold.valueOf(2447)
check("items at their price, greys at vendor", w.itemsTotal == each * 3 + 80, w.itemsTotal)
check("gold earned = raw gold + items", w.total == 10600 + each * 3 + 80, w.total)
check("raw gold row named as agreed", tostring(W.raw.l.text):find("Raw gold looted") ~= nil, W.raw.l.text)
local list, total = MarginRun.bosses()
check("all six bosses listed, two killed", total == 6 and list[1].killed and list[2].killed and not list[3].killed)
check("greys folded into one row", tostring(W.itemRows[2] and W.itemRows[2].l.text):find("Grey items") ~= nil)
-- compact view
W.size.scripts.OnClick(W.size)
check("compact: boss count", tostring(W.bossLine.v.text) == "2 of 6", W.bossLine.v.text)
W.size.scripts.OnClick(W.size)
check("back to full", d.runCompact == nil and W.raw.l.shown)
-- closed: stays closed for this run, even after a zone change inside
W.close.scripts.OnClick(W.close)
fireAll("ZONE_CHANGED_NEW_AREA")
check("closed stays closed for the run", not W.shown)
SlashCmdList.MARGINSCANNER("tracker")
check("/margin tracker opens it again", W.shown)
-- leaving hides it; the chat line when the run is saved
IsInInstance = function() return false, "none" end
fireAll("ZONE_CHANGED_NEW_AREA")
check("hidden outside", not W.shown)
d.run.loots, d.run.secs = 5, 1800
local line = MarginRun.summary(d.run)
check("chat line: time, bosses, gold", line:find("Deadmines done in 30:00, 2 of 6 bosses") ~= nil and line:find("raw gold") ~= nil, line)
-- turned off: doesn't open
SlashCmdList.MARGINSCANNER("tracker off")
d.run = nil
IsInInstance = function() return true, "party" end
fireAll("PLAYER_ENTERING_WORLD")
check("off: doesn't open", not W.shown)
done()
