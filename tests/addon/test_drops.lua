-- Your big drops, saved for the Windows app's Looted tab (12/23/2026).
dofile((arg[0]:match("^(.*)/") or ".") .. "/setup.lua")
fireAll("PLAYER_LOGIN")
local d = MarginGold.db()
d.house = "1:113"
local P = MarginPrices.prices["1:113"]
-- { name, quality, vendor price, class, subclass, bind }
local function item(id, name, q, class, bind, price) MOCK_ITEMS[id] = { name, q, 100, class, 0, bind } P[id] = price end
item(901, "Big Epic BoE", 4, 4, 2, 1351358)
item(902, "Raid Epic", 4, 2, 1, 5000000)          -- soulbound: no price, whatever a price file says
item(903, "Cheap Blue", 3, 4, 2, 20000)
item(904, "Dear Blue", 3, 2, 2, 400000)
item(905, "Nexus Crystal", 4, 7, 0, 900000)       -- a material
item(906, "Dear Recipe", 3, 9, 0, 500000)         -- tradeable, but doesn't bind when equipped
item(907, "Epic nobody sells", 4, 4, 2, nil)
item(908, "Quest Epic", 4, 15, 4, nil)
local function link(id, name) return "|cffa335ee|Hitem:" .. id .. "::::::::60|h[" .. name .. "]|h|r" end
local function loot(id, name) fireAll("CHAT_MSG_LOOT", "You receive loot: " .. link(id, name) .. ".") end
local function last() return d.drops and d.drops[#d.drops] end

check("nothing to begin with", d.drops == nil)
loot(901, "Big Epic BoE")
local x = last()
check("an epic BoE is kept", x and x.id == 901 and x.n == "Big Epic BoE" and x.q == 4 and x.b == 1, x and x.n)
check("with what it brings after the cut", x and x.v == math.floor(1351358 * 0.95), x and x.v)
check("and when", x and x.t == NOW)
loot(902, "Raid Epic")
check("a soulbound epic, without a price", last().id == 902 and last().v == nil and last().b == nil)
local n = #d.drops
loot(903, "Cheap Blue") loot(905, "Nexus Crystal") loot(908, "Quest Epic")
check("cheap blues, materials and quest items aren't big drops", #d.drops == n, #d.drops)
loot(904, "Dear Blue")
check("a blue worth 10g or more is", last().id == 904 and last().q == 3)
loot(906, "Dear Recipe")
check("a dear recipe too, not called BoE", last().id == 906 and last().b == nil and last().v ~= nil)
loot(907, "Epic nobody sells")
check("an epic without a price is kept without one", last().id == 907 and last().v == nil and last().b == 1)

n = #d.drops
fireAll("CHAT_MSG_LOOT", "Tolan Reed receives loot: " .. link(901, "Big Epic BoE") .. ".")
fireAll("CHAT_MSG_LOOT", "You receive item: " .. link(901, "Big Epic BoE") .. ".")
check("someone else's drop, a purchase or mail isn't yours", #d.drops == n, #d.drops)
issecretvalue = function() return true end
loot(901, "Big Epic BoE")
issecretvalue = nil
check("a hidden chat line is left alone", #d.drops == n)

-- the game may not know the item yet: asked again
MOCK_ITEMS[909] = nil
local after, asks = C_Timer.After, 0
C_Timer.After = function(_, f) asks = asks + 1 if asks == 2 then item(909, "Late Epic", 4, 4, 1) end f() end
MarginDrops.looted("You receive loot: " .. link(909, "Late Epic") .. ".")
check("an item the game loads late is still kept", last().id == 909 and last().n == "Late Epic")
asks = 10
MarginDrops.looted("You receive loot: " .. link(910, "Never Loads") .. ".")
check("one it never loads gives up", asks == 14 and last().id == 909, asks)
C_Timer.After = after

-- both parts off: no work
MarginUI.setFeature("gold", false) MarginUI.setFeature("dungeons", false)
n = #d.drops
loot(901, "Big Epic BoE")
check("off with Gold per hour and Dungeons", #d.drops == n)
MarginUI.setFeature("gold", true)
loot(901, "Big Epic BoE")
check("on with either", #d.drops == n + 1)
MarginUI.setFeature("dungeons", true)

for _ = 1, 40 do loot(902, "Raid Epic") end
check("30 at most", #d.drops == 30, #d.drops)
NOW = NOW + 15 * 86400
loot(901, "Big Epic BoE")
check("older than two weeks goes", #d.drops == 1 and last().id == 901, #d.drops)
done()
