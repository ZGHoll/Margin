-- Margin Tools: share a setup (1.9, 12/18/2026). Settings > Share.
-- Two kinds of code. A shopping list is the same MARGIN1;... code the site makes (so a friend's code and the site's
-- work the same way everywhere). Settings are MARGINSET1;<text>: the settings in MarginUI.SETTINGS and nothing else,
-- so a code can never carry gold, character names, the ledger or anything it wasn't meant to. Addons can't copy to
-- the clipboard: the code is shown selected and you press Ctrl+C.
local ns = select(2, ...)   -- Margin Tools' own table: what the files share, so none of it is global
ns.MarginShare = ns.MarginShare or {}
local SH = ns.MarginShare
local UI = ns.MarginUI

local PREFIX = "MARGINSET1;"
local MAX_CODE = 12000   -- characters; a real one is a few hundred
local function gdb() return ns.MarginGold and ns.MarginGold.db and ns.MarginGold.db() end

-- ---------------------------------------------------------------- text <-> letters safe to paste anywhere
local B64 = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
local B64N = {}
for i = 1, #B64 do B64N[B64:sub(i, i)] = i - 1 end
function SH.b64(s)
  local out = {}
  for i = 1, #s, 3 do
    local a, b, c = s:byte(i, i + 2)
    local n = a * 65536 + (b or 0) * 256 + (c or 0)
    local c1, c2, c3, c4 = math.floor(n / 262144) % 64, math.floor(n / 4096) % 64, math.floor(n / 64) % 64, n % 64
    out[#out + 1] = B64:sub(c1 + 1, c1 + 1) .. B64:sub(c2 + 1, c2 + 1) ..
      (b and B64:sub(c3 + 1, c3 + 1) or "=") .. (c and B64:sub(c4 + 1, c4 + 1) or "=")
  end
  return table.concat(out)
end
function SH.unb64(s)
  s = s:gsub("=+$", "")
  if s:find("[^A-Za-z0-9+/]") then return nil end
  local out = {}
  for i = 1, #s, 4 do
    local q = s:sub(i, i + 3)
    if #q == 1 then return nil end
    local n = 0
    for j = 1, 4 do n = n * 64 + (B64N[q:sub(j, j)] or 0) end
    local a, b, c = math.floor(n / 65536) % 256, math.floor(n / 256) % 256, n % 256
    out[#out + 1] = string.char(a) .. (#q > 2 and string.char(b) or "") .. (#q > 3 and string.char(c) or "")
  end
  return table.concat(out)
end
local function checksum(s)
  local a, b = 1, 0
  for i = 1, #s do a = (a + s:byte(i)) % 65521 b = (b + a) % 65521 end
  return string.format("%04x%04x", a, b)
end

-- ---------------------------------------------------------------- a table <-> text
-- T / F, N<number>;, S<length>:<text>, { key value ... }. Keys in order, so the same settings always make the same code.
local function ser(v, out)
  local t = type(v)
  if t == "boolean" then out[#out + 1] = v and "T" or "F"
  elseif t == "number" then out[#out + 1] = "N" .. tostring(v) .. ";"
  elseif t == "string" then out[#out + 1] = "S" .. #v .. ":" .. v
  elseif t == "table" then
    local keys = {}
    for k in pairs(v) do if type(k) == "string" then keys[#keys + 1] = k end end
    table.sort(keys)
    out[#out + 1] = "{"
    for _, k in ipairs(keys) do
      local x = v[k]
      if type(x) == "boolean" or type(x) == "number" or type(x) == "string" or type(x) == "table" then
        ser(k, out) ser(x, out)
      end
    end
    out[#out + 1] = "}"
  end
end
local function parse(s, i, depth)
  local c = s:sub(i, i)
  if c == "T" then return true, i + 1 end
  if c == "F" then return false, i + 1 end
  if c == "N" then
    local num, j = s:match("^(%-?%d+%.?%d*);()", i + 1)
    if not num then return nil end
    return tonumber(num), j
  end
  if c == "S" then
    local len, j = s:match("^(%d+):()", i + 1)
    len = tonumber(len)
    if not len or len > 200 or j + len - 1 > #s then return nil end
    return s:sub(j, j + len - 1), j + len
  end
  if c == "{" then
    if depth >= 3 then return nil end
    local t, n = {}, 0
    i = i + 1
    while s:sub(i, i) ~= "}" do
      local k, v
      k, i = parse(s, i, depth + 1)
      if type(k) ~= "string" or not i then return nil end
      v, i = parse(s, i, depth + 1)
      if v == nil or not i then return nil end
      t[k] = v
      n = n + 1
      if n > 200 or i > #s then return nil end
    end
    return t, i + 1
  end
  return nil
end
function SH.encode(t)
  local out = {}
  ser(t, out)
  local body = table.concat(out)
  return PREFIX .. SH.b64(checksum(body) .. body)
end
-- The table in a code, or nil and why not.
function SH.decode(text)
  text = tostring(text or ""):gsub("%s", "")
  local b = text:match("^" .. PREFIX .. "(.+)$")
  if not b then return nil, "That isn't a Margin settings code." end
  if #text > MAX_CODE then return nil, "That code is too long to be a Margin settings code." end
  local raw = SH.unb64(b)
  if not raw or #raw < 9 then return nil, "Part of that code is missing. Copy the whole code and try again." end
  local sum, body = raw:sub(1, 8), raw:sub(9)
  if checksum(body) ~= sum then return nil, "Part of that code is missing or changed. Copy the whole code and try again." end
  local t, at = parse(body, 1, 0)
  if type(t) ~= "table" or at ~= #body + 1 then return nil, "That code can't be read by this version of Margin Tools." end
  return t
end

-- ---------------------------------------------------------------- settings
-- Only known settings of the right kind get in; a table holds only true/false under short text keys.
-- What each group of switches may hold: a pasted code can't slip anything else in.
local function known(k)
  local ok = {}
  local function put(list, pre) for _, x in ipairs(list or {}) do ok[(pre or "") .. (type(x) == "table" and x[1] or x)] = true end end
  local tileList = ns.MarginHome and ns.MarginHome.TILES
  if k == "sources" then put({ "gather", "skin", "fish", "mobs", "dungeon", "quest" })
  elseif k == "features" then put(UI.FEATURES)
  elseif k == "homeTiles" then put(tileList)
  elseif k == "doing" then put({ "gather", "craft", "trade" })
  elseif k == "doingOff" then
    put(UI.FEATURES, "feat:") put(tileList, "tile:")
    for _, g in pairs(ns.MarginSettings and ns.MarginSettings.DOING or {}) do put(g.rows) end
    put({ "Dungeon tracker" })   -- (one of them until 12/30/2026: MarginSettings.keepOn turns it back on)
  end
  return ok
end
local function clean(t)
  local out = {}
  for k, kind in pairs(UI.SETTINGS) do
    local v = t[k]
    if type(v) == kind then
      if kind == "table" then
        local c, n, ok = {}, 0, known(k)
        for kk, vv in pairs(v) do
          if ok[kk] and type(vv) == "boolean" then c[kk] = vv n = n + 1 end
        end
        if n > 0 then out[k] = c end
      elseif kind == "number" then
        if v == v and v >= 0 and v <= 1000 then out[k] = v end
      else
        out[k] = v
      end
    end
  end
  return out
end
function SH.settingsCode()
  local d = gdb()
  if not d then return nil end
  return SH.encode(clean(UI.takeSettings(d)))
end
local function featureName(key)
  for _, f in ipairs(UI.FEATURES or {}) do if f[1] == key then return f[2] end end
  return key
end
-- What a pasted code is, before anything changes:
--   { kind = "settings", set, changes, off = { names }, on = { names } }
--   { kind = "list", list, n }
-- or nil and why not.
function SH.read(text)
  text = tostring(text or ""):gsub("^%s+", ""):gsub("%s+$", "")
  if text == "" then return nil, "" end
  if text:gsub("%s", ""):lower():find("^margin1;") or text:find("^[^%^]*%^.+;") then   -- (or an Auctionator list)
    local p = ns.MarginShop and ns.MarginShop.parse and ns.MarginShop.parse(text)
    if not p then return nil, "That shopping list code has nothing in it." end
    return { kind = "list", list = p, n = #p.buy }
  end
  if ns.MarginHubRaid and ns.MarginHubRaid.isCode and ns.MarginHubRaid.isCode(text) then
    if not UI.on("raid") then return nil, "Turn on Raid in Settings to use a raid list." end
    local l, no = ns.MarginHubRaid.read(text)
    if not l then return nil, no end
    return { kind = "raid", l = l, text = text, n = #l.items }
  end
  local t, why = SH.decode(text)
  if not t then return nil, why end
  local d = gdb()
  if not d then return nil, "Margin Tools isn't ready yet." end
  local set = clean(t)
  -- herbs, ore, skins and fish counting isn't a switch in Settings: a code never changes it
  if set.sources and type(d.sources) == "table" then
    for _, k in ipairs({ "gather", "skin", "fish" }) do set.sources[k] = d.sources[k] end
  end
  local now, changes, off, on = UI.takeSettings(d), 0, {}, {}
  for k in pairs(UI.SETTINGS) do
    if not UI.sameValue(now[k], set[k]) then changes = changes + 1 end
  end
  for _, f in ipairs(UI.FEATURES or {}) do
    local was = not (now.features and now.features[f[1]] == false)
    local will = not (set.features and set.features[f[1]] == false)
    if was and not will then off[#off + 1] = featureName(f[1]) elseif will and not was then on[#on + 1] = featureName(f[1]) end
  end
  return { kind = "settings", set = set, changes = changes, off = off, on = on }
end
-- One or two plain lines about what a read code would do.
function SH.describe(r)
  if r.kind == "list" then
    return string.format("A shopping list: %d %s.", r.n, r.n == 1 and "item" or "items"), "Added to yours; nothing is removed."
  end
  if r.kind == "raid" then
    return string.format("A raid list for %s %s: %d %s.", r.l.spec[2], r.l.spec[1], r.n, r.n == 1 and "item" or "items"), "You'll see it before anything changes."
  end
  if r.changes == 0 then return "These are the settings you already have.", "" end
  local parts = {}
  if #r.off > 0 then parts[#parts + 1] = "Turns off: " .. table.concat(r.off, ", ") .. "." end
  if #r.on > 0 then parts[#parts + 1] = "Turns on: " .. table.concat(r.on, ", ") .. "." end
  return string.format("Settings: changes %d of yours.", r.changes), table.concat(parts, " ")
end
-- Does it. Settings can be undone until you log out (SH.undo); a list has the shopping list's own Clear.
function SH.apply(r)
  local d = gdb()
  if not (r and d) then return false end
  if r.kind == "list" then
    if not (ns.MarginShop and ns.MarginShop.addTable) then return false end
    return ns.MarginShop.addTable(r.list) ~= nil
  end
  if r.kind == "raid" then return ns.MarginHubRaid.paste(r.text) == true end
  SH.before = UI.takeSettings(d)
  local was = ns.MarginSettings and ns.MarginSettings.featuresNow and ns.MarginSettings.featuresNow()
  UI.putSettings(d, r.set)
  if was then pcall(ns.MarginSettings.featuresAfter, was) end
  if type(d.sources) ~= "table" then d.sources = SH.before.sources end   -- (always there)
  return true
end
function SH.canUndo() return SH.before ~= nil end
function SH.undo()
  local d = gdb()
  if not (d and SH.before) then return false end
  local was = ns.MarginSettings and ns.MarginSettings.featuresNow and ns.MarginSettings.featuresNow()
  UI.putSettings(d, SH.before)
  SH.before = nil
  if was then pcall(ns.MarginSettings.featuresAfter, was) end
  return true
end

-- ---------------------------------------------------------------- shopping list
function SH.listCount()
  local l = ns.MarginShop and ns.MarginShop.list and ns.MarginShop.list()
  return l and #l.buy or 0
end
function SH.listCode()
  local l = ns.MarginShop and ns.MarginShop.list and ns.MarginShop.list()
  if not l then return nil end
  local function join(rows)
    local out = {}
    for _, e in ipairs(rows or {}) do
      if type(e[1]) == "number" and type(e[2]) == "number" and e[2] > 0 then out[#out + 1] = e[1] .. "x" .. e[2] end
    end
    return table.concat(out, ",")
  end
  local make, buy = join(l.make), join(l.buy)
  if buy == "" then return nil end
  return "MARGIN1;" .. (make ~= "" and ("make=" .. make .. ";") or "") .. "buy=" .. buy
end

-- ---------------------------------------------------------------- the page in Settings
-- Built by MarginSettings (page, its width, its padding, its chip maker and font-string maker). Returns the height.
local page
local function box(parent, w)
  local b = CreateFrame("EditBox", nil, parent, BackdropTemplateMixin and "BackdropTemplate" or nil)
  b:SetSize(w, 22)
  b:SetAutoFocus(false)
  b:SetFontObject(ChatFontNormal or GameFontHighlight)
  UI.menuFont(b, 13)   -- the menu font, like the rest of the page (not the chat font)
  b:SetTextInsets(6, 6, 0, 0)
  if b.SetBackdrop then
    b:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
    b:SetBackdropColor(0, 0, 0, 0.35)
    b:SetBackdropBorderColor(UI.rgb("line", 1))
  end
  b:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  return b
end
local function label(parent, fs, text)
  local l = fs(parent, 13)
  UI.sectionLabel(l, 13)
  l:SetText(text)
  return l
end
local function grey(parent, fs, w, lines)
  local t = fs(parent, 12)
  UI.menuFont(t, 12)
  t:SetTextColor(UI.rgb("grey"))
  -- 12/19: one line has no set width and no wrap; a longer one gets its width and its height (see SH.freshText)
  t:SetWordWrap(lines and true or false)
  if lines then
    t:SetWidth(w)
    t:SetHeight(lines * 15)
    if t.SetJustifyV then t:SetJustifyV("TOP") end
  end
  return t
end

function SH.refresh()
  local p = page
  if not p then return end
  local n = SH.listCount()
  if n == 0 and p.kind == "list" then p.kind = "settings" end
  p.listChip.text:SetText(n > 0 and string.format("My shopping list (%d)", n) or "My shopping list (empty)")
  UI.fit(p.listChip, p.listChip.text, 18, 34)
  p.setChip:Show_(p.kind == "settings")
  p.listChip:Show_(p.kind == "list")
  p.listChip:SetAlpha(n > 0 and 1 or 0.5)
  p.code = (p.kind == "list" and SH.listCode() or SH.settingsCode()) or ""
  if p.out:GetText() ~= p.code then p.out:SetText(p.code) end
  p.out:SetCursorPosition(0)
  -- what's in the paste box
  local r, why = SH.read(p.inp:GetText())
  p.readNow = r
  if r then
    local a, b = SH.describe(r)
    p.what:SetText(UI.S.text .. a .. "|r" .. (b ~= "" and ("\n" .. b) or ""))
    p.go.text:SetText(r.kind == "list" and "Add to my list" or r.kind == "raid" and "Look at it" or "Use these settings")
    p.go:SetShown(r.kind ~= "settings" or r.changes > 0)
  else
    p.what:SetText(p.done or (why ~= "" and why) or "Their settings or their shopping list. You'll see what it does before anything changes.")
    p.go:Hide()
  end
  UI.fit(p.go, p.go.text, 18, 34)
  p.undo:SetShown(SH.canUndo())
end
local function selectCode()
  local p = page
  p.out:SetFocus()
  p.out:HighlightText()
  p.hint:SetText("Now press Ctrl+C, then paste it to your friend.")
end

function SH.buildPage(pg, W, PAD, chip, fs)
  local p = { kind = "settings" }
  page = p
  local w = W - 2 * PAD
  local y = -10
  local l1 = label(pg, fs, "SEND YOUR SETUP TO A FRIEND")
  l1:SetPoint("TOPLEFT", PAD, y)
  y = y - 20
  p.setChip = chip(pg, "My settings")
  p.setChip:SetPoint("TOPLEFT", PAD, y)
  p.listChip = chip(pg, "My shopping list")
  ns.MarginUI.after(p.listChip, p.setChip)
  p.setChip:SetScript("OnClick", function() p.kind = "settings" SH.refresh() selectCode() end)
  p.listChip:SetScript("OnClick", function()
    if SH.listCount() == 0 then return end
    p.kind = "list" SH.refresh() selectCode()
  end)
  y = y - 28
  p.out = box(pg, w)
  p.out:SetPoint("TOPLEFT", PAD, y)
  -- the code can be selected and copied, never edited
  p.out:SetScript("OnTextChanged", function(self, user) if user and self:GetText() ~= p.code then self:SetText(p.code or "") self:HighlightText() end end)
  p.out:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)
  p.out:SetScript("OnMouseUp", function() selectCode() end)
  y = y - 28
  p.hint = grey(pg, fs, w)
  p.hint:SetPoint("TOPLEFT", PAD, y)
  p.hint:SetText("Click the code and press Ctrl+C, then send it to them.")
  y = y - 30

  local l2 = label(pg, fs, "PASTE A FRIEND'S CODE HERE")
  l2:SetPoint("TOPLEFT", PAD, y)
  y = y - 20
  p.inp = box(pg, w)
  p.inp:SetPoint("TOPLEFT", PAD, y)
  if p.inp.SetMaxLetters then p.inp:SetMaxLetters(MAX_CODE) end
  p.inp:SetScript("OnTextChanged", function(_, user) if user then p.done = nil end SH.refresh() end)
  p.inp:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
  y = y - 30
  -- the one solid button on this page: it's the click that changes things
  p.go = CreateFrame("Button", nil, pg)
  p.go:SetHeight(20)
  p.go.text = fs(p.go, 12)
  UI.buttonFont(p.go.text, 11)
  p.go.text:SetPoint("CENTER", 0, 0)
  p.go.text:SetText("Use these settings")
  UI.primaryButton(p.go, p.go.text)
  UI.pad(p.go, 2)
  UI.press(p.go, p.go.text)
  p.go:SetPoint("TOPRIGHT", pg, "TOPLEFT", W - PAD, y)
  p.what = grey(pg, fs, w - 130, 4)
  p.what:SetPoint("TOPLEFT", PAD, y + 1)
  p.go:SetScript("OnClick", function()
    local r = p.readNow
    if not (r and SH.apply(r)) then return end
    p.inp:SetText("")
    if r.kind == "raid" then SH.refresh() return end   -- (its own window asks the rest)
    if r.kind == "list" then
      p.done = string.format("Added %d %s to your shopping list.", r.n, r.n == 1 and "item" or "items")
    else
      p.done = "Done. Some of it starts after a reload."
      if UI.reloadPrompt then UI.reloadPrompt("SETTINGS IMPORTED", "Reload your interface to see all of it.") end
    end
    SH.refresh()
    if ns.MarginSettings and ns.MarginSettings.refresh then ns.MarginSettings.refresh() end
    if ns.MarginHome and ns.MarginHome.layout then pcall(ns.MarginHome.layout) end
  end)
  y = y - 58
  p.undo = CreateFrame("Button", nil, pg)
  p.undo:SetSize(130, 14)
  p.undo.text = fs(p.undo, 12)
  UI.buttonFont(p.undo.text, 11)
  p.undo.text:SetTextColor(UI.rgb("gold"))
  p.undo.text:SetPoint("LEFT")
  p.undo.text:SetText("Undo new settings")
  p.undo:SetPoint("TOPLEFT", PAD, y)
  p.undo:SetScript("OnClick", function()
    if not SH.undo() then return end
    p.done = "Your settings are back as they were."
    if UI.reloadPrompt then UI.reloadPrompt("SETTINGS RESTORED", "Reload your interface to see all of it.") end
    SH.refresh()
    if ns.MarginSettings and ns.MarginSettings.refresh then ns.MarginSettings.refresh() end
    if ns.MarginHome and ns.MarginHome.layout then pcall(ns.MarginHome.layout) end
  end)
  y = y - 22
  local note = grey(pg, fs, w, 3)
  p.note = note
  note:SetPoint("TOPLEFT", PAD, y)
  note:SetText("A code only has settings or a shopping list in it, never your gold, characters or ledger. You can undo new settings until you log out.")
  y = y - 44
  pg:HookScript("OnShow", function() SH.refresh() end)
  SH.refresh()
  return -y + 6
end
function SH.page() return page end
-- Its greyed lines, set again once the page is placed and shown (MarginSettings.freshText): else they stay blank.
function SH.freshText()
  local p = page
  if not p then return end
  for _, t in ipairs({ p.hint, p.what, p.note }) do
    local now = t:GetText()
    t:SetText("") t:SetText(now or "")
  end
end
