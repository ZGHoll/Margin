-- Margin Tools 2.0: things on your shopping list that a vendor sells (Zach's mockup, 12/22/2026).
--  * MV.from(id): the vendor's price each for something vendors always stock, when the auction house isn't usually
--    cheaper. The Shopping list page shows those in their own part, "From a vendor".
--  * At a vendor who sells some of it: a slim bar under the vendor's window, "Your list: 3 items here, 34s 30c" and
--    Buy all. One click buys everything on your list this vendor has. Nothing is bought without that click.
--  * "Offer to buy at vendors" (Shopping list page, or Settings) turns the bar off; the auction house's Buy button then
--    takes those items too.
--  * What's in your bags and brings no more anywhere else gets a line of its own there (12/29/2026): "5 things to sell,
--    3g 97s" and Sell. At most 12 stacks a click, so all of it can still be bought back. Its own switch, vendorSell.
-- What vendors stock comes with the price file (MarginPrices.stock): a purchase price alone doesn't say it's sold
-- (Silverleaf has one). What you see at vendors is remembered as well (gold.vendorSeen, kept on this PC).
local ns = select(2, ...)   -- Margin Tools' own table: what the files share, so none of it is global
ns.MarginVendor = ns.MarginVendor or {}
local MV = ns.MarginVendor

local W, H, PAD, WAIT, MAX_CALLS = 330, 34, 10, 6, 40
local GREYC, TEXTC = "|cff9ba2b8", "|cffebe8df"
ns.MarginUI.onTheme(function(S) GREYC = S.grey TEXTC = S.text end)
local function gdb() return ns.MarginGold and ns.MarginGold.db and ns.MarginGold.db() end
local function now() return GetTime and GetTime() or 0 end
local function coins(c) return ns.MarginGold and ns.MarginGold.coins and ns.MarginGold.coins(c, true) or tostring(c) end

function MV.on()
  local d = gdb()
  return not (d and d.vendorBuy == false) and not (ns.MarginUI.on and not ns.MarginUI.on("ah"))
end
function MV.set(on)
  local d = gdb()
  if not d then return end
  if on then d.vendorBuy = nil else d.vendorBuy = false end
  MV.refresh()
  if ns.MarginAuction and ns.MarginAuction.redrawSoon then ns.MarginAuction.redrawSoon() end
end

function MV.sells()
  local d = gdb()
  return not (d and d.vendorSell == false) and not (ns.MarginUI.on and not ns.MarginUI.on("ah"))
end
function MV.setSells(on)
  local d = gdb()
  if not d then return end
  if on then d.vendorSell = nil else d.vendorSell = false end
  MV.refresh()
end

-- ---------------------------------------------------------------- what vendors sell
local stock, stockFrom
local function stocked(id)
  local s = ns.MarginPrices and ns.MarginPrices.stock or ""
  if stockFrom ~= s then
    stock, stockFrom = {}, s
    for i, c in tostring(s):gmatch("(%d+):(%d+)") do stock[tonumber(i)] = tonumber(c) end
  end
  return stock[id]
end
MV.stocked = stocked
-- Each, in copper, or nil: no vendor is known to sell it, or it's usually cheaper at the auction house.
function MV.from(id)
  local d = gdb()
  local each = d and type(d.vendorSeen) == "table" and d.vendorSeen[id] or stocked(id)
  if not each then return nil end
  local ah = ns.MarginAuction and ns.MarginAuction.normal and ns.MarginAuction.normal(id)
  if ah and ah > 0 and ah < each then return nil end
  return each
end
-- Left to the vendor: the auction house's Buy button passes over it.
function MV.handles(id) return MV.on() and MV.from(id) ~= nil end

-- ---------------------------------------------------------------- at a vendor
local open = false
local sold                    -- { at, n, total, left }: a click's sales, until your bags have changed
local soldNote
local sent                    -- { at, want = { [id] = bag count to wait for }, cost, n }: bought, not in the bags yet
local note
local function info(i)        -- id, copper for one bundle, how many in a bundle, how many left (-1: always), other currency
  local id = GetMerchantItemID and GetMerchantItemID(i)
  if not id then return nil end
  if C_MerchantFrame and C_MerchantFrame.GetItemInfo then
    local x = C_MerchantFrame.GetItemInfo(i)
    if type(x) == "table" then return id, x.price or 0, math.max(1, x.stackCount or 1), x.numAvailable or -1, x.hasExtendedCost and true or false end
    return nil
  end
  if not GetMerchantItemInfo then return nil end
  local _, _, price, qty, avail, _, _, extended = GetMerchantItemInfo(i)
  return id, price or 0, math.max(1, qty or 1), avail or -1, extended and true or false
end
local function each(fn)
  for i = 1, (GetMerchantNumItems and GetMerchantNumItems() or 0) do
    local id, price, bundle, avail, extended = info(i)
    if id and price > 0 and not extended then fn(i, id, price, bundle, avail) end
  end
end
-- What this vendor has of your list: { i, id, bundles, bundle, n, cost } each, and the total.
function MV.offers()
  local out, total, seen = {}, 0, {}
  local MS = ns.MarginShop
  if not (open and MS and MS.list and MS.list()) then return out, 0 end
  each(function(i, id, price, bundle, avail)
    if seen[id] then return end
    local need = MS.missing(id)
    if need <= 0 then return end
    local ah = ns.MarginAuction and ns.MarginAuction.normal and ns.MarginAuction.normal(id)
    if ah and ah > 0 and ah < price / bundle then return end   -- (usually cheaper at the auction house)
    local bundles = math.ceil(need / bundle)
    if avail >= 0 then bundles = math.min(bundles, avail) end
    if bundles <= 0 then return end
    seen[id] = true
    local cost = bundles * price
    total = total + cost
    out[#out + 1] = { i = i, id = id, bundles = bundles, bundle = bundle, n = bundles * bundle, cost = cost }
  end)
  return out, total
end
local function learn()
  local d = gdb()
  if not d then return end
  each(function(_, id, price, bundle, avail)
    if avail >= 0 or stocked(id) then return end
    local class = C_Item and C_Item.GetItemInfoInstant and select(6, C_Item.GetItemInfoInstant(id))
    if class ~= 0 and class ~= 5 and class ~= 7 then return end   -- consumables, reagents, trade goods
    d.vendorSeen = type(d.vendorSeen) == "table" and d.vendorSeen or {}
    d.vendorSeen[id] = math.max(1, math.floor(price / bundle + 0.5))
  end)
end

local function arrived()
  for id, want in pairs(sent.want) do if ns.MarginShop.have(id) < want then return false end end
  return true
end
-- One click: everything on the list from this vendor. A second click does nothing until it's in your bags (or it
-- clearly isn't coming), so a double-click can't buy it twice.
function MV.buy()
  if sent or not (open and MV.on() and BuyMerchantItem) then return false end
  local list, total = MV.offers()
  if #list == 0 or total > (GetMoney and GetMoney() or 0) then MV.refresh() return false end
  sent = { at = now(), want = {}, cost = 0, n = 0 }
  local mine, calls = sent, 0
  for _, x in ipairs(list) do
    local got = 0
    if x.bundle == 1 then
      local most = math.max(1, GetMerchantItemMaxStack and GetMerchantItemMaxStack(x.i) or 1)
      while got < x.n and calls < MAX_CALLS do
        local q = math.min(most, x.n - got)
        BuyMerchantItem(x.i, q)
        got, calls = got + q, calls + 1
      end
    else   -- sold several at a time: one bundle a call (what a number means there has changed between clients)
      while got < x.n and calls < MAX_CALLS do
        BuyMerchantItem(x.i)
        got, calls = got + x.bundle, calls + 1
      end
    end
    if got > 0 then
      sent.want[x.id] = ns.MarginShop.have(x.id) + got
      sent.cost, sent.n = sent.cost + x.cost * got / x.n, sent.n + got
    end
  end
  note = nil
  MV.refresh()
  if C_Timer and C_Timer.After then
    C_Timer.After(WAIT + 0.1, function() if sent == mine and now() - mine.at >= WAIT then sent = nil MV.refresh() end end)
  end
  return true
end

-- What a click sells: MarginBags has the rules (gray, or known to bring less at the auction house; never soulbound, never
-- what you use yourself or always keep).
function MV.toSell()
  if not (open and MV.sells() and ns.MarginBags and ns.MarginBags.toVendor) then return {}, 0 end
  return ns.MarginBags.toVendor()
end
function MV.sell()
  if sold or not (open and MV.sells()) then return false end
  local list, total = MV.toSell()
  local use = C_Container and C_Container.UseContainerItem
  if #list == 0 or not use then MV.refresh() return false end
  sold = { at = now(), n = #list, total = total }
  local mine = sold
  for _, x in ipairs(list) do use(x.bag, x.slot) end
  soldNote = nil
  MV.refresh()
  local function finish()
    if sold ~= mine then return end
    sold = nil
    local left = 0   -- (a vendor who takes nothing, or a slot the game refused: don't claim it)
    for _, x in ipairs(list) do
      local i = C_Container.GetContainerItemInfo(x.bag, x.slot)
      if type(i) == "table" and i.itemID == x.id and (i.stackCount or 1) == x.n then left = left + 1 total = total - x.value end
    end
    if left < #list then soldNote = "Sold " .. (#list - left) .. (#list - left == 1 and " thing for " or " things for ") .. coins(total) end
    MV.refresh()
  end
  if C_Timer and C_Timer.After then C_Timer.After(1, finish) else finish() end
  return true
end

-- ---------------------------------------------------------------- the bar
local bar
local function build()
  if bar then return bar end
  local b = CreateFrame("Frame", "MarginToolsVendorBar", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
  b:SetSize(W, H)
  b:SetFrameStrata("HIGH")
  b:SetClampedToScreen(true)
  if b.SetBackdrop then
    b:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
    b:SetBackdropColor(ns.MarginUI.rgb("navy", 1))
    b:SetBackdropBorderColor(ns.MarginUI.rgb("line", 1))
  end
  ns.MarginUI.round(b, 6)
  b:EnableMouse(true)
  b.btn = ns.MarginAuction.goldButton(b, "Buy all", function() MV.buy() end, nil, true)
  b.btn:SetPoint("RIGHT", b, "TOPRIGHT", -PAD, -H / 2)
  b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  if ns.MARGIN_TEXT_FONT then b.text:SetFont(ns.MARGIN_TEXT_FONT, 12, "") end
  b.text:SetJustifyH("LEFT")
  b.text:SetWordWrap(false)
  b.text:SetPoint("LEFT", b, "TOPLEFT", PAD, -H / 2)
  b.text:SetPoint("RIGHT", b.btn, "LEFT", -8, 0)
  b.sell = ns.MarginAuction.goldButton(b, "Sell", function() MV.sell() end, nil, true)
  b.sellText = b:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  if ns.MARGIN_TEXT_FONT then b.sellText:SetFont(ns.MARGIN_TEXT_FONT, 12, "") end
  b.sellText:SetJustifyH("LEFT")
  b.sellText:SetWordWrap(false)
  b:SetScript("OnEnter", function(self)
    if not GameTooltip then return end
    local list, sell = MV.offers(), MV.toSell()
    if #list + #sell == 0 then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    if #list > 0 then GameTooltip:AddLine("For your shopping list") end
    for _, x in ipairs(list) do GameTooltip:AddDoubleLine(x.n .. " " .. ns.MarginShop.name(x.id), coins(x.cost), 1, 1, 1, 1, 1, 1) end
    if #sell > 0 then GameTooltip:AddLine("To sell here") end
    for _, x in ipairs(sell) do GameTooltip:AddDoubleLine((x.n > 1 and x.n .. " " or "") .. ns.MarginShop.name(x.id), coins(x.value), 1, 1, 1, 1, 1, 1) end
    if #sell > 0 then
      local r, g, bl = ns.MarginUI.rgb("grey")
      GameTooltip:AddLine("You can still buy it back here. To keep something for good: Your bags, right-click it.", r, g, bl, true)
    end
    GameTooltip:Show()
  end)
  b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
  b:Hide()
  bar = b
  return b
end
local function place(b)
  local f = rawget(_G, "MerchantFrame")
  b:ClearAllPoints()
  if type(f) == "table" and f.IsVisible and f:IsVisible() then   -- under it, clear of its Merchant / Buyback tabs
    local tab = rawget(_G, "MerchantFrameTab1")
    b:SetPoint("TOPLEFT", f, "BOTTOMLEFT", 0, type(tab) == "table" and tab.IsVisible and tab:IsVisible() and -32 or -4)
  else b:SetPoint("TOP", UIParent, "TOP", 0, -120) end
end
function MV.refresh()
  if not (open and (MV.on() or MV.sells())) then if bar then bar:Hide() end return end
  if sent and arrived() then
    note = "Bought " .. sent.n .. (sent.n == 1 and " item for " or " items for ") .. coins(sent.cost)
    sent = nil
  end
  local list, total = {}, 0
  if MV.on() then list, total = MV.offers() end
  local sell, worth = {}, 0
  if not sold then sell, worth = MV.toSell() end
  local buying, selling = #list > 0 or note ~= nil or sent ~= nil, #sell > 0 or sold ~= nil or soldNote ~= nil
  if not (buying or selling) then if bar then bar:Hide() end return end
  local b = build()
  local money = GetMoney and GetMoney() or 0
  local line
  if sent then line = "Buying..."
  elseif #list == 0 then line = note or ""
  elseif total > money then line = "Your list: " .. coins(total) .. " here, more than you have"
  elseif #list == 1 then line = "Your list: " .. list[1].n .. " " .. ns.MarginShop.name(list[1].id) .. ", " .. coins(total)
  else line = "Your list: " .. #list .. " items here, " .. coins(total) end
  ns.MarginUI.setText(b.text, TEXTC .. line .. "|r")
  b.btn:SetShown(not sent and #list > 0 and total <= money)
  b.btn:SetLabel(#list == 1 and "Buy" or "Buy all")
  b.text:SetShown(buying)
  if rawget(b, "both") ~= (buying and selling) or rawget(b, "sells") ~= selling then   -- (a line each, the list's on top)
    b.both, b.sells = buying and selling, selling
    b:SetHeight(b.both and 2 * H - 6 or H)
    local y = b.both and -H - H / 2 + 6 or -H / 2
    b.sell:ClearAllPoints()
    b.sell:SetPoint("RIGHT", b, "TOPRIGHT", -PAD, y)
    b.sellText:ClearAllPoints()
    b.sellText:SetPoint("LEFT", b, "TOPLEFT", PAD, y)
    b.sellText:SetPoint("RIGHT", b.sell, "LEFT", -8, 0)
  end
  b.sellText:SetShown(selling)
  b.sell:SetShown(#sell > 0)
  ns.MarginUI.setText(b.sellText, not selling and "" or TEXTC .. (sold and "Selling..." or #sell > 0 and (#sell == 1 and ns.MarginShop.name(sell[1].id) or #sell .. " things to sell") ..
    ", " .. coins(worth) or soldNote or "") .. "|r")
  if not b:IsShown() then place(b) end
  b:Show()
end

local ev, pending = CreateFrame("Frame"), false
local function soon()   -- bag and vendor events come in bursts: one redraw after them
  if pending then return end
  pending = true
  local function go() pending = false ns.MarginUI.timed("vendor bar", MV.refresh) end
  if C_Timer and C_Timer.After then C_Timer.After(0.15, go) else go() end
end
-- (Settings > Features, Auction house off: nothing is read or remembered, only whether a vendor is open)
local function off() return ns.MarginUI.on and not ns.MarginUI.on("ah") end
ev:SetScript("OnEvent", function(_, event)
  if event == "MERCHANT_SHOW" then
    open, sent, note, sold, soldNote = true, nil, nil, nil, nil
    if off() then return end
    learn()
    soon()
  elseif event == "MERCHANT_CLOSED" then
    open, sent, note, sold, soldNote = false, nil, nil, nil, nil
    if bar then bar:Hide() end
  elseif open and not off() then
    if event == "MERCHANT_UPDATE" then learn() end
    soon()
  end
end)
for _, e in ipairs({ "MERCHANT_SHOW", "MERCHANT_CLOSED", "MERCHANT_UPDATE", "BAG_UPDATE_DELAYED" }) do ev:RegisterEvent(e) end
if ns.MarginUI.onFeature then ns.MarginUI.onFeature(function(key)
  if key ~= "ah" then return end
  if open and not off() then learn() end   -- turned on with a vendor open
  MV.refresh()
end) end
