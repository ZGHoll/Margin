-- Margin Tools: your auctions (undercut check 1.6.0; everything you have listed 12/23/2026, Zach: "We need to show ALL
-- auctions in the auctions tab, not just undercuts"). The Auctions tab beside the auction house: Margin looks up each item
-- you have listed (one search at a time, when the auction house is ready); the ones someone has undercut come first, in
-- red, then everything else. One Cancel button steps through the undercut ones; click any row to put that one on it, Keep
-- or a right-click leaves one up. A canceled auction comes back by mail, and Sell posts it again at a fair price.
-- Settings > Auction house, or /margin undercut on|off. The window is the one Sell and Buy use (MarginSellQueue.ui).
local ns = select(2, ...)   -- Margin Tools' own table: what the files share, so none of it is global
ns.MarginUndercut = ns.MarginUndercut or {}
-- Forever has only C_Item.GetItemInfo (the old global is gone); older clients and the tests the global.
local function GetItemInfo(id) local f = (C_Item and C_Item.GetItemInfo) or _G.GetItemInfo if f then return f(id) end end
local MU = ns.MarginUndercut

local AH = function() return C_AuctionHouse end
local function gdb() return ns.MarginGold and ns.MarginGold.db and ns.MarginGold.db() end
function MU.on() if ns.MarginUI and ns.MarginUI.on and not ns.MarginUI.on("ah") then return false end local d = gdb() return not (d and d.undercut == false) end

-- state.items: itemID -> { id, name, qty, mine (lowest copper each of yours), auctions = {{id, each, qty}...}, key, commodity,
--   cheapest (copper each, from the latest search), mineFirst (true when the cheapest listing is yours) }
-- order: the same items in a list; bids: ones put up without a buyout (nothing to compare, but they're listed too)
-- pick: the row you clicked; up: the undercut one on the button (it stays there while others are still being looked up)
MU.state = { items = {}, order = {}, bids = {}, queue = {}, checking = nil, checkedAt = 0, sold = 0, skipped = {}, off = 0, pick = nil, up = nil,
  sure = nil, sent = nil, read = false, gone = 0, quiet = nil }
local S = MU.state
local RECHECK = 120   -- seconds before a new look when you come back to the tab

local function now() return GetTime and GetTime() or 0 end
local win = nil   -- the list (below)
function MU.showing() return win ~= nil and win:IsShown() == true end
local function redraw()
  S.dirty = true
  if MU.showing() then return end   -- its own tick draws it, a tenth of a second at most
  if ns.MarginAuction and ns.MarginAuction.redrawSoon then ns.MarginAuction.redrawSoon() end
end

local function itemName(id)
  local version = ns.MarginVersions.is(id) and ns.MarginVersions.name(id)
  if version then return version end
  id = ns.MarginVersions.base(id)
  local n = C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(id)
  return n or (GetItemInfo and GetItemInfo(id)) or ("Item " .. id)
end

-- Your listed auctions, grouped by item.
function MU.readOwned()
  local A = AH()
  if not (A and A.GetNumOwnedAuctions and A.GetOwnedAuctionInfo) then return end
  local items, order, bids, sold, soldList = {}, {}, {}, 0, {}
  for i = 1, A.GetNumOwnedAuctions() or 0 do
    local ok, a = pcall(A.GetOwnedAuctionInfo, i)
    if ok and type(a) == "table" and a.itemKey and a.itemKey.itemID then
      if a.status == 1 then
        sold = sold + 1   -- sold, waiting in the mail
        -- (its amount is for the whole sale, stacks of commodities too, unlike a listed one's price each: 63 Runecloth
        -- sold read 2g 52s in the game's own list, 12/22/2026)
        soldList[#soldList + 1] = { id = a.auctionID, item = a.itemKey.itemID, name = itemName(ns.MarginVersions.of(a.itemLink) or a.itemKey.itemID),
          qty = math.max(a.quantity or 1, 1), buyout = a.buyoutAmount or a.bidAmount, left = a.timeLeftSeconds }
      elseif (a.buyoutAmount or 0) > 0 or (a.bidAmount or 0) > 0 then
        local id = ns.MarginVersions.of(a.itemLink) or a.itemKey.itemID   -- (each version of a piece on its own: "of the Bear")
        local bidOnly = not ((a.buyoutAmount or 0) > 0)
        local price = bidOnly and a.bidAmount or a.buyoutAmount
        local qty = math.max(a.quantity or 1, 1)
        -- Commodities (cloth, ore, herbs) list a price each; other items the price of the whole listing.
        local commodity
        if A.GetItemKeyInfo then
          local okK, info = pcall(A.GetItemKeyInfo, a.itemKey)
          if okK and type(info) == "table" and info.isCommodity ~= nil then commodity = info.isCommodity == true end
        end
        if commodity == nil and ns.MarginShop and ns.MarginShop.isCommodity then commodity = ns.MarginShop.isCommodity(ns.MarginVersions.base(id)) == true end
        local each = commodity and price or math.floor(price / qty)
        local k = bidOnly and "bid:" .. id or id
        local e = items[k]
        if not e then
          e = { k = k, id = id, name = itemName(id), qty = 0, mine = each, auctions = {}, key = a.itemKey, commodity = commodity, bidOnly = bidOnly }
          items[k] = e
          local into = bidOnly and bids or order
          into[#into + 1] = e
        end
        e.qty = e.qty + qty
        e.auctions[#e.auctions + 1] = { id = a.auctionID, each = each, qty = qty, buyout = price, bidder = a.bidder, left = a.timeLeftSeconds }
        if each < e.mine then e.mine = each end
        local old = S.items[k]
        if old then e.cheapest, e.mineFirst, e.lookedAt = old.cheapest, old.mineFirst, old.lookedAt end
      end
    end
  end
  S.items, S.order, S.bids, S.sold, S.read = items, order, bids, sold, true
  table.sort(soldList, function(a, b) return (a.left or 0) < (b.left or 0) end)
  S.soldList = soldList
  pcall(MU.saveSnapshot)
  if ns.MarginMail and ns.MarginMail.noteOwned then pcall(ns.MarginMail.noteOwned, order, soldList) end
  if ns.MarginTrades then pcall(ns.MarginTrades.owned, { order, bids }, soldList) end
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
  local at = ns.MarginHouse and rawget(ns.MarginHouse, "clicked")
  return at and now() - at < 3 or S.quiet and now() - S.quiet < 3 or false
end
-- Prices are looked up while you're on the Auctions tab: the game's own, or Margin's once you've picked it. When Margin's
-- shows only because there's nothing to sell or buy, you may be about to search for something, so the house is yours.
function MU.watching()
  return MU.tabShown() or MU.showing() and ns.MarginAuction.pickedTab() == "auctions"
end
function MU.step()
  if not (MU.on() and MU.watching()) or clicking() then return end
  if S.checking and now() - S.checking.at < 3 then return end   -- still waiting for an answer
  if not ready() then return end
  local e = table.remove(S.queue, 1)
  if not e then
    if S.checking then S.checking = nil redraw() end
    return
  end
  S.checking = { id = e.id, at = now() }
  local A = AH()
  local sorts = { { sortOrder = 0, reverseSort = false } }   -- cheapest first
  ns.MarginHouse.quiet()
  pcall(A.SendSearchQuery, e.key, sorts, true)
  redraw()
end
function MU.check(force)
  if not MU.on() then return end
  -- Once per RECHECK, even when nothing is listed: asking the game again on every redraw (the panel redraws each
  -- second and on each answer) made a loop of queries and answers that slowly dragged the frame rate down.
  if not force and S.checkedAt > 0 and now() - S.checkedAt < (S.read and RECHECK or 5) then   -- (5: no answer yet, asked again)
    if (S.queue[1] or S.checking) and MU.watching() then MU.step() end   -- lookups that waited for your clicks go on
    return
  end
  if clicking() or not ready() then S.checkedAt = 0 return end   -- it asks once you've stopped and the house is free
  S.checkedAt = now()
  local A = AH()
  if A and A.QueryOwnedAuctions then ns.MarginHouse.quiet() pcall(A.QueryOwnedAuctions, {}) end
end

-- You clicked Margin's Auctions tab: prices older than 2 minutes are looked up again. On their own they're only looked up
-- again on the game's Auctions tab: with Margin's beside a page you're searching, that would hold your searches up.
function MU.lookAgain()
  S.quiet = nil   -- (you came here from posting or buying: that's over, so nothing waits out its 3 seconds)
  if ns.MarginHouse then ns.MarginHouse.clicked = nil end
  for _, e in ipairs(S.order) do
    if e.lookedAt and now() - e.lookedAt >= RECHECK then e.lookedAt, S.checkedAt = nil, 0 end
  end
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
  if not (A and A.GetItemSearchResultInfo and id) then return end
  local function note(which, r) noteResult(which, math.floor(r.buyoutAmount / math.max(r.quantity or 1, 1)), r.containsOwnerItem == true, false) end
  if S.items[id] then
    local ok, r = pcall(A.GetItemSearchResultInfo, key, 1)
    if ok and type(r) == "table" and (r.buyoutAmount or 0) > 0 then note(id, r) end
  end
  -- yours that come in versions ("of the Bear"): each against the cheapest of its own kind
  local mine = {}
  for k in pairs(S.items) do if type(k) == "number" and ns.MarginVersions.is(k) and ns.MarginVersions.base(k) == id then mine[k] = true end end
  if not next(mine) then return end
  for i = 1, math.min(A.GetNumItemSearchResults and A.GetNumItemSearchResults(key) or 1, 200) do
    local ok, r = pcall(A.GetItemSearchResultInfo, key, i)
    local v = ok and type(r) == "table" and (r.buyoutAmount or 0) > 0 and ns.MarginVersions.of(r.itemLink)
    if v and mine[v] then
      mine[v] = nil
      note(v, r)
      if not next(mine) then return end
    end
  end
end

-- Undercut: someone else's listing is cheaper than your cheapest. Biggest difference (in copper for all you listed) first.
function MU.undercuts()
  local out = {}
  for _, e in ipairs(S.order) do
    if e.cheapest and not e.mineFirst and e.cheapest < e.mine and not S.skipped[e.id] then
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
  for _, list in ipairs({ S.order, S.bids }) do for _, e in ipairs(list) do listed = listed + #e.auctions end end
  d.myAuctions = type(d.myAuctions) == "table" and d.myAuctions or {}
  local old = d.myAuctions[who()] or {}
  local checked, under = 0, 0
  for _, e in ipairs(S.order) do if e.cheapest then checked = checked + 1 end end
  under = #MU.undercuts()
  -- each item too, for 2.0's Auctions page: { item, how many, your price, 1 undercut / 0 cheapest / nil not looked up }
  local isUnder, list = {}, {}
  for _, e in ipairs(MU.undercuts()) do isUnder[e.id] = true end
  for _, e in ipairs(S.order) do
    if #list < 60 then list[#list + 1] = { ns.MarginVersions.base(e.id), e.qty, e.mine, isUnder[e.id] and 1 or e.cheapest and 0 or nil } end
  end
  for _, e in ipairs(S.bids) do if #list < 60 then list[#list + 1] = { ns.MarginVersions.base(e.id), e.qty, e.mine } end end
  d.myAuctions[who()] = { list = list, listed = listed, sold = S.sold or 0, under = under, checked = checked, items = #S.order,
                          at = time(), mail = old.mail, mailAt = old.mailAt, mailCount = old.mailCount }
end
-- One you just posted (MarginSellQueue): in the saved list at once. The house is only asked again once you've stopped
-- clicking for 3 seconds, and by then you may have closed it (12/23/2026: Home counted 4 up after all 4 were canceled).
function MU.notePosted(id, qty, each, auctions)
  local s = MU.on() and MU.snapshot()
  if not (s and type(s.list) == "table" and id and (qty or 0) > 0) then return end
  id = ns.MarginVersions.base(id)
  s.listed, s.at = (s.listed or 0) + (auctions or 1), time()
  for _, e in ipairs(s.list) do
    if e[1] == id then e[2], e[3] = (e[2] or 0) + qty, math.min(e[3] or each, each) return end
  end
  s.items = (s.items or 0) + 1
  if #s.list < 60 then s.list[#s.list + 1] = { id, qty, each } end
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

-- The one Cancel is for: the row you clicked, or the first undercut one. An undercut one stays on the button while it's
-- still undercut: a bigger one found meanwhile waits its turn, so the button never changes under your mouse.
local function key(e) return e.k or e.id end
function MU.next(under)
  local e = S.pick and S.items[S.pick]
  if e and e.auctions[1] then return e, true end
  S.pick = nil
  under = under or MU.undercuts()
  for _, x in ipairs(under) do if key(x) == S.up then return x, false end end
  S.up = under[1] and key(under[1]) or nil
  return under[1], false
end
-- Everything you have listed: that one first, then the other undercut ones, then the rest by price.
function MU.rows()
  local under = MU.undercuts()
  local up = MU.next(under)
  local out, isUnder = { up }, {}
  for _, e in ipairs(under) do
    isUnder[e] = true
    if e ~= up then out[#out + 1] = e end
  end
  local rest = {}
  for _, list in ipairs({ S.order, S.bids }) do
    for _, e in ipairs(list) do if e ~= up and not isUnder[e] then rest[#rest + 1] = e end end
  end
  table.sort(rest, function(a, b) if a.mine ~= b.mine then return a.mine > b.mine end return tostring(key(a)) < tostring(key(b)) end)
  for _, e in ipairs(rest) do out[#out + 1] = e end
  return out, up, isUnder
end

-- What canceling costs, in copper: something only once someone has bid on it.
local function cancelCost(a)
  local A = AH()
  if not (a and a.bidder and A and A.GetCancelCost) then return 0 end
  local ok, c = pcall(A.GetCancelCost, a.id)
  return ok and tonumber(c) or 0
end

-- Cancel one auction of the item on the button (a click: the game needs one per cancel).
local lastCancel = -10
local canceling = nil   -- the item last canceled, for /margin ah timer
function MU.cancelNext()
  local e = MU.next()
  if not e then   -- "Check prices"
    if not MU.watching() and S.order[1] then ns.MarginAuction.pickTab("auctions") end
    return
  end
  if now() - lastCancel < 0.6 then return end   -- a double-click would cancel the next item's too
  local a = e.auctions[1]
  local A = AH()
  if not (a and A and A.CancelAuction) then return end
  if S.sure ~= a.id and cancelCost(a) > 0 then   -- it costs gold: the button says how much, and a second click does it
    S.sure, lastCancel = a.id, now()
    redraw()
    return
  end
  -- a click that finds the house busy counts too: the lookups that keep it busy stop, so the next one goes through
  local free = ready()
  if ns.MarginHouse then
    if not free and ns.MarginHouse.looksFree() then S.early = now() end   -- (it looked free: say so)
    ns.MarginHouse.clicked = now()
    if ns.MarginHouse.time then ns.MarginHouse.time("cancel", "click", e.id, not free and "the house was busy" or nil) end
  end
  if not free then redraw() return end
  lastCancel, S.early = now(), nil
  table.remove(e.auctions, 1)
  pcall(A.CancelAuction, a.id)
  if ns.MarginMail and ns.MarginMail.markAgain then ns.MarginMail.markAgain(e.id) end   -- (first on Sell once it's back in your bags)
  canceling, S.sent, S.sure, S.gone = e.id, now(), nil, S.gone + 1
  if ns.MarginHouse and ns.MarginHouse.time then ns.MarginHouse.time("cancel", "sent", e.id, "one auction") end
  e.qty = math.max(0, e.qty - (a.qty or 1))
  e.mine = e.auctions[1] and e.auctions[1].each or e.mine
  for _, x in ipairs(e.auctions) do if x.each < e.mine then e.mine = x.each end end
  if #e.auctions == 0 then
    S.items[key(e)] = nil
    for _, list in ipairs({ S.order, S.bids }) do
      for i, x in ipairs(list) do if x == e then table.remove(list, i) break end end
    end
  end
  redraw()
end
-- Keep: leave the one on the button up.
function MU.keep(e)
  S.skipped[key(e)] = true
  if S.pick == key(e) then S.pick = nil end
  S.sure = nil
  redraw()
end
function MU.skipNext()
  local e = MU.next()
  if e then MU.keep(e) end
end

-- ---------------------------------------------------------------- the list
local RED, REDC = "|cffe0806b", { 0.878, 0.502, 0.42 }
local GREEN = "|cff5fd36f"
local function grey(t) return ns.MarginUI.S.grey .. t .. "|r" end
local function full(c) return ns.MarginGold.coins(c) end           -- with copper
local function short(c) return ns.MarginGold.coins(c, true) end    -- whole silver
local function red(c) return RED .. (short(c):gsub("|r", "")) .. "|r" end
local function many(n, one, more) return n .. " " .. (n == 1 and one or more) end

local function rowClick(self, button)
  local x = rawget(self, "entry")
  local e = x and x.e
  if not e then return end
  if button == "RightButton" then MU.keep(e)
  else S.pick, S.skipped[key(e)], S.sure = key(e), nil, nil end
  MU.refresh()
end
local function timeLeft(e)
  local s
  for _, a in ipairs(e.auctions) do if type(a.left) == "number" and (not s or a.left < s) then s = a.left end end
  if not s then return nil end
  return s >= 3600 and many(math.floor(s / 3600), "hour", "hours") or s >= 60 and many(math.floor(s / 60), "minute", "minutes") or "under a minute"
end
local function soon(s)
  s = tonumber(s) or 0
  return s <= 0 and "in your mail" or s >= 3600 and "gold in 1 hour" or "gold in " .. math.max(1, math.floor(s / 60 + 0.5)) .. " min"
end
local function cardInfo(x)
  local e = x.e
  if not e then   -- (sold, its gold on the way)
    local cut = ns.MarginAuction.cut and ns.MarginAuction.cut() or 0.05
    return { id = x.id, rows = { { "Sold for", full(x.sale.buyout or 0) }, { "After the cut", full(math.floor((x.sale.buyout or 0) * (1 - cut))) }, { "Gold", (soon(x.sale.left):gsub("^gold ", "")) } } }
  end
  local rows = { { e.bidOnly and "Lowest bid" or e.qty > 1 and "Yours, each" or "Yours", full(e.mine) } }
  if e.bidOnly then rows[2] = { "Buyout price", "none" }
  else
    rows[2] = { "Cheapest now", e.cheapest and (e.mineFirst and "yours" or full(e.cheapest)) or "not checked" }
    local usual, sure = ns.MarginAuction.normal(e.id)
    if usual then rows[3] = { "Usual price", (sure == "rough" and "~" or "") .. full(usual) } end
  end
  local left = timeLeft(e)
  if left then rows[#rows + 1] = { "Time left", left } end
  return { id = e.id, rows = rows }
end
MU.cardInfo = cardInfo   -- tests

local U = function() return ns.MarginSellQueue and ns.MarginSellQueue.ui end
local HINT = "Click: pick it to cancel \194\183 Right-click: keep it"
local TOP, ROW, NEXT = 3, 26, 34   -- the rows: where they start, one with its gap, the first one with its gap

function MU.make()
  local B = U()
  if not B then return nil end
  local f = B.build({ name = "MarginToolsAuctionsList", title = "MARGIN", ahTab = "auctions", key = "auctionsList", wait = 1.2,
    hint = HINT, skipWord = "keep it", click = function() MU.cancelNext() MU.refresh() end,
    rowClick = rowClick, rowEnter = function(self) if ns.MarginItems then ns.MarginItems.card(self, cardInfo) end end,
    tick = function() MU.tick() end, refresh = function() MU.refresh() end })
  local b, keep = f.button, ns.MarginAuction.goldButton(f, "Keep", function() MU.skipNext() end)
  -- Cancel where Sell and Buy have their button, Keep in front of it at the right edge; neither ever moves
  keep:SetHeight(24)
  keep:ClearAllPoints()
  keep:SetPoint("TOPRIGHT", -8, -50)
  b:ClearAllPoints()
  b:SetPoint("TOPLEFT", 8, -50)
  ns.MarginUI.before(b, keep)
  b.text:SetWordWrap(false)
  b:SetScript("OnSizeChanged", function(self, w) self.text:SetWidth(math.max(1, (w or 0) - 14)) end)   -- a long name is cut short inside it
  f.keep = keep
  -- (never gold: gold is for the clicks that spend or post) grey while a click wouldn't do anything
  function b:look(on)
    if self.lookReady == on then return end
    self.lookReady = on
    ns.MarginUI.paint(self.fill, "normal")
    self.text:SetTextColor(ns.MarginUI.rgb(on and "btnText" or "grey", 1))
  end
  b.lookReady = nil
  b:look(false)
  f.info:ClearAllPoints()   -- (it hung off the button, which is narrower here)
  f.info:SetPoint("TOPLEFT", 8, -79)
  f.info:SetPoint("TOPRIGHT", -8, -79)
  local r = f.rows[1]   -- the gold ring says it's the one on the button: the name gets the NEXT tag's room
  r.tagBg:Hide()
  r.name:ClearAllPoints()
  r.name:SetPoint("LEFT", r.icon, "RIGHT", 6, 0)
  r.name:SetPoint("RIGHT", r.value, "LEFT", -6, 0)
  -- where you are in the list: a slim bar at the right, there only when the list is longer than the window
  f.track = f:CreateTexture(nil, "ARTWORK")
  f.track:SetWidth(3)
  f.track:SetPoint("TOPRIGHT", f.sep, "BOTTOMRIGHT", -3, -TOP)
  f.track:SetColorTexture(ns.MarginUI.rgb("bar", 1))
  f.thumb = f:CreateTexture(nil, "OVERLAY")
  f.thumb:SetWidth(3)
  f.thumb:SetColorTexture(ns.MarginUI.rgb("btnHot", 1))
  f.track:Hide() f.thumb:Hide()
  f.inset, f.idle, f.shownIds = 4, false, false
  f:EnableMouseWheel(true)
  f:SetScript("OnMouseWheel", function(_, d) MU.scroll(-d * 3) end)
  ns.MarginController.list(f.rows, function()
    local t = {}
    for _, x in ipairs(f.rows) do if x:IsShown() then t[#t + 1] = x end end
    return t
  end, function(d) return MU.scroll(d) end)
  return f
end
function MU.prebuild()
  if win or (InCombatLockdown and InCombatLockdown()) then return end
  win = MU.make()
end
function MU.window() return win end

function MU.scroll(by)
  local was = S.off
  S.off = math.max(0, was + by)
  if win then win.shownIds = false end   -- (scrolled, not moved up: no slide)
  MU.refresh()                           -- (it keeps S.off within the list)
  return S.off ~= was
end

function MU.shouldShow() return MU.on() and ns.MarginAuction ~= nil and ns.MarginAuction.listTab ~= nil and ns.MarginAuction.listTab() end

-- Undercut, but you chose to leave it up.
local function isKept(e) return S.skipped[key(e)] and not e.bidOnly and e.cheapest and not e.mineFirst and e.cheapest < e.mine or false end

-- "Cancel <item>"; a name too long for the button isn't cut off: the ringed row says which one it is.
local ruler, wide = nil, {}
local function labelFor(b, name)
  local t = "Cancel " .. name
  if wide[t] == nil then
    if not ruler then
      ruler = b:CreateFontString(nil, "OVERLAY")
      ruler:SetFontObject("GameFontNormal")
      local font, size, flags = b.text:GetFont()
      if font then ruler:SetFont(font, size, flags) end
      ruler:Hide()
    end
    ruler:SetText(t)
    wide[t] = tonumber((ruler:GetStringWidth())) or 0
  end
  local room = (tonumber((b:GetWidth())) or 0) - 14
  return (room <= 0 or wide[t] <= room) and t or "Cancel this auction"
end

-- The rows, the first one pinned while it's the one on the button (the rest scroll under it).
local function drawList(f, B)
  local all, up, isUnder = MU.rows()
  local room = f.maxRows or 7
  local listed, sales = #all, S.soldList or {}
  local total = listed + #sales   -- (under your auctions: what's sold, and when its gold arrives)
  S.off = math.max(0, math.min(S.off, total - room))
  local q = {}
  for i, e in ipairs(all) do
    if up and i == 1 or i > S.off + (up and 1 or 0) then
      local x = rawget(e, "view") or {}
      e.view = x
      x.id, x.slot, x.e, x.edge = e.id, key(e), e, (isUnder[e] or isKept(e)) and REDC or false   -- (kept: the edge stays, dimmed)
      x.alpha = (isUnder[e] or e == up) and 1 or 0.68
      q[#q + 1] = x
    end
  end
  for i, s in ipairs(sales) do
    if listed + i > S.off + (up and 1 or 0) then
      s.view = s.view or { id = s.item, label = s.name, slot = "sold" .. tostring(s.id), sale = s, edge = false, alpha = 0.68 }
      q[#q + 1] = s.view
    end
  end
  f.idle = not up
  local first = f.rows[1]
  for _, t in ipairs({ rawget(first, "ring") or false, rawget(first, "ring2") or false }) do if t then t:SetShown(up ~= nil) end end
  local long = total > room
  local inset = long and 9 or 4
  if f.inset ~= inset then
    f.inset = inset
    for _, r in ipairs(f.rows) do r:SetPoint("TOPRIGHT", f.sep, "BOTTOMRIGHT", -inset, -r.baseY) end
  end
  B.drawRows(f, q, function(x) return x.sale and x.sale.qty or x.e.qty end, function(x)
    if x.sale then return grey(soon(x.sale.left)) end
    return isUnder[x.e] and red(x.e.mine) or short(x.e.mine)
  end)
  B.setT(f.more, #q > room and ("+" .. (#q - room) .. " more, scroll") or "")
  if long then
    local h = NEXT + (room - 1) * ROW - 2
    f.track:SetHeight(h)
    f.thumb:SetHeight(math.max(12, h * room / total))
    f.thumb:SetPoint("TOPRIGHT", f.sep, "BOTTOMRIGHT", -3, -TOP - (h - math.max(12, h * room / total)) * S.off / math.max(1, total - room))
  end
  f.track:SetShown(long)
  f.thumb:SetShown(long)
  return #all, up
end

function MU.refresh()
  local B = U()
  if not B then return end
  if not MU.shouldShow() then
    if win and win:IsShown() then win:Hide() end
    return
  end
  win = win or MU.make()
  local f, setT = win, B.setT
  local free = ns.MarginHouse.looksFree()
  S.dirty, S.free, S.drawnAt = false, free, now()
  B.place(f)
  local n, up = drawList(f, B)
  local items, checked, under, sold, left = MU.counts()
  local watching = MU.watching() or not f:IsShown() and ns.MarginAuction.pickedTab() == "auctions"

  -- the line above the button: how it stands at the left, what's listed at the right
  local count, worth = 0, 0
  for _, list in ipairs({ S.order, S.bids }) do
    for _, e in ipairs(list) do
      count = count + #e.auctions
      if not e.bidOnly then for _, a in ipairs(e.auctions) do worth = worth + a.each * a.qty end end
    end
  end
  local kept = 0   -- undercut ones you chose to leave up
  for _, e in ipairs(S.order) do if isKept(e) then kept = kept + 1 end end
  local bits = {}
  if under > 0 then bits[1] = RED .. under .. " undercut|r"
  elseif kept > 0 then bits[1] = grey(kept .. " kept")
  elseif items > 0 and left == 0 and checked == items then bits[1] = GREEN .. "none undercut|r" end
  if left > 0 and watching then bits[#bits + 1] = grey(left .. " to check")
  elseif sold > 0 then bits[#bits + 1] = grey(sold .. " sold") end
  setT(f.done, table.concat(bits, grey(" \194\183 ")))
  setT(f.total, count > 0 and grey(count .. " listed" .. (worth > 0 and ", " or "")) .. (worth > 0 and short(worth) or "") or "")
  -- the bar under it: how far the price check is, gone when it's done
  local going = watching and left > 0 and items > 0
  f.bar:SetShown(going) f.fill:SetShown(going)
  if going then f.fill:SetWidth(math.max(0.01, ((f.bar:GetWidth() or 254)) * math.max(0, items - left) / items)) end

  local b = f.button
  local sent = S.sent and now() - S.sent < 4 or false
  local on, label, info = false, "Nothing undercut", ""
  if up then
    on = free and not sent
    local a = up.auctions[1]
    local cost = cancelCost(a)
    label = S.sure == a.id and "Cancel anyway, " .. B.plain(cost) or labelFor(b, B.itemName(up.id))
    if S.early and now() - S.early < 1.5 then info = grey("The auction house was busy for a moment. Click again.")
    elseif cost > 0 then info = "|cffff9040It has a bid: canceling costs|r " .. full(cost)
    elseif up.bidOnly then info = grey("Bids from|r " .. full(up.mine) .. ns.MarginUI.S.grey .. " \194\183 no buyout price")
    else
      local each = up.qty > 1 and " each" or ""
      local function line(c, word)
        return grey("Yours|r " .. c(up.mine) .. ns.MarginUI.S.grey .. word .. " \194\183 " .. (not up.cheapest and "price not checked yet"
          or (up.mineFirst or up.cheapest >= up.mine) and "nobody's cheaper" or "cheapest|r " .. c(up.cheapest)))
      end
      info = ns.MarginSellQueue.fits(f, line(full, each), line(full, "")) or line(short, "")
    end
  elseif not S.read then label, info = "Checking...", grey("Reading your auctions...")
  elseif n == 0 then
    label = "Nothing listed"
    info = grey(sold > 0 and (many(sold, "sale", "sales") .. " on the way to your mail.") or S.gone > 0 and "Take it from your mail: it's first on Sell then." or "You have nothing up for sale.")
  elseif left > 0 and not watching then
    on, label, info = true, "Check prices", grey("See if anyone has undercut you.")
  elseif left > 0 then label, info = "Checking prices...", grey((items - left) .. " of " .. items .. " checked")
  elseif S.gone > 0 then info = grey("Take it from your mail: it's first on Sell then.")
  elseif checked < items then info = grey("No price came back for " .. many(items - checked, "item", "items") .. ".")
  elseif kept > 0 then info = grey("Nothing else is undercut.")
  else info = GREEN .. "You're the cheapest on everything.|r" end
  setT(b.text, label)
  setT(f.info.text, info)
  b.ready = on
  b:look(on)
  if sent then b:wait(true) elseif on or not up then b:wait(false) else b:wait() end
  f.keep:SetAlpha(up and 1 or 0.45)

  local deals = ns.MarginAuction.dealsHere()
  setT(f.hint, deals > 0 and (GREEN .. many(deals, "deal", "deals") .. " on this page, tagged green|r")
    or n == 0 and "" or ns.MarginController.hint(HINT, "keep it"))
  if not f:IsShown() then f:Show() end
end

-- Ten times a second while shown: the next question to the house, and drawn again only when something changed (or once a
-- second, for names that came in late and the game's own tabs).
function MU.tick()
  if not MU.shouldShow() then if win then win:Hide() end return end
  if S.sent and now() - S.sent >= 4 then S.sent, S.dirty, S.checkedAt = nil, true, 0 end   -- (no answer: your auctions are read again)
  MU.check()
  local t = now()
  if S.dirty or ns.MarginHouse.looksFree() ~= S.free or t - (S.drawnAt or 0) >= 1 or t < (S.drawnAt or 0) then MU.refresh() end
end

function MU.tabShown()
  local A = AuctionHouseFrame
  local f = A and (rawget(A, "AuctionsFrame") or A.AuctionsFrame)
  return type(f) == "table" and f.IsShown and f:IsShown() or false
end

-- wiring
local ev = CreateFrame("Frame")
for _, e in ipairs({ "OWNED_AUCTIONS_UPDATED", "COMMODITY_SEARCH_RESULTS_UPDATED", "ITEM_SEARCH_RESULTS_UPDATED",
    "AUCTION_HOUSE_THROTTLED_SYSTEM_READY", "AUCTION_HOUSE_CLOSED", "AUCTION_CANCELED", "AUCTION_HOUSE_AUCTION_CREATED",
    "AUCTION_HOUSE_SHOW_ERROR" }) do
  pcall(ev.RegisterEvent, ev, e)
end
ev:SetScript("OnEvent", function(_, event, a1)
  -- Settings > Features (1.9): off does nothing here, except tidy up when the auction house closes
  if event ~= "AUCTION_HOUSE_CLOSED" and ns.MarginUI.on and not ns.MarginUI.on("ah") then return end
  if event == "AUCTION_HOUSE_CLOSED" then   -- a fresh look next visit: listings change while you're away
    S.queue, S.checking, S.skipped, S.checkedAt = {}, nil, {}, 0
    S.items, S.order, S.bids, S.read, S.sold, S.soldList = {}, {}, {}, false, 0, nil
    S.pick, S.up, S.sure, S.sent, S.off, S.gone, S.quiet = nil, nil, nil, nil, 0, 0, nil
    if win then win:Hide() end
    return
  end
  if not MU.on() then return end
  if event == "OWNED_AUCTIONS_UPDATED" then
    MU.readOwned()
    S.checkedAt = now()   -- (also when the game's own tab asked: no need to ask again)
    S.queue = {}
    for _, e in ipairs(S.order) do
      if not e.cheapest or not e.lookedAt or MU.tabShown() and now() - e.lookedAt >= RECHECK then S.queue[#S.queue + 1] = e end
    end
    MU.step()
  elseif event == "COMMODITY_SEARCH_RESULTS_UPDATED" then
    MU.onCommodity(a1) MU.step()
  elseif event == "ITEM_SEARCH_RESULTS_UPDATED" then
    MU.onItem(a1) MU.step()
  elseif event == "AUCTION_CANCELED" then
    local mine = S.sent ~= nil   -- (one you canceled here)
    S.sent = nil
    if mine then pcall(MU.saveSnapshot) end   -- (now, not after the next look: you may close the house before that)
    if canceling and ns.MarginHouse and ns.MarginHouse.time then ns.MarginHouse.time("cancel", "done", canceling) end
    -- (The game sends this after every purchase too: asking for your auctions then kept the house busy for over a second,
    -- right when you wanted to buy the next one. Timed 12/23/2026.) Away from the Auctions tab it waits until you're there.
    if MU.watching() or mine and MU.showing() then MU.check(true) elseif not MU.showing() then S.checkedAt = 0 end
  elseif event == "AUCTION_HOUSE_AUCTION_CREATED" then   -- one more of yours: asked for once you've stopped posting
    S.checkedAt, S.quiet = 0, now()
  elseif event == "AUCTION_HOUSE_SHOW_ERROR" then
    if not S.sent then return end
    S.sent, S.checkedAt = nil, 0   -- that cancel didn't go through: your auctions are read again
  else   -- the house is free (for every page of a scan too): it draws again itself when it does something
    MU.step()
    return
  end
  redraw()
end)

function MU.command(rest)
  local d = gdb()
  if not d then return end
  local a = ((rest or ""):match("^(%S*)") or ""):lower()
  if a == "on" then d.undercut = nil elseif a == "off" then d.undercut = false end
  DEFAULT_CHAT_FRAME:AddMessage((ns.MarginUI.S.gold .. "Margin Tools|r: undercut check on the Auctions tab is ") ..
    (d.undercut == false and "OFF" or "ON") .. ". /margin undercut on|off")
  redraw()
end
