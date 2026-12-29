-- Prices straight from the auction house (12/28/2026): the full scan, an item's own search, the small updates, and that
-- the newest price wins in the tooltip, whatever house you're at.
dofile((arg[0]:match("^(.*)/") or ".") .. "/setup.lua")
local SC, MA, MH, AH = MarginScan, MarginAuction, MarginHouse, C_AuctionHouse
local T, C = 1000, 1798507206
GetTime = function() return T end
GetServerTime = function() return C end
time = function(t) if t then return os.time(t) end return C end
debugprofilestop = nil
MarginScannerDB.gold.house = "1:113"
MarginPrices.houses = { { key = "1:113", name = "Horde \194\183 PvP" }, { key = "1:121", name = "Blackwater \194\183 PvP" } }
-- 300 items: at 1:113 item 1000+i costs 100+i, at 1:121 three times that
local ids, a, b = {}, {}, {}
for i = 1, 300 do ids[i] = (1000 + i) .. ":" .. (100 + i) a[i] = tostring(100 + i) b[i] = tostring(3 * (100 + i)) end
MarginPrices.normal = { ["1:113"] = table.concat(ids, ","), ["1:121"] = table.concat(ids, ",") }
MarginPrices.now = { ["1:113"] = table.concat(a, ",") .. ",", ["1:121"] = table.concat(b, ",") .. "," }
MarginPrices.time = C - 3000

-- ---- the 20% rule, as the price file does it
check("market: a cheap single one doesn't set it", SC.market({ [1] = 1, [50] = 99 }) == 50)
check("market: the cheapest fifth", SC.market({ [10] = 20, [30] = 80 }) == 10)
check("market: part of the list, enough of it", SC.market({ [10] = 5, [20] = 20 }, 100) == 20)
check("market: part of the list, too little", SC.market({ [10] = 5, [20] = 10 }, 100) == nil)
check("market: nothing", SC.market({}) == nil)

-- ---- before a scan: the price file
check("now: the price file's", MA.now(1001) == 101 and select(2, MA.now(1001)) == C - 3000)

-- ---- the full scan
local rows, sent = {}, 0
local function fill(factor)
  rows = {}
  for i = 1, 300 do for k = 1, 6 do rows[#rows + 1] = { 1000 + i, 10, (100 + i) * factor * 10 } end end
  rows[#rows + 1] = { 1001, 1, 0 }          -- only bids
  rows[#rows + 1] = { 5555, 1, 7000 }       -- not in the price file
end
AH.ReplicateItems = function() sent = sent + 1 end
AH.GetNumReplicateItems = function() return #rows end
AH.GetReplicateItemInfo = function(i)
  local r = rows[i + 1]
  return nil, nil, r[2], 1, nil, 1, nil, 1, 0, r[3], 0, nil, nil, nil, nil, 0, r[1], false
end
local said = {}
DEFAULT_CHAT_FRAME.AddMessage = function(_, t) said[#said + 1] = t end
local frames = 0
local function run(max)
  local up = SC.worker.scripts.OnUpdate
  frames = 0
  while SC.state() and frames < (max or 5000) do frames = frames + 1 T = T + 0.02 up(SC.worker, 0.02) end
end
AuctionHouseFrame:Hide()
check("closed: no scan", SC.start() == false and sent == 0 and said[#said]:find("open the auction house", 1, true), said[#said])
AuctionHouseFrame:Show()
fireAll("AUCTION_HOUSE_SHOW")
fill(1.1)
check("scan asks once", SC.start() == true and sent == 1 and SC.state() == "asking")
check("a second click does nothing", SC.start() == false and sent == 1)
run(5)
check("waits for the game's answer", SC.state() == "asking")
fireAll("REPLICATE_ITEM_LIST_UPDATE")
run()
check("done, and says so", SC.state() == nil and said[#said]:find("1,802 listings", 1, true) and said[#said]:find("301 items at Horde PvP", 1, true), said[#said])
check("now: the scan's", MA.now(1001) == 111 and select(2, MA.now(1001)) == C, MA.now(1001))
check("the other house keeps the file's", MA.now(1001, "1:121") == 303)
check("kept for after a reload", MarginScannerDB.scan["1:113"].p:find("1001:111", 1, true) ~= nil and MarginScannerDB.scan["1:113"].t == C)
check("logged for looking into", MarginScannerDB.scanLog[1]:find("done", 1, true) and MarginScannerDB.scanLog[1]:find("1:113", 1, true), MarginScannerDB.scanLog[1])

-- the tooltip
C_Item.GetItemInfoInstant = function(id) return id, nil, nil, nil, nil, id == 6666 and 4 or 7 end
local function lines(id)
  local out = {}
  local t = { GetItem = function() return "x", "|Hitem:" .. id .. "::|h" end, Show = function() end,
    AddDoubleLine = function(_, x, y) out[#out + 1] = x .. " / " .. y end, AddLine = function(_, x) out[#out + 1] = x end }
  MA.tooltipLine(t, true)
  return out
end
C = C + 120
local l = lines(1001)
check("tooltip: the scan's price", #l == 1 and l[1]:find("10% over usual", 1, true), table.concat(l, " || "))
IsShiftKeyDown = function() return true end
l = lines(1001)
check("tooltip with Shift: its age", table.concat(l, " "):find("2 min ago", 1, true), table.concat(l, " || "))
IsShiftKeyDown = function() return false end
l = lines(5555)
check("tooltip: an item without a usual price", #l == 1 and l[1]:find("no usual price yet", 1, true), table.concat(l, " || "))

-- a newer price file takes over
MarginPrices.time = C + 10
check("a newer price file wins", MA.now(1001) == 101)
MarginPrices.time = C - 5000

-- ---- right after: the same list isn't read twice
C = C + 30
T = T + 5
check("a scan just came in: no new one", SC.start() == false and sent == 1 and said[#said]:find("Try again in a minute", 1, true), said[#said])
fireAll("REPLICATE_ITEM_LIST_UPDATE")
check("the game's repeats start nothing", SC.state() == nil)

-- ---- the game answers one full scan in about 15 minutes: that's said at once, not after three minutes of waiting
T, C = T + 400, C + 400
check("too soon: no scan is asked for, and when the next one is", SC.start() == false and SC.state() == nil and sent == 1 and said[#said]:find("next one is in %d+ min") ~= nil, said[#said])
check("a /reload doesn't forget it", (MarginScannerDB.scanAsked or 0) > 0 and SC.again() > 300)
local function later() MarginScannerDB.scanAsked = nil end   -- (as if a quarter of an hour had passed)

-- ---- at the goblins' house: recognised by its prices, your own house untouched
T, C = T + 400, C + 400
fill(3)
later() SC.start() fireAll("REPLICATE_ITEM_LIST_UPDATE") run()
check("another house: told by its prices", said[#said]:find("Blackwater PvP", 1, true), said[#said])
check("your house's prices stay", MA.now(1001) == 111, MA.now(1001))
check("its own are kept", MA.now(1001, "1:121") == 303 and select(2, MA.now(1001, "1:121")) == C)

-- ---- prices that match no house, and a list that can't be read
T, C = T + 400, C + 400
fireAll("AUCTION_HOUSE_CLOSED") fireAll("AUCTION_HOUSE_SHOW")
fill(40)
local before = MarginScannerDB.scan["1:113"].t
later() SC.start() fireAll("REPLICATE_ITEM_LIST_UPDATE") run()
check("no house matches: nothing kept", said[#said]:find("couldn't tell which auction house", 1, true) and MarginScannerDB.scan["1:113"].t == before, said[#said])
T = T + 400
for _, r in ipairs(rows) do r[3] = 0 end
later() SC.start() fireAll("REPLICATE_ITEM_LIST_UPDATE") run()
check("nothing readable: nothing kept", said[#said]:find("broke off", 1, true) and MarginScannerDB.scan["1:113"].t == before, said[#said])

-- ---- the game doesn't answer, or the house closes
T = T + 400
later() SC.start() run(2500)
check("the listings take their time: still waiting after 50 seconds", SC.state() == "asking")
run(20000)
check("no answer: says so and stops", SC.state() == nil and said[#said]:find("didn't answer", 1, true), said[#said])
later() SC.start()
fireAll("AUCTION_HOUSE_CLOSED")
check("closed while waiting: the listings can still come", SC.state() == "asking")
run(20000)
check("...and if they don't, it says to leave it open", SC.state() == nil and said[#said]:find("Leave the auction house open", 1, true), said[#said])
AH.ReplicateItems = function() error("blocked") end
later()
check("refused by the game", SC.start() == false and SC.state() == nil and said[#said]:find("wouldn't start", 1, true), said[#said])
AH.ReplicateItems = function() sent = sent + 1 end

-- ---- a gold seller's listing isn't a price
fireAll("AUCTION_HOUSE_SHOW")
fill(1)
for i = #rows, 1, -1 do if rows[i][1] == 1002 then table.remove(rows, i) end end
rows[#rows + 1] = { 1002, 1, 500000 }
later() SC.start() fireAll("REPLICATE_ITEM_LIST_UPDATE") run()
check("one listing at thousands of times its price is left out", MA.now(1002) == nil and MA.now(1003) == 103, MA.now(1002))

-- ---- another addon's scan is read too, quietly
T, C = T + 400, C + 400
fill(1.05)
local n, asked = #said, sent
fireAll("REPLICATE_ITEM_LIST_UPDATE")
check("another addon's scan: read", SC.state() == "reading" or SC.state() == "asking")
run()
check("...without a word or a request", #said == n and sent == asked and MA.now(1001) == 106, MA.now(1001))

-- ---- an item's own search
C = C + 60
LISTINGS[1010] = { { auctionID = 1, unitPrice = 90, quantity = 5 }, { auctionID = 2, unitPrice = 200, quantity = 95 } }
MH.confirmed = "1:113"
fireAll("COMMODITY_SEARCH_RESULTS_UPDATED", 1010)
check("own search: the exact price", MA.now(1010) == 200 and select(2, MA.now(1010)) == C, MA.now(1010))
LISTINGS[1010] = {}
C = C + 5
fireAll("COMMODITY_SEARCH_RESULTS_UPDATED", 1010)
check("own search: none listed", MA.now(1010) == nil, MA.now(1010))
l = lines(1010)
check("tooltip then: none listed", l[1]:find("usually \194\183 none listed now", 1, true), table.concat(l, " || "))
AH.HasFullCommoditySearchResults = function() return false end
LISTINGS[1011] = { { auctionID = 3, unitPrice = 80, quantity = 10 } }
fireAll("COMMODITY_SEARCH_RESULTS_UPDATED", 1011)
check("part of a list without its total: not used", MA.now(1011) == 117, MA.now(1011))
MH.total[1011] = { 40, C }
fireAll("COMMODITY_SEARCH_RESULTS_UPDATED", 1011)
check("part of a list that reaches the 20%: used", MA.now(1011) == 80, MA.now(1011))
MH.confirmed = nil
LISTINGS[1012] = { { auctionID = 4, unitPrice = 1, quantity = 10 } }
MH.total[1012] = { 10, C }
fireAll("COMMODITY_SEARCH_RESULTS_UPDATED", 1012)
check("a house not recognised: nothing kept", MA.now(1012) == 118, MA.now(1012))

-- ---- small updates
local keys
AH.SearchForItemKeys = function(k) keys = k end
AH.HasFullBrowseResults = function() return true end
local ready = true
AH.IsThrottledMessageSystemReady = function() return ready end
MarginSellQueue.queue = function() return { { id = 1001 }, { id = 1002 } } end
MarginBuyQueue.queue = function() return { { id = 1002 }, { id = 1003 } } end
MarginUndercut.rows = function() return { { id = 1004 } } end
MarginShop.pending, MarginShop.queued = nil, nil
for _, q in ipairs({ MarginSellQueue, MarginBuyQueue, MarginUndercut }) do q.window = function() return nil end end
MH.seenAt, MH.lowest = {}, {}
fireAll("AUCTION_HOUSE_SHOW")
check("just opened: no update", SC.update() == false and keys == nil)
T = T + 60
MH.clicked = T - 3
check("just clicked: no update", SC.update() == false and keys == nil)
MH.clicked = nil
ready = false
check("house busy: no update", SC.update() == false and keys == nil)
ready = true
MarginShop.pending = { id = 1 }
check("mid-purchase: no update", SC.update() == false and keys == nil)
MarginShop.pending = nil
AuctionHouseFrame.BrowseResultsFrame = CreateFrame("Frame")
AuctionHouseFrame.BrowseResultsFrame:Show()
check("the game's own search list is up: no update", SC.update() == false and keys == nil)
AuctionHouseFrame.BrowseResultsFrame:Hide()
MarginScannerDB.gold.liveAH = false
check("switched off: no update", SC.update() == false and keys == nil)
MarginScannerDB.gold.liveAH = nil
check("idle: your items in one search, each once", SC.update() == true and #keys == 4, keys and #keys)
MH.confirmed = "1:113"
C = C + 1
AH.GetBrowseResults = function() return { { itemKey = { itemID = 1001 }, minPrice = 500, totalQuantity = 9 }, { itemKey = { itemID = 1003 }, minPrice = 20, totalQuantity = 9 } } end
fireAll("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
check("the cheaper ones are gone: the price goes up", MA.now(1001) == 500 and select(2, MA.now(1001)) == C, MA.now(1001))
check("one cheap listing doesn't pull it down", MA.now(1003) == 108, MA.now(1003))
check("what didn't come back has none listed", MH.seenAt[1004] == C and MH.lowest[1004] == nil)
keys = nil
T = T + 10
check("not again right away", SC.update() == false and keys == nil)
T, C = T + 60, C + 60
check("again after a while", SC.update() == true)
-- your own search in the game's window: Margin leaves it alone for the rest of the visit
SC.micro.yours = true
keys = nil
T, C = T + 60, C + 60
check("you searched yourself: no update", SC.update() == false and keys == nil)
fireAll("AUCTION_HOUSE_CLOSED")
fireAll("AUCTION_HOUSE_SHOW")
check("the next visit starts over", SC.micro.yours == nil and MH.confirmed == nil)

-- ---- the slim bar
local host = CreateFrame("Frame")
host:Show()
local bar = SC.bar(host)
local plain = function(t) return (tostring(t):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
local function text() bar.scripts.OnUpdate(bar, 1) return plain(bar.text.text) end
MarginPrices.time = C - 40 * 60
MarginScannerDB.scan["1:113"].t = C - 4 * 3600
SC.forget()
SC.last, SC.heardAt = nil, nil later()
check("bar: how old the price file is", text() == "Prices 40 min ago", text())
check("bar: Scan is ready", bar.go.al == 1 or bar.idle == true)
MarginPrices.time = nil
MarginScannerDB.scan = {} SC.forget()
check("bar: a file with only its date", text():find("^Prices from %d%d/%d%d/%d%d%d%d$") ~= nil, text())
MarginPrices.time = C - 40 * 60
fill(1.05)
T, C = T + 400, C + 400
later()
bar.go.scripts.OnClick(bar.go)
check("bar: waiting, with the seconds", text() == "Waiting for the listings 0s", text())
SC.BUDGET = -1
fireAll("REPLICATE_ITEM_LIST_UPDATE")
for _ = 1, 24 do T = T + 0.02 SC.worker.scripts.OnUpdate(SC.worker, 0.02) end
check("bar: how far it is, with its line", text():find("^Scanning %d%d%%$") ~= nil and bar.fill.shown and not bar.idle, text())
run()
check("bar: done, with how many", text() == "Prices just now \194\183 1,802 listings" and not bar.fill.shown, text())
check("bar: not again within a minute", bar.idle == false)
T, C = T + 120, C + 120
check("bar: then its age, and when the next scan is", text() == "Prices 2 min ago \194\183 next scan in 13 min" and bar.idle == false, text())
C = C + 1000 T = T + 1000
check("bar: ready a quarter of an hour after", bar.idle == false and text() == "Prices 18 min ago" and bar.idle == true, text())
MH.confirmed = "1:121"
check("bar: at another house it names it", text():find("^Blackwater PvP 5?4? ?") ~= nil and text():find("ago", 1, true) ~= nil, text())
MH.confirmed = nil
check("the switch in Settings", MarginUI.SETTINGS.liveAH == "boolean")

-- ---- only the time frames have to spare (12/28/2026, Zach: "No stutters, no delays"), on a pretend clock: 0.024 ms a
-- listing (as timed in game), a game that needs 14 ms a frame itself and a screen locked at 60
do
  local F, late, frames, longest = 0, 0, 0, 0
  local realInfo, realNum, realStop = C_AuctionHouse.GetReplicateItemInfo, C_AuctionHouse.GetNumReplicateItems, debugprofilestop
  C_AuctionHouse.GetNumReplicateItems = function() return 20000 end
  C_AuctionHouse.GetReplicateItemInfo = function(i) F = F + 0.024 return "n", 1, 1, 1, true, 1, "", 0, 0, 100, 0, nil, nil, nil, nil, 0, i % 500 + 1, true end
  SC.clock = function() return F end
  SC.BUDGET = 4
  T, C = T + 2000, C + 2000
  MH.clicked = -1e9
  later() SC.start()
  for _ = 1, 200 do T = T + 1 / 60 SC.worker.scripts.OnUpdate(SC.worker, 1 / 60) end
  fireAll("REPLICATE_ITEM_LIST_UPDATE")
  local dt = 1 / 60
  while SC.state() and frames < 5000 do
    local a = F
    SC.worker.scripts.OnUpdate(SC.worker, dt)
    longest = math.max(longest, F - a)
    dt = (14 + F - a > 1000 / 60) and 2 / 60 or 1 / 60
    if dt > 0.02 then late = late + 1 end
    frames, T = frames + 1, T + dt
  end
  check("the scan keeps out of the way: hardly a late frame", SC.state() == nil and late <= 6 and longest < 5, late .. " of " .. frames .. ", " .. longest)
  C_AuctionHouse.GetReplicateItemInfo, C_AuctionHouse.GetNumReplicateItems, SC.clock = realInfo, realNum, nil
end

-- ---- old scans go
MarginScannerDB.scan["1:121"] = { t = C - 90000, p = "" }
fireAll("PLAYER_LOGIN")
check("a day old: thrown away", MarginScannerDB.scan["1:121"] == nil and MarginScannerDB.scan["1:113"] ~= nil)
done()
