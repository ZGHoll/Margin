-- Margin Tools: the settings window. Every on/off in one place, grouped by where you use it; each switch works at once
-- (no save button) and the slash commands keep working. Opens from the Settings button in the home screen's title bar,
-- /margin settings, or the game's Options > AddOns > Margin Tools.
MarginSettings = MarginSettings or {}
local MS = MarginSettings

local GOLD = MarginUI.C.gold
local GREY = MarginUI.C.grey
local NAVY = MarginUI.C.navy
local LINE = MarginUI.C.line
local W, PAD = 316, 14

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
    { kind = "switch", label = "Collect all at the mailbox", hint = "Auction mail only",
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
    { kind = "switch", label = "Gold sparkle on nodes",
      get = function(d) return d.sparkle ~= false end,
      set = function(d, v) d.sparkle = onOrFalse(v) quiet(MarginSparkle and MarginSparkle.onRoute, running() ~= nil) end },
    { kind = "slider", label = "Sparkle range", min = 10, max = 100, step = 5, unit = " yd",
      get = function(d) return tonumber(d.sparkleRange) or 40 end,
      set = function(d, v) d.sparkleRange = v if running() then quiet(MarginSparkle and MarginSparkle.onRoute, true) end end },
    { kind = "switch", label = "Record where I gather", hint = "Helps map new zones when you upload",
      get = function(d) return d.nodeLog ~= false end,
      set = function(d, v) d.nodeLog = v end },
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
    { kind = "switch", label = "Your class in dungeon runs",
      get = function(d) return d.recordClass ~= false end,
      set = function(d, v) d.recordClass = v end },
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
    { kind = "switch", label = "Today's best in chat at login",
      get = function(d) return d.bestChat ~= false end,
      set = function(d, v) d.bestChat = v end },
    { kind = "switch", label = "Rescan items after a game patch",
      get = function() return MarginScannerDB and MarginScannerDB.auto ~= false end,
      set = function(_, v) if MarginScannerDB then MarginScannerDB.auto = v end end },
    { kind = "switch", label = "Quick fade when windows open",
      get = function(d) return d.fade ~= false end,
      set = function(d, v) d.fade = v end },
    { kind = "switch", label = "Soft click sound on Margin buttons",
      get = function(d) return d.clickSound == true end,
      set = function(d, v) d.clickSound = v or nil end },
    { kind = "slider", label = "Window size", min = 70, max = 200, step = 10, unit = "%",
      get = function(d) return math.floor((d.scale or 1) * 100 + 0.5) end,
      set = function(_, v) quiet(MarginGold and MarginGold.setScale, v / 100) end },
    { kind = "multi", label = "Home screen tiles", hint = "Up to six",
      options = { { "gold", "Gold/hr" }, { "routes", "Routes" }, { "runs", "Runs" } },
      get = function(_, k) return MarginHome and MarginHome.tileOn and MarginHome.tileOn(k) end,
      set = function(_, k, v) if MarginHome and MarginHome.setTile then MarginHome.setTile(k, v) end end },
    { kind = "multi", label = " ",
      options = { { "shop", "Shopping" }, { "cds", "Cooldowns" }, { "auctions", "Auctions" }, { "ledger", "Ledger" } },
      get = function(_, k) return MarginHome and MarginHome.tileOn and MarginHome.tileOn(k) end,
      set = function(_, k, v) if MarginHome and MarginHome.setTile then MarginHome.setTile(k, v) end end },
    { kind = "button", gapBefore = 8, label = "Panels you moved", hint = "Back beside the auction house and profession window", text = "Dock",
      run = function() if MarginUI and MarginUI.dock then MarginUI.dock() end end },
  } },
}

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
    local c, k = on and MarginUI.C.switchOn or LINE, on and NAVY or GREY   -- switchOn: brighter than gray text in Graphite
    if self.round then   -- rounded textures are tinted, not recoloured
      self.bg:SetVertexColor(c[1], c[2], c[3], 1)
      self.knob:SetVertexColor(k[1], k[2], k[3], 1)
    else
      self.bg:SetColorTexture(c[1], c[2], c[3], 1)
      self.knob:SetColorTexture(k[1], k[2], k[3], 1)
    end
    self.knob:ClearAllPoints()
    self.knob:SetPoint(on and "RIGHT" or "LEFT", on and -2 or 2, 0)
  end
  return b
end

local function makeChip(parent, text)
  local b = CreateFrame("Button", nil, parent, BackdropTemplateMixin and "BackdropTemplate" or nil)
  if b.SetBackdrop then
    b:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
    b:SetBackdropColor(NAVY[1], NAVY[2], NAVY[3], 1)
  end
  if MarginUI then MarginUI.round(b, 4) end
  b.text = fs(b, 10)
  MarginUI.buttonFont(b.text, 10)   -- 1.7.21: chips in the heading font
  b.text:SetPoint("CENTER")
  b.text:SetText(text)
  b:SetHeight(16)
  MarginUI.fit(b, b.text, 16, 34)
  if MarginUI then MarginUI.pad(b, 3) MarginUI.press(b, b.text) end
  function b:Show_(on)
    if self.SetBackdropBorderColor then
      local c = on and GOLD or LINE
      self:SetBackdropBorderColor(c[1], c[2], c[3], 1)
    end
    local c = on and GOLD or GREY
    self.text:SetTextColor(c[1], c[2], c[3])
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
    f:SetBackdropBorderColor(GOLD[1], GOLD[2], GOLD[3], 0.95)
  end
  if MarginUI then MarginUI.round(f, 6) end
  if MarginUI.escapable then MarginUI.escapable(f) end   -- Esc closes it
  f.title = fs(f, nil, GOLD, "GameFontNormalSmall")
  if MARGIN_TITLE_FONT then f.title:SetFont(MARGIN_TITLE_FONT, 12, "") end
  f.title:SetPoint("TOPLEFT", PAD, -10)
  f.title:SetText("MARGIN TOOLS \194\183 SETTINGS")
  f.close = MarginUI.close(f)
  local top = tex(f, GOLD, 0.35)
  top:SetHeight(1)
  top:SetPoint("TOPLEFT", 0, -30)
  top:SetPoint("TOPRIGHT", 0, -30)

  f.rows = {}
  local y = -31
  for gi, group in ipairs(MS.GROUPS) do
    -- each group's header on a band across the window (1.7.13), so the sections stand apart
    local band = MarginUI.band(f, 20, 1, -y + (gi == 1 and 0 or 2))
    local head = fs(f, 11, GOLD, "GameFontNormalSmall")
    if MARGIN_TITLE_FONT then head:SetFont(MARGIN_TITLE_FONT, 11, "") end
    head:SetPoint("LEFT", band, "LEFT", PAD - 1, 0)
    head:SetText(group[1])
    y = y - 26
    for _, spec in ipairs(group[2]) do
      local r = { spec = spec }
      y = y - (spec.gapBefore or 0)       -- extra air before a row that starts something new
      local h = 20
      r.label = fs(f, 11)
      MarginUI.menuFont(r.label, 11)   -- 1.7.21: menu labels in Inter
      r.label:SetPoint("TOPLEFT", PAD, y - 2)
      r.label:SetText(spec.label)
      if spec.hint then
        -- the explanation moved from a second line into a hover "?" beside the name: a shorter window
        r.hint = CreateFrame("Button", nil, f)
        r.hint:SetSize(14, 14)
        r.hint:SetPoint("LEFT", r.label, "RIGHT", 4, 0)
        r.hint.text = fs(r.hint, 9, GREY)
        r.hint.text:SetPoint("CENTER", 0, 0)
        r.hint.text:SetText("(?)")
        r.hint:SetScript("OnEnter", function(self)
          GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
          GameTooltip:SetText(spec.label, 1, 1, 1)
          GameTooltip:AddLine(spec.hint, GREY[1], GREY[2], GREY[3], true)
          GameTooltip:Show()
        end)
        r.hint:SetScript("OnLeave", function() GameTooltip:Hide() end)
      end
      local function changed() local d = gdb() if d then MS.refresh() end end
      if spec.kind == "switch" then
        r.ctl = makeSwitch(f)
        r.ctl:SetPoint("TOPRIGHT", -PAD, y)
        r.ctl:SetScript("OnClick", function()
          local d = gdb()
          if d then spec.set(d, not spec.get(d)) changed() end
        end)
      elseif spec.kind == "chips" or spec.kind == "multi" then
        r.chips = {}
        -- each chip hangs off the one to its right, so they stay 4 px apart when they grow to fit the font
        local prev
        for i = #spec.options, 1, -1 do
          local o = spec.options[i]
          local c = makeChip(f, o[2])
          if prev then c:SetPoint("RIGHT", prev, "LEFT", -4, 0) else c:SetPoint("TOPRIGHT", -PAD, y) end
          prev = c
          c:SetScript("OnClick", function()
            local d = gdb()
            if not d then return end
            if spec.kind == "chips" then spec.set(d, o[1]) else spec.set(d, o[1], not spec.get(d, o[1])) end
            changed()
          end)
          r.chips[o[1]] = c
        end
      elseif spec.kind == "cycle" then
        -- one chip showing the choice; a click moves to the next, a right-click back
        r.ctl = makeChip(f, "Gold per hour")
        r.ctl:Show_(true)
        r.ctl:SetPoint("TOPRIGHT", -PAD, y)
        r.ctl:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        r.ctl:SetScript("OnClick", function(_, which)
          if MarginMinimap and MarginMinimap.cycleRight then MarginMinimap.cycleRight(which == "RightButton" and -1 or 1, spec.slot) end
          MS.refresh()
        end)
      elseif spec.kind == "key" then
        -- the key you press for "Disenchant next item": click, then press any key (Esc cancels)
        r.ctl = makeChip(f, "Set key")
        r.ctl:Show_(true)
        r.ctl:SetPoint("TOPRIGHT", -PAD, y)
        r.ctl:SetScript("OnClick", function() MS.captureRow(r) end)
        keyRow = r
      elseif spec.kind == "button" then
        r.ctl = makeChip(f, spec.text)
        r.ctl:Show_(true)
        r.ctl:SetPoint("TOPRIGHT", -PAD, y)
        r.ctl:SetScript("OnClick", function()
          spec.run()
          r.ctl.text:SetText("Done")
          if C_Timer and C_Timer.After then C_Timer.After(1.5, function() r.ctl.text:SetText(spec.text) end) end
        end)
      elseif spec.kind == "slider" then
        r.value = fs(f, 11, GOLD)
        r.value:SetPoint("TOPRIGHT", -PAD, y - 1)
        r.value:SetJustifyH("RIGHT")
        r.value:SetWidth(40)
        r.ctl = makeSlider(f, spec, function(v, final)
          r.value:SetText(v .. spec.unit)
          r.ctl:Show_(v)
          -- the window size only changes on release (the windows would move under the cursor while dragging)
          if final or spec.unit ~= "%" then local d = gdb() if d then spec.set(d, v) end end
        end)
        r.ctl:SetPoint("TOPRIGHT", -PAD - 44, y - 1)
      end
      f.rows[#f.rows + 1] = r
      y = y - h
    end
    y = y - 4
  end
  local foot = tex(f, LINE, 1)
  foot:SetHeight(1)
  foot:SetPoint("TOPLEFT", 0, y)
  foot:SetPoint("TOPRIGHT", 0, y)
  f.house = fs(f, 10, GREY)
  f.house:SetPoint("TOPLEFT", PAD, y - 9)
  f.change = CreateFrame("Button", nil, f)
  f.change:SetSize(50, 14)
  f.change:SetPoint("TOPRIGHT", -PAD, y - 8)
  f.change.text = fs(f.change, 10, GOLD)
  f.change.text:SetPoint("RIGHT")
  f.change.text:SetText("Change")
  f.change:SetScript("OnClick", function() if MarginHome and MarginHome.pickHouse then quiet(MarginHome.pickHouse) end end)
  f:SetSize(W, -y + 30)
  f:HookScript("OnShow", function() MS.refresh() end)   -- HookScript: SetScript would wipe the Esc hook added above
  return f
end

function MS.refresh()
  if not win then return end
  local d = gdb()
  if not d then return end
  for _, r in ipairs(win.rows) do
    local s = r.spec
    if s.kind == "switch" then r.ctl:Show_(s.get(d))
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
function MS.open(anchor)
  if not gdb() then return end
  win = win or build()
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
  if win and win:IsShown() then win:Hide() else MS.open(anchor) end
end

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
ev:SetScript("OnEvent", function() pcall(registerOptions) end)
