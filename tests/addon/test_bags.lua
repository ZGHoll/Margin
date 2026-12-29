-- Counts on your characters: bags always, bank while it's open, a tooltip line across characters.
dofile((arg[0]:match("^(.*)/") or ".") .. "/setup.lua")
local MB = MarginBags
local d = MarginGold.db()
-- bags: bag 0 holds 20 Copper Ore and 5 Linen; bank (-1) holds 10 more ore
local SLOTS = { [0] = { { 2770, 20 }, { 2589, 5 } }, [-1] = { { 2770, 10 } } }
C_Container = {
  GetContainerNumSlots = function(bag) return #(SLOTS[bag] or {}) end,
  GetContainerItemInfo = function(bag, slot) local s = (SLOTS[bag] or {})[slot] return s and { itemID = s[1], stackCount = s[2] } or nil end,
}
fireAll("BAG_UPDATE_DELAYED")
local me = d.inv["Suln-"]
check("bags counted", me and me.bags[2770] == 20 and me.bags[2589] == 5, me and me.bags[2770])
check("bank not seen until opened", me.bank == nil)
fireAll("BANKFRAME_OPENED")
check("bank counted when opened", me.bank and me.bank[2770] == 10, me.bank and me.bank[2770])
-- another character
d.inv["Zachalt-"] = { bags = { [2770] = 4 }, at = 1 }
local total, rows = MB.counts(2770)
check("total across characters", total == 34, total)
check("this character first", rows[1].name == "Suln" and rows[2].name == "Zachalt", rows[1].name)
local lines = {}
local tt = { GetItem = function() return "Copper Ore", "|cffffffff|Hitem:2770::::|h[Copper Ore]|h|r" end,
  AddDoubleLine = function(_, l, r) lines[#lines + 1] = l .. " / " .. r end, AddLine = function() end, Show = function() end }
check("only with Shift", not MB.tooltipLine(tt, true) and #lines == 0)
IsShiftKeyDown = function() return true end
check("tooltip line added", MB.tooltipLine(tt, true) == true)
check("tooltip says the total and split", lines[1] and lines[1]:find("You have 34") and lines[1]:find("Suln 30 %(bank 10%)") and lines[1]:find("Zachalt 4"), lines[1])
-- only in this character's bags: no line (the game shows the stack already)
lines = {}
tt.GetItem = function() return "Linen", "|Hitem:2589::::|h" end
check("own bags only: no line", not MB.tooltipLine(tt, true) and #lines == 0)
-- forget and off
MarginGold.command("alts", "forget Zachalt")
check("forget a character", d.inv["Zachalt-"] == nil)
MarginGold.command("alts", "off")
check("off forgets everything", d.inv == nil and d.altCounts == false)
lines = {}
tt.GetItem = function() return "Copper Ore", "|Hitem:2770::::|h" end
check("off: no tooltip line", not MB.tooltipLine(tt, true))
done()
