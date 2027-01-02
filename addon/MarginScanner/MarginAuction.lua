-- Margin Tools at the auction house (WoW Forever has the modern auction house: AuctionHouseFrame, C_AuctionHouse).
--   * "This is your auction house": a Margin strip above the auction house names your house as soon as Margin
--     Tools recognises it (MarginHouse), and sets it if you haven't picked one.
--   * Deal highlights: Buy results well below their normal price at your house get a green "-38% deal" tag.
--   * Pricing helper: on the Sell tab, what the item usually sells for at your house, the cheapest listed, and a
--     warning (with a one-click fair price) if your price is far below normal.
-- Normal prices come with the daily price file (MarginPrices.normal). /margin ah on|off.

local ns = select(2, ...)   -- Margin Tools' own table: what the files share, so none of it is global
local MA = {}
-- Forever has only C_Item.GetItemInfo (the old global is gone); older clients and the tests the global.
local function GetItemInfo(id) local f = (C_Item and C_Item.GetItemInfo) or _G.GetItemInfo if f then return f(id) end end
ns.MarginAuction = MA

local GOLD = ns.MarginUI.C.gold
local GOLDC, GREYC, GREENC, ORANGEC = "|cffd6b26a", "|cff9ba2b8", "|cff6bd978", "|cffe0a060"
ns.MarginUI.onTheme(function(S) GOLDC = S.gold GREYC = S.grey end)   -- colour theme
local DEAL = 0.75                    -- a listing at or under 75% of normal is a deal (the site's market flips use 25% too)
local LOW = 0.75                     -- warn when your buyout is under 75% of normal

local function G() return ns.MarginGold end
local function gdb() return G() and G().db and G().db() end
local function on() local d = gdb() return not (d and d.ahHelp == false) end
-- the panel, deal tags and quick windows: also off with Auction house in Settings > Features (tooltip prices stay)
local function panelOn() return on() and (not ns.MarginUI.on or ns.MarginUI.on("ah")) end
local function coins(c) return G() and G().coins and G().coins(math.floor(c + 0.5), true) or tostring(c) end
-- Plain "37s 99c" (no coin colours), for text on gold buttons where coloured letters wash out.
local function plainCoins(c)
  c = math.floor(c + 0.5)
  local g, sv, cp = math.floor(c / 10000), math.floor(c / 100) % 100, c % 100
  if g > 0 then return g .. "g " .. sv .. "s" end
  if sv > 0 then return sv .. "s " .. cp .. "c" end
  return cp .. "c"
end

local function houseName(key)
  for _, h in ipairs((ns.MarginPrices and ns.MarginPrices.houses) or {}) do
    if h.key == key then
      local id = tostring(key):match(":(%d+)$") or "?"
      local name = tostring(h.name or "")
      if name:find("\194\183", 1, true) then return name end   -- "Horde · PvP"
      return (name:match("^(%a+)") or "House") .. " \194\183 House " .. id
    end
  end
  return "House " .. (tostring(key):match(":(%d+)$") or "?")
end

local function myHouse()
  local d = gdb()
  return (d and d.house) or (ns.MarginHouse and ns.MarginHouse.detected)
end

-- Normal price (copper, each) of an item at a house, from the price file (read per house when first needed),
-- and how solid it is: "solid" (several days of prices and often listed; the days are set in update_data.py), "fair" (marked "f" in the file: little
-- history or few listed) or "rough" (no normal price, only today's price).
local normals, fairs = {}, {}
function MA.normal(itemId, house)
  house = house or myHouse()
  if not (itemId and house) then return nil end
  if ns.MarginVersions.is(itemId) then   -- gear "of the Bear": its own price
    local p = ns.MarginVersions.price(itemId, house)
    return p and p[1] or nil, p and "fair" or nil
  end
  local t = normals[house]
  if not t then
    t = {}
    local fair, n = {}, 0
    local text = ns.MarginPrices and ns.MarginPrices.normal and ns.MarginPrices.normal[house]
    if type(text) == "string" then
      for id, c, f in text:gmatch("(%d+):(%d+)(f?)") do
        id = tonumber(id)
        t[id] = tonumber(c)
        if f == "f" then fair[id] = true end
        n = n + 1
        if n % 64 == 0 and ns.MarginUI.breathe then ns.MarginUI.breathe() end
      end
    end
    normals[house], fairs[house] = t, fair   -- (only once it's whole)
  end
  local v = t[itemId]
  if v then return v, fairs[house][itemId] and "fair" or "solid" end
  local row = ns.MarginPrices and ns.MarginPrices.prices and ns.MarginPrices.prices[house]
  v = row and row[itemId]
  if v then return v, "rough" end
  return nil
end

-- The price file's prices of a house, one by one: f(item id, copper, the cheapest one's). `now` lists them in the same
-- order as the normal prices; a file without it gives those instead. `low` says how far under that the cheapest is, a
-- letter an item, 3.5% a step (nil: not known).
local STEP = {}
for i, c in ipairs({ ("0123456789abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ-_"):byte(1, 64) }) do STEP[c] = 1.035 ^ (i - 1) end
local function each(house, f, orNormal)
  local P = ns.MarginPrices
  local text, ids = P and P.now and P.now[house], P and P.normal and P.normal[house]
  if type(ids) ~= "string" then return end
  if type(text) ~= "string" then
    if orNormal then for id, c in ids:gmatch("(%d+):(%d+)") do f(tonumber(id), tonumber(c)) ns.MarginUI.breathe() end end
    return
  end
  local cell, n, lows = text:gmatch("(%d*),"), 0, P.low and P.low[house]
  if type(lows) ~= "string" then lows = "" end
  for id in ids:gmatch("(%d+):") do
    n = n + 1
    if n % 64 == 0 then ns.MarginUI.breathe() end
    local c = cell()
    if not c then break end
    if c ~= "" then
      local step = STEP[lows:byte(n) or 0]
      c = tonumber(c)
      f(tonumber(id), c, step and c / step or nil)
    end
  end
end
function MA.eachFile(house, f) each(house, f, true) end
-- All of them, for a scan: { [item] = { copper, the cheapest one's or nil } }. Kept until another house is asked for.
local file, fileHouse = nil, nil
function MA.fileOf(house)
  if fileHouse == house then return file end
  if not house then file, fileHouse = nil, nil return end
  local t = {}
  each(house, function(id, c, low) t[id] = { c, low } end)
  file, fileHouse = t, house
  return t
end
MA.houseName = houseName

-- When the price file was made (Unix time; a file that only has its date: that day's start).
local function fileTime()
  local P = ns.MarginPrices
  if not P then return nil end
  if tonumber(P.time) then return tonumber(P.time), true end
  local y, m, d = tostring(P.date or ""):match("^(%d+)-(%d+)-(%d+)")
  return y and time({ year = tonumber(y), month = tonumber(m), day = tonumber(d), hour = 0 }) or 0
end

-- The market price right now (copper, each) or nil, and when it was seen: the price file's, or what was seen at the
-- auction house itself since (MarginScan), whichever is newer.
-- `only`: not from the few items every price file has had without a time.
local nows = {}
function MA.now(itemId, house, only)
  house = house or myHouse()
  if not (itemId and house) then return nil end
  local t = nows[house]
  if not t then
    t = {}
    each(house, function(id, c) t[id] = c end)
    nows[house] = t
  end
  local made, exact = fileTime()
  local price, at = t[itemId], made
  local MH = ns.MarginHouse
  local version = ns.MarginVersions.is(itemId)
  if version then local p = ns.MarginVersions.price(itemId, house) price = p and p[2] or nil
  elseif ns.MarginScan then   -- (a scan leaves that gear out)
    local p, seen = ns.MarginScan.price(itemId, house)
    if seen and seen > (made or 0) then
      price, at, exact = p, seen, true
      if not p then only = true end   -- none listed when you looked
    end
  end
  -- The cheapest one you've just seen costs more than that: the cheaper ones are gone.
  if MH and MH.confirmed == house and MH.lowest[itemId] and (MH.seenAt[itemId] or 0) >= (MH.visitAt or 0) then
    local low, seen = MH.lowest[itemId], MH.seenAt[itemId]
    if seen >= (at or 0) and price and low > price then price, at, exact = low, seen, true end
  end
  if not price and not only then
    local row = ns.MarginPrices and ns.MarginPrices.prices and ns.MarginPrices.prices[house]
    price = row and row[itemId] or nil
  end
  return price, exact and at or nil
end

-- When a house's prices were last seen, all of them: a full scan of it, or the price file (nil: a file with only its date).
function MA.seenAt(house)
  local made, exact = fileTime()
  local s = ns.MarginScan and ns.MarginScan.scannedAt(house)
  if s and s > (made or 0) then return s end
  return exact and made or nil
end

-- How long ago that was: "40 min ago", "3h ago", "2 days ago", and the seconds (nil, nil: not known).
function MA.ago(at)
  if not at then return nil end
  local s = math.max(0, (GetServerTime and GetServerTime() or time()) - at)
  if s < 60 then return "just now", s end
  if s < 3600 then return math.floor(s / 60) .. " min ago", s end
  if s < 86400 then return math.floor(s / 3600) .. "h ago", s end
  local d = math.floor(s / 86400)
  return d .. (d == 1 and " day ago" or " days ago"), s
end

-- Your house's price lists, read a little a frame before the first tooltip needs them: at login, and when the house changes.
function MA.warm()
  local house = myHouse()
  if not house or (normals[house] and nows[house]) or not ns.MarginUI.quietly then return end
  ns.MarginUI.quietly(function() MA.normal(0, house) MA.now(0, house) end)
end

local SURE = {
  solid = ("|cff8cc084Solid:|r " .. ns.MarginUI.S.warm .. "a steady price history, often listed|r"),
  fair = ("|cffe3a35aFair:|r " .. ns.MarginUI.S.warm .. "little history or few listed|r"),
  rough = ("|cffd9776bRough:|r " .. ns.MarginUI.S.warm .. "rarely listed, check the auction house|r"),
}
MA.SURE = SURE

-- The cheapest listing seen at the auction house in the last 15 minutes, if any.
function MA.seenLow(itemId)
  local MH = ns.MarginHouse
  local at = MH and MH.seenAt and MH.seenAt[itemId]
  if at and time() - at <= 900 then return MH.lowest[itemId] end
end

-- ---------------------------------------------------------------- the Margin strip above the auction house
local strip, dismissed = nil, {}
local tags = {}   -- Buy list row -> { tag, glow } (deal tags)

-- an item's name, gear "of the Bear" with its own
local function nameOf(id)
  return ns.MarginVersions.name(id) or C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(ns.MarginVersions.base(id)) or nil
end
-- set text only when it changes (MarginUI.setText)
local function setT(fs, t) if ns.MarginUI then ns.MarginUI.setText(fs, t) else fs:SetText(t) end end
local function goldButton(parent, label, onClick, outline, primary)
  -- 1.7.21: a hairline pill with a clean label: solid gold with dark text for the main action, an outline (a faint
  -- gold edge, light gold text, no fill) for the rest.
  local b = CreateFrame("Button", nil, parent)
  b:SetHeight(20)
  -- 8 Dec: one kind of button everywhere, so "outline" is kept only for callers; every button is the solid pill
  b.text = b:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  b.text:SetPoint("CENTER", 0, 0)
  ns.MarginUI.buttonFont(b.text, 11)
  -- 1.9 (Option C): a gold link, except the one click that spends or posts gold (primary), a solid pill
  if primary then ns.MarginUI.primaryButton(b, b.text) else ns.MarginUI.solidButton(b, b.text) end
  b.text:SetShadowOffset(0, 0)
  b.SetLabel = function(self, t)
    if self.text:GetText() == t then return end
    self.text:SetText(t)
    ns.MarginUI.fit(self, self.text, 24)   -- measured again once the heading font has loaded
  end
  b:SetLabel(label)
  if primary then
    ns.MarginUI.sheen(b, 0.08)
  end
  -- every click redraws the panel at once, so the button's result shows on the next frame, not the next tick
  b:SetScript("OnClick", function(...) onClick(...) if MA.redraw then MA.redraw() end end)
  if ns.MarginUI then ns.MarginUI.press(b, b.text, b.pillFill) end
  return b
end
MA.goldButton = goldButton

-- The Margin Tools panel, pinned to the right of the auction house: your house, selling help, deals on this page.
local PANEL_W, PAD = 316, 12
-- the main window's sizes of text here too: 13 what you read, 12 what's beside it
local function sized(t, n) local font, _, flags = t:GetFont() if font then t:SetFont(font, n, flags) end return t end
local function section(parent, label)
  local sct = CreateFrame("Frame", nil, parent)
  sct.band = ns.MarginUI.band(sct, 22, 1, 1)   -- header band (1.7.13)
  sct.label = sct:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  sct.label:SetPoint("TOPLEFT", PAD, -8)   -- a pixel lower: centred in its band (1.7.21)
  ns.MarginUI.sectionLabel(sct.label, 13)   -- 1.9: a section label
  sct.label:SetText(label)
  -- a short note on the right of the heading (e.g. what your bags are worth); the heading never runs under it
  sct.note = sized(sct:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"), 12)
  sct.note:SetPoint("TOPRIGHT", -PAD, -7)
  sct.note:SetJustifyH("RIGHT")
  sct.note:SetTextColor(ns.MarginUI.rgb("grey"))
  sct.label:SetPoint("RIGHT", sct.note, "LEFT", -6, 0)
  sct.label:SetJustifyH("LEFT")
  sct.label:SetWordWrap(false)
  sct.body = sized(sct:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"), 13)
  sct.body:SetPoint("TOPLEFT", sct.label, "BOTTOMLEFT", 0, -10)
  sct.body:SetWidth(PANEL_W - 2 * PAD)
  sct.body:SetJustifyH("LEFT")
  sct.body:SetSpacing(2)
  sct.line = sct:CreateTexture(nil, "ARTWORK")
  sct.line:SetPoint("TOPLEFT", 1, 0)
  sct.line:SetPoint("TOPRIGHT", -1, 0)
  sct.line:SetHeight(1)
  sct.line:SetColorTexture(ns.MarginUI.rgb("line", 0.9))
  return sct
end

local shopErr = nil   -- the last paste that wasn't a Margin list
local function buildStrip()
  if strip or not AuctionHouseFrame then return strip end
  local s = CreateFrame("Frame", "MarginToolsAuctionStrip", AuctionHouseFrame)
  s:SetWidth(PANEL_W)
  -- a height from the start: the panel only sizes itself when it draws (the Auctions tab), and the Sell and Buy
  -- windows sit at its spot; a frame with no height has no place on screen, so they vanished (8 Dec)
  s:SetHeight(120)
  if ns.MarginUI and ns.MarginUI.above then ns.MarginUI.above(s, AuctionHouseFrame) end   -- never under the auction house
  s:SetPoint("TOPLEFT", AuctionHouseFrame, "TOPRIGHT", 6, 0)   -- top edge lined up with the auction house
  if ns.MarginUI and ns.MarginUI.movable then ns.MarginUI.movable(s, "auction") end   -- drag it anywhere; it remembers
  local edge = s:CreateTexture(nil, "BACKGROUND")
  edge:SetAllPoints()
  edge:SetColorTexture(ns.MarginUI.rgb("line", 1))
  local bg = s:CreateTexture(nil, "BORDER")
  bg:SetPoint("TOPLEFT", 1, -1)
  bg:SetPoint("BOTTOMRIGHT", -1, 1)
  bg:SetColorTexture(ns.MarginUI.rgb("navy", 1))
  if ns.MarginUI and ns.MarginUI.roundTexture(edge, 6, ns.MarginUI.rgb("line", 1)) then ns.MarginUI.roundTexture(bg, 6, ns.MarginUI.rgb("navy", 1)) end
  local icon = s:CreateTexture(nil, "ARTWORK")
  s.icon = icon
  ns.MarginUI.logo(icon, true)
  icon:SetSize(24, 24)
  icon:SetPoint("TOPLEFT", PAD - 2, -8)
  s.title = s:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  s.title:SetPoint("LEFT", icon, "RIGHT", 8, 0)
  if ns.MARGIN_TITLE_FONT then s.title:SetFont(ns.MARGIN_TITLE_FONT, 15, "") end
  s.title:SetTextColor(ns.MarginUI.rgb("goldHi"))
  s.title:SetText("MARGIN TOOLS")
  -- x: close it for this visit; it's back the next time the auction house opens
  s.close = ns.MarginUI.close(s, function() MA.closedVisit = true s:Hide() end)
  ns.MarginController.add(s, { close = function() HideUIPanel(AuctionHouseFrame) end })
  if s.close then s.close:ClearAllPoints() s.close:SetPoint("RIGHT", s, "TOPRIGHT", -PAD + 2, -20) end
  -- 1.7.21: once your house is recognised it's a small tag here instead of a whole section
  if ns.MarginUI.ahTabs then ns.MarginUI.ahTabs(s, "auctions") end   -- Sell · Buy · Auctions (8 Dec)
  -- the title band the Sell and Buy tabs have, shown when tabbed (8 Dec: one window, one look)
  s.tabBand = ns.MarginUI.band(s, 22, 1, 1)
  s.tabBand:Hide()
  if rawget(s.tabBand, "line") then s.tabBand.line:Hide() end   -- (1.9: the band is a hairline under the title)
  s.houseTag = sized(s:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"), 12)
  s.houseTag:SetPoint("RIGHT", s.close or s, s.close and "LEFT" or "TOPRIGHT", -8, 0)
  s.houseTag:SetPoint("LEFT", s.title, "RIGHT", 10, 0)   -- between the title and the x: a long name is cut short
  s.houseTag:SetJustifyH("RIGHT")
  s.houseTag:SetWordWrap(false)
  s.house = section(s, "YOUR AUCTION HOUSE")
  s.yes = goldButton(s.house, "Use it", function() MA.useIt() end)
  -- One-click checks: search a busy item so Margin Tools can match its listings with this house.
  s.checks = {}
  for i, item in ipairs({ { 2770, "Copper Ore" }, { 14047, "Runecloth" } }) do
    s.checks[i] = goldButton(s.house, item[2], function()
      if ns.MarginHouse and ns.MarginHouse.searchFor then ns.MarginHouse.searchFor(item[1]) end
    end, true)
  end
  s.no = goldButton(s.house, "Not mine", function() MA.notMine() end, true)
  -- Shopping list from margintools.app (MarginShop.lua): one row per material, with a Search button.
  s.shop = section(s, "SHOPPING")
  s.shop.label:SetJustifyH("LEFT")
  s.shop.label:SetWordWrap(false)
  -- Clear: a small arrow in the section's header line (a full button overlapped the first row).
  s.shopClear = CreateFrame("Button", nil, s.shop)
  s.shopClear.text = s.shopClear:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  ns.MarginUI.buttonFont(s.shopClear.text, 11)
  ns.MarginUI.solidButton(s.shopClear, s.shopClear.text)
  ns.MarginUI.word(s.shopClear, s.shopClear.text)
  s.shopClear.text:SetText("Clear")
  s.shopClear:SetHeight(18)
  ns.MarginUI.fit(s.shopClear, s.shopClear.text, 20, 40)
  s.shopClear:SetPoint("TOPRIGHT", s.shop, "TOPRIGHT", -PAD, -5)
  s.shopClear:SetScript("OnClick", function()
    local MS = ns.MarginShop
    if MS and MS.canUndo and MS.canUndo() then MS.undoClear() elseif MS then MS.clear() end   -- (Undo, 10 s after Clear)
  end)
  s.shop.label:SetPoint("RIGHT", s.shopClear, "LEFT", -10, 0)   -- a long list title stops before Clear (cut short with "...")
  -- The paste window: its own small window pinned under the panel, always there while the auction house is open,
  -- so it's always clear where a list from margintools.app (Send to Margin Tools) goes.
  local pw = CreateFrame("Frame", "MarginToolsPasteStrip", s)
  pw:SetWidth(PANEL_W)
  pw:SetPoint("TOPLEFT", s, "BOTTOMLEFT", 0, -6)
  local pedge = pw:CreateTexture(nil, "BACKGROUND")
  pedge:SetAllPoints()
  pedge:SetColorTexture(ns.MarginUI.rgb("line", 1))
  local pbg = pw:CreateTexture(nil, "BORDER")
  pbg:SetPoint("TOPLEFT", 1, -1)
  pbg:SetPoint("BOTTOMRIGHT", -1, 1)
  pbg:SetColorTexture(ns.MarginUI.rgb("navy", 1))
  if ns.MarginUI and ns.MarginUI.roundTexture(pedge, 6, ns.MarginUI.rgb("line", 1)) then ns.MarginUI.roundTexture(pbg, 6, ns.MarginUI.rgb("navy", 1)) end
  pw.label = pw:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  pw.label:SetText("PASTE A SHOPPING LIST")
  pw.band = ns.MarginUI.titleBand(pw, pw.label, PAD)
  -- 1.7.21: one line until you click it; it opens with the box ready for Ctrl+V, and folds again once a list is in
  pw.arrow = pw:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  pw.arrow:SetPoint("RIGHT", pw, "TOPRIGHT", -PAD, -11)
  pw.arrow:SetTextColor(ns.MarginUI.rgb("gold"))
  pw:EnableMouse(true)
  pw:SetScript("OnMouseUp", function()
    pw.open = not rawget(pw, "open")
    if pw.open and s.shopBox then s.shopBox:SetFocus() elseif s.shopBox then s.shopBox:ClearFocus() end
    MA.redraw()
  end)
  pw.hint = sized(pw:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"), 12)
  pw.hint:SetPoint("TOPLEFT", pw.label, "BOTTOMLEFT", 0, -10)
  pw.hint:SetWidth(PANEL_W - 2 * PAD)
  pw.hint:SetJustifyH("LEFT")
  local function addPasted()
    local text = s.shopBox:GetText()
    local n = ns.MarginShop and ns.MarginShop.add(text)
    if n then
      s.shopBox:SetText("")
      s.shopBox:ClearFocus()
      shopErr = nil
      pw.open = false
    elseif text ~= "" then
      shopErr = "That isn't a list Margin can read. Copy it again, from margintools.app or Auctionator."
    end
    MA.redraw()
  end
  s.shopBox = CreateFrame("EditBox", nil, pw, "InputBoxTemplate")
  s.shopBox:SetSize(PANEL_W - 2 * PAD - 66, 20)
  s.shopBox:SetPoint("TOPLEFT", pw.hint, "BOTTOMLEFT", 6, -6)
  s.shopBox:SetAutoFocus(false)
  s.shopBox:SetMaxLetters(0)
  s.shopBox:SetScript("OnEnterPressed", addPasted)
  s.shopBox:SetScript("OnEscapePressed", function(b) b:ClearFocus() if b:GetText() == "" then pw.open = false MA.redraw() end end)
  s.shopBox:SetScript("OnTextChanged", function(_, user) if user and shopErr then shopErr = nil MA.redraw() end end)
  s.shopAdd = goldButton(pw, "Add", addPasted)
  s.shopAdd:SetHeight(20)
  s.shopAdd:SetPoint("LEFT", s.shopBox, "RIGHT", 8, 0)
  s.pasteWin = pw
  s.confirm = goldButton(s.shop, "Confirm", function() if ns.MarginShop then ns.MarginShop.confirm() end end, nil, true)
  s.cancel = goldButton(s.shop, "Cancel", function() if ns.MarginShop then ns.MarginShop.cancel() end end, true)
  -- Buy next: after a purchase, the next material on the list, in the same spot as Confirm (so buying a whole list
  -- is clicking the same place: Buy next, Confirm, Buy next, Confirm...).
  s.nextBuy = goldButton(s.shop, "Buy next", function() local n = ns.MarginShop and ns.MarginShop.nextToBuy() if n then ns.MarginShop.click("buy", n) end end, nil, true)
  s.sell = section(s, "SELLING")
  s.use = goldButton(s.sell, "Use", function() MA.useSuggested() end)
  s.post = goldButton(s.sell, "Post", function() MA.post() end, nil, true)
  s.page = section(s, "ON THIS PAGE")
  -- Sell your bags: what's worth posting, one item at a time in the same spot (Next, then Post).
  s.bags = section(s, "SELL YOUR BAGS")
  s.bagGo = goldButton(s.bags, "Next", function() MA.bagsGo() end)
  s.bagSkip = goldButton(s.bags, "Skip", function() MA.bagsSkip() end, true)
  s.bagNever = goldButton(s.bags, "Never", function() MA.bagsNever() end, true)
  -- "2 items never sold · Show them again": a text link under the buttons, only once Never has been used
  s.bagUnhide = CreateFrame("Button", nil, s.bags)
  s.bagUnhide:SetHeight(16)
  s.bagUnhide.text = s.bagUnhide:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  ns.MarginUI.buttonFont(s.bagUnhide.text, 11)
  s.bagUnhide.text:SetPoint("LEFT")
  s.bagUnhide:SetScript("OnClick", function() MA.bagsUnhide() MA.redraw() end)
  if ns.MarginUI then ns.MarginUI.press(s.bagUnhide, s.bagUnhide.text) ns.MarginUI.pad(s.bagUnhide, 3) end
  s.bagUnhide:Hide()
  -- Drag the corner to resize it (it stays pinned to the auction house).
  if G() and G().sizeOf then s:SetScale(G().sizeOf(s)) end
  if G() and G().sizeGrip then s.grip = G().sizeGrip(s, true) end
  s:Hide()
  strip = s
  return s
end

local sectionButtons = {}   -- section -> buttons shown under its text
local shopRows, shopH, shopSig = {}, 0, ""   -- shopping list rows (plain tables: { f, name, count, go, id })
local ROW_H, MAX_ROWS = 25, 10   -- row buttons are 18 high plus a 1px edge: 25 leaves a clear gap
local function shopRow(sct, i)
  if shopRows[i] then return shopRows[i] end
  local r = {}
  r.f = CreateFrame("Frame", nil, sct)
  r.f:SetSize(PANEL_W - 2 * PAD, ROW_H)
  r.f:SetPoint("TOPLEFT", sct.label, "BOTTOMLEFT", 0, -4 - (i - 1) * ROW_H)   -- moved down per row as it's drawn (rows with a "where" line are taller)
  r.sct = sct
  r.name = sized(r.f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"), 13)
  r.name:SetPoint("LEFT", r.f, "LEFT", 0, 0)
  r.name:SetJustifyH("LEFT")
  r.name:SetWordWrap(false)
  r.count = sized(r.f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"), 12)
  -- under the name: where the counted ones are, when they're on another character or in the bank
  r.sub = r.f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  r.sub:SetFont(r.sub:GetFont(), 12, "")
  r.sub:SetTextColor(ns.MarginUI.C.grey[1], ns.MarginUI.C.grey[2], ns.MarginUI.C.grey[3])
  r.sub:SetJustifyH("LEFT")
  r.sub:SetWordWrap(false)
  r.sub:Hide()
  -- hover: what's counted from your bank or other characters (they still need mailing over before you craft)
  r.f:EnableMouse(true)
  r.f:SetScript("OnEnter", function(self)
    if not r.where then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(ns.MarginShop and ns.MarginShop.name(r.id) or "")
    GameTooltip:AddLine("Counted from " .. r.where .. ". Mail them over before you craft.", ns.MarginUI.C.grey[1], ns.MarginUI.C.grey[2], ns.MarginUI.C.grey[3], true)
    GameTooltip:Show()
  end)
  r.f:SetScript("OnLeave", function() GameTooltip:Hide() end)
  r.buy = goldButton(r.f, "Buy", function() if r.id and ns.MarginShop then ns.MarginShop.click("buy", r.id) end end, nil, true)
  r.buy:SetHeight(18)
  r.buy:SetPoint("RIGHT", r.f, "RIGHT", 0, 0)
  r.buy.text:SetTextColor(ns.MarginUI.rgb("onGold"))
  r.buy.text:SetShadowOffset(0, 0)
  r.buy:SetLabel("Buy ")
  r.buy:SetLabel("Buy")
  r.go = goldButton(r.f, "Search", function() if r.id and ns.MarginShop then ns.MarginShop.click("search", r.id) end end, true)
  r.go:SetHeight(18)
  r.go.text:SetShadowOffset(0, 0)
  r.go:SetLabel("Search ")
  r.go:SetLabel("Search")
  -- the count sits left of the buttons with a clear gap, and the name takes what's left
  r.place = function(withBuy, withSearch)
    r.go:ClearAllPoints()
    if withBuy then ns.MarginUI.before(r.go, r.buy) else r.go:SetPoint("RIGHT", r.f, "RIGHT", 0, 0) end
    r.count:ClearAllPoints()
    if withSearch then r.count:SetPoint("RIGHT", r.go, "LEFT", -14, 0) else r.count:SetPoint("RIGHT", r.f, "RIGHT", 0, 0) end
    r.name:ClearAllPoints()
    if r.sub:IsShown() then r.name:SetPoint("TOPLEFT", r.f, "TOPLEFT", 0, -3) else r.name:SetPoint("LEFT", r.f, "LEFT", 0, 0) end
    r.name:SetPoint("RIGHT", r.count, "LEFT", -8, 0)
    r.sub:ClearAllPoints()
    r.sub:SetPoint("TOPLEFT", r.name, "BOTTOMLEFT", 14, -2)
    r.sub:SetPoint("RIGHT", r.count, "LEFT", -8, 0)
  end
  shopRows[i] = r
  return r
end
-- Stack the shown sections under the title and size the panel to fit.
local lastLayout
local function layout(s)
  -- Only re-arrange when something changed: re-anchoring the buttons four times a second could swallow a click
  -- that landed between mouse-down and mouse-up.
  local sig = {}
  for _, sct in ipairs({ s.house, s.shop, s.sell, s.bags, s.page }) do
    -- the measured heights too: the text font can load after the first layout, and wrapped text then grows taller
    sig[#sig + 1] = tostring(sct:IsShown()) .. (sct.body:GetText() or "") .. (sct.label:GetText() or "") ..
      (sct == s.shop and shopSig or "") .. math.floor((sct.body:GetStringHeight() or 0) + 0.5) ..
      math.floor((sct.label:GetStringHeight() or 0) + 0.5)
    for _, b in ipairs(sectionButtons[sct] or {}) do sig[#sig + 1] = b.text:GetText() or "" end
    if sct == s.bags then sig[#sig + 1] = s.bagUnhide:IsShown() and (s.bagUnhide.text:GetText() or "") or "" end
  end
  -- tabbed: at least as tall as the Sell and Buy tabs, so switching tabs never resizes the window (8 Dec)
  local tabH = s.tabbedLook and ns.MarginSellQueue and ns.MarginSellQueue.tabHeight and ns.MarginSellQueue.tabHeight() or 0
  sig[#sig + 1] = tostring(s.tabbedLook) .. (s.houseTag:GetText() or "") .. math.floor(tabH)
  sig = table.concat(sig, "|")
  if sig == lastLayout then return end
  lastLayout = sig
  -- tabbed (8 Dec): your house sits on its own line under the title bar
  local y = s.tabbedLook and (28 + ((s.houseTag:GetText() or "") ~= "" and 16 or 0)) or 40
  for _, sct in ipairs({ s.house, s.shop, s.sell, s.bags, s.page }) do
    if sct:IsShown() then
      local h = 7 + sct.label:GetStringHeight() + 10 + sct.body:GetStringHeight() + 10 + (sct == s.shop and shopH or 0)
      local btn = sectionButtons[sct]
      if btn then
        for i, b in ipairs(btn) do
          b:ClearAllPoints()
          if i == 1 then b:SetPoint("TOPLEFT", sct.body, "BOTTOMLEFT", 0, -8) ns.MarginUI.alone(b)
          else ns.MarginUI.after(b, btn[i - 1]) end
        end
        if #btn > 0 then h = h + 30 end
      end
      if sct == s.bags and s.bagUnhide:IsShown() then
        s.bagUnhide:ClearAllPoints()
        if btn and btn[1] then s.bagUnhide:SetPoint("TOPLEFT", btn[1], "BOTTOMLEFT", 0, -8)
        else s.bagUnhide:SetPoint("TOPLEFT", sct.body, "BOTTOMLEFT", 0, -8) end
        h = h + 20
      end
      sct:ClearAllPoints()
      sct:SetPoint("TOPLEFT", s, "TOPLEFT", 0, -y)
      sct:SetPoint("TOPRIGHT", s, "TOPRIGHT", 0, -y)
      sct:SetHeight(h)
      y = y + h
    end
  end
  s:SetHeight(math.max(y + 2, tabH))
end

local mode, offer, suggest = nil, nil, nil

-- Recognise the house without a click: the first time the auction house opens without a known house, check Copper
-- Ore by itself (Runecloth a few seconds later if Copper Ore's listings don't match). Once per login.
local autoCheck = { tried = false, checking = false }
local function startAutoCheck()
  if autoCheck.tried or not (ns.MarginHouse and ns.MarginHouse.searchFor) then return end
  autoCheck.tried, autoCheck.checking = true, true
  local function try(itemID, after)
    if not (C_Timer and C_Timer.After) then
      if not ns.MarginHouse.detected then ns.MarginHouse.searchFor(itemID) end
      return
    end
    C_Timer.After(after, function()
      if ns.MarginHouse.detected or not (AuctionHouseFrame and AuctionHouseFrame:IsShown()) then return end
      ns.MarginHouse.searchFor(itemID)
    end)
  end
  try(2770, 1)
  try(14047, 5)
  if C_Timer and C_Timer.After then C_Timer.After(9, function() autoCheck.checking = false if MA.refresh then pcall(MA.refresh) end end)
  else autoCheck.checking = false end
end
MA.autoCheck = autoCheck

-- The Sell tab's frame that's showing (commodities or items).
local function sellFrame()
  local A = AuctionHouseFrame
  if not A then return nil end
  for _, name in ipairs({ "CommoditiesSellFrame", "ItemSellFrame" }) do
    local f = rawget(A, name) or A[name]
    if type(f) == "table" and f.IsShown and f:IsShown() then return f end
  end
end


-- The auction house's cut of a sale: 5% at a faction house, 15% at Blackwater (the neutral houses in Booty Bay,
-- Gadgetzan and Everlook). Known by the zone you're in (Stranglethorn, Tanaris, Winterspring: no faction house there),
-- by map id so it works in any language.
local NEUTRAL_MAPS = { [1434] = true, [1446] = true, [1452] = true }
function MA.cut()
  local m = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
  for _ = 1, 4 do   -- a city's own map (Booty Bay, Gadgetzan) up to its zone
    if not m then break end
    if NEUTRAL_MAPS[m] then return 0.15 end
    local info = C_Map.GetMapInfo and C_Map.GetMapInfo(m)
    m = info and info.parentMapID
  end
  return 0.05
end

-- ---------------------------------------------------------------- one window, three tabs (8 Dec)
-- Sell (Sell your bags), Buy (Buy your list) and Auctions (this panel: your house, listings, undercuts, the price
-- helper, the paste box) are one window at the panel's spot. It opens on the tab that fits; a tab you pick stays
-- for the rest of the visit. With both quick windows off, the panel is as before (no tabs).
local picked = nil   -- the tab you clicked this visit
local function sellReady()
  local SQ = ns.MarginSellQueue
  if not (SQ and SQ.on and SQ.on()) then return false end
  local st = SQ.state and SQ.state() or {}
  return (#(SQ.queue() or {}) > 0) or (st.total or 0) > 0 or st.posting ~= nil
end
-- The Buy tab is there whenever the quick buy window is on: with no list yet it's where you paste one (8 Dec).
local function buyOn()
  local BQ = ns.MarginBuyQueue
  return (BQ and BQ.on and BQ.on()) and true or false
end
local function buyReady()   -- a list to buy from: the window opens on Buy by itself
  local MS = ns.MarginShop
  -- (and for the 10 s after Clear, so its Undo stays in view)
  return buyOn() and (MS and MS.list and (MS.list() or (MS.canUndo and MS.canUndo()))) and true or false
end
function MA.tabbed()
  local SQ, BQ = ns.MarginSellQueue, ns.MarginBuyQueue
  return (SQ and SQ.on and SQ.on()) or (BQ and BQ.on and BQ.on()) or false
end
function MA.tabInfo(key)
  if key == "sell" then
    local SQ = ns.MarginSellQueue
    if not sellReady() then return false end   -- nothing worth posting: no Sell tab
    local n = #(SQ.queue() or {})
    return true, n > 0 and ("Sell " .. n) or "Sell"
  elseif key == "buy" then
    if not buyOn() then return false end
    local n = buyReady() and #(ns.MarginBuyQueue.queue() or {}) or 0
    return true, n > 0 and ("Buy " .. n) or "Buy"
  end
  if not panelOn() then return false end   -- the panel is off in Settings: no Auctions tab
  local MU = ns.MarginUndercut
  local under = 0
  if MU and MU.counts then local ok, _, _, n = pcall(MU.counts) if ok then under = n end end   -- listed, checked, undercut
  return true, (tonumber(under) or 0) > 0 and "|cffff9040Auctions|r" or "Auctions"
end
local function autoTab()
  local state = nil
  local d = gdb()
  local found = ns.MarginHouse and ns.MarginHouse.detected
  if found and d and d.house ~= found then state = "house" end
  -- a house to set, or an item put in Blizzard's own sell box: the panel (its price helper)
  if state or (MA.sellItemNow and MA.sellItemNow()) then return "auctions" end
  if sellReady() then return "sell" end
  if buyReady() then return "buy" end
  return "auctions"
end
function MA.tab()
  if not MA.tabbed() then return "auctions" end
  if picked == "sell" and sellReady() then return "sell" end
  if picked == "buy" and buyOn() then return "buy" end
  if picked == "auctions" then return "auctions" end
  return autoTab()
end
function MA.pickTab(key)
  picked = key
  if key == "auctions" and ns.MarginUndercut then ns.MarginUndercut.lookAgain() end
  MA.redraw()
end
function MA.pickedTab() return picked end
function MA.resetTab() picked = nil end
-- The column beside the auction house (this panel, then the paste window under it): the quick post window
-- (MarginSellQueue.lua) sits under it, the same width.
function MA.panelWidth() return PANEL_W end

-- Which house message to show: a new house to set, one that differs from yours, confirmed, assumed, or a hint.
local function houseState()
  local d = gdb()
  local found = ns.MarginHouse and ns.MarginHouse.detected
  if found and not dismissed[found] and (not d or d.house ~= found) then
    if d and not d.house then return "set", found end
    return "differs", found
  end
  if found and d and d.house == found then return "confirmed", found end
  if d and d.house then return "using", d.house end
  return "hint"
end

-- The item in the game's own sell box. Just posted or moved, the box can still point at the slot it was in, and the game
-- throws an error when asked what's in an empty slot (one player's game did 154 times): that's no item.
local function sellItem(loc)
  if not (loc and C_Item and C_Item.GetItemID) then return nil end
  if C_Item.DoesItemExist then
    local ok, there = pcall(C_Item.DoesItemExist, loc)
    if not (ok and there) then return nil end
  end
  local ok, id = pcall(C_Item.GetItemID, loc)
  return ok and id or nil
end
local function sellInfo()
  local f = sellFrame()
  if not f or not f.GetItem then return nil end
  local loc = f:GetItem()
  local itemID = sellItem(loc)
  if not itemID then return nil end
  local each = f.PriceInput and f.PriceInput.GetAmount and f.PriceInput:GetAmount() or 0
  local qty = f.GetQuantity and f:GetQuantity() or 1
  local name = C_Item.GetItemNameByID and C_Item.GetItemNameByID(itemID)
  local version = ns.MarginVersions.at(loc)   -- (gear "of the Bear" has a price of its own)
  if version and ns.MarginVersions.is(version) then itemID, name = version, ns.MarginVersions.name(version) or name end
  return itemID, (each > 0) and each or nil, math.max(qty or 1, 1), name
end

function MA.sellItemNow() return sellInfo() ~= nil end

local function dealsOnPage()
  local n = 0
  for row, t in pairs(tags) do
    if t.tag:IsShown() and row:IsVisible() then n = n + 1 end
  end
  return n
end

-- The Auctions tab is the list of everything you have listed (MarginUndercut.lua, 12/23/2026). This panel takes its place
-- only for what the list hasn't got: a house to set or still to be recognised, the price helper for an item in the
-- game's own sell box, and your bags, shopping list and its paste box when their windows are off. The game's own Auctions
-- tab always has the list, unless the house has to be settled first.
function MA.listTab()
  local MU = ns.MarginUndercut
  if not (MU and MU.on() and panelOn()) or MA.closedVisit or not (AuctionHouseFrame and AuctionHouseFrame:IsShown()) then return false end
  if MA.tab() ~= "auctions" then return false end
  local state = houseState()
  if state == "set" or state == "differs" then return false end
  if MU.tabShown() then return true end
  if not MA.tabbed() or MA.sellItemNow() then return false end
  if sellFrame() and not (ns.MarginSellQueue and ns.MarginSellQueue.on()) then return false end
  if not buyOn() then return false end
  return picked == "auctions" or state == "confirmed"
end
-- How many deals are tagged on the page you're looking at (0 on the game's Sell tab).
function MA.dealsHere() return sellFrame() and 0 or dealsOnPage() end

function MA.refresh()
  local s = strip
  if not s then return end
  if not panelOn() or MA.closedVisit or not (AuctionHouseFrame and AuctionHouseFrame:IsShown()) then s:Hide() return end
  -- one window, three tabs: this panel is the Auctions tab
  local tabbed = MA.tabbed()
  if s.tabbedLook ~= tabbed then   -- tabbed: the same title bar as Sell and Buy (no icon, smaller title, house below)
    s.tabbedLook = tabbed
    s.title:SetText(tabbed and "MARGIN" or "MARGIN TOOLS")
    if ns.MARGIN_TITLE_FONT then s.title:SetFont(ns.MARGIN_TITLE_FONT, tabbed and 12 or 15, "") end
    s.title:ClearAllPoints()
    if s.tabBand then s.tabBand:SetShown(tabbed) if rawget(s.tabBand, "line") then s.tabBand.line:SetShown(tabbed) end end
    if tabbed then s.icon:Hide() s.title:SetPoint("LEFT", s.tabBand, "LEFT", 9, -1) s.title:SetTextColor(ns.MarginUI.rgb("gold"))
    else s.icon:Show() s.title:SetPoint("LEFT", s.icon, "RIGHT", 8, 0) s.title:SetTextColor(ns.MarginUI.rgb("goldHi")) end
    if s.close then   -- in the band, like Sell and Buy
      s.close:ClearAllPoints()
      if tabbed then s.close:SetPoint("TOPRIGHT", -4, -3) else s.close:SetPoint("RIGHT", s, "TOPRIGHT", -PAD + 2, -20) end
    end
    s.houseTag:ClearAllPoints()
    if tabbed then
      s.houseTag:SetPoint("TOPLEFT", PAD, -30)
      s.houseTag:SetPoint("RIGHT", s, "RIGHT", -PAD, 0)
      s.houseTag:SetJustifyH("LEFT")
    else
      s.houseTag:SetPoint("RIGHT", s.close or s, s.close and "LEFT" or "TOPRIGHT", -8, 0)
      s.houseTag:SetPoint("LEFT", s.title, "RIGHT", 10, 0)
      s.houseTag:SetJustifyH("RIGHT")
    end
    lastLayout = nil
  end
  if s.ahTabs then
    for _, b in ipairs(s.ahTabs) do b:SetShown(tabbed) end
    if tabbed and ns.MarginUI.ahTabsUpdate then ns.MarginUI.ahTabsUpdate(s) end
  end
  if tabbed and MA.tab() ~= "auctions" then s:Hide() return end
  if ns.MarginHouse and not ns.MarginHouse.detected and ns.MarginHouse.check then ns.MarginHouse.check() end
  local state, house = houseState()
  if state == "set" then
    offer = house
    MA.useIt(true)
    state, house = houseState()
  end
  mode, offer = state, house
  if (state == "hint" or state == "using") and (ns.MarginHouse and ns.MarginHouse.how ~= "listings") then startAutoCheck() end
  if MA.listTab() then s:Hide() return end
  -- your auction house
  local hs = s.house
  sectionButtons[hs] = nil
  local houseWant = {}
  if state == "differs" then
    local d = gdb()
    setT(hs.body, "This looks like " .. GOLDC .. houseName(house) .. "|r.\n" .. GREYC .. "Margin is using " ..
      houseName(d.house) .. ".|r")
    sectionButtons[hs] = { s.yes, s.no }
    houseWant[s.yes], houseWant[s.no] = true, true
  elseif state == "confirmed" then
    setT(hs.body, "")   -- shown as the tag in the title bar (below)
  elseif state == "using" then
    setT(hs.body, GOLDC .. houseName(house) .. "|r\n" .. GREYC .. (autoCheck.checking and "Checking it against the listings..." or "Not confirmed yet. Check it with one click:") .. "|r")
    sectionButtons[hs] = { s.checks[1], s.checks[2] }
  else
    setT(hs.body, GREYC .. (autoCheck.checking and "Checking which auction house this is..." or "Check which auction house this is with one click:") .. "|r")
    sectionButtons[hs] = { s.checks[1], s.checks[2] }
  end
  for _, b in ipairs(s.checks) do
    local w = sectionButtons[hs] ~= nil and sectionButtons[hs][1] == s.checks[1]
    if b:IsShown() ~= w then b:SetShown(w) end
  end
  for _, b in ipairs({ s.yes, s.no }) do
    local w = houseWant[b] == true
    if b:IsShown() ~= w then b:SetShown(w) end
  end
  if state == "confirmed" then hs:Hide() else hs:Show() end
  setT(s.houseTag, state == "confirmed" and ("|TInterface\\RaidFrame\\ReadyCheck-Ready:12:12:0:-1|t " .. GREYC .. houseName(house) .. "|r") or "")
  -- shopping list
  local sh = s.shop
  -- (rows are never hidden and re-shown on every refresh: that could swallow a click between mouse-down and up)
  local shownRows = 0
  if ns.MarginShop and ns.MarginShop.tick then ns.MarginShop.tick() end   -- a click waiting for the auction house
  local list = ns.MarginShop and ns.MarginShop.list()
  if list and not (ns.MarginBuyQueue and ns.MarginBuyQueue.on()) then   -- the buy window (MarginBuyQueue.lua) takes over when on
    local MS = ns.MarginShop
    local title = MS.title()
    -- (the heading font has no "×", so headings use a plain x)
    setT(sh.label, title and ("SHOPPING \194\183 " .. string.upper(title):gsub("\195\151", "x")) or "SHOPPING")
    -- materials still to buy first, then the ones you have
    local todo, got, cost, unpriced = {}, {}, 0, false
    for _, e in ipairs(list.buy) do
      local have = MS.owned(e[1])   -- bags plus auction purchases still in the mail
      local short = math.max(0, e[2] - have)
      if short > 0 then
        todo[#todo + 1] = { e[1], e[2], have }
        local each = MA.normal(e[1]) or MA.seenLow(e[1])
        if each then cost = cost + each * short else unpriced = true end
      else
        got[#got + 1] = { e[1], e[2], have }
      end
    end
    local shown, sig = 0, {}
    local rowsY = 0
    for _, group in ipairs({ todo, got }) do
      for _, e in ipairs(group) do
        if shown < MAX_ROWS then
          shown = shown + 1
          local r = shopRow(sh, shown)
          r.id = e[1]
          local done = e[3] >= e[2]
          local name = MS.name(e[1])
          setT(r.name, (done and "|TInterface\\RaidFrame\\ReadyCheck-Ready:12:12:0:0|t " or "") .. name)
          if done then r.name:SetTextColor(0.6, 0.62, 0.68) else r.name:SetTextColor(0.92, 0.91, 0.87) end
          setT(r.count, (done and GREENC or "") .. math.min(e[3], e[2]) .. " / " .. e[2] .. (done and "|r" or ""))
          r.where = MS.whereText and MS.whereText(e[1])   -- counted from your bank or alts: say where (under the name, and the tooltip)
          local subTxt = r.where and (r.where .. " \194\183 mail before buying") or nil
          local hadSub = r.sub:IsShown()
          if subTxt then setT(r.sub, subTxt) r.sub:Show() else r.sub:Hide() end
          r.f:SetHeight(subTxt and ROW_H + 13 or ROW_H)
          r.f:ClearAllPoints()
          r.f:SetPoint("TOPLEFT", sh.label, "BOTTOMLEFT", 0, -4 - rowsY)
          rowsY = rowsY + (subTxt and ROW_H + 13 or ROW_H)
          if hadSub ~= (subTxt ~= nil) then r.placed = nil end
          local canBuy = not done and MS.isCommodity(e[1]) == true
          r.go:SetShown(not done)
          r.buy:SetShown(canBuy)
          -- a click waiting its turn, or a search still out, shows on its button
          local q = MS.queued
          local searching = MS.busy == e[1] or (q and q.kind == "search" and q.id == e[1])
          r.go:SetLabel(searching and "Searching\226\128\166" or "Search")
          local pend = MS.pending
          r.buy:SetLabel((pend and pend.id == e[1] and pend.state == "click") and "Get price"
            or ((q and q.kind == "buy" and q.id == e[1]) and "Wait\226\128\166" or "Buy"))
          if r.placed ~= tostring(canBuy) .. tostring(done) then
            r.placed = tostring(canBuy) .. tostring(done)
            r.place(canBuy, not done)
          end
          if not r.f:IsShown() then r.f:Show() end
          sig[#sig + 1] = name .. e[3]
        end
      end
    end
    shownRows = shown
    shopH = rowsY + 4
    shopSig = table.concat(sig, ",")
    sh.body:ClearAllPoints()
    sh.body:SetPoint("TOPLEFT", sh.label, "BOTTOMLEFT", 0, -4 - shopH)
    local lines = {}
    if #list.buy > shown then lines[#lines + 1] = GREYC .. "+ " .. (#list.buy - shown) .. " more|r" end
    local last = MS.lastSearch
    local p = MS.pending
    sectionButtons[sh] = nil
    local want = {}   -- buttons to show; only buttons whose state changes are touched (see below)
    local nextId = (not p) and MS.justBought and MS.nextToBuy() or nil
    if nextId then
      local jb = MS.justBought
      lines[#lines + 1] = GREENC .. "Bought " .. jb.qty .. " " .. MS.name(jb.id) .. ".|r " .. GREYC .. "Next: " .. MS.name(nextId) ..
        " \195\151" .. MS.missing(nextId) .. "|r"
      s.nextBuy:SetLabel("Buy next")
      sectionButtons[sh] = { s.nextBuy }
      want[s.nextBuy] = true
    end
    if p then
      local normal = MA.normal(p.id)
      if p.state == "asking" or p.state == "starting" then
        lines[#lines + 1] = GREYC .. "Getting the price for " .. p.qty .. " " .. MS.name(p.id) .. "...|r"
      elseif p.state == "click" then
        lines[#lines + 1] = ORANGEC .. "The auction house didn't send a price.|r " .. GREYC .. "Click Get price for " .. MS.name(p.id) .. ".|r"
      elseif p.state == "buying" then
        lines[#lines + 1] = GREYC .. "Buying...|r"
      else
        local over = normal and p.unit and p.unit > normal * 1.5
        lines[#lines + 1] = "Buy " .. p.qty .. " " .. MS.name(p.id) .. " for " .. GOLDC .. coins(p.total or 0) .. "|r" ..
          GREYC .. " (" .. coins(p.unit or 0) .. " each)|r" ..
          (over and ("\n" .. ORANGEC .. math.floor(p.unit / normal * 100 + 0.5) .. "% of its normal price: the cheap listings may be gone.|r") or "")
        s.confirm:SetLabel(over and "Confirm anyway" or "Confirm")
        sectionButtons[sh] = { s.confirm, s.cancel }
        want[s.confirm], want[s.cancel] = true, true
      end
    elseif last and #todo > 0 then
      local normal, lowNow = MA.normal(last), MA.seenLow(last)
      local t = MS.name(last) .. ": "
      if normal then t = t .. "usually " .. coins(normal) end
      if lowNow then
        t = t .. (normal and " \194\183 " or "") .. "cheapest now " .. coins(lowNow)
        if normal and lowNow <= normal * DEAL then t = t .. GREENC .. " (-" .. math.floor((1 - lowNow / normal) * 100 + 0.5) .. "%)|r" end
      end
      if normal or lowNow then lines[#lines + 1] = t end
    end
    if #todo == 0 then
      lines[#lines + 1] = GREENC .. "Everything's bought.|r " .. GREYC .. "The list clears when you close the auction house.|r"
    elseif cost > 0 then
      lines[#lines + 1] = GREYC .. "Still to buy: about|r " .. GOLDC .. coins(cost) .. "|r" .. (unpriced and (GREYC .. " + items with no price yet|r") or "")
    else
      lines[#lines + 1] = GREYC .. #todo .. (#todo == 1 and " material" or " materials") .. " still to buy.|r"
    end
    setT(sh.body, table.concat(lines, "\n"))
    setT(s.shopClear.text, "Clear")
    for _, b in ipairs({ s.confirm, s.cancel, s.nextBuy }) do
      local w = want[b] == true
      if b:IsShown() ~= w then b:SetShown(w) end
    end
    sh:Show()
  elseif ns.MarginShop and ns.MarginShop.undoText and ns.MarginShop.undoText() and not (ns.MarginBuyQueue and ns.MarginBuyQueue.on()) then
    -- 10 s after Clear: the section stays with one line, and Undo where Clear was (12/16)
    shopH, shopSig = 0, "undo"
    for _, b in ipairs({ s.confirm, s.cancel, s.nextBuy }) do if b:IsShown() then b:Hide() end end
    setT(sh.label, "SHOPPING")
    sh.body:ClearAllPoints()
    sh.body:SetPoint("TOPLEFT", sh.label, "BOTTOMLEFT", 0, -4)
    setT(sh.body, ns.MarginShop.undoText())
    setT(s.shopClear.text, "Undo")
    sh:Show()
  else
    shopH, shopSig = 0, ""
    for _, b in ipairs({ s.confirm, s.cancel, s.nextBuy }) do if b:IsShown() then b:Hide() end end
    sh:Hide()
  end
  for i, r in ipairs(shopRows) do if i > shownRows and r.f:IsShown() then r.f:Hide() end end
  -- the paste window under the panel
  local pw = s.pasteWin
  if pw then
    setT(pw.hint, shopErr and (ORANGEC .. shopErr .. "|r") or (GREYC .. (list and "Paste another list to add it to yours." or
      "On margintools.app, press Send to Margin Tools on a craft, then paste it here.") .. " Auctionator codes can also be used.|r"))
    local open = rawget(pw, "open") or shopErr ~= nil
    for _, w in ipairs({ pw.hint, s.shopBox, s.shopAdd }) do if w:IsShown() ~= open then if open then w:Show() else w:Hide() end end end
    setT(pw.arrow, open and "\226\128\147" or "+")
    if open then pw:SetHeight(7 + pw.label:GetStringHeight() + 10 + pw.hint:GetStringHeight() + 6 + 20 + 10)
    else pw:SetHeight(24) end
  end

  -- selling
  local ss = s.sell
  sectionButtons[ss] = nil
  local sellWant = {}   -- Use / Post / Next / Skip to show; applied below, changing only what differs (no flicker, no lost clicks)
  suggest = nil
  local itemId, each, qty, name = nil, nil, 1, nil
  if sellFrame() then itemId, each, qty, name = sellInfo() end
  if sellFrame() and itemId then   -- 1.7.21: only while an item is in Blizzard's sell box (posting by hand)
    setT(ss.label, name and ("SELLING \194\183 " .. string.upper(name)) or "SELLING")
    local normal = itemId and MA.normal(itemId)
    if not itemId then
      setT(ss.body, GREYC .. "Pick an item to see what it usually sells for here.|r")
    elseif not normal then
      local low = MA.seenLow(itemId)
      setT(ss.body, (low and ("Cheapest listed: " .. GOLDC .. coins(low) .. "|r each.\n") or "") .. GREYC ..
        "No normal price for this item yet: Margin learns one after a couple of days of listings.|r")
    else
      local low = MA.seenLow(itemId)
      local fair = MA.fairPrice(itemId)
      local _, sure = MA.normal(itemId)
      local text = "Usually sells for " .. GOLDC .. coins(normal) .. "|r each." ..
        (low and ("\n" .. GREYC .. "Cheapest listed: " .. coins(low) .. "|r") or "") ..
        (fair ~= normal and ("\n" .. GOLDC .. "Fair price " .. coins(fair) .. "|r" .. GREYC .. " \194\183 from the listings you just saw|r") or "") ..
        (SURE[sure] and ("\n" .. SURE[sure]) or "")
      if each and each < normal * LOW then
        text = text .. "\n" .. ORANGEC .. "Your price is " .. math.floor((1 - each / normal) * 100 + 0.5) ..
          "% under normal: about " .. coins((normal - each) * qty) .. " left on the table.|r"
        suggest = fair
        s.use:SetLabel("Use " .. plainCoins(fair))
        sectionButtons[ss] = { s.use }
        sellWant[s.use] = true
      end
      setT(ss.body, text)
    end
    -- Post: posts it here, exactly like Blizzard's Post button, at the price in the box.
    if itemId and each then
      s.post:SetLabel("Post " .. qty)
      sectionButtons[ss] = sectionButtons[ss] or {}
      table.insert(sectionButtons[ss], s.post)
      sellWant[s.post] = true
    end
    ss:Show()
  else
    ss:Hide()
  end
  -- sell your bags (on the Sell tab); the quick post window (MarginSellQueue.lua) takes over when it's on
  local bs = s.bags
  sectionButtons[bs] = nil
  MA.bags.current = nil
  if sellFrame() and not (ns.MarginSellQueue and ns.MarginSellQueue.on()) then
    local list = MA.bagList()
    local cur = MA.currentBagItem()
    MA.bags.current = cur
    local worth, n = 0, 0
    for _, e in ipairs(list) do if not e.cheap and not MA.bags.skipped[e.id] then worth = worth + e.value n = n + 1 end end
    if #list > 0 then
      setT(bs.label, "SELL YOUR BAGS \194\183 " .. n .. " TO POST")
      setT(bs.note, worth > 0 and ("about " .. plainCoins(worth * 0.95)) or "")
      local lines = {}
      for i, e in ipairs(list) do
        if i > 6 then lines[#lines + 1] = GREYC .. "+ " .. (#list - 6) .. " more|r" break end
        local name = nameOf(e.id) or ("Item " .. e.id)
        local line = name .. " \195\151" .. e.count .. "  " .. coins(e.each) .. " each"
        if e == cur then line = GOLDC .. ">|r " .. line   -- (the game font has no arrow symbol)
        elseif MA.bags.skipped[e.id] then line = GREYC .. line .. " (skipped)|r"
        elseif e.cheap then line = GREYC .. line .. " \194\183 skip?|r" end
        lines[#lines + 1] = line
      end
      if cur then
        local loadedId, each, qty = sellInfo()
        if loadedId == cur.id then
          s.bagGo:SetLabel("Post " .. (qty or cur.count) .. (each and (" at " .. plainCoins(each)) or ""))
        else
          local name = nameOf(cur.id) or "it"
          s.bagGo:SetLabel("Next: " .. name)
        end
        -- three buttons must fit the panel (each slots 5 px into the one before it): a long "Next: <name>" becomes just "Next"
        local room = PANEL_W - 2 * PAD + 10 - s.bagSkip:GetWidth() - s.bagNever:GetWidth()
        if s.bagGo:GetWidth() > room then
          s.bagGo:SetLabel(loadedId == cur.id and ("Post " .. (qty or cur.count)) or "Next")
        end
        sectionButtons[bs] = { s.bagGo, s.bagSkip, s.bagNever }
        sellWant[s.bagGo], sellWant[s.bagSkip], sellWant[s.bagNever] = true, true, true
      else
        lines[#lines + 1] = GREENC .. "That's everything worth posting.|r"
      end
      setT(bs.body, table.concat(lines, "\n"))
      local hidden = MA.neverCount()
      if hidden > 0 then
        s.bagUnhide.text:SetText(GREYC .. hidden .. (hidden == 1 and " item" or " items") .. " never sold \194\183 |r" .. GOLDC .. "Show them again|r")
        s.bagUnhide:SetWidth(s.bagUnhide.text:GetStringWidth())
        s.bagUnhide:Show()
      else
        s.bagUnhide:Hide()
      end
      bs:Show()
    else
      bs:Hide()
    end
  else
    bs:Hide()
  end
  for _, b in ipairs({ s.use, s.post, s.bagGo, s.bagSkip, s.bagNever }) do
    local w = sellWant[b] == true
    if b:IsShown() ~= w then b:SetShown(w) end
  end
  -- deals on this page
  local ps = s.page
  local n = dealsOnPage()
  if not sellFrame() and n > 0 then
    setT(ps.body, GREENC .. n .. (n == 1 and " deal" or " deals") .. "|r" .. GREYC .. " (tagged green in the list)|r")
    ps:Show()
  else
    ps:Hide()
  end
  layout(s)
  s:Show()
end

-- ---------------------------------------------------------------- sell your bags
-- Items in your bags worth posting at your house (not soulbound, with a normal price), most valuable first. Each
-- one: Next puts it in Blizzard's sell box at a fair price and the whole stack; Post posts it; then the next one.
local bags = { skipped = {}, posted = {}, current = nil, list = {} }
MA.bags = bags
local function slotInfo(bag, slot)
  local C = C_Container
  if C and C.GetContainerItemInfo then
    local i = C.GetContainerItemInfo(bag, slot)
    if type(i) == "table" then return i.itemID, i.stackCount or 1, i.isBound, i.hyperlink end
    return nil
  end
  if GetContainerItemInfo then
    local _, count, _, _, _, _, link, _, _, id, bound = GetContainerItemInfo(bag, slot)
    return id, count or 1, bound, link
  end
end
local function numSlots(bag)
  local C = C_Container
  if C and C.GetContainerNumSlots then return C.GetContainerNumSlots(bag) or 0 end
  return GetContainerNumSlots and GetContainerNumSlots(bag) or 0
end
-- What to ask for one: the same as the lowest listing, never under it (12/28/2026, Zach: "Match the Margin sell button").
-- The auction house sells the newest of equal prices first, so there's nothing to gain by going lower. A lowest listing
-- far from the item's usual price isn't followed at all.
local function fairPrice(id)
  local normal = MA.normal(id)
  if not normal then return nil end
  local low = MA.seenLow(id)
  -- (gear "of the Bear": two or three listed, so one well under the usual price is who you're up against)
  local from = ns.MarginVersions.is(id) and 0.5 or 0.8
  return (low and low >= normal * from and low < normal * 1.5) and math.max(1, math.floor(low)) or normal
end
MA.fairPrice = fairPrice
-- Your own price for one of an item, at your market (Zach, 12/29/2026: "a way to set a price to sell an item for"):
-- MarginScannerDB.gold.ownPrice = { [market] = { [item id] = copper } }. Kept until you change it or go back to Margin's.
local function ownPrices(make)
  local d = G() and G().db and G().db()
  local house = myHouse()
  if not (d and house) then return nil end
  if type(d.ownPrice) ~= "table" then if not make then return nil end d.ownPrice = {} end
  if type(d.ownPrice[house]) ~= "table" then if not make then return nil end d.ownPrice[house] = {} end
  return d.ownPrice[house]
end
function MA.ownPrice(id)
  local c = tonumber((ownPrices() or {})[id])
  return c and c >= 1 and math.floor(c) or nil
end
function MA.setOwnPrice(id, c)   -- c nil: back to Margin's price
  local t = ownPrices(c ~= nil)
  if t then t[id] = c end
  MA.bagsChanged()
end
local function neverList()
  local d = G() and G().db and G().db()
  if not d then return {} end
  d.neverSell = type(d.neverSell) == "table" and d.neverSell or {}
  return d.neverSell
end
-- Gear with a random name is only worth posting when it brings more than a vendor pays, and, for an enchanter, more than
-- what it disenchants into.
local function worthPosting(e)
  local gets = ns.MarginVersions.gets(e.id, myHouse())
  if not gets then return false end
  local vendor = select(11, GetItemInfo(ns.MarginVersions.base(e.id)))
  if gets <= (tonumber(vendor) or 0) then return false end
  -- (what the Disenchant window leaves alone would be in neither list)
  local q = select(3, GetItemInfo(ns.MarginVersions.base(e.id)))
  if ns.MarginDEQueue and ns.MarginDEQueue.qualities and q and not ns.MarginDEQueue.qualities()[q] then return true end
  if not (ns.MarginDEQueue and ns.MarginDEQueue.knowsDE() and ns.MarginUI.on("de") and ns.MarginDisenchant and ns.MarginDisenchant.value) then return true end
  local ok, de = pcall(ns.MarginDisenchant.value, e.link)
  return not (ok and de and de >= gets * ns.MarginVersions.SURE)
end
function MA.bagItems()
  local by, order = {}, {}
  for _, bag in ipairs(ns.MarginUI.carriedBags()) do
    for slot = 1, numSlots(bag) do
      local id, count, bound, link = slotInfo(bag, slot)
      if id and not bound then
        id = ns.MarginVersions.of(link) or id
        local e = by[id]
        if not e then
          e = { id = id, count = 0, bag = bag, slot = slot, link = link }
          by[id] = e
          order[#order + 1] = e
        end
        e.count = e.count + count
      end
    end
  end
  local list, never = {}, neverList()
  for _, e in ipairs(order) do
    local own = MA.ownPrice(e.id)
    local each = own or MA.normal(e.id)
    if each and not bags.posted[e.id] and not never[ns.MarginVersions.base(e.id)] and (own or not ns.MarginVersions.is(e.id) or worthPosting(e)) then
      e.each, e.value = each, each * e.count
      e.cheap = e.value < 100   -- under 1 silver for the lot: probably not worth a slot
      list[#list + 1] = e
    end
  end
  table.sort(list, function(a, b) return a.value > b.value end)
  bags.list = list
  return list
end
-- The panel's copy of the bag list: rebuilt only when the bags change (or something was posted or skipped), not on
-- every redraw.
local bagsDirty = true
function MA.bagList()
  if bagsDirty or not bags.list then bagsDirty = false return MA.bagItems() end
  return bags.list
end
function MA.bagsChanged() bagsDirty = true end
local function currentBagItem()
  for _, e in ipairs(bags.list) do
    if not bags.skipped[e.id] and not e.cheap then return e end
  end
end
MA.currentBagItem = currentBagItem
function MA.bagsGo()
  local e = bags.current
  if not e then return end
  local f = sellFrame()
  local loadedId = f and select(1, sellInfo())
  if loadedId == e.id then MA.post() return end
  -- put it in Blizzard's sell box, then set a fair price and the whole stack
  local A = AuctionHouseFrame
  local ok = false
  if A and type(A.SetPostItem) == "function" and ItemLocation and ItemLocation.CreateFromBagAndSlot then
    ok = pcall(A.SetPostItem, A, ItemLocation:CreateFromBagAndSlot(e.bag, e.slot))
  end
  if not ok and C_Container and C_Container.PickupContainerItem then
    pcall(C_Container.PickupContainerItem, e.bag, e.slot)
    local sf = A and (rawget(A, "CommoditiesSellFrame") or A.CommoditiesSellFrame)
    if type(sf) == "table" and sf.ItemDisplay and sf.ItemDisplay.ItemButton and sf.ItemDisplay.ItemButton.Click then
      pcall(sf.ItemDisplay.ItemButton.Click, sf.ItemDisplay.ItemButton)
    end
  end
  local function setUp()
    local sf = sellFrame()
    if not sf then return end
    local price = MA.ownPrice(e.id) or fairPrice(e.id)
    if price and sf.PriceInput and sf.PriceInput.SetAmount then pcall(sf.PriceInput.SetAmount, sf.PriceInput, price) end
    local q = sf.QuantityInput
    if type(q) == "table" and type(q.SetQuantity) == "function" then pcall(q.SetQuantity, q, e.count) end
    for _, m in ipairs({ "UpdateTotalPrice", "UpdatePostState" }) do if type(sf[m]) == "function" then pcall(sf[m], sf) end end
  end
  if C_Timer and C_Timer.After then C_Timer.After(0.2, setUp) C_Timer.After(0.8, setUp) else setUp() end
end
-- Never: items you don't want to sell are left out of "Sell your bags" for good, on every character
-- (MarginScannerDB.gold.neverSell = { [item id] = true }), until "Show them again".
function MA.neverCount()
  local n = 0
  for _ in pairs(neverList()) do n = n + 1 end
  return n
end
function MA.bagsNever()
  if bags.current then neverList()[ns.MarginVersions.base(bags.current.id)] = true bagsDirty = true end
  MA.redraw()
end
function MA.bagsUnhide()
  local d = G() and G().db and G().db()
  if d then d.neverSell = nil end
  bagsDirty = true
end
function MA.bagsSkip()
  if bags.current then bags.skipped[bags.current.id] = true end
  MA.redraw()
end
local bagEv = CreateFrame("Frame")
for _, e in ipairs({ "AUCTION_HOUSE_AUCTION_CREATED", "AUCTION_HOUSE_CLOSED", "AUCTION_HOUSE_SHOW", "BAG_UPDATE_DELAYED" }) do
  pcall(bagEv.RegisterEvent, bagEv, e)
end
bagEv:SetScript("OnEvent", function(_, event)
  if ns.MarginUI.on and not ns.MarginUI.on("ah") then return end   -- Settings > Features (1.9)
  bagsDirty = true
  if event == "AUCTION_HOUSE_CLOSED" then bags.skipped, bags.posted, MA.closedVisit = {}, {}, nil picked = nil return end
  if event == "AUCTION_HOUSE_SHOW" then MA.closedVisit = nil picked = nil if ns.MarginUI and ns.MarginUI.used then ns.MarginUI.used("ah") end return end
  if event == "AUCTION_HOUSE_AUCTION_CREATED" then
    local c = bags.current
    if c then bags.posted[c.id] = true end
  end
  if AuctionHouseFrame and AuctionHouseFrame:IsShown() then MA.redraw() end
end)

function MA.useSuggested()
  local f = sellFrame()
  if suggest and f and f.PriceInput and f.PriceInput.SetAmount then
    f.PriceInput:SetAmount(math.floor(suggest))
    for _, m in ipairs({ "UpdateTotalPrice", "UpdatePostState" }) do
      if f[m] then pcall(f[m], f) end
    end
  end
end

function MA.post()
  local f = sellFrame()
  if not f then return end
  if type(f.PostItem) == "function" then
    f:PostItem()
  elseif type(f.PostButton) == "table" and f.PostButton.Click then
    f.PostButton:Click()
  end
end

function MA.useIt(quiet)
  if offer and G() and G().setHouse then
    G().setHouse(offer)
  end
  if not quiet then MA.redraw() end
end

function MA.notMine()
  if offer then dismissed[offer] = true end
  MA.redraw()
end

-- ---------------------------------------------------------------- deal tags on Buy results
MA.tags = tags

-- Price each of a row in any of the Buy lists (browse results, commodity listings, item listings).
local function rowPrice(data)
  if type(data) ~= "table" then return nil end
  local itemID = (data.itemKey and data.itemKey.itemID) or data.itemID
  local each = data.unitPrice or data.minPrice
  if not each and data.buyoutAmount then each = data.buyoutAmount / math.max(data.quantity or 1, 1) end
  return itemID, each
end

MA.rows, MA.rowsPriced = 0, 0
local function decorateRow(row)
  -- The lists' scroll boxes hold row numbers; each row keeps its result in rowData.
  local data = row.rowData
  if type(data) ~= "table" and row.GetElementData then
    local ok, e = pcall(row.GetElementData, row)
    if ok and type(e) == "table" then data = e.rowData or e end
  end
  MA.rows = MA.rows + 1
  local itemID, each = rowPrice(data)
  local normal = itemID and MA.normal(itemID)
  if normal and each then MA.rowsPriced = MA.rowsPriced + 1 end
  local t = tags[row]
  if not t then
    local tag = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    tag:SetPoint("LEFT", row, "LEFT", 8, 0)   -- in the empty left part of the Price column (prices sit on its right)
    local glow = row:CreateTexture(nil, "BACKGROUND", nil, 1)
    glow:SetAllPoints()
    glow:SetColorTexture(0.42, 0.85, 0.47, 0.10)
    t = { tag = tag, glow = glow }
    tags[row] = t
  end
  -- More than 90% under normal is almost always junk or bait, not a deal (the site's flips skip those too).
  if panelOn() and normal and each and each >= normal * 0.1 and each <= normal * (MA.preview and 1.5 or DEAL) then
    local pct = math.floor((1 - each / normal) * 100 + 0.5)
    t.tag:SetText(GREENC .. (pct >= 0 and ("-" .. pct) or ("+" .. -pct)) .. "%|r")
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

-- ---------------------------------------------------------------- the price on item tooltips (anywhere: bags, loot, links)
-- One line (Zach, 12/28/2026, "1 One line" of three): the price now and how it compares with the usual one. Everything else
-- only while Shift is held.
local OLD = 3 * 3600   -- a price older than this says so in the line itself
local function under(now, usual)
  local pc = math.floor(math.abs(now / usual - 1) * 100 + 0.5)
  return pc < 1 and "the usual price" or (pc .. "% " .. (now < usual and "under" or "over") .. " usual")
end
-- What the line says at the right of "Margin": coins, then grey words. nil: nothing to say about this item.
function MA.priceWords(itemId)
  local dot = " \194\183 "
  local normal, sure = MA.normal(itemId)
  local seen = MA.seenLow(itemId)
  -- no usual price, but you've seen today's at the auction house yourself (MarginScan)
  if (not normal or sure == "rough") and ns.MarginScan and myHouse() then
    local own, when = ns.MarginScan.only(itemId, myHouse())
    if own then
      local ago, secs = MA.ago(when)
      return coins(own) .. GREYC .. dot .. "no usual price yet" .. (secs >= OLD and (dot .. ago) or "") .. "|r", nil, nil, own, when, seen
    end
  end
  if normal and sure == "rough" then return GREYC .. "about |r" .. coins(normal) .. GREYC .. dot .. "rarely listed|r", normal, sure, nil, select(2, MA.now(itemId)), seen end
  if not normal then return seen and coins(seen) .. GREYC .. dot .. "cheapest you just saw|r" or nil, nil, nil, nil, nil, seen end
  local now, at = MA.now(itemId)
  local ago, secs = MA.ago(at)
  local old = not secs or secs >= OLD
  if now then return coins(now) .. GREYC .. dot .. under(now, normal) .. (ago and old and (dot .. ago) or "") .. "|r", normal, sure, now, at, seen end
  -- no price now: none listed, when the prices are fresh enough to say so
  local house = myHouse()
  local P = ns.MarginPrices   -- (an `at` that isn't the price file's: you looked yourself)
  local none = not seen and not old and P ~= nil and (at ~= tonumber(P.time) or ns.MarginVersions.is(itemId) or P.now and P.now[house or ""] ~= nil)
  return coins(normal) .. GREYC .. " usually" .. (none and (dot .. "none listed now") or "") .. "|r", normal, sure, nil, at, seen
end

local function tooltipLine(tooltip, noShow)
  if not on() or not tooltip.GetItem then return end
  local gd = gdb()
  if gd and gd.priceTip == false then return end   -- "Prices on items" off in the settings window
  local _, link = tooltip:GetItem()
  local itemId = ns.MarginVersions.of(link)
  if not itemId then return end
  local words, normal, sure, now, at, seen = MA.priceWords(itemId)
  if not words then return end
  tooltip:AddDoubleLine(GOLDC .. "Margin|r", words)
  if ns.MarginUI.more and ns.MarginUI.more() then
    local function row(l, r) tooltip:AddDoubleLine(GREYC .. l .. "|r", r) end
    if now and normal then row("Usually", coins(normal)) end
    local was = sure ~= "rough" and ns.MarginItems and ns.MarginItems.move and (not ns.MarginUI.on or ns.MarginUI.on("moves")) and ns.MarginItems.move(itemId)
    if was then row("Yesterday", coins(was)) end
    if seen and normal then row("Cheapest you just saw", coins(seen)) end
    local ago = MA.ago(at)
    local where = myHouse() and ns.MarginGold.houseShort(houseName(myHouse()))
    if where then row("Checked", (ago and ("|cffffffff" .. ago .. "|r" .. GREYC .. " at ") or GREYC) .. where .. "|r") end
    if sure == "fair" then tooltip:AddLine(SURE.fair) end
  end
  if not noShow then tooltip:Show() end
  return true
end
MA.tooltipLine = tooltipLine   -- one tooltip hook for all of Margin's lines: MarginUI.lua

-- Waylaid crates: one line on the crate's tooltip, the cheapest bundle to fill it at your house (from the daily
-- price file, picked like the site's Crates tab).
function MA.crateLine(tooltip, noShow)
  if not tooltip.GetItem then return end
  local name = tooltip:GetItem()
  local crate = name and name:match("^Waylaid Crate: (.+)$")
  local all = crate and ns.MarginPrices and ns.MarginPrices.crates and ns.MarginPrices.crates[myHouse() or ""]
  local fill = all and all[crate]
  if not fill then return end
  local id, qty, cost, how = fill[1], fill[2], fill[3], fill[4]
  local item = (GetItemInfo and GetItemInfo(id)) or (ns.MarginPrices.crateItems and ns.MarginPrices.crateItems[id]) or ("item " .. id)
  tooltip:AddDoubleLine(GOLDC .. "Margin|r", GREYC .. (how == "c" and "craft " or "fill with ") .. "|r" .. qty .. " " .. item .. GREYC .. " \194\183 |r" .. coins(cost))
  if not noShow then tooltip:Show() end
  return true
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
  -- Redraws come from events and clicks (MA.redraw); this is only a once-a-second safety net, e.g. for the
  -- auction house switching tabs without an event.
  local elapsed = 0
  local ticker = CreateFrame("Frame", nil, A)
  ticker:SetScript("OnUpdate", function(_, dt)
    elapsed = elapsed + dt
    if elapsed < 1 then return end
    elapsed = 0
    MA.redraw()
  end)
  -- switching between Buy, Sell and Auctions redraws at once
  for _, name in ipairs({ "BuyTab", "SellTab", "AuctionsTab" }) do
    local tab = rawget(A, name)
    if type(tab) == "table" and tab.HookScript then pcall(tab.HookScript, tab, "OnClick", function() MA.redraw() end) end
  end
  if type(A.SetDisplayMode) == "function" and hooksecurefunc then pcall(hooksecurefunc, A, "SetDisplayMode", function() MA.redraw() end) end
end

-- One redraw, timed for /margin perf, errors noted quietly.
function MA.redraw()
  local ok, err = pcall(function()
    if ns.MarginUI then ns.MarginUI.timed("auction house panel", MA.refresh) else MA.refresh() end
  end)
  if not ok then MA.lastError = err if ns.MarginErrors then pcall(ns.MarginErrors.note, err) end end
  -- the quick buy and post windows, and your auctions; a failure is kept (it used to vanish, 8 Dec)
  for _, w in ipairs({ ns.MarginBuyQueue, ns.MarginSellQueue, ns.MarginUndercut }) do
    if w and w.refresh then
      local ok2, err2 = pcall(w.refresh)
      if not ok2 then MA.lastError = err2 if ns.MarginErrors then pcall(ns.MarginErrors.note, err2) end end
    end
  end
end

-- For the auction house's own events, which come several at a time (a purchase sends four or five): one redraw a
-- tenth of a second later for all of them, not one each (that was the hitch while buying, 12/21). The Buy tab draws its
-- own answers at once (BQ.answered).
local soon
function MA.redrawSoon()
  if soon then return end
  if not (C_Timer and C_Timer.After) then MA.redraw() return end
  soon = true
  C_Timer.After(0.1, function() soon = nil MA.redraw() end)
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("ADDON_LOADED")
pcall(ev.RegisterEvent, ev, "AUCTION_HOUSE_SHOW")
ev:SetScript("OnEvent", function(_, event, name)
  if ns.MarginUI.on and not ns.MarginUI.on("ah") then return end   -- Settings > Features (1.9)
  if event == "ADDON_LOADED" and name ~= "Blizzard_AuctionHouseUI" then return end
  local ok, err = pcall(hookAuctionUI)
  if not ok then MA.lastError = err if ns.MarginErrors then pcall(ns.MarginErrors.note, err) end end
  MA.redraw()   -- (all of it: the panel makes way for your auctions, which have to come in the same moment)
end)
if ns.MarginHouse and ns.MarginHouse.onDetect then ns.MarginHouse.onDetect(function() MA.redraw() end) end

-- /margin ah on|off
function MA.command(rest)
  local d = gdb()
  if not d then return end
  local a = ((rest or ""):match("^(%S*)") or ""):lower()
  if a == "scan" then if ns.MarginScan then ns.MarginScan.start() end return end
  if a == "debug" then
    local MH = ns.MarginHouse or {}
    local n = 0
    for _, text in pairs((ns.MarginPrices and ns.MarginPrices.ids) or {}) do for _ in tostring(text):gmatch("%d+") do n = n + 1 end end
    local say = function(t) DEFAULT_CHAT_FRAME:AddMessage(GOLDC .. "Margin Tools|r: " .. t) end
    say(string.format("auction window %s (shown %s), hooked %s, strip %s (shown %s), mode %s",
      tostring(AuctionHouseFrame ~= nil), tostring(AuctionHouseFrame and AuctionHouseFrame:IsShown()), tostring(hooked),
      tostring(strip ~= nil), tostring(strip and strip:IsShown()), tostring(mode)))
    say(string.format("house %s, recognised %s (%s), fingerprints %d, auction IDs seen %s, server %s",
      tostring(d.house), tostring(MH.detected), tostring(MH.how), n, tostring(MH.seen), tostring(MH.houseForMe and MH.houseForMe())))
    local fp = ns.MarginPrices and ns.MarginPrices.ids and ns.MarginPrices.ids[d.house or ""]
    say("IDs seen here: " .. table.concat(MH.lastIds or {}, ", ") .. " · in the price file for this house: " ..
      tostring(fp and fp:sub(1, 30)) .. "...")
    say(string.format("list rows checked %d, with a normal price %d, preview %s", MA.rows, MA.rowsPriced, tostring(MA.preview)))
    if MA.lastError then say("last error: " .. tostring(MA.lastError)) end
    -- the tabs and where each part is (8 Dec)
    local function at(f)
      if not f then return "none" end
      local n = function(v) return v and math.floor(v + 0.5) or "?" end
      return string.format("shown=%s L=%s T=%s w=%s %s/%s a=%s", tostring(f:IsShown()), n(f:GetLeft()), n(f:GetTop()),
        n(f:GetWidth()), tostring(f:GetFrameStrata()), tostring(f:GetFrameLevel()), tostring(f.GetAlpha and f:GetAlpha()))
    end
    say(string.format("tab %s (picked %s), tabbed %s, sell ready %s, buy ready %s, closed this visit %s, on %s",
      tostring(MA.tab()), tostring(picked), tostring(MA.tabbed()), tostring(sellReady()), tostring(buyReady()),
      tostring(MA.closedVisit), tostring(on())))
    say("AH: " .. at(AuctionHouseFrame) .. " · panel: " .. at(strip))
    say("sell: " .. at(_G.MarginToolsSellQueue) .. " · buy: " .. at(_G.MarginToolsBuyQueue) .. " · auctions: " .. at(_G.MarginToolsAuctionsList))
    return
  end
  if a == "timer" and rest:lower():find("copy", 1, true) then if ns.MarginReport and ns.MarginReport.openTimes then ns.MarginReport.openTimes() end return end
  if a == "timer" then if ns.MarginHouse and ns.MarginHouse.timerCommand then ns.MarginHouse.timerCommand() end return end
  if a == "preview" then   -- tag every listing at or under normal, to see how deal tags look (until /reload)
    MA.preview = not MA.preview
    DEFAULT_CHAT_FRAME:AddMessage(GOLDC .. "Margin Tools|r: deal tag preview " .. (MA.preview and "ON: anything up to 50% over its normal price is tagged, just to show where tags go. Search something to see it." or "OFF.") )
    return
  end
  if a == "on" then d.ahHelp = nil elseif a == "off" then d.ahHelp = false end
  DEFAULT_CHAT_FRAME:AddMessage(GOLDC .. "Margin Tools|r: auction house helpers (your house, deal tags, pricing help) are " ..
    (d.ahHelp == false and "OFF" or "ON") .. ". /margin ah on|off")
  pcall(MA.refresh)
end
