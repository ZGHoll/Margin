-- Margin Tools: the Your bags page (Zach's pick, 12/29/2026: "Your bags, one answer each"). Everything you carry sorted by
-- where it brings the most (MarginBags.answers does the sorting): Sell, Disenchant, Vendor, Keep.
--  * Show the list: at the auction house it opens Sell; anywhere else, what each would go for.
--  * Open the queue: the Disenchant window. Vendor has no button here: at a vendor the slim bar sells it (MarginVendor).
--  * Click an icon: its price page. Right-click: always keep it (the same list as Never on Sell); again: let it go.
local ns = select(2, ...)   -- Margin Tools' own table: what the files share, so none of it is global
local HB, IT, MB = ns.MarginHub, ns.MarginItems, ns.MarginBags
local PW, PH, GAP, S, coins, text = HB.PW, HB.PH, HB.GAP, HB.S, HB.coins, HB.text
local EMPTY = 56   -- how high a group is with nothing in it
local ICON, STEP, LEFT, RIGHT = 30, 34, 138, 122   -- an icon, from one to the next, where they start, what's kept for the total
local function grey(t) return S("grey") .. t .. "|r" end
local function plural(n, one, many) return n .. " " .. (n == 1 and one or many) end
local function set(f, t) ns.MarginUI.setText(f, t) end
local function atHouse() return AuctionHouseFrame ~= nil and AuctionHouseFrame:IsShown() == true end
local function openItem(id) HB.pages.item.tab = "market" HB.open("item", id) end
local function icon(id) return IT.iconFor(id) or "Interface\\Icons\\INV_Misc_QuestionMark" end
local function quality(id)
  local base = ns.MarginVersions.base(id)
  return C_Item and C_Item.GetItemQualityByID and C_Item.GetItemQualityByID(base) or 1
end

local GROUPS = {
  { "sell", "Sell", "worth the most at the auction house", "Show the list" },
  { "de", "Disenchant", "dust is worth more", "Open the queue" },
  { "vendor", "Vendor", "nobody pays more for it" },
  { "keep", "Keep", "you need it yourself" },
}
local WHY = { list = "It's on your shopping list.", raid = "It's on your raid list.", always = "You always keep it. Right-click to let it go." }

local function showList()
  if atHouse() and ns.MarginAuction and ns.MarginAuction.pickTab then ns.MarginAuction.pickTab("sell")
  else HB.go("bagsell") end
end
HB.showSell = showList   -- (Next up on Home has the same button)
local function press(key)
  if key == "sell" then showList() elseif key == "de" and ns.MarginDEQueue then ns.MarginDEQueue.open() end
end

local function card(self)
  local e = rawget(self, "entry")
  local rows = {}
  if e.group == "sell" then
    local own = ns.MarginAuction.ownPrice and ns.MarginAuction.ownPrice(e.id)
    if own then rows[1] = { "Your price", coins(own) .. (e.count > 1 and grey(" each") or "") } end
    if e.count > 1 then rows[#rows + 1] = { "One brings", coins(math.floor(e.value / e.count)) } end
    rows[#rows + 1] = { e.count > 1 and "All " .. e.count .. ", after the cut" or "After the cut", coins(e.value) }
  elseif e.group == "de" then rows[1] = { "Disenchants for", coins(e.value) }
  elseif e.group == "vendor" then rows[1] = { "A vendor pays", coins(e.value) }
  else IT.cardPrices(rows, e.id) end
  return { id = e.id, bag = e.slots[1][1], slot = e.slots[1][2], rows = rows,
    note = e.group == "keep" and WHY[e.why] or "Click: its prices. Right-click: always keep it." }
end

local function slot(b)
  local s = CreateFrame("Button", nil, b)
  s:SetSize(ICON, ICON)
  s.edge = s:CreateTexture(nil, "BACKGROUND")
  s.edge:SetAllPoints()
  s.pic = s:CreateTexture(nil, "ARTWORK")
  s.pic:SetPoint("TOPLEFT", 1.5, -1.5)
  s.pic:SetPoint("BOTTOMRIGHT", -1.5, 1.5)
  s.pic:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  s.hot = s:CreateTexture(nil, "OVERLAY")
  s.hot:SetAllPoints(s.pic)
  s.hot:SetColorTexture(1, 1, 1, 0.14)
  s.hot:Hide()
  s.n = s:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  if ns.MARGIN_TEXT_FONT then s.n:SetFont(ns.MARGIN_TEXT_FONT, 11, "OUTLINE") end
  s.n:SetPoint("BOTTOMRIGHT", -2, 2)
  s.entry = false
  s:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  s:SetScript("OnEnter", function(self) if self.entry then self.hot:Show() IT.card(self, card, HB.window()) end end)
  s:SetScript("OnLeave", function(self) self.hot:Hide() IT.cardHide(self) end)
  s:SetScript("OnHide", function(self) self.hot:Hide() end)
  s:SetScript("OnClick", function(self, button)
    local e = self.entry
    if not e then return end
    if button == "RightButton" then
      MB.keep(e.id, not MB.keeps(e.id))
      IT.cardHide(self)
      HB.refresh()
    else openItem(e.id) end
  end)
  return s
end

local function draw(b, list, group)
  local room = b.cols * b.lines
  local n = math.min(#list, room)
  for i = 1, n do
    local s = b.slots[i]
    if not s then
      s = slot(b)
      s:SetPoint("TOPLEFT", LEFT + ((i - 1) % b.cols) * STEP, -11 - math.floor((i - 1) / b.cols) * STEP)
      b.slots[i] = s
    end
    local e = list[i]
    e.group = group
    s.entry = e
    s.pic:SetTexture(icon(e.id))
    local q = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality(e.id)]
    if q and quality(e.id) >= 2 then s.edge:SetColorTexture(q.r, q.g, q.b, 0.9) else s.edge:SetColorTexture(ns.MarginUI.rgb("line", 1)) end
    set(s.n, e.count > 1 and tostring(e.count) or "")
    s:SetAlpha(1)
    s:Show()
  end
  for i = n + 1, #b.slots do b.slots[i].entry = false b.slots[i]:Hide() end
  set(b.more, #list > room and grey("and " .. (#list - room) .. " more") or "")
end

HB.add("trade", { key = "bags", tab = "trade", pick = true, label = "Your bags", feature = "ah", build = function(p)
  p.h = HB.head(p, p.top)
  p.g = {}
  for i, g in ipairs(GROUPS) do
    local b = HB.panel(p, 0, 0, PW, 90)
    b.key, b.slots = g[1], {}
    b.name = text(b, 15, "white")
    b.name:SetPoint("TOPLEFT", 13, -11)
    b.name:SetText(g[2])
    b.sub = text(b, 11, "grey")
    b.sub:SetWidth(LEFT - 24)
    b.sub:SetWordWrap(true)
    b.sub:SetPoint("TOPLEFT", 13, -31)
    b.sum = text(b, 14, "white", "RIGHT")
    b.sum:SetPoint("TOPRIGHT", -13, -12)
    b.more = text(b, 11, "grey", "RIGHT")
    b.more:SetPoint("TOPRIGHT", -13, -32)
    b.cols = math.floor((PW - LEFT - RIGHT + STEP - ICON) / STEP)
    if g[4] then
      b.go = HB.link(b, g[4], function() press(g[1]) end)
      b.go:SetPoint("BOTTOMRIGHT", -13, 10)
    else
      b.hint = text(b, 11, "grey", "RIGHT")
      b.hint:SetPoint("BOTTOMRIGHT", -13, 11)
    end
    p.g[i] = b
  end
end, refresh = function(p, _, fresh)
  local A = MB.answers()
  local de = ns.MarginUI.on("de") and ns.MarginDEQueue and ns.MarginDEQueue.knowsDE and ns.MarginDEQueue.knowsDE()
  p.h.set("Your bags", A.stacks == 0 and "Nothing to sort" or plural(A.stacks, "stack", "stacks") .. " sorted" .. (A.unsure > 0 and ", " .. A.unsure .. " left alone (no price, or yours to use)" or ""),
    A.total > 0 and coins(A.total) or "", A.total > 0 and "if you do all of it" or "")
  local y, room = p.top + 56, PH - p.top - 56
  local count, full = 0, 0   -- (a group with nothing in it is only a line: the others get its room)
  for _, g in ipairs(GROUPS) do
    if g[1] ~= "de" or de then count = count + 1 if #A[g[1]] > 0 then full = full + 1 end end
  end
  local tall = full > 0 and math.min(150, math.floor((room - (count - 1) * GAP - (count - full) * EMPTY) / full)) or EMPTY
  for i, g in ipairs(GROUPS) do
    local b, list = p.g[i], A[g[1]]
    b:SetShown(g[1] ~= "de" or de == true)
    if b:IsShown() then
      local h = #list > 0 and tall or EMPTY
      b:ClearAllPoints()
      b:SetPoint("TOPLEFT", 0, -y)
      b:SetHeight(h)
      b.h, b.lines = h, math.max(1, math.floor((h - 18) / STEP))
      y = y + h + GAP
      draw(b, list, g[1])
      local any = #list > 0
      set(b.sub, any and g[3] or g[1] == "keep" and "right-click anything to keep it" or "nothing right now")
      set(b.sum, list.total > 0 and coins(list.total) or "")
      if rawget(b, "go") then b.go:SetShown(any) end
      if g[1] == "vendor" then set(b.hint, any and (ns.MarginVendor and ns.MarginVendor.sells() and "at any vendor, one click" or "") or "")
      elseif g[1] == "keep" then
        local t = {}
        if list.list > 0 then t[1] = list.list .. " for your list" end
        if list.raid > 0 then t[#t + 1] = list.raid .. " for a raid" end
        set(b.sum, "")
        set(b.hint, table.concat(t, " \194\183 "))
      end
    end
  end
end })

-- What each would go for, when you're not at the auction house.
HB.add("trade", { key = "bagsell", tab = "bags", hidden = true, feature = "ah", build = function(p)
  p.h = HB.head(p, p.top)
  p.box = HB.panel(p, 0, p.top + 56, PW, PH - p.top - 56 - 26, "What each would go for")
  p.L = HB.rows(p.box, { valueW = 100, midW = 130, more = p.box.note, empty = "Nothing in your bags sells for more at the auction house than at a vendor." })
  p.hint = text(p, 12, "grey")
  p.hint:SetPoint("BOTTOMLEFT", 3, 3)
  p.hint:SetText("At the auction house, Sell posts them one click each.")
end, refresh = function(p, _, fresh)
  local A = MB.answers()
  local rows = {}
  for i, e in ipairs(A.sell) do
    rows[i] = { icon = icon(e.id), item = e.id, name = IT.colored(e.id), sub = e.count > 1 and ("x" .. e.count) or nil,
      mid = e.count > 1 and (coins(math.floor(e.value / e.count)) .. grey(" each")) or "", value = coins(e.value), go = function() openItem(e.id) end }
  end
  p.h.set("To sell", plural(#A.sell, "thing", "things") .. " from your bags", A.sell.total > 0 and coins(A.sell.total) or "", A.sell.total > 0 and "after the cut" or "")
  p.L.set(rows, not fresh)
end })

-- Drawn again when your bags change, a moment after the last change.
local ev, pending = CreateFrame("Frame"), false
ev:RegisterEvent("BAG_UPDATE_DELAYED")
ev:SetScript("OnEvent", function()
  local function here() local k = HB.current() return HB.shown() and (k == "bags" or k == "bagsell" or k == "trade") end
  if pending or not here() then return end
  pending = true
  local function go() pending = false if here() then HB.refresh() end end
  if C_Timer and C_Timer.After then C_Timer.After(0.2, go) else go() end
end)
