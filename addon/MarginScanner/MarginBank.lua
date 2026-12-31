-- Margin Tools: the bank bar (1.9, Zach picked the slim bar, 12/21/2026). A slim bar under your bank with at most two
-- lines, each only when it has something to say, and no bar at all when neither does:
--   "Your list needs 3 items from here"  [Take out]   what your shopping list wants that sits in this bank
--   "4 items worth selling"   12g 40s    [Show]       bank items with a market price, a gold or more a stack
-- Show opens the rows (item, value, Take out) and becomes Hide. Each Take out moves one stack (or the part of one the
-- list needs) into your bags: the game moves one item per click (tested at the bank, 12/21/2026: several at once
-- didn't move). Nothing moves without a click, nothing pops up. Settings > Features > Bank bar turns it off.
local ns = select(2, ...)   -- Margin Tools' own table: what the files share, so none of it is global
ns.MarginBank = ns.MarginBank or {}
local MB = ns.MarginBank
local function GetItemInfo(id) local f = (C_Item and C_Item.GetItemInfo) or _G.GetItemInfo if f then return f(id) end end

local W, LINE_H, ROW_H, PAD, MAX_ROWS = 300, 26, 22, 10, 8
local SELL_MIN = 10000        -- a stack worth under a gold isn't worth a line
local GREYC, TEXTC = "|cff9ba2b8", "|cffebe8df"
ns.MarginUI.onTheme(function(S) GREYC = S.grey TEXTC = S.text end)   -- colour theme

local function gdb() return ns.MarginGold and ns.MarginGold.db and ns.MarginGold.db() end
function MB.on() return not (ns.MarginUI.on and not ns.MarginUI.on("bank")) end

local bankOpen = false
local open = false            -- the sell rows are showing
local busy = 0                -- GetTime() of the last move, so a fast second click waits for the first
local note                    -- a short message under the lines (bags full), until the next redraw that clears it

-- ---------------------------------------------------------------- what's in the bank
local function C() return C_Container end
local function numSlots(bag) local c = C() return c and c.GetContainerNumSlots and c.GetContainerNumSlots(bag) or 0 end
local function info(bag, slot)
  local c = C()
  local i = c and c.GetContainerItemInfo and c.GetContainerItemInfo(bag, slot)
  if type(i) == "table" and i.itemID then return i.itemID, i.stackCount or 1, i.isBound, i.isLocked end
end
-- Every stack in the bank: { id, n, bag, slot, bound, locked }, in bag order.
function MB.stacks()
  local out = {}
  for _, bag in ipairs(ns.MarginUI.bankBags()) do
    for slot = 1, numSlots(bag) do
      local id, n, bound, locked = info(bag, slot)
      if id then out[#out + 1] = { id = id, n = n, bag = bag, slot = slot, bound = bound, locked = locked } end
    end
  end
  return out
end
local function bagHas(id)
  local n = 0
  for _, bag in ipairs(ns.MarginUI.carriedBags()) do
    for slot = 1, numSlots(bag) do
      local i, c = info(bag, slot)
      if i == id then n = n + c end
    end
  end
  return n
end
-- A free slot in your bags, or nil. A split is placed by hand, so not in the reagent bag (it takes only reagents); a
-- whole stack the game places itself, so the reagent bag counts as room then.
local function freeSlot(anyBag)
  for _, b in ipairs(anyBag and ns.MarginUI.carriedBags() or { 0, 1, 2, 3, 4 }) do
    for slot = 1, numSlots(b) do
      if not info(b, slot) then return b, slot end
    end
  end
end

-- What the shopping list wants from this bank: { id, n (to take out), have (in the bank) }, in list order.
function MB.needs(stacks)
  local MS = ns.MarginShop
  local l = MS and MS.list and MS.list()
  if not l then return {} end
  stacks = stacks or MB.stacks()
  local inBank = {}
  for _, s in ipairs(stacks) do inBank[s.id] = (inBank[s.id] or 0) + s.n end
  local out = {}
  for _, e in ipairs(l.buy) do
    local id, want = e[1], e[2] or 0
    local short = want - bagHas(id)
    if short > 0 and (inBank[id] or 0) > 0 then out[#out + 1] = { id = id, n = math.min(short, inBank[id]), have = inBank[id] } end
  end
  return out
end

-- What's worth selling: unbound, a market price at your market, a gold or more for what's here, not on your list or
-- on your Never list. { id, n, value }, dearest first.
function MB.sellable(stacks)
  local MA = ns.MarginAuction
  if not (MA and MA.normal) or (ns.MarginUI.on and not ns.MarginUI.on("ah")) then return {} end
  stacks = stacks or MB.stacks()
  local onList = {}
  local MS = ns.MarginShop
  local l = MS and MS.list and MS.list()
  for _, e in ipairs(l and l.buy or {}) do onList[e[1]] = true end
  local d = gdb()
  local never = d and type(d.neverSell) == "table" and d.neverSell or {}
  local by, order = {}, {}
  for _, s in ipairs(stacks) do
    if not s.bound and not onList[s.id] and not never[s.id] then
      local e = by[s.id]
      if not e then e = { id = s.id, n = 0 } by[s.id] = e order[#order + 1] = e end
      e.n = e.n + s.n
    end
  end
  local out = {}
  for _, e in ipairs(order) do
    local each = MA.normal(e.id)
    if each and each * e.n >= SELL_MIN then e.value = each * e.n out[#out + 1] = e end
  end
  table.sort(out, function(a, b) if a.value ~= b.value then return a.value > b.value end return a.id < b.id end)
  return out
end

-- ---------------------------------------------------------------- moving one stack
local function now() return GetTime and GetTime() or 0 end
-- Takes one stack of an item out (or `want` of it, splitting a bigger stack). True when a move was asked for.
function MB.take(id, want)
  if InCombatLockdown and InCombatLockdown() then return false end
  if not bankOpen or now() - busy < 0.6 then return false end
  local c = C()
  if not (c and c.UseContainerItem) then return false end
  -- the list wants part: a stack of exactly that, else the smallest bigger one (split), else the biggest smaller one
  local exact, over, under, biggest
  for _, s in ipairs(MB.stacks()) do
    if s.id == id and not s.locked then
      if want and s.n == want then exact = exact or s
      elseif want and s.n > want then if not over or s.n < over.n then over = s end
      elseif not under or s.n > under.n then under = s end
      if not biggest or s.n > biggest.n then biggest = s end
    end
  end
  local best = want and (exact or over or under) or biggest
  if not best then return false end
  if want and best.n > want then
    local b, slot = freeSlot()
    if not b then note = "Your bags are full." MB.refresh() return false end
    if not (c.SplitContainerItem and c.PickupContainerItem) then return false end
    c.SplitContainerItem(best.bag, best.slot, want)
    c.PickupContainerItem(b, slot)
    -- if the slot didn't take it, it goes straight back where it came from instead of staying on your cursor (checked
    -- at once: later, the cursor could be holding something you picked up yourself)
    if CursorHasItem and CursorHasItem() and ClearCursor then ClearCursor() end
  else
    if not freeSlot(true) and bagHas(id) == 0 then note = "Your bags are full." MB.refresh() return false end
    c.UseContainerItem(best.bag, best.slot)
  end
  busy = now()
  note = nil
  return true
end
-- The list line's button: the next item the list needs, one stack (or the part it needs) per click.
function MB.takeNext()
  local n = MB.needs()[1]
  if n then return MB.take(n.id, n.n) end
  return false
end

-- ---------------------------------------------------------------- the bar
local bar
-- The bank window you actually see: Blizzard's, or a bag addon's (EllesmereUI keeps Blizzard's shown but hidden away
-- and draws its own). Checked each time the bar shows.
local BANKS = { "BankFrame", "EUI_BankFrame", "ElvUI_BankContainerFrame", "BagnonBankFrame1", "Bagnon_BankFrame",
  "AdiBagsContainer2", "ArkInventoryWindowBank", "BetterBagsBankFrame", "BaganatorBankViewFrame", "Baganator_SingleViewBankViewFrame" }
function MB.bankWindow()
  for _, name in ipairs(BANKS) do
    local f = rawget(_G, name)
    if type(f) == "table" and f.IsVisible and f:IsVisible() then
      local l, b, w, h = f:GetRect()
      if l and w and w > 100 and h and h > 100 then return f end
    end
  end
end
local function place(b)
  b:ClearAllPoints()
  local win = MB.bankWindow()
  if win then b:SetPoint("TOPLEFT", win, "BOTTOMLEFT", 0, -4)
  else b:SetPoint("TOP", UIParent, "TOP", 0, -120) end   -- no bank window found: top middle, like the mailbox bar
end
local function fs(parent, size, justify)
  local s = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  if ns.MARGIN_TEXT_FONT then s:SetFont(ns.MARGIN_TEXT_FONT, size, "") end
  s:SetJustifyH(justify or "LEFT")
  s:SetWordWrap(false)
  return s
end
local function button(parent, text, onClick)
  local b = CreateFrame("Button", nil, parent)
  b:SetHeight(20)
  b.label = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  ns.MarginUI.buttonFont(b.label, 9)
  b.label:SetPoint("CENTER", 0, 0)
  b.fill = ns.MarginUI.solidButton(b, b.label)   -- every button's look, brighter under the mouse
  b.label:SetText(text)
  ns.MarginUI.fit(b, b.label, 12, 60)
  b:SetScript("OnClick", onClick)
  ns.MarginUI.press(b, b.label)
  return b
end
local function coins(c) return ns.MarginGold and ns.MarginGold.coins and ns.MarginGold.coins(c, true) or tostring(math.floor((c or 0) / 10000)) .. "g" end
local function itemName(id) return ns.MarginShop and ns.MarginShop.name and ns.MarginShop.name(id) or ("Item " .. id) end
local function qualityHex(id)
  local q = C_Item and C_Item.GetItemQualityByID and C_Item.GetItemQualityByID(id)
  if q == nil then q = select(3, GetItemInfo(id)) end
  local c = ITEM_QUALITY_COLORS and q and ITEM_QUALITY_COLORS[q]
  return c and c.hex or TEXTC
end

local function build()
  if bar then return bar end
  -- Parented to the screen (bag addons hide Blizzard's bank window by moving it), drawn over the bank's layer.
  local b = CreateFrame("Frame", "MarginToolsBankBar", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
  b:SetWidth(W)
  b:SetFrameStrata("HIGH")
  b:SetClampedToScreen(true)
  if b.SetBackdrop then
    b:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
    b:SetBackdropColor(ns.MarginUI.rgb("navy", 1))
    b:SetBackdropBorderColor(ns.MarginUI.rgb("line", 1))
  end
  ns.MarginUI.round(b, 6)
  b.list = CreateFrame("Frame", nil, b)
  b.list:SetHeight(LINE_H)
  b.list.text = fs(b.list, 12)
  b.list.text:SetPoint("LEFT", PAD, 0)
  b.list.btn = button(b.list, "Take out", function() MB.takeNext() end)
  b.list.btn:SetPoint("RIGHT", -PAD + 2, 0)
  b.list:EnableMouse(true)
  b.list:SetScript("OnEnter", function(self)
    if not GameTooltip then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine("For your shopping list")
    for _, n in ipairs(MB.needs()) do GameTooltip:AddDoubleLine(itemName(n.id), n.n .. (n.have > n.n and (" of " .. n.have) or ""), 1, 1, 1, 1, 1, 1) end
    GameTooltip:Show()
  end)
  b.list:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
  b.sell = CreateFrame("Frame", nil, b)
  b.sell:SetHeight(LINE_H)
  b.sell.text = fs(b.sell, 12)
  b.sell.text:SetPoint("LEFT", PAD, 0)
  b.sell.btn = button(b.sell, "Show", function() open = not open MB.refresh() end)
  b.sell.btn:SetPoint("RIGHT", -PAD + 2, 0)
  b.sell.total = fs(b.sell, 12, "RIGHT")
  b.sell.total:SetPoint("RIGHT", b.sell.btn, "LEFT", -8, 0)
  b.rows = {}
  b.note = fs(b, 11)
  bar = b
  return b
end
local function row(b, i)
  local r = b.rows[i]
  if r then return r end
  r = CreateFrame("Frame", nil, b)
  r:SetHeight(ROW_H)
  r.icon = r:CreateTexture(nil, "ARTWORK")
  r.icon:SetSize(16, 16)
  r.icon:SetPoint("LEFT", PAD + 4, 0)
  r.name = fs(r, 11)
  r.name:SetPoint("LEFT", r.icon, "RIGHT", 5, 0)
  r.btn = button(r, "Take out", function() if r.id then MB.take(r.id) end end)
  r.btn:SetPoint("RIGHT", -PAD + 2, 0)
  r.value = fs(r, 11, "RIGHT")
  r.value:SetPoint("RIGHT", r.btn, "LEFT", -8, 0)
  r.name:SetPoint("RIGHT", r.value, "LEFT", -6, 0)
  b.rows[i] = r
  return r
end

local shownSig
function MB.refresh()
  if not (bankOpen and MB.on()) then if bar then bar:Hide() end return end
  local stacks = MB.stacks()
  local needs, sells = MB.needs(stacks), MB.sellable(stacks)
  if #needs == 0 and #sells == 0 and not note then if bar then bar:Hide() end shownSig = nil return end
  local b = build()
  local set = ns.MarginUI.setText
  local y = -4
  if #needs > 0 then
    set(b.list.text, "Your list needs " .. TEXTC .. #needs .. (#needs == 1 and " item" or " items") .. "|r" .. GREYC .. " from here|r")
    b.list:ClearAllPoints()
    b.list:SetPoint("TOPLEFT", 0, y) b.list:SetPoint("TOPRIGHT", 0, y)
    b.list:Show()
    y = y - LINE_H
  else
    b.list:Hide()
  end
  local total = 0
  for _, e in ipairs(sells) do total = total + e.value end
  if #sells > 0 then
    set(b.sell.text, TEXTC .. #sells .. (#sells == 1 and " item" or " items") .. "|r" .. GREYC .. " worth selling|r")
    set(b.sell.total, coins(total))
    set(b.sell.btn.label, open and "Hide" or "Show")
    b.sell:ClearAllPoints()
    b.sell:SetPoint("TOPLEFT", 0, y) b.sell:SetPoint("TOPRIGHT", 0, y)
    b.sell:Show()
    y = y - LINE_H
  else
    b.sell:Hide()
  end
  local n = (open and #sells > 0) and math.min(#sells, MAX_ROWS) or 0
  for i = 1, n do
    local e, r = sells[i], row(b, i)
    r.id = e.id
    r.icon:SetTexture(C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(e.id) or nil)
    set(r.name, qualityHex(e.id) .. itemName(e.id) .. "|r" .. GREYC .. " x" .. e.n .. "|r")
    set(r.value, coins(e.value))
    r:ClearAllPoints()
    r:SetPoint("TOPLEFT", 0, y) r:SetPoint("TOPRIGHT", 0, y)
    r:Show()
    y = y - ROW_H
  end
  for i = n + 1, #b.rows do b.rows[i]:Hide() b.rows[i].id = nil end
  if note then
    set(b.note, GREYC .. note .. "|r")
    b.note:ClearAllPoints()
    b.note:SetPoint("TOPLEFT", PAD, y - 3)
    b.note:Show()
    y = y - 18
  else
    b.note:Hide()
  end
  b:SetHeight(-y + 4)
  local sig = tostring(MB.bankWindow() or "screen")
  if sig ~= shownSig or not b:IsShown() then place(b) shownSig = sig end
  b:Show()
end
function MB.bar() return bar end

-- ---------------------------------------------------------------- events
local ev = CreateFrame("Frame")
local pending = false
local function soon()   -- bag events come in bursts: one redraw after them
  if pending then return end
  pending = true
  local function go() pending = false ns.MarginUI.timed("bank bar", MB.refresh) end
  if C_Timer and C_Timer.After then C_Timer.After(0.15, go) else go() end
end
ev:SetScript("OnEvent", function(_, event)
  if event == "BANKFRAME_OPENED" then
    bankOpen, open, note, shownSig = true, false, nil, nil
    if not MB.on() then return end
    -- a bag addon draws its bank window a moment after the game's event
    if C_Timer and C_Timer.After then C_Timer.After(0.3, MB.refresh) else MB.refresh() end
  elseif event == "BANKFRAME_CLOSED" then
    bankOpen, note = false, nil
    if bar then bar:Hide() end
  elseif bankOpen and MB.on() then
    soon()
  end
end)
for _, e in ipairs({ "BANKFRAME_OPENED", "BANKFRAME_CLOSED", "BAG_UPDATE_DELAYED", "PLAYERBANKSLOTS_CHANGED" }) do ev:RegisterEvent(e) end
if ns.MarginUI.onFeature then
  ns.MarginUI.onFeature(function(key) if key == "bank" or key == "ah" then MB.refresh() end end)
end
