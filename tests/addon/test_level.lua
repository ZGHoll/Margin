-- Level up: the cheapest way from your skill to 300 at today's prices (MarginLevel.lua, MarginHubLevel.lua).
dofile((arg[0]:match("^(.*)/") or ".") .. "/setup.lua")
local A = ROOT .. "/addon/MarginScanner/"
AuctionHouseFrame = nil
for _, f in ipairs({ "MarginHub", "MarginHubFan", "MarginHubPages", "MarginHubPlan", "MarginHubTrade", "MarginHubWhere", "MarginHubRaid", "MarginRaidList", "MarginRequests", "MarginLevels", "MarginLevel", "MarginHubLevel" }) do dofile(A .. f .. ".lua") end
fireAll("PLAYER_LOGIN")
local LV, HB, IT = MarginLevel, MarginHub, MarginItems
local g = MarginGold.db()
g.house, g.startDone, MarginHouse.detected = "1:113", true, "1:113"

-- the file made by tools/level_recipes.py reads whole
for prof in pairs(MarginLevelRecipes) do
  local list, bad, taught = LV.recipes(prof), 0, 0
  local rows = select(2, MarginLevelRecipes[prof]:gsub("|", "")) + 1
  for _, r in ipairs(list) do
    if r.gray > 0 and r.gray <= r.learn or r.gray > 0 and r.yellow < r.learn or #r.mats == 0 or r.item == 0 and not r.name then bad = bad + 1 end
    if r.from == 1 then taught = taught + 1 end
  end
  check(prof .. ": every recipe read", #list == rows and bad == 0 and taught > 10)
end
check("a profession Margin has no recipes for", LV.recipes("Herbalism") == nil)

check("a cooldown craft is known, but never a way to level", LV.recipes("Alchemy").by[12360] == nil and LV.teaches(12958) ~= nil and LV.teaches(12958).r.item == 12360)

-- the chance of a point: certain, then less, then none
local r = { learn = 10, yellow = 20, gray = 40 }
check("chances", LV.chance(r, 9) == 0 and LV.chance(r, 10) == 1 and LV.chance(r, 19) == 1 and LV.chance(r, 30) == 0.5 and LV.chance(r, 40) == 0)

-- a small profession of our own: 1000 bolt (cloth x2), 1001 shirt (bolt x1 + thread), 1002 robe (cloth x10), 1003 from recipe 900
MarginLevelRecipes = { Tailoring = "1000:1:1:60:90:10:1:500*2:|1001:1:1:200:300:0:1:1000*1+501*1:|1002:1:90:200:310:500:1:500*10:|1003:1:150:300:320:0:900:501*1:|0:1:1:300:320:0:0:502*1:Enchant X - Y",
  Cooking = "1100:1:1:310:320:0:1:503*1:" }
local PRICE, STOCK, UP, SURE = { [500] = 300, [501] = 400, [502] = 1, [503] = 100, [1000] = 5000, [900] = 20000 }, {}, {}, {}
IT.cost = function(id) return PRICE[id], SURE[id] or "solid" end
IT.hist = function(id) return UP[id] and { here = UP[id] } or nil end
local own = {}
MarginShop.owned = function(id) return own[id] or 0 end
MarginRequests.all = function() return {} end
local function plan(skill, prof) LV.reset() return LV.plan(prof or "Tailoring", skill) end
UP = { [500] = 1e6, [501] = 1e6, [503] = 1e6, [900] = 1 }
local p = plan(1)
check("starts at your skill and ends at 300", p.steps[1].from == 1 and p.steps[#p.steps].to == 300)
for i = 2, #p.steps do check("no gap before step " .. i, p.steps[i].from == p.steps[i - 1].to) end
check("bolts first: the cheapest", p.steps[1].r.item == 1000 and p.steps[1].need[1][1] == 500)
local used = {}
for _, s in ipairs(p.steps) do used[s.r.item] = s end
check("an enchant you don't know isn't a way", not used[0])
check("a recipe is bought when it saves more than it costs", used[1003] and used[1003].recipe == 20000 and used[1003].from >= 150)
PRICE[900] = 90000000
p = plan(1) used = {}
for _, s in ipairs(p.steps) do used[s.r.item] = s end
check("and not when it costs more than it saves", not used[1003])
-- made instead of bought, and what that takes
PRICE[500] = 300
p = plan(95)
local shirt
for _, s in ipairs(p.steps) do if s.r.item == 1001 then shirt = s end end
check("a dear material you can make is made", shirt and shirt.make[1] and shirt.make[1][1] == 1000 and shirt.make[1][2] == shirt.n)
check("so the list has what goes into it", shirt.need[1][1] == 500 and shirt.need[1][2] == 2 * shirt.n)
local sum = 0
for _, s in ipairs(p.steps) do sum = sum + s.buy - s.back end
check("the total is every step's", math.abs(sum - p.total) < 2)
-- what you own comes off, once
own = { [500] = 50 }
local q = plan(95)
local have = 0
for _, s in ipairs(q.steps) do for _, m in ipairs(s.need) do if m[1] == 500 then have = have + m[3] end end end
check("what you own is counted once over all steps", have == 50 and q.total == p.total - 50 * 300)
own = {}
-- nobody finds 5,000 of something that has 12 up
UP[501] = 12
p = plan(95)
local threads = 0
for _, s in ipairs(p.steps) do for _, m in ipairs(s.need) do if m[1] == 501 then threads = threads + m[2] end end end
check("only what's for sale in those numbers", threads <= 13)
UP[501] = 1e6
SURE[500] = "rough" UP[500] = nil PRICE[500] = 30000
check("a price that's a guess isn't used", plan(95).steps[1].r.item ~= 1002)
SURE[500] = nil UP[500] = 1e6 PRICE[500] = 300
PRICE = {}
check("no prices: said, not made up", plan(1).steps[1].r == nil)
PRICE = { [500] = 300, [501] = 400, [503] = 100, [1000] = 5000 }

-- a step you've bought for stays while prices move, and goes once you've outgrown it
p = plan(95)
local s1 = p.steps[1]
check("onto the list", LV.toList(p, true) > 0 and MarginShop.part("level:Tailoring") ~= nil)
local was = s1.r.item
PRICE[501] = was == 1001 and 900000 or 1 PRICE[500] = was == 1002 and 900000 or 1
check("prices turn: the step stays", plan(95).steps[1].r.item == was and plan(96).steps[1].r.item == was)
check("past it: free again", LV.kept("Tailoring")[3] == s1.to and plan(s1.to).steps[1].r.item ~= was)
g.level = nil
PRICE = { [500] = 300, [501] = 400, [503] = 100, [1000] = 5000 }
LV.reset()

-- your professions: the ones with points to go first, Cooking after the others
MarginHome.professions = function() return "Cooking:40,Herbalism:200,Tailoring:95" end
local mine = LV.mine()
check("only the ones that craft", #mine == 2 and mine[1][1] == "Tailoring" and mine[2][1] == "Cooking")
MarginHome.professions = function() return "Cooking:40,Tailoring:300" end
check("a finished one goes last", LV.mine()[1][1] == "Cooking")

-- the page
MarginHome.professions = function() return "Cooking:40,Tailoring:95" end
g.shop = nil
local function plain(t) return (tostring(t or ""):gsub("|T[^|]*|t", ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
HB.open("level")
local pg = HB.pages.level.frame
check("the page: a row a step, the first one's stretch in front", #pg.L.data == #pg.plan.steps and plain(pg.L.data[1].lead):find("^95%-") ~= nil and pg.h.name:GetText() == "95 to 300")
check("your other profession is a pick", pg.picks[1]:IsShown() and pg.picks[2].prof == "Cooking" and pg.picks[1].on and not pg.picks[3]:IsShown())
pg.buy.scripts.OnClick(pg.buy)
check("Buy the first step: on the list, nothing bought", MarginShop.part("level:Tailoring") ~= nil and pg.buy.text:GetText() == "On your list")
local first, n = MarginShop.part("level:Tailoring"), 0
for id, c in pairs(first) do n = n + 1 end
check("only what that step takes", n == #pg.plan.steps[1].need)
pg.all.scripts.OnClick(pg.all)
local all = 0
for _ in pairs(MarginShop.part("level:Tailoring")) do all = all + 1 end
check("Add all of it: every step's, not counted twice", all >= n and MarginShop.part("level:Tailoring")[500] ~= nil and pg.all.text:GetText() == "All on your list")
own = setmetatable({}, { __index = function() return 1e6 end })
LV.reset() HB.refresh()
check("you have everything: nothing to buy", pg.buy.text:GetText() == "You have it all" and not pg.buy:IsEnabled())
own = {} LV.reset() HB.refresh()
pg.picks[2].scripts.OnClick(pg.picks[2])
check("the other profession", g.levelProf == "Cooking" and plain(pg.L.data[1].lead) == "40-300" and pg.h.name:GetText() == "40 to 300")
g.levelProf = nil HB.refresh(true)
pg.L.data[1].go()
local st = HB.pages.levelstep.frame
check("its button sits across from the name, like on every page", st.price.point[1] == "BOTTOMRIGHT" and st.price.point[5] == -st.h.top - 78, st.price.point[1])
check("a step opens its page: what it takes", HB.current() == "levelstep" and #st.L.data == #pg.plan.steps[1].need and st.box:IsShown())
HB.go("levelstep", 299)
check("...and the last one's", st.s and st.s.to == 300)
MarginHome.professions = function() return "Tailoring:300" end
HB.open("level")
check("at 300: said so, no empty list", pg.h.name:GetText() == "Tailoring is at 300" and not pg.box:IsShown() and not pg.buy:IsShown())
HB.go("levelstep", 95)
check("a step you're past", not st.box:IsShown() and st.h.name:GetText() == "Done")
MarginHome.professions = function() return "" end
check("no profession: no tab", HB.pages.level.show() == false)
-- bolts you've already made come before buying more cloth, once, however many steps want them (12/29/2026)
MarginHome.professions = function() return "Tailoring:1" end
local function totals(q) local t, ready = {}, 0 for _, s in ipairs(q.steps) do for _, m in ipairs(s.need or {}) do t[m[1]] = (t[m[1]] or 0) + m[2] if m[1] == 1000 then ready = ready + m[3] end end end return t, ready end
own = {}
local none = totals(plan(100))
own = { [1000] = 40 }
local with, ready = totals(plan(100))
check("40 bolts of your own: 40 fewer to make, each counted once", ready == 40 and none[500] - with[500] == 80, (none[500] or 0) - (with[500] or 0))
own = { [1000] = 1e6 }
with = totals(plan(100))
check("bolts enough for all of it: no cloth for them", (with[500] or 0) < none[500] and with[1000] ~= nil)
own = {} LV.reset()
g.skills = { ["Bram-X"] = "Cooking:120,Tailoring:80" }
check("one of yours has the skill", LV.someone("Tailoring", 80) and not LV.someone("Tailoring", 81) and not LV.someone("Alchemy", 1) and not LV.someone("ing", 1))
done()
