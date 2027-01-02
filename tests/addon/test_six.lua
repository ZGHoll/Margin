-- Margin Tools: seven sections instead of eleven (Zach, 01/01/2027: "condense our menus ... Less to click through, more obvious options",
-- then Gathering, Dungeons and Raid each on their own and no Plan). Their tabs and picks, the best gold in each, Buy & sell side by side, Gold on one page, and every page found by its old name too.
dofile((arg and arg[0] or ""):match("^(.*[/\\])") and (arg[0]:match("^(.*[/\\])") .. "setup.lua") or "tests/addon/setup.lua")
local A = (ROOT and ROOT .. "/addon/MarginScanner/") or ADDON
for _, f in ipairs({ "MarginHub", "MarginHubFan", "MarginHubPages", "MarginHubPlan", "MarginHubTrade", "MarginHubWhere", "MarginHubRaid", "MarginHubBags", "MarginHubNext", "MarginRaidList", "MarginRequests", "MarginLevels", "MarginLevel", "MarginHubLevel", "MarginWatch", "MarginHubCrates", "MarginHubGoal", "MarginHubMoney", "MarginHubFarms" }) do dofile(A .. f .. ".lua") end
local HB, UI = MarginHub, MarginUI
local d = MarginGold.db()
d.startDone, d.house = true, "1:113"
local function plain(t) return (tostring(t or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", "")) end
local function errs(n) check(n, HB.lastError == nil, HB.lastError) HB.lastError = nil end
GetFileIDFromPath = function() return 1 end
MarginHome.professions = function() return "Tailoring:200,Enchanting:150" end
MarginItems.reset()
HB.toggle()
local F = MarginToolsHub
local function picks() local o = {} for _, b in ipairs(F.picks) do if b:IsShown() then o[#o + 1] = b.text:GetText() .. (b.on and "*" or "") end end return table.concat(o, " | ") end
local function pick(word) for _, b in ipairs(F.picks) do if b:IsShown() and b.text:GetText() == word then b.scripts.OnClick(b) return true end end return false end
local function tabs(s) local o = {} for _, t in ipairs(HB.tabsOf(s)) do o[#o + 1] = t.label end return table.concat(o, " | ") end
local function names(L) local o = {} for _, r in ipairs(L.data) do o[#o + 1] = plain(r.name) end return table.concat(o, ",") end
local function off(...) for _, k in ipairs({ ... }) do UI.setFeature(k, false) end end
local function on(...) for _, k in ipairs({ ... }) do UI.setFeature(k, true) end end

-- ================ sections, tabs, picks
check("seven sections, and Settings", table.concat(HB.ORDER or {}, " ") == "crafting gathering dungeons raid prices trade gold settings", table.concat(HB.ORDER or {}, " "))
check("their tabs", tabs("crafting") == "Crafts | Level up | Crates" and tabs("gathering") == "Farm routes | In this zone" and tabs("dungeons") == "Best gold | Dungeon runs" and tabs("raid") == "Raid supplies"
  and tabs("prices") == "Buy low | Market" and #HB.tabsOf("trade") == 1 and #HB.tabsOf("gold") == 1, table.concat({ tabs("crafting"), tabs("gathering"), tabs("dungeons"), tabs("raid"), tabs("prices"), tabs("trade"), tabs("gold") }, " / "))
HB.go("crafts")
check("Crafts: cooldowns beside it, requests only when somebody asked", picks() == "Best to make* | Cooldowns", picks())
pick("Cooldowns")
check("a click goes there, its tab stays lit", HB.current() == "yours" and picks() == "Best to make | Cooldowns*" and HB.tabOf("yours").key == "crafts", picks())
do
  local was, mine = MarginRequests.inbox, MarginRequests.mine
  MarginRequests.mine = function() return {} end
  MarginRequests.inbox = function() return { { key = "a", e = { items = {} } } }, 1 end
  HB.refresh()
  check("somebody asks: Requests is there, with how many", picks():find("Requests 1", 1, true) ~= nil, picks())
  MarginRequests.inbox, MarginRequests.mine = was, mine
  HB.refresh()
  check("and gone again", picks() == "Best to make | Cooldowns*", picks())
end
off("cds") HB.go("yours")
check("cooldowns off: that pick is what's waiting to be made", picks() == "Best to make | To craft*", picks())
on("cds")
HB.go("where")
check("Dungeons' picks", picks() == "All* | With a group | Alone", picks())
HB.go("routes")
check("Gathering's picks: both kinds until you pick one", picks() == "All* | Herbs | Ore", picks())
pick("Ore")
check("what you picked stays", picks() == "All | Herbs | Ore*" and HB.current() == "routes", picks())
HB.go("where") HB.go("routes")
check("...also when you come back", picks() == "All | Herbs | Ore*", picks())
pick("All")
off("gather") HB.go("routes")
check("gathering off: no Gathering at all", HB.current() ~= "routes" and #HB.tabsOf("gathering") == 0 and not F.nav.gathering:IsShown() and F.nav.dungeons:IsShown(), HB.current())
on("gather") off("dungeons") HB.go("where")
check("dungeons off: no Dungeons", HB.current() ~= "where" and #HB.tabsOf("dungeons") == 0 and not F.nav.dungeons:IsShown() and F.nav.gathering:IsShown(), HB.current())
off("raid") HB.refresh()
check("raid off: no Raid", #HB.tabsOf("raid") == 0 and not F.nav.raid:IsShown())
on("raid") HB.go("home")
check("Home, as it was called: the page with everything", HB.current() == "all")
on("gather", "dungeons")
HB.go("trade")
check("Buy & sell's picks", picks() == "All* | Shopping list | Your bags | Auctions | Disenchant", picks())
off("ah") HB.go("trade")
check("auction house off: disenchanting is still there", HB.current() == "de", HB.current())
on("ah")
errs("tabs and picks")

-- ================ an item keeps the section it was opened from, and Back
for _, x in ipairs({ { "market", "prices" }, { "trade", "trade" }, { "bags", "trade" }, { "dungeons", "dungeons" }, { "here", "gathering" } }) do
  HB.go(x[1]) HB.pages.item.tab = x[1] HB.open("item", 2447)
  check("an item opened from " .. x[1] .. " stays in its section", HB.tabOf("item").section == x[2], HB.tabOf("item").section)
  check("no picks on it", picks() == "", picks())
  HB.back()
  check("Back is the page it came from", HB.current() == x[1], HB.current())
end
errs("an item's page")

-- ================ the best gold an hour: for gathering, and for dungeons
do
  local ranked, skill, lv, real, alone = MarginRoute.allRanked, MarginLoop.skill, UnitLevel, MarginPrices.dungeons, MarginFarm.list
  local function R(id, prof, sk, est, map) return { route = { id = id, zone = "Zone " .. id, prof = prof, skill = sk, map = map or 1400 + id:byte() }, est = est } end
  local routes = { R("a", "Herbalism", 230, 500000), R("b", "Mining", 65, 400000), R("c", "Herbalism", 195, 200000), R("x", "Herbalism", 1, 150000, 2000), R("y", "Herbalism", 1, 140000, 2000), R("n", "Herbalism", 1, 0) }
  MarginRoute.allRanked = function() return routes end
  local herb, mine, level
  MarginLoop.skill = function(p) if p == "Herbalism" then return herb end return mine end
  UnitLevel = function() return level end
  local function D(name, rate, levels) return { name, rate, rate / 2, 30, levels, 5, 1, {} } end
  MarginPrices.dungeons = { ["1:113"] = { D("High Hall", 900000, "58-60"), D("Mid Hall", 300000, "44-48"), D("Low Hall", 100000, "17-26") } }
  local function zones() local o = {} for i, x in ipairs((HB.farmList("gathering", true))) do o[i] = x.x.route.zone end return table.concat(o, ",") end
  local farms = {}
  MarginFarm.list = function() return farms end
  herb, mine, level = 200, nil, 46
  HB.go("where") HB.refresh(true)
  local p = HB.pages.where.frame
  check("dungeons for your level, best gold first, no routes among them", names(p.L) == "Mid Hall", names(p.L))
  check("the best one is on top", plain(p.hero.name:GetText()) == "Mid Hall", p.hero.name:GetText())
  check("routes your skill can do, one a zone", zones() == "Zone c,Zone x" and HB.bestRoute().route.id == "c", zones())
  mine = 300
  check("mining learned: its routes too", zones() == "Zone b,Zone c,Zone x", zones())
  level = 47
  farms = { { name = "Low Hall", rate = 350000, mins = 20 }, { name = "Mid Hall", rate = 250000, mine = { rate = 60000, secs = 600, n = 2 } }, { name = "High Hall", rate = 999999, mins = 9 } }
  HB.refresh(true)
  check("alone: once you're past it, or where you farmed yourself, at what you made", names(p.L) == "Low Hall,Mid Hall,Mid Hall", names(p.L))
  check("yours says it's yours", plain(p.L.data[3].sub):find("Alone \194\183 what you made yourself", 1, true) == 1, plain(p.L.data[3].sub))
  check("the opening screen has the first of the list", HB.top("dungeons").name == "Low Hall" and HB.top("dungeons").num == 350000 and HB.top("dungeons").line:find("^Alone, what players made") ~= nil, HB.top("dungeons").line)
  farms, herb, mine, level = {}, nil, nil, 5 HB.refresh(true)
  check("a new character: every dungeon, and it says so", names(p.L) == "High Hall,Mid Hall,Low Hall" and p.box.label:GetText():find("Nothing for your level", 1, true) == 1, names(p.L) .. " " .. p.box.label:GetText())
  level, herb = 20, 300 HB.refresh(true)
  check("level 20: its own dungeon, whatever you can gather", names(p.L) == "Low Hall" and p.box.label:GetText():find("For your level", 1, true) == 1, names(p.L))
  level = 5 HB.refresh(true)
  check("a skill for routes doesn't empty the dungeons", names(p.L) == "High Hall,Mid Hall,Low Hall", names(p.L))
  for _, x in ipairs((HB.farmList("dungeons"))) do check("every kind has its row: " .. x.kind, HB.farmRow[x.kind] ~= nil) end
  MarginPrices.dungeons, routes = { ["1:113"] = {} }, {} HB.refresh(true) HB.farmList("gathering", true)
  check("no prices: said so", #p.L.data == 0 and p.L.empty:GetText():find("No prices for this market", 1, true) == 1, p.L.empty:GetText())
  check("and nothing on the opening screen", HB.top("dungeons") == nil)
  MarginRoute.allRanked, MarginLoop.skill, UnitLevel, MarginPrices.dungeons, MarginFarm.list = ranked, skill, lv, real, alone
  HB.farmList("gathering", true) HB.farmList("dungeons", true)
  errs("where to go")
end

do   -- the best route is one you can do
  local ranked, skill, lv = MarginRoute.allRanked, MarginLoop.skill, UnitLevel
  local r1 = (MarginRoutes or MarginTools and MarginTools.MarginRoutes or {})[1]
  if r1 then
    MarginRoute.allRanked = function() return { { route = r1, est = 770000 } } end
    MarginLoop.skill = function() return 300 end
    HB.farmList("gathering", true)
    local r = HB.bestRoute()
    check("the best route you can do", r and r.route == r1 and r.est == 770000)
    check("...is what the opening screen has", HB.top("gathering").name == r1.zone and HB.top("gathering").num == 770000)
    MarginLoop.skill = function() return nil end
    HB.farmList("gathering", true)
    check("no gathering skill: the price file's own, if any", HB.bestRoute() == nil)
  end
  MarginRoute.allRanked, MarginLoop.skill, UnitLevel = ranked, skill, lv
  HB.farmList("gathering", true)
end

-- ================ Buy & sell, side by side
do
  local snap, answers, tab, normal, knows = MarginUndercut.snapshot, MarginBags.answers, MarginAuction.pickTab, MarginAuction.normal, MarginDEQueue.knowsDE
  local s, a, went = nil, { sell = { total = 0 }, de = {}, vendor = {}, keep = {} }, nil
  MarginUndercut.snapshot = function() return s end
  MarginBags.answers = function() return a end
  MarginAuction.pickTab = function(t) went = t end
  MarginAuction.normal = function(id) if id ~= 999 then return 1000, "solid" end end
  MarginDEQueue.knowsDE = function() return true end
  MarginShop.clear() MarginShop.undo = nil
  AuctionHouseFrame = nil
  HB.go("trade") HB.refresh(true)
  local p = HB.pages.trade.frame
  local buy, sell, up = p.c[1], p.c[2], p.c[3]
  check("nothing yet: each column says what it's for", buy.sub:GetText() == "nothing on your list" and sell.sub:GetText() == "your bags" and up.sub:GetText() == "your auctions" and buy.L.empty:GetText() ~= "" and up.L.empty:GetText() ~= "", buy.sub:GetText())
  check("no Buy, Post or Take down; Paste a list is there", not buy.go:IsShown() and p.paste:IsShown() and not sell.go:IsShown() and not p.de:IsShown() and not up.go:IsShown())
  MarginShop.addTable({ make = {}, buy = { { 2447, 4 }, { 999, 2 } } })
  a = { sell = { { id = 765, count = 12, value = 2400 }, { id = 2770, count = 1, value = 900 }, total = 3300 }, de = { { id = 1 }, { id = 2 } }, vendor = {}, keep = {} }
  s = { at = 1, listed = 3, under = 1, list = { { 765, 20, 100 }, { 2447, 1, 900, 1 }, { 2770, 1, 5000 } } }
  HB.refresh(true)
  check("to buy: what's missing, one without a price says so", #buy.L.data == 2 and plain(buy.L.data[1].sub) == "x4" and plain(buy.L.data[2].value) == "no price" and buy.sub:GetText() == "2 things", plain(buy.L.data[2].value))
  check("to sell: your bags' own answers", #sell.L.data == 2 and sell.L.data[1].item == 765 and sell.sub:GetText() == "2 things in your bags", sell.sub:GetText())
  check("up now: the undercut one first, in red, then by price", up.L.data[1].item == 2447 and up.L.data[1].name:find("ff7b7b", 1, true) ~= nil and up.L.data[2].item == 2770 and up.L.data[3].item == 765 and plain(up.sub:GetText()) == "1 undercut of 3", plain(up.sub:GetText()))
  check("away from the auction house nothing acts on it", not buy.go:IsShown() and not sell.go:IsShown() and not up.go:IsShown())
  check("disenchanting is always there, with how many", p.de:IsShown() and p.de.text:GetText() == "Disenchant 2", p.de.text:GetText())
  AuctionHouseFrame = CreateFrame("Frame") AuctionHouseFrame:Show()
  HB.refresh()
  check("at the auction house: the three buttons", buy.go:IsShown() and sell.go:IsShown() and up.go:IsShown())
  for _, x in ipairs({ { buy, "buy" }, { sell, "sell" }, { up, "auctions" } }) do
    went = nil x[1].go.scripts.OnClick(x[1].go)
    check("its button opens Margin's " .. x[2] .. " tab, and no more", went == x[2], went)
  end
  s.list[2][4], s.under = nil, 0 HB.refresh()
  check("nothing undercut: nothing to take down", not up.go:IsShown() and up.sub:GetText() == "3 up, none undercut", up.sub:GetText())
  a = { sell = { total = 0 }, de = {}, vendor = {}, keep = {} } HB.refresh()
  check("nothing to post: no Post, no Disenchant", not sell.go:IsShown() and not p.de:IsShown())
  MarginBags.answers = answers
  for i, page in ipairs({ "list", "bags", "auctions" }) do
    HB.go("trade") p.c[i].top.scripts.OnClick(p.c[i].top)
    check("a column's name opens all of it: " .. page, HB.current() == page and picks():find("*", 1, true) ~= nil, HB.current())
  end
  AuctionHouseFrame = nil
  MarginUndercut.snapshot, MarginBags.answers, MarginAuction.pickTab, MarginAuction.normal, MarginDEQueue.knowsDE = snap, answers, tab, normal, knows
  MarginShop.clear() MarginShop.undo = nil
  errs("buy and sell")
end

-- ================ Gold on one page
do
  local LG = MarginLedger
  local totals, goal, goalOn = LG.totals, d.goal, d.goalOn
  local T = { bySource = {}, total = 0, chars = 0, days = {} }
  LG.totals = function(n, only) local r = {} for k, v in pairs(T) do r[k] = v end r.only = only return r end
  d.goal, d.goalOn = nil, nil
  HB.go("money") HB.refresh(true)
  local p = HB.pages.money.frame
  check("no goal: what one is for, and a way to set it", p.goal:IsShown() and p.goal.say:IsShown() and not p.goal.bar:IsShown() and p.goal.open.text:GetText() == "Set a goal", p.goal.open.text:GetText())
  check("nothing today: said so", #p.A.data == 0 and p.A.empty:GetText() == "Nothing in or out yet today.")
  d.goal = { "Epic mount", 10000000 }
  T = { bySource = { ah = 500000, loot = 20000, quest = 30000, vendor = 1000, ahbuy = -200000, spent = -17000 }, total = 334000, chars = 2, days = {} }
  HB.refresh(true)
  check("a goal: its name, how far, and its page", p.goal.label:GetText() == "Epic mount" and p.goal.bar:IsShown() and not p.goal.say:IsShown() and p.goal.open.text:GetText() == "Your goal", p.goal.label:GetText())
  check("today: four lines at most, what came in first", #p.A.data <= 4 and #p.A.data > 0 and plain(p.A.data[1].value):find("+", 1, true) == 1, names(p.A))
  check("the biggest three, and the rest added up", names(p.A) == "Auction sales,Quests,Auction buys and fees,Everything else" and plain(p.A.data[4].value):find("40", 1, true) ~= nil, names(p.A) .. " " .. plain(p.A.data[4].value))
  check("the opening screen says the same number, in whole gold", plain(HB.LIVE.gold()) == plain(p.h.big:GetText()):match("^[+-]%d+") .. " today", plain(HB.LIVE.gold()) .. " / " .. plain(p.h.big:GetText()))
  p.goal.open.scripts.OnClick(p.goal.open)
  check("your goal opens", HB.current() == "goal" and HB.tabOf("goal").key == "money")
  d.goalOn = false HB.go("money") HB.refresh(true)
  check("goal hidden: the page moves up", not p.goal:IsShown() and p.a:IsShown())
  off("ledger") HB.go("money") HB.refresh(true)
  check("ledger off: the session has the width, and it says how to get the rest", not p.a:IsShown() and p.b:IsShown() and p.b:GetWidth() == HB.PW + 24 and not p.w:IsShown() and p.off:IsShown(), p.b:GetWidth())
  on("ledger") off("gold") HB.go("money") HB.refresh(true)
  check("gold per hour off: today has the width", p.a:IsShown() and not p.b:IsShown() and p.a:GetWidth() == HB.PW + 24 and p.w:IsShown(), p.a:GetWidth())
  off("ledger")
  check("all three off: no Gold", #HB.tabsOf("gold") == 0 and not F.nav.gold:IsShown())
  on("ledger", "gold")
  check("the week has a button of its own", p.w ~= nil and HB.pages.ledger ~= nil)
  LG.totals = totals
  d.goal, d.goalOn = goal, goalOn
  errs("gold on one page")
  -- a day of the week: everything in and out on it
  local day = date("%Y-%m-%d", time() - 86400)
  HB.go("money") HB.refresh(true)
  HB.go("ledger", day)
  local lp = HB.pages.ledger.frame
  check("a click on a day: that one day", HB.current() == "ledger" and lp.day == day and lp.sw.text:GetText() == "The whole week", lp.sw.text:GetText())
  lp.sw.scripts.OnClick(lp.sw)
  check("and back to the week", not lp.day and lp.sw.text:GetText() == "Show 30 days", lp.sw.text:GetText())
  errs("one day")
end

-- ================ the search knows every page, by its old name too
do
  local knows = MarginDEQueue.knowsDE
  MarginDEQueue.knowsDE = function() return true end
  local function found(q) MarginHome.freshSearch() local o = {} for _, x in ipairs(MarginHome.search(q)) do if x.kind == "Page" then o[#o + 1] = x end end return o end
  for q, page in pairs({ ["flips"] = "flips", ["buy low"] = "flips", ["price moves"] = "moves", ["solo farms"] = "farms", ["best dungeons"] = "dungeons", ["your crafts"] = "yours", ["leaderboards"] = "boards", ["your nodes"] = "nodes",
    ["gathering"] = "routes", ["plan"] = "all", ["farm"] = "where", ["buy & sell"] = "trade", ["raid consumables"] = "raid", ["level up"] = "level", ["crates"] = "crates", ["watching"] = "watch", ["disenchant"] = "de", ["shopping list"] = "list" }) do
    local hits, there = found(q), false
    for _, x in ipairs(hits) do x.go() if HB.current() == page then there = true end end
    check("search: " .. q, there, #hits)
  end
  off("dungeons")
  check("not what's turned off", #found("leaderboards") == 0 and #found("solo farms") == 0)
  on("dungeons")
  check("and there again", #found("leaderboards") == 1, #found("leaderboards"))
  local seen, twice = {}, {}
  for _, x in ipairs(HB.searchPages()) do if seen[x.name] then twice[#twice + 1] = x.name end seen[x.name] = true end
  check("no page twice", #twice == 0, table.concat(twice, ","))
  MarginDEQueue.knowsDE = knows
  errs("search")
end
done()
