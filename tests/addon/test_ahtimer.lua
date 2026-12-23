-- /margin ah timer (12/23/2026): each one-click buy or post says where its time went, only while it's on.
dofile((arg[0]:match("^(.*)/") or ".") .. "/setup.lua")
local MS, BQ, MH = MarginShop, MarginBuyQueue, MarginHouse
MONEY = 1e8
local t, ready, said = 1000, true, {}
GetTime = function() return t end
DEFAULT_CHAT_FRAME.AddMessage = function(_, m) said[#said + 1] = m end
local function last() for i = #said, 1, -1 do if said[i]:find("Margin timer", 1, true) then return said[i], i end end return "" end
local hooks = {}
hooksecurefunc = function(_, name, f) hooks[name] = f end
debugstack = function() return '[string "@Interface/AddOns/MarginScanner/MarginHouse.lua"]:300: in function\n[string "@Interface/AddOns/OtherAddon/Core/Scan.lua"]:42: in function' end
for _, n in ipairs({ "SendSearchQuery", "CancelCommoditiesPurchase" }) do if not rawget(C_AuctionHouse, n) then C_AuctionHouse[n] = function() end end end
C_AuctionHouse.IsThrottledMessageSystemReady = function() return ready end
C_AuctionHouse.StartCommoditiesPurchase = function() end
C_AuctionHouse.ConfirmCommoditiesPurchase = function() end
for id = 2589, 2592 do LISTINGS[id] = { { unitPrice = 100, quantity = 50 } } end
local function buyOne(id)
  BQ.click() t = t + 0.2
  fireAll("COMMODITY_PRICE_UPDATED", 100, 100) t = t + 0.3
  ready = false
  fireAll("COMMODITY_PURCHASE_SUCCEEDED") t = t + 0.25
  ready = true fireAll("AUCTION_HOUSE_THROTTLED_SYSTEM_READY")
end
MS.add("MARGIN1;house=113;buy=2589x1,2590x1,2592x1")
fireAll("AUCTION_HOUSE_SHOW") MarginAuction.redraw()
for _ = 1, 3 do t = t + 1 BQ.tick() if SEARCHES[#SEARCHES] then fireAll("COMMODITY_SEARCH_RESULTS_UPDATED", SEARCHES[#SEARCHES]) end end
buyOne()
check("off: says and keeps nothing", last() == "" and MarginGold.db().ahTimes == nil and next(hooks) == nil)
SlashCmdList.MARGINSCANNER("ah timer")
check("turned on", MH.timing() and said[#said]:find("ON", 1, true) ~= nil, said[#said])
t = t + 1
BQ.click()
check("sees what else is sent", hooks.SendSearchQuery ~= nil)
hooks.SendSearchQuery()
t = t + 0.2 fireAll("COMMODITY_PRICE_UPDATED", 100, 100)
t = t + 0.3 ready = false fireAll("COMMODITY_PURCHASE_SUCCEEDED")
t = t + 0.25 ready = true fireAll("AUCTION_HOUSE_THROTTLED_SYSTEM_READY")
t = t + 0.4 BQ.click()   -- the next one: the last is written down
local line = last()
check("price, bought, ready again", line:find("price 0.20s", 1, true) and line:find("bought 0.50s", 1, true) and line:find("ready again 0.75s", 1, true), line)
check("the other request is counted", line:find("1 other request", 1, true) ~= nil, line)
local kept = MarginGold.db().ahTimes
check("kept, with who sent it", #kept == 1 and kept[1]:find("SendSearchQuery +0.00 OtherAddon/Scan.lua:42", 1, true) ~= nil, kept[1])
t = t + 0.3 BQ.click()   -- once more on the same item, no answer
fireAll("AUCTION_HOUSE_CLOSED")
line = last()
check("no answer: says so, with the clicks and the time between them", line:find("no answer", 1, true) and line:find("2 clicks", 1, true) and line:find("1.15s after the last click", 1, true), line)
for i = 1, 80 do MH.time("sell", "click", 1000 + i) MH.time("sell", "sent", 1000 + i) t = t + 0.1 MH.time("sell", "done", 1000 + i) end
check("the last 60 kept", #MarginGold.db().ahTimes == 60, #MarginGold.db().ahTimes)
check("a post reads as one", last():find("posted 0.10s", 1, true) ~= nil and last():find("ready again 0.10s", 1, true) ~= nil, last())
SlashCmdList.MARGINSCANNER("ah timer")
check("off again, by mistake too: today's times stay", not MH.timing() and MarginGold.db().ahTimer == nil and #MarginGold.db().ahTimes == 60)
local before = #said
fireAll("AUCTION_HOUSE_SHOW")
check("off: the auction house opens without a word from it", #said == before or not said[#said]:find("Margin timer", 1, true), said[#said])
SlashCmdList.MARGINSCANNER("ah timer")
check("on again the same day: still there", MH.timing() and #MarginGold.db().ahTimes == 60)
fireAll("AUCTION_HOUSE_SHOW")
check("on: says so when the auction house opens", last():find("running", 1, true) ~= nil, last())
-- Cancel is timed too, and a click that finds the house busy stops the lookups that keep it busy
do
  local MU, gone, looks = MarginUndercut, {}, 0
  AuctionHouseFrame.AuctionsFrame = CreateFrame("Frame") AuctionHouseFrame.AuctionsFrame:Show()
  C_AuctionHouse.CancelAuction = function(id) gone[#gone + 1] = id end
  C_AuctionHouse.SendSearchQuery = function() looks = looks + 1 end
  C_AuctionHouse.QueryOwnedAuctions = function() end
  local function listed(id, x) return { id = id, name = "Item " .. id, qty = 1, mine = 900, cheapest = x, mineFirst = false, key = { itemID = id }, auctions = { { id = id * 10, each = 900, qty = 1 } } } end
  local a, b, c = listed(2589, 100), listed(2590, 500), listed(2592)
  MU.state.items, MU.state.order, MU.state.queue, MU.state.checking = { [2589] = a, [2590] = b, [2592] = c }, { a, b, c }, { c }, nil
  t = t + 60 ready, MH.clicked = false, nil
  MU.cancelNext()
  check("the house is busy: nothing is canceled", #gone == 0)
  ready = true MU.step()
  check("and no lookup takes its next free moment", looks == 0, looks)
  t = t + 0.7 MU.cancelNext()
  check("so the next click goes through", #gone == 1 and gone[1] == 25890, gone[1])
  t = t + 0.4 fireAll("AUCTION_CANCELED", 25890) t = t + 1.2
  for _, f in ipairs(FRAMES) do local s = rawget(f, "scripts") if s and s.OnUpdate and f.shown then pcall(s.OnUpdate, f, 0.01) end end
  fireAll("AUCTION_HOUSE_CLOSED")
  check("its time shows", last():find("Cancel ", 1, true) and last():find("canceled 1.10s", 1, true) and last():find("2 clicks", 1, true), last())
  t = t + 5 MU.state.queue = { c } MU.step()
  check("the lookups go on once you've stopped", looks == 1, looks)
end
SlashCmdList.MARGINSCANNER("ah timer")
MarginGold.db().ahTimes = { "01/01 10:00:00 Buy something" }
SlashCmdList.MARGINSCANNER("ah timer")
check("on another day: starts over", MH.timing() and MarginGold.db().ahTimes == nil)
done()
