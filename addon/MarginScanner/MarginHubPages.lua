-- Margin Tools 2.0: the pages (MarginHub.lua is the window they sit in). Each one reads what the rest of the addon
-- already works out: prices from MarginItems and MarginAuction, sessions from MarginGold, and so on.

local ns = select(2, ...)   -- Margin Tools' own table: what the files share, so none of it is global
local HB = ns.MarginHub
local HOME, IT = ns.MarginHome, ns.MarginItems
local text, coins, S = HB.text, HB.coins, HB.S
local PW, PH, GAP = HB.PW, HB.PH, HB.GAP
local HALF = (PW - GAP) / 2
local WHITE = "|cffffffff"
local QUALITY = { [0] = "|cff9d9d9d", "|cffffffff", "|cff1eff00", "|cff0070dd", "|cffa335ee", "|cffff8000" }
local GREEN, RED = "|cff72d68f", "|cffff7b7b"
local OLD_FILE = "The full list comes with the next price update."

local function gdb() return ns.MarginGold and ns.MarginGold.db and ns.MarginGold.db() end
local function house() local d = gdb() return (d and d.house) or (ns.MarginHouse and ns.MarginHouse.detected) end
local function best() local h = house() return h and ns.MarginPrices and ns.MarginPrices.best and ns.MarginPrices.best[h] or nil end
local function market()
  return ns.MarginGold.houseShort and ns.MarginGold.houseShort() or ""
end
local function grey(t) return S("grey") .. t .. "|r" end
local function icon(id, name) return IT.iconFor(id, name) end
local function itemId(id, name) return IT.idFor(id, name) end
local function each(id) return id and (IT.today(id) or (ns.MarginAuction and ns.MarginAuction.normal and ns.MarginAuction.normal(id))) or nil end
local MINE, DEALS = 4, 5   -- the most rows of the list on top: your crafts, flips that sell every day
local function LIST_H(n) return 30 + n * HB.TALL + 6 end
-- How long a row's soft bar is, next to the biggest one's: the small ones still show.
local function parts(rows, amount)
  local most = 0
  for i in ipairs(rows) do most = math.max(most, amount(i) or 0) end
  for i, r in ipairs(rows) do local v = amount(i) or 0 r.part = most > 0 and v > 0 and (v / most) ^ 0.6 * 0.96 or nil end
  return rows
end
-- Two lists on a page: the top one as tall as it needs, up to `most` rows, and the other one gets the rest.
local function share(p, top, T, under, U, n, most)
  n = math.max(1, math.min(most, n))
  if p.shown == n then return end
  p.shown = n
  top:SetHeight(LIST_H(n))
  T.show(n)
  local tall = PH - p.top - LIST_H(n) - GAP
  under:SetPoint("TOPLEFT", 0, -p.top - LIST_H(n) - GAP)
  under:SetHeight(tall)
  U.show(math.floor((tall - 32 - 6) / HB.TALL))
end
local function plural(n, one, many) return n .. " " .. (n == 1 and one or many) end
local function commas(n)
  local t = tostring(math.floor((n or 0) + 0.5))
  repeat local k t, k = t:gsub("^(%d+)(%d%d%d)", "%1,%2") until k == 0
  return t
end
local function perHour(c) return "~" .. coins(c) .. "/hr" end
local function set(f, t) ns.MarginUI.setText(f, t) end

-- An item's page, from a list: the tab you came from stays lit, so one click goes back to it.
local function openItem(id, from)
  if not id or id <= 0 then return end
  HB.pages.item.tab = from or "market"
  HB.open("item", id)
end
local function bottomButton(p, label, go, main, prev)
  local b = HB.button(p, label, go, main)
  if prev then ns.MarginUI.after(b, prev) else b:SetPoint("BOTTOMLEFT", 0, 0) end
  return b
end
-- A dungeon's loading screen or a zone's map, beside the big number at the top of its page.
local PIC_W, PIC_H = 152, 76
local function picture(p)
  local c = CreateFrame("Frame", nil, p)
  c:SetSize(PIC_W - 10, PIC_H - 10)
  c:SetPoint("TOPRIGHT", -5, -p.top - 5)
  HOME.buildCard(c, PIC_W, PIC_H)
  c.shade:SetAlpha(0)   -- nothing written on it here, so no fade
  c.set = function(file, block)
    HOME.cardArt(c, nil, file, block)
    local on = file ~= nil or block ~= nil
    c:SetShown(on)
    return on
  end
  return c
end
local function headRoom(h, on)   -- the number moves over for the picture
  local x = on and -(PIC_W + 14) or -3
  h.big:SetPoint("TOPRIGHT", x, -h.top + 3)
  h.under:SetPoint("TOPRIGHT", x, -h.top - 28)
  h.room = -x
end
local function head(p) local h = HB.head(p, p.top) h.top = p.top return h end

-- ================================================================ Plan (home)
local CARD_W, CARD_H = (PW - 3 * GAP) / 4, 92
-- The middle of where a route runs, as parts of its zone's map.
local function middle(r)
  if not r then return end
  if ns.MarginSkins and ns.MarginSkins.is(r) then local v = ns.MarginSkins.view(r) return v[1] / 100, v[2] / 100 end
  local x, y, n = 0, 0, 0
  if type(r.pts) == "table" then
    for i = 1, #r.pts - 1, 2 do x, y, n = x + r.pts[i], y + r.pts[i + 1], n + 1 end
  else
    for a, b in tostring(r.pts or ""):gmatch("([%d%.]+),([%d%.]+)") do x, y, n = x + tonumber(a), y + tonumber(b), n + 1 end
  end
  if n > 0 then return x / n / 100, y / n / 100 end
end
-- A zone's map from the game's own files, with what you've explored: W wide on f, its left edge at left. from, tall: only
-- that much of it from the top (from false: the middle). rise: how far above f's top it starts. Returns a function that
-- shows a zone, or nothing for a zone the game has no map of; with a route and a zoom it shows the part the route runs
-- through (12/29/2026: the plain middle was mostly empty paper in Felwood, Darkshore, Winterspring...).
local function zoneArt(f, left, W, from, tall, layer, rise)
  local tiles, used, shown, top, off = {}, 0, false, 0, 0
  local function tile(file, x, y, w, h, sub, u, v)   -- u, v: how much of the file the picture fills
    local x1, x2, y1, y2 = math.max(off, x), math.min(off + W, x + w), math.max(top, y), math.min(top + tall, y + h)
    if x2 <= x1 or y2 <= y1 then return end
    used = used + 1
    local t = tiles[used]
    if not t then t = f:CreateTexture(nil, "BACKGROUND") tiles[used] = t end
    t:SetDrawLayer(layer or "BACKGROUND", sub)
    t:SetTexture(file)
    t:SetTexCoord((x1 - x) / w * u, (x2 - x) / w * u, (y1 - y) / h * v, (y2 - y) / h * v)
    t:ClearAllPoints()
    t:SetPoint("TOPLEFT", left + x1 - off, (rise or 0) - (y1 - top))
    t:SetSize(x2 - x1, y2 - y1)
    t:SetVertexColor(0.72, 0.72, 0.72)
    t:Show()
  end
  return function(map, route, zoom)
    local key = route and route.id or map
    if shown == key then return used > 0 end
    shown, used = key, 0
    pcall(function()
      local L = C_Map.GetMapArtLayers(map)[1]
      local k = W / L.layerWidth * (zoom or 1)
      local wide, high = L.layerWidth * k, L.layerHeight * k
      local fx, fy = middle(route)
      -- the route's middle right of the card's, where nothing is written, but never past the map's edge
      off = fx and math.max(0, math.min(wide - W, fx * wide - W * (layer and 0.7 or 0.5))) or 0
      top = from or math.max(0, math.min(high - tall, (fy or 0.5) * high - tall / 2))
      local cols = math.ceil(L.layerWidth / L.tileWidth)
      for i, file in ipairs(C_Map.GetMapArtLayerTextures(map, 1)) do
        tile(file, (i - 1) % cols * L.tileWidth * k, math.floor((i - 1) / cols) * L.tileHeight * k, L.tileWidth * k, L.tileHeight * k, 0, 1, 1)
      end
      -- the parts you've explored come as their own pictures
      for _, e in ipairs(C_MapExplorationInfo and C_MapExplorationInfo.GetExploredMapTextures(map) or {}) do
        local across, down = math.ceil(e.textureWidth / L.tileWidth), math.ceil(e.textureHeight / L.tileHeight)
        for r = 0, down - 1 do
          for c = 0, across - 1 do
            local w = math.min(L.tileWidth, e.textureWidth - c * L.tileWidth)
            local h = math.min(L.tileHeight, e.textureHeight - r * L.tileHeight)
            local fw, fh = 16, 16   -- (the files are a power of two; the picture fills the top left of one)
            while fw < w do fw = fw * 2 end
            while fh < h do fh = fh * 2 end
            tile(e.fileDataIDs[r * across + c + 1], (e.offsetX + c * L.tileWidth) * k, (e.offsetY + r * L.tileHeight) * k, w * k, h * k, 1, w / fw, h / fh)
          end
        end
      end
    end)
    if used == 0 then shown = false end   -- (not there yet: asked again next time)
    for i = used + 1, #tiles do tiles[i]:Hide() end
    return used > 0
  end
end
-- The answer on top of a page (which dungeon, which route next): its picture fades in from the right, as on the home cards.
local PIC_W = 400
local function answerCard(p, h, go, y)
  local c = CreateFrame("Button", nil, p)
  c:SetSize(PW, h)
  c:SetPoint("TOPLEFT", 0, -(y or p.top))
  c.back = c:CreateTexture(nil, "BACKGROUND")
  c.back:SetAllPoints()
  c.shade = c:CreateTexture(nil, "ARTWORK")
  c.shade:SetSize(PIC_W + 1, h)
  c.shade:SetPoint("TOPRIGHT")
  c.hot = c:CreateTexture(nil, "ARTWORK", nil, 1)
  c.hot:SetAllPoints()
  c.hot:SetColorTexture(1, 1, 1, 0.04)
  c.hot:Hide()
  ns.MarginUI.onTheme(function()
    local r, g, b = ns.MarginUI.rgb("soft")
    c.back:SetColorTexture(r, g, b, 1)
    if c.shade.SetGradient and CreateColor then
      c.shade:SetColorTexture(1, 1, 1, 1)
      c.shade:SetGradient("HORIZONTAL", CreateColor(r, g, b, 1), CreateColor(r, g, b, 0))
    else
      c.shade:SetColorTexture(r, g, b, 0.7)
    end
  end)
  c.ask = text(c, 10, "label")
  ns.MarginUI.sectionLabel(c.ask, 10)
  c.go = false
  c:SetScript("OnEnter", function(self) self.hot:Show() end)
  c:SetScript("OnLeave", function(self) self.hot:Hide() end)
  c:SetScript("OnHide", function(self) self.hot:Hide() end)
  c:SetScript("OnClick", function(self) if self.go then ns.MarginUI.click() HB.open(go, self.go) end end)
  return c
end
local function clicky(b, go)   -- a whole panel you can click
  b:EnableMouse(true)
  b:SetScript("OnMouseUp", go)
  b.hot = b:CreateTexture(nil, "BORDER")
  b.hot:SetAllPoints()
  if not ns.MarginUI.roundTexture(b.hot, 6, 1, 1, 1, 0.03) then b.hot:SetColorTexture(1, 1, 1, 0.03) end
  b.hot:Hide()
  b:HookScript("OnEnter", function() b.hot:Show() end)
  b:HookScript("OnLeave", function() b.hot:Hide() end)
  b:HookScript("OnHide", function() b.hot:Hide() end)
end
local function buildHome(p)
  HOME.buildSearch(p, 0, 0, PW, 34)
  -- the weekly competition, while one runs; Start here, until Got it (never both: Start here first)
  p.comp = HB.panel(p, 0, 44, PW, 36)
  p.comp.t = text(p.comp, 12)
  p.comp.t:SetPoint("LEFT", 13, 0)
  p.comp.x = ns.MarginUI.close(p.comp, function() HOME.closeCompetition() HB.refresh() end)
  p.comp.x:ClearAllPoints()
  p.comp.x:SetPoint("RIGHT", -12, 0)
  p.comp.how = HB.link(p.comp, "How to enter", function() HOME.compRules() end)
  p.comp.how:SetPoint("RIGHT", p.comp.x, "LEFT", -12, 0)
  p.comp.t:SetPoint("RIGHT", p.comp.how, "LEFT", -12, 0)
  p.start = HB.panel(p, 0, 44, PW, 112)
  do
    local s = p.start
    s.h = text(s, 14, "white")
    s.h:SetPoint("TOPLEFT", 13, -12)
    s.h:SetText("Start here: what do you do for gold?")
    s.chips = {}
    for i, c in ipairs({ { "gather", "Gather" }, { "craft", "Craft" }, { "trade", "Trade" } }) do
      local b = HB.pick(s, c[2])
      b.key = c[1]
      if i == 1 then b:SetPoint("TOPLEFT", 12, -38) else ns.MarginUI.after(b, s.chips[i - 1]) end
      b:SetScript("OnClick", function() HOME.startPick(c[1]) HB.refresh() end)
      s.chips[i] = b
    end
    s.t = text(s, 12, "grey")
    s.t:SetPoint("TOPLEFT", 13, -72)
    s.t:SetText("Below: today's best at your market. Hover any item for its usual price, or search one above.")
    s.t2 = text(s, 12, "grey")
    s.t2:SetPoint("TOPLEFT", 13, -89)
    s.t2:SetText("The sidebar has the rest. /margin opens this window any time.")
    s.got = HB.button(s, "Got it", function() HOME.startGot() HB.refresh() end)
    s.got:SetPoint("TOPRIGHT", -12, -12)
  end
  -- today's best: four cards, each opening its own page
  p.cards = {}
  for i, label in ipairs({ "Craft", "Flip", "Dungeon", "Route" }) do
    local c = CreateFrame("Button", nil, p)
    c:SetSize(CARD_W - 10, CARD_H - 10)
    HOME.buildCard(c, CARD_W, CARD_H)
    c.zone = i == 4 and zoneArt(c, -5, CARD_W, false, CARD_H, "BORDER", 5)   -- Route: its zone's map
    c.label = text(c, 11, "grey")
    c.label:SetPoint("TOPLEFT", 5, -4)
    c.label:SetText(label)
    c.name = text(c, 12, "white")
    c.name:SetPoint("TOPLEFT", 5, -21)
    c.name:SetWidth(CARD_W - 20)
    c.value = text(c, 15, "pos")
    c.value:SetPoint("TOPLEFT", 5, -39)
    c.sub = text(c, 11, "grey")
    c.sub:SetPoint("TOPLEFT", 5, -62)
    c.sub:SetWidth(CARD_W - 20)
    c.hot = c:CreateTexture(nil, "ARTWORK", nil, 2)
    c.hot:SetAllPoints(c.card)
    c.hot:SetColorTexture(1, 1, 1, 0.05)
    c.hot:Hide()
    c:SetHitRectInsets(-5, -5, -5, -5)
    c:SetScript("OnEnter", function(self) if self.go then self.hot:Show() set(self.name, self.plain) self.name:SetTextColor(ns.MarginUI.rgb("goldHi")) end if self.item then HB.itemTip(self, self.item) end end)
    c:SetScript("OnLeave", function(self) GameTooltip:Hide() self.hot:Hide() set(self.name, self.shown) self.name:SetTextColor(1, 1, 1) end)
    c:SetScript("OnHide", function(self) self.hot:Hide() end)
    c:SetScript("OnClick", function(self) if self.go then ns.MarginUI.click() self.go() end end)
    p.cards[i] = c
  end
  local function number(key, label, go)
    local b = HB.panel(p, 0, 0, HALF, 92, label)
    b.big = text(b, 24, "white")
    b.big:SetPoint("TOPLEFT", 13, -31)
    b.line = text(b, 12)
    b.line:SetPoint("TOPLEFT", 13, -66)
    b.line:SetPoint("RIGHT", -10, 0)
    b:SetScript("OnEnter", function() end)
    b:SetScript("OnLeave", function() end)
    clicky(b, go)
    p[key] = b
  end
  number("gold", "Gold per hour", function() HB.go("gold") end)
  number("auctions", "Your auctions", function() HB.go("auctions") end)
  p.auctions:HookScript("OnEnter", function(self) pcall(HOME.onWayTooltip, self, function(c) return coins(c) end) end)
  p.auctions:HookScript("OnLeave", function() GameTooltip:Hide() end)
  p.moves = HB.panel(p, 0, 0, HALF, 121, "Moving today")
  p.moves.L = HB.rows(p.moves, { n = 3, valueW = 46, midW = 84, empty = "Nothing moved more than it usually does since yesterday." })
  p.runs = HB.panel(p, 0, 0, HALF, 121, "Dungeon runs")
  p.runs.L = HB.rows(p.runs, { n = 3, valueW = 62, midW = 52, whole = true, empty = "Walk into any dungeon: Margin times the run and counts every coin and drop." })
  p.route = HB.panel(p, 0, 0, PW, 42)
  do
    local r = p.route
    r.label = text(r, 10, "label")
    ns.MarginUI.sectionLabel(r.label, 10)
    r.label:SetPoint("LEFT", 13, 0)
    r.label:SetText("FARM ROUTES")
    r.start = HB.button(r, "Start", function() end, true)   -- (the page's one gold button)
    r.start:SetPoint("RIGHT", -10, 0)
    r.all = HB.button(r, "All routes", function() HB.go("routes") end)
    ns.MarginUI.before(r.all, r.start)
    r.t = text(r, 12)
    r.t:SetPoint("LEFT", r.label, "RIGHT", 14, 0)
    r.t:SetPoint("RIGHT", r.all, "LEFT", -10, 0)
  end
  if HB.buildNext then p.next = HB.buildNext(p) end
  -- gold per hour and Moving today on one line each, where Next up leaves no room for the panels
  local function line(key, label, go)
    local b = HB.panel(p, 0, 0, HALF, 56, label)
    b.t = text(b, 12)
    b.t:SetPoint("BOTTOMLEFT", 13, 11)
    b.t:SetPoint("RIGHT", -13, 0)
    clicky(b, go)
    p[key] = b
  end
  line("goldLine", "Gold per hour", function() HB.go("gold") end)
  line("movesLine", "Moving today", function() HB.go("moves") end)
  -- the bottom row: cooldowns beside the shopping list, or this zone's route where one of them has nothing
  p.cds = HB.panel(p, 0, 0, HALF, 64, "Cooldowns")
  p.cds.cells = {}
  for i = 1, 6 do
    local c = { icon = p.cds:CreateTexture(nil, "ARTWORK"), name = text(p.cds, 12, "white"), state = text(p.cds, 12) }
    c.icon:SetSize(18, 18)
    c.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    c.name:SetPoint("LEFT", c.icon, "RIGHT", 6, 0)
    c.state:SetPoint("LEFT", c.name, "RIGHT", 5, 0)
    p.cds.cells[i] = c
  end
  p.cds:SetScript("OnEnter", function(self)   -- every one of them, and on which character
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText("Cooldowns", 1, 1, 1)
    for _, c in ipairs(ns.MarginCooldowns.list()) do
      GameTooltip:AddDoubleLine(c.name .. grey(" \194\183 " .. (c.me and "this character" or c.char)), c.ready and (GREEN .. "Ready|r") or grey(ns.MarginCooldowns.left(c.readyAt - time())), 1, 1, 1, 1, 1, 1)
    end
    GameTooltip:Show()
  end)
  p.cds:SetScript("OnLeave", function() GameTooltip:Hide() end)
  clicky(p.cds, function() HB.go("yours") end)
  local function small(key, label, word, go)
    local b = HB.panel(p, 0, 0, HALF, 64, label)
    b.go = HB.link(b, word, go)
    b.t = text(b, 12)
    b.t:SetPoint("RIGHT", b.go, "LEFT", -10, 0)
    p[key] = b
  end
  small("shop", "Shopping list", "Open", function() HB.go("list") end)
  small("near", "Farm route", "Start", function() end)
end
-- On a card a name sits over its picture: the game's blue and purple are too dark there, so a lighter blue and purple.
local ON_ART = { [3] = "|cff5aa9ff", [4] = "|cffc98bff" }
local function fillCard(c, name, value, sub, go, ic, file, route, q, item)
  c.item = item or false
  HOME.cardArt(c, ic, file)
  if c.zone then c.zone(route and route.map, route, 2) c.shade:SetShown(route ~= nil) end
  c.plain, c.shown, c.go = name or "-", name and ((ON_ART[q or 1] or QUALITY[q or 1] or WHITE) .. name .. "|r") or grey("-"), go
  if ns.MARGIN_TEXT_FONT then   -- a long name in a smaller size, so all of it shows
    local size = 12
    while size > 10 and HB.wide(c.plain, size) > CARD_W - 20 do size = size - 1 end
    c.name:SetFont(ns.MARGIN_TEXT_FONT, size, "")
  end
  if not c.hot:IsShown() then set(c.name, c.shown) end
  set(c.value, value)
  set(c.sub, sub)
end
local function routeById(id) for _, r in ipairs(ns.MarginRoutes or {}) do if r.id == id then return r end end end
local function routeName(r) return r.zone .. " " .. ns.MarginRoute.wordOf(r) end
HB.routeName = routeName
-- One of an item at the vendor who always has it, else at your auction house (second: the vendor's price, if it's that one).
local function priceOf(id)
  local sold = ns.MarginVendor and ns.MarginVendor.from(id)
  return sold or ns.MarginAuction.normal and ns.MarginAuction.normal(id), sold
end

-- ---- the bottom row
-- One per kind, the same one on two characters counted together; as many as there's room for.
local function cooldownPanel(b, w)
  local groups, by = {}, {}
  local others = {}
  for _, c in ipairs(ns.MarginCooldowns.list()) do
    local id = (c.acct or 0) .. "|" .. c.key   -- another account's never counted in with this one's (Zach, 12/25/2026)
    local g = by[id]
    if not g then g = { c = c, ready = 0 } by[id] = g table.insert(c.acct and others or groups, g) end
    if c.ready then g.ready = g.ready + 1 end
  end
  for _, g in ipairs(others) do groups[#groups + 1] = g end
  b.min = math.floor(time() / 60)
  local x, shown = 13, 0
  for i, c in ipairs(b.cells) do
    local g = shown == i - 1 and groups[i]
    local name = g and (ns.MarginCooldowns.short(g.c) .. (g.c.acct and grey(" \194\183 " .. g.c.acctName) or ""))
    local state = g and (g.ready > 1 and g.ready .. " ready" or g.ready == 1 and "Ready" or ns.MarginCooldowns.left(g.c.readyAt - time()))
    local need = g and 18 + 6 + HB.wide(name) + 5 + HB.wide(state)
    local more = #groups > i and HB.wide("+" .. (#groups - i)) + 14 or 0
    local on = g and (i == 1 or x + need + more <= w - 13) and true or false
    c.icon:SetShown(on) c.name:SetShown(on) c.state:SetShown(on)
    if on then
      shown = i
      c.icon:SetTexture(ns.MarginCooldowns.icon(g.c))
      c.icon:ClearAllPoints()
      c.icon:SetPoint("LEFT", b, "BOTTOMLEFT", x, b.mid)
      set(c.name, name)
      set(c.state, g.ready > 0 and (GREEN .. state .. "|r") or grey(state))
      x = x + need + 16
    end
  end
  set(b.note, #groups > shown and ("+" .. (#groups - shown) .. " more") or "")
end
local function listPanel(b, w)
  local n, cost = 0, 0
  for _, e in ipairs(ns.MarginShop.list().buy) do
    local short = e[2] - ns.MarginShop.owned(e[1])
    if short > 0 then n, cost = n + 1, cost + (priceOf(e[1]) or 0) * short end
  end
  if n == 0 then set(b.t, GREEN .. "Everything's bought|r") return end
  local first = n .. " to buy"
  set(b.t, HB.firstFit(w - 26 - b.go:GetWidth() - 10, first .. grey(" \194\183 about ") .. (cost > 0 and coins(cost) or grey("no price yet")), first))
end

local function goldPanel(b)
  local s = ns.MarginGold.summary()
  local week = ns.MarginLedger and ns.MarginLedger.homeLine and ns.MarginLedger.homeLine()
  if s then
    b.line:SetPoint("TOPLEFT", 13, -66)
    set(b.big, coins(s.rate))
    set(b.note, (s.zone or "?") .. " \194\183 " .. ns.MarginGold.clock(s.secs) .. (s.live and "" or " \194\183 last"))
    local earned = "Earned " .. coins(s.total)
    local nodes = s.nodes > 0 and (" \194\183 " .. plural(s.nodes, "node", "nodes")) or ""
    week = week and (grey(" \194\183 ") .. week) or ""
    set(b.line, HB.firstFit(HALF - 23, earned .. nodes .. week, earned .. week, earned))
  else
    set(b.big, "")
    set(b.note, "")
    b.line:SetPoint("TOPLEFT", 13, -36)   -- (no number: the line takes its place)
    set(b.line, week or "Starts by itself when you gather, skin or fish.")
  end
end
local function auctionPanel(b)
  local s = ns.MarginUndercut and ns.MarginUndercut.snapshot and ns.MarginUndercut.snapshot()
  local gold, n, unknown = 0, 0, 0
  if ns.MarginMail and ns.MarginMail.onWay then gold, n, unknown = ns.MarginMail.onWay() end
  local bits = {}
  if (n or 0) > 0 then
    set(b.big, gold > 0 and (GREEN .. "+" .. coins(gold) .. "|r") or plural(n, "sale", "sales"))
    bits[1] = grey("on the way" .. (gold > 0 and (unknown or 0) > 0 and " so far" or ""))   -- (hover: each sale)
  elseif s and (s.mail or 0) > 0 then
    set(b.big, GREEN .. "+" .. coins(s.mail) .. "|r")
    bits[1] = grey("waiting in the mail")
  elseif s and s.at then set(b.big, plural(s.listed or 0, "listed", "listed"))
  else set(b.big, "") end
  if s and s.at then
    if #bits > 0 then bits[#bits + 1] = (s.listed or 0) .. " listed" end
    if (s.under or 0) > 0 then bits[#bits + 1] = RED .. s.under .. " undercut|r"
    elseif (s.listed or 0) > 0 and (s.checked or 0) >= (s.items or 0) then bits[#bits + 1] = GREEN .. "none undercut|r" end
    set(b.note, "checked " .. HOME.agoFull(s.at))
  else
    set(b.note, "")
    if #bits == 0 then bits[1] = grey("Shows after your next visit to the auction house.") end
  end
  b.line:SetPoint("TOPLEFT", 13, (b.big:GetText() or "") == "" and -36 or -66)
  set(b.line, table.concat(bits, grey(" \194\183 ")))
end
local function moveRows(from)
  local by, order = IT.moves()
  local out = {}
  for _, id in ipairs(order) do
    local m = by[id]
    out[#out + 1] = { icon = icon(id), item = itemId(id), name = IT.colored(id), mid = coins(m[2]), value = WHITE .. IT.pct(m[1], m[2]) .. "|r",
      go = function() openItem(id, from) end }
  end
  return out
end
-- On Plan, where the full name doesn't fit (Zach, 12/29/2026): "SM: Cathedral".
local function shortDungeon(name) return (tostring(name):gsub("^Scarlet Monastery: ", "SM: ")) end
local function runRows(only, long)
  local d, out = gdb(), {}
  local runs = d and d.runs or {}
  if d and d.run and not only then
    local cur = d.run
    out[1] = { name = GREEN .. "Now: " .. ns.MarginGold.runName(cur) .. "|r", value = ns.MarginGold.clock((cur.secs or 0) + (cur.inAt and (time() - cur.inAt) or 0)) }
  end
  for i = #runs, 1, -1 do
    local r = runs[i]
    if not only or (r.w or r.i) == only then
      local v, secs = r.value or 0, r.clear or r.secs or 0
      local rate = ns.MarginGold.coinsRound((r.cv or v) * 3600 / math.max(secs, 60))
      out[#out + 1] = { name = only and ns.MarginGold.clock(secs) or long and ns.MarginGold.runName(r) or shortDungeon(ns.MarginGold.runName(r)),
        sub = only and ((r.clear and "" or r.re and "started over " or "not cleared ") .. (r.start and ns.MarginUI.dateText(r.start) or ""))
          or (ns.MarginGold.clock(secs) .. (long and ((r.clear and " \194\183 full clear" or "") .. (r.start and (" \194\183 " .. ns.MarginUI.dateText(r.start)) or "")) or "")),
        mid = ns.MarginGold.coinsRound(v), value = grey(rate .. "/hr"), go = not only and function() HB.open("dungeon", r.w or r.i) end or nil }
    end
  end
  return out
end

local function refreshHome(p, _, fresh)
  local y = 44
  local starting, comp = HOME.startShown(), HOME.competition()
  p.start:SetShown(starting)
  p.comp:SetShown(comp ~= nil and not starting)
  if starting then
    for _, b in ipairs(p.start.chips) do
      b.pick(HOME.startPicked(b.key))
    end
    y = y + 112 + GAP
  elseif comp then
    set(p.comp.t, "Fastest full party in " .. comp.dungeon .. " wins " .. S("goldHi") .. comp.prize .. "|r" .. grey(" \194\183 " .. HOME.compEnds(comp)))
    y = y + 36 + GAP
  end
  -- today's best
  local b, c = best(), p.cards
  for i, x in ipairs(c) do
    x:ClearAllPoints()
    x:SetPoint("TOPLEFT", (i - 1) * (CARD_W + GAP) + 5, -y - 5)
  end
  y = y + CARD_H + GAP
  if not b then
    local none = house() and "Not in this price file" or "Pick your auction house"
    fillCard(c[1], none, nil, house() and "Update Margin Tools" or "to see today's best", not house() and function() HB.go("house") end or nil)
    for i = 2, 4 do fillCard(c[i]) end
  else
    local k = b.craft
    if k then fillCard(c[1], k[1], "+" .. coins(k[2]) .. " each", k[3] .. (k[4] > 0 and (" " .. k[4]) or ""), function() HB.open("craft", k[1]) end, icon(k[6], k[1]), nil, nil, k[5], itemId(k[6], k[1]))
    else fillCard(c[1], nil, nil, "no good craft right now") end
    local f, daily, less = b.flip, HB.liveFlips()
    local key = f and f[1]
    if daily then   -- (your scan has the last word, also when nothing is left)
      local x = daily[1] or less[1]
      f = x and HB.asFlip(x)
      key = x and (x.file and f[1] or f[5])   -- (the file's own by name: two versions of the same gloves are two flips)
    end
    if f then fillCard(c[2], f[1], "+" .. coins(f[2]), (f[9] or 1) > 1 and HB.firstFit(CARD_W - 20, "for " .. f[9] .. " \194\183 " .. f[3] .. "% below normal", "for " .. f[9] .. " \194\183 " .. f[3] .. "% below") or f[3] .. "% below normal", function() HB.open("flip", key) end, icon(f[5], f[1]), nil, nil, f[4], itemId(f[5], f[1]))
    else fillCard(c[2], nil, nil, "no good flip right now") end
    local d = b.dungeon
    if d and ns.MarginUI.on("dungeons") then fillCard(c[3], shortDungeon(d[1]), perHour(d[2]), d[3] .. " players" .. (d[4] ~= "" and (" \194\183 " .. d[4]) or ""), function() HB.open("dungeon", d[1]) end, nil, IT.art(d[1]))
    else fillCard(c[3]) end
    local r = b.route
    local route = r and routeById(r[1])
    if r and ns.MarginUI.on("gather") then fillCard(c[4], r[2] .. (r[3] == "Mining" and " ore" or " herbs"), perHour(r[4]), r[5] > 0 and ("skill " .. r[5] .. "+") or r[3],
      route and function() HB.open("route", route.id) end or nil, nil, nil, route)
    else fillCard(c[4]) end
  end
  -- what brings gold right now (MarginHubNext.lua): its lines, with room kept for a row under it
  local nextTall = 0
  if p.next then
    p.next:Hide()
    if not starting and HOME.nextOn() then nextTall = HB.drawNext(p.next, y, PH - y - 56 - GAP, fresh) end
    if nextTall > 0 then y = y + nextTall + GAP end
  end
  -- the panels you've picked (Settings > Look), two to a row; Start here takes the first row's place
  local list = {}
  local function want(panel, on) panel:SetShown(false) if on then list[#list + 1] = panel end end
  want(p.gold, HOME.tileOn("gold"))
  want(p.auctions, HOME.tileOn("auctions") and (nextTall == 0 or PH - y >= 92 + GAP + 64))   -- (Next up has its news)
  want(p.moves, HOME.movesOn())
  want(p.runs, HOME.tileOn("runs"))
  local routes = HOME.tileOn("routes")
  local run, here = ns.MarginRoute.running(), ns.MarginRoute.routesHere()[1]
  -- the bottom row: cooldowns and the shopping list, each only when there is one; with just one of them, this zone's
  -- route beside it. Neither: the routes have the whole width.
  local row = {}
  if HOME.rowOn() then
    if ns.MarginUI.on("cds") and ns.MarginCooldowns.list()[1] then row[1] = p.cds end
    if ns.MarginUI.on("ah") and ns.MarginShop.list() then row[#row + 1] = p.shop end
    if #row == 1 and routes and (run or here) then row[2] = p.near end
  end
  p.goldLine:Hide() p.movesLine:Hide()
  if not row[1] and nextTall > 0 and PH - y < 92 then
    if HOME.tileOn("gold") then row[1] = p.goldLine end
    if HOME.movesOn() then row[#row + 1] = p.movesLine end
  end
  if row[1] then routes = false end
  local room = PH - (row[1] and 54 + GAP or routes and 52 or 0)
  local n = 1
  while list[n] do
    local a, z = list[n], list[n + 1]
    local function tall(x) return x and rawget(x, "L") and 121 or 92 end
    local h = math.max(tall(a), tall(z))
    if y + h > room then h = (room - y >= 92) and 92 or 0 end   -- (a tight screenful: one row of a list fewer)
    if h == 0 then break end
    for i, x in ipairs({ a, z }) do
      x:ClearAllPoints()
      x:SetPoint("TOPLEFT", (i - 1) * (HALF + GAP), -y)
      x:SetHeight(h)
      x:Show()
      if rawget(x, "L") then x.L.show(h >= 121 and 3 or 2) end
    end
    y = y + h + GAP
    n = n + 2
  end
  if p.gold:IsShown() then goldPanel(p.gold) end
  if p.auctions:IsShown() then auctionPanel(p.auctions) end
  if p.moves:IsShown() then set(p.moves.note, "since yesterday") p.moves.L.set(moveRows("moves"), not fresh) end
  if p.runs:IsShown() then
    local rows = runRows()
    set(p.runs.note, #rows > 0 and ("last " .. math.min(#rows, 3)) or "")
    p.runs.L.set(rows, not fresh)
  end
  p.cds:Hide() p.shop:Hide() p.near:Hide()
  local tall, w = math.min(64, PH - y), row[2] and HALF or PW
  for i, b in ipairs(tall >= 54 and row or {}) do
    b:ClearAllPoints()
    b:SetPoint("TOPLEFT", (i - 1) * (HALF + GAP), -y)
    b:SetWidth(w)
    b:SetHeight(tall)
    b.mid = tall >= 60 and 23 or 18   -- the line's middle, from the bottom
    if rawget(b, "go") then
      b.go:ClearAllPoints()
      b.go:SetPoint("RIGHT", b, "BOTTOMRIGHT", -12, b.mid)
      b.t:SetPoint("LEFT", b, "BOTTOMLEFT", 13, b.mid)
    end
    b:Show()
  end
  if p.goldLine:IsShown() then
    local s = ns.MarginGold.summary()
    set(p.goldLine.note, s and (s.live and "" or "last") or "")
    set(p.goldLine.t, s and coins(s.rate) .. grey("/hr \194\183 " .. (s.zone or "?") .. " \194\183 " .. ns.MarginGold.clock(s.secs)) or grey("Starts by itself when you gather."))
  end
  if p.movesLine:IsShown() then
    local by, order = IT.moves()
    local bits = {}
    for i = 1, 3 do
      local m = order[i] and by[order[i]]
      if m then
        bits[i] = (IT.name(order[i])) .. " " .. IT.pct(m[1], m[2])
        if i > 1 and HB.wide(table.concat(bits, " \194\183 ")) > w - 26 then bits[i] = nil break end
      end
    end
    set(p.movesLine.t, #bits > 0 and table.concat(bits, grey(" \194\183 ")) or grey("Nothing much since yesterday."))
  end
  if p.cds:IsShown() then cooldownPanel(p.cds, w) end
  if p.shop:IsShown() then listPanel(p.shop, w) end
  if p.near:IsShown() then
    local b, x = p.near, run or here.route
    set(b.t, run and (GREEN .. routeName(x) .. "|r") or routeName(x) .. grey(" \194\183 " .. math.floor((x.mins or 0) + 0.5) .. " min"))
    b.go:SetLabel(run and "Stop" or "Start")
    b.go:SetScript("OnClick", function() ns.MarginUI.click() if run then ns.MarginRoute.stop() else ns.MarginRoute.start(x) end HB.refresh() end)
  end
  p.route:SetShown(routes)
  if routes then
    local r = p.route
    r:ClearAllPoints()
    r:SetPoint("TOPLEFT", 0, -y)
    if run then
      set(r.t, GREEN .. "Running: " .. routeName(run) .. "|r")
      r.start:SetLabel("Stop")
      r.start:SetScript("OnClick", function() ns.MarginUI.click() ns.MarginRoute.stop() HB.refresh() end)
      r.start:Show()
    elseif here then
      local x = here.route
      set(r.t, routeName(x) .. grey(" \194\183 " .. math.floor((x.mins or 0) + 0.5) .. " min") .. ((here.est or 0) > 0 and (grey(" \194\183 ") .. perHour(here.est)) or ""))
      r.start:SetLabel("Start")
      r.start:SetScript("OnClick", function() ns.MarginUI.click() ns.MarginRoute.start(x) HB.refresh() end)
      r.start:Show()
    else
      set(r.t, grey("No route for this zone yet."))
      r.start:Hide()
    end
  end
end
HB.add("plan", { key = "home", label = "Home", build = buildHome, refresh = refreshHome,
  tick = function(p)
    if p.gold:IsShown() then goldPanel(p.gold) end
    if p.cds:IsShown() and p.cds.min ~= math.floor(time() / 60) then cooldownPanel(p.cds, p.cds:GetWidth()) end
  end })

-- ---- picking your auction house
HB.add("plan", { key = "house", hidden = true, build = function(p)
  p.h = head(p)
  p.box = HB.panel(p, 0, p.top + 58, PW, 180, "Auction houses")
  p.L = HB.rows(p.box, { n = 5, valueW = 120, empty = "This copy has no auction prices yet. Update Margin Tools to get them." })
  p.hint = text(p, 12, "grey")
  p.hint:SetPoint("TOPLEFT", 3, -p.top - 252)
  p.keep = bottomButton(p, "Keep current", function() HB.go("home") end)
end, refresh = function(p)
  local d = gdb()
  local mine = ns.MarginHouse and ns.MarginHouse.houseForMe and ns.MarginHouse.houseForMe()
  local faction = UnitFactionGroup and UnitFactionGroup("player")
  p.h.set("Your auction house", "Margin prices everything at the one you pick.", "", faction or "")
  local rows = {}
  local rank = { ["PvP"] = 1, ["Normal"] = 2, ["RP"] = 3, ["RP PvP"] = 4 }
  local list = {}
  for _, h in ipairs(ns.MarginGold.houseChoices()) do
    local short = (tostring(h.name):match("\194\183 (.+)$") or ("House " .. h.id))
    list[#list + 1] = { h = h, short = short, r = rank[short] or 9 }
  end
  table.sort(list, function(a, b) if a.r ~= b.r then return a.r < b.r end return a.h.key < b.h.key end)
  for _, x in ipairs(list) do
    local h = x.h
    rows[#rows + 1] = { name = WHITE .. x.short .. "|r", sub = h.note,
      value = mine == h.key and (GREEN .. "yours|r") or d and d.house == h.key and grey("picked now") or "",
      go = function() ns.MarginGold.setHouse(h.key) HB.go("home") end }
  end
  local n = math.max(1, math.min(#rows, 5))
  p.box:SetHeight(32 + n * HB.ROW + 8)
  p.hint:SetPoint("TOPLEFT", 3, -p.top - 58 - 32 - n * HB.ROW - 20)
  p.L.set(rows, true)
  set(p.hint, mine and "Margin recognised yours: pick the green one."
    or "Pick the kind of realm you play on. Margin tells you at the auction house if it's another one.")
  p.keep:SetShown(d ~= nil and d.house ~= nil)
end })

-- ================================================================ Crafting
-- MarginPrices.best[house].crafts (2.0's price files): { name, profit, profession, skill, quality, item id, materials cost,
-- sells for after the cut, { { item id, name, how many, cost }, ... }, sold a day in tenths (-1: not known) }. Older files
-- have only the best one. They're ranked by profit and how many sell, so the list says both.
local function crafts()
  local b = best()
  if b and type(b.crafts) == "table" then return b.crafts, true end
  return b and b.craft and { b.craft } or {}, false
end
-- What your own characters can make at a profit (Zach, 12/29/2026, "Yours on top"): every recipe Margin has seen, at today's
-- prices, in the same rows as the price file's (+ who can make it, and a cooldown's time), by profit and how many sell. One that's in the file's list too keeps the file's numbers.
local mineList, mineSig
local function cooldownOf()
  local out = {}
  if not (ns.MarginUI.on("cds") and ns.MarginCooldowns and ns.MarginCooldowns.list) then return out end
  for _, c in ipairs(ns.MarginCooldowns.list()) do   -- (ready ones first, then the soonest)
    local id = not c.acct and ns.MarginCooldowns.item(c)
    if id and not out[id] then out[id] = c end
  end
  return out
end
local function matCost(id) return (IT.cost(id)) end
local LEAST = 100   -- a craft that makes less than a silver isn't worth a row
local function yourCrafts()
  local all, h = ns.MarginRequests and ns.MarginRequests.all and ns.MarginRequests.all() or {}, house()
  if not h then return {}, #all end
  local cds, sig = cooldownOf(), { h, tostring(all), ns.MarginHouse and ns.MarginHouse.rev or 0, tostring(ns.MarginPrices and ns.MarginPrices.time), ns.MarginScan and ns.MarginScan.scannedAt and ns.MarginScan.scannedAt(h) or 0 }
  sig = table.concat(sig, " ")
  if sig ~= mineSig then
    local list, file, cut = {}, {}, 1 - (ns.MarginGold.cutFor and ns.MarginGold.cutFor(h) or 0.05)
    for _, c in ipairs(crafts()) do if (c[6] or 0) > 0 then file[c[6]] = c end end
    for _, r in ipairs(all) do
      local row = file[r.id]
      if row then
        local c = {}
        for i = 1, 10 do c[i] = row[i] end
        list[#list + 1] = c
        c.r = r
      else
        local usual, sure = ns.MarginAuction.normal(r.id, h)
        if usual and sure ~= "rough" and #r.mats > 0 then
          local sells, cost, mats = math.floor(math.min(usual, IT.today(r.id, h) or usual) * r.many * cut), 0, {}
          for _, m in ipairs(r.mats) do
            local one = matCost(m[1])
            if not one then cost = nil break end
            cost = cost + one * m[2]
            mats[#mats + 1] = { m[1], false, m[2], one * m[2] }   -- (its name: looked up when shown)
          end
          if cost and sells - cost >= LEAST then
            local hist = IT.hist(r.id, h)
            list[#list + 1] = { "", sells - cost, r.prof, 0, 1, r.id, cost, sells, mats, hist and hist.sold and hist.sold * 10 or -1, r = r }
          end
        end
      end
    end
    -- profit times how many sell a day, ten at most: a bolt that makes 1 silver isn't your best craft because thousands
    -- sell, nor a robe that makes 6 gold when nobody knows if it sells (counted as one every other day)
    for _, c in ipairs(list) do c.score = c[2] * ((c[10] or -1) >= 0 and math.min(math.max(c[10], 1), 100) or 5) end
    table.sort(list, function(a, b) if a.score ~= b.score then return a.score > b.score end return a[6] < b[6] end)
    mineList, mineSig = list, sig
  end
  for _, c in ipairs(mineList) do   -- (a cooldown runs on, and the game knows more names by now)
    c.cd = cds[c[6]]
    local name, q = IT.name(c[6])
    c[1], c[5] = name, q or c[5]
  end
  return mineList, #all
end
HB.yourCrafts = yourCrafts   -- (for tests)
local function soldText(c)
  local n = c[10]
  if not n or n < 0 then return nil end
  return n < 10 and "under 1 a day" or ("~" .. commas(n / 10) .. " a day")
end
HB.add("crafting", { key = "crafts", label = "Best crafts", build = function(p)
  p.mine = HB.panel(p, 0, p.top, PW, LIST_H(MINE), "You can make, all your characters")
  p.M = HB.rows(p.mine, { valueW = 100, n = MINE, more = p.mine.note, tall = true })
  p.box = HB.panel(p, 0, p.top + LIST_H(1) + GAP, PW, PH - p.top - LIST_H(1) - GAP, "Best of every profession, by profit and how many sell")
  p.L = HB.rows(p.box, { valueW = 100, empty = "No craft prices for this market yet.", more = p.box.note, tall = true })
end, refresh = function(p, _, fresh)
  local mine, known = yourCrafts()
  local rows = {}
  for i, c in ipairs(mine) do
    local cd = c.cd
    local char = c.r.char
    if cd then char = not cd.me and cd.char or nil end   -- (whose cooldown it is)
    local when = cd and (cd.ready and GREEN .. "ready now|r" or "ready in " .. ns.MarginCooldowns.left(cd.readyAt - time())) or nil
    local sub = char or c[3]
    if when then sub = sub ~= "" and sub .. " \194\183 " .. when or when end
    rows[i] = { icon = icon(c[6], c[1]), item = c[6], name = (QUALITY[c[5]] or WHITE) .. c[1] .. "|r", sub = sub,
      mid = soldText(c) and grey(soldText(c)) or "", value = GREEN .. "+" .. coins(c[2]) .. "|r", go = function() HB.open("craft", c[6]) end }
  end
  p.M.emptyText = known > 0 and "Nothing your characters can make turns a profit at today's prices." or "Open your profession once, and what you can make shows here."
  share(p, p.mine, p.M, p.box, p.L, #rows, MINE)
  p.M.set(parts(rows, function(i) return mine[i][2] end), not fresh)
  local list, full = crafts()
  rows = {}
  for _, c in ipairs(list) do
    rows[#rows + 1] = { icon = icon(c[6], c[1]), item = itemId(c[6], c[1]), name = (QUALITY[c[5]] or WHITE) .. c[1] .. "|r",
      sub = c[3] .. (c[4] > 0 and (" " .. c[4]) or ""), mid = soldText(c) and grey(soldText(c)) or "",
      value = GREEN .. "+" .. coins(c[2]) .. "|r", go = function() HB.open("craft", c[1]) end }
  end
  parts(rows, function(i) return list[i][2] end)
  if not full and #rows > 0 then rows[#rows + 1] = { name = grey(OLD_FILE) } end
  p.L.set(rows, not fresh)
end })
-- A craft in two columns once you've bought any of its materials: at today's prices, and at what you paid (Zach, 12/29/2026).
-- Under it, for something you can make, what the ones you sold really brought.
local CRAFT_ROWS, PAID_W, MADE_LEAST = 10, 131, 32 + HB.TALL + 6
HB.add("crafting", { key = "craft", tab = "crafts", hidden = true, build = function(p)
  p.h = head(p)
  p.box = HB.panel(p, 0, p.top + 58, PW, 32 + CRAFT_ROWS * HB.ROW + 8, "Materials")
  p.L = HB.rows(p.box, { n = CRAFT_ROWS, valueW = PAID_W, midW = 110, empty = "Its materials come with the next price update." })
  p.now, p.mine = text(p.box, 11, "grey", "RIGHT"), text(p.box, 11, "goldHi", "RIGHT")
  p.now:SetPoint("TOPRIGHT", -PAID_W - 19, -11)
  p.now:SetText("Today's prices")
  p.mine:SetPoint("TOPRIGHT", -13, -11)
  p.mine:SetText("What you paid")
  p.line = p.box:CreateTexture(nil, "ARTWORK")   -- over the last row: what's left
  p.line:SetHeight(1)
  ns.MarginUI.onTheme(function() p.line:SetColorTexture(ns.MarginUI.rgb("line", 0.9)) end)
  p.made = HB.panel(p, 0, 0, PW, MADE_LEAST, "Made and sold, last 30 days")
  p.M = HB.rows(p.made, { n = 6, valueW = 100, tall = true })
  -- how many (Zach, 12/29/2026): materials, cost and what you make are for all of them
  p.n, p.added, p.many = 1, 0, false
  p.step = HB.stepper(p, 26, function(n, thing)
    if not p.craft or thing ~= p.craft[1] then return end
    p.n, p.added = math.max(1, math.ceil(n / p.step.step)), 0
    HB.refresh()
  end)
  p.step.live = true
  p.step.less:SetPoint("BOTTOMLEFT", 0, 0)
  p.add = bottomButton(p, "Add to shopping list", function()
    local c, n = p.craft, p.n
    if not (c and c[9] and ns.MarginShop) then return end
    local buy, one = {}, {}
    for _, m in ipairs(c[9]) do if (m[1] or 0) > 0 then buy[#buy + 1], one[#one + 1] = { m[1], m[3] * n }, { m[1], m[3] } end end
    ns.MarginShop.addTable({ make = (c[6] or 0) > 0 and { { c[6], n, c[1], r = { many = p.many or nil, mats = one } } } or {}, buy = buy })
    p.added = p.added + n
    HB.refresh()
  end, true)
  p.add:ClearAllPoints()
  p.add:SetPoint("LEFT", p.step.more, "RIGHT", 14, 0)
  p.price = bottomButton(p, "Its price", function() if p.craft then openItem(p.craft[6], "market") end end, false, p.add)
end, refresh = function(p, name, fresh)
  local c
  if type(name) == "number" then   -- one of yours
    for _, x in ipairs((yourCrafts())) do if x[6] == name then c = x end end
    if not c then name = IT.name(name) end
  else for _, x in ipairs(crafts()) do if x[1] == name then c = x end end end
  p.craft = c
  if fresh then p.n, p.added = 1, 0 end
  local n = p.n
  local made = c and ns.MarginRequests and ns.MarginRequests.matsOf and ns.MarginRequests.matsOf(c[6]) or nil
  p.many = made and made.many or false   -- (how many one craft makes isn't always known)
  local many = p.many or 1
  p.step.set(n * many, many, c and c[1] or nil)
  local wide = p.added > 0 and p.add:GetWidth() or 60
  p.add:SetLabel(p.added > 0 and "Added " .. p.added * many or "Add " .. (n * many > 1 and n * many .. " " or "") .. "to shopping list")
  ns.MarginUI.fit(p.add, p.add.text, 34, wide)   -- ("Added 5" stays as wide: another click never lands on Its price)
  if not c then p.h.set(tostring(name or ""), "Not among today's best crafts any more.", "", "") end
  p.box:SetShown(c ~= nil)
  p.made:SetShown(false)
  p.add:SetShown(c ~= nil and c[9] ~= nil and ns.MarginUI.on("ah"))
  p.step.show(p.add:IsShown())
  p.price:SetShown(c ~= nil and (c[6] or 0) > 0)
  p.price:ClearAllPoints()
  if p.add:IsShown() then ns.MarginUI.after(p.price, p.add) else p.price:SetPoint("BOTTOMLEFT") end
  if not c then return end
  local sold = soldText(c)
  -- what you paid: only when all of its materials have a price, and you've bought at least one of them
  local mats, TR = c[9] or {}, ns.MarginTrades
  local paid, bought, own
  if TR and c[7] and #mats > 0 then
    local list = {}
    for i, m in ipairs(mats) do list[i] = { m[1], m[3], m[4] } end
    paid, bought, own = TR.materials(list)
    if not bought then paid = nil end
  end
  local yours = c.r or (c[6] or 0) > 0 and ns.MarginRequests and ns.MarginRequests.recipe and ns.MarginRequests.recipe(c[6]) or nil   -- (one of your characters can)
  local function profit(n) return (n >= 0 and GREEN .. "+" or RED .. "-") .. coins(math.abs(n)) .. "|r" end
  p.h.set((QUALITY[c[5]] or WHITE) .. c[1] .. "|r", c[3] .. (c[4] > 0 and (" " .. c[4]) or "") .. (sold and (" \194\183 sells " .. sold) or ""), profit(paid and c[8] - paid or c[2]),
    (p.many == 1 and "profit each" or "profit a craft") .. (paid and ", with what you paid" or ""))
  set(p.box.label, string.upper(n > 1 and "Materials for " .. n * many .. (p.many and "" or " crafts") or p.many == 1 and "One " .. c[1] or p.many and "One craft makes " .. p.many or "One craft"))
  set(p.box.note, paid and "" or "prices at " .. market())
  p.now:SetShown(paid ~= nil)
  p.mine:SetShown(paid ~= nil)
  local rows = {}
  local function row(r, today, you)   -- one column: its number stands at the right, as everywhere
    r.mid, r.value = paid and today or "", paid and you or today
    rows[#rows + 1] = r
  end
  for i, m in ipairs(mats) do
    local mine = paid and own[i]
    row({ icon = icon(m[1], m[2] or nil), item = itemId(m[1], m[2] or nil), name = (m[1] or 0) > 0 and IT.colored(m[1]) or m[2],
      sub = "x" .. m[3] * n .. (mine and mine[4] == "today" and " \194\183 none bought in 30 days" or mine and mine[4] == "vendor" and " \194\183 from a vendor" or ""),
      go = (m[1] or 0) > 0 and function() openItem(m[1], "market") end or nil },
      (m[4] or 0) > 0 and coins(m[4] * n) or grey("no price"), mine and (mine[4] == "paid" and coins(mine[3] * n) or grey(coins(mine[3] * n))) or "")
  end
  if c[7] then
    if not paid then row({ name = grey("Materials in all") }, coins(c[7] * n)) end
    row({ name = grey("Sells for, after the auction house's cut") }, coins(c[8] * n), coins(c[8] * n))
    row({ name = WHITE .. "You make|r" }, profit((c[8] - c[7]) * n), paid and profit((c[8] - paid) * n) or "")
  end
  local shown = math.max(1, math.min(CRAFT_ROWS, #rows))
  p.L.show(shown)
  p.box:SetHeight(32 + shown * HB.ROW + 8)
  p.L.set(rows, not fresh)
  p.line:SetShown(c[7] ~= nil and #rows <= CRAFT_ROWS)
  p.line:ClearAllPoints()
  p.line:SetPoint("TOPLEFT", 13, -32 - (shown - 1) * HB.ROW)
  p.line:SetPoint("TOPRIGHT", -13, -32 - (shown - 1) * HB.ROW)
  -- what you made of it and sold
  local y = p.top + 58 + 32 + shown * HB.ROW + 8 + GAP
  local room = PH - 36 - y
  if not (TR and yours and ns.MarginUI.on("ah")) or room < MADE_LEAST then return end
  p.made:SetShown(true)
  p.made:SetPoint("TOPLEFT", 0, -y)
  p.made:SetHeight(room)
  p.M.show(math.min(6, math.floor((room - 38) / HB.TALL)))
  local days, made, gone, all = TR.madeAndSold(c[6])
  rows = {}
  for i, x in ipairs(days) do
    rows[i] = { name = WHITE .. commas(x.n) .. " sold|r" .. grey("  " .. ns.MarginUI.dateText(x.at)), sub = grey("for ") .. coins(x.got) .. grey(", materials ") .. coins(x.cost), value = profit(x.got - x.cost) }
  end
  p.M.emptyText = made > 0 and "Made " .. commas(made) .. ", none sold yet. What they really brought shows here once you take the gold from the mail."
    or "Make some and sell them at the auction house, and what they really brought shows here."
  set(p.made.note, made > 0 and (commas(made) .. " made" .. (gone > 0 and " \194\183 " .. commas(gone) .. " sold \194\183 " .. profit(all) or "")) or "")
  p.M.set(parts(rows, function(i) return days[i].got - days[i].cost end), not fresh)
end })
-- Cooldowns and what your shopping list was for, on one tab (Zach, 12/21/2026: neither filled a page).
HB.add("crafting", { key = "yours", label = "Your crafts", show = function() return ns.MarginUI.on("cds") or ns.MarginUI.on("ah") end, build = function(p)
  local h = (PH - p.top - GAP) / 2
  p.cds = HB.panel(p, 0, p.top, PW, h, "Cooldowns")
  p.C = HB.rows(p.cds, { valueW = 110, more = p.cds.note,
    empty = "None seen yet. Mooncloth, transmutes, the Salt Shaker and the like show here once each crafter logs in." })
  -- an account's name, typed over its line (Enter keeps it, Esc leaves it; empty goes back to "Account 2")
  local e = CreateFrame("EditBox", nil, p.cds)
  e:SetSize(180, 20)
  e:SetAutoFocus(false)
  e:SetFontObject(ChatFontNormal or GameFontHighlight)
  if ns.MARGIN_TEXT_FONT then e:SetFont(ns.MARGIN_TEXT_FONT, 12, "") end
  e:SetTextInsets(6, 6, 0, 0)
  e:SetMaxLetters(24)
  e:SetFrameLevel(p.cds:GetFrameLevel() + 10)
  e.edge = e:CreateTexture(nil, "BACKGROUND")
  e.edge:SetAllPoints()
  e.hole = e:CreateTexture(nil, "BORDER")
  e.hole:SetPoint("TOPLEFT", 1, -1)
  e.hole:SetPoint("BOTTOMRIGHT", -1, 1)
  ns.MarginUI.onTheme(function() e.edge:SetColorTexture(ns.MarginUI.rgb("goldHi", 1)) e.hole:SetColorTexture(ns.MarginUI.rgb("navy", 1)) end)
  e:Hide()
  local function done(keep)
    if keep and e.n then ns.MarginCooldowns.setAccountName(e.n, e:GetText()) end
    e.n = nil
    e:ClearFocus()
    e:Hide()
    if keep then HB.refresh() end
  end
  e:SetScript("OnEnterPressed", function() done(true) end)
  e:SetScript("OnEscapePressed", function() done(false) end)
  e:SetScript("OnEditFocusLost", function() if e.n then done(true) end end)
  function p.renameAccount(n)
    local was = e.n
    if was then done(true) end   -- typed for another account and not entered: kept; the same Rename again closes it
    if was == n then return end
    local at
    for _, b in ipairs(p.C.rows) do local r = rawget(b, "r") if type(r) == "table" and r.acct == n and b:IsShown() then at = b end end
    e:ClearAllPoints()
    if at then e:SetPoint("LEFT", at, "LEFT", 4, 0) else e:SetPoint("TOPRIGHT", p.cds, "TOPRIGHT", -9, -6) end
    e.n = n
    e:SetText(ns.MarginCooldowns.givenName(n) or "")
    e:Show()
    e:SetFocus()
    if e.HighlightText then e:HighlightText() end
  end
  p.box = HB.panel(p, 0, p.top + h + GAP, PW, h, "From your shopping list")
  p.L = HB.rows(p.box, { valueW = 150, more = p.box.note, empty = "Nothing waiting. Add a craft's materials to your list and it shows here until it's made." })
end, refresh = function(p, _, fresh)
  local cds, list = ns.MarginUI.on("cds"), ns.MarginUI.on("ah")
  p.cds:SetShown(cds)
  p.box:SetShown(list)
  p.box:SetPoint("TOPLEFT", 0, -p.top - (cds and p.cds.h + GAP or 0))   -- (one part turned off: the other moves up)
  if cds then
    -- this account's first; each other account (from the Margin Tools app) under its own line, never mixed in (Zach, 12/25/2026)
    local rows, by = {}, {}
    local function row(c)
      return { icon = ns.MarginCooldowns.icon(c), item = ns.MarginCooldowns.item(c), name = c.name, sub = c.me and "this character" or c.plain or c.char,
        value = c.ready and (GREEN .. "Ready|r") or grey("in " .. ns.MarginCooldowns.left(c.readyAt - time())) }
    end
    for _, c in ipairs(ns.MarginCooldowns.list()) do
      if c.acct then by[c.acct] = by[c.acct] or {} table.insert(by[c.acct], c) else rows[#rows + 1] = row(c) end
    end
    for _, a in ipairs(ns.MarginCooldowns.othersOn() and ns.MarginCooldowns.accounts() or {}) do
      local n = a.n
      rows[#rows + 1] = { name = WHITE .. a.name .. "|r", sub = a.saved and ("saved " .. ns.MarginCooldowns.savedText(a.saved)) or nil,
        value = grey("Rename"), acct = n, go = function() p.renameAccount(n) end,
        tip = function(t) t:AddLine("From the Margin Tools app on this PC. Updates when that character logs out or types /reload.", 1, 1, 1, true) end }
      for _, c in ipairs(by[n] or {}) do rows[#rows + 1] = row(c) end
    end
    p.C.set(rows, not fresh)
  end
  if list then
    local rows, l = {}, ns.MarginShop.list()
    local buying = l and #l.buy or 0
    for _, c in ipairs(ns.MarginShop.toCraft()) do
      if c.id > 0 then
        -- by its own materials when Margin knows them, else by what's left on the list
        local short, wait = c.mats and 0 or buying, false
        for _, m in ipairs(c.mats or {}) do
          if m[3] == "buy" then short = short + 1 elseif m[3] == "bring" and not m.got then wait = true end
        end
        rows[#rows + 1] = { icon = icon(c.id, c.name), item = itemId(c.id, c.name), name = c.name or ns.MarginShop.name(c.id), sub = "x" .. c.n * c.many .. (c.who and (" for " .. c.who) or ""),
          value = short > 0 and grey(plural(short, "material", "materials") .. " to buy") or wait and grey("waiting for materials") or (GREEN .. "Ready to craft|r"),
          tip = function(t) t:AddLine("Open its profession: Craft all now is there.", 1, 1, 1) end }
      end
    end
    p.L.set(rows, not fresh)
  end
end })

-- ================================================================ Gathering
-- The game's own sharp cursor pictures: what you see over an herb or a vein (12/21/2026, Zach). The 64 px one of each sheet.
local HERB_MARK = { 7958221, 261 / 512, 325 / 512, 1 / 256, 65 / 256 }
local ORE_MARK = { 7958227, 261 / 512, 325 / 512, 1 / 256, 65 / 256 }
local SKIN_MARK = { 7958194, 261 / 512, 325 / 512, 1 / 256, 65 / 256 }   -- (the game's own skinning cursor)
local function isSkins(r) return ns.MarginSkins ~= nil and ns.MarginSkins.is(r) end
local function markOf(r) return r.prof == "Mining" and ORE_MARK or isSkins(r) and SKIN_MARK or HERB_MARK end
local function routeRow(x)
  local r = x.route
  if isSkins(r) then
    return { name = WHITE .. r.zone .. "|r", mark = SKIN_MARK, sub = ns.MarginSkins.what(r) .. ", " .. ns.MarginSkins.levels(r), mid = grey(r.skill > 1 and "skill " .. r.skill or "any skill"),
      value = (x.est or 0) > 0 and perHour(x.est) or grey("no price yet"), go = function() HB.open("route", r.id) end }
  end
  return { name = WHITE .. r.zone .. "|r", mark = markOf(r), sub = (r.skill or 0) .. "+", mid = math.floor((ns.MarginRoute.info(r) or 0) + 0.5) .. grey(" min loop"),
    value = (x.est or 0) > 0 and perHour(x.est) or grey("no price yet"), go = function() HB.open("route", r.id) end }
end
-- Herbs / Ore / Skins / All (Zach, 12/22/2026; skins 12/29/2026): beside the tabs of every Gathering page, remembered per character.
local function gatherKind()
  local s = (gdb() or {}).gatherShow
  return s and s[ns.MarginBags.who()] or nil   -- "herb", "ore", "skin", or nil for all
end
local PROF_KIND = { Herbalism = "herb", Mining = "ore", Skinning = "skin" }
local function wanted(r) local k = gatherKind() return not k or PROF_KIND[r.prof] == k end
local kindOf   -- item id -> "herb", "ore" or "skin": what the routes of each profession give
local function itemKind(id)
  if not kindOf then
    kindOf = {}
    for _, r in ipairs(ns.MarginRoutes or {}) do
      for _, m in ipairs(r.mix or {}) do kindOf[m[1]] = r.prof == "Mining" and "ore" or "herb" end
    end
  end
  if kindOf[id] == nil and C_Item and C_Item.GetItemInfoInstant then   -- not on any route: the game's own item kinds
    local _, _, _, _, _, class, sub = C_Item.GetItemInfoInstant(id)
    kindOf[id] = class == 7 and sub == 9 and "herb" or class == 7 and sub == 6 and "skin" or (class == 3 or class == 7 and sub == 7) and "ore" or false
  end
  return kindOf[id]
end
local function kindPicker(p)
  p.kinds = {}
  for i, c in ipairs({ { "All" }, { "Skins", "skin" }, { "Ore", "ore" }, { "Herbs", "herb" } }) do   -- (placed from the right edge)
    local b = HB.pick(p, c[1])
    ns.MarginUI.fit(b, b.text, 24, 44)   -- (four of them with their numbers beside three tabs: a little narrower than most)
    b.kind = c[2] or false
    b:SetScript("OnClick", function(self)
      local d = gdb()
      if not d or (gatherKind() or false) == self.kind then return end
      ns.MarginUI.click()
      d.gatherShow = d.gatherShow or {}
      d.gatherShow[ns.MarginBags.who()] = self.kind or nil
      HB.open(HB.current())
    end)
    if i == 1 then b:SetPoint("TOPRIGHT", 0, -1) else ns.MarginUI.before(b, p.kinds[i - 1]) end
    p.kinds[i] = b
  end
end
-- A pick's word, and its button as wide as that takes.
local function reword(b, t)
  if b.text:GetText() == t then return end
  b.text:SetText(t)
  ns.MarginUI.refit(b)
end
local function showKind(p)
  local k = gatherKind() or false
  for _, b in ipairs(p.kinds) do
    b.pick(b.kind == k)
    if b.kind then   -- (what it did since yesterday, like on Price moves)
      local word = b.kind == "ore" and "Ore" or b.kind == "skin" and "Skins" or "Herbs"
      reword(b, (not ns.MarginUI.on or ns.MarginUI.on("moves")) and IT.groupLabel(word, b.kind == "skin" and "leather" or b.kind) or word)
    end
  end
  return k
end
local KIND = { herb = "herb", ore = "ore", skin = "skinning" }
-- With Herbalism, Mining or Skinning, the list is what your skill can farm, and the next route that pays better than all of those is
-- on top, with how many points it takes (from the website, Zach, 12/28/2026). Without either: every route, as before.
local NEXT_H = 80
local function bySkill(all)   -- of every route: what you can farm (nil without a skill for what's picked), and the next one up
  local can, best, up, known = {}, 0, nil, false
  local skills = { Herbalism = ns.MarginLoop.skill("Herbalism") or false, Mining = ns.MarginLoop.skill("Mining") or false,
    Skinning = ns.MarginLoop.skill("Skinning") or false }
  for _, x in ipairs(all) do
    local r = x.route
    local sk = skills[r.prof]
    if sk and wanted(r) then
      known = true
      if (r.skill or 0) <= sk then
        can[#can + 1] = x
        best = math.max(best, x.est or 0)
      end
    end
  end
  if not known then return nil end
  for _, x in ipairs(all) do   -- (the best of each skill comes first in the list)
    local r = x.route
    local sk = skills[r.prof]
    if sk and wanted(r) and (r.skill or 0) > sk and (x.est or 0) > best then
      local more = r.skill - sk
      if not up or more < up.more then up = { x = x, more = more } end
    end
  end
  return can, up
end
HB.add("gathering", { key = "routes", label = "Routes", feature = "gather", build = function(p)
  kindPicker(p)
  local c = answerCard(p, NEXT_H, "route")
  p.next = c
  c.zone = zoneArt(c, PW - PIC_W, PIC_W, false, NEXT_H, "BORDER")
  c.ask:SetPoint("TOPLEFT", 13, -13)
  c.ask:SetText("NEXT UP")
  c.mark = c:CreateTexture(nil, "OVERLAY")
  c.mark:SetSize(18, 18)
  c.mark:SetPoint("TOPLEFT", 13, -31)
  c.name = text(c, 17)
  c.name:SetPoint("LEFT", c.mark, "RIGHT", 8, 0)
  c.sub = text(c, 12)
  c.sub:SetPoint("TOPLEFT", 13, -57)
  p.box = HB.panel(p, 0, p.top, PW, PH - p.top, "Farm routes, best first")
  p.L = HB.rows(p.box, { valueW = 110, midW = 90, more = p.box.note, empty = "No routes in this copy. Update Margin Tools to get them." })
  p.all = #p.L.rows
end, refresh = function(p, _, fresh)
  local rows = {}
  showKind(p)
  local all = ns.MarginRoute.allRanked()
  local can, up = bySkill(all)
  p.next:SetShown(up ~= nil)
  local y = p.top + (up and NEXT_H + GAP or 0)
  p.box:SetHeight(PH - y)
  p.box:SetPoint("TOPLEFT", 0, -y)
  p.L.show(up and math.floor((PH - y - 32 - 6) / HB.ROW) or p.all)
  if up then
    local r = up.x.route
    local c, m = p.next, markOf(r)
    c.go = r.id
    c.mark:SetTexture(m[1])
    c.mark:SetTexCoord(m[2], m[3], m[4], m[5])
    set(c.name, r.zone .. (isSkins(r) and ": " .. ns.MarginRoute.wordOf(r) or ""))
    set(c.sub, perHour(up.x.est) .. grey(" \194\183 opens at " .. r.prof .. " " .. r.skill .. ", " .. up.more .. (up.more == 1 and " point to go" or " points to go")))
    c.shade:SetShown(c.zone(r.map, r, 1.6))
  end
  local list = can and #can > 0 and can or nil
  set(p.box.label, string.upper(gatherKind() == "skin" and "Where to skin, best first" or list and "What you can farm now, best first" or "Farm routes, best first"))
  for _, x in ipairs(list or all) do if wanted(x.route) then rows[#rows + 1] = routeRow(x) end end
  p.L.set(rows, not fresh)
end })
-- One route (Zach's mockup, 12/21/2026): its loop on the zone's map, and what to go for. Every pick redraws the loop,
-- also while you're running it.
local LOOP_W, FOCUS_W = 384, PW - 384 - GAP
local MAP_W, MAP_H, KINDS = 358, 239, 13
local DROPS = "Interface\\Icons\\INV_Misc_Bag_10"
local GIVES, GIVES_H = 3, 162   -- a hunting ground: what one beast gives, the best few, and the room that takes under the beasts
local avoiding = nil   -- "Avoid an area" is on: a click on the map picks the spot
local function zoneMap(parent)   -- the zone's map from the game's files, with room for the loop on top
  local m = CreateFrame("Button", nil, parent)
  m:SetSize(MAP_W, MAP_H)
  if m.SetClipsChildren then m:SetClipsChildren(true) end
  m.art = CreateFrame("Frame", nil, m)
  m.art:SetAllPoints()
  m.top = CreateFrame("Frame", nil, m)
  m.top:SetAllPoints()
  m.top:SetFrameLevel(m.art:GetFrameLevel() + 2)
  m.lines, m.dots, m.rings, m.edges, m.pen, m.tips = {}, {}, {}, {}, {}, {}
  local whole, near = zoneArt(m.art, 0, MAP_W, 0, MAP_H), nil
  m.view = { 0, 0, 1 }   -- what of the zone is shown: from where (map percent), and how many times closer
  -- A hunting ground is a small part of its zone: the map comes closer, as far as its picture stays sharp.
  function m.zone(map, ground)
    m.view = { 0, 0, 1 }
    if not ground then
      if near then near(nil) end
      return whole(map)
    end
    local v = ns.MarginSkins.view(ground)
    local k = v[3]
    m.view = { math.max(0, math.min(100 - 100 / k, v[1] - 50 / k)), math.max(0, math.min(100 - 100 / k, v[2] - 50 / k)), k }
    whole(nil)
    near = near or zoneArt(m.art, 0, MAP_W, false, MAP_H)
    return near(map, ground, k)
  end
  local function at(x, y) return (x - m.view[1]) * m.view[3] / 100 * MAP_W, -(y - m.view[2]) * m.view[3] / 100 * MAP_H end
  local function spot(list, i, file, x, y, size, key, alpha)
    local t = list[i]
    if not t then t = m.top:CreateTexture(nil, "OVERLAY") t:SetTexture(ns.MarginUI.MEDIA .. file) list[i] = t end
    t:ClearAllPoints()
    t:SetPoint("CENTER", m.top, "TOPLEFT", at(x, y))
    t:SetSize(size, size)
    t:SetVertexColor(ns.MarginUI.rgb(key, alpha))
    t:Show()
  end
  local function edge(list, i, layer, x, y, x2, y2, thick, ...)
    local l = list[i]
    if not l and m.top.CreateLine then l = m.top:CreateLine(nil, layer) list[i] = l end
    if not l then return end
    l:SetColorTexture(...)
    l:SetThickness(thick)
    l:SetStartPoint("TOPLEFT", m.top, at(x, y))
    l:SetEndPoint("TOPLEFT", m.top, at(x2, y2))
    l:Show()
  end
  local function hideFrom(list, n) for i = n + 1, #list do list[i]:Hide() end end
  -- an avoided area: a dark line under a light one, so it reads on any map
  local function outline(list, n, a, closed)
    local c = #a / 2
    for k = 1, closed and c or c - 1 do
      local b = k % c + 1
      edge(list, n + 1, "BORDER", a[k * 2 - 1], a[k * 2], a[b * 2 - 1], a[b * 2], 4, 0, 0, 0, 0.65)
      edge(list, n + 2, "OVERLAY", a[k * 2 - 1], a[k * 2], a[b * 2 - 1], a[b * 2], 2, ns.MarginUI.rgb("neg", 1))
      n = n + 2
    end
    return n
  end
  function m.sketch(a) hideFrom(m.pen, a and #a >= 4 and outline(m.pen, 0, a, false) or 0) end   -- while you draw
  -- pts: the loop; all: every stop (the ones left out show small and grey); avoid: the avoided areas; size: the zone in yards
  function m.draw(pts, all, avoid, size)
    local n, d, on = math.floor(#pts / 2), 0, {}
    for i = 1, n do on[pts[i * 2 - 1] .. "," .. pts[i * 2]] = true end
    for _, q in ipairs(all or {}) do
      if not on[q[1] .. "," .. q[2]] then
        spot(m.dots, d + 1, "Dot", q[1], q[2], 5, "navy", 0.8)
        spot(m.dots, d + 2, "Dot", q[1], q[2], 3, "white", 0.8)
        d = d + 2
      end
    end
    -- which way round: an arrowhead on a few of the longer legs, spread over the loop
    local tips, apart, since = 0, math.max(3, math.floor(n / 6)), 99
    for i = 1, n do
      local x, y, a = pts[i * 2 - 1], pts[i * 2], i % n + 1
      local x2, y2 = pts[a * 2 - 1], pts[a * 2]
      edge(m.lines, i, "ARTWORK", x, y, x2, y2, 1.5, ns.MarginUI.rgb("goldHi", 0.95))
      local e, w = (x2 - x) * m.view[3] / 100 * MAP_W, (y2 - y) * m.view[3] / 100 * MAP_H
      since = since + 1
      if since >= apart and e * e + w * w >= 14 * 14 then
        since, tips = 0, tips + 1
        spot(m.tips, tips, "Arrow", (x + x2) / 2, (y + y2) / 2, 13, "goldHi", 1)
        m.tips[tips]:SetRotation(-(math.atan2 or math.atan)(e, -w))
      end
      d = d + 1
      spot(m.dots, d, "Dot", x, y, 5, "goldHi", 1)
    end
    hideFrom(m.lines, n)
    hideFrom(m.dots, d)
    hideFrom(m.tips, tips)
    local e = 0
    for _, a in ipairs(avoid or {}) do
      if #a < 6 then   -- a spot: a circle round it
        local round, rx, ry = {}, ns.MarginLoop.AVOID_YARDS / size[1] * 100, ns.MarginLoop.AVOID_YARDS / size[2] * 100
        for k = 1, 20 do
          local t = k / 20 * 2 * math.pi
          round[k * 2 - 1], round[k * 2] = a[1] + rx * math.cos(t), a[2] + ry * math.sin(t)
        end
        a = round
      end
      e = outline(m.edges, e, a, true)
    end
    hideFrom(m.edges, e)
  end
  return m
end
local function tickLine(parent, y, w)   -- a box to tick, its name, a number at the right
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(w, 22)
  b:SetPoint("TOPLEFT", 13, -y)
  b.tick = ns.MarginHubRaid.tickBox(b)
  b.tick:ClearAllPoints()
  b.tick:SetPoint("LEFT", 0, 0)
  b.tick:EnableMouse(false)
  b.num = text(b, 12, "grey", "RIGHT")
  b.num:SetPoint("RIGHT", 0, 0)
  b.name = text(b, 12)
  b.name:SetPoint("LEFT", 22, 0)
  b.name:SetPoint("RIGHT", b.num, "LEFT", -8, 0)
  b.name:SetWordWrap(false)
  function b.tint()
    for _, t in ipairs({ b.name, b.num }) do
      if b.on then t:SetTextColor(1, 1, 1) else t:SetTextColor(ns.MarginUI.rgb("grey")) end
    end
  end
  function b.set(on, name, num, ticked)   -- on: it counts (bright); ticked: its box (the same unless given)
    b.on = on
    if ticked == nil then ticked = on end
    b.tick.mark:SetShown(ticked and true or false)
    set(b.name, name)
    set(b.num, num)
    b.tint()
  end
  b:SetScript("OnEnter", function(self) self.name:SetTextColor(ns.MarginUI.rgb("goldHi")) end)
  b:SetScript("OnLeave", function(self) self.tint() end)
  return b
end
HB.add("gathering", { key = "route", tab = "routes", hidden = true, feature = "gather", build = function(p)
  p.h = head(p)
  local top = p.top + 56
  local h = PH - top - GAP - 26
  p.box = HB.panel(p, 0, top, LOOP_W, h, "Your loop")
  p.map = zoneMap(p.box)
  p.map:SetPoint("TOPLEFT", 13, -30)
  local function changed()
    if p.route then ns.MarginRoute.changed(p.route.map) end
    HB.refresh()
  end
  -- Avoid an area: a click picks a spot, holding the button down draws a shape; on one already there, takes it away.
  local drawn, last
  local function cursor(m)
    local s = m:GetEffectiveScale()
    local cx, cy = GetCursorPosition()
    local v = m.view
    local x, y = v[1] + (cx / s - m:GetLeft()) / MAP_W * 100 / v[3], v[2] + (m:GetTop() - cy / s) / MAP_H * 100 / v[3]
    return math.max(0, math.min(100, x)), math.max(0, math.min(100, y))
  end
  local function follow(m)
    if not drawn then return end
    local x, y = cursor(m)
    if (x - last[1]) ^ 2 + (y - last[2]) ^ 2 < 0.6 / m.view[3] ^ 2 then return end   -- (a point about every 3 pixels)
    last = { x, y }
    drawn[#drawn + 1], drawn[#drawn + 2] = x, y
    m.sketch(drawn)
  end
  local function drop(m)
    drawn, last = nil, nil
    m:SetScript("OnUpdate", nil)
    m.sketch(nil)
  end
  p.map:SetScript("OnMouseDown", function(m, button)
    if not (p.route and avoiding) or button == "RightButton" then return end
    local x, y = cursor(m)
    drawn, last = { x, y }, { x, y }
    m:SetScript("OnUpdate", follow)
  end)
  p.map:SetScript("OnMouseUp", function(m)
    local shape, r = drawn, p.route
    if not shape then return end
    drop(m)
    if not (r and avoiding) then return end
    ns.MarginUI.click()
    if not ns.MarginLoop.avoidShape(r.map, shape, p.map.view[3]) then
      local size = ns.MarginRoute.mapSize(r.map) or { 4000, 2667 }
      for i, a in ipairs(ns.MarginLoop.avoided(r.map)) do
        if ns.MarginLoop.covers(a, shape[1], shape[2], size) then
          table.remove(ns.MarginLoop.avoided(r.map), i)
          changed()
          return
        end
      end
      ns.MarginLoop.avoid(r.map, shape[1], shape[2])
    end
    changed()
  end)
  p.map:SetScript("OnHide", drop)
  p.len = {}
  for i, c in ipairs({ { "Short", false }, { "Full", true } }) do
    local b = HB.pick(p.box, c[1])
    b.full = c[2]
    b:SetScript("OnClick", function(self)
      if not p.route then return end
      ns.MarginUI.click()
      ns.MarginLoop.pick(p.route, "full", self.full)
      changed()
    end)
    if i == 1 then b:SetPoint("TOPLEFT", p.map, "BOTTOMLEFT", 0, -8) else ns.MarginUI.after(b, p.len[1]) end
    p.len[i] = b
  end
  p.hint = text(p.box, 11, "grey", "RIGHT")
  p.hint:SetPoint("TOPRIGHT", p.map, "BOTTOMRIGHT", 0, -13)
  p.focus = HB.panel(p, LOOP_W + GAP, top, FOCUS_W, h, "Focus")
  p.all = HB.link(p.focus, "Clear", function()
    if p.route then ns.MarginLoop.pick(p.route, "focus", nil) changed() end
  end)
  p.all:SetPoint("TOPRIGHT", -13, -8)
  p.none = text(p.focus, 12, "grey")
  p.none:SetPoint("TOPLEFT", 13, -34)
  p.none:SetWidth(FOCUS_W - 26)
  p.none:SetWordWrap(true)
  p.kinds = {}
  for i = 1, KINDS do
    local b = tickLine(p.focus, 32 + (i - 1) * 24, FOCUS_W - 26)
    b:SetScript("OnClick", function(self)
      local r = p.route
      if not (r and self.kind) then return end
      ns.MarginUI.click()
      ns.MarginLoop.toggleFocus(r, self.kind.name)
      changed()
    end)
    p.kinds[i] = b
  end
  p.rule = p.focus:CreateTexture(nil, "ARTWORK")
  p.rule:SetHeight(1)
  ns.MarginUI.onTheme(function() p.rule:SetColorTexture(ns.MarginUI.rgb("line", 0.9)) end)
  p.can = tickLine(p.focus, 0, FOCUS_W - 26)
  p.can:SetScript("OnClick", function()
    if not p.route then return end
    ns.MarginUI.click()
    ns.MarginLoop.pick(p.route, "all", not ns.MarginLoop.picks(p.route).all)
    changed()
  end)
  -- a hunting ground: what one of its beasts gives
  p.gh = text(p.focus, 12, "grey")
  p.gh:SetText("One gives, on average")
  p.gives = {}
  for i = 1, GIVES + 1 do
    local g = CreateFrame("Frame", nil, p.focus)
    g:SetSize(FOCUS_W - 26, 20)
    g.icon = g:CreateTexture(nil, "ARTWORK")
    g.icon:SetSize(15, 15)
    g.icon:SetPoint("LEFT", 0, 0)
    g.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    g.num = text(g, 12, "white", "RIGHT")
    g.num:SetPoint("RIGHT", 0, 0)
    g.name = text(g, 12)
    g.name:SetPoint("LEFT", 22, 0)
    g.name:SetPoint("RIGHT", g.num, "LEFT", -8, 0)
    g.name:SetWordWrap(false)
    p.gives[i] = g
  end
  p.pace = text(p.focus, 11, "grey")
  p.pace:SetWidth(FOCUS_W - 26)
  p.pace:SetWordWrap(true)
  p.start = bottomButton(p, "Start route", function()
    if ns.MarginRoute.running() and p.route and ns.MarginRoute.running().id == p.route.id then ns.MarginRoute.stop() elseif p.route then ns.MarginRoute.start(p.route) end
    HB.refresh()
  end, true)
  p.show = bottomButton(p, "Show on map", function() if p.route then HB.showMap(p.route) end end, false, p.start)
  p.turn = bottomButton(p, "Reverse", function()
    if p.route then ns.MarginLoop.turn(p.route) changed() end
  end, false, p.show)
  p.keep = bottomButton(p, "Avoid an area", function() avoiding = not avoiding HB.refresh() end, false, p.turn)
end, refresh = function(p, id, fresh)
  local r = routeById(id)
  if fresh or p.route ~= r then avoiding = nil end
  p.route = r
  if not r then HB.go("routes") return end
  local LP, ore, skins = ns.MarginLoop, r.prof == "Mining", isSkins(r)
  local plan, picks = LP.plan(r), LP.picks(r)
  local kinds, skill = plan and LP.kinds(r) or {}, LP.skill(r.prof)
  local pts, mins, nph, _, by = nil, ns.MarginRoute.info(r)
  if plan then pts, mins, nph = plan.pts, plan.mins, plan.nph else pts = ns.MarginRoute.unpackRoute(r).pts end
  local est
  if skins and plan then   -- (this loop's own beasts, at your pace once there is one)
    by = plan.by
    mins, nph = ns.MarginSkins.paced(r, mins, nph)
    est = ns.MarginSkins.estimate(r, nph, by)
  else for _, x in ipairs(ns.MarginRoute.allRanked()) do if x.route == r then est = x.est end end end
  local picked = 0
  for _, k in ipairs(kinds) do if picks.focus and picks.focus[k.name] then picked = picked + 1 end end
  local stops = math.floor(#pts / 2)
  -- the skill it takes: for everything ticked, or for what's common there
  local need = 0
  for _, k in ipairs(kinds) do
    if (picked > 0 and picks.focus[k.name] or picked == 0 and k.share >= 0.1) and k.skill > need then need = k.skill end
  end
  if #kinds == 0 then need = r.skill or 0 end
  local many = ore and "veins" or skins and "beasts" or "herbs"
  local own = skins and ns.MarginSkins.pace(r) or nil
  local later = skins and skill and not picks.all and picked == 0 and skill < (r.skill or 0) and r.skill or nil   -- (not for your skill yet)
  if skins then
    if picked == 0 then need = r.skill or 0 end
    p.h.set(r.zone .. ": " .. ns.MarginRoute.wordOf(r), picked > 0 and ("skill " .. need .. " \194\183 " .. picked .. " of " .. #kinds .. " kinds picked") or ((need > 1 and "skill " .. need or "any skill") .. " \194\183 " .. ns.MarginSkins.levels(r) .. (r.where and " \194\183 " .. r.where or "")),
      stops > 0 and (est or 0) > 0 and perHour(est) or "",
      stops > 0 and (plural(stops, "stop", "stops") .. " \194\183 " .. (own and "you skin " or "about ") .. math.floor((nph or 0) + 0.5) .. (own and " an hour here" or " beasts an hour")) or "")
  else p.h.set(routeName(r), picked > 0 and ("skill " .. need .. " \194\183 " .. picked .. " of " .. #kinds .. " " .. many .. " picked") or ("skill " .. need .. " gets most of it"),
    stops > 0 and (math.floor((mins or 0) + 0.5) .. " min a loop") or "",
    stops > 0 and ((est or 0) > 0 and (perHour(est) .. " \194\183 ") or "") .. plural(stops, "stop", "stops") .. " \194\183 about " .. math.floor((nph or 0) + 0.5) .. " " .. many .. " an hour" or "")
  end
  set(p.focus.label, skins and "WHAT LIVES HERE" or "FOCUS")
  p.map.zone(r.map, skins and r or nil)
  p.map.draw(pts, skins and ns.MarginSkins.spots(r) or plan and LP.stops(r), LP.avoided(r.map), ns.MarginRoute.mapSize(r.map) or { 4000, 2667 })
  for _, b in ipairs(p.len) do
    -- a zone whose whole loop is short has only the one
    b:SetShown(plan ~= nil and (r.sh ~= nil))
    b.pick((picks.full and true or false) == b.full)
  end
  set(p.hint, avoiding and "Click or draw to avoid. Click it to undo." or stops == 0 and "Nothing left: tick more"
    or later and "Opens at Skinning " .. later or skins and "Small dots: where they stand" or plan and #LP.stops(r) > stops and "Small dots: not on this loop" or "")
  p.all:SetShown(picked > 0)
  set(p.focus.note, picked == 0 and plan and "leave empty for all" or "")
  set(p.none, plan and "" or "Picking what to go for comes with the next route update.")
  local tick = skill ~= nil and plan ~= nil   -- (your own skill is known: it can leave out what's above it)
  local rest = skins and #kinds > 6 and #kinds - 5 or 0   -- (no room for all: the last line says how many more, and how much of it they are)
  local shown = rest > 0 and 6 or math.min(#kinds, KINDS)
  local step = math.min(24, math.floor((p.focus.h - 32 - (skins and GIVES_H + (tick and 24 or 0) or 46)) / math.max(shown, 1)))   -- (13 herbs in the Barrens still fit)
  for i, b in ipairs(p.kinds) do
    local k = i <= shown and kinds[i] or nil
    local last = rest > 0 and i == shown
    b.kind = not last and k or false
    b:SetShown(k ~= nil)
    b.tick:SetShown(not last)
    if k then
      b:SetPoint("TOPLEFT", 13, -(32 + (i - 1) * step))
      b:SetHeight(step)
      b.tick:SetSize(math.min(16, step - 5), math.min(16, step - 5))
      local able = picks.all or not skill or k.skill <= skill
      b.set(able and (picked == 0 or picks.focus[k.name]) and true or false, k.name, not able and ("needs " .. k.skill) or (k.share < 0.01 and "under 1%" or math.floor(k.share * 100 + 0.5) .. "%"),
        picks.focus and picks.focus[k.name] or false)
      if last then
        local share = 0
        for j = i, #kinds do share = share + kinds[j].share end
        b.set(false, "and " .. rest .. " more", math.floor(share * 100 + 0.5) .. "%", false)
      end
    end
  end
  p.rule:SetShown(tick or skins)
  p.can:SetShown(tick)
  p.rule:ClearAllPoints()
  p.rule:SetPoint("TOPLEFT", 13, -(38 + shown * step))
  p.rule:SetPoint("RIGHT", -13, 0)
  p.can:SetPoint("TOPLEFT", 13, -(46 + shown * step))
  p.can.set(not picks.all, skins and "Only what I can skin" or "Only what I can gather", "")
  p.gh:SetShown(skins)
  p.pace:SetShown(skins)
  local given = 0
  if skins then
    local y = 46 + shown * step
    if tick then
      p.can:SetPoint("TOPLEFT", 13, -(32 + shown * step))   -- (with the ticks it belongs to; the rule under it)
      p.rule:SetPoint("TOPLEFT", 13, -(60 + shown * step))
      y = y + 22
    end
    p.gh:ClearAllPoints()
    p.gh:SetPoint("TOPLEFT", 13, -y)
    y = y + 20
    local function line(pic, name, num)
      given = given + 1
      local g = p.gives[given]
      g:ClearAllPoints()
      g:SetPoint("TOPLEFT", 13, -y)
      g.icon:SetTexture(pic)
      set(g.name, name)
      set(g.num, num)
      y = y + 22
    end
    for i, m in ipairs(ns.MarginSkins.gives(r, by)) do
      if i <= GIVES then line(icon(m[1]), IT.colored(m[1]), m[2] < 0.095 and "1 in " .. math.floor(1 / m[2] + 0.5) or string.format("%.1f", m[2])) end
    end
    local _, drops = ns.MarginSkins.each(r, by)
    if drops >= 1 then line(DROPS, WHITE .. "What it drops itself|r", coins(drops)) end
    p.pace:ClearAllPoints()
    p.pace:SetPoint("TOPLEFT", 13, -(y + 8))
    set(p.pace, own and "By your own pace here." or (gdb() or {}).nodeLog and "The pace is an estimate. After 20 skins here it goes by your own." or "The pace is an estimate.")
  end
  for i, g in ipairs(p.gives) do g:SetShown(i <= given) end
  p.keep:SetLabel(avoiding and "Done" or "Avoid an area")
  p.keep:SetShown(plan ~= nil)
  p.turn:SetShown(plan ~= nil)
  local run = ns.MarginRoute.running()
  p.start:SetLabel(run and run.id == r.id and "Stop route" or "Start route")
  for _, b in ipairs({ p.start, p.keep }) do ns.MarginUI.fit(b, b.text, 34, 60) end   -- (a new label keeps the row's padding)
end })
-- The zone's map with the route on it: the route has to be running for Margin to draw it.
function HB.showMap(r)
  local run = ns.MarginRoute.running()
  if not (run and run.id == r.id) then ns.MarginRoute.start(r, true) end
  if InCombatLockdown and InCombatLockdown() then return end   -- (the map can't be opened by an addon in a fight)
  local open = C_Map and C_Map.OpenWorldMap or OpenWorldMap
  if open and pcall(open, r.map) then
    if HB.shown() then HB.toggle() end   -- (the map opens under this window)
    return
  end
  HB.refresh()
end
HB.add("gathering", { key = "here", label = "In this zone", feature = "gather", build = function(p)
  kindPicker(p)
  p.box = HB.panel(p, 0, p.top, PW, 120, "Routes here")
  p.L = HB.rows(p.box, { n = 5, valueW = 110, midW = 90, empty = "No route for this zone yet. New ones come from the spots players upload." })
  p.found = HB.panel(p, 0, p.top + 120 + GAP, PW, PH - p.top - 130, "What you've found here")
  p.F = HB.rows(p.found, { valueW = 90, midW = 110, more = p.found.note, empty = "Nothing gathered here yet." })
end, refresh = function(p, _, fresh)
  set(p.box.note, GetZoneText and GetZoneText() or "")
  local rows = {}
  local k, all = showKind(p), nil
  all = ns.MarginRoute.routesHere(k == "skin")
  for _, x in ipairs(all) do if wanted(x.route) then rows[#rows + 1] = routeRow(x) end end
  local n = math.max(3, math.min(5, #rows))   -- (herbs, ore and up to three hunting grounds)
  local h = 120 + (n - 3) * HB.ROW
  p.box:SetHeight(h)
  p.L.show(n)
  p.found:SetPoint("TOPLEFT", 0, -(p.top + h + GAP))
  p.found:SetHeight(PH - p.top - h - GAP)
  p.F.show(math.floor((PH - p.top - h - GAP - 38) / HB.ROW))
  p.L.emptyText = #all > 0 and k and ("No " .. KIND[k] .. " route for this zone yet.") or "No route for this zone yet. New ones come from the spots players upload."
  p.F.emptyText = k == "skin" and "Nothing skinned here yet." or k and ("No " .. (k == "herb" and "herbs" or "ore") .. " gathered here yet.") or "Nothing gathered here yet."
  p.L.set(rows, not fresh)
  local map = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
  p.F.set(HB.nodeRows(map, gatherKind()), not fresh)
end })
-- Your saved spots ("map,x,y,item,time"), counted by what grew there: all of them, or one zone's.
function HB.nodeRows(map, kind)   -- kind: only "herb", "ore" or "skin"
  local by, order = {}, {}
  for _, n in ipairs((gdb() or {}).nodes or {}) do
    local m, id, at = tostring(n):match("^(%d+),[^,]*,[^,]*,(%d+),?(%d*)")
    m, id = tonumber(m), tonumber(id)
    if id and (not map or m == map) and (not kind or itemKind(id) == kind) then
      local e = by[id]
      if not e then e = { id = id, n = 0, at = 0, zones = {}, z = 0 } by[id] = e order[#order + 1] = e end
      e.n, e.at = e.n + 1, math.max(e.at, tonumber(at) or 0)
      if not e.zones[m] then e.zones[m] = true e.z = e.z + 1 end
    end
  end
  if not kind or kind == "skin" then   -- your skins, by the leather they gave
    for _, s in ipairs((gdb() or {}).skins or {}) do
      local m, at, got = tostring(s):match("^(%d+),[^,]*,[^,]*,%d+,%d+,(%d+),([%d*+]+)$")
      m = tonumber(m)
      for id in tostring(m and (not map or m == map) and got or ""):gmatch("(%d+)%*") do   -- (a hide and the leather with it: one of each)
        id = tonumber(id)
        local e = by["s" .. id]
        if not e then e = { id = id, n = 0, at = 0, zones = {}, z = 0, skin = true } by["s" .. id] = e order[#order + 1] = e end
        e.n, e.at = e.n + 1, math.max(e.at, tonumber(at) or 0)
        if not e.zones[m] then e.zones[m] = true e.z = e.z + 1 end
      end
    end
  end
  table.sort(order, function(a, b) if a.n ~= b.n then return a.n > b.n end return a.id < b.id end)
  local rows = {}
  for _, e in ipairs(order) do
    local c = each(e.id)
    rows[#rows + 1] = { icon = icon(e.id), item = itemId(e.id), name = IT.colored(e.id), sub = plural(e.n, e.skin and "skin" or "spot", e.skin and "skins" or "spots") .. (not map and e.z > 1 and (" in " .. e.z .. " zones") or ""),
      mid = e.at > 0 and grey("last " .. ns.MarginUI.dateText(e.at)) or "", value = c and coins(c) or "", go = function() openItem(e.id, "market") end }
  end
  return rows
end
local SAVED = "Herbs, ore and skins you gather are saved here, spot by spot, and make the routes better for everyone."
HB.add("gathering", { key = "nodes", label = "Your nodes", feature = "gather", build = function(p)
  kindPicker(p)
  p.box = HB.panel(p, 0, p.top, PW, PH - p.top, "Everything you've gathered")
  p.L = HB.rows(p.box, { valueW = 90, midW = 110, more = p.box.note, empty = SAVED })
end, refresh = function(p, _, fresh)
  local k = showKind(p)
  p.L.emptyText = k == "skin" and "No skins taken yet." or k and ("No " .. (k == "herb" and "herbs" or "ore") .. " gathered yet.") or SAVED
  p.L.set(HB.nodeRows(nil, k or nil), not fresh)
end })

-- ================================================================ Prices
-- The market as a map (Zach's pick, 12/29/2026), or as the list it was: a tile an item, bigger the more gold it trades a
-- day, gold when it's up since yesterday and blue when it's down. The switch beside the tabs remembers which.
local MAP_N, MAP_GAP = 24, 4
-- Squares as good as they fit: fills the room row by row along its shorter side (the usual "squarified" way).
function HB.squarify(list, x, y, w, h)
  local out, sum = {}, 0
  for _, v in ipairs(list) do sum = sum + v end
  local area, i = w * h / math.max(sum, 1e-9), 1
  while i <= #list do
    local side, best, n, total = math.min(w, h), nil, 0, 0
    for j = i, #list do   -- as many in this row as make its worst tile squarer
      local t = total + list[j] * area
      local deep = t / side
      local worst = 0
      for k = i, j do local len = list[k] * area / deep worst = math.max(worst, len / deep, deep / len) end
      if best and worst > best then break end
      best, n, total = worst, j - i + 1, t
    end
    local deep, at = total / side, 0
    if i + n > #list then deep = w >= h and w or h end   -- (the last row takes what's left)
    for k = i, i + n - 1 do
      local len = list[k] * area / math.max(total / side, 1e-9)
      if w >= h then out[k] = { x, y + at, deep, len } else out[k] = { x + at, y, len, deep } end
      at = at + len
    end
    if w >= h then x, w = x + deep, w - deep else y, h = y + deep, h - deep end
    i = i + n
  end
  return out
end
-- The market by gold changing hands (the list too: Zach, 12/29/2026, "Sort by gold"; by units it opened on ammo):
-- { id, traded a day, change since yesterday (nil: not known), sold a day, price now }, the most first. Things that hardly
-- sell are left out, or one epic a day would sit near the top; a market with next to nothing else shows them all.
local HARDLY = 5
local function traded(most)
  local list, lively = {}, {}
  for id, h in pairs(IT.hists()) do
    local now = IT.today(id) or h.line[#h.line] or 0
    if h.sold and h.sold > 0 and now > 0 then
      local was = h.line[#h.line - 1]
      local x = { id, h.sold * now, was and was > 0 and now / was - 1 or nil, h.sold, now }
      list[#list + 1] = x
      if h.sold >= HARDLY then lively[#lively + 1] = x end
    end
  end
  if #lively >= 20 then list = lively end
  table.sort(list, function(a, b) if a[2] ~= b[2] then return a[2] > b[2] end return a[1] < b[1] end)
  for i = #list, most + 1, -1 do list[i] = nil end
  return list
end
local function wrapped(t, size, room)   -- how many lines it takes in that room, nil when a word alone is too long for it
  local n, line = 1, nil
  for w in t:gmatch("%S+") do
    if HB.wide(w, size) > room then return nil end
    local more = line and line .. " " .. w or w
    if HB.wide(more, size) > room then n, line = n + 1, w else line = more end
  end
  return n
end
local function tile(p, i)
  local b = CreateFrame("Button", nil, p.map)
  b.fill = b:CreateTexture(nil, "BACKGROUND")
  b.fill:SetAllPoints()
  b.hot = b:CreateTexture(nil, "HIGHLIGHT")
  b.hot:SetAllPoints()
  b.hot:SetColorTexture(1, 1, 1, 0.07)
  b.icon = b:CreateTexture(nil, "ARTWORK")
  b.icon:SetPoint("TOPLEFT", 7, -7)
  b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  b.pct = text(b, 13, nil, "RIGHT")
  b.pct:SetPoint("TOPRIGHT", -7, -7)
  b.name = text(b, 11)
  b.name:SetPoint("BOTTOMLEFT", 7, 6)
  b.name:SetWordWrap(true)
  b.name:SetJustifyV("BOTTOM")
  b.x = false
  b:SetScript("OnClick", function() if b.x then ns.MarginUI.click() openItem(b.x[1], "market") end end)
  b:SetScript("OnEnter", function()
    if not b.x then return end
    GameTooltip:SetOwner(b, "ANCHOR_RIGHT")
    GameTooltip:SetText(IT.colored(b.x[1]))
    GameTooltip:AddLine(coins(b.x[5]) .. (b.x[3] and grey(" \194\183 " .. b.pct:GetText() .. " since yesterday") or ""), 1, 1, 1)
    GameTooltip:AddLine(grey("about " .. commas(b.x[4]) .. " sell a day"))
    GameTooltip:Show()
  end)
  b:SetScript("OnLeave", function() GameTooltip:Hide() end)
  p.tiles[i] = b
  return b
end
local function drawMap(p, fresh)
  local now = GetTime()
  if fresh or p.listFor ~= house() or now - p.listAt > 10 then p.list, p.listFor, p.listAt = traded(MAP_N), house(), now end   -- (500 items: not every redraw)
  local list = p.list
  local sig = { ns.MarginUI.themeName(), p.map:GetWidth() }
  local size = {}
  for i, x in ipairs(list) do
    size[i] = x[2] ^ 0.55   -- (the few biggest would leave no room for names on the others)
    sig[#sig + 1] = IT.name(x[1]) .. math.floor(x[5]) .. ":" .. math.floor((x[3] or 9) * 1000)
  end
  sig = table.concat(sig, " ")
  if p.sig == sig then return #list end
  p.sig = sig
  local w, h = PW, PH - p.top - 28
  -- as many as leave every tile room for its name: the most items whose narrowest tile is wide enough, else the best there is
  local at, good = nil, 0
  for n = #list, math.min(#list, 12), -1 do
    for i = #size, n + 1, -1 do size[i] = nil end
    local try, least = HB.squarify(size, 0, 0, w + MAP_GAP, h + MAP_GAP), 1e9
    for _, a in ipairs(try) do least = math.min(least, a[3], a[4] * 1.1) end
    if least > good then at, good = try, least end
    if least >= 84 then break end
  end
  at = at or {}
  local sr, sg, sb = ns.MarginUI.rgb("soft")
  local most = ns.MarginUI.themeName() == "margin" and 0.55 or 0.3   -- (Graphite's gold is a light grey: names have to read on it)
  for i, a in ipairs(at) do
    local b, x = p.tiles[i] or tile(p, i), list[i]
    local tw, th = math.floor(a[3] - MAP_GAP + 0.5), math.floor(a[4] - MAP_GAP + 0.5)
    b.x = x
    b:ClearAllPoints()
    b:SetPoint("TOPLEFT", math.floor(a[1] + 0.5), -math.floor(a[2] + 0.5))
    b:SetSize(math.max(8, tw), math.max(8, th))
    local d = x[3] or 0
    local k = math.min(1, math.abs(d) / 0.12) * (d < 0 and 0.4 or most)
    local r, g, c = ns.MarginUI.rgb(d >= 0 and "goldDim" or "blue")
    b.fill:SetColorTexture(sr + (r - sr) * k, sg + (g - sg) * k, sb + (c - sb) * k, 1)
    local name, q = IT.name(x[1])
    b.name:SetWidth(math.max(10, tw - 12))
    local lines = wrapped(name, 11, tw - 16)
    local pic = math.max(16, math.min(34, tw - 14 - 40, th - 14))
    if lines then   -- (a long name: a smaller picture, or none)
      pic = math.max(math.min(pic, 16), math.min(pic, th - 20 - lines * 14))
      if lines * 14 + 10 > th - pic - 8 and lines * 14 + 28 <= th then pic = 0 end
    end
    b.icon:SetShown(pic > 0)
    if pic > 0 then b.icon:SetSize(pic, pic) end
    b.icon:SetTexture(icon(x[1]) or "Interface\\Icons\\INV_Misc_QuestionMark")
    local pc = math.floor(math.abs(d) * 100 + 0.5)
    set(b.pct, x[3] and (pc == 0 and "0%" or (d > 0 and "+" or "-") .. pc .. "%") or "")
    b.name:SetShown(lines ~= nil and lines * 14 + 10 <= th - pic - 8)
    set(b.name, ON_ART[q or 1] and ON_ART[q] .. name .. "|r" or IT.colored(x[1]))   -- (blue and purple too dark on a tint)
    b:Show()
  end
  for i = #at + 1, #p.tiles do p.tiles[i].x = false p.tiles[i]:Hide() end
  return #list
end
local function marketMap() local d = gdb() return d ~= nil and d.marketMap == true end   -- (the list unless you picked the map: Zach, 12/29/2026)
HB.add("prices", { key = "market", label = "Market", build = function(p)
  p.map = CreateFrame("Frame", nil, p)
  p.map:SetPoint("TOPLEFT", 0, -p.top)
  p.map:SetSize(PW, PH - p.top)
  p.tiles, p.sig, p.list, p.listFor, p.listAt = {}, false, {}, false, 0
  p.map.about = text(p.map, 11, "grey")
  p.map.about:SetPoint("BOTTOMLEFT", 3, 4)
  p.map.about:SetText("Bigger: more gold traded a day.")
  p.map.down = text(p.map, 11, "grey", "RIGHT")
  p.map.down:SetPoint("BOTTOMRIGHT", -3, 4)
  p.map.down:SetText("down")
  p.map.up = text(p.map, 11, "grey", "RIGHT")
  p.map.up:SetText("up since yesterday")
  local a, b = p.map:CreateTexture(nil, "ARTWORK"), p.map:CreateTexture(nil, "ARTWORK")
  a:SetSize(9, 9) b:SetSize(9, 9)
  a:SetPoint("RIGHT", p.map.down, "LEFT", -5, 0)
  p.map.up:SetPoint("RIGHT", a, "LEFT", -12, 0)
  b:SetPoint("RIGHT", p.map.up, "LEFT", -5, 0)
  ns.MarginUI.onTheme(function() a:SetColorTexture(ns.MarginUI.rgb("blue", 0.6)) b:SetColorTexture(ns.MarginUI.rgb("goldDim", 0.85)) p.sig = false end)
  p.kinds = {}
  for i, k in ipairs({ "Map", "List" }) do   -- (placed from the right edge)
    local t = HB.pick(p, k)
    t:SetScript("OnClick", function(self)
      local d = gdb()
      if not d or self.on then return end
      ns.MarginUI.click()
      d.marketMap = k == "Map" or nil
      HB.refresh(true)
    end)
    if i == 1 then t:SetPoint("TOPRIGHT", 0, -1) else ns.MarginUI.before(t, p.kinds[1]) end
    p.kinds[i] = t
  end
  p.box = HB.panel(p, 0, p.top, PW, PH - p.top, "Most gold traded a day")
  p.L = HB.rows(p.box, { valueW = 96, midW = 110, more = p.box.note, empty = "No market prices in this copy. Update Margin Tools to get them." })
end, refresh = function(p, _, fresh)
  local map = marketMap()
  local n = map and drawMap(p, fresh) or 0
  if map and n == 0 then map = false end   -- (no prices: the list says so)
  p.map:SetShown(map)
  p.box:SetShown(not map)
  p.kinds[1].pick(marketMap()) p.kinds[2].pick(not marketMap())
  local function picks(on) for _, k in ipairs(p.kinds) do k:SetShown(on) end end
  if map then picks(true) return end
  if fresh or p.house ~= house() then   -- (500 items: sorted once per visit, not every redraw)
    p.house = house()
    p.rows = {}
    for i, x in ipairs(traded(200)) do
      local id = x[1]
      p.rows[i] = { icon = icon(id), item = itemId(id), name = IT.colored(id), mid = grey("~" .. commas(x[4]) .. " a day"), value = coins(x[5]), go = function() openItem(id, "market") end }
    end
  end
  picks(#p.rows > 0)   -- (nothing to show either way: no picks)
  p.L.set(p.rows, not fresh)
end })
-- MarginPrices.best[house].flips (2.0's price files): { name, profit, % below, quality, item id, price each,
-- normal each, usually listed, how many in this listing, its total price }. The profit is for the whole listing.
local function flips()
  local b = best()
  if b and type(b.flips) == "table" then return b.flips, true end
  return b and b.flip and { b.flip } or {}, false
end
-- From your own scan when it's the newest thing Margin knows (Zach, 12/29/2026, "Two lists"): what sells every day, then
-- what sells less often, and when it was scanned. nil: no such scan, so the price file's.
local function liveFlips()
  local all, at = nil, nil
  if ns.MarginScan and ns.MarginScan.deals then all, at = ns.MarginScan.deals(house()) end
  if not all then return nil end
  -- The price file's own that are still there keep how many there are; those a scan leaves out (most green gear) stay, with
  -- how old they are.
  local list, mine, h = {}, {}, house()
  for _, f in ipairs((flips())) do
    local id = f[5]
    local still = id and f[6] and (f[7] or 0) > 0 and ns.MarginScan.still(id, f[4], f[6], h)
    if id and f[6] and (f[7] or 0) > 0 and still ~= "no" then
      mine[id] = true
      list[#list + 1] = { id = id, low = f[6], usual = f[7], gain = f[2], file = f, old = still ~= "yes" }
    end
  end
  for _, x in ipairs(all) do if not mine[x.id] then list[#list + 1] = x end end
  table.sort(list, function(a, b) if a.gain ~= b.gain then return a.gain > b.gain end return a.id < b.id end)
  local daily, less = {}, {}
  for _, x in ipairs(list) do
    local s = IT.hist(x.id)
    x.sold = s and (s.sold or 0) >= 1 and s.sold or nil
    table.insert(x.sold and daily or less, x)
  end
  return daily, less, at
end
local function under(x) return math.floor((1 - x.low / x.usual) * 100 + 0.5) end
-- The same as a row of the price file's, for the flip's own page and the home card: how many are that cheap isn't known.
local function asFlip(x)
  if x.file then return x.file end
  local name, q = IT.name(x.id)
  return { name, x.gain, under(x), q or 1, x.id, x.low, x.usual }
end
HB.asFlip, HB.liveFlips = asFlip, liveFlips   -- (for tests)
local function liveRow(x)
  local f, dot = x.file, " \194\183 "
  local many = f and f[10] and (f[9] or 1) > 1 and commas(f[9]) .. grey(" for ") .. coins(f[10])
  local sub = x.sold and ("~" .. commas(x.sold) .. " a day") or nil
  local ago = x.old and ns.MarginAuction.ago(tonumber(ns.MarginPrices.time))
  if ago then sub = (sub and sub .. dot or "") .. "seen " .. ago end   -- (not in the scan: the price file's)
  return { icon = icon(x.id, f and f[1]), item = x.id, name = f and (QUALITY[f[4]] or WHITE) .. f[1] .. "|r" or IT.colored(x.id), sub = sub,
    mid = (many or coins(x.low)) .. grey(dot .. (f and f[3] or under(x)) .. "% under"), value = GREEN .. "+" .. coins(x.gain) .. "|r",
    go = function() HB.open("flip", f and f[1] or x.id) end }
end
local DAILY, LESS = "Sells every day", "Sells less often"
HB.add("prices", { key = "flips", label = "Flips", feature = "ah", build = function(p)
  p.box = HB.panel(p, 0, p.top, PW, PH - p.top, "Listed well under its usual price")
  p.L = HB.rows(p.box, { valueW = 90, more = p.box.note, empty = "No good flips at this market right now.", tall = true })
  p.daily = HB.panel(p, 0, p.top, PW, LIST_H(DEALS), DAILY)
  p.D = HB.rows(p.daily, { valueW = 90, more = p.daily.note, n = DEALS, tall = true })
  p.less = HB.panel(p, 0, p.top + LIST_H(1) + GAP, PW, PH - p.top - LIST_H(1) - GAP, LESS)
  p.E = HB.rows(p.less, { valueW = 90, more = p.less.note, tall = true })
end, refresh = function(p, _, fresh)
  local daily, less, at = liveFlips()
  local both = daily ~= nil and #daily > 0 and #less > 0
  p.box:SetShown(not both)
  p.daily:SetShown(both)
  p.less:SetShown(both)
  local from = daily and ("your scan, " .. (ns.MarginAuction.ago(at) or "today")) or nil
  local function label(f, t) set(f.label, string.upper(t)) end
  local function rowsOf(list) local r = {} for i, x in ipairs(list) do r[i] = liveRow(x) end return parts(r, function(i) return asFlip(list[i])[2] end) end
  if both then
    share(p, p.daily, p.D, p.less, p.E, #daily, DEALS)
    label(p.daily, DAILY .. " \194\183 " .. from)
    p.D.set(rowsOf(daily), not fresh)
    p.E.set(rowsOf(less), not fresh)
    return
  elseif daily then
    local list = #daily > 0 and daily or less
    label(p.box, (#list == 0 and "Flips" or #daily > 0 and DAILY or LESS) .. " \194\183 " .. from)
    p.L.set(rowsOf(list), not fresh)
    return
  end
  local ago = ns.MarginAuction.ago(tonumber(ns.MarginPrices and ns.MarginPrices.time))
  label(p.box, "Listed well under its usual price" .. (ago and " \194\183 " .. ago or ""))
  local list, full = flips()
  local rows = {}
  for _, f in ipairs(list) do
    rows[#rows + 1] = { icon = icon(f[5], f[1]), item = itemId(f[5], f[1]), name = (QUALITY[f[4]] or WHITE) .. f[1] .. "|r", mid = f[10] and ((f[9] > 1 and (commas(f[9]) .. grey(" for ")) or "") .. coins(f[10]) .. grey(" \194\183 " .. f[3] .. "% below")) or grey(f[3] .. "% below normal"),
      value = GREEN .. "+" .. coins(f[2]) .. "|r", go = function() HB.open("flip", f[1]) end }
  end
  parts(rows, function(i) return list[i][2] end)
  if not full and #rows > 0 then rows[#rows + 1] = { name = grey(OLD_FILE) } end
  p.L.set(rows, not fresh)
end })
-- Price moves opens on All: what moved more than it usually does. Beside it herbs, ore, cloth, leather and enchanting
-- materials with the one number each did since yesterday; picked, a group lists what's in it (Zach, 12/29/2026).
local function groupRows(p, key, word, fresh)
  local list = IT.groupMoves(key)
  local rows = {}
  for i, x in ipairs(list) do
    rows[i] = { icon = icon(x[1]), item = x[1], name = IT.colored(x[1]), sub = grey("yesterday ") .. coins(x[2]) .. grey(" \194\183 now ") .. coins(x[3]) ..
      grey(" \194\183 ~" .. commas(x[4]) .. " a day"), value = WHITE .. IT.pct(x[2], x[3]) .. "|r", go = function() openItem(x[1], "moves") end }
  end
  set(p.box.label, string.upper(word .. " since yesterday, most gold traded first"))
  p.L.emptyText = "No " .. word:lower() .. " prices from yesterday to compare with yet."
  p.L.set(parts(rows, function(i) return math.abs(list[i][3] / list[i][2] - 1) end), not fresh)
end
HB.add("prices", { key = "moves", label = "Price moves", feature = "moves", build = function(p)
  p.group = false   -- (false: All)
  p.picks = {}
  for i = 1, #IT.GROUPS + 1 do
    local g = IT.GROUPS[i - 1] or { false, "All" }
    local b = HB.pick(p, g[2])
    b.key, b.word = g[1], g[2]
    b:SetScript("OnClick", function(self)
      if p.group == self.key then return end
      ns.MarginUI.click()
      p.group = self.key
      HB.refresh(true)
    end)
    if i == 1 then b:SetPoint("TOPLEFT", 0, -p.top) else ns.MarginUI.after(b, p.picks[i - 1]) end
    p.picks[i] = b
  end
  p.box = HB.panel(p, 0, p.top, PW, PH - p.top, "Moving today")
  p.L = HB.rows(p.box, { valueW = 60, more = p.box.note, empty = "Nothing moved more than it usually does since yesterday.", tall = true })
end, refresh = function(p, _, fresh)
  local any, word = false, nil
  for _, b in ipairs(p.picks) do
    if b.key then
      local t = IT.groupLabel(b.word, b.key)
      any = any or t ~= b.word
      reword(b, t)
      if b.key == p.group then word = b.word end
    end
    b.pick(b.key == p.group)
  end
  for _, b in ipairs(p.picks) do b:SetShown(any) end   -- (a market with no prices from yesterday: the page as it was)
  local y = p.top + (any and 24 + GAP or 0)
  p.box:SetPoint("TOPLEFT", 0, -y)
  p.box:SetHeight(PH - y)
  p.L.show(math.floor((PH - y - 40) / HB.TALL))
  if any and word then groupRows(p, p.group, word, fresh) return end
  set(p.box.label, "MOVING TODAY")
  p.L.emptyText = "Nothing moved more than it usually does since yesterday."
  local by, order = IT.moves()
  local rows = moveRows("moves")
  for i, id in ipairs(order) do   -- (the line under the name says from what to what; the price it has now stays white)
    rows[i].sub, rows[i].mid = grey("yesterday ") .. coins(by[id][1]), grey("now ") .. coins(by[id][2])
  end
  p.L.set(parts(rows, function(i) local m = by[order[i]] return math.abs(m[2] / math.max(1, m[1]) - 1) end), not fresh)
end })
HB.add("prices", { key = "de", label = "Disenchant", feature = "de", show = function() return ns.MarginDEQueue and ns.MarginDEQueue.knowsDE and ns.MarginDEQueue.knowsDE() end,
  build = function(p)
    p.box = HB.panel(p, 0, p.top, PW, 116, "Disenchant queue")
    p.t = text(p.box, 12)
    p.t:SetPoint("TOPLEFT", 13, -36)
    p.t:SetText("Goes through your bags one press at a time, and says what's worth more sold.")
    p.open = HB.button(p.box, "Open the queue", function() ns.MarginDEQueue.open() end, true)
    p.open:SetPoint("BOTTOMLEFT", 13, 13)
    p.log = HB.panel(p, 0, p.top + 126, PW, PH - p.top - 126, "What your disenchants gave")
    p.L = HB.rows(p.log, { valueW = 100, midW = 110, more = p.log.note, empty = "Nothing disenchanted with Margin on yet." })
  end, refresh = function(p, _, fresh)
    -- MarginScannerDB.disenchant: { ["d:<item>"] = "times;material:total:hits,..." }, added up by material
    local by = {}
    for _, v in pairs(type(MarginScannerDB) == "table" and type(MarginScannerDB.disenchant) == "table" and MarginScannerDB.disenchant or {}) do
      for id, n in tostring(v):gmatch("(%d+):(%d+):%d+") do by[tonumber(id)] = (by[tonumber(id)] or 0) + tonumber(n) end
    end
    local rows = {}
    for id, n in pairs(by) do if id > 0 and n > 0 then rows[#rows + 1] = { id = id, n = n, worth = (each(id) or 0) * n } end end
    table.sort(rows, function(a, b) if a.worth ~= b.worth then return a.worth > b.worth end return a.id < b.id end)
    for i, r in ipairs(rows) do
      rows[i] = { icon = icon(r.id), item = itemId(r.id), name = IT.colored(r.id), mid = grey("x" .. r.n), value = r.worth > 0 and coins(r.worth) or "", go = function() openItem(r.id, "de") end }
    end
    p.L.set(rows, not fresh)
  end })

-- ---- an item: its price, the last ten days, and what to do with it. A flip is the same page with its deal on top.
local GW, GH = PW - 26, 86
local function graph(p, box)
  local g = CreateFrame("Frame", nil, box)
  g:SetSize(GW, GH)
  g:SetPoint("TOPLEFT", 13, -34)
  g.segs = {}
  g.dot = g:CreateTexture(nil, "OVERLAY")
  g.dot:SetTexture(ns.MarginUI.MEDIA .. "Dot")
  g.dot:SetSize(8, 8)
  g.from = text(box, 11, "grey")
  g.from:SetPoint("TOPLEFT", g, "BOTTOMLEFT", 0, -3)
  g.to = text(box, 11, "grey", "RIGHT")
  g.to:SetPoint("TOPRIGHT", g, "BOTTOMRIGHT", 0, -3)
  function g.draw(pts)
    g.point(0)
    for _, s in ipairs(g.segs) do s:Hide() end
    g.dot:Hide()
    local lo, hi
    for _, v in ipairs(pts or {}) do if v > 0 then lo, hi = math.min(lo or v, v), math.max(hi or v, v) end end
    local n = pts and #pts or 0
    if not lo or n < 2 or not g.CreateLine then return false end
    local function y(v) return hi == lo and GH / 2 or 5 + (v - lo) / (hi - lo) * (GH - 10) end
    local function x(i) return (i - 1) / (n - 1) * (GW - 8) + 4 end
    local k = 0
    for i = 2, n do
      if pts[i - 1] > 0 and pts[i] > 0 then
        k = k + 1
        local s = g.segs[k]
        if not s then
          s = g:CreateLine(nil, "ARTWORK")
          s:SetThickness(2)
          g.segs[k] = s
        end
        s:SetColorTexture(ns.MarginUI.rgb("goldHi", 1))
        s:SetStartPoint("BOTTOMLEFT", g, x(i - 1), y(pts[i - 1]))
        s:SetEndPoint("BOTTOMLEFT", g, x(i), y(pts[i]))
        s:Show()
      end
    end
    if pts[n] > 0 then
      g.dot:ClearAllPoints()
      g.dot:SetPoint("CENTER", g, "BOTTOMLEFT", x(n), y(pts[n]))
      g.dot:SetVertexColor(1, 1, 1, 1)   -- (white: gold is what you sold)
      g.dot:Show()
    end
    g.pts, g.x, g.y = pts, x, y
    return k > 0, lo, hi
  end
  -- your own days on it: blue where you bought, gold where you sold (Zach's pick, 12/29/2026: "You and this item")
  g.marks, g.mine, g.pts = {}, {}, false
  function g.yours(days)   -- days[i] = { bought, gold, sold, gold } for the chart's i-th day, or nil
    g.mine = days
    local k = 0
    for i, v in ipairs(g.pts or {}) do
      local d = v > 0 and days[i]
      for side = 1, d and 2 or 0 do
        if d[side * 2 - 1] > 0 then
          k = k + 1
          local m = g.marks[k]
          if not m then
            m = { g:CreateTexture(nil, "OVERLAY", nil, 1), g:CreateTexture(nil, "OVERLAY", nil, 2) }
            for j, t in ipairs(m) do t:SetTexture(ns.MarginUI.MEDIA .. "Dot") t:SetSize(j == 1 and 13 or 9, j == 1 and 13 or 9) end
            g.marks[k] = m
          end
          local both = d[1] > 0 and d[3] > 0 and (side == 1 and -5 or 5) or 0
          m[1]:SetVertexColor(ns.MarginUI.rgb("soft", 1))   -- (a ring of the panel's own color round it)
          m[2]:SetVertexColor(ns.MarginUI.rgb(side == 1 and "blue" or "goldHi", 1))
          for _, t in ipairs(m) do t:ClearAllPoints() t:SetPoint("CENTER", g, "BOTTOMLEFT", g.x(i) + both, g.y(v)) t:Show() end
        end
      end
    end
    for i = k + 1, #g.marks do g.marks[i][1]:Hide() g.marks[i][2]:Hide() end
    return k
  end
  g.hair = g:CreateTexture(nil, "ARTWORK")
  g.hair:SetSize(1, GH)
  g.hair:Hide()
  g.tip = CreateFrame("Frame", nil, g, BackdropTemplateMixin and "BackdropTemplate" or nil)
  g.tip:SetFrameLevel(g:GetFrameLevel() + 5)
  if g.tip.SetBackdrop then g.tip:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 }) end
  ns.MarginUI.onTheme(function()
    g.hair:SetColorTexture(ns.MarginUI.rgb("grey", 0.7))
    if g.tip.SetBackdropColor then g.tip:SetBackdropColor(ns.MarginUI.rgb("navy", 1)) g.tip:SetBackdropBorderColor(ns.MarginUI.rgb("line", 1)) end
  end)
  g.tip.a, g.tip.b = text(g.tip, 11), text(g.tip, 11, "grey")
  g.tip.a:SetPoint("TOPLEFT", 8, -6)
  g.tip.b:SetPoint("TOPLEFT", 8, -21)
  g.tip:Hide()
  g.at = 0
  function g.point(i)   -- the day under the mouse, 0: none
    if g.at == i then return end
    g.at = i
    local v = i > 0 and g.pts and g.pts[i] or 0
    g.hair:SetShown(v > 0)
    g.tip:SetShown(v > 0)
    if v <= 0 then return end
    local n, d = #g.pts, g.mine[i]
    local a = ns.MarginUI.dateText(time() - (n - i) * 86400) .. "  " .. coins(v)
    local b = {}
    if d and d[1] > 0 then b[1] = "you bought " .. commas(d[1]) .. " for " .. coins(d[2]) end
    if d and d[3] > 0 then b[#b + 1] = "you sold " .. commas(d[3]) .. " for " .. coins(d[4]) end
    b = table.concat(b, ", ")
    set(g.tip.a, a)
    set(g.tip.b, b)
    local w = math.ceil(math.max(HB.wide(a, 11), HB.wide(b, 11))) + 18
    g.tip:SetSize(w, b ~= "" and 41 or 26)
    g.hair:SetPoint("BOTTOMLEFT", g.x(i), 0)
    g.tip:ClearAllPoints()
    local right = g.x(i) + 10 + w <= GW
    g.tip:SetPoint(right and "TOPLEFT" or "TOPRIGHT", g, "TOPLEFT", g.x(i) + (right and 10 or -10), 2)
  end
  g:EnableMouse(true)
  local function follow()
    local n = g.pts and #g.pts or 0
    local left, at = g:GetLeft(), GetCursorPosition and GetCursorPosition()
    if n < 2 or not (left and at) then return end
    at = at / g:GetEffectiveScale() - left
    g.point(math.max(1, math.min(n, math.floor((at - 4) / (GW - 8) * (n - 1) + 1.5))))
  end
  g:SetScript("OnEnter", function(self) follow() self:SetScript("OnUpdate", follow) end)
  g:SetScript("OnLeave", function(self) self:SetScript("OnUpdate", nil) g.point(0) end)
  g:SetScript("OnHide", function(self) self:SetScript("OnUpdate", nil) g.point(0) end)
  return g
end
-- What you bought and sold of it, from the ledger: the last n days one by one ({ bought, gold, sold, gold }), and in all.
local function yours(id, n)
  if not id then return {} end
  local d = gdb()
  local days, all = {}, nil
  local items = d and type(d.ahItems) == "table" and d.ahItems or {}
  for i = 1, n do
    local t = items[date("%Y-%m-%d", time() - (n - i) * 86400)]
    local b, s = t and t["b" .. id], t and t["s" .. id]
    if b or s then days[i] = { b and b[1] or 0, b and b[2] or 0, s and s[1] or 0, s and s[2] or 0 } end
  end
  local t = d and type(d.ahAll) == "table" and d.ahAll or {}
  local b, s = t["b" .. id], t["s" .. id]
  if b or s then all = { b and b[1] or 0, b and b[2] or 0, s and s[1] or 0, s and s[2] or 0, from = d.ahFrom } end
  return days, all
end
local function houseAt(i)
  local h = ns.MarginPrices and ns.MarginPrices.houses and ns.MarginPrices.houses[i]
  local n = h and tostring(h.name or "") or ""
  return ns.MarginGold.houseShort(n)
end
local function buildItem(p)
  p.h = head(p)
  p.icon = p:CreateTexture(nil, "ARTWORK")
  p.icon:SetSize(40, 40)
  p.icon:SetPoint("TOPLEFT", 3, -p.top)
  p.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  local spot = CreateFrame("Frame", nil, p)   -- the item's tooltip, on its icon and name
  spot:SetPoint("TOPLEFT", 3, -p.top)
  spot:SetSize(300, 40)
  spot:EnableMouse(true)
  spot:SetScript("OnEnter", function(self) HB.itemTip(self, p.id) end)
  spot:SetScript("OnLeave", function() GameTooltip:Hide() end)
  p.spot = spot
  p.h.left = 54
  p.h.name:SetPoint("TOPLEFT", 54, -p.top)
  p.h.sub:SetPoint("TOPLEFT", 54, -p.top - 28)
  p.chart = HB.panel(p, 0, p.top + 56, PW, 142, "Last 10 days")
  p.g = graph(p, p.chart)
  p.key = text(p.chart, 11, "grey", "CENTER")   -- what the dots are
  p.key:SetPoint("BOTTOM", 0, 7)
  p.key.b, p.key.s = p.chart:CreateTexture(nil, "ARTWORK"), p.chart:CreateTexture(nil, "ARTWORK")
  for _, t in ipairs({ p.key.b, p.key.s }) do t:SetTexture(ns.MarginUI.MEDIA .. "Dot") t:SetSize(8, 8) end
  p.you = HB.panel(p, 0, 0, HALF, 32 + 5 * HB.ROW + 6, "You and this item")
  p.Y = HB.rows(p.you, { n = 5, valueW = 150 })
  p.facts = HB.panel(p, 0, 0, PW, 32 + 5 * HB.ROW + 6, "Selling it")
  p.F = HB.rows(p.facts, { n = 5, valueW = 230 })
  p.add = bottomButton(p, "Add to shopping list", function()
    if not (p.id and ns.MarginShop) then return end
    ns.MarginShop.addTable({ make = {}, buy = { { p.id, 1 } } })
    p.added = (p.added or 0) + 1
    p.add:SetLabel("Added " .. p.added)
    HB.refresh()
  end, true)
  p.watch = bottomButton(p, "Tell me under a price", function()
    if p.id and ns.MarginWatch and ns.MarginWatch.add(p.id) then HB.open("watch", p.id) end
  end, false, p.add)
  p.uses = bottomButton(p, "Recipes", function() if p.id then HB.pages.usedin.tab = HB.pages.item.tab HB.open("usedin", p.id) end end, false, p.watch)
  p.find = bottomButton(p, "Search the auction house", function() if ns.MarginShop and p.id then ns.MarginShop.search(p.id) end end, false, p.uses)
end
local function refreshItem(p, id, fresh, deal)
  if fresh or p.id ~= id then p.added = 0 p.add:SetLabel("Add to shopping list") end
  p.id = id
  local normal, sure
  if ns.MarginAuction and ns.MarginAuction.normal then normal, sure = ns.MarginAuction.normal(id) end
  local h, today, was = IT.hist(id), IT.today(id), (IT.move(id))
  local price = deal and deal[6] or today
  local usual = deal and deal[7] or normal
  local shown = price or normal
  p.icon:SetTexture(icon(id, deal and deal[1]) or "Interface\\Icons\\INV_Misc_QuestionMark")
  local sub
  if deal then sub = "Listed at " .. market() .. " \194\183 " .. deal[3] .. "% below normal"
  elseif today then
    sub = "Market price at " .. market()
    if usual and sure ~= "rough" then
      local pc = math.floor(math.abs(today / usual - 1) * 100 + 0.5)
      sub = sub .. " \194\183 " .. (pc < 1 and "right at its normal price" or (pc .. "% " .. (today > usual and "above" or "below") .. " normal"))
    end
  elseif normal then sub = (sure == "rough" and "Around this at " or "Usually this at ") .. market()
  else sub = "Not traded at " .. market() .. " lately" end
  p.h.set(deal and ((QUALITY[deal[4]] or WHITE) .. deal[1] .. "|r") or IT.colored(id), sub, shown and coins(shown) or "",
    price and usual and (deal or sure ~= "rough") and ((deal and (deal[9] or 1) > 1 and "each, " or "") .. "normally " .. coins(usual)) or was and today and (IT.pct(was, today) .. " today") or "")
  local drawn, lo, hi = p.g.draw(h and h.line)
  p.chart:SetShown(drawn and true or false)
  if drawn then
    local at = h.line[#h.line]
    set(p.chart.note, "low " .. coins(math.min(lo, today or at)) .. "   high " .. coins(math.max(hi, today or at)))
    set(p.g.from, ns.MarginUI.dateText(time() - (#h.line - 1) * 86400))
    set(p.g.to, "Today" .. (was and today and (" " .. IT.pct(was, today)) or ""))
  end
  -- what you bought and sold of it, beside the rest once there's something
  local days, all = yours(id, h and #h.line or 0)
  local marks = drawn and p.g.yours(days) or 0
  local b, s = false, false
  for _, d in pairs(days) do b, s = b or d[1] > 0, s or d[3] > 0 end
  set(p.key, marks > 0 and (b and s and "bought       sold" or b and "bought" or "sold") or "")
  p.key.b:SetShown(marks > 0 and b)
  p.key.s:SetShown(marks > 0 and s)
  if marks > 0 then
    p.key.b:SetVertexColor(ns.MarginUI.rgb("blue", 1))
    p.key.s:SetVertexColor(ns.MarginUI.rgb("goldHi", 1))
    p.key.b:SetPoint("RIGHT", p.key, "LEFT", -5, 0)
    if b then p.key.s:SetPoint("RIGHT", p.key, "RIGHT", -HB.wide("sold", 11) - 5, 0) else p.key.s:SetPoint("RIGHT", p.key, "LEFT", -5, 0) end
  end
  local y = -p.top - 56 - (drawn and 152 or 0)
  p.you:SetShown(all ~= nil)
  p.facts:ClearAllPoints()
  p.facts:SetPoint("TOPLEFT", all and HALF + GAP or 0, y)
  p.facts:SetWidth(all and HALF or PW)
  local have = ns.MarginBags and ns.MarginBags.counts and ns.MarginBags.counts(id) or 0
  local rows = {}
  if all then
    p.you:ClearAllPoints()
    p.you:SetPoint("TOPLEFT", 0, y)
    set(p.you.note, all.from and "since " .. all.from:gsub("^(%d+)-(%d+)-(%d+)$", "%2/%3/%1") or "")
    if all[1] > 0 then rows[#rows + 1] = { name = "Bought", value = commas(all[1]) .. grey(" for ") .. coins(all[2]) } end
    if all[3] > 0 then rows[#rows + 1] = { name = "Sold", value = commas(all[3]) .. grey(" for ") .. coins(all[4]) } end
    if all[1] > 0 and all[3] > 0 then
      local up = all[4] - all[2]
      rows[#rows + 1] = { name = up >= 0 and "You're ahead" or "You're behind", value = (up >= 0 and GREEN .. "+" or RED .. "-") .. coins(math.abs(up)) .. "|r" }
    end
    if have > 0 then rows[#rows + 1] = { name = "You have", value = commas(have) .. (shown and grey(", worth ") .. coins(have * shown) or "") } end
    p.Y.set(rows, not fresh)
    rows = {}
  end
  p.F.valueW = all and 162 or 230
  local cut = ns.MarginGold.cutFor(house() or "")
  if deal and deal[10] then rows[#rows + 1] = { name = "All the cheap ones", value = (deal[9] > 1 and (commas(deal[9]) .. grey(" for ")) or "") .. coins(deal[10]) } end
  if deal then rows[#rows + 1] = { name = "Profit" .. ((deal[9] or 1) > 1 and (" on all " .. commas(deal[9])) or "") .. " at the normal price, after the " .. math.floor(cut * 100 + 0.5) .. "% cut", value = GREEN .. "+" .. coins(deal[2]) .. "|r" } end
  if h and h.cheapAt and h.cheap then rows[#rows + 1] = { name = all and "Cheapest today" or "Cheapest market today", value = houseAt(h.cheapAt) .. grey(" \194\183 ") .. coins(h.cheap) } end
  if h then rows[#rows + 1] = { name = all and "Listed here / in all" or "Listed here / everywhere", value = commas(h.here) .. " / " .. commas(h.all) }
  elseif deal and deal[8] then rows[#rows + 1] = { name = "Usually listed here", value = "about " .. deal[8] } end
  if h and h.sold then rows[#rows + 1] = { name = "Sold a day here", value = "about " .. commas(h.sold) } end
  local vendor = C_Item and C_Item.GetItemInfo and select(11, C_Item.GetItemInfo(id))
  if type(vendor) == "number" and vendor > 0 then rows[#rows + 1] = { name = "A vendor pays", value = coins(vendor) } end
  if have > 0 and not all then rows[#rows + 1] = { name = "On your characters", value = tostring(have) } end
  local tall = 32 + math.min(math.max(#rows, all and #p.Y.data or 0), 5) * HB.ROW + 8
  p.facts:SetHeight(tall)
  p.you:SetHeight(tall)
  p.F.set(rows, not fresh)
  p.facts:SetShown(#rows > 0)
  p.add:SetShown(ns.MarginUI.on("ah") and (id or 0) > 0 and not ns.MarginVersions.is(id))   -- (the list buys items, not one version of a piece)
  p.watch:SetShown(p.add:IsShown() and ns.MarginWatch ~= nil and (today or normal) ~= nil)
  if p.watch:IsShown() then p.watch:SetLabel(ns.MarginWatch.entry(id) and "Watching: under " .. ns.MarginGold.coins(ns.MarginWatch.entry(id)[2]) or "Tell me under a price") end
  p.uses:SetShown((id or 0) > 0 and ns.MarginLevel ~= nil and ns.MarginLevel.uses(id) ~= nil)
  p.find:SetShown(p.add:IsShown() and AuctionHouseFrame ~= nil and AuctionHouseFrame:IsShown() == true)
  local prev   -- (the ones in use, joined from the left)
  for _, b in ipairs({ p.add, p.watch, p.uses, p.find }) do
    if b:IsShown() then
      b:ClearAllPoints()
      if prev then ns.MarginUI.after(b, prev) else ns.MarginUI.alone(b) b:SetPoint("BOTTOMLEFT") end
      prev = b
    end
  end
end
HB.add("prices", { key = "item", tab = "market", hidden = true, build = buildItem, refresh = refreshItem })
HB.add("prices", { key = "flip", tab = "flips", hidden = true, feature = "ah", build = buildItem, refresh = function(p, name, fresh)
  local f
  if type(name) == "number" then   -- one from your scan
    for _, l in ipairs({ liveFlips() }) do if type(l) == "table" then for _, x in ipairs(l) do if x.id == name then f = asFlip(x) end end end end
    if not f then name = IT.name(name) end
  else for _, x in ipairs(flips()) do if x[1] == name then f = x end end end
  if f then refreshItem(p, f[5] or 0, fresh, f)
  else
    p.h.set(tostring(name or ""), "Not among today's flips any more.", "", "")
    for _, x in ipairs({ p.chart, p.you, p.facts, p.add, p.watch, p.uses, p.find }) do x:Hide() end
  end
end })

-- What it's used in, best profit first ("Recipes" on its page): every recipe Margin knows, priced as on Best crafts.
HB.add("prices", { key = "usedin", tab = "market", hidden = true, build = function(p)
  p.h = head(p)
  p.box = HB.panel(p, 0, p.top + 58, PW, PH - p.top - 58, "Best profit first")
  p.L = HB.rows(p.box, { valueW = 100, more = p.box.note, tall = true, empty = "Nothing it's used in has a price here." })
end, refresh = function(p, id, fresh)
  local list, all = ns.MarginLevel and ns.MarginLevel.usesPriced(id) or {}, ns.MarginLevel and ns.MarginLevel.uses(id) or {}
  p.h.set(IT.colored(id), "Used in " .. plural(#all, "recipe", "recipes") .. (#list < #all and " \194\183 " .. (#list == 0 and "none" or #list) .. " with a price here" or ""), "", "")
  local rows = {}
  for i, x in ipairs(list) do
    rows[i] = { icon = icon(x.r.item), item = x.r.item, name = IT.colored(x.r.item), sub = x.prof .. " " .. x.r.learn .. (x.who and " \194\183 " .. x.who or ""),
      mid = grey("takes " .. x.takes), value = x.profit >= 0 and GREEN .. "+" .. coins(x.profit) .. "|r" or grey("-") .. coins(-x.profit),
      go = function() openItem(x.r.item, HB.pages.usedin.tab) end }
  end
  p.L.set(parts(rows, function(i) return list[i].profit end), not fresh)
end })

-- ================================================================ Dungeons
local function dungeonList() local h = house() return h and ns.MarginPrices and ns.MarginPrices.dungeons and ns.MarginPrices.dungeons[h] or {} end
HB.dungeonList = dungeonList
-- How long have you got? (from the website, Zach, 12/28/2026) Picked under the tabs (beside them there was no room left
-- once Solo farms came: "Buttons aren't flowing properly", 12/29/2026) and remembered: the dungeon that pays
-- the most in that time on top, as often as it fits, then everything else that fits, then what only just doesn't.
local TIMES = { { "30 min", 30, "Got half an hour?" }, { "1 hour", 60, "Got an hour?" }, { "2 hours", 120, "Got two hours?" }, { "Any" } }
local BIG_H = 104
local function timePicked()
  local t = (gdb() or {}).dungeonTime
  for _, x in ipairs(TIMES) do if x[2] and x[2] == t then return t, x[3] end end
end
-- fits: { dungeon, how often, copper in all }, the most first. over: the dungeons that need a little longer.
local function inTime(t)
  local level, fits, over = tonumber(UnitLevel and UnitLevel("player")) or 0, {}, {}
  for _, d in ipairs(dungeonList()) do
    local from, to = tostring(d[5]):match("^(%d+)%D+(%d+)")
    from, to = tonumber(from) or 0, tonumber(to) or 60
    if d[4] > 0 and (level <= 0 or from <= level + 2 and to >= level - 2) then   -- (the site's rule)
      local n = math.floor(t / d[4])
      if n > 0 then fits[#fits + 1] = { d, n, n * d[3] } elseif d[4] <= t * 1.25 then over[#over + 1] = d end
    end
  end
  table.sort(fits, function(a, b)
    if a[3] ~= b[3] then return a[3] > b[3] end
    if a[1][4] ~= b[1][4] then return a[1][4] < b[1][4] end
    return a[1][1] < b[1][1]
  end)
  table.sort(over, function(a, b) if a[3] ~= b[3] then return a[3] > b[3] end return a[1] < b[1] end)
  for i = #over, 1, -1 do if fits[1] and over[i][3] <= fits[1][3] then table.remove(over, i) end end   -- worth a few minutes more?
  return fits, over
end
local function clears(n) return n == 1 and "1 clear" or n .. " clears" end
HB.add("dungeons", { key = "dungeons", label = "Best dungeons", feature = "dungeons", build = function(p)
  p.times = {}
  p.long = text(p, 12, "grey")
  p.long:SetText("How long have you got?")
  for i, t in ipairs(TIMES) do
    local b = HB.pick(p, t[1])
    b.t = t[2] or false
    b:SetScript("OnClick", function(self)
      local d = gdb()
      if not d or (timePicked() or false) == self.t then return end
      ns.MarginUI.click()
      d.dungeonTime = self.t or nil
      HB.refresh(true)
    end)
    if i == 1 then b:SetPoint("TOPLEFT", p.long:GetStringWidth() + 14, -p.top) else ns.MarginUI.after(b, p.times[i - 1]) end
    p.times[i] = b
  end
  p.long:SetPoint("LEFT", p, "TOPLEFT", 1, -p.top - 12)
  p.under = p.top + 24 + GAP
  local c = answerCard(p, BIG_H, "dungeon", p.under)
  p.big = c
  c.art = c:CreateTexture(nil, "BORDER")
  c.art:SetSize(PIC_W, BIG_H)
  c.art:SetPoint("TOPRIGHT")
  c.art:SetVertexColor(0.7, 0.7, 0.7)
  c.ask:SetPoint("TOPLEFT", 13, -13)
  c.name = text(c, 20)
  c.name:SetPoint("TOPLEFT", 13, -31)
  c.pay = text(c, 17)
  c.pay:SetPoint("TOPLEFT", 13, -60)
  c.sub = text(c, 12, "grey")
  c.sub:SetPoint("TOPLEFT", 13, -82)
  p.box = HB.panel(p, 0, p.top, PW, PH - p.top, "Gold per hour, for one player")
  p.L = HB.rows(p.box, { valueW = 100, more = p.box.note, empty = "No dungeon values in this price file. Update Margin Tools for today's.", tall = true })
  p.all = #p.L.rows
end, refresh = function(p, _, fresh)
  local rows, t, ask = {}, timePicked()
  local fits, over
  if t then fits, over = inTime(t) end
  local top = fits and fits[1]
  local any = #dungeonList() > 0
  p.long:SetShown(any)
  for _, b in ipairs(p.times) do
    b.pick(b.t == (t or false))
    b:SetShown(any)
  end
  p.big:SetShown(top ~= nil)
  local y = (any and p.under or p.top) + (top and BIG_H + GAP or 0)
  p.box:SetHeight(PH - y)
  p.box:SetPoint("TOPLEFT", 0, -y)
  p.L.show(math.min(p.all, math.floor((PH - y - 32 - 6) / HB.TALL)))
  local pay = {}   -- (each row's gold, for its bar)
  local label = not t and "Gold per hour, for one player" or top and (#fits == 1 and #over > 0 and "With a few minutes more" or "Also fits") or #over > 0 and "Nothing fits, but these are close" or "Gold per hour, for one player"
  set(p.box.label, string.upper(label))
  if not t or not top and #over == 0 then
    for _, d in ipairs(dungeonList()) do
      pay[#rows + 1] = d[2]
      rows[#rows + 1] = { art = IT.art(d[1]), name = WHITE .. d[1] .. "|r", sub = "level " .. d[5], mid = d[4] .. " min" .. grey(" \194\183 ") .. coins(d[3]) .. grey(" a run"),
        value = perHour(d[2]), go = function() HB.open("dungeon", d[1]) end }
    end
    if t and #rows > 0 then set(p.box.label, string.upper("Nothing at your level fits, so here are all of them")) end
  end
  if top then
    local c, d, n = p.big, top[1], top[2]
    c.go = d[1]
    set(c.ask, string.upper(ask))
    set(c.name, d[1])
    set(c.pay, coins(top[3]) .. grey(" a player"))
    set(c.sub, (n == 1 and "One clear, " or n .. " clears, ") .. (d[7] == 1 and "" or "about ") .. n * d[4] .. " min"
      .. " \194\183 " .. d[6] .. " players \194\183 level " .. d[5])
    local art = IT.art(d[1])
    c.art:SetShown(art ~= nil)
    c.shade:SetShown(art ~= nil)
    if art then
      c.art:SetTexture(art)
      IT.artCrop(c.art, art, PIC_W / BIG_H, 0.9, 0.395)   -- a strip of the painting below its logo
    end
    for i = 2, #fits do
      local x, much, sum = fits[i][1], fits[i][2], fits[i][3]
      pay[#rows + 1] = sum
      rows[#rows + 1] = { art = IT.art(x[1]), name = WHITE .. x[1] .. "|r", sub = "level " .. x[5], mid = clears(much) .. grey(" \194\183 " .. much * x[4] .. " min"),
        value = coins(sum), go = function() HB.open("dungeon", x[1]) end }
    end
  end
  if #rows == 0 and top and #over == 0 then rows[1] = { name = grey("Nothing else near your level does.") } end
  if top and #fits > 1 and #over > 0 then rows[#rows + 1] = { name = grey("With a few minutes more:") } end   -- (they beat the card, so they can't look like they fit)
  for _, x in ipairs(t and over or {}) do
    rows[#rows + 1] = { art = IT.art(x[1]), name = grey(x[1]), sub = "level " .. x[5], mid = grey("needs " .. x[4] .. " min"), value = grey(coins(x[3])), go = function() HB.open("dungeon", x[1]) end }
  end
  if #rows == 0 and not house() then rows[1] = { name = "Pick your auction house first", go = function() HB.go("house") end } end
  p.L.set(parts(rows, function(i) return pay[i] end), not fresh)
end })
HB.add("dungeons", { key = "dungeon", tab = "dungeons", hidden = true, feature = "dungeons", build = function(p)
  p.h = head(p)
  p.pic = picture(p)
  local y = p.top + PIC_H + GAP
  p.drops = HB.panel(p, 0, y, HALF, 121, "Worth the most")
  p.D = HB.rows(p.drops, { n = 3, empty = "No drop values for it yet." })
  p.mine = HB.panel(p, HALF + GAP, y, HALF, 121, "Your runs")
  p.M = HB.rows(p.mine, { n = 3, valueW = 62, midW = 52, empty = "None yet. Walk in and Margin times it." })
  y = y + 121 + GAP
  p.board = HB.panel(p, 0, y, PW, 32 + 3 * 21 + 8, "This week's board")
  p.lines = {}
  for i = 1, 3 do
    p.lines[i] = text(p.board, 12)
    p.lines[i]:SetPoint("TOPLEFT", 13, -34 - (i - 1) * 21)
    p.lines[i]:SetPoint("RIGHT", -13, 0)
  end
  y = y + 103 + GAP
  p.more = HB.panel(p, 0, y, PW, PH - y, "Best dungeons today")
  p.B = HB.rows(p.more, { valueW = 100 })
end, refresh = function(p, name, fresh)
  local d
  for _, x in ipairs(dungeonList()) do if x[1] == name then d = x end end
  headRoom(p.h, p.pic.set(IT.art(name)))
  p.h.set(tostring(name), d and (d[6] .. " players" .. (d[5] ~= "" and (" \194\183 level " .. d[5]) or "")) or "",
    d and perHour(d[2]) or "", d and ("each \194\183 " .. d[4] .. " min" .. (d[7] == 1 and ", from real runs" or ", estimated")) or "")
  set(p.drops.note, "per clear")
  local rows = {}
  for _, x in ipairs(d and d[8] or {}) do
    local id = itemId(nil, x[1])
    rows[#rows + 1] = { icon = icon(nil, x[1]), item = id, name = x[1], value = coins(x[2]), go = id and function() openItem(id, "dungeons") end or nil }
  end
  p.D.set(rows)
  local fast = IT.myBest(name)
  set(p.mine.note, fast and ("best this week " .. ns.MarginGold.clock(fast)) or "")
  p.M.set(runRows(name), not fresh)
  local lines = IT.boardLines(name)
  for i = 1, 3 do set(p.lines[i], lines[i + 1] or "") end
  rows = {}
  for _, x in ipairs(dungeonList()) do
    if x[1] ~= name then rows[#rows + 1] = { name = x[1], sub = x[5], value = perHour(x[2]), go = function() HB.open("dungeon", x[1]) end } end
  end
  p.B.set(rows, not fresh)
end })
-- Your runs with the dungeon behind them (Zach's pick, 12/29/2026): the newest big on its loading screen, how it did against
-- your others there, the rest under it. A click opens that dungeon's page.
local RUN_BIG, RUN_ROW, RUN_ART = 150, 48, 300
local function runCard(p, w, h, art)   -- a panel with a dungeon's picture at its right, fading into it
  local c = CreateFrame("Button", nil, p)
  c:SetSize(w, h)
  c.fill = c:CreateTexture(nil, "BACKGROUND")
  c.fill:SetAllPoints()
  c.art = c:CreateTexture(nil, "BORDER")
  c.art:SetSize(art, h)
  c.art:SetPoint("TOPRIGHT")
  c.shade = c:CreateTexture(nil, "ARTWORK")
  c.shade:SetSize(art + 1, h)   -- (a pixel more, so no edge shows where the picture starts)
  c.shade:SetPoint("TOPRIGHT")
  c.over = false
  function c.paint()
    local r, g, b = ns.MarginUI.rgb(c.over and "btn" or "soft")
    if not ns.MarginUI.roundTexture(c.fill, 6, r, g, b, 1) then c.fill:SetColorTexture(r, g, b, 1) end
    if c.shade.SetGradient and CreateColor then
      c.shade:SetColorTexture(1, 1, 1, 1)
      c.shade:SetGradient("HORIZONTAL", CreateColor(r, g, b, 1), CreateColor(r, g, b, h < 100 and (c.over and 0.4 or 0.55) or c.over and 0.1 or 0.3))   -- (the rows have numbers over it)
    else c.shade:SetColorTexture(r, g, b, 0.7) end
  end
  ns.MarginUI.onTheme(c.paint)
  c.pic = false
  function c.picture(name)
    local file = IT.art(name) or ""
    if c.pic == file then return end
    c.pic = file
    c.art:SetShown(file ~= "")
    c.shade:SetShown(file ~= "")
    if file ~= "" then
      c.art:SetTexture(file)
      IT.artCrop(c.art, file, art / h, 0.8, 0.485)
      c.art:SetVertexColor(0.75, 0.75, 0.75)
    end
  end
  c.go = false
  c:SetScript("OnEnter", function() if c.go then c.over = true c.paint() end end)
  c:SetScript("OnLeave", function() c.over = false c.paint() end)
  c:SetScript("OnClick", function() if c.go then ns.MarginUI.click() c.go() end end)
  return c
end
HB.runCard = runCard
-- One of your runs as the page says it, against the other full clears you have there.
local function aboutRun(r)
  if r.farm then   -- a session of farming, one line (MarginFarm)
    local d, F = r.day, ns.MarginFarm
    local rate = F.rate(d.value, d.secs, d.value / d.n)
    return { name = r.farm, title = r.farm .. " farm", when = ns.MarginUI.dateText(d.at), said = d.n .. " runs in " .. F.long(d.secs), big = d.n .. " runs",
      time = "in " .. F.long(d.secs) .. (d.best and ", best " .. ns.MarginGold.clock(d.best) or ""), value = d.value, rate = rate, go = function() HB.open("farm", r.farm) end }
  end
  local v, secs = r.value or 0, r.clear or r.secs or 0
  local x = { name = ns.MarginGold.runName(r), secs = secs, value = v, rate = (r.cv or v) * 3600 / math.max(secs, 60) }
  x.when = (r.start and ns.MarginUI.dateText(r.start) .. " \194\183 " or "") .. (r.clear and "full clear" or r.re and "started over" or "not cleared")
  if not r.clear or r.re then return x end
  local n, fast, best = 0, nil, nil
  for _, o in ipairs((gdb() or {}).runs or {}) do
    if o ~= r and o.clear and not o.re and ns.MarginGold.runName(o) == x.name then
      n = n + 1
      fast = math.min(fast or o.clear, o.clear)
      best = math.max(best or 0, (o.cv or o.value or 0) * 3600 / math.max(o.clear, 60))
    end
  end
  if n == 0 then x.time = "your first full clear here"
  else
    local d = secs - fast
    x.time = d < 0 and S("goldHi") .. "your fastest, by " .. ns.MarginGold.clock(-d) .. "|r" or d == 0 and "as fast as your fastest" or ns.MarginGold.clock(d) .. " over your fastest"
    x.top = x.rate > best
  end
  return x
end
HB.aboutRun = aboutRun   -- (for tests)
HB.add("dungeons", { key = "runs", label = "Your runs", feature = "dungeons", build = function(p)
  local c = runCard(p, PW, RUN_BIG, PW - 60)
  p.big = c
  c:SetPoint("TOPLEFT", 0, -p.top)
  c.name, c.when = text(c, 20), text(c, 12, "grey")
  c.name:SetPoint("TOPLEFT", 14, -14)
  c.when:SetPoint("TOPLEFT", 14, -40)
  c.time, c.how = text(c, 20), text(c, 12, "grey")
  c.time:SetPoint("BOTTOMLEFT", 14, 38)
  c.how:SetPoint("BOTTOMLEFT", 14, 18)
  c.gold, c.rate = text(c, 20), text(c, 12, "grey")
  p.rows, p.first = {}, 1
  for i = 1, math.floor((PH - p.top - RUN_BIG - 36) / (RUN_ROW + 4)) do
    local b = runCard(p, PW, RUN_ROW, RUN_ART)
    b:SetPoint("TOPLEFT", 0, -p.top - RUN_BIG - 8 - (i - 1) * (RUN_ROW + 4))
    b.name, b.when = text(b, 12), text(b, 11, "grey")
    b.name:SetPoint("TOPLEFT", 14, -9)
    b.when:SetPoint("TOPLEFT", 14, -26)
    b.time = text(b, 13)
    b.time:SetPoint("LEFT", 230, 0)
    b.rate, b.gold = text(b, 13, nil, "RIGHT"), text(b, 13, nil, "RIGHT")
    b.rate:SetPoint("RIGHT", -14, 0)
    b.gold:SetPoint("RIGHT", -110, 0)
    p.rows[i] = b
  end
  p.none = text(p, 12, "grey")
  p.none:SetPoint("TOPLEFT", 3, -p.top - 6)
  p.none:SetText("Walk into any dungeon: Margin times the run and counts every coin and drop.")
  p:EnableMouseWheel(true)
  p:SetScript("OnMouseWheel", function(_, d)
    local to = math.max(1, math.min(p.first - d, (p.n or 0) - #p.rows + 1))
    if to ~= p.first then p.first = to HB.refresh() end
  end)
  p.win = bottomButton(p, "Small window", function() ns.MarginGold.showRuns() end)
  p.more = text(p, 11, "grey", "RIGHT")
  p.more:SetPoint("BOTTOMRIGHT", -3, 6)
end, refresh = function(p, _, fresh)
  local d = gdb()
  local runs, list = d and d.runs or {}, {}
  if d and d.run then list[1] = d.run end
  for i = #runs, 1, -1 do list[#list + 1] = runs[i] end
  if ns.MarginFarm and ns.MarginFarm.entries then list = ns.MarginFarm.entries(list) end   -- (a session of farming is one line)
  if fresh then p.first = 1 end
  p.n = math.max(0, #list - 1)
  p.first = math.max(1, math.min(p.first, p.n - #p.rows + 1))
  local r, c = list[1], p.big
  c:SetShown(r ~= nil)
  p.none:SetShown(r == nil)
  if r then
    local now = d.run == r and not r.clear
    local x = aboutRun(r)
    if now then
      local w = ns.MarginRun and ns.MarginRun.worth and ns.MarginRun.worth(r)
      x.secs = (r.secs or 0) + (r.inAt and time() - r.inAt or 0)
      x.value, x.when, x.time = w and w.total or 0, GREEN .. "you're in it now|r", ""
      x.rate = x.value * 3600 / math.max(x.secs, 60)
    elseif d.run == r then x.value = ns.MarginRun and ns.MarginRun.worth and ns.MarginRun.worth(r).total or x.value end
    c.picture(x.name)
    c.go = x.go or function() HB.open("dungeon", r.w or r.i or x.name) end
    set(c.name, x.title or x.name)
    set(c.when, x.when)
    set(c.time, x.big or ns.MarginGold.clock(x.secs))
    set(c.how, x.time or "")
    set(c.gold, ns.MarginGold.coinsRound(x.value))
    set(c.rate, "~" .. ns.MarginGold.coinsRound(x.rate) .. "/hr" .. (x.top and S("goldHi") .. ", your best here|r" or ""))
    local at = 14 + math.max(130, HB.wide(x.time or "", 12) + 28)
    c.gold:SetPoint("BOTTOMLEFT", at, 38)
    c.rate:SetPoint("BOTTOMLEFT", at, 18)
  end
  for i, b in ipairs(p.rows) do
    local o = list[p.first + i]
    b:SetShown(o ~= nil)
    if o then
      local x = aboutRun(o)
      b.picture(x.name)
      b.go = x.go or function() HB.open("dungeon", o.w or o.i or x.name) end
      set(b.name, x.title or x.name)
      set(b.when, x.when)
      set(b.time, x.said or ns.MarginGold.clock(x.secs))
      set(b.gold, ns.MarginGold.coinsRound(x.value))
      set(b.rate, (x.said and "~" or "") .. ns.MarginGold.coinsRound(x.rate) .. "/hr")
    end
  end
  set(p.more, p.n > #p.rows and (p.first == 1 and "" or "1, ") .. (p.first == 1 and 1 or p.first + 1) .. "-" .. math.min(p.n, p.first + #p.rows - 1) + 1 .. " of " .. p.n + 1 .. " \194\183 scroll" or "")
end })
-- This week's three records for every dungeon, with who holds each, and your own fastest clear.
local BOARD_ROW = 40
local BOARD_COLS = { { "fast", "Fastest clear", 122 }, { "gph", "Gold per hour", 122 }, { "gold", "Gold in one run", 122 }, { "mine", "Your fastest", 82 } }
local function drawBoards(p)
  local n = #p.data
  p.first = math.max(1, math.min(p.first, n - #p.rows + 1))
  for i, r in ipairs(p.rows) do
    local x = p.data[p.first + i - 1]
    r.x = x
    r:SetShown(x ~= nil)
    if x then
      set(r.name, x.name)
      for _, c in ipairs(BOARD_COLS) do
        local cell, v = r[c[1]], x[c[1]]
        set(cell.top, v and v[1] or grey("-"))
        if cell.who then set(cell.who, v and v[2] or "") end
      end
    end
  end
  set(p.empty, n == 0 and "No full clears on this week's boards yet. Yours counts when it's synced; \"Show me on the leaderboards\" in Settings puts your name on it." or "")
  set(p.box.note, n > #p.rows and (p.first .. "-" .. math.min(n, p.first + #p.rows - 1) .. " of " .. n .. " \194\183 scroll") or n > 0 and "click one for its board" or "")
  for _, t in ipairs(p.heads) do t:SetShown(n > 0) end
end
HB.add("dungeons", { key = "boards", label = "Leaderboards", feature = "dungeons", build = function(p)
  p.box = HB.panel(p, 0, p.top, PW, PH - p.top, "This week's records")
  p.data, p.first, p.rows, p.heads = {}, 1, {}, {}
  -- the columns, from the right
  local at, x = {}, 13
  for i = #BOARD_COLS, 1, -1 do at[i] = x x = x + BOARD_COLS[i][3] end
  for i, c in ipairs(BOARD_COLS) do
    local t = text(p.box, 11, "label", "RIGHT")
    t:SetPoint("TOPRIGHT", -at[i], -33)
    t:SetText(c[2])
    p.heads[i] = t
  end
  for i = 1, math.floor((p.box.h - 54) / BOARD_ROW) do
    local r = CreateFrame("Button", nil, p.box)
    r:SetHeight(BOARD_ROW)
    r:SetPoint("TOPLEFT", 4, -50 - (i - 1) * BOARD_ROW)
    r:SetPoint("TOPRIGHT", -4, -50 - (i - 1) * BOARD_ROW)
    r.hot = r:CreateTexture(nil, "BORDER")
    r.hot:SetAllPoints()
    ns.MarginUI.onTheme(function() r.hot:SetColorTexture(ns.MarginUI.rgb("btn", 0.7)) end)
    r.hot:Hide()
    if i > 1 then
      local line = r:CreateTexture(nil, "BORDER")
      line:SetHeight(1)
      line:SetPoint("TOPLEFT", 9, 0)
      line:SetPoint("TOPRIGHT", -9, 0)
      ns.MarginUI.onTheme(function() line:SetColorTexture(ns.MarginUI.rgb("line", 0.8)) end)
    end
    r.name = text(r, 12)
    r.name:SetPoint("LEFT", 9, 0)
    r.name:SetPoint("RIGHT", -(x - 4) - 4, 0)
    for k, c in ipairs(BOARD_COLS) do
      local cell = { top = text(r, 12, c[1] == "mine" and "goldHi" or nil, "RIGHT") }
      if c[1] == "mine" then cell.top:SetPoint("RIGHT", -at[k] + 4, 0) else
        cell.top:SetPoint("TOPRIGHT", -at[k] + 4, -6)
        cell.who = text(r, 11, "grey", "RIGHT")
        cell.who:SetPoint("TOPRIGHT", -at[k] + 4, -22)
        cell.who:SetWidth(c[3] - 10)   -- a long name is cut short, never under the next column
      end
      r[c[1]] = cell
    end
    r:SetScript("OnEnter", function(self) self.hot:Show() end)
    r:SetScript("OnLeave", function(self) self.hot:Hide() end)
    r:SetScript("OnHide", function(self) self.hot:Hide() end)
    r:SetScript("OnClick", function(self) if self.x then ns.MarginUI.click() HB.open("dungeon", self.x.key) end end)
    p.rows[i] = r
  end
  p.empty = text(p.box, 12, "grey")
  p.empty:SetPoint("TOPLEFT", 13, -37)
  p.empty:SetPoint("RIGHT", -13, 0)
  p.empty:SetWordWrap(true)
  p.box:EnableMouseWheel(true)
  p.box:SetScript("OnMouseWheel", function(_, d)
    if #p.data > #p.rows then p.first = p.first - d * 3 drawBoards(p) end
  end)
end, refresh = function(p, _, fresh)
  local data = {}
  local function record(list, show)
    local e = list and list[1]
    if e then return { show(e[2]), (e[1] or "") ~= "" and e[1] or "A Margin player" } end
  end
  local function money(c) return coins(c >= 100000 and math.floor(c / 10000 + 0.5) * 10000 or c) end   -- (silver says nothing past 10g)
  for name, b in pairs(ns.MarginPrices and type(ns.MarginPrices.boards) == "table" and ns.MarginPrices.boards or {}) do
    local x = { key = name, name = WHITE .. name .. "|r", fast = record(b.fast, ns.MarginGold.clock), gph = record(b.gph, money), gold = record(b.gold, money) }
    if x.fast or x.gph or x.gold then
      local mine = IT.myBest(name)
      x.mine = mine and { ns.MarginGold.clock(mine) } or nil
      data[#data + 1] = x
    end
  end
  table.sort(data, function(a, b) return a.key < b.key end)
  p.data = data
  if fresh then p.first = 1 end
  drawBoards(p)
end })

-- ================================================================ Yours: shopping list, auctions, gold
local function cornerTick(panel, w, onClick)   -- a box to tick at a panel's top right
  local t = tickLine(panel, 0, w)
  t:ClearAllPoints()
  t:SetPoint("TOPRIGHT", -13, -6)
  t:SetScript("OnClick", function() ns.MarginUI.click() onClick() HB.refresh() end)
  return t
end
-- Counting your bank and alts or not: the same choice as Settings > Auction house (12/22, Zach)
local function altsTick(panel)
  return cornerTick(panel, 128, function()
    local d = gdb()
    if not d then return end
    if d.shopAlts == false then d.shopAlts = nil else d.shopAlts = false end
    if ns.MarginAuction and ns.MarginAuction.redrawSoon then ns.MarginAuction.redrawSoon() end
  end)
end
-- What's left to craft (MarginShop.toCraft), two lines each: the craft and whose it is, then its materials, coloured by
-- who has them (option 1 of the mockup Zach picked, 12/27/2026). A closer row when they'd not all fit otherwise.
local CRAFT_H, CRAFT_LOW, CRAFTS = 45, 36, 9
local HOW = { have = { GREEN, "you have it" }, buy = { WHITE, "to buy" }, bring = { false, "they bring it" } }
local function howColor(k) return HOW[k][1] or S("grey") end
local function craftName(c) return (c.n * (c.many or 1)) .. " " .. (c.name or ns.MarginShop.name(c.id)) end
local function craftRows(p)
  p.C, p.craftFirst, p.crafts, p.things = {}, 1, {}, {}
  for i = 1, CRAFTS do
    local b = CreateFrame("Frame", nil, p.craft)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetPoint("LEFT", 13, 0)
    b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    b.who = text(b, 12, "grey", "RIGHT")
    b.who:SetPoint("RIGHT", -13, 0)
    b.name = text(b, 12)
    b.mats = text(b, 12, "grey")
    b.c = false
    -- yours: more or fewer of it, and what's left to buy follows (one somebody asked for stays at what you said yes to)
    b.step = HB.stepper(b, 20, function(n, c) if ns.MarginShop.setCraft(c.x, n / c.many) then HB.refresh() end end)
    b.step.off = true
    b.step.more:ClearAllPoints()
    b.step.more:SetPoint("RIGHT", -11, 0)
    b.step.box:ClearAllPoints()
    b.step.box:SetPoint("RIGHT", b.step.more, "LEFT", -3, 0)
    b.step.less:SetPoint("RIGHT", b.step.box, "LEFT", -3, 0)
    b:EnableMouse(true)
    b:SetScript("OnEnter", function(self)   -- the same in words, and in full when the line was too long
      local c = self.c
      if not (c and c.mats and GameTooltip) then return end
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:AddLine(craftName(c), 1, 1, 1)
      for _, m in ipairs(c.mats) do
        GameTooltip:AddDoubleLine(m[2] .. " " .. ns.MarginShop.name(m[1]), howColor(m[3]) .. (m[3] == "bring" and (c.who .. " brings it") or HOW[m[3]][2]) .. "|r", 1, 1, 1)
      end
      GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    b:Hide()
    p.C[i] = b
  end
  p.craft.more = text(p.craft, 11, "grey")
  p.craft.more:SetPoint("LEFT", p.craft.label, "RIGHT", 12, 0)
  p.craft:EnableMouseWheel(true)
  p.craft:SetScript("OnMouseWheel", function(_, d) p.craftFirst = p.craftFirst - d HB.refresh() end)
end
local function drawCrafts(p, n, h)
  local list = p.crafts
  p.craftFirst = math.max(1, math.min(p.craftFirst, #list - n + 1))
  local brings, any = false, false
  for i, b in ipairs(p.C) do
    local c = i <= n and list[p.craftFirst + i - 1] or false
    b.c = c
    b:SetShown(c and true or false)
    if c then
      local tall = h == CRAFT_H
      b:SetHeight(h)
      b:SetPoint("TOPLEFT", 0, -32 - (i - 1) * h)
      b:SetPoint("TOPRIGHT", 0, -32 - (i - 1) * h)
      b.icon:SetSize(28, 28)
      b.icon:SetTexture(icon(c.id, c.name))
      local two = c.mats and #c.mats > 0
      b.name:ClearAllPoints()
      if two then b.name:SetPoint("TOPLEFT", 51, tall and -6 or -3) else b.name:SetPoint("LEFT", 51, 0) end
      b.mats:SetPoint("TOPLEFT", 51, tall and -23 or -18)
      set(b.who, c.who and ("for " .. c.who) or "")
      local mine = not c.who and two or false
      b.step.show(mine)
      if mine then
        local k = c.id .. (c.name or "")
        p.things[k] = p.things[k] or {}   -- (the same one each time: a number half typed stays with its craft)
        p.things[k].x, p.things[k].many = c, c.many
        b.step.set(c.n * c.many, c.many, p.things[k])
      end
      local room = PW - 51 - 13 - (c.who and b.who:GetStringWidth() + 14 or mine and b.step.w + 12 or 0)
      b.name:SetWidth(room)
      b.mats:SetWidth(room)
      set(b.name, craftName(c))
      local t = {}
      for k, m in ipairs(two and c.mats or {}) do t[k] = howColor(m[3]) .. m[2] .. " " .. ns.MarginShop.name(m[1]) .. "|r" end
      set(b.mats, table.concat(t, grey(", ")))
    end
  end
  for _, c in ipairs(list) do for _, m in ipairs(c.mats or {}) do any, brings = true, brings or m[3] == "bring" end end
  set(p.craft.note, not any and "" or GREEN .. "you have it|r   " .. WHITE .. "to buy|r" .. (brings and "   they bring it" or ""))
  set(p.craft.more, #list > n and (p.craftFirst .. "-" .. (p.craftFirst + n - 1) .. " of " .. #list .. " \194\183 scroll") or "")
end
-- How many rows each part gets: { want, least, height of one, height without rows }. Too much for the room: the part that
-- takes the most gives one up, until it fits.
local function share(room, parts)
  local n, sum = {}, 0
  for i, x in ipairs(parts) do n[i] = x[1] sum = sum + (x[1] > 0 and x[1] * x[3] + x[4] or 0) end
  while sum > room do
    local at
    for i, x in ipairs(parts) do if n[i] > x[2] and (not at or n[i] * x[3] > n[at] * parts[at][3]) then at = i end end
    if not at then break end
    n[at] = n[at] - 1
    sum = sum - parts[at][3]
  end
  return n, sum <= room
end
local BUYROWS, SHOPROWS = 10, 6
HB.add("list", { key = "list", label = "Shopping list", feature = "ah", build = function(p)
  p.h = head(p)
  p.clear = HB.button(p, "Clear", function()
    if ns.MarginShop.canUndo() then ns.MarginShop.undoClear() else ns.MarginShop.clear() end
    HB.refresh()
  end)
  p.clear:SetPoint("TOPRIGHT", 0, -p.top - 6)
  p.h.room = 190
  p.paste = HB.button(p, "Paste a list", function() ns.MarginShop.open() end)
  ns.MarginUI.before(p.paste, p.clear)
  local y = p.top + 56
  -- what's left to buy; with something a vendor sells on the list (12/22, Zach's mockup), that in a part of its own; then
  -- the crafts with their materials, or what you already have when it's for no craft
  p.buy = HB.panel(p, 0, y, PW, 32 + BUYROWS * HB.ROW + 8, "To buy")
  p.buy.more = text(p.buy, 11, "grey")
  p.buy.more:SetPoint("LEFT", p.buy.label, "RIGHT", 12, 0)
  p.B = HB.rows(p.buy, { n = BUYROWS, valueW = 100, midW = 50, empty = "", more = p.buy.more })
  p.bags = altsTick(p.buy)
  p.shop = HB.panel(p, 0, y, PW, 32 + SHOPROWS * HB.ROW + 8, "From a vendor")
  p.shop.more = text(p.shop, 11, "grey")
  p.shop.more:SetPoint("LEFT", p.shop.label, "RIGHT", 12, 0)
  p.V = HB.rows(p.shop, { n = SHOPROWS, valueW = 100, midW = 50, empty = "", more = p.shop.more })
  p.offer = cornerTick(p.shop, 170, function() ns.MarginVendor.set(not ns.MarginVendor.on()) end)
  p.have = HB.panel(p, 0, y, PW, 120, "You have")
  p.H = HB.rows(p.have, { n = 12, valueW = 80, empty = "Nothing yet.", more = p.have.note })
  p.craft = HB.panel(p, 0, y, PW, 120, "To craft")
  craftRows(p)
  p.hint = text(p, 12, "grey")
  p.hint:SetPoint("BOTTOMLEFT", 3, 3)
  p.hint:SetPoint("RIGHT", -3, 0)   -- (never past the window)
  p.hint:SetText("Buy these one click at a time at the auction house. Auctionator codes work too.")
end, refresh = function(p, _, fresh)
  local MS = ns.MarginShop
  local l = MS.list()
  local buy, have, shop, cost = {}, {}, {}, 0
  for _, e in ipairs(l and l.buy or {}) do
    local id, own = e[1], MS.owned(e[1])
    local short = e[2] - own
    if short > 0 then
      local one, sold = priceOf(id)
      cost = cost + (one or 0) * short
      if sold then
        shop[#shop + 1] = { icon = icon(id), item = itemId(id), name = IT.colored(id), sub = coins(sold) .. grey(" each"), mid = tostring(short), value = coins(sold * short),
          go = function() openItem(id, "market") end }
      else
      buy[#buy + 1] = { icon = icon(id), item = itemId(id), name = IT.colored(id), sub = MS.whereText(id), mid = tostring(short), value = one and coins(one * short) or grey(MS.soldAnywhere(id) and "none listed" or "none anywhere"),
        go = function() openItem(id, "market") end }
      end
    else
      have[#have + 1] = { icon = icon(id), item = itemId(id), name = grey(MS.name(id)), value = GREEN .. math.min(own, e[2]) .. " of " .. e[2] .. "|r" }
    end
  end
  p.crafts = MS.toCraft()
  if fresh then p.craftFirst = 1 end
  local nc, undo = #p.crafts, MS.undoText()
  local line = undo or not l and nc == 0 and "Add a craft's materials, or paste a list from margintools.app or Auctionator."
    or not l and "Nothing to buy. " .. plural(nc, "craft", "crafts") .. " to make."
    or #buy + #shop == 0 and "Everything's bought. It clears when you next close the auction house."
    or (#buy + #shop .. " of " .. plural(#l.buy, "material", "materials") .. " still to buy" .. (cost > 0 and (", about " .. coins(cost)) or ""))
  p.h.set("Shopping list", line, "", "")
  p.B.emptyText = l and (#shop > 0 and "Nothing left to buy there." or "Nothing left to buy.") or nc > 0 and "Nothing to buy." or "Your list is empty."
  -- the rows each part gets
  local top, low = p.top + 56, nc > 0 and 0 or 26   -- (the hint under it, when there are no crafts)
  local gaps = (#shop > 0 and 10 or 0) + 10
  local nb, nsh = math.min(math.max(1, #buy), BUYROWS), math.min(#shop, SHOPROWS)
  local n, ok, h
  if nc > 0 then
    for _, try in ipairs({ CRAFT_H, CRAFT_LOW }) do
      h = try
      n, ok = share(PH - top - gaps, { { nb, math.min(nb, 3), HB.ROW, 40 }, { nsh, math.min(nsh, 2), HB.ROW, 40 }, { math.min(nc, CRAFTS), try == CRAFT_H and math.min(nc, CRAFTS) or math.min(nc, 2), try, try == CRAFT_H and 36 or 33 } })
      if ok then break end
    end
  else n = share(PH - top - low - gaps, { { math.max(nb, l and 6 or 4), 4, HB.ROW, 40 }, { nsh, math.min(nsh, 3), HB.ROW, 40 }, { 3, 3, HB.ROW, 40 } }) end
  local y = top
  local function put(panel, tall)
    panel:SetPoint("TOPLEFT", 0, -y)
    panel:SetHeight(tall)
    y = y + tall + 10
  end
  set(p.buy.label, #shop > 0 and "AT THE AUCTION HOUSE" or "TO BUY")
  p.B.show(n[1])
  put(p.buy, 40 + n[1] * HB.ROW)
  p.shop:SetShown(#shop > 0)
  if #shop > 0 then
    p.V.show(n[2])
    put(p.shop, 40 + n[2] * HB.ROW)
    p.offer.set(ns.MarginVendor.on(), "Offer to buy at vendors", "")
    p.V.set(shop, not fresh)
  end
  p.craft:SetShown(nc > 0)
  p.have:SetShown(nc == 0)
  p.hint:SetShown(nc == 0)
  local left = PH - low - y
  if nc > 0 then
    put(p.craft, left)
    drawCrafts(p, n[3], h)
  else
    p.H.show(math.max(1, math.min(12, math.floor((left - 38) / HB.ROW))))
    put(p.have, left)
    p.H.set(have, not fresh)
  end
  p.bags.set((gdb() or {}).shopAlts == false, "Ignore alts/bank", "")
  p.bags:SetShown((l ~= nil or nc > 0) and ns.MarginBags ~= nil and ns.MarginBags.on ~= nil and ns.MarginBags.on() and true or false)   -- (nothing counted: nothing to ignore)
  p.clear:SetLabel(MS.canUndo() and "Undo" or "Clear")
  p.clear:SetShown(l ~= nil or undo ~= nil or nc > 0)
  p.paste:ClearAllPoints()   -- (no Clear: Paste a list takes its place)
  if p.clear:IsShown() then ns.MarginUI.before(p.paste, p.clear) else p.paste:SetPoint("TOPRIGHT", 0, -p.top - 6) end
  p.B.set(buy, not fresh)
end })

-- How long yours has been up, and how that compares with your own last 30 days (Zach, 12/29/2026). In gold when it's worth a
-- look: well past the time yours take, or they mostly come back. Without sales of yours yet: how many sell a day here.
-- (Second answer: true when it's worth a look.)
local LATE = 3600
local function upText(id)
  local TR = ns.MarginTrades
  if not TR then return nil end
  local up = TR.upFor(id)
  local start = up and grey("up " .. TR.span(up)) or ""
  local function with(t) return start == "" and t or start .. grey(" \194\183 ") .. t end
  local back, of = TR.returns(id)
  if back then return with(S("goldHi") .. "came back " .. back .. " of the last " .. of .. " times|r"), true end
  local usual, n = TR.usual(id)
  if usual and n >= 2 and up and up > usual * 2 and up - usual > LATE then return with(S("goldHi") .. "longer than usual, yours sell in " .. TR.span(usual) .. "|r"), true end
  if usual then return with(grey((n >= 2 and "yours usually sell in " or "your last one sold in ") .. TR.span(usual))) end
  local h = IT.hist(id)
  local a = h and h.sold and h.sold >= 1 and grey("~" .. commas(h.sold) .. " sell a day here") or nil
  return a and with(a) or start ~= "" and start or nil
end
-- Each item's share sold and how long it took, the most gold first; how many sold and ended in all (nil: nothing yet).
local function howTheyDo()
  local list, sold, of = {}, 0, 0
  for _, x in pairs(ns.MarginTrades and ns.MarginTrades.stats() or {}) do
    list[#list + 1] = x
    sold, of = sold + x.sold, of + x.sold + x.back
  end
  if #list == 0 then return nil end
  table.sort(list, function(a, b)
    if a.gold ~= b.gold then return a.gold > b.gold end
    if a.back ~= b.back then return a.back > b.back end
    return a.id < b.id
  end)
  local rows = {}
  for i, x in ipairs(list) do
    local all = x.sold + x.back
    local few = x.sold * 2 < all
    local usual, n = ns.MarginTrades.usual(x.id)
    local rest = few and (x.sold == 0 and (all > 1 and "all came back" or "came back") or "the rest came back") or usual and (n > 1 and "about " or "in ") .. ns.MarginTrades.span(usual) .. (n > 1 and all > 1 and " each" or "") or nil
    rows[i] = { icon = icon(x.id), item = itemId(x.id), name = IT.colored(x.id),
      sub = (few and S("goldHi") or WHITE) .. commas(x.sold) .. " of " .. commas(all) .. "|r" .. grey(" sold" .. (rest and " \194\183 " .. rest or "")),
      value = x.gold > 0 and GREEN .. "+" .. coins(x.gold) .. "|r" or "", part = x.sold > 0 and x.sold / all * 0.96 or nil, go = function() openItem(x.id, "market") end }
  end
  return rows, sold, of
end
HB.add("auctions", { key = "auctions", label = "Auctions", feature = "ah", build = function(p)
  p.h = head(p)
  local y = p.top + 56
  p.mine = HB.panel(p, 0, y, PW, 32 + 5 * HB.TALL + 8, "Your auctions")
  p.L = HB.rows(p.mine, { n = 5, valueW = 100, midW = 90, tall = true, empty = "Shows after your next visit to the auction house." })
  y = y + p.mine.h + GAP
  p.sold = HB.panel(p, 0, y, PW, PH - y, "Sold lately")
  p.D = HB.rows(p.sold, { valueW = 100, tall = true, empty = "Sales show here once you take their gold from the mail." })
end, refresh = function(p, _, fresh)
  local s = ns.MarginUndercut.snapshot()
  local gold, n, unknown = 0, 0, 0
  if ns.MarginMail and ns.MarginMail.onWay then gold, n, unknown = ns.MarginMail.onWay() end
  p.h.set("Auctions", s and s.at and ("As of your last visit, " .. HOME.agoFull(s.at)) or "This character's auctions and sales",
    (n or 0) > 0 and (gold > 0 and (GREEN .. "+" .. coins(gold) .. "|r") or plural(n, "sale", "sales")) or s and (s.mail or 0) > 0 and (GREEN .. "+" .. coins(s.mail) .. "|r") or "",
    (n or 0) > 0 and ("on the way to your mail" .. (gold > 0 and (unknown or 0) > 0 and (", " .. unknown .. " more") or "")) or s and (s.mail or 0) > 0 and "waiting in the mail" or "")
  local rows = {}
  for i, e in ipairs(s and s.list or {}) do   -- (undercut first, then the ones worth a look, then the most gold)
    local sub, look = upText(e[1])
    rows[#rows + 1] = { at = e[4] == 1 and 1 or look and 2 or 3, worth = (e[2] or 0) * (e[3] or 0), n = i, icon = icon(e[1]), item = itemId(e[1]), name = IT.colored(e[1]) .. grey("  x" .. e[2]), sub = sub,
      mid = e[4] == 1 and (RED .. "undercut|r") or e[4] == 0 and grey("cheapest") or "", value = coins(e[3]), go = function() openItem(e[1], "market") end }
  end
  p.L.emptyText = s and s.at and ((s.listed or 0) == 0 and "No auctions listed." or (s.listed .. " listed. Each one shows after your next visit.")) or "Shows after your next visit to the auction house."
  set(p.mine.note, s and s.at and ((s.listed or 0) .. " listed" .. ((s.under or 0) > 0 and (" \194\183 " .. RED .. s.under .. " undercut|r") or "") .. (#rows > #p.L.rows and " \194\183 scroll" or "")) or "")
  table.sort(rows, function(a, b)
    if a.at ~= b.at then return a.at < b.at end
    if a.worth ~= b.worth then return a.worth > b.worth end
    return a.n < b.n
  end)
  p.L.set(rows, not fresh)
  local how, sold, of = howTheyDo()
  if how then
    set(p.sold.label, "HOW THEY DO FOR YOU, LAST 30 DAYS")
    set(p.sold.note, WHITE .. commas(sold) .. " of " .. commas(of) .. "|r sold" .. (#how > #p.D.rows and " \194\183 scroll" or ""))
    p.D.set(how, not fresh)
    return
  end
  set(p.sold.label, "SOLD LATELY")   -- (nothing sold or come back since Margin keeps this)
  set(p.sold.note, "")
  rows = {}
  local sales = (gdb() or {}).sales
  for i = #(type(sales) == "table" and sales or {}), 1, -1 do   -- "time,ruleset,market,item,qty,each"
    local at, id, q, one = tostring(sales[i]):match("^(%d+),[^,]*,[^,]*,([^,]+),(%d+),(%d+)")
    id = tonumber(id) or IT.idOf(id)   -- (until 12/29/2026 they were saved by name)
    if at and id and #rows < 30 then
      q, one = tonumber(q), tonumber(one)
      rows[#rows + 1] = { icon = icon(id), item = itemId(id), name = IT.colored(id) .. (q > 1 and grey("  x" .. q) or ""), sub = grey(HOME.agoFull(tonumber(at))), value = coins(one * q),
        go = function() openItem(id, "market") end }
    end
  end
  p.D.set(rows, not fresh)
end })

local SRC = { { "gather", "Herbs and ore" }, { "skin", "Skinning" }, { "fish", "Fishing" }, { "mobs", "Mobs" }, { "dungeon", "Dungeons" }, { "quest", "Quests" } }
local function goldHead(p)
  local s = ns.MarginGold.summary()
  if not s then p.h.set("Gold per hour", "Starts by itself when you gather, skin or fish.", "", "") return end
  local cur = gdb().current
  p.h.set(s.zone or "Gold per hour", (s.live and ((cur and cur.paused) and "Paused at " or "") or "Last session \194\183 ") .. ns.MarginGold.clock(s.secs)
    .. (s.nodes > 0 and (" \194\183 " .. plural(s.nodes, "node", "nodes")) or ""), coins(s.rate) .. "/hr", "earned " .. coins(s.total))
end
HB.add("gold", { key = "gold", label = "Gold per hour", feature = "gold", build = function(p)
  p.h = head(p)
  local y = p.top + 56
  p.src = HB.panel(p, 0, y, HALF, 32 + 4 * HB.ROW + 8, "Where it came from")
  p.S = HB.rows(p.src, { n = 4, valueW = 110, empty = "Nothing counted yet." })
  p.day = HB.panel(p, HALF + GAP, y, HALF, 148, "Today")
  p.T = HB.rows(p.day, { n = 4, valueW = 110, empty = "Turn the gold ledger on in Settings to see your day." })
  y = y + 148 + GAP
  p.last = HB.panel(p, 0, y, PW, PH - y - 36, "Last sessions")
  p.L = HB.rows(p.last, { valueW = 90, midW = 80, more = p.last.note, empty = "Finished sessions show here." })
  p.pause = bottomButton(p, "Pause", function() ns.MarginGold.togglePause() HB.refresh() end)
  p.new = bottomButton(p, "New session", function() ns.MarginGold.endSession(" (new session started)") HB.refresh() end, false, p.pause)
  p.win = bottomButton(p, "Small window", function() ns.MarginGold.show() end, false, p.new)
  p.code = bottomButton(p, "Session code", function() ns.MarginGold.copyCode() end, false, p.win)
end, tick = goldHead, refresh = function(p, _, fresh)
  goldHead(p)
  local d = gdb()
  local s = d.current or d.history[#d.history]
  local rows = {}
  if s and (s.money or 0) > 0 then rows[1] = { name = "Coins", value = coins(s.money) } end
  for _, x in ipairs(SRC) do
    local c = s and type(s.by) == "table" and s.by[x[1]] or 0
    if c > 0 then rows[#rows + 1] = { name = x[2], value = coins(c) } end
  end
  p.S.set(rows, not fresh)
  rows = {}
  if ns.MarginLedger and ns.MarginUI.on("ledger") and (not ns.MarginLedger.on or ns.MarginLedger.on()) then
    local up, down = 0, 0
    for _, c in pairs(ns.MarginLedger.totals(1).bySource) do if c > 0 then up = up + c else down = down + c end end
    rows = { { name = "Earned", value = coins(up) }, { name = "Spent", value = down < 0 and (RED .. "-" .. coins(-down) .. "|r") or coins(0) }, { name = "In all", value = ns.MarginLedger.signed(up + down) } }
    set(p.day.note, "all characters")
  else set(p.day.note, "") end
  p.T.set(rows, not fresh)
  rows = {}
  for i = #d.history, 1, -1 do
    local x = ns.MarginGold.statsOf(d.history[i])
    rows[#rows + 1] = { name = x.zone or "?", sub = ns.MarginGold.clock(x.secs) .. (x.start and (" \194\183 " .. ns.MarginUI.dateText(x.start)) or ""), mid = ns.MarginGold.coinsRound(x.total), value = grey(ns.MarginGold.coinsRound(x.rate) .. "/hr") }
  end
  p.L.set(rows, not fresh)
  p.pause:SetLabel(d.current and d.current.paused and "Resume" or "Pause")
  for _, b in ipairs({ p.pause, p.new }) do if d.current then b:Enable() b:SetAlpha(1) else b:Disable() b:SetAlpha(0.45) end end
end })

-- Today's AH Ledger (Zach, 12/28/2026: "exactly what you've spent on the AH today and what you've earned", then "One bar, but
-- stylize it a bit"): one bar, green for what came in and red for what went out, each fading in from its end. The one that's
-- ahead is an arrow pushing into the other, so which way it points says how the day went. Today only, on purpose: longer is
-- for the website ("too cluttered in the addon").
local BAR_H, BAR_TIP, BAR_GAP = 22, 11, 3
local function pushBar(panel, y)
  local wide, b = PW - 26, { at = false }
  local f = CreateFrame("Frame", nil, panel)
  f:SetSize(wide, BAR_H)
  f:SetPoint("TOPLEFT", 13, -y)
  local function piece(file)
    local t = f:CreateTexture(nil, "ARTWORK")
    if file then t:SetTexture(ns.MarginUI.MEDIA .. file) t:SetSize(BAR_TIP, BAR_H) else t:SetColorTexture(1, 1, 1, 1) t:SetHeight(BAR_H) end
    return t
  end
  local came, went, point, notch = piece(), piece(), piece("ButtonTip"), piece("ButtonNotch")
  local none = text(panel, 12, "grey", "CENTER")   -- a day without either yet
  none:SetPoint("CENTER", f, "CENTER", 0, 0)
  none:SetText("Nothing bought or sold yet today")
  local function shade(t, key, left)   -- faint at its own end, full where they meet
    local r, g, c = ns.MarginUI.rgb(key)
    if t.SetGradient and CreateColor then
      local far, near = CreateColor(r, g, c, 0.12), CreateColor(r, g, c, 1)
      t:SetGradient("HORIZONTAL", left and far or near, left and near or far)
    else t:SetVertexColor(r, g, c, 0.6) end
  end
  ns.MarginUI.onTheme(function() shade(came, "pos", true) shade(went, "neg", false) end)
  local function put(t, x, w)
    t:ClearAllPoints()
    t:SetPoint("TOPLEFT", x, 0)
    if w then t:SetWidth(math.max(1, w)) end
  end
  local function draw(share)   -- where they meet, 0 to 1 of the width; ahead: the side that has more
    b.at = share
    local ahead = b.ahead
    local x = math.floor(wide * share + 0.5)
    local one = share <= 0 or share >= 1
    came:SetShown(share > 0) went:SetShown(share < 1) point:SetShown(not one) notch:SetShown(not one)
    if one then put(came, 0, wide) put(went, 0, wide) return end
    x = math.max(2 * BAR_TIP, math.min(wide - 2 * BAR_TIP, x))
    local from = x - math.floor(BAR_TIP / 2)
    point:SetVertexColor(ns.MarginUI.rgb(ahead and "pos" or "neg", 1))
    notch:SetVertexColor(ns.MarginUI.rgb(ahead and "neg" or "pos", 1))
    if ahead then   -- green points right, into red's notch
      point:SetTexCoord(0, 1, 0, 1) notch:SetTexCoord(0, 1, 0, 1)
      put(came, 0, from) put(point, from) put(notch, from + BAR_GAP) put(went, from + BAR_GAP + BAR_TIP, wide - from - BAR_GAP - BAR_TIP)
    else
      point:SetTexCoord(1, 0, 0, 1) notch:SetTexCoord(1, 0, 0, 1)
      put(came, 0, from - BAR_GAP) put(notch, from - BAR_GAP) put(point, from) put(went, from + BAR_TIP, wide - from - BAR_TIP)
    end
  end
  function b.set(up, down, fresh)   -- from the middle to its place when the page opens, from where it was after that
    f:SetShown(up > 0 or down > 0)
    none:SetShown(up <= 0 and down <= 0)
    if up <= 0 and down <= 0 then b.at = false return end
    local to = up / (up + down)
    b.ahead = up >= down
    if b.at == to and not fresh then return end
    ns.MarginUI.tween("ahbar", (fresh or not b.at) and 0.5 or b.at, to, 0.35, draw)
  end
  return b
end
local FEES = { fee = { "Deposit on 1 auction", "Deposits on %d auctions" }, cancel = { "Fee for 1 cancel", "Fees for %d cancels" },
  back = { "1 bid back, outbid", "%d bids back, outbid" }, other = { "Other gold spent there", "Other gold spent there" } }
HB.add("gold", { key = "ahday", label = "AH today", feature = "ledger", build = function(p)
  p.h = head(p)
  local y = p.top + 56
  local w = HB.panel(p, 0, y, PW, 92)
  p.sum = w
  w.a, w.b = text(w, 10, "label"), text(w, 10, "label", "RIGHT")
  ns.MarginUI.sectionLabel(w.a, 10) ns.MarginUI.sectionLabel(w.b, 10)
  w.a:SetPoint("TOPLEFT", 13, -12) w.b:SetPoint("TOPRIGHT", -13, -12)
  w.a:SetText("EARNED") w.b:SetText("SPENT")
  w.up, w.down = text(w, 20), text(w, 20, nil, "RIGHT")
  w.up:SetPoint("TOPLEFT", 13, -27) w.down:SetPoint("TOPRIGHT", -13, -27)
  w.bar = pushBar(w, 92 - 13 - BAR_H)
  y = y + 92 + GAP
  p.sold = HB.panel(p, 0, y, HALF, PH - y - 28, "Sold")
  p.S = HB.rows(p.sold, { valueW = 84, empty = "Sales show here once you take their gold from the mailbox." })
  p.got = HB.panel(p, HALF + GAP, y, HALF, PH - y - 28, "Bought")
  p.B = HB.rows(p.got, { valueW = 84, empty = "Nothing bought or posted yet." })
  p.way = text(p, 12, "grey")
  p.way:SetPoint("BOTTOMLEFT", 3, 4)
end, show = function() return ns.MarginLedger ~= nil and (not ns.MarginLedger.on or ns.MarginLedger.on()) end,
refresh = function(p, _, fresh)
  local t = ns.MarginLedger.ahToday()
  p.h.set("Today's AH Ledger", ns.MarginUI.dateText(time()) .. (t.chars > 1 and " \194\183 " .. plural(t.chars, "character", "characters") or ""),
    t.chars > 0 and ns.MarginLedger.signed(t.earned - t.spent) or "", t.chars > 0 and (t.earned >= t.spent and "ahead today" or "behind today") or "")
  set(p.sum.up, (t.earned > 0 and GREEN or WHITE) .. coins(t.earned) .. "|r")
  set(p.sum.down, (t.spent > 0 and RED or WHITE) .. coins(math.max(0, t.spent)) .. "|r")
  p.sum.bar.set(math.max(0, t.earned), math.max(0, t.spent), fresh)
  -- one line an item; the mouse over it: each time, the newest first
  local function each(x, sign)
    return function(tip)
      tip:SetText(x.m or x.i and IT.name(x.i) or "", 1, 1, 1)
      for _, y in ipairs(x.t or {}) do
        tip:AddDoubleLine(date("%I:%M %p", y[1]):gsub("^0", "") .. grey((x.k == "sale" or x.k == "buy") and " \194\183 " .. y[2] or ""), coins(sign * y[3]), 1, 1, 1, 1, 1, 1)
      end
      if x.n > #(x.t or {}) then tip:AddLine(grey("and " .. x.n - #x.t .. " more")) end
    end
  end
  local function item(x, sign)
    local name = x.m and x.i and select(2, IT.name(x.i)) and (QUALITY[select(2, IT.name(x.i))] or WHITE) .. x.m .. "|r" or x.i and IT.colored(x.i) or WHITE .. (x.m or "Something the game didn't name") .. "|r"
    return { icon = x.i and IT.iconFor(x.i) or nil, name = name, sub = "x" .. x.q, value = coins(sign * x.g), tip = each(x, sign), go = x.i and function() IT.showItem(x.i) end or nil }
  end
  local rows = {}
  for _, x in ipairs(t.sold) do rows[#rows + 1] = item(x, 1) end
  if t.soldBefore ~= 0 then rows[#rows + 1] = { name = grey("Earlier today, not listed"), value = coins(t.soldBefore) } end
  p.S.set(rows, not fresh)
  rows = {}
  for _, x in ipairs(t.bought) do rows[#rows + 1] = item(x, -1) end
  for _, x in ipairs(t.fees) do
    local f = FEES[x.k] or FEES.other
    rows[#rows + 1] = { name = grey(x.n == 1 and f[1] or f[2]:format(x.n)), value = (x.g > 0 and GREEN .. "+" or "") .. coins(math.abs(x.g)) .. (x.g > 0 and "|r" or ""), tip = nil }
  end
  if t.boughtBefore ~= 0 then rows[#rows + 1] = { name = grey("Earlier today, not listed"), value = coins(t.boughtBefore) } end
  p.B.set(rows, not fresh)
  set(p.sold.note, t.sales > 0 and plural(t.sales, "sale", "sales") .. ", after the cut" or "")
  set(p.got.note, t.buys > 0 and plural(t.buys, "purchase", "purchases") or "")
  local gold, n, unknown = 0, 0, 0
  if ns.MarginMail and ns.MarginMail.onWay then gold, n, unknown = ns.MarginMail.onWay() end
  set(p.way, n == 0 and "" or gold > 0 and "On its way to your mailbox, not counted yet: " .. WHITE .. coins(gold) .. "|r" .. (unknown > 0 and " or more" or "") .. " from " .. plural(n, "sale", "sales")
    or plural(n, "sale is", "sales are") .. " on the way to your mailbox")
end })

HB.add("gold", { key = "ledger", label = "Ledger", feature = "ledger", build = function(p)
  p.h = head(p)
  p.span = 7
  p.days = HB.panel(p, 0, p.top + 56, PW, 142, "Each day")
  p.bars = {}
  for i = 1, 30 do
    local b = p.days:CreateTexture(nil, "ARTWORK")
    local l = text(p.days, 11, "grey", "CENTER")
    p.bars[i] = { b, l }
  end
  local y = p.top + 56 + 142 + GAP
  p.up = HB.panel(p, 0, y, HALF, PH - y - 28, "Earned")
  p.U = HB.rows(p.up, { valueW = 110, empty = "Nothing yet." })
  p.down = HB.panel(p, HALF + GAP, y, HALF, PH - y - 28, "Spent")
  p.W = HB.rows(p.down, { valueW = 110, empty = "Nothing yet." })
  p.sw = HB.link(p, "", function() p.span = p.span == 7 and 30 or 7 HB.refresh(true) end)
  p.sw:SetPoint("BOTTOMLEFT", 3, 2)
  p.off = HB.link(p, "Turn off and clear", function() ns.MarginLedger.command("off") HB.refresh() end)
  p.off:SetPoint("BOTTOMRIGHT", -3, 2)
end, show = function() return ns.MarginLedger ~= nil and (not ns.MarginLedger.on or ns.MarginLedger.on()) end,
refresh = function(p, _, fresh)
  local LG = ns.MarginLedger
  local t = LG.totals(p.span)
  p.h.set(p.span == 7 and "This week" or "This month", ns.MarginUI.dateText(time() - (p.span - 1) * 86400) .. " to " .. ns.MarginUI.dateText(time())
    .. " \194\183 " .. plural(t.chars, "character", "characters"), t.chars > 0 and LG.signed(t.total) or "", t.chars > 0 and "in all" or "")
  p.sw.text:SetText(p.span == 7 and "Show 30 days" or "Show 7 days")
  ns.MarginUI.refit(p.sw)
  -- the days, oldest first: green up, red down, all as tall as the busiest
  local ledger, sums, top = (gdb() or {}).ledger or {}, {}, 1
  for i = 1, p.span do
    local sum = 0
    for _, row in pairs(ledger[date("%Y-%m-%d", time() - (p.span - i) * 86400)] or {}) do for _, c in pairs(row) do sum = sum + c end end
    sums[i] = sum
    top = math.max(top, math.abs(sum))
  end
  local w = (PW - 40) / p.span
  for i, b in ipairs(p.bars) do
    local on = i <= p.span
    b[1]:SetShown(on and sums[i] ~= 0)
    b[2]:SetShown(on and (p.span == 7 or i == 1 or i == p.span))
    if on then
      b[1]:ClearAllPoints()
      b[1]:SetPoint("BOTTOM", p.days, "BOTTOMLEFT", 20 + (i - 0.5) * w, 26)
      b[1]:SetSize(p.span == 7 and 40 or 12, math.max(2, math.abs(sums[i]) / top * 78))
      b[1]:SetColorTexture(ns.MarginUI.rgb(sums[i] >= 0 and "pos" or "neg", 1))
      b[2]:ClearAllPoints()
      b[2]:SetPoint("BOTTOM", p.days, "BOTTOMLEFT", 20 + (i - 0.5) * w, 9)
      set(b[2], i == p.span and "Today" or p.span == 7 and date("%a", time() - (p.span - i) * 86400) or ns.MarginUI.dateText(time() - (p.span - i) * 86400):sub(1, 5))
    end
  end
  local up, down = {}, {}
  for _, s in ipairs(LG.SOURCES) do
    local c = t.bySource[s[1]] or 0
    if c > 0 then up[#up + 1] = { name = s[2], value = coins(c) } elseif c < 0 then down[#down + 1] = { name = s[2], value = coins(-c) } end
  end
  p.U.set(up, not fresh)
  p.W.set(down, not fresh)
end })

-- ================================================================ Settings: the settings window's own pages, in here
HB.add("settings", { key = "settings", label = "Settings", build = function(p) ns.MarginSettings.embed(p) end,
  refresh = function(p, group, fresh)
    if fresh and group then ns.MarginSettings.pick(group) end
    if fresh then ns.MarginSettings.layoutTabs() ns.MarginSettings.freshText() ns.MarginSettings.refresh() end
  end })

-- ================================================================ everything that opened the old home window opens this one
function HB.find(words)
  HB.open("home")
  local box = HB.pages.home.frame.search
  box:SetText(words or "")
  if C_Timer and C_Timer.After then C_Timer.After(0, function() if box:IsVisible() then box:SetFocus() end end) else box:SetFocus() end
end
HOME.refresh, HOME.layout = function() HB.refresh() end, function() HB.refresh() end
HOME.toggle, HOME.find, HOME.pickHouse, HOME.prebuild = HB.toggle, HB.find, HB.pickHouse, HB.prebuild
HOME.tick = function() end
IT.showItem = function(id) openItem(id, "market") end
IT.showMoves = function() HB.open("moves") end
IT.showDungeons = function() HB.open("dungeons") end
IT.showRoutes = function() HB.open("routes") end
IT.close = function() end
