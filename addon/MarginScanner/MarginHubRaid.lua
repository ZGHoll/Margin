-- Margin Tools 2.0: the Raid page (Zach's mockup, 12/21/2026). What a raid night takes for a class and spec, less what
-- you already have, priced at your market: the same lists, effects and prices as margintools.app's Raid page, from the
-- price file (MarginPrices.raid, made by addon_raid in update_data.py).
--  * It opens on the character you're playing; which spec you last picked is kept per character.
--  * Changes (a lower rank, another count, left out, items of your own) are kept per spec until Reset. What's left out
--    stays in the panel, grey, under its own heading (Zach, 12/22/2026). Adding, sharing: MarginRaidList.lua.
--  * "Add what's missing" puts the full counts on the shopping list, which takes off what you have by itself. Pressed
--    again after a change it brings the list up to date instead of adding everything twice (MarginShop.setPart).

local ns = select(2, ...)   -- Margin Tools' own table: what the files share, so none of it is global
local HB = ns.MarginHub
local HR = {}
ns.MarginHubRaid = HR
local IT = ns.MarginItems
local text, coins, S = HB.text, HB.coins, HB.S
local PW, PH = HB.PW, HB.PH
local GREEN, RED = "|cff72d68f", "|cffff7b7b"
local BAG_W = 191            -- your bag, beside the list (Zach, 12/28/2026)
local LIST_W = PW - BAG_W - HB.GAP
local ROW, ROWS = 24, 10     -- (the line under them holds "Add an item")
local MIN_H, MAX_H = 0.5, 12

local function gdb() return ns.MarginGold and ns.MarginGold.db and ns.MarginGold.db() end
local function house() local d = gdb() return (d and d.house) or (ns.MarginHouse and ns.MarginHouse.detected) end
local function data() local r = ns.MarginPrices and ns.MarginPrices.raid return type(r) == "table" and r.specs and r.items and r or nil end
local function grey(t) return S("grey") .. t .. "|r" end

-- ---------------------------------------------------------------- what's kept
local function saved()
  local d = gdb()
  if not d then return { who = {}, c = {} } end
  d.raid = type(d.raid) == "table" and d.raid or {}
  local r = d.raid
  r.who, r.c = type(r.who) == "table" and r.who or {}, type(r.c) == "table" and r.c or {}
  return r
end
function HR.picked() return saved().who[ns.MarginBags and ns.MarginBags.who and ns.MarginBags.who() or "?"] ~= nil end   -- this character uses the page
local function hours()
  local h, r = tonumber(saved().hours), data()
  h = h or (r and r.hours) or 4
  return math.max(MIN_H, math.min(MAX_H, h))
end
local function key(spec) return spec[1] .. "|" .. spec[2] end
local NONE = {}
local function changes(k, make)   -- a spec's own changes: off, n, sw (each by the list's own item), and add (your own items' ids, in order)
  local c = saved().c
  if make then
    c[k] = type(c[k]) == "table" and c[k] or {}
    for _, f in ipairs({ "off", "n", "sw", "add" }) do c[k][f] = c[k][f] or {} end
  end
  return c[k] or NONE
end
local function tidy(k)   -- a spec put back as it was keeps nothing
  local c = saved().c
  local x = c[k]
  if x and not next(x.off or NONE) and not next(x.n or NONE) and not next(x.sw or NONE) and not next(x.add or NONE) then c[k] = nil end
end
local function who() return (ns.MarginBags and ns.MarginBags.who and ns.MarginBags.who()) or "?" end
local function myClass() return UnitClass and select(2, UnitClass("player")) or nil end   -- "PRIEST"

-- The spec on screen: the one you last picked on this character, else the first of its class.
function HR.spec()
  local r = data()
  if not r then return nil end
  local want, mine = saved().who[who()], myClass()
  local first
  for _, s in ipairs(r.specs) do
    if key(s) == want then return s end
    if not first and mine and s[1]:upper():gsub(" ", "") == mine then first = s end
  end
  return first or r.specs[1]
end

function HR.specName(s) return s and s[2] .. " " .. s[1] or nil end

-- ---------------------------------------------------------------- the numbers
local prices, pricesFrom, pricesHouse
local function price(id)
  local r, h = data(), house()
  local line = r and h and r.prices and r.prices[h] or nil
  if not prices or pricesFrom ~= line or pricesHouse ~= h then
    prices, pricesFrom, pricesHouse = {}, line, h
    for i, c in tostring(line or ""):gmatch("(%d+):(%d+)") do prices[tonumber(i)] = tonumber(c) end
  end
  return prices[id]
end
-- "none listed" at your market, "none anywhere" when no market has one (tradeable, but nobody's selling it at all),
-- "can't be traded" for what's soulbound (Zach, 12/21/2026: zero for sale and can't be sold must not look the same).
local function noPrice(id, it)
  if it[6] == 1 then return "can't be traded" end
  for _, line in pairs(data().prices or NONE) do
    if ("," .. line):find("," .. id .. ":", 1, true) then return "none listed" end
  end
  return "none anywhere"
end
-- An item as the raid lists have it; one of your own that no list has gets its name from the price file.
local function info(id)
  local r = data()
  local it = r and r.items[id]
  if it then return it end
  local n, q = IT.name(id)
  return { n, q or 1, "", 0, "own", 0 }
end
local function unitPrice(id)
  if data().items[id] then return price(id) end
  return ns.MarginAuction and ns.MarginAuction.normal and ns.MarginAuction.normal(id, house()) or nil
end
local function whyNoPrice(id, it) return it[5] == "own" and "no price" or noPrice(id, it) end
HR.key, HR.changes, HR.tidy, HR.info, HR.unit, HR.whyNoPrice, HR.data, HR.saved = key, changes, tidy, info, unitPrice, whyNoPrice, data, saved
-- How many of one the night takes, as the site counts it (raidLines in app.js): a fixed count
-- scaled to the raid's length, else the length divided by how long it lasts.
local function count(it, fixed, weapons)
  local r = data()
  if fixed > 0 then return math.max(1, math.ceil(fixed * hours() / (r.hours or 4) - 1e-9)) end
  if it[4] > 0 then return math.ceil(hours() * 60 / it[4] - 1e-9) * math.max(weapons, 1) end
  return 1
end
-- rows: { orig, id, it, n, auto, have, short, unit, on, bound, own, ranks }, and the totals in copper.
function HR.lines(spec)
  local r = data()
  local out, seen = { total = 0, flasks = 0, left = 0, short = 0, none = 0 }, {}
  if not (r and spec) then return out end
  local c = changes(key(spec))
  local function one(orig, fixed, weapons, own)
    local id = c.sw and c.sw[orig] or orig
    if not r.items[id] then id = orig end   -- a rank the newest file no longer has
    local it = own and info(id) or r.items[id]
    if it and not seen[id] then
      seen[id] = true
      local x = { orig = orig, id = id, it = it, own = own, bound = it[6] == 1, on = not (c.off and c.off[orig]), ranks = {} }
      x.auto = count(it, fixed, weapons)
      x.n = c.n and c.n[orig] or x.auto
      x.have = ns.MarginShop and ns.MarginShop.owned and ns.MarginShop.owned(id) or 0
      x.short = math.max(0, x.n - x.have)
      x.unit = not x.bound and unitPrice(id) or nil
      x.ranks[1] = orig
      for _, s in ipairs(r.subs and r.subs[orig] or NONE) do if r.items[s] then x.ranks[#x.ranks + 1] = s end end
      out[#out + 1] = x
      if x.on and not x.bound then
        if x.unit then
          out.total = out.total + x.unit * x.n
          if it[5] == "flask" then out.flasks = out.flasks + x.unit * x.n end
          out.left = out.left + x.unit * x.short
        elseif x.short > 0 then out.none = out.none + 1 end
        if x.short > 0 then out.short = out.short + 1 end
      end
    end
  end
  for _, e in ipairs(spec[4]) do one(e[1], e[2] or 0, e[3] or 1) end
  for _, id in ipairs(c.add or NONE) do one(id, 0, 1, true) end
  return out
end
-- What goes on the shopping list for a spec: the full count of everything you're short of (the list takes off what you
-- have), and of what this spec already put there, so something you've just bought doesn't drop off it.
function HR.wants(spec, rows)
  local on = ns.MarginShop.part and ns.MarginShop.part("raid:" .. key(spec)) or NONE
  local out = {}
  for _, x in ipairs(rows) do
    if x.on and not x.bound and (x.short > 0 or on[x.id]) then out[#out + 1] = { x.id, x.n } end
  end
  return out
end

-- ---------------------------------------------------------------- the page
local function sameRow(p, x) return p.open == x.orig end

local function tickBox(b)
  local t = CreateFrame("Button", nil, b)
  t:SetSize(16, 16)
  t:SetPoint("LEFT", 9, 0)
  ns.MarginUI.pad(t, 5)
  t.edge = t:CreateTexture(nil, "BORDER")
  t.edge:SetAllPoints()
  t.hole = t:CreateTexture(nil, "ARTWORK")
  t.hole:SetPoint("TOPLEFT", 1, -1)
  t.hole:SetPoint("BOTTOMRIGHT", -1, 1)
  t.mark = t:CreateTexture(nil, "OVERLAY")
  t.mark:SetTexture(ns.MarginUI.MEDIA .. "Check")
  t.mark:SetPoint("TOPLEFT", 2, -2)
  t.mark:SetPoint("BOTTOMRIGHT", -2, 2)
  ns.MarginUI.onTheme(function()
    t.edge:SetColorTexture(ns.MarginUI.rgb("btnHot", 1))
    t.hole:SetColorTexture(ns.MarginUI.rgb("navy", 1))
    t.mark:SetVertexColor(ns.MarginUI.rgb("goldHi", 1))
  end)
  return t
end
HR.tickBox = tickBox   -- (also on a farm route's page)

local function set(f, t) ns.MarginUI.setText(f, t) end
local draw
-- what's kept free at the right of a name: "need 16", its number and its price; or a rank's price and "Use this"
local ITEM_R, RANK_R = 99 + 34 + 7 + 46 + 13, 82 + 82 + 6

-- What a list was before Reset or a friend's list replaced it (HR.undo). Any change made after that keeps itself: the
-- step back is gone, so Undo can never throw newer work away.
local before
local function edited(k) if before and before.k == k then before = nil end end
-- A number being typed: kept with Enter or by going on to anything else, dropped with Esc. Emptied, it's worked out from
-- the raid's length again. p.editing = { box, k (the spec), orig, was }
local function finish(p, drop)
  local e = p.editing
  if not e then return end
  p.editing = false
  if not drop then
    local v = tonumber(e.box:GetText() or "") or 0
    if v ~= e.was then
      edited(e.k)
      changes(e.k, true).n[e.orig] = v > 0 and math.min(999, math.floor(v)) or nil
      tidy(e.k)
    end
  end
  e.box:ClearFocus()
end
HR.finish = finish
local function toggleRow(p, x)
  finish(p)
  local k = key(p.spec)
  local c = changes(k, true)
  edited(k)
  if x.on then c.off[x.orig] = true else c.off[x.orig] = nil end
  tidy(k)
  HB.refresh()
end
local function useRank(p, x, id)
  finish(p)
  local k = key(p.spec)
  edited(k)
  local c = changes(k, true)
  for _, o in ipairs(HR.lines(p.spec)) do   -- that rank is also an item of your own: one row, both amounts
    if o.own and o.id == id and o.orig ~= x.orig then
      c.n[x.orig] = math.min(999, x.n + (o.on and o.n or 0))
      HR.dropItem(p.spec, o.orig)
      c = changes(k, true)
      break
    end
  end
  c.sw[x.orig] = id ~= x.orig and id or nil
  tidy(k)
  HB.refresh()
end
-- One of your own items: put on a spec's list (or ticked again if it's there), and taken off for good.
function HR.addItem(spec, id)
  local k = key(spec)
  local c = changes(k, true)
  for _, x in ipairs(HR.lines(spec)) do
    if x.id == id or x.orig == id then   -- (its lower rank was in use: this one again)
      edited(k)
      if x.id ~= id then c.sw[x.orig] = nil end
      c.off[x.orig] = nil
      tidy(k)
      return false
    end
  end
  edited(k)
  c.add[#c.add + 1] = id
  return true
end
function HR.dropItem(spec, id)
  local k = key(spec)
  local c = changes(k, true)
  edited(k)
  for i = #c.add, 1, -1 do if c.add[i] == id then table.remove(c.add, i) end end
  c.off[id], c.n[id], c.sw[id] = nil, nil, nil
  tidy(k)
end
-- One step back after Reset or a friend's list, until you log out.
function HR.remember(k)
  local function copy(t) if type(t) ~= "table" then return t end local o = {} for a, b in pairs(t) do o[a] = copy(b) end return o end
  before = { k = k, c = copy(saved().c[k]) }
end
function HR.canUndo(k) return before ~= nil and before.k == k end
function HR.undo()
  if not before then return end
  saved().c[before.k] = before.c
  before = nil
end

local function opens(x) return #x.ranks > 1 or x.own end   -- has something under it
local function numberBox(p, b)
  local e = CreateFrame("EditBox", nil, b)
  e:SetSize(34, 20)
  e:SetAutoFocus(false)
  e:SetFontObject(ChatFontNormal or GameFontHighlight)
  if ns.MARGIN_TEXT_FONT then e:SetFont(ns.MARGIN_TEXT_FONT, 12, "") end
  e:SetJustifyH("CENTER")
  e:SetNumeric(true)
  e:SetMaxLetters(3)
  e.edge = e:CreateTexture(nil, "BACKGROUND")
  e.edge:SetAllPoints()
  e.hole = e:CreateTexture(nil, "BORDER")
  e.hole:SetPoint("TOPLEFT", 1, -1)
  e.hole:SetPoint("BOTTOMRIGHT", -1, 1)
  local function look(hot) e.edge:SetColorTexture(ns.MarginUI.rgb(hot and "goldHi" or "btnHot", 1)) end
  ns.MarginUI.onTheme(function() look(false) e.hole:SetColorTexture(ns.MarginUI.rgb("navy", 1)) end)
  e:SetScript("OnEditFocusGained", function(self)
    finish(p)
    if not b.x then return end
    p.editing = { box = self, k = key(p.spec), orig = b.x.orig, was = b.x.n }
    look(true)
    self:HighlightText()
  end)
  e:SetScript("OnEditFocusLost", function(self)
    look(false)
    self:HighlightText(0, 0)
    if p.editing and p.editing.box == self then finish(p) HB.refresh() end
  end)
  e:SetScript("OnEnterPressed", function() finish(p) HB.refresh() end)
  e:SetScript("OnEscapePressed", function() finish(p, true) HB.refresh() end)
  e:SetScript("OnEnter", function() look(true) end)
  e:SetScript("OnLeave", function(self) look(p.editing and p.editing.box == self) end)
  return e
end

-- What an item does and how it stands, under the mouse: the list has no room for it beside your bag.
local function tell(owner, x, rank)
  local id = rank or x.id
  local it = info(id)
  GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
  GameTooltip:SetText(it[1], 1, 1, 1)
  if it[3] ~= "" then GameTooltip:AddLine(it[3], ns.MarginUI.rgb("grey")) end
  if not rank then
    GameTooltip:AddLine(x.short == 0 and GREEN .. "You have " .. x.have .. ", and bring " .. x.n .. "|r"
      or RED .. "Need " .. x.short .. " more|r" .. grey(", you have " .. x.have .. " of " .. x.n))
  end
  local c = unitPrice(id)
  GameTooltip:AddLine(it[6] ~= 1 and c and coins(c) .. grey(" each") or grey(whyNoPrice(id, it)))
  GameTooltip:Show()
end

-- ---------------------------------------------------------------- your bag (Zach, 12/28/2026: "beside the list", "more
-- obvious something is missing"): a place for everything ticked, in the list's order. In full colour once you have it all;
-- dim and red with how many you still need until then, filled from the bottom with the share you have.
local function smaller(fs, on)
  on = on and true or false
  if fs.small == on then return end
  fs.small = on
  if ns.MARGIN_TEXT_FONT then fs:SetFont(ns.MARGIN_TEXT_FONT, on and 11 or 12, "") end
end
local GRID = { { 12, 3, 51, 6 }, { 24, 4, 36, 7 }, { 48, 6, 23, 5 } }   -- up to how many, in a row, their size, the gap
local function lightSlot(p, x)   -- the one that belongs to the row under the mouse
  for _, s in ipairs(p.slots) do s.hot:SetShown(x ~= nil and s.x ~= false and s.x.orig == x.orig) end
end
-- The mouse over a row or a place in the bag (b), or off it again. Asked again after a redraw: the item under a mouse that
-- stayed put may be another one by then.
local function over(p, b)
  p.over = b and b:IsShown() and b.x and (b.kind == "item" or b.kind == "rank") and b or false
  lightSlot(p, p.over and b.x or nil)
  if p.over then tell(b, b.x, b.rank) else GameTooltip:Hide() end
end
local function buildBag(p)
  p.over = false
  p.bag = HB.panel(p, LIST_W + HB.GAP, 94, BAG_W, PH - 94 - 36, "Your bag")
  p.slots = {}
  p.bag.hint = text(p.bag, 11, "grey")   -- (a small place has no room for the word)
  p.bag.hint:SetPoint("BOTTOMLEFT", 13, 13)
  p.bag.hint:SetText("Red: how many you still need")
end
local function newSlot(p)
  local s = CreateFrame("Button", nil, p.bag)
  s.edge = s:CreateTexture(nil, "BACKGROUND")
  s.edge:SetAllPoints()
  s.hole = s:CreateTexture(nil, "BORDER")
  s.dim = s:CreateTexture(nil, "ARTWORK", nil, 1)
  s.dim:SetDesaturated(true)
  s.dim:SetVertexColor(0.42, 0.42, 0.42)
  s.fill = s:CreateTexture(nil, "ARTWORK", nil, 2)
  s.tag = s:CreateTexture(nil, "ARTWORK", nil, 3)
  s.tag:SetPoint("TOPLEFT")
  s.tag:SetPoint("TOPRIGHT")
  s.tag:SetColorTexture(1, 0.482, 0.482, 1)
  s.need = text(s, 11)
  s.need:SetPoint("CENTER", s.tag, "CENTER", 0, 0)
  s.shade = s:CreateTexture(nil, "ARTWORK", nil, 3)
  s.shade:SetPoint("BOTTOMRIGHT", -2, 2)
  s.shade:SetColorTexture(0.05, 0.06, 0.1, 0.85)
  s.check = s:CreateTexture(nil, "OVERLAY")
  s.check:SetTexture(ns.MarginUI.MEDIA .. "Check")
  s.check:SetVertexColor(0.447, 0.839, 0.561)
  s.check:SetPoint("CENTER", s.shade, "CENTER", 0, 0)
  s.hot = s:CreateTexture(nil, "OVERLAY")
  s.hot:SetAllPoints()
  s.hot:SetColorTexture(1, 1, 1, 0.14)
  s.hot:Hide()
  s.x, s.kind, s.rank = false, "item", false
  s:SetScript("OnEnter", function(self)
    if not self.x then return end
    over(p, self)
  end)
  s:SetScript("OnLeave", function() over(p) end)
  s:SetScript("OnClick", function(self)   -- its ranks open in the list
    if not (self.x and opens(self.x)) then return end
    finish(p)
    ns.MarginUI.click()
    p.open = not sameRow(p, self.x) and self.x.orig or false
    p.follow = p.open
    HB.refresh()
  end)
  p.slots[#p.slots + 1] = s
  return s
end
local function drawBag(p, rows)
  local on, missing = {}, 0
  for _, x in ipairs(rows) do
    if x.on then
      on[#on + 1] = x
      if x.short > 0 then missing = missing + 1 end
    end
  end
  local g = GRID[#GRID]
  for i = #GRID, 1, -1 do if #on <= GRID[i][1] then g = GRID[i] end end
  local many, size, gap = g[2], g[3], g[4]
  local navy = { ns.MarginUI.rgb("navy", 1) }
  for i = 1, math.max(#p.slots, math.min(#on, g[1])) do
    local s, x = p.slots[i] or newSlot(p), i <= g[1] and on[i] or false
    s.x = x
    s:SetShown(x ~= false)
    if x then
      local full = x.short == 0
      s:SetSize(size, size)
      s:ClearAllPoints()
      s:SetPoint("TOPLEFT", 13 + (i - 1) % many * (size + gap), -34 - math.floor((i - 1) / many) * (size + gap))
      local w = full and 1 or 2
      if full then s.edge:SetColorTexture(ns.MarginUI.rgb("btnHot", 1)) else s.edge:SetColorTexture(1, 0.482, 0.482, 1) end
      s.hole:ClearAllPoints()
      s.hole:SetPoint("TOPLEFT", w, -w)
      s.hole:SetPoint("BOTTOMRIGHT", -w, w)
      s.hole:SetColorTexture(navy[1], navy[2], navy[3], 1)
      local pic, k, share = IT.iconFor(x.id, x.it[1]), size - 2 * w, math.min(1, x.have / x.n)
      s.dim:SetTexture(pic)
      s.dim:SetTexCoord(0.07, 0.93, 0.07, 0.93)
      s.dim:SetPoint("TOPLEFT", w, -w)
      s.dim:SetSize(k, k)
      s.dim:SetShown(share < 1)
      local band = size > 40 and 16 or 12
      if not full then share = share * (size - band - w) / k end   -- (of what shows under the red band, or half looks like most)
      s.fill:SetTexture(pic)
      s.fill:ClearAllPoints()
      s.fill:SetPoint("BOTTOMLEFT", w, w)
      s.fill:SetSize(k, math.max(1, k * share))
      s.fill:SetTexCoord(0.07, 0.93, 0.93 - 0.86 * share, 0.93)
      s.fill:SetShown(share > 0)
      s.tag:SetShown(not full)
      s.need:SetShown(not full)
      if not full then
        s.tag:SetHeight(band)
        s.need:SetTextColor(navy[1], navy[2], navy[3])
        set(s.need, (size > 40 and "need " or "") .. x.short)
      end
      local mark = size > 40 and 16 or 10
      s.shade:SetSize(mark, mark)
      s.check:SetSize(mark - 4, mark - 4)
      s.shade:SetShown(full)
      s.check:SetShown(full)
    end
  end
  p.bag.hint:SetShown(size <= 40 and missing > 0)
  set(p.bag.note, #on == 0 and "" or missing == 0 and GREEN .. "All packed|r" or RED .. missing .. " missing|r")
end

local function buildRows(p)
  p.rows = {}
  for i = 1, ROWS do
    local b = CreateFrame("Button", nil, p.box)
    b:SetHeight(ROW)
    b:SetPoint("TOPLEFT", 4, -32 - (i - 1) * ROW)
    b:SetPoint("TOPRIGHT", -4, -32 - (i - 1) * ROW)
    b.back = b:CreateTexture(nil, "BACKGROUND")
    b.back:SetAllPoints()
    b.inner = b:CreateTexture(nil, "BACKGROUND")     -- the ranks, set in under their row
    b.inner:SetPoint("TOPLEFT", 32, 0)
    b.inner:SetPoint("BOTTOMRIGHT")
    ns.MarginUI.onTheme(function()
      b.back:SetColorTexture(ns.MarginUI.rgb("btn", 0.7))
      b.inner:SetColorTexture(ns.MarginUI.rgb("navy", 0.8))
    end)
    b.back:Hide()
    b.inner:Hide()
    b.tick = tickBox(b)
    b.tick:SetScript("OnClick", function() if b.x then ns.MarginUI.click() toggleRow(p, b.x) end end)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetSize(18, 18)
    b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    b.name = text(b, 12)
    b.value = text(b, 12, nil, "RIGHT")
    b.value:SetPoint("RIGHT", -9, 0)
    b.num = numberBox(p, b)
    b.num:SetPoint("RIGHT", -99, 0)
    b.mid = text(b, 12, nil, "RIGHT")       -- "4 of", "have 6" before the number; a rank's price
    b.sep = b:CreateTexture(nil, "ARTWORK") -- "Left out"
    b.sep:SetHeight(1)
    b.sep:SetPoint("TOPLEFT", 9, -3)
    b.sep:SetPoint("TOPRIGHT", -9, -3)
    ns.MarginUI.onTheme(function() b.sep:SetColorTexture(ns.MarginUI.rgb("btnHot", 0.7)) end)
    b.head = text(b, 10, "grey")
    b.head:SetPoint("LEFT", 9, -3)
    ns.MarginUI.sectionLabel(b.head, 10)
    b.head:SetText("Left out")
    b.more = text(b, 12, "grey")            -- there are ranks under it
    b.use = HB.link(b, "Use this", function() if b.x and b.rank then ns.MarginUI.click() useRank(p, b.x, b.rank) end end)
    b.use:SetPoint("RIGHT", -9, 0)
    b.out = HB.link(b, "Remove from this list", function()   -- the last line of an open item of your own
      if b.x then ns.MarginUI.click() finish(p) p.open = false HR.dropItem(p.spec, b.x.orig) HB.refresh() end
    end)
    b.out:SetPoint("LEFT", 42, 0)
    b:SetScript("OnEnter", function(self)
      if self.kind == "item" and opens(self.x) then self.back:Show() end
      over(p, self)
    end)
    b:SetScript("OnLeave", function(self)
      if not (self.x and sameRow(p, self.x)) then self.back:Hide() end
      over(p)
    end)
    b:SetScript("OnClick", function(self)
      if self.kind ~= "item" or not self.x then return end
      finish(p)
      if not opens(self.x) then HB.refresh() return end
      ns.MarginUI.click()
      p.open = not sameRow(p, self.x) and self.x.orig or false
      p.follow = p.open
      HB.refresh()
    end)
    b.kind, b.x, b.rank = false, false, false
    b:Hide()
    p.rows[i] = b
  end
  ns.MarginController.list(p.rows, function() return p.rows end, function(d)
    local to = math.max(1, math.min(p.first + d, #p.list - ROWS + 1))
    if to == p.first then return false end
    finish(p)
    p.first = to
    draw(p)
    return true
  end)
  p.box:EnableMouseWheel(true)
  p.box:SetScript("OnMouseWheel", function(_, d)
    if #p.list <= ROWS then return end
    local typed = p.editing
    finish(p)
    p.first = p.first - d * 3
    if typed then HB.refresh() else draw(p) end
  end)
end

-- One line of the list: an item, a rank of the open item, or the open item's last line.
local function paintRow(p, b, e)
  local x = e.x
  b.kind, b.x, b.rank = e.kind, x, e.rank or false
  local item, rank, more = e.kind == "item", e.kind == "rank", e.kind == "more"
  b.sep:SetShown(e.kind == "head")
  b.head:SetShown(e.kind == "head")
  b.num:SetShown(item)
  b.more:SetShown(item and opens(x))
  b.tick:SetShown(item)
  b.icon:SetShown(item or rank)
  b.name:SetShown(item or rank)
  b.value:SetShown(item or rank)
  b.mid:SetShown(item or rank)
  b.out:SetShown(more)
  b.use:SetShown(rank and e.rank ~= x.id)
  b.inner:SetShown(rank or more)
  b.back:SetShown(item and opens(x) and (sameRow(p, x) or (b.IsMouseOver and b:IsMouseOver() == true)))
  if not (item or rank) then return end
  local id = item and x.id or e.rank
  local it = info(id)
  b.icon:ClearAllPoints()
  b.icon:SetPoint("LEFT", item and 34 or 42, 0)
  b.icon:SetTexture(IT.iconFor(id, it[1]))
  b.icon:SetAlpha(item and not x.on and 0.4 or 1)
  b.name:ClearAllPoints()
  b.name:SetPoint("LEFT", item and 60 or 68, 0)
  b.name:SetPoint("RIGHT", -(rank and RANK_R or ITEM_R), 0)
  b.mid:ClearAllPoints()
  if rank then b.mid:SetPoint("RIGHT", -82, 0) else b.mid:SetPoint("RIGHT", b.num, "LEFT", -7, 0) end
  local effect = it[3] ~= "" and (S("grey") .. "  " .. it[3] .. "|r") or ""
  if rank then
    set(b.name, HB.firstFit(LIST_W - 8 - 68 - RANK_R, it[1] .. effect, it[1]))
    local c = price(id)
    set(b.mid, c and (coins(c) .. grey(" each")) or grey(whyNoPrice(id, it)))
    set(b.value, id == x.id and grey("in use") or "")
    return
  end
  b.tick.mark:SetShown(x.on)
  local quiet = not x.on or x.short == 0
  local own, bare = x.own and S("goldHi") .. "  yours|r" or "", quiet and grey(it[1]) or it[1]
  local full = HB.firstFit(LIST_W - 8 - 60 - ITEM_R, bare .. effect .. own, bare .. own, bare)   -- (its effect goes before it's cut)
  set(b.name, full)
  b.name:SetAlpha(x.on and 1 or 0.6)
  if opens(x) then   -- right behind the words (they're cut before the number)
    b.more:ClearAllPoints()
    b.more:SetPoint("LEFT", 60 + math.min(HB.wide(full), LIST_W - 8 - 60 - ITEM_R) + 7, 0)
    set(b.more, (sameRow(p, x) and S("goldHi") or S("grey")) .. ">|r")
  end
  if not (p.editing and p.editing.box == b.num) then
    if b.num:GetText() ~= tostring(x.n) then b.num:SetText(tostring(x.n)) b.num:SetCursorPosition(0) end
  end
  b.num:SetAlpha(x.on and 1 or 0.45)
  smaller(b.value, x.on and x.short > 0 and not x.unit)   -- ("can't be traded" beside its number)
  if not x.on then
    set(b.mid, "")
    set(b.value, "")
  elseif x.short == 0 then
    set(b.mid, GREEN .. "have " .. x.have .. "|r")
    set(b.value, grey("-"))
  else
    set(b.mid, RED .. "need " .. x.short .. "|r")
    set(b.value, x.unit and coins(x.unit * x.short) or grey(whyNoPrice(id, it)))
  end
end
function draw(p)
  local n = #p.list
  p.first = math.max(1, math.min(p.first, n - ROWS + 1))
  for i, b in ipairs(p.rows) do
    local e = p.list[p.first + i - 1]
    if e then paintRow(p, b, e) b:Show() else b.kind, b.x = false, false b:Hide() end
  end
  if p.over then over(p, p.over) end
  set(p.scroll, n > ROWS and (p.first .. "-" .. math.min(n, p.first + ROWS - 1) .. " of " .. n) or "")
end

-- Raid length: a slider in half hours, as on the site (Zach, 12/21/2026). The counts and the cost follow it while it
-- moves; nothing is redrawn until it reaches another half hour, and it only watches the mouse while you hold it.
local SLIDE = 96
local function setHours(h)
  h = math.max(MIN_H, math.min(MAX_H, math.floor(h * 2 + 0.5) / 2))
  if h == hours() then return end
  saved().hours = h
  HB.refresh()
end
local function slider(parent)
  local s = CreateFrame("Frame", nil, parent)
  s:SetSize(SLIDE, 14)
  s:EnableMouse(true)
  s:EnableMouseWheel(true)
  ns.MarginUI.pad(s, 6)
  s.track = s:CreateTexture(nil, "BORDER")
  s.track:SetHeight(4)
  s.track:SetPoint("LEFT")
  s.track:SetPoint("RIGHT")
  s.fill = s:CreateTexture(nil, "ARTWORK")
  s.fill:SetHeight(4)
  s.fill:SetPoint("LEFT")
  s.knob = s:CreateTexture(nil, "OVERLAY")
  s.knob:SetSize(8, 14)
  ns.MarginUI.onTheme(function()
    s.track:SetColorTexture(ns.MarginUI.rgb("btnHot", 1))
    s.fill:SetColorTexture(ns.MarginUI.rgb("gold", 1))
    s.knob:SetColorTexture(ns.MarginUI.rgb("goldHi", 1))
  end)
  function s.show(h)
    local x = (h - MIN_H) / (MAX_H - MIN_H) * (SLIDE - 8)
    s.fill:SetWidth(math.max(1, x))
    s.knob:ClearAllPoints()
    s.knob:SetPoint("LEFT", x, 0)
  end
  local function follow()
    local x = GetCursorPosition() / (s:GetEffectiveScale() or 1) - (s:GetLeft() or 0)
    setHours(MIN_H + (x - 4) / (SLIDE - 8) * (MAX_H - MIN_H))
  end
  local function stop() s:SetScript("OnUpdate", nil) end
  s:SetScript("OnMouseDown", function() follow() s:SetScript("OnUpdate", follow) end)
  s:SetScript("OnMouseUp", stop)
  s:SetScript("OnHide", stop)   -- the window closed while it was held
  s:SetScript("OnMouseWheel", function(_, d) setHours(hours() + d * 0.5) end)
  ns.MarginController.slider(s, function(d) setHours(hours() + d * 0.5) end)
  return s
end
local function pickSpec(p, s)
  finish(p)
  if HR.hideWindows then HR.hideWindows() end
  saved().who[who()] = key(s)
  p.open, p.first, p.choosing = false, 1, false
  HB.refresh()
end

HB.add("trade", { key = "raid", label = "Raid supplies", feature = "raid", build = function(p)
  p.first, p.list, p.choosing, p.open, p.follow, p.added, p.spec, p.editing = 1, {}, false, false, false, false, false, false
  p.chips = {}
  p.another = HB.link(p, "Another class", function() finish(p) p.choosing = not p.choosing HB.refresh() end)
  p.another:SetPoint("TOPRIGHT", 0, -3)
  p.h = HB.head(p, 40)
  p.hint = text(p, 12, "grey")   -- beside the spec's name, on its line (Zach, 12/22/2026)
  p.box = HB.panel(p, 0, 94, LIST_W, PH - 94 - 36, "What to bring")
  buildBag(p)
  p.scroll = text(p.box, 11, "grey")
  p.scroll:SetPoint("LEFT", p.box.label, "RIGHT", 12, 0)
  -- raid length, at the panel's right
  p.len = text(p.box, 12, "white", "RIGHT")
  p.len:SetWidth(62)
  p.len:SetPoint("TOPRIGHT", -12, -10)
  p.slide = slider(p.box)
  p.slide:SetPoint("RIGHT", p.len, "LEFT", -6, 0)
  p.lenLabel = text(p.box, 12, "grey", "RIGHT")
  p.lenLabel:SetPoint("RIGHT", p.slide, "LEFT", -11, 0)
  p.lenLabel:SetText("Raid length")
  buildRows(p)
  p.new = HB.link(p.box, "+ Add an item", function() finish(p) HB.refresh() if p.spec then HR.openAdd(p.spec) end end)
  p.new:SetPoint("BOTTOMLEFT", 13, 9)
  p.ask = HB.link(p.box, "Ask someone to craft", function() finish(p) HB.refresh() if p.spec then ns.MarginRequests.openAsk(p.spec) end end)
  p.ask:SetPoint("BOTTOMRIGHT", -13, 9)
  -- another class: every class and its specs, in the same panel's place
  p.pick = HB.panel(p, 0, 94, PW, PH - 94 - 36, "Pick a class")
  p.K = HB.rows(p.pick, { valueW = 10, midW = 10 })
  p.pick:Hide()
  p.none = text(p, 12, "grey")
  p.none:SetPoint("TOPLEFT", 3, -100)
  p.none:SetWidth(PW - 6)
  p.none:SetWordWrap(true)
  -- the bottom: one gold button, and putting a changed list back
  p.add = HB.button(p, "Add what's missing to shopping list", function()
    if not p.spec then return end
    finish(p)
    local part, wants = "raid:" .. key(p.spec), HR.wants(p.spec, HR.lines(p.spec))
    if p.added and ns.MarginShop.partDone(part, wants) then HB.go("list") return end   -- (a number just typed goes on it first)
    ns.MarginShop.setPart(part, wants)
    HB.refresh()
  end, true)
  p.copy = HB.button(p, "Copy list", function() finish(p) HB.refresh() if p.spec then HR.openCopy(p.spec) end end)
  p.reset = HB.button(p, "Reset", function()
    if not p.spec then return end
    finish(p, true)
    HR.remember(key(p.spec))
    saved().c[key(p.spec)] = nil
    p.open = false
    HB.refresh()
  end)
  p.undo = HB.button(p, "Undo", function() finish(p, true) HR.undo() p.open = false HB.refresh() end)
  p:HookScript("OnHide", function() finish(p) if HR.hideWindows then HR.hideWindows() end end)   -- another page: its small windows go too
  p.foot = text(p, 12, "grey", "RIGHT")
  p.foot:SetPoint("BOTTOMRIGHT", -3, 12)
end, refresh = function(p, _, fresh)
  local r = data()
  if fresh then p.choosing = false end
  local spec = HR.spec()
  p.spec = spec
  local ok = r ~= nil and spec ~= nil
  p.box:SetShown(ok and not p.choosing)
  p.bag:SetShown(ok and not p.choosing)
  p.pick:SetShown(ok and p.choosing)
  p.another:SetShown(ok)
  p.none:SetText(ok and "" or "The raid lists come with the next price update.")
  if not ok then
    for _, b in ipairs(p.chips) do b:Hide() end
    p.add:Hide() p.copy:Hide() p.reset:Hide() p.undo:Hide() p.hint:SetText("") p.foot:SetText("")
    p.h.set("Raid", "What a raid night takes, by class and spec", "", "")
    return
  end
  set(p.another.text, p.choosing and "Back" or "Another class")
  ns.MarginUI.refit(p.another)
  -- the class's specs, at the right of the tabs, in front of Another class
  local x, wide = 0, 0
  for _, s in ipairs(r.specs) do
    if s[1] == spec[1] then
      x = x + 1
      local b = p.chips[x]
      if not b then
        b = HB.pick(p, nil, 24)
        b:SetScript("OnClick", function(self) ns.MarginUI.click() pickSpec(p, self.spec) end)
        if x > 1 then ns.MarginUI.after(b, p.chips[x - 1]) end
        p.chips[x] = b
      end
      b.spec = s
      set(b.text, s[2])
      ns.MarginUI.refit(b)
      b.pick(s == spec)
      b:Show()
      wide = wide + b:GetWidth() - (x > 1 and ns.MarginUI.overlap(b) or 0)
    end
  end
  for i = x + 1, #p.chips do p.chips[i]:Hide() end
  if x > 0 then
    p.chips[1]:ClearAllPoints()
    p.chips[1]:SetPoint("TOPLEFT", PW - p.another:GetWidth() - 14 - wide, -1)
  end

  local rows = HR.lines(spec)
  local any = false
  for _, e in ipairs(rows) do any = any or e.on end
  local ah = house() ~= nil and any
  p.h.set(spec[2] .. " " .. spec[1],
    not house() and "Pick your auction house at the top for prices."
      or not any and "Nothing is ticked. Tick what you want to bring."
      or "A full night: about " .. coins(rows.total) .. (rows.flasks > 0 and (" \194\183 " .. coins(rows.total - rows.flasks) .. " without the flasks") or ""),
    ah and (rows.short > 0 and coins(rows.left) or GREEN .. "Ready|r") or "", ah and (rows.short > 0 and "left to buy" or "you have everything") or "")
  -- how it works, in what's left between the name and the number
  local ranks, room = false, HB.wide(ah and (rows.short > 0 and coins(rows.left) or "Ready") or "", 26)
  for _, e in ipairs(rows) do ranks = ranks or #e.ranks > 1 end
  local wide = HB.wide(spec[2] .. " " .. spec[1], 20)
  p.hint:ClearAllPoints()
  p.hint:SetPoint("BOTTOMLEFT", p.h.name, "BOTTOMLEFT", wide + 12, 2)
  set(p.hint, p.choosing and "" or HB.firstFit(PW - 6 - wide - 12 - room - 16,
    ranks and "Click an item for lower ranks, or a number to change it." or "Click a number to change it.",
    ranks and "Click an item for ranks, a number to change it." or "", "Click a number to change it.", ""))
  local changed = saved().c[key(spec)] ~= nil
  local wants = HR.wants(spec, rows)
  local list = ns.MarginUI.on("ah")
  p.added = ns.MarginShop.partDone and ns.MarginShop.partDone("raid:" .. key(spec), wants) or false
  p.add:SetShown(list and not p.choosing and (rows.short > 0 or p.added))
  if p.add:IsShown() then
    set(p.add.text, p.added and "Open your shopping list" or "Add what's missing to shopping list")
    ns.MarginUI.refit(p.add)
  end
  local any = false
  for _, e in ipairs(rows) do any = any or e.on end
  p.copy:SetShown(any and not p.choosing)
  p.reset:SetShown(changed and not p.choosing)
  p.undo:SetShown(HR.canUndo(key(spec)) and not p.choosing)
  local last, used = nil, 0
  for _, b in ipairs({ p.add, p.copy, p.reset, p.undo }) do
    b:ClearAllPoints()
    if b:IsShown() then
      if last then ns.MarginUI.after(b, last) else ns.MarginUI.alone(b) b:SetPoint("BOTTOMLEFT", 0, 6) end
      last, used = b, used + b:GetWidth()
    end
  end
  local none = rows.none .. (rows.none == 1 and " item" or " items") .. " without a price"
  set(p.foot, p.choosing and "" or p.added and HB.firstFit(PW - used - 16, "On your shopping list", "")
    or ah and rows.none > 0 and HB.firstFit(PW - used - 16, none .. ", so not counted", none, "") or "")

  if p.choosing then
    local classes, by = {}, {}
    for _, s in ipairs(r.specs) do
      if not by[s[1]] then by[s[1]] = { s } classes[#classes + 1] = s[1] else table.insert(by[s[1]], s) end
    end
    table.sort(classes)
    local out = {}
    for _, c in ipairs(classes) do
      local names = {}
      for _, s in ipairs(by[c]) do names[#names + 1] = s[2] end
      out[#out + 1] = { name = c, sub = table.concat(names, ", "), go = function() pickSpec(p, by[c][1]) end }
    end
    p.K.set(out, true)
    return
  end
  local h = hours()
  p.slide.show(h)
  p.ask:SetShown(ns.MarginRequests ~= nil and ns.MarginRequests.on())
  set(p.len, (h == math.floor(h) and string.format("%d", h) or string.format("%.1f", h)) .. (h == 1 and " hour" or " hours"))
  p.list = {}
  local from, to
  local function put(e)
    p.list[#p.list + 1] = { kind = "item", x = e }
    if sameRow(p, e) and opens(e) then
      from = #p.list
      if #e.ranks > 1 then for _, id in ipairs(e.ranks) do p.list[#p.list + 1] = { kind = "rank", x = e, rank = id } end end
      if e.own then p.list[#p.list + 1] = { kind = "more", x = e } end
      to = #p.list
    end
  end
  for _, e in ipairs(rows) do if e.on then put(e) end end
  local off = false
  for _, e in ipairs(rows) do
    if not e.on then
      if not off then off = true p.list[#p.list + 1] = { kind = "head", x = false } end
      put(e)
    end
  end
  if p.follow and from then   -- just opened: all of it on screen
    if to > p.first + ROWS - 1 then p.first = to - ROWS + 1 end
    if from < p.first then p.first = from end
  end
  p.follow = false
  drawBag(p, rows)
  draw(p)
end })
