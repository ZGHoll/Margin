-- Margin Tools: shared pieces for a fast, consistent feel (1.5.1).
--   MarginUI.setText(fs, text)   only touches a font string when its text really changes (no re-measuring)
--   MarginUI.press(button, label) a pressed look on mouse-down, the same on every Margin button (+ optional click sound)
--   MarginUI.pad(frame, px)       a bigger click area around small controls, without changing how they look
--   MarginUI.close(parent)        the one close button every Margin window uses
--   MarginUI.place(frame, key)    windows remember where you put them
--   MarginUI.movable(frame, key)  a window beside a game window can be dragged away, and remembers it
--   MarginUI.fade(frame)          a 0.1 s fade-in when a window opens (Settings > General)
--   MarginUI.timed(name, fn, ...) runs fn and adds its time to /margin perf
--   MarginUI.C / MarginUI.S       the colour theme (Margin navy and gold, or Graphite); see "themes" below
-- Everything the files share is in the table the game hands each of them (ns), not in globals (12/31/2026). The one way in from outside is MarginTools: Bindings.xml and
-- other addons use it (MarginTools.MarginGold...). Which globals there may be at all: tests/addon/lint.py.
local ns = select(2, ...)
MarginTools = ns
ns.MarginUI = ns.MarginUI or {}
local UI = ns.MarginUI

-- The files made outside the addon (prices, routes, hunting grounds, cooldowns on other accounts) can only set plain globals: what they set is moved in here.
function ns.takeIn(...)
  for i = 1, select("#", ...) do
    local name = select(i, ...)
    local v = _G[name]
    if v ~= nil then
      _G[name] = nil
      ns[name] = v
    end
  end
end
MarginUI = UI   -- PricesEU.lua asks it which side you play on; the first file after the prices takes it away again

-- "eu" for a player on the European servers, "us" for everyone else. Europe has its own auction houses under the same
-- numbers as the US ones (12/23/2026), so PricesEU.lua takes Prices.lua's place there, and what's sent says it.
function UI.region()
  local name = GetCurrentRegionName and GetCurrentRegionName()
  if name == nil and GetCurrentRegion then name = GetCurrentRegion() == 3 and "EU" or "US" end
  return name == "EU" and "eu" or "us"
end
-- A house as the site and the upload read it: "1:113", or "eu:1:113" for a European one. nil when it isn't a house.
function UI.houseMark(house)
  house = house and tostring(house):match("^%d+:%d+$")
  return house and ((UI.region() == "eu" and "eu:" or "") .. house) or nil
end

-- The strip behind a title: see-through since 1.9, and without its line since 2.1 (Zach, 01/01/2027: no lines, no boxes). Kept as an
-- anchor of that size, so everything placed against it keeps its spot. inset: the frame's border.
function UI.band(parent, height, inset, top)
  inset = inset or 1
  top = top or inset
  local t = parent:CreateTexture(nil, "BORDER")
  t:SetPoint("TOPLEFT", inset, -top)
  t:SetPoint("TOPRIGHT", -inset, -top)
  t:SetHeight(height)
  t:SetColorTexture(0, 0, 0, 0)
  return t
end
-- A divider: a 1 px line in the theme's line colour (1.9). horizontal: from (x1, y) to (x2, y); vertical when x2 is nil
-- and y2 is given. Returns the texture.
function UI.divider(parent, horizontal)
  local t = parent:CreateTexture(nil, "BORDER")
  t:SetColorTexture(UI.rgb("line", 0.9))
  if horizontal then t:SetHeight(1) else t:SetWidth(1) end
  UI.onTheme(function() t:SetColorTexture(UI.rgb("line", 0.9)) end)
  return t
end
-- A section's label (1.9): small capitals in Inter, in the theme's muted gold-grey, as on margintools.app.
function UI.sectionLabel(fs, size)
  if not fs then return end
  if ns.MARGIN_TEXT_FONT then fs:SetFont(ns.MARGIN_TEXT_FONT, size or 10, "") end
  if fs.SetShadowOffset then fs:SetShadowOffset(0, 0) end
  fs:SetTextColor(UI.rgb("label", 1))
end

-- A small window's title on a band (1.7.13): 12 px Cinzel in the theme's gold, 7 px down, on a 22 px band. Content
-- under it starts 27 px down (anchor it 10 px under the title).
function UI.titleBand(f, title, x, size)
  local band = UI.band(f, 22, 1, 1)
  f.marginBand = band
  -- its x (made before or after the band): centred in the band, like every quick window (8 Dec)
  local c = rawget(f, "close")
  if type(c) == "table" and c.SetPoint then c:ClearAllPoints() c:SetPoint("TOPRIGHT", -4, -3) end
  if ns.MARGIN_TITLE_FONT then title:SetFont(ns.MARGIN_TITLE_FONT, size or 12, "") end
  title:SetTextColor(UI.rgb("goldHi"))   -- 1.9: the logo's light gold, not the deeper button gold
  title:ClearAllPoints()
  -- centred in the band, a pixel low: the heading font's capitals sat high (1.7.21)
  title:SetPoint("LEFT", band, "LEFT", (x or 10) - 1, -1)
  return band
end

-- Bag numbers. Your bags are 0 to 4, plus the reagent bag where the game has one (slot 5 on newer clients, which
-- then also moves the bank's bags up by one). Every module that walks bags uses these, so none skips a bag.
local function bagIndex() return Enum and Enum.BagIndex end
function UI.carriedBags()
  local BI, t = bagIndex(), {}
  for b = 0, (NUM_BAG_SLOTS or 4) do t[#t + 1] = b end
  if BI and BI.ReagentBag then t[#t + 1] = BI.ReagentBag end
  return t
end
function UI.bankBags()
  local BI = bagIndex()
  -- WoW: Forever's bank is tabs (CharacterBankTab_1 to 9, bags 6 to 14; checked at the bank 12/21/2026), and -1 is the
  -- keyring there, so the old numbers counted keys as bank. The warband tabs are left out: shared, not this character's.
  if BI and BI.CharacterBankTab_1 then
    local t = {}
    for i = 1, 20 do
      local b = BI["CharacterBankTab_" .. i]
      if not b then break end
      t[#t + 1] = b
    end
    return t
  end
  local t = { (BI and BI.Bank) or BANK_CONTAINER or -1 }
  local first = (BI and BI.BankBag_1) or ((NUM_BAG_SLOTS or 4) + 1 + ((BI and BI.ReagentBag) and 1 or 0))
  for b = first, first + (NUM_BANKBAGSLOTS or 6) - 1 do t[#t + 1] = b end
  if BI and BI.Reagentbank then t[#t + 1] = BI.Reagentbank end
  return t
end

-- ---------------------------------------------------------------- themes
-- Every Margin colour comes from here (the gold sparkle on herb and ore nodes stays gold in every theme). The tables in UI.C are shared: other files keep a reference
-- (local GOLD = MarginUI.C.gold) and the theme is copied into them in place when your settings load, before any
-- window is built. Colour codes for text (UI.S) are strings, so files that use them register with UI.onTheme.
-- A theme change takes a /reload. Green and red (profit, loss) and item quality colours never change.
-- An item's rarity, a little softer than the game's own, as on the website: its blue and purple are hard to read on navy, its
-- green shouts (Zach, 01/01/2027). Shaped like the game's ITEM_QUALITY_COLORS: r, g, b and hex.
UI.RARITY = {}
for q, h in pairs({ [0] = "9d9d9d", "ffffff", "76cf80", "7fb0ee", "c39aec", "ffa04d", "e6cc80", "5fc4ee" }) do
  UI.RARITY[q] = { r = tonumber(h:sub(1, 2), 16) / 255, g = tonumber(h:sub(3, 4), 16) / 255, b = tonumber(h:sub(5, 6), 16) / 255, hex = "|cff" .. h }
end
UI.QUALITY = {}
for q, c in pairs(UI.RARITY) do UI.QUALITY[q] = c.hex end

UI.THEMES = {
  margin = {
    name = "Margin",
    neg = { 1, 0.482, 0.482 },
    pos = { 0.447, 0.839, 0.561 }, blue = { 0.553, 0.702, 1 },   -- blue: what you bought, on a chart
    gold = { 0.839, 0.698, 0.416 }, goldHi = { 0.953, 0.863, 0.604 }, goldDim = { 0.73, 0.60, 0.36 }, goldFill = { 0.953, 0.863, 0.604 }, goldFillHot = { 1, 0.929, 0.741 },   -- money buttons: the logo's light gold (1.9)
    navy = { 0.059, 0.075, 0.129 }, navy2 = { 0.06, 0.09, 0.16 }, navy3 = { 0.05, 0.08, 0.14 },
    line = { 0.165, 0.196, 0.314 }, grey = { 0.608, 0.635, 0.722 }, onGold = { 0.102, 0.078, 0.02 },
    band = { 0.09, 0.13, 0.22 },   -- behind section headers (before 1.9)
    soft = { 0.110, 0.137, 0.216 },   -- 2.0: a panel on the window, a clear step up (games draw the darkest colours darker still)
    label = { 0.549, 0.588, 0.678 },  -- section labels (1.9): the same cool grey as notes, one grey family
    btnFill = { 0.094, 0.129, 0.227 }, btnFillHot = { 0.125, 0.169, 0.278 }, btnOn = { 0.149, 0.2, 0.31 },   -- picked rows, sidebar
    btn = { 0.149, 0.188, 0.294 }, btnHot = { 0.188, 0.231, 0.361 }, btnMain = { 0.922, 0.812, 0.541 }, btnMainHot = { 0.973, 0.882, 0.647 }, btnText = { 0.922, 0.91, 0.875 },   -- buttons (flat), and the light on windows
    gradTop = { 0.95, 0.83, 0.52 }, gradBottom = { 0.78, 0.60, 0.28 }, btn2 = { 0.08, 0.11, 0.18 }, bar = { 0.11, 0.15, 0.25 }, switchOn = { 0.84, 0.70, 0.42 },
    S = { gold = "|cffd6b26a", goldHi = "|cfff3dc9a", grey = "|cff9ba2b8", warm = "|cffaaa48f", text = "|cffebe8df", soft = "|cffc7c7cf" },
  },
  graphite = {
    name = "Graphite",
    neg = { 1, 0.482, 0.482 },
    pos = { 0.447, 0.839, 0.561 }, blue = { 0.553, 0.702, 1 },   -- blue: what you bought, on a chart
    gold = { 0.831, 0.831, 0.831 }, goldHi = { 0.941, 0.941, 0.941 }, goldDim = { 0.74, 0.74, 0.74 }, goldFill = { 0.878, 0.878, 0.878 }, goldFillHot = { 1, 1, 1 },
    navy = { 0.086, 0.086, 0.086 }, navy2 = { 0.09, 0.09, 0.09 }, navy3 = { 0.07, 0.07, 0.07 },
    line = { 0.22, 0.22, 0.22 }, grey = { 0.635, 0.635, 0.635 }, onGold = { 0.067, 0.067, 0.067 },
    band = { 0.155, 0.155, 0.155 },
    soft = { 0.153, 0.153, 0.153 },
    label = { 0.604, 0.604, 0.604 },
    btnFill = { 0.149, 0.149, 0.149 }, btnFillHot = { 0.2, 0.2, 0.2 }, btnOn = { 0.251, 0.251, 0.251 },
    btn = { 0.216, 0.216, 0.216 }, btnHot = { 0.29, 0.29, 0.29 }, btnMain = { 0.85, 0.85, 0.85 }, btnMainHot = { 0.96, 0.96, 0.96 }, btnText = { 0.91, 0.91, 0.91 },
    gradTop = { 0.96, 0.96, 0.96 }, gradBottom = { 0.76, 0.76, 0.76 }, btn2 = { 0.13, 0.13, 0.13 }, bar = { 0.18, 0.18, 0.18 }, switchOn = { 1, 1, 1 },
    S = { gold = "|cffd4d4d4", goldHi = "|cfff0f0f0", grey = "|cffa2a2a2", warm = "|cffb0b0b0", text = "|cffe8e8e8", soft = "|cffc8c8c8" },
  },
}
UI.THEME_ORDER = { "margin", "graphite" }
UI.C, UI.S = {}, {}
local themeName, themeFns = "margin", {}
local function copyTheme(name)
  local t = UI.THEMES[name] or UI.THEMES.margin
  for k, v in pairs(t) do
    if type(v) == "table" and k ~= "S" then
      UI.C[k] = UI.C[k] or {}
      UI.C[k][1], UI.C[k][2], UI.C[k][3] = v[1], v[2], v[3]
    end
  end
  for k, v in pairs(t.S) do UI.S[k] = v end
end
copyTheme("margin")
-- r, g, b (and a, when given) of a theme colour, for SetBackdropColor(MarginUI.rgb("navy", 1)) and the like.
function UI.rgb(key, a)
  local c = UI.C[key] or UI.C.gold
  return c[1], c[2], c[3], a
end
-- fn(S) runs now and again whenever the theme is applied: for files that keep colour codes in locals.
function UI.onTheme(fn)
  themeFns[#themeFns + 1] = fn
  pcall(fn, UI.S)
end
function UI.applyTheme(name)
  themeName = UI.THEMES[name] and name or "margin"
  copyTheme(themeName)
  for _, fn in ipairs(themeFns) do pcall(fn, UI.S) end
end
-- Margin's logo on t, as the theme has it: gold on navy, a dim grey in Graphite (Zach, 01/01/2027). round: on its own dark disc.
function UI.logo(t, round)
  t:SetTexture("Interface\\AddOns\\MarginScanner\\Media\\" .. (round and "Icon" or "Logo"))
  UI.onTheme(function()
    local grey = themeName == "graphite"
    local v = grey and 0.78 or 1
    t:SetDesaturated(grey)
    t:SetVertexColor(v, v, v, 1)
  end)
end
function UI.themeName() return themeName end
-- The theme saved in your settings, applied as soon as they load (before Margin builds any window).
local themeEv = CreateFrame("Frame")
themeEv:RegisterEvent("ADDON_LOADED")
themeEv:SetScript("OnEvent", function(self, _, addon)
  if addon ~= "MarginScanner" then return end
  self:UnregisterEvent("ADDON_LOADED")
  local g = type(MarginScannerDB) == "table" and type(MarginScannerDB.gold) == "table" and MarginScannerDB.gold
  if g and g.theme and g.theme ~= "margin" then UI.applyTheme(g.theme) end
end)
local GOLD = UI.C.gold

local function gdb() return ns.MarginGold and ns.MarginGold.db and ns.MarginGold.db() end

-- ---------------------------------------------------------------- text only when it changes
-- (compares with what the font string shows now, so it stays right even when other code sets the text directly)
function UI.setText(fs, text)
  if not fs then return end
  text = text or ""
  if (fs:GetText() or "") == text then return end   -- (an empty one reads back nil: don't set "" again every time)
  fs:SetText(text)
end

-- ---------------------------------------------------------------- fonts (1.7.21)
-- Buttons, chips and title-bar links in the heading font (Cinzel: its small letters are small capitals); menus and
-- longer labels in Inter. Item rows, numbers and chat keep the game's font. No text shadow on either.
-- 1.7.21: buttons, chips and tabs in Inter (a size up from the number given, which was for the heading font), on
-- hairline pills (MarginUI.pill). Titles and section headings stay in the heading font.
function UI.buttonFont(fs, size)
  if not (fs and ns.MARGIN_TEXT_FONT) then return end
  fs:SetFont(ns.MARGIN_TEXT_FONT, (size or 10) + 1, "")
  if fs.SetShadowOffset then fs:SetShadowOffset(0, 0) end
end
-- Buttons are flat (Zach, 12/21/2026): one solid colour, light text, no fade, no lit line, no outline. Gold words only
-- under the mouse, and the logo's gold on the main button. Windows are flat too: solid, no glow, nothing showing through.
-- UI.paint(fill, state): the one place that colours a button. States: "normal", "hot" (mouse over), "on" (the picked
-- tab or chip), "off" (a tab you're not on: just its word), "main", "mainHot".
local PAINT = { normal = "btn", hot = "btnHot", on = "btnHot", off = "btn", main = "btnMain", mainHot = "btnMainHot" }
-- A button is an arrow, like the logo's (Zach, 12/21/2026): its body plus a point at the right, its own texture (sliced
-- images can't hold a slope). Tabs and picks too (Zach, 12/23/2026); only tags ("NEXT") stay rounded: they're labels.
local TIP = 8
UI.tips = setmetatable({}, { __mode = "k" })   -- a button's fill -> its point
-- Buttons side by side slot into each other, as on margintools.app (Zach, 12/21/2026): the one behind has a notch at its
-- left that the point in front of it sits in. UI.after / UI.before place such a pair; never anchor one by hand.
UI.notches = setmetatable({}, { __mode = "k" })   -- a button's fill -> its notch
local pieces = setmetatable({}, { __mode = "k" })   -- button -> its arrows ({ body, tip, notch }: the fill, the sheen)
local joined = setmetatable({}, { __mode = "k" })   -- button -> true while it has its notch
local front = setmetatable({}, { __mode = "k" })    -- button -> the one its notch is for
local words = setmetatable({}, { __mode = "k" })    -- button -> its centred label
local GAP = 3   -- between a point and the notch round it
-- Dip (Zach, 12/23/2026: "1 Dip"): while it's held, a button sinks a pixel and darkens, its arrow and its word together.
-- The mouse alone does this, on every arrow (UI.pill). Each piece is placed from scratch, never nudged from where it was,
-- so a redraw in between can't leave a button a pixel off.
local DIM = 0.26
local held = setmetatable({}, { __mode = "k" })     -- button -> true while it's held down
local shades = setmetatable({}, { __mode = "k" })   -- button -> its dark arrow, made at the first press
local own = setmetatable({}, { __mode = "k" })      -- an arrow drawn its own way (Back, the sidebar) -> { move, dark }
function UI.paint(fill, state)
  if not fill then return end
  local r, g, b = UI.rgb(PAINT[state] or "btn", 1)
  local a = state == "off" and 0 or 1
  fill:SetVertexColor(r, g, b, a)
  local tip = UI.tips[fill]
  if tip then tip:SetVertexColor(r, g, b, a) end
  local notch = UI.notches[fill]
  if notch then notch:SetVertexColor(r, g, b, a) end
end
-- A tab or a pick: an arrow like every button, joined to the ones beside it (Zach, 12/23/2026: "Inconsistent buttons.
-- Needs the arrows"). The one you're on is brighter with white text, the others an ordinary button with grey text.
function UI.tab(b, active)
  local fill = UI.pill(b, false, true)
  UI.paint(fill, active and "on" or "normal")
  return fill
end
function UI.tabText(b, fs, active)   -- its word: white when picked, grey otherwise (white under the mouse)
  if active then fs:SetTextColor(1, 1, 1, 1) return end
  fs:SetTextColor(UI.rgb("grey", 1))
  b:HookScript("OnEnter", function() fs:SetTextColor(1, 1, 1, 1) end)
  local function rest() fs:SetTextColor(UI.rgb("grey", 1)) end
  b:HookScript("OnLeave", rest)
  b:HookScript("OnHide", rest)
end
UI.BTN = "button"   -- the corner of every button and its hover: matches the windows (Zach, 12/19/2026)
-- An arrow's two pieces on texture t (the body) and a new one (the point, returned). nil if the client can't slice.
local function shape(b, t, layer)
  if not UI.litTexture(t, "ButtonBody", 8, 8, 0, 8) then return end
  t:SetPoint("TOPLEFT")
  t:SetPoint("BOTTOMRIGHT", -TIP, 0)
  local tip = b:CreateTexture(nil, layer)
  tip:SetTexture(UI.MEDIA .. "ButtonTip")
  tip:SetPoint("TOPRIGHT")
  tip:SetPoint("BOTTOMRIGHT")
  tip:SetWidth(TIP)
  pieces[b] = pieces[b] or {}
  table.insert(pieces[b], { body = t, tip = tip, layer = layer })
  return tip
end
-- The panel behind a button (20 px tall), returned. arrow: true for a button (pointed at the right); without it,
-- rounded all round (tabs, chips, tags). A plain box on a client that can't slice.
function UI.pill(b, solid, arrow)
  local fill = b:CreateTexture(nil, "BACKGROUND")
  local tip = arrow and shape(b, fill, "BACKGROUND")
  if tip then
    UI.tips[fill] = tip
    UI.dips(b)
  else
    fill:SetAllPoints()
    if not UI.roundTexture(fill, UI.BTN) then fill:SetColorTexture(1, 1, 1, 1) end
  end
  UI.paint(fill, solid and "main" or "normal")
  return fill
end
-- Back: the same arrow turned round, its point at the left (Zach, 12/21/2026). fs: its word, centred past the point.
function UI.backButton(b, fs)
  local fill = b:CreateTexture(nil, "BACKGROUND")
  if UI.roundTexture(fill, UI.BTN) then
    local tip = b:CreateTexture(nil, "BACKGROUND")
    tip:SetTexture(UI.MEDIA .. "ButtonTip")
    tip:SetTexCoord(1, 0, 0, 1)
    tip:SetWidth(TIP)
    local square = b:CreateTexture(nil, "BACKGROUND")   -- over the rounded corners beside the point
    square:SetColorTexture(1, 1, 1, 1)
    square:SetWidth(8)
    UI.tips[fill], UI.notches[fill] = tip, square
    local function move(y)
      fill:SetPoint("TOPLEFT", TIP, y)
      fill:SetPoint("BOTTOMRIGHT", 0, y)
      tip:SetPoint("TOPLEFT", 0, y)
      tip:SetPoint("BOTTOMLEFT", 0, y)
      square:SetPoint("TOPLEFT", TIP, y)
      square:SetPoint("BOTTOMLEFT", TIP, y)
      fs:SetPoint("CENTER", 3, y)
    end
    move(0)
    UI.dipAs(b, move, function(on)
      if not on then UI.paint(fill, b.IsMouseOver and b:IsMouseOver() and "hot" or "normal") return end
      UI.darker(fill) UI.darker(tip) UI.darker(square)
    end, fs)
  else
    fill:SetAllPoints()
    fill:SetColorTexture(1, 1, 1, 1)
    fs:SetPoint("CENTER", 3, 0)
  end
  local function rest() UI.paint(fill, "normal") fs:SetTextColor(UI.rgb("btnText")) end
  b:HookScript("OnEnter", function() UI.paint(fill, "hot") fs:SetTextColor(UI.rgb("goldHi")) end)
  b:HookScript("OnLeave", rest)
  b:HookScript("OnHide", rest)
  UI.onTheme(rest)
  return fill
end
-- Puts a button's pieces and its word where they belong: a pixel lower while it's held.
local function sit(b)
  local on, y = joined[b], held[b] and UI.motion() and -1 or 0
  if own[b] then own[b].move(y) end
  for _, p in ipairs(pieces[b] or {}) do
    p.body:SetPoint("TOPLEFT", on and TIP or 0, y)
    p.body:SetPoint("BOTTOMRIGHT", -TIP, y)
    p.tip:SetPoint("TOPRIGHT", 0, y)
    p.tip:SetPoint("BOTTOMRIGHT", 0, y)
    if p.notch then
      p.notch:SetPoint("TOPLEFT", 0, y)
      p.notch:SetPoint("BOTTOMLEFT", 0, y)
    end
  end
  if words[b] then words[b]:SetPoint("CENTER", pieces[b] and (on and 1 or -2) or 0, y) end
end
-- Cuts the notch out of one of a button's arrows (the fill, the sheen, the shade), or fills it in again.
local function cut(b, p, on)
  if on and not p.notch then
    p.notch = b:CreateTexture(nil, p.layer)
    p.notch:SetTexture(UI.MEDIA .. "ButtonNotch")
    p.notch:SetWidth(TIP)
    p.notch:SetVertexColor(p.body:GetVertexColor())
    if UI.tips[p.body] then UI.notches[p.body] = p.notch end
  end
  if p.notch then p.notch:SetShown(on) end
  UI.litTexture(p.body, on and "ButtonMid" or "ButtonBody", 8, 8, 0, 8)
end
-- Gives a button its notch, or its square back again.
local function join(b, on)
  on = on and true or false
  if (joined[b] or false) == on or not pieces[b] then return end
  joined[b] = on or nil
  for _, p in ipairs(pieces[b]) do cut(b, p, on) end
  sit(b)
  UI.refit(b)
end
-- The dark arrow over a held button, under its word.
local function shadeOn(b, on)
  if own[b] then own[b].dark(on) return end
  local s = shades[b]
  if not s then
    if not (on and pieces[b]) then return end
    shape(b, b:CreateTexture(nil, "ARTWORK"), "ARTWORK")
    s = pieces[b][#pieces[b]]
    shades[b] = s
    if joined[b] then cut(b, s, true) end
  end
  local a = on and DIM or 0
  s.body:SetVertexColor(0, 0, 0, a)
  s.tip:SetVertexColor(0, 0, 0, a)
  if s.notch then s.notch:SetVertexColor(0, 0, 0, a) end
end
function UI.darker(t)
  local r, g, b, a = t:GetVertexColor()
  t:SetVertexColor((r or 1) * (1 - DIM), (g or 1) * (1 - DIM), (b or 1) * (1 - DIM), a or 1)
end
local labels = setmetatable({}, { __mode = "k" })   -- button -> a word with a place of its own (at the left)
local was = setmetatable({}, { __mode = "k" })      -- that word -> where it goes back to
local function hold(b, on)
  if (held[b] or false) == on then return end
  if on and InCombatLockdown and InCombatLockdown() and b.IsProtected and b:IsProtected() then return end   -- (Disenchant's)
  held[b] = on or nil
  shadeOn(b, on)
  sit(b)
  local l = labels[b]
  if not l or l == words[b] or own[b] and own[b].word == l then return end
  if on and UI.motion() then
    local pt, rel, rp, x, y = l:GetPoint()
    if pt then was[l] = { pt, rel, rp, x or 0, y or 0 } l:SetPoint(pt, rel, rp, x or 0, (y or 0) - 1) end
  elseif was[l] then
    l:SetPoint(was[l][1], was[l][2], was[l][3], was[l][4], was[l][5])
    was[l] = nil
  end
end
local dipping = setmetatable({}, { __mode = "k" })
local function down(b) hold(b, true) end
local function up(b) hold(b, false) end
function UI.dips(b)
  if dipping[b] or not b.HookScript then return end
  dipping[b] = true
  b:HookScript("OnMouseDown", down)
  b:HookScript("OnMouseUp", up)
  b:HookScript("OnHide", up)   -- (a click that closes its own window)
end
-- An arrow drawn its own way: move(y) puts its pieces y lower, dark(on) darkens it. word: a label move() already places.
function UI.dipAs(b, move, dark, word)
  own[b] = { move = move, dark = dark, word = word }
  UI.dips(b)
end
function UI.isHeld(b) return held[b] == true end
UI.hold = hold   -- (for a button that doesn't take the mouse itself)
local function rejoin(b) join(b, front[b] ~= nil and front[b]:IsShown()) end
local watched = setmetatable({}, { __mode = "k" })
local function pair(b, prev)   -- b's notch follows whether the button in front of it is showing
  front[b] = prev
  if not watched[b] then watched[b] = {} b:HookScript("OnShow", rejoin) end
  if not watched[b][prev] then
    watched[b][prev] = true
    local function look() if front[b] == prev then rejoin(b) end end
    prev:HookScript("OnShow", look)
    prev:HookScript("OnHide", look)
  end
  rejoin(b)
  return pieces[b] and pieces[prev] and GAP - TIP or 6   -- (plain boxes on a client that can't slice: a gap)
end
-- Puts b right behind prev (to its right), its notch round prev's point.
function UI.after(b, prev) b:SetPoint("LEFT", prev, "RIGHT", pair(b, prev), 0) end
-- Puts b in front of nxt (to its left), for a row that hangs off its right end.
function UI.before(b, nxt) b:SetPoint("RIGHT", nxt, "LEFT", -pair(nxt, b), 0) end
-- The first of a row (or on its own again): square at its left.
function UI.alone(b) front[b] = nil join(b, false) end
function UI.isJoined(b) return joined[b] == true end
-- How far a joined button reaches into the one in front of it (less than nothing: a gap, where there are no arrows).
function UI.overlap(b) return pieces[b] and TIP - GAP or -6 end
-- fs is b's word, centred: in the middle of the arrow's body, also when the button gets its notch.
function UI.word(b, fs)
  words[b] = fs
  sit(b)
end
-- A thin line that fades out to the right, between two parts of a small window (Zach, 01/01/2027: "Fading lines").
function UI.fadeLine(parent, layer)
  local t = parent:CreateTexture(nil, layer or "ARTWORK")
  t:SetHeight(1)
  UI.onTheme(function()
    local r, g, b = UI.rgb("grey")
    if t.SetGradient and CreateColor then
      t:SetColorTexture(1, 1, 1, 1)
      t:SetGradient("HORIZONTAL", CreateColor(r, g, b, 0.7), CreateColor(r, g, b, 0))
    else t:SetColorTexture(r, g, b, 0.3) end
  end)
  -- One dot of the screen thick, whatever size the window is: a line of "1" came out as one dot in one place and two in the next.
  function t.sharp()
    local _, high = GetPhysicalScreenSize()
    local scale = parent:GetEffectiveScale()
    if type(high) ~= "number" or high <= 0 or type(scale) ~= "number" or scale <= 0 then return end
    local dot = 768 / high / scale
    t:SetHeight(math.max(1, math.floor(1 / dot + 0.5)) * dot)
  end
  return t
end
-- A strip that ends in a point, see-through at its left: a row's soft bar, and the row under the mouse (tip: gold, only at its point).
function UI.strip(b, point, gold)
  local o = { on = false }
  local fill, tip = b:CreateTexture(nil, "BORDER", nil, 2), b:CreateTexture(nil, "BORDER", nil, 2)
  local edge, neck = gold and b:CreateTexture(nil, "BORDER", nil, 1) or nil, gold and b:CreateTexture(nil, "BORDER", nil, 1) or nil
  if edge then   -- (the point's own shape 2 further on, and a neck from the bar to it: without one the corners had a hole)
    neck:SetWidth(2)
    neck:SetPoint("TOPLEFT", fill, "TOPRIGHT")
    neck:SetPoint("BOTTOMLEFT", fill, "BOTTOMRIGHT")
    edge:SetTexture(UI.MEDIA .. "ButtonTip")
    edge:SetWidth(point)
    edge:SetPoint("TOPLEFT", fill, "TOPRIGHT", 2, 0)
    edge:SetPoint("BOTTOMLEFT", fill, "BOTTOMRIGHT", 2, 0)
    UI.onTheme(function() local r, g, bl = UI.rgb("btnMain") edge:SetVertexColor(r, g, bl, 1) neck:SetColorTexture(r, g, bl, 1) end)
  end
  tip:SetTexture(UI.MEDIA .. "ButtonTip")
  tip:SetWidth(point)
  fill:SetPoint("TOPLEFT")
  fill:SetPoint("BOTTOMLEFT")
  tip:SetPoint("TOPLEFT", fill, "TOPRIGHT")
  tip:SetPoint("BOTTOMLEFT", fill, "BOTTOMRIGHT")
  function o.color(r, g, bl, a)
    if edge then a = 1 end   -- (the edge lies under the point: see-through, the point was a shade lighter than its bar)
    if fill.SetGradient and CreateColor then
      fill:SetColorTexture(1, 1, 1, 1)
      fill:SetGradient("HORIZONTAL", CreateColor(r, g, bl, 0), CreateColor(r, g, bl, a))
    else fill:SetColorTexture(r, g, bl, a * 0.6) end
    tip:SetVertexColor(r, g, bl, a)
  end
  function o.width(w) fill:SetWidth(math.max(1, w - point)) end
  function o.stretch(inset) fill:SetPoint("BOTTOMRIGHT", -point - inset, 0) end   -- (as wide as what it sits on)
  function o:SetShown(on) self.on = on fill:SetShown(on) tip:SetShown(on) if edge then edge:SetShown(on) neck:SetShown(on) end end
  o.neck = neck
  o:SetShown(false)
  return o
end
-- A light sheen over an arrow button under the mouse, in its shape.
function UI.sheen(b, a)
  local hi = b:CreateTexture(nil, "HIGHLIGHT")
  local tip = shape(b, hi, "HIGHLIGHT")
  if tip then
    hi:SetVertexColor(1, 1, 1, a)
    tip:SetVertexColor(1, 1, 1, a)
  else
    hi:SetAllPoints()
    hi:SetColorTexture(1, 1, 1, a)
  end
  return hi
end
-- The GOLD window's two tabs (8 Dec streamline): Gold per hour (Session) and the ledger (This week) are one window
-- that swaps what it shows. Each half keeps its own frame; switching puts the other half in exactly the same spot,
-- so it reads as one window. which: "session" or "week".
UI.goldTabsFrames = {}
function UI.goldTabs(f, which)
  local defs = { { "session", "Session" }, { "week", "This week" }, { "runs", "Runs" } }
  f.tabs = {}
  local prev
  for _, d in ipairs(defs) do
    local b = CreateFrame("Button", nil, f)
    b:SetHeight(17)
    b.fill = UI.tab(b, d[1] == which)
    b.label = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    UI.buttonFont(b.label, 9)
    UI.word(b, b.label)
    b.label:SetText(d[2])
    UI.tabText(b, b.label, d[1] == which)
    UI.fit(b, b.label, 16, 30)
    -- 1.9: the tabs are the title (the word GOLD left too little room for them beside the pause and x)
    -- the same spot in all three halves (their titles sat at different heights, so the tabs jumped on each click)
    if prev then UI.after(b, prev) else b:SetPoint("TOPLEFT", f, "TOPLEFT", 7, -3) end
    if d[1] ~= which then b:SetScript("OnClick", function() UI.goldSwitch(f, d[1]) end) UI.press(b, b.label) end
    f.tabs[d[1]] = b
    prev = b
  end
  if f.title then f.title:SetText("") end
  UI.goldTabsFrames[which] = f
end
-- Shows the other half where this one is, and hides this one.
function UI.goldSwitch(from, to)
  local l, t = from:GetLeft(), from:GetTop()
  UI.instant = true   -- the other half shows at once (no fade-in), as one window
  local ok, shown = pcall(UI.goldShow, from, to, l, t)
  UI.instant = nil
  if ok and shown and shown ~= from then from:Hide() end
end
function UI.goldShow(from, to, l, t)
  local target
  if to == "week" then
    if not (ns.MarginLedger and ns.MarginLedger.show) then return end
    if ns.MarginLedger.on and not ns.MarginLedger.on() then return end
    ns.MarginLedger.show()
    target = UI.goldTabsFrames.week
  elseif to == "runs" then
    if not (ns.MarginGold and ns.MarginGold.showRuns) then return end
    ns.MarginGold.showRuns()
    target = UI.goldTabsFrames.runs
  else
    if not (ns.MarginGold and ns.MarginGold.show) then return end
    ns.MarginGold.show()
    target = UI.goldTabsFrames.session
  end
  if target and l and t then
    target:ClearAllPoints()
    target:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", l, t)
    if target.saveSpot then target.saveSpot() end
  end
  return target
end

-- An ordinary button: a flat navy arrow with light text; brighter, with gold words, under the mouse. fs: its label.
local function flatButton(b, fs, solid)
  local fill = UI.pill(b, solid, true)
  b.pillFill = fill
  if fs and UI.tips[fill] and fs:GetPoint() == "CENTER" then words[b] = fs fs:SetPoint("CENTER", -2, 0) end   -- the middle of the body, not the point
  if fs and fs.SetShadowOffset then fs:SetShadowOffset(0, 0) end
  local function paint(hot)
    UI.paint(fill, solid and (hot and "mainHot" or "main") or (hot and "hot" or "normal"))
    if fs then fs:SetTextColor(UI.rgb(solid and "onGold" or (hot and "goldHi" or "btnText"), 1)) end
  end
  paint(false)
  UI.onTheme(function() paint(b.marginHot == true) end)
  b:HookScript("OnEnter", function() b.marginHot = true paint(true) end)
  b:HookScript("OnLeave", function() b.marginHot = nil paint(false) end)
  b:HookScript("OnHide", function() if b.marginHot == true then b.marginHot = nil paint(false) end end)
  return fill
end
function UI.solidButton(b, fs)
  b.linkStyle = true
  return flatButton(b, fs, false)
end
UI.linkButton = UI.solidButton
-- The one gold button (1.9): only for an action that spends or posts gold (Buy, Post, Confirm, Craft all now), so the
-- money click is the obvious one in its window. The logo's own gold with dark text, brighter on hover.
function UI.primaryButton(b, fs) return flatButton(b, fs, true) end

-- A button sized to its label: the heading font is a file the game loads on first use, so a label measured right
-- after it's set can come back too narrow (the text then spills over the button's edges). Fitted buttons measure
-- again when shown and a moment after login, once the font is in.
local fitted = setmetatable({}, { __mode = "k" })
local function refit(b)
  local f = fitted[b]
  if not f then return end
  local w = math.max(f.min or 0, math.ceil((f.fs:GetStringWidth() or 0) + f.pad + (joined[b] and 6 or 0)))
  if math.abs((b:GetWidth() or 0) - w) > 0.5 then b:SetWidth(w) end
end
UI.refit = refit
function UI.fit(b, fs, pad, minW)
  if not (b and fs) then return end
  local first = not fitted[b]
  fitted[b] = { fs = fs, pad = pad or 16, min = minW }
  refit(b)
  if first and b.HookScript then b:HookScript("OnShow", refit) end
end
local afterRefit = {}
function UI.afterRefit(fn) afterRefit[#afterRefit + 1] = fn end   -- layouts that depend on button widths
function UI.refitAll()
  for b in pairs(fitted) do pcall(refit, b) end
  for _, fn in ipairs(afterRefit) do pcall(fn) end
end
do
  -- load both fonts at once (a hidden line in each), then measure every fitted button again after login
  local warm = CreateFrame("Frame")
  warm:Hide()
  warm:RegisterEvent("PLAYER_LOGIN")
  warm:SetScript("OnEvent", function()
    for _, path in ipairs({ ns.MARGIN_TITLE_FONT, ns.MARGIN_TEXT_FONT }) do
      if path then
        local t = warm:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        pcall(t.SetFont, t, path, 10, "")
        t:SetText("Margin Tools 0123456789")
      end
    end
    if C_Timer and C_Timer.After then
      C_Timer.After(0.5, UI.refitAll)
      C_Timer.After(2, UI.refitAll)
    end
  end)
end
-- A button in a window that's a fifth bigger than the rest (MarginGold.lua, COMPACT): made smaller, so it ends up the same size.
function UI.small(b)
  b:SetHeight(17)
  local t = rawget(b, "text")
  UI.buttonFont(type(t) == "table" and t or b.label, 9)
  UI.refit(b)
end
function UI.menuFont(fs, size)
  if not (fs and ns.MARGIN_TEXT_FONT) then return end
  fs:SetFont(ns.MARGIN_TEXT_FONT, size or 11, "")
  if fs.SetShadowOffset then fs:SetShadowOffset(0, 0) end
end

-- ---------------------------------------------------------------- resizing
-- Start resizing f from `point` and make sure it stops: the grip's mouse-up doesn't come when the button is let
-- go off the grip, and a frame left resizing follows the mouse forever (redrawing every frame: stutter). So a
-- short watcher stops it the moment the mouse button is up, then calls done().
function UI.startSizing(f, point, done)
  f:StartSizing(point)
  f.sizing = true
  local w = rawget(f, "sizeWatch") or CreateFrame("Frame", nil, f)
  f.sizeWatch = w
  local function stop()
    w:SetScript("OnUpdate", nil)
    if not f.sizing then return end
    f:StopMovingOrSizing()
    f.sizing = nil
    if done then pcall(done) end
  end
  f.stopSizing = stop
  w:SetScript("OnUpdate", function()
    if not (IsMouseButtonDown and IsMouseButtonDown("LeftButton")) then stop() end
  end)
  if not rawget(f, "sizeHideHooked") and f.HookScript then
    f.sizeHideHooked = true
    f:HookScript("OnHide", function(self) if self.stopSizing then self.stopSizing() end end)
  end
end

-- ---------------------------------------------------------------- pressed look and click sound
local SOUND = (SOUNDKIT and SOUNDKIT.U_CHAT_SCROLL_BUTTON) or 1115
local clickAt
-- On with "Animations and sounds", which is on until you switch it off. (Until 12/23/2026 the switch showed on while the
-- sound stayed off, until you'd switched it off and on again.)
function UI.click()
  local d = gdb()
  if not (d and PlaySound) or not (d.clickSound or d.clickSound == nil and d.fade ~= false) then return end
  local t = GetTime and GetTime()
  if t and t == clickAt then return end   -- one click, one sound (a button and what it calls may both ask)
  clickAt = t
  pcall(PlaySound, SOUND, "SFX")
end

local pressedBy = setmetatable({}, { __mode = "k" })
-- label: the button's font string (nudged 1 px down-right while pressed); shade: a texture darkened while pressed.
-- An arrow dips instead, the whole of it (UI.dips): its label goes down with it.
function UI.press(b, label, shade)
  if not (b and b.HookScript) or pressedBy[b] then return b end
  pressedBy[b] = { label = label, shade = shade }
  if dipping[b] then
    labels[b] = label
    b:HookScript("OnClick", UI.click)
    return b
  end
  b:HookScript("OnMouseDown", function(self)
    local p = pressedBy[self]
    if p.label then
      local pt, rel, rp, x, y = p.label:GetPoint()
      if pt then p.at = { pt, rel, rp, x or 0, y or 0 } p.label:SetPoint(pt, rel, rp, (x or 0) + 1, (y or 0) - 1) end
    end
    if p.shade and p.shade.SetAlpha then p.shade:SetAlpha(0.75) end
  end)
  b:HookScript("OnMouseUp", function(self)
    local p = pressedBy[self]
    if p.label and p.at then p.label:SetPoint(p.at[1], p.at[2], p.at[3], p.at[4], p.at[5]) p.at = nil end
    if p.shade and p.shade.SetAlpha then p.shade:SetAlpha(1) end
  end)
  b:HookScript("OnClick", UI.click)
  return b
end

-- ---------------------------------------------------------------- bigger click areas
function UI.pad(f, px)
  px = px or 4
  if f and f.SetHitRectInsets then f:SetHitRectInsets(-px, -px, -px, -px) end
  return f
end

-- ---------------------------------------------------------------- one close button
function UI.close(parent, onClick)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(16, 16)
  -- in a window with a title band: centred in the band (16 px box, 3 px down on a 22 px band); else 8 in
  if rawget(parent, "marginBand") then b:SetPoint("TOPRIGHT", -4, -3) else b:SetPoint("TOPRIGHT", -8, -8) end
  b.x = b:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  local font, _, flags = b.x:GetFont()
  if font then b.x:SetFont(font, 13, flags) end
  b.x:SetPoint("CENTER", 0, 0)
  b.x:SetText("x")
  b.x:SetTextColor(GOLD[1], GOLD[2], GOLD[3])
  b:SetScript("OnEnter", function(self) self.x:SetTextColor(1, 1, 1) end)
  b:SetScript("OnLeave", function(self) self.x:SetTextColor(GOLD[1], GOLD[2], GOLD[3]) end)
  b:SetScript("OnClick", onClick or function() parent:Hide() end)
  UI.pad(b, 6)
  UI.press(b, b.x)
  return b
end

-- ---------------------------------------------------------------- remembered positions
-- Saved per window in MarginScannerDB.gold.pos[key] = { point, relativePoint, x, y }.
function UI.place(f, key)
  if not (f and key) then return end
  local d = gdb()
  local p = d and type(d.pos) == "table" and d.pos[key]
  if type(p) == "table" and p[1] then
    f:ClearAllPoints()
    f:SetPoint(p[1], UIParent, p[2] or p[1], tonumber(p[3]) or 0, tonumber(p[4]) or 0)
  end
  f:HookScript("OnDragStop", function(self)
    local dd = gdb()
    if not dd then return end
    local point, relTo, rel, x, y = self:GetPoint()
    if not point then return end
    if relTo and relTo ~= UIParent and self.GetLeft and self:GetLeft() then
      -- Opened beside another window (settings next to home): save where it is on screen, not the link.
      point, rel, x, y = "TOPLEFT", "BOTTOMLEFT", self:GetLeft(), self:GetTop()
    end
    dd.pos = type(dd.pos) == "table" and dd.pos or {}
    dd.pos[key] = { point, rel, math.floor((x or 0) + 0.5), math.floor((y or 0) + 0.5) }
  end)
end

-- The auction house window's tabs (8 Dec): the Margin panel (Auctions), Sell your bags and Buy your list are one
-- window at the panel's spot, one showing at a time. Each part carries the same three pills after its title;
-- MarginAuction decides which part shows (MA.tab) and keeps the labels current (UI.ahTabsUpdate).
local AH_TABS = { { "sell", "Sell" }, { "buy", "Buy" }, { "auctions", "Auctions" } }
function UI.ahTabs(f, which, anchor)
  f.ahTabs = {}
  local prev
  for _, d in ipairs(AH_TABS) do
    local b = CreateFrame("Button", nil, f)
    b:SetHeight(18)   -- (under 16 the rounded corners, 8 + 8, have no room)
    b.key, b.active = d[1], d[1] == which
    b.fill = UI.tab(b, b.active)
    b.label = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    UI.buttonFont(b.label, 11)
    UI.word(b, b.label)
    b.label:SetText(d[2])
    UI.tabText(b, b.label, b.active)
    UI.fit(b, b.label, 16, 30)
    b:SetScript("OnClick", function() if ns.MarginAuction and ns.MarginAuction.pickTab then ns.MarginAuction.pickTab(d[1]) end end)
    if not b.active then UI.press(b, b.label) end   -- the same press and click as every Margin button
    f.ahTabs[d[1]] = b
    f.ahTabs[#f.ahTabs + 1] = b
    prev = b
  end
  UI.ahTabsUpdate(f, anchor)
end
-- Labels and which pills show (a tab whose part is off or empty is left out); laid out after the title.
function UI.ahTabsUpdate(f, anchor)
  if not f.ahTabs then return end
  local MA = ns.MarginAuction
  local prev
  -- just one tab to show (only Auctions): no tabs at all
  local count = 0
  for _, d in ipairs(AH_TABS) do if not (MA and MA.tabInfo) or MA.tabInfo(d[1]) then count = count + 1 end end
  for _, d in ipairs(AH_TABS) do
    local b = f.ahTabs[d[1]]
    local show, label = true, d[2]
    if MA and MA.tabInfo then show, label = MA.tabInfo(d[1]) end
    if count < 2 then show = false end
    if show then
      if b.label:GetText() ~= label then b.label:SetText(label) UI.fit(b, b.label, 16, 30) end
      -- re-anchored only when the tab before it changes (a tab came or went), not on every update (smooth)
      local after = prev or anchor or f.title
      if rawget(b, "after") ~= after then
        b.after = after
        b:ClearAllPoints()
        if prev then UI.after(b, prev) else UI.alone(b) b:SetPoint("LEFT", after, "RIGHT", 8, 0) end
      end
      if not b:IsShown() then b:Show() end
      prev = b
    elseif b:IsShown() then
      b:Hide()
    end
  end
end

-- A panel that belongs to a Blizzard window (auction house, profession window) and can be dragged over it: one
-- layer (strata) above that window, so it's never drawn underneath (the window raises itself when clicked).
local UP = { BACKGROUND = "LOW", LOW = "MEDIUM", MEDIUM = "HIGH", HIGH = "DIALOG", DIALOG = "FULLSCREEN" }
function UI.above(f, host)
  if not (f and host and f.SetFrameStrata) then return end
  local function lift()
    local ok, strata = pcall(host.GetFrameStrata, host)
    f:SetFrameStrata(ok and UP[strata or ""] or "HIGH")
  end
  lift()
  if f.HookScript then f:HookScript("OnShow", lift) end
end

-- Windows that usually sit low, out of the way of the game's own (gold per hour, Disenchant, cooldowns, the tracker,
-- the note), open in front of the home window while it's up (Zach, 12/19/2026). Closing home puts them back low.
local overHome = {}   -- window -> { its usual layer, lifted }
local function homeShown()
  local h = rawget(_G, "MarginToolsHome")
  return h ~= nil and h:IsShown() == true and rawget(h, "folded") ~= true   -- (as a bar it's in nobody's way)
end
local function setLayer(f, up)
  local o = overHome[f]
  -- a window with a secure button (Disenchant) can't change layer in combat: it stays as it is
  if InCombatLockdown and InCombatLockdown() and f.IsProtected and f:IsProtected() then return end
  if o.up ~= up then o.up = up f:SetFrameStrata(up and "FULLSCREEN_DIALOG" or o.base) end
  if up then f:Raise() end
end
function UI.overHome(f, base)
  if not f or overHome[f] then return end
  overHome[f] = { base = base, up = false }
  f:HookScript("OnShow", function() setLayer(f, homeShown()) end)
end
function UI.homeClosed() for f in pairs(overHome) do setLayer(f, false) end end
-- Open but under the home window? Brings it to the front and says so, so a click never closes a window you can't see.
function UI.surface(f)
  local o = f and overHome[f]
  if not (o and f:IsShown() and homeShown()) or o.up then return false end
  setLayer(f, true)
  return o.up
end

-- Dates, one way everywhere (8 Dec, Zach): 12/07/2026; with a time, 12/07/2026 2:05 PM.
function UI.dateText(t, withTime)
  if not (t and date) then return "?" end
  local s = date("%m/%d/%Y", t)
  if withTime then
    local h, m = tonumber(date("%H", t)), date("%M", t)
    s = s .. " " .. (((h + 11) % 12) + 1) .. ":" .. m .. (h < 12 and " AM" or " PM")
  end
  return s
end

-- Quiet mode (Settings > General): nothing opens by itself. Cooldown alerts, the auction house window and the
-- mailbox bar stay (they only show where you'd expect them).
function UI.quiet() local d = gdb() return d and d.quiet == true or false end

-- ---------------------------------------------------------------- Features (1.9, 12/18/2026)
-- Every part of Margin can be turned off entirely (Settings > Features): its windows, home section, buttons, tooltip
-- lines, minimap menu entry and search results go, and its event handlers stop doing any work. Saved data stays.
-- Stored as false in gold.features[key] when off (nil = on).
UI.FEATURES = {
  { "ah", "Auction house", "The Margin panel, quick buy and post, undercut check, mail summary" },
  { "bank", "Bank bar", "What your shopping list needs from your bank, and what's worth selling" },
  { "craft", "Crafting", "Profit in the profession window, ready to craft, craft timer" },
  { "cds", "Cooldowns", "Mooncloth, transmutes and the like, on every character" },
  { "gather", "Gathering", "Farm routes, the arrow, node sparkle, recording where nodes are" },
  { "gold", "Gold per hour", "Tracking a farming session's gold" },
  { "dungeons", "Dungeons", "Run tracker, dungeon runs, best dungeons, leaderboards" },
  { "raid", "Raid", "What a raid night takes for your class and spec, and what's left to buy" },
  { "de", "Disenchanting", "Disenchant value on tooltips and the disenchant queue" },
  { "ledger", "Gold ledger", "Each character's gold changes, kept on your PC" },
  { "moves", "Price moves", "Moving today and the move line on tooltips" },
  { "note", "Sticky note", "A note window for your own reminders" },
}
local featureFns = {}
function UI.on(key)
  local d = gdb()
  local f = d and type(d.features) == "table" and d.features
  return not (f and f[key] == false)
end
function UI.onFeature(fn) featureFns[#featureFns + 1] = fn end   -- a part to hide or bring back when a switch changes
function UI.setFeature(key, v)
  local d = gdb()
  if not d then return end
  local f = type(d.features) == "table" and d.features or {}
  if v then f[key] = nil else f[key] = false end
  d.features = next(f) and f or nil
  for _, fn in ipairs(featureFns) do pcall(fn, key, v and true or false) end
end

-- ---------------------------------------------------------------- settings per character (1.9, 12/18/2026)
-- Settings > "Settings for": All characters (the default) or only this one. The keys below are the settings; data
-- (prices, routes, runs, nodes, the ledger, shopping lists, window positions and size, the theme, what's shared with
-- Margin, the leaderboard name) is never per character. Whoever's settings sit in gold right now is in
-- gold.settingsOwner (nil: the shared ones); the others wait in gold.sharedSet and gold.charSet[who]. Nothing is
-- swapped back at logout, so a crash or a failed logout can't mix two characters' settings.
UI.SETTINGS = {
  ahHelp = "boolean", altCounts = "boolean", arrow = "boolean", buyQueue = "boolean", cdAlerts = "boolean", cdOther = "boolean", craftAsk = "boolean", craftBlip = "boolean",
  craftNext = "boolean", craftTimer = "boolean", deFull = "boolean", deTooltip = "boolean",
  ledgerOn = "boolean", mailCollect = "boolean", priceTip = "boolean", profHelp = "boolean", recipeTip = "boolean", runTracker = "boolean",
  sellQueue = "boolean", shopAlts = "boolean", vendorBuy = "boolean", vendorSell = "boolean", sparkle = "boolean", undercut = "boolean", liveAH = "boolean", autoScan = "boolean", shareScans = "boolean", homeMoves = "boolean", homeRow = "boolean", homeNext = "boolean", goalOn = "boolean",
  quiet = "boolean", loginLine = "boolean", bestChat = "boolean" --[[ gone in 2.0; settings codes from 1.9 carry it ]], fade = "boolean", clickSound = "boolean", minimap = "boolean",
  sparkleRange = "number",
  sources = "table", features = "table", homeTiles = "table", doing = "table", doingOff = "table",
}
local function copyValue(v)
  if type(v) ~= "table" then return v end
  local t = {}
  for k, x in pairs(v) do t[k] = copyValue(x) end
  return t
end
local function sameValue(a, b)
  if type(a) ~= "table" or type(b) ~= "table" then return a == b end
  for k, v in pairs(a) do if not sameValue(v, b[k]) then return false end end
  for k in pairs(b) do if a[k] == nil then return false end end
  return true
end
UI.sameValue = sameValue
function UI.takeSettings(g)
  local s = {}
  for k, kind in pairs(UI.SETTINGS) do
    if type(g[k]) == kind then s[k] = copyValue(g[k]) end   -- (anything else under that name isn't a setting)
  end
  return s
end
function UI.putSettings(g, s)
  for k in pairs(UI.SETTINGS) do g[k] = copyValue(s and s[k]) end
end
function UI.who()
  local n = UnitName and UnitName("player")
  if type(n) ~= "string" or n == "" or n == "Unknown" then return nil end
  return n .. "-" .. (GetRealmName and GetRealmName() or "")
end
-- Puts the right settings in place for this character. True when what's in place changed.
function UI.charSettings(g, who)
  if type(g) ~= "table" or not who then return false end
  local want = type(g.own) == "table" and g.own[who] and who or nil
  local has = g.settingsOwner
  if has == want then return false end
  local before = UI.takeSettings(g)
  if has then
    g.charSet = type(g.charSet) == "table" and g.charSet or {}
    g.charSet[has] = before
  else
    g.sharedSet = before
  end
  local mine = want and type(g.charSet) == "table" and g.charSet[want]
  if type(mine) == "table" then UI.putSettings(g, mine)   -- this character's own, kept from before
  elseif has and type(g.sharedSet) == "table" then UI.putSettings(g, g.sharedSet) end   -- (else: starts as a copy)
  g.settingsOwner = want
  return not sameValue(before, UI.takeSettings(g))
end
function UI.settingsOwn()
  local d = gdb()
  return d and d.settingsOwner ~= nil and d.settingsOwner == UI.who() or false
end
function UI.setSettingsOwn(own)
  local d, who = gdb(), UI.who()
  if not (d and who) then return false end
  d.own = type(d.own) == "table" and d.own or {}
  d.own[who] = own and true or nil
  if not next(d.own) then d.own = nil end
  return UI.charSettings(d, who)
end

-- ---------------------------------------------------------------- every window back where it started (1.9)
-- Settings > Look > Window positions, and /margin reset windows: for a window that ended up off screen. Saved
-- places are forgotten; the panels beside the auction house and profession window go back at once, the rest on the
-- next reload (each window places itself when it's built).
function UI.resetWindows()
  local d = gdb()
  UI.dock()
  if d then d.pos, d.point, d.arrowPoint, d.sizes = nil, nil, nil, nil end
  if ns.MarginGold and ns.MarginGold.setScale then ns.MarginGold.setScale(ns.MarginGold.scale()) end   -- (and all the same size again)
  for name, f in pairs(_G) do
    if type(name) == "string" and name:find("^MarginTools") and type(f) == "table" then
      pcall(function() if f:IsMovable() then f:SetUserPlaced(false) end end)   -- (the game's own memory of it)
    end
  end
end

-- What you use, counted for the week (8 Dec): which windows and features, how many times. Only counts, no names.
-- It goes in uploads (the upload code's u=, the file's ["usage"]) when "Share with Margin" is on, so Margin can see
-- what players really use before trimming anything. Kept: this week only (it starts over each week).
local function weekKey() return date and date("%Y-%W") or "?" end
function UI.used(key)
  local d = gdb()
  if not (d and key) then return end
  local wk = weekKey()
  local u = type(d.useTally) == "table" and d.useTally or nil
  if not u or u.week ~= wk then u = { week = wk, n = {} } d.useTally = u end
  u.n[key] = math.min((u.n[key] or 0) + 1, 99999)
end
-- "ah:12,gold:5,..." for this week, or nil (nothing used, or sharing is off)
function UI.usageLine()
  local d = gdb()
  if not d or d.nodeLog == false or d.recordClass == false then return nil end   -- "Share with Margin" off
  local u = type(d.useTally) == "table" and d.useTally or nil
  if not u or u.week ~= weekKey() or type(u.n) ~= "table" then return nil end
  local parts = {}
  for k, v in pairs(u.n) do
    if type(k) == "string" and k:match("^[a-z]+$") and tonumber(v) then parts[#parts + 1] = k .. ":" .. math.floor(v) end
  end
  if #parts == 0 then return nil end
  table.sort(parts)
  return table.concat(parts, ",")
end

-- Saves where a window is now (the GOLD window's tabs move a half into the other's spot).
function UI.savePlace(f, key)
  local d = gdb()
  if not (d and f and key and f.GetLeft and f:GetLeft()) then return end
  d.pos = type(d.pos) == "table" and d.pos or {}
  d.pos[key] = { "TOPLEFT", "BOTTOMLEFT", math.floor(f:GetLeft() + 0.5), math.floor((f:GetTop() or 0) + 0.5) }
end

-- Esc closes the Margin window opened last, one per press (the game's own list would close them all at once).
-- One stand-in frame sits in the game's Esc list while any Margin window is open; when Esc hides it, it closes the
-- top window and comes back if more are open, so the next Esc closes the next one, then the game menu as usual.
local escStack, escProxy, escKnown, escClosing = {}, nil, {}, {}
local STRATA = { BACKGROUND = 1, LOW = 2, MEDIUM = 3, HIGH = 4, DIALOG = 5, FULLSCREEN = 6, FULLSCREEN_DIALOG = 7, TOOLTIP = 8 }
local function escSync()
  if not escProxy then return end
  if #escStack > 0 then escProxy:Show() else escProxy:Hide() end
end
function UI.escapable(f)
  if not f or escKnown[f] then return end
  escKnown[f] = true
  if not escProxy and CreateFrame then
    escProxy = CreateFrame("Frame", "MarginToolsEscape")   -- no parent: hiding the interface (Alt+Z) mustn't count as Esc
    escProxy:Hide()
    escProxy:SetScript("OnHide", function()
      -- The window on top on screen goes first (Settings sits above the home screen), then the newest.
      local best, bestRank
      for i = #escStack, 1, -1 do
        local w = escStack[i]
        if w:IsShown() then
          local ok, strata = pcall(w.GetFrameStrata, w)
          local rank = (STRATA[ok and strata or ""] or 0) * 100000 + i
          if not bestRank or rank > bestRank then best, bestRank = i, rank end
        end
      end
      local top = best and table.remove(escStack, best) or table.remove(escStack)
      if top and top:IsShown() then
        escClosing[top] = true
        local dismiss = rawget(top, "dismiss")   -- a window with its own way out (the cooldown toast fades)
        if type(dismiss) == "function" then dismiss() else top:Hide() end
        escClosing[top] = nil
      end
      if C_Timer and C_Timer.After then C_Timer.After(0, escSync) else escSync() end
    end)
    if UISpecialFrames then table.insert(UISpecialFrames, "MarginToolsEscape") end
  end
  local function drop()
    for i = #escStack, 1, -1 do if escStack[i] == f then table.remove(escStack, i) end end
  end
  f:HookScript("OnShow", function() drop() if rawget(f, "noEscape") ~= true then escStack[#escStack + 1] = f end escSync() end)
  f:HookScript("OnHide", function() drop() if not escClosing[f] then escSync() end end)
  if f:IsShown() then escStack[#escStack + 1] = f escSync() end
end
-- A window that Esc should leave alone for now (the home window folded up into its bar), or close again.
function UI.escape(f, on)
  for i = #escStack, 1, -1 do if escStack[i] == f then table.remove(escStack, i) end end
  f.noEscape = not on
  if on and f:IsShown() then escStack[#escStack + 1] = f end
  escSync()
end
UI.escStack = function() return escStack end   -- for tests

-- A window that opens beside a game window (auction house, profession): starts on its anchor there, can be
-- dragged anywhere by its background, and from then on opens where you left it.
local docked = {}   -- key -> { frame, its usual anchor }
function UI.movable(f, key)
  if not (f and key) then return end
  local point, rel, relPoint, x, y = f:GetPoint()
  docked[key] = { f, { point, rel, relPoint, x, y } }
  f:SetMovable(true)
  f:EnableMouse(true)
  f:SetClampedToScreen(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", function(self) self:StartMoving() end)
  f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
  UI.place(f, key)
end
-- /margin dock and the Settings button: every movable window back to its usual spot, now and next time.
function UI.dock()
  local d = gdb()
  if d and type(d.pos) == "table" then
    d.pos.auction, d.pos.profession = nil, nil   -- even if this session hasn't opened them yet
    for key in pairs(docked) do d.pos[key] = nil end
  end
  for _, v in pairs(docked) do
    local f, a = v[1], v[2]
    if a[1] then f:ClearAllPoints() f:SetPoint(a[1], a[2], a[3], a[4] or 0, a[5] or 0) end
  end
end

-- ---------------------------------------------------------------- motion (9 Dec)
-- Small eased moves: rows sliding up, a bar filling, a total counting up. One shared OnUpdate that runs only while
-- something is moving. Off with "Animations and sounds" (then everything lands at once). Never holds up a click:
-- the value is already final; only what's drawn catches up.
local tweens, twFrame = {}, CreateFrame("Frame")
local function twStep(_, dt)
  local ended
  for key, t in pairs(tweens) do
   if t.step then
    local ok, there = pcall(t.step, dt)
    if not ok or there then tweens[key] = nil end
   else
    t.k = t.k + dt / t.dur
    local k = t.k >= 1 and 1 or t.k
    local e = 1 - (1 - k) * (1 - k) * (1 - k)   -- ease out: quick start, soft landing
    pcall(t.apply, t.from + (t.to - t.from) * e)
    if k >= 1 then tweens[key] = nil if t.done then ended = ended or {} ended[#ended + 1] = t.done end end
   end
  end
  for _, done in ipairs(ended or {}) do pcall(done) end   -- (after the loop: one may start the next move)
  if not next(tweens) then twFrame:SetScript("OnUpdate", nil) end
end
function UI.motion()
  local d = gdb()
  return not (d and d.fade == false)
end
-- key: one move per key (a new one takes over from where the old one is). apply(v) draws value v.
function UI.tween(key, from, to, dur, apply, done)
  if not UI.motion() or not dur or dur <= 0 or from == to or from == nil then
    tweens[key] = nil
    apply(to)
    if done then done() end
    return
  end
  tweens[key] = { from = from, to = to, dur = dur, k = 0, apply = apply, done = done }
  apply(from)
  twFrame:SetScript("OnUpdate", twStep)
end
-- Something that keeps following a goal that may change on the way, in one even move: m.step(dt) takes it a frame further (true:
-- it's there), m.finish() puts it there at once. Nothing is made anew each time, so it can be asked for as often as the mouse moves.
function UI.follow(key, m)
  if tweens[key] == m then return end
  tweens[key] = m
  twFrame:SetScript("OnUpdate", twStep)
end
-- One dot of the screen in f's own sizes, and a picture that moves by less than one (the game puts each on whole dots by itself,
-- so the end of a slow move went in small jumps).
function UI.dot(f)
  local _, high = GetPhysicalScreenSize()
  local scale = f:GetEffectiveScale()
  return type(high) == "number" and high > 0 and type(scale) == "number" and scale > 0 and 768 / high / scale or 1
end
function UI.free(t)
  if t.SetSnapToPixelGrid then t:SetSnapToPixelGrid(false) end
  if t.SetTexelSnappingBias then t:SetTexelSnappingBias(0) end
end
UI.tweenFrame = twFrame   -- (tests drive it frame by frame)
-- Land one move now (the next one is about to start from where it ends).
function UI.land(key)
  local t = tweens[key]
  if not t then return end
  tweens[key] = nil
  if t.step then pcall(t.finish) return end
  pcall(t.apply, t.to)
  if t.done then pcall(t.done) end
end
function UI.drop(key) tweens[key] = nil end   -- (called off: neither its end nor what came after it)
-- Land every move at once, and those they start (a window closing; tests).
function UI.finishTweens()
  for _ = 1, 500 do
    local key = next(tweens)
    if not key then break end
    UI.land(key)
  end
  twFrame:SetScript("OnUpdate", nil)
end

-- ---------------------------------------------------------------- fade-in
local fading = {}
local fader = CreateFrame("Frame")
local FADE = 0.1
local function fadeStep(_, dt)
  local any = false
  for f, a in pairs(fading) do
    a = a + dt / FADE
    if a >= 1 then f:SetAlpha(1) fading[f] = nil else f:SetAlpha(a) fading[f] = a any = true end
  end
  if not any then fader:SetScript("OnUpdate", nil) end
end
-- Show a window without its fade-in: the other half of a tabbed window must read as the same window.
function UI.showNow(f)
  if not f then return end
  f.noFadeOnce = true
  f:Show()
  f.noFadeOnce = nil
end
function UI.fade(f)
  if not (f and f.HookScript) then return end
  f:HookScript("OnShow", function(self)
    local d = gdb()
    -- a tab switch (UI.showNow) or fades turned off: there at once, no blink
    if rawget(self, "noFadeOnce") or UI.instant then
      self.noFadeOnce = nil fading[self] = nil
      local ag = rawget(self, "marginFadeIn") if ag then ag:Stop() end   -- (a fade still playing from before stops too)
      self:SetAlpha(1) return
    end
    if d and d.fade == false then self:SetAlpha(1) return end
    -- the game's own animation system where there is one (drawn by the game, not by Margin's code each frame)
    local ag = rawget(self, "marginFadeIn")
    if ag == nil and self.CreateAnimationGroup then
      local ok, g = pcall(self.CreateAnimationGroup, self)
      local a = ok and type(g) == "table" and g.CreateAnimation and g:CreateAnimation("Alpha")
      if type(a) == "table" and a.SetFromAlpha then
        a:SetFromAlpha(0) a:SetToAlpha(1) a:SetDuration(FADE)
        if a.SetSmoothing then a:SetSmoothing("OUT") end
        ag = g
      else ag = false end
      self.marginFadeIn = ag
    end
    if ag then self:SetAlpha(1) ag:Stop() ag:Play() return end
    fading[self] = 0
    self:SetAlpha(0)
    fader:SetScript("OnUpdate", fadeStep)
  end)
end

-- ---------------------------------------------------------------- /margin perf
-- Time per part over the last minute (milliseconds), plus Margin's memory. Costs nothing measurable: two clock reads.
local perf, window = {}, { start = GetTime and GetTime() or 0 }
local bare, builds = nil, 0   -- /margin lag: every other two seconds Margin leaves tooltips alone, to compare; and how many the game built
UI.perf = perf
-- Long work in pieces, so no single frame carries it (12/28/2026, Zach: "No stutters, no delays"). The work runs as a
-- coroutine and calls UI.breathe() in its loops: once this frame's time is used it waits there for the next one. Called from
-- anywhere else, breathe does nothing. (No pcall round a part that breathes: the game's Lua can't wait inside one.)
local piece, pieceEnds
local function msNow() return debugprofilestop and debugprofilestop() or GetTime() * 1000 end
function UI.breathe() if piece and coroutine.running() == piece and msNow() >= pieceEnds then coroutine.yield() end end
-- One frame's worth of it: true while there's more, and an error's text.
function UI.piece(co, ms)
  local was, ends = piece, pieceEnds
  piece, pieceEnds = co, msNow() + ms
  local ok, err = coroutine.resume(co)
  piece, pieceEnds = was, ends
  return coroutine.status(co) ~= "dead", not ok and tostring(err) or nil
end
-- Runs fn quietly over the next frames, one after another.
local quiet, quietFrame = {}, CreateFrame("Frame")
quietFrame:Hide()
quietFrame:SetScript("OnUpdate", function()
  local co = quiet[1]
  if not co then quietFrame:Hide() return end
  local HB = ns.MarginHub
  if HB and HB.calm and not HB.calm() then return end   -- (it can wait until your mouse stands still)
  if not UI.piece(co, 2) then table.remove(quiet, 1) end
end)
function UI.quietly(fn) quiet[#quiet + 1] = coroutine.create(fn) quietFrame:Show() end
UI.quietFrame = quietFrame   -- (for tests)
function UI.timed(name, fn, ...)
  local clock = debugprofilestop
  if not clock then return fn(...) end
  local t0 = clock()
  local r1, r2, r3 = fn(...)
  local p = perf[name]
  if not p then p = { ms = 0, n = 0, max = 0 } perf[name] = p end
  local ms = clock() - t0
  p.ms, p.n = p.ms + ms, p.n + 1
  if ms > p.max then p.max = ms end
  return r1, r2, r3
end
-- /margin lag: which addon the slow frames come from, by the game's own measuring (12/28/2026). For 20 seconds every frame
-- over 40 ms asks it what each addon took. Said in chat, and kept in MarginScannerDB.lagLog (never uploaded).
local lag = CreateFrame("Frame")
lag:Hide()
UI.lagFrame = lag   -- (for tests)
function UI.lag(say)
  local P, M = C_AddOnProfiler, Enum and Enum.AddOnProfilerMetric
  if not (P and P.GetAddOnMetric and M and M.LastTime) or P.IsEnabled and not P.IsEnabled() then say("this version of the game can't measure addons.") return end
  local names, A = {}, C_AddOns
  for i = 1, A and A.GetNumAddOns and A.GetNumAddOns() or 0 do
    local name = A.GetAddOnInfo(i)
    if name and A.IsAddOnLoaded(i) then names[#names + 1] = name end
  end
  local r = { left = 20, frames = 0, time = 0, slow = 0, slowTime = 0, worst = 0, addons = 0, by = {}, tips = perf.tooltips and { perf.tooltips.ms, perf.tooltips.n } or { 0, 0 },
    mem = collectgarbage("count"), freed = 0, freedSlow = 0, tipSlow = 0, infos = 0, infoSlow = 0 }
  -- what else a slow frame had in it: a new item's tooltip, memory being cleaned up, items the game had to fetch
  local tipN, infoN = builds, 0
  local first, on, off, was = builds, { n = 0, t = 0, slow = 0 }, { n = 0, t = 0, slow = 0 }, false
  pcall(lag.RegisterEvent, lag, "GET_ITEM_INFO_RECEIVED")
  lag:SetScript("OnEvent", function() r.infos = r.infos + 1 end)
  say("measuring for 20 seconds. Do what makes the game stutter.")
  lag:SetScript("OnUpdate", function(_, dt)
    r.left, r.frames, r.time = r.left - dt, r.frames + 1, r.time + dt * 1000
    -- (a frame's time is the one before it, so it goes to the half that one was in)
    local half = was and off or on
    half.n, half.t, half.slow = half.n + 1, half.t + dt * 1000, half.slow + (dt > 0.04 and 1 or 0)
    was = math.floor((20 - r.left) / 2) % 2 == 1
    bare = was or nil
    local mem, tn = collectgarbage("count"), builds
    local freed, tip, info = mem < r.mem - 1024, tn ~= tipN, r.infos ~= infoN
    r.mem, tipN, infoN = mem, tn, r.infos
    if freed then r.freed = r.freed + 1 end
    if dt > 0.04 then
      if freed then r.freedSlow = r.freedSlow + 1 end
      if tip then r.tipSlow = r.tipSlow + 1 end
      if info then r.infoSlow = r.infoSlow + 1 end
      r.slow, r.slowTime, r.worst = r.slow + 1, r.slowTime + dt * 1000, math.max(r.worst, dt * 1000)
      r.addons = r.addons + (P.GetOverallMetric and P.GetOverallMetric(M.LastTime) or 0)
      for _, name in ipairs(names) do
        local v = P.GetAddOnMetric(name, M.LastTime) or 0
        if v > 0.05 then r.by[name] = (r.by[name] or 0) + v end
      end
    end
    if r.left > 0 then return end
    bare = nil
    lag:Hide()
    pcall(lag.UnregisterEvent, lag, "GET_ITEM_INFO_RECEIVED")
    local list, bits = {}, {}
    for name, v in pairs(r.by) do list[#list + 1] = { name, v } end
    table.sort(list, function(a, b) return a[2] > b[2] end)
    local function share(v) return string.format("%.0f%%", v / math.max(1, r.slowTime) * 100) end
    for i = 1, math.min(8, #list) do bits[i] = list[i][1] .. " " .. share(list[i][2]) end
    local tips = perf.tooltips or { ms = 0, n = 0 }
    local text = string.format("%d frames of %.0f ms, %d slow ones, the worst %.0f ms. In the slow ones: all addons %s (%s), Margin %s, the rest is the game. Margin's tooltips: %d, %.2f ms each.",
      r.frames, r.time / math.max(1, r.frames), r.slow, r.worst, share(r.addons), table.concat(bits, ", "), share(r.by.MarginScanner or 0), tips.n - r.tips[2], (tips.ms - r.tips[1]) / math.max(1, tips.n - r.tips[2]))
    text = text .. string.format(" Of the slow ones, %d had a new tooltip, %d fetched items (%d fetched in all), %d cleaned memory (%d times in all, %.0f MB used).",
      r.tipSlow, r.infoSlow, r.infos, r.freedSlow, r.freed, r.mem / 1024)
      .. string.format(" With Margin's lines on tooltips: %.0f ms a frame, %d of %d slow. Without them (every other 2 seconds): %.0f ms, %d of %d. The game built %d tooltips.",
      on.t / math.max(1, on.n), on.slow, on.n, off.t / math.max(1, off.n), off.slow, off.n, builds - first)
    say(text)
    if type(MarginScannerDB) == "table" then
      MarginScannerDB.lagLog = type(MarginScannerDB.lagLog) == "table" and MarginScannerDB.lagLog or {}
      table.insert(MarginScannerDB.lagLog, date("%m/%d %H:%M:%S ") .. text)
      while #MarginScannerDB.lagLog > 5 do table.remove(MarginScannerDB.lagLog, 1) end
    end
  end)
  lag:Show()
end
function UI.perfReport(say)
  local now = GetTime and GetTime() or 0
  local secs = math.max(1, now - (window.start or now))
  if UpdateAddOnMemoryUsage then pcall(UpdateAddOnMemoryUsage) end
  local mem = GetAddOnMemoryUsage and select(2, pcall(GetAddOnMemoryUsage, "MarginScanner"))
  say(string.format("over the last %d s%s:", math.floor(secs + 0.5), type(mem) == "number" and string.format(", memory %.1f MB", mem / 1024) or ""))
  local names = {}
  for k in pairs(perf) do names[#names + 1] = k end
  table.sort(names, function(a, b) return perf[a].ms > perf[b].ms end)
  if #names == 0 then say("nothing measured yet: open a Margin window, the auction house or a profession, then try again.") end
  for _, k in ipairs(names) do
    local p = perf[k]
    say(string.format("  %s: %.1f ms in %d runs (%.2f ms each, slowest %.1f ms, %.2f ms per second)", k, p.ms, p.n,
      p.ms / math.max(p.n, 1), p.max, p.ms / secs))
  end
  say("/margin perf reset starts a new count.")
end
function UI.perfReset()
  for k in pairs(perf) do perf[k] = nil end
  window.start = GetTime and GetTime() or 0
end

-- ---------------------------------------------------------------- "reload now?" prompt
-- A small Margin window for changes that take a /reload (the colour theme): Reload now, or Later.
local reloadBox
function UI.reloadPrompt(title, text)
  if not reloadBox then
    local f = CreateFrame("Frame", "MarginToolsReloadPrompt", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    f:SetSize(320, 120)
    f:SetPoint("CENTER", 0, 120)
    f:SetFrameStrata("FULLSCREEN_DIALOG")
    f:SetToplevel(true)
    f:EnableMouse(true)
    if f.SetBackdrop then
      f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
      f:SetBackdropColor(UI.rgb("navy", 1))
      f:SetBackdropBorderColor(UI.rgb("line", 1))
    end
    UI.round(f, 6)
    f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    if ns.MARGIN_TITLE_FONT then f.title:SetFont(ns.MARGIN_TITLE_FONT, 15, "") end
    f.title:SetTextColor(UI.rgb("gold"))
    f.title:SetPoint("TOP", 0, -14)
    f.text = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    f.text:SetPoint("TOP", f.title, "BOTTOM", 0, -8)
    f.text:SetWidth(290)
    if ns.MARGIN_TEXT_FONT then f.text:SetFont(ns.MARGIN_TEXT_FONT, 13, "") end
    local G = ns.MarginAuction and ns.MarginAuction.goldButton
    f.now = G and G(f, "Reload now", function() if ReloadUI then ReloadUI() end end) or CreateFrame("Button", nil, f)
    f.later = G and G(f, "Later", function() f:Hide() end, true) or CreateFrame("Button", nil, f)
    f.now:SetWidth(110)
    f.later:SetWidth(80)
    f.now:SetPoint("BOTTOMRIGHT", f, "BOTTOM", -4, 14)
    f.later:SetPoint("BOTTOMLEFT", f, "BOTTOM", 4, 14)
    if UISpecialFrames then table.insert(UISpecialFrames, "MarginToolsReloadPrompt") end   -- Escape: later
    UI.fade(f)
    f:Hide()
    reloadBox = f
  end
  reloadBox.title:SetText(title or "RELOAD TO APPLY")
  reloadBox.text:SetText(text or "This change shows after a reload.")
  reloadBox:Show()
  if reloadBox.Raise then reloadBox:Raise() end
end
-- Picked the theme you already see again: nothing to reload, so the prompt goes away.
function UI.reloadPromptHide() if reloadBox then reloadBox:Hide() end end

-- ---------------------------------------------------------------- one tooltip hook
-- Margin's price line, disenchant line and counts on your characters go on item tooltips (and items linked in chat) in one pass with one redraw.
-- One short line an item; the rest while Shift is held (12/28/2026). Pressing or letting go of Shift redraws the tooltip.
function UI.more() return IsShiftKeyDown and IsShiftKeyDown() and true or false end
-- `building`: the game is still putting the tooltip together and shows it itself afterwards. Showing it here as well had it,
-- and every addon that reacts to it, laid out twice (12/28/2026, Zach: stutters over a long list of gear).
local function itemTooltip(tt, building)
  if not (tt and tt.GetItem) then return end
  builds = builds + 1
  if bare then return end
  local added, priced = false, false
  if ns.MarginAuction and ns.MarginAuction.tooltipLine then
    local ok, r = pcall(ns.MarginAuction.tooltipLine, tt, true)
    priced = ok and r or false
    added = priced
  end
  if ns.MarginAuction and ns.MarginAuction.crateLine then   -- Waylaid crates: cheapest bundle to fill it (1.7.5)
    local ok, r = pcall(ns.MarginAuction.crateLine, tt, true)
    added = added or (ok and r)
  end
  if ns.MarginLevel and ns.MarginLevel.tooltipLine then   -- a recipe: what it costs to make, after how many it pays for itself (12/29/2026)
    local ok, r = pcall(ns.MarginLevel.tooltipLine, tt, priced)
    added = added or (ok and r)
  end
  if ns.MarginDisenchant and ns.MarginDisenchant.addLines and UI.on("de") then
    local _, link = tt:GetItem()
    if link then
      local ok, r = pcall(ns.MarginDisenchant.addLines, tt, link, true, priced)
      added = added or (ok and r)
    end
  end
  if ns.MarginBags and ns.MarginBags.tooltipLine then   -- how many your characters have (1.7.0)
    local ok, r = pcall(ns.MarginBags.tooltipLine, tt, true)
    added = added or (ok and r)
  end
  if added and not building then tt:Show() end
end
UI.itemTooltip = itemTooltip
local function timedTooltip(tt, building) UI.timed("tooltips", itemTooltip, tt, building == true) end
local shift = CreateFrame("Frame")
pcall(shift.RegisterEvent, shift, "MODIFIER_STATE_CHANGED")
shift:SetScript("OnEvent", function(_, _, key)
  if key ~= "LSHIFT" and key ~= "RSHIFT" or (InCombatLockdown and InCombatLockdown()) then return end
  for _, tt in ipairs({ GameTooltip, ItemRefTooltip }) do
    -- (the game's own way to redraw one, on its next frame; it reads the item again, so nothing is added twice)
    if tt and tt.RefreshDataNextUpdate and tt.IsShown and tt:IsShown() == true and tt.GetItem and select(2, tt:GetItem()) then
      -- a row of Margin's with lines of its own under the item draws it itself: the game's way would lose them
      local owner = tt.GetOwner and tt:GetOwner()
      local own = type(owner) == "table" and rawget(owner, "redrawTip")
      if own then pcall(own, owner) else pcall(tt.RefreshDataNextUpdate, tt) end
    end
  end
end)
UI.shiftWatch = shift   -- (for tests)
if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
  TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tt)
    if tt == GameTooltip or tt == ItemRefTooltip then timedTooltip(tt, true) end
  end)
else
  for _, tt in ipairs({ GameTooltip, ItemRefTooltip }) do
    if tt and tt.HookScript then tt:HookScript("OnTooltipSetItem", timedTooltip) end
  end
end

-- ---------------------------------------------------------------- rounded corners (1.5.1)
-- Margin's windows and buttons get slightly rounded corners, like the site: 6 px on windows and tiles, 4 px on
-- buttons, chips and switches. One small white rounded image (Media/Round4, Round6) is stretched with the game's
-- texture slicing and tinted, so colours and gold edges stay exactly as they were. Without texture slicing (older
-- game clients) nothing changes: corners stay square.
local MEDIA = "Interface\\AddOns\\MarginScanner\\Media\\"
UI.MEDIA = MEDIA
-- filled shape and its 1 px edge, per radius: { fill image, edge image, slice margin }
local ROUND = { [4] = { MEDIA .. "Round4", MEDIA .. "RoundEdge4", 6 }, [6] = { MEDIA .. "Round6", MEDIA .. "RoundEdge6", 12 },
  -- buttons (1.9): the same corner as the windows; a smaller slice, since 12 + 12 is more than a 20 px tall button
  button = { MEDIA .. "Round6", MEDIA .. "RoundEdge6", 8 } }
local function sliceable(t) return t and t.SetTextureSliceMargins ~= nil end
UI.rounded = setmetatable({}, { __mode = "k" })

-- Turns any texture into a rounded, tinted one. Returns false (and leaves it alone) if the client can't slice.
-- edge: the 1 px outline instead of the filled shape.
function UI.roundTexture(t, radius, r, g, b, a, edge)
  if not sliceable(t) then return false end
  local spec = ROUND[radius] or ROUND[4]
  t:SetTexture(edge and spec[2] or spec[1])
  t:SetTextureSliceMargins(spec[3], spec[3], spec[3], spec[3])
  if t.SetTextureSliceMode and Enum and Enum.UITextureSliceMode then t:SetTextureSliceMode(Enum.UITextureSliceMode.Stretched) end
  if r then t:SetVertexColor(r, g, b, a or 1) end
  return true
end

-- One of Margin's own images (Media/Button*, Window*), sliced like the rounded ones. False if the client can't.
function UI.litTexture(t, name, l, top, r, bottom)
  if not sliceable(t) then return false end
  t:SetTexture(MEDIA .. name)
  t:SetTextureSliceMargins(l, top, r, bottom)
  if t.SetTextureSliceMode and Enum and Enum.UITextureSliceMode then t:SetTextureSliceMode(Enum.UITextureSliceMode.Stretched) end
  return true
end
-- A frame drawn with SetBackdrop (plain colour + 1 px edge): the same look with rounded corners. Colour changes
-- made later through SetBackdropColor / SetBackdropBorderColor keep working.
function UI.round(f, radius)
  if not f or UI.rounded[f] then return end
  local probe = f:CreateTexture(nil, "BACKGROUND", nil, -8)
  if not sliceable(probe) then probe:Hide() return end
  radius = radius or (((f:GetHeight() or 0) > 0 and (f:GetHeight() or 0) <= 26) and 4 or 6)
  local br, bg_, bb, ba = UI.rgb("navy", 1)
  local er, eg, eb, ea = UI.rgb("line", 1)   -- no gold trim on windows: a 1 px gold line rounds away at some sizes
  if f.GetBackdropColor then local r, g, b, a = f:GetBackdropColor() if r then br, bg_, bb, ba = r, g, b, a end end
  if f.GetBackdropBorderColor then local r, g, b, a = f:GetBackdropBorderColor() if r then er, eg, eb, ea = r, g, b, a end end
  if f.SetBackdrop then f:SetBackdrop(nil) end
  local fill, edge = probe, f:CreateTexture(nil, "BACKGROUND", nil, -7)
  UI.roundTexture(fill, radius, br, bg_, bb, ba)
  fill:SetAllPoints()
  UI.roundTexture(edge, radius, er, eg, eb, ea, true)
  edge:SetAllPoints()
  UI.rounded[f] = { edge = edge, fill = fill }
  f.SetBackdropColor = function(_, r, g, b, a) fill:SetVertexColor(r, g, b, a or 1) end
  f.SetBackdropBorderColor = function(_, r, g, b, a) edge:SetVertexColor(r, g, b, a or 1) end
  f.GetBackdropColor = function() return fill:GetVertexColor() end
  f.GetBackdropBorderColor = function() return edge:GetVertexColor() end
end
