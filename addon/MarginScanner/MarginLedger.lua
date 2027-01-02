-- Margin Tools gold ledger: what you actually made, sorted by where it came from, across your characters.
-- Kept light on purpose: it only adds each change in your gold to today's total for its source (one small row per
-- character per day, kept 30 days; after that only the day's auction house totals). Today's auction house gold is also
-- kept by item, until tomorrow (Gold > AH today). The addon never uploads any of it; the Windows app can show the auction
-- house part on margintools.app if you switch that on there (siteLine, below). Nothing pops up: one line
-- on the home screen, a small window when you click it. /margin ledger, /margin ledger off (stops it and clears it).

local ns = select(2, ...)   -- Margin Tools' own table: what the files share, so none of it is global
local LG = {}
ns.MarginLedger = LG

local GOLDC, GREYC, GREENC, REDC = "|cffd6b26a", "|cff9ba2b8", "|cff6bd978", "|cffff8a8a"
ns.MarginUI.onTheme(function(S) GOLDC = S.gold GREYC = S.grey end)   -- colour theme
local KEEP_DAYS = 30
-- Sources, in the order the window lists them.
local SOURCES = {
  { "ah", "Auction sales" }, { "loot", "Looted gold" }, { "vendor", "Vendor sales" }, { "quest", "Quests" },
  { "mail", "Mail" }, { "ahbuy", "Auction buys and fees" }, { "spent", "Vendors, repairs and training" },
  { "other", "Other" },
}
LG.SOURCES = SOURCES

local function say(t) DEFAULT_CHAT_FRAME:AddMessage(GOLDC .. "Margin Tools|r: " .. t) end
local function gdb() return ns.MarginGold and ns.MarginGold.db and ns.MarginGold.db() end
local function on() local d = gdb() return d and d.ledgerOn ~= false and (not ns.MarginUI.on or ns.MarginUI.on("ledger")) end
local function coins(c) return ns.MarginGold and ns.MarginGold.coins and ns.MarginGold.coins(math.floor(math.abs(c) + 0.5), true) or tostring(c) end
local function today() return date("%Y-%m-%d", time()) end   -- the same clock as the 7/30-day cutoffs
local function charKey()
  local name = UnitName and UnitName("player") or "?"
  local faction = UnitFactionGroup and UnitFactionGroup("player") or ""
  return name .. "-" .. faction
end

-- ---------------------------------------------------------------- tracking
-- What's open decides where a change in gold came from. A few things the game tells us just before the gold arrives
-- (looted money, a quest reward, taking an auction sale from the mail) set a "next change is from" hint.
local open = { merchant = false, ah = false, mail = false, loot = false }
local hint, hintAt = nil, 0
local lastMoney

local function setHint(src) hint, hintAt = src, (GetTime and GetTime() or 0) end
local function sourceFor(delta)
  local now = GetTime and GetTime() or 0
  if hint and now - hintAt < 5 then
    local h = hint
    hint = nil
    return h
  end
  if open.loot then return "loot" end
  if open.ah then return delta < 0 and "ahbuy" or "ah" end
  if open.merchant then return delta > 0 and "vendor" or "spent" end
  if open.mail then return delta > 0 and "mail" or "other" end
  return "other"
end

local function add(src, delta)
  local d = gdb()
  if not d or delta == 0 then return end
  d.ledger = type(d.ledger) == "table" and d.ledger or {}
  local day = d.ledger[today()] or {}
  d.ledger[today()] = day
  local row = day[charKey()] or {}
  day[charKey()] = row
  row[src] = (row[src] or 0) + delta
end

-- Drop days older than KEEP_DAYS (dates sort as text). What the auction house brought and cost stays, two numbers a day:
-- it can't be worked out again later.
local function prune()
  local d = gdb()
  if not (d and type(d.ledger) == "table") then return end
  local cutoff = date("%Y-%m-%d", time() - KEEP_DAYS * 86400)
  for day, chars in pairs(d.ledger) do
    if day < cutoff then
      local up, down = 0, 0
      for _, row in pairs(chars) do up, down = up + (row.ah or 0), down - (row.ahbuy or 0) end
      if up ~= 0 or down ~= 0 then
        d.ahDays = type(d.ahDays) == "table" and d.ahDays or {}
        d.ahDays[day] = { up, down }
      end
      d.ledger[day] = nil
    end
  end
  for day in pairs(type(d.ahItems) == "table" and d.ahItems or {}) do if day <= cutoff then d.ahItems[day] = nil end end
end

-- ---------------------------------------------------------------- today at the auction house, by item (Zach, 12/28/2026)
-- What the gold was for. Buying, posting, canceling and taking a sale from the mail each note what they're about to move
-- (whoever clicked it: the game's own windows go through the same calls); the next change of that size is it. The amounts
-- are always the gold that really moved, never what was expected, so the page adds up to the copper.
local WAIT = 15       -- seconds a note waits for its gold
local TIMES = 12      -- how many of an item's sales are kept one by one, for the tooltip
local waiting = {}    -- { kind, gold (signed, nil if the game didn't say), id, name, qty, at }
local KIND = { sale = "ah", buy = "ahbuy", fee = "ahbuy", cancel = "ahbuy", back = "ahbuy" }
local function clock() return GetTime and GetTime() or 0 end
local function note(kind, gold, id, qty, name)
  gold = tonumber(gold)
  if gold == 0 then return end   -- (nothing will move)
  waiting[#waiting + 1] = { kind = kind, gold = gold, id = tonumber(id), qty = tonumber(qty) or 1, name = name, at = clock() }
end
local function claim(delta)   -- the notes this change of gold belongs to, or nil
  local now = clock()
  for i = #waiting, 1, -1 do if now - waiting[i].at > WAIT then table.remove(waiting, i) end end
  for i, w in ipairs(waiting) do
    if w.gold == delta then return { table.remove(waiting, i) } end
  end
  -- several at once (posts right after each other): the oldest ones, as many as make up the amount
  local sum, some = 0, {}
  for i, w in ipairs(waiting) do
    if w.gold and (w.gold < 0) == (delta < 0) then
      sum = sum + w.gold
      some[#some + 1] = i
      if sum == delta then
        local out = {}
        for k = #some, 1, -1 do out[k] = table.remove(waiting, some[k]) end
        return out
      end
    end
  end
  -- one whose amount the game didn't say; at the auction house also one that came out a little different
  for pass = 1, 2 do
    for i, w in ipairs(waiting) do
      local gain = w.kind == "sale" or w.kind == "back"
      if gain == (delta > 0) and (not w.gold or pass == 2 and open.ah and not gain) then
        w.gold = delta
        return { table.remove(waiting, i) }
      end
    end
  end
end
local function dayList()
  local d = gdb()
  if not d then return nil end
  local t = d.ahToday
  if type(t) ~= "table" or t.day ~= today() or type(t.list) ~= "table" then
    t = { day = today(), list = {} }
    d.ahToday = t
  end
  return t.list
end
-- What sold and what was bought, item by item: how many and for how much, each of the last 30 days and in all. For Your
-- ledger on the website, which shows the most of each.
local MOST = 400      -- items kept for all time; past half more than that the smallest go
local function tallyItem(kind, id, qty, gold)
  local d = gdb()
  if not (d and id and (kind == "sale" or kind == "buy")) then return end
  local key, day = (kind == "sale" and "s" or "b") .. id, today()
  d.ahItems = type(d.ahItems) == "table" and d.ahItems or {}
  d.ahItems[day] = d.ahItems[day] or {}
  d.ahAll = type(d.ahAll) == "table" and d.ahAll or {}
  d.ahFrom = d.ahFrom or day
  for _, t in ipairs({ d.ahItems[day], d.ahAll }) do
    local x = t[key] or { 0, 0 }
    t[key] = x
    x[1], x[2] = x[1] + qty, x[2] + math.abs(gold)
  end
  local n = 0
  for _ in pairs(d.ahAll) do n = n + 1 end
  if n > MOST * 1.5 then
    local all = {}
    for k, x in pairs(d.ahAll) do all[#all + 1] = { k, x[2] } end
    table.sort(all, function(a, b) if a[2] ~= b[2] then return a[2] > b[2] end return a[1] < b[1] end)
    for i = MOST + 1, #all do d.ahAll[all[i][1]] = nil end
  end
end
local function keep(kind, gold, w)   -- one more sale, purchase or fee, added to its item's line
  local list = dayList()
  if not list then return end
  w = w or {}
  local x
  for _, o in ipairs(list) do if o.k == kind and o.i == w.id and o.m == w.name then x = o break end end
  if not x then
    x = { k = kind, i = w.id, m = w.name, q = 0, n = 0, g = 0, t = {} }
    list[#list + 1] = x
  end
  x.q, x.n, x.g = x.q + (w.qty or 1), x.n + 1, x.g + gold
  table.insert(x.t, 1, { time(), w.qty or 1, gold })
  x.t[TIMES + 1] = nil
  tallyItem(kind, w.id, w.qty or 1, gold)
end

local function onMoney()
  local now = GetMoney and GetMoney() or 0
  if lastMoney and on() then
    local delta = now - lastMoney
    local got = delta ~= 0 and claim(delta)
    if got then
      if delta > 0 then hint = nil end   -- (the mail's own hint was for this)
      for _, w in ipairs(got) do
        add(KIND[w.kind], w.gold)
        keep(w.kind, w.gold, w)
      end
    elseif delta ~= 0 then
      local src = sourceFor(delta)
      add(src, delta)
      if src == "ah" or src == "ahbuy" then keep(src == "ah" and "sale" or "other", delta) end
    end
    if got or open.ah then LG.redraw() end
  end
  lastMoney = now
end
LG.onMoney = onMoney
function LG.redraw()   -- the page, if it's the one you're looking at
  if ns.MarginHub and ns.MarginHub.shown and ns.MarginHub.shown() and ns.MarginHub.current() == "ahday" then pcall(ns.MarginHub.refresh) end
end

-- Taking an auction sale (or other mail gold) out of the mailbox.
local function mailHint(index)
  -- MarginMail knows Forever's auction mail (its invoice is empty until the mail's been looked at)
  local kind
  if ns.MarginMail and ns.MarginMail.kind then
    local ok, k = pcall(ns.MarginMail.kind, index)
    if ok then kind = k end
  end
  if kind == nil and GetInboxInvoiceInfo and GetInboxInvoiceInfo(index) == "seller" then kind = "sold" end
  setHint(kind == "sold" and "ah" or "mail")
  if not on() or (kind ~= "sold" and kind ~= "returned") then return end
  local gold = GetInboxHeaderInfo and tonumber((select(5, GetInboxHeaderInfo(index))))
  if kind == "returned" then   -- your bid back: someone bid more
    if gold and gold > 0 then note("back", gold, nil, 1) end
    return
  end
  local line = ns.MarginMail and ns.MarginMail.saleOf and select(2, pcall(ns.MarginMail.saleOf, index))
  local item, qty = tostring(line or ""):match("^%d+,%d+,[^,]*,([^,]+),(%d+),")
  note("sale", gold and gold > 0 and gold or nil, tonumber(item), qty, not tonumber(item) and item or nil)
end
LG.mailHint = mailHint
if hooksecurefunc then
  pcall(hooksecurefunc, "TakeInboxMoney", mailHint)
  pcall(hooksecurefunc, "AutoLootMailItem", mailHint)
  pcall(hooksecurefunc, "TakeInboxItem", mailHint)
end
-- The auction house: what you buy, post and cancel, by Margin's buttons or the game's own.
local quote   -- the last price the house gave for what you're about to buy: { an amount in all }
local AH = C_AuctionHouse
local function hook(name, fn)
  if hooksecurefunc and AH and type(AH[name]) == "function" then
    hooksecurefunc(AH, name, function(...) if on() then pcall(fn, ...) end end)
  end
end
local function ask(name, ...)   -- the game's own answer, or nil
  if not (AH and type(AH[name]) == "function") then return nil end
  local ok, v = pcall(AH[name], ...)
  return ok and v or nil
end
hook("StartCommoditiesPurchase", function() quote = nil end)
hook("ConfirmCommoditiesPurchase", function(id, qty) note("buy", quote and -quote, id, qty) quote = nil if waiting[1] then waiting[#waiting].stack = true end end)
hook("PlaceBid", function(auction, gold)
  local info = ask("GetAuctionInfoByID", auction)
  info = type(info) == "table" and info or nil
  local link = info and info.itemLink
  note("buy", gold and -gold, info and info.itemKey and info.itemKey.itemID, 1, type(link) == "string" and link:match("%[(.-)%]") or nil)
end)
local function fee(gold, again)
  gold = tonumber(gold)
  if again then   -- the game asked "are you sure?": the same auction, not one more
    for i = #waiting, 1, -1 do if waiting[i].kind == "fee" then table.remove(waiting, i) break end end
  end
  note("fee", gold and -gold, nil, 1)
end
local function itemFee(again) return function(loc, dur, qty) fee(ask("CalculateItemDeposit", loc, dur, qty), again) end end
local function stackFee(again)
  return function(loc, dur, qty)
    local ok, id = pcall(C_Item.GetItemID, loc)
    fee(ok and id and ask("CalculateCommodityDeposit", id, dur, qty) or nil, again)
  end
end
hook("PostItem", itemFee(false)) hook("ConfirmPostItem", itemFee(true))
hook("PostCommodity", stackFee(false)) hook("ConfirmPostCommodity", stackFee(true))
hook("CancelAuction", function(auction)
  local gold = tonumber(ask("GetCancelCost", auction))
  if gold and gold > 0 then note("cancel", -gold, nil, 1) end
end)

local ev = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_LOGIN", "PLAYER_MONEY", "MERCHANT_SHOW", "MERCHANT_CLOSED", "AUCTION_HOUSE_SHOW",
    "AUCTION_HOUSE_CLOSED", "MAIL_SHOW", "MAIL_CLOSED", "LOOT_OPENED", "LOOT_CLOSED", "CHAT_MSG_MONEY", "QUEST_TURNED_IN",
    "COMMODITY_PRICE_UPDATED", "COMMODITY_PURCHASE_FAILED", "PLAYER_LOGOUT" }) do
  pcall(ev.RegisterEvent, ev, e)
end
ev:SetScript("OnEvent", function(_, event, a, b)
  if event == "PLAYER_LOGIN" then lastMoney = GetMoney and GetMoney() or 0 prune() return end
  if event == "PLAYER_MONEY" then pcall(onMoney) return end
  if event == "PLAYER_LOGOUT" then LG.saveLine() return end   -- (a /reload too)
  if event == "COMMODITY_PRICE_UPDATED" then quote = tonumber(b) return end
  if event == "COMMODITY_PURCHASE_FAILED" then   -- nothing will be paid
    for i = #waiting, 1, -1 do if waiting[i].stack then table.remove(waiting, i) break end end
    return
  end
  if event == "MERCHANT_SHOW" then open.merchant = true elseif event == "MERCHANT_CLOSED" then open.merchant = false
  elseif event == "AUCTION_HOUSE_SHOW" then open.ah = true elseif event == "AUCTION_HOUSE_CLOSED" then open.ah = false
  elseif event == "MAIL_SHOW" then open.mail = true elseif event == "MAIL_CLOSED" then open.mail = false
  elseif event == "LOOT_OPENED" then open.loot = true elseif event == "LOOT_CLOSED" then open.loot = false
  elseif event == "CHAT_MSG_MONEY" then setHint("loot")
  elseif event == "QUEST_TURNED_IN" then setHint("quest") end
end)

-- ---------------------------------------------------------------- totals
-- Totals for the last n days (only: that one day, "2027-01-01"): { total, bySource = {src = copper}, byChar = {name = copper}, chars = count }
function LG.totals(days, only)
  local d = gdb()
  local out = { total = 0, bySource = {}, byChar = {}, chars = 0 }
  if not (d and type(d.ledger) == "table") then return out end
  local cutoff = date("%Y-%m-%d", time() - (days - 1) * 86400)
  local seen = {}
  for day, chars in pairs(d.ledger) do
    if only and day == only or not only and day >= cutoff then
      for who, row in pairs(chars) do
        local name = tostring(who):match("^(.-)%-") or who
        for src, c in pairs(row) do
          out.total = out.total + c
          out.bySource[src] = (out.bySource[src] or 0) + c
          out.byChar[name] = (out.byChar[name] or 0) + c
        end
        if not seen[name] then seen[name] = true out.chars = out.chars + 1 end
      end
    end
  end
  return out
end

-- Today at the auction house, all your characters: { earned, spent, sold = lines, bought = lines (the biggest first),
-- fees = other lines, sales, buys, chars }. The totals are the ledger's own; what moved today before the lines were kept
-- (the day this came out) is said as such, so they always add up.
function LG.ahToday()
  local out = { earned = 0, spent = 0, sales = 0, buys = 0, chars = 0, sold = {}, bought = {}, fees = {} }
  local d = gdb()
  if not d then return out end
  for _, row in pairs(type(d.ledger) == "table" and d.ledger[today()] or {}) do
    if row.ah or row.ahbuy then out.chars = out.chars + 1 end
    out.earned, out.spent = out.earned + (row.ah or 0), out.spent - (row.ahbuy or 0)
  end
  local up, down = out.earned, out.spent
  local t = d.ahToday
  for _, x in ipairs(type(t) == "table" and t.day == today() and t.list or {}) do
    if x.k == "sale" then
      out.sold[#out.sold + 1] = x
      out.sales, up = out.sales + x.n, up - x.g
    else
      if x.k == "buy" then out.bought[#out.bought + 1] = x out.buys = out.buys + x.n else out.fees[#out.fees + 1] = x end
      down = down + x.g
    end
  end
  local function most(a, b) if a.g ~= b.g then return math.abs(a.g) > math.abs(b.g) end return (a.i or 0) < (b.i or 0) end
  table.sort(out.sold, most) table.sort(out.bought, most) table.sort(out.fees, most)
  out.soldBefore, out.boughtBefore = up, down
  return out
end

-- ---------------------------------------------------------------- Your ledger on margintools.app (Zach, 12/28/2026)
-- One line of text in the saved file, for the Windows app: it sends it only with "Add my auction house gold to it" on.
-- Your auction house gold a day and the three items that brought and cost the most. No character names, no other gold.
--   a1;since;last day;items since;earned.spent before the days;the days, oldest first;today;7 days;30 days;all
-- Days are earned.spent in copper, items are s or b with the item, how many and copper, all numbers in base 36.
local SITE_DAYS, SITE_ITEMS = 366, 3
local DIGITS = "0123456789abcdefghijklmnopqrstuvwxyz"
local function b36(n)
  n = math.floor(math.max(0, tonumber(n) or 0) + 0.5)
  if n == 0 then return "" end
  local out = ""
  while n > 0 do
    local k = n % 36
    out, n = DIGITS:sub(k + 1, k + 1) .. out, (n - k) / 36
  end
  return out
end
local function pair36(up, down) return (up ~= 0 or down ~= 0) and b36(up) .. "." .. b36(down) or "" end
local function dayBefore(day, n)
  local y, m, dd = day:match("^(%d+)-(%d+)-(%d+)$")
  return date("%Y-%m-%d", time({ year = tonumber(y), month = tonumber(m), day = tonumber(dd), hour = 12 }) - n * 86400)
end
local function topItems(lists)
  local sum, sold, bought = {}, {}, {}
  for _, t in ipairs(lists) do
    for k, x in pairs(t) do
      local o = sum[k] or { k = k, q = 0, g = 0 }
      sum[k] = o
      o.q, o.g = o.q + x[1], o.g + x[2]
    end
  end
  for k, o in pairs(sum) do if o.g > 0 then table.insert(k:sub(1, 1) == "s" and sold or bought, o) end end
  local out = {}
  for _, l in ipairs({ sold, bought }) do
    table.sort(l, function(a, b) if a.g ~= b.g then return a.g > b.g end return a.k < b.k end)
    for i = 1, math.min(SITE_ITEMS, #l) do
      out[#out + 1] = l[i].k:sub(1, 1) .. b36(tonumber(l[i].k:sub(2))) .. "." .. b36(l[i].q) .. "." .. b36(l[i].g)
    end
  end
  return table.concat(out, ",")
end
function LG.siteLine()
  local d = gdb()
  if not d or not on() then return nil end
  local days = {}
  local function put(day, up, down)
    -- (a bid that came back can make a day's spending less than nothing: then it was earned that day)
    if down < 0 then up, down = up - down, 0 end
    if up ~= 0 or down ~= 0 then days[day] = { up, down } end
  end
  for day, x in pairs(type(d.ahDays) == "table" and d.ahDays or {}) do put(day, x[1] or 0, x[2] or 0) end
  for day, chars in pairs(type(d.ledger) == "table" and d.ledger or {}) do
    local up, down = 0, 0
    for _, row in pairs(chars) do up, down = up + (row.ah or 0), down - (row.ahbuy or 0) end
    put(day, up, down)
  end
  local last, since = today(), nil
  for day in pairs(days) do if day <= last and (not since or day < since) then since = day end end
  if not since then return nil end
  local list, first = {}, last
  for n = 0, SITE_DAYS - 1 do
    first = dayBefore(last, n)
    if first < since then break end
    local x = days[first]
    table.insert(list, 1, x and pair36(x[1], x[2]) or "")
    days[first] = nil
  end
  local up, down = 0, 0   -- older than the days sent: one sum
  for day, x in pairs(days) do if day < last then up, down = up + x[1], down + x[2] end end
  local items = type(d.ahItems) == "table" and d.ahItems or {}
  local function window(n)
    local out, from = {}, dayBefore(last, n - 1)
    for day, t in pairs(items) do if day >= from and day <= last then out[#out + 1] = t end end
    return topItems(out)
  end
  local function plain(day) return (day:gsub("-", "")) end
  return table.concat({ "a1", plain(since), plain(last), d.ahFrom and plain(d.ahFrom) or "", pair36(up, down), table.concat(list, ","),
    window(1), window(7), window(30), topItems({ type(d.ahAll) == "table" and d.ahAll or {} }) }, ";")
end
function LG.saveLine()
  if type(MarginScannerDB) ~= "table" then return end
  local ok, line = pcall(LG.siteLine)
  MarginScannerDB.ahLine = ok and line or nil
end

local function signed(c) return (c >= 0 and (GREENC .. "+") or (REDC .. "-")) .. coins(c) .. "|r" end
LG.signed = signed

-- The home screen's one line: "This week +412g".
function LG.homeLine()
  if not on() then return nil end
  local t = LG.totals(7)
  -- 1.9: the Ledger button sits with the tile's other buttons (it was a "Ledger ›" link on this line)
  if t.chars == 0 then return GREYC .. "This week: nothing yet|r" end
  return "This week " .. signed(t.total)
end

-- ---------------------------------------------------------------- the window
local win, span = nil, 7
local ROW = 20   -- a source row's height
local ICON = { ah = "INV_Misc_Coin_02", loot = "INV_Misc_Bag_10", vendor = "INV_Misc_Coin_04", quest = "INV_Misc_Note_01",
  mail = "INV_Letter_15", ahbuy = "INV_Misc_Coin_06", spent = "Trade_BlackSmithing", other = "INV_Misc_QuestionMark" }
local function build()
  local f = CreateFrame("Frame", "MarginToolsLedger", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
  f:SetSize(260, 200)
  f:SetPoint("CENTER", 0, 80)
  f:SetFrameStrata("FULLSCREEN_DIALOG")   -- above the home screen it opens from
  f:SetToplevel(true)
  f:SetClampedToScreen(true)
  f:EnableMouse(true)
  f:SetMovable(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", f.StartMoving)
  f:SetScript("OnDragStop", f.StopMovingOrSizing)
  if ns.MarginUI then ns.MarginUI.place(f, "ledger") ns.MarginUI.fade(f) end
  if f.SetBackdrop then
    f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
    f:SetBackdropColor(ns.MarginUI.rgb("navy", 1))
    f:SetBackdropBorderColor(ns.MarginUI.rgb("line", 1))
  end
  if ns.MarginUI then ns.MarginUI.round(f, 6) end
  local function fs(template, size)
    local s = f:CreateFontString(nil, "OVERLAY", template or "GameFontHighlightSmall")
    if size then local font, _, flags = s:GetFont() s:SetFont(font, size, flags) end
    s:SetJustifyH("LEFT")
    return s
  end
  f.title = fs("GameFontNormalSmall")
  if ns.MARGIN_TITLE_FONT then f.title:SetFont(ns.MARGIN_TITLE_FONT, 11, "") end
  f.title:SetText("GOLD")   -- the GOLD window's This week tab (8 Dec): Session is gold per hour
  f.band = ns.MarginUI.titleBand(f, f.title, 10, 11)
  f:SetWidth(270)   -- the same width as the Session half, so switching tabs doesn't jump
  f.saveSpot = function() if ns.MarginUI.savePlace then ns.MarginUI.savePlace(f, "ledger") end end
  if ns.MarginUI.goldTabs then ns.MarginUI.goldTabs(f, "week") end
  -- Week · Month switch, beside the big total
  f.switch = CreateFrame("Button", nil, f)
  f.switch:SetSize(90, 14)
  f.switch:SetPoint("TOPRIGHT", -10, -34)
  f.switch.text = f.switch:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  ns.MarginUI.buttonFont(f.switch.text, 9)
  f.switch.text:SetPoint("RIGHT")
  f.switch:SetScript("OnClick", function() span = span == 7 and 30 or 7 LG.refresh() end)
  if ns.MarginUI then ns.MarginUI.press(f.switch, f.switch.text) ns.MarginUI.pad(f.switch, 4) end
  f.close = ns.MarginUI.close(f)
  f.total = fs("GameFontNormalLarge", 16)   -- the big number, like gold per hour
  f.total:SetPoint("TOPLEFT", 10, -30)
  f.sub = fs(nil, 11)
  f.sub:SetPoint("TOPLEFT", f.total, "BOTTOMLEFT", 0, -2)
  -- 1.7.21: one tinted row per source, like Margin's quick windows: gold for money in, red for money out
  f.lines = {}
  for i = 1, #SOURCES do
    local y = -70 - (i - 1) * ROW
    local bg = f:CreateTexture(nil, "BACKGROUND", nil, 1)
    bg:SetPoint("TOPLEFT", 5, y + 3)
    bg:SetPoint("TOPRIGHT", -5, y + 3)
    bg:SetHeight(ROW - 2)
    local ic = f:CreateTexture(nil, "ARTWORK")
    ic:SetSize(14, 14)
    ic:SetPoint("TOPLEFT", 9, y + 1)
    ic:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    local l, v = fs(nil, 11), fs(nil, 11)
    l:SetPoint("TOPLEFT", 28, y)
    v:SetPoint("TOPRIGHT", -10, y)
    v:SetJustifyH("RIGHT")
    f.lines[i] = { l = l, v = v, bg = bg, icon = ic }
  end
  f.chars = fs(nil, 10)
  f.chars:SetWidth(240)
  f.chars:SetWordWrap(true)
  f.off = CreateFrame("Button", nil, f)
  f.off:SetSize(160, 12)
  f.off.text = f.off:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  ns.MarginUI.menuFont(f.off.text, 10)
  f.off.text:SetPoint("LEFT")
  f.off.text:SetText(GREYC .. "Turn off and clear|r")
  f.off:SetScript("OnClick", function() LG.command("off") end)
  if ns.MarginUI then ns.MarginUI.press(f.off, f.off.text) ns.MarginUI.pad(f.off, 3) end
  if ns.MarginGold and ns.MarginGold.sizeOf then f:SetScale(ns.MarginGold.sizeOf(f)) end
  if ns.MarginUI.escapable then ns.MarginUI.escapable(f) end   -- Esc closes it
  f:Hide()
  return f
end

function LG.refresh()
  if not win then return end
  local t = LG.totals(span)
  win.switch.text:SetText(span == 7 and ("Week " .. GREYC .. "\194\183|r " .. GOLDC .. "Month|r") or (GOLDC .. "Week|r " .. GREYC .. "\194\183|r Month"))
  win.total:SetText(t.chars > 0 and signed(t.total) or (GREYC .. "Nothing yet|r"))
  win.sub:SetText(GREYC .. (t.chars > 0 and (t.chars .. (t.chars == 1 and " character" or " characters") .. " \194\183 ") or "") ..
    "last " .. span .. " days|r")
  local shown = 0
  for _, s in ipairs(SOURCES) do
    local c = t.bySource[s[1]]
    if c and c ~= 0 then
      shown = shown + 1
      local line = win.lines[shown]
      line.l:SetText(s[2])
      line.v:SetText(signed(c))
      line.icon:SetTexture("Interface\\Icons\\" .. (ICON[s[1]] or ICON.other))
      line.bg:SetColorTexture(0, 0, 0, 0)   -- 1.9: no shaded rows (green and red numbers say it)
      line.l:Show() line.v:Show() line.bg:Show() line.icon:Show()
    end
  end
  for i = shown + 1, #win.lines do local x = win.lines[i] x.l:Hide() x.v:Hide() x.bg:Hide() x.icon:Hide() end
  local chars = {}
  for name, c in pairs(t.byChar) do chars[#chars + 1] = { name, c } end
  table.sort(chars, function(a, b) return a[2] > b[2] end)
  local parts = {}
  for _, x in ipairs(chars) do parts[#parts + 1] = x[1] .. " " .. signed(x[2]) end
  win.chars:ClearAllPoints()
  win.chars:SetPoint("TOPLEFT", 10, -70 - shown * ROW - 4)
  win.chars:SetText(#parts > 1 and table.concat(parts, GREYC .. " \194\183 |r") or "")
  win.off:ClearAllPoints()
  win.off:SetPoint("TOPLEFT", win.chars, "BOTTOMLEFT", 0, -8)
  win:SetHeight(70 + shown * ROW + 4 + (#parts > 1 and win.chars:GetStringHeight() or 0) + 8 + 12 + 10)
end

LG.on = function() return on() end
function LG.prebuild() win = win or build() win:Hide() end
function LG.show()
  if ns.MarginUI and ns.MarginUI.used then ns.MarginUI.used("week") end
  win = win or build()
  LG.refresh() win:Show() win:Raise()
end
function LG.toggle()
  win = win or build()
  if win:IsShown() then win:Hide() else LG.show() end
end

-- /margin ledger [on|off]
function LG.command(rest)
  local d = gdb()
  if not d then return end
  local a = ((rest or ""):match("^(%S*)") or ""):lower()
  if a == "off" then
    d.ledgerOn = false
    d.ledger, d.ahToday, d.ahDays, d.ahItems, d.ahAll, d.ahFrom = nil, nil, nil, nil, nil, nil
    if win then win:Hide() end
    say("the gold ledger is OFF and what it saved is cleared. /margin ledger on starts it again.")
  elseif a == "on" then
    d.ledgerOn = nil
    lastMoney = GetMoney and GetMoney() or 0
    say("the gold ledger is ON: it adds up your gold by where it came from (kept 30 days, on this PC).")
  else
    if not on() then say("the gold ledger is off. /margin ledger on to start it.") return end
    LG.toggle()
  end
  if ns.MarginHome and ns.MarginHome.refresh then pcall(ns.MarginHome.refresh) end
end
