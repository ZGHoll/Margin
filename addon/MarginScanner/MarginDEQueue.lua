-- Margin Tools disenchant queue: everything in your bags worth disenchanting, best first, one click (or one key
-- press) per item. WoW allows exactly that and no more: every disenchant needs its own click or key press, so the
-- button (and the key you bind to it) always points at the next item, and nothing runs by itself.
-- Items worth more sold (auction house after its cut, or a vendor) stay out of the queue and show under "Better
-- sold". Rules: which qualities; equipped items, equipment sets and your Never list are always left alone.
-- What each disenchant gives is saved (the scanner's disenchant record) and sent with your next upload, so margintools.app can check
-- Forever's real odds against Classic's tables. /margin de opens it (or the key: Key Bindings > Margin Tools).

local ns = select(2, ...)   -- Margin Tools' own table: what the files share, so none of it is global
local Q = {}
ns.MarginDEQueue = Q
local win, queue, sold = nil, {}, {}
local more   -- the details window above it: better sold, rules, this session, odds

local DE_SPELL = 13262
local W, PAD = 320, 8
local MAX_ROWS, MAX_SOLD = 5, 3
local LOG_MAX = 500
local S = ns.MarginUI.S

BINDING_HEADER_MARGINTOOLS = "Margin Tools"
_G["BINDING_NAME_CLICK MarginToolsDEButton:LeftButton"] = "Disenchant next item"

local function gdb() return ns.MarginGold and ns.MarginGold.db and ns.MarginGold.db() end
local function coins(c) return (ns.MarginGold and ns.MarginGold.coins and ns.MarginGold.coins(math.floor((c or 0) + 0.5), true)) or tostring(c) end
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
  if C_SpellBook and C_SpellBook.IsSpellKnown then return C_SpellBook.IsSpellKnown(DE_SPELL) and true or false end
  return true
end
Q.knowsDE = function() return knowsDE() end
local fighting = false   -- from PLAYER_REGEN_DISABLED (just before the lock) to PLAYER_REGEN_ENABLED
-- Snappy (8 Dec): the cast itself says when an item is gone, so the button moves to the next one the moment a
-- disenchant succeeds, not when the bags catch up after the loot (that was the pause between items).
local casting = nil      -- { key = "bag:slot", id } of the item being disenchanted now (from the button or its key)
local pressed = nil      -- { key, id, at }: what the button pointed at when it was last pressed
local gone = {}          -- "bag:slot" -> { id, at }: disenchanted, until the bags show it's gone
local function inCombat() return fighting or (InCombatLockdown and InCombatLockdown()) end

-- ---------------------------------------------------------------- the key
local BIND = "CLICK MarginToolsDEButton:LeftButton"
-- The same window sets the home search's key (1.9): which key it's setting.
local KEYS = { de = { bind = BIND, does = "disenchant the next item in the queue", short = "disenchant" },
  search = { bind = "MARGINTOOLS_SEARCH", does = "open Margin's search (items, windows, settings)", short = "search" } }
local mode = KEYS.de
function Q.key(which) local k = KEYS[which or "de"] or KEYS.de return GetBindingKey and GetBindingKey(k.bind) or nil end
-- Set the key: a small window asks for it, then shows what you pressed (and what that key did before), with Change
-- and Done. The window itself takes the keyboard while it's open, so the key goes to it and not to the game.
-- Shift, Ctrl and Alt can be held with it. Esc cancels. Saved like any key binding (also under Key Bindings).
local prompt
local MODS = { LSHIFT = 1, RSHIFT = 1, LCTRL = 1, RCTRL = 1, LALT = 1, RALT = 1, LMETA = 1, RMETA = 1 }
-- The window opens idle: nothing is taken until you click "Bind a key" (so Enter from the chat can't land on it).
local function idle(f)
  f.listening = false
  f:EnableKeyboard(false)
  local had = GetBindingKey and GetBindingKey(mode.bind) or nil
  f.text:SetText(had and ("Your " .. mode.short .. " key is " .. S.gold .. had .. "|r. Click Change key, then press the new one.")
    or ("Click Bind a key, then press the key you want to use to " .. mode.does .. "."))
  f.big:SetText(had and (S.gold .. had .. "|r") or "")
  f.change:SetLabel(had and "Change key" or "Bind a key")
  f.change:Show()
  f.done:SetLabel("Close")
end
local function listen(f)
  f.listening = true
  f.text:SetText("Press the key you want to use to " .. mode.does .. ".\n" .. S.grey .. "Hold Shift, Ctrl or Alt with it if you like. Esc cancels.|r")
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
  f.text:SetText("Set. Press " .. S.gold .. combo .. "|r to " .. mode.does .. "." ..
    ((before and before ~= "" and before ~= mode.bind) and ("\n" .. S.grey .. "It no longer does: " .. before .. "|r") or ""))
  f.change:SetLabel("Change key")
  f.change:Show()
  f.done:SetLabel("Done")
end
local function buildPrompt()
  local f = CreateFrame("Frame", "MarginToolsKeyPrompt", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
  f:SetSize(340, 166)
  f:SetPoint("CENTER", 0, 140)
  f:SetFrameStrata("FULLSCREEN_DIALOG")
  f:SetToplevel(true)
  f:EnableMouse(true)
  if f.SetBackdrop then
    f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
    f:SetBackdropColor(ns.MarginUI.rgb("navy", 1))
    f:SetBackdropBorderColor(ns.MarginUI.rgb("line", 1))
  end
  ns.MarginUI.round(f, 6)
  f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  f.title:SetText("MARGIN TOOLS  " .. S.grey .. "\194\183 DISENCHANT KEY|r")
  ns.MarginUI.titleBand(f, f.title, 10)
  f.text = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  f.text:SetPoint("TOPLEFT", 12, -32)
  f.text:SetWidth(316)
  if ns.MARGIN_TEXT_FONT then f.text:SetFont(ns.MARGIN_TEXT_FONT, 13, "") end
  f.text:SetJustifyH("LEFT")
  f.big = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
  f.big:SetPoint("TOP", 0, -88)
  local G = ns.MarginAuction and ns.MarginAuction.goldButton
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
    for _, old in ipairs({ GetBindingKey(mode.bind) }) do SetBinding(old, nil) end
    SetBinding(combo, mode.bind)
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
  if ns.MarginGold and ns.MarginGold.scale then f:SetScale(ns.MarginGold.scale()) end
  f:Hide()
  return f
end
-- Opens the window, listening for the key. onDone runs when it's set or the window closes.
function Q.captureKey(onDone, which)
  if not (SetBinding and GetBindingKey) then return false end
  mode = KEYS[which or "de"] or KEYS.de
  if prompt then prompt.title:SetText("MARGIN TOOLS  " .. S.grey .. "\194\183 " .. string.upper(mode.short) .. " KEY|r") end
  if inCombat() then say("key bindings can't be changed in combat. Try again after the fight.") return false end
  if not prompt then prompt = buildPrompt() prompt.title:SetText("MARGIN TOOLS  " .. S.grey .. "\194\183 " .. string.upper(mode.short) .. " KEY|r") end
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
local function sellValue(id, bound, link)
  local vendor = select(11, getInfo(id)) or 0
  if not bound and ns.MarginAuction and ns.MarginVersions.is(ns.MarginVersions.of(link)) then   -- "of the Bear": what this one brings
    local d = gdb()
    local gets = ns.MarginVersions.gets(ns.MarginVersions.of(link), d and d.house or ns.MarginHouse and ns.MarginHouse.detected)
    if gets and gets > vendor then return gets, "sell", math.max(vendor, math.floor(gets * ns.MarginVersions.SURE)) end
    return vendor, "vendor"
  end
  if not bound and ns.MarginAuction and ns.MarginAuction.normal then
    local each = ns.MarginAuction.normal(id)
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
  if not (ns.MarginDisenchant and ns.MarginDisenchant.value and ns.MarginUI.carriedBags) then return queue, sold end
  local never = d and type(d.neverSell) == "table" and d.neverSell or {}
  local quals, sets, anyway = Q.qualities(), setItems(), Q.ignoreSold()
  for _, bag in ipairs(ns.MarginUI.carriedBags()) do
    for slot = 1, numSlots(bag) do
      local id, link, quality, bound = slotInfo(bag, slot)
      if id and link and not never[id] and not sets[id] and not Q.skipped[bag .. ":" .. slot .. ":" .. id] then
        quality = quality or select(3, getInfo(link))
        if quality and quals[quality] then
          local de = ns.MarginDisenchant.value(link)
          if de and de > 0 then
            local sell, how, sure = sellValue(id, bound, link)   -- (sure: what's counted on, when it's less than that)
            local e = { id = id, link = link, bag = bag, slot = slot, quality = quality, de = de, sell = sell, how = how }
            if (sure or sell) > de and not anyway then sold[#sold + 1] = e else queue[#queue + 1] = e end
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
  if ns.MarginUI and ns.MarginUI.used then ns.MarginUI.used("de") end
  local worth = 0
  for mid, n in pairs(mats or {}) do
    mid = tonumber(mid)
    if mid then
      Q.session.mats[mid] = (Q.session.mats[mid] or 0) + n
      worth = worth + ((ns.MarginGold and ns.MarginGold.valueOf and ns.MarginGold.valueOf(mid)) or 0) * n
    end
  end
  Q.session.n = Q.session.n + 1
  Q.session.value = Q.session.value + worth
  if win and win:IsShown() then Q.refresh() return end
  -- You disenchanted something with the window closed: open the queue only once it looks like a run (a second
  -- disenchant within 90 seconds), only if there's more to disenchant, and not again for 10 minutes after you close
  -- it. A single disenchant leaves the screen alone.
  local t = GetTime and GetTime() or 0
  local prev = Q.lastLoneDE
  Q.lastLoneDE = t
  if not prev or t - prev > 90 then return end
  local d = gdb()
  if not win or inCombat() or (d and d.deAutoOpen == false) or (d and d.quiet == true) then return end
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
  local hex = ns.MarginUI.RARITY[q] and ns.MarginUI.RARITY[q].hex
  return (hex or "|cffffffff") .. (name or "?") .. "|r"
end
local function nameOf(e) return (getInfo(e.link)) or ("Item " .. e.id) end

-- Point the button (and its key) at the next item. Only allowed out of combat.
function Q.arm()
  local b = _G.MarginToolsDEButton
  if not b or inCombat() then return end
  if ns.MarginUI.on and not ns.MarginUI.on("de") then Q.disarm() return end   -- Disenchanting off: the key does nothing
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

function Q.disarm()
  local b = _G.MarginToolsDEButton
  if not b or (InCombatLockdown and InCombatLockdown()) then return end
  b:SetAttribute("type", nil)
  b:SetAttribute("spell", nil)
  b:SetAttribute("target-bag", nil)
  b:SetAttribute("target-slot", nil)
end

local function textButton(parent, label, onClick)
  local b = CreateFrame("Button", nil, parent)   -- a small arrow, like every button (gold words until 12/23/2026)
  b:SetHeight(18)
  b.text = fs(b, 12)
  ns.MarginUI.buttonFont(b.text, 11)
  ns.MarginUI.solidButton(b, b.text)
  ns.MarginUI.word(b, b.text)
  b.text:SetText(label)
  ns.MarginUI.fit(b, b.text, 20, 34)
  b:SetScript("OnClick", onClick)
  if ns.MarginUI.press then ns.MarginUI.press(b, b.text) end
  return b
end

local CHIP_X = 98   -- where the chips start, after "Better sold"
local function buildMore()
  local f = CreateFrame("Frame", "MarginToolsDisenchantMore", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
  f:SetSize(W, 300)
  f:SetFrameStrata("MEDIUM")
  if ns.MarginUI.overHome then ns.MarginUI.overHome(f, "MEDIUM") end
  f:SetClampedToScreen(true)
  if f.SetBackdrop then
    f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
    f:SetBackdropColor(ns.MarginUI.rgb("navy", 1))
    f:SetBackdropBorderColor(ns.MarginUI.rgb("line", 1))
  end
  ns.MarginUI.round(f, 6)
  -- 2.0 (12/22): a title like every window, two rows of chips, then one line each; what's empty isn't there
  f.title = fs(f, 12, "GameFontNormal")
  f.title:SetText("RULES")
  ns.MarginUI.titleBand(f, f.title)
  f.close = ns.MarginUI.close(f)
  f.lines = {}
  for i = 1, 2 do
    f.lines[i] = f:CreateTexture(nil, "ARTWORK")
    f.lines[i]:SetColorTexture(ns.MarginUI.rgb("line", 1))
    f.lines[i]:SetHeight(1)
  end
  local function row()
    local r = { l = fs(f, 13), v = fs(f, 13) }
    r.v:SetJustifyH("RIGHT")
    r.l:SetWordWrap(false)
    return r
  end
  f.soldHead = fs(f, 12)
  f.soldRows = {}
  for i = 1, MAX_SOLD do f.soldRows[i] = row() end

  -- rules: quality chips
  f.chips = {}
  for i, q in ipairs({ 2, 3, 4 }) do
    local c = CreateFrame("Button", nil, f)
    c:SetSize(56, 20)
    c.fill = ns.MarginUI.pill(c, false, true)   -- arrows, joined (Zach, 12/22/2026)
    if ns.MarginUI.pad then ns.MarginUI.pad(c, 3) end
    c.text = fs(c, 12)
    ns.MarginUI.buttonFont(c.text, 11)
    ns.MarginUI.word(c, c.text)
    c.text:SetText(({ "", "Green", "Blue", "Purple" })[q])
    c:SetScript("OnClick", function() Q.setQuality(q, not Q.qualities()[q]) end)
    ns.MarginUI.press(c, c.text)
    c.q = q
    f.chips[i] = c
  end
  -- rules: Better sold, kept out or disenchanted too
  local function chip(label, w, onClick)
    local c = CreateFrame("Button", nil, f)
    c:SetSize(w, 20)
    c.fill = ns.MarginUI.pill(c, false, true)
    if ns.MarginUI.pad then ns.MarginUI.pad(c, 3) end
    c.text = fs(c, 12)
    ns.MarginUI.buttonFont(c.text, 11)
    ns.MarginUI.word(c, c.text)
    c.text:SetText(label)
    c:SetScript("OnClick", onClick)
    ns.MarginUI.press(c, c.text)
    return c
  end
  f.soldChips = { chip("Keep out", 78, function() Q.setIgnoreSold(false) end),
    chip("Disenchant", 78, function() Q.setIgnoreSold(true) end) }
  f.soldLabel, f.rulesLabel = fs(f, 13), fs(f, 13)
  f.rulesLabel:SetText("Qualities")
  f.soldLabel:SetText("Better sold")
  f.rulesNote = fs(f, 12)
  f.rulesNote:SetText(S.grey .. "Skips equipped items, equipment sets and Never.|r")
  f.sessLine, f.sessMats, f.oddsLine = row(), fs(f, 12), row()
  if ns.MarginGold and ns.MarginGold.scale then f:SetScale(ns.MarginGold.scale()) end
  f:HookScript("OnShow", function() Q.refresh() end)
  f:Hide()
  return f
end

local function placeRow(r, y, l, v)
  r.l:ClearAllPoints() r.v:ClearAllPoints()
  r.v:SetPoint("TOPRIGHT", -PAD, y)
  r.l:SetPoint("TOPLEFT", PAD, y)
  r.l:SetPoint("RIGHT", r.v, "LEFT", -6, 0)
  r.l:SetText(l) r.v:SetText(v)
  r.l:Show() r.v:Show()
end
local function placeLine(i, y)
  local t = more.lines[i]
  t:ClearAllPoints()
  t:SetPoint("TOPLEFT", PAD, y)
  t:SetPoint("TOPRIGHT", -PAD, y)
  t:Show()
  return y - 10
end
-- a row of chips from the labels' column to the right edge, all as wide
local function placeChips(chips, label, y, on)
  local w = more.GetWidth and tonumber((more:GetWidth())) or W
  local each = (w - PAD - CHIP_X + ns.MarginUI.overlap(chips[1]) * (#chips - 1)) / #chips
  label:ClearAllPoints()
  label:SetPoint("LEFT", more, "TOPLEFT", PAD, y - 10)
  for i, c in ipairs(chips) do
    c:ClearAllPoints()
    c:SetWidth(each)
    c:SetHeight(20)
    c:Show()
    if i == 1 then c:SetPoint("TOPLEFT", CHIP_X, y) else ns.MarginUI.after(c, chips[i - 1]) end
    Q.chipLook(c, on(i, c) and true or false)
  end
  return y - 26
end
local function hideRow(r) r.l:Hide() r.v:Hide() end
local function placeText(t, y, w)
  t:ClearAllPoints()
  t:SetPoint("TOPLEFT", PAD, y)
  -- as wide as the panel really is (it takes the window's width, not W), so a long note wraps instead of running
  -- off the right edge (9 Dec: cut off at a large UI scale)
  local pw = more and more.GetWidth and tonumber((more:GetWidth())) or 0
  t:SetWidth(w or ((pw > 2 * PAD + 40) and (pw - 2 * PAD) or (W - 2 * PAD)))
  if t.SetWordWrap then t:SetWordWrap(true) end
  t:Show()
  return y - math.max(14, t:GetStringHeight() or 14) - 4
end

-- "Set a key binding" until there's a key, then "Key: F7" (click either to change it)
local function bindingText()
  local k = Q.key()
  if k then
    local ok, name = pcall(GetBindingText or tostring, k)   -- "Page Down", not PAGEDOWN
    return S.grey .. "Key: |r" .. S.gold .. (ok and type(name) == "string" and name ~= "" and name or k) .. "|r"
  end
  return S.gold .. "Set a key binding|r"
end
-- Opens Margin's Settings at the key row, ready for the key
function Q.openKeySetting() Q.captureKey() end

-- The window (1.7.21): the shared quick window (MarginSellQueue.ui), like Sell your bags: the item up next at the
-- bottom, tinted by quality, right above one gold button that never moves (a secure one: a click or its key casts
-- Disenchant on that item). Under it: your key, Skip, Never. "Rules" in the title bar (or the "better sold"
-- link) opens the details above it: better sold, rules, this session, odds.
Q.front = nil   -- "bag:slot" clicked to go next
local function rowClick(self, button)
  local e = self.entry
  if not e or inCombat() then return end
  local k = e.bag .. ":" .. e.slot .. ":" .. e.id
  if button == "RightButton" then
    if IsShiftKeyDown and IsShiftKeyDown() then
      local d = gdb()
      if d then d.neverSell = type(d.neverSell) == "table" and d.neverSell or {} d.neverSell[e.id] = true end
    else
      Q.skipped[k] = true
    end
  else
    Q.front = k
  end
  Q.refresh()
end
local function rowEnter(self)
  local e = self.entry
  if not (e and GameTooltip) then return end
  self.redrawTip = rowEnter   -- (Shift pressed: with these lines again, MarginUI)
  GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
  if GameTooltip.SetHyperlink and e.link then GameTooltip:SetHyperlink(e.link) end
  GameTooltip:AddLine(" ")
  GameTooltip:AddLine("Disenchants for about " .. coins(e.de), 0.92, 0.91, 0.87)
  GameTooltip:AddLine("Click: disenchant this next", 0.84, 0.70, 0.42)
  GameTooltip:AddLine("Right-click: skip it · Shift+right-click: never", 0.61, 0.64, 0.72)
  GameTooltip:Show()
end
function Q.toggleMore()
  if not win then return end
  more = more or buildMore()
  if more:IsShown() then more:Hide() return end
  more:ClearAllPoints()
  more:SetPoint("BOTTOMLEFT", win, "TOPLEFT", 0, 6)
  more:SetWidth(win:GetWidth() or W)
  more:Show()
  Q.refreshMore()
end

-- The line under the key only says why there's nothing to do; with items it isn't there and the list moves up.
-- Not in combat: the window can't change size then (its button is a secure one).
local function layout(f, message, better)
  if inCombat() then return end
  local sig = tostring(message ~= nil) .. tostring(better)
  if f.laid == sig then return end
  f.laid = sig
  f.info:SetShown(message ~= nil)
  local y = message and -44 or -26
  f.sep:ClearAllPoints()
  f.sep:SetPoint("TOPLEFT", f.button, "BOTTOMLEFT", -8, y)
  f.sep:SetPoint("TOPRIGHT", f.button, "BOTTOMRIGHT", 8, y)
  f.better:SetShown(better)
  f.fixed = f.fixedAll - (message and 0 or 18) + (better and 22 or 0)
end

local function build()
  local UIx = ns.MarginSellQueue and ns.MarginSellQueue.ui
  local f = UIx.build({ name = "MarginToolsDisenchant", title = "DISENCHANT", key = "deQueue", button = "MarginToolsDEButton",
    secure = true, movable = true, close = true, footer = true, strata = "MEDIUM",
    rowClick = rowClick, rowEnter = rowEnter, tick = function() end, refresh = function() Q.refresh() end,
    header = { text = "Rules", onClick = function() Q.toggleMore() end } })
  f:SetWidth(310)
  -- 2.0 (12/22, Zach: "a little crowded"): the count beside the title, Rules by the x, no line that repeats the row
  f.left:ClearAllPoints()
  f.left:SetPoint("LEFT", f.title, "RIGHT", 8, 0)
  f.headerButton:ClearAllPoints()
  f.headerButton:SetPoint("TOPRIGHT", -28, -4)
  f.sep:SetAlpha(0)
  f.better = textButton(f, "", function() Q.toggleMore() end)   -- "2 better sold", under the list
  f.better:SetPoint("BOTTOM", 0, 6)
  f.fixedAll = f.fixed
  UIx.place(f)
  if ns.MarginUI.escapable then ns.MarginUI.escapable(f) end
  f.go = f.button
  -- what this press disenchants: a Disenchant cast from the spellbook on some other item isn't ours to track
  -- (8 Dec triple check: it used to mark the item up next as done)
  f.go:HookScript("PreClick", function()
    local c = queue[1]
    pressed = c and { key = c.bag .. ":" .. c.slot, id = c.id, at = GetTime and GetTime() or 0 } or nil
  end)
  f.go.text:SetPoint("LEFT", 10, 0)
  f.go.text:SetPoint("RIGHT", -10, 0)
  -- under the button: your key (click to set or change it), Skip, Never
  f.keyBtn = CreateFrame("Button", nil, f)
  f.keyBtn:SetHeight(16)
  f.key = fs(f.keyBtn, 12)
  f.key:SetPoint("LEFT")
  f.keyBtn:SetPoint("TOPLEFT", f.footerTop or f.button, "BOTTOMLEFT", 0, -4)
  f.keyBtn:SetScript("OnClick", function() Q.openKeySetting() end)
  if ns.MarginUI.press then ns.MarginUI.press(f.keyBtn, f.key) end
  if ns.MarginUI.pad then ns.MarginUI.pad(f.keyBtn, 3) end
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
  f.never:SetPoint("TOPRIGHT", f.footerTop or f.button, "BOTTOMRIGHT", 0, -3)
  ns.MarginUI.before(f.skip, f.never)
  f.info.onClick = nil
  f:HookScript("OnShow", function() Q.refresh() end)
  f:HookScript("OnHide", function() if more then more:Hide() end end)
  if ns.MarginUI.overHome then ns.MarginUI.overHome(f, "MEDIUM") end
  if f.close then f.close:HookScript("OnClick", function() Q.closedAt = GetTime and GetTime() or 0 end) end
  if ns.MarginGold and ns.MarginGold.scale then f:SetScale(ns.MarginGold.scale()) end
  f:Hide()
  return f
end

local function dropGone(q)
  if not next(gone) then return q end
  local out = {}
  for _, e in ipairs(q) do if not gone[e.bag .. ":" .. e.slot] then out[#out + 1] = e end end
  return out
end
function Q.refresh()
  if not win then return end
  queue, sold = Q.scan()
  queue = dropGone(queue)
  if Q.front then
    for i, e in ipairs(queue) do
      if e.bag .. ":" .. e.slot .. ":" .. e.id == Q.front then table.insert(queue, 1, table.remove(queue, i)) break end
    end
  end
  local UIx = ns.MarginSellQueue.ui
  local setT = UIx.setT
  local total = 0
  for _, e in ipairs(queue) do total = total + e.de end
  local rows = knowsDE() and queue or {}
  local message = not knowsDE() and "This character doesn't know Disenchant (Enchanting)." or #rows == 0 and "Nothing in your bags to disenchant." or nil
  setT(win.info.text, message or "")
  layout(win, message, #sold > 0)
  UIx.drawRows(win, rows, function() return 1 end, function(e) return "~" .. coins(e.de) end)
  -- just the count: the key is under the button ("Current bind - F7"), and both in a 260-wide title bar ran into
  -- DISENCHANT and Rules (12/10/2026)
  setT(win.left, #rows > 0 and (#rows .. " left") or "")
  UIx.progress(win, "Worth so far", Q.session.value, Q.session.value + total)
  local cur = rows[1]
  if win.better.n ~= #sold then
    win.better.n = #sold
    win.better.text:SetText(#sold .. " better sold")
    ns.MarginUI.refit(win.better)
  end
  -- the button: its text changes any time; what it casts on (Q.arm) only out of combat
  local b = win.go
  local ready = cur ~= nil and not inCombat()
  local busy = casting and cur and casting.key == (cur.bag .. ":" .. cur.slot)
  setT(b.text, inCombat() and "Paused in combat" or busy and ("Disenchanting " .. nameOf(cur) .. "...")
    or (cur and ("Disenchant " .. nameOf(cur)) or "Nothing to disenchant"))
  b:look(ready)
  setT(win.key, bindingText())
  win.keyBtn:SetWidth((win.key:GetStringWidth() or 100) + 2)
  win.skip:SetShown(cur ~= nil)
  win.never:SetShown(cur ~= nil)
  Q.arm()
  if more and more:IsShown() then Q.refreshMore() end
end

-- A rules chip (1.9): the picked one brighter, with white text.
function Q.chipLook(c, on)
  ns.MarginUI.paint(c.fill, on and "on" or "normal")
  if on then c.text:SetTextColor(1, 1, 1) else c.text:SetTextColor(ns.MarginUI.rgb("grey")) end
end

-- The details above the window: better sold, rules, this session, odds.
function Q.refreshMore()
  if not more then return end
  local quals, anyway = Q.qualities(), Q.ignoreSold()
  local y = placeChips(more.chips, more.rulesLabel, -30, function(_, c) return quals[c.q] end)
  y = placeChips(more.soldChips, more.soldLabel, y, function(i) return (i == 2) == anyway end)
  y = placeText(more.rulesNote, y - 1) - 4
  -- better sold: only when something is
  for _, r in ipairs(more.soldRows) do hideRow(r) end
  more.lines[2]:Hide()
  more.soldHead:SetShown(#sold > 0)
  if #sold > 0 then
    y = placeLine(1, y)
    more.soldHead:SetText(S.grey .. "Better sold \194\183 " .. #sold .. "|r")
    y = placeText(more.soldHead, y)
    for i = 1, math.min(#sold, MAX_SOLD) do
      local e = sold[i]
      placeRow(more.soldRows[i], y, qualityText(e.quality, nameOf(e)), coins(e.sell) .. S.grey .. " vs |r" .. coins(e.de))
      y = y - 19
    end
    y = placeLine(2, y - 5)
  else
    y = placeLine(1, y)
  end
  -- this session, and what's saved for the site's odds
  local s = Q.session
  placeRow(more.sessLine, y, S.grey .. "This session|r", s.n .. (s.n == 1 and " item" or " items")
    .. ((s.n > 0 and s.value > 0) and (S.grey .. " \194\183 |r|cff6bd978+" .. coins(s.value) .. "|r") or ""))
  y = y - 20
  local mats = {}
  for mid, n in pairs(s.mats) do mats[#mats + 1] = { n = n, name = (getInfo(mid)) or ("Item " .. mid) } end
  table.sort(mats, function(a, b) return a.n > b.n end)
  local list = {}
  for i = 1, math.min(#mats, 5) do list[#list + 1] = mats[i].n .. " " .. mats[i].name end
  more.sessMats:SetShown(#list > 0)
  if #list > 0 then
    more.sessMats:SetText(S.grey .. table.concat(list, " \194\183 ") .. "|r")
    y = placeText(more.sessMats, y) - 2
  end
  placeRow(more.oddsLine, y, S.grey .. "Results saved for the site|r", tostring(Q.logCount()))
  more:SetHeight(-(y - 19) + 7)
end

function Q.open()
  if not gdb() then return end
  win = win or build()
  if not inCombat() then win:Show() end
  Q.refresh()
end
function Q.toggle()
  if win and ns.MarginUI.surface and ns.MarginUI.surface(win) then if more and more:IsShown() then ns.MarginUI.surface(more) end return end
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
for _, e in ipairs({ "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_SUCCEEDED", "UNIT_SPELLCAST_FAILED",
    "UNIT_SPELLCAST_INTERRUPTED", "UNIT_SPELLCAST_STOP" }) do
  if ev.RegisterUnitEvent then pcall(ev.RegisterUnitEvent, ev, e, "player") else pcall(ev.RegisterEvent, ev, e) end
end
ev:SetScript("OnEvent", function(_, event, a1, a2, a3)
  -- Settings > Features (1.9): off does nothing here, but combat is always followed (the key must never be left
  -- armed going into a fight) and the key is disarmed
  if ns.MarginUI.on and not ns.MarginUI.on("de") then
    if event == "PLAYER_REGEN_DISABLED" then Q.disarm() fighting = true
    elseif event == "PLAYER_REGEN_ENABLED" then fighting = false Q.disarm() end
    return
  end
  if event == "PLAYER_LOGIN" then
    -- built now, out of combat, so a key bound to "Disenchant next item" works from the start
    if gdb() and not win then win = build() end
    Q.giveBackEnter()
    return
  end
  if event == "PLAYER_REGEN_ENABLED" then fighting = false end
  if event == "PLAYER_REGEN_ENABLED" or event == "UPDATE_BINDINGS" then
    if win and win:IsShown() then Q.refresh() else Q.arm() end
    return
  end
  if event == "PLAYER_REGEN_DISABLED" then
    -- Combat: the key stops disenchanting until it ends. The button can't be re-pointed in combat, and loot could
    -- land in the slot it points at (a new item, disenchanted without you choosing it). Set just before the lock.
    Q.disarm()
    fighting = true
    if win and win:IsShown() then Q.refresh() end
    return
  end
  if event:find("^UNIT_SPELLCAST") then
    if a1 ~= "player" or a3 ~= DE_SPELL then return end
    local cur = queue and queue[1]
    local t = GetTime and GetTime() or 0
    if event == "UNIT_SPELLCAST_START" then
      -- ours only when the button (or its key) was just pressed on that item
      casting = (pressed and t - pressed.at < 1.5 and cur and pressed.key == cur.bag .. ":" .. cur.slot) and pressed or nil
      pressed = nil
    elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
      if casting then gone[casting.key] = { id = casting.id, at = t } end   -- that one's gone: the button moves on now
      casting = nil
    elseif event ~= "UNIT_SPELLCAST_STOP" or casting then
      if event ~= "UNIT_SPELLCAST_STOP" then casting = nil end
    end
    if win and win:IsShown() then Q.refresh() elseif win then Q.armHidden() end
    return
  end
  if event == "BAG_UPDATE_DELAYED" then
    -- a disenchanted item is let go once its slot no longer holds it (or after 3 s): a bag update from other loot
    -- in between doesn't bring it back for a moment (a press then would land on an item that's already used up)
    local t = GetTime and GetTime() or 0
    for k, g in pairs(gone) do
      local b, sl = k:match("^(-?%d+):(%d+)$")
      local id = b and slotInfo(tonumber(b), tonumber(sl))
      if id ~= g.id or t - g.at > 3 then gone[k] = nil end
    end
  end
  if event == "BAG_UPDATE_DELAYED" and win then
    local fn = win:IsShown() and Q.refresh or Q.armHidden
    if ns.MarginUI.timed then ns.MarginUI.timed("disenchant queue", fn) else fn() end
  end
end)

-- A queue for the key even when the window is closed: the key disenchants the best item in your bags.
function Q.armHidden()
  if win and not win:IsShown() then queue, sold = Q.scan() queue = dropGone(queue) Q.arm() end
end
