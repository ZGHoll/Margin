-- Margin Tools: Real Quick. The windows (Zach, 01/01/2027: "I like 5 with 4"): the road to your item, and a small one that stays up and
-- folds to a line. Made of Margin Tools' own pieces, so both themes and the window size follow. Drawn only while open.

local R = select(2, ...)
if R.off then return end
local M = R.M
local HB, UI, IT = M.MarginHub, M.MarginUI, M.MarginItems
local text, set = HB.text, UI.setText
local DOT = " \194\183 "
local W, PAD, TOP = 520, 12, 157   -- TOP: where a page starts
local MEDIA = "Interface\\AddOns\\MarginReals\\Media\\"
local WHITE, GREEN = "|cffffffff", "|cff72d68f"
local BLUE, PURPLE = "|cff4f9bf0", "|cffb56cf0"
local TICK = "|TInterface\\RaidFrame\\ReadyCheck-Ready:12:12:0:0|t"   -- (the font has no check mark)
local function grey(t) return UI.S.grey .. t .. "|r" end
local function gold(t) return UI.S.goldHi .. t .. "|r" end
local function white(t) return WHITE .. t .. "|r" end
local function plural(n, one, many) return n .. " " .. (n == 1 and one or many) end

-- ---------------------------------------------------------------- pieces
local function coin(p, size)
  local t = p:CreateTexture(nil, "OVERLAY")
  t:SetSize(size, size)
  t:SetTexture(MEDIA .. "Coin")
  return t
end
-- Done: the green check (Zach, 01/01/2027: "some very deliberate and obvious way to show you've finished one").
local function check(p, size)
  local t = p:CreateTexture(nil, "OVERLAY")
  t:SetSize(size, size)
  t:SetTexture("Interface\\RaidFrame\\ReadyCheck-Ready")
  t:Hide()
  return t
end
-- A picture of a dungeon, cut to w by h. set(d, dim)
local function picture(p, w, h, layer)
  local t = p:CreateTexture(nil, layer or "ARTWORK")
  t:SetSize(w, h)
  return { t = t, set = function(d, dim)
    local file = IT.art(d.key)
    if not file then t:SetColorTexture(UI.rgb("btn", 1)) t:SetAlpha(1) return end
    t:SetTexture(file)
    IT.artCrop(t, file, w / h, 0.85, 0.5)
    t:SetDesaturated(dim and true or false)
    t:SetAlpha(dim and 0.35 or 1)
  end }
end
-- An arrow that fills up. set(part of it, 0 to 1)
local function bar(p, w, h)
  local back, front = CreateFrame("Button", nil, p), CreateFrame("Button", nil, p)
  back:EnableMouse(false)
  front:EnableMouse(false)
  back:SetSize(w, h)
  front:SetPoint("TOPLEFT", back, "TOPLEFT")
  front:SetHeight(h)
  front:SetFrameLevel((back:GetFrameLevel() or 1) + 1)
  UI.pill(back, false, true)
  UI.pill(front, true, true)
  local at = 0
  return { back = back, front = front, set = function(part)
    part = math.max(0, math.min(1, part or 0))
    local to = part > 0 and math.max(h + 4, w * part) or 0
    UI.tween(front, at, to, 0.25, function(v) front:SetWidth(math.max(1, v)) front:SetShown(v > 1) end)
    at = to
  end }
end
-- Arrows side by side, one of them picked: set(which)
local function tabs(p, names, onPick)
  local T = { b = {} }
  for i, n in ipairs(names) do
    local b = CreateFrame("Button", nil, p)
    b:SetHeight(20)
    b.on = false
    b.text = text(b, 10)
    UI.buttonFont(b.text, 10)
    b.text:SetPoint("CENTER", 0, 0)
    b.text:SetText(n)
    UI.fit(b, b.text, 30, 34)
    b.fill = UI.pill(b, false, true)
    local function paint(hot)
      UI.paint(b.fill, b.on and "on" or hot and "hot" or "normal")
      if b.on or hot then b.text:SetTextColor(1, 1, 1) else b.text:SetTextColor(UI.rgb("grey")) end
    end
    b.paint = paint
    UI.onTheme(function() paint() end)
    b:SetScript("OnEnter", function() paint(true) end)
    b:SetScript("OnLeave", function() paint() end)
    b:SetScript("OnClick", function() UI.click() onPick(i) end)
    if i > 1 then UI.after(b, T.b[i - 1]) end
    T.b[i] = b
  end
  function T.at(x, y) T.b[1]:ClearAllPoints() T.b[1]:SetPoint("TOPLEFT", x, -y) end
  function T.set(k) for i, b in ipairs(T.b) do b.on = i == k b.paint() end end
  function T.show(v) for _, b in ipairs(T.b) do b:SetShown(v) end end
  return T
end
-- A row you can click: a soft bar under the mouse, lit when it's the picked one.
local function clickable(p, w, h, panel)
  local b = CreateFrame("Button", nil, p)
  b:SetSize(w, h)
  if panel then
    b.fill = b:CreateTexture(nil, "BACKGROUND")
    b.fill:SetAllPoints()
    UI.onTheme(function() if not UI.roundTexture(b.fill, 6, UI.rgb("soft", 1)) then b.fill:SetColorTexture(UI.rgb("soft", 1)) end end)
  end
  b.hot = b:CreateTexture(nil, "BORDER")
  b.hot:SetAllPoints()
  local lit = panel and 1 or 0.55   -- (a panel's own: bright enough for the button on it to stand out)
  UI.onTheme(function() if not UI.roundTexture(b.hot, panel and 6 or 4, UI.rgb("btnHot", lit)) then b.hot:SetColorTexture(UI.rgb("btnHot", lit)) end end)
  b.hot:Hide()
  b.lit, b.tip = false, false
  b:SetScript("OnEnter", function(self)
    self.hot:Show()
    if self.tip then GameTooltip:SetOwner(self, "ANCHOR_RIGHT") self.tip(GameTooltip) GameTooltip:Show() end
  end)
  b:SetScript("OnLeave", function(self) if not self.lit then self.hot:Hide() end GameTooltip:Hide() end)
  return b
end
local function light(b, on) b.lit = on b.hot:SetShown(on) end
local function say2(tip, t, r, g, b) tip:AddLine(t, r, g, b, true) end

-- A row's coins from its right (or left) edge: taken ones grey.
local function coins(b, list, size, x, step, right)
  for _, t in ipairs(b.coins) do t:Hide() end
  for i, gone in ipairs(list) do
    local t = b.coins[i] or coin(b, size)
    b.coins[i] = t
    t:SetTexture(MEDIA .. (gone and "CoinGone" or "Coin"))
    t:ClearAllPoints()
    if right then t:SetPoint("RIGHT", -x - (#list - i) * step, 0) else t:SetPoint("LEFT", x + (i - 1) * step, 0) end
    t:Show()
  end
end
-- A boss: its coins, or a green check once you've had them, and its name. A click says you've had it, or not after all.
local function bossRow(p, w)
  local b = clickable(p, w, 17)
  b.coins = {}
  b.done = check(b, 13)
  b.done:SetPoint("LEFT", 1, 0)
  b.name = text(b, 11, "white")
  b.b = false
  b:SetScript("OnClick", function() UI.click() R.toggle(b.b) if b:IsMouseOver() then b:GetScript("OnEnter")(b) end end)
  b.tip = function(tip)
    local c = R.me()
    tip:SetText(b.b.said or b.b.name, 1, 1, 1)
    say2(tip, c and R.has(c, b.b) and "You've had its Reals today. Click if you haven't." or "Click if you've had its Reals today already.", UI.rgb("grey"))
  end
  return b
end
local function bossDraw(b, one, c)
  local has, n, g = R.has(c, one), R.worth(one), {}
  b.b = one
  if not has then for q = 1, n do g[q] = false end end
  coins(b, g, 12, 2, 5)
  b.done:SetShown(has)
  b.name:ClearAllPoints()
  b.name:SetPoint("LEFT", 18 + (n - 1) * 5, 0)
  b.name:SetPoint("RIGHT", 0, 0)
  local say = (not one.said or one.said == one.name) and one.short or one.said or one.name
  set(b.name, has and grey(say) or say)
  light(b, false)
  b:Show()
end
-- (Minimal.lua is made of the same pieces)
R.ui = { W = W, PAD = PAD, MEDIA = MEDIA, TICK = TICK, grey = grey, gold = gold, white = white, plural = plural, coin = coin, check = check, picture = picture, bar = bar,
  clickable = clickable, light = light, bossRow = bossRow, bossDraw = bossDraw }

local win, small, page = nil, nil, "road"
local opened = false       -- the dungeon whose bosses are shown (its key)
local MOSTRUNS = 6         -- runs shown for one day before the rest go on one line
local P = {}               -- the pages: { frame, draw(c, today) -> height }

-- ---------------------------------------------------------------- the road
local function timeWord(x) return (x.whose == "about" and "about " or "") .. R.time(x.mins) end
local function buildRoad(f)
  local p = CreateFrame("Frame", nil, f)
  local ask = text(p, 12, "grey")
  ask:SetPoint("TOPLEFT", 3, -4)
  ask:SetText("When do you want it?")
  local when = tabs(p, { "Today", "Tomorrow", "3 days", "A week" }, function(i) R.by(R.DAYS[i]) end)
  when.at(138, 0)
  local line = p:CreateTexture(nil, "ARTWORK")
  line:SetWidth(3)
  UI.onTheme(function() line:SetColorTexture(UI.rgb("btnHot", 1)) end)
  local heads, steps, dots, rests = {}, {}, {}, {}
  local function head(i)
    local h = heads[i]
    if not h then h = { l = text(p, 11, "grey"), r = text(p, 11, "grey", "RIGHT") } heads[i] = h end
    return h
  end
  local function dot(i) dots[i] = dots[i] or coin(p, 17) return dots[i] end
  local function step(i)
    local b = steps[i]
    if b then return b end
    b = clickable(p, W - 56, 58, true)
    b.pic = picture(b, 92, 46)
    b.pic.t:SetPoint("LEFT", 6, 0)
    b.name, b.sub = text(b, 13, "white"), text(b, 11, "grey")
    b.name:SetPoint("TOPLEFT", 110, -12)
    b.sub:SetPoint("TOPLEFT", 110, -32)
    b.n, b.after = text(b, 15, "white", "RIGHT"), text(b, 11, "grey", "RIGHT")
    b.n:SetPoint("TOPRIGHT", -14, -10)
    b.after:SetPoint("TOPRIGHT", -14, -32)
    b.coin = coin(b, 15)
    b.coin:SetPoint("RIGHT", b.n, "LEFT", -5, 0)
    b.x = false
    b.skip = HB.link(b, "Skip", function() if b.x then R.skip(b.x.d, true) end end)
    b.skip:SetPoint("RIGHT", -96, 0)
    b.skip:Hide()
    local function out() if not (b:IsMouseOver() or b.skip:IsMouseOver()) then b.skip:Hide() b.hot:Hide() end end
    b:HookScript("OnEnter", function() b.skip:Show() end)
    b:HookScript("OnLeave", out)
    b.skip:HookScript("OnLeave", out)
    b:SetScript("OnClick", function() if b.x then UI.click() opened = b.x.d.key R.page("dungeons") end end)
    b.tip = function(tip)
      local d = b.x.d
      tip:SetText(d.key, 1, 1, 1)
      say2(tip, b.x.whose == "yours" and "Your own usual time." or b.x.whose == "players" and "How long players really take." or "An estimate: nobody's real times yet.", UI.rgb("grey"))
      if d.size then say2(tip, "For " .. d.size .. " players.", UI.rgb("grey")) end
      say2(tip, "Click for its bosses. Skip leaves it out of your road.", UI.rgb("grey"))
    end
    steps[i] = b
    return b
  end
  local function rest(i)   -- a later day on one line: its pictures, what it gives
    local b = rests[i]
    if b then return b end
    b = CreateFrame("Frame", nil, p)
    b:SetSize(W - 56, 34)
    b.fill = b:CreateTexture(nil, "BACKGROUND")
    b.fill:SetAllPoints()
    UI.onTheme(function() if not UI.roundTexture(b.fill, 6, UI.rgb("soft", 1)) then b.fill:SetColorTexture(UI.rgb("soft", 1)) end end)
    b.name, b.sub = text(b, 12, "white"), text(b, 11, "grey")
    b.name:SetPoint("LEFT", 12, 0)
    b.sub:SetPoint("LEFT", 114, 0)
    b.sub:SetPoint("RIGHT", -130, 0)
    b.n, b.after = text(b, 12, "white", "RIGHT"), text(b, 11, "grey", "RIGHT")
    b.after:SetPoint("RIGHT", -14, 0)
    b.n:SetPoint("RIGHT", -88, 0)
    rests[i] = b
    return b
  end
  local stop = p:CreateTexture(nil, "OVERLAY")
  stop:SetSize(11, 11)
  UI.onTheme(function() if not UI.roundTexture(stop, 4, UI.rgb("goldHi", 1)) then stop:SetColorTexture(UI.rgb("goldHi", 1)) end end)
  local last = CreateFrame("Frame", nil, p)
  last:SetSize(W - 56, 44)
  last.fill = last:CreateTexture(nil, "BACKGROUND")
  last.fill:SetAllPoints()
  UI.onTheme(function() if not UI.roundTexture(last.fill, 6, UI.rgb("soft", 1)) then last.fill:SetColorTexture(UI.rgb("soft", 1)) end end)
  last.icon = last:CreateTexture(nil, "ARTWORK")
  last.icon:SetSize(28, 28)
  last.icon:SetPoint("LEFT", 8, 0)
  last.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  last.t = text(last, 12, "grey")
  last.t:SetPoint("LEFT", 46, 0)
  local foot, back = text(p, 11, "grey"), nil
  back = HB.link(p, "Bring back", function() R.skip(nil) end)
  local none = text(p, 12, "grey")
  none:SetPoint("TOPLEFT", 3, -34)
  none:SetWidth(W - 2 * PAD - 6)
  none:SetWordWrap(true)
  local pick = HB.button(p, "Pick an item", function() R.page("spend") end)

  local function draw(c, today)
    local road = R.road(c)
    for _, h in ipairs(heads) do h.l:Hide() h.r:Hide() end
    for _, t in ipairs(dots) do t:Hide() end
    for _, t in ipairs({ steps, rests }) do for _, x in ipairs(t) do x:Hide() end end
    line:Hide() stop:Hide() last:Hide() foot:Hide() back:Hide() none:Hide() pick:Hide()
    local plan = road.plan
    ask:SetShown(plan ~= nil)
    when.show(plan ~= nil)
    if not plan then
      none:SetPoint("TOPLEFT", 3, -4)
      none:Show()
      if road.done then
        none:SetText(type(c.goal) == "number" and "You've got enough. " .. white(R.SELLER.name) .. " in " .. R.SELLER.zone .. " sells it." or "You're full: you can't hold any more until you spend some.")
      else
        none:SetText(c.bought and white(R.itemName(c.bought)) .. " is yours. What's next?" or "Dungeon bosses give you Undermine Reals, each one once a day. " .. white(R.SELLER.name) .. " in " .. R.SELLER.zone .. " sells belts, rings, trinkets and more for them. Pick what you're saving for, and this shows the quickest runs to get it.")
      end
      pick:SetShown(not road.done or c.goal == "most")
      UI.setText(pick.text, road.done and "See what he sells" or "Pick an item")
      UI.fit(pick, pick.text, 34, 60)
      pick:ClearAllPoints()
      local h = (road.done or c.bought) and 14 or 46   -- (the first words are three lines)
      pick:SetPoint("TOPLEFT", 3, -h - 16)
      return pick:IsShown() and h + 48 or h + 14
    end
    when.set(road.days == 1 and 1 or road.days == 2 and 2 or road.days == 3 and 3 or 4)
    local cost, big = road.cost, 0
    for _, d in ipairs(plan.days) do big = big + #d.runs end
    local whole = big <= 4   -- every run as a picture; else only today's (or the first day there's something), the rest a line a day
    local y, hi, si, ri, di, from, to, led = 34, 0, 0, 0, 0, nil, nil, false
    local function mark(at) from, to = from or at, at di = di + 1 local t = dot(di) t:ClearAllPoints() t:SetPoint("CENTER", p, "TOPLEFT", 13.5, -at) t:Show() end
    local function later(name, runs, n, after)   -- one line for several runs
      ri = ri + 1
      local b, names = rest(ri), {}
      for _, r in ipairs(runs) do names[#names + 1] = r.x.d.short or r.x.d.key end
      b:ClearAllPoints()
      b:SetPoint("TOPLEFT", 32, -y)
      set(b.name, name)
      set(b.sub, #names > 2 and names[1] .. ", " .. names[2] .. " and " .. #names - 2 .. " more" or table.concat(names, ", "))
      set(b.n, "+" .. n)
      set(b.after, after >= cost and GREEN .. cost .. " of " .. cost .. "|r" or after .. " of " .. cost)
      b:Show()
      mark(y + 17)
      y = y + 38
    end
    for i, d in ipairs(plan.days) do
      if #d.runs > 0 then
        local name = R.dayName(i)
        if whole or not led then
          led = true
          hi = hi + 1
          local h = head(hi)
          h.l:ClearAllPoints() h.l:SetPoint("TOPLEFT", 34, -y) h.l:SetText(name) h.l:Show()
          h.r:ClearAllPoints() h.r:SetPoint("TOPRIGHT", -2, -y) h.r:SetText(white(R.time(d.mins))) h.r:Show()
          y = y + 18
          local tall = #d.runs <= 4 and 58 or 42
          local shown = #d.runs > MOSTRUNS and MOSTRUNS - 1 or #d.runs
          for k = 1, shown do
            local r = d.runs[k]
            si = si + 1
            local b = step(si)
            b.x = r.x
            b:SetHeight(tall)
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", 32, -y)
            b.pic.set(r.x.d)
            b.pic.t:SetHeight(tall - 12)
            b.name:ClearAllPoints() b.name:SetPoint("TOPLEFT", 110, tall == 58 and -12 or -6)
            b.sub:ClearAllPoints() b.sub:SetPoint("TOPLEFT", 110, tall == 58 and -32 or -23)
            b.n:ClearAllPoints() b.n:SetPoint("TOPRIGHT", -14, tall == 58 and -10 or -5)
            b.after:ClearAllPoints() b.after:SetPoint("TOPRIGHT", -14, tall == 58 and -32 or -24)
            set(b.name, r.x.d.key)
            local fresh = r.n == r.x.total
            set(b.sub, timeWord(r.x) .. DOT .. (fresh and plural(#R.bosses(r.x.d), "boss", "bosses") or "part of it done"))
            set(b.n, "+" .. r.n)
            set(b.after, r.after >= cost and GREEN .. cost .. " of " .. cost .. "|r" or r.after .. " of " .. cost)
            light(b, false)
            b.skip:Hide()
            b:Show()
            mark(y + tall / 2)
            y = y + tall + 6
          end
          if shown < #d.runs then
            local more, n = {}, 0
            for k = shown + 1, #d.runs do more[#more + 1] = d.runs[k] n = n + d.runs[k].n end
            later(#more .. " more", more, n, d.after)
            y = y - 6
          end
          y = y + 6
        else
          later(name, d.runs, d.reals, d.after)
        end
      end
    end
    if ri > 0 and not whole then y = y + 8 end
    last:ClearAllPoints()
    last:SetPoint("TOPLEFT", 32, -y)
    local item = type(c.goal) == "number"
    last.icon:SetTexture(item and C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(c.goal) or MEDIA .. "Coin")
    if not plan.enough then set(last.t, big == 0 and "Nothing left to run today. New ones at the reset." or "That's everything: " .. white(c.have + plan.sum .. " of " .. cost) .. ". Give it more days.")
    elseif item then set(last.t, "Then it's yours, from " .. white(R.SELLER.name) .. " in " .. R.SELLER.zone .. ".")
    else set(last.t, "Then you're full: " .. white(cost) .. " is the most you can hold.") end
    last:Show()
    if from then
      line:ClearAllPoints()
      line:SetPoint("TOPLEFT", 12, -from)
      line:SetHeight(y + 22 - from)
      line:Show()
    end
    stop:ClearAllPoints()
    stop:SetPoint("CENTER", p, "TOPLEFT", 13.5, -(y + 22))
    stop:SetShown(plan.enough)
    y = y + 54
    local skipped = 0
    for _ in pairs(c.skip) do skipped = skipped + 1 end
    local words = skipped > 0 and "Skipping " .. white(plural(skipped, "dungeon", "dungeons")) .. "."
      or road.now and "Want it today? " .. white(plural(road.now.runs, "run", "runs") .. ", " .. R.time(road.now.mins)) .. "." or nil
    if words then
      foot:ClearAllPoints()
      foot:SetPoint("TOPLEFT", 3, -y - 3)
      set(foot, words)
      foot:Show()
      if skipped > 0 then back:ClearAllPoints() back:SetPoint("LEFT", foot, "RIGHT", 10, 0) back:Show() end
      y = y + 22
    end
    return y
  end
  return { frame = p, draw = draw, heads = heads, steps = steps, rests = rests, last = last, foot = foot, when = when, none = none, pick = pick, back = back }
end

-- ---------------------------------------------------------------- every dungeon, and a dungeon's bosses
local function buildDungeons(f)
  local p = HB.panel(f, 0, 0, W - 2 * PAD, 100, "Most Reals for your time first")
  local rows, bosses = {}, {}
  local function row(i)
    local b = rows[i]
    if b then return b end
    b = clickable(p, W - 2 * PAD - 8, 32)
    b.pic = picture(b, 46, 25)
    b.pic.t:SetPoint("LEFT", 8, 0)
    b.name, b.sub, b.n = text(b, 12, "white"), text(b, 10, "grey"), text(b, 13, "white", "RIGHT")
    b.name:SetPoint("TOPLEFT", 64, -3)
    b.sub:SetPoint("TOPLEFT", 64, -18)
    b.n:SetPoint("RIGHT", -10, 0)
    b.done = check(b, 15)
    b.done:SetPoint("RIGHT", -8, 0)
    b.coins = {}
    b.x = false
    b.skip = HB.link(b, "Bring back", function() if b.x then R.skip(b.x.d, false) end end)
    b.skip:SetPoint("RIGHT", -38, 0)
    b:SetScript("OnClick", function() UI.click() opened = opened ~= b.x.d.key and b.x.d.key or false R.draw() end)
    rows[i] = b
    return b
  end
  local function boss(i) bosses[i] = bosses[i] or bossRow(p, 156) return bosses[i] end
  local function draw(c)
    local list = R.list(c)
    for _, t in ipairs({ rows, bosses }) do for _, b in ipairs(t) do b:Hide() end end
    local today = (R.today())
    local y, bi = 32, 0
    set(p.note, white(R.leftAll(c, today)) .. " left today" .. DOT .. (c.days[today] or 0) .. " earned")
    for i, x in ipairs(list) do
      local b, done = row(i), x.left == 0
      local off = done or x.skip or x.low
      b.x = x
      b:ClearAllPoints()
      b:SetPoint("TOPLEFT", 4, -y)
      b.pic.set(x.d, off)
      set(b.name, off and grey(x.d.key) or x.d.key)
      set(b.sub, done and "done for today" or x.skip and "left out of your road" or x.low and "from level " .. x.d.low or x.mins and timeWord(x) .. DOT .. gold(math.floor(x.rate + 0.5) .. " Reals an hour") or "no times yet")
      set(b.n, done and "" or off and grey(x.left) or tostring(x.left))
      b.done:SetShown(done)
      local gone, all = x.total - x.left, {}
      for k = 1, x.total do all[k] = k <= gone end
      coins(b, x.skip and {} or all, 13, 38, x.total > 14 and 11 or 14, true)
      b.skip:SetShown(x.skip)
      light(b, opened == x.d.key)
      b:Show()
      y = y + 32
      if opened == x.d.key then
        y = y + 5
        local k = 0
        for _, one in ipairs(R.bosses(x.d)) do
          bi, k = bi + 1, k + 1
          local z = boss(bi)
          z:ClearAllPoints()
          z:SetPoint("TOPLEFT", 13 + ((k - 1) % 3) * 157, -y - math.floor((k - 1) / 3) * 17)
          bossDraw(z, one, c)
        end
        y = y + math.ceil(k / 3) * 17 + 7
        if (c.loose[x.d.key] or 0) > 0 then
          set(p.loose, white(plural(c.loose[x.d.key], "Real", "Reals")) .. " from here couldn't be matched to a boss. Click the one it was.")
          p.loose:ClearAllPoints()
          p.loose:SetPoint("TOPLEFT", 15, -y)
          p.loose:Show()
          y = y + 20
        else p.loose:Hide() end
      end
    end
    if not opened then p.loose:Hide() end
    p.hint:SetShown(c.first == today)
    if c.first == today then
      p.hint:ClearAllPoints()
      p.hint:SetPoint("TOPLEFT", 13, -y - 5)
      y = y + 22
    end
    p:SetHeight(y + 6)
    return y + 6
  end
  p.loose, p.hint = text(p, 11, "grey"), text(p, 11, "grey")
  p.loose:Hide()
  p.hint:SetText("Ran some today before you had this? Open a dungeon and click the bosses you've had.")
  p.hint:Hide()
  return { frame = p, draw = draw, rows = rows, bosses = bosses }
end

-- ---------------------------------------------------------------- what he sells
local function buildSpend(f)
  local p = CreateFrame("Frame", nil, f)
  local a = HB.panel(p, 0, 0, W - 2 * PAD, 100, "What you can use")
  local cells = {}
  local function cell(i)
    local b = cells[i]
    if b then return b end
    b = clickable(a, (W - 2 * PAD - 12) / 2, 38)
    b:SetPoint("TOPLEFT", 4 + ((i - 1) % 2) * ((W - 2 * PAD - 12) / 2 + 4), -32 - math.floor((i - 1) / 2) * 39)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetSize(28, 28)
    b.icon:SetPoint("LEFT", 8, 0)
    b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    b.name, b.sub, b.go = text(b, 12, "white"), text(b, 11, "grey"), text(b, 11, "grey", "RIGHT")
    b.name:SetPoint("TOPLEFT", 44, -5)
    b.name:SetPoint("RIGHT", -6, 0)
    b.coin = coin(b, 12)
    b.coin:SetPoint("TOPLEFT", 44, -22)
    b.sub:SetPoint("TOPLEFT", 60, -21)
    b.go:SetPoint("TOPRIGHT", -8, -21)
    b.id = false
    b.tip = function(tip)
      if type(b.id) == "number" then if tip.SetItemByID then tip:SetItemByID(b.id) else tip:SetText(R.itemName(b.id)) end
      else tip:SetText("As many as you can hold", 1, 1, 1) say2(tip, "No item in mind: the road to a full purse.", UI.rgb("grey")) end
    end
    b:SetScript("OnClick", function() UI.click() R.save(b.id) R.page("road") end)
    cells[i] = b
    return b
  end
  local g = HB.panel(p, 0, 0, W - 2 * PAD, 76, "Or turn them into gold")
  g.icon = g:CreateTexture(nil, "ARTWORK")
  g.icon:SetSize(30, 30)
  g.icon:SetPoint("TOPLEFT", 13, -34)
  g.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  g.name, g.sub, g.v, g.each = text(g, 12, "white"), text(g, 11, "grey"), text(g, 13, "white", "RIGHT"), text(g, 11, "grey", "RIGHT")
  g.name:SetPoint("TOPLEFT", 53, -34)
  g.coin = coin(g, 12)
  g.coin:SetPoint("TOPLEFT", 53, -52)
  g.sub:SetPoint("TOPLEFT", 69, -51)
  g.v:SetPoint("TOPRIGHT", -13, -33)
  g.each:SetPoint("TOPRIGHT", -13, -51)
  local function draw(c, today)
    local _, class = UnitClass("player")
    local list, day = R.items(class), R.aDay(c, today)
    for _, b in ipairs(cells) do b:Hide() end
    list[#list + 1] = { "most", c.most or R.MOST }
    for i, x in ipairs(list) do
      local b, id = cell(i), x[1]
      local cost = id == "most" and x[2] or R.cost(id)
      b.id = id
      b.icon:SetTexture(id ~= "most" and C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(id) or MEDIA .. "Coin")
      set(b.name, id == "most" and "As many as you can hold" or (x[4] == 4 and PURPLE or BLUE) .. R.itemName(id) .. "|r")
      set(b.sub, white(cost) .. (x[3] and DOT .. x[3] or ""))
      local go = cost - c.have
      if c.goal == id then set(b.go, gold("Saving for this"))
      elseif go <= 0 then set(b.go, id == "most" and "full" or GREEN .. "You can buy it|r")
      else set(b.go, white(go .. " to go") .. (day and ", " .. plural(math.ceil(go / day), "day", "days") or "")) end
      light(b, c.goal == id)
      b:Show()
    end
    local h = 32 + math.ceil(#list / 2) * 39 + 5
    a:SetHeight(h)
    set(a.note, day and "Days at your pace, about " .. white(math.floor(day + 0.5) .. " a day") or "Pick what you're saving for")
    g:ClearAllPoints()
    g:SetPoint("TOPLEFT", 0, -h - 8)
    g.icon:SetTexture(C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(R.CRATE.id) or MEDIA .. "Coin")
    set(g.name, "|cff1eff00" .. R.itemName(R.CRATE.id) .. "|r")
    local cost = R.cost(R.CRATE.id)
    local now = math.floor(c.have / cost)
    set(g.sub, white(cost) .. DOT .. (now > 0 and "you could buy " .. now .. " now" or "not enough yet"))
    local worth, n = R.crateWorth()
    if worth then
      set(g.v, "about " .. HB.coins(worth))
      set(g.each, "so a Real is worth " .. HB.coins(worth / cost))
      set(g.note, "the " .. n .. " you've opened, at today's prices")
    else
      set(g.v, "")
      set(g.each, "")
      set(g.note, n > 0 and "You've opened " .. n .. ". After " .. R.ENOUGH .. ", what they're worth" or "Open " .. R.ENOUGH .. " and it says what they're worth")
    end
    return h + 84
  end
  return { frame = p, draw = draw, cells = cells, crate = g }
end

-- ---------------------------------------------------------------- what you've earned
local function buildEarned(f)
  local DAYS, TALL = 14, 62
  local p = CreateFrame("Frame", nil, f)
  local w = W - 2 * PAD
  local a = HB.panel(p, 0, 0, w, 190, "Earned")
  local nums, bars = {}, {}
  for i, x in ipairs({ 13, 130, 258, 396 }) do
    nums[i] = { text(a, 22, "white"), text(a, 11, "grey") }
    nums[i][1]:SetPoint("TOPLEFT", x, -30)
    nums[i][2]:SetPoint("TOPLEFT", x + 1, -57)
  end
  local bw = (w - 26) / DAYS
  for i = 1, DAYS do
    local t = a:CreateTexture(nil, "ARTWORK")
    t:SetPoint("BOTTOMLEFT", 13 + (i - 1) * bw, 26)
    t:SetWidth(bw - 5)
    local n, d = text(a, 10, i == DAYS and "white" or "grey", "CENTER"), text(a, 10, "grey", i == DAYS and "RIGHT" or "LEFT")
    n:SetPoint("BOTTOM", t, "TOP", 0, 3)
    if i == DAYS then d:SetPoint("BOTTOMRIGHT", -13, 9) else d:SetPoint("BOTTOMLEFT", 13 + (i - 1) * bw, 9) end
    bars[i] = { t, n, d }
  end
  local q = HB.panel(p, 0, 198, w, 100, "Your characters")
  local rows = {}
  local function row(i)
    local r = rows[i]
    if r then return r end
    r = { name = text(q, 12, "white"), sub = text(q, 11, "grey"), n = text(q, 13, "white", "RIGHT"), bar = bar(q, 130, 14) }
    local y = 32 + (i - 1) * 42
    r.name:SetPoint("TOPLEFT", 13, -y - 4)
    r.sub:SetPoint("TOPLEFT", 13, -y - 21)
    r.n:SetPoint("TOPRIGHT", -13, -y - 10)
    r.bar.back:SetPoint("TOPRIGHT", -60, -y - 11)
    rows[i] = r
    return r
  end
  local function draw(c, today, who)
    local week, most = 0, 1
    for d, n in pairs(c.days) do if d > today - 7 then week = week + n end if d > today - DAYS and n > most then most = n end end
    for i, x in ipairs({ { c.days[today] or 0, "today" }, { week, "last 7 days" }, { c.total or 0, "since " .. UI.dateText(c.since) }, { c.spent or 0, "spent" } }) do
      set(nums[i][1], tostring(x[1]))
      set(nums[i][2], x[2])
    end
    for i, b in ipairs(bars) do
      local n = c.days[today - DAYS + i] or 0
      b[1]:SetHeight(math.max(2, n / most * TALL))
      local r, g, bl = UI.rgb(i == DAYS and "goldHi" or "btnHot")
      b[1]:SetColorTexture(r, g, bl, n == 0 and 0.35 or 1)
      set(b[2], n > 0 and tostring(n) or "")
      set(b[3], i == DAYS and "today" or i % 4 == 1 and i < DAYS - 1 and date("%m/%d", time() - (DAYS - i) * 86400) or "")
    end
    local list = {}
    for name, x in pairs(R.db().chars) do if name == who or (x.have or 0) > 0 or (x.total or 0) > 0 then list[#list + 1] = { name, x } end end
    table.sort(list, function(x, y) if (x[1] == who) ~= (y[1] == who) then return x[1] == who end if x[2].have ~= y[2].have then return x[2].have > y[2].have end return x[1] < y[1] end)
    for _, r in ipairs(rows) do for _, k in ipairs({ r.name, r.sub, r.n, r.bar.back, r.bar.front }) do k:Hide() end end
    local shown = math.min(#list, 6)
    for i = 1, shown do
      local r, x = row(i), list[i][2]
      local cap = x.most or R.MOST
      for _, k in ipairs({ r.name, r.sub, r.n, r.bar.back }) do k:Show() end
      local cls = x.cls and LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[x.cls]
      set(r.name, white((list[i][1]:gsub("%-[^%-]*$", ""))) .. (cls and "  " .. grey(cls) or ""))
      set(r.sub, x.have >= cap - 10 and gold("close to full: spend some before the next run") or R.leftAll(x, today) .. " left today")
      set(r.n, tostring(x.have))
      r.bar.set(x.have / cap)
    end
    local h = 32 + shown * 42 + 6
    q:SetHeight(h)
    return 198 + h
  end
  return { frame = p, draw = draw, nums = nums, bars = bars, rows = rows }
end

-- ---------------------------------------------------------------- the window
local PAGES = { "road", "dungeons", "spend", "earned" }
local function clock(left) local m = math.max(1, math.ceil(left / 60)) return m >= 60 and math.floor(m / 60) .. " h" .. (m % 60 > 0 and " " .. m % 60 .. " min" or "") or m .. " min" end
-- Its windows are bigger than the rest of Margin's by themselves, because there's so little in them (Zach, 01/01/2027: "pretty small on
-- 1440p"): the size from Margin's settings times each one's own, which its corner changes. Never taller than the screen.
local OWN, TALL = { reals = 1.25, realsAsk = 1.25, realsSmall = 1.15, realsMinimal = 1.15 }, 640   -- (TALL: about as high as it gets)
local windows = {}
local function most() local h = UIParent:GetHeight() return type(h) == "number" and h > 400 and h / TALL or 2 end
function R.size(key)
  local s = R.db().size
  return math.max(0.6, math.min(2.5, most(), M.MarginGold.scale() * (type(s) == "table" and tonumber(s[key]) or OWN[key] or 1)))
end
local function resize(f, key)   -- by its top left corner
  local v, was, l, t = R.size(key), f:GetScale() or 1, f:GetLeft(), f:GetTop()
  if math.abs(v - was) < 0.001 then return end
  f:SetScale(v)
  if not (type(l) == "number" and type(t) == "number") then return end
  f:ClearAllPoints()
  f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", l * was / v, t * was / v)
end
if M.MarginGold.onScale then table.insert(M.MarginGold.onScale, function() for f, key in pairs(windows) do resize(f, key) end end) end
local function frame(name, w, key, x, y)
  local f = CreateFrame("Frame", name, UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
  f:SetSize(w, 300)
  f:SetPoint("TOP", UIParent, "TOP", x, y)   -- (by its top: a page of another height moves nothing under the mouse)
  f:SetFrameStrata("MEDIUM")
  UI.overHome(f, "MEDIUM")
  f:SetScale(R.size(key))
  windows[f] = key
  UI.movable(f, key)
  M.MarginRun.grip(f, { get = function() return R.size(key) end, done = function() UI.savePlace(f, key) end, set = function(_, v)
    local db = R.db()
    db.size = type(db.size) == "table" and db.size or {}
    db.size[key] = math.floor(math.max(0.5, math.min(2.5, v / M.MarginGold.scale())) * 100 + 0.5) / 100
    f:SetScale(R.size(key))
    return R.size(key)
  end })
  f:HookScript("OnDragStop", function(self)   -- held by its top wherever you drop it (the game may hold it by its middle or its foot, and it'd grow under your mouse)
    local l, t = self:GetLeft(), self:GetTop()   -- (before its points go: without any it has no top)
    if not (type(l) == "number" and type(t) == "number") then return end
    self:ClearAllPoints()
    self:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", l, t)
    UI.savePlace(self, key)
  end)
  if f.SetBackdrop then
    f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
    f:SetBackdropColor(UI.rgb("navy", 1))
    f:SetBackdropBorderColor(UI.rgb("line", 1))
  end
  UI.round(f, 6)
  local t = text(f, 10)
  t:SetText("REAL QUICK")
  UI.titleBand(f, t, 10, 11)
  f:Hide()
  return f
end
-- The little sign beside the x: make it small, fold it, open it again.
local function sign(f, x, t, tip, onClick)
  local b = CreateFrame("Button", nil, f)
  b:SetSize(16, 16)
  b:SetPoint("TOPRIGHT", x, -3)
  b.t = text(b, 13)
  b.t:SetPoint("CENTER")
  b.t:SetText(t)
  UI.onTheme(function() b.t:SetTextColor(UI.rgb("gold")) end)
  b:SetScript("OnEnter", function() b.t:SetTextColor(1, 1, 1) GameTooltip:SetOwner(b, "ANCHOR_RIGHT") GameTooltip:SetText(tip, 1, 1, 1) GameTooltip:Show() end)
  b:SetScript("OnLeave", function() b.t:SetTextColor(UI.rgb("gold")) GameTooltip:Hide() end)
  b:SetScript("OnClick", function() UI.click() GameTooltip:Hide() onClick() end)
  UI.pad(b, 4)
  return b
end
-- A gold word in the title band, left of the signs: the other way to look at it.
local function word(f, t, tip, onClick)
  local b = CreateFrame("Button", nil, f)
  b.t = text(b, 10)
  UI.buttonFont(b.t, 10)
  b.t:SetPoint("RIGHT", 0, -1)
  b.t:SetText(t)
  b:SetSize(b.t:GetStringWidth() + 2, 16)
  b:SetPoint("TOPRIGHT", -49, -3)
  UI.onTheme(function() b.t:SetTextColor(UI.rgb("goldHi")) end)
  b:SetScript("OnEnter", function() b.t:SetTextColor(1, 1, 1) GameTooltip:SetOwner(b, "ANCHOR_RIGHT") GameTooltip:SetText(tip, 1, 1, 1) GameTooltip:Show() end)
  b:SetScript("OnLeave", function() b.t:SetTextColor(UI.rgb("goldHi")) GameTooltip:Hide() end)
  b:SetScript("OnClick", function() UI.click() GameTooltip:Hide() onClick() end)
  UI.pad(b, 3)
  return b
end
R.ui.frame, R.ui.sign, R.ui.word, R.ui.clock = frame, sign, word, clock
local MINIMAL = "Only how many you have, and which bosses are left"
local ticking, drawn = false, nil
local tick
function tick()   -- the countdown, while something is open (all of it only when a new day has come)
  if ticking then return end
  ticking = true
  C_Timer.After(30, function()
    ticking = false
    local a, b, m = win and win:IsShown(), small and small:IsShown(), R.miniOn()
    if not (a or b or m) then return end
    local day, left = R.today()
    if day ~= drawn or m and R.miniMoved() then R.draw() return end
    if m then R.miniClock(left) end
    if a then set(win.reset, "Resets in " .. white(clock(left))) end
    if b then set(small.reset, "resets in " .. white(clock(left))) end
    tick()
  end)
end

local function build()
  local f = frame("MarginToolsReals", W, "reals", 0, -60)
  UI.close(f, function() f:Hide() end)
  f.less = sign(f, -24, "\226\128\147", "Make it small", function() R.small(true) end)
  f.min = word(f, "Minimal", MINIMAL, function() R.mode("min") end)
  UI.escapable(f)
  local p = HB.panel(f, PAD, 33, W - 2 * PAD, 86)
  f.card = p
  p.icon = p:CreateTexture(nil, "ARTWORK")
  p.icon:SetSize(56, 56)
  p.icon:SetPoint("TOPLEFT", 13, -13)
  p.name, p.sub = text(p, 16, "white"), text(p, 12, "grey")
  p.name:SetPoint("TOPLEFT", 82, -12)
  p.sub:SetPoint("TOPLEFT", 82, -34)
  p.bar = bar(p, p.w - 95, 16)
  p.bar.back:SetPoint("TOPLEFT", 82, -57)
  p.change = HB.link(p, "Change", function() R.page("spend") end)
  p.change:SetPoint("TOPRIGHT", -12, -12)
  p.name:SetPoint("RIGHT", p.change, "LEFT", -8, 0)
  f.tabs = tabs(f, { "The road", "Dungeons", "Spend", "Earned" }, function(i) R.page(PAGES[i]) end)
  f.tabs.at(PAD, 127)
  f.reset = text(f, 11, "grey", "RIGHT")
  f.reset:SetPoint("TOPRIGHT", -PAD - 2, -131)
  return f
end
local MAKE = { road = buildRoad, dungeons = buildDungeons, spend = buildSpend, earned = buildEarned }
local function cardDraw(p, c)
  local cost, name = R.goal(c)
  local item = type(c.goal) == "number"
  local icon = item and C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(c.goal)
  p.icon:SetTexture(icon or MEDIA .. "Coin")
  if icon then p.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93) else p.icon:SetTexCoord(0, 1, 0, 1) end
  local x = item and R.item(c.goal)
  set(p.name, cost and (x and (x[4] == 4 and PURPLE or BLUE) or WHITE) .. name .. "|r" or "You have " .. plural(c.have, "Real", "Reals"))
  local cap = c.most or R.MOST
  set(p.sub, cost and "You have " .. white(c.have .. " of " .. cost) .. " Reals" .. (c.have >= cap - 10 and cost ~= cap and DOT .. gold("nearly full, " .. cap .. " is the most") or "")
    or "You can hold " .. cap .. ".")
  p.bar.set(c.have / (cost or cap))
  p.change:SetShown(cost ~= nil)   -- (without one, the page under it has the button)
end

-- ---------------------------------------------------------------- the small one
local SW = 236
local function buildSmall()
  local f = frame("MarginToolsRealsSmall", SW, "realsSmall", 420, -220)
  UI.close(f, function() R.small(false) end)
  f.fold = sign(f, -24, "\226\128\147", "Fold or open", function() R.db().fold = not R.db().fold or nil R.draw() end)
  f.min = word(f, "Minimal", MINIMAL, function() R.mode("min") end)
  f.coin = coin(f, 26)
  f.n = text(f, 22, "white")
  f.item, f.go = text(f, 11, "white", "RIGHT"), text(f, 11, "grey", "RIGHT")
  f.item:SetPoint("TOPRIGHT", -12, -32)
  f.item:SetPoint("LEFT", f.n, "RIGHT", 8, 0)
  f.bar = bar(f, SW - 22, 12)
  f.bar.back:SetPoint("TOPLEFT", 11, -68)
  f.what, f.left = text(f, 11, "grey"), text(f, 11, "grey", "RIGHT")
  f.what:SetPoint("TOPLEFT", 12, -94)
  f.left:SetPoint("TOPRIGHT", -12, -94)
  f.rows = {}
  for i = 1, 4 do
    local b = clickable(f, SW - 8, 30)
    b:SetPoint("TOPLEFT", 4, -109 - (i - 1) * 32)
    b.pic = picture(b, 40, 24)
    b.pic.t:SetPoint("LEFT", 7, 0)
    b.name, b.sub, b.n = text(b, 11, "white"), text(b, 10, "grey"), text(b, 13, "white", "RIGHT")
    b.name:SetPoint("TOPLEFT", 55, -3)
    b.sub:SetPoint("TOPLEFT", 55, -16)
    b.n:SetPoint("RIGHT", -8, 0)
    b.coin = coin(b, 13)
    b.coin:SetPoint("RIGHT", b.n, "LEFT", -4, 0)
    b.d = false
    b:SetScript("OnClick", function() UI.click() opened = b.d.key R.open("dungeons") end)
    f.rows[i] = b
  end
  f.line = f:CreateTexture(nil, "ARTWORK")
  f.line:SetHeight(1)
  UI.onTheme(function() f.line:SetColorTexture(UI.rgb("line", 1)) end)
  f.all = HB.link(f, "Open all", function() R.open() end)
  f.reset = text(f, 11, "grey", "RIGHT")
  return f
end
local function smallDraw(f, c, today, left)
  local fold = R.db().fold == true
  local cost, name = R.goal(c)
  set(f.fold.t, fold and "+" or "\226\128\147")
  f.coin:SetSize(fold and 16 or 26, fold and 16 or 26)
  f.coin:ClearAllPoints()
  f.coin:SetPoint("TOPLEFT", 11, fold and -30 or -33)
  f.n:ClearAllPoints()
  f.n:SetPoint("LEFT", f.coin, "RIGHT", fold and 6 or 7, 0)
  if M.MARGIN_TEXT_FONT then f.n:SetFont(M.MARGIN_TEXT_FONT, fold and 13 or 22, "") end
  set(f.n, tostring(c.have))
  for _, k in ipairs({ f.item, f.bar.back, f.bar.front, f.what, f.left, f.line, f.all, f.reset }) do k:SetShown(not fold) end
  for _, b in ipairs(f.rows) do b:Hide() end
  f.go:ClearAllPoints()
  local away = cost and math.max(0, cost - c.have)
  local goWord = not cost and "no item picked" or away == 0 and GREEN .. (type(c.goal) == "number" and "you can buy it" or "full") .. "|r" or white(away .. " to go")
  local all = R.leftAll(c, today)
  if fold then
    f.go:SetPoint("TOPRIGHT", -12, -31)
    set(f.go, goWord .. grey(DOT) .. white(all) .. " left today")
    f:SetHeight(54)
    return
  end
  f.go:SetPoint("TOPRIGHT", -12, -47)
  set(f.go, goWord)
  local x = type(c.goal) == "number" and R.item(c.goal)
  set(f.item, cost and (x and (x[4] == 4 and PURPLE or BLUE) or WHITE) .. name .. "|r" or "")
  f.bar.set(c.have / (cost or c.most or R.MOST))
  -- today's part of your road; without one (no item, or today's is done) the best for your time
  local road, rows, what = R.road(c), {}, nil
  local first = road.plan and road.plan.days[1]
  if first and #first.runs > 0 then
    what = "Today"
    for _, r in ipairs(first.runs) do rows[#rows + 1] = { r.x, r.n } end
  else
    what = "Best for your time"
    for _, y in ipairs(road.list) do if y.left > 0 and not y.skip and not y.low and y.mins then rows[#rows + 1] = { y, y.left } end end
  end
  set(f.what, what)
  set(f.left, white(all) .. " left today")
  local n = math.min(#rows, 4)
  for i = 1, n do
    local b, y = f.rows[i], rows[i][1]
    b.d = y.d
    b.pic.set(y.d)
    set(b.name, y.d.short or y.d.key)
    set(b.sub, i == 4 and what == "Today" and #rows > 4 and timeWord(y) .. DOT .. #rows - 4 .. " more" or timeWord(y))
    set(b.n, tostring(rows[i][2]))
    b:Show()
  end
  local y = 112 + n * 32 + (n == 0 and 2 or 4)
  f.line:ClearAllPoints()
  f.line:SetPoint("TOPLEFT", 1, -y)
  f.line:SetPoint("TOPRIGHT", -1, -y)
  f.all:ClearAllPoints()
  f.all:SetPoint("TOPLEFT", 11, -y - 10)
  f.reset:ClearAllPoints()
  f.reset:SetPoint("TOPRIGHT", -12, -y - 14)
  set(f.reset, "resets in " .. white(clock(left)))
  f:SetHeight(y + 40)
end

-- ---------------------------------------------------------------- open, close, draw
function R.draw()
  local c, today, who = R.me()
  if not c then return end
  local day, left = R.today()
  drawn = day
  if win and win:IsShown() then
    cardDraw(win.card, c)
    set(win.reset, "Resets in " .. white(clock(left)))
    for i, k in ipairs(PAGES) do
      if k == page then win.tabs.set(i) end
      if P[k] then P[k].frame:SetShown(k == page) end
    end
    if not P[page] then P[page] = MAKE[page](win) end
    local pg = P[page]
    pg.frame:ClearAllPoints()
    pg.frame:SetPoint("TOPLEFT", PAD, -TOP)
    pg.frame:SetWidth(W - 2 * PAD)
    pg.frame:Show()
    local h = pg.draw(c, today, who)
    if page ~= "dungeons" then pg.frame:SetHeight(h) end
    win:SetHeight(TOP + h + 12)
  end
  if small and small:IsShown() then smallDraw(small, c, today, left) end
  if R.miniOn() then R.miniDraw(c, today, left) end
  if win and win:IsShown() or small and small:IsShown() or R.miniOn() then tick() end
end
function R.page(which)
  page = which
  R.draw()
end
function R.open(which)
  win = win or build()
  page = which or page
  if small then small:Hide() end
  R.mini(false)
  local c = R.me()
  if c then c.small = nil end
  win:Show()
  UI.surface(win)
  R.draw()
end
function R.toggle2()   -- the command, the menu, the addon drawer: whichever of the two you picked (asked the first time)
  local mode = R.db().mode
  if not mode then R.ask() return end
  if mode == "min" then
    if R.miniOn() then if not UI.surface((R.minimal())) then R.small(false) end else R.small(true) end
    return
  end
  if win and win:IsShown() then if not UI.surface(win) then win:Hide() end return end
  R.open()
end
function R.small(on)   -- the one that stays up until you close it, also after a /reload: Minimal, or the in-depth window made small
  local c = R.me()
  if not c then return end
  c.small = on and true or nil
  if win then win:Hide() end
  if R.db().mode == "min" then
    if small then small:Hide() end
    R.mini(on)
    return
  end
  if on then
    small = small or buildSmall()
    small:Show()
    R.draw()
  elseif small then small:Hide() end
end
function R.skip(d, on)   -- leave a dungeon out of the road, or bring it (or all of them) back
  local c = R.me()
  if not c then return end
  if d then c.skip[d.key] = on and true or nil else c.skip = {} end
  R.changed()
end
function R.start()   -- you're in the world
  local c = R.me()
  if not c then return end
  if c.small and not (small and small:IsShown() or win and win:IsShown() or R.miniOn()) then R.small(true) else R.draw() end   -- (draw: you may be in a dungeon now)
end
R.windows = function() return win, small, P, page end   -- (tests)

-- ---------------------------------------------------------------- where it's found
M.MarginCommands.reals = { run = function(rest)
  local a = (rest or ""):lower():match("^(%S*)")
  if a == "small" and R.db().mode then R.small(not (small and small:IsShown() or R.miniOn())) return end
  if a == "tracker" then
    R.db().tracker = R.db().tracker == false and nil or false
    if R.db().tracker ~= false then R.db().tracker = nil end
    R.changed()
    R.say("Reals beside the bosses in the dungeon tracker: " .. (R.db().tracker == false and "off" or "on"))
    return
  end
  R.toggle2()
end, help = { "/margin reals", "Real Quick: the quickest runs to your Undermine Reals, and which bosses still give one today (/margin reals small for the small window)" } }
function MarginReals_OnAddonCompartmentClick() R.toggle2() end
local menu = M.MarginMinimap and M.MarginMinimap.MENU
if menu then
  for i, m in ipairs(menu) do if m == false then table.insert(menu, i, { "Real Quick", R.toggle2 }) break end end
end
for _, g in ipairs(M.MarginSettings and M.MarginSettings.GROUPS or {}) do
  for i, row in ipairs(g[2] or {}) do
    if row.label == "Dungeon tracker" then
      table.insert(g[2], i + 1, { kind = "switch", label = "Reals beside the bosses", hint = "A coin for each boss that still gives you one today, and a green band once you have them all",
        get = function() return R.db().tracker ~= false end, set = function(_, v) if v then R.db().tracker = nil else R.db().tracker = false end R.changed() end })
      break
    end
  end
end
