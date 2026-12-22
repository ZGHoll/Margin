-- Margin Tools 2.0: the one window (MarginHub.lua, MarginHubPages.lua). Every page opens without an error with nothing
-- saved, then with data; parts turned off take their pages with them; whatever opened the old home window opens this.
dofile((arg[0]:match("^(.*)/") or ".") .. "/setup.lua")
local ADDON = ROOT .. "/addon/MarginScanner/"
AuctionHouseFrame = nil
dofile(ADDON .. "MarginHub.lua")
dofile(ADDON .. "MarginHubPages.lua")
local HB = MarginHub
local d = MarginGold.db()
d.startDone = true
local function errs(what)
  check(what, HB.lastError == nil, HB.lastError)
  HB.lastError = nil
end
local function every(when, args)
  for key, spec in pairs(HB.pages) do
    HB.open(key, args and args[key])
    errs(when .. ": " .. key)
    if spec.tick and spec.frame then spec.tick(spec.frame) end
  end
end
local function rowsOf(key, L) local out = {} for _, r in ipairs(HB.pages[key].frame[L or "L"].data) do out[#out + 1] = r end return out end

-- nothing yet: no house, no runs, no list
d.house = nil
every("a new player", { item = 2447, craft = "x", flip = "x", dungeon = "x", route = "none" })
HB.open("home")
check("the window is what the addon knows as home", MarginToolsHome ~= nil and MarginToolsHome:IsShown())

-- with data
d.house = "1:113"
local P = MarginPrices
P.hist = { ["1:113"] = "2447:120:14:60:1:1500:1400/1500/1600/1500/1400/1300/1500/1600/1700/1500;765:40:9:30:1:800:900/900/900/900/900/900/900/900/900/950" }
P.moves = { ["1:113"] = "2447:3000:1500;765:700:950" }
P.names = "2447^1^Peacebloom|765^1^Silverleaf|14046^1^Runecloth Bag"
P.dungeons = { ["1:113"] = { { "Stratholme: Live", 323900, 200000, 37, "58-60", 5, 1, { { "Righteous Orb", 213700 }, { "Runecloth", 110500 } } },
  { "Dire Maul: North", 390800, 180000, 40, "55-60", 5, 0, {} } } }
P.boards = { ["Stratholme: Live"] = { fast = { { "Suln", 2240 } }, gph = {}, gold = {} } }
local r1 = MarginRoutes[1]
P.best = { ["1:113"] = { craft = { "Runecloth Bag", 5000, "Tailoring", 260, 1, 14046 }, flip = { "Peacebloom", 900, 40, 1, 2447 },
  dungeon = { "Stratholme: Live", 323900, 5, "58-60" }, route = { r1.id, r1.zone, r1.prof, 130900, r1.skill },
  crafts = { { "Runecloth Bag", 5000, "Tailoring", 260, 1, 14046, 12000, 17000, { { 14047, "Runecloth", 5, 7000 }, { 14341, "Rune Thread", 1, 5000 } } } },
  flips = { { "Peacebloom", 900, 40, 1, 2447, 1500, 2500, 12 } } } }
MarginItems.reset()
local now = time()
d.nodes = { "1411,0.5,0.5,2447," .. now, "1411,0.6,0.5,2447," .. now, "1412,0.6,0.5,765," .. now }
d.runs = { { i = "Stratholme", w = "Stratholme: Live", secs = 2300, clear = 2240, value = 210000, cv = 200000, start = now - 5000, b = {} } }
d.history = { { by = { gather = 50000 }, money = 1200, active = 1800, zone = "Durotar", start = now - 9000 } }
d.sales = { (now - 600) .. ",1,113,2447,5,1600" }
d.myAuctions = nil
d.ledger = { [date("%Y-%m-%d", now)] = { ["Suln-"] = { ah = 90000, spent = -20000 } } }
d.ledgerOn = nil
MarginScannerDB.disenchant = { ["d:1"] = "3;2447:7:3" }
MarginShop.addTable({ make = { { 14046, 1, "Runecloth Bag" } }, buy = { { 14047, 5 }, { 14341, 1 } } })
every("with data", { item = 2447, craft = "Runecloth Bag", flip = "Peacebloom", dungeon = "Stratholme: Live", route = r1.id })
HB.open("home")
local home = HB.pages.home.frame
check("four cards filled", home.cards[1].plain == "Runecloth Bag" and home.cards[3].plain == "Stratholme: Live" and home.cards[4].go ~= nil)
check("two moves listed", #home.moves.L.data == 2, #home.moves.L.data)
home.cards[1].scripts.OnClick(home.cards[1])
check("a card opens its page", HB.current() == "craft")
local craft = HB.pages.craft.frame
check("the craft's materials", #craft.L.data == 2 and #craft.T.data == 2)
MarginShop.clear()
craft.add.scripts.OnClick(craft.add)
check("its materials go on the list", MarginShop.list() and #MarginShop.list().buy == 2)
check("the sidebar counts them", MarginToolsHome.nav.list.note:GetText() == "2", MarginToolsHome.nav.list.note:GetText())
HB.open("market")
check("market: the best sellers first", rowsOf("market")[1].mid:find("120", 1, true) ~= nil)
rowsOf("market")[1].go()
check("a row opens the item", HB.current() == "item" and select(2, HB.current()) == 2447)
HB.open("moves") rowsOf("moves")[1].go()
check("an item from Price moves keeps that tab lit", HB.pages.item.tab == "moves")
HB.toggle() HB.toggle()
check("opened again: always on Home", HB.current() == "home")
HB.open("route", r1.id)
local opened
C_Map.OpenWorldMap = function(m) opened = m end
HB.pages.route.frame.map.scripts.OnClick(HB.pages.route.frame.map)
check("Show on map: that zone's map, the route on it, Margin out of the way", opened == r1.map and MarginRoute.running().id == r1.id and not HB.shown(), opened)
MarginRoute.stop()
HB.open("house")
local names = {}
MarginPrices.houses = { { key = "1:124", name = "Horde \194\183 RP PvP Market", ruleset = "medium" }, { key = "1:114", name = "Horde \194\183 Normal Market", ruleset = "busy" }, { key = "1:113", name = "Horde \194\183 PvP Market", ruleset = "busy" }, { key = "1:120", name = "Horde \194\183 RP Market", ruleset = "medium" } }
for _, h in ipairs(MarginPrices.houses) do MarginPrices.prices[h.key] = MarginPrices.prices[h.key] or { [2447] = 1 } end
HB.refresh(true)
for _, r in ipairs(HB.pages.house.frame.L.data) do names[#names + 1] = (r.name:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
check("the four rulesets, in order", table.concat(names, ",") == "PvP,Normal,RP,RP PvP", table.concat(names, ","))
HB.open("nodes")
check("nodes: Peacebloom twice", rowsOf("nodes")[1].sub:find("2 spots", 1, true) ~= nil, rowsOf("nodes")[1].sub)
HB.open("runs")
check("a run is listed", #rowsOf("runs") == 1)
HB.open("boards")
check("the board's fastest clear", #rowsOf("boards") == 1)
HB.open("auctions")
check("a sale is listed", #rowsOf("auctions", "D") == 1)
HB.open("ledger")
check("ledger: earned and spent apart", #rowsOf("ledger", "U") == 1 and #rowsOf("ledger", "W") == 1)
HB.pages.ledger.frame.sw.scripts.OnClick()
errs("ledger: 30 days")
HB.open("de") HB.refresh()
errs("disenchant results")

-- the ways in
HB.toggle()
check("toggle closes it", not HB.shown())
MarginHome.toggle()
check("MarginHome.toggle opens it", HB.shown())
MarginItems.showItem(765)
check("an item from anywhere", HB.current() == "item")
MarginItems.showRoutes() check("routes", HB.current() == "routes")
MarginSettings.open(nil, "LOOK")
check("Settings opens as a page, at its group", HB.current() == "settings")
errs("settings at a group")
MarginSettings.toggle()
check("Settings again closes the window", not HB.shown())
MarginHome.find("peace")
check("find opens home with the words in the box", HB.current() == "home" and HB.pages.home.frame.search:GetText() == "peace")
MarginHome.pickHouse() check("pick a house", HB.current() == "house")

-- a part turned off takes its pages (and an open one closes to the first page left)
HB.open("dungeons")
MarginUI.setFeature("dungeons", false)
check("dungeons off: its page is gone", HB.current() ~= "dungeons" and not MarginToolsHome.nav.dungeons:IsShown())
HB.open("dungeon", "Stratholme: Live")
check("and can't be opened", HB.current() ~= "dungeon")
MarginUI.setFeature("dungeons", true)
check("back on: it's back", MarginToolsHome.nav.dungeons:IsShown())
for _, f in ipairs({ "ah", "gather", "gold", "ledger", "moves", "cds", "de" }) do MarginUI.setFeature(f, false) end
every("everything off")
for _, f in ipairs({ "ah", "gather", "gold", "ledger", "moves", "cds", "de" }) do MarginUI.setFeature(f, true) end

-- Start here, once
d.startDone, MarginHome.startSeeded = nil, nil
HB.open("home")
check("Start here shows", HB.pages.home.frame.start:IsShown())
HB.pages.home.frame.start.got.scripts.OnClick()
check("Got it: gone for good", not HB.pages.home.frame.start:IsShown() and d.startDone == true)
P.competition = { dungeon = "Stratholme: Live", prize = "500g", starts = now - 100, ends = now + 86400 }
HB.refresh(true)
check("the competition's line", HB.pages.home.frame.comp:IsShown())
HB.pages.home.frame.comp.x.scripts.OnClick(HB.pages.home.frame.comp.x)
check("gone with its x", not HB.pages.home.frame.comp:IsShown())
-- every row, card and item page that names an item shows that item's tooltip
do
  local shown, hidden, lines
  GameTooltip.SetOwner = function() shown, lines = nil, 0 end
  GameTooltip.SetItemByID = function(_, id) shown = id end
  GameTooltip.AddLine = function() lines = (lines or 0) + 1 end
  GameTooltip.Hide = function() shown, hidden = nil, true end
  every("for the tooltips", { item = 2447, craft = "Runecloth Bag", flip = "Peacebloom", dungeon = "Stratholme: Live", route = r1.id })
  -- off for now: nothing shows an item, and a row with lines of its own still has them
  check("item tooltips are off", HB.ITEM_TIPS == false)
  HB.open("home")
  do
    local c = HB.pages.home.frame.cards[1]
    c.scripts.OnEnter(c)
    check("a card shows none", shown == nil, shown)
    c.scripts.OnLeave(c)
    local L = HB.pages.home.frame.moves.L
    local b, old = L.rows[1], L.data
    L.set({ { icon = 1, item = 765, name = "Silverleaf", go = function() end } })
    b.scripts.OnEnter(b)
    check("a row shows none", shown == nil, shown)
    b.scripts.OnLeave(b)
    L.set({ { icon = 1, item = 765, name = "Silverleaf", tip = function(t) t:AddLine("x") end } })
    b.scripts.OnEnter(b)
    check("a row's own lines still show", shown == nil and lines == 1, lines)
    b.scripts.OnLeave(b)
    L.set(old)
  end
  HB.ITEM_TIPS = true   -- the feature itself stays tested
  local seen, bad = 0, {}
  for key, spec in pairs(HB.pages) do
    HB.open(key, ({ item = 2447, craft = "Runecloth Bag", flip = "Peacebloom", dungeon = "Stratholme: Live", route = r1.id })[key])
    local lists = {}
    local function look(t) for _, v in pairs(t) do if type(v) == "table" and rawget(v, "rows") and rawget(v, "data") and rawget(v, "midW") then lists[v] = true end end end
    look(spec.frame)
    for _, v in pairs(spec.frame) do if type(v) == "table" and rawget(v, "L") then look(v) end end
    for L in pairs(lists) do
      for _, b in ipairs(L.rows) do
        local r = rawget(b, "r")
        if r and r.icon then
          b.scripts.OnEnter(b)
          if r.item and shown == r.item then seen = seen + 1 else bad[#bad + 1] = key .. ": " .. tostring(r.name) end
          b.scripts.OnLeave(b)
          if shown then bad[#bad + 1] = key .. " stays up" end
        end
      end
    end
  end
  check("item rows show their item (" .. seen .. ")", seen >= 10 and #bad == 0, table.concat(bad, "; "))
  HB.open("home")
  local h = HB.pages.home.frame
  for i, id in ipairs({ 14046, 2447 }) do
    h.cards[i].scripts.OnEnter(h.cards[i])
    check("card " .. i .. " shows its item", shown == id, shown)
    h.cards[i].scripts.OnLeave(h.cards[i])
  end
  h.cards[3].scripts.OnEnter(h.cards[3])
  check("a dungeon's card has no item tooltip", shown == nil, shown)
  h.cards[3].scripts.OnLeave(h.cards[3])
  -- a list that changes under the mouse
  local L, b = h.moves.L, h.moves.L.rows[1]
  local old = L.data
  L.set({ { icon = 1, item = 2447, name = "Peacebloom" } })
  b.scripts.OnEnter(b)
  L.set({ { icon = 1, item = 765, name = "Silverleaf" } }, true)
  check("the tooltip follows the row", shown == 765, shown)
  hidden = nil
  L.set({}, true)
  check("and goes with it", shown == nil and hidden)
  L.set(old)
  HB.open("item", 2447)
  local it = HB.pages.item.frame
  it.spot.scripts.OnEnter(it.spot)
  check("the item page's own icon and name", shown == 2447, shown)
  it.spot.scripts.OnLeave(it.spot)
  HB.ITEM_TIPS = false
end
errs("the end")
done()
