-- Margin Tools: Buy your list, the quick way (1.7.21). The same window as Sell your bags (MarginSellQueue.lua),
-- under the Margin panel at the auction house, for your shopping list (MarginShop.lua): what you still need, each
-- row tinted by quality, the item you're buying at the bottom right above one gold button that never moves.
-- Prices ready ahead: when the auction house opens, Margin looks up every item on the list in the background, in
-- order, and works out what the amount you still need will cost from the cheapest listings (rows show "~43g").
-- One click an item (8 Dec): "Buy 40 for ~43g" asks for the exact price, and when it comes back at what the
-- listings showed, it's bought then and there (BQ.onPrice). The next item slides into place. If the exact price is
-- over what was looked up (cheap listings sold), the button turns into "Confirm 43g 07s" (or "Confirm anyway", in
-- orange, when it's well over) and waits for a second click.
-- What doesn't stack (schematics, patterns, recipes, gear) is sold listing by listing: the cheapest one is on the button
-- with its exact price, and the click buys it (12/21; before, the button only opened the listings). With no usual price
-- to go by, or well over it, a second click is asked for. Nothing found (gear with a random name): opens the listings.
-- Rows: click to buy it next; right-click to skip it this visit. Key: Key Bindings > Margin Tools > Buy next.
-- Settings > Auction house > Quick buy window turns it off (the panel's shopping list returns).
local ns = select(2, ...)   -- Margin Tools' own table: what the files share, so none of it is global
ns.MarginBuyQueue = ns.MarginBuyQueue or {}
local BQ = ns.MarginBuyQueue

local BIND = "CLICK MarginToolsBuyButton:LeftButton"
_G["BINDING_NAME_" .. BIND] = "Buy next item (shopping list)"
local FRESH = 120           -- a cost older than two minutes is looked up again once you stop clicking (the exact
                            -- price is asked for at the click anyway, and checked against this)
local CALM = 3              -- no click for this long: you've stopped
local JUMP = 1.15           -- exact price this much over the looked-up one: say so

local function gdb() return ns.MarginGold and ns.MarginGold.db and ns.MarginGold.db() end
function BQ.on() if ns.MarginUI and ns.MarginUI.on and not ns.MarginUI.on("ah") then return false end local d = gdb() return not (d and d.buyQueue == false) end
local function MSh() return ns.MarginShop end
local function now() return GetTime and GetTime() or time() end

local win
local front, skipped = nil, {}
local est = {}              -- item id -> { total, low, got, at }: the cost of what you still need, from the listings
local none = {}             -- item id -> GetTime(): its search came back with nothing listed (it waits at the end)
local searched = {}         -- item id -> when Margin last asked
local spent = 0             -- gold spent this visit (copper)
local lastBought            -- the MarginShop.justBought already counted
local note
local lastClick = 0         -- GetTime() of the last click on the button
local early = -1e9          -- ... and of the last one that found it busy with a question of Margin's own
local missed = -1e9         -- ... and of the last one that found the house busy
local doneAt = 0            -- GetTime() when the last purchase was answered
local ROOM = 2              -- after a purchase the auction house is left to your next click for this long
local unsure = {}           -- item id -> true: a purchase of it got no answer; the next one waits for Confirm
local singles = {}          -- item id -> { { auction, price }, ... } cheapest first: what doesn't stack, from its own search
local check                 -- { id, auction, at }: a listing you're asked to click again for
local SINGLE_WAIT = 5       -- a single listing bought with no word back after this long
local RETRY = 1             -- an ask with no answer after this long: a click asks again (answers take 0.2 to 0.5 s, timed 12/23/2026)
local BUY_WAIT = 10         -- a purchase with no word back after this long: the button is freed (see BQ.tick)

-- Never listed at any auction house, and its own search here found nothing: left out of the window, and said once at the
-- end (Zach, 12/23/2026: Brilliant Mana Oil sat there with "Show listings"). Gear stays: "of the Bandit" can be listed.
local function notSold(id)
  if not none[id] or id == front then return false end
  local MS = MSh()
  if not (MS and MS.soldAnywhere) or MS.soldAnywhere(id) then return false end
  local slot = C_Item and C_Item.GetItemInfoInstant and select(4, C_Item.GetItemInfoInstant(id)) or ""
  return slot == "" or slot == "INVTYPE_NON_EQUIP_IGNORE" or slot == "INVTYPE_NON_EQUIP"
end

-- ---------------------------------------------------------------- the list
function BQ.queue()
  local MS = MSh()
  local l = MS and MS.list()
  if not l then return {} end
  local out = {}
  local MV = ns.MarginVendor
  BQ.atVendor, BQ.unsold = 0, {}   -- left for a vendor (2.0), and what no auction house sells: not bought here
  for _, e in ipairs(l.buy) do
    local need = MS.missing(e[1])
    if need > 0 and MV and MV.handles(e[1]) then BQ.atVendor = BQ.atVendor + 1
    elseif need > 0 and (notSold(e[1]) or ns.MarginItems and ns.MarginItems.own and ns.MarginItems.own(e[1])) then BQ.unsold[#BQ.unsold + 1] = e[1]
    elseif need > 0 and not skipped[e[1]] then out[#out + 1] = { id = e[1], need = need, want = e[2] } end
  end
  -- nothing listed for it: to the end, so the button goes to something you can buy (8 Dec: it sat on top)
  local listed, empty = {}, {}
  for _, x in ipairs(out) do
    if none[x.id] and x.id ~= front then empty[#empty + 1] = x else listed[#listed + 1] = x end
  end
  for _, x in ipairs(empty) do listed[#listed + 1] = x end
  out = listed
  if front then
    for i, x in ipairs(out) do
      if x.id == front then table.insert(out, 1, table.remove(out, i)) break end
    end
  end
  return out
end

-- What `need` of it costs from the cheapest listings (yours left out). From the last search results.
function BQ.costFrom(id, need)
  if singles[id] then
    local total, got = 0, 0
    for i, s in ipairs(singles[id]) do if i > need then break end total, got = total + s.price, got + 1 end
    if got == 0 then return nil end
    return { total = total, low = singles[id][1].price, got = got, at = now(), need = need }
  end
  local AH = C_AuctionHouse
  if not (AH and AH.GetNumCommoditySearchResults and AH.GetCommoditySearchResultInfo) then return nil end
  local n = AH.GetNumCommoditySearchResults(id) or 0
  local left, total, low = need, 0, nil
  for i = 1, n do
    local r = AH.GetCommoditySearchResultInfo(id, i)
    if r and r.unitPrice then
      local avail = (r.quantity or 0) - (r.numOwnerItems or 0)
      if avail > 0 then
        low = low or r.unitPrice
        local take = math.min(left, avail)
        total = total + take * r.unitPrice
        left = left - take
        if left <= 0 then break end
      end
    end
  end
  if not low then return nil end
  return { total = total, low = low, got = need - left, at = now(), need = need }
end
-- The estimate for what you need now: when that changed since the search (some turned up in your bags, or the
-- list grew), it's worked out again from the same listings; if those are gone, a new search gets it.
local function estFor(x)
  local e = est[x.id]
  if e and e.need and x.need and e.need ~= x.need then
    local c = BQ.costFrom(x.id, x.need)
    if c then c.at = e.at   -- (as old as the listings it came from)
    elseif e.got and e.got > 0 and e.low then
      -- the listings are gone (a scan's search came in between): the same price each until they're looked up again, rather
      -- than none. Dearer than this by the time you buy still waits for your Confirm.
      local got = e.got < e.need and math.min(e.got, x.need) or x.need
      c = { total = math.ceil(e.total / e.got * got), low = e.low, got = got, at = -1e9, need = x.need }
    end
    est[x.id] = c
    e = c
  end
  return e
end

local function fresh(id) local e = est[id] return e and now() - e.at <= FRESH end
-- How many one click buys: what you still need, or every one listed when there are fewer than that (asking for more
-- than is listed gets no price back).
function BQ.qtyFor(x)
  if singles[x.id] then return 1 end
  local e = estFor(x)
  if e and e.got and e.got > 0 and e.got < x.need then return e.got end
  return x.need
end
-- A price well over the looked-up one: clicks in the first second after it shows are ignored, so a quick
-- double-click (or a held key) can't buy at the higher price before you've seen it.
local WARN_HOLD = 1.0
local function jumped(p, x)
  local e = estFor(x)
  return e and p.total and e.got >= p.qty and e.total > 0 and p.total > e.total * (p.qty / math.max(1, e.got)) * JUMP
end
local function isCommodity(id)
  local MS = MSh()
  return MS and MS.isCommodity and MS.isCommodity(id)
end

local function throttleReady()
  local AH = C_AuctionHouse
  if AH and AH.IsThrottledMessageSystemReady then
    local ok, r = pcall(AH.IsThrottledMessageSystemReady)
    if ok then return r ~= false end
  end
  return true
end

-- Down the list, one search at a time when the auction house will take one; not while a purchase is open
-- (a search then could lose the price you asked for).
function BQ.prefetch(q)
  local MS = MSh()
  if (MS and (MS.pending or MS.queued)) or not throttleReady() then return end
  -- The whole list, so every item is ready when it comes up (12/21: it was the next two only, and none while you
  -- clicked, so quick clicks ran out of prices). With the item up now priced, a lookup waits for half a second
  -- without a click and stays out of the way after a purchase (12/23/2026, timed: it went out the moment the house was
  -- free again, and held up the next click for 0.7 s); one that's only for a newer price waits until you've stopped.
  local t = now()
  local ahead = q[1] and est[q[1].id]
  if ahead and (t - lastClick < 0.5 or t - doneAt < ROOM) then return end
  -- your click found the house busy: it's kept free for the next one (12/28/2026, timed: three more lookups went out after
  -- such a click, and the one that bought came 3.7 seconds later)
  if ahead and t - missed < CALM then return end
  local calm = t - math.max(lastClick, doneAt) >= CALM
  if ns.MarginSellQueue and ns.MarginSellQueue.wantsHouse and ns.MarginSellQueue.wantsHouse() then return end
  local AH = C_AuctionHouse
  if not (AH and AH.SendSearchQuery and AH.MakeItemKey) then return end
  for _, x in ipairs(q) do
    local quiet = none[x.id] and t - none[x.id] < 60   -- nothing listed a minute ago: not asked again yet
    if (not est[x.id] or calm and not fresh(x.id)) and not quiet and (not searched[x.id] or t - searched[x.id] > 6) then
      searched[x.id] = t
      ns.MarginHouse.quiet()
      local sorts = { { sortOrder = (Enum and Enum.AuctionHouseSortOrder and Enum.AuctionHouseSortOrder.Price) or 0, reverseSort = false } }
      pcall(AH.SendSearchQuery, AH.MakeItemKey(x.id), sorts, true)
      return true
    end
  end
end

-- Something on the list has no price and was never asked for: a scan lets it go first.
function BQ.needsPrice()
  if not BQ.shouldShow() then return false end
  for _, x in ipairs(BQ.queue()) do if not (est[x.id] or none[x.id] or searched[x.id]) then return true end end
  return false
end

-- ---------------------------------------------------------------- buying
-- The first click asks for the exact price, from the click itself (on Forever an ask from a timer can go
-- unanswered). MarginShop's events fill in the price (state "ready") and finish the purchase.
function BQ.ask(x)
  local MS, AH = MSh(), C_AuctionHouse
  if not (MS and AH and AH.StartCommoditiesPurchase) then return false end
  if MS.pending and AH.CancelCommoditiesPurchase then pcall(AH.CancelCommoditiesPurchase) end
  local n = BQ.qtyFor(x)
  local p = { id = x.id, qty = n, state = "asking", at = now(), askedAt = now(), quick = true }
  MS.pending = p
  -- the unit price the listings showed goes with the ask (what the auction house expects, as its own window does)
  local e = estFor(x)
  local unit = e and e.total and e.total > 0 and math.ceil(e.total / math.max(1, n)) or nil
  local ok = pcall(AH.StartCommoditiesPurchase, x.id, n, unit)
  if ns.MarginHouse.time then ns.MarginHouse.time("buy", "sent", x.id, "stack") end
  if not ok then MS.pending = nil note = "Couldn't ask for a price. Right-click it to skip." end
  BQ.refresh()
  return ok
end

-- One click per purchase (8 Dec): the click asks for the exact price, and when it comes back no higher than the
-- listings showed (and you have the gold), it's bought right away; the auction house takes the confirm from its
-- answer. A price that went up waits for a second click on "Confirm anyway", as before.
function BQ.onPrice(p)
  local MS = MSh()
  if not (MS and p and p.quick and p.state == "ready" and MS.pending == p) then return end
  local x = BQ.queue()[1]
  if not (x and x.id == p.id and p.total) then return end
  local e = estFor(x)
  if e then
    if jumped(p, x) then return end
    if p.total > e.total * (p.qty / math.max(1, e.got)) * 1.02 + 1 then return end   -- dearer than shown: Confirm
    -- far cheaper than shown: maybe the late answer to an ask before, not this item's. You check, then Confirm
    if p.total < e.total * (p.qty / math.max(1, e.got)) * 0.5 then return end
  else
    -- no listings looked up yet: buy if it's no more than its normal price at your house (else Confirm)
    local normal = ns.MarginAuction and ns.MarginAuction.normal and ns.MarginAuction.normal(p.id)
    if not (normal and normal > 0 and p.total <= normal * p.qty * 1.05) then return end
  end
  if GetMoney and p.total > (GetMoney() or 0) then return end
  if unsure[p.id] then return end   -- the last purchase of it got no answer: you check, then Confirm
  MS.confirm()
end

-- What doesn't stack: the cheapest listing, at exactly the price on the button.
local DEAR = 1.25
local function single(x) return singles[x.id] and singles[x.id][1] end
-- Why this one wants a second look, or nil: no usual price to compare it with, or well over it.
local function wary(x, s)
  local normal = ns.MarginAuction and ns.MarginAuction.normal and ns.MarginAuction.normal(x.id)
  if not (normal and normal > 0) then return "No usual price known for it." end
  if s.price > normal * DEAR then return "That's " .. math.floor((s.price / normal - 1) * 100 + 0.5) .. "% over its usual price." end
end
local function lookAgain(id) singles[id], est[id], none[id], searched[id] = nil, nil, nil, nil end
function BQ.buySingle(x)
  local MS, AH = MSh(), C_AuctionHouse
  local p = MS.pending
  if p and p.id == x.id and p.single then
    if p.state == "buying" then return end
    MS.pending = nil   -- no word back last time: the listings are read again before another click can buy
    unsure[x.id], note = nil, nil
    lookAgain(x.id)
    BQ.prefetch(BQ.queue()) BQ.refresh() return
  end
  local s = single(x)
  if not s then
    if searched[x.id] and not none[x.id] and now() - searched[x.id] < 6 then return end   -- its listings are on their way
    if none[x.id] then MS.search(x.id) end   -- nothing Margin can read: its listings, to pick from yourself
    return
  end
  if not (AH and AH.PlaceBid) then MS.search(x.id) return end
  if BQ.onButton ~= s.auction then BQ.refresh() return end   -- another one just became the cheapest: you see it first
  if GetMoney and s.price > (GetMoney() or 0) then note = "Not enough gold for it." BQ.refresh() return end
  if wary(x, s) then
    if not (check and check.auction == s.auction) then check = { auction = s.auction, at = now() } BQ.refresh() return end
    if now() - check.at < WARN_HOLD then return end
  end
  if not throttleReady() then return end   -- (not kept for later: buying a listing has to come from the click itself)
  if p then MS.cancel() end
  check = nil
  if ns.MarginHouse.time then ns.MarginHouse.time("buy", "sent", x.id, "one listing") end
  MS.pending = { id = x.id, qty = 1, total = s.price, state = "buying", at = now(), buyAt = now(), single = s.auction }
  if not pcall(AH.PlaceBid, s.auction, s.price) then
    MS.pending = nil
    note = "Couldn't buy it from here."
    MS.search(x.id)
  end
  if ns.MarginUI.used then ns.MarginUI.used("buy") end
  BQ.refresh()
end
-- The auction house says it's yours (its event names the auction; "You won an auction" in chat counts too).
local function bought(auction)
  local MS = MSh()
  local p = MS and MS.pending
  local id, price
  for i, list in pairs(singles) do
    for k, s in ipairs(list) do if s.auction == auction then id, price = i, s.price table.remove(list, k) break end end
    if id then break end
  end
  if not id then return end   -- not from the list, or counted already
  if p and p.single == auction then MS.pending = nil end
  if ns.MarginHouse.time then ns.MarginHouse.time("buy", "done", id) end
  if MS.missing(id) > 0 then
    MS.noteBought(id, 1)
    MS.justBought = { id = id, qty = 1, total = price }
  end
  BQ.answered()
  local need = MS.missing(id)
  if need > 0 then est[id] = BQ.costFrom(id, need) if not est[id] then lookAgain(id) end end
  if ns.MarginAuction.redrawSoon then ns.MarginAuction.redrawSoon() end
end
function BQ.wonSingle()
  local p = MSh() and MSh().pending
  if p and p.single and p.state == "buying" then bought(p.single) end
end
-- It said no (someone was quicker, most likely): that listing goes, and the item is looked up again.
local function refused()
  local MS = MSh()
  local p = MS and MS.pending
  if not (p and p.single and p.state == "buying") then return end
  MS.pending = nil
  lookAgain(p.id)
  BQ.refresh()
  note = "That listing is gone. Looking for the next one..."
end
-- The listings of something that doesn't stack came in.
local function readSingles(key)
  local MS, AH = MSh(), C_AuctionHouse
  local id = type(key) == "table" and key.itemID
  if not (id and MS and MS.list() and AH.GetNumItemSearchResults and AH.GetItemSearchResultInfo) then return end
  if (key.itemSuffix or 0) ~= 0 or MS.missing(id) <= 0 then return end   -- ("of the Bandit": not what a list can ask for)
  local list = {}
  for i = 1, math.min(AH.GetNumItemSearchResults(key) or 0, 100) do
    local r = AH.GetItemSearchResultInfo(key, i)
    if r and r.auctionID and (r.buyoutAmount or 0) > 0 and (r.quantity or 1) == 1 and not r.containsOwnerItem and not r.containsAccountItem then
      list[#list + 1] = { auction = r.auctionID, price = r.buyoutAmount }
    end
  end
  table.sort(list, function(a, b) if a.price ~= b.price then return a.price < b.price end return a.auction < b.auction end)
  if note == "That listing is gone. Looking for the next one..." then note = nil end
  if #list == 0 then singles[id], est[id], none[id] = nil, nil, now() return end
  singles[id], none[id] = list, nil
  est[id] = BQ.costFrom(id, MS.missing(id))
end

function BQ.click()
  lastClick = now()
  local looked = ns.MarginHouse.looksFree()
  ns.MarginHouse.clicked = lastClick   -- (your auctions aren't asked for while you're clicking: MarginUndercut.lua)
  local MS = MSh()
  if MS and not MS.list() then if MS.open then MS.open() end return end   -- no list yet: paste one
  local q = BQ.queue()
  local x = q[1]
  if not (MS and x) then return end
  if ns.MarginHouse.time and not (MS.pending and MS.pending.id ~= x.id) then
    ns.MarginHouse.time("buy", "click", x.id, not throttleReady() and "the house was busy" or not est[x.id] and "no price yet" or nil)
  end
  if isCommodity(x.id) == false or singles[x.id] then BQ.buySingle(x) return end
  local p = MS.pending
  if p and p.id == x.id then
    if p.state == "ready" then
      if jumped(p, x) then
        p.warnAt = p.warnAt or now()
        if now() - p.warnAt < WARN_HOLD then return end
      end
      MS.confirm() BQ.refresh() return
    end
    if p.state == "click" then BQ.ask(x) return end
    -- still no answer though the house is free: the game may have ignored it, so this click asks again
    if p.state == "asking" and now() - p.askedAt > RETRY and throttleReady() then BQ.ask(x) return end
    return   -- asking or buying: wait
  end
  if none[x.id] and not est[x.id] then   -- nothing listed last time: look again
    none[x.id], searched[x.id] = nil, nil
    BQ.prefetch(q)
    BQ.refresh()
    return
  end
  -- Still busy: the button is grey, and the click that finds it free buys. (Until 12/23/2026 an early click was kept and
  -- sent on the house's "ready", but the game only answers an ask that comes straight from a click: 0 of 3 against 4 of 4
  -- in Zach's timings, and each one that went unanswered cost him 2 to 3 seconds.)
  if not throttleReady() then
    missed = lastClick
    if looked then early = lastClick BQ.refresh() end   -- (it looked free: say so)
    return
  end
  missed = -1e9
  BQ.ask(x)
end
-- The auction house answered about a purchase (MarginShop.lua): count it and show what's next right away.
local function count()
  local MS = MSh()
  local jb = MS and MS.justBought
  if jb and jb ~= lastBought then
    lastBought = jb
    doneAt = now()
    spent = spent + (jb.total or 0)
    est[jb.id] = nil
    if front == jb.id then front = nil end
  end
end
local rest = 0              -- nothing to look up: not checked again before this
function BQ.answered() count() rest = 0 BQ.refresh() end

function BQ.first(id) skipped[id] = nil front = id end   -- the next one on the button
-- ---------------------------------------------------------------- the window
local function rowClick(self, button)
  local x = self.entry
  if not x then return end
  local MS = MSh()
  if button == "RightButton" then
    if IsShiftKeyDown and IsShiftKeyDown() and MS and MS.dropBuy then MS.dropBuy(x.id)   -- off the list
    else skipped[x.id] = true end
    if front == x.id then front = nil end
  else front = x.id end
  if MS and MS.pending and MS.pending.id ~= (BQ.queue()[1] or {}).id then MS.cancel() end
  BQ.refresh()
end
-- Margin's card for the row under the mouse (MarginItems.lua)
local function cardInfo(x)
  local MS, coins = MSh(), ns.MarginSellQueue.ui.coins
  local e = estFor(x)
  local low = e and e.low or ns.MarginAuction and ns.MarginAuction.seenLow and ns.MarginAuction.seenLow(x.id)
  local rows = { { "Cheapest now", none[x.id] and not e and "none listed" or low and coins(low) or "..." } }
  ns.MarginItems.cardPrices(rows, x.id)
  rows[#rows + 1] = { "You have", (x.want - x.need) .. " of " .. x.want }
  local where = MS and MS.whereText and MS.whereText(x.id)
  local note = where and ("Includes " .. where) or nil
  local _, crafts = nil, nil
  if MS and MS.forText then _, crafts = MS.forText(x.id) end
  if crafts and #crafts > 1 then note = "For " .. table.concat(crafts, ", ") .. (note and ". " .. note or "") end   -- (the row only says how many)
  return { id = x.id, rows = rows, note = note }
end
BQ.cardInfo = cardInfo   -- tests
local function rowEnter(self) if ns.MarginItems then ns.MarginItems.card(self, cardInfo) end end

function BQ.shouldShow()
  if not BQ.on() then return false end
  local A = AuctionHouseFrame
  if not (A and A.IsShown and A:IsShown()) then return false end
  local MS = MSh()
  if not MS then return false end   -- (no list: the Buy tab offers to paste one)
  local MA = ns.MarginAuction
  if MA and MA.closedVisit then return false end
  return not (MA and MA.tab) or MA.tab() == "buy"   -- the Buy tab of the auction house window (8 Dec)
end

-- The window, made once (ahead of time by BQ.prebuild, so the first Buy tab doesn't stop to build it).
-- Under the Buy tab (8 Dec): a slim bar with "Paste a shopping list" (add another list from margintools.app) and
-- an x that hides it for this visit. It hangs off the window, so it shows and hides with the Buy tab.
local pasteHidden = false
local function pasteBar(f)
  local bar = CreateFrame("Frame", nil, f, BackdropTemplateMixin and "BackdropTemplate" or nil)
  bar:SetPoint("TOPLEFT", f, "BOTTOMLEFT", 0, -4)
  bar:SetPoint("TOPRIGHT", f, "BOTTOMRIGHT", 0, -4)
  bar:SetHeight(30)
  if bar.SetBackdrop then
    bar:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
    bar:SetBackdropColor(ns.MarginUI.rgb("navy", 1))
    bar:SetBackdropBorderColor(ns.MarginUI.rgb("line", 1))
  end
  if ns.MarginUI.round then ns.MarginUI.round(bar, 6) end
  local G = ns.MarginAuction and ns.MarginAuction.goldButton
  bar.go = G and G(bar, "Paste a list", function() local MS = MSh() if MS and MS.open then MS.open() end end)
    or CreateFrame("Button", nil, bar)
  bar.go:SetHeight(20)
  bar.go:SetPoint("LEFT", 8, 0)
  -- Clear beside it, joined like every pair of buttons (it was in the title bar, where the tabs ran into it)
  bar.clear = G and G(bar, "Clear", function()
    local MS = MSh()
    if MS and MS.canUndo and MS.canUndo() then MS.undoClear()   -- (Undo, 10 s after Clear)
    elseif MS then MS.cancel() MS.clear() end
    BQ.refresh()
  end)
  if bar.clear then
    bar.clear:SetPoint("RIGHT", -28, 0)
    ns.MarginUI.before(bar.go, bar.clear)
  else bar.go:SetPoint("RIGHT", -28, 0) end
  bar.x = ns.MarginUI.close(bar, function() pasteHidden = true bar:Hide() end)
  if bar.x then bar.x:ClearAllPoints() bar.x:SetPoint("RIGHT", -6, 0) end
  return bar
end

function BQ.make()
  local UIx = ns.MarginSellQueue and ns.MarginSellQueue.ui
  if not UIx then return nil end
  local f = UIx.build({ name = "MarginToolsBuyQueue", title = "MARGIN", ahTab = "buy", key = "buyQueue", wait = 1.7,
    hint = "Right-click: skip \194\183 Shift+right-click: remove",
    button = "MarginToolsBuyButton", click = BQ.click, rowClick = rowClick, rowEnter = rowEnter,
    tick = function() BQ.tick() end, refresh = function() BQ.refresh() end })
  if f then f.pasteBar = pasteBar(f) end
  return f
end
function BQ.prebuild()
  if win or (InCombatLockdown and InCombatLockdown()) then return end
  win = BQ.make()
end

function BQ.refresh()
  local UIx = ns.MarginSellQueue and ns.MarginSellQueue.ui
  if not UIx then return end
  if not BQ.shouldShow() then
    if win and win:IsShown() then win:Hide() end
    return
  end
  win = win or BQ.make()
  BQ.drawnAt = now()
  local f = win
  UIx.place(f)
  local setT, coins, plain = UIx.setT, UIx.coins, UIx.plain
  local q = BQ.queue()
  local x = q[1]
  if (x and x.id) ~= f.curId then f.curId, note = x and x.id, nil end

  local left = 0
  for _, y in ipairs(q) do
    local e = estFor(y)
    if e then left = left + e.total end
    y.under = MSh().forText and MSh().forText(y.id) or nil   -- "for Major Mana Potion", "for 2 crafts"
  end
  UIx.drawRows(f, q, function(y) return y.need end, function(y)
    local e = estFor(y)
    local G = ns.MarginUI.S.grey   -- (the theme's grey: Graphite too)
    if isCommodity(y.id) == false and none[y.id] then return G .. "listings|r" end
    if none[y.id] and not e then return G .. "none listed|r" end
    return e and ("~" .. coins(e.total)) or (G .. "...|r")
  end)
  local key = GetBindingKey and GetBindingKey(BIND)
  setT(f.left, (#q > 0 and (#q .. " left") or "") .. (key and ((#q > 0 and " \194\183 " or "") .. "key " .. key) or ""))
  UIx.progress(f, "Spent", spent, spent + left)

  local MS = MSh()
  local p = MS and MS.pending
  local b = f.button
  local ready, warn = false, false
  f.info.onClick = nil
  -- the paste bar under the tab: while a list is on (with none, the big button already pastes), unless hidden
  local pb = rawget(f, "pasteBar")
  local undo = MS and MS.undoText and MS.undoText()
  if pb then pb:SetShown((MS and MS.list() or undo) and not pasteHidden and true or false) end
  local hb = pb and rawget(pb, "clear")
  if hb then   -- Clear only with a list to clear; for 10 s after, Undo in its place (12/16)
    hb:SetShown((MS and MS.list() or undo) and true or false)
    hb:SetLabel(undo and "Undo" or "Clear")
  end
  if not (MS and MS.list()) and undo then
    setT(f.info.text, undo .. " " .. ns.MarginUI.S.gold .. "Undo|r")
    f.info.onClick = function() MS.undoClear() BQ.refresh() end
    setT(b.text, "Paste a shopping list")
    ready = true
  elseif not (MS and MS.list()) then
    setT(f.info.text, "Paste a list from margintools.app or Auctionator.")
    setT(b.text, "Paste a shopping list")
    ready = true
  elseif not x and ((BQ.atVendor or 0) > 0 or #BQ.unsold > 0) then
    local v, u = BQ.atVendor or 0, #BQ.unsold
    setT(f.info.text, u == 0 and v .. (v == 1 and " item" or " items") .. " left to buy from a vendor."
      or v == 0 and (u == 1 and UIx.itemName(BQ.unsold[1]) .. " isn't sold at any auction house." or u .. " items aren't sold at any auction house.")
      or v .. " left for a vendor, " .. u .. " not sold at any auction house.")
    setT(b.text, spent > 0 and ("Done here \194\183 " .. plain(spent)) or "Nothing to buy here")
  elseif not x then
    -- nothing to buy: bought here, or you already had it all (bags, bank, alts: 12/20, a list of 8 Runecloth with
    -- 94 in the bags said "Everything on the list is bought")
    local l = MS.list()
    local had = spent == 0 and not (type(l.bought) == "table" and next(l.bought))
    setT(f.info.text, (had and "You already have everything on the list (bags, bank or alts). "
      or "Everything on the list is bought. ") .. ns.MarginUI.S.gold .. "Clear the list|r")
    f.info.onClick = function() if MS then MS.clear() end BQ.refresh() end
    setT(b.text, had and "Nothing to buy" or ("List done \194\183 " .. plain(spent)))
  elseif p and p.id == x.id and p.state == "ready" then
    ready = true
    local e = estFor(x)
    if jumped(p, x) then
      warn = true
      p.warnAt = p.warnAt or now()
      local was = e.total * (p.qty / math.max(1, e.got))
      setT(f.info.text, "|cffff9040Price went up " .. math.floor((p.total / was - 1) * 100 + 0.5) .. "% since it was checked|r")
    else
      setT(f.info.text, "Exact total for " .. (p.qty or x.need) .. ": " .. coins(p.total or 0))
    end
    setT(b.text, (warn and "Confirm anyway " or "Confirm ") .. plain(p.total or 0))
  elseif p and p.id == x.id and p.state == "click" then
    ready = true
    setT(f.info.text, note or "No price came back. Ask again.")
    setT(b.text, p.single and "Look again" or "Get price")
  elseif p and p.id == x.id and (p.state == "asking" or p.state == "starting") then
    setT(f.info.text, "Getting the exact price...")
    setT(b.text, "Checking...")
  elseif p and p.id == x.id and p.state == "buying" then
    setT(f.info.text, "Buying " .. (p.qty or x.need) .. " " .. UIx.itemName(x.id) .. "...")
    setT(b.text, "Buying...")
  elseif isCommodity(x.id) == false or singles[x.id] then
    local s = single(x)
    if s then
      local why = wary(x, s)
      BQ.onButton = s.auction
      warn = check ~= nil and check.auction == s.auction and why ~= nil
      ready = ns.MarginHouse.looksFree()
      setT(f.info.text, note or why and (warn and why .. " Click again to buy it." or why) or ("The cheapest of " .. #singles[x.id] .. " listed" .. (x.need > 1 and (" \194\183 need " .. x.need) or "")))
      setT(b.text, (warn and "Confirm " or "Buy 1 for ") .. plain(s.price))
    elseif none[x.id] then
      ready = true
      setT(f.info.text, note or "None found to buy from here. See for yourself in the auction house.")
      setT(b.text, "Show listings")
    else
      setT(f.info.text, note or "Finding the cheapest one...")
      setT(b.text, "Checking...")
    end
  elseif none[x.id] and not est[x.id] then
    -- only items with nothing listed are left: say so (the button looks again)
    ready = ns.MarginHouse.looksFree()
    setT(f.info.text, note or "None listed at your auction house right now.")
    setT(b.text, "Look again")
  else
    ready = ns.MarginHouse.looksFree()
    local e = estFor(x)
    local have = x.want - x.need
    local line = have > 0 and x.need .. " more, you have " .. have or "Need " .. x.need
    if e then
      line = line .. " \194\183 cheapest " .. coins(e.low) .. " each"
      if e.got < x.need then line = line .. " \194\183 |cffff9040only " .. e.got .. " listed|r" end
    end
    setT(f.info.text, note or now() - early < 1.5 and "The auction house was busy for a moment. Click again." or line)
    setT(b.text, "Buy " .. BQ.qtyFor(x) .. (e and (" for ~" .. plain(e.total)) or ""))
  end
  b.ready = ready
  b:look(ready)
  local sent = p and x and p.id == x.id and (p.state == "asking" or p.state == "starting" or p.state == "buying")
  if sent then b:wait(true) elseif ready or not x then b:wait(false) else b:wait() end
  if warn and ready then b.text:SetTextColor(0.55, 0.16, 0.02, 1) end   -- dark red on the light gold (never on navy)
  if not f:IsShown() then f:Show() end
end

-- Twenty times a second while shown: an unanswered ask turns into "Get price", a purchase counts toward Spent,
-- the next lookup goes out.
function BQ.tick()
  local MS = MSh()
  local p = MS and MS.pending
  if p and p.state == "asking" and now() - (p.askedAt or p.at or 0) > 2.5 then
    if C_AuctionHouse and C_AuctionHouse.CancelCommoditiesPurchase then pcall(C_AuctionHouse.CancelCommoditiesPurchase) end
    p.state = "click"
  end
  -- a purchase that never got an answer: the button is freed, and the next purchase of it waits for your Confirm
  -- (it may have gone through: check your mail first)
  if p and p.state == "buying" then
    p.buyAt = p.buyAt or now()
    if now() - p.buyAt > (p.single and SINGLE_WAIT or BUY_WAIT) then
      unsure[p.id] = true
      p.state = "click"
      note = "No word back on that purchase. Check your mail before buying more."
    end
  end
  count()
  if not BQ.shouldShow() then if win then win:Hide() end return end
  -- the list is gone through for a lookup only when one could go out, and three times a second at most once there was none
  local t = now()
  local free = throttleReady()
  if free and t >= rest and not (MS and (MS.pending or MS.queued)) then
    if not BQ.prefetch(BQ.queue()) then rest = t + 0.3 end
  end
  -- drawn again only when something it shows changed, or once a second (12/21: ten times a second made small hitches)
  p = MS and MS.pending
  local look = (p and p.id .. p.state .. (p.total or "") or "") .. "|" .. tostring(ns.MarginHouse.looksFree()) .. "|" .. (note or "")
    .. "|" .. (check and check.auction or "") .. "|" .. (front or "") .. "|" .. tostring(t - early < 1.5)
  if look ~= BQ.look or t - (BQ.drawnAt or 0) >= 1 or t < (BQ.drawnAt or 0) then
    BQ.look = look
    BQ.refresh()
  end
end

local ev = CreateFrame("Frame")
for _, e in ipairs({ "COMMODITY_SEARCH_RESULTS_UPDATED", "AUCTION_HOUSE_THROTTLED_SYSTEM_READY", "ITEM_SEARCH_RESULTS_UPDATED", "AUCTION_HOUSE_PURCHASE_COMPLETED", "AUCTION_HOUSE_SHOW_ERROR",
    "AUCTION_HOUSE_CLOSED", "AUCTION_HOUSE_SHOW" }) do pcall(ev.RegisterEvent, ev, e) end
ev:SetScript("OnEvent", function(_, event, id)
  -- Settings > Features (1.9): off does nothing here, except tidy up when the auction house closes
  if event ~= "AUCTION_HOUSE_CLOSED" and ns.MarginUI.on and not ns.MarginUI.on("ah") then return end
  if event == "AUCTION_HOUSE_THROTTLED_SYSTEM_READY" then rest = 0 return end
  if event == "ITEM_SEARCH_RESULTS_UPDATED" then readSingles(id) return end
  if event == "AUCTION_HOUSE_PURCHASE_COMPLETED" then bought(id) return end   -- (also one you picked by hand)
  if event == "AUCTION_HOUSE_SHOW_ERROR" then refused() return end
  if event == "AUCTION_HOUSE_CLOSED" then
    singles, check, rest, doneAt = {}, nil, 0, 0
    front, skipped, est, searched, spent, note, unsure, none = nil, {}, {}, {}, 0, nil, {}, {}
    pasteHidden = false   -- back next visit
    lastBought = ns.MarginShop and ns.MarginShop.justBought
    if win then win:Hide() win.anchoredTo = nil end
    return
  end
  if event == "AUCTION_HOUSE_SHOW" then
    -- the auction house window may not be up yet on this frame (it loads on first use): try again shortly
    local MA = ns.MarginAuction
    if MA and MA.redraw and C_Timer and C_Timer.After then
      C_Timer.After(0, MA.redraw) C_Timer.After(0.5, MA.redraw)
    end
    return
  end
  -- listings for an item on the list: what you still need will cost this much
  local MS = MSh()
  if not (id and MS and MS.list()) then return end
  local need = MS.missing(id)
  if need > 0 then
    local c = BQ.costFrom(id, need)
    if c then est[id], none[id] = c, nil
    elseif C_AuctionHouse and C_AuctionHouse.GetNumCommoditySearchResults and (C_AuctionHouse.GetNumCommoditySearchResults(id) or 0) == 0
      and not (C_AuctionHouse.HasFullCommoditySearchResults and C_AuctionHouse.HasFullCommoditySearchResults(id) == false) then   -- (still coming in: not none)
      est[id], none[id] = nil, now()   -- nothing listed (or only yours)
    end
  end
end)   -- (MarginShop.lua redraws for the same event)

-- Whether the buy button is waiting on you (Sell your bags' lookups stand aside then).
function BQ.wantsHouse()
  if not BQ.shouldShow() then return false end
  local x = BQ.queue()[1]
  return (x and est[x.id]) and true or false
end

-- for tests
function BQ.window() return win end
function BQ.state() return { spent = spent, est = est, front = front } end
