-- Margin Tools: Real Quick, Minimal (Zach, 01/01/2027: "We need to have a "Minimal" mode for Real Quick, and then an in depth mode where
-- they can track the item", then "The list"): how many Reals you have and which bosses still give one today, in one small window. No item,
-- no times, no plan. In a dungeon it shows that dungeon by itself. Which of the two you want is asked once; the word beside the x switches.

local R = select(2, ...)
if R.off then return end
local M, U = R.M, R.ui
local HB, UI = M.MarginHub, M.MarginUI
local text, set = HB.text, UI.setText
local coin, grey, gold, white = U.coin, U.grey, U.gold, U.white
local W, ROW, BOSS = 222, 19, 17
local mini, asking
local open = false    -- the dungeon whose bosses are shown in the list (its key)
local all = false     -- "Show all" while you're in a dungeon
local at = false      -- where you were when it was last drawn

-- The same order all day: what gives the most for your time when it's untouched first, no time known last. A boss you click moves no row.
local function ordered(c)
  local list = R.list(c)
  for _, x in ipairs(list) do x.full = x.mins and x.total / x.mins or 0 end
  table.sort(list, function(a, b)
    if a.full ~= b.full then return a.full > b.full end
    if a.total ~= b.total then return a.total > b.total end
    return a.i < b.i
  end)
  return list
end
-- The dungeon you're in, or (nil and) the place, when it has several and it isn't known which one this is. What you killed last says so,
-- until that one is done: then it's the one Margin's dungeon tracker has you in, or all of them (Live is finished, you're on to Undead).
local function spot()
  local here, place = R.where()
  local c, today = R.me()
  if here and c and R.left(c, here, today) == 0 then
    local first, more
    for _, d in ipairs(R.DUNGEONS) do
      if d.map == here.map then first = first or d if R.left(c, d, today) > 0 then more = true end end
    end
    if more then
      local g = M.MarginGold.db()
      local r = g and g.run
      local d = r and r.id == here.map and R.DUNGEON[r.w or M.MarginRun.bossWing(r) or ""]
      if d and R.left(c, d, today) > 0 then here = d else here, place = nil, first end
    end
  end
  return here, place, here and here.key or place and place.map or false
end

local function build()
  local f = U.frame("MarginToolsRealsMinimal", W, "realsMinimal", 420, -220)
  UI.close(f, function() R.small(false) end)
  f.fold = U.sign(f, -24, "\226\128\147", "Fold or open", function() R.db().fold = not R.db().fold or nil R.draw() end)
  f.deep = U.word(f, "In depth", "Save for an item, with the quickest runs to it", function() R.mode("deep") end)
  f.coin = coin(f, 24)
  f.n = text(f, 20, "white")
  f.left, f.reset = text(f, 11, "grey", "RIGHT"), text(f, 11, "grey", "RIGHT")
  f.reset:SetPoint("TOPRIGHT", -12, -46)
  f.rows, f.bosses = {}, {}
  f.note, f.hint, f.more = text(f, 11, "grey"), text(f, 11, "grey"), text(f, 11, "grey")
  for _, t in ipairs({ f.note, f.hint }) do t:SetWidth(W - 24) t:SetWordWrap(true) end
  f.line = f:CreateTexture(nil, "ARTWORK")
  f.line:SetHeight(1)
  UI.onTheme(function() f.line:SetColorTexture(UI.rgb("line", 1)) end)
  f.all = HB.link(f, "Show all", function() all = true R.draw() end)
  f.only = HB.link(f, "Only this one", function() all = false R.draw() end)
  return f
end
local function row(f, i)
  local b = f.rows[i]
  if b then return b end
  b = U.clickable(f, W - 8, ROW)
  b.name, b.n = text(b, 12, "white"), text(b, 12, "white", "RIGHT")
  b.name:SetPoint("LEFT", 8, 0)
  b.n:SetPoint("RIGHT", -8, 0)
  b.coin = coin(b, 12)
  b.coin:SetPoint("RIGHT", -26, 0)
  b.done = U.check(b, 15)
  b.done:SetPoint("RIGHT", -8, 0)
  b.name:SetPoint("RIGHT", b.coin, "LEFT", -6, 0)
  b.key = false
  b.tip = function(tip)
    tip:SetText(b.key, 1, 1, 1)
    local r, g, l = UI.rgb("grey")
    tip:AddLine("Click for its bosses. The list starts with the most Reals for your time.", r, g, l, true)
  end
  b:SetScript("OnClick", function() UI.click() open = open ~= b.key and b.key or false R.draw() end)
  f.rows[i] = b
  return b
end
local function high(t) return math.ceil(math.max(13, t:GetStringHeight() or 13)) end

function R.miniDraw(c, today, left)
  local f = mini
  local here, place, now = spot()
  if now ~= at then at, all = now, false end
  local fold, total, cap = R.db().fold == true, R.leftAll(c, today, true), c.most or R.MOST
  set(f.fold.t, fold and "+" or "\226\128\147")
  f.coin:SetSize(fold and 16 or 24, fold and 16 or 24)
  f.coin:ClearAllPoints()
  f.coin:SetPoint("TOPLEFT", 11, fold and -30 or -32)
  f.n:ClearAllPoints()
  f.n:SetPoint("LEFT", f.coin, "RIGHT", fold and 6 or 7, 0)
  if M.MARGIN_TEXT_FONT then f.n:SetFont(M.MARGIN_TEXT_FONT, fold and 13 or 20, "") end
  set(f.n, c.have >= cap - 10 and gold(c.have) or tostring(c.have))
  f.left:ClearAllPoints()
  f.left:SetPoint("TOPRIGHT", -12, -31)
  -- low: the first dungeon you're too low for. can: there's one you aren't
  local list, low, can = ordered(c), nil, false
  for _, x in ipairs(list) do
    if not x.low then can = true elseif not low or x.d.low < low.low then low = x.d end
  end
  set(f.left, total == 0 and can and U.TICK .. " " .. white("All done today") or white(total) .. " left today")
  for _, k in ipairs({ f.reset, f.note, f.hint, f.line, f.more, f.all, f.only }) do k:Hide() end
  for _, t in ipairs({ f.rows, f.bosses }) do for _, b in ipairs(t) do b:Hide() end end
  if fold then f:SetHeight(54) return end
  R.miniClock(left)
  f.reset:Show()

  local only = (here or place) and not all
  local y, bi, shown, listed = 66, 0, 0, 0
  for _, x in ipairs(list) do
    local counts = not x.low   -- (one you left out of your road still gives Reals: there's no road here)
    local mine = here and x.d == here or not here and place and x.d.map == place.map
    if only and mine or not only and counts then   -- (a finished one stays, with its check: nothing moves, and a wrong click can be taken back)
      shown = shown + 1
      if counts then listed = listed + x.left end
      local b, alone = row(f, shown), only and here ~= nil
      local opened = alone or open == x.d.key
      b.key = x.d.key
      b:ClearAllPoints()
      b:SetPoint("TOPLEFT", 4, -y)
      b:EnableMouse(not alone)
      local name, done = alone and x.d.key or x.d.short or x.d.key, x.left == 0
      set(b.name, done and grey(name) or name)
      set(b.n, done and "" or tostring(x.left))
      b.coin:SetShown(not done)
      b.done:SetShown(done)
      U.light(b, opened and not alone)
      b:Show()
      y = y + ROW
      if opened then
        y = y + 3
        for _, one in ipairs(R.bosses(x.d)) do
          bi = bi + 1
          local z = f.bosses[bi] or U.bossRow(f, W - 24)
          f.bosses[bi] = z
          z:ClearAllPoints()
          z:SetPoint("TOPLEFT", alone and 10 or 18, -y)
          U.bossDraw(z, one, c)
          y = y + BOSS
        end
        local loose = c.loose[x.d.key] or 0
        if loose > 0 then
          set(f.note, white(U.plural(loose, "Real", "Reals")) .. " couldn't be matched to a boss. Click the one it was.")
          f.note:SetPoint("TOPLEFT", 12, -y - 8)
          f.note:Show()
          y = y + high(f.note) + 10
        end
        y = y + 5
      end
    end
  end
  if shown == 0 then
    set(f.note, low and "The first bosses with Reals are in " .. white(low.short or low.key) .. ", from level " .. low.low .. "." or "")
    f.note:SetPoint("TOPLEFT", 12, -y - 3)
    f.note:Show()
    y = y + high(f.note) + 8
  end
  if c.first == today and not only and shown > 0 then   -- its first day: what you ran before it was there
    set(f.hint, "Ran some before you had this? Open a dungeon and click those bosses.")
    f.hint:SetPoint("TOPLEFT", 12, -y - 5)
    f.hint:Show()
    y = y + high(f.hint) + 12
  end
  if here or place then
    f.line:ClearAllPoints()
    f.line:SetPoint("TOPLEFT", 1, -y - 4)
    f.line:SetPoint("TOPRIGHT", -1, -y - 4)
    f.line:Show()
    local b = only and f.all or f.only
    b:ClearAllPoints()
    b:SetPoint("TOPRIGHT", -11, -y - 13)
    b:Show()
    if only then
      set(f.more, white(math.max(0, total - listed)) .. " left elsewhere")
      f.more:SetPoint("TOPLEFT", 12, -y - 17)
      f.more:Show()
    end
    y = y + 36
  end
  f:SetHeight(y + 8)
end
function R.miniClock(left)   -- the line under what's left: the clock, or that your purse is nearly full
  local c = R.me()
  if not (mini and c) then return end
  local cap = c.most or R.MOST
  set(mini.reset, c.have >= cap and gold("full, spend some first") or c.have >= cap - 10 and gold("nearly full: " .. cap .. " at most") or "resets in " .. white(U.clock(left)))
end
function R.miniOn() return mini and mini:IsShown() or false end
function R.miniMoved() return select(3, spot()) ~= at end   -- (the dungeon tracker just found out which part of Stratholme this is)
function R.mini(on)
  if on then
    mini = mini or build()
    mini:Show()
    R.draw()
  elseif mini then mini:Hide() end
  return mini
end

-- ---------------------------------------------------------------- which of the two: asked once
-- Little pictures of both windows, made of their own pieces (so they follow the theme), k times as big.
local function sketch(p, k, w, h)
  local s = { f = CreateFrame("Frame", nil, p) }
  s.f:SetSize(w * k, h * k)
  s.f:SetPoint("TOPLEFT", 13, -13)
  local bg = s.f:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints()
  UI.onTheme(function() if not UI.roundTexture(bg, 4, UI.rgb("navy", 1)) then bg:SetColorTexture(UI.rgb("navy", 1)) end end)
  function s.say(t, size, x, y, colour, right)
    local l = text(s.f, size * k, colour, right and "RIGHT" or nil)
    l:SetPoint(right and "TOPRIGHT" or "TOPLEFT", (right and -x or x) * k, -y * k)
    l:SetText(t)
  end
  function s.coin(size, x, y, right)
    coin(s.f, size * k):SetPoint(right and "TOPRIGHT" or "TOPLEFT", (right and -x or x) * k, -y * k)
  end
  return s
end
local function choice(f, x, name, a, b, label, which)
  local w = (U.W - 2 * U.PAD - 10) / 2
  local p = HB.panel(f, x, 72, w, 250)
  local n, l1, l2 = text(p, 14, "white"), text(p, 11, "grey"), text(p, 11, "grey")
  n:SetPoint("TOPLEFT", 13, -148)
  n:SetText(name)
  l1:SetPoint("TOPLEFT", 13, -169)
  l1:SetText(a)
  l2:SetPoint("TOPLEFT", 13, -185)
  l2:SetText(b)
  p.go = HB.link(p, label, function() R.mode(which) end)
  p.go:SetPoint("BOTTOMLEFT", 13, 14)
  return p
end
local function buildAsk()
  local f = U.frame("MarginToolsRealsAsk", U.W, "realsAsk", 0, -140)
  f:SetHeight(364)
  UI.close(f, function() f:Hide() end)
  UI.escapable(f)
  local t, z = text(f, 16, "white"), text(f, 11, "grey")
  t:SetPoint("TOPLEFT", 16, -42)
  t:SetText("How much do you want to see?")
  z:SetPoint("TOPLEFT", 16, -336)
  z:SetText("You can switch any time at the top of its window, beside the x.")
  f.min = choice(f, U.PAD, "Minimal", "How many Reals you have, and which", "bosses still give you one today.", "Use Minimal", "min")
  f.deep = choice(f, U.W / 2 + 5, "In depth", "All of Minimal, plus an item to save", "for and the quickest runs to it.", "Use In depth", "deep")
  local D = R.DUNGEON
  local names = { "Scholomance", "Stratholme: Live", "Sunken Temple", "Blackrock Spire: Lower", "Stratholme: Undead", "Blackrock Depths" }
  local s = sketch(f.min, 0.68, W, 182)
  s.coin(24, 11, 12)
  s.say("62", 20, 42, 12, "white")
  s.say("55 left today", 11, 12, 17, "grey", true)
  for i, k in ipairs(names) do
    local d = D[k]
    s.say(d.short or d.key, 12, 12, 32 + i * 21, "white")
    s.say(tostring(R.total(d)), 12, 12, 32 + i * 21, "white", true)
    s.coin(12, 30, 33 + i * 21, true)
  end
  s = sketch(f.deep, 0.437, 496, 283)
  local k = 0.437
  local i = s.f:CreateTexture(nil, "ARTWORK")
  i:SetSize(56 * k, 56 * k)
  i:SetPoint("TOPLEFT", 14 * k, -14 * k)
  i:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  local id = R.items(select(2, UnitClass("player")))[1][1]
  i:SetTexture(C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(id) or U.MEDIA .. "Coin")
  s.say(R.itemName(id), 19, 84, 14, "white")
  local b = U.bar(s.f, 173, 9)
  b.back:SetPoint("TOPLEFT", 84 * k, -48 * k)
  b.set(0.62)
  for n, key in ipairs({ "Scholomance", "Sunken Temple", "Stratholme: Live" }) do
    local y = 92 + (n - 1) * 63
    local pic = U.picture(s.f, 104 * k, 52 * k)
    pic.t:SetPoint("TOPLEFT", 40 * k, -y * k)
    pic.set(D[key])
    s.coin(20, 9, y + 16)
    s.say(key, 18, 160, y + 15, "white")
    s.say("+" .. R.total(D[key]), 18, 16, y + 15, "white", true)
  end
  return f
end
function R.ask()
  asking = asking or buildAsk()
  if asking:IsShown() then if not UI.surface(asking) then asking:Hide() end return end
  asking:Show()
  UI.surface(asking)
end
function R.mode(which)   -- "min" or "deep": kept for all your characters, and it opens
  R.db().mode, R.db().fold = which, nil
  if asking then asking:Hide() end
  if which == "min" then R.small(true) else R.open("road") end
end
R.minimal = function() return mini, asking end   -- (tests)
