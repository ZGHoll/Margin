-- Quick post window (1.7.20): one fixed button posts straight to the auction house, the next item takes its place;
-- prices looked up ahead in the background; rows tinted by quality, click to post next, right-click to skip.
dofile((arg[0]:match("^(.*)/") or ".") .. "/setup.lua")
MarginScannerDB.gold.house = "1:113"
BAGS = { [0] = { { itemID = 10620, stackCount = 20 }, { itemID = 2589, stackCount = 6 }, { itemID = 2447, stackCount = 1, isBound = true } },
  [1] = { { itemID = 2770, stackCount = 2 } } }
C_Container = { GetContainerNumSlots = function(b) return #(BAGS[b] or {}) end,
  GetContainerItemInfo = function(b, sl) return (BAGS[b] or {})[sl] end }
ItemLocation = { CreateFromBagAndSlot = function(_, b, sl) return { bag = b, slot = sl } end }
C_Item.GetItemID = function() return nil end   -- the slot check is tested on its own below
GT = 1000
local posts, searches = {}, {}
C_AuctionHouse = C_AuctionHouse or {}
local AH = C_AuctionHouse
AH.GetItemCommodityStatus = function() return 2 end
AH.GetAvailablePostCount = function(loc) local s = BAGS[loc.bag][loc.slot] return s and s.stackCount or 0 end
AH.CalculateCommodityDeposit = function(_, _, q) return 15 * q end
AH.IsThrottledMessageSystemReady = function() return true end
AH.MakeItemKey = function(id) return { itemID = id } end
AH.SendSearchQuery = function(key) searches[#searches + 1] = key.itemID end
local browsed
AH.SearchForItemKeys = function(keys) browsed = {} for _, k in ipairs(keys) do browsed[#browsed + 1] = k.itemID end end
AH.HasFullBrowseResults = function() return true end
AH.PostCommodity = function(loc, dur, qty, price) posts[#posts + 1] = { loc = loc, qty = qty, price = price, dur = dur } end
SELL:Show()
fireAll("BAG_UPDATE_DELAYED")
MarginAuction.redraw()
local SQ = MarginSellQueue
local W = SQ.window()
check("window shows on the Sell tab", W and W.shown)
check("old bags section stays hidden", not PANEL.bags.shown)
check("same width as the Margin panel", W:GetWidth() == MarginAuction.panelWidth(), W:GetWidth())
W.info:SetWidth(2000)   -- (the mock counts a coin icon as its letters)
SELL:Hide()
MarginAuction.redraw()
check("there on the other tabs too", W.shown)
SELL:Show()
MarginAuction.redraw()
local q = SQ.queue()
check("most valuable first, cheap and soulbound left out", #q == 2 and q[1].id == 10620 and q[2].id == 2589, #q)
check("waits for a price lookup at first", W.button.text.text == "Checking price...", W.button.text.text)
SQ.tick()
-- 8 Dec: one search for the whole list (not one item after another)
check("one search for every item on the list", browsed and #browsed == 2 and #searches == 0, browsed and #browsed)
-- it comes back: Thorium listed (MarginHouse reads its price), the copper ore nowhere: both known
local oldBrowse = AH.GetBrowseResults
AH.GetBrowseResults = function() return { { itemKey = { itemID = 10620 }, minPrice = 15037 } } end
fireAll("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
AH.GetBrowseResults = oldBrowse
SQ.tick()
check("both priced from that one search, no more lookups", #searches == 0 and MarginHouse.seenAt[2589] ~= nil, #searches)
-- the lowest Thorium listing comes back (1g 50s 37c): post at the same price, in whole silver
MarginHouse.setLow(10620, 15037)
SQ.refresh()
check("button names the stack and price", W.button.text.text == "Post 20 for 30g", W.button.text.text)
do   -- 12/28/2026: the same price as the lowest one, never under it (a silver less gains nothing: equal prices sell newest first)
  local n = MarginAuction.normal(10620)
  for _, low in ipairs({ 15000, 15100, 16200 }) do MarginHouse.setLow(10620, low) check("matches the lowest: " .. low, SQ.priceFor(10620) == low, SQ.priceFor(10620)) end
  MarginHouse.setLow(10620, math.floor(n * 0.79)) check("far under its usual price: not followed", SQ.priceFor(10620) == math.floor(n / 100) * 100, SQ.priceFor(10620))
  MarginHouse.setLow(10620, math.ceil(n * 1.51)) check("far over it: not followed either", SQ.priceFor(10620) == math.floor(n / 100) * 100, SQ.priceFor(10620))
  MarginHouse.setLow(10620, 15037) SQ.refresh()
end
do   -- no room for all of it: the deposit in whole silver, then no deposit, never "..."
  local all, silver, none = "Lowest 1 · you 1 · deposit 4s 80c", "Lowest 1 · you 1 · deposit 5s", nil
  local len = function(t) local r = CreateFrame("Frame"):CreateFontString() r:SetText(t) return r:GetStringWidth() end
  W.own.set:Hide()   -- (its room is measured on its own, in test_ownprice.lua)
  W.info:SetWidth(len(all)) check("deposit: in full with room", SQ.fits(W, all, silver) == all)
  W.info:SetWidth(len(all) - 1) check("deposit: whole silver with less", SQ.fits(W, all, silver) == silver)
  W.info:SetWidth(len(silver) - 1) check("deposit: gone with none", SQ.fits(W, all, silver) == none)
  W.info:SetWidth(2000)
end
check("info line shows the lowest and deposit", tostring(W.info.text.text):find("Lowest", 1, true) ~= nil and tostring(W.info.text.text):find("deposit", 1, true) ~= nil, W.info.text.text)
check("the item up now is the first, on the bar", W.rows[1].entry.id == 10620 and W.rows[1].bar.on and W.rows[2].entry.id == 2589)
W.button.scripts.OnClick(W.button)
check("posts straight to the auction house", #posts == 1 and posts[1].qty == 20 and posts[1].price == 15000 and posts[1].dur == 2, posts[1] and posts[1].price)
check("button waits while posting", W.button.text.text == "Posting...")
check("the gold line runs while it does", W.button.waiting and W.button.line.shown)
W.button.scripts.OnClick(W.button)
check("a second click mid-post does nothing", #posts == 1)
local noted = {}
local note0 = MarginUndercut.notePosted
MarginUndercut.notePosted = function(...) noted[#noted + 1] = { ... } return note0(...) end
fireAll("AUCTION_HOUSE_AUCTION_CREATED")
check("posted total counts it", SQ.state().total == 300000, SQ.state().total)
check("your auctions hear of it at once", #noted == 1 and noted[1][1] == 10620 and noted[1][2] == 20 and noted[1][3] == 15000 and noted[1][4] == 1, noted[1] and noted[1][3])
MarginUndercut.notePosted = note0
q = SQ.queue()
check("next item slides into place", q[1].id == 2589 and W.rows[1].entry.id == 2589)
-- priced by the one search (none listed: Margin's price): ready at once, no wait
check("next item ready at once", W.button.text.text:find("^Post 6 for") ~= nil, W.button.text.text)
check("and the line is gone", W.button.waiting == false and not W.button.line.shown)
-- rows: right-click skips, click moves to the front
BAGS[0][1] = nil   -- Thorium sold out of the bags
MarginAuction.bagsChanged()
BAGS[1][2] = { itemID = 2447, stackCount = 10 }   -- Peacebloom (not bound)
MarginAuction.bagsChanged()
SQ.refresh()
q = SQ.queue()
local silkRow
for i = 1, 7 do local en = rawget(W.rows[i], "entry") if type(en) == "table" and en.id == 2447 then silkRow = W.rows[i] end end
if silkRow then
  silkRow.scripts.OnClick(silkRow, "LeftButton")
  check("click a row: it's up next", SQ.queue()[1].id == 2447, SQ.queue()[1].id)
  W.rows[1].scripts.OnClick(W.rows[1], "RightButton")
  check("right-click: skipped this visit", SQ.queue()[1].id ~= 2447)
else
  check("silk row present", false)
end
-- snappy: a price known from earlier this visit posts with no wait; a busy auction house holds the button
MarginHouse.setLow(2589, 40)
SQ.refresh()
check("known price: ready at once", SQ.ready(SQ.queue()[1]))
AH.IsThrottledMessageSystemReady = function() return false end
check("house busy: button waits", not SQ.ready(SQ.queue()[1]))
GT = GT + 3
check("busy for more than 2 seconds: goes anyway", SQ.ready(SQ.queue()[1]))
AH.IsThrottledMessageSystemReady = function() return true end
-- the item up now has its price: no lookups that would keep the house busy while you click
local before = #searches
SQ.prefetch(SQ.queue())
check("lookups stand aside while the button is ready", #searches == before)
-- the same size as the Margin panel, so it lines up under it (the panel is scaled with the auction house)
do
  local panel = _G.MarginToolsAuctionStrip
  panel.GetEffectiveScale = function() return 1.2 end
  UIParent.GetEffectiveScale = function() return 1 end
  local scaled
  W.SetScale = function(_, v) scaled = v end
  W.GetScale = function() return 1 end
  SQ.refresh()
  check("sell window matches the panel's size", scaled and math.abs(scaled - 1.2) < 0.001, scaled)
  W.SetScale, W.GetScale = nil, nil
end
-- the slot holds something else now (bags moved): nothing is posted
do
  local oldGet, oldExist = C_Item.GetItemID, C_Item.DoesItemExist
  C_Item.GetItemID = function(loc) return loc and loc.bag and 99999 end
  C_Item.DoesItemExist = function() return true end
  local s0 = SQ.state().posting
  local okPost = SQ.post()
  check("slot holds another item: not posted", okPost == false and SQ.state().posting == s0)
  C_Item.GetItemID, C_Item.DoesItemExist = oldGet, oldExist
end
-- the button never moves: it sits at the top, under the title, and the list grows down below it (the window
-- hangs from its top edge and just gets shorter)
do
  local UIx = SQ.ui
  local heights = {}
  W.SetHeight = function(self, h) rawset(self, "_h", h) end
  W.GetHeight = function(self) return rawget(self, "_h") or 0 end
  for _, n in ipairs({ 6, 3, 1 }) do
    local q = {}
    for k = 1, n do q[k] = { label = "Row " .. k, color = { 1, 1, 1 } } end
    UIx.drawRows(W, q, function() return 1 end, function() return "1g" end)
    heights[#heights + 1] = rawget(W, "_h") or -1
  end
  -- 8 Dec: a tab of the auction house window keeps one height as items go (no resizing, nothing jumps)
  check("one height as items go", heights[1] == heights[2] and heights[2] == heights[3] and heights[1] == MarginSellQueue.tabHeight(W),
    table.concat(heights, ","))
  local bp = rawget(W.button, "point")
  check("the button hangs from the top", bp and tostring(bp[1]):find("^TOP") ~= nil and (bp[3] or 0) < 0, bp and bp[1])
  local rp = rawget(W.rows[1], "point")
  check("the next item sits right under it, the list below", rp and rp[1] == "TOPRIGHT" and rp[3] == "BOTTOMRIGHT", rp and rp[1])
  local r1 = W.rows[1]
  check("the next row is on the bar, no frame and no NEXT tag", r1.bar and r1.bar.on and rawget(r1, "ring") == nil and rawget(r1, "tagText") == nil and W.rows[2].bar == false)
  W.SetHeight, W.GetHeight = nil, nil
end
-- leaving the auction house resets the visit
fireAll("AUCTION_HOUSE_CLOSED")
check("closing resets", SQ.state().total == 0 and not W.shown)
-- turned off: the old section comes back
-- 8 Dec: the game asks "confirm this?" instead of posting: Margin confirms from the same click
do
  fireAll("AUCTION_HOUSE_CLOSED")
  fireAll("AUCTION_HOUSE_SHOW")
  fireAll("BAG_UPDATE_DELAYED")
  MarginAuction.redraw()
  local confirmed
  local oldPost = AH.PostCommodity
  AH.PostCommodity = function(loc, dur, qty, price) posts[#posts + 1] = { qty = qty, price = price } return true end
  AH.ConfirmPostCommodity = function(loc, dur, qty, price) confirmed = { qty = qty, price = price } end
  local e = SQ.queue()[1]
  if e then MarginHouse.setLow(e.id, 15037) end
  SQ.refresh()
  local n = #posts
  SQ.post()
  check("the game asks: Margin doesn't answer for you", #posts == n + 1 and confirmed == nil and W.button.text.text == "Confirm post",
    W.button.text.text)
  SQ.post()
  check("your next click is the yes", confirmed ~= nil, confirmed and confirmed.price)
  -- a vendor pays more than it sells for: the first click only warns
  do
    fireAll("AUCTION_HOUSE_AUCTION_CREATED")
    local e2 = SQ.queue()[1]
    if e2 then
      local oldInfo = GetItemInfo
      GetItemInfo = function(id) if id == e2.id then return "x", nil, 2, 1, 1, "", "", 20, "", 1, 10000000 end return oldInfo(id) end
      AH.PostCommodity = function(loc, dur, qty, price) posts[#posts + 1] = { qty = qty, price = price } end
      SQ.refresh()
      local m = #posts
      SQ.post()
      check("below vendor: first click warns, posts nothing", #posts == m and W.button.text.text == "Post anyway", W.button.text.text)
      SQ.post()
      check("below vendor: Post anyway posts", #posts == m + 1)
      GetItemInfo = oldInfo
      fireAll("AUCTION_HOUSE_AUCTION_CREATED")
    else
      check("an item to test the vendor warning", false)
    end
  end
  -- the house says no: the button is free again at once
  fireAll("AUCTION_HOUSE_POST_ERROR")
  check("post error: not stuck on Posting", SQ.state().posting == nil)
  AH.PostCommodity = oldPost
  -- an item that never gets an answer is looked up at most twice this visit
  local sent = 0
  local oldQ = AH.SendSearchQuery
  AH.SendSearchQuery = function() sent = sent + 1 end
  MarginHouse.seenAt = {}
  local gt = GetTime
  local t0 = gt()
  for k = 1, 20 do GetTime = function() return t0 + k * 4 end SQ.tick() end
  GetTime = gt
  AH.SendSearchQuery = oldQ
  check("lookups per item capped", sent <= 2 * #SQ.queue(), sent)
end
-- 8 Dec, snappy: the house ready again counts the post as done; its late "created" isn't counted twice
do
  fireAll("AUCTION_HOUSE_CLOSED")
  fireAll("AUCTION_HOUSE_SHOW")
  fireAll("BAG_UPDATE_DELAYED")
  MarginAuction.redraw()
  local e = SQ.queue()[1]
  if e then MarginHouse.setLow(e.id, 15037) end
  SQ.refresh()
  local gt = GetTime
  local t0 = gt()
  SQ.post()
  GetTime = function() return t0 + 0.2 end
  fireAll("AUCTION_HOUSE_THROTTLED_SYSTEM_READY")
  check("ready again: next click free", SQ.state().posting == nil)
  local total = SQ.state().total
  fireAll("AUCTION_HOUSE_AUCTION_CREATED")
  check("late created not counted twice", SQ.state().total == total, SQ.state().total)
  GetTime = gt
end
-- 12/16: a slow server. No answer in 2.5 s frees the button, but a "created" that still comes is counted in Posted;
-- a late refusal isn't; after 30 s it's forgotten.
do
  local function visit()
    fireAll("AUCTION_HOUSE_CLOSED") fireAll("AUCTION_HOUSE_SHOW") fireAll("BAG_UPDATE_DELAYED")
    MarginAuction.redraw()
    local e = SQ.queue()[1]
    if e then MarginHouse.setLow(e.id, 15037) end
    SQ.refresh()
  end
  local gt = GetTime
  local t0 = gt()
  visit()
  GetTime = function() return t0 end
  local posted = SQ.post()
  check("slow: the post goes out", posted == true)
  GetTime = function() return t0 + 3 end
  SQ.tick()
  check("slow: no answer in 2.5 s frees the button, nothing counted yet", SQ.state().posting == nil and SQ.state().late == 1 and SQ.state().total == 0, SQ.state().total)
  fireAll("AUCTION_HOUSE_AUCTION_CREATED")
  check("slow: the late \"created\" counts it in Posted", SQ.state().total > 0 and SQ.state().late == 0, SQ.state().total)
  local total = SQ.state().total
  fireAll("AUCTION_HOUSE_AUCTION_CREATED")
  check("slow: a stray \"created\" counts nothing", SQ.state().total == total)
  -- a late refusal: never counted
  visit()
  GetTime = function() return t0 + 10 end
  SQ.post()
  GetTime = function() return t0 + 13 end
  SQ.tick()
  fireAll("AUCTION_HOUSE_POST_ERROR")
  check("slow: a late refusal drops it", SQ.state().late == 0 and SQ.state().total == 0, SQ.state().total)
  -- a new post on its way, then the old one's "created": the old one is counted, the new one still waits
  visit()
  GetTime = function() return t0 + 20 end
  SQ.post()
  GetTime = function() return t0 + 23 end
  SQ.tick()
  MarginAuction.bagsChanged() SQ.refresh()
  local second = SQ.post()
  fireAll("AUCTION_HOUSE_AUCTION_CREATED")
  check("slow: the older post's answer counts the older post", SQ.state().total > 0 and (not second or SQ.state().posting ~= nil), SQ.state().total)
  -- 30 s with no answer: forgotten
  visit()
  GetTime = function() return t0 + 40 end
  SQ.post()
  GetTime = function() return t0 + 43 end SQ.tick()
  GetTime = function() return t0 + 80 end SQ.tick()
  check("slow: forgotten after 30 s", SQ.state().late == 0)
  fireAll("AUCTION_HOUSE_AUCTION_CREATED")
  check("slow: an answer after that counts nothing", SQ.state().total == 0, SQ.state().total)
  GetTime = gt
end
-- 12/16: the deposit is asked once per item and stack, not on every redraw (10 a second); a bag change asks again
do
  local asked = 0
  local oc, oi = AH.CalculateCommodityDeposit, AH.CalculateItemDeposit
  AH.CalculateCommodityDeposit = function() asked = asked + 1 return 1500 end
  AH.CalculateItemDeposit = function() asked = asked + 1 return 1500 end
  fireAll("AUCTION_HOUSE_CLOSED") fireAll("AUCTION_HOUSE_SHOW") fireAll("BAG_UPDATE_DELAYED")
  MarginAuction.redraw()
  local e = SQ.queue()[1]
  if e then MarginHouse.setLow(e.id, 15037) end
  SQ.refresh()
  local first = asked
  for _ = 1, 10 do SQ.refresh() end
  check("deposit: asked, then not again for ten redraws", first >= 1 and asked == first, asked)
  check("deposit: shown", (W.info.text.text or ""):find("deposit") ~= nil, W.info.text.text)
  local before = asked
  fireAll("BAG_UPDATE_DELAYED")
  SQ.refresh()
  check("deposit: a bag change asks again", asked > before, asked)
  AH.CalculateCommodityDeposit, AH.CalculateItemDeposit = oc, oi
end
-- Triple check (8 Dec): a Confirm post is for its own item only
do
  fireAll("AUCTION_HOUSE_CLOSED") fireAll("AUCTION_HOUSE_SHOW") fireAll("BAG_UPDATE_DELAYED")
  MarginAuction.redraw()
  local confirmed
  local oldPost = AH.PostCommodity
  AH.PostCommodity = function() posts[#posts + 1] = {} return true end
  AH.ConfirmPostCommodity = function(loc, dur, qty, price) confirmed = price end
  for _, x in ipairs(SQ.queue()) do MarginHouse.setLow(x.id, 15037) end
  SQ.refresh()
  local first = SQ.queue()[1]
  SQ.post()
  check("confirm: asked", W.button.text.text == "Confirm post", W.button.text.text)
  W.rows[1].scripts.OnClick(W.rows[1], "RightButton")   -- skip that item
  check("skipped: no Confirm post for the next item", W.button.text.text ~= "Confirm post" and SQ.queue()[1].id ~= first.id, W.button.text.text)
  SQ.post()   -- (posts the next item, which asks again)
  check("the skipped item is never confirmed", confirmed == nil)
  -- the slot now holds another item: the yes posts nothing
  local nxt = SQ.queue()[1]
  local oldID = C_Item.GetItemID
  C_Item.GetItemID = function() return 99999 end
  SQ.post()
  check("slot changed: the yes posts nothing", confirmed == nil)
  C_Item.GetItemID = oldID
  AH.PostCommodity = oldPost
end
-- two posts counted early, their "created" in any order: nothing counted twice or dropped; a refusal goes back
do
  fireAll("AUCTION_HOUSE_CLOSED") fireAll("AUCTION_HOUSE_SHOW") fireAll("BAG_UPDATE_DELAYED")
  MarginAuction.redraw()
  for _, x in ipairs(SQ.queue()) do MarginHouse.setLow(x.id, 15037) end
  SQ.refresh()
  local gt = GetTime
  local t0 = gt()
  local q0 = SQ.queue()
  SQ.post()
  GetTime = function() return t0 + 0.2 end
  fireAll("AUCTION_HOUSE_THROTTLED_SYSTEM_READY")
  local t1 = SQ.state().total
  SQ.refresh()
  SQ.post()
  GetTime = function() return t0 + 0.4 end
  fireAll("AUCTION_HOUSE_THROTTLED_SYSTEM_READY")
  local t2 = SQ.state().total
  check("two posts counted early", t2 > t1 and t1 > 0)
  fireAll("AUCTION_HOUSE_AUCTION_CREATED")
  fireAll("AUCTION_HOUSE_AUCTION_CREATED")
  check("both late created: not counted again", SQ.state().total == t2, SQ.state().total)
  -- a third, refused by an auction house error message: back on the list, total back down
  SQ.refresh()
  if SQ.queue()[1] then
    SQ.post()
    GetTime = function() return t0 + 0.6 end
    fireAll("AUCTION_HOUSE_THROTTLED_SYSTEM_READY")
    local t3 = SQ.state().total
    fireAll("UI_ERROR_MESSAGE", 1, "You don't have enough money for the deposit.")
    check("refused by message: total back down", SQ.state().total < t3, SQ.state().total)
    -- an error that isn't the auction house's changes nothing
    local t4 = SQ.state().total
    fireAll("UI_ERROR_MESSAGE", 1, "You are moving.")
    check("unrelated error: ignored", SQ.state().total == t4 and SQ.state().note ~= "You are moving.")
  end
  GetTime = gt
end
-- while the one browse search is out, the items in it wait for it (not posted at Margin's price a moment early)
do
  fireAll("AUCTION_HOUSE_CLOSED") fireAll("AUCTION_HOUSE_SHOW") fireAll("BAG_UPDATE_DELAYED")
  MarginAuction.redraw()
  MarginHouse.seenAt = {}
  local gt = GetTime
  local t0 = gt()
  SQ.tick()   -- the browse search goes out
  GetTime = function() return t0 + 1 end
  check("browse out: waits for it", not SQ.ready(SQ.queue()[1]))
  GetTime = function() return t0 + 3.5 end
  check("browse lost: goes on after 3 s", SQ.ready(SQ.queue()[1]))
  GetTime = gt
end
-- the auction house's cut: 15% at Blackwater (Booty Bay, Gadgetzan, Everlook), 5% elsewhere
do
  local old = C_Map.GetBestMapForUnit
  local oldInfo = C_Map.GetMapInfo
  C_Map.GetBestMapForUnit = function() return 1453 end
  check("faction house: 5%", MarginAuction.cut() == 0.05)
  C_Map.GetBestMapForUnit = function() return 9001 end   -- a city map inside Tanaris
  C_Map.GetMapInfo = function(m) if m == 9001 then return { parentMapID = 1446 } end end
  check("Gadgetzan: 15%", MarginAuction.cut() == 0.15)
  -- a vendor price just under the faction-house line: Blackwater warns, a faction house doesn't
  local each = 10000
  local oldInfo2 = GetItemInfo
  GetItemInfo = function(id) if id == 777 then return "x", nil, 1, 1, 1, "", "", 20, "", 1, 9000 end return oldInfo2(id) end
  check("Blackwater: under vendor after its cut", SQ.belowVendor(777, each) == true)
  C_Map.GetBestMapForUnit = function() return 1453 end
  check("faction house: not under vendor", SQ.belowVendor(777, each) == false)
  GetItemInfo = oldInfo2
  C_Map.GetBestMapForUnit, C_Map.GetMapInfo = old, oldInfo
end
do   -- (12/29/2026) an item in several versions ("of the Bear"): its lowest price is the cheapest version's, not the last row's
  local was, rows = AH.GetBrowseResults, nil
  AH.GetBrowseResults = function() return rows end
  local function low(...) rows = {} for i, p in ipairs({ ... }) do rows[i] = { itemKey = { itemID = 15210, itemSuffix = i }, minPrice = math.abs(p), totalQuantity = 1, containsOwnerItem = p < 0 } end
    fireAll("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED") return MarginHouse.lowest[15210] end
  check("several versions: the cheapest that isn't yours is the lowest", low(9000, -4000, 88000) == 9000, MarginHouse.lowest[15210])
  check("...in any order, and one with none listed doesn't count", low(88000, 0, 9000) == 9000 and low(0, 7000) == 7000, MarginHouse.lowest[15210])
  check("...none of them listed: no price", low(0, 0) == nil, MarginHouse.lowest[15210])
  check("one version, as before", low(5000) == 5000)
  AH.GetBrowseResults = was
end
-- 12/23/2026, timed in game: items whose cheapest listing is your own need a look of their own; looked up as each came up,
-- it cost about a second and a lost click each. Now they're looked up before you start, never while you're about to click.
do   -- (12/29/2026) an item in several versions ("of the Bear"): its lowest price is the cheapest version's, not the last row's
  local was = AH.GetBrowseResults
  AH.GetBrowseResults = function() return { { itemKey = { itemID = 15210, itemSuffix = 1 }, minPrice = 9000, totalQuantity = 2 },
    { itemKey = { itemID = 15210, itemSuffix = 2 }, minPrice = 4000, totalQuantity = 1, containsOwnerItem = true },
    { itemKey = { itemID = 15210, itemSuffix = 3 }, minPrice = 88000, totalQuantity = 1 } } end
  fireAll("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
  check("several versions: the cheapest that isn't yours is the lowest", MarginHouse.lowest[15210] == 9000, MarginHouse.lowest[15210])
  check("several versions: counted together", MarginHouse.total[15210] and MarginHouse.total[15210][1] == 4, MarginHouse.total[15210] and MarginHouse.total[15210][1])
  AH.GetBrowseResults = was
end
do
  fireAll("AUCTION_HOUSE_CLOSED") fireAll("AUCTION_HOUSE_SHOW")
  BAGS = { [0] = { { itemID = 10620, stackCount = 20 }, { itemID = 2589, stackCount = 6 }, { itemID = 2447, stackCount = 10 } } }
  MarginAuction.bags.posted, MarginAuction.bags.skipped = {}, {} MarginAuction.bagsChanged()
  MarginHouse.lowest, MarginHouse.seenAt, MarginHouse.clicked = {}, {}, nil
  local oldTime, w, on = time, SQ.window(), false
  w.button.IsMouseOver = function() return on end
  GT = GT + 100
  SQ.refresh() SQ.tick()
  local list = {}
  for _, e in ipairs(SQ.queue()) do list[#list + 1] = e.id end
  check("three to post", #list == 3, #list)
  -- the one search comes back: the first has someone else's price, the other two only yours
  local was = AH.GetBrowseResults
  AH.GetBrowseResults = function() return { { itemKey = { itemID = list[1] }, minPrice = 15000 },
    { itemKey = { itemID = list[2] }, minPrice = 700, containsOwnerItem = true }, { itemKey = { itemID = list[3] }, minPrice = 700, containsOwnerItem = true } } end
  fireAll("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
  AH.GetBrowseResults = was
  local n = #searches
  on = true SQ.tick()
  check("the mouse on the button: no lookups", #searches == n)
  on = false MarginHouse.clicked = GT - 1 SQ.tick()
  check("just clicked: none either", #searches == n)
  local key = GetBindingKey
  MarginHouse.clicked = nil GetBindingKey = function() return "F" end SQ.tick()
  check("posting with a key: none", #searches == n)
  GetBindingKey = key SQ.tick()
  check("otherwise the next one's looked up ahead", #searches == n + 1 and searches[#searches] == list[2], searches[#searches])
  SQ.tick()
  check("not twice", searches[#searches] ~= list[2] or #searches == n + 1)
  MarginHouse.setLow(list[2], 700) SQ.tick()
  check("then the one after it", #searches == n + 2 and searches[#searches] == list[3], #searches - n)
  MarginHouse.setLow(list[3], 700) GT = GT + 10 SQ.tick()
  check("and no more", #searches == n + 2)
end
-- a scan's pages keep the house busy again and again: the button stays as it is (Zach, 12/28/2026: "constantly flashing")
do
  local AH, SC = C_AuctionHouse, MarginScan
  local was, reading = AH.IsThrottledMessageSystemReady, SC.reading
  GT = GT + 5 SQ.tick()
  local text = SQ.window().button.text.text
  check("scan: Post is up to begin with", text:find("^Post") ~= nil, text)
  AH.IsThrottledMessageSystemReady = function() return false end
  SC.reading = function() return true end
  SQ.refresh()
  check("scan: a page on its way doesn't change the button", SQ.window().button.text.text == text, SQ.window().button.text.text)
  local before = MarginHouse.clicked
  check("scan: a click just then posts nothing", SQ.post() == false)
  check("...and says to click again", SQ.window().info.text.text:find("Click again", 1, true) ~= nil and MarginHouse.clicked == GT, SQ.window().info.text.text)
  SC.reading = reading
  SQ.refresh()
  check("your click found it busy: the price stays, the button waits", SQ.window().button.text.text == text and SQ.window().button.ready == false, SQ.window().button.text.text)
  GT = GT + 0.2 MarginHouse.quiet() SQ.refresh()
  check("busy with Margin's own question after that: it's yours", SQ.window().button.text.text == text and SQ.window().button.ready == true)
  AH.IsThrottledMessageSystemReady = was GT = GT + 5 SQ.refresh()
end
MarginScannerDB.gold.sellQueue = false
fireAll("AUCTION_HOUSE_SHOW")
MarginAuction.redraw()
check("off: no window", not (SQ.window().shown))
done()
