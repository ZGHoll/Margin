-- Margin Tools: Watching (Zach's pick, 12/29/2026: "Tell me under this price"). A list of items with a price of your own.
-- Every scan checks it, and so do the price file's hourly prices. What's under its price goes on top with a Buy button; at the
-- auction house the Scan bar says so in its own line. Nothing pops up, and Buy only puts it on the Buy tab: every purchase is
-- still its own click. Kept per auction house (gold.watch), the prices are for one.
local ns = select(2, ...)   -- Margin Tools' own table: what the files share, so none of it is global
local HB, IT = ns.MarginHub, ns.MarginItems
ns.MarginWatch = ns.MarginWatch or {}
local W = ns.MarginWatch
local S, coins, text = HB.S, HB.coins, HB.text
local PW, PH, GAP = HB.PW, HB.PH, HB.GAP
local MOST = 50
local GREEN = "|cff6bd978"
ns.MarginUI.onTheme(function(s) GREEN = s.green or GREEN end)
local function grey(t) return S("grey") .. t .. "|r" end
local function gdb() return ns.MarginGold and ns.MarginGold.db and ns.MarginGold.db() end
local function house() local d = gdb() return d and d.house or ns.MarginHouse and ns.MarginHouse.detected end
local function atHouse() return AuctionHouseFrame ~= nil and AuctionHouseFrame:IsShown() == true end

-- ---------------------------------------------------------------- the list
local NONE = {}
function W.list()
  local d, h = gdb(), house()
  local t = d and h and type(d.watch) == "table" and d.watch[h]
  return type(t) == "table" and t or NONE
end
local function entry(id) for i, e in ipairs(W.list()) do if e[1] == id then return e, i end end end
W.entry = entry
function W.changed() W.seen, W.hitsAt = nil, nil if ns.MarginScan and ns.MarginScan.changed then ns.MarginScan.changed() end end
-- Your price: whole silver from a silver up, copper under it (as on Sell).
local function round(c) c = math.floor(c + 0.5) return c >= 100 and c - c % 100 or math.max(1, c) end
function W.now(id) return IT.today(id) or ns.MarginAuction and ns.MarginAuction.normal and (ns.MarginAuction.normal(id)) or nil end
-- Starts 10% under today's price. false: no price to start from, or the list is full.
function W.add(id)
  if entry(id) then return true end
  local d, h, now = gdb(), house(), W.now(id)
  if not (d and h and now) or ns.MarginVersions.is(id) or #W.list() >= MOST then return false end
  d.watch = type(d.watch) == "table" and d.watch or {}
  d.watch[h] = type(d.watch[h]) == "table" and d.watch[h] or {}
  table.insert(d.watch[h], { id, round(now * 0.9) })
  W.changed()
  return true
end
function W.remove(id)
  local _, i = entry(id)
  if i then table.remove(W.list(), i) W.changed() end
end
function W.set(id, c)
  local e = entry(id)
  if e and c and c > 0 then e[2] = round(c) W.changed() end
end
-- What you typed, in copper: "6g 50s", "6.5" (gold), "6 50", "38s". nil when it can't be read.
function W.parse(t)
  t = tostring(t or ""):lower():gsub(",(%d%d%d)%f[%D]", "%1"):gsub(",", ".")   -- ("1,000" is a thousand, "1,5" one and a half)
  local g, s, c = t:match("([%d%.]+)%s*g"), t:match("([%d%.]+)%s*s"), t:match("([%d%.]+)%s*c")
  if not (g or s or c) then
    local n = {}
    for x in t:gmatch("[%d%.]+") do n[#n + 1] = x end
    if #n == 0 or #n > 3 then return nil end
    g, s, c = n[1], n[2], n[3]
  end
  local sum = (tonumber(g or 0) or 0) * 10000 + (tonumber(s or 0) or 0) * 100 + (tonumber(c or 0) or 0)
  return sum > 0 and sum < 1e10 and math.floor(sum + 0.5) or nil
end
local function typedAs(c)   -- a price as you'd type it
  local g, s, k = math.floor(c / 10000), math.floor(c / 100) % 100, c % 100
  local t = {}
  if g > 0 then t[#t + 1] = g .. "g" end
  if s > 0 then t[#t + 1] = s .. "s" end
  if k > 0 then t[#t + 1] = k .. "c" end
  return table.concat(t, " ")
end
-- How many are under their price right now, and which (a word for it). Asked five times a second by the Scan bar.
function W.hits()
  local t = GetTime()
  if W.hitsAt and t - W.hitsAt < 2 then return W.hitN, W.hitKey end
  local n, key = 0, {}
  if ns.MarginUI.on("ah") then
    for _, e in ipairs(W.list()) do
      local now = IT.today(e[1])
      if now and now < e[2] then n = n + 1 key[n] = e[1] end
    end
  end
  table.sort(key)
  W.hitsAt, W.hitN, W.hitKey = t, n, table.concat(key, ",")
  return n, W.hitKey
end
-- The Scan bar's line, until you've looked at the page.
function W.bar()
  local n, key = W.hits()
  if n == 0 or W.seen == key then return nil end
  return n == 1 and "1 you watch is cheap now" or n .. " you watch are cheap now"
end
function W.show() HB.open("watch") end

-- by name: the best three
function W.find(t)
  t = tostring(t or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
  local link = tonumber(t:match("item:(%d+)"))
  if link then return W.now(link) and { link } or {} end
  if #t < 2 then return {} end
  local hits = {}
  for _, e in ipairs(IT.names()) do
    local at = e.low:find(t, 1, true)
    if at then hits[#hits + 1] = { e.id, e.low == t and 0 or at == 1 and 1 or e.low:sub(at - 1, at - 1) == " " and 2 or 3, #e.low, e.low } end
  end
  table.sort(hits, function(a, b)
    if a[2] ~= b[2] then return a[2] < b[2] end
    if a[3] ~= b[3] then return a[3] < b[3] end
    return a[4] < b[4] or a[4] == b[4] and a[1] < b[1]
  end)
  local out = {}
  for _, x in ipairs(hits) do if W.now(x[1]) then out[#out + 1] = x[1] if #out == 2 then break end end end
  return out
end

-- ---------------------------------------------------------------- the page
local ROW, BAR = 34, 112
local ADD_H = 62
local function field(parent, w, h)
  local e = CreateFrame("EditBox", nil, parent)
  e:SetSize(w, h)
  e:SetAutoFocus(false)
  e:SetFontObject(ChatFontNormal or GameFontHighlight)
  if ns.MARGIN_TEXT_FONT then e:SetFont(ns.MARGIN_TEXT_FONT, 13, "") end
  e:SetTextColor(1, 1, 1)
  e:SetTextInsets(8, 8, 0, 0)
  e.edge = e:CreateTexture(nil, "BACKGROUND")
  e.edge:SetAllPoints()
  e.hole = e:CreateTexture(nil, "BORDER")
  e.hole:SetPoint("TOPLEFT", 1, -1)
  e.hole:SetPoint("BOTTOMRIGHT", -1, 1)
  function e.look(key) e.edge:SetColorTexture(ns.MarginUI.rgb(key, 1)) end
  ns.MarginUI.onTheme(function() e.look("btnHot") e.hole:SetColorTexture(ns.MarginUI.rgb("navy", 1)) end)
  return e
end
local function stopEdit(p, keep)
  local x = p.edit
  if not x then return end
  p.edit = false
  if keep then W.set(x.id, W.parse(x.box:GetText())) end
  x.box:ClearFocus()
  x.box:Hide()
  HB.refresh()
end
local function startEdit(p, id)
  if p.edit then stopEdit(p, true) end
  for _, b in ipairs(p.rows) do
    if b.id == id and b:IsShown() then
      p.edit = { id = id, box = b.type }
      b.type:SetText(typedAs(b.e[2]))
      b.type:Show()
      b.type:SetFocus()
      b.type:HighlightText()
      b.price:Hide()
      return true
    end
  end
end
local function buildRow(p, i)
  local b = CreateFrame("Button", nil, p.box)
  b:SetHeight(ROW)
  b:SetPoint("TOPLEFT", 4, -32 - (i - 1) * ROW)
  b:SetPoint("TOPRIGHT", -4, -32 - (i - 1) * ROW)
  b.id = false
  b.hot = b:CreateTexture(nil, "BACKGROUND")
  b.hot:SetAllPoints()
  b.icon = b:CreateTexture(nil, "ARTWORK")
  b.icon:SetSize(22, 22)
  b.icon:SetPoint("LEFT", 8, 0)
  b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  b.name = text(b, 13)
  b.name:SetPoint("LEFT", 39, 0)
  b.name:SetWidth(148)
  b.now = text(b, 13)
  b.now:SetPoint("LEFT", 194, 0)
  -- from the lowest to the highest of the last ten days: gold up to your price, an arrow where it is now
  b.line = b:CreateTexture(nil, "ARTWORK")
  b.line:SetPoint("LEFT", 281, 0)
  b.line:SetSize(BAR, 4)
  b.part = b:CreateTexture(nil, "ARTWORK", nil, 1)
  b.part:SetPoint("LEFT", b.line)
  b.part:SetHeight(4)
  b.tick = b:CreateTexture(nil, "ARTWORK", nil, 2)
  b.tick:SetSize(1, 12)
  b.at = b:CreateTexture(nil, "ARTWORK", nil, 3)
  b.at:SetTexture(ns.MarginUI.MEDIA .. "ButtonTip")
  b.at:SetSize(8, 12)
  b.price = CreateFrame("Button", nil, b)
  b.price:SetSize(78, 21)
  b.price:SetPoint("LEFT", 453, 0)
  b.price.edge = b.price:CreateTexture(nil, "BACKGROUND")
  b.price.edge:SetAllPoints()
  b.price.hole = b.price:CreateTexture(nil, "BORDER")
  b.price.hole:SetPoint("TOPLEFT", 1, -1)
  b.price.hole:SetPoint("BOTTOMRIGHT", -1, 1)
  b.price.t = text(b.price, 13, nil, "CENTER")
  b.price.t:SetPoint("CENTER")
  b.price:SetScript("OnClick", function() if b.id then ns.MarginUI.click() startEdit(p, b.id) end end)
  b.price:SetScript("OnEnter", function(self) self.edge:SetColorTexture(ns.MarginUI.rgb("goldHi", 1)) end)
  b.price:SetScript("OnLeave", function(self) self.edge:SetColorTexture(ns.MarginUI.rgb(b.cheap and "goldDim" or "btnHot", 1)) end)
  b.type = field(b, 78, 21)
  b.type:SetPoint("LEFT", 453, 0)
  b.type:SetMaxLetters(14)
  b.type:Hide()
  b.type:SetScript("OnEditFocusGained", function(self) self.look("goldHi") end)
  b.type:SetScript("OnEditFocusLost", function(self) self.look("btnHot") if p.edit and p.edit.box == self then stopEdit(p, true) end end)
  b.type:SetScript("OnEnterPressed", function() stopEdit(p, true) end)
  b.type:SetScript("OnEscapePressed", function() stopEdit(p) end)
  if ns.MarginController.ignore then ns.MarginController.ignore(b.type) end
  b.buy = ns.MarginAuction.goldButton(b, "Buy", function()
    if not (b.id and atHouse()) then return end
    if ns.MarginShop.missing(b.id) < 1 then   -- one more than you have
      local n = 0
      for _, x in ipairs(ns.MarginShop.list() and ns.MarginShop.list().buy or NONE) do if x[1] == b.id then n = x[2] end end
      ns.MarginShop.addTable({ make = {}, buy = { { b.id, math.max(1, ns.MarginShop.owned(b.id) + 1 - n) } } })
    end
    if ns.MarginBuyQueue and ns.MarginBuyQueue.first then ns.MarginBuyQueue.first(b.id) end
    ns.MarginAuction.pickTab("buy")
    HB.refresh()
  end, nil, true)
  b.buy:SetHeight(20)
  ns.MarginUI.buttonFont(b.buy.text, 11)
  ns.MarginUI.fit(b.buy, b.buy.text, 24, 34)
  b.buy:SetPoint("RIGHT", -10, 0)
  b.togo = text(b, 12, "grey", "RIGHT")
  b.togo:SetPoint("RIGHT", -10, 0)
  b.cheap = false
  b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  b:SetScript("OnClick", function(_, button)
    if not b.id then return end
    if button == "RightButton" then W.remove(b.id) HB.refresh() return end
    ns.MarginUI.click()
    HB.pages.item.tab = "watch"
    HB.open("item", b.id)
  end)
  local function paint(over)
    local r, g, c = ns.MarginUI.rgb(over and "btnHot" or "btn")
    b.hot:SetColorTexture(r, g, c, over and 0.9 or b.cheap and 0.75 or 0)
  end
  b.paint = paint
  b:SetScript("OnEnter", function() paint(true) end)
  b:SetScript("OnLeave", function() paint(false) end)
  return b
end
local function drawRow(b, e)
  local id, want = e[1], e[2]
  local now = W.now(id)
  local h = IT.hist(id)
  b.e, b.id = e, id
  b.cheap = now ~= nil and IT.today(id) ~= nil and now < want
  b.icon:SetTexture(IT.iconFor(id) or "Interface\\Icons\\INV_Misc_QuestionMark")
  ns.MarginUI.setText(b.name, IT.colored(id))
  ns.MarginUI.setText(b.now, now and coins(now) or grey("no price now"))
  if b.cheap then b.now:SetTextColor(ns.MarginUI.rgb("goldHi")) else b.now:SetTextColor(1, 1, 1) end
  local lo, hi = want, want
  for _, v in ipairs(h and h.line or NONE) do if v > 0 then lo, hi = math.min(lo, v), math.max(hi, v) end end
  if now then lo, hi = math.min(lo, now), math.max(hi, now) end
  local on = now ~= nil and hi > lo
  for _, t in ipairs({ b.line, b.part, b.tick, b.at }) do t:SetShown(on) end
  if on then
    local function x(v) return (v - lo) / (hi - lo) * (BAR - 8) + 4 end
    b.line:SetColorTexture(ns.MarginUI.rgb("btnHot", 1))
    b.part:SetColorTexture(ns.MarginUI.rgb("goldDim", 0.7))
    b.part:SetWidth(math.max(1, x(want)))
    b.tick:SetColorTexture(ns.MarginUI.rgb("goldHi", 1))
    b.tick:SetPoint("CENTER", b.line, "LEFT", x(want), 0)
    b.at:SetPoint("CENTER", b.line, "LEFT", x(now), 0)
    if b.cheap then b.at:SetVertexColor(ns.MarginUI.rgb("goldHi")) else b.at:SetVertexColor(1, 1, 1) end
  end
  b.price.edge:SetColorTexture(ns.MarginUI.rgb(b.cheap and "goldDim" or "btnHot", 1))
  b.price.hole:SetColorTexture(ns.MarginUI.rgb("navy", 1))
  ns.MarginUI.setText(b.price.t, coins(want))
  local buy = b.cheap and atHouse()
  b.buy:SetShown(buy)
  b.togo:SetShown(not buy)
  ns.MarginUI.setText(b.togo, b.cheap and S("goldHi") .. "cheap now|r" or now and coins(math.max(1, round(now - want))) .. grey(" to go") or "")
  b.paint(b:IsMouseOver() == true)
  b:Show()
end
local function sorted()
  local out = {}
  for i, e in ipairs(W.list()) do
    local now = IT.today(e[1])
    out[i] = { e, now and now / e[2] or 99, i }
  end
  table.sort(out, function(a, b) if a[2] ~= b[2] then return a[2] < b[2] end return a[3] < b[3] end)   -- the closest to its price first
  return out
end

HB.add("prices", { key = "watch", tab = "market", pick = true, label = "Watching", feature = "ah", build = function(p)
  p.box = HB.panel(p, 0, p.top, PW, PH - p.top - ADD_H - GAP - 24, "Watching")
  p.heads = {}
  for _, c in ipairs({ { 198, "Now" }, { 285, "Last 10 days" }, { 457, "Tell me under" } }) do   -- (what each column is)
    local t = text(p.box, 12, "grey")
    t:SetPoint("TOPLEFT", c[1], -11)
    t:SetText(c[2])
    p.heads[#p.heads + 1] = t
  end
  p.rows, p.first, p.edit, p.want = {}, 1, false, false
  for i = 1, math.floor((p.box.h - 32 - 4) / ROW) do p.rows[i] = buildRow(p, i) end
  p.none = HB.nothing(p, p.top + 24)
  p.box:EnableMouseWheel(true)
  p.box:SetScript("OnMouseWheel", function(_, d)
    local to = math.max(1, math.min(p.first - d, #W.list() - #p.rows + 1))
    if to == p.first or p.edit then return end
    p.first = to
    HB.refresh()
  end)
  p.add = HB.panel(p, 0, PH - ADD_H - 24, PW, ADD_H)
  local t = text(p.add, 13)
  t:SetPoint("TOPLEFT", 13, -10)
  t:SetText("Watch an item")
  local e = field(p.add, 280, 22)
  p.name = e
  e:SetPoint("TOPLEFT", 13, -30)
  e:SetMaxLetters(200)
  e.hint = text(e, 13, "grey")
  e.hint:SetPoint("LEFT", 9, 0)
  e.hint:SetText("Type a name, or shift+click an item")
  p.about = text(p.add, 12, "grey", "RIGHT")
  p.about:SetPoint("RIGHT", -13, 0)
  p.about:SetWidth(250)
  p.about:SetWordWrap(true)
  p.about:SetText("Every scan checks the list, and so do the hourly prices when you log in.")
  p.hits = {}
  for i = 1, 2 do
    local b = CreateFrame("Button", nil, p.add)
    b:SetSize(PW - 280 - 40, 26)
    b:SetPoint("TOPRIGHT", -8, -5 - (i - 1) * 26)
    b.hot = b:CreateTexture(nil, "BACKGROUND")
    b.hot:SetAllPoints()
    b.hot:Hide()
    ns.MarginUI.onTheme(function() b.hot:SetColorTexture(ns.MarginUI.rgb("btnHot", 0.9)) end)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetSize(18, 18)
    b.icon:SetPoint("LEFT", 6, 0)
    b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    b.value = text(b, 13, nil, "RIGHT")
    b.value:SetPoint("RIGHT", -8, 0)
    b.t = text(b, 13)
    b.t:SetPoint("LEFT", 31, 0)
    b.t:SetPoint("RIGHT", -112, 0)
    b.id = false
    b:SetScript("OnEnter", function() b.hot:Show() end)
    b:SetScript("OnLeave", function() b.hot:Hide() end)
    b:SetScript("OnClick", function() if b.id then ns.MarginUI.click() p.take(b.id) end end)
    p.hits[i] = b
  end
  function p.look()
    local t = e:GetText() or ""
    e.hint:SetShown(t == "")
    local found = t ~= "" and W.find(t) or NONE
    for i, b in ipairs(p.hits) do
      local id = found[i]
      b.id = id or false
      b:SetShown(id ~= nil)
      if id then
        b.icon:SetTexture(IT.iconFor(id) or "Interface\\Icons\\INV_Misc_QuestionMark")
        ns.MarginUI.setText(b.t, IT.colored(id))
        ns.MarginUI.setText(b.value, entry(id) and grey("already watching") or coins(W.now(id)))
      end
    end
    p.about:SetShown(#found == 0)
    ns.MarginUI.setText(p.about, #t > 1 and "Nothing by that name has a price here." or "Every scan checks the list, and so do the hourly prices when you log in.")
  end
  function p.take(id)
    if not W.add(id) then return end
    e:SetText("")
    p.look()
    e:ClearFocus()
    p.want = id
    HB.refresh()
  end
  e:SetScript("OnTextChanged", function() p.look() end)
  e:SetScript("OnEditFocusGained", function() e.look("goldHi") end)
  e:SetScript("OnEditFocusLost", function() e.look("btnHot") end)
  e:SetScript("OnEnterPressed", function() if p.hits[1].id then p.take(p.hits[1].id) end end)
  e:SetScript("OnEscapePressed", function() e:SetText("") p.look() e:ClearFocus() end)
  if ns.MarginController.ignore then ns.MarginController.ignore(e) end
  p.foot = text(p, 12, "grey")
  p.foot:SetPoint("BOTTOMLEFT", 3, 3)
  p.foot:SetText("Right-click a line to stop watching it.")
  p:HookScript("OnHide", function() p.edit = false for _, b in ipairs(p.rows) do b.type:Hide() end end)
end, refresh = function(p, id, fresh)
  if fresh then p.first = 1 if id then p.want = id end end
  local list = sorted()
  p.first = math.max(1, math.min(p.first, #list - #p.rows + 1))
  if p.want then   -- one just added: shown, with its price open
    for i, x in ipairs(list) do if x[1][1] == p.want and (i < p.first or i >= p.first + #p.rows) then p.first = math.max(1, math.min(i, #list - #p.rows + 1)) end end
  end
  if p.edit and not entry(p.edit.id) then p.edit.box:Hide() p.edit = false end
  if not p.edit then   -- (nothing moves while you type a price)
    for i, b in ipairs(p.rows) do
      local x = list[p.first + i - 1]
      b.price:Show()
      if x then drawRow(b, x[1]) else b.id = false b:Hide() end
    end
  end
  local n, key = W.hits()
  W.seen = key   -- (you've looked: the Scan bar goes back to its own words)
  p.box:SetShown(#list > 0)
  if #list > 0 then p.none.say() else
    local id = HB.busiest and HB.busiest()
    p.none.say({ title = "Nothing watched yet", line = "Pick an item and the price you'd buy it at. Margin tells you when it's under that.", label = "The most gold changes hands on",
      name = id and IT.colored(id), value = id and coins(IT.today(id) or 0), unit = "right now", buttons = id and { { "Watch it", function() p.take(id) end } } or {} })
  end
  ns.MarginUI.setText(p.box.note, #list > #p.rows and (p.first .. "-" .. math.min(#list, p.first + #p.rows - 1) .. " of " .. #list .. " \194\183 scroll")
    or n > 0 and n .. " cheap now" or "")
  p.foot:SetShown(#list > 0)
  for _, t in ipairs(p.heads) do t:SetShown(#list > 0) end
  if fresh then p.look() end
  if p.want then local w = p.want p.want = false startEdit(p, w) end
end })

-- Shift+click an item anywhere while the name box has the cursor: its link goes in.
if hooksecurefunc and type(HandleModifiedItemClick) == "function" then
  hooksecurefunc("HandleModifiedItemClick", function(link)
    local p = HB.pages.watch.frame
    if not (p and p.name and p:IsVisible() and p.name:HasFocus()) or type(link) ~= "string" then return end
    if issecretvalue and issecretvalue(link) then return end
    local id = tonumber(link:match("item:(%d+)"))
    if id and W.now(id) then p.take(id) end
  end)
end
