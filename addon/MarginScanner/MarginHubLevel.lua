-- Margin Tools: Level up, beside Best crafts (Zach's pick, 12/29/2026). The cheapest way from your skill to 300 at today's
-- prices, step by step (MarginLevel.lua works it out). A step opens its own page: what it takes and what you have of it. The
-- two buttons put materials on the shopping list; nothing is bought from here.
local ns = select(2, ...)   -- Margin Tools' own table: what the files share, so none of it is global
local HB, IT, LV = ns.MarginHub, ns.MarginItems, ns.MarginLevel
local S, coins, text = HB.S, HB.coins, HB.text
local PW, PH, GAP = HB.PW, HB.PH, HB.GAP
local TOP = 300
local QUALITY = { [0] = "|cff9d9d9d", "|cffffffff", "|cff1eff00", "|cff0070dd", "|cffa335ee", "|cffff8000" }
local GREEN = "|cff6bd978"
ns.MarginUI.onTheme(function(s) GREEN = s.green or GREEN end)
local function grey(t) return S("grey") .. t .. "|r" end
local function gdb() return ns.MarginGold and ns.MarginGold.db and ns.MarginGold.db() end
local function step(s)   -- its name in its color, and its icon
  if s.r.item == 0 then return "|cffffffff" .. s.r.name .. "|r", "Interface\\Icons\\Trade_Engraving" end
  local n, q = IT.name(s.r.item)
  return (QUALITY[q or 1] or QUALITY[1]) .. n .. "|r", IT.iconFor(s.r.item)
end
-- "82 Runecloth, 5 Rune Thread and more", as much as fits
local function mats(s, room)
  local best = #s.need == 1 and "" or #s.need .. " materials"
  for n = 1, #s.need do
    local t = {}
    for i = 1, n do t[i] = s.need[i][2] .. " " .. IT.name(s.need[i][1]) end
    local line = table.concat(t, " \194\183 ") .. (n < #s.need and " and more" or "")
    if HB.wide(line, 12) > room then break end
    best = line
  end
  return best
end
local function net(s)
  local n = s.buy - s.back
  return n < 100 and GREEN .. "free|r" or coins(n)
end

-- The way as one row of joined arrows, each as long as its points, the one you're on in gold. A click opens that step.
local BAR_H, LEAST = 22, 21
local function bar(p, y, open)
  local B = { list = {} }
  local function make(i)
    local b = CreateFrame("Button", nil, p)
    b:SetHeight(BAR_H)
    b.fill = ns.MarginUI.tab(b, false)
    b.word = text(b, 11)
    b.word:SetPoint("LEFT", i == 1 and 7 or 13, 0)
    if i == 1 then b:SetPoint("TOPLEFT", 0, -y) else ns.MarginUI.after(b, B.list[i - 1]) end
    b:SetScript("OnClick", function() if b.s and b.s.r then ns.MarginUI.click() open(b.s) end end)
    b:SetScript("OnEnter", function() if b.s and not b.main then ns.MarginUI.paint(b.fill, "hot") b.word:SetTextColor(1, 1, 1) end end)
    b:SetScript("OnLeave", function() B.color(b) end)
    B.list[i] = b
    return b
  end
  function B.color(b)
    ns.MarginUI.paint(b.fill, b.main and "main" or b.odd and "on" or "normal")
    if b.main then b.word:SetTextColor(ns.MarginUI.rgb("onGold")) else b.word:SetTextColor(ns.MarginUI.rgb("grey")) end
  end
  function B.set(steps)
    local n = #steps
    local all = n > 0 and steps[n].to - steps[1].from or 1
    local free, x, done = PW + (n - 1) * 5 - n * LEAST, 0, 0   -- (joined ones overlap by 5)
    for i, s in ipairs(steps) do
      local b = B.list[i] or make(i)
      b.s, b.main, b.odd = s, i == 1, i % 2 == 1
      done = done + s.to - s.from
      local wide = math.floor(LEAST * i + free * done / all + 0.5) - x   -- (rounded along the way, so the row ends at the edge)
      x = x + wide
      b:SetWidth(wide)
      ns.MarginUI.setText(b.word, wide >= 40 and tostring(s.from) or "")
      B.color(b)
      b:Show()
    end
    for i = n + 1, #B.list do B.list[i].s = nil B.list[i]:Hide() end
  end
  ns.MarginUI.onTheme(function() for _, b in ipairs(B.list) do B.color(b) end end)
  return B
end

local function current(mine)
  local d = gdb()
  local want = d and d.levelProf
  for _, m in ipairs(mine) do if m[1] == want then return m end end
  return mine[1]
end
-- the first step that can be bought for, and how that stands: "need", "list" (on the shopping list) or "have"
local function first(plan)
  for _, s in ipairs(plan.steps) do
    if s.r then
      local need = s.recipe ~= nil
      for _, m in ipairs(s.need) do if m[3] < m[2] then need = true end end
      local k = LV.kept(plan.prof)
      local on = k and k[1] == (s.r.item > 0 and s.r.item or s.r.name) and ns.MarginShop.part("level:" .. plan.prof) ~= nil
      return s, not need and "have" or on and "list" or "need"
    end
  end
end

-- does a vendor buy anything of it? (Not an enchant.)
local function sells(plan) for _, s in ipairs(plan.steps) do if s.r and s.back > 0 then return true end end return false end

HB.add("crafting", { key = "level", label = "Level up", show = function() return LV.mine()[1] ~= nil end, build = function(p)
  p.picks = {}
  for i = 1, 5 do   -- (a row under the tabs, when there's more than one)
    local b = HB.pick(p)
    b:SetScript("OnClick", function(self)
      local d = gdb()
      if not d or self.on then return end
      ns.MarginUI.click()
      d.levelProf = self.prof
      HB.refresh(true)
    end)
    if i == 1 then b:SetPoint("TOPLEFT", 0, -p.top) else ns.MarginUI.after(b, p.picks[i - 1]) end
    p.picks[i] = b
  end
  p.in_ = CreateFrame("Frame", nil, p)   -- (the rest, lower when that row is there)
  p.in_:SetSize(PW, PH)
  p.in_:SetPoint("TOPLEFT")
  p.h = HB.head(p.in_, p.top)
  p.bar = bar(p.in_, p.top + 54, function(s) HB.open("levelstep", s.from) end)
  p.box = HB.panel(p.in_, 0, p.top + 54 + BAR_H + GAP, PW, PH - p.top - 54 - BAR_H - GAP - 26 - 34, "Step by step")
  p.tall = p.box.h
  p.L = HB.rows(p.box, { valueW = 84, lead = 62, more = p.box.note })
  p.hint = text(p, 11, "grey")
  p.hint:SetPoint("BOTTOMLEFT", 3, 35)
  p.hint:SetPoint("RIGHT", -3, 0)
  p.buy = HB.button(p, "Add the first step", function()
    if p.plan and first(p.plan) then LV.toList(p.plan, true) HB.refresh() end
  end, true)
  p.buy:SetPoint("BOTTOMLEFT", 0, 0)
  p.all = HB.button(p, "Add every step", function()
    if p.plan and first(p.plan) then LV.toList(p.plan) p.added = p.plan.prof HB.refresh() end
  end)
  ns.MarginUI.after(p.all, p.buy)
end, refresh = function(p, _, fresh)
  local mine = LV.mine()
  local m = current(mine)
  if fresh then p.added = nil end
  for i, b in ipairs(p.picks) do
    local x = #mine > 1 and mine[i]
    b:SetShown(x and true or false)
    if x then
      if b.prof ~= x[1] then b.prof = x[1] b.text:SetText(x[1]) ns.MarginUI.fit(b, b.text, 30, 50) end
      b.pick(x == m)
    end
  end
  local down = #mine > 1 and 36 or 0
  if p.down ~= down then
    p.down = down
    p.in_:SetPoint("TOPLEFT", 0, -down)
    p.box:SetHeight(p.tall - down)
    p.L.show(math.min(p.L.all and #p.L.all or #p.L.rows, math.floor((p.tall - down - 38) / HB.ROW)))
  end
  local plan = m and m[2] < TOP and LV.plan(m[1], m[2]) or nil
  p.plan = plan
  local s, how
  if plan then s, how = first(plan) end
  for _, w in ipairs({ p.box, p.hint, p.buy, p.all }) do w:SetShown(s ~= nil) end
  p.bar.set(s and plan.steps or {})
  if not s then
    if not m then p.h.set("Level up", "For a character with a crafting profession.", "", "")
    elseif m[2] >= TOP then p.h.set(m[1] .. " is at " .. TOP, "Nothing left to level.", "", "")
    else p.h.set(m[2] .. " to " .. TOP, "No prices for this market yet, so no way to work it out.", "", "") end
    return
  end
  p.h.set(plan.skill .. " to " .. TOP, "The cheapest way at today's prices", coins(plan.total), sells(plan) and "about, once a vendor buys what you make" or "about, for the materials")
  local rows = {}
  for i, x in ipairs(plan.steps) do
    local lead = (i == 1 and S("goldHi") or S("grey")) .. x.from .. "-" .. x.to .. "|r"
    if x.r then
      local name, pic = step(x)
      name = name .. " " .. grey("x" .. x.n)
      local room = PW - 8 - 9 - 62 - 27 - HB.wide(name, 12) - 14 - 84 - 15 - 6
      local line = x.recipe and "its recipe" or ""
      local rest = mats(x, room - (x.recipe and HB.wide("its recipe \194\183 ", 12) or 0))
      line = rest ~= "" and (line ~= "" and line .. " \194\183 " .. rest or rest) or line
      rows[i] = { lead = lead, icon = pic, item = x.r.item > 0 and x.r.item or nil, name = name, mid = grey(line), midW = line ~= "" and math.ceil(HB.wide(line, 12)) + 2 or 0,
        value = net(x), go = function() HB.open("levelstep", x.from) end }
    else rows[i] = { lead = lead, name = grey("Nothing to make with prices we know") } end
  end
  p.L.set(rows, not fresh)
  if #rows <= #p.L.rows then ns.MarginUI.setText(p.box.note, sells(plan) and "cost after a vendor buys it" or "materials") end
  ns.MarginUI.setText(p.hint, how == "list" and "This step stays as it is now, whatever prices do. Your bags, bank and alts count first."
    or "Once you've bought the materials for a step, that step stays as it is, whatever prices do.")
  p.buy:SetLabel(how == "have" and "You have it all" or how == "list" and "On your list" or "Add the first step")
  p.buy:SetEnabled(how ~= "have")
  p.buy:SetAlpha(how == "have" and 0.45 or 1)
  p.all:SetLabel(p.added == plan.prof and "All on your list" or "Add every step")
end })

HB.add("crafting", { key = "levelstep", tab = "level", hidden = true, build = function(p)
  p.h = HB.head(p, p.top)
  p.box = HB.panel(p, 0, p.top + 58, PW, 32 + 6 * HB.ROW + 8, "Materials")
  p.L = HB.rows(p.box, { n = 6, valueW = 100, midW = 130, more = p.box.note })
  p.sum = HB.panel(p, 0, p.top + 58 + 202 + GAP, PW, 3 * HB.ROW + 12)
  p.T = HB.rows(p.sum, { top = 6, n = 3, valueW = 110 })
  p.price = HB.button(p, "See its price", function() if p.s and p.s.r.item > 0 then HB.pages.item.tab = "level" HB.open("item", p.s.r.item) end end)
  p.price:SetPoint("BOTTOMLEFT", 0, 0)
end, refresh = function(p, from, fresh)
  local m = current(LV.mine())
  local plan, s = m and m[2] < TOP and LV.plan(m[1], m[2]) or nil, nil
  for _, x in ipairs(plan and plan.steps or {}) do
    if x.r and (x.from == from or from > x.from and from < x.to or not s and from < x.from) then s = x if from < x.to then break end end
  end
  p.s = s
  for _, w in ipairs({ p.box, p.sum }) do w:SetShown(s ~= nil) end
  p.price:SetShown(s ~= nil and s.r.item > 0)
  if not s then p.h.set("Done", "You're past this step.", "", "") return end
  local name = step(s)
  local learn = s.known and "you know it" or s.recipe and "you'd buy its recipe" or s.r.from == 1 and "from a trainer at " .. s.r.learn or "you know it"
  p.h.set(name .. " " .. grey("x" .. s.n), plan.prof .. " " .. s.from .. " to " .. s.to .. " \194\183 " .. learn, net(s), s.r.item > 0 and "after a vendor buys them" or "for the materials")
  local rows = {}
  if s.recipe then rows[1] = { icon = IT.iconFor(s.r.from), item = s.r.from, name = (IT.name(s.r.from)), mid = grey("its recipe"), value = coins(s.recipe) } end
  for _, x in ipairs(s.need) do
    local id = x[1]
    local all = x[3] >= x[2]
    rows[#rows + 1] = { icon = IT.iconFor(id), item = id, name = (IT.name(id)), sub = "x" .. x[2],
      mid = x[3] > 0 and (all and GREEN .. "you have them|r" or grey("you have " .. x[3])) or "", value = all and "" or coins(x[4]),
      go = function() HB.pages.item.tab = "level" HB.open("item", id) end }
  end
  p.L.set(rows, not fresh)
  local tall = 40 + math.min(6, #rows) * HB.ROW   -- (as tall as its list, and the rest right under it)
  p.box:SetHeight(tall)
  p.sum:ClearAllPoints()
  p.sum:SetPoint("TOPLEFT", 0, -(p.top + 58 + tall + GAP))
  local make = {}
  for i, x in ipairs(s.make) do make[i] = x[2] .. " " .. IT.name(x[1]) end
  rows = {}   -- (nothing to add to the list above: no box)
  if s.r.item > 0 and s.back > 0 then rows = { { name = "Materials", value = coins(s.buy) }, { name = "A vendor pays for what you make", value = "-" .. coins(s.back) } } end
  if #make > 0 then table.insert(rows, 1, { name = "First make " .. HB.firstFit(PW - 200, table.concat(make, ", "), make[1] .. " and more"), sub = "cheaper than buying" }) end
  p.T.set(rows, true)
  p.sum:SetShown(#rows > 0)
  p.sum:SetHeight(#rows * HB.ROW + 12)
end })
