-- The item page (12/29/2026, "You and this item"): what you bought and sold on the chart and in numbers, a day under the
-- mouse, a price of your own, and what it's used in.
dofile((arg[0]:match("^(.*)/") or ".") .. "/setup.lua")
local A = ROOT .. "/addon/MarginScanner/"
AuctionHouseFrame = nil
for _, f in ipairs({ "MarginHub", "MarginHubFan", "MarginHubPages", "MarginHubPlan", "MarginHubTrade", "MarginHubWhere", "MarginHubRaid", "MarginRaidList", "MarginRequests", "MarginLevels", "MarginLevel", "MarginHubLevel", "MarginWatch" }) do dofile(A .. f .. ".lua") end
fireAll("PLAYER_LOGIN")
local HB, IT, g = MarginHub, MarginItems, MarginGold.db()
g.house, g.startDone, MarginHouse.detected = "1:113", true, "1:113"
local function plain(t) return (tostring(t or ""):gsub("|T[^|]*|t", ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
local function rows(L) local t = {} for _, r in ipairs(L.data) do t[plain(r.name)] = plain(r.value) end return t end
local LINE = { 100, 120, 110, 130, 90, 95, 105, 115, 0, 125 }
IT.hist = function(id) return id == 7 and { line = LINE, here = 40, all = 400, sold = 90 } or nil end
IT.today = function(id) return ({ [7] = 12500, [20] = 90000, [21] = 500, [22] = 40000 })[id] end
MarginAuction.normal = function(id) return ({ [7] = 12000, [20] = 80000, [21] = 500, [22] = 40000, [8] = 1000 })[id], id == 22 and "rough" or "solid" end
MarginBags.counts = function(id) return id == 7 and 3 or 0 end
MarginLevelRecipes = { Alchemy = "20:1:200:210:220:0:1:7*2+8*1:|21:1:200:210:220:0:1:7*1:|22:1:200:210:220:0:1:7*1:|23:1:200:210:220:0:1:7*1:", Enchanting = "0:1:200:210:220:0:1:7*1:Enchant X - Y" }
local function day(n) return date("%Y-%m-%d", time() - n * 86400) end

local p
local function facts() local t = {} for i, c in ipairs(p.cells) do if c.name:IsShown() then t[plain(c.name:GetText())] = plain(c.value:GetText()) t[i] = plain(c.name:GetText()) end end return t end
local function at(f, k) for n, v in pairs(f) do if type(n) == "string" and n:find(k, 1, true) == 1 then return v, n end end end
do local wide = HB.wide HB.wide = function(t, size) return wide((tostring(t or ""):gsub("|T.-|t", "x")), size) end end   -- (the mock measures a coin's code as letters)
HB.open("item", 7)
p = HB.pages.item.frame
local f = facts()
check("its price big, and next to its usual one", plain(p.name:GetText()) ~= "" and plain(p.value:GetText()) ~= "" and plain(p.unit:GetText()):find("^4%% above its usual ") ~= nil, plain(p.unit:GetText()))
check("nothing bought or sold: the market's facts first", f[1] == "You have" and f["You have"]:find("^3, worth") ~= nil and f["Listed here"] == "40 of 400 in all" and at(f, "You bought") == nil, table.concat(f, "; "))
check("the line, its days and no dots", p.chart:IsShown() and (p.key:GetText() or "") == "" and #p.g.marks == 0 and plain(p.g.to:GetText()):find("^Today") ~= nil)
check("lowest and highest of the days it had a price, today's with them", f["Lowest in 10 days"] == plain(MarginGold.coins(90, true)) and f["Highest in 10 days"] == plain(MarginGold.coins(12500, true)), f["Lowest in 10 days"])
do   -- from edge to edge: the line goes on to both of the window's sides, and never stands over a day without a price
  local n, left, right = 0, 1e9, -1e9
  for _, s in ipairs(p.g.segs) do if s:IsShown() then n = n + 1 end end
  check("9 pieces of line: 8 days beside each other, and out to the right edge; none over the missing day", n == 7 + 2, n)
end

g.ahItems = { [day(5)] = { b7 = { 10, 90000 } }, [day(2)] = { b7 = { 2, 20000 }, s7 = { 8, 100000 } }, [day(1)] = { s7 = { 1, 10 } }, [day(40)] = { b7 = { 1, 1 } } }
g.ahAll = { b7 = { 12, 110000 }, s7 = { 9, 100010 } } g.ahFrom = day(40)
HB.refresh()
f = facts()
local bought, since = at(f, "You bought")
check("what you bought and sold, in all, since when", bought:find("^12 for") ~= nil and at(f, "You sold"):find("^9 for") ~= nil and since:find("since %d%d/%d%d/%d%d%d%d$") ~= nil, since)
check("behind so far: said, in red", f["You're behind"] ~= nil and f["You're behind"]:sub(1, 1) == "-")
check("yours first, in the first row", f[1]:find("^You bought") ~= nil and f[4] == "You have" and #p.cells == 8)
local shown = 0
for _, m in ipairs(p.g.marks) do if m[2]:IsShown() then shown = shown + 1 end end
check("a dot for each day and side, none on a day without a price", shown == 3, shown)
check("the key names both", (p.key:GetText() or ""):find("bought") ~= nil and (p.key:GetText() or ""):find("sold") ~= nil)
p.g.point(5)
check("a day under the mouse: its price and what you did", p.g.tip:IsShown() and plain(p.g.tip.a:GetText()):find("^%d%d/%d%d/%d%d%d%d") ~= nil and plain(p.g.tip.b:GetText()):find("^you bought 10 for") ~= nil)
p.g.point(9)
check("a day without a price: nothing", not p.g.tip:IsShown())
p.g.point(8)
check("both on one day", plain(p.g.tip.b:GetText()):find("you bought 2 for .-, you sold 8 for") ~= nil)
g.ahAll.s7 = { 20, 300000 }
HB.refresh()
check("a redraw takes the day away", not p.g.tip:IsShown())
check("ahead", facts()["You're ahead"]:sub(1, 1) == "+")

-- the buttons
check("the ones in use, in a row", p.add:IsShown() and p.watch:IsShown() and p.uses:IsShown() and not p.find:IsShown())
p.add.scripts.OnClick(p.add) p.add.scripts.OnClick(p.add)
check("Add to list: one more a click, and it says how many", p.add.text:GetText() == "Added 2" and MarginShop.list().buy[1][2] == 2, p.add.text:GetText())
MarginShop.clear()
p.watch.scripts.OnClick(p.watch)
check("Tell me under a price: watched, its box open", HB.current() == "watch" and MarginWatch.entry(7) ~= nil and HB.pages.watch.frame.edit.id == 7)
HB.open("item", 7)
check("...and the button says your price", (p.watch.text:GetText() or ""):find("^Watching: under ") ~= nil)
p.uses.scripts.OnClick(p.uses)
local u = HB.pages.usedin.frame
check("Recipes: what sells for more than it costs first, a guess left out", HB.current() == "usedin" and #u.L.data == 2 and u.L.data[1].item == 20 and u.L.data[2].item == 21)
check("a loss is said as one", plain(u.L.data[2].value):sub(1, 1) == "-" and plain(u.L.data[1].value):sub(1, 1) == "+")
check("how many know a price", (u.h.sub:GetText() or ""):find("^Used in 4 recipes") ~= nil and (u.h.sub:GetText() or ""):find("2 with a price here") ~= nil)
u.L.data[1].go()
check("a recipe opens what it makes", HB.current() == "item" and p.id == 20 and not p.uses:IsShown() and at(facts(), "You bought") == nil)
done()
