-- Waylaid Crates, and a recipe's tooltip (12/29/2026).
dofile((arg[0]:match("^(.*)/") or ".") .. "/setup.lua")
local A = ROOT .. "/addon/MarginScanner/"
AuctionHouseFrame = nil
for _, f in ipairs({ "MarginHub", "MarginHubPages", "MarginHubRaid", "MarginRaidList", "MarginRequests", "MarginLevels", "MarginLevel", "MarginHubLevel", "MarginHubCrates" }) do dofile(A .. f .. ".lua") end
fireAll("PLAYER_LOGIN")
local HB, IT, LV, MC, g = MarginHub, MarginItems, MarginLevel, MarginCrates, MarginGold.db()
g.house, g.startDone, MarginHouse.detected = "1:113", true, "1:113"
local function plain(t) return (tostring(t or ""):gsub("|T[^|]*|t", ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end

-- the shipped file: every crate reads whole
check("30 crates, each with something to fill it", #MC.list() == 30 and #MC.list()[30].fill > 0 and MC.list()[1].name == "Apprentice Curiosities" and MC.list()[1].favor == 5)

MarginCrateList = "Small Herbs:5:1*20+2*10|Big Cloth:40:3*2+4*20|Odd Parts:10:5*4|Far Ore:10:9*20"
MarginLevelRecipes = { Tailoring = "3:1:1:50:90:0:1:4*2:|3:1:1:0:0:0:77:4*1:|20:1:200:0:0:0:800:4*10:|21:1:250:0:0:0:801:4*10:|22:2:1:50:90:0:802:9*1:|0:1:1:50:90:0:803:4*1:Enchant X" }
local COST, SURE, HERE = { [1] = 10, [2] = 30, [3] = 9000, [4] = 1000, [5] = 500, [800] = 50000, [801] = 90000, [803] = 1 }, { [5] = "rough" }, { [1] = 500, [2] = 500, [3] = 50, [4] = 5000, [5] = 900 }
IT.cost = function(id) return COST[id], SURE[id] or "solid" end
IT.hist = function(id) return HERE[id] and { here = HERE[id], line = {} } or nil end
IT.today = function() return nil end
IT.name = function(id) return ({ [1] = "Leaf", [2] = "Root", [3] = "Bolt", [4] = "Cloth", [901] = "Waylaid Crate: Big Cloth", [902] = "Waylaid Crate: Nope" })[id] or "Item " .. id, 1 end
check("nobody of yours can make it: bought, at its price", MC.best()[3] == nil or MC.best()[2].recipe == nil)
g.skills = { ["Bram Stone-X"] = "Cooking:300,Tailoring:300" }
local b = MC.best()
check("the cheapest Favor first, what has no price left out", #b == 3 and b[1].crate.name == "Small Herbs" and b[2].crate.name == "Big Cloth" and b[3].crate.name == "Odd Parts" and b[3].thin)
check("the cheapest bundle of two", b[1].id == 1 and b[1].cost == 200 and b[1].each == 40)
check("made when that's cheaper than bought", b[2].id == 3 and b[2].recipe ~= nil and b[2].cost == 4000)
HERE[1] = 12
check("fewer listed than it takes: the other one", MC.best()[1].id == 2)
COST[2] = nil
check("...unless nothing else fills it, and then it says so", MC.best()[1].id == 1 and MC.best()[1].thin == true)
HERE[1], COST[2] = 500, 30

HB.open("crates")
local p = HB.pages.crates.frame
check("no crates of your own: nothing to add yet", not p.add:IsEnabled() and not p.mine:IsShown() and #p.L.data == 3)
p.L.data[1].go()
check("a click picks a line", p.L.data[1].on == true and p.add:IsEnabled() and p.add.text:GetText() == "Add 1 to shopping list")
p.L.data[1].go()
check("another lets it go", not p.L.data[1].on and not p.add:IsEnabled())
p.L.data[1].go() p.L.data[2].go()
g.shop = nil
p.add.scripts.OnClick(p.add)
local l = MarginShop.list()
local by = {}
for _, e in ipairs(l.buy) do by[e[1]] = e[2] end
check("what's picked goes on the list, a made one as its materials", by[1] == 20 and by[4] == 4 and by[3] == nil and p.add.text:GetText() == "On your list" and next(p.picked) == nil)
g.shop = nil
g.inv = { [MarginBags.who()] = { bags = { [901] = 2, [902] = 1, [1] = 5 }, bank = { [901] = 1 }, at = NOW } }
HB.refresh(true)
local mine, n = MC.mine()
check("the crates in your bags and bank", n == 4 and mine["Big Cloth"] == 3)
check("said on their line, and the button adds what they need", plain(p.L.data[2].sub):find("3 in your bags") ~= nil and p.add.text:GetText() == "Add what your crates need" and p.add:IsEnabled())
p.add.scripts.OnClick(p.add)
by = {}
for _, e in ipairs(MarginShop.list().buy) do by[e[1]] = e[2] end
check("...as often as you have them", by[4] == 12 and by[1] == nil)
p.mine.scripts.OnClick(p.mine)
check("Only the crates I have", #p.L.data == 1 and p.mine.text:GetText() == "All crates")
p.mine.scripts.OnClick(p.mine)
check("all again", #p.L.data == 3)

-- a recipe's tooltip
MarginAuction.normal = function(id) return ({ [20] = 40000, [21] = 5000, [22] = 100 })[id], "solid" end
local lines, link
local tt = { GetItem = function() return "x", link end, AddDoubleLine = function(_, a, c) lines[#lines + 1] = plain(a) .. " / " .. plain(c) end, AddLine = function(_, a) lines[#lines + 1] = plain(a) end }
local function tip(id) lines, link = {}, "|Hitem:" .. id .. ":0|h[x]|h" LV.tooltipLine(tt) return table.concat(lines, "; ") end
local me = MarginBags.who()
g.recipes, g.skills = { ["Lina-X"] = { Tailoring = "20=1:4*10" } }, { ["Bram-X"] = "Alchemy:300,Tailoring:210", ["Kid-X"] = "Tailoring:20" }
-- sells 4g less the 5% cut = 3g 80s, costs 1g: makes 2g 80s; the recipe is 5g
check("pays for itself after two, and who", tip(800):find("^Pays for itself after 2 / makes %+") ~= nil and tip(800):find("Lina knows it \194\183 Bram could learn it") ~= nil, tip(800))
check("one that loses says so", tip(801):find("^Doesn't pay at today's prices / loses ") ~= nil and tip(801):find("Nobody of yours knows it yet") ~= nil, tip(801))
check("no price for what goes in: only who", tip(802):find("^Nobody of yours") ~= nil or tip(802):find("could learn it") ~= nil, tip(802))
check("not a recipe, or an enchant's formula: nothing", tip(1) == "" and tip(803) == "")
MarginHome.professions = function() return "Tailoring:300" end
LV.noteSkills()
check("your own professions are kept", g.skills[me] == "Tailoring:300")
local crew = LV.crew("Tailoring", LV.teaches(801).r)
check("you first", crew == "You could learn it", crew)
g.recipes[me] = { Tailoring = "21=1:4*10" }
check("you know it", LV.crew("Tailoring", LV.teaches(801).r) == "You know it")
g.priceTip = false
check("prices on items off: nothing", tip(800) == "")
-- a recipe that makes three at a time: so many crafts, not so many items (12/29/2026)
MarginCrateList = "Parts:9:3*45"
MarginLevelRecipes = { Tailoring = "3:3:1:50:90:0:1:4*2:" }
COST[3], COST[4], HERE[4] = 9000, 1000, 1000000
local make, buy = MC.wants({ Parts = 1 })
check("15 crafts for 45, and what 15 take", make[1][1] == 3 and make[1][2] == 15 and buy[1][1] == 4 and buy[1][2] == 30, make[1] and make[1][2])
done()
