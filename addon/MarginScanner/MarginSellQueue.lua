-- Margin Tools: Sell your bags, the quick way (1.7.20). A narrow window beside the auction house's Sell tab lists
-- what's worth posting from your bags, each row tinted by the item's quality. The item being posted sits at the
-- bottom, right above one gold button that never moves: "Post 20 for 22g". Click it and Margin posts straight to
-- the auction house (no sell box, no confirm), the row drops away and the next item slides into its place.
-- Speed: while you click, Margin looks up the next items' lowest listings in the background, so the button is
-- ready the moment the last post goes through. Price: 1 silver under the lowest listing when that's a sane price,
-- else Margin's normal price (MarginAuction.fairPrice), in whole silver (copper for things under a silver each).
-- Rows: click one to post it next; right-click to skip it this visit; Shift+right-click never sells it.
-- Key: Key Bindings > Margin Tools > Post next item. Settings > Auction house turns it off (the old section returns).
MarginSellQueue = MarginSellQueue or {}
local SQ = MarginSellQueue

local W, ROW_H, ROWS, PAD = 232, 24, 7, 8
local MAX_ROWS = 20         -- the most rows a resized window shows
local FIXED = 50 + 3 + 1 + 5 + 14 + 5 + 26 + PAD + 2   -- everything but the rows: header, progress, info, button
local DURATION = 2          -- 24 hours (1 = 12 h, 2 = 24 h, 3 = 48 h)
local FRESH = 120           -- a lowest listing looked up within 2 minutes counts as current
local KNOWN = 900           -- one from the last 15 minutes is good enough to post with straight away
local WAIT = 0.35           -- the longest the button waits for a lookup before using what's known
local BIND = "CLICK MarginToolsPostButton:LeftButton"
_G["BINDING_NAME_" .. BIND] = "Post next item (Sell your bags)"

local function gdb() return MarginGold and MarginGold.db and MarginGold.db() end
function SQ.on() local d = gdb() return not (d and d.sellQueue == false) end

local win
local front                 -- item id clicked to post next
local posting               -- { at, id, value, commodity } while a post is on its way
local searched = {}         -- item id -> GetTime() of the last lookup Margin sent
local itemPosted = {}       -- non-commodity items posted since the bags last changed (their copies come back after)
local postedTotal = 0       -- gold posted this visit (copper)
local cur = { id = nil, since = 0 }
local note                  -- a short message in the info line (an error), until the next item

-- ---------------------------------------------------------------- what's next, and at what price
function SQ.queue()
  local MA = MarginAuction
  if not (MA and MA.bagList) then return {} end
  local out = {}
  for _, e in ipairs(MA.bagList()) do
    if not MA.bags.skipped[e.id] and not e.cheap and not itemPosted[e.id] then out[#out + 1] = e end
  end
  if front then
    for i, e in ipairs(out) do
      if e.id == front then table.insert(out, 1, table.remove(out, i)) break end
    end
  end
  return out
end

local function fresh(id)
  local MH = MarginHouse
  local at = MH and MH.seenAt and MH.seenAt[id]
  return at and time() - at <= FRESH
end
SQ.fresh = fresh

-- Whole silver (the auction house's price boxes are in silver); under 1 silver each stays in copper, so cheap
-- stacks aren't priced up to a silver each.
local function silver(c)
  if c < 100 then return math.max(1, math.floor(c)) end
  return math.floor(c / 100) * 100
end
function SQ.priceFor(id)
  local p = MarginAuction and MarginAuction.fairPrice and MarginAuction.fairPrice(id)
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
local function known(id)
  local MH = MarginHouse
  local at = MH and MH.seenAt and MH.seenAt[id]
  return at and time() - at <= KNOWN
end
function SQ.ready(e)
  if not e or posting or not throttleReady() then return false end   -- a post the house isn't ready for gets lost
  return known(e.id) or (GetTime() - cur.since) >= WAIT
end

-- ---------------------------------------------------------------- background lookups
-- One search at a time, whenever the auction house will take one, down the whole list in order: by the time you
-- reach an item its lowest listing is already in.
function SQ.prefetch(q)
  if posting or not throttleReady() then return end
  local AH = C_AuctionHouse
  if not (AH and AH.SendSearchQuery and AH.MakeItemKey) then return end
  local now = GetTime()
  for i = 1, #q do
    local id = q[i].id
    if not fresh(id) and (not searched[id] or now - searched[id] > 6) then
      searched[id] = now
      local sorts = { { sortOrder = (Enum and Enum.AuctionHouseSortOrder and Enum.AuctionHouseSortOrder.Price) or 0, reverseSort = false } }
      pcall(AH.SendSearchQuery, AH.MakeItemKey(id), sorts, true)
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
local function setT(f, t) if MarginUI and MarginUI.setText then MarginUI.setText(f, t) else f:SetText(t) end end
local function plain(c)
  c = math.floor(c or 0)
  local g, s = math.floor(c / 10000), math.floor(c / 100) % 100
  if g > 0 then return s > 0 and string.format("%dg %02ds", g, s) or (g .. "g") end
  return s .. "s"
end
SQ.plain = plain
local function coins(c) return MarginGold and MarginGold.coins and MarginGold.coins(c, true) or plain(c) end

local function quality(id)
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
  if C_Item and C_Item.GetItemIconByID then return C_Item.GetItemIconByID(id) end
  return GetItemIcon and GetItemIcon(id)
end
local function itemName(id)
  return (C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(id)) or (GetItemInfo and GetItemInfo(id)) or ("Item " .. id)
end

-- Its usual spot: bottom edge level with the auction house's, just right of it (grows upward, so the button
-- never moves). Drag the title to move it; right-click the title puts it back.
local function anchorHome(f)
  f:ClearAllPoints()
  if AuctionHouseFrame then f:SetPoint("BOTTOMLEFT", AuctionHouseFrame, "BOTTOMRIGHT", 6, 0)
  else f:SetPoint("CENTER") end
end
local function place(f)
  local d = gdb()
  local p = d and type(d.pos) == "table" and d.pos.sellQueue
  if type(p) == "table" and tonumber(p[1]) then
    f:ClearAllPoints()
    f:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", tonumber(p[1]), tonumber(p[2]) or 0)
  else
    anchorHome(f)
  end
end

local function rowClick(self, button)
  local e = self.entry
  if not e then return end
  local MA = MarginAuction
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
local function rowEnter(self)
  if not (self.entry and GameTooltip) then return end
  GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
  if GameTooltip.SetItemByID then GameTooltip:SetItemByID(self.entry.id) end
  GameTooltip:AddLine(" ")
  GameTooltip:AddLine("Click: post this next", 0.84, 0.70, 0.42)
  GameTooltip:AddLine("Right-click: skip it this visit", 0.61, 0.64, 0.72)
  GameTooltip:AddLine("Shift+right-click: never sell it", 0.61, 0.64, 0.72)
  GameTooltip:Show()
end

local function build()
  local f = CreateFrame("Frame", "MarginToolsSellQueue", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
  local d0 = gdb()
  local sz = d0 and type(d0.size) == "table" and d0.size.sellQueue
  f:SetSize(type(sz) == "table" and tonumber(sz[1]) or W, 200)
  f.maxRows = type(sz) == "table" and tonumber(sz[2]) or ROWS
  f:SetFrameStrata("HIGH")
  f:SetToplevel(true)
  if f.SetBackdrop then
    f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
    f:SetBackdropColor(MarginUI.rgb("navy", 0.96))
    f:SetBackdropBorderColor(MarginUI.rgb("line", 1))
  end
  if MarginUI.round then MarginUI.round(f, 6) end
  f:SetMovable(true)
  f:EnableMouse(true)
  f:SetClampedToScreen(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", function(self) self:StartMoving() end)
  f:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local l, b = self:GetLeft(), self:GetBottom()
    if not (l and b) then return end
    self:ClearAllPoints()
    self:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", l, b)   -- kept by its bottom edge: grows upward
    local d = gdb()
    if d then d.pos = type(d.pos) == "table" and d.pos or {} d.pos.sellQueue = { math.floor(l + 0.5), math.floor(b + 0.5) } end
  end)
  f:SetScript("OnMouseUp", function(self, button)
    if button ~= "RightButton" then return end
    local d = gdb()
    if d and type(d.pos) == "table" then d.pos.sellQueue = nil end
    anchorHome(self)
  end)

  f.title = fs(f, 10, "GameFontNormal")
  f.title:SetText("SELL YOUR BAGS")
  if MarginUI.titleBand then MarginUI.titleBand(f, f.title) else f.title:SetPoint("TOPLEFT", PAD, -6) end
  f.left = fs(f, 10)
  f.left:SetPoint("TOPRIGHT", -PAD - 12, -7)

  -- resize: drag the corner grip (top right; the window keeps its bottom edge, so the button stays put).
  -- Width as you like; height sets how many rows it shows when there are that many.
  f:SetResizable(true)
  if f.SetResizeBounds then f:SetResizeBounds(190, FIXED + ROW_H + 2, 420, FIXED + MAX_ROWS * (ROW_H + 2) + 14)
  elseif f.SetMinResize then f:SetMinResize(190, FIXED + ROW_H + 2) f:SetMaxResize(420, FIXED + MAX_ROWS * (ROW_H + 2) + 14) end
  local grip = CreateFrame("Button", nil, f)
  grip:SetSize(14, 14)
  grip:SetPoint("TOPRIGHT", -2, -2)
  grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
  grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
  grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
  for _, t in ipairs({ grip:GetNormalTexture(), grip:GetHighlightTexture(), grip:GetPushedTexture() }) do
    if t and t.SetTexCoord then t:SetTexCoord(0, 1, 1, 0) end   -- the bottom-right grip, flipped for the top corner
  end
  grip:SetScript("OnMouseDown", function()
    f.sizing = true
    f:StartSizing("TOPRIGHT")
  end)
  grip:SetScript("OnMouseUp", function()
    f:StopMovingOrSizing()
    f.sizing = nil
    local l, b, w, h = f:GetLeft(), f:GetBottom(), f:GetWidth(), f:GetHeight()
    if l and b then
      f:ClearAllPoints()
      f:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", l, b)
    end
    f.maxRows = math.max(1, math.min(MAX_ROWS, math.floor(((h or 0) - FIXED + 1) / (ROW_H + 2))))
    local d = gdb()
    if d then
      d.size = type(d.size) == "table" and d.size or {}
      d.size.sellQueue = { math.floor((w or W) + 0.5), f.maxRows }
      if l and b then d.pos = type(d.pos) == "table" and d.pos or {} d.pos.sellQueue = { math.floor(l + 0.5), math.floor(b + 0.5) } end
    end
    SQ.refresh()
  end)
  f.grip = grip
  f.left:SetTextColor(MarginUI.rgb("grey"))

  f.done = fs(f, 10)
  f.done:SetPoint("TOPLEFT", PAD, -28)
  f.done:SetTextColor(MarginUI.rgb("grey"))
  f.total = fs(f, 10)
  f.total:SetPoint("TOPRIGHT", -PAD, -28)
  f.bar = f:CreateTexture(nil, "ARTWORK")
  f.bar:SetPoint("TOPLEFT", PAD, -42)
  f.bar:SetPoint("TOPRIGHT", -PAD, -42)
  f.bar:SetHeight(3)
  f.bar:SetColorTexture(MarginUI.rgb("bar", 1))
  f.fill = f:CreateTexture(nil, "OVERLAY")
  f.fill:SetPoint("TOPLEFT", f.bar, "TOPLEFT")
  f.fill:SetHeight(3)
  f.fill:SetColorTexture(MarginUI.rgb("goldFill", 1))

  -- the button, pinned to the bottom
  local b = CreateFrame("Button", "MarginToolsPostButton", f)
  b:SetHeight(24)
  b:SetPoint("BOTTOMLEFT", PAD, PAD)
  b:SetPoint("BOTTOMRIGHT", -PAD, PAD)
  b:RegisterForClicks("AnyUp")
  -- Margin's gold button (as on the auction house panel): light-to-deep gold, a bright edge, dark text with no
  -- shadow. While it waits (checking a price, posting) it turns to the outline style: navy with gold text.
  b.edge = b:CreateTexture(nil, "BORDER")
  b.edge:SetPoint("TOPLEFT", -1, 1)
  b.edge:SetPoint("BOTTOMRIGHT", 1, -1)
  b.edge:SetColorTexture(1, 1, 1, 1)
  b.bg = b:CreateTexture(nil, "ARTWORK")
  b.bg:SetAllPoints()
  b.bg:SetColorTexture(1, 1, 1, 1)
  b.rounded = MarginUI.roundTexture and MarginUI.roundTexture(b.edge, 4) and MarginUI.roundTexture(b.bg, 4)
  b.hi = b:CreateTexture(nil, "HIGHLIGHT")
  b.hi:SetAllPoints()
  b.hi:SetColorTexture(1, 1, 1, 0.10)
  if b.rounded then MarginUI.roundTexture(b.hi, 4) b.hi:SetVertexColor(1, 1, 1, 0.10) end
  b.text = b:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  b.text:SetPoint("CENTER")
  b.text:SetShadowOffset(0, 0)
  b.text:SetWordWrap(false)
  function b:look(ready)
    if self.lookReady == ready then return end
    self.lookReady = ready
    local paint = function(t, r, g, bl, a) if self.rounded then t:SetVertexColor(r, g, bl, a) else t:SetColorTexture(r, g, bl, a) end end
    if ready then
      paint(self.edge, MarginUI.rgb("goldHi", 1))
      paint(self.bg, 1, 1, 1, 1)
      local ok = pcall(function() self.bg:SetGradient("VERTICAL", CreateColor(MarginUI.rgb("gradBottom", 1)), CreateColor(MarginUI.rgb("gradTop", 1))) end)
      if not ok then paint(self.bg, MarginUI.rgb("goldFill", 1)) end
      self.text:SetTextColor(MarginUI.rgb("onGold", 1))
    else
      local g = MarginUI.C.gold
      paint(self.edge, g[1], g[2], g[3], 0.7)
      pcall(function() self.bg:SetGradient("VERTICAL", CreateColor(MarginUI.rgb("navy3", 1)), CreateColor(MarginUI.rgb("navy3", 1))) end)
      paint(self.bg, MarginUI.rgb("navy3", 1))
      self.text:SetTextColor(MarginUI.rgb("goldHi", 1))
    end
  end
  b:SetScript("OnClick", function() SQ.post() end)
  f.button = b

  -- the info line above it: lowest listing, your price, deposit
  f.info = CreateFrame("Button", nil, f)
  f.info:SetHeight(14)
  f.info:SetPoint("BOTTOMLEFT", b, "TOPLEFT", 0, 5)
  f.info:SetPoint("BOTTOMRIGHT", b, "TOPRIGHT", 0, 5)
  f.info.text = fs(f.info, 10)
  f.info.text:SetAllPoints()
  f.info.text:SetJustifyH("LEFT")
  f.info.text:SetTextColor(MarginUI.rgb("grey"))
  f.info:SetScript("OnClick", function()
    if f.info.unhide and MarginAuction then MarginAuction.bagsUnhide() SQ.refresh() end
  end)
  f.sep = f:CreateTexture(nil, "ARTWORK")
  f.sep:SetHeight(1)
  f.sep:SetPoint("BOTTOMLEFT", f.info, "TOPLEFT", -PAD, 5)
  f.sep:SetPoint("BOTTOMRIGHT", f.info, "TOPRIGHT", PAD, 5)
  f.sep:SetColorTexture(MarginUI.rgb("line", 1))

  -- rows, built bottom-up: rows[1] (the item up now) sits right on the line above the info
  f.rows = {}
  for i = 1, MAX_ROWS do
    local r = CreateFrame("Button", nil, f)
    r:SetHeight(ROW_H)
    r:SetPoint("BOTTOMLEFT", f.sep, "TOPLEFT", 4, 3 + (i - 1) * (ROW_H + 2))
    r:SetPoint("BOTTOMRIGHT", f.sep, "TOPRIGHT", -4, 3 + (i - 1) * (ROW_H + 2))
    r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    r.bg = r:CreateTexture(nil, "BACKGROUND")
    r.bg:SetAllPoints()
    r.edge = r:CreateTexture(nil, "ARTWORK")
    r.edge:SetPoint("TOPLEFT")
    r.edge:SetPoint("BOTTOMLEFT")
    r.edge:SetWidth(3)
    r.edge:SetColorTexture(MarginUI.rgb("gold", 1))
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
    r.hi = r:CreateTexture(nil, "HIGHLIGHT")
    r.hi:SetAllPoints()
    r.hi:SetColorTexture(1, 1, 1, 0.06)
    r:SetScript("OnClick", rowClick)
    r:SetScript("OnEnter", rowEnter)
    r:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    r:Hide()
    f.rows[i] = r
  end
  f.more = fs(f, 10)
  f.more:SetTextColor(MarginUI.rgb("grey"))

  local acc = 0
  f:SetScript("OnUpdate", function(_, dt)
    acc = acc + dt
    if acc < 0.05 then return end
    acc = 0
    SQ.tick()
  end)
  place(f)
  f:Hide()
  return f
end

-- ---------------------------------------------------------------- drawing
function SQ.shouldShow()
  if not SQ.on() then return false end
  local A = AuctionHouseFrame
  if not (A and A.IsShown and A:IsShown()) then return false end
  local MA = MarginAuction
  return MA and MA.sellShown and MA.sellShown() or false
end

local lastKey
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
  win = win or build()
  local f = win
  local e = q[1]
  if (e and e.id) ~= cur.id then cur.id, cur.since, note = e and e.id, GetTime(), nil end

  -- rows
  local left = 0
  for _, x in ipairs(q) do left = left + (SQ.priceFor(x.id) or x.each) * x.count end
  local rowsMax = f.maxRows or ROWS
  local n = math.min(#q, rowsMax)
  for i = 1, MAX_ROWS do
    local r, x = f.rows[i], q[i]
    if x and i <= n then
      r.entry = x
      local cr, cg, cb = quality(x.id)
      r.bg:SetColorTexture(cr, cg, cb, i == 1 and 0.22 or 0.10)
      r.edge:SetShown(i == 1)
      r.icon:SetTexture(icon(x.id))
      setT(r.count, x.count > 1 and tostring(x.count) or "")
      setT(r.name, itemName(x.id))
      r.name:SetTextColor(cr, cg, cb)
      setT(r.value, coins((SQ.priceFor(x.id) or x.each) * x.count))
      if not r:IsShown() then r:Show() end
    elseif r:IsShown() then
      r.entry = nil
      r:Hide()
    end
  end
  f.more:ClearAllPoints()
  local topRow = n > 0 and f.rows[n] or f.sep
  f.more:SetPoint("BOTTOMLEFT", topRow, "TOPLEFT", 6, 3)
  setT(f.more, #q > rowsMax and ("+" .. (#q - rowsMax) .. " more") or "")
  -- height: header + progress + "more" line + rows + info + button
  local h = FIXED + (#q > rowsMax and 14 or 0) + n * (ROW_H + 2)
  if not f.sizing and math.abs((f:GetHeight() or 0) - h) > 0.5 then f:SetHeight(h) end

  -- header and progress
  local key = GetBindingKey and GetBindingKey(BIND)
  setT(f.left, (#q > 0 and (#q .. " left") or "") .. (key and ((#q > 0 and " \194\183 " or "") .. "key " .. key) or ""))
  setT(f.done, "Posted")
  local all = postedTotal + left
  setT(f.total, coins(postedTotal) .. MarginUI.S.grey .. " of |r" .. coins(all))
  local bw = (f.bar:GetWidth() or (W - 2 * PAD))
  f.fill:SetWidth(math.max(0.01, all > 0 and bw * postedTotal / all or 0))

  -- info line and button
  local b = f.button
  local ready = false
  f.info.unhide = nil
  if posting then
    setT(f.info.text, "Posting " .. itemName(posting.id) .. "...")
    setT(b.text, "Posting...")
  elseif not e then
    local hidden = MarginAuction and MarginAuction.neverCount and MarginAuction.neverCount() or 0
    if hidden > 0 then
      f.info.unhide = true
      setT(f.info.text, hidden .. (hidden == 1 and " item" or " items") .. " never sold \194\183 " .. MarginUI.S.gold .. "Show them again|r")
    else
      setT(f.info.text, "Bags done.")
    end
    setT(b.text, "All posted \194\183 " .. plain(postedTotal))
  elseif not SQ.ready(e) then
    setT(f.info.text, "Looking up the lowest listing...")
    setT(b.text, "Checking price...")
  else
    ready = true
    local each = SQ.priceFor(e.id) or e.each
    local loc = locFor(e)
    local qty = loc and postCount(e, loc) or e.count
    local low = known(e.id) and MarginHouse.lowest[e.id]
    local AH = C_AuctionHouse
    local dep
    if loc and AH then
      local isC = commodityAt(loc)
      local ok, v
      if isC ~= false and AH.CalculateCommodityDeposit then ok, v = pcall(AH.CalculateCommodityDeposit, e.id, DURATION, qty)
      elseif AH.CalculateItemDeposit then ok, v = pcall(AH.CalculateItemDeposit, loc, DURATION, qty) end
      if ok and tonumber(v) then dep = v end
    end
    local full = function(c) return MarginGold and MarginGold.coins and MarginGold.coins(c) or plain(c) end   -- with copper
    local line = note or ((low and ("Lowest " .. full(low) .. " \194\183 you " .. full(each) .. " each")
      or ("None listed \194\183 Margin price " .. coins(each))) .. (dep and (" \194\183 deposit " .. coins(dep)) or ""))
    setT(f.info.text, line)
    setT(b.text, "Post " .. (qty > 1 and (qty .. " ") or "") .. "for " .. plain(each * qty))
  end
  b.ready = ready
  b:look(ready)
  if not f:IsShown() then f:Show() end
end

-- Ten times a second while shown: finish a stuck post, send the next lookup, redraw (text only changes when it
-- differs, MarginUI.setText).
function SQ.tick()
  if posting and GetTime() - posting.at > 2.5 then posting = nil end   -- no word back: let the next click try
  if not SQ.shouldShow() then if win then win:Hide() end return end
  SQ.prefetch(SQ.queue())
  SQ.refresh()
end

-- ---------------------------------------------------------------- posting
function SQ.post()
  local q = SQ.queue()
  local e = q[1]
  if not SQ.ready(e) then return false end
  local AH = C_AuctionHouse
  local loc = locFor(e)
  if not (AH and loc) then return false end
  if C_Item and C_Item.DoesItemExist and not C_Item.DoesItemExist(loc) then
    if MarginAuction then MarginAuction.bagsChanged() end
    SQ.refresh()
    return false
  end
  local each = SQ.priceFor(e.id)
  if not each then return false end
  local qty, isC = postCount(e, loc)
  local ok
  if isC and AH.PostCommodity then
    ok = pcall(AH.PostCommodity, loc, DURATION, qty, each)
  elseif AH.PostItem then
    ok = pcall(AH.PostItem, loc, DURATION, qty, nil, each)
  end
  if not ok then note = "Couldn't post that one. Right-click it to skip." SQ.refresh() return false end
  posting = { at = GetTime(), id = e.id, value = each * qty, commodity = isC }
  SQ.refresh()
  return true
end

local function posted()
  local p = posting
  if not p then return end
  posting = nil
  postedTotal = postedTotal + p.value
  local MA = MarginAuction
  if MA then
    if p.commodity then MA.bags.posted[p.id] = true else itemPosted[p.id] = true end
    MA.bagsChanged()
  end
  if front == p.id then front = nil end
  SQ.refresh()
end
SQ.posted = posted

local ev = CreateFrame("Frame")
for _, e in ipairs({ "AUCTION_HOUSE_AUCTION_CREATED", "AUCTION_HOUSE_THROTTLED_SYSTEM_READY", "AUCTION_HOUSE_CLOSED", "AUCTION_HOUSE_SHOW", "BAG_UPDATE_DELAYED",
    "UI_ERROR_MESSAGE", "COMMODITY_SEARCH_RESULTS_UPDATED", "ITEM_SEARCH_RESULTS_UPDATED" }) do
  pcall(ev.RegisterEvent, ev, e)
end
ev:SetScript("OnEvent", function(_, event, a1, a2)
  if event == "AUCTION_HOUSE_CLOSED" then
    posting, front, note, postedTotal = nil, nil, nil, 0
    searched, itemPosted = {}, {}
    if win then win:Hide() end
    return
  end
  if event == "AUCTION_HOUSE_AUCTION_CREATED" then posted() return end
  if event == "BAG_UPDATE_DELAYED" then
    if next(itemPosted) and not posting then itemPosted = {} end   -- the bags have caught up: copies left come back
  end
  if event == "UI_ERROR_MESSAGE" then
    if not posting then return end
    posting = nil
    note = tostring(a2 or a1 or "The auction house said no.")
  end
  if win and win:IsShown() then SQ.refresh() end
end)

-- for tests
function SQ.state() return { posting = posting, front = front, total = postedTotal, note = note } end
function SQ.window() return win end
