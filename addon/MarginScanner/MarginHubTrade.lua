-- Margin Tools: Buy & sell, side by side (Zach, 01/01/2027: "condense our menus ... Less to click through"). What's left to buy, what
-- your bags are worth and what you have up, three columns; a column's name opens all of it. The gold that's in your mail is on top.
-- Nothing buys, posts or cancels from here: at the auction house the buttons open Margin's Buy, Sell and Auctions beside it.
local ns = select(2, ...)   -- Margin Tools' own table: what the files share, so none of it is global
local HB, IT = ns.MarginHub, ns.MarginItems
local S, coins, text = HB.S, HB.coins, HB.text
local PW, PH, GAP = HB.PW, HB.PH, HB.GAP
local set = ns.MarginUI.setText
local RED = "|cffff7b7b"
local function grey(t) return S("grey") .. t .. "|r" end
local function plural(n, one, many) return n .. " " .. (n == 1 and one or many) end
local function atHouse() return AuctionHouseFrame ~= nil and AuctionHouseFrame:IsShown() == true end
local function openItem(id) HB.pages.item.tab = "trade" HB.open("item", id) end
local function icon(id) return IT.iconFor(id) or "Interface\\Icons\\INV_Misc_QuestionMark" end
local function quick(tab) return function() if ns.MarginAuction and ns.MarginAuction.pickTab then ns.MarginAuction.pickTab(tab) end end end

HB.picks("trade", { { "All", "trade" }, { "Shopping list", "list" }, { "Your bags", "bags" }, { "Auctions", "auctions" }, { "Disenchant", "de" } })

-- title; the page its name opens; its button, at the auction house only
local COLUMNS = {
  { "To buy", "list", "Buy these", function() quick("buy")() end },
  { "To sell", "bags", "Post these", function() quick("sell")() end },
  { "Up now", "auctions", "Take them down", function() quick("auctions")() end },
}
local HEAD_H, GO_H = 54, 36
local function column(p, i, x, y, w, h)
  local c = COLUMNS[i]
  local b = HB.panel(p, x, y, w, h)
  b.top = CreateFrame("Button", nil, b)   -- its name and what it's worth: opens its page
  b.top:SetPoint("TOPLEFT")
  b.top:SetPoint("TOPRIGHT")
  b.top:SetHeight(HEAD_H - 4)
  b.name, b.sum = text(b.top, 15, "white"), text(b.top, 15, "white", "RIGHT")
  b.name:SetPoint("TOPLEFT", 13, -11)
  b.name:SetText(c[1])
  b.sum:SetPoint("TOPRIGHT", -13, -11)
  b.sub, b.more = text(b.top, 13, "grey"), text(b.top, 12, "grey", "RIGHT")
  b.more:SetPoint("TOPRIGHT", -13, -33)
  b.sub:SetPoint("TOPLEFT", 13, -32)
  b.sub:SetPoint("RIGHT", b.more, "LEFT", -6, 0)
  b.top:SetScript("OnEnter", function() b.name:SetTextColor(ns.MarginUI.rgb("goldHi")) end)
  b.top:SetScript("OnLeave", function() b.name:SetTextColor(1, 1, 1) end)
  b.top:SetScript("OnHide", function() b.name:SetTextColor(1, 1, 1) end)
  b.top:SetScript("OnClick", function() ns.MarginUI.click() HB.go(c[2]) end)
  HB.says(b.top, function() return HB.pageSays(c[2]) end)
  b.list = CreateFrame("Frame", nil, b)   -- (its rows: lower while the buttons are there)
  b.list.w, b.list.h = b.w, h - HEAD_H
  b.list:SetSize(b.w, h - HEAD_H)
  b.L = HB.rows(b.list, { top = 0, n = math.floor((h - HEAD_H) / HB.ROW), valueW = 58, whole = "sub", more = b.more })
  b.go = HB.button(b, c[3], c[4], i == 1)
  b.go:SetPoint("TOPLEFT", 13, -HEAD_H + 2)
  b.low = nil
  function b.buttons(any, mine)   -- any: one of the three has a button now (the lists stay level), mine: this one
    b.go:SetShown(mine)
    if b.low == any then return end
    b.low = any
    b.list:SetPoint("TOPLEFT", 0, -HEAD_H - (any and GO_H or 0))
    b.L.show(math.floor((h - HEAD_H - (any and GO_H or 0)) / HB.ROW))
  end
  return b
end

local function toBuy()   -- rows, what they cost in all
  local MS = ns.MarginShop
  local l, rows, cost = MS.list(), {}, 0
  for _, e in ipairs(l and l.buy or {}) do
    local id, short = e[1], e[2] - MS.owned(e[1])
    if short > 0 then
      local one = ns.MarginVendor and ns.MarginVendor.from(id) or ns.MarginAuction.normal and ns.MarginAuction.normal(id)
      cost = cost + (one or 0) * short
      rows[#rows + 1] = { icon = icon(id), item = id, name = IT.colored(id), sub = "x" .. short, value = one and coins(one * short) or grey(IT.own(id) and "can't be traded" or "no price"), go = function() openItem(id) end }
    end
  end
  return rows, cost
end
local function upNow(s)   -- undercut ones first, then the rest by price; what they ask for in all
  local list, rows, sum = {}, {}, 0
  for i, e in ipairs(s and type(s.list) == "table" and s.list or {}) do list[i] = { e = e, at = i, under = e[4] == 1 } end
  table.sort(list, function(a, b)
    if a.under ~= b.under then return a.under end
    if a.e[3] ~= b.e[3] then return (a.e[3] or 0) > (b.e[3] or 0) end
    return a.at < b.at
  end)
  for i, x in ipairs(list) do
    local id, n, each = x.e[1], x.e[2] or 1, x.e[3] or 0
    sum = sum + n * each
    rows[i] = { icon = icon(id), item = id, name = x.under and RED .. IT.name(id) .. "|r" or IT.colored(id), sub = n > 1 and "x" .. n or nil, value = coins(n * each), go = function() openItem(id) end }
  end
  return rows, sum
end

HB.add("trade", { key = "trade", first = true, label = "List and auctions", feature = "ah", build = function(p)
  p.h = HB.head(p)
  p.paste = HB.button(p, "Paste a list", function() ns.MarginShop.open() end)
  p.paste:Show()
  p.de = HB.button(p, "Disenchant", function() ns.MarginDEQueue.open() end)
  p.count = 0
  local GAP = -6   -- (each column has its own edge of 13 inside: 20 between what they say)
  local w, y = (PW - 2 * GAP) / 3, p.top + 56
  p.c = {}
  for i in ipairs(COLUMNS) do p.c[i] = column(p, i, (i - 1) * (w + GAP), y, w, PH - y) end
end, refresh = function(p, _, fresh)
  local there = atHouse()
  local s = ns.MarginUndercut and ns.MarginUndercut.snapshot and ns.MarginUndercut.snapshot()
  p.h.set("Buy & sell", there and "The buttons open Margin's Buy, Sell and Auctions beside the auction house" or "What to buy, what to post, and what's up right now", HB.onItsWay(s))
  local buy, sell, up = p.c[1], p.c[2], p.c[3]
  local rows, sum = toBuy()
  set(buy.sum, sum > 0 and coins(sum) or "")
  set(buy.sub, #rows > 0 and plural(#rows, "thing", "things") or "nothing on your list")
  buy.L.emptyText = "Add a craft's materials, or paste a list from margintools.app or Auctionator."
  buy.L.set(rows, not fresh)
  local canBuy = there and #rows > 0
  -- your bags
  local A = ns.MarginBags.answers()
  rows = {}
  for i, e in ipairs(A.sell) do
    rows[i] = { icon = icon(e.id), item = e.id, name = IT.colored(e.id), sub = e.count > 1 and "x" .. e.count or nil, value = coins(e.value), go = function() openItem(e.id) end }
  end
  set(sell.sum, A.sell.total > 0 and coins(A.sell.total) or "")
  set(sell.sub, #rows > 0 and plural(#rows, "thing", "things") .. " in your bags" or "your bags")
  sell.L.emptyText = "Nothing in your bags sells for more at the auction house than at a vendor."
  sell.L.set(rows, not fresh)
  local de = ns.MarginUI.on("de") and ns.MarginDEQueue and ns.MarginDEQueue.knowsDE and ns.MarginDEQueue.knowsDE() and #A.de or 0
  if de > 0 and p.count ~= de then p.count = de p.de:SetLabel("Disenchant " .. de) ns.MarginUI.fit(p.de, p.de.text, 34, 60) end
  p.de:SetShown(de > 0)
  p.h.acts({ p.paste, p.de })
  local canPost = there and #rows > 0
  -- your auctions
  rows, sum = upNow(s)
  local listed, under = s and s.listed or 0, s and s.under or 0
  set(up.sum, sum > 0 and coins(sum) or "")
  set(up.sub, not (s and s.at) and "your auctions" or listed == 0 and "none up" or under > 0 and RED .. under .. " undercut|r" .. grey(" of " .. listed) or listed .. " up, none undercut")
  up.L.emptyText = s and s.at and (listed == 0 and "No auctions listed." or "Each one shows after your next visit to the auction house.") or "Shows after your next visit to the auction house."
  up.L.set(rows, not fresh)
  local canCancel = there and under > 0
  local any = canBuy or canPost or canCancel
  buy.buttons(any, canBuy) sell.buttons(any, canPost) up.buttons(any, canCancel)
end })

-- The auction house opened or closed: its buttons come and go.
local ev = CreateFrame("Frame")
for _, e in ipairs({ "AUCTION_HOUSE_SHOW", "AUCTION_HOUSE_CLOSED" }) do pcall(ev.RegisterEvent, ev, e) end
ev:SetScript("OnEvent", function()
  C_Timer.After(0.1, function() if HB.shown() and HB.current() == "trade" then HB.refresh() end end)
end)
