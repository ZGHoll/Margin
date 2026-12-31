-- Margin Tools 2.0: one window for everything (Zach's mockups, 12/21/2026). A sidebar with margintools.app's sections in
-- the site's order, then what's yours; each section's tabs along the top of its page. This file is the window and the
-- pieces pages are made of; the pages themselves are in MarginHubPages.lua.
--  * A page is built the first time it's opened and redrawn only while it's on screen.
--  * Nothing here works anything out: pages read the same functions as the tooltips and the old home window.
--  * A part turned off in Settings > Features takes its page (or tab) with it.

local ns = select(2, ...)   -- Margin Tools' own table: what the files share, so none of it is global
local HB = {}
ns.MarginHub = HB

local W, HEAD, MID, FOOT = 840, 46, 474, 44
local SIDE = 172
HB.PW, HB.PH = 640, 450      -- a page's own room, inside the padding
HB.GAP = 10

local function gdb() return ns.MarginGold and ns.MarginGold.db and ns.MarginGold.db() end
local function S(k) return ns.MarginUI.S[k] or "|cffffffff" end
HB.S = S
function HB.coins(c, short) return ns.MarginGold.coins(c, short ~= false) end

-- ---------------------------------------------------------------- pieces
local made   -- the texts of the page being built (HB.go)
function HB.text(parent, size, color, justify)
  local f = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  if made then made[#made + 1] = f end
  if ns.MARGIN_TEXT_FONT then f:SetFont(ns.MARGIN_TEXT_FONT, size or 12, "") end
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
  if ns.MARGIN_TEXT_FONT then ruler:SetFont(ns.MARGIN_TEXT_FONT, size or 12, "") end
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

-- A soft panel: a rounded box a little lighter than the window, no edge. label: its small capitals; note: on the right.
function HB.panel(parent, x, y, w, h, label)
  local p = CreateFrame("Frame", nil, parent)
  p:SetSize(w, h)
  p:SetPoint("TOPLEFT", x, -y)
  p.w, p.h = w, h
  p.fill = p:CreateTexture(nil, "BACKGROUND")
  p.fill:SetAllPoints()
  ns.MarginUI.onTheme(function()
    if not ns.MarginUI.roundTexture(p.fill, 6, ns.MarginUI.rgb("soft", 1)) then p.fill:SetColorTexture(ns.MarginUI.rgb("soft", 1)) end
  end)
  if label then
    p.label = text(p, 10, "label")
    ns.MarginUI.sectionLabel(p.label, 10)
    p.label:SetPoint("TOPLEFT", 13, -12)
    p.label:SetText(string.upper(label))
    p.note = text(p, 11, "grey", "RIGHT")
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
function HB.link(parent, label, onClick)
  local b = ns.MarginAuction.goldButton(parent, label, onClick)
  b:SetHeight(20)
  ns.MarginUI.buttonFont(b.text, 10)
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
  if ns.MARGIN_TEXT_FONT then box:SetFont(ns.MARGIN_TEXT_FONT, small and 11 or 12, "") end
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
  return s
end
-- One pick of a row of them (a tab, a spec, Herbs / Ore / Both): b.text is its word, b.pick(on) shows whether it's picked.
function HB.pick(parent, label, h)
  local b = CreateFrame("Button", nil, parent)
  b:SetHeight(h or 24)
  b.fill = ns.MarginUI.tab(b, false)
  b.text = text(b, 12, "grey")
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
-- columns of their own past the longest name (farm routes). opts: whole (the grey part goes before a name is cut short), top (first row's distance from the panel's top), n (rows), valueW, midW.
-- opts.tall: two lines a row (Zach's pick, 12/29/2026: "Lists that are nicer to read"): the name over its sub and middle, a
-- bigger icon (or art, a dungeon's picture), and a soft bar as long as part (0 to 1) says. Under the mouse a row becomes an
-- arrow. opts.act: a button at the right of each row (r.act its word); without the word, its middle stands there in grey.
-- r.on (a tall row): picked, the whole row in gold light. opts.right: what a right-click on a row does. opts.lead: a first column that wide, before the icon (r.lead).
local ROW, TALL = 27, 37
HB.TALL = TALL
-- A strip that ends in a point, see-through at its left: the soft bar, and the row under the mouse.
local function strip(b, sub, point)
  local o = { on = false }
  local fill, tip = b:CreateTexture(nil, "BORDER", nil, sub), b:CreateTexture(nil, "BORDER", nil, sub)
  tip:SetTexture(ns.MarginUI.MEDIA .. "ButtonTip")
  tip:SetWidth(point)
  fill:SetPoint("TOPLEFT")
  fill:SetPoint("BOTTOMLEFT")
  tip:SetPoint("TOPLEFT", fill, "TOPRIGHT")
  tip:SetPoint("BOTTOMLEFT", fill, "BOTTOMRIGHT")
  function o.color(r, g, bl, a)
    if fill.SetGradient and CreateColor then
      fill:SetColorTexture(1, 1, 1, 1)
      fill:SetGradient("HORIZONTAL", CreateColor(r, g, bl, 0), CreateColor(r, g, bl, a))
    else fill:SetColorTexture(r, g, bl, a * 0.6) end
    tip:SetVertexColor(r, g, bl, a)
  end
  function o.width(w) fill:SetWidth(math.max(1, w - point)) end
  function o:SetShown(on) self.on = on fill:SetShown(on) tip:SetShown(on) end
  function o:Show() self:SetShown(true) end
  function o:Hide() self:SetShown(false) end
  function o:IsShown() return self.on end
  o:Hide()
  return o
end
HB.ROW = ROW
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
local function tallRow(L, b, r)
  local pic = r.art or r.icon
  b.icon:SetShown(pic ~= nil)
  if pic then
    b.icon:SetTexture(pic)
    if r.art and ns.MarginItems and ns.MarginItems.artCrop then ns.MarginItems.artCrop(b.icon, r.art, 1, 0.42, 0.45) else b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93) end
  end
  local x, right = pic and 46 or 11, 16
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
  b.name:SetPoint("RIGHT", room, low ~= "" and 8 or 0)
  b.low:SetPoint("LEFT", x, -8)
  b.low:SetPoint("RIGHT", room, -8)
  ns.MarginUI.setText(b.name, r.name or "")
  ns.MarginUI.setText(b.low, low)
  b.soft:SetShown(r.part ~= nil or r.on == true)
  if r.on ~= b.lit then
    b.lit = r.on
    local red, g, bl = ns.MarginUI.rgb("goldHi")
    b.soft.color(red, g, bl, r.on and 0.34 or 0.1)
  end
  if r.on or r.part then b.soft.width(r.on and L.w - 8 or math.max(30, math.min(1, r.part) * (L.w - 8))) end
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
      b.r = r
      if L.tall then tallRow(L, b, r) else
      b.icon:SetShown(r.icon ~= nil)
      if r.icon then b.icon:SetTexture(r.icon) end
      if L.lead then ns.MarginUI.setText(b.lead, r.lead) end
      b.name:SetPoint("LEFT", (r.icon and 36 or 9) + (L.lead or 0), 0)
      ns.MarginUI.setText(b.mid, r.mid)
      ns.MarginUI.setText(b.value, r.value)
      -- the name gets whatever the columns in use leave
      local right = 9 + ((r.value or "") ~= "" and L.valueW + 6 or 0) + ((r.mid or "") ~= "" and (r.midW or L.midW) + 6 or 0)
      b.name:SetPoint("RIGHT", -right, 0)
      local sub = r.sub
      if r.mark or b.mark then
        if not b.mark then
          b.mark = b:CreateTexture(nil, "ARTWORK")
          b.mark:SetSize(18, 18)
          b.tag = text(b, 12, "grey")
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
      if L.whole and sub then full = HB.firstFit(L.whole - 8 - right - (r.icon and 36 or 9), full, r.name or "") end
      ns.MarginUI.setText(b.name, full)
      end
      b:EnableMouse((r.go or r.tip or (HB.ITEM_TIPS and r.item)) and true or false)
      b:Show()
      -- scrolled or refreshed under the mouse: the tooltip follows to the item that's there now
      if b.over and b.tipped ~= (r.item or r.name) then rowTip(b) end
    else
      b.r = nil
      b:Hide()
      if b.over then b.over = false GameTooltip:Hide() end
    end
  end
  if L.empty then L.empty:SetText(n == 0 and (L.emptyText or "") or "") end
  if L.more then
    L.more:SetText(n > #L.rows and (L.first .. "-" .. math.min(n, L.first + #L.rows - 1) .. " of " .. n .. " \194\183 scroll") or "")
  end
end
function HB.rows(panel, opts)
  opts = opts or {}
  local top = opts.top or (panel.label and 32 or 8)
  local L = { rows = {}, data = {}, first = 1, valueW = opts.valueW or 92, midW = opts.midW or 92, emptyText = opts.empty,
    whole = opts.whole and panel.w or nil }
  L.tall, L.act, L.w, L.lead = opts.tall and true or nil, opts.act, panel.w, opts.lead
  local ROW = opts.tall and TALL or ROW
  local n = opts.n or math.floor((panel.h - top - 6) / ROW)
  for i = 1, n do
    local b = CreateFrame("Button", nil, panel)
    b.over = false
    b:SetHeight(ROW)
    b:SetPoint("TOPLEFT", 4, -top - (i - 1) * ROW)
    b:SetPoint("TOPRIGHT", -4, -top - (i - 1) * ROW)
    b.hot = strip(b, 2, opts.tall and 12 or 9)
    b.hot.width(panel.w - 8)
    b.soft = opts.tall and strip(b, 1, 9) or false
    b.lit = false
    ns.MarginUI.onTheme(function()
      local r, g, bl = ns.MarginUI.rgb("btnHot")
      b.hot.color(r, g, bl, 0.95)
      if b.soft then r, g, bl = ns.MarginUI.rgb("goldHi") b.soft.color(r, g, bl, 0.1) end
    end)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetSize(opts.tall and 28 or 18, opts.tall and 28 or 18)
    b.icon:SetPoint("LEFT", 9 + (opts.lead or 0), 0)
    b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    b.mark = false
    if opts.lead then b.lead = text(b, 12, "grey") b.lead:SetPoint("LEFT", 9, 0) end
    b.name = text(b, 12)
    b.value = text(b, opts.tall and 13 or 12, nil, "RIGHT")
    if opts.tall then b.low = text(b, 11, "grey") end
    if opts.act then
      b.act = HB.link(b, "", function() if b.r and b.r.go then b.r.go() end end)
      b.act:SetPoint("RIGHT", -14, 0)
      b.act.word = false
      b.side = text(b, 11, "grey", "RIGHT")
      b.side:SetPoint("RIGHT", -16, 0)
    end
    b.value:SetPoint("RIGHT", -9, 0)
    b.mid = text(b, 12, nil, "RIGHT")
    b.mid:SetPoint("RIGHT", -9 - L.valueW - 6, 0)
    b:SetScript("OnEnter", function(self)
      local r = self.r
      if not r then return end
      if r.go then self.hot:Show() end
      self.over = true
      rowTip(self)
    end)
    b:SetScript("OnLeave", function(self) self.over = false self.hot:Hide() GameTooltip:Hide() end)
    b:SetScript("OnHide", function(self)
      self.hot:Hide()
      if self.over then self.over = false GameTooltip:Hide() end
    end)
    if opts.right then b:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
    b:SetScript("OnClick", function(self, button)
      if button == "RightButton" and opts.right then if self.r then opts.right(self.r) end return end
      if self.r and self.r.go then ns.MarginUI.click() self.r.go() end
    end)
    b:Hide()
    L.rows[i] = b
  end
  L.empty = text(panel, 12, "grey")
  L.empty:SetPoint("TOPLEFT", 13, -top - 5)
  L.empty:SetPoint("RIGHT", -13, 0)
  L.empty:SetWordWrap(true)
  if opts.more then L.more = opts.more end
  ns.MarginController.list(L.rows, function() return L.rows end, function(d)   -- (L.rows: fewer after L.show)
    local to = math.max(1, math.min(L.first + d, #L.data - #L.rows + 1))
    if to == L.first then return false end
    L.first = to
    drawRows(L)
    return true
  end)
  panel:EnableMouseWheel(true)
  panel:SetScript("OnMouseWheel", function(_, d)
    if #L.data <= #L.rows then return end
    L.first = L.first - d * 3
    drawRows(L)
  end)
  function L.show(k)   -- fewer rows than were built (a shorter panel)
    if L.all == nil then L.all = L.rows end
    if #L.rows == k then return end
    L.rows = {}
    for i, b in ipairs(L.all) do if i <= k then L.rows[i] = b else b.r = nil b:Hide() end end
  end
  function L.set(data, keep)   -- keep: a redraw of the same list stays where you scrolled to
    L.data = data
    if not keep then L.first = 1 end
    drawRows(L)
  end
  return L
end

-- A page's heading: a name, a grey line under it, and a big number at the right with its own grey line.
function HB.head(p, y)
  local h = {}
  h.name = text(p, 20, "white")
  h.name:SetPoint("TOPLEFT", 3, -(y or 0))
  h.sub = text(p, 12, "grey")
  h.sub:SetPoint("TOPLEFT", 3, -(y or 0) - 28)
  h.big = text(p, 26, "white", "RIGHT")
  h.big:SetPoint("TOPRIGHT", -3, -(y or 0) + 3)
  h.under = text(p, 12, "grey", "RIGHT")
  h.under:SetPoint("TOPRIGHT", -3, -(y or 0) - 28)
  h.left, h.room = 3, 3   -- where the name starts, and what's kept free at the right (a picture, buttons)
  function h.set(name, sub, big, under)
    ns.MarginUI.setText(h.big, big)
    ns.MarginUI.setText(h.under, under)
    -- the name and the line under it stop before the number (measured: an empty number has no place to anchor to)
    local function room(t, s) return HB.PW - h.left - h.room - ((s or "") ~= "" and t:GetStringWidth() + 14 or 0) end
    h.name:SetWidth(math.max(60, room(h.big, big)))
    h.sub:SetWidth(math.max(60, room(h.under, under)))
    ns.MarginUI.setText(h.name, name)
    ns.MarginUI.setText(h.sub, sub)
  end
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
local ORDER = { "plan", "crafting", "gathering", "prices", "dungeons", "raid", "list", "bags", "auctions", "gold", "settings" }
local SECTION = {
  plan = { "Plan", "NavPlan" }, crafting = { "Crafting", "NavCrafting" }, gathering = { "Gathering", "NavGathering" },
  prices = { "Prices", "NavPrices" }, dungeons = { "Dungeons", "NavDungeons" }, raid = { "Raid", "NavRaid" }, list = { "Shopping list", "NavList" },
  bags = { "Your bags", "NavBags" }, auctions = { "Auctions", "NavAuctions" }, gold = { "Gold", "NavGold" }, settings = { "Settings", "NavSettings" },
}
local pages, bySection = {}, {}
for _, s in ipairs(ORDER) do bySection[s] = {} end
HB.pages, HB.ORDER = pages, ORDER
function HB.add(section, spec)
  spec.section = section
  pages[spec.key] = spec
  if spec.hidden then return end   -- (opened from another page, no tab)
  local t = bySection[section]
  local at = #t + 1
  for i, s in ipairs(t) do if s.key == spec.after then at = i + 1 end end   -- (after: the tab it goes behind)
  table.insert(t, at, spec)
end
local function usable(spec)
  if spec.feature and not ns.MarginUI.on(spec.feature) then return false end
  if spec.show and not spec.show() then return false end
  return true
end
function HB.tabsOf(section)
  local out = {}
  for _, spec in ipairs(bySection[section] or {}) do if usable(spec) then out[#out + 1] = spec end end
  return out
end

-- ---------------------------------------------------------------- the window
local frame
local current, currentArg          -- the page on screen
local lastIn = {}                  -- section -> the tab you were last on
local nameTries = 0                -- how often this page may still be drawn again for names that weren't there yet
local function namesMissing()
  local IT = ns.MarginItems
  if not (IT and IT.missing) then return false end
  IT.missing = nil
  nameTries = nameTries - 1
  return nameTries >= 0
end
local past = {}                    -- the pages before this one, for Back: { key, arg, tab }, newest last

local function arrowShape(b, w)    -- the picked section: a body and an 11 px point, like the buttons
  local fill = b:CreateTexture(nil, "BACKGROUND")
  local tip = b:CreateTexture(nil, "BACKGROUND")
  if ns.MarginUI.litTexture(fill, "ButtonBody", 8, 8, 0, 8) then
    fill:SetPoint("TOPLEFT")
    fill:SetPoint("BOTTOMRIGHT", -11, 0)
    tip:SetTexture(ns.MarginUI.MEDIA .. "ButtonTip")
    tip:SetPoint("TOPRIGHT")
    tip:SetPoint("BOTTOMRIGHT")
    tip:SetWidth(11)
  else
    fill:SetAllPoints()
    fill:SetColorTexture(1, 1, 1, 1)
    tip:Hide()
  end
  ns.MarginUI.dipAs(b, function(y)
    fill:SetPoint("TOPLEFT", 0, y)
    fill:SetPoint("BOTTOMRIGHT", tip:IsShown() and -11 or 0, y)
    tip:SetPoint("TOPRIGHT", 0, y)
    tip:SetPoint("BOTTOMRIGHT", 0, y)
    if rawget(b, "icon") then b.icon:SetPoint("LEFT", 12, y) end
  end, function(on) if on then ns.MarginUI.darker(fill) ns.MarginUI.darker(tip) else HB.paintSide() end end)
  return function(state)   -- "on", "hot" or nil
    local r, g, bl = ns.MarginUI.rgb(state == "on" and "btnHot" or "btn")
    local a = state == "on" and 1 or state == "hot" and 0.6 or 0
    fill:SetVertexColor(r, g, bl, a)
    tip:SetVertexColor(r, g, bl, a)
  end
end

local function buildSide(f)
  f.nav = {}
  for _, key in ipairs(ORDER) do
    local spec = SECTION[key]
    local b = CreateFrame("Button", nil, f)
    b:SetSize(SIDE - 10, 34)
    b.key = key
    b.paint = arrowShape(b)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetSize(17, 17)
    b.icon:SetPoint("LEFT", 12, 0)
    b.icon:SetTexture(ns.MarginUI.MEDIA .. spec[2])
    b.name = text(b, 13, "grey")
    b.name:SetPoint("LEFT", 39, 0)
    b.name:SetText(spec[1])
    b.note = text(b, 11, "label", "RIGHT")
    b.note:SetPoint("RIGHT", -16, 0)
    b:SetScript("OnEnter", function(self) self.hot = true HB.paintSide() end)
    b:SetScript("OnLeave", function(self) self.hot = nil HB.paintSide() end)
    b:SetScript("OnHide", function(self) self.hot = nil end)
    b:SetScript("OnClick", function(self) HB.section(self.key) end)
    ns.MarginUI.press(b, b.name)
    f.nav[key] = b
  end
  f.yours = text(f, 10, "label")
  ns.MarginUI.sectionLabel(f.yours, 10)
  f.yours:SetText("YOURS")
end
function HB.paintSide()
  if not frame then return end
  local on = current and pages[current] and pages[current].section
  for key, b in pairs(frame.nav) do
    local picked, hot = key == on, rawget(b, "hot") == true
    b.paint(picked and "on" or hot and "hot" or nil)
    if picked or hot then b.name:SetTextColor(1, 1, 1) else b.name:SetTextColor(ns.MarginUI.rgb("grey")) end
    if picked then b.icon:SetVertexColor(ns.MarginUI.rgb("goldHi", 1))
    elseif hot then b.icon:SetVertexColor(1, 1, 1, 1)
    else b.icon:SetVertexColor(ns.MarginUI.rgb("grey", 1)) end
  end
end
-- Where each section sits: a part that's turned off leaves no hole.
local function layoutSide()
  local y = HEAD + 12
  local yours = false
  for _, key in ipairs(ORDER) do
    local b = frame.nav[key]
    b:ClearAllPoints()
    if #HB.tabsOf(key) == 0 then
      b:Hide()
    elseif key == "settings" then
      b:SetPoint("BOTTOMLEFT", 10, FOOT + 10)
      b:Show()
    else
      if not yours and (key == "list" or key == "bags" or key == "auctions" or key == "gold") then
        yours = true
        frame.yours:SetPoint("TOPLEFT", 22, -y - 10)
        y = y + 30
      end
      b:SetPoint("TOPLEFT", 10, -y)
      b:Show()
      y = y + 36
    end
  end
  frame.yours:SetShown(yours)
end
-- The small notes beside your things: how many on the list, auctions undercut.
function HB.notes()
  if not frame then return end
  local l = ns.MarginShop and ns.MarginShop.list and ns.MarginShop.list()
  local todo = 0
  for _, e in ipairs(l and l.buy or {}) do if ns.MarginShop.owned(e[1]) < e[2] then todo = todo + 1 end end
  ns.MarginUI.setText(frame.nav.list.note, todo > 0 and tostring(todo) or "")
  local asks = ns.MarginRequests and ns.MarginRequests.on() and select(2, ns.MarginRequests.inbox()) or 0
  ns.MarginUI.setText(frame.nav.crafting.note, asks > 0 and tostring(asks) or "")
  local s = ns.MarginUndercut and ns.MarginUndercut.snapshot and ns.MarginUndercut.snapshot()
  local under = s and s.at and (s.under or 0) or 0
  ns.MarginUI.setText(frame.nav.auctions.note, under > 0 and ("|cffff7b7b" .. under .. "|r") or "")   -- (the word doesn't fit beside the name)
end

-- A page's tabs, along its top (none when its section has just one page).
local function layoutTabs()
  for _, b in ipairs(frame.tabs) do b:Hide() end
  local spec = pages[current]
  local list = HB.tabsOf(spec.section)
  if #list < 2 then return end
  local on = spec.tab or spec.key          -- (an item's page keeps the tab it came from lit)
  local x = 0
  for i, t in ipairs(list) do
    local b = frame.tabs[i]
    if not b then
      b = HB.pick(frame.main, nil, 26)
      b:SetScript("OnClick", function(self) HB.go(self.page) end)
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
  f:SetSize(W, HEAD + MID + FOOT)
  f:SetPoint("CENTER", 0, 40)
  f:SetFrameStrata("FULLSCREEN")   -- as the old home window: over other addons' buttons, under Margin's own pop-ups
  f:SetClampedToScreen(true)
  f:EnableMouse(true)
  f:SetMovable(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", f.StartMoving)
  f:SetScript("OnDragStop", f.StopMovingOrSizing)
  if f.SetBackdrop then
    f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
    f:SetBackdropColor(ns.MarginUI.rgb("navy", 1))
    f:SetBackdropBorderColor(ns.MarginUI.rgb("line", 1))
  end
  ns.MarginUI.round(f, 6)
  -- header: the logo and name, Back; at the right your market, how old the prices are, the x
  f.logo = f:CreateTexture(nil, "ARTWORK")
  f.logo:SetTexture(ns.MarginUI.MEDIA .. "Logo")
  f.logo:SetSize(26, 26)
  f.logo:SetPoint("TOPLEFT", 14, -10)
  f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
  if ns.MARGIN_TITLE_FONT then f.title:SetFont(ns.MARGIN_TITLE_FONT, 18, "") end
  f.title:SetTextColor(ns.MarginUI.rgb("goldHi"))
  f.title:SetPoint("LEFT", f.logo, "RIGHT", 9, -1)
  f.title:SetText("Margin Tools")
  f.back = CreateFrame("Button", nil, f)
  f.back:SetHeight(26)
  f.back.text = text(f.back, 11)
  f.back.text:SetText("Back")
  ns.MarginUI.backButton(f.back, f.back.text)
  ns.MarginUI.fit(f.back, f.back.text, 34, 60)
  f.back:SetPoint("LEFT", f.title, "RIGHT", 18, 1)
  f.back:SetScript("OnClick", function() ns.MarginUI.click() HB.back() end)
  ns.MarginUI.press(f.back, f.back.text)
  f.back:Hide()
  -- search, on every page but Home (which has the big one): between Back and the market, its results wider than it
  local find = ns.MarginHome.buildSearch(f, 0, 0, 120, 26)
  find:ClearAllPoints()
  find:SetPoint("LEFT", f.back, "RIGHT", 14, 0)
  find.hint:SetText("Search")
  f.results:ClearAllPoints()
  f.results:SetPoint("TOPLEFT", find, "BOTTOMLEFT", 0, -2)
  f.results:SetWidth(380)
  f.results:SetFrameLevel(f:GetFrameLevel() + 60)   -- over the page under it
  f.find = find
  find:Hide()
  f.age = text(f, 12, "grey", "RIGHT")
  f.age:SetPoint("RIGHT", f, "TOPRIGHT", -40, -23)
  f.reload = HB.link(f, "Reload", function() reloadNow() end)
  f.reload:SetPoint("RIGHT", f, "TOPRIGHT", -40, -23)
  f.reload:Hide()
  f.change = HB.link(f, "Change", function() HB.pickHouse() end)
  f.change:SetPoint("RIGHT", f.age, "LEFT", -18, 0)
  f.market = text(f, 12, nil, "RIGHT")
  f.market:SetPoint("RIGHT", f.change, "LEFT", -10, 0)
  f.dot = f:CreateTexture(nil, "ARTWORK")
  f.dot:SetTexture(ns.MarginUI.MEDIA .. "Dot")
  f.dot:SetSize(7, 7)
  f.dot:SetPoint("RIGHT", f.market, "LEFT", -7, 0)
  f.close = ns.MarginUI.close(f)
  f.close:ClearAllPoints()
  f.close:SetPoint("TOPRIGHT", -14, -15)
  local function hair(y)
    local t = ns.MarginUI.divider(f, true)
    t:SetPoint("TOPLEFT", 1, -y)
    t:SetPoint("TOPRIGHT", -1, -y)
    return t
  end
  f.lineTop, f.lineFoot = hair(HEAD), hair(HEAD + MID)
  -- footer: what Margin has of yours, and sending it
  f.foot = text(f, 12, "grey")
  f.foot:SetPoint("BOTTOMLEFT", 16, 15)
  f.sync = HB.button(f, "Sync", function() ns.MarginHome.sync() end)
  f.sync:SetPoint("BOTTOMRIGHT", -24, 9)   -- (room for the resize grip in the corner)
  f.sync:HookScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText("Sync with margintools.app", 1, 1, 1)
    local g = ns.MarginUI.C.grey
    GameTooltip:AddLine("Saves your file by reloading your interface. The Margin app or the site then picks it up.", g[1], g[2], g[3], true)
    GameTooltip:Show()
  end)
  f.sync:HookScript("OnLeave", function() GameTooltip:Hide() end)
  -- gold arrows that slot into Sync (Zach, 12/23/2026)
  f.scan = HB.button(f, "Scan now", function() SlashCmdList.MARGINSCANNER("scan") end, true)
  ns.MarginUI.before(f.scan, f.sync)
  f.code = HB.button(f, "Upload code", function() ns.MarginHome.uploadCode() end, true)
  ns.MarginUI.before(f.code, f.scan)
  buildSide(f)
  f.main = CreateFrame("Frame", nil, f)
  f.main:SetSize(HB.PW, HB.PH)
  f.main:SetPoint("TOPLEFT", SIDE + 13, -HEAD - 12)
  f.tabs = {}
  f:SetScale(ns.MarginGold.scale and ns.MarginGold.scale() or 1)
  if ns.MarginGold.sizeGrip then f.grip = ns.MarginGold.sizeGrip(f) end
  local each, full = 0, 0
  f:SetScript("OnUpdate", function(_, dt)
    each, full = each + dt, full + dt
    if full >= 10 then each, full = 0, 0 HB.refresh()
    elseif each >= 1 then
      each = 0
      local spec = pages[current or ""]
      if namesMissing() then HB.refresh() end   -- (names the game was still fetching)
      if spec and spec.tick and spec.frame then guard(spec.tick, spec.frame) end   -- only the numbers that move by the second
    end
  end)
  f:HookScript("OnShow", function() local fresh = HB.owed HB.owed = nil HB.refresh(fresh) end)
  f:HookScript("OnHide", function() if ns.MarginUI.homeClosed then ns.MarginUI.homeClosed() end end)
  if ns.MarginUI.escapable then ns.MarginUI.escapable(f) end
  ns.MarginController.add(f, { focus = true, close = function() f:Hide() end })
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
local currentTab                   -- the tab the page on screen came from (an item's page changes its own)
function HB.go(key, arg, back)
  local spec = pages[key]
  if not spec or not usable(spec) then key = firstPage() spec, arg = pages[key], nil end
  ensure()
  local was = current and pages[current]
  if not frame:IsShown() then
    wipe(past)                     -- (a window just opened has nothing to go back to)
  elseif was and not back and current ~= "house" and not (current == key and currentArg == arg) then
    past[#past + 1] = { key = current, arg = currentArg, tab = currentTab }   -- (the auction house picker isn't a stop)
    if #past > 30 then table.remove(past, 1) end
  end
  currentTab, nameTries = spec.tab, 4
  if was and was.frame and was ~= spec then was.frame:Hide() end
  current, currentArg = key, arg
  if not spec.hidden then lastIn[spec.section] = key end
  if not spec.frame then
    local p = CreateFrame("Frame", nil, frame.main)
    p:SetAllPoints()
    spec.frame = p
    -- where the page starts: under the tabs when its section has some
    p.top = #bySection[spec.section] > 1 and 36 or 0
    spec.texts = {}
    made = spec.texts
    guard(spec.build, p)
    made = nil
  end
  spec.frame:Show()
  layoutSide()
  layoutTabs()
  HB.paintSide()
  frame.back:SetShown(before() ~= nil)
  frame.results:Hide()
  frame.find:SetShown(key ~= "home")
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
  if last and pages[last] and usable(pages[last]) and not (current and pages[current].section == key) then HB.go(last) else HB.go(t[1].key) end
end
function HB.current() return current, currentArg end
function HB.window() return frame end
function HB.shown() return frame and frame:IsShown() or false end
function HB.open(key, arg)
  ensure()
  HB.go(key or current or "home", arg)
  if not frame:IsShown() then
    frame:Show()
    if ns.MarginUI.used then ns.MarginUI.used("home") end
  end
  if frame.Raise then frame:Raise() end
end
function HB.toggle()
  if HB.shown() then frame:Hide() else HB.open("home") end   -- (always opens on Home)
end
function HB.prebuild()
  if not gdb() then return end
  ensure()
  HB.go(current or "home")
end
function HB.pickHouse() HB.open("house") end

-- ---------------------------------------------------------------- redraw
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
  ns.MarginUI.setText(frame.age, not age and "" or age >= 3 and ("|cffe0a060Prices " .. age .. " days old: update Margin Tools|r")
    or secs and secs < 86400 and (reload and "|cffffffff" or "") .. "Prices " .. (secs < 60 and "just checked" or seen:gsub(" ago$", " old")) .. (reload and "|r" or "")
    or age < 1 and "Prices updated today" or age < 2 and "Prices from yesterday" or "Prices 2 days old")
  frame.reload:SetShown(reload)
  local edge = 40 + (reload and frame.reload:GetWidth() + 8 or 0)
  frame.age:ClearAllPoints()
  frame.age:SetPoint("RIGHT", frame, "TOPRIGHT", -edge, -23)
  frame.change:ClearAllPoints()   -- (an empty text has no place to anchor to)
  if age then frame.change:SetPoint("RIGHT", frame.age, "LEFT", -18, 0) else frame.change:SetPoint("RIGHT", frame, "TOPRIGHT", -40, -23) end
  -- the search box gets what the market leaves it (its word goes first)
  local left = 14 + 26 + 9 + frame.title:GetStringWidth() + 18 + frame.back:GetWidth() + 14
  local function room() return W - left - 18 - (edge + (age and frame.age:GetStringWidth() + 18 or 0) + frame.change:GetWidth() + 10 + frame.market:GetStringWidth() + 14) end
  -- old prices beside a long name ("Blackwater EU RP PvP" ran under the box, 12/26/2026): the warning says less
  if age and age >= 3 and room() < 80 then ns.MarginUI.setText(frame.age, "|cffe0a060Prices " .. age .. " days old|r") end
  frame.find:SetWidth(math.max(80, math.min(220, room())))
  local db, nodes, runs = MarginScannerDB, d and #(d.nodes or {}) or 0, d and #(d.runs or {}) or 0
  ns.MarginUI.setText(frame.foot, (db and db.scanned and ("Last scanned " .. ns.MarginUI.dateText(db.scanned)) or "Not scanned yet")
    .. " \194\183 " .. nodes .. (nodes == 1 and " node" or " nodes") .. " \194\183 " .. runs .. (runs == 1 and " run" or " runs"))
end
function HB.refresh(fresh)
  if not HB.shown() then return end
  local spec = pages[current or ""]
  if spec and not usable(spec) then HB.go(firstPage()) return end   -- its part was just turned off
  guard(header)
  guard(HB.notes)
  if spec and spec.frame and spec.refresh then
    local was = HB.drawing
    HB.drawing = true
    ns.MarginUI.timed("2.0 " .. spec.key, function() guard(spec.refresh, spec.frame, currentArg, fresh) end)
    HB.drawing = was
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
ns.MarginUI.onFeature(function() if frame and current then layoutSide() layoutTabs() HB.paintSide() HB.refresh() end end)
ns.MarginUI.afterRefit(function() if frame and current then layoutTabs() HB.refresh() end end)
