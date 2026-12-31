-- Margin Tools: how your own auctions and crafts really do (Zach, 12/29/2026: "Build all three").
--   Your auctions: when each went up, how long it took to sell, and how often it came back. Your own times, not the market's.
--   Your crafts: what you really paid for the materials, and what each one brought once it sold.
-- Everything here comes from what you do yourself, is kept 30 days and stays on this PC: it's in no upload, code or share.
--   gold.posts[character][auction id] = { i = item, n = name, q = how many, e = price each, t = when it went up,
--     s = sold of them, x = canceled, up = still listed at your last visit, seen = read from your list, h = { { when, how many }, ... } sales the house showed }
--   gold.sellLog = { "when,item,how many,copper,seconds it took,s or b (sold, came back)", ... }
--   gold.madeLog = { "when,item,how many,materials for one", ... } (one line a day for the same item at the same cost)
--   gold.mailSeen[character] = { { subject, when it came, how many alike }, ... } the mails already counted
local ns = select(2, ...)   -- Margin Tools' own table: what the files share, so none of it is global
local TR = {}
ns.MarginTrades = TR

local DAY, KEEP, MOST = 86400, 30 * 86400, 2000
local LONGEST = 49 * 3600   -- the longest an auction is up (48 hours), and a little
local MAIL_DAYS, DELAY = 30, 3600   -- auction mail stays 30 days; a sale's gold comes an hour after it
local function gdb() return ns.MarginGold and ns.MarginGold.db and ns.MarginGold.db() end
local function on() return not ns.MarginUI.on or ns.MarginUI.on("ah") end
local function who() return (UnitName and UnitName("player") or "?") .. "-" .. (GetRealmName and GetRealmName() or "") end
local function clock() return GetTime and GetTime() or 0 end
local function base(id) return ns.MarginVersions.base(id) end
local function hidden(v) return issecretvalue and issecretvalue(v) or false end

local function posts(make)
  local d = gdb()
  if not d then return nil end
  if type(d.posts) ~= "table" then
    if not make then return nil end
    d.posts = {}
  end
  local me = who()
  if type(d.posts[me]) ~= "table" and make then d.posts[me] = {} end
  return d.posts[me]
end
local function add(key, line)
  local d = gdb()
  if not d then return end
  local keep, from = {}, time() - KEEP
  for _, l in ipairs(type(d[key]) == "table" and d[key] or {}) do
    if (tonumber(tostring(l):match("^(%d+),")) or 0) >= from then keep[#keep + 1] = l end
  end
  keep[#keep + 1] = line
  while #keep > MOST do table.remove(keep, 1) end
  d[key] = keep
end

-- ---------------------------------------------------------------- your auctions
-- One went up: the house says its number, the post just before it says what it is (whoever clicked it: the game's own
-- window goes through the same calls).
local asked = nil
local function prune(t)
  local old = time() - KEEP - 3 * DAY
  for id, p in pairs(t) do if (p.t or 0) < old then t[id] = nil end end
end
function TR.created(auction)
  auction = tonumber(auction)
  local t = auction and on() and posts(true)
  if not t then return end
  prune(t)
  local a = asked and clock() - asked.at < 15 and asked or {}
  t[auction] = { i = a.i, n = a.n, q = a.q, e = a.e, t = time(), up = true }
  if a.first and t[a.first] and a.first ~= auction then t[a.first].q, t[auction].q = 1, 1 end   -- (five of one piece are five auctions)
  a.first = a.first or auction
end
local AH = C_AuctionHouse
local function posting(loc, _, qty, a, b)
  local ok, id = pcall(C_Item.GetItemID, loc)
  local named, link = pcall(C_Item.GetItemLink or function() end, loc)   -- ("... of the Tiger": its mail says the whole name)
  id = ok and tonumber(id) or nil
  asked = { i = id, n = named and type(link) == "string" and link:match("%[(.-)%]") or id and ns.MarginItems.name(id) or nil,
    q = tonumber(qty), e = tonumber(b) or tonumber(a), at = clock() }
end
local function hook(name, fn)
  if hooksecurefunc and AH and type(AH[name]) == "function" then
    hooksecurefunc(AH, name, function(...) if on() then pcall(fn, ...) end end)
  end
end
TR.posting = posting
for _, n in ipairs({ "PostItem", "ConfirmPostItem", "PostCommodity", "ConfirmPostCommodity" }) do hook(n, posting) end
function TR.canceled(auction)
  local p = (posts() or {})[tonumber(auction) or 0]
  if p then p.x = true end
end
hook("CancelAuction", TR.canceled)

-- What you have up, each time the house says so (MarginUndercut.readOwned): the rest of what's known about each one, which
-- are still listed, and what just sold.
function TR.owned(lists, soldList)
  local t = on() and posts()
  if not t then return end
  local now = time()
  prune(t)
  for _, p in pairs(t) do p.up = false end
  for _, list in ipairs(lists) do
    for _, e in ipairs(list) do
      for _, a in ipairs(e.auctions) do
        local p = t[a.id or 0]
        if p then
          p.up, p.x = true, nil   -- (a cancel that didn't go through)
          p.i, p.n, p.e = base(e.id), p.n or e.name, a.each
          if not p.seen then p.q, p.seen = e.commodity and p.q or a.qty + (p.s or 0), true end   -- (of a stack some can have sold)
        end
      end
    end
  end
  for _, sd in ipairs(soldList or {}) do
    local p, left = t[sd.id or 0], tonumber(sd.left)
    if p and left and left > 0 and left <= DELAY then
      local at, seen = now - (DELAY - left), false
      p.h = p.h or {}
      for _, x in ipairs(p.h) do if x[2] == sd.qty and math.abs(x[1] - at) < 180 then seen = true end end
      if not seen then p.h[#p.h + 1] = { at, sd.qty } end
      p.i = p.i or sd.item
    end
  end
end

-- Which of yours a mail is about (it has no auction number): the same item, up at the time, not sold out yet. A sale: the one
-- the house showed as sold then, else at that price, else the newest (the house sells the newest of equal prices first).
-- One that came back: the one whose 12, 24 or 48 hours ran out just then, else the oldest.
local function same(p, id, name) return p.i ~= nil and p.i == id or p.n ~= nil and name ~= nil and p.n == name end   -- (the name: gear "of the Tiger" goes by it)
local function find(kind, id, name, qty, at, each)   -- kind s (sold), b (came back) or x (canceled)
  local best, score, took
  for k, p in pairs(posts() or {}) do
    if p.t and (not p.x or kind == "x") and (kind ~= "x" or p.x or p.up == false) and same(p, id, name) and (p.s or 0) < (p.q or 1) and p.t <= at + 120 and p.t >= at - LONGEST then
      local v = 0
      if kind == "s" then
        local h
        for _, x in ipairs(p.h or {}) do if not x[3] and x[2] == qty and math.abs(x[1] - at) < 900 then h = x end end
        v = (h and 1e12 or 0) + (each and each > 0 and p.e == each and 1e11 or 0) + p.t
        if not best or v > score then best, score, took = k, v, h end
      else
        local up = at - p.t
        for _, h in ipairs({ 12, 24, 48 }) do if math.abs(up - h * 3600) < 1800 then v = 1e12 end end
        v = v - p.t + (p.up and 0 or 1e13) + (p.x and 1e14 or 0)   -- (the one you took down; else one gone from your list already)
        if not best or v > score then best, score = k, v end
      end
    end
  end
  return best, took
end
-- A sale or an auction that came back, from its mail: kind s or b; gold what the mail held.
function TR.settle(kind, id, name, qty, at, gold, each, cut)
  if not on() then return end
  id, qty = id and base(id) or nil, math.max(1, tonumber(qty) or 1)
  local now, secs = time(), nil
  at = at and at <= now + 60 and at > now - (MAIL_DAYS + 1) * DAY and math.floor(at) or nil
  local k, h = find(kind, id, name, qty, at or now, each)
  local t = posts()
  local p = k and t[k]
  if p then
    id = id or p.i
    if kind == "s" and (gold or 0) <= 0 and p.e then gold = p.e * qty * (cut or 0.95) end   -- (taken without opening it: at your own price)
    if kind == "s" then
      local when = h and h[1] or at
      if h then h[3] = true end
      if when and when >= p.t then secs = when - p.t end
      p.s = (p.s or 0) + qty
    end
    if kind ~= "s" or p.s >= (p.q or 1) then t[k] = nil end
  end
  if not id or kind == "x" then return end
  add("sellLog", string.format("%d,%d,%d,%d,%s,%s", at or now, id, qty, math.floor(gold or 0), secs and math.floor(secs) or "", kind))
end

-- The mailbox: taking a sale's gold, or an auction's things back. The same mail can be asked for more than once (the game
-- sometimes doesn't answer the first time), and two alike can arrive together: so many of them left says which it is.
local ALIKE = 60   -- seconds between two arriving that still count as together
local function first(i, subject, arrived)   -- (saved: with full bags the same mail is asked for again after a /reload too)
  local d, me = gdb(), who()
  if not d then return false end
  d.mailSeen = type(d.mailSeen) == "table" and d.mailSeen or {}
  local seen, now = {}, time()
  for _, x in ipairs(type(d.mailSeen[me]) == "table" and d.mailSeen[me] or {}) do
    if now - (x[2] or 0) < (MAIL_DAYS + 1) * DAY then seen[#seen + 1] = x end
  end
  while #seen > 300 do table.remove(seen, 1) end
  d.mailSeen[me] = seen
  arrived = arrived or now
  local was
  for _, x in ipairs(seen) do if x[1] == subject and math.abs(x[2] - arrived) < ALIKE then was = x end end
  -- how many alike are left, counted around the first one's arrival (each on its own would move that)
  local n, around = 0, was and was[2] or arrived
  for j = 1, GetInboxNumItems and GetInboxNumItems() or 0 do
    local _, _, _, s, _, _, left = GetInboxHeaderInfo(j)
    if j == i or not hidden(s) and s == subject and tonumber(left) and math.abs(now - (MAIL_DAYS - left) * DAY - around) < ALIKE then n = n + 1 end
  end
  if was then
    if n >= was[3] then return false end
    was[3] = n
  else seen[#seen + 1] = { subject, arrived, n } end
  return true
end
function TR.mail(i)
  if not (on() and GetInboxHeaderInfo and ns.MarginMail and ns.MarginMail.kind) then return end
  local kind = ns.MarginMail.kind(i)
  if kind ~= "sold" and kind ~= "returned" then return end
  local _, _, sender, subject, money, _, left = GetInboxHeaderInfo(i)
  if hidden(sender) or hidden(subject) or hidden(left) then return end
  left = tonumber(left)
  local arrived = left and left > 0 and left <= MAIL_DAYS and time() - (MAIL_DAYS - left) * DAY or nil
  if kind == "sold" then
    local line = ns.MarginMail.saleOf(i)
    local item, qty, each = tostring(line or ""):match("^%d+,%d+,[^,]*,([^,]+),(%d+),(%d+)")
    if not item or not first(i, subject, arrived) then return end
    qty, each = tonumber(qty), tonumber(each)
    -- What it brought: the price less the house's cut (15% at Blackwater). Your deposit comes back in the same mail, and that
    -- was yours already.
    local cut = tostring(sender):find("Blackwater", 1, true) and 0.85 or 0.95
    money = tonumber(money) or 0
    if GetInboxInvoiceInfo then
      local how, _, _, bid, _, deposit, fee = GetInboxInvoiceInfo(i)
      bid, deposit, fee = tonumber(bid), tonumber(deposit) or 0, tonumber(fee) or 0
      if how == "seller" and bid and bid > 0 then money = fee > 0 and bid - fee or money > deposit and money - deposit or bid * cut end
    end
    if money == 0 then money = each * qty * cut end
    local name = tostring(ns.MarginMail.nameOf(subject) or "")
    TR.settle("s", tonumber(item), name ~= "" and name or not tonumber(item) and item or nil, qty, arrived and arrived - DELAY or nil, money, each, cut)
  else
    local how = ns.MarginMail.ended(i)
    if not how then return end
    local id, qty, name
    if GetInboxItem then
      local n, item, _, count = GetInboxItem(i, 1)
      name, id, qty = n, tonumber(item), tonumber(count)
    end
    if not id then name, qty = ns.MarginMail.nameOf(subject) id = name and ns.MarginItems.idOf(name) end
    if (id or name) and first(i, subject, arrived) then TR.settle(how == "expired" and "b" or "x", id, name, qty, arrived) end
  end
end
if hooksecurefunc then
  for _, n in ipairs({ "TakeInboxMoney", "TakeInboxItem", "AutoLootMailItem" }) do
    if type(_G[n]) == "function" then pcall(hooksecurefunc, n, function(i) pcall(TR.mail, i) end) end
  end
end

-- Everything known about your auctions, by item: { id, sold, back (how many), gold, times = { seconds, ... } sorted, last = the
-- last six endings, newest first (true: sold) }.
local statsOf, statsAt, statsN
function TR.stats()
  local d = gdb()
  local log = d and type(d.sellLog) == "table" and d.sellLog or {}
  if statsOf and statsAt == log[#log] and statsN == #log then return statsOf end
  local by, from = {}, time() - KEEP
  for i = #log, 1, -1 do
    local at, id, qty, gold, secs, kind = tostring(log[i]):match("^(%d+),(%d+),(%d+),(%d+),(%d*),([sb])$")
    if at and tonumber(at) >= from then
      id, qty = tonumber(id), tonumber(qty)
      local x = by[id] or { id = id, sold = 0, back = 0, gold = 0, times = {}, last = {} }
      by[id] = x
      if kind == "s" then
        x.sold, x.gold = x.sold + qty, x.gold + tonumber(gold)
        if secs ~= "" then x.times[#x.times + 1] = tonumber(secs) end
      else x.back = x.back + qty end
      if #x.last < 6 then x.last[#x.last + 1] = kind == "s" end
    end
  end
  for _, x in pairs(by) do table.sort(x.times) end
  statsOf, statsAt, statsN = by, log[#log], #log
  return by
end
-- The middle one of how long yours took to sell, and of how many (nil: none known).
function TR.usual(id)
  local x = id and TR.stats()[base(id)]
  local n = x and #x.times or 0
  if n == 0 then return nil, 0 end
  local a, b = x.times[math.floor((n + 1) / 2)], x.times[math.floor(n / 2) + 1]
  return (a + b) / 2, n
end
-- Of the last six that ended, how many came back, when that's most of them (three at least).
function TR.returns(id)
  local x = id and TR.stats()[base(id)]
  local n, back = x and #x.last or 0, 0
  for i = 1, n do if not x.last[i] then back = back + 1 end end
  if n >= 3 and back * 2 > n then return back, n end
end
-- How long yours of an item has been up: the oldest one still listed (nil: it went up before Margin kept this).
function TR.upFor(id)
  local at
  for _, p in pairs(posts() or {}) do
    if p.up and not p.x and p.i == base(id) and p.t and time() - p.t < LONGEST and (not at or p.t < at) then at = p.t end   -- (longer: it has ended since)
  end
  return at and math.max(0, time() - at) or nil
end
-- "40 min", "3h", "2 days"
function TR.span(secs)
  if secs < 90 then return "a minute" end
  if secs < 3570 then return math.floor(secs / 60 + 0.5) .. " min" end
  if secs < 47.5 * 3600 then return math.floor(secs / 3600 + 0.5) .. "h" end
  return math.floor(secs / DAY + 0.5) .. " days"
end

-- ---------------------------------------------------------------- your crafts
-- What you paid for one of an item at the auction house: your newest purchases, as many as you'd need or still have, from the
-- gold ledger (nil: none in the last 30 days, or the ledger is off).
function TR.paid(id, need)
  local d = gdb()
  local days = d and type(d.ahItems) == "table" and d.ahItems or nil
  if not (id and days) or ns.MarginUI.on and not ns.MarginUI.on("ledger") then return nil end
  local have = C_Item and C_Item.GetItemCount and tonumber(C_Item.GetItemCount(id, true)) or 0
  need = math.max(1, need or 1, have)
  local n, gold = 0, 0
  for i = 0, 30 do
    local x = days[date("%Y-%m-%d", time() - i * DAY)]
    x = x and x["b" .. id]
    if x and (x[1] or 0) > 0 then n, gold = n + x[1], gold + x[2] end
    if n >= need then break end
  end
  return n > 0 and gold / n or nil
end
-- A craft's materials { id, how many, today's cost if it's known } at what you paid, each { id, how many, cost, how: "paid",
-- "vendor" or "today" }: its total, and whether any of it was bought (nil: a material has no price at all).
function TR.materials(mats)
  local all, any, list = 0, false, {}
  for i, m in ipairs(mats or {}) do
    local id, n = m[1], m[2]
    local one, how = TR.paid(id, n), "paid"
    if one then any = true
    else
      local from
      one, from = ns.MarginItems.cost(id)
      how = from == "vendor" and "vendor" or "today"
      if (m[3] or 0) > 0 then one = m[3] / n end   -- (the page's own number: the same in both columns)
    end
    if not one then return nil, false, list end
    list[i] = { id, n, math.floor(one * n + 0.5), how }
    all = all + list[i][3]
  end
  return all, any, list
end
-- Something was made: noted with what its materials cost you.
function TR.made(id, qty)
  if not (id and on()) then return end
  local r = ns.MarginRequests and ns.MarginRequests.matsOf and ns.MarginRequests.matsOf(id)
  local all = r and #r.mats > 0 and TR.materials(r.mats)
  if not all then return end
  qty = math.max(1, qty or r.many)
  local one, d, day = math.floor(all / r.many + 0.5), gdb(), date("%Y-%m-%d", time())
  local log = type(d.madeLog) == "table" and d.madeLog or {}
  for i = #log, 1, -1 do   -- more of the same today: one line (800 bolts would push everything else out)
    local at, item, n, cost = tostring(log[i]):match("^(%d+),(%d+),(%d+),(%d+)$")
    if not at or date("%Y-%m-%d", tonumber(at)) ~= day then break end
    if tonumber(item) == id and tonumber(cost) == one then log[i] = string.format("%s,%d,%d,%d", at, id, tonumber(n) + qty, one) return end
  end
  add("madeLog", string.format("%d,%d,%d,%d", time(), id, qty, one))
end
-- What you made of an item and sold at the auction house, a day at a time, the newest first: { { at, n, got, cost }, ... },
-- how many were made, sold, and the profit in all. Ones you sold beyond what you made (bought to resell) aren't counted.
function TR.madeAndSold(id)
  local d = gdb()
  local events, from = {}, time() - KEEP
  for _, l in ipairs(d and type(d.madeLog) == "table" and d.madeLog or {}) do
    local at, item, qty, cost = tostring(l):match("^(%d+),(%d+),(%d+),(%d+)$")
    if at and tonumber(item) == id and tonumber(at) >= from then events[#events + 1] = { tonumber(at), 1, tonumber(qty), tonumber(cost) } end
  end
  local made = 0
  for _, e in ipairs(events) do made = made + e[3] end
  if made == 0 then return {}, 0, 0, 0 end
  for _, l in ipairs(type(d.sellLog) == "table" and d.sellLog or {}) do
    local at, item, qty, gold = tostring(l):match("^(%d+),(%d+),(%d+),(%d+),%d*,s$")
    if at and tonumber(item) == id and tonumber(gold) > 0 then events[#events + 1] = { tonumber(at), 2, tonumber(qty), tonumber(gold) } end
  end
  table.sort(events, function(a, b) if a[1] ~= b[1] then return a[1] < b[1] end return a[2] < b[2] end)
  local pool, worth, days, by, sold, profit = 0, 0, {}, {}, 0, 0
  for _, e in ipairs(events) do
    if e[2] == 1 then pool, worth = pool + e[3], worth + e[3] * e[4]
    else
      local n = math.min(e[3], pool)
      if n > 0 then
        local cost, got = worth * n / pool, e[4] * n / e[3]
        pool, worth = pool - n, worth - cost
        local day = date("%Y-%m-%d", e[1])
        local x = by[day]
        if not x then x = { at = e[1], n = 0, got = 0, cost = 0 } by[day] = x table.insert(days, 1, x) end
        x.n, x.got, x.cost = x.n + n, x.got + got, x.cost + cost
        sold, profit = sold + n, profit + got - cost
      end
    end
  end
  return days, made, sold, profit
end

-- A craft is a spell cast: which one was started says what comes out, each one that finishes counts.
local making = nil
function TR.crafting(recipe)
  making = nil
  local T = C_TradeSkillUI
  local ok, s = pcall(function() return T.GetRecipeSchematic(recipe, false) end)
  local id = ok and type(s) == "table" and tonumber(s.outputItemID)
  if id then making = { spell = recipe, item = id, many = math.max(1, tonumber(s.quantityMin) or 1) } end
end
if hooksecurefunc and C_TradeSkillUI and type(C_TradeSkillUI.CraftRecipe) == "function" then
  hooksecurefunc(C_TradeSkillUI, "CraftRecipe", function(recipe) pcall(TR.crafting, recipe) end)
end

local ev = CreateFrame("Frame")
pcall(ev.RegisterEvent, ev, "AUCTION_HOUSE_AUCTION_CREATED")
if ev.RegisterUnitEvent then pcall(ev.RegisterUnitEvent, ev, "UNIT_SPELLCAST_SUCCEEDED", "player") else pcall(ev.RegisterEvent, ev, "UNIT_SPELLCAST_SUCCEEDED") end
ev:SetScript("OnEvent", function(_, event, a, _, spell)
  if event == "AUCTION_HOUSE_AUCTION_CREATED" then pcall(TR.created, a) return end
  if not making or a ~= "player" or hidden(spell) or spell ~= making.spell then return end
  pcall(TR.made, making.item, making.many)
end)
