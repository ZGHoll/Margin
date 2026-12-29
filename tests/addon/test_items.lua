-- 1.9: price moves (tooltip line, Moving today), the item search's price card, Start here, and the lists that open
-- inside the home window (all price moves, best dungeons with their loading screens, every farm route).
dofile((arg[0]:match("^(.*)/") or ".") .. "/setup.lua")
local IT = MarginItems
MarginScannerDB.gold.house = "1:113"
MarginPrices.houses[2] = { key = "1:114", name = "Horde \194\183 RP", ruleset = "busy" }
MarginPrices.moves = { ["1:113"] = "13468:189800:101000,2770:20:24" }
MarginPrices.hist = { ["1:113"] = "13468:40:64:213:2:94000:150000/151000/0/150000/152000/151000/150000/153000/189800/101000;2770::5:9:::20/20" }
MarginPrices.names = "13468^2^Black Lotus|2770^1^Copper Ore|8846^1^Gromsblood"
MarginPrices.normal["1:113"] = MarginPrices.normal["1:113"] .. ",13468:163200"
MarginPrices.dungeons = { ["1:113"] = {
  { "Blackrock Spire: Lower", 1010000, 360000, 22, "55-60", 5, 1, { { "Briarwood Reed", 140000 }, { "Black Lotus", 101000 } } },
  { "Scholomance", 740000, 270000, 34, "58-60", 5, 0, {} } } }
IT.reset()

-- ---- moves
local by, order = IT.moves()
check("moves read, biggest first as in the file", order[1] == 13468 and by[13468][1] == 189800 and by[13468][2] == 101000)
check("pct: a plain hyphen, rounded", IT.pct(189800, 101000) == "-47%", IT.pct(189800, 101000))
check("pct up", IT.pct(20, 24) == "+20%", IT.pct(20, 24))
check("no move: nothing", IT.move(14047) == nil)
-- through the real tooltip hook, with Shift
local added = {}
local tip = { GetItem = function() return "Black Lotus", "|cff1eff00|Hitem:13468::|h[Black Lotus]|h|r" end,
  AddDoubleLine = function(_, a, b) added[#added + 1] = a end, AddLine = function(_, a) added[#added + 1] = a end, Show = function() end }
MarginAuction.tooltipLine(tip, true)
check("tooltip: one line without Shift", #added == 1 and added[1]:find("Margin", 1, true), table.concat(added, " / "))
IsShiftKeyDown = function() return true end
added = {}
MarginAuction.tooltipLine(tip, true)
check("tooltip: yesterday's price with Shift", table.concat(added, " / "):find("Yesterday", 1, true), table.concat(added, " / "))
IsShiftKeyDown = function() return false end

-- ---- names and the search
check("names read", #IT.names() == 3 and IT.name(8846) == "Gromsblood")
check("a name the game knows wins", IT.name(2770) == "Copper Ore")
MarginHome.toggle()
local hits = MarginHome.search("gromsb")
check("search finds a priced item you've never seen", hits[1] and hits[1].kind == "Item" and hits[1].name == "Gromsblood", hits[1] and hits[1].name)
hits = MarginHome.search("black lo")
check("search finds Black Lotus", hits[1] and hits[1].name == "Black Lotus")
hits = MarginHome.search("blak lotus")
check("a typo still finds it", hits[1] and hits[1].name == "Black Lotus", hits[1] and hits[1].name)

-- ---- the card
local ahf = AuctionHouseFrame
AuctionHouseFrame = nil
hits = MarginHome.search("black lo")
hits[1].go()
local V = IT.frame()
check("card open", IT.shown() == "item")
check("card: big price is today's", tostring(V.card.big.text):find("10", 1, true), V.card.big.text)
check("card: move and normal", tostring(V.card.vs.text):find("-47% today", 1, true) and tostring(V.card.vs.text):find("38% below its normal price", 1, true), V.card.vs.text)
local facts = {}
for _, r in ipairs(V.card.facts) do facts[#facts + 1] = tostring(r[1].text) .. "=" .. tostring(r[2].text) end
local ft = table.concat(facts, "; ")
check("card: cheapest market by name", ft:find("Cheapest market today=Horde RP|", 1, true), ft)
check("card: listed here / everywhere", ft:find("64 / 213", 1, true), ft)
check("card: sold a day", ft:find("about 40", 1, true), ft)
check("card: 10-day line drawn", V.card.chart.shown and V.card.span.text == "Last 10 days", V.card.span.text)
V.extra.scripts.OnClick(V.extra)
local l = MarginShop.list()
local onList = false
for _, e in ipairs(l and l.buy or {}) do if e[1] == 13468 then onList = e[2] == 1 end end
check("Add to shopping list adds one", onList)
-- an item with no history: usual price, no chart
MarginHome.itemPick(14047, "Runecloth")
check("rough item: no chart", not V.card.chart.shown)
MarginHome.itemPick(2589, "Linen Cloth")
check("fair item: usually", tostring(V.card.where.text):find("Usually this at", 1, true), V.card.where.text)
V.back.scripts.OnClick(V.back)
check("Back closes it", IT.shown() == nil)
AuctionHouseFrame = ahf

-- ---- Moving today on home
local T = MarginHome.tiles()
MarginHome.refresh()
check("Moving today shown", T.moves.shown)
check("Moving today: first row is the biggest", tostring(T.moves.rows[1].name.text):find("Black Lotus", 1, true) and T.moves.rows[1].pct.text == "-47%", T.moves.rows[1].pct.text)
check("Moving today: only the moves", T.moves.rows[3].shown == false and #T.moves.rows == 4)
T.moves.rows[1].scripts.OnClick(T.moves.rows[1])
check("a row opens the item", IT.shown() == "item")
T.moves.all.scripts.OnClick(T.moves.all)
check("All price moves", IT.shown() == "moves" and V.rows[2].shown and not V.rows[3].shown)
MarginScannerDB.gold.homeMoves = false
MarginHome.layout()
check("Moving today can be turned off", not T.moves.shown)
MarginScannerDB.gold.homeMoves = nil
MarginPrices.moves = {}
IT.reset()
MarginHome.layout()
check("no moves: says so", tostring(T.moves.empty.text):find("Nothing moved", 1, true) and not T.moves.all.shown)

-- ---- Start here
MarginScannerDB.gold.startDone = nil
MarginHome.layout()
check("Start here shows until Got it", T.start.shown)
local startY = T.best.point and T.best.point[3]
T.start.chips[2].scripts.OnClick(T.start.chips[2])
local applied
local was = MarginSettings.applyDoing
MarginSettings.applyDoing = function(p) applied = p end
T.start.got.scripts.OnClick(T.start.got)
MarginSettings.applyDoing = was
check("Got it applies the picks", applied and applied.craft == true)
-- a small screen: the last row of sections waits while Start here shows
check("Got it hides it for good", not T.start.shown and MarginScannerDB.gold.startDone == true)
check("today's best moves up", T.best.point[3] > startY, tostring(T.best.point[3]) .. " vs " .. tostring(startY))
MarginScannerDB.gold.startDone = nil
applied = nil
MarginSettings.applyDoing = function(p) applied = p end
T.start.chips[2].scripts.OnClick(T.start.chips[2])   -- untick Craft again: nothing picked
MarginHome.layout()
T.start.got.scripts.OnClick(T.start.got)
MarginSettings.applyDoing = was
check("nothing picked changes nothing", applied == nil)

-- ---- dungeons and routes
T.runs.best.scripts.OnClick(T.runs.best)
check("best dungeons list", IT.shown() == "dungeons" and tostring(V.rows[1].name.text):find("Blackrock Spire: Lower", 1, true), V.rows[1].name.text)
check("dungeon row: per hour", tostring(V.rows[1].value.text):find("/hr", 1, true))
GetFileIDFromPath = function(p) return p:find("LoadScreenBlackrockSpire", 1, true) and 123 or nil end
IT.reset()
check("art: the loading screen when the game has it", IT.art("Blackrock Spire: Upper") == "Interface\\Glues\\LoadingScreens\\LoadScreenBlackrockSpire")
check("art: none when the game hasn't", IT.art("Scholomance") == nil)
local was = GetFileIDFromPath
GetFileIDFromPath = function(p) return p:find("LoadScreenStockade$") and 9 or nil end
check("art: The Stockade by either name", IT.art("The Stockade") ~= nil and IT.art("The Stockade") == IT.art("Stormwind Stockade"), IT.art("Stormwind Stockade"))
-- the loading screens the game really has (its own file names, looked up 12/28/2026: "Strathome" is spelled like that)
local FILES = {}
for n in ("BlackfathomDeeps BlackrockDepths BlackrockSpire Deadmines DireMaul Gnomeregan Maraudon RagefireChasm RazorfenDowns "
  .. "RazorfenKraul Monastery Scholomance ShadowfangKeep StormwindStockade Strathome SunkenTemple Uldaman WailingCaverns ZulFarrak"):gmatch("%S+") do
  FILES[("Interface\\Glues\\LoadingScreens\\LoadScreen" .. n):lower()] = 1
end
GetFileIDFromPath = function(p) return FILES[p:lower()] end
IT.reset()
local none = {}
for _, n in ipairs({ "Blackfathom Deeps", "Blackrock Depths", "Blackrock Spire: Lower", "The Deadmines", "Deadmines", "Dire Maul: East", "Gnomeregan", "Maraudon",
  "Ragefire Chasm", "Razorfen Downs", "Razorfen Kraul", "Scarlet Monastery: Cathedral", "Scholomance", "Shadowfang Keep", "The Stockade",
  "Stratholme: Live", "Stratholme: Undead", "Sunken Temple", "Uldaman", "Wailing Caverns", "Zul'Farrak" }) do
  if not IT.art(n) then none[#none + 1] = n end
end
check("art: every dungeon has its picture", #none == 0, table.concat(none, ", "))
none = {}
for _, n in ipairs({ "Blackmaw Hold", "The Shaper's Terrace", "The Drowned City", "Krol'dok Stronghold", "Alcaz Prison", "The Hall of Thanes", "Excavation Site: Wetlands" }) do
  if type(IT.art(n)) ~= "number" then none[#none + 1] = n end
end
check("art: Forever's own dungeons too, by number", #none == 0, table.concat(none, ", "))
-- the part that's shown: only painting (never the logo, the frame or a border), and never stretched
do
  local t = { SetTexCoord = function(s, a, b, c, d) s.u = { a, b, c, d } end }
  local bad = {}
  for _, n in ipairs({ "Scholomance", "Blackmaw Hold" }) do
    local art = IT.art(n)
    local kind, top, bottom = 4 / 3, 0.23, 0.80
    if n == "Blackmaw Hold" then kind, top, bottom = 16 / 9, 0.16, 0.84 end
    for _, c in ipairs({ { 400 / 104, 0.9, 0.395 }, { 152.5 / 92, 0.8, 0.485 }, { 2, 0.8, 0.485 }, { 1, 1, 0.1 } }) do
      IT.artCrop(t, art, c[1], c[2], c[3])
      local u = t.u
      local shape = (u[2] - u[1]) * kind / (u[4] - u[3])
      if u[3] < top or u[4] > bottom or u[1] < 0 or u[2] > 1 or math.abs(shape - c[1]) > 0.01 then bad[#bad + 1] = n .. " " .. table.concat(u, " ") end
    end
  end
  check("art: only the painting, in its own shape", #bad == 0, table.concat(bad, "; "))
end
GetFileIDFromPath = was
IT.reset()
IT.showDungeons()
check("row art shown", V.rows[1].art.shown and not V.rows[2].art.shown)
V.rows[1].scripts.OnClick(V.rows[1])
check("opening a dungeon shows its drops", V.open.shown and tostring(V.open.lines[2].text):find("Briarwood Reed", 1, true), V.open.lines[2].text)
check("rows under it make way", not V.rows[2].shown)
-- a fair item's card says so
MarginHome.itemPick(2589, "Linen Cloth")
IT.showDungeons()
V.rows[1].scripts.OnClick(V.rows[1])
V.rows[1].scripts.OnClick(V.rows[1])
check("a second click closes it", not V.open.shown and V.rows[2].shown)
-- Today's best: the DUNGEON column opens the list too
MarginItems.close()
T.best.dungeonHit.scripts.OnClick(T.best.dungeonHit)
check("Today's best dungeon opens the list", IT.shown() == "dungeons")
-- route rows carry the zone's own map (middle row of tiles)
C_Map.GetMapArtLayers = function() return { { tileWidth = 256, tileHeight = 256, layerWidth = 1002, layerHeight = 668 } } end
C_Map.GetMapArtLayerTextures = function() local t = {} for i = 1, 12 do t[i] = 1000 + i end return t end
IT.reset()
local band = IT.zoneTiles(1411)
check("zone map: the middle row's 4 tiles", band and #band == 4 and band[1] == 1005 and band[4] == 1008, band and table.concat(band, ","))
-- ---- pictures and icons on Today's best (12/21/2026)
do
  local B = T.best
  local house = MarginScannerDB.gold.house
  local was, wasRoutes, wasIcon = MarginPrices.best, MarginRoutes, C_Item.GetItemIconByID
  C_Item.GetItemIconByID = function(id) return 900000 + id end
  local block = IT.zoneBlock(1411)
  check("zone block: the middle 2 x 1 of a 4 x 3 map", block and block.cols == 2 and block.rows == 1 and table.concat(block.files, ",") == "1006,1007", block and table.concat(block.files, ","))
  MarginRoutes = { { id = "t-h", map = 1411, zone = "Durotar", prof = "Herbalism", skill = 1, mins = 5, pts = {} } }
  local function show(b) MarginPrices.best = { [house] = b } MarginHome.refresh() end
  show({ craft = { "Linen Bag", 100, "Tailoring", 45, 1, 4238 }, flip = { "Copper Ore", 100, 40, 1 },
    dungeon = { "Blackrock Spire: Lower", 1000, 5, "55-60" }, route = { "t-h", "Durotar", "Herbalism", 500, 1 } })
  local c, f, d, r = B.cols[1], B.cols[2], B.cols[3], B.cols[4]
  check("craft: its icon, by id", c.icon.shown and c.artKey == "icon904238", tostring(c.artKey))
  check("flip without an id: its icon, by name", f.icon.shown and f.artKey == "icon902770", tostring(f.artKey))
  check("craft and flip: the icon fades, no painting", not c.art.shown and c.shade.shown and f.shade.shown and c.shade:GetWidth() == c.artH + 1, c.shade:GetWidth())
  check("dungeon and route: the fade runs the whole card", d.shade:GetWidth() == d.artW and r.shade:GetWidth() == r.artW)
  check("dungeon: its loading screen, no icon", d.art.shown and d.shade.shown and not d.icon.shown)
  check("route: its zone's map", #r.tiles == 2 and r.tiles[1].shown and r.tiles[2].shown and r.shade.shown and not r.art.shown)
  check("two tiles side by side across the card", r.tiles[2].point[4] == r.artW / 2 and r.tiles[1].point[4] == 0, tostring(r.tiles[2].point[4]))
  -- a dungeon and zone without a picture, and an item nobody knows: plain cards, nothing left over
  show({ craft = { "Nothing Known", 100, "Tailoring", 45, 1, 0 }, dungeon = { "Scholomance", 1000, 5, "" }, route = { "gone", "Durotar", "Mining", 500, 0 } })
  check("unknown item: no icon, no fade", not c.icon.shown and not c.shade.shown)
  check("no flip: no icon, no fade", not f.icon.shown and not f.shade.shown)
  check("no loading screen: a plain card", not d.art.shown and not d.shade.shown)
  check("no route in this copy: no map left behind", not r.tiles[1].shown and not r.shade.shown)
  check("an \"of the\" name finds the plain item", IT.iconFor(nil, "Copper Ore of the Bear") == 902770)
  check("no name, no icon", IT.iconFor(nil, nil) == nil and IT.iconFor(0, "") == nil)
  local text = MarginPrices.names
  MarginPrices.names = nil
  check("no names in the file: no icon, no error", IT.iconFor(nil, "Linen Cloth") == nil)
  MarginPrices.names = "77^1^First|2589^1^Linen Cloth"
  check("the last name in the list is found", IT.iconFor(nil, "Linen Cloth") == 902589 and IT.iconFor(nil, "First") == 900077)
  MarginPrices.names = text
  MarginPrices.best, MarginRoutes, C_Item.GetItemIconByID = was, wasRoutes, wasIcon
  MarginHome.refresh()
end
T.routes.all.scripts.OnClick(T.routes.all)
check("route row shows its zone's map", rawget(V.rows[1], "tiles") and #V.rows[1].tiles == 4 and V.rows[1].tiles[1].shown)
check("All zones lists routes in the window", IT.shown() == "routes" and V.rows[1].shown)
-- /margin art
IT.artShow()
check("/margin art shows the loading screens", MarginToolsArt and MarginToolsArt.shown and tostring(MarginToolsArt.cap.text):find("Blackrock Spire", 1, true))
IT.artNext()
check("then closes after the last", not MarginToolsArt.shown)
-- a short screen: the last row of sections waits (never taller than the screen)
MarginScannerDB.gold.startDone = nil
UIParent.GetHeight = function() return 768 end
MarginHome.layout()
check("short screen: a row of sections waits", not T.cds.shown and not T.auctions.shown and T.start.shown, tostring(T.cds.shown))
MarginScannerDB.gold.startDone = true
MarginHome.layout()
check("1080p default UI (768 high) after Got it: every section fits", T.cds.shown and T.auctions.shown)
UIParent.GetHeight = function() return 140 end
-- ---- search results: items in their rarity colour (12/19/2026), everything else as it was
MarginPrices.names = "13867^2^Runecloth Shoulders|14047^1^Runecloth|12640^4^Lionheart Helm"
IT.reset()
MarginHome.freshSearch()
local home = MarginToolsHome
local function typed(q)
  home.search:SetText(q)
  home.search.scripts.OnTextChanged(home.search)
  return home.results.rows, home.results.hits
end
local function colourOf(q, name)
  local rows, hits = typed(q)
  for i, x in ipairs(hits) do if x.name == name then return tostring(rows[i].name.text), x.kind end end
  return "missing"
end
check("a green item is green", colourOf("runecloth sh", "Runecloth Shoulders"):find("|cff1eff00Runecloth Shoulders", 1, true) == 1, colourOf("runecloth sh", "Runecloth Shoulders"))
check("a white one is white", colourOf("runecloth", "Runecloth"):find("|cffffffffRunecloth|r", 1, true) == 1, colourOf("runecloth", "Runecloth"))
check("an epic is purple", colourOf("lionheart", "Lionheart Helm"):find("|cffa335ee", 1, true) == 1)
local text, kind = colourOf("runeclith sholders", "Runecloth Shoulders")
check("a typo's match is coloured too", kind == "Did you mean" and text:find("|cff1eff00", 1, true) == 1, text)
local rows = typed("runecloth sh")
check("an item has its icon, and its name starts after it", rows[1].icon.shown and rows[1].name.point[2] == 27, rows[1].name.point[2])
rows = typed("gold ledger")
check("no items: no icons, names at the edge", not rows[1].icon.shown and rows[1].name.point[2] == 6, rows[1].name.point[2])
check("a window has no rarity", colourOf("ledger", "Gold ledger"):find("^Gold ledger") ~= nil, colourOf("ledger", "Gold ledger"))
-- a price file from before 12/21/2026: its markets get their ruleset names
MarginPrices.houses = { { key = "1:113", name = "Horde \194\183 Gold Market" }, { key = "1:124", name = "Horde \194\183 Iron Market" }, { key = "1:9", name = "Horde \194\183 House 9" }, { key = "1:123", name = "Alliance \194\183 RP PvP Market" } }
MarginGold.renameMarkets() MarginGold.renameMarkets()
check("old market names become rulesets", MarginPrices.houses[1].name == "Horde \194\183 PvP" and MarginPrices.houses[2].name == "Horde \194\183 RP PvP" and MarginPrices.houses[3].name == "Horde \194\183 House 9" and MarginPrices.houses[4].name == "Alliance \194\183 RP PvP", MarginPrices.houses[2].name)

-- ---- today's price first in the tooltip (12/28/2026)
MarginScannerDB.gold.house = "1:7"
MarginPrices.normal["1:7"] = "765:900,2770:20f,10620:1638,14047:500"
MarginPrices.now = { ["1:7"] = ",24,1455,502," }
local clock = 1798507206
local gst, tm = GetServerTime, time
GetServerTime = function() return clock end
MarginPrices.time = clock - 40 * 60
local MA = MarginAuction
check("now: read in the normal prices' order, a gap is no price", MA.now(765) == nil and MA.now(2770) == 24 and MA.now(10620) == 1455 and MA.now(14047) == 502)
check("now: another house has its own", MA.now(10620, "1:8") == nil)
local function lines(id)
  local out = {}
  local t = { GetItem = function() return "x", "|Hitem:" .. id .. "::|h" end, Show = function() end,
    AddDoubleLine = function(_, a, b) out[#out + 1] = a .. " / " .. b end, AddLine = function(_, a) out[#out + 1] = a end }
  MA.tooltipLine(t, true)
  return out
end
local function plain(t) return (table.concat(t, " || "):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", "")) end
local l = plain(lines(10620))
check("tooltip: one line, the price and how it compares", l == "Margin / 14 55 \194\183 11% under usual", l)
l = plain(lines(2770))
check("tooltip: over usual", l == "Margin / 24 \194\183 20% over usual", l)
l = plain(lines(14047))
check("tooltip: a hair apart is the usual price", l:find("the usual price", 1, true), l)
l = plain(lines(765))
check("tooltip: none listed right now", l == "Margin / 9 usually \194\183 none listed now", l)
IsShiftKeyDown = function() return true end
l = plain(lines(10620))
check("with Shift: the usual price, when and where", l:find("Usually / 16 38", 1, true) and l:find("Checked / 40 min ago at", 1, true) and not l:find("Fair", 1, true), l)
l = plain(lines(2770))
check("with Shift: Fair says why", l:find("Fair", 1, true), l)
IsShiftKeyDown = function() return false end
MarginPrices.time = clock - 26 * 3600
l = plain(lines(10620))
check("tooltip: an old price says how old", l == "Margin / 14 55 \194\183 11% under usual \194\183 1 day ago", l)
l = plain(lines(765))
check("tooltip: old prices don't claim none are listed now", l == "Margin / 9 usually", l)
MarginPrices.time = clock + 90
check("a clock behind the file", MA.ago(MarginPrices.time) == "just now")
MarginPrices.time = nil
l = plain(lines(10620))
check("a file without a time: no age", l == "Margin / 14 55 \194\183 11% under usual", l)
-- disenchanting: one line of its own, or named under a price
local DE = MarginDisenchant
local realValue = DE.value
DE.value = function() return 4210, { { 16204, 1, 1, 2 } }, 200, 3140 end
local function de(priced)
  local out = {}
  DE.addLines({ AddDoubleLine = function(_, a, b) out[#out + 1] = a .. " / " .. b end, AddLine = function(_, a) out[#out + 1] = a end, Show = function() end }, "|Hitem:1::|h", true, priced)
  return plain(out)
end
check("disenchant: one short line", de(false) == "Margin / disenchant 42 10", de(false))
check("disenchant under a price", de(true) == "Disenchant / 42 10", de(true))
DE.value = realValue
check("the item page shows the tooltip's number", IT.today(10620) == 1455, IT.today(10620))
-- the price lists are read in pieces before the first tooltip, and mean the same as read in one go
do
  local ids, want = {}, 0
  for i = 1, 3000 do ids[i] = i .. ":" .. (i * 10) .. (i % 7 == 0 and "f" or "") end
  MarginPrices.normal["1:9"] = table.concat(ids, ",")
  MarginPrices.now["1:9"] = (("5,"):rep(3000))
  local house, clockMs = MarginScannerDB.gold.house, 0
  local stop = debugprofilestop
  debugprofilestop = function() clockMs = clockMs + 0.5 return clockMs end
  MarginScannerDB.gold.house = "1:9"
  MA.warm()
  local frames = 0
  while MarginUI.quietFrame:IsShown() and frames < 500 do frames = frames + 1 MarginUI.quietFrame.scripts.OnUpdate(MarginUI.quietFrame, 0.02) if frames == 3 then want = MA.normal(2999) end end
  check("the lists load over many frames", frames > 10 and frames < 500, frames)
  check("a tooltip in the middle of it is right too", want == 29990, want)
  check("all of it is there", MA.normal(3000) == 30000 and select(2, MA.normal(7)) == "fair" and select(2, MA.normal(8)) == "solid" and MA.now(3000) == 5)
  debugprofilestop = stop
  MarginScannerDB.gold.house = house
end
GetServerTime = gst
done()
