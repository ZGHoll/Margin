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

-- ---- what an item goes for, from its cheapest listing
check("guess: not in the price file: the cheapest", SC.guess(50) == 50)
check("guess: the cheaper ones are gone", SC.guess(120, 100, 90) == 120)
check("guess: nobody went lower", SC.guess(95, 100, 90) == 100 and SC.guess(90, 100, 90) == 100)
check("guess: somebody did: part of the way down", SC.guess(45, 100, 90) < 100 and SC.guess(45, 100, 90) > 45, SC.guess(45, 100, 90))
check("guess: a file without the cheapest", SC.guess(85, 100) == 100 and SC.guess(20, 100) < 100)

-- ---- a list with something not priced yet goes before the next page (12/29/2026: the end of a shopping list waited 13 s)
do
  local BQ, SQ, MS, show = MarginBuyQueue, MarginSellQueue, MarginShop, MarginBuyQueue.shouldShow
  MS.addTable({ make = {}, buy = { { 1001, 5 } } })
  BQ.shouldShow = function() return true end
  check("Buy: a list without a price yet", BQ.needsPrice() == true)
  local search, key = AH.SendSearchQuery, AH.MakeItemKey
  AH.SendSearchQuery, AH.MakeItemKey = function() end, function(id) return { itemID = id } end
  T = T + 10 local own = SQ.wantsHouse SQ.wantsHouse = function() return false end
  BQ.prefetch(BQ.queue()) SQ.wantsHouse = own
  check("...asked for: a scan doesn't wait for it any longer", BQ.needsPrice() == false)
  BQ.shouldShow = function() return false end
  check("...nor for a list you aren't looking at", BQ.needsPrice() == false)
  BQ.shouldShow, AH.SendSearchQuery, AH.MakeItemKey = show, search, key
  MS.clear()
end

-- ---- the scan. A pretend auction house: a search is answered a page at a time, by category
local CLASS, RARE = {}, {}   -- item -> its class (nothing: 7), and the gear that's rare
Enum = Enum or {} Enum.AuctionHouseFilter = { RareQuality = 9, EpicQuality = 10, LegendaryQuality = 11 }
C_Item.GetItemInfoInstant = function(id) return id, nil, nil, nil, nil, id == 6666 and 4 or CLASS[id] or 7 end
local rows, sent, list, full, PAGE = {}, {}, {}, true, 100
local waiting, silent, ready = nil, false, true
AH.IsThrottledMessageSystemReady = function() return ready end
AH.HasFullBrowseResults = function() return full end
AH.GetBrowseResults = function() local t = {} for i, r in ipairs(list) do t[i] = r end return t end   -- (a new table each time, as the game does)
AH.SendBrowseQuery = function(q) sent[#sent + 1] = q waiting = { q = q } end
AH.RequestMoreBrowseResults = function() sent[#sent + 1] = "more" if waiting and waiting.at then waiting.more = true end end
AH.SearchForItemKeys = function() end
hooksecurefunc = function(t, name, f) local was = t[name] t[name] = function(...) was(...) f(...) end end
local function fill(factor)
  rows = {}
  for i = 1, 300 do rows[#rows + 1] = { itemKey = { itemID = 1000 + i }, minPrice = math.floor((100 + i) * factor + 0.5), totalQuantity = 60 } end
  rows[#rows + 1] = { itemKey = { itemID = 1001, itemLevel = 5 }, minPrice = 900, totalQuantity = 1 }   -- a second, dearer kind of it
  rows[#rows + 1] = { itemKey = { itemID = 5555 }, minPrice = 7000, totalQuantity = 1 }                 -- not in the price file
  rows[#rows + 1] = { itemKey = { itemID = 1299 }, minPrice = 0, totalQuantity = 1 }                    -- nothing to buy at once
  CLASS = { [1250] = 0, [1251] = 9, [1252] = 2, [1253] = 4, [1254] = 1 }
  RARE = { [1252] = true }
end
local function answer()   -- the game's next page
  local w = waiting
  if silent or not w then return end
  if not w.at then
    w.all, w.at = {}, 0
    local want = {}
    for _, f in ipairs(w.q.itemClassFilters) do want[f.classID] = true end
    local rare = #w.q.filters > 0
    for _, r in ipairs(rows) do if want[CLASS[r.itemKey.itemID] or 7] and (not rare or RARE[r.itemKey.itemID]) then w.all[#w.all + 1] = r end end
    list = {}
  elseif not w.more then return end
  local first, new = w.at == 0, {}
  w.more = nil
  for i = w.at + 1, math.min(#w.all, w.at + PAGE) do new[#new + 1] = w.all[i] list[#list + 1] = w.all[i] end
  w.at = w.at + #new
  full = w.at >= #w.all
  if first then fireAll("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED") else fireAll("AUCTION_HOUSE_BROWSE_RESULTS_ADDED", new) end
end
local said = {}
DEFAULT_CHAT_FRAME.AddMessage = function(_, t) said[#said + 1] = t end
local function frame(n, quiet) for _ = 1, n do if not SC.state() then return end T = T + 0.02 SC.worker.scripts.OnUpdate(SC.worker, 0.02) if not quiet then answer() end end end
local function run() frame(5000) end
MH.clicked = nil
for _, q in ipairs({ MarginSellQueue, MarginBuyQueue, MarginUndercut }) do q.window = function() return nil end q.needsPrice = function() return false end end
AuctionHouseFrame:Hide()
check("closed: no scan", SC.start() == false and #sent == 0 and said[#said]:find("open the auction house", 1, true), said[#said])
AuctionHouseFrame:Show()
fireAll("AUCTION_HOUSE_SHOW")
fill(1.1)
check("scan: starts at once", SC.start() == true and SC.state() == 0)
frame(1, true)
check("trade goods first, everything in them", #sent == 1 and sent[1].searchString == "" and sent[1].itemClassFilters[1].classID == 7, #sent)
frame(20, true)
check("one page at a time", #sent == 1)
check("a second click does nothing", SC.start() == false and #sent == 1)
answer() frame(2, true)
check("then the next page", #sent == 2 and sent[2] == "more", #sent)
check("nothing counts before a category is in", MA.now(1002) == 102, MA.now(1002))
answer() frame(1, true) answer() frame(400, true)
check("a category in: its prices count already", SC.state() and MA.now(1002) == 112, MA.now(1002))
check("...the others not yet", MA.now(1250) == 350, MA.now(1250))
run()
check("done, and says so", SC.state() == nil and said[#said]:find("300 items at Horde PvP", 1, true), said[#said])
check("every category once, page by page", #sent == 3 + 4, #sent)
check("weapons and armor only from rare up", #sent[6].filters == 3 and sent[6].itemClassFilters[2].classID == 4 and #sent[4].filters == 0)
check("a green piece keeps the file's price, not \"none listed\"", MA.now(1253) == 353 and MA.now(1252) == 387, MA.now(1253))
check("now: the scan's", MA.now(1001) == 111 and select(2, MA.now(1001)) == C and MA.now(1250) == 385, MA.now(1001))
check("the cheapest just seen, for Sell", MH.lowest[1001] == 111 and MH.seenAt[1001] == C and MH.total[1001][1] == 61, tostring(MH.seenAt[1001]) .. " " .. C .. " " .. MH.total[1001][1])
check("the other house keeps the file's", MA.now(1001, "1:121") == 303)
check("kept for after a reload", MarginScannerDB.scan["1:113"].p:find("1001:111", 1, true) ~= nil and MarginScannerDB.scan["1:113"].t == C)
do   -- compared with the ten seconds after it
  local l = MarginScannerDB.scanLog
  for _ = 1, 401 do SC.ticker.scripts.OnUpdate(SC.ticker, 0.025) end
  check("the log compares it with the game after it", l[1]:find("| 10s after it: 25 ms, slowest 25 ms, 0 over 50", 1, true) ~= nil and select(2, l[1]:gsub("after it", "")) == 1, l[1])
end
check("logged for looking into", MarginScannerDB.scanLog[1]:find("done: 300 items in 7 pages", 1, true) and MarginScannerDB.scanLog[1]:find("1:113", 1, true), MarginScannerDB.scanLog[1])
check("nothing listed: said so, not the file's price", MA.now(1299) == 439, MA.now(1299))
-- ---- deals: listed well under the usual price, kept for the Flips page
do
  local MP, keep = MarginPrices, { MarginPrices.normal, MarginPrices.now }
  local function low(id) return ("" .. (MarginScannerDB.deals["1:113"][1] or {}).p):match("%f[%d]" .. id .. ":(%d+)") end
  check("deals: a list for each category, empty when there's nothing", type(MarginScannerDB.deals["1:113"][1]) == "table" and MarginScannerDB.deals["1:113"][1].p == "" and MarginScannerDB.deals["1:113"][5].t == C)
  check("deals: none here", #SC.deals("1:113") == 0)
  check("deals: a house never scanned has none, not an empty list", SC.deals("1:121") == nil)
  -- eight goods at 10g: 1 cheap, 2 not cheap enough, 3 bait, 4 the market fell, 5 little history, 6 yours is the cheapest,
  -- 7 too little profit (a 1g thing), 8 cheap gear in two versions
  MA.fileOf(nil) SC.forget(true)
  local n, w = {}, {}
  for i = 1, 8 do n[i] = (2000 + i) .. ":" .. (i == 7 and 5000 or 100000) .. (i == 5 and "f" or "") w[i] = tostring(i == 4 and 50000 or i == 7 and 5000 or 100000) end
  MP.normal = { ["1:909"] = table.concat(n, ",") } MP.now = { ["1:909"] = table.concat(w, ",") .. "," }
  rows = {}
  local at = { 60000, 80000, 20000, 50000, 60000, 60000, 2500, 60000 }
  for i = 1, 8 do rows[i] = { itemKey = { itemID = 2000 + i }, minPrice = at[i], totalQuantity = 3, containsOwnerItem = i == 6 or nil } end
  rows[9] = { itemKey = { itemID = 2008, itemSuffix = 4 }, minPrice = 70000, totalQuantity = 1 }
  CLASS[2008] = 4 RARE[2008] = true
  local was, B = MH.confirmed, MP.best
  MP.best = { ["1:909"] = { flips = { { "Little history, in the file", 20000, 40, 1, 2005, 60000, 100000 } } } }
  MH.confirmed = "1:909"
  T = T + 1000 SC.start() run()
  local d = SC.deals("1:909")
  check("deals: only the real one", #d == 1 and d[1].id == 2001 and d[1].low == 60000 and d[1].usual == 100000, #d .. " " .. tostring(d[1] and d[1].id))
  check("deals: the profit on one, after the cut", d[1] and d[1].gain == 95000 - 60000, d[1] and d[1].gain)
  check("deals: when it was scanned", select(2, SC.deals("1:909")) == C)
  MH.setLow(2001, 99000)
  check("deals: looked at again and not cheap any more: gone", #SC.deals("1:909") == 0)
  MH.setLow(2001, 50000)
  check("deals: ...cheaper still: that price", SC.deals("1:909")[1].low == 50000)
  MH.setLow(2001, nil)
  check("deals: ...bought up: gone", #SC.deals("1:909") == 0)
  MH.setLow(2001, 60000)
  C = C + 4 * 3600
  check("deals: an old scan still counts while the price file is older", #SC.deals("1:909") == 1)
  local made = MP.time
  MP.time = C - 60
  check("deals: ...not once the prices are newer", SC.deals("1:909") == nil)
  C, MP.time = C - 4 * 3600, C - 5 * 3600
  -- one of the price file's: still there, gone, or not looked at since
  check("a flip of the price file: still at that price", SC.still(2005, 1, 60000, "1:909") == "yes")
  check("...gone when it costs more", SC.still(2005, 1, 50000, "1:909") == "no" and SC.still(2999, 1, 50000, "1:909") == "no")
  check("...green gear a scan leaves out: can't tell", SC.still(2008, 2, 1, "1:909") == nil)
  CLASS[2010] = 4
  check("...green gear not in it", SC.still(2010, 2, 60000, "1:909") == nil)
  check("...rare gear not in it: gone", SC.still(2010, 3, 60000, "1:909") == "no")
  MP.time = C + 60
  check("...nor when the file is newer than the scan", SC.still(2005, 1, 60000, "1:909") == nil)
  MP.time = C - 5 * 3600
  MH.setLow(2005, nil)
  check("...bought since", SC.still(2005, 1, 60000, "1:909") == "no")
  MarginScannerDB.deals["1:909"][3].t = 1
  check("...part of the house scanned: not told", SC.still(2999, 1, 50000, "1:909") == nil)
  CLASS[2010], MP.time = nil, made
  MH.confirmed, MP.normal, MP.now, MP.best = was, keep[1], keep[2], B
  MA.fileOf(nil) CLASS[2008], RARE[2008] = nil, nil
end

-- the tooltip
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

-- ---- at the goblins' house: recognised by its prices, your own house untouched
local function visit() T, C = T + 400, C + 400 fireAll("AUCTION_HOUSE_CLOSED") SC.forgetOrder() fireAll("AUCTION_HOUSE_SHOW") sent = {} end
visit()
fill(3)
SC.start() run()
check("another house: told by its prices", said[#said]:find("Blackwater PvP", 1, true), said[#said])
check("your house's prices stay", MA.now(1001) == 111, MA.now(1001))
check("its own are kept", MA.now(1001, "1:121") == 303 and select(2, MA.now(1001, "1:121")) == C)

-- ---- prices that match no house
visit()
fill(40)
local before = MarginScannerDB.scan["1:113"].t
SC.start() run()
check("no house matches: nothing kept", said[#said]:find("couldn't tell which auction house", 1, true) and MarginScannerDB.scan["1:113"].t == before and MA.now(1001) == 111, said[#said])

-- ---- the game doesn't answer, says no, or the house closes
visit() fill(1.1)
silent = true
SC.start() frame(300)
check("no answer: asked again", #sent == 1 and SC.state()) frame(200)
check("...after eight seconds", #sent == 2, #sent)
run()
check("three times, then it stops and says so", SC.state() == nil and #sent == 3 and said[#said]:find("didn't answer", 1, true), said[#said])
silent = false
visit()
SC.start() frame(1, true)
fireAll("AUCTION_HOUSE_BROWSE_FAILURE") frame(1, true)
check("the game says no: asked again", #sent == 2 and SC.state() == 0) run()
check("...and done", said[#said]:find("300 items", 1, true))
visit()
C = C + 60 fill(1.13)
SC.start() frame(1, true) answer() frame(1, true) answer() frame(1, true) answer() frame(400, true)
before = MarginScannerDB.scan["1:113"].t
fireAll("AUCTION_HOUSE_CLOSED")
check("closed halfway: what it had is kept, the rest stays as it was", SC.state() == nil and MA.now(1002) == 115 and MA.now(1250) == 385 and MarginScannerDB.scan["1:113"].t == before, MA.now(1002))
fireAll("AUCTION_HOUSE_SHOW")
local real = AH.SendBrowseQuery
AH.SendBrowseQuery = function() error("blocked") end
SC.start() frame(2)
check("refused by the game", SC.state() == nil and said[#said]:find("wouldn't start", 1, true), said[#said])
AH.SendBrowseQuery = real

-- ---- you come first
visit() fill(1.1)
SC.start() frame(1, true) answer()
MH.clicked = T
frame(100, true)
check("a click: no next page for three seconds", #sent == 1) frame(100, true)
check("...then on", #sent == 2, #sent)
MarginShop.pending = { id = 1, at = T } answer() frame(400, true)
check("a purchase on its way: it waits", #sent == 2) frame(110, true)
check("...ten seconds at most", #sent == 3, #sent) MarginShop.pending = nil sent[3] = nil
ready = false answer() frame(300, true)
check("the house is busy: it waits", #sent == 2) ready = true frame(1, true)
check("...and asks when it's free", #sent == 3)
answer()
local w = CreateFrame("Frame") w:Show() w.button = CreateFrame("Button") w.button.IsMouseOver = function() return true end
local over, X = false, 0
w.IsMouseOver = function() return over end
GetCursorPosition = function() return X, 5 end
MarginSellQueue.window = function() return w end
frame(1, true) X = 40
local n = #sent
frame(300)
check("the mouse on Post: it waits", #sent == n and SC.state() ~= nil, #sent - n) frame(230, true)
check("...ten seconds at most, when it only rests there", #sent == n + 1, #sent - n) answer()
w.button.IsMouseOver = function() return false end over = true X = 80 n = #sent frame(40, true)
check("the mouse moving over the window: it waits", #sent == n) frame(70, true)
check("...two seconds after it stopped, it goes on", #sent == n + 1, #sent - n) answer() over = false
MarginSellQueue.window = function() return nil end
run()
check("...and gets done", said[#said]:find("300 items", 1, true) and MarginScannerDB.scanLog[#MarginScannerDB.scanLog]:find("waiting for you", 1, true))
-- Sell's own search goes out in the middle: that category from the start again
visit()
SC.start() frame(1, true) answer() frame(1, true)
MH.own = true AH.SearchForItemKeys({}) MH.own = nil
list, full = { { itemKey = { itemID = 1252 }, minPrice = 1, totalQuantity = 1 } }, true
fireAll("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
check("Sell's search in the middle: not taken for a page", SC.state() ~= nil and MA.now(1252) ~= 1)
frame(1, true)
check("...and the category starts over", type(sent[#sent]) == "table" and sent[#sent].itemClassFilters[1].classID == 7)
fireAll("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")   -- (its answer once more, now that ours is out: a sword, not trade goods)
check("another list's answer isn't ours", SC.state() ~= nil and MA.now(1252) ~= 1)
run()
check("...and done", said[#said]:find("300 items", 1, true) and MA.now(1002) == 112, said[#said])
-- an item you look at: the game goes over its whole list again
visit()
SC.start() frame(1, true) answer() frame(1, true)
fireAll("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED") frame(1, true)
check("an item looked at doesn't count as a page", #sent == 2, #sent)
run()
check("...and done", said[#said]:find("300 items", 1, true))
-- another addon searches: that category again, and in the end it's left to it
visit()
debugstack = function() return "[Interface/AddOns/Other/Scan.lua]:10: in function" end
SC.start() frame(1, true) answer() frame(1, true)
AH.SendBrowseQuery({ itemClassFilters = {} })
check("another addon's search: only that category starts over", SC.state() ~= nil and not SC.micro.yours) frame(1, true)
check("...asked again", sent[#sent].itemClassFilters[1].classID == 7) run()
check("...and done", said[#said]:find("300 items", 1, true))
visit()
SC.start()
for _ = 1, 10 do frame(1, true) if SC.state() then AH.SendBrowseQuery({ itemClassFilters = {} }) end end
check("it keeps searching: left to it", SC.state() == nil and said[#said]:find("another addon", 1, true), said[#said])
debugstack = function() return "[Interface/AddOns/Blizzard_AuctionHouseUI/Shared/Blizzard_AuctionHouseFrame.lua]:823: in function" end
-- your own search: the scan is off for this visit
visit()
SC.start() frame(1, true)
AH.SendBrowseQuery({ itemClassFilters = {} }) frame(1, true)
check("you search yourself: it stops", SC.state() == nil and said[#said]:find("your own search", 1, true), said[#said])

-- ---- how far it is: never backwards, whatever the last one took, and Margin's buttons don't flicker with every page
visit()
MarginScannerDB.scanPages = { 1, 1, 1, 1, 1 }
SC.start()
local last, back, flick = 0, 0, 0
while SC.state() do
  frame(1, true)
  ready = not SC.reading()   -- (the house is busy while a page is on its way)
  if not MH.looksFree() then flick = flick + 1 end
  local s = SC.state() or 1
  if s < last then back = back + 1 end
  last = s
  answer() ready = true
end
check("progress never goes back", back == 0 and last == 1, back)
check("the buttons stay as they are", flick == 0, flick)
do   -- it gives way for half a second, and no longer
  local BQ = MarginBuyQueue
  SC.start() frame(1, true) answer() frame(2, true)
  BQ.needsPrice = function() return true end
  answer() local n = #sent frame(20, true)
  check("a list without prices: the house is left to it", #sent == n, #sent - n)
  frame(12, true)
  check("...for half a second", #sent == n + 1, #sent - n)
  BQ.needsPrice = function() return false end
  for _ = 1, 400 do frame(1, true) answer() end
end
check("the next one knows how long it is", MarginScannerDB.scanPages[1] == 3 and MarginScannerDB.scanPages[5] == 1, MarginScannerDB.scanPages[1])
ready = false
check("busy with a lookup, not with you: they stay as they are", MH.looksFree())
MH.clicked = T check("busy with your own click: they show it", not MH.looksFree())
MH.quiet() T = T + 0.1 MH.quiet() check("...and not for what Margin asks after it", MH.looksFree())
MH.quietAt = nil T = T + 3 check("...nor for ever", MH.looksFree()) MH.clicked = nil ready = true

-- ---- cut short, it goes on next time with what it hasn't read
visit()
SC.start()
local first = #sent
while SC.state() and #sent == first or sent[#sent].itemClassFilters == nil or sent[#sent].itemClassFilters[1].classID ~= 0 do frame(1, true) answer() end
check("cut short in its second category", sent[#sent].itemClassFilters[1].classID == 0)
T, C = T + 400, C + 400 fireAll("AUCTION_HOUSE_CLOSED") fireAll("AUCTION_HOUSE_SHOW") sent = {}
SC.start() frame(3, true)
check("next visit: starts with the one it was in", sent[#sent].itemClassFilters and sent[#sent].itemClassFilters[1].classID == 0, sent[#sent].itemClassFilters and sent[#sent].itemClassFilters[1].classID)
run()
check("...and still reads everything", MarginScannerDB.scan["1:113"] ~= nil and SC.state() == nil)
SC.forgetOrder()

-- ---- by itself
visit() fill(1.1)
MarginPrices.time = C - 3000 MarginScannerDB.scan = {} SC.forget(true)
local quiet = #said
MarginScannerDB.gold.autoScan = false
check("switched off: not by itself", SC.auto() == false) MarginScannerDB.gold.autoScan = nil
SC.quit, SC.visited = nil, nil
check("the house opens, old prices: by itself", SC.auto() == true and SC.auto() == false) run()
check("...without a word", #said == quiet and MA.now(1002) == 112 and MarginScannerDB.scanLog[#MarginScannerDB.scanLog]:find("by itself", 1, true), said[#said])
C = C + 300
check("still open after 5 minutes: not again", SC.auto() == false) C = C + 301
check("...after 10 it is", SC.auto() == true) run()
visit() C = MarginScannerDB.scan["1:113"].t + 60
check("opened again a minute later: not needed", SC.auto() == false)
visit()
check("...a few minutes later it is", SC.auto() == true)
SC.start() run()
check("Scan clicked meanwhile: says when it's done", #said == quiet + 1)
visit() silent = true SC.auto() run() silent = false
check("no answer: quiet, and not again this visit", SC.state() == nil and #said == quiet + 1 and SC.auto() == false)
-- the game's Buy tab is up from the start (12/28/2026: the scan waited for it to go, forever), and keeps its own list
visit()
local heard = { AUCTION_HOUSE_BROWSE_RESULTS_UPDATED = true, AUCTION_HOUSE_BROWSE_RESULTS_ADDED = true }
local BF = CreateFrame("Frame") AuctionHouseFrame.BrowseResultsFrame = BF BF:Show()
BF.RegisterEvent = function(_, e) heard[e] = true end BF.UnregisterEvent = function(_, e) heard[e] = nil end
check("the Buy tab is up: a scan starts and gets on with it", SC.auto() == true) frame(1, true)
check("...and its pages stay out of the game's list", #sent == 1 and next(heard) == nil) run()
check("...also when it's done", SC.state() == nil and next(heard) == nil)
debugstack = function() return "[Interface/AddOns/Blizzard_AuctionHouseUI/x.lua]:1" end
AH.SendBrowseQuery({ itemClassFilters = {} })
check("you search: the game's list is back at once", heard.AUCTION_HOUSE_BROWSE_RESULTS_UPDATED and heard.AUCTION_HOUSE_BROWSE_RESULTS_ADDED)
check("...and no scan by itself after that", SC.auto() == false)
check("...but Scan still works", SC.start() == true) run()
check("...to the end", said[#said]:find("300 items", 1, true)) quiet = #said - 1
fireAll("AUCTION_HOUSE_CLOSED")
check("closed: the list is the game's again", heard.AUCTION_HOUSE_BROWSE_RESULTS_ADDED)
AuctionHouseFrame.CommoditiesBuyFrame = CreateFrame("Frame") AuctionHouseFrame.CommoditiesBuyFrame:Show()
visit()
check("one item's listings are up: not by itself", SC.auto() == false) AuctionHouseFrame.CommoditiesBuyFrame:Hide()

-- ---- a gold seller's listing isn't a price
visit() fill(1)
for i = #rows, 1, -1 do if rows[i].itemKey.itemID == 1002 then table.remove(rows, i) end end
rows[#rows + 1] = { itemKey = { itemID = 1002 }, minPrice = 500000, totalQuantity = 1 }
MH.lowest, MH.seenAt = {}, {}
SC.start() run()
check("one listing at thousands of times its price is left out", MA.now(1002) == nil and MA.now(1003) == 103, MA.now(1002))
fill(1.05) visit() SC.start() run()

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
MarginSellQueue.queue = function() return { { id = 1001 }, { id = 1002 } } end
MarginBuyQueue.queue = function() return { { id = 1002 }, { id = 1003 } } end
MarginUndercut.rows = function() return { { id = 1004 } } end
MarginShop.pending, MarginShop.queued = nil, nil
for _, q in ipairs({ MarginSellQueue, MarginBuyQueue, MarginUndercut }) do q.window = function() return nil end q.needsPrice = function() return false end end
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
MarginShop.pending = { id = 1, at = T }
check("mid-purchase: no update", SC.update() == false and keys == nil)
MarginShop.pending = nil
AuctionHouseFrame.CommoditiesBuyFrame:Show()
check("one item's listings are up: no update", SC.update() == false and keys == nil)
AuctionHouseFrame.CommoditiesBuyFrame:Hide()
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
SC.last = nil
check("bar: how old the price file is", text() == "Prices 40 min ago", text())
check("bar: Scan is ready", bar.go.al == 1 or bar.idle == true)
MarginPrices.time = nil
MarginScannerDB.scan = {} SC.forget()
check("bar: a file with only its date", text():find("^Prices from %d%d/%d%d/%d%d%d%d$") ~= nil, text())
MarginPrices.time = C - 40 * 60
fill(1.05)
T, C = T + 400, C + 400
AH.HasFullBrowseResults = function() return full end
AH.GetBrowseResults = function() local t = {} for i, r in ipairs(list) do t[i] = r end return t end   -- (a new table each time, as the game does)
fireAll("AUCTION_HOUSE_CLOSED") fireAll("AUCTION_HOUSE_SHOW")
bar.go.scripts.OnClick(bar.go)
check("bar: how far it is", text() == "Scanning 0%" and not bar.idle, text())
frame(1, true) answer() frame(1, true)
MH.clicked = T answer() frame(2, true)
check("bar: a moment's wait doesn't change the words", text():find("^Scanning %d+%%$") ~= nil, text())
frame(120, true)
check("bar: says when it waits for you", text():find("^Scan waits for you %d+%%$") ~= nil, text()) MH.clicked = nil frame(1, true)
fireAll("PLAYER_LOGOUT")
check("a reload halfway is logged too", MarginScannerDB.scanLog[#MarginScannerDB.scanLog]:find("cut off by a reload in category 1, page", 1, true), MarginScannerDB.scanLog[#MarginScannerDB.scanLog])
check("bar: with its line", text():find("^Scanning %d%d?%%$") ~= nil and bar.fill.shown, text())
run()
check("bar: done, with how many", text() == "Prices just now \194\183 300 items" and not bar.fill.shown and bar.idle == true, text())
T, C = T + 120, C + 120
check("bar: then its age", text() == "Prices 2 min ago", text())
MH.confirmed = "1:121"
check("bar: at another house it names it", text():find("^Blackwater PvP 5?4? ?") ~= nil and text():find("ago", 1, true) ~= nil, text())
MH.confirmed = nil
check("the switch in Settings", MarginUI.SETTINGS.liveAH == "boolean")

-- ---- never long in one frame (Zach: "No stutters, no delays"), on a pretend clock: 6,000 items, 2 thousandths of a
-- millisecond a step
do
  local F, longest = 0, 0
  local realNormal = MA.normal
  SC.clock = nil
  debugprofilestop = function() F = F + 0.002 return F end
  rows = {}
  for i = 1, 6000 do rows[i] = { itemKey = { itemID = 1000 + i }, minPrice = 100 + i, totalQuantity = 60 } end
  CLASS, PAGE = {}, 500
  fireAll("AUCTION_HOUSE_CLOSED") fireAll("AUCTION_HOUSE_SHOW")
  T, C = T + 400, C + 400
  SC.start()
  while SC.state() do
    T = T + 0.02
    local a = F
    SC.worker.scripts.OnUpdate(SC.worker, 0.02)
    longest = math.max(longest, F - a)
    answer()
  end
  check("6,000 items: never over 2.5 ms in a frame", said[#said]:find("6,000 items", 1, true) and longest <= 2.5, longest)
  debugprofilestop = nil
end

-- ---- old scans go
MarginScannerDB.scan["1:121"] = { t = C - 90000, p = "" }
fireAll("PLAYER_LOGIN")
check("a day old: thrown away", MarginScannerDB.scan["1:121"] == nil and MarginScannerDB.scan["1:113"] ~= nil)
done()
