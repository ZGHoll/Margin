-- Quick buy window (1.7.21): the shopping list in the quick window, prices worked out ahead from the listings,
-- one fixed button: Buy (asks the exact price) then Confirm, next item slides in.
dofile((arg[0]:match("^(.*)/") or ".") .. "/setup.lua")
MarginScannerDB.gold.house = "1:113"
MS = MarginShop
GT = 1000
SEARCHES = {}
MS.add("MARGIN1;house=113;make=2996x3;buy=2589x30,2592x6")
LISTINGS[2589] = { { unitPrice = 40, quantity = 20 }, { unitPrice = 55, quantity = 50, numOwnerItems = 5 } }
local started, confirmed
C_AuctionHouse.StartCommoditiesPurchase = function(id, n) started = id .. "x" .. n end
C_AuctionHouse.ConfirmCommoditiesPurchase = function(id, n) confirmed = id .. "x" .. n end
C_AuctionHouse.CancelCommoditiesPurchase = function() end
C_AuctionHouse.IsThrottledMessageSystemReady = function() return true end
fireAll("AUCTION_HOUSE_SHOW")
MarginAuction.redraw()
local BQ = MarginBuyQueue
local W = BQ.window()
check("buy window shows with a list", W and W.shown)
check("panel's shopping section stays hidden", not PANEL.shop.shown)
check("same width as the panel", W:GetWidth() == MarginAuction.panelWidth())
local q = BQ.queue()
check("both items, list order", #q == 2 and q[1].id == 2589 and q[1].need == 30, #q)
BQ.tick()
check("looks up the first item ahead", SEARCHES[#SEARCHES] == 2589, SEARCHES[#SEARCHES])
BQ.tick()
check("then the next one", SEARCHES[#SEARCHES] == 2592, SEARCHES[#SEARCHES])
fireAll("COMMODITY_SEARCH_RESULTS_UPDATED", 2589)
local e = BQ.state().est[2589]
check("cost of what's needed from the cheapest listings (yours left out)", e and e.total == 20 * 40 + 10 * 55 and e.low == 40, e and e.total)
check("button: Buy 30 for ~13s 50", W.button.text.text == "Buy 30 for ~13s", W.button.text.text)
check("row shows the cost", tostring(W.rows[1].value.text):find("~", 1, true) ~= nil, W.rows[1].value.text)
-- first click asks for the exact price
W.button.scripts.OnClick(W.button)
check("click asks the exact price", started == "2589x30", started)
check("waits for it", W.button.text.text == "Checking...", W.button.text.text)
-- not enough gold for it: the button waits on Confirm (the auction house would say no)
local money = MONEY
MONEY = 1000
fireAll("COMMODITY_PRICE_UPDATED", 45, 1350)
BQ.refresh()
check("short of gold: Confirm with the exact total", W.button.text.text == "Confirm 13s" and confirmed == nil, W.button.text.text)
MarginShop.cancel()
-- 8 Dec, one click: the price comes back at what the listings showed, so it's bought from the answer
MONEY = 100000
W.button.scripts.OnClick(W.button)
fireAll("COMMODITY_PRICE_UPDATED", 45, 1350)
BQ.refresh()
check("one click: bought from the price's answer", confirmed == "2589x30", confirmed)
check("one click: says Buying", W.button.text.text == "Buying...", W.button.text.text)
-- bought: it counts, the next slides in
local have = 0
C_Item = C_Item or {}
local oldCount = C_Item.GetItemCount
fireAll("COMMODITY_PURCHASE_SUCCEEDED")
BQ.tick()
check("spent counts it", BQ.state().spent == 1350, BQ.state().spent)
check("next item up", BQ.queue()[1].id == 2592, BQ.queue()[1] and BQ.queue()[1].id)
-- a little dearer than the listings showed (some sold): waits for a click on Confirm
LISTINGS[2592] = { { unitPrice = 60, quantity = 10 } }
fireAll("COMMODITY_SEARCH_RESULTS_UPDATED", 2592)
confirmed = nil
W.button.scripts.OnClick(W.button)
fireAll("COMMODITY_PRICE_UPDATED", 66, 396)
BQ.refresh()
check("a little dearer: Confirm, not bought", confirmed == nil and W.button.text.text:find("^Confirm") ~= nil, W.button.text.text)
MarginShop.cancel()
-- a big jump in price warns
LISTINGS[2592] = { { unitPrice = 60, quantity = 10 } }
fireAll("COMMODITY_SEARCH_RESULTS_UPDATED", 2592)
W.button.scripts.OnClick(W.button)
fireAll("COMMODITY_PRICE_UPDATED", 100, 600)
BQ.refresh()
check("price jump: says so", tostring(W.info.text.text):find("went up", 1, true) ~= nil, W.info.text.text)
check("price jump: button says Confirm anyway", W.button.text.text:find("Confirm anyway", 1, true) ~= nil, W.button.text.text)
confirmed = nil
W.button.scripts.OnClick(W.button)
check("price jump: a click right away doesn't buy", confirmed == nil, confirmed)
GT = GT + 1.2
W.button.scripts.OnClick(W.button)
check("price jump: a click after a second buys", confirmed == "2592x6", confirmed)
MS.pending = nil
-- fewer listed than you need: buys what's there (asking for more gets no price)
LISTINGS[2592] = { { unitPrice = 60, quantity = 4 } }
fireAll("COMMODITY_SEARCH_RESULTS_UPDATED", 2592)
BQ.refresh()
check("only 4 listed: Buy 4", W.button.text.text:find("^Buy 4") ~= nil, W.button.text.text)
started = nil
W.button.scripts.OnClick(W.button)
check("asks for the 4 listed", started == "2592x4", started)
-- an ask that goes unanswered turns into Get price
MS.cancel()
W.button.scripts.OnClick(W.button)
GT = GT + 3
BQ.tick()
check("no answer: Get price", W.button.text.text == "Get price", W.button.text.text)
-- rows: right-click skips
MS.cancel()
W.rows[1].scripts.OnClick(W.rows[1], "RightButton")
check("skip: list done", #BQ.queue() == 0 and W.button.text.text:find("List done", 1, true) ~= nil, W.button.text.text)
-- closing the auction house resets the visit
fireAll("AUCTION_HOUSE_CLOSED")
check("closing resets", BQ.state().spent == 0 and #BQ.queue() == 1)
-- the hint at the bottom says what right-click does
check("hint line", tostring(rawget(W, "hint") and W.hint.text or ""):find("Shift+right-click: remove", 1, true) ~= nil)
-- Shift+right-click takes it off the list
fireAll("AUCTION_HOUSE_SHOW")
BQ.refresh()
IsShiftKeyDown = function() return true end
W.rows[1].scripts.OnClick(W.rows[1], "RightButton")
IsShiftKeyDown = function() return false end
local still = false
for _, e in ipairs((MS.list() or { buy = {} }).buy) do if e[1] == 2592 then still = true end end
check("shift+right-click: off the list", not still and #BQ.queue() == 0)
-- 8 Dec: a paste bar under the Buy tab (with a list on), dismissable for the visit
do
  MarginShop.add("MARGIN1;house=113;buy=2589x5")
  MarginAuction.redraw()
  local Wb = BQ.window()
  local pb = Wb and rawget(Wb, "pasteBar")
  check("paste bar under the Buy tab", pb and pb.shown, pb and pb.shown)
  pb.go.scripts.OnClick(pb.go)
  check("it opens the paste box", _G.MarginToolsShopPaste and _G.MarginToolsShopPaste.shown)
  pb.x.scripts.OnClick(pb.x)
  BQ.refresh()
  check("x hides it for the visit", not pb.shown)
  fireAll("AUCTION_HOUSE_CLOSED") fireAll("AUCTION_HOUSE_SHOW") MarginAuction.redraw() BQ.refresh()
  check("back next visit", pb.shown)
end
-- Triple check (8 Dec): a purchase that never gets an answer frees the button; the next one of it waits for Confirm
do
  fireAll("AUCTION_HOUSE_CLOSED")
  MS.clear()
  MS.add("MARGIN1;house=113;make=2996x3;buy=2589x30")
  fireAll("AUCTION_HOUSE_SHOW")
  MarginAuction.redraw()
  local gt = GetTime
  local t0 = gt()
  fireAll("COMMODITY_SEARCH_RESULTS_UPDATED", 2589)
  confirmed = nil
  MONEY = 10000000
  BQ.click()
  fireAll("COMMODITY_PRICE_UPDATED", 45, 1350)
  check("one click: bought (buying)", confirmed ~= nil and MS.pending and MS.pending.state == "buying", MS.pending and MS.pending.state)
  BQ.tick()
  GetTime = function() return t0 + 11 end
  BQ.tick()
  check("no answer in 10 s: button freed", MS.pending and MS.pending.state == "click" and W.button.text.text == "Get price", W.button.text.text)
  check("says to check the mail", tostring(W.info.text.text):find("mail", 1, true) ~= nil, W.info.text.text)
  confirmed = nil
  BQ.click()
  fireAll("COMMODITY_PRICE_UPDATED", 45, 1350)
  check("next one waits for Confirm (no second buy by itself)", confirmed == nil and W.button.text.text:find("^Confirm") ~= nil, W.button.text.text)
  BQ.click()
  check("your Confirm buys it", confirmed ~= nil)
  GetTime = gt
end
-- friction (8 Dec): an item with nothing listed goes to the end, so the button goes to something you can buy
do
  fireAll("AUCTION_HOUSE_CLOSED")
  MS.clear()
  MS.add("MARGIN1;house=113;buy=2589x10,2592x6")
  fireAll("AUCTION_HOUSE_SHOW")
  MarginAuction.redraw()
  LISTINGS[2589] = {}   -- none listed
  LISTINGS[2592] = { { unitPrice = 100, quantity = 50 } }
  fireAll("COMMODITY_SEARCH_RESULTS_UPDATED", 2589)
  fireAll("COMMODITY_SEARCH_RESULTS_UPDATED", 2592)
  BQ.refresh()
  local q = BQ.queue()
  check("nothing listed: to the end", q[1].id == 2592 and q[2].id == 2589, q[1].id)
  check("its row says so", tostring(W.rows[2].value.text):find("none listed", 1, true) ~= nil, W.rows[2].value.text)
  check("the button buys what's there", W.button.text.text:find("^Buy 6") ~= nil, W.button.text.text)
  -- only it left: the button looks again
  MS.list().buy = { { 2589, 10 } }
  BQ.refresh()
  check("only none-listed left: Look again", W.button.text.text == "Look again", W.button.text.text)
  local before = #SEARCHES
  BQ.click()
  check("Look again searches it", #SEARCHES == before + 1 and SEARCHES[#SEARCHES] == 2589, #SEARCHES - before)
  LISTINGS[2589] = { { unitPrice = 40, quantity = 20 } }
  fireAll("COMMODITY_SEARCH_RESULTS_UPDATED", 2589)
  BQ.refresh()
  check("listed now: Buy", W.button.text.text:find("^Buy 10") ~= nil, W.button.text.text)
  MS.clear()
end
-- 12/20: a list you already have (8 Runecloth, 94 in the bags) doesn't say it's bought
do
  fireAll("AUCTION_HOUSE_CLOSED")
  MS.clear()
  local own = MS.have
  MS.have = function(id) return id == 14047 and 94 or 0 end
  MS.add("MARGIN1;house=113;buy=14047x8")
  fireAll("AUCTION_HOUSE_SHOW")
  MarginAuction.redraw()
  BQ.refresh()
  check("already have it: nothing in the queue", #BQ.queue() == 0)
  check("already have it: says so", tostring(W.info.text.text):find("already have everything", 1, true) ~= nil, W.info.text.text)
  check("already have it: Nothing to buy", W.button.text.text == "Nothing to buy", W.button.text.text)
  MS.have = own
  MS.clear()
end
done()
