-- Margin Tools: one window for everything. It opens on a fan of pictures, one a section, with every page's name on it; inside a
-- page the sections are a strip along the top, and the window folds up into a bar (MarginHubFan.lua; Zach, 01/01/2027: "Fan with
-- Bar"). This file is the window and the pieces pages are made of; the pages themselves are in MarginHubPages.lua.
--  * A page is built the first time it's opened and redrawn only while it's on screen.
--  * Nothing here works anything out: pages read the same functions as the tooltips and the old home window.
--  * A part turned off in Settings > Features takes its page (or tab) with it.

local ns = select(2, ...)   -- Margin Tools' own table: what the files share, so none of it is global
local HB = {}
ns.MarginHub = HB

local W, HEAD, STRIP, FOOT = 860, 44, 38, 40
HB.PW, HB.PH = 824, 450      -- a page's own room, inside the padding
local TALL = HEAD + STRIP + 8 + HB.PH + FOOT
HB.W, HB.HEAD, HB.STRIP, HB.TOP = W, HEAD, STRIP, HEAD + STRIP
HB.GAP = 10

local function gdb() return ns.MarginGold and ns.MarginGold.db and ns.MarginGold.db() end
local function S(k) return ns.MarginUI.S[k] or "|cffffffff" end
HB.S = S
function HB.coins(c, short) return ns.MarginGold.coins(c, short ~= false) end

-- ---------------------------------------------------------------- pieces
local made   -- the texts of the page being built (HB.go)
-- One size for each kind of text, on every page and window (Zach, 01/01/2027: "make sure text size is consistent"): 24 a page's name,
-- 18 its number (and a section's name on the opening screen), 15 a heading, 13 everything you read: rows, lines, values;
-- 12 what's beside it: notes, a row's second line, charts, buttons. Nothing smaller. test_looks.lua guards it.
function HB.text(parent, size, color, justify)
  local f = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  if made then made[#made + 1] = f end
  if ns.MARGIN_TEXT_FONT then f:SetFont(ns.MARGIN_TEXT_FONT, size or 13, "") end
  if f.SetShadowOffset then f:SetShadowOffset(0, 0) end
  f:SetJustifyH(justify or "LEFT")
  f:SetWordWrap(false)
  ns.MarginUI.onTheme(function()
    if color == "white" then f:SetTextColor(1, 1, 1) else f:SetTextColor(ns.MarginUI.rgb(color or "btnText")) end
  end)
  return f
end
local text = HB.text
-- How wide a line would be with all the room it wants (a text with a set width can measure as what's shown of it).
local ruler
function HB.wide(t, size)
  if not ruler then
    ruler = UIParent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    ruler:Hide()
  end
  if ns.MARGIN_TEXT_FONT then ruler:SetFont(ns.MARGIN_TEXT_FONT, size or 13, "") end
  ruler:SetText(t or "")
  return ruler:GetStringWidth() or 0
end
-- The first of these that fits, else the last: a line loses its least useful part instead of ending in "...".
function HB.firstFit(room, ...)
  local n = select("#", ...)
  for i = 1, n do
    local t = select(i, ...)
    if i == n or HB.wide(t) <= room then return t end
  end
end

-- A part of a page with its own list: no box round it (Zach, 01/01/2027, "polished"). Its words start and end where the page does,
-- so the panel itself is 12 px wider on a side that touches the page's edge. label: its heading; note: small words at the right.
local PAD = 12
function HB.panel(parent, x, y, w, h, label)
  if x + w >= HB.PW - 1 then w = w + PAD end
  if x <= 0 then x, w = x - PAD, w + PAD end
  local p = CreateFrame("Frame", nil, parent)
  local put, wide = p.SetPoint, p.SetWidth   -- (a page that moves it counts from its own edge)
  p.SetPoint = function(self, a, bx, ...) if a == "TOPLEFT" and bx == 0 then bx = -PAD end return put(self, a, bx, ...) end
  p.SetWidth = function(self, n) if n >= HB.PW - 1 then n = HB.PW + 2 * PAD end return wide(self, n) end
  p:SetSize(w, h)
  p:SetPoint("TOPLEFT", x, -y)
  p.w, p.h = w, h
  p:Show()
  if label then
    p.label = text(p, 15)
    p.label:SetPoint("TOPLEFT", 13, -8)
    p.label:SetText(label)
    p.note = text(p, 12, "grey", "RIGHT")
    p.note:SetPoint("TOPRIGHT", -13, -11)
    p.note:SetPoint("LEFT", p.label, "RIGHT", 10, 0)
  end
  return p
end

-- A button (an arrow, like every Margin button), 26 high here. main: the page's one gold button.
function HB.button(parent, label, onClick, main)
  local b = ns.MarginAuction.goldButton(parent, label, onClick, nil, main)
  b:SetHeight(26)
  ns.MarginUI.buttonFont(b.text, 11)
  ns.MarginUI.fit(b, b.text, 34, 60)
  return b
end
-- A smaller one, 20 high, for inside panels and rows (gold words until 12/23/2026).
function HB.link(parent, label, onClick, main)
  local b = ns.MarginAuction.goldButton(parent, label, onClick, nil, main)
  b:SetHeight(20)
  ns.MarginUI.buttonFont(b.text, 11)
  ns.MarginUI.fit(b, b.text, 24, 34)
  return b
end
-- How many: a minus and a plus, two arrows pointing away from the number between them, which can be typed over (Zach,
-- 12/29/2026). s.set(n, step, thing): what it shows, for what. Your click or typing calls onSet(n, thing). s.off: at the least
-- of it the minus is an x, and calls onSet(0). s.live: what you type counts at once, not only with Enter.
local MOST = 9999   -- (ammo comes 200 at a time)
function HB.stepper(parent, h, onSet)
  local small = h < 26
  local w = small and 26 or 32
  local s = { n = 1, step = 1, thing = false, typing = false, off = false, live = false, at = 0 }
  local function go(n, thing)
    s.at = GetTime()
    if HB.drawing then C_Timer.After(0, function() onSet(n, thing) end) else onSet(n, thing) end   -- (its row went while you typed: not in the middle of a redraw)
  end
  local less = CreateFrame("Button", nil, parent)
  less:SetHeight(h)
  less.text = text(less, small and 11 or 13)
  less.text:SetText("\226\128\147")
  ns.MarginUI.backButton(less, less.text)
  ns.MarginUI.fit(less, less.text, 12, w)
  ns.MarginUI.press(less, less.text)
  local box = CreateFrame("EditBox", nil, parent)
  box:SetSize(small and 36 or 44, h)
  box:SetPoint("LEFT", less, "RIGHT", 3, 0)
  box:SetAutoFocus(false)
  box:SetFontObject(ChatFontNormal or GameFontHighlight)
  if ns.MARGIN_TEXT_FONT then box:SetFont(ns.MARGIN_TEXT_FONT, small and 12 or 13, "") end
  box:SetTextColor(1, 1, 1)
  box:SetJustifyH("CENTER")
  box:SetNumeric(true)
  box:SetMaxLetters(4)
  local edge, hole = box:CreateTexture(nil, "BACKGROUND"), box:CreateTexture(nil, "BORDER")
  edge:SetAllPoints()
  hole:SetPoint("TOPLEFT", 1, -1)
  hole:SetPoint("BOTTOMRIGHT", -1, 1)
  local function look(hot) edge:SetColorTexture(ns.MarginUI.rgb(hot and "goldHi" or "btnHot", 1)) end
  ns.MarginUI.onTheme(function() look(s.typing) hole:SetColorTexture(ns.MarginUI.rgb("navy", 1)) end)
  local more = (small and HB.link or HB.button)(parent, "+", function()
    s.finish()
    if s.n + s.step <= MOST then go(s.n + s.step, s.thing) end
  end)
  ns.MarginUI.fit(more, more.text, 12, w)
  more:SetPoint("LEFT", box, "RIGHT", 3, 0)
  local function whole(n) return math.min(math.ceil(n / s.step), math.floor(MOST / s.step)) * s.step end   -- (made two at a time: no 5)
  function s.finish(cancel)
    if not s.typing then return end
    local n, thing = tonumber(box:GetText()), s.typing
    s.typing = false
    box:ClearFocus()
    box:SetText(tostring(s.n))
    if not cancel and n and n > 0 and thing == s.thing and whole(n) ~= s.n then go(whole(n), thing) end
  end
  less:SetScript("OnClick", function()
    ns.MarginUI.click()
    s.finish()
    if s.n > s.step then go(s.n - s.step, s.thing)
    elseif s.off and GetTime() - s.at > 0.6 then go(0, s.thing) end   -- (clicking down fast stops at one)
  end)
  box:SetScript("OnEditFocusGained", function(self) s.typing = s.thing look(true) self:HighlightText() end)
  box:SetScript("OnEditFocusLost", function(self) look(false) self:HighlightText(0, 0) s.finish() end)
  box:SetScript("OnEnterPressed", function() s.finish() end)
  box:SetScript("OnEscapePressed", function() s.finish(true) end)
  box:SetScript("OnTextChanged", function(self, yours)
    local n = tonumber(self:GetText())
    if yours and s.live and s.typing and n and n > 0 then go(whole(n), s.typing) end
  end)
  if ns.MarginController and ns.MarginController.ignore then ns.MarginController.ignore(box) end
  function s.set(n, step, thing)
    if s.typing and s.typing ~= thing then s.finish(true) end
    s.n, s.step, s.thing = n, step or 1, thing or true
    if not s.typing then box:SetText(tostring(n)) end
    local least = n <= s.step
    ns.MarginUI.setText(less.text, least and s.off and "x" or "\226\128\147")
    less:SetEnabled(not least or s.off)
    less.text:SetAlpha((not least or s.off) and 1 or 0.35)   -- (the word only: a see-through arrow shows its seams)
  end
  function s.show(on) less:SetShown(on) box:SetShown(on) more:SetShown(on) end
  s.less, s.box, s.more, s.w = less, box, more, w * 2 + 6 + (small and 36 or 44)
  function s.before(b, gap)   -- in front of a button that hangs from the right
    for _, x in ipairs({ { more, b, gap }, { box, more, 3 }, { less, box, 3 } }) do x[1]:ClearAllPoints() x[1]:SetPoint("RIGHT", x[2], "LEFT", -x[3], 0) end
  end
  return s
end
-- One pick of a row of them (a tab, a spec, Herbs / Ore / Both): b.text is its word, b.pick(on) shows whether it's picked.
function HB.pick(parent, label, h)
  local b = CreateFrame("Button", nil, parent)
  b:SetHeight(h or 24)
  b.fill = ns.MarginUI.tab(b, false)
  b.text = text(b, 13, "grey")
  ns.MarginUI.word(b, b.text)
  b.text:SetText(label or "")
  ns.MarginUI.fit(b, b.text, 30, 50)
  b.on = false
  function b.pick(on)
    b.on = on and true or false
    ns.MarginUI.paint(b.fill, on and "on" or "normal")
    if on then b.text:SetTextColor(1, 1, 1) else b.text:SetTextColor(ns.MarginUI.rgb("grey")) end
  end
  b:SetScript("OnEnter", function() b.text:SetTextColor(1, 1, 1) end)
  b:SetScript("OnLeave", function() if not b.on then b.text:SetTextColor(ns.MarginUI.rgb("grey")) end end)
  ns.MarginUI.press(b, b.text)
  return b
end

-- The game's own tooltip for an item, with Margin's price lines in it, on rows, cards and the item page. Built and
-- tested, then turned off after Zach saw it in game (12/21/2026: "not worth it yet"). true brings all of it back.
HB.ITEM_TIPS = false
function HB.itemTip(owner, id)
  if not (HB.ITEM_TIPS and id and GameTooltip and GameTooltip.SetItemByID) then return end
  GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
  GameTooltip:SetItemByID(id)
  GameTooltip:Show()
end
local function rowTip(b)
  local r = b.r
  b.tipped = r and (r.item or r.name) or nil
  if not r then GameTooltip:Hide() return end
  if r.item or r.tip then
    if HB.ITEM_TIPS then HB.itemTip(b, r.item) end
    if r.tip then   -- its own lines, under the item's
      if not (HB.ITEM_TIPS and r.item) then GameTooltip:SetOwner(b, "ANCHOR_RIGHT") end
      pcall(r.tip, GameTooltip, b)
      GameTooltip:Show()
    end
  elseif HB.ITEM_TIPS and b.name.IsTruncated and b.name:IsTruncated() == true then   -- a name cut short, in full
    GameTooltip:SetOwner(b, "ANCHOR_RIGHT")
    GameTooltip:SetText(b.name:GetText() or "", 1, 1, 1)
    GameTooltip:Show()
  else GameTooltip:Hide() end
end
-- Rows in a panel: { icon, name, sub, mid, value, go, tip, item }. item (an id) shows that item's tooltip.
-- The value sits in a fixed column at the right and the
-- middle one left of it, so amounts line up; a long name is cut short instead of running into them. More rows than
-- fit scroll with the wheel. A row with mark (a picture: { file, left, right, top, bottom }) has it, then its sub, in
-- columns of their own past the longest name (farm routes). opts: whole (the grey part goes before a name is cut short; "sub": it goes in front instead, for a number that has to stay), top (first row's distance from the panel's top), n (rows), valueW, midW.
-- opts.tall: two lines a row (Zach's pick, 12/29/2026: "Lists that are nicer to read"): the name over its sub and middle, a
-- bigger icon (or art, a dungeon's picture), and a soft bar as long as part (0 to 1) says. Under the mouse a row becomes an
-- arrow. opts.act: a button at the right of each row (r.act its word); without the word, its middle stands there in grey.
-- r.on (a tall row): picked, the whole row in gold light. opts.right: what a right-click on a row does. opts.lead: a first column that wide, before the icon (r.lead).
local ROW, HIGH = 27, 37
HB.TALL = HIGH
local strip = ns.MarginUI.strip
-- A small line of the last days' prices, w wide: newest at the right with a dot. draw(nil): nothing.
function HB.spark(parent, w, h)
  local f = CreateFrame("Frame", nil, parent)
  f:SetSize(w, h)
  f.lines, f.pts = {}, false
  f.dot = f:CreateTexture(nil, "OVERLAY")
  f.dot:SetTexture(ns.MarginUI.MEDIA .. "Dot")
  f.dot:SetSize(5, 5)
  ns.MarginUI.onTheme(function() f.dot:SetVertexColor(ns.MarginUI.rgb("btnMain", 1)) for _, l in ipairs(f.lines) do l:SetColorTexture(ns.MarginUI.rgb("grey", 0.75)) end end)
  function f.draw(pts)
    if pts == f.pts then return end
    f.pts = pts or false
    local n, lo, hi = pts and #pts or 0, math.huge, 0
    for i = 1, n do lo, hi = math.min(lo, pts[i]), math.max(hi, pts[i]) end
    local on = n >= 2 and hi > 0 and f.CreateLine ~= nil
    f:SetShown(on)
    if not on then return end
    local function at(i) return 2 + (i - 1) * (w - 5) / (n - 1), 2 + (hi > lo and (pts[i] - lo) / (hi - lo) or 0.5) * (h - 4) end
    for i = 1, n - 1 do
      local l = f.lines[i]
      if not l then
        l = f:CreateLine(nil, "ARTWORK")
        l:SetThickness(1.5)
        l:SetColorTexture(ns.MarginUI.rgb("grey", 0.75))
        f.lines[i] = l
      end
      local x, y = at(i)
      local x2, y2 = at(i + 1)
      l:SetStartPoint("BOTTOMLEFT", f, x, y)
      l:SetEndPoint("BOTTOMLEFT", f, x2, y2)
      l:Show()
    end
    for i = n, #f.lines do f.lines[i]:Hide() end
    local x, y = at(n)
    f.dot:ClearAllPoints()
    f.dot:SetPoint("CENTER", f, "BOTTOMLEFT", x, y)
  end
  return f
end
-- A row's light is only noted here; the list has one arrow for all of them (light), so it can glide from row to row.
local Flag = {}
Flag.__index = Flag
function Flag:SetShown(on) self.on = on and true or false end
function Flag:Show() self.on = true end
function Flag:Hide() self.on = false end
function Flag:IsShown() return self.on end
HB.ROW = ROW
HB.SAYROOM = W - 18 - 300   -- (the words at the bottom end before Upload code)
local function markColumn(L, ruler)   -- where the pictures go: past the longest name (measured again when the list changes)
  local key, wide = #L.data .. (L.data[1] and L.data[1].name or ""), 0
  if L.markKey == key then return L.markAt end
  for _, r in ipairs(L.data) do
    ruler:SetText(r.name or "")
    wide = math.max(wide, ruler:GetStringWidth())
  end
  ruler:SetText("")
  L.markKey, L.markAt = key, 9 + math.ceil(wide) + 14
  return L.markAt
end
local TAIL = 100   -- the room a list leaves at the end of its rows for the one thing you can do with them
local function tallRow(L, b, r)
  local pic = r.art or r.icon
  b.icon:SetShown(pic ~= nil)
  if pic then
    b.icon:SetTexture(pic)
    if r.art and ns.MarginItems and ns.MarginItems.artCrop then ns.MarginItems.artCrop(b.icon, r.art, 1, 0.42, 0.45) else b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93) end
  end
  local x, right = pic and 46 or 11, 16 + L.tail
  if L.act then
    b.act:SetShown(r.act ~= nil)
    b.side:SetShown(r.act == nil)
    if r.act then
      if b.act.word ~= r.act then b.act.word = r.act b.act:SetLabel(r.act) ns.MarginUI.fit(b.act, b.act.text, 24, 52) end
    else ns.MarginUI.setText(b.side, r.mid) end
    right = L.act + 24
  end
  ns.MarginUI.setText(b.value, r.value)
  b.value:SetPoint("RIGHT", -right, 0)
  local low = r.sub or ""
  if not L.act and (r.mid or "") ~= "" then low = low ~= "" and low .. S("grey") .. " \194\183 |r" .. r.mid or r.mid end
  local room = -right - ((r.value or "") ~= "" and L.valueW + 8 or 0)
  b.name:SetPoint("LEFT", x, low ~= "" and 8 or 0)
  b.low:SetPoint("LEFT", x, -8)
  b.name:SetPoint("RIGHT", room, low ~= "" and 8 or 0)
  b.low:SetPoint("RIGHT", room, -8)
  ns.MarginUI.setText(b.name, r.name or "")
  ns.MarginUI.setText(b.low, low)
  b.soft:SetShown(r.part ~= nil or r.on == true)
  if (r.on or false) ~= b.lit then b.lit = r.on or false b.tint() end
  if r.on or r.part then b.soft.width(r.on and L.w - 8 or math.max(30, math.min(1, r.part) * (L.w - 8 - L.valueW))) end
end
local GLIDE, SPARE = 0.13, 3
local function drawRow(L, b, r)
  b.r = r
  if L.tall then return tallRow(L, b, r) end
  b.icon:SetShown(r.icon ~= nil)
  if r.icon then b.icon:SetTexture(r.icon) end
  if L.lead then ns.MarginUI.setText(b.lead, r.lead) end
  b.name:SetPoint("LEFT", (r.icon and 36 or 9) + (L.lead or 0), 0)
  ns.MarginUI.setText(b.mid, r.mid)
  ns.MarginUI.setText(b.value, r.value)
  -- the name gets whatever the columns in use leave
  local middle = (r.mid or "") ~= ""   -- (nothing between: up to where the value really starts)
  local right = 9 + L.tail + ((r.value or "") ~= "" and (middle and L.valueW or math.min(L.valueW, math.ceil(b.value:GetStringWidth()) + 6)) + 6 or 0) + (middle and (r.midW or L.midW) + 6 or 0)
  if L.spark then
    if not b.spark and r.line10 then b.spark = HB.spark(b, L.spark, 18) b.spark:SetPoint("RIGHT", -right - 8, 0) end
    if b.spark then b.spark.draw(r.line10) end
    right = right + L.spark + 20
  end
  b.name:SetPoint("RIGHT", -right, 0)
  local sub = r.sub
  if r.mark or b.mark then
    if not b.mark then
      b.mark = b:CreateTexture(nil, "ARTWORK")
      b.mark:SetSize(18, 18)
      b.tag = text(b, 13, "grey")
    end
    b.mark:SetShown(r.mark ~= nil)
    b.tag:SetShown(r.mark ~= nil)
    if r.mark then
      local at = L.markCol
      b.mark:SetTexture(r.mark[1])
      b.mark:SetTexCoord(r.mark[2], r.mark[3], r.mark[4], r.mark[5])
      b.mark:SetPoint("LEFT", at, 0)
      b.tag:SetPoint("LEFT", at + 26, 0)
      ns.MarginUI.setText(b.tag, r.sub)
      sub = nil
    end
  end
  local full = (r.name or "") .. (sub and (S("grey") .. "  " .. sub .. "|r") or "")
  if L.whole and sub then full = HB.firstFit(L.whole - 8 - right - (r.icon and 36 or 9), full, L.subFirst and S("grey") .. sub .. "|r " .. (r.name or "") or r.name or "") end
  ns.MarginUI.setText(b.name, full)
end
-- The arrow goes to the row under the mouse, else to the picked one. On the way it's under the mouse itself and settles on a row as
-- you slow down: one even move. (It went row by row at first, starting over at each, and looked like hitching: Zach's recording,
-- 01/01/2027. On that recording this changes its speed a fifth as often and is half as far behind.)
local function glide(L, dt)
  local hi, to = L.hi, L.hiTo
  local _, cy = GetCursorPosition()
  cy = (cy or 0) / (L.panel:GetEffectiveScale() or 1) - (L.panel:GetTop() or 0)
  local fast = L.cy and dt > 0 and math.abs(cy - L.cy) / dt or 0
  L.cy = cy
  L.pull = L.pull + ((L.under and math.max(0, math.min(1, (fast - 60) / 160)) or 0) - L.pull) * math.min(1, dt * 20)
  local want = to + L.pull * math.max(-L.high / 2, math.min(L.high / 2, cy - to + L.high / 2))
  local y = want + (L.hiY - want) * math.exp(-55 * dt)
  if math.abs(y - to) < 0.3 and L.pull < 0.02 then y = to end
  L.stand(ns.MarginUI.motion() and y or to)
  if L.hero then L.hero.look() end
  if y == to and not L.under then hi:SetScript("OnUpdate", nil) end
end
local function light(L)
  if L.moving then return end   -- (a list on the move: once it stands)
  local to
  for i, b in ipairs(L.rows) do if b.hot.on and b.over then to = i end end
  L.under = to ~= nil
  if not to then for i, b in ipairs(L.rows) do if b.hot.on then to = i break end end end
  local near = L.lit or GetTime() - L.gone < 0.05   -- (from row to row the mouse leaves one before it's on the next)
  if L.lit and not to then L.gone = GetTime() end
  L.lit = to or false
  L.hi:SetShown(to ~= nil)
  if not to then L.hi:SetScript("OnUpdate", nil) return end
  L.hiTo = -L.top - (to - 1) * L.high
  if not near or not L.hiY or not ns.MarginUI.motion() then
    L.cy, L.pull = nil, 0
    L.stand(L.hiTo)
  end
  L.hi:SetScript("OnUpdate", (L.hiY ~= L.hiTo or L.under and (L.tail > 0 or ns.MarginUI.motion())) and L.glide or nil)
end
-- Every row off px from its own place, and the thin gold line that says where you are in the list.
local function place(L, off)
  L.off = off
  for i, b in ipairs(L.rows) do b:SetPoint("TOPLEFT", 4, -(i - 1) * L.high - off) b:SetPoint("TOPRIGHT", -4, -(i - 1) * L.high - off) end
  for _, b in ipairs(L.spare) do if b.slot then b:SetPoint("TOPLEFT", 4, -b.slot * L.high - off) b:SetPoint("TOPRIGHT", -4, -b.slot * L.high - off) end end
  local n, k = #L.data, #L.rows
  L.track:SetShown(n > k and k > 0)
  L.thumb:SetShown(n > k and k > 0)
  if n <= k or k == 0 then return end
  local tall = k * L.high - 8
  local t = math.max(18, tall * k / n)
  L.track:SetHeight(tall)
  L.thumb:SetHeight(t)
  L.thumb:SetPoint("TOPRIGHT", L.track, "TOPRIGHT", 0, -(tall - t) * math.max(0, math.min(1, (L.first - 1 - off / L.high) / (n - k))))
end
local function drawRows(L)
  local n = #L.data
  L.first = math.max(1, math.min(L.first, n - #L.rows + 1))
  if n > 0 and L.data[1].mark and L.rows[1] then
    if not L.ruler then L.ruler = text(L.rows[1], 12) L.ruler:SetAlpha(0) L.ruler:SetPoint("LEFT") end
    L.markCol = markColumn(L, L.ruler)
  end
  for i, b in ipairs(L.rows) do
    local r = L.data[L.first + i - 1]
    if r then
      drawRow(L, b, r)
      b:EnableMouse((r.go or r.tip or (HB.ITEM_TIPS and r.item)) and true or false)
      b:Show()
      b.hot:SetShown(b.over and r.go ~= nil or L.hero and L.hero.is(L, r))
      -- scrolled or refreshed under the mouse: the tooltip follows to the item that's there now
      if b.over and not L.moving and b.tipped ~= (r.item or r.name) then rowTip(b) end
    else
      b.r = false
      b:Hide()
      b.hot:Hide()
      if b.over then b.over = false GameTooltip:Hide() end
    end
  end
  if L.empty then L.empty:SetText(n == 0 and (L.emptyText or "") or "") end
  if L.more then L.more:SetText(n > #L.rows and (L.first .. "-" .. math.min(n, L.first + #L.rows - 1) .. " of " .. n) or "") end
  place(L, L.off)
  light(L)
  if L.hero then L.hero.seat() end
end
local function makeRow(L)
  local opts, b = L.opts, CreateFrame("Button", nil, L.clip)
  b.over, b.slot, b.r, b.tipped, b.mark, b.spark, b.lit = false, false, false, false, false, false, false
  b.list = L
  b:SetFrameLevel(L.clip:GetFrameLevel() + 1)   -- (over the arrow)
  b:SetHeight(L.high)
  b.hot = setmetatable({ on = false }, Flag)
  b.soft = opts.tall and strip(b, 9) or false
  function b.tint()
    if not b.soft then return end
    local r, g, bl = ns.MarginUI.rgb(b.lit and "goldHi" or "btnHot")
    b.soft.color(r, g, bl, b.lit and 0.34 or 0.5)
  end
  ns.MarginUI.onTheme(b.tint)
  b.icon = b:CreateTexture(nil, "ARTWORK")
  b.icon:SetSize(opts.tall and 28 or 18, opts.tall and 28 or 18)
  b.icon:SetPoint("LEFT", 9 + (opts.lead or 0), 0)
  b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  if opts.lead then b.lead = text(b, 13, "grey") b.lead:SetPoint("LEFT", 9, 0) end
  b.name = text(b, 13)
  b.value = text(b, 13, nil, "RIGHT")
  if opts.tall then b.low = text(b, 12, "grey") end
  if opts.act then
    b.act = HB.link(b, "", function() if b.r and b.r.go then b.r.go() end end)
    b.act:SetPoint("RIGHT", -14, 0)
    b.act.word = false
    b.side = text(b, 12, "grey", "RIGHT")
    b.side:SetPoint("RIGHT", -16, 0)
  end
  b.value:SetPoint("RIGHT", -9 - L.tail, 0)
  b.mid = text(b, 13, nil, "RIGHT")
  b.mid:SetPoint("RIGHT", -9 - L.tail - L.valueW - 6, 0)
  b:SetScript("OnEnter", function(self)
    local r = self.r
    if not r then return end
    self.over = true
    if r.go then self.hot:Show() end
    light(L)
    if L.hero then L.hero.seat() if r.go then L.hero.point(L, self) end end
    if not L.moving then rowTip(self) end
  end)
  b:SetScript("OnLeave", function(self)
    self.over = false
    self.hot:SetShown(L.hero and self.r and L.hero.is(L, self.r) or false)
    light(L)
    if L.hero then L.hero.seat() end
    GameTooltip:Hide()
  end)
  b:SetScript("OnHide", function(self)
    self.hot:Hide()
    if self.over then self.over = false GameTooltip:Hide() end
  end)
  if opts.right then b:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
  b:SetScript("OnClick", function(self, button)
    if button == "RightButton" and opts.right then if self.r then opts.right(self.r) end return end
    if self.r and L.hero and L.hero.onto(self) then ns.MarginUI.click() L.hero.act() return end
    if self.r and self.r.go then ns.MarginUI.click() self.r.go() end
  end)
  b:SetScript("OnMouseDown", function(self, button) if button == "LeftButton" and L.hero and L.hero.onto(self) then ns.MarginUI.hold(L.hero.also, true) end end)
  b:SetScript("OnMouseUp", function() if L.hero then ns.MarginUI.hold(L.hero.also, false) end end)
  b:Hide()
  return b
end
-- d rows further (or back): what's there is right at once, and the rows glide to it, with those that leave still in sight.
local function scroll(L, d)
  local was = L.first
  L.first = math.max(1, math.min(was + d, #L.data - #L.rows + 1))
  d = L.first - was
  if d == 0 then return false end
  local off = math.max(-SPARE, math.min(SPARE, L.off / L.high + d)) * L.high   -- (still gliding from the one before)
  L.moving = ns.MarginUI.motion()
  drawRows(L)
  if not L.moving then return true end
  local k = math.ceil(math.abs(off) / L.high - 0.001)
  for i = 1, SPARE do
    local b = L.spare[i] or makeRow(L)
    L.spare[i] = b
    local slot = i <= k and (off > 0 and -i or #L.rows + i - 1)
    local r = slot and L.data[L.first + slot]
    b.slot = r and slot or false
    b:SetShown(r ~= nil and r ~= false)
    if r then drawRow(L, b, r) b:EnableMouse(false) end
  end
  ns.MarginUI.tween(L, off, 0, GLIDE, function(v) place(L, v) end, function()
    L.moving = false
    for _, b in ipairs(L.spare) do b.slot = false b:Hide() end
    for _, b in ipairs(L.rows) do if b.over and b.r and b.tipped ~= (b.r.item or b.r.name) then rowTip(b) end end
    light(L)
  end)
  return true
end
local function roomier(w) return math.ceil((w or 92) * 13 / 12) end   -- (the columns were measured for letters a size smaller)
function HB.rows(panel, opts)
  opts = opts or {}
  local top = opts.top or (panel.label and 32 or 8)
  local L = { panel = panel, opts = opts, hero = false, rows = {}, spare = {}, data = {}, first = 1, off = 0, lit = false, hiY = false, hiTo = 0, pull = 0, under = false, gone = 0, moving = false,
    valueW = opts.tall and (opts.valueW or 92) or roomier(opts.valueW), midW = roomier(opts.midW), emptyText = opts.empty, whole = opts.whole and panel.w or nil, spark = opts.spark or nil }
  L.subFirst = opts.whole == "sub" or nil
  L.top, L.high = top, opts.tall and HIGH or ROW
  L.tall, L.act, L.w, L.lead = opts.tall and true or nil, opts.act, panel.w, opts.lead
  L.tail = opts.tail and TAIL or 0   -- (tail: room at the end of its rows for the button that goes with the bar)
  local n = opts.n or math.floor((panel.h - top - 6) / L.high)
  L.clip = CreateFrame("Frame", nil, panel)   -- (rows on the move are cut off at the list's own ends)
  L.clip:SetPoint("TOPLEFT", 0, -top)
  L.clip:SetPoint("TOPRIGHT", 0, -top)
  L.clip:SetHeight(math.max(1, n * L.high))
  L.clip:SetFrameLevel(panel:GetFrameLevel() + 3)   -- well over the arrow: on its level, the game drew the arrow last, over the picked row's price (Zach's screenshot, 01/01/2027)
  if L.clip.SetClipsChildren then L.clip:SetClipsChildren(true) end
  L.hi = CreateFrame("Frame", nil, panel)
  L.hi:SetFrameLevel(panel:GetFrameLevel() + 1)
  L.hi:SetHeight(L.high)
  L.hi.arrow = strip(L.hi, opts.tall and 12 or 9, true)
  L.hi.arrow.width(panel.w - 8)
  L.hi.arrow:SetShown(true)
  L.hi:Hide()
  ns.MarginUI.onTheme(function() local r, g, bl = ns.MarginUI.rgb("btnHot") L.hi.arrow.color(r, g, bl, 0.95) end)
  panel:HookScript("OnSizeChanged", function(_, w) if (w or 0) > 20 then L.hi.arrow.width(w - 8) end end)
  for i = 1, n do L.rows[i] = makeRow(L) end
  L.empty = text(panel, 13, "grey")
  L.empty:SetPoint("TOPLEFT", 13, -top - 5)
  L.empty:SetPoint("RIGHT", -13, 0)
  L.empty:SetWordWrap(true)
  if opts.more then L.more = opts.more end
  L.track, L.thumb = panel:CreateTexture(nil, "ARTWORK"), panel:CreateTexture(nil, "OVERLAY")
  L.track:SetWidth(2)
  L.track:SetPoint("TOPRIGHT", 5, -top - 4)
  L.thumb:SetWidth(2)
  ns.MarginUI.onTheme(function() L.track:SetColorTexture(ns.MarginUI.rgb("btn", 0.7)) L.thumb:SetColorTexture(ns.MarginUI.rgb("btnMain", 0.9)) end)
  L.track:Hide()
  L.thumb:Hide()
  L.light = function() light(L) end
  function L.glide(_, dt) glide(L, dt) end
  function L.stand(y)   -- the arrow at y, and the button with it
    if y == L.hiY then return end
    L.hiY = y
    L.hi:SetPoint("TOPLEFT", 4, y)
    L.hi:SetPoint("TOPRIGHT", -4, y)
  end
  ns.MarginController.list(L.rows, function() return L.rows end, function(d) return scroll(L, d) end)   -- (L.rows: fewer after L.show)
  panel:EnableMouseWheel(true)
  panel:SetScript("OnMouseWheel", function(_, d) if #L.data > #L.rows then scroll(L, -d * 3) end end)
  function L.show(k)   -- fewer rows than were built (a shorter panel)
    if L.all == nil then L.all = L.rows end
    if #L.rows == k then return end
    L.rows = {}
    for i, b in ipairs(L.all) do if i <= k then L.rows[i] = b else b.r = false b:Hide() end end
    L.clip:SetHeight(math.max(1, #L.rows * L.high))
  end
  function L.set(data, keep)   -- keep: a redraw of the same list stays where you scrolled to
    L.data = data
    if not keep then L.first = 1 end
    drawRows(L)
  end
  place(L, 0)
  return L
end

-- A page's buttons (Zach, 01/01/2027: "Could button placement be better?", then "Go with 2"): one spot on every page, at the
-- right, across from its name; the bottom is only for your auction house, Scan and Sync. y: where the page's name is. What
-- comes back places them: the ones showing, in order, the last at the edge; it says how much room they take. They stand on the
-- lowest line of the heading: up (true) when that's the number's own line or there's no number (further down they hung in the
-- middle of nothing: "in a very weird position", Zach, 01/01/2027).
HB.HERO, HB.UP = 88, 25
function HB.acts(on, y)
  local sig = ""
  return function(list, up)
    local now, nxt, wide = up and "up " or "", nil, 0
    for i, b in ipairs(list) do if b:IsShown() then now = now .. i .. " " end end
    local moved = now ~= sig   -- (anchored to each other from the right: a new word on one needs nothing)
    sig = now
    for i = #list, 1, -1 do
      local b = list[i]
      if b:IsShown() then
        if moved then
          b:ClearAllPoints()
          if nxt then ns.MarginUI.before(b, nxt) else b:SetPoint("BOTTOMRIGHT", on, "TOPRIGHT", 0, -y - HB.HERO + 10 + (up and HB.UP or 0)) end
        end
        wide = wide + b:GetWidth() - (nxt and ns.MarginUI.overlap(nxt) or 0)
        nxt = b
      end
    end
    if moved and nxt then ns.MarginUI.alone(nxt) end
    return wide
  end
end
-- A page's heading, as on the lists: its name, its number with a word or two beside it, and one line under them. No number: the
-- line comes up. What's under a heading counts from p.top, which moves down with it. h.acts(list): the page's buttons.
function HB.head(p, y)
  y = y or p.top
  p.top, p.headed = y + HB.HERO - 58, true
  local h = { top = y, wide = 0 }
  h.name = text(p, 24, "white")
  h.name:SetPoint("TOPLEFT", 1, -y)
  h.big = text(p, 18, "white")
  h.big:SetPoint("TOPLEFT", 1, -y - 31)
  h.under = text(p, 13)
  h.under:SetPoint("BOTTOMLEFT", h.big, "BOTTOMRIGHT", 7, 1)
  h.sub = text(p, 13)
  h.low = false
  local place = HB.acts(p, y)
  h.list = false
  function h.room() return HB.PW - 2 - (h.wide > 0 and h.wide + 16 or 0) end   -- for the line: beside the buttons
  function h.acts(list)
    h.list = list
    h.wide = place(list, not h.low)
    h.sub:SetWidth(h.room())
  end
  function h.set(name, sub, big, under)
    local low = (big or "") ~= ""
    if low ~= h.low or not h.drawn then
      h.low, h.drawn = low, true
      h.sub:SetPoint("TOPLEFT", 1, -y - (low and 57 or 33))
      if h.list then h.wide = place(h.list, not low) end
    end
    h.name:SetWidth(HB.PW - 2)
    h.sub:SetWidth(h.room())
    ns.MarginUI.setText(h.name, name)
    ns.MarginUI.setText(h.big, big or "")
    ns.MarginUI.setText(h.under, low and under or "")
    ns.MarginUI.setText(h.sub, (tostring(sub or ""):gsub(S("grey"), S("soft"))))
  end
  return h
end

-- What a list's row says, big, over the picture at the top of its page (the website's "one answer"): its name, its number, one
-- line. The first row to start with, then whichever one the mouse rests on. A click on a row opens it; the one thing you can do
-- with it right there (r.also: { word, what it does }) is a small button at the end of the bar, in the colour of the main
-- buttons (Zach, 01/01/2027: "on the line of the item it'll need to stand out a bit more"); it's fastened to the bar, so the two
-- move as one (in the middle of the row, and a moment behind, it was "in an awkward spot"). opts: unit (what the number
-- is), open (the folded bar's word for it; r.open: that row's), up (that button is up here instead, where every page has its
-- buttons, for the one on top: the routes, Zach, 01/01/2027: "option 4 is good for the button in gathering"). r.unit and r.line are the row's own; r.art a dungeon, r.route
-- a farm route: its picture.
local REST = 0.13   -- this long on a row before it goes on top
function HB.hero(p, opts)
  local h = { L = false, r = false, lists = {}, turn = 0 }
  local y = p.top - HB.HERO
  h.name = text(p, 24, "white")
  h.name:SetPoint("TOPLEFT", 1, -y)
  h.name:SetPoint("RIGHT", -3, 0)
  h.value = text(p, 18)
  h.value:SetPoint("TOPLEFT", 1, -y - 31)
  h.unit = text(p, 13)
  h.unit:SetPoint("BOTTOMLEFT", h.value, "BOTTOMRIGHT", 7, 1)
  h.line = text(p, 13)
  h.line:SetPoint("TOPLEFT", 1, -y - 57)
  function h.act()
    local r = opts.up and h.r or h.row and h.row.r
    if r and r.also then r.also[2]() end
  end
  h.also = HB.link(p, "", h.act, true)
  h.wide = 0
  local place = opts.up and HB.acts(p, y)
  if not opts.up then h.also:SetHeight(18) end
  h.also:EnableMouse(opts.up == true)   -- (on a row: its row takes the click: with the mouse on the button itself the rows under it wouldn't know you've moved on)
  h.also.word, h.also.over, h.row = "", false, false
  h.also:Hide()
  function h.onto(b) return h.row == b and h.also:IsShown() and h.also:IsMouseOver() == true end
  function h.look()   -- lit while the mouse is within it
    local on = h.row and h.row.over and h.onto(h.row) or false
    if on == h.also.over then return end
    h.also.over = on
    if on then h.also:LockHighlight() else h.also:UnlockHighlight() ns.MarginUI.hold(h.also, false) end
  end
  function h.seat()   -- at the end of the bar, for the row it's on: the one under the mouse, else the picked one
    local under, picked
    for _, l in ipairs(h.lists) do
      for _, b in ipairs(l.rows) do
        if b.r and b:IsShown() then
          if b.over and b.r.go then under = under or b end
          if h.is(l, b.r) then picked = picked or b end
        end
      end
    end
    if opts.up then
      local a = h.r and h.r.also or nil
      h.also:SetShown(a ~= nil)
      if a and h.also.word ~= a[1] then
        h.also.word = a[1]
        h.also:SetLabel(a[1])
        ns.MarginUI.fit(h.also, h.also.text, 34, 90)
      end
      h.wide = place({ h.also })
      return
    end
    local row = under or picked
    local also = row and row.list.tail > 0 and row.r.also or nil
    h.row = also and row or false
    h.also:SetShown(also ~= nil)
    h.look()
    if not also then return end
    if h.also.word ~= also[1] then
      local least = math.max(TAIL - 14, h.also.over and h.also:GetWidth() or 0)   -- (one width, whatever it says, and nothing shrinks away from your mouse)
      h.also.word = also[1]
      h.also:SetLabel(also[1])
      ns.MarginUI.fit(h.also, h.also.text, 20, least)
    end
    local l = row.list
    if h.list ~= l then   -- (fastened to the bar, over the rows: it moves with it and never on its own)
      h.list = l
      h.also:SetFrameLevel(l.clip:GetFrameLevel() + 4)
      h.also:ClearAllPoints()
      h.also:SetPoint("RIGHT", l.hi, "RIGHT", l.tall and -17 or -13, 0)
    end
  end
  function h.add(L) L.hero = h h.lists[#h.lists + 1] = L return L end
  function h.is(L, r) return h.r and h.L == L and r ~= nil and h.r.name == r.name and h.r.item == r.item and r.go ~= nil end
  function h.show(L, r)
    h.L, h.r = L or false, r or false
    for _, x in ipairs({ h.value, h.unit }) do x:SetShown(r ~= nil) end
    h.seat()
    for _, l in ipairs(h.lists) do
      for _, b in ipairs(l.rows) do if b.r then b.hot:SetShown(b.over and b.r.go ~= nil or h.is(l, b.r)) end end
      l.light()
    end
    if not r then   -- an empty list: what the page is for
      local spec = HB.pages[HB.current() or ""]
      ns.MarginUI.setText(h.name, spec and spec.label or "")
      ns.MarginUI.setText(h.line, spec and HB.SAYS[spec.key] and HB.SAYS[spec.key]:gsub("^%l", string.upper) .. "." or "")
      HB.picked = nil
      HB.band()
      return
    end
    ns.MarginUI.setText(h.name, HB.onArt(r.name))
    ns.MarginUI.setText(h.value, r.big or r.value or "")
    local unit = (r.big or r.value or "") ~= "" and (r.unit or opts.unit) or ""   -- (a row that only says something has no number)
    ns.MarginUI.setText(h.unit, unit)
    local room = HB.PW - 4 - (h.wide > 0 and h.wide + 16 or 0)
    local sub, mid = r.line or r.sub or "", r.line and "" or r.mid or ""
    sub, mid = sub:gsub(S("grey"), S("soft")), mid:gsub(S("grey"), S("soft"))   -- (over a picture: a lighter grey)
    ns.MarginUI.setText(h.line, mid ~= "" and sub ~= "" and HB.firstFit(room, sub .. S("soft") .. " \194\183 |r" .. mid, sub) or sub ~= "" and sub or mid)
    HB.picked = { page = HB.current(), name = r.name, value = r.big or r.value or "", unit = unit, line = h.line:GetText() or "", go = r.go, open = r.open or opts.open, art = r.art, route = r.route }
    HB.band(r.art, r.route)
  end
  function h.point(L, b)   -- the mouse is on a row
    h.turn = h.turn + 1
    local mine, r = h.turn, b.r
    if h.is(L, r) then return end
    local function look()
      local x, at = GetCursorPosition()
      C_Timer.After(REST, function()
        if h.turn ~= mine or not b.over or b.r ~= r or not HB.shown() or HB.pages[HB.current()].frame ~= p then return end
        local x2, at2 = GetCursorPosition()
        if opts.up and math.abs(x2 - x) + math.abs(at2 - at) > 6 then return look() end   -- (only passing, on its way up to the button: what that's for stays)
        h.show(L, r)
      end)
    end
    look()
  end
  function h.settle(fresh)   -- after a redraw: the same one with its new numbers, or the first there is
    local L, r
    if h.r and not fresh then
      for _, l in ipairs(h.lists) do for _, x in ipairs(l.data) do if not r and h.is(l, x) then L, r = l, x end end end
    end
    for _, l in ipairs(h.lists) do
      if not r and l.panel:IsShown() then for _, x in ipairs(l.data) do if x.go then L, r = l, x break end end end
    end
    h.show(L, r)
  end
  p.hero = h
  return h
end

-- The Windows app puts new prices in the addon's folder about every hour; the game only reads them at login and /reload.
-- So: a Reload button once yours are over 2 hours old, with the app, never in a fight, and not twice for the same prices.

function HB.canReload(secs)
  local app = type(ns.MarginAccounts) == "table" and ns.MarginAccounts.app
  if not (app and secs and secs >= 7200) or InCombatLockdown and InCombatLockdown() then return false end
  local d, file = gdb(), ns.MarginPrices and tonumber(ns.MarginPrices.time)
  if not (file and (GetServerTime and GetServerTime() or time()) - file >= 7200) then return false end
  return not (d and type(d.reloaded) == "table" and d.reloaded[1] == file and time() - (d.reloaded[2] or 0) < 3600)
end
local function reloadNow()
  if not ReloadUI or InCombatLockdown and InCombatLockdown() then return end
  local d = gdb()
  if d then d.reloaded = { ns.MarginPrices and tonumber(ns.MarginPrices.time), time() } end   -- (none newer came: not asked again for an hour)
  ReloadUI()
end

-- ---------------------------------------------------------------- pages
-- HB.add(section, { key, label (its tab), feature, show (an extra test), build(p), refresh(p, arg) })
-- Seven sections (Zach, 01/01/2027: "condense our menus ... Less to click through, more obvious options", then Gathering, Dungeons
-- and Raid each on their own, "Most people attribute farming to dungeons and gathering to profs", and no Plan). A tab can be more than one
-- list: its picks, at the right of the tabs, are one click each (HB.picks). A page with pick = true is one of those, tab = whose.
local ORDER = { "crafting", "gathering", "dungeons", "raid", "prices", "trade", "gold", "settings" }
local SECTION = { crafting = { "Crafting" }, gathering = { "Gathering" }, dungeons = { "Dungeons" }, raid = { "Raid" }, prices = { "Prices" }, trade = { "Buy & sell" }, gold = { "Gold" }, settings = { "Settings" } }
local pages, bySection = {}, {}
for _, s in ipairs(ORDER) do bySection[s] = {} end
HB.pages, HB.ORDER, HB.SECTION, HB.bySection = pages, ORDER, SECTION, bySection
bySection.all = {}   -- (the fan: every section at once, in none of them)
function HB.add(section, spec)
  spec.section = section
  pages[spec.key] = spec
  if spec.hidden or spec.pick then return end   -- (opened from another page, or one of a tab's picks: no tab)
  local t = bySection[section]
  local at = spec.first and 1 or #t + 1
  for i, s in ipairs(t) do if s.key == spec.after then at = i + 1 end end   -- (after: the tab it goes behind)
  table.insert(t, at, spec)
end
local function usable(spec)
  if spec.feature and not ns.MarginUI.on(spec.feature) then return false end
  if spec.show and not spec.show() then return false end
  return true
end
-- tab -> { { its word (or what gives it), page, set = done before it opens, on = is it this one (two picks can be one page) }, ... }
local PICKS = {}
HB.PICKS = PICKS
function HB.picks(tab, list) PICKS[tab] = list end
local function picksOf(tab)   -- the ones that are on
  local out = {}
  for _, k in ipairs(PICKS[tab] or {}) do if pages[k[2]] and usable(pages[k[2]]) then out[#out + 1] = k end end
  return out
end
HB.picksOf = picksOf
-- The tab a page belongs to: its own, or the one it was opened from (an item's page).
local function tabOf(spec)
  for _ = 1, 5 do
    local up = spec.tab and pages[spec.tab]
    if not up then break end
    spec = up
  end
  return spec
end
function HB.usable(key) return pages[key] ~= nil and usable(pages[key]) end
function HB.tabOf(key) return pages[key] and tabOf(pages[key]) end
function HB.tabsOf(section)
  local out = {}
  for _, spec in ipairs(bySection[section] or {}) do if usable(spec) or picksOf(spec.key)[1] then out[#out + 1] = spec end end
  return out
end

-- ---------------------------------------------------------------- the window
local frame
local current, currentArg          -- the page on screen
local lastIn = {}                  -- section -> the tab you were last on
local nameTries = 0                -- how often this page may still be drawn again for names that weren't there yet
-- A redraw nobody clicked for (the clock, a name or a price that came in) is work in one frame, and while your mouse crosses the
-- window that frame shows (Zach, 01/01/2027: "perfectly smooth no matter what"). So it waits until the mouse stands still.
local STILL = 0.4
local late, rest, atX, atY = false, STILL, 0, 0
function HB.calm() return rest >= STILL or not HB.shown() end
function HB.later()
  if HB.calm() then HB.refresh() else late = true end
end
local function namesMissing()
  local IT = ns.MarginItems
  if not (IT and IT.missing) then return false end
  IT.missing = nil
  nameTries = nameTries - 1
  return nameTries >= 0
end
local past = {}                    -- the pages before this one, for Back: { key, arg, tab }, newest last

-- A page's tabs, along its top (none when its section has just one page).
local function layoutTabs()
  for _, b in ipairs(frame.tabs) do b:Hide() end
  local top = tabOf(pages[current])        -- (an item's page keeps the tab it came from lit)
  local list = HB.tabsOf(top.section)
  if #list < 2 then return end
  local on = top.key
  local x = 0
  for i, t in ipairs(list) do
    local b = frame.tabs[i]
    if not b then
      b = HB.pick(frame.main, nil, 26)
      b:SetScript("OnClick", function(self) HB.go(self.page) end)
      b.page = false
      HB.says(b, function() return b.page and HB.pageSays(b.page) end)
      frame.tabs[i] = b
    end
    b.page = t.key
    b.text:SetText(t.label)
    ns.MarginUI.refit(b)
    b.pick(t.key == on)
    b:ClearAllPoints()
    if i == 1 then b:SetPoint("TOPLEFT") else ns.MarginUI.after(b, frame.tabs[i - 1]) end
    b:Show()
  end
end

-- The tab's picks, at the right on the same line. Only on the picks' own pages: one opened from them has Back.
local function layoutPicks()
  local spec = pages[current or ""]
  if not spec then return end
  local top = tabOf(spec)
  local list = (spec == top or spec.pick) and picksOf(top.key) or {}
  if #list < 2 then list = {} end
  local sig = { current }
  for i, k in ipairs(list) do
    list[i] = { k = k, word = type(k[1]) == "function" and k[1]() or k[1], on = k[2] == current and (not k.on or k.on()) }
    sig[#sig + 1] = list[i].word .. (list[i].on and "*" or "")
  end
  sig = table.concat(sig, "|")
  if sig == frame.pickSig then return end   -- (every redraw asks)
  frame.pickSig = sig
  local wide = 0
  for i, x in ipairs(list) do
    local b = frame.picks[i]
    if not b then
      b = HB.pick(frame.main, nil, 24)
      b.k = false
      b:SetScript("OnClick", function(self)
        local k = self.k
        if not k or self.on then return end
        ns.MarginUI.click()
        if k.set then k.set() end
        HB.go(k[2])
      end)
      HB.says(b, function() return b.k and HB.pageSays(b.k[2], b.k.says) end)
      if i > 1 then ns.MarginUI.after(b, frame.picks[i - 1]) end
      frame.picks[i] = b
    end
    b.k = x.k
    b.text:SetText(x.word)
    ns.MarginUI.refit(b)
    b.pick(x.on)
    b:Show()
    wide = wide + b:GetWidth() - (i > 1 and ns.MarginUI.overlap(b) or 0)
  end
  for i = #list + 1, #frame.picks do frame.picks[i].k = false frame.picks[i]:Hide() end
  if list[1] then
    frame.picks[1]:ClearAllPoints()
    frame.picks[1]:SetPoint("TOPLEFT", HB.PW - wide, -1)
  end
end

local function say(m) local d = gdb() if d and d.debug then DEFAULT_CHAT_FRAME:AddMessage("Margin 2.0: " .. tostring(m)) end end
local function guard(fn, ...)
  local ok, err = pcall(fn, ...)
  if not ok then
    HB.lastError = err   -- (tests read it)
    say(err)
  end
  return ok
end

local function build()
  local f = CreateFrame("Frame", "MarginToolsHub", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
  f.folded = false
  f:SetSize(W, TALL)
  f:SetPoint("CENTER", 0, 40)
  f:SetFrameStrata("FULLSCREEN")   -- as the old home window: over other addons' buttons, under Margin's own pop-ups
  f:SetClampedToScreen(true)
  f:EnableMouse(true)
  f:SetMovable(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", f.StartMoving)
  f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() HB.pin() HB.moved() end)
  if f.SetBackdrop then
    f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
    f:SetBackdropColor(ns.MarginUI.rgb("navy", 1))
    f:SetBackdropBorderColor(ns.MarginUI.rgb("line", 1))
  end
  ns.MarginUI.round(f, 6)
  local over = CreateFrame("Frame", nil, f)   -- the logo and the x: on the bar's picture too
  over:SetPoint("TOPLEFT")
  over:SetPoint("TOPRIGHT")
  over:SetHeight(HEAD)
  over:SetFrameLevel(f:GetFrameLevel() + 6)
  f.logo = over:CreateTexture(nil, "ARTWORK")
  ns.MarginUI.logo(f.logo)
  f.logo:SetSize(26, 26)
  f.logo:SetPoint("TOPLEFT", 14, -9)
  f.close = ns.MarginUI.close(over, function() HB.shut() end)
  f.close:ClearAllPoints()
  f.close:SetPoint("TOPRIGHT", f, "TOPRIGHT", -14, -14)
  -- header (gone while it's a bar): the name, Back; at the right the search, Settings, Fold up
  local top = CreateFrame("Frame", nil, f)
  top:SetPoint("TOPLEFT")
  top:SetPoint("TOPRIGHT")
  top:SetHeight(HEAD)
  f.head = top
  f.title = top:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
  if ns.MARGIN_TITLE_FONT then f.title:SetFont(ns.MARGIN_TITLE_FONT, 18, "") end
  f.title:SetTextColor(ns.MarginUI.rgb("goldHi"))
  f.title:SetPoint("LEFT", f.logo, "RIGHT", 9, -1)
  f.title:SetText("Margin Tools")
  f.back = CreateFrame("Button", nil, top)
  f.back:SetHeight(24)
  f.back.text = text(f.back, 12)
  f.back.text:SetText("Back")
  ns.MarginUI.backButton(f.back, f.back.text)
  ns.MarginUI.fit(f.back, f.back.text, 34, 60)
  f.back:SetPoint("LEFT", f.title, "RIGHT", 18, 1)
  f.back:SetScript("OnClick", function() ns.MarginUI.click() HB.back() end)
  ns.MarginUI.press(f.back, f.back.text)
  f.back:Hide()
  f.foldB = HB.link(top, "Fold up", function() HB.fold(true) end)
  f.foldB:SetPoint("RIGHT", f, "TOPRIGHT", -40, -22)
  f.gear = HB.iconButton(top, "NavSettings", function() HB.go("settings") end, "Settings: everything you can change.")
  f.gear:SetPoint("RIGHT", f.foldB, "LEFT", -10, 0)
  local find = ns.MarginHome.buildSearch(top, 0, 0, 250, 26)
  f.search, f.results = find, top.results
  find:ClearAllPoints()
  find:SetPoint("RIGHT", f.gear, "LEFT", -10, 0)
  find.hint:SetText("Search items, pages, settings")
  f.results:ClearAllPoints()
  f.results:SetPoint("TOPRIGHT", find, "BOTTOMRIGHT", 0, -2)
  f.results:SetWidth(380)
  f.results:SetFrameLevel(f:GetFrameLevel() + 60)   -- over the page under it
  f.find = find
  -- footer (gone while it's a bar): your market and how old its prices are, or what's under the mouse; sending Margin yours
  local low = CreateFrame("Frame", nil, f)
  low:SetPoint("TOPLEFT", 0, -(TALL - FOOT))
  low:SetPoint("TOPRIGHT", 0, -(TALL - FOOT))
  low:SetHeight(FOOT)
  f.low = low
  local yours = CreateFrame("Frame", nil, low)
  yours:SetAllPoints()
  f.yours = yours
  f.dot = yours:CreateTexture(nil, "ARTWORK")
  f.dot:SetTexture(ns.MarginUI.MEDIA .. "Dot")
  f.dot:SetSize(7, 7)
  f.dot:SetPoint("LEFT", 18, 2)
  f.market = text(yours, 12)
  f.market:SetPoint("LEFT", f.dot, "RIGHT", 7, 0)
  f.change = HB.link(yours, "Change", function() HB.pickHouse() end)
  f.change:SetPoint("LEFT", f.market, "RIGHT", 10, 0)
  f.age = text(yours, 12, "grey")
  f.age:SetPoint("LEFT", f.change, "RIGHT", 12, 0)
  f.reload = HB.link(yours, "Reload", function() reloadNow() end)
  f.reload:SetPoint("LEFT", f.age, "RIGHT", 10, 0)
  f.reload:Hide()
  f.hint = text(low, 12)   -- what's under your mouse, in HB.SAYROOM
  f.hint:SetPoint("LEFT", 18, 2)
  f.hint:Hide()
  f.sync = HB.button(low, "Sync", function() ns.MarginHome.sync() end)
  f.sync:SetPoint("BOTTOMRIGHT", -18, 9)   -- (room for the resize grip in the corner)
  local function tip(b, title, line)
    b:HookScript("OnEnter", function(self)
      GameTooltip:SetOwner(self, "ANCHOR_TOP")
      GameTooltip:SetText(title, 1, 1, 1)
      local g = ns.MarginUI.C.grey
      GameTooltip:AddLine(type(line) == "function" and line() or line, g[1], g[2], g[3], true)
      GameTooltip:Show()
    end)
    b:HookScript("OnLeave", function() GameTooltip:Hide() end)
  end
  tip(f.sync, "Sync with margintools.app", "Saves your file by reloading your interface. The Margin app or the site then picks it up.")
  -- gold arrows that slot into Sync (Zach, 12/23/2026)
  f.scan = HB.button(low, "Scan now", function() SlashCmdList.MARGINSCANNER("scan") end, true)
  ns.MarginUI.before(f.scan, f.sync)
  tip(f.scan, "Scan now", function() return HB.have() end)
  f.code = HB.button(low, "Upload code", function() ns.MarginHome.uploadCode() end, true)
  ns.MarginUI.before(f.code, f.scan)
  tip(f.code, "Upload code", function() return HB.have() end)
  HB.buildBand(f)
  HB.buildStrip(f)
  f.main = CreateFrame("Frame", nil, f)
  f.main:SetSize(HB.PW, HB.PH)
  f.main:SetPoint("TOPLEFT", 18, -HB.TOP - 8)
  f.main:SetFrameLevel(f:GetFrameLevel() + 4)   -- over the picture
  f.tabs, f.picks, f.pickSig = {}, {}, ""
  HB.buildBar(f)
  f:SetScale(ns.MarginGold.sizeOf and ns.MarginGold.sizeOf(f, "MarginToolsHome") or 1)
  if ns.MarginGold.sizeGrip then f.grip = ns.MarginGold.sizeGrip(f, false, "MarginToolsHome", function() ns.MarginUI.savePlace(f, "hub") end) end
  local each, full = 0, 0
  f:SetScript("OnUpdate", function(_, dt)
    each, full = each + dt, full + dt
    local x, y = GetCursorPosition()
    rest = x == atX and y == atY and rest + dt or 0
    atX, atY = x, y
    if full >= 10 then each, full, late = 0, 0, true
    elseif each >= 1 and not f.folded then
      each = 0
      local spec = pages[current or ""]
      if namesMissing() then late = true end   -- (names the game was still fetching)
      if spec and spec.tick and spec.frame then guard(spec.tick, spec.frame) end   -- only the numbers that move by the second
    end
    if late and rest >= STILL then HB.refresh() end
  end)
  f:HookScript("OnShow", function() local fresh = HB.owed HB.owed = nil HB.refresh(fresh) end)
  f:HookScript("OnHide", function() if ns.MarginUI.homeClosed then ns.MarginUI.homeClosed() end end)
  -- the mouse's own back button, anywhere over the window (a click on a row or a button never reaches the window itself)
  local mouse = CreateFrame("Frame", nil, f)
  f.mouse = mouse
  mouse:SetScript("OnEvent", function(_, _, button) if button == "Button4" and not f.folded and f:IsMouseOver() then HB.back() end end)
  f:HookScript("OnShow", function() pcall(mouse.RegisterEvent, mouse, "GLOBAL_MOUSE_UP") end)
  f:HookScript("OnHide", function() mouse:UnregisterAllEvents() ns.MarginUI.land("page") HB.settleGrow() end)
  if ns.MarginUI.escapable then ns.MarginUI.escapable(f) end
  ns.MarginController.add(f, { focus = true, close = function() HB.shut() end })
  ns.MarginController.ignore(f.grip)
  ns.MarginUI.place(f, "hub")
  ns.MarginUI.fade(f)
  f:Hide()
  _G.MarginToolsHome = f   -- what the rest of the addon knows the home window as (a frame's name, like the game's own windows)
  return f
end
local function ensure() frame = frame or build() return frame end

-- ---------------------------------------------------------------- moving about
local function firstPage()
  for _, s in ipairs(ORDER) do local t = HB.tabsOf(s) if t[1] then return t[1].key end end
end
-- Where Back would go: the newest page before this one that's still there (its part may have been turned off since).
local function before()
  while #past > 0 do
    local e = past[#past]
    if usable(pages[e.key]) and not (e.key == current and e.arg == currentArg) then return e end
    past[#past] = nil
  end
end
-- A page comes in from the side it's on: the next tab from the right, one before it and Back from the left. What you click is
-- there at once; only the drawing catches up.
local function rank(key, arg)
  local spec = pages[key]
  if not spec then return 0 end
  local top, n = tabOf(spec), 0
  for i, s in ipairs(ORDER) do if s == spec.section then n = i * 1000 end end
  for i, t in ipairs(HB.tabsOf(spec.section)) do if t == top then n = n + i * 100 end end
  for i, k in ipairs(PICKS[top.key] or {}) do if k[2] == key then n = n + i * 2 break end end
  return n + (spec ~= top and not spec.pick and 50 or 0)   -- (opened from a list: further in)
end
local function slide(spec, dir)
  local p = spec.frame
  ns.MarginUI.land("page")
  if dir == 0 or not frame:IsShown() then return end
  local fan = spec.section == "all" or spec.still   -- (it has the whole window, side to side: it only fades in)
  ns.MarginUI.tween("page", 1, 0, 0.16, function(v)
    if not fan then
      p:SetPoint("TOPLEFT", v * 14 * dir, 0)
      p:SetPoint("BOTTOMRIGHT", v * 14 * dir, 0)
    end
    p:SetAlpha(1 - v)
  end)
end
local currentTab                   -- the tab the page on screen came from (an item's page changes its own)
function HB.go(key, arg, back)
  if key == "home" then key = "all" end   -- (the page with everything on it, by the name it had)
  local spec = pages[key]
  if spec and not usable(spec) then   -- (this part is off: another of the same tab's lists, if there is one)
    local k = picksOf(key)[1]
    if k then
      if k.set then k.set() end
      key, arg = k[2], nil
      spec = pages[key]
    end
  end
  if not spec or not usable(spec) then key = firstPage() spec, arg = pages[key], nil end
  ensure()
  local was = current and pages[current]
  if not frame:IsShown() then
    wipe(past)                     -- (a window just opened has nothing to go back to)
  elseif was and not back and current ~= "house" and not (current == key and currentArg == arg) then
    past[#past + 1] = { key = current, arg = currentArg, tab = currentTab }   -- (the auction house picker isn't a stop)
    if #past > 30 then table.remove(past, 1) end
  end
  local dir = (not was or current == key and currentArg == arg) and 0 or back and -1 or rank(key) < rank(current) and -1 or 1
  HB.settleGrow(key)
  currentTab, nameTries = spec.tab, 4
  if was and was.frame and was ~= spec then was.frame:Hide() end
  current, currentArg = key, arg
  if not spec.hidden then lastIn[spec.section] = key end
  if not spec.frame then
    local p = CreateFrame("Frame", nil, frame.main)
    p:SetAllPoints()
    spec.frame = p
    -- where the page starts: under the tabs when its section has some, and under the row that's on top of its list
    p.top = ((#bySection[spec.section] > 1 or PICKS[tabOf(spec).key]) and 36 or 0) + (spec.hero and HB.HERO or 0)
    spec.texts = {}
    made = spec.texts
    guard(spec.build, p)
    made = nil
  end
  spec.frame:Show()
  slide(spec, (HB.growing or HB.cover) and 0 or dir)
  HB.picked = nil
  HB.layoutStrip()
  layoutTabs()
  layoutPicks()
  HB.band()
  frame.back:SetShown(before() ~= nil)
  frame.results:Hide()
  -- back on a list: still scrolled to where you left it
  -- (a closed window is drawn as it opens: that draw has to know it's a new page, or what it was opened for is lost)
  if frame:IsShown() then HB.refresh(not back or spec.hidden or key == "settings") else HB.owed = true end
  return spec.frame
end
function HB.back()
  local e = before()
  if not e then return end
  past[#past] = nil
  if pages[e.key].tab then pages[e.key].tab = e.tab end
  HB.go(e.key, e.arg, true)
end
function HB.section(key)
  local t = HB.tabsOf(key)
  if not t[1] then return end
  local last = lastIn[key]
  -- the section you're already in: back to its first tab; another one: where you left it
  if last and pages[last] and usable(pages[last]) and not (current and tabOf(pages[current]).section == key) then HB.go(last) else HB.go(t[1].key) end
end
function HB.current() return current, currentArg end
function HB.window() return frame end
function HB.shown() return frame and frame:IsShown() and not frame.folded or false end   -- (as a bar there's no page on screen)
function HB.open(key, arg)
  ensure()
  if frame.folded then HB.fold(false, not frame:IsShown()) end   -- (a page asked for by name: out of the bar)
  HB.go(key or current or "all", arg)
  if not frame:IsShown() then
    frame:Show()
    if ns.MarginUI.used then ns.MarginUI.used("home") end
  end
  if frame.Raise then frame:Raise() end
end
-- The x, and the minimap button while it's up, as a window or as a bar.
function HB.shut()
  if not frame then return end
  local d = gdb()
  if d then d.barUp = nil end
  frame:Hide()
end
-- How it was last: folded up, or open on the fan with everything on it (a new player's first time: with Start here under it).
function HB.bring()   -- the window itself: open, and out of its bar
  ensure()
  if not frame:IsShown() then HB.open("all") elseif frame.folded then HB.fold(false) end
end
function HB.toggle()
  ensure()
  local d = gdb()
  if frame:IsShown() then HB.shut()
  elseif d and d.hubFold then HB.showBar()
  else HB.open("all") end
end
function HB.prebuild()
  if not gdb() then return end
  ensure()
  HB.go(current or "all")
  local d = gdb()
  if d.barUp and not frame:IsShown() then HB.showBar() end   -- (left up as a bar: still there after a /reload)
end
function HB.pickHouse() HB.open("house") end

-- ---------------------------------------------------------------- redraw
function HB.have()   -- what Margin has of yours (on Scan now and Upload code)
  local d, db = gdb(), MarginScannerDB
  local nodes, runs = d and #(d.nodes or {}) or 0, d and #(d.runs or {}) or 0
  return (db and db.scanned and ("Last scanned " .. ns.MarginUI.dateText(db.scanned)) or "Not scanned yet")
    .. " \194\183 " .. nodes .. (nodes == 1 and " node" or " nodes") .. " \194\183 " .. runs .. (runs == 1 and " run" or " runs")
end
local function header()
  local d = gdb()
  if d and d.house then
    ns.MarginUI.setText(frame.market, ns.MarginGold.houseShort())
    local known = ns.MarginHouse and ((ns.MarginHouse.remembered and ns.MarginHouse.remembered() == d.house) or ns.MarginHouse.detected == d.house)
    if known then frame.dot:SetVertexColor(ns.MarginUI.rgb("pos", 1)) else frame.dot:SetVertexColor(ns.MarginUI.rgb("grey", 0.8)) end
    frame.change.text:SetText("Change")
  else
    ns.MarginUI.setText(frame.market, "No auction house yet")
    frame.dot:SetVertexColor(ns.MarginUI.rgb("grey", 0.8))
    frame.change.text:SetText("Pick yours")
  end
  ns.MarginUI.refit(frame.change)
  local age = ns.MarginGold.priceAgeDays and ns.MarginGold.priceAgeDays()
  -- how old they really are (Zach's pick, 12/29/2026: "Fresh prices, one click away"), and Reload when newer ones are waiting
  local seen, secs = ns.MarginAuction.seenAt and ns.MarginAuction.seenAt(d and d.house or nil) or nil, nil
  if seen then seen, secs = ns.MarginAuction.ago(seen) end
  local reload = HB.canReload(secs)
  ns.MarginUI.setText(frame.age, not (age and d and d.house) and "" or age >= 3 and ("|cffe0a060Prices " .. age .. " days old: update Margin Tools|r")
    or secs and secs < 86400 and (reload and "|cffffffff" or "") .. "Prices " .. (secs < 60 and "just checked" or seen:gsub(" ago$", " old")) .. (reload and "|r" or "")
    or age < 1 and "Prices updated today" or age < 2 and "Prices from yesterday" or "Prices 2 days old")
  frame.reload:SetShown(reload)
  -- old prices beside a long name ("Blackwater EU RP PvP"): the warning says less, so it stops before the buttons
  local room = W - 24 - frame.sync:GetWidth() - frame.scan:GetWidth() - frame.code:GetWidth() - 20
    - 32 - frame.market:GetStringWidth() - 10 - frame.change:GetWidth() - 12 - (reload and frame.reload:GetWidth() + 10 or 0)
  if age and d and d.house and age >= 3 and frame.age:GetStringWidth() > room then ns.MarginUI.setText(frame.age, "|cffe0a060Prices " .. age .. " days old|r") end
end
function HB.refresh(fresh)
  late = false
  if frame and frame.folded and frame:IsShown() then guard(HB.drawBar) guard(HB.notes) return end
  if not HB.shown() then return end
  local spec = pages[current or ""]
  if spec and not usable(spec) then HB.go(firstPage()) return end   -- its part was just turned off
  guard(header)
  guard(HB.notes)
  guard(layoutPicks)
  if spec and spec.frame and spec.refresh then
    local was = HB.drawing
    HB.drawing = true
    ns.MarginUI.timed("2.0 " .. spec.key, function() guard(spec.refresh, spec.frame, currentArg, fresh) end)
    HB.drawing = was
    if rawget(spec.frame, "hero") then guard(spec.frame.hero.settle, fresh) else HB.band() end
    -- A text with a set width can stay blank in the game when it was first set in the same frame its page got its
    -- place (12/19/2026, Settings): each page's texts are set once more a frame after it first shows.
    local again = spec.texts
    spec.texts = nil
    if again and C_Timer and C_Timer.After then
      C_Timer.After(0, function()
        for _, t in ipairs(again) do local x = t:GetText() if x and x ~= "" then t:SetText("") t:SetText(x) end end
      end)
    end
  end
end
local function again() if frame and current then frame.pickSig = "" HB.layoutStrip() layoutTabs() layoutPicks() HB.refresh() end end
ns.MarginUI.onFeature(again)
ns.MarginUI.afterRefit(again)
