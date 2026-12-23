-- Margin Tools: undercut check (1.6.0). On the auction house's Auctions tab, Margin looks up each item you have
-- listed (one search at a time, when the auction house is ready) and lists the ones someone has undercut, cheapest
-- first, with a Cancel button that steps through them. A cancelled auction comes back by mail; collect it (Collect
-- all at the mailbox) and Sell your bags posts it again at a fair price. Settings > Auction house, or
-- /margin undercut on|off. Shown in the Margin panel (MarginAuction.lua).
MarginUndercut = MarginUndercut or {}
-- Forever has only C_Item.GetItemInfo (the old global is gone); older clients and the tests the global.
local function GetItemInfo(id) local f = (C_Item and C_Item.GetItemInfo) or _G.GetItemInfo if f then return f(id) end end
local MU = MarginUndercut

local AH = function() return C_AuctionHouse end
local function gdb() return MarginGold and MarginGold.db and MarginGold.db() end
function MU.on() if MarginUI and MarginUI.on and not MarginUI.on("ah") then return false end local d = gdb() return not (d and d.undercut == false) end

-- state.items: itemID -> { id, name, qty, mine (lowest copper each of yours), auctions = {auctionID...}, key, commodity,
--   cheapest (copper each, from the latest search), mineFirst (true when the cheapest listing is yours) }
MU.state = { items = {}, order = {}, queue = {}, checking = nil, checkedAt = 0, sold = 0, skipped = {} }
local S = MU.state
local RECHECK = 120   -- seconds before a new look when you come back to the tab

local function now() return GetTime and GetTime() or 0 end
local function redraw() if MarginAuction and MarginAuction.redrawSoon then MarginAuction.redrawSoon() end end

local function itemName(id)
  local n = C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(id)
  return n or (GetItemInfo and GetItemInfo(id)) or ("Item " .. id)
end

-- Your listed auctions, grouped by item.
function MU.readOwned()
  local A = AH()
  if not (A and A.GetNumOwnedAuctions and A.GetOwnedAuctionInfo) then return end
  local items, order, sold, soldList = {}, {}, 0, {}
  for i = 1, A.GetNumOwnedAuctions() or 0 do
    local ok, a = pcall(A.GetOwnedAuctionInfo, i)
    if ok and type(a) == "table" and a.itemKey and a.itemKey.itemID then
      if a.status == 1 then
        sold = sold + 1   -- sold, waiting in the mail
        -- (its amount is for the whole sale, stacks of commodities too, unlike a listed one's price each: 63 Runecloth
        -- sold read 2g 52s in the game's own list, 12/22/2026)
        soldList[#soldList + 1] = { id = a.auctionID, item = a.itemKey.itemID, name = itemName(a.itemKey.itemID),
          qty = math.max(a.quantity or 1, 1), buyout = a.buyoutAmount or a.bidAmount, left = a.timeLeftSeconds }
      elseif (a.buyoutAmount or 0) > 0 then
        local id = a.itemKey.itemID
        local qty = math.max(a.quantity or 1, 1)
        -- Commodities (cloth, ore, herbs) list a price each; other items the price of the whole listing.
        local commodity
        if A.GetItemKeyInfo then
          local okK, info = pcall(A.GetItemKeyInfo, a.itemKey)
          if okK and type(info) == "table" and info.isCommodity ~= nil then commodity = info.isCommodity == true end
        end
        if commodity == nil and MarginShop and MarginShop.isCommodity then commodity = MarginShop.isCommodity(id) == true end
        local each = commodity and a.buyoutAmount or math.floor(a.buyoutAmount / qty)
        local e = items[id]
        if not e then
          e = { id = id, name = itemName(id), qty = 0, mine = each, auctions = {}, key = a.itemKey, commodity = commodity }
          items[id] = e
          order[#order + 1] = e
        end
        e.qty = e.qty + qty
        e.auctions[#e.auctions + 1] = { id = a.auctionID, each = each, qty = qty, buyout = a.buyoutAmount }
        if each < e.mine then e.mine = each end
        local old = S.items[id]
        if old then e.cheapest, e.mineFirst, e.lookedAt = old.cheapest, old.mineFirst, old.lookedAt end
      end
    end
  end
  S.items, S.order, S.sold = items, order, sold
  pcall(MU.saveSnapshot)
  if MarginMail and MarginMail.noteOwned then pcall(MarginMail.noteOwned, order, soldList) end
end

-- The next item to look up, one search at a time.
local function ready()
  local A = AH()
  if not A then return false end
  if A.IsThrottledMessageSystemReady then
    local ok, r = pcall(A.IsThrottledMessageSystemReady)
    if ok and r == false then return false end
  end
  return true
end
-- You're buying, posting or cancelling (a click in the last 3 seconds): the house is yours, nothing of this file's goes out.
-- (12/23/2026, timed: on the Auctions tab it asked for your auctions between posts, and the next click found the house busy.)
local function clicking()
  local at = MarginHouse and rawget(MarginHouse, "clicked")
  return at and now() - at < 3 or false
end
function MU.step()
  if not (MU.on() and MU.tabShown()) or clicking() then return end
  if S.checking and now() - S.checking.at < 3 then return end   -- still waiting for an answer
  if not ready() then return end
  local e = table.remove(S.queue, 1)
  if not e then S.checking = nil redraw() return end
  S.checking = { id = e.id, at = now() }
  local A = AH()
  local sorts = { { sortOrder = 0, reverseSort = false } }   -- cheapest first
  pcall(A.SendSearchQuery, e.key, sorts, true)
  redraw()
end
function MU.check(force)
  if not MU.on() then return end
  -- Once per RECHECK, even when nothing is listed: asking the game again on every redraw (the panel redraws each
  -- second and on each answer) made a loop of queries and answers that slowly dragged the frame rate down.
  if not force and S.checkedAt > 0 and now() - S.checkedAt < RECHECK then
    if S.queue[1] and MU.tabShown() then MU.step() end   -- lookups that waited for your clicks go on
    return
  end
  if clicking() then S.checkedAt = 0 return end   -- the panel is drawn again each second: it asks once you've stopped
  S.checkedAt = now()
  local A = AH()
  if A and A.QueryOwnedAuctions then pcall(A.QueryOwnedAuctions, {}) end
end

-- The cheapest listing for an item, from the search that just came back.
local function noteResult(id, cheapest, mineFirst, commodity)
  local e = S.items[id]
  if not e then return end
  if commodity ~= nil and commodity ~= e.commodity then   -- the search told us what kind it is: redo your price each
    e.commodity = commodity
    e.mine = nil
    for _, a in ipairs(e.auctions) do
      a.each = commodity and a.buyout or math.floor(a.buyout / math.max(a.qty, 1))
      if not e.mine or a.each < e.mine then e.mine = a.each end
    end
  end
  e.cheapest, e.mineFirst, e.lookedAt = cheapest, mineFirst, now()
  if S.checking and S.checking.id == id then S.checking = nil end
  pcall(MU.saveSnapshot)
end
function MU.onCommodity(id)
  local A = AH()
  if not (A and A.GetCommoditySearchResultInfo and S.items[id]) then return end
  local ok, r = pcall(A.GetCommoditySearchResultInfo, id, 1)
  if ok and type(r) == "table" then noteResult(id, r.unitPrice, (r.numOwnerItems or 0) > 0, true) end
end
function MU.onItem(key)
  local A = AH()
  local id = type(key) == "table" and key.itemID
  if not (A and A.GetItemSearchResultInfo and id and S.items[id]) then return end
  local ok, r = pcall(A.GetItemSearchResultInfo, key, 1)
  if ok and type(r) == "table" and (r.buyoutAmount or 0) > 0 then
    noteResult(id, math.floor(r.buyoutAmount / math.max(r.quantity or 1, 1)), r.containsOwnerItem == true, false)
  end
end

-- Undercut: someone else's listing is cheaper than your cheapest. Biggest difference (in copper for all you listed) first.
function MU.undercuts()
  local out = {}
  for _, e in ipairs(S.order) do
    if e.cheapest and not e.mineFirst and e.cheapest < e.mine and not S.skipped[e.id] then
      e.newPrice = math.max(1, e.cheapest - 1)
      out[#out + 1] = e
    end
  end
  table.sort(out, function(a, b) return (a.mine - a.cheapest) * a.qty > (b.mine - b.cheapest) * b.qty end)
  return out
end
function MU.counts()
  local checked, under = 0, #MU.undercuts()
  for _, e in ipairs(S.order) do if e.cheapest then checked = checked + 1 end end
  return #S.order, checked, under, S.sold, #S.queue + (S.checking and 1 or 0)
end

-- What the home screen's "Your auctions" tile shows away from the auction house: the numbers from this
-- character's last visit (Margin can only see your auctions while the auction house is open).
local function who() return (UnitName and UnitName("player") or "?") .. "-" .. (GetRealmName and GetRealmName() or "") end
function MU.saveSnapshot()
  local d = gdb()
  if not d then return end
  local listed = 0
  for _, e in ipairs(S.order) do listed = listed + #e.auctions end
  d.myAuctions = type(d.myAuctions) == "table" and d.myAuctions or {}
  local old = d.myAuctions[who()] or {}
  local checked, under = 0, 0
  for _, e in ipairs(S.order) do if e.cheapest then checked = checked + 1 end end
  under = #MU.undercuts()
  -- each item too, for 2.0's Auctions page: { item, how many, your price, 1 undercut / 0 cheapest / nil not looked up }
  local isUnder, list = {}, {}
  for _, e in ipairs(MU.undercuts()) do isUnder[e.id] = true end
  for _, e in ipairs(S.order) do
    if #list < 60 then list[#list + 1] = { e.id, e.qty, e.mine, isUnder[e.id] and 1 or e.cheapest and 0 or nil } end
  end
  d.myAuctions[who()] = { list = list, listed = listed, sold = S.sold or 0, under = under, checked = checked, items = #S.order,
                          at = time(), mail = old.mail, mailAt = old.mailAt, mailCount = old.mailCount }
end
function MU.saveMail(gold, count)
  local d = gdb()
  if not d then return end
  d.myAuctions = type(d.myAuctions) == "table" and d.myAuctions or {}
  local e = d.myAuctions[who()] or {}
  e.mail, e.mailCount, e.mailAt = gold or 0, count or 0, time()
  d.myAuctions[who()] = e
end
function MU.snapshot()
  local d = gdb()
  return d and type(d.myAuctions) == "table" and d.myAuctions[who()] or nil
end

-- Cancel the auctions of the first undercut item (a click: the game needs one per cancel).
local lastCancel = -10
local canceling = nil   -- the item last cancelled, for /margin ah timer
function MU.cancelNext()
  if now() - lastCancel < 0.6 then return end   -- a double-click would cancel the next item's too
  local e = MU.undercuts()[1]
  if not e then return end
  local A = AH()
  if not (A and A.CancelAuction) then return end
  -- a click that finds the house busy counts too: the lookups that keep it busy stop, so the next one goes through
  local free = ready()
  if MarginHouse then
    MarginHouse.clicked = now()
    if MarginHouse.time then MarginHouse.time("cancel", "click", e.id, not free and "the house was busy" or nil) end
  end
  if not free then return end
  lastCancel = now()
  local a = table.remove(e.auctions, 1)
  if a then
    pcall(A.CancelAuction, a.id)
    canceling = e.id
    if MarginHouse and MarginHouse.time then MarginHouse.time("cancel", "sent", e.id, "one auction") end
  end
  if #e.auctions == 0 then S.items[e.id] = nil
    for i, x in ipairs(S.order) do if x == e then table.remove(S.order, i) break end end
  end
  redraw()
end
function MU.skipNext()
  local e = MU.undercuts()[1]
  if e then S.skipped[e.id] = true end
  redraw()
end

function MU.tabShown()
  local A = AuctionHouseFrame
  local f = A and (rawget(A, "AuctionsFrame") or A.AuctionsFrame)
  return type(f) == "table" and f.IsShown and f:IsShown() or false
end

-- wiring
local ev = CreateFrame("Frame")
for _, e in ipairs({ "OWNED_AUCTIONS_UPDATED", "COMMODITY_SEARCH_RESULTS_UPDATED", "ITEM_SEARCH_RESULTS_UPDATED",
    "AUCTION_HOUSE_THROTTLED_SYSTEM_READY", "AUCTION_HOUSE_CLOSED", "AUCTION_CANCELED" }) do
  pcall(ev.RegisterEvent, ev, e)
end
ev:SetScript("OnEvent", function(_, event, a1)
  -- Settings > Features (1.9): off does nothing here, except tidy up when the auction house closes
  if event ~= "AUCTION_HOUSE_CLOSED" and MarginUI.on and not MarginUI.on("ah") then return end
  if event == "AUCTION_HOUSE_CLOSED" then   -- a fresh look next visit: listings change while you're away
    S.queue, S.checking, S.skipped, S.checkedAt = {}, nil, {}, 0
    for _, e in pairs(S.items) do e.cheapest, e.mineFirst, e.lookedAt = nil, nil, nil end
    return
  end
  if not MU.on() then return end
  if event == "OWNED_AUCTIONS_UPDATED" then
    MU.readOwned()
    S.queue = {}
    for _, e in ipairs(S.order) do
      if not e.cheapest or not e.lookedAt or now() - e.lookedAt >= RECHECK then S.queue[#S.queue + 1] = e end
    end
    MU.step()
  elseif event == "COMMODITY_SEARCH_RESULTS_UPDATED" then
    MU.onCommodity(a1) MU.step()
  elseif event == "ITEM_SEARCH_RESULTS_UPDATED" then
    MU.onItem(a1) MU.step()
  elseif event == "AUCTION_CANCELED" then
    if canceling and MarginHouse and MarginHouse.time then MarginHouse.time("cancel", "done", canceling) end
    -- (The game sends this after every purchase too: asking for your auctions then kept the house busy for over a second,
    -- right when you wanted to buy the next one. Timed 12/23/2026.) Away from the Auctions tab it waits until you're there.
    if MU.tabShown() then MU.check(true) else S.checkedAt = 0 end
  else
    MU.step()
  end
  redraw()
end)

function MU.command(rest)
  local d = gdb()
  if not d then return end
  local a = ((rest or ""):match("^(%S*)") or ""):lower()
  if a == "on" then d.undercut = nil elseif a == "off" then d.undercut = false end
  DEFAULT_CHAT_FRAME:AddMessage((MarginUI.S.gold .. "Margin Tools|r: undercut check on the Auctions tab is ") ..
    (d.undercut == false and "OFF" or "ON") .. ". /margin undercut on|off")
  redraw()
end
