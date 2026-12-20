-- Margin Tools: the settings window. Every on/off in one place, grouped by where you use it; each switch works at once
-- (no save button) and the slash commands keep working. Opens from the Settings button in the home screen's title bar,
-- /margin settings, or the game's Options > AddOns > Margin Tools.
MarginSettings = MarginSettings or {}
local MS = MarginSettings

local GOLD = MarginUI.C.gold
local GREY = MarginUI.C.grey
local NAVY = MarginUI.C.navy
local LINE = MarginUI.C.line
local W, PAD = 348, 14

local function gdb() return MarginGold and MarginGold.db and MarginGold.db() end
local function running() return MarginRoute and MarginRoute.running and MarginRoute.running() end
local function quiet(f, ...) if f then pcall(f, ...) end end
-- Saved as nil when on (the default) and false when off, like the slash commands do.
local function onOrFalse(v) if v then return nil end return false end

-- What the window shows. Kinds: "switch" (get/set a true/false), "chips" (pick one), "multi" (each chip on/off),
-- "button" (text, run: does something once),
-- "slider" (min, max, step, unit). get/set receive MarginScannerDB.gold.
MS.GROUPS = {
  { "TOOLTIPS", {
    { kind = "switch", label = "Normal price on items", hint = "With Solid, Fair or Rough",
      get = function(d) return d.priceTip ~= false end,
      set = function(d, v) d.priceTip = onOrFalse(v) end },
    { kind = "switch", label = "Counts on your characters", hint = "How many each character has, bags and bank",
      get = function(d) return d.altCounts ~= false end,
      set = function(d, v) d.altCounts = onOrFalse(v) if not v then d.inv = nil elseif MarginBags then quiet(MarginBags.scanBags) end end },
    { kind = "chips", label = "Disenchant value", options = { { "off", "Off" }, { "line", "One line" }, { "full", "Full" } },
      get = function(d) return d.deTooltip == false and "off" or (d.deFull and "full" or "line") end,
      set = function(d, v) d.deTooltip = onOrFalse(v ~= "off") d.deFull = v == "full" or nil end },
  } },
  { "AUCTION HOUSE", {
    { kind = "switch", label = "Count your bank and alts", hint = "Shopping lists buy only what no character has",
      get = function(d) return d.shopAlts ~= false end,
      set = function(d, v) if v then d.shopAlts = nil else d.shopAlts = false end end },
    { kind = "switch", label = "Margin panel at the auction house", hint = "Shopping list, deal tags, Sell your bags",
      get = function(d) return d.ahHelp ~= false end,
      set = function(d, v) d.ahHelp = onOrFalse(v) quiet(MarginAuction and MarginAuction.redraw) end },
    { kind = "switch", label = "Quick buy window for shopping lists", hint = "Prices ready ahead: Buy, Confirm, next",
      get = function(d) return d.buyQueue ~= false end,
      set = function(d, v) d.buyQueue = onOrFalse(v) quiet(MarginAuction and MarginAuction.redraw) end },
    { kind = "switch", label = "Quick post window at the auction house", hint = "Sell your bags: one button, click, posted, next",
      get = function(d) return d.sellQueue ~= false end,
      set = function(d, v) d.sellQueue = onOrFalse(v) quiet(MarginAuction and MarginAuction.redraw) end },
    { kind = "switch", label = "Undercut check on the Auctions tab",
      get = function(d) return d.undercut ~= false end,
      set = function(d, v) d.undercut = onOrFalse(v) quiet(MarginAuction and MarginAuction.redraw) end },
    { kind = "switch", label = "Auction mail summary at the mailbox", hint = "Sold, gold, bought and returned, under the mailbox",
      get = function(d) return d.mailCollect ~= false end,
      set = function(d, v) d.mailCollect = onOrFalse(v) quiet(MarginMail and MarginMail.refresh) end },
  } },
  { "PROFESSIONS", {
    { kind = "switch", label = "Profit panel in the profession window",
      get = function(d) return d.profHelp ~= false end,
      set = function(d, v)
        d.profHelp = onOrFalse(v)
        for _, w in ipairs({ "modern", "trade", "craft" }) do quiet(MarginProfession and MarginProfession.refresh, w) end
      end },
    { kind = "switch", label = "Ready to craft", hint = "Crafts from your shopping list you have materials for",
      get = function(d) return d.craftNext ~= false end,
      set = function(d, v)
        d.craftNext = onOrFalse(v)
        for _, w in ipairs({ "modern", "trade", "craft" }) do quiet(MarginProfession and MarginProfession.refreshReady, w) end
      end },
    { kind = "switch", label = "Cooldown alerts", hint = "A toast when one is ready, on any of your characters",
      get = function(d) return d.cdAlerts ~= false end,
      set = function(d, v) d.cdAlerts = onOrFalse(v) end },
    { kind = "switch", label = "Time to finish", hint = "When you make several at once: a bar with the time until the last one is done",
      get = function(d) return d.craftTimer ~= false end,
      set = function(d, v) d.craftTimer = onOrFalse(v) if not v and MarginToolsCraftTime then MarginToolsCraftTime:Hide() end end },
    { kind = "key", id = "deKey", label = "Disenchant key", hint = "One press disenchants the next item in the disenchant queue" },
  } },
  { "ROUTES AND GATHERING", {
    { kind = "switch", label = "Floating route arrow",
      get = function(d) return d.arrow ~= false end,
      set = function(d, v) d.arrow = v if running() and MarginRoute.arrowCommand then quiet(MarginRoute.arrowCommand, v and "on" or "off") end end },
    -- the range is a slider in the same row (8 Dec streamline: one row, not two)
    { kind = "switch", label = "Gold sparkle on nodes", hint = "And how far away nodes sparkle",
      get = function(d) return d.sparkle ~= false end,
      set = function(d, v) d.sparkle = onOrFalse(v) quiet(MarginSparkle and MarginSparkle.onRoute, running() ~= nil) end,
      slider = { min = 10, max = 100, step = 5, unit = " yd",
        get = function(d) return tonumber(d.sparkleRange) or 40 end,
        set = function(d, v) d.sparkleRange = v if running() then quiet(MarginSparkle and MarginSparkle.onRoute, true) end end } },
    -- one switch for what uploads carry: where you gather and your class in dungeon runs (each still saved on its own)
    { kind = "switch", label = "Share with Margin", hint = "Where you gather, your class in runs, counts of what you use, and your auction sales (no names) go in your uploads",
      get = function(d) return d.nodeLog ~= false and d.recordClass ~= false end,
      set = function(d, v) d.nodeLog = v d.recordClass = v end },
  } },
  { "GOLD PER HOUR", {
    { kind = "multi", label = "Count", options = { { "mobs", "Mobs" }, { "dungeon", "Dungeons" }, { "quest", "Quests" } },
      get = function(d, k) return d.sources and d.sources[k] and true or false end,
      set = function(d, k, v) d.sources = d.sources or {} d.sources[k] = v end },
    { kind = "switch", label = "Dungeon tracker", hint = "Opens in dungeons: bosses and gold earned",
      get = function(d) return d.runTracker ~= false end,
      set = function(d, v)
        d.runTracker = onOrFalse(v)
        if MarginRun then if v then quiet(MarginRun.show) else quiet(MarginRun.hide) end end
      end },
    { kind = "switch", label = "Gold ledger", hint = "Turning it off clears what it saved",
      get = function(d) return d.ledgerOn ~= false end,
      set = function(d, v)
        if v then d.ledgerOn = nil elseif MarginLedger and MarginLedger.command then quiet(MarginLedger.command, "off") else d.ledgerOn = false end
      end },
  } },
  { "GENERAL", {
    { kind = "chips", label = "Theme", hint = "Applies after /reload", options = { { "margin", "Margin" }, { "graphite", "Graphite" } },
      get = function(d) return d.theme == "graphite" and "graphite" or "margin" end,
      set = function(d, v)
        d.theme = v ~= "margin" and v or nil
        if MarginUI and MarginUI.themeName() ~= v then
          MarginUI.reloadPrompt(string.upper((MarginUI.THEMES[v] or {}).name or v) .. " THEME", "Reload your interface to see it.")
        elseif MarginUI then
          MarginUI.reloadPromptHide()
        end
      end },
    { kind = "switch", label = "Minimap button",
      get = function(d) return d.minimap ~= false end,
      set = function(d, v) d.minimap = v quiet(MarginMinimap and MarginMinimap.refresh) end },
    { kind = "cycle", label = "Minimap right-click", hint = "Click to pick what right-clicking the minimap button opens (right-click goes back)" },
    { kind = "cycle", slot = "shift", label = "Minimap Shift+right-click", hint = "Click to pick what Shift+right-click on the minimap button opens" },
    { kind = "switch", label = "Quiet mode", hint = "Nothing opens by itself. Cooldown alerts stay on",
      get = function(d) return d.quiet == true end,
      set = function(d, v) d.quiet = v or nil end },
    { kind = "button", label = "What you do", hint = "Gather, craft or trade: which windows are on", text = "Change", opens = true,
      run = function() if MarginWelcomePicker then MarginWelcomePicker() end end },
    { kind = "switch", label = "Today's best in chat at login",
      get = function(d) if MarginHome and MarginHome.bestChatDefault then MarginHome.bestChatDefault(d) end return d.bestChat == true end,
      set = function(d, v) d.bestChat = v end },
    { kind = "switch", label = "Rescan items after a game patch",
      get = function() return MarginScannerDB and MarginScannerDB.auto ~= false end,
      set = function(_, v) if MarginScannerDB then MarginScannerDB.auto = v end end },
    -- the fade and the click sound together (8 Dec streamline). On when either is on, so nobody loses theirs.
    { kind = "switch", label = "Animations and sounds", hint = "A quick fade when windows open, a soft click on Margin buttons",
      get = function(d) return d.fade ~= false or d.clickSound == true end,
      set = function(d, v) d.fade = v d.clickSound = v or nil end },
    { kind = "slider", label = "Window size", min = 70, max = 200, step = 10, unit = "%",
      get = function(d) return math.floor((d.scale or 1) * 100 + 0.5) end,
      set = function(_, v) quiet(MarginGold and MarginGold.setScale, v / 100) end },
    { kind = "multi", grid = true, label = "Home screen tiles", hint = "Up to six",
      options = { { "gold", "Gold/hr" }, { "routes", "Routes" }, { "runs", "Runs" }, { "shop", "Shopping" },
        { "cds", "Cooldowns" }, { "auctions", "Auctions" } },
      get = function(_, k) return MarginHome and MarginHome.tileOn and MarginHome.tileOn(k) end,
      set = function(_, k, v) if MarginHome and MarginHome.setTile then MarginHome.setTile(k, v) end end },
    { kind = "button", gapBefore = 8, label = "Window positions", hint = "Panels you moved go back beside the auction house and profession window", text = "Reset positions",
      run = function() if MarginUI and MarginUI.dock then MarginUI.dock() end end },
  } },
}

-- ---------------------------------------------------------------- what you do (the welcome picker, 8 Dec)
-- Which Settings rows and home tiles belong to each choice. Prices on tooltips and cooldown alerts are always on.
MS.DOING = {
  gather = { rows = { "Floating route arrow", "Gold sparkle on nodes", "Dungeon tracker" }, tiles = { "gold", "routes", "runs" } },
  craft = { rows = { "Profit panel in the profession window", "Ready to craft", "Time to finish" }, tiles = { "cds" } },
  -- keep: the auction house is on for everyone, picked or not (12/19/2026); Trade only picks its home tiles
  trade = { keep = true, rows = { "Margin panel at the auction house", "Quick buy window for shopping lists",
    "Quick post window at the auction house", "Undercut check on the Auctions tab", "Auction mail summary at the mailbox" },
    tiles = { "shop", "auctions" } },
}
-- Unpicked groups are turned off (and noted in d.doingOff); picked groups only get back what the picker itself
-- turned off before, so a player's own Settings choices are never undone. Nothing picked = nothing turned off.
function MS.applyDoing(picks)
  local d = gdb()
  if not d then return end
  local any = picks and (picks.gather or picks.craft or picks.trade)
  local off = type(d.doingOff) == "table" and d.doingOff or {}
  local function spec(label)
    for _, grp in ipairs(MS.GROUPS) do for _, sp in ipairs(grp[2]) do if sp.label == label then return sp end end end
  end
  local tiles = type(d.homeTiles) == "table" and d.homeTiles or nil
  if not tiles and MarginHome and MarginHome.TILES and MarginHome.tileOn then   -- (no saved choice yet: the defaults)
    tiles = {}
    for _, k in ipairs(MarginHome.TILES) do if MarginHome.tileOn(k[1]) then tiles[k[1]] = true end end
  end
  for key, g in pairs(MS.DOING) do
    local want = (not any) or (picks[key] and true or false)
    local rowsOn = want or g.keep
    for _, label in ipairs(g.rows) do
      local sp = spec(label)
      if sp and sp.set and sp.get then
        if not rowsOn and sp.get(d) then pcall(sp.set, d, false) off[label] = true
        elseif rowsOn and off[label] then pcall(sp.set, d, true) off[label] = nil end
      end
    end
    for _, t in ipairs(g.tiles) do
      local k = "tile:" .. t
      if tiles then
        if not want and tiles[t] then tiles[t] = nil off[k] = true
        elseif want and off[k] then tiles[t] = true off[k] = nil end
      end
    end
  end
  if tiles then d.homeTiles = tiles end
  d.doingOff = next(off) and off or nil
  d.doing = any and { gather = picks.gather or nil, craft = picks.craft or nil, trade = picks.trade or nil } or nil
  if MarginHome and MarginHome.layout then pcall(MarginHome.layout) end
  if MS.refresh then pcall(MS.refresh) end   -- (it only redraws when Settings is open)
end

-- Before 1.8.6 a pick without Trade turned the auction house windows off. At login, what the picker turned off comes
-- back (once: it's forgotten then); what you turned off in Settings yourself stays off.
function MS.keepOn()
  local d = gdb()
  local off = d and type(d.doingOff) == "table" and d.doingOff
  if not off then return end
  for _, g in pairs(MS.DOING) do
    if g.keep then
      for _, label in ipairs(g.rows) do
        if off[label] then
          for _, grp in ipairs(MS.GROUPS) do
            for _, sp in ipairs(grp[2]) do if sp.label == label and sp.set then pcall(sp.set, d, true) end end
          end
          off[label] = nil
        end
      end
    end
  end
  if not next(off) then d.doingOff = nil end
end

-- ---------------------------------------------------------------- building blocks
local function fs(parent, size, color, template)
  local s = parent:CreateFontString(nil, "OVERLAY", template or "GameFontHighlightSmall")
  if size then local font, _, flags = s:GetFont() s:SetFont(font, size, flags) end
  if color then s:SetTextColor(color[1], color[2], color[3]) end
  s:SetJustifyH("LEFT")
  return s
end
local function tex(parent, c, a, layer)
  local t = parent:CreateTexture(nil, layer or "ARTWORK")
  t:SetColorTexture(c[1], c[2], c[3], a or 1)
  return t
end

local function makeSwitch(parent)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(30, 16)
  b.bg = tex(b, GOLD, 1, "BACKGROUND")
  b.bg:SetAllPoints()
  b.knob = tex(b, NAVY, 1, "ARTWORK")
  b.knob:SetSize(12, 12)
  b.round = MarginUI and MarginUI.roundTexture(b.bg, 4, MarginUI.rgb("switchOn", 1)) and MarginUI.roundTexture(b.knob, 4, NAVY[1], NAVY[2], NAVY[3], 1)
  if MarginUI then MarginUI.pad(b, 4) MarginUI.press(b, nil, b.bg) end
  function b:Show_(on)
    -- 1.7.21: quiet. On: a gold knob on a dim gold track; off: a grey knob on the line colour. (A window of
    -- solid gold switches was a wall of gold.)
    local c, ca = on and MarginUI.C.switchOn or LINE, on and 0.30 or 1
    local k = on and MarginUI.C.switchOn or GREY
    if self.round then   -- rounded textures are tinted, not recoloured
      self.bg:SetVertexColor(c[1], c[2], c[3], ca)
      self.knob:SetVertexColor(k[1], k[2], k[3], 1)
    else
      self.bg:SetColorTexture(c[1], c[2], c[3], ca)
      self.knob:SetColorTexture(k[1], k[2], k[3], 1)
    end
    self.knob:ClearAllPoints()
    self.knob:SetPoint(on and "RIGHT" or "LEFT", on and -2 or 2, 0)
  end
  return b
end

local function makeChip(parent, text)
  -- 1.7.21: a hairline pill (MarginUI.pill); the picked one solid gold
  local b = CreateFrame("Button", nil, parent)
  b.fill, b.edge = MarginUI.pill(b, false)
  b.text = fs(b, 10)
  MarginUI.buttonFont(b.text, 9)
  b.text:SetPoint("CENTER", 0, 0)
  b.text:SetText(text)
  b:SetHeight(20)
  MarginUI.fit(b, b.text, 18, 34)
  if MarginUI then MarginUI.pad(b, 2) MarginUI.press(b, b.text) end
  function b:Show_(on)
    if self.fill and self.fill.SetVertexColor then
      if on then self.fill:SetVertexColor(MarginUI.rgb("goldFill", 1)) else self.fill:SetVertexColor(MarginUI.rgb("navy3", 0)) end
    end
    if self.edge then self.edge:SetVertexColor(MarginUI.rgb("gold", on and 1 or 0.35)) end
    if on then self.text:SetTextColor(MarginUI.rgb("onGold")) else self.text:SetTextColor(GREY[1], GREY[2], GREY[3]) end
  end
  return b
end

local function makeSlider(parent, spec, onChange)
  local s = CreateFrame("Frame", nil, parent)
  s:SetSize(90, 14)
  s:EnableMouse(true)
  s.track = tex(s, LINE, 1)
  s.track:SetHeight(4)
  s.track:SetPoint("LEFT")
  s.track:SetPoint("RIGHT")
  s.fill = tex(s, GOLD, 1, "OVERLAY")
  s.fill:SetHeight(4)
  s.fill:SetPoint("LEFT")
  function s:Show_(v)
    local f = (v - spec.min) / (spec.max - spec.min)
    self.fill:SetWidth(math.max(1, 90 * math.max(0, math.min(1, f))))
  end
  local function fromCursor()
    local x = GetCursorPosition() / (s:GetEffectiveScale() or 1)
    local f = (x - (s:GetLeft() or 0)) / 90
    f = math.max(0, math.min(1, f))
    local v = spec.min + math.floor(f * (spec.max - spec.min) / spec.step + 0.5) * spec.step
    return v
  end
  -- follows the mouse only while dragging (no per-frame work otherwise)
  local function follow()
    local v = fromCursor()
    if v ~= s.last then s.last = v onChange(v, false) end
  end
  s:SetScript("OnMouseDown", function() s.dragging = true s.last = nil follow() s:SetScript("OnUpdate", follow) end)
  s:SetScript("OnMouseUp", function()
    s.dragging = false
    s:SetScript("OnUpdate", nil)
    if s.last then onChange(s.last, true) end
  end)
  return s
end

-- ---------------------------------------------------------------- the window
local win
local keyRow   -- the Disenchant key row (Settings > Professions)
local function houseText()
  local d = gdb()
  local key = d and d.house
  for _, h in ipairs((MarginPrices and MarginPrices.houses) or {}) do
    if h.key == key then return tostring(h.name or key) end
  end
  return key and tostring(key) or "Not chosen yet"
end

-- 1.7.21: one group at a time, behind tabs along the top (the window was one long scroll of ~35 rows). Each row is
-- its name, its explanation as a small grey line under it, and its control on the right, with a hairline between
-- rows. Tabs in this order; a group an extension adds goes on the end.
local TABS = { { "AUCTION HOUSE", "Auction house" }, { "PROFESSIONS", "Professions" }, { "ROUTES AND GATHERING", "Gathering" },
  { "GOLD PER HOUR", "Gold" }, { "TOOLTIPS", "Tooltips" }, { "GENERAL", "General" } }
local function tabName(group)
  for _, t in ipairs(TABS) do if t[1] == group then return t[2] end end
  return (group:sub(1, 1) .. group:sub(2):lower())
end

local function build()
  local f = CreateFrame("Frame", "MarginToolsSettings", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
  f:SetFrameStrata("FULLSCREEN_DIALOG")   -- above the home screen it opens from
  f:SetToplevel(true)
  f:SetClampedToScreen(true)
  f:EnableMouse(true)
  f:SetMovable(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", f.StartMoving)
  f:SetScript("OnDragStop", f.StopMovingOrSizing)
  if MarginUI then MarginUI.fade(f) end
  f:SetPoint("CENTER", 0, 40)
  if MarginUI then MarginUI.place(f, "settings") end
  if f.SetBackdrop then
    f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
    f:SetBackdropColor(NAVY[1], NAVY[2], NAVY[3], 0.97)
    f:SetBackdropBorderColor(MarginUI.rgb("line", 1))
  end
  if MarginUI then MarginUI.round(f, 6) end
  if MarginUI.escapable then MarginUI.escapable(f) end   -- Esc closes it
  f:SetWidth(W)
  f.title = fs(f, nil, GOLD, "GameFontNormalSmall")
  if MARGIN_TITLE_FONT then f.title:SetFont(MARGIN_TITLE_FONT, 11, "") end
  f.title:SetPoint("TOPLEFT", PAD, -10)
  f.title:SetText("SETTINGS")
  f.close = MarginUI.close(f)
  local top = tex(f, LINE, 1)
  top:SetHeight(1)
  top:SetPoint("TOPLEFT", 0, -30)
  top:SetPoint("TOPRIGHT", 0, -30)

  -- the tabs (laid out once the heading font is in: a row that's too wide wraps onto a second line)
  f.tabs, f.pages, f.rows = {}, {}, {}
  local order = {}
  for _, t in ipairs(TABS) do
    for gi, g in ipairs(MS.GROUPS) do if g[1] == t[1] then order[#order + 1] = gi end end
  end
  for gi, g in ipairs(MS.GROUPS) do
    local known = false
    for _, t in ipairs(TABS) do if t[1] == g[1] then known = true end end
    if not known then order[#order + 1] = gi end
  end
  for i, gi in ipairs(order) do
    local t = CreateFrame("Button", nil, f)
    t:SetHeight(22)
    t.text = fs(t, 10, GREY)
    MarginUI.buttonFont(t.text, 10)
    t.text:SetPoint("CENTER", 0, 1)
    t.text:SetText(tabName(MS.GROUPS[gi][1]))
    t.line = tex(t, GOLD, 1, "OVERLAY")
    t.line:SetHeight(2)
    t.line:SetPoint("BOTTOMLEFT", 4, 0)
    t.line:SetPoint("BOTTOMRIGHT", -4, 0)
    t.gi = gi
    MarginUI.fit(t, t.text, 16)
    t:SetScript("OnClick", function() MS.select(gi) end)
    if MarginUI then MarginUI.press(t, t.text) end
    f.tabs[i] = t
  end
  f.tabLine = tex(f, LINE, 1)
  f.tabLine:SetHeight(1)

  -- one page per group
  local function changedRow() local d = gdb() if d then MS.refresh() end end
  for gi, group in ipairs(MS.GROUPS) do
    local pg = CreateFrame("Frame", nil, f)
    pg:SetWidth(W)
    pg:SetPoint("TOPLEFT", 0, -60)   -- a place before its text is set (layoutTabs moves it)
    pg:Hide()
    f.pages[gi] = pg
    local y = -4
    local specs = group[2]
    for si, spec in ipairs(specs) do
      local r = { spec = spec, page = gi }
      y = y - (spec.gapBefore or 0)
      local hasHint = spec.hint and spec.hint ~= ""
      local h = hasHint and 36 or 26
      local mid = y - h / 2   -- the row's middle, where its control sits
      r.label = fs(pg, 11)
      MarginUI.menuFont(r.label, 11)
      r.label:SetTextColor(0.92, 0.91, 0.87)
      r.label:SetWordWrap(false)
      r.label:SetPoint("TOPLEFT", PAD, y - (hasHint and 6 or 7))
      r.label:SetText(spec.label)
      if hasHint then
        r.hint = CreateFrame("Frame", nil, pg)
        r.hint.text = fs(r.hint, 10, GREY)
        MarginUI.menuFont(r.hint.text, 10)
        r.hint.text:SetTextColor(GREY[1], GREY[2], GREY[3])
        r.hint.text:SetWordWrap(false)
        r.hint.text:SetText(spec.hint)
        r.hint:SetPoint("TOPLEFT", r.label, "BOTTOMLEFT", 0, -2)
        r.hint:SetSize(1, 12)
        r.hint.text:SetPoint("LEFT")
        r.hint:EnableMouse(true)   -- a hint cut short shows in full on hover
        r.hint:SetScript("OnEnter", function(self)
          GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
          GameTooltip:SetText(spec.label, 1, 1, 1)
          GameTooltip:AddLine(spec.hint, GREY[1], GREY[2], GREY[3], true)
          GameTooltip:Show()
        end)
        r.hint:SetScript("OnLeave", function() GameTooltip:Hide() end)
      end
      local leftmost   -- the control the label must stop before
      if spec.kind == "switch" then
        r.ctl = makeSwitch(pg)
        r.ctl:SetPoint("RIGHT", pg, "TOPRIGHT", -PAD, mid)
        r.ctl:SetScript("OnClick", function()
          local d = gdb()
          if d then spec.set(d, not spec.get(d)) changedRow() end
        end)
        leftmost = r.ctl
        if spec.slider then   -- a slider in the same row, left of the switch (the sparkle range)
          local sl = spec.slider
          r.value = fs(pg, 11, GOLD)
          r.value:SetPoint("RIGHT", r.ctl, "LEFT", -8, 0)
          r.value:SetJustifyH("RIGHT")
          r.value:SetWidth(40)
          r.slider = makeSlider(pg, sl, function(v)
            r.value:SetText(v .. sl.unit)
            r.slider:Show_(v)
            local d = gdb() if d then sl.set(d, v) end
          end)
          r.slider:SetWidth(70)
          r.slider:SetPoint("RIGHT", r.value, "LEFT", -4, 0)
          leftmost = r.slider
        end
      elseif (spec.kind == "chips" or spec.kind == "multi") and not spec.grid then
        r.chips = {}
        local prev
        for i = #spec.options, 1, -1 do
          local o = spec.options[i]
          local c = makeChip(pg, o[2])
          if prev then c:SetPoint("RIGHT", prev, "LEFT", -3, 0) else c:SetPoint("RIGHT", pg, "TOPRIGHT", -PAD, mid) end
          prev = c
          c:SetScript("OnClick", function()
            local d = gdb()
            if not d then return end
            if spec.kind == "chips" then spec.set(d, o[1]) else spec.set(d, o[1], not spec.get(d, o[1])) end
            changedRow()
          end)
          r.chips[o[1]] = c
        end
        leftmost = prev
      elseif spec.kind == "multi" and spec.grid then
        -- a checklist under the name, two columns (Home screen tiles)
        r.chips = {}
        local colW = (W - 2 * PAD) / 2
        for i, o in ipairs(spec.options) do
          local c = CreateFrame("Button", nil, pg)
          c:SetSize(colW - 6, 16)
          local row, col = math.floor((i - 1) / 2), (i - 1) % 2
          c:SetPoint("TOPLEFT", PAD + col * colW, y - (hasHint and 38 or 26) - row * 18)
          c.box = tex(c, LINE, 1)
          c.box:SetSize(10, 10)
          c.box:SetPoint("LEFT", 0, 0)
          c.text = fs(c, 11)
          MarginUI.menuFont(c.text, 11)
          c.text:SetPoint("LEFT", c.box, "RIGHT", 7, 0)
          c.text:SetText(o[2])
          function c:Show_(on)
            local k = on and GOLD or GREY
            self.box:SetColorTexture(k[1], k[2], k[3], on and 1 or 0.6)
            if on then self.text:SetTextColor(0.92, 0.91, 0.87) else self.text:SetTextColor(GREY[1], GREY[2], GREY[3]) end
          end
          c:SetScript("OnClick", function()
            local d = gdb()
            if d then spec.set(d, o[1], not spec.get(d, o[1])) changedRow() end
          end)
          r.chips[o[1]] = c
        end
        h = (hasHint and 38 or 26) + math.ceil(#spec.options / 2) * 18 + 6
      elseif spec.kind == "cycle" then
        -- one chip showing the choice; a click moves to the next, a right-click back
        r.ctl = makeChip(pg, "Gold per hour")
        r.ctl:Show_(true)
        r.ctl:SetPoint("RIGHT", pg, "TOPRIGHT", -PAD, mid)
        r.ctl:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        r.ctl:SetScript("OnClick", function(_, which)
          if MarginMinimap and MarginMinimap.cycleRight then MarginMinimap.cycleRight(which == "RightButton" and -1 or 1, spec.slot) end
          MS.refresh()
        end)
        leftmost = r.ctl
      elseif spec.kind == "key" then
        -- the key you press for "Disenchant next item": click, then press any key (Esc cancels)
        r.ctl = makeChip(pg, "Set key")
        r.ctl:Show_(true)
        r.ctl:SetPoint("RIGHT", pg, "TOPRIGHT", -PAD, mid)
        r.ctl:SetScript("OnClick", function() MS.captureRow(r) end)
        keyRow = r
        leftmost = r.ctl
      elseif spec.kind == "button" then
        r.ctl = makeChip(pg, spec.text)
        r.ctl:Show_(true)   -- a button: the solid pill (8 Dec: one kind of button)
        r.ctl:SetPoint("RIGHT", pg, "TOPRIGHT", -PAD, mid)
        r.ctl:SetScript("OnClick", function()
          spec.run()
          if spec.opens then return end   -- it opens a window: no "Done"
          r.ctl.text:SetText("Done")
          if C_Timer and C_Timer.After then C_Timer.After(1.5, function() r.ctl.text:SetText(spec.text) end) end
        end)
        leftmost = r.ctl
      elseif spec.kind == "slider" then
        r.value = fs(pg, 11, GOLD)
        r.value:SetPoint("RIGHT", pg, "TOPRIGHT", -PAD, mid)
        r.value:SetJustifyH("RIGHT")
        r.value:SetWidth(40)
        r.ctl = makeSlider(pg, spec, function(v, final)
          r.value:SetText(v .. spec.unit)
          r.ctl:Show_(v)
          -- the window size only changes on release (the windows would move under the cursor while dragging)
          if final or spec.unit ~= "%" then local d = gdb() if d then spec.set(d, v) end end
        end)
        r.ctl:SetPoint("RIGHT", pg, "TOPRIGHT", -PAD - 44, mid)
        leftmost = r.ctl
      end
      -- the name (and its explanation) stop short of the control: cut short with "..." rather than run under it
      if leftmost then
        r.label:SetPoint("RIGHT", leftmost, "LEFT", -10, 0)
        if r.hint then r.hint:SetPoint("RIGHT", leftmost, "LEFT", -10, 0) r.hint.text:SetPoint("RIGHT") end
      else
        r.label:SetPoint("RIGHT", pg, "TOPRIGHT", -PAD, 0)
        if r.hint then r.hint:SetPoint("RIGHT", pg, "TOPRIGHT", -PAD, 0) r.hint.text:SetPoint("RIGHT") end
      end
      -- a hairline between rows
      if si < #specs then
        local hl = tex(pg, LINE, 0.6)
        hl:SetHeight(1)
        hl:SetPoint("TOPLEFT", PAD, y - h)
        hl:SetPoint("TOPRIGHT", -PAD, y - h)
      end
      f.rows[#f.rows + 1] = r
      y = y - h
    end
    pg.height = -y + 6
    pg:SetHeight(pg.height)
  end

  f.foot = tex(f, LINE, 1)
  f.foot:SetHeight(1)
  f.house = fs(f, 10, GREY)
  MarginUI.menuFont(f.house, 10)
  f.change = CreateFrame("Button", nil, f)
  f.change:SetSize(60, 14)
  f.change.text = fs(f.change, 10, GOLD)
  MarginUI.buttonFont(f.change.text, 10)
  f.change.text:SetPoint("RIGHT")
  f.change.text:SetText("Change")
  f.change:SetScript("OnClick", function() if MarginHome and MarginHome.pickHouse then quiet(MarginHome.pickHouse) end end)
  f.house:SetPoint("RIGHT", f.change, "LEFT", -8, 0)
  f.house:SetWordWrap(false)
  f:HookScript("OnShow", function()   -- HookScript: SetScript would wipe the Esc hook added above
    f.openedAt = GetTime and GetTime() or 0
    MS.layoutTabs() MS.freshText() MS.refresh()
  end)
  return f
end

-- The tabs in rows (a second row only if they don't fit), the open page under them, the footer under that; the
-- window is as tall as the page you're on.
function MS.layoutTabs()
  local f = win
  if not f then return end
  local x, y, rowH = PAD - 4, -34, 24
  for _, t in ipairs(f.tabs) do
    local w = t:GetWidth() or 60
    if x + w > W - PAD + 4 and x > PAD then x, y = PAD - 4, y - rowH end
    t:ClearAllPoints()
    t:SetPoint("TOPLEFT", x, y)
    x = x + w + 2
  end
  local bottom = y - rowH
  f.tabLine:ClearAllPoints()
  f.tabLine:SetPoint("TOPLEFT", 0, bottom)
  f.tabLine:SetPoint("TOPRIGHT", 0, bottom)
  local sel = rawget(f, "selected") or (f.tabs[1] and f.tabs[1].gi) or 1
  local pg = f.pages[sel]
  for gi, p in ipairs(f.pages) do if gi == sel then p:Show() else p:Hide() end end
  pg:ClearAllPoints()
  pg:SetPoint("TOPLEFT", 0, bottom)
  for _, t in ipairs(f.tabs) do
    local on = t.gi == sel
    t.line:SetShown(on)
    local c = on and MarginUI.C.goldHi or GREY
    t.text:SetTextColor(c[1], c[2], c[3])
  end
  local footY = bottom - (pg.height or 100)
  f.foot:ClearAllPoints()
  f.foot:SetPoint("TOPLEFT", 0, footY)
  f.foot:SetPoint("TOPRIGHT", 0, footY)
  f.change:ClearAllPoints()
  f.change:SetPoint("TOPRIGHT", -PAD, footY - 9)
  f.house:ClearAllPoints()
  f.house:SetPoint("TOPLEFT", PAD, footY - 10)
  f.house:SetPoint("RIGHT", f.change, "LEFT", -8, 0)
  f:SetHeight(-footY + 30)
end
-- A name with a set width stays blank in the game when its text was set while its page had no place on screen yet
-- (12/19/2026: every name in Settings missing). So the open page's names are set again once it's placed and shown.
-- Once now and once on the next frame, when every size has settled.
local function setNames()
  if not win then return end
  local sel = rawget(win, "selected") or (win.tabs[1] and win.tabs[1].gi) or 1
  for _, r in ipairs(win.rows) do
    if r.page == sel then
      if r.label then r.label:SetText("") r.label:SetText(r.spec.label) end
      if r.hint and r.hint.text then r.hint.text:SetText("") r.hint.text:SetText(r.spec.hint) end
    end
  end
end
function MS.freshText()
  setNames()
  if C_Timer and C_Timer.After then C_Timer.After(0, setNames) end
end
-- Open a tab (by its place in MS.GROUPS); remembered for next time.
function MS.select(gi)
  if not win then return end
  win.selected = gi
  local d = gdb()
  if d then d.settingsTab = MS.GROUPS[gi] and MS.GROUPS[gi][1] or nil end
  MS.layoutTabs()
  MS.freshText()
  MS.refresh()
end
MarginUI.afterRefit(function() if win and win:IsShown() then MS.layoutTabs() end end)

function MS.refresh()
  if not win then return end
  local d = gdb()
  if not d then return end
  for _, r in ipairs(win.rows) do
    local s = r.spec
    if s.kind == "switch" then
      r.ctl:Show_(s.get(d))
      if r.slider and not r.slider.dragging then
        local v = s.slider.get(d)
        r.value:SetText(v .. s.slider.unit)
        r.slider:Show_(v)
        r.slider:SetAlpha(s.get(d) and 1 or 0.4)
        r.value:SetAlpha(s.get(d) and 1 or 0.4)
      end
    elseif s.kind == "chips" then
      local cur = s.get(d)
      for k, c in pairs(r.chips) do c:Show_(k == cur) end
    elseif s.kind == "multi" then
      for k, c in pairs(r.chips) do c:Show_(s.get(d, k)) end
    elseif s.kind == "cycle" then
      local c = MarginMinimap and MarginMinimap.rightChoice and MarginMinimap.rightChoice(s.slot)
      r.ctl.text:SetText(c and c[2] or "Gold per hour")   -- (the heading font has no ›)
      MarginUI.fit(r.ctl, r.ctl.text, 16, 54)
      r.ctl:Show_(true)
    elseif s.kind == "key" and not r.listening then
      local k = MarginDEQueue and MarginDEQueue.key and MarginDEQueue.key()
      r.ctl.text:SetText(k or "Set key")
      MarginUI.fit(r.ctl, r.ctl.text, 16, 54)
      r.ctl:Show_(k ~= nil)
    elseif s.kind == "slider" and not r.ctl.dragging then
      local v = s.get(d)
      r.value:SetText(v .. s.unit)
      r.ctl:Show_(v)
    end
  end
  win.house:SetText(("Auction house: " .. MarginUI.S.gold) .. houseText() .. "|r")
  if MarginHome and MarginHome.refresh then quiet(MarginHome.refresh) end
end

-- Listen for the disenchant key on its row ("Press a key..."), then show it.
function MS.captureRow(r)
  if not (r and MarginDEQueue and MarginDEQueue.captureKey) then return end
  r.listening = true
  local ok = MarginDEQueue.captureKey(function() r.listening = nil MS.refresh() end)
  if not ok then r.listening = nil MS.refresh() end
end
-- From the disenchant queue's "Set a key binding": Settings opens beside it, already listening for the key.
function MS.setDEKey(anchor)
  MS.open(anchor)
  if keyRow then MS.captureRow(keyRow) end
end

-- anchor (optional): a window to open beside, top edges level (the home window's ALL SETTINGS does this).
function MS.open(anchor, group)
  if MarginUI and MarginUI.used then MarginUI.used("settings") end
  if not gdb() then return end
  win = win or build()
  local want = group or (gdb().settingsTab)
  win.selected = rawget(win, "selected") or (win.tabs[1] and win.tabs[1].gi) or 1   -- first time: the first tab
  for gi, g in ipairs(MS.GROUPS) do if g[1] == want then win.selected = gi end end
  if anchor and anchor.IsShown and anchor:IsShown() then
    win:ClearAllPoints()
    win:SetPoint("TOPLEFT", anchor, "TOPRIGHT", 10, 0)
    if win.SetClampedToScreen then win:SetClampedToScreen(true) end
  end
  win:Show()
  if win.Raise then win:Raise() end
  MS.refresh()
end

function MS.prebuild() if not gdb() then return end win = win or build() win:Hide() end
function MS.toggle(anchor)
  if win and win:IsShown() then
    -- a second click right after opening (a double click, or a click while it was still building) keeps it open
    local t = GetTime and GetTime() or 0
    if t - (rawget(win, "openedAt") or -1) < 0.4 then return end
    win:Hide()
  else
    MS.open(anchor)
  end
end
-- From a search result on the home screen: open at that setting's tab.
function MS.openAt(group, anchor) MS.open(anchor, group) MS.layoutTabs() MS.freshText() end

-- The game's Options > AddOns list: a small page with a button that opens this window.
local function registerOptions()
  if not (Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory) then return end
  local p = CreateFrame("Frame")
  p.text = fs(p, 12)
  p.text:SetPoint("TOPLEFT", 16, -16)
  p.text:SetText("Margin Tools keeps its settings in its own window.")
  p.button = CreateFrame("Button", nil, p, "UIPanelButtonTemplate")
  p.button:SetSize(200, 24)
  p.button:SetPoint("TOPLEFT", 16, -40)
  p.button:SetText("Open Margin Tools settings")
  p.button:SetScript("OnClick", function()
    if SettingsPanel and SettingsPanel.Hide then SettingsPanel:Hide() end
    MS.open()
  end)
  local ok, cat = pcall(Settings.RegisterCanvasLayoutCategory, p, "Margin Tools")
  if ok and cat then pcall(Settings.RegisterAddOnCategory, cat) end
end
local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:SetScript("OnEvent", function() pcall(MS.keepOn) pcall(registerOptions) end)
