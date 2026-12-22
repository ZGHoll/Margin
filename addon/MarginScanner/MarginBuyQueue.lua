-- Margin Tools: Buy your list, the quick way (1.7.21). The same window as Sell your bags (MarginSellQueue.lua),
-- under the Margin panel at the auction house, for your shopping list (MarginShop.lua): what you still need, each
-- row tinted by quality, the item you're buying at the bottom right above one gold button that never moves.
-- Prices ready ahead: when the auction house opens, Margin looks up every item on the list in the background, in
-- order, and works out what the amount you still need will cost from the cheapest listings (rows show "~43g").
-- One click an item (8 Dec): "Buy 40 for ~43g" asks for the exact price, and when it comes back at what the
-- listings showed, it's bought then and there (BQ.onPrice). The next item slides into place. If the exact price is
-- over what was looked up (cheap listings sold), the button turns into "Confirm 43g 07s" (or "Confirm anyway", in
-- orange, when it's well over) and waits for a second click.
-- Gear and other single listings can't be bought by quantity: the button opens their listings instead.
-- Rows: click to buy it next; right-click to skip it this visit. Key: Key Bindings > Margin Tools > Buy next.
-- Settings > Auction house > Quick buy window turns it off (the panel's shopping list returns).
MarginBuyQueue = MarginBuyQueue or {}
local BQ = MarginBuyQueue

local BIND = "CLICK MarginToolsBuyButton:LeftButton"
_G["BINDING_NAME_" .. BIND] = "Buy next item (shopping list)"
local FRESH = 120           -- a cost older than two minutes is looked up again once you stop clicking (the exact
                            -- price is asked for at the click anyway, and checked against this)
local CALM = 3              -- no click for this long: you've stopped
local JUMP = 1.15           -- exact price this much over the looked-up one: say so

local function gdb() return MarginGold and MarginGold.db and MarginGold.db() end
function BQ.on() if MarginUI and MarginUI.on and not MarginUI.on("ah") then return false end local d = gdb() return not (d and d.buyQueue == false) end
local function MSh() return MarginShop end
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
local held                  -- { id, at }: a click made while the auction house was busy; it buys that item the moment it can
local unsure = {}           -- item id -> true: a purchase of it got no answer; the next one waits for Confirm
local BUY_WAIT = 10         -- a purchase with no word back after this long: the button is freed (see BQ.tick)

-- ---------------------------------------------------------------- the list
function BQ.queue()
  local MS = MSh()
  local l = MS and MS.list()
  if not l then return {} end
  local out = {}
  for _, e in ipairs(l.buy) do
    local need = MS.missing(e[1])
    if need > 0 and not skipped[e[1]] then out[#out + 1] = { id = e[1], need = need, want = e[2] } end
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
    if c then c.at = e.at end   -- (as old as the listings it came from)
    est[x.id] = c
    e = c
  end
  return e
end

local function fresh(id) local e = est[id] return e and now() - e.at <= FRESH end
-- How many one click buys: what you still need, or every one listed when there are fewer than that (asking for more
-- than is listed gets no price back).
function BQ.qtyFor(x)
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
  -- without a click, and one that's only for a newer price until you've stopped: one out would hold up your next buy.
  local t = now()
  if held then return end
  local ahead = q[1] and est[q[1].id]
  if ahead and t - lastClick < 0.5 then return end
  local calm = t - lastClick >= CALM
  if MarginSellQueue and MarginSellQueue.wantsHouse and MarginSellQueue.wantsHouse() then return end
  local AH = C_AuctionHouse
  if not (AH and AH.SendSearchQuery and AH.MakeItemKey) then return end
  for _, x in ipairs(q) do
    local quiet = none[x.id] and t - none[x.id] < 60   -- nothing listed a minute ago: not asked again yet
    if isCommodity(x.id) ~= false and (not est[x.id] or calm and not fresh(x.id)) and not quiet and (not searched[x.id] or t - searched[x.id] > 6) then
      searched[x.id] = t
      local sorts = { { sortOrder = (Enum and Enum.AuctionHouseSortOrder and Enum.AuctionHouseSortOrder.Price) or 0, reverseSort = false } }
      pcall(AH.SendSearchQuery, AH.MakeItemKey(x.id), sorts, true)
      return
    end
  end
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
    local normal = MarginAuction and MarginAuction.normal and MarginAuction.normal(p.id)
    if not (normal and normal > 0 and p.total <= normal * p.qty * 1.05) then return end
  end
  if GetMoney and p.total > (GetMoney() or 0) then return end
  if unsure[p.id] then return end   -- the last purchase of it got no answer: you check, then Confirm
  MS.confirm()
end

function BQ.click()
  lastClick = now()
  local MS = MSh()
  if MS and not MS.list() then if MS.open then MS.open() end return end   -- no list yet: paste one
  local q = BQ.queue()
  local x = q[1]
  if not (MS and x) then return end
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
    return   -- asking or buying: wait
  end
  if isCommodity(x.id) == false then MS.search(x.id) return end   -- gear: open its listings
  if none[x.id] and not est[x.id] then   -- nothing listed last time: look again
    none[x.id], searched[x.id] = nil, nil
    BQ.prefetch(q)
    BQ.refresh()
    return
  end
  -- the auction house is still busy: this click counts, and buys this item as soon as it's ready (BQ.goHeld)
  if not throttleReady() then held = { id = x.id, at = now() } BQ.refresh() return end
  held = nil
  BQ.ask(x)
end
-- A click that was made too early goes out on the auction house's own "ready" (an ask from a timer can go unanswered).
-- One click, one purchase: only the item that was on the button then, and only within a few seconds of the click.
local HOLD = 3
function BQ.goHeld()
  local h, MS = held, MSh()
  if not h then return end
  local x = BQ.queue()[1]
  if now() - h.at > HOLD or not (x and x.id == h.id) or (MS and MS.pending) or not BQ.shouldShow() then held = nil return end
  if not throttleReady() then return end
  held = nil
  BQ.ask(x)
end
-- The auction house answered about a purchase (MarginShop.lua): count it and show what's next right away.
local function count()
  local MS = MSh()
  local jb = MS and MS.justBought
  if jb and jb ~= lastBought then
    lastBought = jb
    spent = spent + (jb.total or 0)
    est[jb.id] = nil
    if front == jb.id then front = nil end
  end
end
function BQ.answered() count() BQ.refresh() end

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
  held = nil
  if MS and MS.pending and MS.pending.id ~= (BQ.queue()[1] or {}).id then MS.cancel() end
  BQ.refresh()
end
local function rowEnter(self)
  local x = self.entry
  if not (x and GameTooltip) then return end
  GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
  if GameTooltip.SetItemByID then GameTooltip:SetItemByID(x.id) end
  GameTooltip:AddLine(" ")
  local MS = MSh()
  GameTooltip:AddLine("Need " .. x.want .. ", have " .. (x.want - x.need), 0.92, 0.91, 0.87)
  local where = MS and MS.whereText and MS.whereText(x.id)
  if where then GameTooltip:AddLine("Counting " .. where, 0.61, 0.64, 0.72, true) end
  GameTooltip:AddLine("Click: buy this next", 0.84, 0.70, 0.42)
  GameTooltip:AddLine("Right-click: skip it this visit", 0.61, 0.64, 0.72)
  GameTooltip:Show()
end

function BQ.shouldShow()
  if not BQ.on() then return false end
  local A = AuctionHouseFrame
  if not (A and A.IsShown and A:IsShown()) then return false end
  local MS = MSh()
  if not MS then return false end   -- (no list: the Buy tab offers to paste one)
  local MA = MarginAuction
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
    bar:SetBackdropColor(MarginUI.rgb("navy", 1))
    bar:SetBackdropBorderColor(MarginUI.rgb("line", 1))
  end
  if MarginUI.round then MarginUI.round(bar, 6) end
  local G = MarginAuction and MarginAuction.goldButton
  bar.go = G and G(bar, "Paste a shopping list", function() local MS = MSh() if MS and MS.open then MS.open() end end)
    or CreateFrame("Button", nil, bar)
  bar.go:SetHeight(20)
  bar.go:SetPoint("LEFT", 8, 0)
  bar.go:SetPoint("RIGHT", -28, 0)
  bar.x = MarginUI.close(bar, function() pasteHidden = true bar:Hide() end)
  if bar.x then bar.x:ClearAllPoints() bar.x:SetPoint("RIGHT", -6, 0) end
  return bar
end

function BQ.make()
  local UIx = MarginSellQueue and MarginSellQueue.ui
  if not UIx then return nil end
  local f = UIx.build({ name = "MarginToolsBuyQueue", title = "MARGIN", ahTab = "buy", key = "buyQueue",
    hint = "Right-click: skip \194\183 Shift+right-click: remove",
    button = "MarginToolsBuyButton", click = BQ.click, rowClick = rowClick, rowEnter = rowEnter,
    tick = function() BQ.tick() end, refresh = function() BQ.refresh() end,
    header = { text = "Clear", onClick = function()
      local MS = MSh()
      if MS and MS.canUndo and MS.canUndo() then MS.undoClear()   -- (Undo, 10 s after Clear)
      elseif MS then MS.cancel() MS.clear() end
      BQ.refresh()
    end } })
  if f then f.pasteBar = pasteBar(f) end
  return f
end
function BQ.prebuild()
  if win or (InCombatLockdown and InCombatLockdown()) then return end
  win = BQ.make()
end

function BQ.refresh()
  local UIx = MarginSellQueue and MarginSellQueue.ui
  if not UIx then return end
  if not BQ.shouldShow() then
    if win and win:IsShown() then win:Hide() end
    return
  end
  win = win or BQ.make()
  local f = win
  UIx.place(f)
  local setT, coins, plain = UIx.setT, UIx.coins, UIx.plain
  local q = BQ.queue()
  local x = q[1]
  if (x and x.id) ~= f.curId then f.curId, note = x and x.id, nil end

  local left = 0
  for _, y in ipairs(q) do local e = estFor(y) if e then left = left + e.total end end
  UIx.drawRows(f, q, function(y) return y.need end, function(y)
    local e = estFor(y)
    local G = MarginUI.S.grey   -- (the theme's grey: Graphite too)
    if isCommodity(y.id) == false then return G .. "listings|r" end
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
  if pb then pb:SetShown((MS and MS.list()) and not pasteHidden and true or false) end
  local hb = rawget(f, "headerButton")
  local undo = MS and MS.undoText and MS.undoText()
  if hb then   -- Clear only with a list to clear; for 10 s after, Undo in its place (12/16)
    hb:SetShown((MS and MS.list() or undo) and true or false)
    setT(hb.text, undo and "Undo" or "Clear")
  end
  if not (MS and MS.list()) and undo then
    setT(f.info.text, undo .. " " .. MarginUI.S.gold .. "Undo|r")
    f.info.onClick = function() MS.undoClear() BQ.refresh() end
    setT(b.text, "Paste a shopping list")
    ready = true
  elseif not (MS and MS.list()) then
    setT(f.info.text, "Send a list from margintools.app, then paste it here.")
    setT(b.text, "Paste a shopping list")
    ready = true
  elseif not x then
    -- nothing to buy: bought here, or you already had it all (bags, bank, alts: 12/20, a list of 8 Runecloth with
    -- 94 in the bags said "Everything on the list is bought")
    local l = MS.list()
    local had = spent == 0 and not (type(l.bought) == "table" and next(l.bought))
    setT(f.info.text, (had and "You already have everything on the list (bags, bank or alts). "
      or "Everything on the list is bought. ") .. MarginUI.S.gold .. "Clear the list|r")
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
    setT(b.text, "Get price")
  elseif p and p.id == x.id and (p.state == "asking" or p.state == "starting") then
    setT(f.info.text, "Getting the exact price...")
    setT(b.text, "Checking...")
  elseif p and p.id == x.id and p.state == "buying" then
    setT(f.info.text, "Buying " .. (p.qty or x.need) .. " " .. UIx.itemName(x.id) .. "...")
    setT(b.text, "Buying...")
  elseif none[x.id] and not est[x.id] then
    -- only items with nothing listed are left: say so (the button looks again)
    ready = throttleReady()
    setT(f.info.text, note or "None listed at your auction house right now.")
    setT(b.text, "Look again")
  elseif isCommodity(x.id) == false then
    ready = true
    setT(f.info.text, note or "Sold listing by listing: pick one in the auction house.")
    setT(b.text, "Show listings")
  else
    ready = throttleReady()
    local e = estFor(x)
    local have = x.want - x.need
    local line = "Need " .. x.need .. (have > 0 and (" (have " .. have .. ")") or "")
    if held and held.id == x.id then ready, line = false, "Buying it as soon as the auction house is ready..."
    elseif e then
      line = line .. " \194\183 cheapest " .. coins(e.low) .. " each"
      if e.got < x.need then line = line .. " \194\183 |cffff9040only " .. e.got .. " listed|r" end
    end
    setT(f.info.text, note or line)
    setT(b.text, "Buy " .. BQ.qtyFor(x) .. (e and (" for ~" .. plain(e.total)) or ""))
  end
  b.ready = ready
  b:look(ready)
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
    if now() - p.buyAt > BUY_WAIT then
      unsure[p.id] = true
      p.state = "click"
      note = "No word back on that purchase. Check your mail before buying more."
    end
  end
  count()
  if held and now() - held.at > HOLD then held = nil end
  if not BQ.shouldShow() then if win then win:Hide() end return end
  BQ.prefetch(BQ.queue())
  BQ.refresh()
end

local ev = CreateFrame("Frame")
for _, e in ipairs({ "COMMODITY_SEARCH_RESULTS_UPDATED", "AUCTION_HOUSE_THROTTLED_SYSTEM_READY", "AUCTION_HOUSE_CLOSED", "AUCTION_HOUSE_SHOW" }) do pcall(ev.RegisterEvent, ev, e) end
ev:SetScript("OnEvent", function(_, event, id)
  -- Settings > Features (1.9): off does nothing here, except tidy up when the auction house closes
  if event ~= "AUCTION_HOUSE_CLOSED" and MarginUI.on and not MarginUI.on("ah") then return end
  if event == "AUCTION_HOUSE_THROTTLED_SYSTEM_READY" then BQ.goHeld() return end
  if event == "AUCTION_HOUSE_CLOSED" then
    held = nil
    front, skipped, est, searched, spent, note, unsure, none = nil, {}, {}, {}, 0, nil, {}, {}
    pasteHidden = false   -- back next visit
    lastBought = MarginShop and MarginShop.justBought
    if win then win:Hide() win.anchoredTo = nil end
    return
  end
  if event == "AUCTION_HOUSE_SHOW" then
    -- the auction house window may not be up yet on this frame (it loads on first use): try again shortly
    local MA = MarginAuction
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
    elseif C_AuctionHouse and C_AuctionHouse.GetNumCommoditySearchResults and (C_AuctionHouse.GetNumCommoditySearchResults(id) or 0) == 0 then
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
