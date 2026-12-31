-- Margin Tools: Sell your bags, the quick way (1.7.20). A window under the Margin panel at the auction house (same
-- width, there whenever the auction house is open, 1.7.21) lists
-- what's worth posting from your bags, each row tinted by the item's quality. The item being posted sits at the
-- bottom, right above one gold button that never moves: "Post 20 for 22g". Click it and Margin posts straight to
-- the auction house (no sell box, no confirm), the row drops away and the next item slides into its place.
-- Speed: while you click, Margin looks up the next items' lowest listings in the background, so the button is
-- ready the moment the last post goes through. Price: the same as the lowest listing when that's a sane price,
-- else Margin's normal price (MarginAuction.fairPrice), in whole silver (copper for things under a silver each).
-- Your own price (12/29/2026): "Set price" in the line under the button turns the line into boxes; what you type is what the
-- button posts at. It's remembered per item and market (MarginAuction.ownPrice), gold wherever it shows.
-- Rows: click one to post it next; right-click to skip it this visit; Shift+right-click never sells it.
-- Height: drag the grip in its bottom corner for more or fewer rows.
-- Key: Key Bindings > Margin Tools > Post next item. Settings > Auction house turns it off (the old section returns).
local ns = select(2, ...)   -- Margin Tools' own table: what the files share, so none of it is global
ns.MarginSellQueue = ns.MarginSellQueue or {}
-- Forever has only C_Item.GetItemInfo (the old global is gone); older clients and the tests the global.
local function GetItemInfo(id) local f = (C_Item and C_Item.GetItemInfo) or _G.GetItemInfo if f then return f(id) end end
local SQ = ns.MarginSellQueue

local W, ROW_H, ROWS, PAD = 232, 24, 7, 8
local MAX_ROWS = 20         -- the most rows a resized window shows
local WAIT_MAX = 4         -- the gold line on Buy and Post gives up after this many seconds
local NEXT_H = ROW_H + 8    -- the item up next: a taller row, outlined, with a NEXT tag
local TALL_H, TALL_NEXT = 30, 38   -- the same two with a grey line under the name (Buy: which crafts it's for, 12/27/2026)
local MORE_H = 14           -- the "+N more" line above the rows
local HINT_H = 14           -- the grey line at the bottom: what clicking a row does
local FIXED = 50 + 3 + 1 + 5 + 14 + 5 + 26 + PAD + 2   -- everything but the rows: header, progress, info, button
local DURATION = 2          -- 24 hours (1 = 12 h, 2 = 24 h, 3 = 48 h)
local FRESH = 120           -- a lowest listing looked up within 2 minutes counts as current
local KNOWN = 900           -- one from the last 15 minutes is good enough to post with straight away
local WAIT = 0.25           -- the longest the button waits on a lookup that's out for the item up now
local TRIES = 2             -- lookups per item per visit: no answer after that, its Margin price is used
local BIND = "CLICK MarginToolsPostButton:LeftButton"
_G["BINDING_NAME_" .. BIND] = "Post next item (Sell your bags)"

local function gdb() return ns.MarginGold and ns.MarginGold.db and ns.MarginGold.db() end
function SQ.on() if ns.MarginUI and ns.MarginUI.on and not ns.MarginUI.on("ah") then return false end local d = gdb() return not (d and d.sellQueue == false) end

local win
local front                 -- item id clicked to post next
local posting               -- { at, id, value, commodity } while a post is on its way
local searched = {}         -- item id -> GetTime() of the last lookup Margin sent
local tries = {}            -- item id -> lookups sent this visit
local lastClick = 0         -- GetTime() of the last post click
local owed = {}             -- posts counted as done before the house said "created" ({ p, at }, oldest first)
local depCache = {}         -- deposits asked this visit (item:bag:slot:qty), so the 10-a-second redraw doesn't ask again
local late = {}             -- posts with no answer in 2.5 s ({ p, at }, oldest first): counted if "created" still comes (30 s)
local browse = nil          -- the one browse search for this visit (SQ.browseAll): { ids, at, done }
local refused, auctionError   -- (below: a post refused after all; an auction house error message)
local okBelow = {}          -- item id -> true: you clicked "Post anyway" for an item a vendor pays more for
local okOld = {}            -- item id -> true: a price of yours that's far under the market: typed this visit, or you clicked again
local asked                 -- item id: your click on a price of yours that's far under the market got a warning, the next one posts
local edit                  -- your price being typed: { id, was = your price before, old = okOld before, typed = anything typed yet }
local askConfirm = nil      -- the game asked "are you sure?" about a post: { loc, qty, each, isC, id }, until you click

-- What a vendor pays for one (copper), or 0. Posting under it loses gold: the window warns first (8 Dec, a
-- player's report: Margin's posting skipped the game's own below-vendor warning).
local function vendorEach(id)
  local sell = GetItemInfo and select(11, GetItemInfo(ns.MarginVersions.base(id)))
  return tonumber(sell) or 0
end
-- Below what a vendor pays, after the auction house's cut (5% at a faction house, 15% at a neutral one).
local function belowVendor(id, each)
  local v = vendorEach(id)
  if v <= 0 or not each then return false, v end
  local cut = (ns.MarginAuction and ns.MarginAuction.cut and ns.MarginAuction.cut()) or 0.05
  return each * (1 - cut) < v, v
end
SQ.belowVendor = belowVendor
local itemPosted = {}       -- non-commodity items posted since the bags last changed (their copies come back after)
local postedTotal = 0       -- gold posted this visit (copper)
local cur = { id = nil, since = 0 }
local note                  -- a short message in the info line (an error), until the next item, 8 seconds at most
local noted, notedAt = nil, 0

-- ---------------------------------------------------------------- what's next, and at what price
-- What your shopping list asks for: in the queue, but last (looked up again every 2 seconds, this runs ten times a second).
local listed, listedAt = {}, -10
local function onList()
  local t = GetTime()
  if t - listedAt >= 2 or t < listedAt then
    listedAt = t
    wipe(listed)
    local l = ns.MarginShop and ns.MarginShop.list and ns.MarginShop.list()
    for _, e in ipairs(l and l.buy or {}) do if tonumber(e[1]) and (tonumber(e[2]) or 0) > 0 then listed[e[1]] = true end end
  end
  return next(listed) and listed or nil
end
SQ.forgetList = function() listedAt = -10 end
function SQ.queue()
  local MA = ns.MarginAuction
  if not (MA and MA.bagList) then return {} end
  local out = {}
  for _, e in ipairs(MA.bagList()) do
    if not MA.bags.skipped[e.id] and not e.cheap and not itemPosted[e.id] then out[#out + 1] = e end
  end
  -- what came back (undercut and canceled, or nobody bought it) goes first, in the same order
  local at, any = 1, ns.MarginMail and ns.MarginMail.waitingAgain and ns.MarginMail.waitingAgain()
  for i, e in ipairs(out) do
    e.again = any and any[e.id] and ns.MarginMail.again(e.id) or nil
    if e.again then
      if i > at then table.insert(out, at, table.remove(out, i)) end
      at = at + 1
    end
  end
  local want = onList()
  local n = #out
  for i = n, 1, -1 do
    local e = out[i]
    e.needed = want and want[e.id] or nil
    if e.needed then table.insert(out, n, table.remove(out, i)) n = n - 1 end
  end
  if front then
    for i, e in ipairs(out) do
      if e.id == front then table.insert(out, 1, table.remove(out, i)) break end
    end
  end
  return out
end

local function fresh(id)
  local MH = ns.MarginHouse
  local at = MH and MH.seenAt and MH.seenAt[id]
  return at and time() - at <= FRESH
end
SQ.fresh = fresh

-- Whole silver (the auction house's price boxes are in silver); under 1 silver each stays in copper, so cheap
-- stacks aren't priced up to a silver each. (Copper prices up to 10g wait for an in-game check that an addon's
-- post takes them: 1s 80c posts at 1s until then. Zach kept the rounding for 1.9.1, 12/20/2026.)
local function silver(c)
  if c < 100 then return math.max(1, math.floor(c)) end
  return math.floor(c / 100) * 100
end
function SQ.priceFor(id)
  local own = ns.MarginAuction and ns.MarginAuction.ownPrice and ns.MarginAuction.ownPrice(id)
  if own then return own end
  local p = ns.MarginAuction and ns.MarginAuction.fairPrice and ns.MarginAuction.fairPrice(id)
  return p and silver(p) or nil
end

local function commodityAt(loc)
  local AH = C_AuctionHouse
  if AH and AH.GetItemCommodityStatus then
    local ok, st = pcall(AH.GetItemCommodityStatus, loc)
    local C = Enum and Enum.ItemCommodityStatus
    if ok and st ~= nil then return st == ((C and C.Commodity) or 2) end
  end
  return nil
end

-- How many of it one click posts: every one of a commodity (cloth, ore, herbs...), one of anything else.
local function postCount(e, loc)
  local isC = commodityAt(loc)
  if isC == false then return 1, false end
  local n = e.count
  local AH = C_AuctionHouse
  if AH and AH.GetAvailablePostCount then
    local ok, avail = pcall(AH.GetAvailablePostCount, loc)
    if ok and tonumber(avail) and avail > 0 then n = math.min(n, avail) end
  end
  return n, isC ~= false
end

local function locFor(e)
  return ItemLocation and ItemLocation.CreateFromBagAndSlot and ItemLocation:CreateFromBagAndSlot(e.bag, e.slot)
end

local function throttleReady()
  local AH = C_AuctionHouse
  if AH and AH.IsThrottledMessageSystemReady then
    local ok, r = pcall(AH.IsThrottledMessageSystemReady)
    if ok then return r ~= false end
  end
  return true
end

-- Ready to post the item at the front: not mid-post, and its lowest listing is known (or we've waited long enough).
-- Snappy: anything known from the last 15 minutes posts at once; otherwise a moment's wait for the lookup.
local visitAt = 0            -- time() the auction house opened: a lowest listing seen before then may be another market's
local function known(id)
  local MH = ns.MarginHouse
  local at = MH and MH.seenAt and MH.seenAt[id]
  return at and at >= visitAt and time() - at <= KNOWN
end
-- Ready apart from the auction house's own "busy" flag: nothing on its way, and a price: its live one when known
-- (looked up ahead in the background), else after at most WAIT once it's up next, Margin's price. An item that got
-- no answer TRIES times isn't waited on at all. (8 Dec: one click, one post; it used to look some items up again
-- and again, and each look held the button.)
local function priced(e)
  if not e or posting then return false end
  if not known(e.id) and browse and not browse.done and browse.ids[e.id] and GetTime() - browse.at < 3 then return false end
  if known(e.id) or (tries[e.id] or 0) >= TRIES then return true end
  local s = searched[e.id]
  if s and s >= cur.since and GetTime() - s >= WAIT then return true end
  return GetTime() - cur.since >= 3   -- no lookup could go out (the house busy, a purchase open): Margin's price
end
-- The house busy for more than 2 seconds: go anyway (if it's still busy, the post comes back as an error message).
local busySince
local function houseFree()
  if throttleReady() then busySince = nil return true end
  -- (a scan asks for page after page: each one starts the two seconds over, or a post would go out into a busy house and get lost)
  busySince = math.max(busySince or GetTime(), ns.MarginHouse and ns.MarginHouse.quietAt or 0)
  return GetTime() - busySince > 2
end
function SQ.ready(e)
  if not priced(e) then return false end
  return houseFree()   -- a post the house isn't ready for gets lost
end
-- Whether the button is waiting on you: background lookups stand aside then, so they never keep the house busy
-- while you're about to click (Buy your list checks this too).
function SQ.wantsHouse()
  local q = SQ.queue and SQ.queue() or {}
  return SQ.shouldShow() and priced(q[1]) and true or false
end

-- ---------------------------------------------------------------- background lookups
-- One search at a time, whenever the auction house will take one, down the whole list in order: by the time you
-- reach an item its lowest listing is already in.
local function browsing()
  local MSh = ns.MarginShop
  local p = MSh and MSh.pending
  if (p and GetTime() - (p.askedAt or p.at or 0) < 10) or (MSh and MSh.queued) then return true end   -- mid-purchase from a shopping list
  local A = AuctionHouseFrame
  for _, n in ipairs({ "CommoditiesBuyFrame", "ItemBuyFrame" }) do   -- looking at one item's listings
    local fr = A and rawget(A, n)
    if type(fr) == "table" and fr.IsShown and fr:IsShown() then return true end
  end
  return false
end
-- One search for the whole bag list, when the auction house opens (8 Dec): the lowest price of every item at
-- once (the game's browse search by item, as its own Favorites use), instead of one item after another. 21 items
-- took about 8 seconds that way, and every search kept the house busy, so the button waited. Items that come back
-- with nothing listed are known too ("None listed"); only an item whose lowest listing is your own still needs its
-- own look, and only when it's up next.
function SQ.browseAll(q)
  if browse or posting or not throttleReady() or browsing() then return end
  local AH = C_AuctionHouse
  if not (AH and AH.SearchForItemKeys and AH.MakeItemKey) then browse = { ids = {}, done = true } return end
  local keys, ids = {}, {}
  for _, e in ipairs(q) do
    -- (gear "of the Bear": this only tells the cheapest of all its versions, so each gets its own look)
    if not known(e.id) and not ids[e.id] and not ns.MarginVersions.is(e.id) then ids[e.id] = true keys[#keys + 1] = AH.MakeItemKey(e.id) end
  end
  browse = { ids = ids, at = GetTime(), done = #keys == 0 }
  if #keys == 0 then return end
  local sorts = { { sortOrder = (Enum and Enum.AuctionHouseSortOrder and Enum.AuctionHouseSortOrder.Price) or 0, reverseSort = false } }
  if ns.MarginHouse then ns.MarginHouse.own = true ns.MarginHouse.quiet() end   -- (Margin's search, not yours: MarginScan)
  if not pcall(AH.SearchForItemKeys, keys, sorts) then browse.done = true end
  if ns.MarginHouse then ns.MarginHouse.own = nil end
end
local function browseIn()
  if not (browse and not browse.done) or ns.MarginScan and ns.MarginScan.reading() then return end   -- (a scan's page)
  local AH = C_AuctionHouse
  if AH.HasFullBrowseResults and not AH.HasFullBrowseResults() then return end
  local listed = {}
  for _, r in ipairs((AH.GetBrowseResults and AH.GetBrowseResults()) or {}) do
    if r.itemKey and r.itemKey.itemID then listed[r.itemKey.itemID] = true end
  end
  -- (the listed ones: MarginHouse reads their lowest prices from the same results)
  for id in pairs(browse.ids) do
    if not listed[id] and ns.MarginHouse and ns.MarginHouse.setLow then ns.MarginHouse.setLow(id, nil) end
  end
  browse.done = true
end

-- You aren't about to post: 3 seconds without a click, the mouse not on the button, no key set for it. A lookup
-- keeps the house busy for about half a second, and a click in that time does nothing.
-- Its one search is out, or about to be: a scan waits for it.
function SQ.browsing() return browse ~= nil and not browse.done and GetTime() - (browse.at or 0) < 3 end
function SQ.idle()
  if edit then return false end   -- (you type a price: the next thing is your click)
  if GetTime() - math.max(lastClick, ns.MarginHouse and ns.MarginHouse.clicked or 0) < 3 then return false end
  local b = win and win.button
  return b and not b:IsMouseOver() and not (GetBindingKey and GetBindingKey(BIND)) and true or false
end
-- The one up next has no price yet, or one after it that could be looked up now, and it was never asked for: a scan lets
-- it go first.
function SQ.needsPrice()
  if not SQ.shouldShow() or posting then return false end
  local idle = SQ.idle()
  for i, e in ipairs(SQ.queue()) do
    -- (gear "of the Bear" is looked up one by one: only the next few hold a scan up, not a bag full of it)
    if not known(e.id) and not tries[e.id] and (i <= 3 or not ns.MarginVersions.is(e.id)) then return true end
    if i == 1 and not idle then return false end
  end
  return false
end
function SQ.prefetch(q)
  if posting or not throttleReady() or browsing() then return end
  if ns.MarginBuyQueue and ns.MarginBuyQueue.wantsHouse and ns.MarginBuyQueue.wantsHouse() then return end
  -- the whole list in one search first; until it's back (3 s at most), nothing else goes out
  if not browse then SQ.browseAll(q) return end
  if not browse.done and GetTime() - browse.at < 3 then return end
  -- after that, one item's own search for the item up now while it has no price (its cheapest listing is your own).
  -- The ones after it only while you're not posting (12/23/2026, timed: looked up as each came up, every one of them
  -- cost about a second, and a click that found the house busy).
  if not q[1] then return end
  local settled = known(q[1].id) or (tries[q[1].id] or 0) >= TRIES
  if settled and not SQ.idle() then return end
  local AH = C_AuctionHouse
  if not (AH and AH.SendSearchQuery and AH.MakeItemKey) then return end
  local now = GetTime()
  for i = settled and 2 or 1, settled and #q or 1 do
    local id = q[i].id
    if not known(id) and (tries[id] or 0) < TRIES and (not searched[id] or now - searched[id] > 3) then
      searched[id] = now
      tries[id] = (tries[id] or 0) + 1
      ns.MarginHouse.quiet()
      local sorts = { { sortOrder = (Enum and Enum.AuctionHouseSortOrder and Enum.AuctionHouseSortOrder.Price) or 0, reverseSort = false } }
      local key
      if ns.MarginVersions.is(id) then   -- the game's own key for this piece
        ns.MarginHouse.asked = id
        local ok, k = pcall(AH.GetItemKeyFromItem or function() end, locFor(q[i]))
        key = ok and type(k) == "table" and k.itemID and k or nil
      end
      pcall(AH.SendSearchQuery, key or AH.MakeItemKey(ns.MarginVersions.base(id)), sorts, true)
      return
    end
  end
end

-- ---------------------------------------------------------------- the window
local function fs(parent, size, template)
  local s = parent:CreateFontString(nil, "OVERLAY", template or "GameFontHighlightSmall")
  if size then local font, _, flags = s:GetFont() if font then s:SetFont(font, size, flags) end end
  s:SetWordWrap(false)
  return s
end
local function setT(f, t) if ns.MarginUI and ns.MarginUI.setText then ns.MarginUI.setText(f, t) else f:SetText(t) end end
local function plain(c)
  c = math.floor(c or 0)
  local g, s = math.floor(c / 10000), math.floor(c / 100) % 100
  if g > 0 then return s > 0 and string.format("%dg %02ds", g, s) or (g .. "g") end
  return s .. "s"
end
SQ.plain = plain
local function coins(c) return ns.MarginGold and ns.MarginGold.coins and ns.MarginGold.coins(c, true) or plain(c) end

local function quality(id)
  id = ns.MarginVersions.base(id)
  local q
  if C_Item and C_Item.GetItemQualityByID then q = C_Item.GetItemQualityByID(id) end
  if q == nil and GetItemInfo then q = select(3, GetItemInfo(id)) end
  local c = ITEM_QUALITY_COLORS and q and ITEM_QUALITY_COLORS[q]
  if c then return c.r, c.g, c.b end
  if q and C_Item and C_Item.GetItemQualityColor then
    local r, g, b = C_Item.GetItemQualityColor(q)
    if r then return r, g, b end
  end
  return 1, 1, 1
end
local function icon(id)
  id = ns.MarginVersions.base(id)
  if C_Item and C_Item.GetItemIconByID then return C_Item.GetItemIconByID(id) end
  return GetItemIcon and GetItemIcon(id)
end
local function itemName(id)
  local version = ns.MarginVersions.is(id) and ns.MarginVersions.name(id)
  if version then return version end
  id = ns.MarginVersions.base(id)
  return (C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(id)) or (GetItemInfo and GetItemInfo(id)) or ("Item " .. id)
end

-- Its spot: under the Margin panel (and the paste window, when that's showing), the same width. With no panel,
-- bottom edge level with the auction house's, just right of it.
local function place(f)
  if rawget(f, "movable") then
    if rawget(f, "anchoredTo") then return end
    f.anchoredTo = UIParent
    local d = gdb()
    local p = d and type(d.pos) == "table" and d.pos[f.posKey or ""]
    f:ClearAllPoints()
    if type(p) == "table" and tonumber(p[1]) and tonumber(p[2]) then
      -- saved by its top edge since 1.7.22; an older spot was its bottom edge
      f:SetPoint(p[3] == "top" and "TOPLEFT" or "BOTTOMLEFT", UIParent, "BOTTOMLEFT", tonumber(p[1]), tonumber(p[2]))
    else
      f:SetPoint("TOP", UIParent, "CENTER", 260, 60)
    end
    return
  end
  local MA = ns.MarginAuction
  -- The same size as the Margin panel, so it lines up under it at any window size (the panel is scaled with the
  -- auction house and Margin's own size). Never in combat: a window with a secure button can't change then.
  local panel = _G.MarginToolsAuctionStrip
  if panel and panel.GetEffectiveScale and UIParent.GetEffectiveScale and not (InCombatLockdown and InCombatLockdown()) then
    local a, b = tonumber((panel:GetEffectiveScale())), tonumber((UIParent:GetEffectiveScale()))
    local v = a and b and b > 0 and a / b
    if v and v > 0 and math.abs((tonumber((f:GetScale())) or 1) - v) > 0.001 then f:SetScale(v) end
  end
  -- the panel's spot: Sell, Buy and Auctions are tabs of one window there (8 Dec), so each sits exactly where the
  -- panel is (the panel can be hidden: it still has its place)
  local spot = _G.MarginToolsAuctionStrip
  local target = spot or AuctionHouseFrame or UIParent
  if f.anchoredTo == target then return end
  f.anchoredTo = target
  f:ClearAllPoints()
  if spot then f:SetPoint("TOPLEFT", spot, "TOPLEFT", 0, 0)
  elseif AuctionHouseFrame then f:SetPoint("TOPLEFT", AuctionHouseFrame, "TOPRIGHT", 6, 0)
  else f:SetPoint("CENTER") end
  local w = MA and MA.panelWidth and MA.panelWidth()
  if w then f:SetWidth(w) end
end
SQ.place = place

-- ---------------------------------------------------------------- your own price
-- A price remembered from another day that's far under what Margin would ask now: by how much, and that price, else nil.
local function under(id)
  local MA = ns.MarginAuction
  local own = MA and MA.ownPrice and MA.ownPrice(id)
  local fair = own and MA.fairPrice(id)
  fair = fair and silver(fair)
  if not (fair and own < fair) then return nil end
  return fair - own, fair
end
SQ.under = under
local function tooOld(id)   -- the same 80% as a lowest listing Margin doesn't follow
  local gap, fair = under(id)
  return gap and gap > fair * 0.2 and not okOld[id] and true or false
end
local function setOwn(id, c)
  ns.MarginAuction.setOwnPrice(id, c)
  okBelow[id], okOld[id], askConfirm, asked = nil, true, nil, nil
  front = id   -- (it stays up next, whatever it's worth now)
end
local want = nil   -- "Set price" clicked while the last post was still on its way: when (GetTime)
-- The boxes away again: what you typed stays, or (undo) your price from before.
local function endEdit(undo)
  want = nil
  if not edit then return end
  local x = edit
  edit = nil
  if undo and x.typed then setOwn(x.id, x.was) okOld[x.id] = x.old end   -- (an old price is an old price again)
  local o = win and rawget(win, "own")
  if o then o.a:ClearFocus() o.b:ClearFocus() end
end
local function typed()
  if not edit then return end
  edit.typed = true
  local o = win.own
  local a, b = tonumber(o.a:GetText()) or 0, tonumber(o.b:GetText()) or 0
  local c = a * o.unit * 100 + b * o.unit
  setOwn(edit.id, c > 0 and silver(c) or nil)   -- (nothing in the boxes: Margin's price, as the button then says)
  SQ.refresh()
end
local COIN = "Interface\\MoneyFrame\\UI-"
local function startEdit()
  local e = SQ.queue()[1]
  if not e then return end
  if posting then want = GetTime() return end   -- (the item it's for goes with that post: the boxes open on the next one)
  want = nil
  local o = win.own
  local c = SQ.priceFor(e.id) or e.each
  edit = { id = e.id, was = ns.MarginAuction.ownPrice(e.id), old = okOld[e.id] }
  front = e.id
  -- gold and silver; silver and copper for what sells under a silver each
  o.unit = c < 100 and 1 or 100
  o.a.coin:SetTexture(COIN .. (o.unit == 1 and "SilverIcon" or "GoldIcon"))
  o.b.coin:SetTexture(COIN .. (o.unit == 1 and "CopperIcon" or "SilverIcon"))
  local a, b = math.floor(c / (o.unit * 100)), math.floor(c / o.unit) % 100
  o.a:SetText(tostring(a)) o.b:SetText(tostring(b))
  SQ.refresh()
  local first = a > 0 and o.a or o.b
  first:SetFocus()
  first:HighlightText()
end
-- The post is through: the boxes you asked for meanwhile. Not over an error or a question, those need the line.
local function wanted()
  if not want or posting then return end
  local at = want
  want = nil
  if GetTime() - at < 5 and not note and not askConfirm and SQ.shouldShow() then startEdit() end
end
local function priceBox(parent, w, letters)
  local e = CreateFrame("EditBox", nil, parent)
  e:SetSize(w, 17)
  e:SetAutoFocus(false)
  e:SetFontObject(ChatFontNormal or GameFontHighlight)
  if ns.MARGIN_TEXT_FONT then e:SetFont(ns.MARGIN_TEXT_FONT, 11, "") end
  e:SetTextColor(1, 1, 1)
  e:SetJustifyH("RIGHT")
  if e.SetTextInsets then e:SetTextInsets(4, 4, 0, 0) end
  e:SetNumeric(true)
  e:SetMaxLetters(letters)
  e.edge = e:CreateTexture(nil, "BACKGROUND")
  e.edge:SetAllPoints()
  e.hole = e:CreateTexture(nil, "BORDER")
  e.hole:SetPoint("TOPLEFT", 1, -1)
  e.hole:SetPoint("BOTTOMRIGHT", -1, 1)
  e.coin = parent:CreateTexture(nil, "ARTWORK")
  e.coin:SetSize(12, 12)
  e.coin:SetPoint("LEFT", e, "RIGHT", 3, 0)
  local function look(hot) e.edge:SetColorTexture(ns.MarginUI.rgb(hot and "goldHi" or "btnHot", 1)) end
  ns.MarginUI.onTheme(function() look(false) e.hole:SetColorTexture(ns.MarginUI.rgb("navy", 1)) end)
  e:SetScript("OnEditFocusGained", function(self) look(true) self:HighlightText() end)
  e:SetScript("OnEditFocusLost", function(self) look(false) self:HighlightText(0, 0) end)
  e:SetScript("OnTextChanged", function(_, yours) if yours then typed() end end)
  e:SetScript("OnEnterPressed", function() endEdit() SQ.refresh() end)
  e:SetScript("OnEscapePressed", function() endEdit(true) SQ.refresh() end)
  ns.MarginController.ignore(e)
  return e
end
local function smallArrow(parent, label, click)
  local b = CreateFrame("Button", nil, parent)
  b:SetHeight(17)
  b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  ns.MarginUI.buttonFont(b.text, 9)
  ns.MarginUI.solidButton(b, b.text)
  ns.MarginUI.word(b, b.text)
  function b:say(t)
    if self.said == t then return end
    self.said = t
    self.text:SetText(t)
    ns.MarginUI.fit(self, self.text, 20, 34)
  end
  b.said = false
  b:say(label)
  -- (17 high is little to hit, and the line under it is a button too: over it, or that one takes the click. Zach, 12/30/2026)
  b:SetFrameLevel((parent:GetFrameLevel() or 1) + 4)
  b:SetHitRectInsets(-4, -4, -5, -5)
  b:SetScript("OnClick", click)
  ns.MarginController.ignore(b)   -- (it needs a keyboard)
  return b
end
-- The line under the Sell button gets "Set price" at its end, and the boxes in its place while you type.
local function ownLine(f)
  local info, o = f.info, { unit = 100 }
  info:ClearAllPoints()   -- a little more room round it than the other windows' line
  info:SetPoint("TOPLEFT", f.button, "BOTTOMLEFT", 0, -8)
  info:SetPoint("TOPRIGHT", f.button, "BOTTOMRIGHT", 0, -8)
  f.sep:ClearAllPoints()
  f.sep:SetPoint("TOPLEFT", info, "BOTTOMLEFT", -PAD, -7)
  f.sep:SetPoint("TOPRIGHT", info, "BOTTOMRIGHT", PAD, -7)
  o.set = smallArrow(f, "Set price", startEdit)
  o.set:SetPoint("RIGHT", info, "RIGHT", 0, 0)
  o.row = CreateFrame("Frame", nil, f)
  o.row:SetPoint("LEFT", info, "LEFT", 0, 0)
  o.row:SetPoint("RIGHT", info, "RIGHT", 0, 0)
  o.row:SetHeight(17)
  o.word = o.row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  local font, _, flags = o.word:GetFont()
  if font then o.word:SetFont(font, 10, flags) end
  o.word:SetPoint("LEFT", 0, 0)
  o.word:SetTextColor(ns.MarginUI.rgb("grey"))
  o.word:SetText("Each")
  o.a, o.b = priceBox(o.row, 44, 5), priceBox(o.row, 26, 2)
  o.a:SetPoint("LEFT", o.word, "RIGHT", 7, 0)
  o.b:SetPoint("LEFT", o.a.coin, "RIGHT", 6, 0)
  o.a:SetScript("OnTabPressed", function() o.b:SetFocus() end)
  o.b:SetScript("OnTabPressed", function() o.a:SetFocus() end)
  o.back = smallArrow(o.row, "Margin's price", function()
    if edit then setOwn(edit.id, nil) end
    endEdit()
    SQ.refresh()
  end)
  o.back:SetPoint("RIGHT", 0, 0)
  o.row:Hide()
  o.set:Hide()
  o.wide = 0   -- the line's text has the whole width (no "Set price" beside it): not placed yet
  f.own = o
  f:HookScript("OnHide", function() endEdit() end)
end
-- Which of them shows. e: the item up next; wide: the text needs the whole line (an error, a question).
local function drawOwn(f, e, wide)
  local o = f.own
  if edit and (not e or edit.id ~= e.id) then endEdit() end
  local typing, set = edit ~= nil, e ~= nil and not edit and not wide
  if o.row:IsShown() ~= typing then o.row:SetShown(typing) f.info.text:SetShown(not typing) end
  if o.set:IsShown() ~= set then o.set:SetShown(set) end
  if set then o.set:say(ns.MarginAuction.ownPrice(e.id) and "Change" or "Set price") end
  if o.wide ~= not set then
    o.wide = not set
    f.info.text:ClearAllPoints()
    f.info.text:SetPoint("LEFT", f.info, "LEFT", 0, 0)
    if set then f.info.text:SetPoint("RIGHT", o.set, "LEFT", -6, 0) else f.info.text:SetPoint("RIGHT", f.info, "RIGHT", 0, 0) end
  end
end

local function rowClick(self, button)
  local e = self.entry
  if not e then return end
  endEdit()
  local MA = ns.MarginAuction
  if button == "RightButton" then
    if IsShiftKeyDown and IsShiftKeyDown() then
      MA.bags.current = e
      MA.bagsNever()
      MA.bags.current = nil
    else
      MA.bags.skipped[e.id] = true
    end
    if front == e.id then front = nil end
  else
    front = e.id
  end
  SQ.refresh()
end
-- Margin's card for the row under the mouse (MarginItems.lua)
local function cardInfo(e)
  local each = SQ.priceFor(e.id) or e.each
  local about, many = known(e.id) and "" or "~", e.count > 1   -- (~: not looked up here yet)
  local own = ns.MarginAuction and ns.MarginAuction.ownPrice and ns.MarginAuction.ownPrice(e.id)
  if own then about = "" end
  local rows = { { own and (many and "Your price, each" or "Your price") or many and "You post each at" or "You post it at", about .. coins(each) } }
  ns.MarginItems.cardPrices(rows, e.id)
  local cut = ns.MarginAuction and ns.MarginAuction.cut and ns.MarginAuction.cut() or 0.05
  cut = math.floor(cut * 100 + 0.5)
  rows[#rows + 1] = { (many and "All " .. e.count .. ", after the " or "After the ") .. cut .. "% cut", about .. coins(math.floor(each * e.count * (100 - cut) / 100)) }
  return { id = e.id, bag = e.bag, slot = e.slot, rows = rows }
end
SQ.cardInfo = cardInfo   -- tests
local function rowEnter(self) if ns.MarginItems then ns.MarginItems.card(self, cardInfo) end end

-- The window, shared by Sell your bags, Buy your list (MarginBuyQueue.lua) and the disenchant queue
-- (MarginDEQueue.lua). o: name, title, key (saved size), button (its global name, for a key binding), click,
-- rowClick, rowEnter, tick, refresh, below; and for a window of its own (not under the auction house panel):
-- movable (drag the title; kept by its bottom edge), close (an x), footer (a line under the button), secure (the
-- button is a SecureActionButton: no OnClick of ours; the window can't change size in combat), strata; and for a
-- plain list (Cooldowns): noButton (no button or line above it), noProgress (no progress line under the title).
local function build(o)
  local f = CreateFrame("Frame", o.name, UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
  f.below, f.movable, f.secure, f.posKey = o.below, o.movable, o.secure, o.key
  f.fixed = FIXED + (o.footer and 18 or 0) - (o.noButton and (1 + 5 + 14 + 5 + 26) or 0) - (o.noProgress and 22 or 0)
  f.noProgress = o.noProgress
  -- A window with a button has it at the top, under the title, with the list growing down below it (8 Dec): the
  -- window hangs from its top edge, so the button never moves as the list gets shorter, and there's no empty space.
  f.static = not o.noButton
  if f.static then f.fixed = f.fixed + (NEXT_H - ROW_H) end
  if o.hint then f.fixed = f.fixed + HINT_H end
  local d0 = gdb()
  local sz = d0 and type(d0.size) == "table" and d0.size[o.key]
  -- Sell and Buy are tabs of one window: one size for both (whichever was set last; the sell one first)
  if o.ahTab and d0 and type(d0.size) == "table" then sz = d0.size.ahTabs or sz end
  f:SetSize(W, 200)
  f.maxRows = type(sz) == "table" and tonumber(sz[2]) or ROWS
  f:SetFrameStrata(o.strata or "HIGH")
  f:SetToplevel(true)
  if f.SetBackdrop then
    f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
    f:SetBackdropColor(ns.MarginUI.rgb("navy", 1))
    f:SetBackdropBorderColor(ns.MarginUI.rgb("line", 1))
  end
  if ns.MarginUI.round then ns.MarginUI.round(f, 6) end
  f:EnableMouse(true)
  f:SetClampedToScreen(true)

  f.title = fs(f, 10, "GameFontNormal")
  f.title:SetText(o.title)
  if ns.MarginUI.titleBand then ns.MarginUI.titleBand(f, f.title) else f.title:SetPoint("TOPLEFT", PAD, -6) end
  f.left = fs(f, 10)
  f.left:SetPoint("TOPRIGHT", -PAD, -7)
  if o.ahTab then   -- a tab of the auction house window (8 Dec): Sell · Buy · Auctions, and an x for this visit
    f.ahTab = o.ahTab
    if ns.MarginUI.ahTabs then ns.MarginUI.ahTabs(f, o.ahTab) end
    f:HookScript("OnShow", function(self) self.tabsAt = nil if ns.MarginUI.ahTabsUpdate then ns.MarginUI.ahTabsUpdate(self) end end)
    f.left:Hide()   -- its count is in the tab's label
    f.close = ns.MarginUI.close(f, function()
      if ns.MarginAuction then ns.MarginAuction.closedVisit = true ns.MarginAuction.redraw() end
    end)
    if f.close then f.close:ClearAllPoints() f.close:SetPoint("TOPRIGHT", -4, -3) end
    f.left:SetPoint("TOPRIGHT", -PAD - 16, -7)
  end
  if o.close then
    if ns.MarginUI.escapable then ns.MarginUI.escapable(f) end   -- a window with an x closes with Esc too (cooldowns, disenchant)
    f.close = ns.MarginUI.close(f, function() f:Hide() end)
    if f.close then f.close:ClearAllPoints() f.close:SetPoint("TOPRIGHT", -4, -3) end
    f.left:SetPoint("TOPRIGHT", -PAD - 16, -7)
  end
  if o.movable then
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self) self:StartMoving() end)
    f:SetScript("OnDragStop", function(self)
      self:StopMovingOrSizing()
      -- read the edges BEFORE clearing the anchor: a frame with no points has no top (it dropped by its height)
      local l, t = self:GetLeft(), self:GetTop()
      if not (l and t) then return end
      self:ClearAllPoints()
      self:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", l, t)   -- kept by its top edge: the button stays put
      local d = gdb()
      if d then d.pos = type(d.pos) == "table" and d.pos or {} d.pos[o.key] = { math.floor(l + 0.5), math.floor(t + 0.5), "top" } end
    end)
  end
  if o.header then   -- a small button in the title bar (Disenchant: Rules)
    local hb = CreateFrame("Button", nil, f)
    hb:SetHeight(17)
    hb.text = fs(hb, 10)
    ns.MarginUI.buttonFont(hb.text, 9)
    ns.MarginUI.solidButton(hb, hb.text)
    ns.MarginUI.word(hb, hb.text)
    hb.text:SetText(o.header.text)
    ns.MarginUI.fit(hb, hb.text, 20, 34)
    hb:SetPoint("RIGHT", f.left, "LEFT", -8, 0)
    hb:SetScript("OnClick", o.header.onClick)
    f.headerButton = hb
  end

  -- resize: drag the grip in the bottom corner for more or fewer rows (width stays the panel's)
  f:SetResizable(true)
  local function bounds()
    local w = f:GetWidth() or W
    local lo, hi = f.fixed + ROW_H + 2, f.fixed + MAX_ROWS * (ROW_H + 2) + 14
    if f.SetResizeBounds then f:SetResizeBounds(w, lo, w, hi)
    elseif f.SetMinResize then f:SetMinResize(w, lo) f:SetMaxResize(w, hi) end
  end
  local grip = CreateFrame("Button", nil, f)
  grip:SetSize(12, 12)
  grip:SetPoint("BOTTOMRIGHT", -1, 1)
  grip:SetFrameLevel(f:GetFrameLevel() + 5)
  grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
  grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
  grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
  local function sized()
    local h = f:GetHeight() or 0
    f.anchoredTo = nil
    place(f)
    f.maxRows = math.max(1, math.min(MAX_ROWS, math.floor((h - f.fixed + 1) / (ROW_H + 2))))
    local d = gdb()
    if d then d.size = type(d.size) == "table" and d.size or {} d.size[o.key] = { 0, f.maxRows } end
    if o.ahTab then   -- the other tab takes the same size, so switching doesn't resize
      if d then d.size.ahTabs = { 0, f.maxRows } end
      for _, name in ipairs({ "MarginToolsSellQueue", "MarginToolsBuyQueue", "MarginToolsAuctionsList" }) do
        local w = _G[name]
        if w and w ~= f then w.maxRows = f.maxRows end
      end
      if ns.MarginAuction and ns.MarginAuction.redraw then pcall(ns.MarginAuction.redraw) end
    end
    o.refresh()
  end
  grip:SetScript("OnMouseDown", function() bounds() ns.MarginUI.startSizing(f, "BOTTOM", sized) end)
  grip:SetScript("OnMouseUp", function() if f.stopSizing then f.stopSizing() end end)
  f.grip = grip
  if o.noResize then   -- a list that's always as long as it needs to be (Cooldowns): no grip, every row shows
    grip:Hide()
    f.maxRows = MAX_ROWS
  end
  f.left:SetTextColor(ns.MarginUI.rgb("grey"))

  f.done = fs(f, 10)
  f.done:SetPoint("TOPLEFT", PAD, -28)
  f.done:SetTextColor(ns.MarginUI.rgb("grey"))
  f.total = fs(f, 10)
  f.total:SetPoint("TOPRIGHT", -PAD, -28)
  f.bar = f:CreateTexture(nil, "ARTWORK")
  f.bar:SetPoint("TOPLEFT", PAD, -42)
  f.bar:SetPoint("TOPRIGHT", -PAD, -42)
  f.bar:SetHeight(3)
  f.bar:SetColorTexture(ns.MarginUI.rgb("bar", 1))
  f.fill = f:CreateTexture(nil, "OVERLAY")
  f.fill:SetPoint("TOPLEFT", f.bar, "TOPLEFT")
  f.fill:SetHeight(3)
  f.fill:SetColorTexture(ns.MarginUI.rgb("goldFill", 1))
  if o.noProgress then f.done:Hide() f.total:Hide() f.bar:Hide() f.fill:Hide() end

  -- the button, at the top under the title (and the progress line)
  local b = CreateFrame("Button", o.button, f, o.secure and "SecureActionButtonTemplate" or nil)
  b:SetHeight(24)
  local by = o.noProgress and -28 or -50
  b:SetPoint("TOPLEFT", PAD, by)
  b:SetPoint("TOPRIGHT", -PAD, by)
  f.footerTop = b   -- a footer (the disenchant queue: key, Skip, Never) goes right under the button
  b:RegisterForClicks(o.secure and "AnyDown" or "AnyUp")   -- secure: once per press, mouse or key
  -- the button: solid gold with dark text when it's ready, an ordinary one while it waits (checking a price, posting)
  b.fill = ns.MarginUI.pill(b, true, true)
  b.hi = ns.MarginUI.sheen(b, 0.08)
  b.text = b:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  ns.MarginUI.word(b, b.text)
  ns.MarginUI.buttonFont(b.text, 11)
  b.text:SetShadowOffset(0, 0)
  b.text:SetWordWrap(false)
  function b:look(ready)
    if self.lookReady == ready then return end
    self.lookReady = ready
    -- ready: the gold button with dark text; waiting: an ordinary one
    ns.MarginUI.paint(self.fill, ready and "main" or "normal")
    self.text:SetTextColor(ns.MarginUI.rgb(ready and "onGold" or "btnText", 1))
  end
  if o.click then b:SetScript("OnClick", function() o.click() end) end
  ns.MarginUI.press(b, b.text)
  -- A thin gold line along the button's foot (Zach, 12/23/2026), so you see your click landed: it fills while the auction
  -- house answers, as fast as it usually does (o.wait seconds), and goes when the button is yours again.
  b.line = b:CreateTexture(nil, "ARTWORK")
  b.line:SetPoint("BOTTOMLEFT", 3, 0)
  b.line:SetHeight(2)
  b.line:SetColorTexture(ns.MarginUI.rgb("btnMain", 1))
  b.line:Hide()
  b.waiting = false
  local function fill(v) b.line:SetWidth(math.max(1, v * ((b:GetWidth() or 0) - 11))) end   -- (3 at the left, the point's 8 at the right)
  -- state: true = a click of yours is on its way, false = it isn't, nil = the house is still busy with the last one
  function b:wait(state)
    if state == nil and self.waiting and GetTime() - self.waiting > WAIT_MAX then state = false end
    if state and not self.waiting then
      if not ns.MarginUI.motion() then return end
      self.waiting = GetTime()
      self.line:Show()
      ns.MarginUI.tween(self.line, 0, 0.92, o.wait or 1, fill)
    elseif state == false and self.waiting then
      self.waiting = false
      self.line:Hide()
      ns.MarginUI.tween(self.line, 0, 0, 0, fill)
    end
  end
  b:HookScript("OnHide", function() b:wait(false) end)
  f.button = b

  -- the info line under it (and under a footer): lowest listing, your price, deposit
  f.info = CreateFrame("Button", nil, f)
  f.info:SetHeight(14)
  local iy = -5 - (o.footer and 18 or 0)
  f.info:SetPoint("TOPLEFT", b, "BOTTOMLEFT", 0, iy)
  f.info:SetPoint("TOPRIGHT", b, "BOTTOMRIGHT", 0, iy)
  f.info.text = fs(f.info, 10)
  f.info.text:SetAllPoints()
  f.info.text:SetJustifyH("LEFT")
  f.info.text:SetTextColor(ns.MarginUI.rgb("grey"))
  f.info:SetScript("OnClick", function()
    if f.info.onClick then f.info.onClick() end
  end)
  f.sep = f:CreateTexture(nil, "ARTWORK")
  f.sep:SetHeight(1)
  f.sep:SetPoint("TOPLEFT", f.info, "BOTTOMLEFT", -PAD, -5)
  f.sep:SetPoint("TOPRIGHT", f.info, "BOTTOMRIGHT", PAD, -5)
  f.sep:SetColorTexture(ns.MarginUI.rgb("line", 1))
  if o.noButton then   -- a plain list: rows sit on the bottom edge
    b:Hide() f.info:Hide()
    f.sep:ClearAllPoints()
    f.sep:SetPoint("BOTTOMLEFT", 0, PAD - 4)
    f.sep:SetPoint("BOTTOMRIGHT", 0, PAD - 4)
    f.sep:SetAlpha(0)
  end

  -- rows: rows[1] (the item up now) sits right under the line below the info, the rest below it
  f.rows = {}
  -- top-down lists: the rows live in a frame that clips at the window's bottom edge, so a row sliding up from
  -- below never shows outside the window (and nothing else of the window is clipped, like Buy's paste bar under it)
  local holder = f
  if f.static then
    holder = CreateFrame("Frame", nil, f)
    holder:SetPoint("TOPLEFT", f.sep, "BOTTOMLEFT", 0, 0)
    holder:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 0, 1)
    if holder.SetClipsChildren then holder:SetClipsChildren(true) end
    f.rowClip = holder
  end
  for i = 1, MAX_ROWS do
    local r = CreateFrame("Button", nil, holder)
    local first = f.static and NEXT_H or ROW_H
    local y = 3 + (i == 1 and 0 or (first + 2 + (i - 2) * (ROW_H + 2)))
    r:SetHeight(i == 1 and first or ROW_H)
    r.baseY = y
    if f.static then   -- top-down from the line under the info: the next item first, right below the button
      r:SetPoint("TOPLEFT", f.sep, "BOTTOMLEFT", 4, -y)
      r:SetPoint("TOPRIGHT", f.sep, "BOTTOMRIGHT", -4, -y)
    else               -- a plain list (Cooldowns): bottom-up, as before
      r:SetPoint("BOTTOMLEFT", f.sep, "TOPLEFT", 4, y)
      r:SetPoint("BOTTOMRIGHT", f.sep, "TOPRIGHT", -4, y)
    end
    r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    r.bg = r:CreateTexture(nil, "BACKGROUND")
    r.bg:SetAllPoints()
    r.edge = r:CreateTexture(nil, "ARTWORK")
    r.edge:SetPoint("TOPLEFT")
    r.edge:SetPoint("BOTTOMLEFT")
    r.edge:SetWidth(3)
    r.edge:SetColorTexture(ns.MarginUI.rgb("gold", 1))
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(20, 20)
    r.icon:SetPoint("LEFT", 7, 0)
    r.count = fs(r, 9, "NumberFontNormalSmall")
    r.count:SetPoint("BOTTOMRIGHT", r.icon, "BOTTOMRIGHT", 2, -1)
    r.value = fs(r, 10)
    r.value:SetPoint("RIGHT", -5, 0)
    r.value:SetJustifyH("RIGHT")
    r.name = fs(r, 11)
    r.name:SetPoint("LEFT", r.icon, "RIGHT", 6, 0)
    r.name:SetPoint("RIGHT", r.value, "LEFT", -6, 0)
    r.name:SetJustifyH("LEFT")
    if i == 1 and f.static then
      -- up next: a 2 px gold outline (two 1 px rings, so it can't round away) and a NEXT tag before the amount
      r.ring = r:CreateTexture(nil, "OVERLAY")
      r.ring:SetAllPoints()
      r.ring2 = r:CreateTexture(nil, "OVERLAY")
      r.ring2:SetPoint("TOPLEFT", 1, -1)
      r.ring2:SetPoint("BOTTOMRIGHT", -1, 1)
      local gr, gg, gb = ns.MarginUI.rgb("gold", 1)
      for _, t in ipairs({ r.ring, r.ring2 }) do
        -- a client that can't slice textures: a plain gold left bar instead (the ring stays empty)
        if not (ns.MarginUI.roundTexture and ns.MarginUI.roundTexture(t, 4, gr, gg, gb, 1, true)) then t:SetColorTexture(0, 0, 0, 0) r.noRing = true end
      end
      -- the NEXT tag: the same solid gold pill and label font as every Margin button (8 Dec)
      r.tagBg = CreateFrame("Frame", nil, r)
      r.tagBg:SetSize(42, 20)
      r.tagBg:SetPoint("RIGHT", r.value, "LEFT", -6, 0)
      ns.MarginUI.pill(r.tagBg, true)
      r.tagText = fs(r.tagBg, 9)
      ns.MarginUI.buttonFont(r.tagText, 8)
      r.tagText:SetText("NEXT")
      r.tagText:SetTextColor(ns.MarginUI.rgb("onGold"))
      r.tagText:SetShadowOffset(0, 0)
      r.tagText:SetPoint("CENTER", r.tagBg, "CENTER", 0, 0)
      r.name:SetPoint("RIGHT", r.tagBg, "LEFT", -6, 0)
      r.icon:SetSize(24, 24)
      r.name:SetFont(r.name:GetFont(), 12, "")
    end
    r.hi = r:CreateTexture(nil, "HIGHLIGHT")
    r.hi:SetAllPoints()
    r.hi:SetColorTexture(1, 1, 1, 0.06)
    r:SetScript("OnClick", o.rowClick)
    r:SetScript("OnEnter", o.rowEnter)
    r:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end if ns.MarginItems then ns.MarginItems.cardHide(r) end end)
    r:Hide()
    f.rows[i] = r
  end
  f.more = fs(f, 10)
  f.more:SetTextColor(ns.MarginUI.rgb("grey"))
  if o.hint then   -- along the bottom edge: what clicking a row does (o.hint is the text)
    f.hint = fs(f, 9)
    f.hint:SetPoint("BOTTOMLEFT", PAD, 6)
    f.hint:SetPoint("BOTTOMRIGHT", -PAD - 10, 6)
    f.hint:SetTextColor(ns.MarginUI.rgb("grey"))
    f.hint:SetWordWrap(false)
    f.hint:SetText(o.hint)
    f:HookScript("OnShow", function() ns.MarginUI.setText(f.hint, ns.MarginController.hint(o.hint, o.skipWord or "skip")) end)
  end

  local acc = 0
  f:SetScript("OnUpdate", function(_, dt)
    acc = acc + dt
    if acc < 0.1 then return end   -- 10 a second: quick enough to follow a purchase or a post, light on frames
    acc = 0
    o.tick()
  end)
  f:Hide()
  if o.ahTab and ns.MarginScan then   -- how old the prices are, and Scan: under each of the three tabs
    f.scanBar = ns.MarginScan.bar(f, function()
      local pb = rawget(f, "pasteBar")
      return pb and pb:IsShown() and pb or f
    end)
  end
  ns.MarginController.ignore(f.grip)
  -- (B at the auction house closes it, as in the game's own window)
  ns.MarginController.add(f, { rows = true, focus = not o.ahTab, close = function()
    if o.ahTab and AuctionHouseFrame then HideUIPanel(AuctionHouseFrame) else f:Hide() end
  end })
  return f
end

-- Rows, top-down under the button (q[1] first, outlined as NEXT; a plain list runs bottom-up); value(x) is the amount on the right, count(x) on the icon.
-- Sets the window's height to fit. Returns how many show.
-- The list moved up one (the item up next was posted, bought or disenchanted): the rows start where they were and
-- slide up into place, the NEXT outline gliding up with its new item (9 Dec). 120 ms, eased; the click that caused
-- it is already done, and the next one works at once.
local SLIDE = 0.12
local function slideRows(f, from)
  local rows = f.rows
  local function at(off)
    for i = 1, MAX_ROWS do
      local r = rows[i]
      local y = (r.baseY or 0) + off
      r:SetPoint("TOPLEFT", f.sep, "BOTTOMLEFT", 4, -y)
      r:SetPoint("TOPRIGHT", f.sep, "BOTTOMRIGHT", -(rawget(f, "inset") or 4), -y)   -- (inset: room for a scroll bar)
    end
  end
  ns.MarginUI.tween(f, from, 0, SLIDE, at)
end

-- Rows with a second line, or back to one: taller, so fewer fit; the window's height stays.
local function setTall(f, on)
  if (rawget(f, "tall") or false) == on then return end
  f.tall = on
  local first, h = on and TALL_NEXT or NEXT_H, on and TALL_H or ROW_H
  for i, r in ipairs(f.rows) do
    r.baseY = 3 + (i == 1 and 0 or (first + 2 + (i - 2) * (h + 2)))
    r:SetHeight(i == 1 and first or h)
    r:SetPoint("TOPLEFT", f.sep, "BOTTOMLEFT", 4, -r.baseY)
    r:SetPoint("TOPRIGHT", f.sep, "BOTTOMRIGHT", -4, -r.baseY)
    if on and not rawget(r, "under") then
      r.under = fs(r, 10)
      r.under:SetJustifyH("LEFT")
      r.under:SetWordWrap(false)
      r.under:SetTextColor(ns.MarginUI.rgb("grey"))
      r.under:SetPoint("BOTTOMLEFT", r.icon, "BOTTOMRIGHT", 6, i == 1 and -2 or -3)
      r.under:SetPoint("RIGHT", i == 1 and rawget(r, "tagBg") or r.value, "LEFT", -6, 0)
    end
    if rawget(r, "under") then r.under:SetShown(on) end
    r.name:ClearAllPoints()
    if on then r.name:SetPoint("TOPLEFT", r.icon, "TOPRIGHT", 6, i == 1 and 1 or 2)
    else r.name:SetPoint("LEFT", r.icon, "RIGHT", 6, 0) end
    r.name:SetPoint("RIGHT", i == 1 and rawget(r, "tagBg") or r.value, "LEFT", -6, 0)
    r.sig = nil
  end
end
-- How many rows fit the height f.maxRows one-line rows take.
local function rowsFor(f)
  local n = f.maxRows or ROWS
  if not rawget(f, "tall") then return n end
  return math.max(1, 1 + math.floor((n * (ROW_H + 2) + NEXT_H - ROW_H - TALL_NEXT - 2) / (TALL_H + 2)))
end

-- A row's identity for the slide: item and bag slot (two copies of one item are two rows, so disenchanting one of
-- them still slides).
local function rowKey(x) return x and x.id and (tostring(x.id) .. ":" .. tostring(x.bag or "") .. ":" .. tostring(x.slot or "")) or nil end
local function drawRows(f, q, count, value)
  if f.static then   -- (x.under: a grey line under the name)
    local two = false
    for _, x in ipairs(q) do two = two or x.under ~= nil end
    setTall(f, two)
  end
  -- moved up one since last time: slide (only lists drawn top-down, and only when it's the same items, one on)
  if f.static and ns.MarginUI.tween then
    local prev = rawget(f, "shownIds")
    local k1 = rowKey(q[1])
    if prev and prev[1] and k1 and k1 ~= prev[1] and k1 == prev[2] and (not q[2] or rowKey(q[2]) == prev[3]) then
      slideRows(f, (rawget(f, "tall") and TALL_NEXT or f.static and NEXT_H or ROW_H) + 2)
    end
    local ids = {}
    for i = 1, 3 do ids[i] = rowKey(q[i]) end
    f.shownIds = ids
  end
  -- the tab labels (Sell 5 · Buy 2 · Auctions), at most twice a second
  if rawget(f, "ahTabs") and ns.MarginUI.ahTabsUpdate then
    local t = GetTime and GetTime() or 0
    if t - (rawget(f, "tabsAt") or -1) >= 0.5 then f.tabsAt = t ns.MarginUI.ahTabsUpdate(f) end
  end
  local rowsMax = rowsFor(f)
  local n = math.min(#q, rowsMax)
  for i = 1, MAX_ROWS do
    local r, x = f.rows[i], q[i]
    if x and i <= n then
      r.entry = x
      -- (smooth: a row is only touched when what it shows changed, not 10 times a second)
      local c, v = count(x), value(x) or ""
      local qr, qg, qb = 1, 1, 1
      if not x.color then qr, qg, qb = quality(x.id) end   -- (the quality and icon can arrive late)
      local tex = x.icon or icon(x.id)
      local sig = tostring(x.id) .. "|" .. tostring(x.label) .. "|" .. tostring(tex) .. "|" .. c .. "|" .. v .. "|" ..
        qr .. qg .. qb .. "|" ..
        (x.color and table.concat(x.color, ",") or "") .. "|" .. (x.tint and table.concat(x.tint, ",") or "") .. "|" ..
        (x.edge and table.concat(x.edge, ",") or tostring(x.edge)) .. "|" .. i .. (x.alpha or "") .. (rawget(f, "idle") and "idle" or "") .. (x.under or "") .. (x.again and "again" or "") .. (x.needed and "list" or "")
      if rawget(r, "sig") ~= sig then
      r.sig = sig
      -- an item (x.id), or a plain row: x.label, x.icon, x.color {r,g,b}, x.tint {r,g,b,a}, x.edge {r,g,b}
      local cr, cg, cb
      if x.color then cr, cg, cb = x.color[1], x.color[2], x.color[3] else cr, cg, cb = quality(x.id) end
      if x.tint then r.bg:SetColorTexture(x.tint[1], x.tint[2], x.tint[3], x.tint[4] or 0.10)
      else r.bg:SetColorTexture(cr, cg, cb, i == 1 and not rawget(f, "idle") and 0.22 or 0.10) end   -- (idle: nothing is up next)
      if r.ring and not r.noRing and not rawget(f, "idle") then
        r.edge:Hide()   -- the outline marks it
      elseif r.ring and not rawget(f, "idle") then
        r.edge:SetColorTexture(ns.MarginUI.rgb("gold", 1)) r.edge:Show()
      elseif x.edge ~= nil or x.label then
        if x.edge then r.edge:SetColorTexture(x.edge[1], x.edge[2], x.edge[3], 1) end
        r.edge:SetShown(x.edge and true or false)
      else
        r.edge:SetColorTexture(ns.MarginUI.rgb("gold", 1))
        r.edge:SetShown(i == 1)
      end
      r.icon:SetTexture(tex)
      setT(r.count, c > 1 and tostring(c) or "")
      local nm = x.label or itemName(x.id)
      setT(r.name, x.needed and nm .. ns.MarginUI.S.grey .. "  on your list|r" or x.again and nm .. ns.MarginUI.S.gold .. "  back up|r" or nm)
      if nm:match("^Item %d+$") then r.sig = nil end   -- the name isn't in yet: look again next time
      r.name:SetTextColor(cr, cg, cb)
      setT(r.value, v)
      if rawget(r, "under") then setT(r.under, x.under or "") end
      -- behind the next one: a little dimmer, so the eye lands on what the button does
      r:SetAlpha(x.alpha or (f.static and i > 1) and 0.6 or 1)
      end
      if not r:IsShown() then r:Show() end
    elseif r:IsShown() then
      r.entry, r.sig = nil, nil
      r:Hide()
    end
  end
  local lastRow = n > 0 and f.rows[n] or f.sep
  if rawget(f, "moreAt") ~= lastRow then   -- re-anchored only when the last row changes
    f.moreAt = lastRow
    f.more:ClearAllPoints()
    if f.static then f.more:SetPoint("TOPLEFT", lastRow, "BOTTOMLEFT", 6, -3)
    else f.more:SetPoint("BOTTOMLEFT", lastRow, "TOPLEFT", 6, 3) end
  end
  setT(f.more, #q > rowsMax and ("+" .. (#q - rowsMax) .. " more") or "")
  local h = f.fixed + (#q > rowsMax and MORE_H or 0) + n * (ROW_H + 2)
  -- a tab of the auction house window (Sell, Buy): one height that doesn't change as the list empties or when you
  -- switch tabs, so the window never has to resize (8 Dec: smooth)
  if rawget(f, "ahTab") then h = SQ.tabHeight(f) end
  local locked = rawget(f, "secure") and InCombatLockdown and InCombatLockdown()   -- a window with a secure button: not in combat
  if not rawget(f, "sizing") and not locked and math.abs((f:GetHeight() or 0) - h) > 0.5 then f:SetHeight(h) end
  return n
end
local function progress(f, label, done, all)
  if rawget(f, "noProgress") then return end
  setT(f.done, label)
  local bw = (f.bar:GetWidth() or (W - 2 * PAD))
  f.allNow = all
  local function draw(v)   -- the total and the bar, at value v (against the list's total now, even mid-count)
    local a = rawget(f, "allNow") or all
    setT(f.total, coins(math.floor(v + 0.5)) .. ns.MarginUI.S.grey .. " of |r" .. coins(a))
    local fw = math.max(0.01, a > 0 and bw * math.min(v, a) / a or 0)
    if math.abs((rawget(f, "fillW") or -1) - fw) > 0.25 then f.fillW = fw f.fill:SetWidth(fw) end
  end
  -- going up (a post or purchase landed): the total counts up and the bar eases to it (9 Dec); down or the same:
  -- at once
  local shown = rawget(f, "doneTo")
  if shown ~= done then
    local from = rawget(f, "doneShown")
    f.doneTo = done
    if ns.MarginUI.tween and from and done > from and f:IsShown() then
      ns.MarginUI.tween(f.total, from, done, 0.4, function(v) f.doneShown = v draw(v) end)
    else
      if ns.MarginUI.tween then ns.MarginUI.tween(f.total, done, done, 0, function(v) f.doneShown = v draw(v) end) end
      f.doneShown = done
      draw(done)
    end
  elseif rawget(f, "allWas") ~= all then
    draw(rawget(f, "doneShown") or done)
  end
  f.allWas = all
end
-- The auction house window's height for Sell and Buy: room for every row it can show, and the "+N more" line.
function SQ.tabHeight(f)
  f = f or _G.MarginToolsSellQueue or _G.MarginToolsBuyQueue
  if not f then return nil end
  return (rawget(f, "fixed") or f.fixed or 0) + MORE_H + (f.maxRows or ROWS) * (ROW_H + 2)
end
SQ.ui = { build = build, place = place, drawRows = drawRows, progress = progress, setT = setT, plain = plain,
  coins = coins, itemName = itemName, MAX_ROWS = MAX_ROWS }

-- ---------------------------------------------------------------- drawing
-- The window, made once (ahead of time by SQ.prebuild, so the first Sell tab doesn't stop to build it).
function SQ.make()
  local f = build({ name = "MarginToolsSellQueue", title = "MARGIN", ahTab = "sell", key = "sellQueue",
    hint = "Right-click: skip \194\183 Shift+right-click: never",
    button = "MarginToolsPostButton", click = function() SQ.post() end, rowClick = rowClick, rowEnter = rowEnter,
    tick = function() SQ.tick() end, refresh = function() SQ.refresh() end })
  ownLine(f)
  return f
end
function SQ.prebuild()
  if win or (InCombatLockdown and InCombatLockdown()) then return end   -- (a secure button: not in a fight)
  win = SQ.make()
end

function SQ.shouldShow()
  if not SQ.on() then return false end
  local A = AuctionHouseFrame
  if not (A and A.IsShown and A:IsShown()) then return false end
  local MA = ns.MarginAuction
  if MA and MA.closedVisit then return false end
  return not (MA and MA.tab) or MA.tab() == "sell"   -- the Sell tab of the auction house window (8 Dec)
end

-- The first of these that fits the line under the button, or nil: without room the deposit goes (in whole silver first)
-- instead of ending in "...". Measured once per text.
local ruler, wide, measured = nil, {}, 0
function SQ.fits(f, ...)
  local room = tonumber((f.info:GetWidth())) or 0
  local o = rawget(f, "own")   -- ("Set price" takes the end of the line)
  if o and o.set:IsShown() then room = room - (tonumber((o.set:GetWidth())) or 0) - 6 end
  for i = 1, select("#", ...) do
    local t = select(i, ...)
    if not wide[t] then
      ruler = ruler or fs(f, 10)
      ruler:Hide()
      ruler:SetText(t)
      if measured >= 60 then wide, measured = {}, 0 end
      wide[t], measured = tonumber((ruler:GetStringWidth())) or 0, measured + 1
    end
    if room <= 0 or wide[t] <= room then return t end
  end
end
local lastKey
local early = -1e9   -- a click on Post that found the house busy with a question of Margin's own
function SQ.refresh()
  if not SQ.shouldShow() then
    if win and win:IsShown() then win:Hide() end
    return
  end
  local q = SQ.queue()
  if #q == 0 and postedTotal == 0 and not posting then
    if win and win:IsShown() then win:Hide() end
    return
  end
  win = win or SQ.make()
  local f = win
  place(f)
  local e = q[1]
  if (e and e.id) ~= cur.id then cur.id, cur.since, note = e and e.id, GetTime(), nil end
  if askConfirm and not (e and e.id == askConfirm.id) then askConfirm = nil end   -- skipped or swapped: not that one

  -- rows
  local left = 0
  for _, x in ipairs(q) do left = left + (SQ.priceFor(x.id) or x.each) * x.count end
  drawRows(f, q, function(x) return x.count end, function(x)
    local v = coins((SQ.priceFor(x.id) or x.each) * x.count)
    return ns.MarginAuction.ownPrice(x.id) and ns.MarginUI.S.gold .. v .. "|r" or v   -- (yours: gold)
  end)

  -- header and progress
  local key = GetBindingKey and GetBindingKey(BIND)
  setT(f.left, (#q > 0 and (#q .. " left") or "") .. (key and ((#q > 0 and " \194\183 " or "") .. "key " .. key) or ""))
  progress(f, "Posted", postedTotal, postedTotal + left)

  -- info line and button
  local b = f.button
  local ready = false
  f.info.onClick = nil
  drawOwn(f, e, (note or askConfirm) and not posting)
  if posting then
    setT(f.info.text, "Posting " .. itemName(posting.id) .. "...")
    setT(b.text, "Posting...")
  elseif not e then
    local hidden = ns.MarginAuction and ns.MarginAuction.neverCount and ns.MarginAuction.neverCount() or 0
    if hidden > 0 then
      f.info.onClick = function() ns.MarginAuction.bagsUnhide() SQ.refresh() end
      setT(f.info.text, hidden .. (hidden == 1 and " item" or " items") .. " never sold \194\183 " .. ns.MarginUI.S.gold .. "Show them again|r")
    else
      setT(f.info.text, "Bags done.")
    end
    setT(b.text, "All posted \194\183 " .. plain(postedTotal))
  elseif askConfirm then
    ready = true
    setT(f.info.text, "|cffff9040" .. (note or "The auction house asks you to confirm this one.") .. "|r")
    setT(b.text, "Confirm post")
  elseif not priced(e) then   -- (the house being busy never takes a known price off the button: it only greys it)
    setT(f.info.text, "Looking up the lowest listing...")
    setT(b.text, "Checking price...")
  elseif okBelow[e.id] and belowVendor(e.id, SQ.priceFor(e.id) or e.each) then
    ready = SQ.ready(e) or ns.MarginHouse.looksFree()
    local _, v = belowVendor(e.id, SQ.priceFor(e.id) or e.each)
    local says = "|cffff9040A vendor pays " .. coins(v) .. " each"
    setT(f.info.text, SQ.fits(f, says .. ", more than this sells for after the cut.|r", says .. ", more than this.|r") or says .. ".|r")
    setT(b.text, "Post anyway")
  else
    ready = SQ.ready(e) or ns.MarginHouse.looksFree()
    local each = SQ.priceFor(e.id) or e.each
    local loc = locFor(e)
    local qty = loc and postCount(e, loc) or e.count
    local low = known(e.id) and ns.MarginHouse.lowest[e.id]
    local AH = C_AuctionHouse
    local dep
    if loc and AH then
      local dk = tostring(e.id) .. ":" .. tostring(e.bag) .. ":" .. tostring(e.slot) .. ":" .. tostring(qty)
      dep = depCache[dk]
      if not dep then
        local isC = commodityAt(loc)
        local ok, v
        if isC ~= false and AH.CalculateCommodityDeposit then ok, v = pcall(AH.CalculateCommodityDeposit, e.id, DURATION, qty)
        elseif AH.CalculateItemDeposit then ok, v = pcall(AH.CalculateItemDeposit, loc, DURATION, qty) end
        if ok and tonumber(v) then dep = v depCache[dk] = v end
      end
    end
    local full = function(c) return ns.MarginGold and ns.MarginGold.coins and ns.MarginGold.coins(c) or plain(c) end   -- with copper
    local own = ns.MarginAuction.ownPrice(e.id)
    local gap, fair = under(e.id)
    local where = low and "Lowest " .. full(low) or known(e.id) and "None listed" or "Not checked"
    local line = own and where .. " \194\183 " .. ns.MarginUI.S.gold .. "yours " .. full(each) .. "|r" or low and where .. " \194\183 you " .. full(each)
      or where .. " \194\183 Margin price " .. coins(each)
    local whole = (own or low) and line .. " each" or line
    local text
    if note then text = note
    elseif GetTime() - early < 1.5 then text = SQ.fits(f, "The auction house was busy for a moment. Click again.") or "Busy for a moment. Click again."
    elseif gap and gap >= fair * 0.1 then   -- the market went above your price
      local seen = low and math.max(1, math.floor(low)) == ns.MarginAuction.fairPrice(e.id)
      local less = "|cffff9040" .. (seen and "Lowest " or "Usually ") .. full(fair)
      text = SQ.fits(f, less .. ": yours is " .. coins(gap) .. " less|r") or less .. ", yours " .. coins(own) .. "|r"
    else
      text = dep and SQ.fits(f, whole .. " \194\183 deposit " .. coins(dep), whole .. " \194\183 deposit " .. coins(math.ceil(dep / 100) * 100), line .. " \194\183 deposit " .. coins(math.ceil(dep / 100) * 100)) or SQ.fits(f, whole) or line
    end
    setT(f.info.text, text)
    -- (a price of yours from another day, far under the market: the first click only said so)
    setT(b.text, asked == e.id and tooOld(e.id) and "Post anyway" or "Post " .. (qty > 1 and (qty .. " ") or "") .. "for " .. plain(each * qty))
  end
  b.ready = ready
  b:look(ready)
  if posting then b:wait(true) elseif ready or not e then b:wait(false) else b:wait() end
  if not f:IsShown() then f:Show() end
end

-- Ten times a second while shown: finish a stuck post, send the next lookup, redraw (text only changes when it
-- differs, MarginUI.setText).
function SQ.tick()
  -- no word back: let the next click try, but keep the post to count if the house answers late (a slow server)
  if posting and GetTime() - posting.at > 2.5 then late[#late + 1] = { p = posting, at = GetTime() } posting = nil end
  while late[1] and GetTime() - late[1].at > 30 do table.remove(late, 1) end
  while owed[1] and GetTime() - owed[1].at > 3 do table.remove(owed, 1) end   -- its "created" isn't coming
  if not SQ.shouldShow() then if win then win:Hide() end return end
  if note ~= noted then noted, notedAt = note, GetTime() end
  if note and not askConfirm and GetTime() - notedAt > 8 then note, noted = nil, nil end   -- (read by now: the line and Set price are back)
  wanted()
  local q = SQ.queue()
  SQ.prefetch(q)
  SQ.check(q)
end
-- Drawn again only when something it shows changed, or once a second, as Buy is (12/29/2026: all of it ten times a second,
-- and again for every page of a scan, was several times the scan's own work).
local drawn, drawnAt = nil, 0
function SQ.check(q)
  if not SQ.shouldShow() then if win then win:Hide() end return end
  q = q or SQ.queue()
  local e, t = q[1], GetTime()
  local look = table.concat({ #q, e and e.id or 0, e and e.count or 0, posting and posting.at or 0, note or "", askConfirm and askConfirm.id or 0, front or 0, postedTotal,
    tostring(e and (SQ.ready(e) or ns.MarginHouse.looksFree())), tostring(priced(e)), tostring(e and known(e.id)), ns.MarginHouse.rev,
    tostring(t - early < 1.5), tostring(edit ~= nil) }, "|")
  if look ~= drawn or t - drawnAt >= 1 or t < drawnAt then
    SQ.refresh()
    drawn, drawnAt = look, t
  end
end

-- ---------------------------------------------------------------- posting
function SQ.post()
  local AH = C_AuctionHouse
  -- the game asked "are you sure?" last click: this click is the yes
  if askConfirm then
    local c = askConfirm
    askConfirm = nil
    -- still the item up next, still in that slot (a bag moved since would post something else at its price)
    local e0 = SQ.queue()[1]
    local here
    if C_Item and C_Item.GetItemID and c.loc and not (C_Item.DoesItemExist and not C_Item.DoesItemExist(c.loc)) then
      local okI, v = pcall(C_Item.GetItemID, c.loc)
      if okI and type(v) == "number" then here = ns.MarginVersions.at(c.loc) or v end
    end
    if not (e0 and e0.id == c.id) or (here and here ~= c.id) then
      if ns.MarginAuction then ns.MarginAuction.bagsChanged() end
      SQ.refresh()
      return false
    end
    local ok
    if c.isC and AH.ConfirmPostCommodity then ok = pcall(AH.ConfirmPostCommodity, c.loc, DURATION, c.qty, c.each)
    elseif AH.ConfirmPostItem then ok = pcall(AH.ConfirmPostItem, c.loc, DURATION, c.qty, nil, c.each) end
    if ok then posting = { at = GetTime(), id = c.id, value = c.each * c.qty, commodity = c.isC } end
    SQ.refresh()
    return ok and true or false
  end
  endEdit()   -- (what you typed is the price)
  local q = SQ.queue()
  local e = q[1]
  local go = SQ.ready(e)
  local looked = ns.MarginHouse.looksFree()
  ns.MarginHouse.clicked = GetTime()   -- (your auctions aren't asked for while you're clicking: MarginUndercut.lua)
  if e and ns.MarginHouse.time and not (posting and posting.id ~= e.id) then
    ns.MarginHouse.time("sell", "click", e.id, not go and (posting and "the last post was still on its way" or not priced(e) and "no price yet" or "the house was busy") or nil)
  end
  if not go then
    if priced(e) and looked then early = GetTime() SQ.refresh() end   -- (it looked free: say so. Margin's own questions wait for you now)
    return false
  end
  local loc = locFor(e)
  if not (AH and loc) then return false end
  -- the slot must still hold this item: a bag moved since the list was made could put something else there,
  -- which would then be posted at this item's price
  local here
  if C_Item and C_Item.GetItemID and not (C_Item.DoesItemExist and not C_Item.DoesItemExist(loc)) then
    local ok, v = pcall(C_Item.GetItemID, loc)
    if ok and type(v) == "number" then here = ns.MarginVersions.at(loc) or v end
  end
  if here and here ~= e.id then
    if ns.MarginAuction then ns.MarginAuction.bagsChanged() end
    SQ.refresh()
    return false
  end
  if C_Item and C_Item.DoesItemExist and not C_Item.DoesItemExist(loc) then
    if ns.MarginAuction then ns.MarginAuction.bagsChanged() end
    SQ.refresh()
    return false
  end
  local each = SQ.priceFor(e.id)
  if not each then return false end
  -- a vendor pays more: the first click only warns (the button says Post anyway); the next one posts
  if belowVendor(e.id, each) and not okBelow[e.id] then
    okBelow[e.id] = true
    SQ.refresh()
    return false
  end
  if tooOld(e.id) then
    if asked ~= e.id then asked = e.id SQ.refresh() return false end
    okOld[e.id] = true
  end
  local qty, isC = postCount(e, loc)
  local ok, needsConfirm
  lastClick = GetTime()
  if isC and AH.PostCommodity then
    ok, needsConfirm = pcall(AH.PostCommodity, loc, DURATION, qty, each)
  elseif AH.PostItem then
    ok, needsConfirm = pcall(AH.PostItem, loc, DURATION, qty, nil, each)
  end
  -- The game can answer "are you sure?" (its warning, e.g. under what a vendor pays) instead of posting. Margin
  -- doesn't answer for you: the button says Confirm post and your next click is the yes. (Unanswered, a post
  -- used to hang; 8 Dec it was answered automatically, which skipped the warning: a player's report.)
  if ok and needsConfirm == true and okBelow[e.id] then
    -- you already said yes to its vendor warning on Margin's button: this click is the yes to the game's too
    if isC and AH.ConfirmPostCommodity then ok = pcall(AH.ConfirmPostCommodity, loc, DURATION, qty, each)
    elseif AH.ConfirmPostItem then ok = pcall(AH.ConfirmPostItem, loc, DURATION, qty, nil, each) end
    needsConfirm = false
  end
  if ok and needsConfirm == true then
    askConfirm = { loc = loc, qty = qty, each = each, isC = isC, id = e.id }
    note = "The auction house asks you to confirm this one (it may be under what a vendor pays)."
    SQ.refresh()
    return false
  end
  if not ok then note = "Couldn't post that one. Right-click it to skip." SQ.refresh() return false end
  if ns.MarginHouse.time then ns.MarginHouse.time("sell", "sent", e.id, isC and "stack" or "one item") end
  posting = { at = GetTime(), id = e.id, value = each * qty, qty = qty, each = each, commodity = isC, multi = (not isC) and qty > 1 }
  SQ.refresh()
  return true
end

-- p: a post that came back late (else the one on its way)
local function posted(p)
  if not p then
    p = posting
    if not p then return end
    posting = nil
  end
  postedTotal = postedTotal + p.value
  if ns.MarginHouse.time then ns.MarginHouse.time("sell", "done", p.id) end
  if ns.MarginUndercut and ns.MarginUndercut.notePosted then pcall(ns.MarginUndercut.notePosted, p.id, p.qty, p.each, p.commodity and 1 or p.qty) end
  if ns.MarginUI and ns.MarginUI.used then ns.MarginUI.used("sell") end
  local MA = ns.MarginAuction
  if MA then
    if p.commodity then MA.bags.posted[p.id] = true else itemPosted[p.id] = true end
    if ns.MarginMail and ns.MarginMail.markAgain then ns.MarginMail.markAgain(p.id, false) end
    MA.bagsChanged()
  end
  if front == p.id then front = nil end
  SQ.refresh()
  wanted()
end
SQ.posted = posted

-- A post counted early (on the house's "ready") that's refused after all: it goes back on the list. The house
-- answers posts in order, so a refusal is for the oldest one still without its "created". Bags are the truth either
-- way: an item that did go is no longer in them, so it can't come back by mistake.
refused = function(why)
  local o = table.remove(owed, 1)
  if not (o and GetTime() - o.at < 3) then return false end
  local p = o.p
  postedTotal = math.max(0, postedTotal - (p.value or 0))
  local MA = ns.MarginAuction
  if MA then MA.bags.posted[p.id] = nil itemPosted[p.id] = nil MA.bagsChanged() end
  note = (why and (why .. " ") or "") .. "The last one didn't post: it's back on the list."
  return true
end
-- Is this error message one of the auction house's? (Its own strings, in your language; English words as a fallback.)
local AH_ERRORS = { "ERR_AUCTION_DATABASE_ERROR", "ERR_AUCTION_HOUSE_DISABLED", "ERR_AUCTION_BAG", "ERR_AUCTION_BOUND_ITEM",
  "ERR_AUCTION_CONJURED_ITEM", "ERR_AUCTION_ENOUGH_ITEMS", "ERR_AUCTION_LIMITED_DURATION_ITEM", "ERR_AUCTION_QUEST_ITEM",
  "ERR_AUCTION_REPAIR_ITEM", "ERR_AUCTION_USED_CHARGES", "ERR_AUCTION_WRAPPED_ITEM", "ERR_AUCTION_MIN_BID",
  "ERR_NOT_ENOUGH_MONEY", "ERR_ITEM_NOT_FOUND", "ERR_ITEM_LOCKED", "ERR_AUCTION_HIGHER_BID" }
auctionError = function(msg)
  if type(msg) ~= "string" or msg == "" then return false end
  for _, k in ipairs(AH_ERRORS) do
    local v = rawget(_G, k)
    if type(v) == "string" and v ~= "" and (msg == v or msg:find(v, 1, true)) then return true end
  end
  local m = msg:lower()
  return (m:find("auction") or m:find("enough money") or m:find("deposit")) and true or false
end
SQ.auctionError = auctionError

local ev = CreateFrame("Frame")
for _, e in ipairs({ "AUCTION_HOUSE_AUCTION_CREATED", "AUCTION_HOUSE_THROTTLED_SYSTEM_READY", "AUCTION_HOUSE_CLOSED", "AUCTION_HOUSE_SHOW", "BAG_UPDATE_DELAYED",
    "UI_ERROR_MESSAGE", "COMMODITY_SEARCH_RESULTS_UPDATED", "ITEM_SEARCH_RESULTS_UPDATED", "AUCTION_HOUSE_POST_ERROR",
    "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED", "AUCTION_HOUSE_BROWSE_RESULTS_ADDED",
    "AUCTION_MULTISELL_UPDATE", "AUCTION_MULTISELL_FAILURE" }) do
  pcall(ev.RegisterEvent, ev, e)
end
ev:SetScript("OnEvent", function(_, event, a1, a2)
  -- Settings > Features (1.9): off does nothing here, except tidy up when the auction house closes
  if event ~= "AUCTION_HOUSE_CLOSED" and ns.MarginUI.on and not ns.MarginUI.on("ah") then return end
  if event == "AUCTION_HOUSE_SHOW" then visitAt = time() end
  if event == "AUCTION_HOUSE_CLOSED" then
    endEdit()
    posting, front, note, postedTotal, asked, okOld = nil, nil, nil, 0, nil, {}
    if win then win.anchoredTo = nil end
    searched, itemPosted, tries, browse, owed, late, okBelow, askConfirm, depCache = {}, {}, {}, nil, {}, {}, {}, nil, {}
    if win then win:Hide() end
    return
  end
  -- posted: one auction, or the last of several copies of an item (a multisell)
  if event == "AUCTION_HOUSE_AUCTION_CREATED" then
    if owed[1] then table.remove(owed, 1) return end   -- the word for a post already counted (the oldest)
    -- the house answers in order: a post that timed out is older than the one on its way
    if late[1] then
      if late[1].p.multi then return end   -- a copy of a late multisell: it counts when the last one's in
      posted(table.remove(late, 1).p) return
    end
    if not (posting and posting.multi) then posted() return end
  end
  -- snappy (8 Dec): the house ready for the next message means it took the post; the next click needn't wait for
  -- "created" too (if it did say no after all, its error comes back and the item returns to the list)
  if event == "AUCTION_HOUSE_THROTTLED_SYSTEM_READY" and posting and not posting.multi and GetTime() - posting.at > 0.05 then
    owed[#owed + 1] = { p = posting, at = GetTime() }
    posted() return
  end
  if event == "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED" or event == "AUCTION_HOUSE_BROWSE_RESULTS_ADDED" then pcall(browseIn) end
  if event == "AUCTION_MULTISELL_UPDATE" then
    if tonumber(a1) and tonumber(a2) and a1 >= a2 then
      if late[1] and late[1].p.multi then posted(table.remove(late, 1).p) return end
      if posting then posted() return end
    end
  end
  if event == "AUCTION_HOUSE_POST_ERROR" or event == "AUCTION_MULTISELL_FAILURE" then
    -- the oldest post without an answer: one counted early, else the one on its way
    if not refused() then
      if late[1] then table.remove(late, 1)   -- the late one was refused: it was never counted
      elseif posting then posting = nil note = "The auction house didn't take that one. Click to try again, or right-click to skip." end
    end
  end
  if event == "BAG_UPDATE_DELAYED" then
    depCache = {}   -- an item moved or a stack changed: ask again
    if next(itemPosted) and not posting then itemPosted = {} end   -- the bags have caught up: copies left come back
  end
  if event == "UI_ERROR_MESSAGE" then
    -- only the auction house's own errors (out of gold, can't be auctioned...): a spell or "you're moving" message
    -- isn't about the post
    if not auctionError(a2 or a1) then return end
    if not refused(tostring(a2 or a1)) then
      if late[1] then table.remove(late, 1) return end   -- the late one was refused: it was never counted
      if not posting then return end
      posting = nil note = tostring(a2 or a1)
    end
  end
  if not (win and win:IsShown()) then return end
  -- (these come for every page of a scan, and for every search of anyone's)
  if event == "AUCTION_HOUSE_THROTTLED_SYSTEM_READY" or event == "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED" or event == "AUCTION_HOUSE_BROWSE_RESULTS_ADDED" then SQ.check()
  else SQ.refresh() end
end)

-- for tests
function SQ.state() return { posting = posting, front = front, total = postedTotal, note = note, late = #late } end
function SQ.window() return win end
function SQ.typing() return edit ~= nil end
