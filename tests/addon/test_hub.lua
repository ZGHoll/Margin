-- Margin Tools 2.0: the one window (MarginHub.lua, MarginHubPages.lua). Every page opens without an error with nothing
-- saved, then with data; parts turned off take their pages with them; whatever opened the old home window opens this.
dofile((arg[0]:match("^(.*)/") or ".") .. "/setup.lua")
local ADDON = ROOT .. "/addon/MarginScanner/"
AuctionHouseFrame = nil
dofile(ADDON .. "MarginHub.lua")
dofile(ADDON .. "MarginHubFan.lua")
dofile(ADDON .. "MarginHubPages.lua") dofile(ADDON .. "MarginHubTrade.lua") dofile(ADDON .. "MarginHubWhere.lua") dofile(ADDON .. "MarginHubGoal.lua") dofile(ADDON .. "MarginHubMoney.lua")
dofile(ADDON .. "MarginHubRaid.lua")
dofile(ADDON .. "MarginHubBags.lua")
dofile(ADDON .. "MarginHubNext.lua")
dofile(ADDON .. "MarginRaidList.lua")
dofile(ADDON .. "MarginRequests.lua")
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

-- The picks beside a page's tabs: what's there, which one is on, and a click on one.
local function picks() local o = {} for _, b in ipairs(MarginToolsHub.picks) do if b:IsShown() then o[#o + 1] = b.text:GetText() .. (b.on and "*" or "") end end return table.concat(o, " | ") end
local function pick(word) for _, b in ipairs(MarginToolsHub.picks) do if b:IsShown() and b.text:GetText() == word then b.scripts.OnClick(b) return true end end return false end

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
do   -- Scarlet Monastery's wings are too long for Plan
  local b, runs = P.best["1:113"], d.runs
  local was = b.dungeon
  b.dungeon = { "Scarlet Monastery: Cathedral", 100000, 5, "36-40" }
  d.runs = { { i = "Scarlet Monastery", w = "Scarlet Monastery: Library", secs = 2300, clear = 2240, value = 210000, start = now - 5000, b = {} } }
  HB.refresh(true)
  check("Plan: SM: Cathedral on the card", home.cards[3].plain == "SM: Cathedral", home.cards[3].plain)
  local seen = false
  for _, p in pairs(home) do if type(p) == "table" and rawget(p, "L") and type(p.L) == "table" then for _, r in ipairs(p.L.data or {}) do seen = seen or tostring(r.name):find("SM: Library", 1, true) ~= nil end end end
  check("Plan: SM: Library in your runs", seen)
  home.cards[3].scripts.OnClick(home.cards[3])
  check("Plan: it still opens the dungeon", HB.current() == "dungeon")
  b.dungeon, d.runs = was, runs
  HB.open("home") HB.refresh(true)
end
-- the Route card's map: the part the route runs through, filling the card and nothing outside it
do
  local layers, files, seen = C_Map.GetMapArtLayers, C_Map.GetMapArtLayerTextures, C_MapExplorationInfo
  C_Map.GetMapArtLayers = function() return { { tileWidth = 256, tileHeight = 256, layerWidth = 1002, layerHeight = 668 } } end
  C_Map.GetMapArtLayerTextures = function() local t = {} for i = 1, 12 do t[i] = 1000 + i end return t end
  C_MapExplorationInfo = { GetExploredMapTextures = function() return { { textureWidth = 300, textureHeight = 200, offsetX = 350, offsetY = 230, fileDataIDs = { 2001, 2002 } } } end }
  local c, made = home.cards[4], {}
  local was = c.CreateTexture
  c.CreateTexture = function(...) local t = was(...) made[#made + 1] = t t.SetSize = function(s, w, h) s.W, s.H = w, h end t.SetTexCoord = function(s, a, b, e, f) s.u = { a, b, e, f } end t.SetTexture = function(s, f) s.file = f end return t end
  local r = MarginRoutes[1]
  c.zone(r.map, r, 2)
  local area, out, own = 0, 0, 0
  for _, t in ipairs(made) do
    local x, y = t.point[2], t.point[3]
    if x < -5.01 or y > 5.01 or x + t.W > -5 + 198.6 or -y + t.H > 92 - 5 + 0.01 then out = out + 1 end
    if t.u[1] < 0 or t.u[2] > 1.001 or t.u[3] < 0 or t.u[4] > 1.001 then out = out + 1 end
    if (t.file or 0) > 2000 then own = own + 1 else area = area + t.W * t.H end
  end
  check("route card: the map fills it", math.abs(area - 198.5 * 92) < 1, area)
  check("route card: nothing outside it", #made > 0 and out == 0, out)
  check("route card: with what you've explored", own > 0, own)
  local n = #made
  c.zone(r.map, r, 2)
  check("route card: drawn once", #made == n)
  c.CreateTexture = was
  C_Map.GetMapArtLayers, C_Map.GetMapArtLayerTextures, C_MapExplorationInfo = layers, files, seen
end
home.cards[1].scripts.OnClick(home.cards[1])
check("a card opens its page", HB.current() == "craft")
local craft = HB.pages.craft.frame
check("the craft's materials", #craft.L.data == 2 and #craft.T.data == 3)
MarginShop.clear()
craft.add.scripts.OnClick(craft.add)
check("its materials go on the list", MarginShop.list() and #MarginShop.list().buy == 2)
check("the strip counts them", MarginToolsHome.nav.trade.note:GetText() == "2", MarginToolsHome.nav.trade.note:GetText())
HB.open("market")
do   -- the market: the list it was, or a map (12/29/2026)
  local mp = HB.pages.market.frame
  check("market: opens on the list, Busiest picked", d.marketMap == nil and mp.box:IsShown() and not mp.map:IsShown() and picks() == "Busiest* | Map | Moved most", picks())
  pick("Map")
  check("Map: a map of it", mp.map:IsShown() and not mp.box:IsShown() and mp.tiles[1].x and mp.tiles[1]:IsShown())
  local a = HB.squarify({ 50, 30, 10, 5, 3, 2 }, 0, 0, 640, 390)
  local area, inside = 0, true
  for _, t in ipairs(a) do area = area + t[3] * t[4] inside = inside and t[1] >= -0.01 and t[2] >= -0.01 and t[1] + t[3] <= 640.01 and t[2] + t[4] <= 390.01 end
  check("the tiles fill the room, none outside, sizes as asked", #a == 6 and inside and math.abs(area - 640 * 390) < 1 and math.abs(a[1][3] * a[1][4] - 640 * 390 / 2) < 1, area)
  local clash = false
  for i = 1, 6 do for j = i + 1, 6 do local p, q = a[i], a[j]
    if p[1] + p[3] > q[1] + 0.01 and q[1] + q[3] > p[1] + 0.01 and p[2] + p[4] > q[2] + 0.01 and q[2] + q[4] > p[2] + 0.01 then clash = true end end end
  check("none over another", not clash)
  check("nothing in it: nothing drawn", #HB.squarify({}, 0, 0, 640, 390) == 0)
  mp.tiles[1].scripts.OnClick(mp.tiles[1])
  check("a tile opens the item", HB.current() == "item" and select(2, HB.current()) == mp.tiles[1].x[1])
  HB.open("market")
  check("the map stays until you pick the list", d.marketMap == true and mp.map:IsShown())
  check("and Map is the one that's lit", picks():find("| Map* |", 1, true) ~= nil, picks())
  pick("Busiest")
  check("Busiest: the list again", d.marketMap == nil and mp.box:IsShown() and not mp.map:IsShown())
  pick("Busiest")
  check("the one you're on does nothing", d.marketMap == nil and mp.box:IsShown())
  errs("market map")
end
check("market: the most gold traded first", rowsOf("market")[1].mid:find("120", 1, true) ~= nil and HB.pages.market.frame.box.note ~= nil)
do   -- by gold, not by how many: ammo by the thousand isn't first, and one epic a day isn't either (12/29/2026)
  local IT, mp, was = MarginItems, HB.pages.market.frame, MarginItems.hists
  local H = { [900001] = { sold = 50000, line = { 30, 32 } }, [900002] = { sold = 400, line = { 300000, 380000 } }, [900003] = { sold = 1, line = { 200000000, 200000000 } }, [900004] = { line = { 500 } }, [900005] = { sold = 9, line = { 0 } } }
  IT.hists = function() return H end
  HB.refresh(true)
  local function ids() local t = {} for i, r in ipairs(mp.rows) do t[i] = r.item end return table.concat(t, " ") end
  check("a quiet market shows all it has, by gold; no sales or no price: not there", ids() == "900003 900002 900001", ids())
  for i = 1, 20 do H[910000 + i] = { sold = 10, line = { 100, 100 } } end
  HB.refresh(true)
  check("a busy one leaves out what hardly sells", #mp.rows == 22 and mp.rows[1].item == 900002 and mp.rows[2].item == 900001 and not ids():find("900003", 1, true), ids())
  check("the row says how many sell and today's price", mp.rows[1].mid:find("~400 a day", 1, true) and mp.rows[1].value:find("38", 1, true), mp.rows[1].value)
  pick("Map")
  check("the map goes by the same", mp.tiles[1].x[1] == 900002 and mp.tiles[2].x[1] == 900001, mp.tiles[1].x[1])
  pick("Busiest")
  H = {}
  HB.refresh(true)
  check("no prices: said so", #mp.rows == 0 and mp.box:IsShown(), #mp.rows)
  IT.hists = was
  HB.refresh(true)
  check("back again", #mp.rows == 2, #mp.rows)
  errs("market by gold")
end
rowsOf("market")[1].go()
check("a row opens the item", HB.current() == "item" and select(2, HB.current()) == 2447)
HB.open("moves") rowsOf("moves")[1].go()
check("an item from Price moves keeps that tab lit", HB.pages.item.tab == "moves")
HB.toggle() HB.toggle()
check("opened again: always on the fan", HB.current() == "all")
HB.open("route", r1.id)
local opened
C_Map.OpenWorldMap = function(m) opened = m end
local rp = HB.pages.route.frame
do   -- its picks: each one changes the loop, and a second click takes it back
  local L = MarginLoop
  local function click(b) b.scripts.OnClick(b) end
  local function stops() return #L.plan(r1).ni end
  local was = stops()
  check("route page: what grows there, as boxes", rp.kinds[1].kind and rp.kinds[1]:IsShown() and rp.kinds[1].on and not rp.kinds[1].tick.mark:IsShown())
  click(rp.kinds[1])
  check("ticking one: only that one", L.picks(r1).focus[rp.kinds[1].kind.name] and rp.kinds[1].tick.mark:IsShown() and not rp.kinds[2].on and rp.all:IsShown())
  click(rp.all)
  check("Clear: back to everything", stops() == was and rp.kinds[2].on and not rp.all:IsShown())
  if r1.sh then
    click(rp.len[2])
    check("Full: more stops", stops() > was and rp.len[2].on and not rp.len[1].on)
    click(rp.len[1])
    check("Short again", stops() == was and rp.len[1].on)
  end
  local first = L.plan(r1).pts[1]
  click(rp.turn)
  check("Reverse", L.plan(r1).pts[1] ~= first and stops() == was)
  click(rp.turn)
  local function press(path)   -- the mouse down on the map, along these spots, and up
    local M = rp.map
    M.scripts.OnMouseDown(M, "LeftButton")
    for _, q in ipairs(path or {}) do
      GetCursorPosition = function() return q[1] / 100 * 358, 239 - q[2] / 100 * 239 end
      if M.scripts.OnUpdate then M.scripts.OnUpdate(M, 0.02) end
    end
    M.scripts.OnMouseUp(M, "LeftButton")
  end
  press()
  check("the map does nothing until Avoid an area", #L.avoided(r1.map) == 0)
  local q = L.plan(r1).pts
  rp.map.GetLeft, rp.map.GetTop, rp.map.GetEffectiveScale = function() return 0 end, function() return 239 end, function() return 1 end
  local cursor = GetCursorPosition
  GetCursorPosition = function() return q[1] / 100 * 358, 239 - q[2] / 100 * 239 end
  click(rp.keep) press()
  check("Avoid an area: the loop stays away", #L.avoided(r1.map) == 1 and L.plan(r1).pts[1] .. "," .. L.plan(r1).pts[2] ~= q[1] .. "," .. q[2])
  press()
  check("the same spot again: allowed again", #L.avoided(r1.map) == 0 and stops() == was)
  GetCursorPosition = function() return (q[1] - 3) / 100 * 358, 239 - (q[2] - 3) / 100 * 239 end
  press({ { q[1] + 3, q[2] - 3 }, { q[1] + 3, q[2] + 3 }, { q[1] - 3, q[2] + 3 } })
  local shape = L.avoided(r1.map)[1]
  check("drawing a shape: kept, and the loop stays out of it", shape and #shape == 8 and L.covers(shape, q[1], q[2], { 4000, 2667 })
    and L.plan(r1).pts[1] .. "," .. L.plan(r1).pts[2] ~= q[1] .. "," .. q[2], shape and #shape)
  check("nothing followed once the button is up", rp.map.scripts.OnUpdate == nil)
  GetCursorPosition = function() return q[1] / 100 * 358, 239 - q[2] / 100 * 239 end
  press()
  check("a click inside the shape takes it away", #L.avoided(r1.map) == 0 and stops() == was)
  click(rp.keep)
  GetCursorPosition = cursor
  check("nothing left behind", (MarginScannerDB.gold.loops or {})[r1.id] == nil)
end
rp.show.scripts.OnClick(rp.show)
check("Show on map: that zone's map, the route on it, Margin out of the way", opened == r1.map and MarginRoute.running().id == r1.id and not HB.shown(), opened)
MarginRoute.stop()
HB.open("house")
local names = {}
MarginPrices.houses = { { key = "1:124", name = "Horde \194\183 RP PvP", ruleset = "medium" }, { key = "1:114", name = "Horde \194\183 Normal", ruleset = "busy" }, { key = "1:113", name = "Horde \194\183 PvP", ruleset = "busy" }, { key = "1:120", name = "Horde \194\183 RP", ruleset = "medium" } }
for _, h in ipairs(MarginPrices.houses) do MarginPrices.prices[h.key] = MarginPrices.prices[h.key] or { [2447] = 1 } end
HB.refresh(true)
for _, r in ipairs(HB.pages.house.frame.L.data) do names[#names + 1] = (r.name:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
check("the four rulesets, in order", table.concat(names, ",") == "PvP,Normal,RP,RP PvP", table.concat(names, ","))
HB.open("nodes")
check("nodes: Peacebloom twice", rowsOf("nodes")[1].sub:find("2 spots", 1, true) ~= nil, rowsOf("nodes")[1].sub)
HB.open("runs")
do   -- your runs, with the dungeon behind them (12/29/2026)
  local rp, was = HB.pages.runs.frame, d.runs
  check("a run is listed: the newest big, nothing under it", rp.big:IsShown() and not rp.rows[1]:IsShown() and not rp.none:IsShown())
  local function r(name, clear, value, more) local x = { i = name, clear = clear, secs = clear or 700, value = value, start = NOW - 9000 } for k, v in pairs(more or {}) do x[k] = v end return x end
  d.runs = { r("Scholomance", 3000, 400000), r("Scholomance", 2800, 200000), r("Scholomance", nil, 90000), r("Scholomance", 2700, 500000) }
  HB.refresh(true)
  check("the newest against your others there", rp.big.name:GetText() == "Scholomance" and rp.big.how:GetText():find("your fastest, by 1:40", 1, true) ~= nil and rp.big.rate:GetText():find("your best here", 1, true) ~= nil, rp.big.how:GetText())
  check("the rest under it, newest first, each with its time", rp.rows[1].when:GetText():find("not cleared", 1, true) ~= nil and rp.rows[2].time:GetText() == "46:40" and rp.rows[3].time:GetText() == "50:00" and not rp.rows[4]:IsShown())
  d.runs[5] = r("Scholomance", 2760, 100000) HB.refresh(true)
  check("a slower one: by how much, no best claimed", rp.big.how:GetText() == "1:00 over your fastest" and not rp.big.rate:GetText():find("best", 1, true))
  d.runs[6] = r("Scholomance", 1000, 100000, { re = true }) HB.refresh(true)
  check("started over: said, not compared", rp.big.when:GetText():find("full clear", 1, true) ~= nil and rp.big.how:GetText() == "")
  d.runs[7] = r("Maraudon", 1000, 100000) HB.refresh(true)
  check("your first there", rp.big.how:GetText() == "your first full clear here")
  for i = 8, 30 do d.runs[i] = r("Maraudon", 1000 + i, 1000) end HB.refresh(true)
  rp.scripts.OnMouseWheel(rp, -1)
  check("the wheel goes on, and says where you are", rp.first == 2 and rp.more:GetText():find("of 30", 1, true) ~= nil, rp.more:GetText())
  rp.rows[1].scripts.OnClick(rp.rows[1])
  check("a run opens its dungeon", HB.current() == "dungeon")
  d.runs = {} HB.open("runs") HB.refresh(true)
  check("none yet: says how", rp.none:IsShown() and not rp.big:IsShown())
  d.runs = was
  errs("your runs")
end
HB.open("boards")
do   -- the three records side by side, and your own
  local bp = HB.pages.boards.frame
  local r = bp.rows[1]
  check("the board's fastest clear", #bp.data == 1 and r.fast.top:GetText() == "37:20" and r.fast.who:GetText() == "Suln", r.fast.top:GetText())
  check("no gold record yet: a dash, nobody named", r.gph.top:GetText():find("-", 1, true) and r.gph.who:GetText() == "", r.gph.top:GetText())
  local was = P.boards
  P.boards = {}
  for i = 1, 14 do P.boards[string.format("D%02d", i)] = { fast = { { "", 1000 + i } }, gph = { { "Ann Bee", 743000 } }, gold = { { "Cy", 52345 } } } end
  HB.refresh(true)
  check("someone without a name", bp.rows[1].fast.who:GetText() == "A Margin player")
  check("past 10g no silver; under it, silver too", not bp.rows[1].gph.top:GetText():find("30", 1, true) and bp.rows[1].gold.top:GetText():find("23", 1, true), bp.rows[1].gold.top:GetText())
  for _ = 1, 9 do bp.box.scripts.OnMouseWheel(bp.box, -1) end
  check("scrolls to the last one and stops", bp.rows[#bp.rows].x.key == "D14", bp.rows[#bp.rows].x and bp.rows[#bp.rows].x.key)
  bp.rows[1].scripts.OnClick(bp.rows[1])
  check("a click opens the dungeon", HB.current() == "dungeon")
  P.boards = {}
  HB.open("boards") HB.refresh(true)
  check("no boards: it says so", bp.empty:GetText():find("No full clears", 1, true) and not bp.rows[1]:IsShown())
  P.boards = was
end
do   -- Home's bottom row: cooldowns beside the shopping list, the zone's route where one has nothing (12/23/2026)
  local h, d2 = HB.pages.home.frame, MarginGold.db()
  local wasCds, wasShop, wasTiles, hereWas = d2.cds, d2.shop, d2.homeTiles, MarginRoute.routesHere
  local function on(k) return h[k]:IsShown() and true or false end
  local function draw() HB.open("home") HB.refresh(true) return (on("cds") and "c" or "") .. (on("shop") and "s" or "") .. (on("near") and "n" or "") .. (on("route") and "R" or "") end
  d2.homeTiles = { gold = true, auctions = true, runs = true }   -- (the old home screen's own picks for these two don't count)
  d2.cds = { ["Me-"] = { mooncloth = { name = "Mooncloth", readyAt = time() - 5 }, ["r:Transmute: Arcanite"] = { name = "Transmute: Arcanite", readyAt = time() + 100800 } },
    ["Alt-"] = { mooncloth = { name = "Mooncloth", readyAt = time() - 9 }, saltshaker = { name = "Salt Shaker", readyAt = time() + 200000 } } }
  MarginShop.clear() d2.shop = nil
  MarginShop.add("MARGIN1;house=113;buy=2589x5,2592x2")
  check("both: cooldowns and the shopping list", draw() == "cs", draw())
  local c = h.cds.cells
  check("the same one on two characters is one", c[1].name:GetText() == "Mooncloth" and c[1].state:GetText():find("2 ready", 1, true) ~= nil, c[1].state:GetText())
  check("a transmute goes by what it makes, with its time", c[2].name:GetText() == "Arcanite" and c[2].state:GetText():find("1d 4h", 1, true) ~= nil, c[2].name:GetText())
  check("what doesn't fit is counted", h.cds.note:GetText() == (c[3].name:IsShown() and "" or "+1 more"), h.cds.note:GetText())
  check("the list says how many", h.shop.t:GetText():find("2 to buy", 1, true) ~= nil, h.shop.t:GetText())
  h.shop.go.scripts.OnClick(h.shop.go) check("Open is the shopping list", HB.current() == "list")
  HB.open("home") h.cds.scripts.OnMouseUp(h.cds) check("a click on cooldowns opens them", HB.current() == "yours")
  MarginShop.clear() d2.shop = nil
  check("no list: cooldowns alone, the whole width", draw() == "c" and h.cds:GetWidth() == HB.PW, draw())
  d2.homeTiles.routes = true
  MarginRoute.routesHere = function() return { { route = r1, est = 50000 } } end
  check("no list, a route here: beside it", draw() == "cn" and h.near.go.text:GetText() == "Start", draw())
  d2.cds = {}
  check("neither: the routes as they were", draw() == "R", draw())
  d2.cds = { ["Me-"] = { mooncloth = { name = "Mooncloth", readyAt = time() - 5 } } }
  d2.homeRow = false
  check("switched off in Settings: gone", draw() == "R", draw())
  d2.homeRow = nil
  MarginSettings.setFeature("cds", false) check("Cooldowns off in Features: gone", draw() == "R", draw()) MarginSettings.setFeature("cds", true)
  d2.cds, d2.shop, d2.homeTiles, MarginRoute.routesHere = wasCds, wasShop, wasTiles, hereWas
  HB.refresh(true)
end
do   -- Your crafts: both parts, either one alone, neither
  HB.open("yours")
  local yp = HB.pages.yours.frame
  check("cooldowns and crafts on one tab", yp.cds:IsShown() and yp.box:IsShown())
  MarginSettings.setFeature("cds", false) HB.refresh(true)
  check("cooldowns off: only the crafts", not yp.cds:IsShown() and yp.box:IsShown())
  MarginSettings.setFeature("cds", true) MarginSettings.setFeature("ah", false) HB.open("yours")
  check("auction house off: only the cooldowns", yp.cds:IsShown() and not yp.box:IsShown())
  MarginSettings.setFeature("cds", false)
  local there = {} for _, k in ipairs(HB.picksOf("crafts")) do there[k[2]] = true end
  check("both off: no pick for them", not there.yours)
  MarginSettings.setFeature("cds", true) MarginSettings.setFeature("ah", true)
end
do   -- Cooldowns on other WoW accounts, from the app's Accounts.lua (12/25/2026)
  local CD, d2 = MarginCooldowns, MarginGold.db()
  local wasCds = d2.cds
  d2.cds = { ["Suln-"] = { mooncloth = { name = "Mooncloth", readyAt = time() - 5 } } }
  MarginAccounts = { v = 1, list = {
    { n = 1, saved = time() - 60, cds = { ["Suln-"] = { mooncloth = { name = "Mooncloth", readyAt = time() + 999 } } } },   -- this account, older
    { n = 2, saved = time() - 120, cds = { ["Thornwick Vale-"] = { mooncloth = { name = "Mooncloth", readyAt = time() - 30 },
      ["r:Transmute: Arcanite"] = { name = "Transmute: Arcanite", readyAt = time() + 7200 } }, ["Bad-"] = "x" } },
    { n = "x", cds = {} }, "junk" } }
  local L = CD.list()
  local mine, other = 0, 0
  for _, c in ipairs(L) do if c.acct then other = other + 1 else mine = mine + 1 end end
  check("this account's own come from its own data, not the app's older copy", mine == 1 and L[1].charKey == "Suln-" or L[2].charKey == "Suln-", mine)
  check("the other account's two, with its name", other == 2, other)
  local th for _, c in ipairs(L) do if c.acct == 2 and c.key == "mooncloth" then th = c end end
  check("named by account", th and th.char == "Thornwick Vale (Account 2)" and th.plain == "Thornwick Vale" and th.ready, th and th.char)
  local accts = CD.accounts()
  check("one other account listed", #accts == 1 and accts[1].n == 2 and accts[1].name == "Account 2", #accts)
  -- Your crafts: this account's first, then the other under its own line
  HB.open("yours") HB.refresh(true)
  local yp = HB.pages.yours.frame
  local rows = yp.C.data
  check("this account first", rows[1].sub == "this character", rows[1].sub)
  check("then the account's line, with when it saved and Rename", rows[2].acct == 2 and rows[2].name:find("Account 2", 1, true) and rows[2].sub:find("^saved %a")
    and rows[2].value:find("Rename", 1, true), rows[2].name)
  check("its characters under it, by name alone", rows[3].sub == "Thornwick Vale" and rows[4].sub == "Thornwick Vale" and #rows == 4, #rows)
  -- renaming: typed over the line, Enter keeps it
  yp.renameAccount(2)
  local box for _, c in ipairs(FRAMES) do if c.n == 2 and c.SetMaxLetters then box = c end end
  box = box or yp.C.rows[1]:GetParent()
  check("the name box opens", box and box.n == 2, box and box.n)
  box:SetText("  Alt sub|r  ") box.scripts.OnEnterPressed(box)
  check("kept, trimmed, no codes", CD.accountName(2) == "Alt sub", CD.accountName(2))
  check("the line and the rows say it", yp.C.data[2].name:find("Alt sub", 1, true) ~= nil)
  check("the toast name too", (function() for _, c in ipairs(CD.list()) do if c.acct == 2 then return c.char == "Thornwick Vale (Alt sub)" end end end)())
  CD.setAccountName(2, "") check("empty: back to Account 2", CD.accountName(2) == "Account 2" and d2.accountNames == nil)
  -- Plan's row: the other account's Mooncloth is its own cell, after this account's
  local h = HB.pages.home.frame
  d2.homeTiles = d2.homeTiles or {}
  HB.open("home") HB.refresh(true)
  local c = h.cds.cells
  check("not counted together", c[1].name:GetText() == "Mooncloth" and c[1].state:GetText():find("Ready", 1, true) and not c[1].state:GetText():find("2 ready", 1, true), c[1].state:GetText())
  check("the other account's own cell, named", c[2].name:GetText():find("Account 2", 1, true) ~= nil or h.cds.note:GetText():find("more", 1, true) ~= nil, c[2].name:GetText())
  -- switched off: gone everywhere
  d2.cdOther = false
  check("switch off: only this account", #CD.list() == 1 and CD.list()[1].charKey == "Suln-")
  HB.open("yours") HB.refresh(true)
  check("switch off: no account line", #yp.C.data == 1)
  d2.cdOther = nil
  -- the same first name on both accounts: the ids tell them apart (12/26/2026, reproduced: the other one was hidden)
  local id = CD.ownId()
  check("the account's id is made once and kept", id:match("^[a-z0-9]+$") and #id >= 8 and #id <= 32 and CD.ownId() == id and d2.acctId == id, id)
  local function moon(left) return { ["Suln-"] = { mooncloth = { name = "Mooncloth", readyAt = time() + left } } } end
  MarginAccounts = { v = 1, app = "0.2.1", files = 2, list = { { n = 1, id = id, saved = time(), cds = moon(50) }, { n = 2, id = "zzzz9999zzzz", saved = time(), cds = moon(3600) } } }
  L = CD.list()
  check("same name, other id: both show, once each", #L == 2 and #CD.accounts() == 1 and CD.accounts()[1].n == 2, #L)
  check("check says it works", CD.whyNone():find("^working") and CD.whyNone():find("Account 2: Suln", 1, true), CD.whyNone())
  do
    local wasT, n = CD.toast, 0
    CD.toast = function() n = n + 1 end
    d2.cds["Suln-"].mooncloth.readyAt, MarginAccounts.list[2].cds["Suln-"].mooncloth.readyAt = time() - 40, time() - 90
    CD.check() CD.check() CD.check()
    check("both ready: said once, not every 30 seconds", n == 1, n)
    CD.toast = wasT
  end
  do   -- a name belongs to the account, not to its number (12/26/2026): a new account's folder can come before it
    local two, new = MarginAccounts.list[2], { n = 2, id = "aaaa1111aaaa", saved = time(), cds = { ["Newalt-"] = { mooncloth = { name = "Mooncloth", readyAt = time() + 60 } } } }
    CD.setAccountName(2, "Alt sub")
    MarginAccounts.list[2], MarginAccounts.list[3], two.n = new, two, 3
    check("a new account in between: the name stays with its account", CD.accountName(3) == "Alt sub" and CD.accountName(2) == "Account 2", CD.accountName(2) .. " / " .. CD.accountName(3))
    -- two boxes: clicking the other account's Rename keeps what was typed for the first
    HB.open("yours") HB.refresh(true)
    local bx yp.renameAccount(2) for _, f in ipairs(FRAMES) do if rawget(f, "n") == 2 and f.SetMaxLetters then bx = f end end
    bx = bx or box
    bx:SetText("Bank") yp.renameAccount(3)
    check("typed for one, then Rename on the other: kept", CD.accountName(2) == "Bank" and box.n == 3, CD.accountName(2))
    box.scripts.OnEscapePressed(box)
    CD.setAccountName(2, "") CD.setAccountName(3, "")
    check("both cleared", d2.accountNames == nil)
    MarginAccounts.list[2], MarginAccounts.list[3], two.n = two, nil, 2
    -- names given by number before there were ids move to the id once it's known
    d2.accountNames = { [2] = "Old name" }
    if CD.moveNames then CD.moveNames() end
    check("a name from 2.0.6 is kept, by id", CD.accountName(2) == "Old name" and d2.accountNames[2] == nil and d2.accountNames["zzzz9999zzzz"] == "Old name", CD.accountName(2))
    CD.setAccountName(2, "")
    -- letters past ASCII are more than one byte each: 24 letters, never half of one
    CD.setAccountName(2, ("\195\169"):rep(30))
    check("24 letters, none cut in half", CD.accountName(2) == ("\195\169"):rep(24), #CD.accountName(2))
    CD.setAccountName(2, "")
  end
  MarginAccounts.list[2].id = nil
  check("no id from it yet: names decide, never this account twice", #CD.list() == 1)
  MarginAccounts.list[2].id = id
  check("a copied folder (same id): names decide", #CD.list() == 1)
  MarginAccounts.list[2] = { n = 2, id = "zzzz9999zzzz", cds = {} }
  check("check: nothing saved there", CD.whyNone():find("no cooldowns from the other one", 1, true), CD.whyNone())
  MarginAccounts.list[2] = nil
  check("check: one account", CD.whyNone():find("only one WoW account", 1, true), CD.whyNone())
  MarginAccounts.list[1] = { n = 1, id = "zzzz9999zzzz", saved = time(), cds = moon(60) }
  check("check: this account hasn't saved yet, the other one shows", #CD.list() == 2 and CD.whyNone():find("^working"), CD.whyNone())
  MarginAccounts = { v = 1, list = {} }
  check("check: the app never wrote", CD.whyNone():find("hasn't written", 1, true), CD.whyNone())
  MarginAccounts = nil
  check("check: the file isn't loaded", CD.whyNone():find("didn't load", 1, true), CD.whyNone())
  check("no app file: only this account", #CD.list() == 1 and #CD.accounts() == 0)
  d2.cds = wasCds
  HB.refresh(true)
end
do   -- every Settings page fits the panel it sits in
  local all = true
  HB.open("settings")
  for gi, g in ipairs(MarginSettings.GROUPS) do
    local pg = MarginToolsHubSettings.pages[gi]
    if pg.height - 6 > HB.PH - 36 then all = g[1] .. " " .. pg.height end
  end
  check("every settings page fits", all == true, all)
end
HB.open("auctions")
check("a sale is listed", #rowsOf("auctions", "D") == 1)
do   -- what a dungeon's worth the most for: a click opens the item, and Back returns (Zach, 12/30/2026)
  local names = MarginPrices.names
  MarginPrices.names = names .. "|12811^2^Righteous Orb" MarginItems.reset()
  HB.open("dungeon", "Stratholme: Live") HB.refresh(true)
  local rows = rowsOf("dungeon", "D")
  check("the dungeon's drops are listed", #rows == 2 and rows[1].name == "Righteous Orb")
  check("one the price file doesn't name can't be opened", rows[2].item == nil and rows[2].go == nil)
  rows[1].go()
  check("a drop opens its item page", HB.current() == "item" and HB.pages.item.frame:IsShown() and HB.pages.item.tab == "dungeons", HB.current())
  errs("an item from a dungeon")
  MarginPrices.names = names MarginItems.reset()
end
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
check("find puts the words in the header's box, on the page you were on", HB.shown() and HB.current() == "settings" and MarginToolsHub.find:GetText() == "peace", HB.current())
MarginToolsHub.find:SetText("")
MarginHome.pickHouse() check("pick a house", HB.current() == "house")

-- a part turned off takes its pages (and an open one closes to the first page left)
HB.open("dungeons")
MarginUI.setFeature("dungeons", false)
check("dungeons off: its page is gone", HB.current() ~= "dungeons" and not HB.usable("dungeons"))
HB.open("where")
check("and its pick, the routes stay", picks() == "All* | Herbs | Ore | In this zone", picks())
HB.open("dungeon", "Stratholme: Live")
check("and can't be opened", HB.current() ~= "dungeon")
MarginUI.setFeature("dungeons", true)
HB.open("where")
check("back on: it's back", HB.usable("dungeons") and picks() == "All* | Herbs | Ore | In this zone | Dungeons", picks())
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
  for key, spec in pairs(HB.pages) do if key ~= "requests" then   -- (a tab only while there are requests: test_requests.lua)
    HB.open(key, ({ item = 2447, craft = "Runecloth Bag", flip = "Peacebloom", dungeon = "Stratholme: Live", route = r1.id })[key])
    local lists = {}
    local function look(t) for _, v in pairs(t) do if type(v) == "table" and rawget(v, "rows") and rawget(v, "data") and rawget(v, "midW") then lists[v] = true end end end
    look(spec.frame)
    for _, v in pairs(spec.frame) do if type(v) == "table" and rawget(v, "L") then look(v) end end
    for L in pairs(lists) do
      for _, b in ipairs(L.rows) do
        local r = rawget(b, "r")
        if r and r.icon and not r.route then   -- (a farm route wears its herb's picture, it isn't one)
          b.scripts.OnEnter(b)
          if r.item and shown == r.item then seen = seen + 1 else bad[#bad + 1] = key .. ": " .. tostring(r.name) end
          b.scripts.OnLeave(b)
          if shown then bad[#bad + 1] = key .. " stays up" end
        end
      end
    end
  end end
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
-- the Raid page
do
  UnitClass = function() return "Priest", "PRIEST" end
  MarginShop.clear() MarginShop.undo = nil
  P.raid = nil
  HB.open("raid")
  errs("raid: an older price file")
  local p = HB.pages.raid.frame
  check("raid: says the lists are coming", p.none:GetText():find("next price update", 1, true) ~= nil and not p.add:IsShown() and not p.box:IsShown())
  P.raid = { hours = 4,
    items = { [1] = { "Flask A", 1, "2,000 mana", 120, "flask", 0 }, [2] = { "Tea B", 1, "44 healing", 15, "food", 0 }, [3] = { "Oil C", 1, "15 mana", 30, "weapon", 0 },
      [4] = { "Potion D", 1, "1,350 mana", 0, "potion", 0 }, [5] = { "Potion D-", 1, "900 mana", 0, "potion", 0 }, [6] = { "Rune E", 2, "900 mana", 0, "rune", 0 }, [7] = { "Demon Rune", 2, "900 mana", 0, "rune", 1 } },
    specs = { { "Mage", "Fire", "Caster", { { 1, 0, 1 }, { 4, 8, 1 } } }, { "Priest", "Holy", "Healer", { { 1, 0, 1 }, { 2, 0, 1 }, { 3, 0, 2 }, { 4, 10, 1 }, { 6, 6, 1 } } }, { "Priest", "Shadow", "Caster", { { 1, 0, 1 } } } },
    subs = { [4] = { 5, 99 }, [6] = { 7 } }, prices = { ["1:113"] = "1:200000,2:1000,4:10000,5:4000,6:40000" } }
  BAG[4], BAG[6] = 4, 6
  HB.refresh(true)
  local HR = MarginHubRaid
  check("raid: opens on your own class", p.spec[1] == "Priest" and p.spec[2] == "Holy")
  check("raid: its specs are the tabs", p.chips[1]:IsShown() and p.chips[2]:IsShown() and p.chips[1].on and not p.chips[2].on)
  local L = HR.lines(p.spec)
  local function n() local o = {} for _, x in ipairs(HR.lines(p.spec)) do o[#o + 1] = x.n end return table.concat(o, ",") end
  check("raid: counts as the site has them (2 h, 15 min, 30 min on two weapons, fixed)", n() == "2,16,16,10,6", n())
  check("raid: the night, the flasks, and what's left after your bags", L.total == 400000 + 16000 + 100000 + 240000 and L.flasks == 400000 and L.left == 400000 + 16000 + 60000, L.left)
  check("raid: an item nobody lists is said, not priced", L.none == 1 and p.foot:GetText():find("1 item without a price", 1, true) ~= nil, p.foot:GetText())
  check("raid: rows", #p.list == 5 and p.rows[4].mid:GetText():find("need 6", 1, true) ~= nil and p.rows[5].mid:GetText():find("have 6", 1, true) ~= nil and p.rows[3].value:GetText():find("none anywhere", 1, true) ~= nil)
  local function slots() local o = {} for _, x in ipairs(p.slots) do if x:IsShown() then o[#o + 1] = x end end return o end
  check("raid bag: a place for everything ticked, in the list's order", #slots() == 5 and slots()[1].x.id == p.list[1].x.id and slots()[5].x.id == p.list[5].x.id, #slots())
  check("raid bag: what's missing says how many", slots()[4].tag:IsShown() and slots()[4].need:GetText() == "need 6" and not slots()[4].check:IsShown(), slots()[4].need:GetText())
  check("raid bag: what you have is packed", slots()[5].check:IsShown() and not slots()[5].tag:IsShown() and not slots()[5].dim:IsShown())
  check("raid bag: how many are missing", p.bag.note:GetText():find("4 missing", 1, true) ~= nil, p.bag.note:GetText())
  do
    local tip, had = {}, GameTooltip.AddLine
    GameTooltip.AddLine = function(_, t) tip[#tip + 1] = tostring(t) end
    slots()[4].scripts.OnEnter(slots()[4])
    GameTooltip.AddLine = had
    check("raid bag: the mouse over one says what's missing, and lights it up", table.concat(tip, "/"):find("Need 6 more", 1, true) ~= nil and table.concat(tip, "/"):find("you have 4 of 10", 1, true) ~= nil and slots()[4].hot:IsShown() and not slots()[3].hot:IsShown(), table.concat(tip, "/"))
    slots()[4].scripts.OnLeave(slots()[4])
    check("raid bag: ... and out again", not slots()[4].hot:IsShown())
    slots()[4].scripts.OnClick(slots()[4])
    check("raid bag: a click opens its ranks in the list", p.open == p.list[4].x.orig and #p.list > 5, #p.list)
    slots()[4].scripts.OnClick(slots()[4])
    check("raid bag: and closes them", not p.open and #p.list == 5)
    local first = p.rows[1]
    first.tick.scripts.OnClick(first.tick)
    check("raid bag: left out of the list, out of the bag", #slots() == 4 and slots()[1].x.id ~= 1, #slots())
    for _, b in ipairs(p.rows) do if b.x and b.x.orig == 1 and b.kind == "item" then b.tick.scripts.OnClick(b.tick) break end end
    check("raid bag: ticked again, back in its place", #slots() == 5 and slots()[1].x.id == 1)
    local g, wide = nil, nil
    p.slots[1].SetSize = function(_, w) wide = w end
    HB.refresh() g = wide
    for id = 9001, 9010 do MarginHubRaid.addItem(p.spec, id) end HB.refresh()
    check("raid bag: more than 12 get smaller, all inside the panel", #slots() == 15 and wide < g, #slots() .. " " .. tostring(wide))
    for id = 9001, 9010 do MarginHubRaid.dropItem(p.spec, id) end HB.refresh()
    check("raid bag: and big again", #slots() == 5 and wide == g)
    p.rows[1].scripts.OnEnter(p.rows[1])
    check("raid bag: a row lights up its place", slots()[1].hot:IsShown() and p.over == p.rows[1])
    p.first = 1 HB.refresh()
    check("raid bag: still lit after a redraw", slots()[1].hot:IsShown())
    p.rows[1].scripts.OnLeave(p.rows[1])
    check("raid bag: and out", not slots()[1].hot:IsShown() and not p.over)
  end
  P.raid.prices["1:114"] = "13:500,3:900" HB.refresh()
  check("raid: listed at another market only", p.rows[3].value:GetText():find("none listed", 1, true) ~= nil, p.rows[3].value:GetText())
  P.raid.prices["1:114"] = "13:500" HB.refresh()
  check("raid: 13 isn't 3", p.rows[3].value:GetText():find("none anywhere", 1, true) ~= nil, p.rows[3].value:GetText())
  -- longer and shorter nights
  local realCursor, cursor, sl = GetCursorPosition, 0, p.slide
  GetCursorPosition = function() return cursor end
  sl.GetEffectiveScale = function() return 2 end
  sl.GetLeft = function() return 100 end
  local function at(h) cursor = (100 + 4 + (h - 0.5) / 11.5 * 88) * 2 end   -- the mouse over that many hours
  local drawn, real = 0, HB.refresh
  HB.refresh = function(...) drawn = drawn + 1 return real(...) end
  at(4.5) sl.scripts.OnMouseDown(sl, "LeftButton")
  check("raid: 4.5 hours", n() == "3,18,18,12,7" and p.len:GetText() == "4.5 hours", n() .. " " .. p.len:GetText())
  local before = p.h.big:GetText()
  at(6) sl.scripts.OnUpdate(sl)
  check("raid: counts and cost follow the slider while it's held", d.raid.hours == 6 and p.len:GetText() == "6 hours" and p.h.big:GetText() ~= before, p.h.big:GetText())
  drawn = 0
  sl.scripts.OnUpdate(sl) at(6.1) sl.scripts.OnUpdate(sl)
  check("raid: nothing redrawn between half hours", drawn == 0 and d.raid.hours == 6, drawn)
  cursor = 99999 sl.scripts.OnUpdate(sl)
  check("raid: 12 hours at most", d.raid.hours == 12)
  sl.scripts.OnMouseUp(sl)
  check("raid: let go, it stops watching the mouse", rawget(sl.scripts, "OnUpdate") == nil)
  sl.scripts.OnMouseWheel(sl, -1)
  check("raid: the wheel moves half an hour", d.raid.hours == 11.5)
  sl.scripts.OnMouseDown(sl, "LeftButton") sl.scripts.OnHide(sl)
  check("raid: closed while held, it stops too", rawget(sl.scripts, "OnUpdate") == nil)
  cursor = -500 sl.scripts.OnMouseDown(sl, "LeftButton") sl.scripts.OnMouseUp(sl)
  GetCursorPosition, HB.refresh = realCursor, real
  check("raid: half an hour at least", d.raid.hours == 0.5 and n() == "1,2,2,2,1", n())
  d.raid.hours = nil HB.refresh()
  -- the shopping list: full counts of what's short (the list takes off what you have), once however often it's pressed
  local function buy() local o = {} for _, e in ipairs((MarginShop.list() or { buy = {} }).buy) do o[#o + 1] = e[1] .. "x" .. e[2] end table.sort(o) return table.concat(o, " ") end
  MarginShop.addTable({ make = {}, buy = { { 4, 3 } } })   -- a craft wants 3 of them too
  p.add.scripts.OnClick(p.add)
  check("raid: what's missing goes on the list", buy() == "1x2 2x16 3x16 4x13", buy())
  check("raid: the button then opens the list", p.added and p.add.text:GetText() == "Open your shopping list", p.add.text:GetText())
  -- a cheaper rank, another count, one left out: the list follows, nothing left behind or counted twice
  local function row(orig) for _, b in ipairs(p.rows) do if rawget(b, "kind") == "item" and b.x.orig == orig and b:IsShown() then return b end end end
  row(4).scripts.OnClick(row(4))
  check("raid: a click opens the ranks under it", #p.list == 5 + 2 and p.open == 4, #p.list)
  local use
  for _, b in ipairs(p.rows) do if b.kind == "rank" and b.rank == 5 then use = b end end
  check("raid: a rank the file doesn't know isn't offered; the one in use has no button", use and use.use:IsShown() and #p.rows[4].x.ranks == 2)
  use.use.scripts.OnClick()
  check("raid: the lower rank is used, and the button adds again", HR.lines(p.spec)[4].id == 5 and not p.added and HR.lines(p.spec)[4].short == 10)
  p.add.scripts.OnClick(p.add)
  check("raid: swapped on the list, the craft's 3 stay", buy() == "1x2 2x16 3x16 4x3 5x10", buy())
  -- the number, typed
  local function num(orig, v, how)
    local e = row(orig).num
    e.scripts.OnEditFocusGained(e) if v then e:SetText(v) end
    if how == "esc" then e.scripts.OnEscapePressed(e) elseif how == "away" then e.scripts.OnEditFocusLost(e) else e.scripts.OnEnterPressed(e) end
  end
  local C = function() return d.raid.c["Priest|Holy"] end
  num(4, "25", "esc")
  check("raid: Esc keeps the old number, and shows it", HR.lines(p.spec)[4].n == 10 and row(4).num:GetText() == "10", row(4).num:GetText())
  num(4)
  check("raid: clicked and left alone, it still follows the raid's length", C().n[4] == nil)
  num(4, "11", "away")
  check("raid: a typed number is kept", HR.lines(p.spec)[4].n == 11 and C().n[4] == 11 and row(4).num:GetText() == "11")
  num(3, "") num(3, "7") num(3, "0")
  check("raid: emptied or 0, it's worked out again", C().n[3] == nil and HR.lines(p.spec)[3].n == 16)
  do local e = row(2).num e.scripts.OnEditFocusGained(e) e:SetText("5") HB.refresh()
    check("raid: a refresh never writes over what you're typing", e:GetText() == "5" and p.editing and p.editing.orig == 2)
    row(3).tick.scripts.OnClick()
    check("raid: a click elsewhere keeps it", C().n[2] == 5 and p.editing == false and not HR.lines(p.spec)[3].on)
    row(3).tick.scripts.OnClick() num(2, "") end
  row(1).tick.scripts.OnClick()
  check("raid: left out, and out of the price", not HR.lines(p.spec)[1].on and HR.lines(p.spec).flasks == 0 and p.list[#p.list - 1].kind == "head" and p.list[#p.list].x.orig == 1 and row(1).tick:IsShown() and (row(1).value:GetText() or "") == "")
  p.add.scripts.OnClick(p.add)
  check("raid: the list again", buy() == "2x16 3x16 4x3 5x11", buy())
  -- bought: it stays on the list until the list clears, so nothing jumps
  BAG[2] = 16 HB.refresh()
  check("raid: something just bought keeps the list right", p.added and buy() == "2x16 3x16 4x3 5x11", buy())
  p.reset.scripts.OnClick()
  check("raid: Reset puts the spec back", d.raid.c["Priest|Holy"] == nil and n() == "2,16,16,10,6" and not p.reset:IsShown(), n())
  check("raid: Reset can be undone", p.undo:IsShown())
  p.undo.scripts.OnClick()
  check("raid: ... and it's all back", C() and C().n[4] == 11 and C().off[1] == true and C().sw[4] == 5 and not p.undo:IsShown())
  p.reset.scripts.OnClick()
  -- an item of your own
  local names = MarginPrices.names
  MarginPrices.names = (names or "") .. "|7001^1^Juju Test|7002^2^Grand Juju Test" MarginItems.reset()
  p.new.scripts.OnClick()
  local A = HR.windows()
  check("raid: add an item: the usual ones it doesn't have, first", A:IsShown() and A.rows[1].id and HR.find("", p.spec)[1].id ~= 1)
  A.box:SetText("juju") A.box.scripts.OnTextChanged(A.box)
  check("raid: found by name, the shorter first", A.rows[1].id == 7001 and A.rows[2].id == 7002 and not A.rows[3]:IsShown(), A.rows[1].id)
  A.rows[1].scripts.OnClick(A.rows[1])
  local L2 = HR.lines(p.spec)
  check("raid: it's on the list, marked yours, one to start with", #L2 == 6 and L2[6].id == 7001 and L2[6].own and L2[6].n == 1 and row(7001).name:GetText():find("yours", 1, true) ~= nil)
  check("raid: the window says so", A.rows[1].value:GetText():find("on your list", 1, true) ~= nil)
  A.rows[1].scripts.OnClick(A.rows[1])
  check("raid: never twice", #HR.lines(p.spec) == 6)
  A:Hide()
  num(7001, "4") row(1).tick.scripts.OnClick()
  HB.open("home") HB.open("raid")
  check("raid: kept, with its number", C().add[1] == 7001 and C().n[7001] == 4 and C().off[1])
  p.add.scripts.OnClick(p.add)
  check("raid: goes on the shopping list too", buy():find("7001x4", 1, true) ~= nil and not buy():find("1x2 ", 1, true), buy())
  HR.addItem(p.spec, 1)
  check("raid: adding something left out ticks it again", HR.lines(p.spec)[1].on and #C().add == 1)
  -- typed right before the gold button: the new number goes on the list first
  do local e = row(7001).num e.scripts.OnEditFocusGained(e) e:SetText("9")
    p.add.scripts.OnClick(p.add)
    check("raid: a number just typed reaches the shopping list", HB.current() == "raid" and buy():find("7001x9", 1, true) ~= nil, buy())
    num(7001, "4") end
  -- a lower rank that's also an item of your own
  C().n[4] = nil HR.addItem(p.spec, 5) HB.refresh() num(5, "7")
  row(4).scripts.OnClick(row(4))
  for _, b in ipairs(p.rows) do if b.kind == "rank" and b.rank == 5 then b.use.scripts.OnClick() break end end
  check("raid: switched to a rank that was yours: one row, both amounts", HR.lines(p.spec)[4].id == 5 and HR.lines(p.spec)[4].n == 17 and #C().add == 1, HR.lines(p.spec)[4].n)
  check("raid: the first rank can be switched back to", HR.find("potion d", p.spec)[1].back == true and HR.addItem(p.spec, 4) == false and HR.lines(p.spec)[4].id == 4)
  num(4, "") p.open = false HB.refresh()
  -- a list for a friend
  p.copy.scripts.OnClick(p.copy)
  local _, K = HR.windows()
  local code = K.box:GetText()
  check("raid: the code", code == "MARGINRAID1;Priest/Holy;1x2,2x16,3x16,4x10,6x6,7001x4;6", code)
  K.box:SetText("oops") K.box.scripts.OnTextChanged(K.box, true)
  check("raid: typing over the code brings it back", K.box:GetText() == code)
  K:Hide()
  p.reset.scripts.OnClick()
  local shared = "MARGINRAID1;priest/holy;5x3,3x16,7001x4,6x9;4"
  check("raid: a cut code is refused", HR.read(shared:sub(1, 34)) == nil and HR.read("MARGINRAID1;priest/holy;5x3,3x16;4") == nil and HR.read("MARGINRAID1;Bard/Loud;5x3;1") == nil)
  check("raid: stray pieces are refused", HR.read("MARGINRAID1;Priest/Holy;5x3,x5;1") == nil and HR.read("MARGINRAID1;Priest/Holy;1x2,;1") == nil)
  check("raid: a broken paste says why", select(2, HR.paste("MARGINRAID1;x")):find("missing", 1, true) ~= nil)
  check("raid: a plain list isn't a raid list", HR.paste("MARGIN1;buy=1x2") == nil and MarginShop.parse(shared) == nil)
  local hit = MarginHome.search(shared)[1]
  check("raid: the search box offers it", hit and hit.name == "Raid list for Holy Priest (4 items)", hit and hit.name)
  hit.go()
  local _, _, O = HR.windows()
  check("raid: shown first, nothing changed yet", O:IsShown() and C() == nil and O.rows[4]:IsShown() and not O.rows[5]:IsShown() and O.sum:GetText():find("4 items", 1, true) ~= nil, O.sum:GetText())
  O.use.scripts.OnClick(O.use)
  local got = {}
  for _, x in ipairs(HR.lines(p.spec)) do if x.on then got[#got + 1] = x.id .. "x" .. x.n end end
  table.sort(got)
  check("raid: used, exactly their list", table.concat(got, " ") == "3x16 5x3 6x9 7001x4", table.concat(got, " "))
  check("raid: a lower rank stays under its item, the same number still follows the raid", C().sw[4] == 5 and C().n[3] == nil and C().off[1] and C().off[2])
  check("raid: a round trip gives the same code", HR.read(HR.code(p.spec)) ~= nil and #HR.read(HR.code(p.spec)).items == 4)
  p.undo.scripts.OnClick()
  check("raid: undone, yours is back", C() == nil and n() == "2,16,16,10,6")
  p.reset.scripts.OnClick() num(4, "12") p.reset.scripts.OnClick()
  check("raid: Undo after Reset", p.undo:IsShown())
  num(3, "9")
  check("raid: ... but never over newer changes", not p.undo:IsShown() and C().n[3] == 9)
  p.reset.scripts.OnClick()
  -- taken off for good
  HR.addItem(p.spec, 7001) HB.refresh()
  row(7001).scripts.OnClick(row(7001))
  local out
  for _, b in ipairs(p.rows) do if b.kind == "more" then out = b end end
  out.out.scripts.OnClick()
  check("raid: removed, nothing kept", C() == nil and #HR.lines(p.spec) == 5)
  row(1).scripts.OnClick(row(1))
  check("raid: an item with nothing under it doesn't open", #p.list == 5 and not p.open)
  check("raid: the line beside the spec's name", (p.hint:GetText() or ""):find("Click", 1, true) ~= nil, p.hint:GetText())
  errs("raid: own items and lists")
  MarginPrices.names = names MarginItems.reset()
  MarginShop.clear() MarginShop.undo = nil
  MarginShop.addTable({ make = {}, buy = { { 4, 3 } } })
  p.add.scripts.OnClick(p.add)
  -- a soulbound rank is farmed, never bought
  BAG[6] = 0
  d.raid.c["Priest|Holy"] = { sw = { [6] = 7 } } HB.refresh()
  check("raid: says it can't be traded, and is never on the list", row(6).value:GetText():find("can't be traded", 1, true) ~= nil and buy():find("7x") == nil)
  p.reset.scripts.OnClick()
  -- another class, kept for this character
  p.another.scripts.OnClick()
  check("raid: every class", p.pick:IsShown() and not p.box:IsShown() and #p.K.data == 2 and not p.add:IsShown())
  p.K.data[1].go()
  check("raid: Fire Mage", p.spec[2] == "Fire" and p.box:IsShown() and #p.list == 2)
  HB.open("home") HB.open("raid")
  check("raid: still there next time", p.spec[1] == "Mage")
  p.another.scripts.OnClick() p.K.data[2].go() p.chips[2].scripts.OnClick(p.chips[2])
  check("raid: another spec by its tab", p.spec[2] == "Shadow")
  -- everything in your bags
  BAG[1] = 2 HB.refresh()
  check("raid: nothing left to buy", p.h.big:GetText():find("Ready", 1, true) ~= nil and not p.add:IsShown(), p.h.big:GetText())
  -- nothing ticked isn't "you have everything"
  do
    local ticked = {}
    for _ = 1, 20 do
      local done = true
      for _, b in ipairs(p.rows) do if b.x and b.kind == "item" and b.x.on then ticked[b.x.id] = true b.tick.scripts.OnClick(b.tick) done = false break end end
      if done then break end
    end
    check("raid: nothing ticked says so", next(ticked) ~= nil and p.h.big:GetText() == "" and p.h.sub:GetText():find("Nothing is ticked", 1, true) and p.bag.note:GetText() == "", p.h.big:GetText())
    for id in pairs(ticked) do for _, b in ipairs(p.rows) do if b.x and b.kind == "item" and b.x.id == id and not b.x.on then b.tick.scripts.OnClick(b.tick) break end end end
    check("raid: and back", p.h.big:GetText():find("Ready", 1, true) ~= nil, p.h.big:GetText())
  end
  -- cleared by hand: the parts go with the list, and it can all be added again
  MarginShop.clear() MarginShop.undo = nil
  BAG[1] = 0 HB.refresh()
  p.add.scripts.OnClick(p.add)
  check("raid: after a clear", buy() == "1x2", buy())
  MarginShop.dropBuy(1)
  HB.refresh()
  check("raid: taken off by hand, the button adds again", MarginShop.list() == nil and not p.added)
  -- no auction house yet; the switch
  d.house = nil HB.refresh()
  errs("raid: no house")
  d.house = "1:113"
  MarginUI.setFeature("raid", false)
  check("raid off: its page is gone", HB.current() ~= "raid" and not HB.usable("raid") and #HB.tabsOf("trade") == 1)
  MarginUI.setFeature("raid", true)
  errs("raid")
end
-- Back (Zach, 12/21/2026): the page you were on before, in the header; the market sits at the right
do
  local F = MarginToolsHub
  HB.toggle() if HB.shown() then HB.toggle() end
  HB.open("home")
  check("just opened: no Back", not F.back:IsShown())
  rowsOf("moves") HB.go("moves")
  HB.open("home") HB.toggle() HB.open("home")
  local id = 2447
  HB.pages.item.tab = "moves" HB.open("item", id)
  check("an item from Home: Back shows", F.back:IsShown())
  F.back.scripts.OnClick(F.back)
  check("Back is Home again, and nothing before it", HB.current() == "home" and not F.back:IsShown())
  HB.go("moves") HB.pages.item.tab = "moves" HB.open("item", id) HB.go("raid")
  HB.pages.item.tab = "market"
  HB.back()
  local key, arg = HB.current()
  check("back to the same item, under the tab it came from", key == "item" and arg == id and HB.pages.item.tab == "moves", tostring(arg))
  HB.back() check("then its list", HB.current() == "moves")
  HB.back() check("then Home", HB.current() == "home" and not F.back:IsShown())
  HB.go("home") check("the same page again isn't a step", not F.back:IsShown())
  HB.go("raid") HB.pickHouse() HB.go("home")
  HB.back() check("the auction house picker isn't a stop", HB.current() == "raid", HB.current())
  for i = 1, 40 do HB.go(i % 2 == 0 and "market" or "moves") end
  local n = 0 while F.back:IsShown() and n < 60 do HB.back() n = n + 1 end
  check("the way back has an end", n == 30, n)
  HB.toggle() HB.open("home") HB.go("raid") HB.go("market")
  local on = MarginUI.on
  MarginUI.on = function(k) if k == HB.pages.raid.feature then return false end return on(k) end
  HB.back() check("a part turned off since is skipped", HB.pages.raid.feature ~= nil and HB.current() == "home", HB.current())
  MarginUI.on = on
  HB.toggle() HB.open("home")
  check("closed and opened: starts fresh", not F.back:IsShown())
  errs("Back")
end
-- Best crafts, yours on top, and flips from your own scan in two lists (Zach, 12/29/2026)
do
  local d, h = MarginGold.db(), MarginGold.db().house
  local MA, SC, B, BAGS, IT = MarginAuction, MarginScan, MarginPrices.best[h], MarginBags, MarginItems
  local keep = { d.recipes, d.cds, B.crafts, B.flip, B.flips, MA.normal, IT.today, SC.deals, IT.hist, IT.name }
  local function plain(t) return (t or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "") end
  local P = { [501] = 10000, [502] = 90000, [503] = 50000, [504] = 40000, [505] = 200, [506] = 100, [507] = 30000, [14342] = 400000, [508] = 200000 }
  local SURE, TODAY, SOLD = { [507] = "rough" }, {}, { [503] = 3, [504] = 0 }
  MA.normal = function(id) if P[id] then return P[id], SURE[id] or "solid" end end
  IT.today = function(id) return TODAY[id] end
  IT.hist = function(id) return SOLD[id] and { sold = SOLD[id], line = {} } or nil end
  IT.name = function(id) return "Thing " .. id, 2 end
  local me = BAGS.who()
  d.cds = {}
  -- 501 cloth (1g). 502: 9g for 3 cloth. 503: 5g for 1, sells 3 a day. 504: at a loss. 505: under a silver. 507: a guess.
  -- 509: something in it has no price. Mooncloth: 40g for 20g of felcloth (508), on another character.
  d.recipes = { [me] = { Tailoring = "502=1:501*3|503=1:501*1|504=1:501*9|505=1:506*1|507=1:501*1|509=1:501*1|502=1:501*3" },
    ["Thornwick-Realm"] = { Tailoring = "14342=1:508*1|502=1:501*3" } }
  B.crafts = { { "In the file", 34300, "Leatherworking", 300, 1, 11, 1, 2, {}, 412 } }
  HB.open("crafts")
  local p = HB.pages.crafts.frame
  local r = p.M.data
  local names = {} for i, x in ipairs(r) do names[i] = x.item end
  check("yours: by profit and how many sell", table.concat(names, " ") == "503 14342 502", table.concat(names, " "))
  check("yours: profit after the cut, materials at today's prices", HB.yourCrafts()[1][2] == 47500 - 10000 and HB.yourCrafts()[3][2] == 85500 - 30000, HB.yourCrafts()[1][2])
  check("yours: an alt's says who, yours says what", plain(r[2].sub) == "Thornwick" and plain(r[3].sub) == "Tailoring", plain(r[2].sub) .. "/" .. plain(r[3].sub))
  check("yours: the names, as the game has them now", plain(r[1].name) == "Thing 503")
  check("yours: three rows, and the other list has the room", p.shown == 3 and #p.M.rows == 3 and #p.L.rows == 3, #p.L.rows)
  check("yours: the best of every profession is under it", #p.L.data == 1 and plain(p.L.data[1].name) == "In the file")
  -- cheaper today than usual: that's what it sells for. Dearer today: still the usual one
  TODAY[503] = 30000 TODAY[502] = 900000 MarginHouse.rev = MarginHouse.rev + 1
  local function gains(id) for _, c in ipairs((HB.yourCrafts())) do if c[6] == id then return c[2] end end end
  check("yours: never counts on more than usual", gains(503) == 28500 - 10000 and gains(502) == 55500, gains(503))
  TODAY[501] = 5000 MarginHouse.rev = MarginHouse.rev + 1
  check("yours: materials cost what they cost today", gains(503) == 28500 - 5000)
  SOLD[503] = 9000 P[503] = 5300 TODAY[503], TODAY[501] = nil, 5000 MarginHouse.rev = MarginHouse.rev + 1   -- (makes 35c and sells by the thousand)
  check("yours: under a silver isn't worth a row, however many sell", gains(503) == nil)
  P[503] = 5700 MarginHouse.rev = MarginHouse.rev + 1
  check("yours: nor is a few silver on top for it", gains(503) == 415 and HB.yourCrafts()[1][6] == 14342 and HB.yourCrafts()[3][6] == 503, gains(503))
  P[503], SOLD[503] = 50000, 3 MarginHouse.rev = MarginHouse.rev + 1
  -- Mooncloth's cooldown
  d.cds = { ["Thornwick-Realm"] = { mooncloth = { name = "Mooncloth", readyAt = time() + 100000 } } }
  HB.refresh()
  local function moon() for _, x in ipairs(p.M.data) do if x.item == 14342 then return plain(x.sub) end end end
  check("yours: when a cooldown is ready", moon() == "Thornwick \194\183 ready in 1d 3h", moon())
  d.cds["Thornwick-Realm"].mooncloth.readyAt = time() - 5
  HB.refresh()
  check("yours: ...or that it is", moon() == "Thornwick \194\183 ready now", moon())
  -- its page: from the recipe, with the materials ready for the shopping list
  for _, x in ipairs(p.M.data) do if x.item == 503 then x.go() end end
  local cp = HB.pages.craft.frame
  check("a craft of yours opens with its materials", HB.current() == "craft" and #cp.L.data == 1 and plain(cp.L.data[1].name) == "Thing 501" and cp.L.data[1].sub == "x1", cp.L.data[1] and cp.L.data[1].name)
  check("...and can go on the shopping list", cp.add:IsShown())
  cp.add.scripts.OnClick(cp.add)
  check("...which it does", MarginShop.list() and MarginShop.list().buy[1] ~= nil)
  MarginShop.clear()
  -- one that's in the file's list too: the same numbers in both
  B.crafts = { { "Thing 502", 77777, "Tailoring", 300, 2, 502, 30000, 107777, { { 501, "Cloth", 3, 30000 } }, 412 } }
  MarginHouse.rev = MarginHouse.rev + 1
  HB.open("crafts")
  check("one in both lists has one profit", p.M.data[1].item == 502 and p.M.data[1].value == p.L.data[1].value and plain(p.M.data[1].mid) == "~41 a day", plain(p.M.data[1].mid))
  -- nothing known, nothing profitable
  d.recipes = {} HB.refresh()
  check("yours: says how it fills", #p.M.data == 0 and p.M.empty:GetText():find("Open your profession once", 1, true) and p.shown == 1 and #p.L.rows == 5, p.M.empty:GetText())
  d.recipes = { [me] = { Tailoring = "504=1:501*90" } } HB.refresh()
  check("yours: says when nothing pays", p.M.empty:GetText():find("turns a profit", 1, true) ~= nil, p.M.empty:GetText())
  local many = {} for i = 1, 9 do P[600 + i] = 50000 + i many[i] = (600 + i) .. "=1:501*1" end
  d.recipes = { [me] = { Tailoring = table.concat(many, "|") } } MarginHouse.rev = MarginHouse.rev + 1 HB.refresh()
  check("yours: three at most, the rest scroll", #p.M.rows == 3 and #p.M.data == 9 and p.mine.note:GetText():find("1-3 of 9", 1, true), p.mine.note:GetText())
  errs("best crafts, yours on top")

  -- flips
  B.flips, B.flip = { { "File Flip", 900, 40, 1, 2447, 1500, 2500, 12 } }, { "File Flip", 900, 40, 1, 2447, 1500, 2500, 12 }
  local deals = nil
  SC.deals = function() return deals, time() - 240 end
  HB.open("flips")
  local f = HB.pages.flips.frame
  check("flips: no scan: the price file's, one list", f.box:IsShown() and not f.daily:IsShown() and plain(f.L.data[1].name) == "File Flip")
  SOLD[701], SOLD[702] = 64, 0
  B.flips = {}
  deals = { { id = 702, low = 100000, usual = 200000, gain = 90000 }, { id = 701, low = 20000, usual = 41000, gain = 18950 }, { id = 703, low = 10000, usual = 20000, gain = 9000 } }
  HB.open("flips")
  check("flips: a scan: two lists", not f.box:IsShown() and f.daily:IsShown() and f.less:IsShown() and #f.D.data == 1 and #f.E.data == 2 and #f.D.rows == 1 and #f.E.rows == 5, #f.E.rows)
  check("flips: when it was", f.daily.label:GetText() == "SELLS EVERY DAY \194\183 YOUR SCAN, 4 MIN AGO", f.daily.label:GetText())
  check("flips: how many sell, how far under", plain(f.D.data[1].sub) == "~64 a day" and plain(f.D.data[1].mid):find("51%% under"), plain(f.D.data[1].mid))
  check("flips: nothing made up for the rest", f.E.data[1].sub == nil and f.E.data[1].item == 702)
  f.D.data[1].go()
  check("flips: opens the item with its deal", HB.current() == "flip" and HB.pages.flip.frame.h.name:GetText():find("Thing 701", 1, true), HB.pages.flip.frame.h.name:GetText())
  HB.open("home")
  check("flips: Home shows the best that sells every day", HB.pages.home.frame.cards[2].sub:GetText():find("51%% below"), HB.pages.home.frame.cards[2].sub:GetText())
  -- the price file's own: still there (with how many), gone, or not in a scan (how old it is)
  local STILL = { [2447] = "yes", [2448] = "no" }
  local wasStill = SC.still
  SC.still = function(id) return STILL[id] end
  B.flips = { { "Shadow Potion", 198659, 32, 1, 2447, 7000, 10300, 900, 73, 516000 }, { "Gone Potion", 99000, 32, 1, 2448, 7000, 10300, 900, 10, 70000 }, { "Gloves of the Bandit", 20720, 56, 2, 2449, 18099, 40862, 1, 1, 18099 } }
  SOLD[2447] = 780 MarginPrices.time = time() - 7200
  HB.open("flips")
  check("flips: the price file's, still there: how many and for how much", plain(f.D.data[1].name) == "Shadow Potion" and plain(f.D.data[1].mid):find("^73 for ") and plain(f.D.data[1].sub) == "~780 a day", plain(f.D.data[1].mid))
  check("flips: one that's gone isn't shown", #f.D.data == 2 and #f.E.data == 3)
  check("flips: not in a scan: says when it was seen", plain(f.E.data[2].name) == "Gloves of the Bandit" and plain(f.E.data[2].sub) == "seen 2h ago", plain(f.E.data[2].sub))
  f.D.data[1].go()
  check("flips: ...and opens with all of them", HB.pages.flip.frame.F.data[1].name == "All the cheap ones", HB.pages.flip.frame.F.data[1].name)
  SC.still, B.flips, MarginPrices.time = wasStill, {}, nil
  deals = { { id = 703, low = 10000, usual = 20000, gain = 9000 } }
  HB.open("flips")
  check("flips: only one kind: one list, named for it", f.box:IsShown() and not f.daily:IsShown() and f.box.label:GetText():find("^SELLS LESS OFTEN") and #f.L.data == 1, f.box.label:GetText())
  deals = {}
  HB.open("flips")
  check("flips: a scan that found none says so", #f.L.data == 0 and f.L.empty:GetText():find("No good flips", 1, true) and f.box.label:GetText():find("YOUR SCAN", 1, true), f.box.label:GetText())
  HB.open("flip", 701)
  check("flips: one that's gone by now says so", HB.pages.flip.frame.h.name:GetText() == "Thing 701" and HB.pages.flip.frame.h.sub:GetText():find("Not among", 1, true), HB.pages.flip.frame.h.name:GetText())
  errs("flips from your scan")
  d.recipes, d.cds, B.crafts, B.flip, B.flips, MA.normal, IT.today, SC.deals, IT.hist, IT.name = (unpack or table.unpack)(keep, 1, 10)
  MarginHouse.rev = MarginHouse.rev + 1
  HB.open("home")
end
-- what the numbers are for (12/21/2026): a flip's profit is for the whole listing, crafts are ranked by profit and sales
do
  local d = MarginGold.db()
  local B = MarginPrices.best[d.house]
  local flip, flips, craft, crafts = B.flip, B.flips, B.craft, B.crafts
  local f = { "Crimson Silk Robe", 188500, 36, 2, 7063, 20000, 31400, 58, 19, 380000 }
  B.flip, B.flips = f, { f, { "Six Demon Bag", 25300, 41, 3, 7734, 100000, 131900, 9, 1, 100000 }, { "Old Row", 100, 30, 1, 1, 200, 300, 5 } }
  local function txt(r) return (r.mid or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "") end
  HB.open("flips") local r = rowsOf("flips")
  check("flips: how many, for how much", txt(r[1]):find("^19 for ") and txt(r[1]):find("36%% below"), txt(r[1]))
  check("flips: just one needs no count", not txt(r[2]):find(" for "), txt(r[2]))
  check("flips: an older price file still reads", txt(r[3]) == "30% below normal", txt(r[3]))
  HB.open("flip", "Crimson Silk Robe")
  local F = HB.pages.flip.frame.F.data
  check("a flip's page: the listing, then the profit on all of it", F[1].name == "All the cheap ones" and F[2].name:find("on all 19", 1, true), F[2].name)
  check("and its price is for one", HB.pages.flip.frame.h.under:GetText():find("^each, normally"), HB.pages.flip.frame.h.under:GetText())
  HB.open("home")
  check("Home's flip says how many", HB.pages.home.frame.cards[2].sub:GetText():find("for 19", 1, true), HB.pages.home.frame.cards[2].sub:GetText())
  B.crafts = { { "A", 34300, "Leatherworking", 300, 1, 11, 1, 2, {}, 412 }, { "B", 335200, "Blacksmithing", 300, 1, 12, 1, 2, {}, 4 }, { "C", 1, "Tailoring", 0, 1, 13, 1, 2, {}, -1 }, { "D", 1, "Tailoring", 0, 1, 14, 1, 2, {} } }
  HB.open("crafts") r = rowsOf("crafts")
  check("crafts say how many sell", txt(r[1]) == "~41 a day" and txt(r[2]) == "under 1 a day" and txt(r[3]) == "" and txt(r[4]) == "", txt(r[1]) .. "/" .. txt(r[2]))
  HB.open("craft", "A")
  check("so does a craft's page", HB.pages.craft.frame.h.sub:GetText():find("sells ~41 a day", 1, true), HB.pages.craft.frame.h.sub:GetText())
  B.flip, B.flips, B.craft, B.crafts = flip, flips, craft, crafts
  check("gold has commas", MarginGold.coins(10800000, true):find("^1,080|T") and MarginGold.coins(12345670000, true):find("^1,234,567|T") and MarginGold.coins(9990000, true):find("^999|T"), MarginGold.coins(10800000, true))
  errs("flips and crafts")
end
-- one search, in the header of every page
do
  local F = MarginToolsHub
  HB.open("home") check("one search: Home has none of its own", F.search == F.find and rawget(HB.pages.home.frame, "search") == nil)
  HB.open("raid")
  F.find:SetText("ledger") F.find.scripts.OnTextChanged(F.find)
  check("it finds things", F.results:IsShown() and #F.results.hits > 0)
  F.find.scripts.OnEnterPressed(F.find)
  check("and goes there, box empty again", F.find:GetText() == "" and not F.results:IsShown())
  errs("search")
end
-- old prices beside the longest name: the warning gives up its second half before the name runs under the search box
do
  local F, was, short = MarginToolsHub, MarginGold.priceAgeDays, MarginGold.houseShort
  MarginGold.priceAgeDays = function() return 19 end
  MarginGold.houseShort = function() return "Horde PvP" end HB.open("raid") HB.refresh()
  local long = F.age:GetText()
  MarginGold.houseShort = function() return "Blackwater EU RP PvP and then some more" end HB.refresh()
  check("a short name: the whole warning", long:find("19 days old: update Margin Tools", 1, true) ~= nil, long)
  check("a long one: just the days", F.age:GetText():find("Prices 19 days old|r", 1, true) ~= nil, F.age:GetText())
  MarginGold.houseShort = function() return "Horde PvP" end HB.refresh()
  check("and back", F.age:GetText() == long, F.age:GetText())
  MarginGold.priceAgeDays, MarginGold.houseShort = was, short HB.refresh()
  errs("a long name")
end
-- how old the prices are, and Reload when the Windows app has newer ones (12/29/2026)
do
  local F, was, seen, P = MarginToolsHub, MarginGold.priceAgeDays, MarginAuction.seenAt, MarginPrices
  local pt, apps, pd = P.time, MarginAccounts, MarginGold.db().reloaded
  MarginGold.priceAgeDays = function() return 0.1 end
  local at = time() - 40 * 60
  MarginAuction.seenAt = function() return at end
  MarginAccounts, P.time = { app = "0.2.5" }, at
  HB.open("raid") HB.refresh()
  check("40 minutes old: said, no Reload", F.age:GetText() == "Prices 40 min old" and not F.reload:IsShown(), F.age:GetText())
  at = time() - 3 * 3600 P.time = at HB.refresh()
  check("3 hours, with the app: Reload", F.age:GetText():find("Prices 3h old", 1, true) ~= nil and F.reload:IsShown())
  MarginAccounts = { v = 1, list = {} } HB.refresh()
  check("without the app: just how old", F.age:GetText() == "Prices 3h old" and not F.reload:IsShown())
  MarginAccounts = { app = "0.2.5" }
  local fight = InCombatLockdown
  InCombatLockdown = function() return true end HB.refresh()
  check("never in a fight", not F.reload:IsShown())
  InCombatLockdown = fight HB.refresh()
  local n, r = 0, ReloadUI
  ReloadUI = function() n = n + 1 end
  F.reload.scripts.OnClick(F.reload)
  HB.refresh()
  check("one click reloads; the same prices again: not asked for an hour", n == 1 and not F.reload:IsShown())
  P.time = P.time + 1 HB.refresh()
  check("other ones that got old: asked again", F.reload:IsShown())
  at = time() - 20 P.time = at HB.refresh()
  check("a scan just now", F.age:GetText() == "Prices just checked")
  ReloadUI, MarginGold.priceAgeDays, MarginAuction.seenAt, P.time, MarginAccounts, MarginGold.db().reloaded = r, was, seen, pt, apps, pd
  HB.refresh()
  errs("prices' age")
end
errs("the end")
-- 12/21: farm routes have the game's herb or vein picture, then the skill, in columns
do
  local p = CreateFrame("Frame")
  local L = MarginHub.rows(MarginHub.panel(p, 0, 0, 500, 200, "x"), { n = 3, valueW = 90 })
  local herb, ore = { 1, 0, 1, 0, 1 }, { 2, 0, 1, 0, 1 }
  L.set({ { name = "Ashenvale", mark = herb, sub = "90+" }, { name = "Eastern Plaguelands", mark = ore, sub = "285+" }, { name = "Plain", sub = "skill 5+" } })
  local a, b, c = L.rows[1], L.rows[2], L.rows[3]
  check("route rows: the name alone, skill beside its picture", a.name.text == "Ashenvale" and a.tag.text == "90+" and b.tag.text == "285+", a.name.text)
  check("route rows: every picture at the same place", L.markCol and L.markCol > 9, L.markCol)
  check("the measuring text is left empty", (L.ruler:GetText() or "") == "")
  check("other rows keep theirs beside the name", c.name.text:find("skill 5+", 1, true) and c.mark == false)
  L.set({ { name = "Plain", sub = "skill 5+" } })
  check("a row used again without a picture hides it", not a.mark.shown and not a.tag.shown)
end
-- 12/22: Herbs or Ore, remembered per character; your own spots have Both too
do
  local d = MarginGold.db()
  local had, show = d.nodes, d.gatherShow
  d.gatherShow, d.nodes = nil, { "1411,10.0,10.0,2447,1", "1411,11.0,10.0,2770,1", "1411,12.0,10.0,2770,1", "1411,13.0,10.0,99999991,1" }
  HB.open("routes")
  local all = #MarginRoute.allRanked()
  local herbs = #rowsOf("routes")
  check("routes: herbs to begin with, and only those", picks():find("Herbs*", 1, true) ~= nil and not picks():find("Ore*", 1, true) and herbs > 0 and herbs < all, picks())
  pick("Ore")
  check("Ore: the rest, on the same page", HB.current() == "routes" and picks():find("Ore*", 1, true) ~= nil and #rowsOf("routes") == all - herbs, picks())
  pick("All") pick("Ore")
  check("by way of All it's ore again", HB.current() == "routes" and #rowsOf("routes") == all - herbs)
  HB.open("nodes")
  local rows = rowsOf("nodes")
  check("your own spots keep the pick", HB.pages.nodes.frame.kinds[2].on and #rows == 1 and rows[1].sub:find("2 spots", 1, true), #rows)
  HB.open("here") errs("in this zone, ore only")
  local who = MarginBags.who
  MarginBags.who = function() return "Someone-Else" end
  HB.open("nodes")
  check("another character has its own pick", #rowsOf("nodes") == 3 and HB.pages.nodes.frame.kinds[1].on, #rowsOf("nodes"))
  MarginBags.who = who
  HB.open("nodes")
  local b = HB.pages.nodes.frame.kinds[1]
  b.scripts.OnClick(b)
  check("Both: everything, unknown items too", #rowsOf("nodes") == 3 and next(d.gatherShow) == nil)
  d.nodes, d.gatherShow = had, show
  errs("Herbs / Ore / Both")
end
-- 12/29: buttons beside a page's tabs never run into them ("Buttons aren't flowing properly": Solo farms took the room
-- of Dungeons' time picks). Widths as Inter 12 has them, about 6.4 px a letter (measured on the drawn tabs); the tabs and picks add their own padding.
do
  local function of(key) local o = {} for _, t in ipairs(HB.tabsOf(key)) do o[#o + 1] = t.label end return o end
  local function wide(words, pad) local w = 0 for _, s in ipairs(words) do w = w + math.max(56, #s * 6.4 + (pad or 30) + 6) end return w + 3 * (#words - 1) end
  local fits = { farm = { "All", "Herbs", "Ore", "In this zone", "Dungeons", "Solo" }, crafting = { "Best to make", "Cooldowns", "Requests 12" }, prices = { "Busiest", "Map", "Moved most", "Watching" }, trade = { "All", "Shopping list", "Your bags", "Auctions", "Disenchant" } }
  for key, words in pairs(fits) do
    check(key .. ": its picks fit beside its tabs", wide(of(key)) + 10 + wide(words) <= HB.PW, wide(of(key)) + 10 + wide(words))
  end
  check("Raid supplies: the class's specs fit too, in front of Another class", wide(of("trade")) + 10 + wide({ "Beast Mastery", "Marksmanship", "Survival" }) + 14 + wide({ "Another class" }) <= HB.PW)
end
-- 12/28: how long have you got, on Dungeons
do
  local d, real, lv = MarginGold.db(), MarginPrices.dungeons, UnitLevel
  local h = d.house
  local function row(name, each, mins, levels, sure) return { name, math.floor(each / mins * 60), each, mins, levels, 5, sure or 0, {} } end
  MarginPrices.dungeons = { [h] = { row("Fast Keep", 200000, 32, "58-60", 1), row("Long Spire", 595000, 60, "55-60", 1), row("Tiny Hall", 187000, 28, "55-60"), row("Low Mine", 74000, 35, "17-26"), row("Huge Depths", 6800000, 193, "52-60") } }
  local level = 60
  UnitLevel = function() return level end
  d.dungeonTime = nil
  HB.open("dungeons")
  local p = HB.pages.dungeons.frame
  local half, one, two, any = p.times[1], p.times[2], p.times[3], p.times[4]
  local function names() local o = {} for _, r in ipairs(rowsOf("dungeons")) do o[#o + 1] = tostring(r.name):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "") end return table.concat(o, ",") end
  check("time: Any to begin with, the list as it was", any.on and p.hero.name:GetText():find("Fast Keep", 1, true) ~= nil and names() == "Fast Keep,Long Spire,Tiny Hall,Low Mine,Huge Depths", names())
  local full = #p.L.rows
  local function big() return (p.hero.name:GetText():gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
  one.scripts.OnClick(one)
  check("an hour: what pays the most in it, not per hour", one.on and not any.on and big() == "Long Spire" and d.dungeonTime == 60, big())
  check("an hour: once, from real clears", p.hero.line:GetText():find("One clear, 60 min", 1, true) == 1, p.hero.line:GetText())
  check("an hour: twice beats once, and what doesn't fit isn't there", names() == "Long Spire,Tiny Hall,Fast Keep", names())
  check("an hour: how often and how long", rowsOf("dungeons")[2].mid:find("2 clears", 1, true) and rowsOf("dungeons")[2].mid:find("56 min", 1, true) ~= nil, rowsOf("dungeons")[2].mid)
  check("the list is inside its panel", 32 + #p.L.rows * HB.TALL <= HB.PH - p.top, #p.L.rows)
  half.scripts.OnClick(half)
  check("half an hour: the only one that fits, an estimate says about", big() == "Tiny Hall" and p.hero.line:GetText():find("about 28 min", 1, true) ~= nil, p.hero.line:GetText())
  check("half an hour: what's worth a few minutes more, and no other", names() == "Tiny Hall,With a few minutes more:,Fast Keep" and rowsOf("dungeons")[3].mid:find("needs 32 min", 1, true) ~= nil, names())
  do   -- one more that fits: then the line stands between them
    local short = row("Short Hall", 20000, 20, "55-60")
    table.insert(MarginPrices.dungeons[h], short) HB.refresh()
    check("half an hour: what fits, then what needs a little longer, told apart", names() == "Tiny Hall,Short Hall,With a few minutes more:,Fast Keep", names())
    table.remove(MarginPrices.dungeons[h]) HB.refresh()
  end
  two.scripts.OnClick(two)
  check("two hours: three clears", big() == "Long Spire" and rowsOf("dungeons")[2].mid:find("4 clears", 1, true) ~= nil and names() == "Long Spire,Tiny Hall,Fast Keep", names())
  p.hero.go.scripts.OnClick(p.hero.go)
  check("its button opens the dungeon", HB.current() == "dungeon")
  HB.open("home") HB.open("dungeons")
  check("the pick is remembered", two.on and big() == "Long Spire")
  level = 20
  half.scripts.OnClick(half)
  check("level 20, half an hour: only its own dungeons, close by", names() == "Low Mine" and p.box.label:GetText():find("CLOSE", 1, true) ~= nil and #p.L.rows == full, names())
  level = 54
  one.scripts.OnClick(one)
  check("two levels short is close enough, as on the site", big() == "Long Spire" and names() == "Long Spire,Tiny Hall", names())
  level = 10 HB.refresh()
  check("no dungeon for the level: all of them, and it says so", #rowsOf("dungeons") == 5 and p.box.label:GetText():find("NOTHING AT YOUR LEVEL", 1, true) ~= nil, p.box.label:GetText())
  level = 60
  MarginPrices.dungeons = { [h] = { row("Long Spire", 595000, 60, "55-60", 1) } } HB.refresh()
  check("one that fits and nothing else", big() == "Long Spire" and names() == "Long Spire", names())
  MarginPrices.dungeons = { [h] = {} } HB.refresh()
  check("no values: no picks, and the top says what the page is for", big() == "Dungeons" and not p.hero.go:IsShown() and not one:IsShown() and #rowsOf("dungeons") == 0, big())
  MarginPrices.dungeons = real HB.refresh()
  any.scripts.OnClick(any)
  check("Any again: nothing kept", d.dungeonTime == nil and #p.L.rows == full)
  UnitLevel = lv
  errs("how long have you got")
end
-- 12/28: the next route your skill opens
do
  local ranked, skill, d = MarginRoute.allRanked, MarginLoop.skill, MarginGold.db()
  local show = d.gatherShow
  d.gatherShow = nil
  local function R(id, prof, sk, est) return { route = { id = id, zone = "Zone " .. id, prof = prof, skill = sk, map = 1411 }, est = est } end
  local list = { R("a", "Herbalism", 230, 400), R("b", "Herbalism", 300, 350), R("e", "Mining", 65, 300), R("c", "Herbalism", 195, 200), R("d", "Herbalism", 210, 90), R("f", "Mining", 1, 50) }
  MarginRoute.allRanked = function() return list end
  local herb, mine
  MarginLoop.skill = function(prof) if prof == "Herbalism" then return herb end return mine end
  HB.open("routes") HB.refresh(true)
  local p = HB.pages.routes.frame
  local full = #p.L.rows
  local function zones() local o = {} for _, r in ipairs(rowsOf("routes")) do o[#o + 1] = r.name:match("Zone (%a)") end return table.concat(o) end
  check("routes: without herbalism or mining, every herb route", not p.next:IsShown() and zones() == "abcd", zones())
  herb = 205 HB.refresh()
  check("routes: what the skill can farm", zones() == "c", zones())
  check("routes: next up is the first that pays better, not the first that opens", p.next:IsShown() and p.next.name:GetText():find("Zone a", 1, true) ~= nil and p.next.sub:GetText():find("25 points to go", 1, true) ~= nil, p.next.name:GetText())
  check("routes: the list ends inside its panel", 32 + #p.L.rows * HB.ROW <= HB.PH - p.top - 80 - HB.GAP and #p.L.rows < full, #p.L.rows)
  local went, open = nil, HB.open
  HB.open = function(k, a) went = k .. ":" .. tostring(a) end
  p.next.scripts.OnClick(p.next)
  HB.open = open
  check("routes: a click opens it", went == "route:a", went)
  mine = 64 HB.refresh()
  check("routes: ore doesn't get into the herbs", p.next.name:GetText():find("Zone a", 1, true) ~= nil and zones() == "c", zones())
  pick("Ore")
  check("Ore: what your mining can do, and the next vein", p.next:IsShown() and p.next.name:GetText():find("Zone e", 1, true) ~= nil and p.next.sub:GetText():find("1 point to go", 1, true) ~= nil and zones() == "f", zones())
  herb = nil d.gatherShow = nil HB.refresh()
  check("a miner who isn't a herbalist opens on ore", zones() == "f" and picks():find("Ore*", 1, true) ~= nil, picks())
  herb, mine = 300, nil HB.open("routes") HB.refresh()
  check("routes: nothing better to come: no line", not p.next:IsShown() and zones() == "abcd" and #p.L.rows == full, zones())
  herb = 1 HB.refresh()
  check("routes: a new herbalist: the next one, and every herb route under it", p.next:IsShown() and p.next.name:GetText():find("Zone c", 1, true) ~= nil and #zones() == 4, zones())
  MarginRoute.allRanked, MarginLoop.skill, d.gatherShow = ranked, skill, show
  HB.refresh(true)
  errs("next up")
end
-- 12/22: Ignore alts/bank on the Shopping list page
do
  local d = MarginGold.db()
  local me = (UnitName and UnitName("player") or "?") .. "-" .. (GetRealmName and GetRealmName() or "")
  local inv, list, alts = d.inv, d.shop, d.shopAlts
  local had = MarginShop.list()
  if had then MarginShop.clear() end
  d.shopAlts, d.altCounts = nil, nil
  d.inv = { [me] = { bags = {}, bank = { [2589] = 5 } } }
  MarginShop.addTable({ make = {}, buy = { { 2589, 6 } } })
  HB.open("list")
  local p = HB.pages.list.frame
  local before = MarginShop.missing(2589)
  check("shopping list: the tick box shows, unticked", p.bags.shown and p.bags.on == false)
  p.bags.scripts.OnClick(p.bags)
  check("ticked: what's in the bank no longer counts", d.shopAlts == false and MarginShop.missing(2589) == before + 5 and p.bags.on == true, MarginShop.missing(2589))
  p.bags.scripts.OnClick(p.bags)
  check("unticked: it counts again, same as the setting", d.shopAlts == nil and MarginShop.missing(2589) == before)
  d.altCounts = false HB.refresh()
  check("counts off in Settings: no tick box", not p.bags.shown)
  d.altCounts, d.inv, d.shopAlts = nil, inv, alts
end

-- ---- the scan has the last word on Home too, and two versions of the same gloves are two flips (12/29/2026)
do
  local P, DB = MarginPrices, MarginScannerDB
  local best, time0, deals, h = P.best, P.time, DB.deals, d.house
  d.house = "1:113"
  P.time = NOW - 3600
  local shadow = { "Shadow Potion", 198659, 32, 1, 2447, 7000, 10300, 900, 73, 516000 }
  P.best = { ["1:113"] = { flip = shadow, flips = { shadow } } }
  DB.deals = { ["1:113"] = {} }
  for i = 1, 8 do DB.deals["1:113"][i] = { t = NOW - 60, p = "" } end
  HB.open("home") HB.refresh()
  local c = HB.pages.home.frame.cards[2]
  check("bought up since: Home doesn't offer it either", c.plain == "-" and (c.sub:GetText() or ""):find("no good flip", 1, true) ~= nil, tostring(c.plain))
  local gear = C_Item.GetItemInfoInstant
  C_Item.GetItemInfoInstant = function(id) return id, "", "", "", 1, id == 10214 and 4 or 7 end
  P.best["1:113"].flips = { { "Elegant Gloves of Shadow Wrath", 77452, 36, 2, 10214, 80000, 124975, 8, 2, 160000 }, { "Elegant Gloves of the Monkey", 6000, 40, 2, 10214, 12000, 20000, 8, 1, 12000 } }
  P.best["1:113"].flip = P.best["1:113"].flips[1]
  HB.open("flips") HB.open("home") HB.refresh()
  c.go()
  check("a click on it opens that version, not the last one of the same item", (HB.pages.flip.frame.h.name:GetText() or ""):find("Shadow Wrath", 1, true) ~= nil, HB.pages.flip.frame.h.name:GetText())
  -- blue gear in several versions: the scan can't say which, so the file's own stays
  local blue = { "Green Lens of Magic", 21190, 41, 3, 10504, 11800, 19856 }
  C_Item.GetItemInfoInstant = function(id) return id, "", "", "", 1, id == 10504 and 4 or 7 end
  DB.deals["1:113"][1].p = "10504:0"
  MarginHouse.rev = MarginHouse.rev + 1
  local n = #(MarginScan.deals("1:113") or { 1 })
  check("...kept as not known, never as a free one", MarginScan.still(10504, 3, 11800, "1:113") == nil and n == 0, n)
  DB.deals["1:113"][1].p = ""
  check("...one that wasn't there at all is gone", MarginScan.still(10504, 3, 11800, "1:113") == "no")
  P.versions = P.versions or {}
  local v = P.versions["1:113"]
  P.versions["1:113"] = "10504:000000"
  check("...an item the file keeps by version: never a guess", MarginScan.still(10504, 3, 11800, "1:113") == nil)
  P.versions["1:113"] = v
  C_Item.GetItemInfoInstant = gear
  P.best, P.time, DB.deals, d.house = best, time0, deals, h
end
-- 12/30/2026: Sold lately stayed empty, because Forever's mail gives a name and every sale was saved by it
do
  local d = MarginGold.db()
  local was, now = d.sales, time()
  d.sales = { (now - 900) .. ",1,H,Peacebloom,5,1600", (now - 600) .. ",1,H,765,1,300", (now - 300) .. ",1,H,Nobody Knows This,1,300", "not a sale" }
  HB.open("auctions") HB.refresh()
  local got = {}
  for i, r in ipairs(HB.pages.auctions.frame.D.data) do got[i] = r.item end
  check("sold lately: by number and by name, newest first; an unknown name is left out", #got == 2 and tostring(got[1]):find("765") ~= nil and tostring(got[2]):find("2447") ~= nil, table.concat(got, " "))
  local C = C_Item.GetItemInfoInstant
  C_Item.GetItemInfoInstant = function(n) if n == "Seen In Your Bags" then return 4321 end end
  check("a name: the game's answer, else the price file, else nothing", MarginItems.idOf("Seen In Your Bags") == 4321 and MarginItems.idOf("Silverleaf") == 765 and MarginItems.idOf("Nope") == nil and MarginItems.idOf(nil) == nil)
  C_Item.GetItemInfoInstant = function() error("no") end
  check("the game's function failing: still the price file", MarginItems.idOf("Silverleaf") == 765)
  C_Item.GetItemInfoInstant = C
  d.sales = was
  errs("sold lately")
end
done()
