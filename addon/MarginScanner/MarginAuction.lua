-- Margin Tools at the auction house (WoW Forever has the modern auction house: AuctionHouseFrame, C_AuctionHouse).
--   * "This is your auction house": a Margin strip above the auction house names your house as soon as Margin
--     Tools recognises it (MarginHouse), and sets it if you haven't picked one.
--   * Deal highlights: Buy results well below their normal price at your house get a green "-38% deal" tag.
--   * Pricing helper: on the Sell tab, what the item usually sells for at your house, the cheapest listed, and a
--     warning (with a one-click fair price) if your price is far below normal.
-- Normal prices come with the daily price file (MarginPrices.normal). /margin ah on|off.

local MA = {}
MarginAuction = MA

local MEDIA = "Interface\\AddOns\\MarginScanner\\Media\\"
local GOLD = { 0.84, 0.70, 0.42 }
local GOLDC, GREYC, GREENC, ORANGEC = "|cffd6b26a", "|cff9d9d9d", "|cff6bd978", "|cffe0a060"
local DEAL = 0.75                    -- a listing at or under 75% of normal is a deal (the site's market flips use 25% too)
local LOW = 0.75                     -- warn when your buyout is under 75% of normal

local function G() return MarginGold end
local function gdb() return G() and G().db and G().db() end
local function on() local d = gdb() return not (d and d.ahHelp == false) end
local function coins(c) return G() and G().coins and G().coins(math.floor(c + 0.5), true) or tostring(c) end

local function houseName(key)
  for _, h in ipairs((MarginPrices and MarginPrices.houses) or {}) do
    if h.key == key then
      local id = tostring(key):match(":(%d+)$") or "?"
      local name = tostring(h.name or "")
      if name:find(id, 1, true) then return name end
      return (name:match("^(%a+)") or "House") .. " \194\183 House " .. id
    end
  end
  return "House " .. (tostring(key):match(":(%d+)$") or "?")
end

local function myHouse()
  local d = gdb()
  return (d and d.house) or (MarginHouse and MarginHouse.detected)
end

-- Normal price (copper, each) of an item at a house, from the price file (read per house when first needed).
local normals = {}
function MA.normal(itemId, house)
  house = house or myHouse()
  if not (itemId and house) then return nil end
  local t = normals[house]
  if not t then
    t = {}
    local text = MarginPrices and MarginPrices.normal and MarginPrices.normal[house]
    if type(text) == "string" then
      for id, c in text:gmatch("(%d+):(%d+)") do t[tonumber(id)] = tonumber(c) end
    end
    normals[house] = t
  end
  local v = t[itemId]
  if not v then
    local row = MarginPrices and MarginPrices.prices and MarginPrices.prices[house]
    v = row and row[itemId]
  end
  return v
end

-- ---------------------------------------------------------------- the Margin strip above the auction house
local strip, dismissed = nil, {}

local function goldButton(parent, label, onClick, outline)
  local b = CreateFrame("Button", nil, parent)
  b:SetHeight(20)
  local bg = b:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints()
  if outline then bg:SetColorTexture(0.05, 0.08, 0.14, 1) else bg:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 1) end
  local edge = b:CreateTexture(nil, "BORDER")
  edge:SetPoint("TOPLEFT", -1, 1)
  edge:SetPoint("BOTTOMRIGHT", 1, -1)
  edge:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], outline and 0.7 or 1)
  bg:SetDrawLayer("ARTWORK")
  b.text = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  b.text:SetPoint("CENTER")
  b.text:SetTextColor(outline and 0.95 or 0.1, outline and 0.86 or 0.08, outline and 0.6 or 0.03)
  b.SetLabel = function(self, t) self.text:SetText(t) self:SetWidth(self.text:GetStringWidth() + 20) end
  b:SetLabel(label)
  local hi = b:CreateTexture(nil, "HIGHLIGHT")
  hi:SetAllPoints()
  hi:SetColorTexture(1, 1, 1, 0.12)
  b:SetScript("OnClick", onClick)
  return b
end

local function buildStrip()
  if strip or not AuctionHouseFrame then return strip end
  local s = CreateFrame("Frame", "MarginToolsAuctionStrip", AuctionHouseFrame)
  s:SetHeight(34)
  s:SetPoint("BOTTOMLEFT", AuctionHouseFrame, "TOPLEFT", 0, 4)
  s:SetPoint("BOTTOMRIGHT", AuctionHouseFrame, "TOPRIGHT", 0, 4)
  local edge = s:CreateTexture(nil, "BACKGROUND")
  edge:SetAllPoints()
  edge:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 1)
  local bg = s:CreateTexture(nil, "BORDER")
  bg:SetPoint("TOPLEFT", 1, -1)
  bg:SetPoint("BOTTOMRIGHT", -1, 1)
  bg:SetColorTexture(0.06, 0.09, 0.16, 0.97)
  local icon = s:CreateTexture(nil, "ARTWORK")
  icon:SetTexture(MEDIA .. "Icon")
  icon:SetSize(24, 24)
  icon:SetPoint("LEFT", 6, 0)
  s.title = s:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  s.title:SetPoint("LEFT", icon, "RIGHT", 6, 0)
  if MARGIN_TITLE_FONT then s.title:SetFont(MARGIN_TITLE_FONT, 12, "") end
  s.title:SetTextColor(0.95, 0.86, 0.6)
  s.title:SetText("MARGIN TOOLS")
  s.no = goldButton(s, "Not mine", function() MA.notMine() end, true)
  s.no:SetPoint("RIGHT", -8, 0)
  s.yes = goldButton(s, "Use it", function() MA.useIt() end)
  s.yes:SetPoint("RIGHT", s.no, "LEFT", -8, 0)
  s.text = s:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  s.text:SetPoint("LEFT", s.title, "RIGHT", 10, 0)
  s.text:SetPoint("RIGHT", s.yes, "LEFT", -10, 0)
  s.text:SetJustifyH("LEFT")
  s.text:SetWordWrap(false)
  s:Hide()
  strip = s
  return s
end

local mode, offer, suggest = nil, nil, nil

-- The Sell tab's frame that's showing (commodities or items), with the item, your price each and the quantity.
local function sellFrame()
  local A = AuctionHouseFrame
  if not A then return nil end
  for _, name in ipairs({ "CommoditiesSellFrame", "ItemSellFrame" }) do
    local f = rawget(A, name) or A[name]
    if type(f) == "table" and f.IsShown and f:IsShown() then return f end
  end
end

-- What the strip should say right now: the house first, then the pricing helper on the Auctions tab.
local function stripState()
  local d = gdb()
  local found = MarginHouse and MarginHouse.detected
  if found and not dismissed[found] and (not d or d.house ~= found) then
    if d and not d.house then return "set", found end
    return "differs", found
  end
  if found and d and d.house == found and not dismissed["ok:" .. found] then return "ok", found end
  if not (d and d.house) and not found then return "hint" end
  if sellFrame() then return "sell" end
  if d and d.house and not found then return "using", d.house end
  if found and d and d.house == found then return "confirmed", found end
  return nil
end

local function sellInfo()
  local f = sellFrame()
  if not f or not f.GetItem then return nil end
  local loc = f:GetItem()
  local itemID = loc and C_Item and C_Item.GetItemID and C_Item.GetItemID(loc)
  if not itemID then return nil end
  local each = f.PriceInput and f.PriceInput.GetAmount and f.PriceInput:GetAmount() or 0
  local qty = f.GetQuantity and f:GetQuantity() or 1
  return itemID, (each > 0) and each or nil, math.max(qty or 1, 1), true, f
end

function MA.refresh()
  local s = strip
  if not s then return end
  if not on() or not (AuctionHouseFrame and AuctionHouseFrame:IsShown()) then s:Hide() return end
  local state, house = stripState()
  mode, offer, suggest = state, house, nil
  s.yes:Hide()
  s.no:Hide()
  if state == "set" then
    MA.useIt(true)
    return MA.refresh()
  elseif state == "differs" then
    local d = gdb()
    s.text:SetText("This auction house looks like " .. GOLDC .. houseName(house) .. "|r, but Margin uses " ..
      houseName(d.house) .. ".")
    s.yes:SetLabel("Use it")
    s.yes:Show()
    s.no:Show()
  elseif state == "ok" then
    s.text:SetText(GREENC .. "This is your auction house:|r " .. GOLDC .. houseName(house) .. "|r. Prices and deals use it." ..
      (MarginHouse.how == "listings" and (GREYC .. " (recognised from its listings)|r") or ""))
    s.no:Show()
  elseif state == "using" then
    s.text:SetText("Prices and deals use " .. GOLDC .. houseName(house) .. "|r." .. GREYC ..
      " Click into something busy, like an ore or herb, to confirm it's this auction house.|r")
  elseif state == "confirmed" then
    s.text:SetText(GREENC .. "Your auction house:|r " .. GOLDC .. houseName(house) .. "|r. Deals are tagged in Buy; Sell shows fair prices.")
  elseif state == "hint" then
    s.text:SetText("Click into something busy, like an ore or herb, and Margin Tools will recognise this auction house.")
  elseif state == "sell" then
    local itemId, each, stack, perUnit, sf = sellInfo()
    local normal = itemId and MA.normal(itemId)
    if not normal then
      s.text:SetText(itemId and (GREYC .. "No normal price for this item at " .. houseName(myHouse()) .. " yet.|r")
        or (GREYC .. "Pick an item to sell to see what it usually goes for at " .. houseName(myHouse()) .. ".|r"))
    else
      local low = MarginHouse and MarginHouse.lowest[itemId]
      local line = "Usually sells for " .. GOLDC .. coins(normal) .. "|r each at " .. houseName(myHouse()) ..
        (low and (GREYC .. " · cheapest listed: " .. coins(low) .. "|r") or "")
      local fair = (low and low >= normal * 0.8 and low < normal * 1.5) and math.max(1, math.floor(low) - 1) or normal
      if each and each < normal * LOW then
        local lost = (normal - each) * stack
        line = line .. "  " .. ORANGEC .. math.floor((1 - each / normal) * 100 + 0.5) .. "% under normal: about " ..
          coins(lost) .. " left on the table.|r"
        suggest = fair
        s.yes:SetLabel("Use " .. coins(suggest))
        s.yes:Show()
      end
      s.text:SetText(line)
    end
  else
    s:Hide()
    return
  end
  s:Show()
end

function MA.useIt(quiet)
  if mode == "sell" and suggest then
    local f = sellFrame()
    if f and f.PriceInput and f.PriceInput.SetAmount then
      f.PriceInput:SetAmount(math.floor(suggest))
      for _, m in ipairs({ "UpdateTotalPrice", "UpdatePostState" }) do
        if f[m] then pcall(f[m], f) end
      end
    end
    return
  end
  if offer and G() and G().setHouse then
    G().setHouse(offer)
    dismissed["ok:" .. offer] = nil
  end
  if not quiet then MA.refresh() end
end

function MA.notMine()
  if offer then
    dismissed[offer] = true
    dismissed["ok:" .. offer] = true
  end
  MA.refresh()
end

-- ---------------------------------------------------------------- deal tags on Buy results
local tags = {}   -- row frame -> { tag, glow }
MA.tags = tags

-- Price each of a row in any of the Buy lists (browse results, commodity listings, item listings).
local function rowPrice(data)
  if type(data) ~= "table" then return nil end
  local itemID = (data.itemKey and data.itemKey.itemID) or data.itemID
  local each = data.unitPrice or data.minPrice
  if not each and data.buyoutAmount then each = data.buyoutAmount / math.max(data.quantity or 1, 1) end
  return itemID, each
end

local function decorateRow(row)
  local data = (row.GetElementData and row:GetElementData()) or row.rowData
  local itemID, each = rowPrice(data)
  local normal = itemID and MA.normal(itemID)
  local t = tags[row]
  if not t then
    local tag = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    tag:SetPoint("RIGHT", row, "RIGHT", -110, 0)
    local glow = row:CreateTexture(nil, "BACKGROUND", nil, 1)
    glow:SetAllPoints()
    glow:SetColorTexture(0.42, 0.85, 0.47, 0.10)
    t = { tag = tag, glow = glow }
    tags[row] = t
  end
  if on() and normal and each and each > 0 and each <= normal * DEAL then
    t.tag:SetText(GREENC .. "-" .. math.floor((1 - each / normal) * 100 + 0.5) .. "% deal|r" ..
      GREYC .. "  normal " .. coins(normal) .. "|r")
    t.tag:Show()
    t.glow:Show()
  else
    t.tag:Hide()
    t.glow:Hide()
  end
end

local function decorateList(list)
  local box = list and list.ScrollBox
  if not (box and box.ForEachFrame) then return end
  box:ForEachFrame(function(row) pcall(decorateRow, row) end)
end

local function hookList(list)
  if not list or list.marginHooked then return end
  list.marginHooked = true
  if list.RefreshScrollFrame then hooksecurefunc(list, "RefreshScrollFrame", function() pcall(decorateList, list) end) end
  local box = list.ScrollBox
  if box and box.RegisterCallback and ScrollBoxListMixin and ScrollBoxListMixin.Event then
    pcall(box.RegisterCallback, box, ScrollBoxListMixin.Event.OnDataRangeChanged, function() pcall(decorateList, list) end, MA)
  end
end

-- ---------------------------------------------------------------- normal price on item tooltips at the auction house
local function tooltipLine(tooltip)
  if not on() or not (AuctionHouseFrame and AuctionHouseFrame:IsShown()) or not tooltip.GetItem then return end
  local _, link = tooltip:GetItem()
  local itemId = link and tonumber(link:match("item:(%d+)"))
  local normal = itemId and MA.normal(itemId)
  if normal then
    tooltip:AddDoubleLine(GOLDC .. "Margin: usually|r", coins(normal) .. GREYC .. " each at " ..
      (houseName(myHouse()):match("House %d+") or "your house") .. "|r")
    tooltip:Show()
  end
end
if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
  TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tt)
    if tt == GameTooltip then pcall(tooltipLine, tt) end
  end)
elseif GameTooltip and GameTooltip.HookScript then
  GameTooltip:HookScript("OnTooltipSetItem", function(tt) pcall(tooltipLine, tt) end)
end

-- ---------------------------------------------------------------- wiring
local hooked = false
local function hookAuctionUI()
  if hooked or not AuctionHouseFrame then return end
  hooked = true
  buildStrip()
  local A = AuctionHouseFrame
  for _, name in ipairs({ "BrowseResultsFrame", "CommoditiesBuyFrame", "ItemBuyFrame" }) do
    local ok, list = pcall(function() return A[name].ItemList end)
    if ok and type(list) == "table" then pcall(hookList, list) end
  end
  local elapsed = 0
  local ticker = CreateFrame("Frame", nil, A)
  ticker:SetScript("OnUpdate", function(_, dt)
    elapsed = elapsed + dt
    if elapsed < 0.25 then return end
    elapsed = 0
    local ok, err = pcall(MA.refresh)
    if not ok then MA.lastError = err end
  end)
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("ADDON_LOADED")
pcall(ev.RegisterEvent, ev, "AUCTION_HOUSE_SHOW")
ev:SetScript("OnEvent", function(_, event, name)
  if event == "ADDON_LOADED" and name ~= "Blizzard_AuctionHouseUI" then return end
  local ok, err = pcall(hookAuctionUI)
  if not ok then MA.lastError = err end
  ok, err = pcall(MA.refresh)
  if not ok then MA.lastError = err end
end)
if MarginHouse and MarginHouse.onDetect then MarginHouse.onDetect(function() pcall(MA.refresh) end) end

-- /margin ah on|off
function MA.command(rest)
  local d = gdb()
  if not d then return end
  local a = ((rest or ""):match("^(%S*)") or ""):lower()
  if a == "debug" then
    local MH = MarginHouse or {}
    local n = 0
    for _, text in pairs((MarginPrices and MarginPrices.ids) or {}) do for _ in tostring(text):gmatch("%d+") do n = n + 1 end end
    local say = function(t) DEFAULT_CHAT_FRAME:AddMessage(GOLDC .. "Margin Tools|r: " .. t) end
    say(string.format("auction window %s (shown %s), hooked %s, strip %s (shown %s), mode %s",
      tostring(AuctionHouseFrame ~= nil), tostring(AuctionHouseFrame and AuctionHouseFrame:IsShown()), tostring(hooked),
      tostring(strip ~= nil), tostring(strip and strip:IsShown()), tostring(mode)))
    say(string.format("house %s, recognised %s (%s), fingerprints %d, auction IDs seen %s, server %s",
      tostring(d.house), tostring(MH.detected), tostring(MH.how), n, tostring(MH.seen), tostring(MH.houseForMe and MH.houseForMe())))
    if MA.lastError then say("last error: " .. tostring(MA.lastError)) end
    return
  end
  if a == "on" then d.ahHelp = nil elseif a == "off" then d.ahHelp = false end
  DEFAULT_CHAT_FRAME:AddMessage(GOLDC .. "Margin Tools|r: auction house helpers (your house, deal tags, pricing help) are " ..
    (d.ahHelp == false and "OFF" or "ON") .. ". /margin ah on|off")
  pcall(MA.refresh)
end
