-- Margin Tools 2.0: the Raid page's own small windows (Zach's mockup, 12/22/2026).
--  * Add an item: one of your own, kept on that spec's list until you take it off or press Reset.
--  * Copy list: the list as a code for a friend (addons can't copy, so it's shown selected: Ctrl+C).
--  * A friend's list: what's in it and what it costs here, before anything changes.
-- The code: MARGINRAID1;Class/Spec;<item>x<how many>,...;<how many items>. Item ids and numbers only: no names, nothing of yours.

local ns = select(2, ...)   -- Margin Tools' own table: what the files share, so none of it is global
local HB, HR = ns.MarginHub, ns.MarginHubRaid
local IT = ns.MarginItems
local text, coins, S = HB.text, HB.coins, HB.S
local PREFIX, MOST, LONGEST = "MARGINRAID1;", 40, 2000
local W, ROW, ROWS = 440, 26, 6
local function grey(t) return S("grey") .. t .. "|r" end
local function set(f, t) ns.MarginUI.setText(f, t) end

-- ---------------------------------------------------------------- the code
function HR.code(spec)
  local out = {}
  for _, x in ipairs(HR.lines(spec)) do
    if x.on and #out < MOST then out[#out + 1] = x.id .. "x" .. x.n end
  end
  if #out == 0 then return nil end
  return PREFIX .. spec[1] .. "/" .. spec[2] .. ";" .. table.concat(out, ",") .. ";" .. #out
end
function HR.isCode(t) return tostring(t or ""):gsub("%s", ""):upper():find("^" .. PREFIX) ~= nil end
-- { spec, items = { { id, n } } }, or nil and why not.
function HR.read(t)
  t = tostring(t or ""):gsub("%s", "")
  if #t > LONGEST then return nil, "That code is too long to be a raid list." end
  local class, name, body, n = t:sub(#PREFIX + 1):match("^([^;/]+)/([^;/]+);([%dx,]+);(%d+)$")
  if not class then return nil, "Part of that code is missing. Copy the whole code and try again." end
  local r = HR.data()
  if not r then return nil, "The raid lists come with the next price update." end
  local spec
  for _, s in ipairs(r.specs) do
    if s[1]:gsub("%s", ""):lower() == class:lower() and s[2]:gsub("%s", ""):lower() == name:lower() then spec = s end
  end
  if not spec then return nil, "That raid list is for a spec this version of Margin Tools doesn't have." end
  for piece in (body .. ","):gmatch("([^,]*),") do
    if not piece:find("^%d+x%d+$") then return nil, "Part of that code is missing. Copy the whole code and try again." end
  end
  local items, seen = {}, {}
  for id, many in body:gmatch("(%d+)x(%d+)") do
    id, many = tonumber(id), tonumber(many)
    if id > 0 and id < 10000000 and many > 0 and not seen[id] and #items < MOST then
      seen[id] = true
      items[#items + 1] = { id, math.min(999, many) }
    end
  end
  if #items == 0 or #items ~= tonumber(n) then return nil, "Part of that code is missing. Copy the whole code and try again." end
  return { spec = spec, items = items }
end
-- Your list for that spec becomes this one: its items and numbers, everything else left out. HR.undo puts yours back.
function HR.use(l)
  local r, k = HR.data(), HR.key(l.spec)
  if not r then return end
  HR.remember(k)
  HR.saved().c[k] = nil
  local c = HR.changes(k, true)
  local want, orig = {}, {}
  for _, e in ipairs(l.items) do want[e[1]] = e[2] end
  local function claim(o, id) c.sw[o] = id ~= o and id or nil orig[id], want[id] = o, nil end
  for _, e in ipairs(l.spec[4]) do
    if want[e[1]] and r.items[e[1]] then claim(e[1], e[1]) end
  end
  for _, e in ipairs(l.spec[4]) do
    local o, got = e[1], false
    for _, v in pairs(orig) do got = got or v == o end
    for _, id in ipairs(not got and r.subs and r.subs[o] or {}) do
      if not got and want[id] and r.items[id] then claim(o, id) got = true end
    end
    if not got then c.off[o] = true end
  end
  for _, e in ipairs(l.items) do
    if want[e[1]] then c.add[#c.add + 1] = e[1] orig[e[1]] = e[1] end
  end
  local n = {}
  for _, e in ipairs(l.items) do n[orig[e[1]]] = e[2] end
  for _, x in ipairs(HR.lines(l.spec)) do   -- a number that's the same anyway still follows the raid's length
    if n[x.orig] and n[x.orig] ~= x.auto then c.n[x.orig] = n[x.orig] end
  end
  HR.tidy(k)
end

-- ---------------------------------------------------------------- finding an item
local common
local function commonItems()   -- the lists' items, the most used first
  local r = HR.data()
  if not r then return {} end
  if common and common.from == r then return common end
  local uses = {}
  for _, s in ipairs(r.specs) do for _, e in ipairs(s[4]) do uses[e[1]] = (uses[e[1]] or 0) + 1 end end
  common = { from = r }
  for id, it in pairs(r.items) do common[#common + 1] = { id = id, name = it[1], low = it[1]:lower(), uses = uses[id] or 0 } end
  table.sort(common, function(a, b) if a.uses ~= b.uses then return a.uses > b.uses end return a.name < b.name end)
  return common
end
-- The best few for what's typed: raid consumables first, then anything with a price. Nothing typed: the usual ones
-- this spec doesn't have.
function HR.find(q, spec, max)
  q = tostring(q or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
  max = max or ROWS
  local have, out, words = {}, {}, {}
  for _, x in ipairs(HR.lines(spec)) do have[x.id] = x.on and "on" or "off" end
  for _, x in ipairs(HR.lines(spec)) do have[x.orig] = have[x.orig] or "back" end   -- a lower rank is in use instead
  if q == "" then
    for _, e in ipairs(commonItems()) do
      if #out < max and not have[e.id] then out[#out + 1] = { id = e.id } end
    end
    return out
  end
  for w in q:gmatch("%S+") do words[#words + 1] = w end
  local hits, seen = {}, {}
  local function look(list, add)
    for _, e in ipairs(list) do
      if not seen[e.id] then
        local ok, at = true, nil
        for _, w in ipairs(words) do
          local a = e.low:find(w, 1, true)
          if not a then ok = false break end
          at = at or a
        end
        if ok then
          seen[e.id] = true
          hits[#hits + 1] = { id = e.id, name = e.name, score = add + (at == 1 and 0 or 1) }
        end
      end
    end
  end
  look(commonItems(), 0)
  if #q >= 2 and IT.names then look(IT.names(), 2) end
  table.sort(hits, function(a, b)
    if a.score ~= b.score then return a.score < b.score end
    if #a.name ~= #b.name then return #a.name < #b.name end
    return a.name == b.name and a.id < b.id or a.name < b.name
  end)
  for i = 1, math.min(max, #hits) do out[i] = { id = hits[i].id, on = have[hits[i].id] == "on", back = have[hits[i].id] == "back" } end
  return out
end

-- ---------------------------------------------------------------- the windows
local open   -- one at a time
local function window(title, h)
  local parent = MarginToolsHub or UIParent
  local f = CreateFrame("Frame", nil, parent, BackdropTemplateMixin and "BackdropTemplate" or nil)
  f:SetSize(W, h)
  f:SetPoint("CENTER", parent, "CENTER", 80, 0)
  f:SetFrameStrata("FULLSCREEN_DIALOG")
  f:EnableMouse(true)
  if f.SetBackdrop then
    f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
    f:SetBackdropColor(ns.MarginUI.rgb("navy", 1))
    f:SetBackdropBorderColor(ns.MarginUI.rgb("line", 1))
  end
  ns.MarginUI.round(f, 6)
  f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  f.title:SetText(title)
  ns.MarginUI.titleBand(f, f.title, 10, 11)
  ns.MarginUI.close(f, function() f:Hide() end)
  ns.MarginUI.escapable(f)
  f:HookScript("OnHide", function() if open == f then open = nil end end)
  f:Hide()
  return f
end
local function show(f)
  if open and open ~= f then open:Hide() end
  open = f
  f:Show()
  if f.Raise then f:Raise() end
end
local function field(f, y)
  local e = CreateFrame("EditBox", nil, f)
  e:SetSize(W - 24, 26)
  e:SetPoint("TOPLEFT", 12, -y)
  e:SetAutoFocus(false)
  e:SetFontObject(ChatFontNormal or GameFontHighlight)
  if ns.MARGIN_TEXT_FONT then e:SetFont(ns.MARGIN_TEXT_FONT, 12, "") end
  e:SetTextInsets(8, 8, 0, 0)
  e.edge = e:CreateTexture(nil, "BACKGROUND")
  e.edge:SetAllPoints()
  e.hole = e:CreateTexture(nil, "BORDER")
  e.hole:SetPoint("TOPLEFT", 1, -1)
  e.hole:SetPoint("BOTTOMRIGHT", -1, 1)
  ns.MarginUI.onTheme(function()
    e.edge:SetColorTexture(ns.MarginUI.rgb("btnHot", 1))
    e.hole:SetColorTexture(ns.MarginUI.rgb("navy", 1))
  end)
  e:SetScript("OnEscapePressed", function() f:Hide() end)
  return e
end
local function note(f, y, lines)
  local t = text(f, 12, "grey")
  t:SetPoint("TOPLEFT", 13, -y)
  t:SetWidth(W - 26)
  t:SetHeight((lines or 2) * 16)
  t:SetWordWrap(true)
  t:SetJustifyV("TOP")
  return t
end
local function itemRow(f, y, onClick)
  local b = CreateFrame("Button", nil, f)
  b:SetHeight(ROW)
  b:SetPoint("TOPLEFT", 6, -y)
  b:SetPoint("TOPRIGHT", -6, -y)
  b.hot = b:CreateTexture(nil, "BACKGROUND")
  b.hot:SetAllPoints()
  b.hot:Hide()
  ns.MarginUI.onTheme(function() b.hot:SetColorTexture(ns.MarginUI.rgb("btn", 0.7)) end)
  b.icon = b:CreateTexture(nil, "ARTWORK")
  b.icon:SetSize(18, 18)
  b.icon:SetPoint("LEFT", 7, 0)
  b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  b.value = text(b, 12, nil, "RIGHT")
  b.value:SetPoint("RIGHT", -8, 0)
  b.name = text(b, 12)
  b.left = 33
  b.name:SetPoint("LEFT", b.left, 0)
  b.name:SetPoint("RIGHT", -106, 0)
  b.id = false
  if onClick then
    b:SetScript("OnEnter", function(self) self.hot:Show() end)
    b:SetScript("OnLeave", function(self) self.hot:Hide() end)
    b:SetScript("OnClick", function(self) if self.id then ns.MarginUI.click() onClick(self.id) end end)
  end
  return b
end
local function cost(id, n)
  local it = HR.info(id)
  if it[6] == 1 then return grey("can't be traded") end
  local u = HR.unit(id)
  return u and coins(u * n) or grey(HR.whyNoPrice(id, it))
end
local function paint(b, id, value, many, valueW)   -- valueW: the room kept for the value
  local it = HR.info(id)
  b.id = id
  b.icon:SetTexture(IT.iconFor(id, it[1]))
  set(b.value, value)
  local n = (many and (many .. " ") or "") .. it[1]
  valueW = valueW or 106
  if valueW ~= 106 then b.name:SetPoint("RIGHT", -valueW, 0) end
  set(b.name, HB.firstFit(W - 12 - b.left - valueW, n .. (it[3] ~= "" and grey("  " .. it[3]) or ""), n))
  b:Show()
end

HR.kit = { window = window, show = show, itemRow = itemRow, note = note, paint = paint, field = field, text = text, W = W }   -- (MarginRequests.lua)
local adding
function HR.openAdd(spec)
  if not adding then
    local f = window("ADD AN ITEM", 66 + ROWS * ROW + 46)
    f.box = field(f, 32)
    f.box:SetMaxLetters(60)
    f.rows = {}
    f.none = text(f, 12, "grey")
    f.none:SetPoint("TOPLEFT", 13, -72)
    function f.draw()
      local hits = HR.find(f.box:GetText(), f.spec)
      for i, b in ipairs(f.rows) do
        local h = hits[i]
        if h then paint(b, h.id, h.on and grey("on your list") or h.back and grey("switch back") or cost(h.id, 1)) else b.id = false b:Hide() end
      end
      set(f.none, #hits == 0 and "Nothing by that name has a price yet." or "")
    end
    for i = 1, ROWS do
      f.rows[i] = itemRow(f, 64 + (i - 1) * ROW, function(id) HR.addItem(f.spec, id) f.draw() HB.refresh() end)
    end
    f.box:SetScript("OnTextChanged", function() f.draw() end)
    f.box:SetScript("OnEnterPressed", function()
      local b = f.rows[1]
      if b.id and f.box:GetText() ~= "" then HR.addItem(f.spec, b.id) f.box:SetText("") f.draw() HB.refresh() end
    end)
    f.note = note(f, 66 + ROWS * ROW + 6)
    adding = f
  end
  local f = adding
  f.spec = spec
  f.box:SetText("")
  set(f.note, "Click one to add it to " .. spec[2] .. " " .. spec[1] .. ". It stays there until you remove it.")
  f.draw()
  show(f)
  f.box:SetFocus()
  return f
end

local copying
function HR.openCopy(spec)
  local code = HR.code(spec)
  return code and HR.showCopy("COPY YOUR LIST", code,
    "Press Ctrl+C, then send it to a friend. They paste it into the search box in Margin and see your list before using it.") or nil
end
function HR.showCopy(title, code, words)
  if not copying then
    local f = window("COPY YOUR LIST", 106)
    f.box = field(f, 32)
    f.box:SetScript("OnTextChanged", function(self, user)   -- typed over: the code comes back
      if user then self:SetText(f.code) self:HighlightText() end
    end)
    f.box:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)
    f.box:SetScript("OnMouseUp", function(self) self:HighlightText() end)
    f.note = note(f, 66)
    copying = f
  end
  set(copying.title, title)
  set(copying.note, words)
  copying.code = code
  copying.box:SetText(code)
  copying.box:SetCursorPosition(0)
  show(copying)
  copying.box:SetFocus()
  copying.box:HighlightText()
  return copying
end

local SHOWN = 10
local offer
function HR.openOffer(l)
  if HB.open and MarginToolsHub == nil then HB.open("raid") end
  if not offer then
    local f = window("", 200)
    f.sum = text(f, 13, "white")
    f.sum:SetPoint("TOPLEFT", 13, -34)
    f.rows = {}
    for i = 1, SHOWN do f.rows[i] = itemRow(f, 56 + (i - 1) * ROW) end
    f.more = text(f, 12, "grey")
    f.note = note(f, 0)
    f.use = HB.button(f, "Use this list", function()
      HR.use(f.l)
      HR.saved().who[(ns.MarginBags and ns.MarginBags.who and ns.MarginBags.who()) or "?"] = HR.key(f.l.spec)
      f:Hide()
      HB.open("raid")
      HB.refresh(true)
    end, true)
    f.use:SetPoint("BOTTOMLEFT", 12, 12)
    f.buy = HB.button(f, "Add to shopping list", function()
      local r, buy = HR.data(), {}
      for _, e in ipairs(f.l.items) do
        if not (r.items[e[1]] and r.items[e[1]][6] == 1) then buy[#buy + 1] = { e[1], e[2] } end
      end
      if #buy > 0 then ns.MarginShop.addTable({ make = {}, buy = buy }) end
      f:Hide()
      HB.open("list")
    end)
    ns.MarginUI.after(f.buy, f.use)
    offer = f
  end
  local f = offer
  f.l = l
  set(f.title, "A RAID LIST FOR " .. (l.spec[2] .. " " .. l.spec[1]):upper())
  local total, n, none = 0, #l.items, 0
  for _, e in ipairs(l.items) do
    local it = HR.info(e[1])
    local u = it[6] ~= 1 and HR.unit(e[1])
    total = total + (u or 0) * e[2]
    if it[6] ~= 1 and not u then none = none + 1 end
  end
  set(f.sum, n .. (n == 1 and " item" or " items") .. (total > 0 and (", about " .. coins(total)) or "") .. (none > 0 and grey("  " .. none .. " without a price") or ""))
  for i, b in ipairs(f.rows) do
    local e = l.items[i]
    if e then paint(b, e[1], cost(e[1], e[2]), e[2]) else b.id = false b:Hide() end
  end
  local y = 56 + math.min(n, SHOWN) * ROW + 4
  set(f.more, n > SHOWN and ("and " .. (n - SHOWN) .. " more") or "")
  f.more:ClearAllPoints()
  f.more:SetPoint("TOPLEFT", 39, -y)
  if n > SHOWN then y = y + 20 end
  f.note:ClearAllPoints()
  f.note:SetPoint("TOPLEFT", 13, -y - 4)
  set(f.note, "Using it replaces your own changes for this spec. Undo brings them back, until you change something or log out.")
  f.buy:SetShown(ns.MarginUI.on("ah"))
  f:SetHeight(y + 4 + 32 + 12 + 26 + 12)
  show(f)
  return f
end
-- For the paste boxes: a raid code shows its list, anything wrong with it comes back as words.
function HR.paste(t)
  if not HR.isCode(t) then return nil end
  if not ns.MarginUI.on("raid") then return false, "Turn on Raid in Settings to use a raid list." end
  local l, why = HR.read(t)
  if not l then return false, why end
  HB.open("raid")
  HR.openOffer(l)
  return true
end
function HR.hideWindows() if open then open:Hide() end end
function HR.windows() return adding, copying, offer end   -- tests
