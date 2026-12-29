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
local B = W.button   -- its gold line: there from your click until the button is yours again
check("the gold line starts with the click", B.waiting and B.line.shown)
-- not enough gold for it: the button waits on Confirm (the auction house would say no)
local money = MONEY
MONEY = 1000
fireAll("COMMODITY_PRICE_UPDATED", 45, 1350)
BQ.refresh()
check("short of gold: Confirm with the exact total", W.button.text.text == "Confirm 13s" and confirmed == nil, W.button.text.text)
check("the button waits for you: no line", B.waiting == false and not B.line.shown)
MarginShop.cancel()
-- 8 Dec, one click: the price comes back at what the listings showed, so it's bought from the answer
MONEY = 100000
W.button.scripts.OnClick(W.button)
local starts, show = 0, B.line.Show
rawset(B.line, "Show", function(s) starts = starts + 1 show(s) end)
fireAll("COMMODITY_PRICE_UPDATED", 45, 1350)
BQ.refresh()
check("one click: bought from the price's answer", confirmed == "2589x30", confirmed)
check("one click: says Buying", W.button.text.text == "Buying...", W.button.text.text)
check("one line for the whole purchase", B.waiting and B.line.shown and starts == 0, starts)
C_AuctionHouse.IsThrottledMessageSystemReady = function() return false end
-- bought: it counts, the next slides in
local have = 0
C_Item = C_Item or {}
local oldCount = C_Item.GetItemCount
fireAll("COMMODITY_PURCHASE_SUCCEEDED")
BQ.refresh()
check("bought, the house still busy: the line stays", B.waiting and B.line.shown)
C_AuctionHouse.IsThrottledMessageSystemReady = function() return true end
BQ.tick()
BQ.refresh()
check("yours again: it's gone", B.waiting == false and not B.line.shown)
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
-- 12/21: quick clicks. The whole list is priced ahead and the next item is up the moment a purchase is answered. A click
-- while the auction house is busy does nothing: the game only answers an ask straight from a click (timed 12/23/2026)
do
  fireAll("AUCTION_HOUSE_CLOSED")
  MS.clear()
  local gt, t, ready = GetTime, 50000, true
  GetTime = function() return t end
  C_AuctionHouse.IsThrottledMessageSystemReady = function() return ready end
  for id = 2589, 2595 do LISTINGS[id] = { { unitPrice = 100, quantity = 50 } } end
  MS.add("MARGIN1;house=113;buy=2589x1,2590x1,2591x1,2592x1,2593x1,2594x1")
  fireAll("AUCTION_HOUSE_SHOW")
  MarginAuction.redraw()
  local n = #SEARCHES
  for _ = 1, 8 do t = t + 1 BQ.tick() local id = SEARCHES[#SEARCHES] if #SEARCHES > n then fireAll("COMMODITY_SEARCH_RESULTS_UPDATED", id) end end
  local priced = 0 for _ in pairs(BQ.state().est) do priced = priced + 1 end
  check("the whole list is priced ahead", priced == 6 and #SEARCHES - n == 6, priced .. " " .. #SEARCHES - n)
  -- six buys, clicking away all through, the auction house busy after each answer
  local bought, asks = {}, 0
  C_AuctionHouse.StartCommoditiesPurchase = function() asks = asks + 1 end
  C_AuctionHouse.ConfirmCommoditiesPurchase = function(id) bought[#bought + 1] = id end
  n = #SEARCHES
  local own = MS.have
  for k = 1, 6 do
    local id = BQ.queue()[1].id
    BQ.click() BQ.click() BQ.click()
    check("buy " .. k .. ": one ask, however many clicks", asks == k, asks)
    if not ready then ready = true fireAll("AUCTION_HOUSE_THROTTLED_SYSTEM_READY") end
    fireAll("COMMODITY_PRICE_UPDATED", 100, 100)
    BQ.click()   -- while it's buying: doesn't count for the next one
    ready = false
    fireAll("COMMODITY_PURCHASE_SUCCEEDED")
    local x = BQ.queue()[1]
    if x then
      check("buy " .. k .. ": the next is up without waiting for a tick", x.id ~= id and W.curId == x.id, W.curId)
      check("nothing bought on its own", asks == k, asks)
      BQ.click()
      check("busy: the click does nothing, the button is grey", asks == k and not W.button.ready, asks)
      ready = true
      fireAll("AUCTION_HOUSE_THROTTLED_SYSTEM_READY")
      BQ.tick()
      check("ready: nothing goes out on its own, the button is gold", asks == k and W.button.ready == true, asks)
      BQ.click()
      check("the next click asks at once", asks == k + 1, asks)
      MS.pending = nil asks = k   -- start the next round afresh
    end
    t = t + 0.2
  end
  check("all six bought, no lookups in between", #bought == 6 and #SEARCHES == n, #bought .. " " .. #SEARCHES - n)
  -- no answer to an ask: a click asks again after a second, not before, and only when the house is free
  MS.clear() MS.add("MARGIN1;house=113;buy=2589x9,2590x9")
  ready, asks, t = true, 0, t + 10
  BQ.refresh()
  BQ.click() t = t + 0.6 BQ.click()
  check("waiting for its price: one ask", asks == 1, asks)
  t = t + 0.6 ready = false BQ.click()
  check("over a second, but the house is busy: still one", asks == 1, asks)
  ready = true BQ.click()
  check("over a second and free: asked again", asks == 2, asks)
  MS.cancel()
  -- after a purchase the house is left to your next click: a lookup waits two seconds
  fireAll("AUCTION_HOUSE_CLOSED") MS.clear()
  t = t + 100
  MS.add("MARGIN1;house=113;buy=2589x1,2590x1,2591x1")
  fireAll("AUCTION_HOUSE_SHOW") MarginAuction.redraw()
  for _, id in ipairs({ 2589, 2590 }) do fireAll("COMMODITY_SEARCH_RESULTS_UPDATED", id) end
  BQ.click() t = t + 2.4
  fireAll("COMMODITY_PRICE_UPDATED", 100, 100) fireAll("COMMODITY_PURCHASE_SUCCEEDED")
  n = #SEARCHES
  fireAll("AUCTION_HOUSE_THROTTLED_SYSTEM_READY") BQ.tick() t = t + 1.5 BQ.tick()
  check("just bought: no lookup in your way", #SEARCHES == n, #SEARCHES - n)
  t = t + 0.6 BQ.tick()
  check("two seconds later: the one without a price is looked up", SEARCHES[#SEARCHES] == 2591 and #SEARCHES == n + 1, SEARCHES[#SEARCHES])
  -- several events in one frame: the panel is drawn once
  local after, waiting, drawn, own2 = C_Timer.After, {}, 0, MarginAuction.refresh
  C_Timer.After = function(_, f) waiting[#waiting + 1] = f end
  MarginAuction.refresh = function() drawn = drawn + 1 end
  local function five(ev, id) waiting = {} for _ = 1, 5 do fireAll(ev, id) end end
  five("AUCTION_HOUSE_THROTTLED_SYSTEM_READY") drawn = 0
  for _, f in ipairs(waiting) do f() end
  check("the house free again, and nothing waited for it: nothing's drawn (it says so for every page of a scan)", drawn == 0, drawn)
  five("COMMODITY_SEARCH_RESULTS_UPDATED", 2589)
  drawn = 0   -- (fireAll also calls windows that never asked for this event)
  for _, f in ipairs(waiting) do f() end
  check("five answers, one redraw", drawn == 1, drawn)
  C_Timer.After, MarginAuction.refresh, GetTime = after, own2, gt
  MS.clear()
end
-- 12/21: what doesn't stack (schematics, patterns): its cheapest listing is bought from the same button
do
  fireAll("AUCTION_HOUSE_CLOSED")
  MS.clear()
  local info, gt, t = C_AuctionHouse.GetItemKeyInfo, GetTime, 90000
  GetTime = function() return t end
  C_AuctionHouse.IsThrottledMessageSystemReady = function() return true end
  C_AuctionHouse.GetItemKeyInfo = function(k) return { isCommodity = k.itemID ~= 4406 and k.itemID ~= 4407 } end
  local S = { [4406] = { { auctionID = 71, buyoutAmount = 5000 }, { auctionID = 72, buyoutAmount = 3800 }, { auctionID = 73, buyoutAmount = 100, containsOwnerItem = true }, { auctionID = 74, buyoutAmount = 0 } } }
  C_AuctionHouse.GetNumItemSearchResults = function(k) return #(S[k.itemID] or {}) end
  C_AuctionHouse.GetItemSearchResultInfo = function(k, i) return S[k.itemID][i] end
  local bids = {}
  C_AuctionHouse.PlaceBid = function(a, m) bids[#bids + 1] = a .. ":" .. m end
  local normal, usual = MarginAuction.normal, 4000
  MarginAuction.normal = function(id) if id == 4406 or id == 4407 then return usual end return normal(id) end
  local anywhere = MS.soldAnywhere
  MS.soldAnywhere = function(id) return id == 4406 or id == 4407 or anywhere(id) end
  MONEY = 1000000
  MS.add("MARGIN1;house=113;buy=4406x2,4407x1,2589x1")
  LISTINGS[2589] = { { unitPrice = 100, quantity = 50 } }
  fireAll("AUCTION_HOUSE_SHOW") MarginAuction.redraw()
  local W = BQ.window()
  check("single: being looked up", W.button.text.text == "Checking...", W.button.text.text)
  for _ = 1, 3 do t = t + 1 BQ.tick() end
  check("single: looked up ahead like the rest", SEARCHES[#SEARCHES - 2] == 4406 and SEARCHES[#SEARCHES - 1] == 4407 and SEARCHES[#SEARCHES] == 2589, SEARCHES[#SEARCHES])
  fireAll("ITEM_SEARCH_RESULTS_UPDATED", { itemID = 4406 })
  fireAll("ITEM_SEARCH_RESULTS_UPDATED", { itemID = 4407 })
  fireAll("COMMODITY_SEARCH_RESULTS_UPDATED", 2589)
  BQ.refresh()
  check("single: the cheapest that isn't yours is on the button", W.button.text.text:find("^Buy 1 for 38s") ~= nil, W.button.text.text)
  local q = BQ.queue()
  check("single: none listed goes to the end", q[1].id == 4406 and q[2].id == 2589 and q[3].id == 4407, q[2].id)
  BQ.click()
  check("single: one click buys that listing at that price", #bids == 1 and bids[1] == "72:3800", bids[1])
  BQ.click() BQ.click()
  check("single: more clicks buy nothing while it's on its way", #bids == 1, #bids)
  fireAll("AUCTION_HOUSE_PURCHASE_COMPLETED", 72)
  check("single: counted, the next cheapest is up", MS.missing(4406) == 1 and W.button.text.text:find("^Buy 1 for 50s") ~= nil, W.button.text.text)
  check("single: counted once if chat says it too", (BQ.wonSingle() or true) and MS.missing(4406) == 1 and BQ.state().spent == 3800, BQ.state().spent)
  -- 50s against a usual 40s is within a quarter over; against 30s it isn't: a second click, after a second
  usual = 3000 BQ.refresh()
  BQ.click()
  check("single: well over its usual price: asks again", #bids == 1 and W.button.text.text:find("^Confirm 50s") ~= nil and W.info.text.text:find("67%% over") ~= nil, W.info.text.text)
  BQ.click()
  check("single: a double-click doesn't confirm", #bids == 1)
  t = t + 1.2 BQ.click()
  check("single: your second click buys", #bids == 2 and bids[2] == "71:5000", bids[2])
  -- someone was quicker: looked up again
  fireAll("AUCTION_HOUSE_SHOW_ERROR", 1)
  check("single: gone: says so, not counted", MS.pending == nil and MS.missing(4406) == 1)
  local n = #SEARCHES
  t = t + 4 BQ.tick()
  check("single: looked up again", SEARCHES[n + 1] == 4406, SEARCHES[n + 1])
  usual = nil
  S[4406] = { { auctionID = 80, buyoutAmount = 9000 } }
  fireAll("ITEM_SEARCH_RESULTS_UPDATED", { itemID = 4406 }) BQ.refresh()
  BQ.click()
  check("single: no usual price: asks again", #bids == 2 and W.info.text.text:find("No usual price", 1, true) ~= nil, W.info.text.text)
  t = t + 2 BQ.click()
  check("single: then buys", bids[3] == "80:9000", bids[3])
  -- no word back: the button is freed, and the listings are read again before anything can be bought
  t = t + 6 BQ.tick()
  check("single: no word back: Look again", W.button.text.text == "Look again", W.button.text.text)
  BQ.click()
  check("single: which looks, and buys nothing", #bids == 3 and MS.pending == nil and SEARCHES[#SEARCHES] == 4406)
  -- a cheaper one came in that the button doesn't show yet: the click shows it, and doesn't buy it unseen
  usual = 9000 BQ.refresh()
  S[4406] = { { auctionID = 81, buyoutAmount = 8000 }, { auctionID = 80, buyoutAmount = 9000 } }
  local soonRedraw = MarginAuction.redrawSoon
  MarginAuction.redrawSoon = function() end
  local own3 = MarginAuction.redraw MarginAuction.redraw = function() end
  fireAll("ITEM_SEARCH_RESULTS_UPDATED", { itemID = 4406 })
  BQ.onButton = 80
  BQ.click()
  check("single: only the listing on the button is bought", #bids == 3 and W.button.text.text:find("^Buy 1 for 80s") ~= nil, W.button.text.text)
  MarginAuction.redrawSoon, MarginAuction.redraw = soonRedraw, own3
  -- one bought by hand from the auction house's own window counts too
  fireAll("ITEM_SEARCH_RESULTS_UPDATED", { itemID = 4406 })
  fireAll("AUCTION_HOUSE_PURCHASE_COMPLETED", 80)
  check("single: bought by hand counts", MS.missing(4406) == 0)
  BQ.click() fireAll("COMMODITY_PRICE_UPDATED", 100, 100) fireAll("COMMODITY_PURCHASE_SUCCEEDED") BQ.refresh()
  check("nothing found for the last one: Show listings", BQ.queue()[1].id == 4407 and W.button.text.text == "Show listings", W.button.text.text)
  -- 12/23: what no auction house has ever sold (Brilliant Mana Oil) leaves the window once its search finds nothing
  MS.soldAnywhere = anywhere
  BQ.refresh()
  check("sold nowhere: out of the window, and said once", #BQ.queue() == 0 and W.info.text.text:find("isn't sold at any auction house", 1, true) ~= nil, W.info.text.text)
  check("sold nowhere: no Show listings", W.button.text.text:find("^Done here") ~= nil or W.button.text.text == "Nothing to buy here", W.button.text.text)
  n = #SEARCHES
  t = t + 200 for _ = 1, 5 do t = t + 1 BQ.tick() end
  check("sold nowhere: not looked up again and again", #SEARCHES == n, #SEARCHES - n)
  check("sold somewhere: known from the price file", MS.soldAnywhere(2592) and MS.soldAnywhere(10620) and not MS.soldAnywhere(592) and not MS.soldAnywhere(259))
  local slot = C_Item.GetItemInfoInstant
  C_Item.GetItemInfoInstant = function(id) return id, "", "", "INVTYPE_CHEST" end
  check("gear stays (it can be listed as \"of the Bandit\")", BQ.queue()[1].id == 4407)
  C_Item.GetItemInfoInstant = slot
  C_AuctionHouse.GetItemKeyInfo, GetTime, MarginAuction.normal = info, gt, normal
  MS.clear()
end
-- 12/23: an ask that got no answer is asked again by the next click after a second, and two answers buy once
do
  fireAll("AUCTION_HOUSE_CLOSED")
  local gt, t, ready, asks = GetTime, 95000, true, 0
  GetTime = function() return t end
  C_AuctionHouse.IsThrottledMessageSystemReady = function() return ready end
  C_AuctionHouse.StartCommoditiesPurchase = function() asks = asks + 1 end
  local bought = 0
  C_AuctionHouse.ConfirmCommoditiesPurchase = function() bought = bought + 1 end
  LISTINGS[2589] = { { unitPrice = 100, quantity = 50 } }
  MS.add("MARGIN1;house=113;buy=2589x1") fireAll("AUCTION_HOUSE_SHOW") MarginAuction.redraw()
  t = t + 1 BQ.tick() fireAll("COMMODITY_SEARCH_RESULTS_UPDATED", 2589) t = t + 1
  ready = false BQ.click() ready = true fireAll("AUCTION_HOUSE_THROTTLED_SYSTEM_READY")
  check("an early click isn't sent later on its own", asks == 0, asks)
  BQ.click()
  check("the next one is, from the click", asks == 1, asks)
  t = t + 0.5 BQ.click()
  check("half a second on: still waiting for that one", asks == 1, asks)
  t = t + 0.6 BQ.click()
  check("over a second with no answer: the click asks again", asks == 2, asks)
  fireAll("COMMODITY_PRICE_UPDATED", 100, 100) fireAll("COMMODITY_PRICE_UPDATED", 100, 100)
  check("two answers, one purchase", bought == 1, bought)
  fireAll("COMMODITY_PURCHASE_SUCCEEDED")
  GetTime = gt
  MS.clear()
end
-- 12/28: a click that finds the house busy holds the lookups back, so the next click gets through
do
  fireAll("AUCTION_HOUSE_CLOSED") MS.clear()
  local gt, t, ready = GetTime, 90000, true
  GetTime = function() return t end
  C_AuctionHouse.IsThrottledMessageSystemReady = function() return ready end
  for id = 2589, 2592 do LISTINGS[id] = { { unitPrice = 100, quantity = 50 } } end
  MS.add("MARGIN1;house=113;buy=2589x1,2590x1,2591x1,2592x1")
  fireAll("AUCTION_HOUSE_SHOW") MarginAuction.redraw()
  t = t + 1 BQ.tick()
  fireAll("COMMODITY_SEARCH_RESULTS_UPDATED", BQ.queue()[1].id)   -- the first is priced, the rest aren't
  local n, asks = #SEARCHES, 0
  C_AuctionHouse.StartCommoditiesPurchase = function() asks = asks + 1 end
  ready = false BQ.click() ready = true
  t = t + 1 BQ.tick() t = t + 1 BQ.tick()
  check("two seconds after a click the house was busy for: no lookups", #SEARCHES == n and asks == 0, #SEARCHES - n)
  BQ.click()
  check("the next click buys", asks == 1, asks)
  MS.cancel()
  t = t + 10 BQ.tick()
  check("the lookups go on afterwards", #SEARCHES == n + 1, #SEARCHES - n)
  GetTime = gt
  MS.clear()
end
done()
