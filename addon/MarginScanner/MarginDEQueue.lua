-- Margin Tools disenchant queue: everything in your bags worth disenchanting, best first, one click (or one key
-- press) per item. WoW allows exactly that and no more: every disenchant needs its own click or key press, so the
-- button (and the key you bind to it) always points at the next item, and nothing runs by itself.
-- Items worth more sold (auction house after its cut, or a vendor) stay out of the queue and show under "Better
-- sold". Rules: which qualities; equipped items, equipment sets and your Never list are always left alone.
-- What each disenchant gives is saved (the scanner's disenchant record) and sent with your next upload, so margintools.app can check
-- Forever's real odds against Classic's tables. /margin de opens it (or the key: Key Bindings > Margin Tools).

local Q = {}
MarginDEQueue = Q
local win, queue, sold = nil, {}, {}

local DE_SPELL = 13262
local W, PAD = 320, 12
local MAX_ROWS, MAX_SOLD = 5, 3
local LOG_MAX = 500
local S = MarginUI.S

BINDING_HEADER_MARGINTOOLS = "Margin Tools"
_G["BINDING_NAME_CLICK MarginToolsDEButton:LeftButton"] = "Disenchant next item"

local function gdb() return MarginGold and MarginGold.db and MarginGold.db() end
local function coins(c) return (MarginGold and MarginGold.coins and MarginGold.coins(math.floor((c or 0) + 0.5), true)) or tostring(c) end
local function say(t) DEFAULT_CHAT_FRAME:AddMessage(S.gold .. "Margin Tools|r: " .. t) end
local function getInfo(item)
  local f = (C_Item and C_Item.GetItemInfo) or GetItemInfo
  if f then return f(item) end
end
local function slotInfo(bag, slot)
  local C = C_Container
  if C and C.GetContainerItemInfo then
    local i = C.GetContainerItemInfo(bag, slot)
    if type(i) == "table" then return i.itemID, i.hyperlink, i.quality, i.isBound end
    return nil
  end
  if GetContainerItemInfo then
    local _, _, _, quality, _, _, link, _, _, id, bound = GetContainerItemInfo(bag, slot)
    return id, link, quality, bound
  end
end
local function numSlots(bag)
  local f = (C_Container and C_Container.GetContainerNumSlots) or GetContainerNumSlots
  return f and f(bag) or 0
end
local function spellName()
  if C_Spell and C_Spell.GetSpellName then local n = C_Spell.GetSpellName(DE_SPELL) if n then return n end end
  if GetSpellInfo then local n = GetSpellInfo(DE_SPELL) if n then return n end end
  return "Disenchant"
end
local function knowsDE()
  if IsPlayerSpell then return IsPlayerSpell(DE_SPELL) and true or false end
  if IsSpellKnown then return IsSpellKnown(DE_SPELL) and true or false end
  return true
end
Q.knowsDE = function() return knowsDE() end
local function inCombat() return InCombatLockdown and InCombatLockdown() end

-- ---------------------------------------------------------------- the key
local BIND = "CLICK MarginToolsDEButton:LeftButton"
function Q.key() return GetBindingKey and GetBindingKey(BIND) or nil end
-- Set the key: a small window asks for it, then shows what you pressed (and what that key did before), with Change
-- and Done. The window itself takes the keyboard while it's open, so the key goes to it and not to the game.
-- Shift, Ctrl and Alt can be held with it. Esc cancels. Saved like any key binding (also under Key Bindings).
local prompt
local MODS = { LSHIFT = 1, RSHIFT = 1, LCTRL = 1, RCTRL = 1, LALT = 1, RALT = 1, LMETA = 1, RMETA = 1 }
-- The window opens idle: nothing is taken until you click "Bind a key" (so Enter from the chat can't land on it).
local function idle(f)
  f.listening = false
  f:EnableKeyboard(false)
  local had = Q.key()
  f.text:SetText(had and ("Your disenchant key is " .. S.gold .. had .. "|r. Click Change key, then press the new one.")
    or "Click Bind a key, then press the key you want to use to disenchant the next item in the queue.")
  f.big:SetText(had and (S.gold .. had .. "|r") or "")
  f.change:SetLabel(had and "Change key" or "Bind a key")
  f.change:Show()
  f.done:SetLabel("Close")
end
local function listen(f)
  f.listening = true
  f.text:SetText("Press the key you want to use to disenchant the next item.\n" .. S.grey .. "Hold Shift, Ctrl or Alt with it if you like. Esc cancels.|r")
  f.big:SetText(S.grey .. "waiting for a key...|r")
  f.change:Hide()
  f.done:SetLabel("Cancel")
  f.listenAt = GetTime and GetTime() or 0
  f:EnableKeyboard(true)
  if f.SetPropagateKeyboardInput then pcall(f.SetPropagateKeyboardInput, f, false) end
end
local function bound(f, combo, before)
  f.listening = false
  f:EnableKeyboard(false)
  f.big:SetText(S.gold .. combo .. "|r")
  f.text:SetText("Set. Press " .. S.gold .. combo .. "|r to disenchant the next item in the queue." ..
    ((before and before ~= "" and before ~= BIND) and ("\n" .. S.grey .. "It no longer does: " .. before .. "|r") or ""))
  f.change:SetLabel("Change key")
  f.change:Show()
  f.done:SetLabel("Done")
end
local function buildPrompt()
  local f = CreateFrame("Frame", "MarginToolsKeyPrompt", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
  f:SetSize(300, 150)
  f:SetPoint("CENTER", 0, 140)
  f:SetFrameStrata("FULLSCREEN_DIALOG")
  f:SetToplevel(true)
  f:EnableMouse(true)
  if f.SetBackdrop then
    f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
    f:SetBackdropColor(MarginUI.rgb("navy", 0.98))
    f:SetBackdropBorderColor(MarginUI.rgb("gold", 0.95))
  end
  MarginUI.round(f, 6)
  f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  f.title:SetText("MARGIN TOOLS  " .. S.grey .. "\194\183 DISENCHANT KEY|r")
  MarginUI.titleBand(f, f.title, 10, 11)
  f.text = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  f.text:SetPoint("TOPLEFT", 12, -32)
  f.text:SetWidth(276)
  f.text:SetJustifyH("LEFT")
  f.big = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
  f.big:SetPoint("TOP", 0, -76)
  local G = MarginAuction and MarginAuction.goldButton
  f.done = G(f, "Close", function() if f.listening then idle(f) else f:Hide() end end, true)
  f.change = G(f, "Bind a key", function() listen(f) end)
  f.done:SetPoint("BOTTOMRIGHT", -12, 12)
  f.change:SetPoint("RIGHT", f.done, "LEFT", -8, 0)
  f:SetScript("OnKeyDown", function(self, key)
    if not self.listening or MODS[key] then return end
    if key == "ESCAPE" then idle(self) return end
    -- Enter opens the chat: never take it (nor the mouse buttons)
    if key == "ENTER" or key == "NUMPADENTER" or tostring(key):match("BUTTON") then
      self.big:SetText("|cffe0a060" .. key .. " can't be used: pick another key|r")
      return
    end
    if inCombat() then
      self.text:SetText("|cffe0a060Key bindings can't be changed in combat.|r Try again after the fight.")
      return
    end
    local combo = (IsAltKeyDown and IsAltKeyDown() and "ALT-" or "") .. (IsControlKeyDown and IsControlKeyDown() and "CTRL-" or "") ..
      (IsShiftKeyDown and IsShiftKeyDown() and "SHIFT-" or "") .. key
    local before = GetBindingAction and GetBindingAction(combo) or nil
    if before and before ~= "" and _G["BINDING_NAME_" .. before] then before = _G["BINDING_NAME_" .. before] end
    for _, old in ipairs({ GetBindingKey(BIND) }) do SetBinding(old, nil) end
    SetBinding(combo, BIND)
    if SaveBindings then SaveBindings((GetCurrentBindingSet and GetCurrentBindingSet()) or 1) end
    bound(self, combo, before)
    if self.onDone then self.onDone() end
    Q.refresh()
  end)
  f:SetScript("OnHide", function(self)
    self.listening = false
    self:EnableKeyboard(false)
    if self.onDone then self.onDone() end
  end)
  if MarginGold and MarginGold.scale then f:SetScale(MarginGold.scale()) end
  f:Hide()
  return f
end
-- Opens the window, listening for the key. onDone runs when it's set or the window closes.
function Q.captureKey(onDone)
  if not (SetBinding and GetBindingKey) then return false end
  if inCombat() then say("key bindings can't be changed in combat. Try again after the fight.") return false end
  prompt = prompt or buildPrompt()
  prompt.onDone = onDone
  prompt:Show()
  if prompt.Raise then prompt:Raise() end
  idle(prompt)
  return true
end

-- Which qualities go in the queue (2 green, 3 blue, 4 purple). Default: green and blue.
function Q.qualities()
  local d = gdb()
  local q = d and type(d.deQual) == "table" and d.deQual or { [2] = true, [3] = true }
  return q
end
function Q.setQuality(q, on)
  local d = gdb()
  if not d then return end
  local t = {}
  for k, v in pairs(Q.qualities()) do t[k] = v end
  t[q] = on or nil
  d.deQual = t
  Q.refresh()
end

-- Better sold: items worth more sold than disenchanted stay out of the queue, unless you choose to disenchant
-- them anyway (Disenchant anyway on the Better sold header, or Rules > Better sold).
function Q.ignoreSold() local d = gdb() return d and d.deIgnoreSold == true or false end
function Q.setIgnoreSold(on)
  local d = gdb()
  if not d then return end
  d.deIgnoreSold = on and true or nil
  Q.refresh()
end

-- Item IDs in any equipment set (never queued).
local function setItems()
  local out = {}
  local E = C_EquipmentSet
  if not (E and E.GetEquipmentSetIDs and E.GetItemIDs) then return out end
  local ok, ids = pcall(E.GetEquipmentSetIDs)
  for _, sid in ipairs(ok and ids or {}) do
    local ok2, items = pcall(E.GetItemIDs, sid)
    for _, id in pairs(ok2 and items or {}) do if id and id > 0 then out[id] = true end end
  end
  return out
end

-- What it would sell for: the auction house after its cut (not for bound items), else a vendor.
local function sellValue(id, bound)
  local vendor = select(11, getInfo(id)) or 0
  if not bound and MarginAuction and MarginAuction.normal then
    local each = MarginAuction.normal(id)
    if each and each > 0 then
      local ah = math.floor(each * 0.95)
      if ah > vendor then return ah, "sell" end
    end
  end
  return vendor, "vendor"
end

Q.skipped = {}   -- "bag:slot:id" skipped this session
-- The queue and the better-sold list from your bags.
function Q.scan()
  local d = gdb()
  local queue, sold = {}, {}
  if not (MarginDisenchant and MarginDisenchant.value and MarginUI.carriedBags) then return queue, sold end
  local never = d and type(d.neverSell) == "table" and d.neverSell or {}
  local quals, sets, anyway = Q.qualities(), setItems(), Q.ignoreSold()
  for _, bag in ipairs(MarginUI.carriedBags()) do
    for slot = 1, numSlots(bag) do
      local id, link, quality, bound = slotInfo(bag, slot)
      if id and link and not never[id] and not sets[id] and not Q.skipped[bag .. ":" .. slot .. ":" .. id] then
        quality = quality or select(3, getInfo(link))
        if quality and quals[quality] then
          local de = MarginDisenchant.value(link)
          if de and de > 0 then
            local sell, how = sellValue(id, bound)
            local e = { id = id, link = link, bag = bag, slot = slot, quality = quality, de = de, sell = sell, how = how }
            if sell > de and not anyway then sold[#sold + 1] = e else queue[#queue + 1] = e end
          end
        end
      end
    end
  end
  table.sort(queue, function(a, b) return a.de > b.de end)
  table.sort(sold, function(a, b) return a.sell - a.de > b.sell - b.de end)
  return queue, sold
end

-- ---------------------------------------------------------------- results (for checking Forever's odds)
-- Every disenchant is already recorded by the scanner (MarginScannerDB.disenchant, "d:<item>" = "times;mat:total:hits")
-- and goes up with your uploads; it tells us each one too (noteResult) for this session's totals.
Q.session = { n = 0, value = 0, mats = {} }
function Q.noteResult(itemId, mats)
  local worth = 0
  for mid, n in pairs(mats or {}) do
    mid = tonumber(mid)
    if mid then
      Q.session.mats[mid] = (Q.session.mats[mid] or 0) + n
      worth = worth + ((MarginGold and MarginGold.valueOf and MarginGold.valueOf(mid)) or 0) * n
    end
  end
  Q.session.n = Q.session.n + 1
  Q.session.value = Q.session.value + worth
  if win and win:IsShown() then Q.refresh() return end
  -- You disenchanted something by hand: open the queue, but only if there's more to disenchant (and not again for
  -- 10 minutes after you close it, so it doesn't keep popping up).
  local d = gdb()
  if not win or inCombat() or (d and d.deAutoOpen == false) then return end
  if Q.closedAt and (GetTime and GetTime() or 0) - Q.closedAt < 600 then return end
  local q = Q.scan()
  if #q > 0 then Q.open() end
end
function Q.logCount()
  local n = 0
  for _, v in pairs(MarginScannerDB and type(MarginScannerDB.disenchant) == "table" and MarginScannerDB.disenchant or {}) do
    n = n + (tonumber(tostring(v):match("^(%d+);")) or 0)
  end
  return n
end

-- ---------------------------------------------------------------- the window
queue, sold = {}, {}
local function fs(parent, size, template)
  local s = parent:CreateFontString(nil, "OVERLAY", template or "GameFontHighlightSmall")
  if size then local font, _, flags = s:GetFont() if font then s:SetFont(font, size, flags) end end
  s:SetJustifyH("LEFT")
  return s
end
local function qualityText(q, name)
  local hex = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q] and ITEM_QUALITY_COLORS[q].hex
  return (hex or "|cffffffff") .. (name or "?") .. "|r"
end
local function nameOf(e) return (getInfo(e.link)) or ("Item " .. e.id) end

-- Point the button (and its key) at the next item. Only allowed out of combat.
function Q.arm()
  local b = _G.MarginToolsDEButton
  if not b or inCombat() then return end
  local cur = queue[1]
  -- The spell is cast straight on the item (its bag and slot), with no "/use" in a macro: a press while you're still
  -- casting (or on cooldown) then does nothing, instead of /use equipping the item (and asking to bind it).
  b:SetAttribute("macrotext", nil)
  if cur and knowsDE() then
    b:SetAttribute("type", "spell")
    b:SetAttribute("spell", spellName())
    b:SetAttribute("target-bag", cur.bag)
    b:SetAttribute("target-slot", cur.slot)
  else
    b:SetAttribute("type", nil)
    b:SetAttribute("spell", nil)
    b:SetAttribute("target-bag", nil)
    b:SetAttribute("target-slot", nil)
  end
end

local function sectionBand(f, key, label)
  local band = f:CreateTexture(nil, "BORDER")
  band:SetColorTexture(MarginUI.rgb("band", 1))
  band:SetHeight(20)
  local t = fs(f, 10)
  if MARGIN_TITLE_FONT then t:SetFont(MARGIN_TITLE_FONT, 10, "") end
  t:SetTextColor(MarginUI.rgb("gold"))
  t:SetPoint("LEFT", band, "LEFT", PAD - 1, 0)
  local note = fs(f, 10)
  note:SetJustifyH("RIGHT")
  note:SetPoint("RIGHT", band, "RIGHT", -PAD + 1, 0)
  f.bands[key] = { band = band, title = t, note = note }
  t:SetText(label)
end

local function textButton(parent, label, onClick)
  local b = CreateFrame("Button", nil, parent)
  b:SetHeight(14)
  b.text = fs(b, 11)
  b.text:SetPoint("LEFT")
  b.text:SetText(S.gold .. label .. "|r")
  b:SetWidth(b.text:GetStringWidth() + 2)
  b:SetScript("OnClick", onClick)
  if MarginUI.press then MarginUI.press(b, b.text) end
  if MarginUI.pad then MarginUI.pad(b, 3) end
  return b
end

local function build()
  local f = CreateFrame("Frame", "MarginToolsDisenchant", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
  f:SetSize(W, 300)
  f:SetPoint("CENTER", 260, 60)
  f:SetFrameStrata("MEDIUM")
  f:SetClampedToScreen(true)
  MarginUI.movable(f, "disenchant")
  if f.SetBackdrop then
    f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
    f:SetBackdropColor(MarginUI.rgb("navy", 0.97))
    f:SetBackdropBorderColor(MarginUI.rgb("gold", 0.95))
  end
  MarginUI.round(f, 6)
  if MarginUI.escapable then MarginUI.escapable(f) end
  f.title = fs(f, 11, "GameFontNormalSmall")
  f.title:SetText("MARGIN TOOLS  " .. S.grey .. "\194\183 DISENCHANT|r")
  f.band = MarginUI.titleBand(f, f.title, 10, 11)
  f.close = MarginUI.close(f)
  f.bands = {}
  sectionBand(f, "queue", "QUEUE")
  sectionBand(f, "sold", "BETTER SOLD")
  sectionBand(f, "rules", "RULES")
  sectionBand(f, "session", "THIS SESSION")
  sectionBand(f, "odds", "HELP CHECK FOREVER'S ODDS")
  f.rows = {}
  for i = 1, MAX_ROWS + 1 do
    local l, v = fs(f, 11), fs(f, 11)
    v:SetJustifyH("RIGHT")
    l:SetWordWrap(false)
    f.rows[i] = { l = l, v = v }
  end
  f.soldRows = {}
  for i = 1, MAX_SOLD do
    local l, v = fs(f, 11), fs(f, 11)
    v:SetJustifyH("RIGHT")
    l:SetWordWrap(false)
    f.soldRows[i] = { l = l, v = v }
  end
  f.empty = fs(f, 11)
  f.soldNote = fs(f, 10)
  f.soldNote:SetText(S.grey .. "These show in Sell your bags at the auction house.|r")

  -- The button: a secure one, so a click (or its key) can cast Disenchant on the item it points at.
  local b = CreateFrame("Button", "MarginToolsDEButton", f, "SecureActionButtonTemplate")
  b:SetHeight(24)
  b:RegisterForClicks("AnyDown")   -- once per press, mouse or key
  -- the same look as every other Margin gold button: light edge, gold gradient, slightly rounded corners
  local edge = b:CreateTexture(nil, "BORDER")
  edge:SetPoint("TOPLEFT", -1, 1)
  edge:SetPoint("BOTTOMRIGHT", 1, -1)
  edge:SetColorTexture(MarginUI.rgb("goldHi", 1))
  b.bg = b:CreateTexture(nil, "ARTWORK")
  b.bg:SetAllPoints()
  local function gradient(t)
    local ok = pcall(function() t:SetGradient("VERTICAL", CreateColor(MarginUI.rgb("gradBottom", 1)), CreateColor(MarginUI.rgb("gradTop", 1))) end)
    if not ok then t:SetColorTexture(MarginUI.rgb("goldFill", 1)) end
  end
  b.bg:SetColorTexture(1, 1, 1, 1)
  gradient(b.bg)
  if MarginUI.roundTexture and MarginUI.roundTexture(edge, 4) then
    edge:SetVertexColor(MarginUI.rgb("goldHi", 1))
    MarginUI.roundTexture(b.bg, 4)
    gradient(b.bg)
  end
  local hi = b:CreateTexture(nil, "HIGHLIGHT")
  hi:SetAllPoints()
  hi:SetColorTexture(1, 1, 1, 0.15)
  if MarginUI.roundTexture then MarginUI.roundTexture(hi, 4, 1, 1, 1, 0.15) end
  b.text = b:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  b.text:SetPoint("LEFT", 10, 0)
  b.text:SetPoint("RIGHT", -10, 0)
  b.text:SetTextColor(MarginUI.rgb("onGold"))
  b.text:SetShadowOffset(0, 0)
  b.text:SetWordWrap(false)
  f.go = b
  f.keyBtn = CreateFrame("Button", nil, f)
  f.keyBtn:SetHeight(14)
  f.key = fs(f.keyBtn, 11)
  f.key:SetPoint("LEFT")
  f.keyBtn:SetScript("OnClick", function() Q.openKeySetting() end)
  if MarginUI.press then MarginUI.press(f.keyBtn, f.key) end
  if MarginUI.pad then MarginUI.pad(f.keyBtn, 3) end
  f.skip = textButton(f, "Skip", function()
    local cur = queue[1]
    if cur then Q.skipped[cur.bag .. ":" .. cur.slot .. ":" .. cur.id] = true end
    Q.refresh()
  end)
  f.never = textButton(f, "Never", function()
    local cur, d = queue[1], gdb()
    if cur and d then
      d.neverSell = type(d.neverSell) == "table" and d.neverSell or {}
      d.neverSell[cur.id] = true
    end
    Q.refresh()
  end)
  -- rules: quality chips
  f.chips = {}
  for i, q in ipairs({ 2, 3, 4 }) do
    local c = CreateFrame("Button", nil, f, BackdropTemplateMixin and "BackdropTemplate" or nil)
    c:SetSize(52, 16)
    if c.SetBackdrop then
      c:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
      c:SetBackdropColor(MarginUI.rgb("navy", 1))
    end
    MarginUI.round(c, 4)   -- rounded like the Settings chips
    if MarginUI.pad then MarginUI.pad(c, 3) end
    c.text = fs(c, 10)
    c.text:SetPoint("CENTER")
    c.text:SetText(({ "", "Green", "Blue", "Purple" })[q])
    c:SetScript("OnClick", function() Q.setQuality(q, not Q.qualities()[q]) end)
    c.q = q
    f.chips[i] = c
  end
  -- rules: Better sold, kept out or disenchanted too
  local function chip(label, w, onClick)
    local c = CreateFrame("Button", nil, f, BackdropTemplateMixin and "BackdropTemplate" or nil)
    c:SetSize(w, 16)
    if c.SetBackdrop then
      c:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
      c:SetBackdropColor(MarginUI.rgb("navy", 1))
    end
    MarginUI.round(c, 4)
    if MarginUI.pad then MarginUI.pad(c, 3) end
    c.text = fs(c, 10)
    c.text:SetPoint("CENTER")
    c.text:SetText(label)
    c:SetScript("OnClick", onClick)
    return c
  end
  f.soldChips = { chip("Keep out", 78, function() Q.setIgnoreSold(false) end),
    chip("Disenchant", 78, function() Q.setIgnoreSold(true) end) }
  f.soldLabel = fs(f, 11)
  f.soldAnyway = textButton(f, "Disenchant anyway", function() Q.setIgnoreSold(true) end)
  f.rulesLabel = fs(f, 11)
  f.rulesNote = fs(f, 10)
  f.rulesNote:SetText(S.grey .. "Skips equipped items, equipment sets and your Never list|r")
  f.sessLine, f.sessMats = { l = fs(f, 11), v = fs(f, 11) }, fs(f, 10)
  f.sessLine.v:SetJustifyH("RIGHT")
  f.sessMats:SetWordWrap(true)
  f.oddsLine, f.oddsNote = { l = fs(f, 11), v = fs(f, 11) }, fs(f, 10)
  f.oddsLine.v:SetJustifyH("RIGHT")
  f.oddsNote:SetWordWrap(true)
  f.oddsNote:SetText(S.grey .. "Sent with your next upload, so the odds on margintools.app come from what players really get.|r")
  if MarginGold and MarginGold.scale then f:SetScale(MarginGold.scale()) end
  f:HookScript("OnShow", function() Q.refresh() end)
  f.close:HookScript("OnClick", function() Q.closedAt = GetTime and GetTime() or 0 end)
  f:Hide()
  return f
end

local function placeBand(key, y)
  local B = win.bands[key]
  B.band:ClearAllPoints()
  B.band:SetPoint("TOPLEFT", 1, y)
  B.band:SetPoint("TOPRIGHT", -1, y)
  B.band:Show() B.title:Show() B.note:Show()
  return y - 27   -- the band, then 7 px of air before its first line
end
local function placeRow(r, y, l, v)
  r.l:ClearAllPoints() r.v:ClearAllPoints()
  r.l:SetPoint("TOPLEFT", PAD, y)
  r.l:SetPoint("RIGHT", win, "RIGHT", -PAD - 90, 0)
  r.v:SetPoint("TOPRIGHT", -PAD, y)
  r.l:SetText(l) r.v:SetText(v)
  r.l:Show() r.v:Show()
end
local function hideRow(r) r.l:Hide() r.v:Hide() end
local function placeText(t, y, w)
  t:ClearAllPoints()
  t:SetPoint("TOPLEFT", PAD, y)
  t:SetWidth(w or (W - 2 * PAD))
  t:Show()
  return y - math.max(12, t:GetStringHeight() or 12) - 4
end

-- "Set a key binding" until there's a key, then "Current bind - F7" (click either to change it)
local function bindingText()
  local k = Q.key()
  if k then return S.grey .. "Current bind - |r" .. S.gold .. k .. "|r" end
  return S.gold .. "Set a key binding|r"
end
-- Opens Margin's Settings at the key row, ready for the key
function Q.openKeySetting() Q.captureKey() end

function Q.refresh()
  if not win then return end
  queue, sold = Q.scan()
  local y = -30
  -- queue
  local total = 0
  for _, e in ipairs(queue) do total = total + e.de end
  win.bands.queue.title:SetText("QUEUE \194\183 " .. #queue .. (#queue == 1 and " ITEM" or " ITEMS"))
  win.bands.queue.note:SetText(#queue > 0 and (S.grey .. "about " .. coins(total) .. "|r") or "")
  y = placeBand("queue", y)
  for _, r in ipairs(win.rows) do hideRow(r) end
  win.empty:Hide()
  if not knowsDE() then
    y = placeText(win.empty, y)
    win.empty:SetText(S.grey .. "This character doesn't know Disenchant (Enchanting).|r")
  elseif #queue == 0 then
    y = placeText(win.empty, y)
    win.empty:SetText(S.grey .. "Nothing in your bags to disenchant.|r")
  else
    local shown = math.min(#queue, #queue > MAX_ROWS + 1 and MAX_ROWS or MAX_ROWS + 1)
    for i = 1, shown do
      local e = queue[i]
      placeRow(win.rows[i], y, (i == 1 and (S.gold .. "> |r") or "") .. qualityText(e.quality, nameOf(e)), coins(e.de))
      y = y - 15
    end
    if #queue > shown then
      local rest = 0
      for i = shown + 1, #queue do rest = rest + queue[i].de end
      placeRow(win.rows[MAX_ROWS + 1], y, S.grey .. (#queue - shown) .. " more|r", coins(rest))
      y = y - 15
    end
  end
  -- the button (and Skip / Never)
  local b = win.go
  local cur = queue[1]
  if cur and knowsDE() then
    y = y - 4
    if not inCombat() then
      b:ClearAllPoints()
      b:SetPoint("TOPLEFT", PAD, y)
      b:SetPoint("TOPRIGHT", -PAD, y)
      b:Show()
    end
    b.text:SetText(inCombat() and "Paused in combat" or ("Disenchant: " .. nameOf(cur)))
    y = y - 30
    win.keyBtn:ClearAllPoints()
    win.keyBtn:SetPoint("TOPLEFT", PAD, y + 1)
    win.key:SetText(bindingText())
    win.keyBtn:SetWidth((win.key:GetStringWidth() or 100) + 2)
    win.keyBtn:Show()
    win.never:ClearAllPoints() win.never:SetPoint("TOPRIGHT", -PAD, y + 1) win.never:Show()
    win.skip:ClearAllPoints() win.skip:SetPoint("RIGHT", win.never, "LEFT", -10, 0) win.skip:Show()
    y = y - 20
  else
    if not inCombat() then b:Hide() end
    win.keyBtn:Hide() win.skip:Hide() win.never:Hide()
  end
  Q.arm()
  -- better sold
  for _, r in ipairs(win.soldRows) do hideRow(r) end
  win.soldNote:Hide()
  local B = win.bands.sold
  if #sold > 0 then
    B.title:SetText("BETTER SOLD \194\183 " .. #sold)
    y = placeBand("sold", y - 6)
    B.note:SetText("")
    win.soldAnyway:ClearAllPoints()
    win.soldAnyway:SetPoint("RIGHT", B.band, "RIGHT", -PAD + 1, 0)
    win.soldAnyway:Show()
    for i = 1, math.min(#sold, MAX_SOLD) do
      local e = sold[i]
      placeRow(win.soldRows[i], y, qualityText(e.quality, nameOf(e)),
        coins(e.sell) .. S.grey .. " " .. e.how .. " \194\183 DE " .. coins(e.de) .. "|r")
      y = y - 15
    end
    y = placeText(win.soldNote, y)
  else
    B.band:Hide() B.title:Hide() B.note:Hide()
    win.soldAnyway:Hide()
  end
  -- rules
  y = placeBand("rules", y - 6)
  local quals = Q.qualities()
  local x = -PAD
  for i = #win.chips, 1, -1 do
    local c = win.chips[i]
    c:ClearAllPoints()
    c:SetPoint("TOPRIGHT", x, y + 2)   -- level with "Qualities"
    x = x - 58
    local on = quals[c.q]
    if c.SetBackdropBorderColor then
      if on then c:SetBackdropBorderColor(MarginUI.rgb("gold", 1)) else c:SetBackdropBorderColor(MarginUI.rgb("line", 1)) end
    end
    c.text:SetTextColor(MarginUI.rgb(on and "gold" or "grey"))
  end
  win.rulesLabel:ClearAllPoints()
  win.rulesLabel:SetPoint("TOPLEFT", PAD, y)
  win.rulesLabel:SetText("Qualities")
  y = y - 21
  -- Better sold: Keep out / Disenchant
  local anyway = Q.ignoreSold()
  win.soldLabel:ClearAllPoints()
  win.soldLabel:SetPoint("TOPLEFT", PAD, y)
  win.soldLabel:SetText("Better sold")
  x = -PAD
  for i = #win.soldChips, 1, -1 do
    local c = win.soldChips[i]
    c:ClearAllPoints()
    c:SetPoint("TOPRIGHT", x, y + 2)
    x = x - 84
    local on = (i == 2) == anyway
    if c.SetBackdropBorderColor then c:SetBackdropBorderColor(MarginUI.rgb(on and "gold" or "line", 1)) end
    c.text:SetTextColor(MarginUI.rgb(on and "gold" or "grey"))
  end
  y = y - 21
  y = placeText(win.rulesNote, y)
  -- this session
  y = placeBand("session", y - 6)
  local s = Q.session
  win.sessLine.l:ClearAllPoints() win.sessLine.v:ClearAllPoints()
  placeRow(win.sessLine, y, "Disenchanted " .. s.n .. (s.n == 1 and " item" or " items"),
    s.n > 0 and ("|cff6bd978+" .. coins(s.value) .. "|r") or "")
  y = y - 15
  local mats = {}
  for mid, n in pairs(s.mats) do mats[#mats + 1] = { n = n, name = (getInfo(mid)) or ("Item " .. mid) } end
  table.sort(mats, function(a, b) return a.n > b.n end)
  local list = {}
  for i = 1, math.min(#mats, 5) do list[#list + 1] = mats[i].n .. " " .. mats[i].name end
  win.sessMats:SetText(S.grey .. (#list > 0 and table.concat(list, " \194\183 ") or "What you get shows here.") .. "|r")
  y = placeText(win.sessMats, y)
  -- odds
  y = placeBand("odds", y - 6)
  placeRow(win.oddsLine, y, "Results saved", Q.logCount() .. (Q.logCount() == 1 and " disenchant" or " disenchants"))
  y = y - 15
  y = placeText(win.oddsNote, y)
  win:SetHeight(-y + 10)
end

function Q.open()
  if not gdb() then return end
  win = win or build()
  win:Show()
  Q.refresh()
end
function Q.toggle()
  if win and win:IsShown() then win:Hide() else Q.open() end
end
function Q.shown() return win ~= nil and win:IsShown() end

-- A test copy could take Enter for this; Enter belongs to the chat: give it back.
function Q.giveBackEnter()
  if not (GetBindingKey and SetBinding) or inCombat() then return end
  local fixed = false
  for _, k in ipairs({ GetBindingKey(BIND) }) do
    if k == "ENTER" or k == "NUMPADENTER" then SetBinding(k, "OPENCHAT") fixed = true end
  end
  if fixed then
    if SaveBindings then SaveBindings((GetCurrentBindingSet and GetCurrentBindingSet()) or 1) end
    say("Enter opens the chat again (it had been set as the disenchant key). Pick a key with Set a key binding under the Disenchant button.")
  end
end

-- ---------------------------------------------------------------- events
local ev = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_LOGIN", "BAG_UPDATE_DELAYED", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED",
    "UPDATE_BINDINGS" }) do
  pcall(ev.RegisterEvent, ev, e)
end
ev:SetScript("OnEvent", function(_, event, a1, a2, a3)
  if event == "PLAYER_LOGIN" then
    -- built now, out of combat, so a key bound to "Disenchant next item" works from the start
    if gdb() and not win then win = build() end
    Q.giveBackEnter()
    return
  end
  if event == "PLAYER_REGEN_ENABLED" or event == "UPDATE_BINDINGS" then
    if win and win:IsShown() then Q.refresh() else Q.arm() end
    return
  end
  if event == "PLAYER_REGEN_DISABLED" then
    if win and win:IsShown() then Q.refresh() end
    return
  end
  if event == "BAG_UPDATE_DELAYED" and win then
    local fn = win:IsShown() and Q.refresh or Q.armHidden
    if MarginUI.timed then MarginUI.timed("disenchant queue", fn) else fn() end
  end
end)

-- A queue for the key even when the window is closed: the key disenchants the best item in your bags.
function Q.armHidden()
  if win and not win:IsShown() then queue, sold = Q.scan() Q.arm() end
end
