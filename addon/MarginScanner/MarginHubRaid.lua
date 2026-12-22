-- Margin Tools 2.0: the Raid page (Zach's mockup, 12/21/2026). What a raid night takes for a class and spec, less what
-- you already have, priced at your market: the same lists, effects and prices as margintools.app's Raid page, from the
-- price file (MarginPrices.raid, made by addon_raid in update_data.py).
--  * It opens on the character you're playing; which spec you last picked is kept per character.
--  * Changes (a lower rank, another count, left out) are kept per spec, like on the site.
--  * "Add what's missing" puts the full counts on the shopping list, which takes off what you have by itself. Pressed
--    again after a change it brings the list up to date instead of adding everything twice (MarginShop.setPart).

local HB = MarginHub
local HR = {}
MarginHubRaid = HR
local IT = MarginItems
local text, coins, S = HB.text, HB.coins, HB.S
local PW, PH = HB.PW, HB.PH
local GREEN = "|cff72d68f"
local ROW, ROWS = 28, 10
local MIN_H, MAX_H = 0.5, 12

local function gdb() return MarginGold and MarginGold.db and MarginGold.db() end
local function house() local d = gdb() return (d and d.house) or (MarginHouse and MarginHouse.detected) end
local function data() local r = MarginPrices and MarginPrices.raid return type(r) == "table" and r.specs and r.items and r or nil end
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
local function hours()
  local h, r = tonumber(saved().hours), data()
  h = h or (r and r.hours) or 4
  return math.max(MIN_H, math.min(MAX_H, h))
end
local function key(spec) return spec[1] .. "|" .. spec[2] end
local NONE = {}
local function changes(k, make)   -- a spec's own changes: off, n, sw (each by the list's own item)
  local c = saved().c
  if make then
    c[k] = type(c[k]) == "table" and c[k] or {}
    for _, f in ipairs({ "off", "n", "sw" }) do c[k][f] = c[k][f] or {} end
  end
  return c[k] or NONE
end
local function tidy(k)   -- a spec put back as it was keeps nothing
  local c = saved().c
  local x = c[k]
  if x and not next(x.off or NONE) and not next(x.n or NONE) and not next(x.sw or NONE) then c[k] = nil end
end
local function who() return (MarginBags and MarginBags.who and MarginBags.who()) or "?" end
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
-- How many of one the night takes, as the site counts it (raidLines in app.js): your own count, else a fixed count
-- scaled to the raid's length, else the length divided by how long it lasts.
local function count(it, fixed, weapons, mine)
  if mine and mine > 0 then return mine end
  local r = data()
  if fixed > 0 then return math.max(1, math.ceil(fixed * hours() / (r.hours or 4) - 1e-9)) end
  if it[4] > 0 then return math.ceil(hours() * 60 / it[4] - 1e-9) * math.max(weapons, 1) end
  return 1
end
-- rows: { orig, id, it, n, have, short, unit, on, bound, ranks }, and the totals in copper.
function HR.lines(spec)
  local r = data()
  local out, seen = { total = 0, flasks = 0, left = 0, short = 0, none = 0 }, {}
  if not (r and spec) then return out end
  local c = changes(key(spec))
  for _, e in ipairs(spec[4]) do
    local orig = e[1]
    local id = c.sw and c.sw[orig] or orig
    if not r.items[id] then id = orig end   -- a rank the newest file no longer has
    local it = r.items[id]
    if it and not seen[id] then
      seen[id] = true
      local x = { orig = orig, id = id, it = it, bound = it[6] == 1, on = not (c.off and c.off[orig]), ranks = {} }
      x.n = count(it, e[2] or 0, e[3] or 1, c.n and c.n[orig])
      x.have = MarginShop and MarginShop.owned and MarginShop.owned(id) or 0
      x.short = math.max(0, x.n - x.have)
      x.unit = not x.bound and price(id) or nil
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
  return out
end
-- What goes on the shopping list for a spec: the full count of everything you're short of (the list takes off what you
-- have), and of what this spec already put there, so something you've just bought doesn't drop off it.
function HR.wants(spec, rows)
  local on = MarginShop.part and MarginShop.part("raid:" .. key(spec)) or NONE
  local out = {}
  for _, x in ipairs(rows) do
    if x.on and not x.bound and (x.short > 0 or on[x.id]) then out[#out + 1] = { x.id, x.n } end
  end
  return out
end

-- ---------------------------------------------------------------- the page
local function small(parent, label, onClick)   -- the - and + beside a number
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(20, 20)
  b.fill = MarginUI.pill(b, false)
  b.text = text(b, 13, "goldHi", "CENTER")
  b.text:SetPoint("CENTER", 0, 0)
  b.text:SetText(label)
  b:SetScript("OnEnter", function() b.text:SetTextColor(1, 1, 1) end)
  b:SetScript("OnLeave", function() b.text:SetTextColor(MarginUI.rgb("goldHi")) end)
  b:SetScript("OnClick", onClick)
  MarginUI.press(b, b.text)
  MarginUI.pad(b, 3)
  return b
end
local function sameRow(p, x) return p.open == x.orig end

local function tickBox(b)
  local t = CreateFrame("Button", nil, b)
  t:SetSize(16, 16)
  t:SetPoint("LEFT", 9, 0)
  MarginUI.pad(t, 5)
  t.edge = t:CreateTexture(nil, "BORDER")
  t.edge:SetAllPoints()
  t.hole = t:CreateTexture(nil, "ARTWORK")
  t.hole:SetPoint("TOPLEFT", 1, -1)
  t.hole:SetPoint("BOTTOMRIGHT", -1, 1)
  t.mark = t:CreateTexture(nil, "OVERLAY")
  t.mark:SetTexture(MarginUI.MEDIA .. "Check")
  t.mark:SetPoint("TOPLEFT", 2, -2)
  t.mark:SetPoint("BOTTOMRIGHT", -2, 2)
  MarginUI.onTheme(function()
    t.edge:SetColorTexture(MarginUI.rgb("btnHot", 1))
    t.hole:SetColorTexture(MarginUI.rgb("navy", 1))
    t.mark:SetVertexColor(MarginUI.rgb("goldHi", 1))
  end)
  return t
end
HR.tickBox = tickBox   -- (also on a farm route's page)

local function set(f, t) MarginUI.setText(f, t) end
local draw

local function toggleRow(p, x)
  local k = key(p.spec)
  local c = changes(k, true)
  if x.on then c.off[x.orig] = true else c.off[x.orig] = nil end
  tidy(k)
  HB.refresh()
end
local function setCount(p, x, n)
  local k = key(p.spec)
  changes(k, true).n[x.orig] = math.max(1, math.min(999, n))
  HB.refresh()
end
local function useRank(p, x, id)
  local k = key(p.spec)
  local c = changes(k, true)
  c.sw[x.orig] = id ~= x.orig and id or nil
  c.n[x.orig] = c.n[x.orig]   -- (your own count stays)
  tidy(k)
  HB.refresh()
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
    MarginUI.onTheme(function()
      b.back:SetColorTexture(MarginUI.rgb("btn", 0.7))
      b.inner:SetColorTexture(MarginUI.rgb("navy", 0.8))
    end)
    b.back:Hide()
    b.inner:Hide()
    b.tick = tickBox(b)
    b.tick:SetScript("OnClick", function() if b.x then MarginUI.click() toggleRow(p, b.x) end end)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetSize(18, 18)
    b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    b.name = text(b, 12)
    b.value = text(b, 12, nil, "RIGHT")
    b.value:SetPoint("RIGHT", -9, 0)
    b.mid = text(b, 12, nil, "RIGHT")
    b.mid:SetPoint("RIGHT", -118, 0)
    b.use = HB.link(b, "Use this", function() if b.x and b.rank then MarginUI.click() useRank(p, b.x, b.rank) end end)
    b.use:SetPoint("RIGHT", -9, 0)
    -- the last line of an open row: leave it out, and how many
    b.out = HB.link(b, "Leave it out", function() if b.x then MarginUI.click() toggleRow(p, b.x) end end)
    b.out:SetPoint("LEFT", 42, 0)
    b.many = text(b, 12, "grey")
    b.many:SetPoint("LEFT", b.out, "RIGHT", 18, 0)
    b.many:SetText("How many")
    b.less = small(b, "-", function() if b.x then setCount(p, b.x, b.x.n - 1) end end)
    b.less:SetPoint("LEFT", b.many, "RIGHT", 10, 0)
    b.n = text(b, 12, "white", "CENTER")
    b.n:SetWidth(34)
    b.n:SetPoint("LEFT", b.less, "RIGHT", 2, 0)
    b.plus = small(b, "+", function() if b.x then setCount(p, b.x, b.x.n + 1) end end)
    b.plus:SetPoint("LEFT", b.n, "RIGHT", 2, 0)
    b:SetScript("OnEnter", function(self) if self.kind == "item" then self.back:Show() end end)
    b:SetScript("OnLeave", function(self) if not (self.x and sameRow(p, self.x)) then self.back:Hide() end end)
    b:SetScript("OnClick", function(self)
      if self.kind ~= "item" or not self.x then return end
      MarginUI.click()
      p.open = not sameRow(p, self.x) and self.x.orig or false
      p.follow = p.open
      HB.refresh()
    end)
    b.kind, b.x, b.rank = false, false, false
    b:Hide()
    p.rows[i] = b
  end
  p.box:EnableMouseWheel(true)
  p.box:SetScript("OnMouseWheel", function(_, d)
    if #p.list <= ROWS then return end
    p.first = p.first - d * 3
    draw(p)
  end)
end

-- One line of the list: an item, a rank of the open item, or the open item's last line.
local function paintRow(p, b, e)
  local x = e.x
  b.kind, b.x, b.rank = e.kind, x, e.rank or false
  local item, rank, more = e.kind == "item", e.kind == "rank", e.kind == "more"
  b.tick:SetShown(item)
  b.icon:SetShown(item or rank)
  b.name:SetShown(item or rank)
  b.value:SetShown(item or rank)
  b.mid:SetShown(item or rank)
  b.out:SetShown(more)
  b.many:SetShown(more)
  b.less:SetShown(more)
  b.n:SetShown(more)
  b.plus:SetShown(more)
  b.use:SetShown(rank and e.rank ~= x.id)
  b.inner:SetShown(not item)
  b.back:SetShown(item and (sameRow(p, x) or (b.IsMouseOver and b:IsMouseOver() == true)))
  if more then
    set(b.out.text, x.on and "Leave it out" or "Put it back")
    MarginUI.refit(b.out)
    set(b.n, tostring(x.n))
    return
  end
  local id = item and x.id or e.rank
  local it = data().items[id]
  b.icon:ClearAllPoints()
  b.icon:SetPoint("LEFT", item and 34 or 42, 0)
  b.icon:SetTexture(IT.iconFor(id, it[1]))
  b.icon:SetAlpha(item and not x.on and 0.4 or 1)
  b.name:ClearAllPoints()
  b.name:SetPoint("LEFT", item and 60 or 68, 0)
  b.name:SetPoint("RIGHT", -206, 0)
  local effect = it[3] ~= "" and (S("grey") .. "  " .. it[3] .. "|r") or ""
  if rank then
    set(b.name, it[1] .. effect)
    local c = price(id)
    set(b.mid, c and (coins(c) .. grey(" each")) or grey(noPrice(id, it)))
    set(b.value, id == x.id and grey("in use") or "")
    return
  end
  b.tick.mark:SetShown(x.on)
  local quiet = not x.on or x.short == 0
  set(b.name, (quiet and grey(it[1]) or it[1]) .. effect)
  if not x.on then
    set(b.mid, grey(tostring(x.n)))
    set(b.value, grey("left out"))
  elseif x.short == 0 then
    set(b.mid, GREEN .. "have " .. x.n .. "|r")
    set(b.value, grey("-"))
  else
    set(b.mid, (x.have > 0 and grey(x.have .. " of ") or "") .. x.n)
    set(b.value, x.unit and coins(x.unit * x.short) or grey(noPrice(id, it)))
  end
end
function draw(p)
  local n = #p.list
  p.first = math.max(1, math.min(p.first, n - ROWS + 1))
  for i, b in ipairs(p.rows) do
    local e = p.list[p.first + i - 1]
    if e then paintRow(p, b, e) b:Show() else b.kind, b.x = false, false b:Hide() end
  end
  set(p.scroll, n > ROWS and (p.first .. "-" .. math.min(n, p.first + ROWS - 1) .. " of " .. n .. " \194\183 scroll") or "")
end

-- Raid length: a slider in half hours, as on the site (Zach, 12/21/2026). The counts and the cost follow it while it
-- moves; nothing is redrawn until it reaches another half hour, and it only watches the mouse while you hold it.
local SLIDE = 150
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
  MarginUI.pad(s, 6)
  s.track = s:CreateTexture(nil, "BORDER")
  s.track:SetHeight(4)
  s.track:SetPoint("LEFT")
  s.track:SetPoint("RIGHT")
  s.fill = s:CreateTexture(nil, "ARTWORK")
  s.fill:SetHeight(4)
  s.fill:SetPoint("LEFT")
  s.knob = s:CreateTexture(nil, "OVERLAY")
  s.knob:SetSize(8, 14)
  MarginUI.onTheme(function()
    s.track:SetColorTexture(MarginUI.rgb("btnHot", 1))
    s.fill:SetColorTexture(MarginUI.rgb("gold", 1))
    s.knob:SetColorTexture(MarginUI.rgb("goldHi", 1))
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
  return s
end
local function pickSpec(p, s)
  saved().who[who()] = key(s)
  p.open, p.first, p.choosing = false, 1, false
  HB.refresh()
end

HB.add("raid", { key = "raid", label = "Raid", feature = "raid", build = function(p)
  p.first, p.list, p.choosing, p.open, p.follow, p.added, p.spec = 1, {}, false, false, false, false, false
  p.chips = {}
  p.another = HB.link(p, "Another class", function() p.choosing = not p.choosing HB.refresh() end)
  p.another:SetPoint("TOPRIGHT", -3, -4)
  p.h = HB.head(p, 40)
  p.box = HB.panel(p, 0, 94, PW, PH - 94 - 36, "What to bring")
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
    if p.added then HB.go("list") return end
    MarginShop.setPart("raid:" .. key(p.spec), HR.wants(p.spec, HR.lines(p.spec)))
    HB.refresh()
  end, true)
  p.add:SetPoint("BOTTOMLEFT", 0, 0)
  p.reset = HB.button(p, "Reset", function()
    if p.spec then saved().c[key(p.spec)] = nil p.open = false HB.refresh() end
  end)
  MarginUI.after(p.reset, p.add)
  p.foot = text(p, 12, "grey", "RIGHT")
  p.foot:SetPoint("BOTTOMRIGHT", -3, 6)
end, refresh = function(p, _, fresh)
  local r = data()
  if fresh then p.choosing = false end
  local spec = HR.spec()
  p.spec = spec
  local ok = r ~= nil and spec ~= nil
  p.box:SetShown(ok and not p.choosing)
  p.pick:SetShown(ok and p.choosing)
  p.another:SetShown(ok)
  p.none:SetText(ok and "" or "The raid lists come with the next price update.")
  if not ok then
    for _, b in ipairs(p.chips) do b:Hide() end
    p.add:Hide() p.reset:Hide() p.foot:SetText("")
    p.h.set("Raid", "What a raid night takes, by class and spec", "", "")
    return
  end
  -- the class's specs, as chips along the top
  local x = 0
  for _, s in ipairs(r.specs) do
    if s[1] == spec[1] then
      x = x + 1
      local b = p.chips[x]
      if not b then
        b = CreateFrame("Button", nil, p)
        b:SetHeight(26)
        b.fill = MarginUI.pill(b, false)
        b.text = text(b, 12, "grey")
        b.text:SetPoint("CENTER")
        b.on = false
        b:SetScript("OnEnter", function(self) self.text:SetTextColor(1, 1, 1) end)
        b:SetScript("OnLeave", function(self) if not self.on then self.text:SetTextColor(MarginUI.rgb("grey")) end end)
        b:SetScript("OnClick", function(self) MarginUI.click() pickSpec(p, self.spec) end)
        MarginUI.press(b, b.text)
        if x == 1 then b:SetPoint("TOPLEFT") else b:SetPoint("LEFT", p.chips[x - 1], "RIGHT", 4, 0) end
        p.chips[x] = b
      end
      b.spec, b.on = s, s == spec
      set(b.text, s[2])
      MarginUI.fit(b, b.text, 24, 40)
      MarginUI.paint(b.fill, b.on and "on" or "off")
      if b.on then b.text:SetTextColor(1, 1, 1) else b.text:SetTextColor(MarginUI.rgb("grey")) end
      b:Show()
    end
  end
  for i = x + 1, #p.chips do p.chips[i]:Hide() end
  set(p.another.text, p.choosing and "Back" or "Another class")
  MarginUI.refit(p.another)

  local rows = HR.lines(spec)
  local ah = house() ~= nil
  p.h.set(spec[2] .. " " .. spec[1],
    not ah and "Pick your auction house at the top for prices."
      or "A full night: about " .. coins(rows.total) .. (rows.flasks > 0 and (" \194\183 " .. coins(rows.total - rows.flasks) .. " without the flasks") or ""),
    ah and (rows.short > 0 and coins(rows.left) or GREEN .. "Ready|r") or "", ah and (rows.short > 0 and "left to buy" or "you have everything") or "")
  local changed = saved().c[key(spec)] ~= nil
  local wants = HR.wants(spec, rows)
  local list = MarginUI.on("ah")
  p.added = MarginShop.partDone and MarginShop.partDone("raid:" .. key(spec), wants) or false
  p.add:SetShown(list and not p.choosing and (rows.short > 0 or p.added))
  if p.add:IsShown() then
    set(p.add.text, p.added and "Open your shopping list" or "Add what's missing to shopping list")
    MarginUI.refit(p.add)
  end
  p.reset:SetShown(changed and not p.choosing)
  p.reset:ClearAllPoints()
  MarginUI.after(p.reset, p.add)   -- (its notch goes when that one is hidden)
  if not p.add:IsShown() then p.reset:ClearAllPoints() p.reset:SetPoint("BOTTOMLEFT", 0, 0) end
  set(p.foot, p.choosing and "" or p.added and "On your shopping list"
    or ah and rows.none > 0 and (rows.none .. (rows.none == 1 and " item isn't" or " items aren't") .. " listed now, so not in the price") or "")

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
  set(p.len, (h == math.floor(h) and string.format("%d", h) or string.format("%.1f", h)) .. (h == 1 and " hour" or " hours"))
  p.list = {}
  local from, to
  for _, e in ipairs(rows) do
    p.list[#p.list + 1] = { kind = "item", x = e }
    if sameRow(p, e) then
      from = #p.list
      if #e.ranks > 1 then for _, id in ipairs(e.ranks) do p.list[#p.list + 1] = { kind = "rank", x = e, rank = id } end end
      p.list[#p.list + 1] = { kind = "more", x = e }
      to = #p.list
    end
  end
  if p.follow and from then   -- just opened: all of it on screen
    if to > p.first + ROWS - 1 then p.first = to - ROWS + 1 end
    if from < p.first then p.first = from end
  end
  p.follow = false
  draw(p)
end })
