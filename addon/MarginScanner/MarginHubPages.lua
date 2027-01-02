-- Margin Tools 2.0: the pages (MarginHub.lua is the window they sit in). Each one reads what the rest of the addon
-- already works out: prices from MarginItems and MarginAuction, sessions from MarginGold, and so on.

local ns = select(2, ...)   -- Margin Tools' own table: what the files share, so none of it is global
local HB = ns.MarginHub
local HOME, IT = ns.MarginHome, ns.MarginItems
local text, coins, S = HB.text, HB.coins, HB.S
local PW, PH, GAP = HB.PW, HB.PH, HB.GAP
local HALF = (PW - GAP) / 2
local WHITE = "|cffffffff"
local QUALITY = ns.MarginUI.QUALITY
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
local MINE, DEALS = 3, 4   -- the most rows of the list on top: your crafts, flips that sell every day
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
local function pageButton(p, label, go, main)   -- one of the page's own (p.h.acts places them)
  local b = HB.button(p, label, go, main)
  b:Show()
  return b
end
local head = HB.head
-- A page with nothing on it yet: what's missing in big words, what to do about it, and the best thing to start with right now
-- (Zach, 01/01/2027: "empty pages say something"). say{ title, line, label, name, value, unit, art or route, buttons = { { word, go }, ... } }; say(nil): gone.
function HB.nothing(p, y)
  local n = CreateFrame("Frame", nil, p)
  n:SetPoint("TOPLEFT", 0, -y)
  n:SetSize(PW, 190)
  n.title = text(n, 24, "white")
  n.title:SetPoint("TOPLEFT", 1, 0)
  n.line = text(n, 13)
  n.line:SetPoint("TOPLEFT", 1, -40)
  n.line:SetWidth(560)
  n.line:SetWordWrap(true)
  n.label = text(n, 12, "grey")
  n.label:SetPoint("TOPLEFT", 1, -92)
  n.name = text(n, 18, "white")
  n.name:SetPoint("TOPLEFT", 1, -110)
  n.value = text(n, 13)
  n.value:SetPoint("BOTTOMLEFT", n.name, "BOTTOMRIGHT", 12, 1)
  n.buttons = {}
  for i = 1, 2 do
    local b = HB.button(n, "", function() local x = n.buttons[i].x if x then x[2]() end end)
    b.x, b.word = false, ""
    n.buttons[i] = b
  end
  ns.MarginUI.after(n.buttons[2], n.buttons[1])
  function n.say(x)
    n:SetShown(x ~= nil)
    local art, route = x and x.art or false, x and x.route or false   -- (behind the whole page: the place itself)
    if art ~= (p.bandArt or false) or route ~= (p.bandRoute or false) then
      p.bandArt, p.bandRoute, p.bandWhole = art, route, (art or route) and true or false
      HB.band()
    end
    if not x then return end
    set(n.title, x.title)
    set(n.line, x.line)
    set(n.label, x.name and x.label or "")
    set(n.name, x.name or "")
    set(n.value, x.value and x.value .. (x.unit and " " .. x.unit or "") or "")
    n.buttons[1]:SetPoint("TOPLEFT", 0, x.name and -148 or -84)
    for i, b in ipairs(n.buttons) do
      local w = x.buttons and x.buttons[i]
      b.x = w or false
      b:SetShown(w ~= nil)
      if w and b.word ~= w[1] then b.word = w[1] b:SetLabel(w[1]) ns.MarginUI.fit(b, b.text, 34, 60) end
    end
  end
  n:Hide()
  return n
end

-- ================================================================ what several pages share, and your auction house
-- The middle of where a route runs, as parts of its zone's map.
local function middle(r)
  if not r then return end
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
-- shows a zone, or nothing for a zone the game has no map of (without one: gone); with a route and a zoom it shows the part the route runs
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
  return function(map, route, zoom, x, w, h)   -- x, w, h: another place and size than it started with
    if x then left, W, tall = x, w, h end
    local key = map and (route and route.id or map) .. " " .. math.floor(left) .. " " .. math.floor(W) .. " " .. math.floor(tall) or nil
    if not map then
      if shown then for _, t in ipairs(tiles) do t:Hide() end end
      shown, used = false, 0
      return false
    end
    if shown == key then return used > 0 end
    shown, used = key, 0
    pcall(function()
      local L = C_Map.GetMapArtLayers(map)[1]
      local k = W / L.layerWidth * (zoom or 1)
      local wide, high = L.layerWidth * k, L.layerHeight * k
      local fx, fy = middle(route)
      -- the route's middle right of the card's, where nothing is written, but never past the map's edge
      off = fx and math.max(0, math.min(wide - W, fx * wide - W * 0.7)) or 0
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
HB.zoneArt, HB.best = zoneArt, best
-- The next route up: its picture fades in from the right, as on the home cards.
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
  c.ask = text(c, 12, "label")
  ns.MarginUI.sectionLabel(c.ask, 12)
  c.go = false
  c:SetScript("OnEnter", function(self) self.hot:Show() end)
  c:SetScript("OnLeave", function(self) self.hot:Hide() end)
  c:SetScript("OnHide", function(self) self.hot:Hide() end)
  c:SetScript("OnClick", function(self) if self.go then ns.MarginUI.click() HB.open(go, self.go) end end)
  return c
end
function HB.onArt(name) return tostring(name or "") end   -- (the softer rarity colours read on a picture as they are)
local function routeById(id) for _, r in ipairs(ns.MarginRoutes or {}) do if r.id == id then return r end end end
local function routeName(r) return r.zone .. (r.prof == "Mining" and " ore" or " herbs") end
HB.routeName, HB.routeById, HB.house, HB.market = routeName, routeById, house, market
function HB.named(name, q) return (QUALITY[q or 1] or WHITE) .. tostring(name or "") .. "|r" end   -- (in its rarity's colour)
-- One of an item at the vendor who always has it, else at your auction house (second: the vendor's price, if it's that one).
local function priceOf(id)
  local sold = ns.MarginVendor and ns.MarginVendor.from(id)
  return sold or ns.MarginAuction.normal and ns.MarginAuction.normal(id), sold
end
HB.priceOf = priceOf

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
-- Where the full name doesn't fit (Zach, 12/29/2026): "SM: Cathedral".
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

-- ---- picking your auction house
HB.add("prices", { key = "house", hidden = true, build = function(p)
  p.h = head(p)
  p.box = HB.panel(p, 0, p.top + 58, PW, 180, "Auction houses")
  p.L = HB.rows(p.box, { n = 5, valueW = 120, empty = "This copy has no auction prices yet. Update Margin Tools to get them." })
  p.hint = text(p, 13, "grey")
  p.hint:SetPoint("TOPLEFT", 3, -p.top - 252)
  p.keep = pageButton(p, "Keep current", function() HB.go("home") end)
  p.h.acts({ p.keep })
end, refresh = function(p)
  local d = gdb()
  local mine = ns.MarginHouse and ns.MarginHouse.houseForMe and ns.MarginHouse.houseForMe()
  local faction = UnitFactionGroup and UnitFactionGroup("player")
  p.h.set("Your auction house", "Margin prices everything at the one you pick.")
  set(p.box.note, faction or "")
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
local function worthADay(c) return c[2] * ((c[10] or -1) >= 0 and math.min(math.max(c[10], 1), 100) or 5) end   -- profit, and how many sell: what both lists go by, and their bars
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
            local one = IT.own(m[1]) and 0 or matCost(m[1])   -- (what nobody can sell you: no price, and the row says so)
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
    for _, c in ipairs(list) do c.score = worthADay(c) end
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
local function toList(c, n, many)   -- a craft's materials for n of it onto the shopping list
  if not (c and c[9] and ns.MarginShop) then return false end
  local buy, one = {}, {}
  for _, m in ipairs(c[9]) do if (m[1] or 0) > 0 then buy[#buy + 1], one[#one + 1] = { m[1], m[3] * n }, { m[1], m[3] } end end
  ns.MarginShop.addTable({ make = (c[6] or 0) > 0 and { { c[6], n, c[1], r = { many = many or nil, mats = one } } } or {}, buy = buy })
  return true
end
local function adder(p, c)   -- the picked craft's second button: one more of it on the list with each click
  if not (c[9] and #c[9] > 0 and ns.MarginUI.on("ah")) then return end
  local made = ns.MarginRequests and ns.MarginRequests.matsOf and ns.MarginRequests.matsOf(c[6]) or nil
  local key = c[6] or c[1]
  local n = p.added[1] == key and p.added[2] or 0
  return { n > 0 and "Added " .. n or "Add to list", function()
    if toList(c, 1, made and made.many) then p.added = { key, n + 1 } HB.refresh() end
  end }
end
HB.adder = adder
HB.add("crafting", { key = "crafts", label = "Crafts", hero = true, build = function(p)
  local top = HB.hero(p, { unit = "profit each" })
  p.added = {}
  p.mine = HB.panel(p, 0, p.top, PW, LIST_H(MINE), "You can make, all your characters")
  p.M = top.add(HB.rows(p.mine, { valueW = 100, n = MINE, more = p.mine.note, tall = true, tail = true }))
  p.box = HB.panel(p, 0, p.top + LIST_H(1) + GAP, PW, PH - p.top - LIST_H(1) - GAP, "Best of every profession, by profit and how many sell")
  p.L = top.add(HB.rows(p.box, { valueW = 100, empty = "No craft prices for this market yet.", more = p.box.note, tall = true, tail = true }))
end, refresh = function(p, _, fresh)
  if fresh then p.added = {} end
  local mine, known = yourCrafts()
  local rows = {}
  for i, c in ipairs(mine) do
    local cd = c.cd
    local char = c.r.char
    if cd then char = not cd.me and cd.char or nil end   -- (whose cooldown it is)
    local when = cd and (cd.ready and GREEN .. "ready now|r" or "ready in " .. ns.MarginCooldowns.left(cd.readyAt - time())) or nil
    local sub = char or c[3]
    if when then sub = sub ~= "" and sub .. " \194\183 " .. when or when end
    local also = IT.alsoNeeds(c[9], 3)
    if also then sub = sub ~= "" and sub .. " \194\183 " .. also or also end
    rows[i] = { icon = icon(c[6], c[1]), item = c[6], name = (QUALITY[c[5]] or WHITE) .. c[1] .. "|r", sub = sub,
      mid = soldText(c) and grey("sells " .. soldText(c)) or "", value = GREEN .. "+" .. coins(c[2]) .. "|r", also = adder(p, c), go = function() HB.open("craft", c[6]) end }
  end
  p.M.emptyText = known > 0 and "Nothing your characters can make turns a profit at today's prices." or "Open your profession once, and what you can make shows here."
  share(p, p.mine, p.M, p.box, p.L, #rows, MINE)
  p.M.set(rows, not fresh)   -- (no bars on these two: the order is profit and how many sell, the number only profit)
  local list, full = crafts()
  rows = {}
  for _, c in ipairs(list) do
    rows[#rows + 1] = { icon = icon(c[6], c[1]), item = itemId(c[6], c[1]), name = (QUALITY[c[5]] or WHITE) .. c[1] .. "|r",
      sub = c[3] .. (c[4] > 0 and (" " .. c[4]) or "") .. (IT.alsoNeeds(c[9], 3) and " \194\183 " .. IT.alsoNeeds(c[9], 3) or ""), mid = soldText(c) and grey("sells " .. soldText(c)) or "",
      value = GREEN .. "+" .. coins(c[2]) .. "|r", also = adder(p, c), go = function() HB.open("craft", c[1]) end }
  end
  if not full and #rows > 0 then rows[#rows + 1] = { name = grey(OLD_FILE) } end
  p.L.set(rows, not fresh)
end })
HB.add("crafting", { key = "craft", tab = "crafts", hidden = true, build = function(p)
  p.h = head(p)
  p.box = HB.panel(p, 0, p.top + 58, PW, 32 + 7 * HB.ROW + 8, "Materials")
  p.L = HB.rows(p.box, { n = 7, valueW = 110, empty = "Its materials come with the next price update." })
  p.sum = HB.panel(p, 0, p.top + 58 + 229 + GAP, PW, 3 * HB.ROW + 12)
  p.T = HB.rows(p.sum, { top = 6, n = 3, valueW = 110 })
  -- how many (Zach, 12/29/2026): materials, cost and what you make are for all of them
  p.n, p.added, p.many = 1, 0, false
  p.step = HB.stepper(p, 26, function(n, thing)
    if not p.craft or thing ~= p.craft[1] then return end
    p.n, p.added = math.max(1, math.ceil(n / p.step.step)), 0
    HB.refresh()
  end)
  p.step.live = true
  p.add = pageButton(p, "Add to shopping list", function()
    if not toList(p.craft, p.n, p.many) then return end
    p.added = p.added + p.n
    HB.refresh()
  end, true)
  p.step.before(p.add, 14)
  p.price = pageButton(p, "Its price", function() if p.craft then openItem(p.craft[6], "market") end end)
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
  p.add:SetLabel(p.added > 0 and "Added " .. p.added * many or "Add " .. (n * many > 1 and n * many .. " " or "") .. "to shopping list")
  ns.MarginUI.fit(p.add, p.add.text, 34, HB.wide("Add 1000 to shopping list", 12) + 34)   -- (always as wide: the minus and plus in front of it stay under your mouse)
  if not c then p.h.set(tostring(name or ""), "Not among today's best crafts any more.", "", "") end
  p.box:SetShown(c ~= nil)
  p.sum:SetShown(c ~= nil and c[7] ~= nil)
  p.add:SetShown(c ~= nil and c[9] ~= nil and ns.MarginUI.on("ah"))
  p.step.show(p.add:IsShown())
  p.price:SetShown(c ~= nil and (c[6] or 0) > 0)
  p.h.acts({ p.add, p.price })
  if p.add:IsShown() then p.h.wide = p.h.wide + 14 + p.step.w end
  if not c then return end
  local sold = soldText(c)
  p.h.set((QUALITY[c[5]] or WHITE) .. c[1] .. "|r", c[3] .. (c[4] > 0 and (" " .. c[4]) or "") .. (sold and (" \194\183 sells " .. sold) or ""), GREEN .. "+" .. coins(c[2]) .. "|r", "profit each")
  set(p.box.note, "prices at " .. market())
  set(p.box.label, n > 1 and "Materials for " .. n * many .. (p.many and "" or " crafts") or "Materials")
  local rows = {}
  for _, m in ipairs(c[9] or {}) do
    rows[#rows + 1] = { icon = icon(m[1], m[2] or nil), item = itemId(m[1], m[2] or nil), name = m[2] or IT.name(m[1]), sub = "x" .. m[3] * n, value = (m[4] or 0) > 0 and coins(m[4] * n) or grey(IT.own(m[1]) and "can't be traded" or "no price"),
      go = (m[1] or 0) > 0 and function() openItem(m[1], "market") end or nil }
  end
  local shown = math.max(1, math.min(7, #rows))
  p.L.show(shown)
  p.box:SetHeight(32 + shown * HB.ROW + 8)
  p.sum:SetPoint("TOPLEFT", 0, -(p.top + 58 + 32 + shown * HB.ROW + 8 + GAP))
  p.L.set(rows, not fresh)
  if c[7] then
    p.T.set({ { name = "Materials in all", value = coins(c[7] * n) }, { name = "Sells for, after the auction house's cut", value = coins(c[8] * n) },
      { name = WHITE .. "You make|r", sub = IT.alsoNeeds(c[9], 3, n), value = GREEN .. "+" .. coins((c[8] - c[7]) * n) .. "|r" } })
  end
end })
-- Cooldowns and what your shopping list was for, on one tab (Zach, 12/21/2026: neither filled a page).
HB.picks("crafts", { { "Best to make", "crafts" }, { function() return ns.MarginUI.on("cds") and "Cooldowns" or "To craft" end, "yours" },
  { function() local n = ns.MarginRequests and select(2, ns.MarginRequests.inbox()) or 0 return n > 0 and "Requests " .. n or "Requests" end, "requests" } })
HB.add("crafting", { key = "yours", tab = "crafts", pick = true, label = "Cooldowns", show = function() return ns.MarginUI.on("cds") or ns.MarginUI.on("ah") end, build = function(p)
  p.h = head(p)
  p.top = p.top + 56
  local h = (PH - p.top - GAP) / 2
  p.cds = HB.panel(p, 0, p.top, PW, h, "Every character")
  p.C = HB.rows(p.cds, { valueW = 110, more = p.cds.note,
    empty = "None seen yet. Mooncloth, transmutes, the Salt Shaker and the like show here once each crafter logs in." })
  -- an account's name, typed over its line (Enter keeps it, Esc leaves it; empty goes back to "Account 2")
  local e = CreateFrame("EditBox", nil, p.cds)
  e:SetSize(180, 20)
  e:SetAutoFocus(false)
  e:SetFontObject(ChatFontNormal or GameFontHighlight)
  if ns.MARGIN_TEXT_FONT then e:SetFont(ns.MARGIN_TEXT_FONT, 13, "") end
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
  p.h.set(cds and "Cooldowns" or "To craft", cds and "What's ready on all your characters, and what's waiting to be made" or "What's waiting to be made")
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
local function routeRow(x)
  local r = x.route
  return { name = WHITE .. r.zone .. "|r", mark = r.prof == "Mining" and ORE_MARK or HERB_MARK, sub = (r.skill or 0) .. "+", mid = math.floor((ns.MarginRoute.info(r) or 0) + 0.5) .. grey(" min loop"),
    value = (x.est or 0) > 0 and perHour(x.est) or grey("no price yet"), go = function() HB.open("route", r.id) end,
    route = r, big = (x.est or 0) > 0 and coins(x.est) or nil, unit = (x.est or 0) > 0 and "an hour" or "",
    line = r.prof .. " " .. (r.skill or 1) .. "+ \194\183 a " .. math.floor((ns.MarginRoute.info(r) or 0) + 0.5) .. " minute loop",
    also = { ns.MarginRoute.running() == r and "Stop route" or "Start route", function() if ns.MarginRoute.running() == r then ns.MarginRoute.stop() else ns.MarginRoute.start(r) end HB.refresh() end } }
end
-- Herbs / Ore / Both (Zach, 12/22/2026), remembered per character: on Your nodes, and what Farm routes' picks set.
local function gatherKind()
  local s = (gdb() or {}).gatherShow
  return s and s[ns.MarginBags.who()] or nil   -- "herb", "ore", or nil for both
end
local function setKind(k)
  local d = gdb()
  if not d then return end
  d.gatherShow = d.gatherShow or {}
  d.gatherShow[ns.MarginBags.who()] = k
end
local function wanted(r, k) return not k or (r.prof == "Mining") == (k == "ore") end
-- All, Herbs and Ore are one page: what you picked last stays. All is what you can gather, both kinds with both skills.
local routeKind = gatherKind
local function kindPick(word, k, says) return { word, "routes", set = function() setKind(k) end, on = function() return routeKind() == k end, says = says } end
HB.picks("routes", { kindPick("All", nil, "All: loops for herbs and ore, best gold an hour first."), kindPick("Herbs", "herb", "Herbs: loops to farm, best gold an hour first."),
  kindPick("Ore", "ore", "Ore: loops to farm, best gold an hour first.") })
HB.picks("where", { { "All", "where" }, { "With a group", "dungeons" }, { "Alone", "farms" } })
local kindOf   -- item id -> "herb" or "ore": what the routes of each profession give
local function itemKind(id)
  if not kindOf then
    kindOf = {}
    for _, r in ipairs(ns.MarginRoutes or {}) do
      for _, m in ipairs(r.mix or {}) do kindOf[m[1]] = r.prof == "Mining" and "ore" or "herb" end
    end
  end
  if kindOf[id] == nil and C_Item and C_Item.GetItemInfoInstant then   -- not on any route: the game's own item kinds
    local _, _, _, _, _, class, sub = C_Item.GetItemInfoInstant(id)
    kindOf[id] = class == 7 and sub == 9 and "herb" or (class == 3 or class == 7 and sub == 7) and "ore" or false
  end
  return kindOf[id]
end
local function kindPicker(p)
  p.kinds = {}
  for i, c in ipairs({ { "Both" }, { "Ore", "ore" }, { "Herbs", "herb" } }) do   -- (placed from the right edge)
    local b = HB.pick(p, c[1])
    b.kind = c[2] or false
    b:SetScript("OnClick", function(self)
      if not gdb() or (gatherKind() or false) == self.kind then return end
      ns.MarginUI.click()
      setKind(self.kind or nil)
      HB.open(HB.current())
    end)
    if i == 1 then b:SetPoint("TOPRIGHT", 0, -1) else ns.MarginUI.before(b, p.kinds[i - 1]) end
    p.kinds[i] = b
  end
end
local function showKind(p)
  local k = gatherKind() or false
  for _, b in ipairs(p.kinds) do
    b.pick(b.kind == k)
  end
  return k
end
-- With Herbalism or Mining, the list is what your skill can farm, and the next route that pays better than all of those is
-- on top, with how many points it takes (from the website, Zach, 12/28/2026). Without either: every route, as before.
local NEXT_H = 80
local function bySkill(all, kind)   -- of every route (kind: only "herb" or "ore"): what you can farm (nil without a skill for what's picked), and the next one up
  local can, best, up, known = {}, 0, nil, false
  local skills = { Herbalism = ns.MarginLoop.skill("Herbalism") or false, Mining = ns.MarginLoop.skill("Mining") or false }
  for _, x in ipairs(all) do
    local r = x.route
    local sk = skills[r.prof]
    if sk and wanted(r, kind) then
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
    if sk and wanted(r, kind) and (r.skill or 0) > sk and (x.est or 0) > best then
      local more = r.skill - sk
      if not up or more < up.more then up = { x = x, more = more } end
    end
  end
  return can, up
end
HB.bySkill, HB.routeRow = bySkill, routeRow
HB.add("gathering", { key = "routes", label = "Farm routes", hero = true, feature = "gather", build = function(p)
  local top = HB.hero(p, { unit = "an hour", open = "See the loop", up = true })
  local c = answerCard(p, NEXT_H, "route")
  p.next = c
  c.zone = zoneArt(c, PW - PIC_W, PIC_W, false, NEXT_H, "BORDER")
  c.ask:SetPoint("TOPLEFT", 13, -13)
  c.ask:SetText("Next up")
  c.mark = c:CreateTexture(nil, "OVERLAY")
  c.mark:SetSize(18, 18)
  c.mark:SetPoint("TOPLEFT", 13, -31)
  c.name = text(c, 18)
  c.name:SetPoint("LEFT", c.mark, "RIGHT", 8, 0)
  c.sub = text(c, 13)
  c.sub:SetPoint("TOPLEFT", 13, -57)
  p.box = HB.panel(p, 0, p.top, PW, PH - p.top, "Farm routes, best first")
  p.L = top.add(HB.rows(p.box, { valueW = 110, midW = 90, more = p.box.note, empty = "No routes in this copy. Update Margin Tools to get them." }))
  p.all = #p.L.rows
end, refresh = function(p, _, fresh)
  local rows = {}
  local kind = routeKind()
  local all = ns.MarginRoute.allRanked()
  local can, up = bySkill(all, kind)
  p.next:SetShown(up ~= nil)
  local y = p.top + (up and NEXT_H + GAP or 0)
  p.box:SetHeight(PH - y)
  p.box:SetPoint("TOPLEFT", 0, -y)
  p.L.show(up and math.floor((PH - y - 32 - 6) / HB.ROW) or p.all)
  if up then
    local r = up.x.route
    local c, m = p.next, r.prof == "Mining" and ORE_MARK or HERB_MARK
    c.go = r.id
    c.mark:SetTexture(m[1])
    c.mark:SetTexCoord(m[2], m[3], m[4], m[5])
    set(c.name, r.zone)
    set(c.sub, perHour(up.x.est) .. grey(" \194\183 opens at " .. r.prof .. " " .. r.skill .. ", " .. up.more .. (up.more == 1 and " point to go" or " points to go")))
    c.shade:SetShown(c.zone(r.map, r, 1.6))
  end
  local list = can and #can > 0 and can or nil
  set(p.box.label, list and "What you can farm now, best first" or "Farm routes, best first")
  for _, x in ipairs(list or all) do   -- (nothing your skill can do yet: every route of a profession you have)
    if wanted(x.route, kind) and (list or not can or ns.MarginLoop.skill(x.route.prof)) then rows[#rows + 1] = routeRow(x) end
  end
  p.L.set(rows, not fresh)
end })
-- One route (Zach's mockup, 12/21/2026): its loop on the zone's map, and what to go for. Every pick redraws the loop,
-- also while you're running it.
local LOOP_W, FOCUS_W = 384, PW - 384 - GAP
local MAP_W, MAP_H, KINDS = 358, 239, 13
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
  m.zone = zoneArt(m.art, 0, MAP_W, 0, MAP_H)
  local function spot(list, i, file, x, y, size, key, alpha)
    local t = list[i]
    if not t then t = m.top:CreateTexture(nil, "OVERLAY") t:SetTexture(ns.MarginUI.MEDIA .. file) list[i] = t end
    t:ClearAllPoints()
    t:SetPoint("CENTER", m.top, "TOPLEFT", x / 100 * MAP_W, -y / 100 * MAP_H)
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
    l:SetStartPoint("TOPLEFT", m.top, x / 100 * MAP_W, -y / 100 * MAP_H)
    l:SetEndPoint("TOPLEFT", m.top, x2 / 100 * MAP_W, -y2 / 100 * MAP_H)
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
      local e, w = (x2 - x) / 100 * MAP_W, (y2 - y) / 100 * MAP_H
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
  b.num = text(b, 13, "grey", "RIGHT")
  b.num:SetPoint("RIGHT", 0, 0)
  b.name = text(b, 13)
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
  local h = PH - top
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
    local x, y = (cx / s - m:GetLeft()) / MAP_W * 100, (m:GetTop() - cy / s) / MAP_H * 100
    return math.max(0, math.min(100, x)), math.max(0, math.min(100, y))
  end
  local function follow(m)
    if not drawn then return end
    local x, y = cursor(m)
    if (x - last[1]) ^ 2 + (y - last[2]) ^ 2 < 0.6 then return end   -- (a point about every 3 pixels)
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
    if not ns.MarginLoop.avoidShape(r.map, shape) then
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
  p.hint = text(p.box, 12, "grey", "RIGHT")
  p.hint:SetPoint("TOPRIGHT", p.map, "BOTTOMRIGHT", 0, -13)
  p.focus = HB.panel(p, LOOP_W + GAP, top, FOCUS_W, h, "Focus")
  p.all = HB.link(p.focus, "Clear", function()
    if p.route then ns.MarginLoop.pick(p.route, "focus", nil) changed() end
  end)
  p.all:SetPoint("TOPRIGHT", -13, -8)
  p.none = text(p.focus, 13, "grey")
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
  p.start = pageButton(p, "Start route", function()
    if ns.MarginRoute.running() and p.route and ns.MarginRoute.running().id == p.route.id then ns.MarginRoute.stop() elseif p.route then ns.MarginRoute.start(p.route) end
    HB.refresh()
  end, true)
  p.show = pageButton(p, "Show on map", function() if p.route then HB.showMap(p.route) end end)
  p.turn = pageButton(p, "Reverse", function()
    if p.route then ns.MarginLoop.turn(p.route) changed() end
  end)
  p.keep = pageButton(p, "Avoid an area", function() avoiding = not avoiding HB.refresh() end)
end, refresh = function(p, id, fresh)
  local r = routeById(id)
  if fresh or p.route ~= r then avoiding = nil end
  p.route, p.bandRoute = r, r or false
  if not r then HB.go("routes") return end
  local LP, ore = ns.MarginLoop, r.prof == "Mining"
  local plan, picks = LP.plan(r), LP.picks(r)
  local kinds, skill = plan and LP.kinds(r) or {}, LP.skill(r.prof)
  local pts, mins, nph = nil, ns.MarginRoute.info(r)
  if plan then pts, mins, nph = plan.pts, plan.mins, plan.nph else pts = ns.MarginRoute.unpackRoute(r).pts end
  local est
  for _, x in ipairs(ns.MarginRoute.allRanked()) do if x.route == r then est = x.est end end
  local picked = 0
  for _, k in ipairs(kinds) do if picks.focus and picks.focus[k.name] then picked = picked + 1 end end
  local stops = math.floor(#pts / 2)
  -- the skill it takes: for everything ticked, or for what's common there
  local need = 0
  for _, k in ipairs(kinds) do
    if (picked > 0 and picks.focus[k.name] or picked == 0 and k.share >= 0.1) and k.skill > need then need = k.skill end
  end
  if #kinds == 0 then need = r.skill or 0 end
  local many = ore and "veins" or "herbs"
  p.map.zone(r.map)
  p.map.draw(pts, plan and LP.stops(r), LP.avoided(r.map), ns.MarginRoute.mapSize(r.map) or { 4000, 2667 })
  for _, b in ipairs(p.len) do
    -- a zone whose whole loop is short has only the one
    b:SetShown(plan ~= nil and (r.sh ~= nil))
    b.pick((picks.full and true or false) == b.full)
  end
  set(p.hint, avoiding and "Click or draw to avoid. Click it to undo." or stops == 0 and "Nothing left: tick more"
    or plan and #LP.stops(r) > stops and "Small dots: not on this loop" or "")
  p.all:SetShown(picked > 0)
  set(p.focus.note, picked == 0 and plan and "leave empty for all" or "")
  set(p.none, plan and "" or "Picking what to go for comes with the next route update.")
  local shown = math.min(#kinds, KINDS)
  local step = math.min(24, math.floor((p.focus.h - 32 - 46) / math.max(shown, 1)))   -- (13 herbs in the Barrens still fit)
  for i, b in ipairs(p.kinds) do
    local k = kinds[i]
    b.kind = k
    b:SetShown(k ~= nil)
    if k then
      b:SetPoint("TOPLEFT", 13, -(32 + (i - 1) * step))
      b:SetHeight(step)
      b.tick:SetSize(math.min(16, step - 5), math.min(16, step - 5))
      local able = picks.all or not skill or k.skill <= skill
      b.set(able and (picked == 0 or picks.focus[k.name]) and true or false, k.name, not able and ("needs " .. k.skill) or (k.share < 0.01 and "under 1%" or math.floor(k.share * 100 + 0.5) .. "%"),
        picks.focus and picks.focus[k.name] or false)
    end
  end
  p.rule:SetShown(skill ~= nil and plan ~= nil)
  p.can:SetShown(skill ~= nil and plan ~= nil)
  p.rule:ClearAllPoints()
  p.rule:SetPoint("TOPLEFT", 13, -(38 + shown * step))
  p.rule:SetPoint("RIGHT", -13, 0)
  p.can:SetPoint("TOPLEFT", 13, -(46 + shown * step))
  p.can.set(not picks.all, "Only what I can gather", "")
  p.keep:SetLabel(avoiding and "Done" or "Avoid an area")
  p.keep:SetShown(plan ~= nil)
  p.turn:SetShown(plan ~= nil)
  local run = ns.MarginRoute.running()
  p.start:SetLabel(run and run.id == r.id and "Stop route" or "Start route")
  for _, b in ipairs({ p.start, p.keep }) do ns.MarginUI.fit(b, b.text, 34, 60) end   -- (a new label keeps the row's padding)
  p.h.acts({ p.start, p.show, p.turn, p.keep })
  -- what it pays is the number, as on the lists; without a price, how long it is
  local pays, loop = (est or 0) > 0, math.floor((mins or 0) + 0.5) .. " min a loop"
  local goes = picked > 0 and "skill " .. need .. " \194\183 " .. picked .. " of " .. #kinds .. " " .. many .. " picked" or "skill " .. need .. " gets most of it"
  local DOT = " \194\183 "
  local front = (pays and loop .. DOT or "") .. plural(stops, "stop", "stops") .. DOT
  p.h.set(routeName(r), stops == 0 and goes or HB.firstFit(p.h.room(), front .. "about " .. math.floor((nph or 0) + 0.5) .. " " .. many .. " an hour" .. DOT .. goes, front .. goes, front .. "skill " .. need),
    stops > 0 and (pays and coins(est) or loop) or "", pays and "an hour" or "")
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
  p.h = head(p)
  p.box = HB.panel(p, 0, p.top + 56, PW, 120, "Routes here")
  p.L = HB.rows(p.box, { n = 3, valueW = 110, midW = 90, empty = "No route for this zone yet. New ones come from the spots players upload." })
  p.found = HB.panel(p, 0, p.top + 56 + 120 + GAP, PW, PH - p.top - 186, "What you've found here")
  p.F = HB.rows(p.found, { valueW = 90, midW = 110, more = p.found.note, empty = "Nothing gathered here yet." })
  p.all = pageButton(p, "Everything you've gathered", function() HB.go("nodes") end)
  p.h.acts({ p.all })
end, refresh = function(p, _, fresh)
  local zone = GetZoneText and GetZoneText() or ""
  p.h.set(zone ~= "" and zone or "In this zone", "What there is to gather where you are")
  local rows = {}
  for _, x in ipairs(ns.MarginRoute.routesHere()) do rows[#rows + 1] = routeRow(x) end
  p.L.set(rows, not fresh)
  local map = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
  p.F.set(HB.nodeRows(map), not fresh)
end })
-- Your saved spots ("map,x,y,item,time"), counted by what grew there: all of them, or one zone's.
function HB.nodeRows(map, kind)   -- kind: only "herb" or "ore"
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
  table.sort(order, function(a, b) if a.n ~= b.n then return a.n > b.n end return a.id < b.id end)
  local rows = {}
  for _, e in ipairs(order) do
    local c = each(e.id)
    rows[#rows + 1] = { icon = icon(e.id), item = itemId(e.id), name = IT.colored(e.id), sub = plural(e.n, "spot", "spots") .. (not map and e.z > 1 and (" in " .. e.z .. " zones") or ""),
      mid = e.at > 0 and grey("last " .. ns.MarginUI.dateText(e.at)) or "", value = c and coins(c) or "", go = function() openItem(e.id, "market") end }
  end
  return rows
end
HB.add("gathering", { key = "nodes", tab = "here", hidden = true, label = "Your nodes", feature = "gather", build = function(p)
  kindPicker(p)
  p.box = HB.panel(p, 0, p.top, PW, PH - p.top, "Everything you've gathered")
  p.L = HB.rows(p.box, { valueW = 90, midW = 110, more = p.box.note, empty = "Herbs and ore you gather are saved here, spot by spot, and make the routes better for everyone." })
  p.none = HB.nothing(p, p.top + 24)
end, refresh = function(p, _, fresh)
  local k = showKind(p)
  local any = #HB.nodeRows(nil, nil) > 0
  p.box:SetShown(any)
  for _, b in ipairs(p.kinds) do b:SetShown(any) end
  if any then p.none.say() else
    local x = HB.bestRoute()
    p.none.say({ title = "No spots yet", line = "Every herb and ore you gather is saved here, spot by spot, and makes the routes better for everyone.", label = "Best loop for you right now",
      name = x and x.route.zone, value = x and coins(x.est), unit = "an hour", route = x and x.route, buttons = { x and { "See the loop", function() HB.open("route", x.route.id) end } or { "All loops", function() HB.go("routes") end },
        x and { "All loops", function() HB.go("routes") end } or nil } })
    return
  end
  p.L.emptyText = k and ("No " .. (k == "herb" and "herbs" or "ore") .. " gathered yet.") or "Herbs and ore you gather are saved here, spot by spot, and make the routes better for everyone."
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
function HB.busiest() local l = traded(1) return l[1] and l[1][1] end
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
  b.name = text(b, 12)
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
    set(b.name, IT.colored(x[1]))
    b:Show()
  end
  for i = #at + 1, #p.tiles do p.tiles[i].x = false p.tiles[i]:Hide() end
  return #list
end
local function marketMap() local d = gdb() return d ~= nil and d.marketMap == true end   -- (the list unless you picked the map: Zach, 12/29/2026)
local function pickMap(on) local d = gdb() if d then d.marketMap = on or nil end end
HB.picks("market", { { "Busiest", "market", set = function() pickMap(false) end, on = function() return not marketMap() end, says = "Busiest: every item that sells, most gold traded first." },
  { "Map", "market", set = function() pickMap(true) end, on = marketMap, says = "Map: the busiest items as tiles, the biggest trade the most gold." },
  { "Moved most", "moves" }, { "Watching", "watch" } })
HB.add("prices", { key = "market", label = "Market", hero = true, build = function(p)
  local top = HB.hero(p, { unit = "each" })
  p.map = CreateFrame("Frame", nil, p)
  p.map:SetPoint("TOPLEFT", 0, -p.top)
  p.map:SetSize(PW, PH - p.top)
  p.tiles, p.sig, p.list, p.listFor, p.listAt = {}, false, {}, false, 0
  p.map.about = text(p.map, 12, "grey")
  p.map.about:SetPoint("BOTTOMLEFT", 3, 4)
  p.map.about:SetText("Bigger: more gold traded a day.")
  p.map.down = text(p.map, 12, "grey", "RIGHT")
  p.map.down:SetPoint("BOTTOMRIGHT", -3, 4)
  p.map.down:SetText("down")
  p.map.up = text(p.map, 12, "grey", "RIGHT")
  p.map.up:SetText("up since yesterday")
  local a, b = p.map:CreateTexture(nil, "ARTWORK"), p.map:CreateTexture(nil, "ARTWORK")
  a:SetSize(9, 9) b:SetSize(9, 9)
  a:SetPoint("RIGHT", p.map.down, "LEFT", -5, 0)
  p.map.up:SetPoint("RIGHT", a, "LEFT", -12, 0)
  b:SetPoint("RIGHT", p.map.up, "LEFT", -5, 0)
  ns.MarginUI.onTheme(function() a:SetColorTexture(ns.MarginUI.rgb("blue", 0.6)) b:SetColorTexture(ns.MarginUI.rgb("goldDim", 0.85)) p.sig = false end)
  p.box = HB.panel(p, 0, p.top, PW, PH - p.top, "Most gold traded a day")
  p.L = top.add(HB.rows(p.box, { valueW = 96, midW = 110, spark = 96, more = p.box.note, empty = "No market prices in this copy. Update Margin Tools to get them." }))
end, refresh = function(p, _, fresh)
  local map = marketMap()
  local n = map and drawMap(p, fresh) or 0
  if map and n == 0 then map = false end   -- (no prices: the list says so)
  p.map:SetShown(map)
  p.box:SetShown(not map)
  if map then return end
  if fresh or p.house ~= house() then   -- (500 items: sorted once per visit, not every redraw)
    p.house = house()
    p.rows = {}
    for i, x in ipairs(traded(200)) do
      local id = x[1]
      local days = IT.hist(id)
      p.rows[i] = { icon = icon(id), item = itemId(id), name = IT.colored(id), mid = grey("~" .. commas(x[4]) .. " a day"), value = coins(x[5]), line10 = days and #days.line >= 2 and days.line or nil,
        line = "~" .. commas(x[4]) .. " sold a day" .. grey(" \194\183 " .. ns.MarginGold.coinsRound(x[4] * x[5]) .. grey(" changes hands")), go = function() openItem(id, "market") end }
    end
  end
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
HB.add("prices", { key = "flips", first = true, label = "Buy low", hero = true, feature = "ah", build = function(p)
  local top = HB.hero(p, { unit = "profit" })
  p.box = HB.panel(p, 0, p.top, PW, PH - p.top, "Listed well under its usual price")
  p.L = top.add(HB.rows(p.box, { valueW = 90, more = p.box.note, empty = "No good flips at this market right now.", tall = true }))
  p.daily = HB.panel(p, 0, p.top, PW, LIST_H(DEALS), DAILY)
  p.D = top.add(HB.rows(p.daily, { valueW = 90, more = p.daily.note, n = DEALS, tall = true }))
  p.less = HB.panel(p, 0, p.top + LIST_H(1) + GAP, PW, PH - p.top - LIST_H(1) - GAP, LESS)
  p.E = top.add(HB.rows(p.less, { valueW = 90, more = p.less.note, tall = true }))
end, refresh = function(p, _, fresh)
  local daily, less, at = liveFlips()
  local both = daily ~= nil and #daily > 0 and #less > 0
  p.box:SetShown(not both)
  p.daily:SetShown(both)
  p.less:SetShown(both)
  local from = daily and ("your scan, " .. (ns.MarginAuction.ago(at) or "today")) or nil
  local function label(f, t) set(f.label, t) end
  local function rowsOf(list) local r = {} for i, x in ipairs(list) do r[i] = liveRow(x) end return parts(r, function(i) return asFlip(list[i])[2] end) end
  if both then
    share(p, p.daily, p.D, p.less, p.E, #daily, DEALS)
    label(p.daily, DAILY .. " \194\183 " .. from)
    p.D.set(rowsOf(daily), not fresh)
    p.E.set(rowsOf(less), not fresh)
    return
  elseif daily then
    local list = #daily > 0 and daily or less
    label(p.box, (#list == 0 and "Listed low" or #daily > 0 and DAILY or LESS) .. " \194\183 " .. from)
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
HB.add("prices", { key = "moves", tab = "market", pick = true, label = "Moved most", hero = true, feature = "moves", build = function(p)
  local top = HB.hero(p, { unit = "since yesterday" })
  p.box = HB.panel(p, 0, p.top, PW, PH - p.top, "Moving today")
  p.L = top.add(HB.rows(p.box, { valueW = 60, more = p.box.note, empty = "Nothing moved more than it usually does since yesterday.", tall = true }))
end, refresh = function(p, _, fresh)
  local by, order = IT.moves()
  local rows = moveRows("moves")
  for i, id in ipairs(order) do   -- (the line under the name says from what to what; the price it has now stays white)
    rows[i].sub, rows[i].mid = grey("yesterday ") .. coins(by[id][1]), grey("now ") .. coins(by[id][2])
  end
  p.L.set(parts(rows, function(i) local m = by[order[i]] return math.abs(m[2] / math.max(1, m[1]) - 1) end), not fresh)
end })
HB.add("trade", { key = "de", tab = "trade", pick = true, label = "Disenchant", feature = "de", show = function() return ns.MarginDEQueue and ns.MarginDEQueue.knowsDE and ns.MarginDEQueue.knowsDE() end,
  build = function(p)
    p.h = head(p)
    p.open = pageButton(p, "Open the queue", function() ns.MarginDEQueue.open() end, true)
    p.h.acts({ p.open })
    p.h.set("Disenchant", "Goes through your bags one press at a time, and says what's worth more sold.")
    p.log = HB.panel(p, 0, p.top + 56, PW, PH - p.top - 56, "What your disenchants gave")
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

-- ---- an item: its last ten days run across the whole page, behind what you can do with it (Zach, 01/01/2027: "An item's price is
-- the page"). Move over the line for any day. A flip is the same page with its deal on top.
local EDGE, GH = 17, 196        -- how far the window goes on past the page's own sides; the chart's height
local GW = PW + 2 * EDGE
local function graph(p, box)
  local g = CreateFrame("Frame", nil, box)
  g:SetAllPoints()
  g.segs, g.areas = {}, {}
  g.dot = g:CreateTexture(nil, "OVERLAY")
  g.dot:SetTexture(ns.MarginUI.MEDIA .. "Dot")
  g.dot:SetSize(9, 9)
  g.from = text(box, 12, "grey")
  g.from:SetPoint("TOPLEFT", g, "BOTTOMLEFT", EDGE + 1, -5)
  g.to = text(box, 12, "grey", "RIGHT")
  g.to:SetPoint("TOPRIGHT", g, "BOTTOMRIGHT", -EDGE - 1, -5)
  function g.draw(pts)
    g.point(0)
    for _, s in ipairs(g.segs) do s:Hide() end
    for _, t in ipairs(g.areas) do t:Hide() end
    g.dot:Hide()
    local lo, hi
    for _, v in ipairs(pts or {}) do if v > 0 then lo, hi = math.min(lo or v, v), math.max(hi or v, v) end end
    local n = pts and #pts or 0
    if not lo or n < 2 or not g.CreateLine then return false end
    local function y(v) return hi == lo and GH / 2 or 34 + (v - lo) / (hi - lo) * (GH - 66) end
    local function x(i) return (i - 1) / (n - 1) * (GW - 2 * EDGE - 10) + EDGE + 5 end
    local k = 0
    local function piece(x1, y1, x2, y2)
      k = k + 1
      local s, t = g.segs[k], g.areas[k]
      if not s then
        s = g:CreateLine(nil, "ARTWORK")
        s:SetThickness(2)
        g.segs[k] = s
        t = g:CreateTexture(nil, "BORDER")
        g.areas[k] = t
      end
      s:SetColorTexture(ns.MarginUI.rgb("btnMain", 1))
      s:SetStartPoint("BOTTOMLEFT", g, x1, y1)
      s:SetEndPoint("BOTTOMLEFT", g, x2, y2)
      s:Show()
      if t.SetVertexOffset and t.SetGradient and CreateColor then   -- under the line: a box with its two upper corners pulled down to it
        local r, c, b = ns.MarginUI.rgb("btnHot")
        t:ClearAllPoints()
        t:SetPoint("BOTTOMLEFT", x1, 0)
        t:SetSize(math.max(1, x2 - x1), GH)
        t:SetColorTexture(1, 1, 1, 1)
        t:SetGradient("VERTICAL", CreateColor(r, c, b, 0), CreateColor(r, c, b, 0.85))
        t:SetVertexOffset(1, 0, y1 - GH)
        t:SetVertexOffset(3, 0, y2 - GH)
        t:Show()
      end
    end
    for i = 2, n do if pts[i - 1] > 0 and pts[i] > 0 then piece(x(i - 1), y(pts[i - 1]), x(i), y(pts[i])) end end
    local some = k > 0
    if some and pts[1] > 0 then piece(0, y(pts[1]), x(1), y(pts[1])) end   -- (on to the window's own edges)
    if some and pts[n] > 0 then piece(x(n), y(pts[n]), GW, y(pts[n])) end
    if pts[n] > 0 then
      g.dot:ClearAllPoints()
      g.dot:SetPoint("CENTER", g, "BOTTOMLEFT", x(n), y(pts[n]))
      g.dot:SetVertexColor(1, 1, 1, 1)   -- (white: gold is what you sold)
      g.dot:Show()
    end
    g.pts, g.x, g.y = pts, x, y
    return some, lo, hi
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
          m[1]:SetVertexColor(ns.MarginUI.rgb("navy", 1))   -- (a ring of the page's own color round it)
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
  g.tip.a, g.tip.b = text(g.tip, 12), text(g.tip, 12, "grey")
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
    local w = math.ceil(math.max(HB.wide(a, 12), HB.wide(b, 12))) + 18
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
    g.point(math.max(1, math.min(n, math.floor((at - EDGE - 5) / (GW - 2 * EDGE - 10) * (n - 1) + 1.5))))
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
local CELLS = 8   -- two rows of four facts under the chart
local function buildItem(p)
  p.bandHigh = 148
  p.icon = p:CreateTexture(nil, "ARTWORK")
  p.icon:SetSize(50, 50)
  p.icon:SetPoint("TOPLEFT", 1, -p.top - 8)
  p.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  p.name = text(p, 24, "white")
  p.name:SetPoint("TOPLEFT", 63, -p.top - 4)
  p.value = text(p, 18)
  p.value:SetPoint("TOPLEFT", 63, -p.top - 39)
  p.unit = text(p, 13)
  p.unit:SetPoint("BOTTOMLEFT", p.value, "BOTTOMRIGHT", 7, 1)
  p.chart = CreateFrame("Frame", nil, p)
  p.chart:SetPoint("TOPLEFT", -EDGE, -p.top - 84)
  p.chart:SetSize(GW, GH)
  p.g = graph(p, p.chart)
  p.key = text(p.chart, 12, "grey", "CENTER")   -- what the dots are
  p.key:SetPoint("TOP", p.g, "BOTTOM", 0, -5)
  p.key.b, p.key.s = p.chart:CreateTexture(nil, "ARTWORK"), p.chart:CreateTexture(nil, "ARTWORK")
  for _, t in ipairs({ p.key.b, p.key.s }) do t:SetTexture(ns.MarginUI.MEDIA .. "Dot") t:SetSize(8, 8) end
  p.cells = {}
  for i = 1, CELLS do
    local c = { name = text(p, 12, "grey"), value = text(p, 15, "white") }
    c.name:SetWidth(PW / 4 - 12)
    c.value:SetWidth(PW / 4 - 12)
    p.cells[i] = c
  end
  p.add = HB.button(p, "Add to list", function()
    if not (p.id and ns.MarginShop) then return end
    ns.MarginShop.addTable({ make = {}, buy = { { p.id, 1 } } })
    p.added = (p.added or 0) + 1
    HB.refresh()
  end)
  p.watch = HB.button(p, "Tell me under a price", function()
    if p.id and ns.MarginWatch and ns.MarginWatch.add(p.id) then HB.open("watch", p.id) end
  end)
  p.uses = HB.button(p, "Recipes", function() if p.id then HB.pages.usedin.tab = HB.pages.item.tab HB.open("usedin", p.id) end end)
  p.find = HB.button(p, "Search for it", function() if ns.MarginShop and p.id then ns.MarginShop.search(p.id) end end)
  p.buttons = { p.add, p.watch, p.uses, p.find }
  p.acts = HB.acts(p, p.top)
end
-- A button's word, as wide as it was: a second click never lands on the one beside it.
local function say(b, words, keep)
  if b.word == words then return end
  b.word = words
  b:SetLabel(words)
  ns.MarginUI.fit(b, b.text, 34, keep and b:GetWidth() or 60)
end
local function itemHead(p, name, value, unit, less, wide)   -- wide: what the buttons at the right take; less: the words beside the price when that leaves too little
  if ns.MARGIN_TEXT_FONT then
    local size = 24
    while size > 15 and HB.wide(name, size) > PW - 63 - 6 do size = size - 1 end
    p.name:SetFont(ns.MARGIN_TEXT_FONT, size, "")
  end
  p.name:SetWidth(PW - 63)
  set(p.name, name)
  set(p.value, value)
  set(p.unit, HB.firstFit(PW - 63 - HB.wide(value, 18) - 7 - (wide > 0 and wide + 16 or 0), unit, less or "", ""))
end
local function refreshItem(p, id, fresh, deal)
  if fresh or p.id ~= id then p.added = 0 end
  p.id = id
  say(p.add, p.added > 0 and "Added " .. p.added or "Add to list", p.added > 0)
  local normal, sure
  if ns.MarginAuction and ns.MarginAuction.normal then normal, sure = ns.MarginAuction.normal(id) end
  local h, today, was = IT.hist(id), IT.today(id), (IT.move(id))
  local price = deal and deal[6] or today
  local usual = deal and deal[7] or normal
  local shown = price or normal
  p.icon:SetTexture(icon(id, deal and deal[1]) or "Interface\\Icons\\INV_Misc_QuestionMark")
  -- what you can do with it, at the right
  p.add:SetShown(ns.MarginUI.on("ah") and (id or 0) > 0 and not ns.MarginVersions.is(id))   -- (the list buys items, not one version of a piece)
  p.watch:SetShown(p.add:IsShown() and ns.MarginWatch ~= nil and (today or normal) ~= nil)
  if p.watch:IsShown() then say(p.watch, ns.MarginWatch.entry(id) and "Watching: under " .. ns.MarginGold.coins(ns.MarginWatch.entry(id)[2]) or "Tell me under a price") end
  p.uses:SetShown((id or 0) > 0 and ns.MarginLevel ~= nil and ns.MarginLevel.uses(id) ~= nil)
  p.find:SetShown(p.add:IsShown() and AuctionHouseFrame ~= nil and AuctionHouseFrame:IsShown() == true)
  local wide = p.acts(p.buttons, true)   -- (on the line with its price)
  -- its name, what it goes for, and how that is next to what it usually goes for
  local unit, less
  if deal then
    local each = ((deal[9] or 1) > 1 and "each, " or "") .. deal[3]
    unit, less = each .. "% under its usual " .. coins(usual), each .. "% under usual"
  elseif today and usual and sure ~= "rough" then
    local pc = math.floor(math.abs(today / usual - 1) * 100 + 0.5)
    unit = pc < 1 and "its usual price" or pc .. "% " .. (today > usual and "above" or "under") .. " its usual " .. coins(usual)
    less = pc < 1 and "as usual" or pc .. "% " .. (today > usual and "above" or "under") .. " usual"
  elseif today then unit = "at " .. market()
  elseif normal then unit = (sure == "rough" and "or around that at " or "is what it usually goes for at ") .. market()
  else unit = "Not traded at " .. market() .. " lately" end
  itemHead(p, deal and ((QUALITY[deal[4]] or WHITE) .. deal[1] .. "|r") or IT.colored(id), shown and coins(shown) or "", unit, less, wide)
  local drawn, lo, hi = p.g.draw(h and h.line)
  p.chart:SetShown(drawn and true or false)
  if drawn then
    set(p.g.from, ns.MarginUI.dateText(time() - (#h.line - 1) * 86400))
    set(p.g.to, "Today" .. (was and today and (" " .. IT.pct(was, today)) or ""))
  end
  -- what you bought and sold of it: dots on the line, and its own facts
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
    if b then p.key.s:SetPoint("RIGHT", p.key, "RIGHT", -HB.wide("sold", 12) - 5, 0) else p.key.s:SetPoint("RIGHT", p.key, "LEFT", -5, 0) end
  end
  local have = ns.MarginBags and ns.MarginBags.counts and ns.MarginBags.counts(id) or 0
  local facts = {}
  local function fact(name, value) facts[#facts + 1] = { name, value } end
  local cut = ns.MarginGold.cutFor(house() or "")
  if deal then fact("Profit" .. ((deal[9] or 1) > 1 and " on all " .. commas(deal[9]) or "") .. ", after the " .. math.floor(cut * 100 + 0.5) .. "% cut", GREEN .. "+" .. coins(deal[2]) .. "|r") end
  if deal and deal[10] then fact("All the cheap ones", (deal[9] > 1 and (commas(deal[9]) .. grey(" for ")) or "") .. coins(deal[10])) end
  local function sells() if h and h.sold then fact("Sold a day", "about " .. commas(h.sold)) end end
  if deal then sells() end   -- (a flip: how fast it goes again comes right after what it makes)
  if all then
    local since = all.from and " since " .. all.from:gsub("^(%d+)-(%d+)-(%d+)$", "%2/%3/%1") or ""
    if all[1] > 0 then fact("You bought" .. since, commas(all[1]) .. grey(" for ") .. coins(all[2])) end
    if all[3] > 0 then fact("You sold" .. since, commas(all[3]) .. grey(" for ") .. coins(all[4])) end
    if all[1] > 0 and all[3] > 0 then
      local up = all[4] - all[2]
      fact(up >= 0 and "You're ahead" or "You're behind", (up >= 0 and GREEN .. "+" or RED .. "-") .. coins(math.abs(up)) .. "|r")
    end
  end
  if have > 0 then fact("You have", commas(have) .. (shown and grey(", worth ") .. coins(have * shown) or "")) end
  if drawn then
    local at = h.line[#h.line]
    fact("Lowest in " .. #h.line .. " days", coins(math.min(lo, today or at, price or at)))   -- (a flip: its own price is the lowest of them)
    fact("Highest in " .. #h.line .. " days", coins(math.max(hi, today or at)))
  end
  if not deal then sells() end
  if h and h.sold and shown then fact("Gold traded a day", ns.MarginGold.coinsRound(h.sold * shown)) end
  if h then fact("Listed here", commas(h.here) .. grey(" of " .. commas(h.all) .. " in all"))
  elseif deal and deal[8] then fact("Usually listed here", "about " .. deal[8]) end
  if h and h.cheapAt and h.cheap and not deal then fact("Cheapest today, " .. houseAt(h.cheapAt), coins(h.cheap)) end
  local vendor = C_Item and C_Item.GetItemInfo and select(11, C_Item.GetItemInfo(id))
  if type(vendor) == "number" and vendor > 0 then fact("A vendor pays", coins(vendor)) end
  p.facts = facts
  local y = p.top + (drawn and 84 + GH + 36 or 96)
  for i, c in ipairs(p.cells) do
    local f = facts[i]
    c.name:SetShown(f ~= nil)
    c.value:SetShown(f ~= nil)
    if f then
      local x = 1 + (i - 1) % 4 * (PW / 4)
      local top = y + math.floor((i - 1) / 4) * 46
      c.name:SetPoint("TOPLEFT", x, -top)
      c.value:SetPoint("TOPLEFT", x, -top - 16)
      set(c.name, f[1])
      set(c.value, f[2])
    end
  end
end
HB.add("prices", { key = "item", tab = "market", hidden = true, still = true, build = buildItem, refresh = refreshItem })
HB.add("prices", { key = "flip", tab = "flips", hidden = true, still = true, feature = "ah", build = buildItem, refresh = function(p, name, fresh)
  local f
  if type(name) == "number" then   -- one from your scan
    for _, l in ipairs({ liveFlips() }) do if type(l) == "table" then for _, x in ipairs(l) do if x.id == name then f = asFlip(x) end end end end
    if not f then name = IT.name(name) end
  else for _, x in ipairs(flips()) do if x[1] == name then f = x end end end
  if f then refreshItem(p, f[5] or 0, fresh, f)
  else
    for _, b in ipairs(p.buttons) do b:Hide() end
    for _, c in ipairs(p.cells) do c.name:Hide() c.value:Hide() end
    p.chart:Hide()
    p.icon:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
    itemHead(p, tostring(name or ""), "", "Not among today's flips any more.", nil, 0)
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
    rows[i] = { icon = icon(x.r.item), item = x.r.item, name = IT.colored(x.r.item), sub = x.prof .. " " .. x.r.learn .. (x.who and " \194\183 " .. x.who or "") .. (IT.alsoNeeds(x.r.mats) and " \194\183 " .. IT.alsoNeeds(x.r.mats) or ""),
      mid = grey("takes " .. x.takes), value = x.profit >= 0 and GREEN .. "+" .. coins(x.profit) .. "|r" or grey("-") .. coins(-x.profit),
      go = function() openItem(x.r.item, HB.pages.usedin.tab) end }
  end
  p.L.set(parts(rows, function(i) return list[i].profit end), not fresh)
end })

-- ================================================================ Dungeons
local function dungeonList() local h = house() return h and ns.MarginPrices and ns.MarginPrices.dungeons and ns.MarginPrices.dungeons[h] or {} end
HB.dungeonList = dungeonList
-- The best dungeon within two levels of yours, else the best there is.
function HB.fitting()
  local lv, top, near = tonumber(UnitLevel and UnitLevel("player")) or 0, nil, nil
  for _, d in ipairs(dungeonList()) do
    local from, to = tostring(d[5]):match("^(%d+)%D+(%d+)")
    if (d[2] or 0) > 0 then
      if not top or d[2] > top[2] then top = d end
      if (tonumber(from) or 0) <= lv + 2 and (tonumber(to) or 60) >= lv - 2 and (not near or d[2] > near[2]) then near = d end
    end
  end
  return near or top
end
-- How long have you got? (from the website, Zach, 12/28/2026) Picked beside the tabs and remembered: the dungeon that pays
-- the most in that time on top, as often as it fits, then everything else that fits, then what only just doesn't.
local TIMES = { { "30 min", 30 }, { "1 hour", 60 }, { "2 hours", 120 }, { "Any" } }
local function timePicked()
  local t = (gdb() or {}).dungeonTime
  for _, x in ipairs(TIMES) do if x[2] and x[2] == t then return t end end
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
HB.add("dungeons", { key = "dungeons", tab = "where", pick = true, label = "Dungeons", hero = true, feature = "dungeons", build = function(p)
  local top = HB.hero(p, { unit = "an hour each", open = "See its drops" })
  p.times = {}
  p.long = text(p, 13, "grey")
  p.long:SetText("Time you've got")
  for i = #TIMES, 1, -1 do   -- (from the right edge, over the button of the row that's on top)
    local t = TIMES[i]
    local b = HB.pick(p, t[1])
    b.t = t[2] or false
    b:SetScript("OnClick", function(self)
      local d = gdb()
      if not d or (timePicked() or false) == self.t then return end
      ns.MarginUI.click()
      d.dungeonTime = self.t or nil
      HB.refresh(true)
    end)
    if i == #TIMES then b:SetPoint("TOPRIGHT", 0, -p.top + HB.HERO - 2) else ns.MarginUI.before(b, p.times[i + 1]) end
    p.times[i] = b
  end
  p.long:SetPoint("RIGHT", p.times[1], "LEFT", -12, 0)
  p.box = HB.panel(p, 0, p.top, PW, PH - p.top, "Gold per hour, for one player")
  p.L = top.add(HB.rows(p.box, { valueW = 100, more = p.box.note, empty = "No dungeon values in this price file. Update Margin Tools for today's.", tall = true }))
end, refresh = function(p, _, fresh)
  local rows, t = {}, timePicked()
  local fits, over
  if t then fits, over = inTime(t) end
  local top = fits and fits[1]
  local any = #dungeonList() > 0
  p.long:SetShown(any)
  for _, b in ipairs(p.times) do
    b.pick(b.t == (t or false))
    b:SetShown(any)
  end
  local pay = {}   -- (each row's gold, for its bar)
  local label = not t and "Gold per hour, for one player" or top and "What fits, most gold first" or #over > 0 and "Nothing fits, but these are close" or "Gold per hour, for one player"
  set(p.box.label, label)
  if not t or not top and #over == 0 then
    for _, d in ipairs(dungeonList()) do
      pay[#rows + 1] = d[2]
      local art = IT.art(d[1])
      rows[#rows + 1] = { art = art, name = WHITE .. d[1] .. "|r", sub = "level " .. d[5], mid = d[4] .. " min" .. grey(" \194\183 ") .. coins(d[3]) .. grey(" a run"),
        value = perHour(d[2]), big = coins(d[2]), go = function() HB.open("dungeon", d[1]) end }
    end
    if t and #rows > 0 then set(p.box.label, "Nothing at your level fits, so here are all of them") end
  end
  for _, f in ipairs(top and fits or {}) do
    local d, n, sum = f[1], f[2], f[3]
    pay[#rows + 1] = sum
    rows[#rows + 1] = { art = IT.art(d[1]), name = WHITE .. d[1] .. "|r", sub = "level " .. d[5], mid = clears(n) .. grey(" \194\183 " .. n * d[4] .. " min"),
      value = coins(sum), unit = "a player", go = function() HB.open("dungeon", d[1]) end,
      line = (n == 1 and "One clear, " or n .. " clears, ") .. (d[7] == 1 and "" or "about ") .. n * d[4] .. " min \194\183 " .. d[6] .. " players \194\183 level " .. d[5] }
  end
  if top and #over > 0 then rows[#rows + 1] = { name = grey("With a few minutes more:") } end   -- (they beat the first, so they can't look like they fit)
  for _, x in ipairs(t and over or {}) do
    rows[#rows + 1] = { art = IT.art(x[1]), name = grey(x[1]), sub = "level " .. x[5], mid = grey("needs " .. x[4] .. " min"), value = grey(coins(x[3])), unit = "a player", go = function() HB.open("dungeon", x[1]) end }
  end
  if #rows == 0 and not house() then rows[1] = { name = "Pick your auction house first", go = function() HB.go("house") end } end
  p.L.set(parts(rows, function(i) return pay[i] end), not fresh)
end })
HB.add("dungeons", { key = "dungeon", tab = "dungeons", hidden = true, feature = "dungeons", build = function(p)
  p.h = head(p)
  p.bandHigh = p.top + 74   -- its own painting behind the top of the page
  local y = p.top + 66
  p.drops = HB.panel(p, 0, y, HALF, 121, "Worth the most")
  p.D = HB.rows(p.drops, { n = 3, empty = "No drop values for it yet." })
  p.mine = HB.panel(p, HALF + GAP, y, HALF, 121, "Your runs")
  p.M = HB.rows(p.mine, { n = 3, valueW = 62, midW = 52, empty = "None yet. Walk in and Margin times it." })
  y = y + 121 + GAP
  p.board = HB.panel(p, 0, y, PW, 32 + 3 * 21 + 8, "This week's board")
  p.lines = {}
  for i = 1, 3 do
    p.lines[i] = text(p.board, 13)
    p.lines[i]:SetPoint("TOPLEFT", 13, -34 - (i - 1) * 21)
    p.lines[i]:SetPoint("RIGHT", -13, 0)
  end
  y = y + 103 + GAP
  p.more = HB.panel(p, 0, y, PW, PH - y, "Best dungeons today")
  p.B = HB.rows(p.more, { valueW = 100 })
  p.more:SetShown(#p.B.rows > 1)   -- (no room for a list of them: the tab has it)
end, refresh = function(p, name, fresh)
  local d
  for _, x in ipairs(dungeonList()) do if x[1] == name then d = x end end
  p.bandArt = IT.art(name) or false
  p.h.set(tostring(name), d and (d[6] .. " players" .. (d[5] ~= "" and (" \194\183 level " .. d[5]) or "")) or "",
    d and coins(d[2]) or "", d and ("an hour each \194\183 " .. d[4] .. " min" .. (d[7] == 1 and ", from real runs" or ", estimated")) or "")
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
local RUN_BIG, RUN_ROW, RUN_ART = 126, 48, 300
local function runCard(p, w, h, art)   -- no box: a dungeon's picture melting in from the right (art: how wide, nil = the page's own picture has it), a light under the mouse
  local c = CreateFrame("Button", nil, p)
  c:SetSize(w + 26, h)   -- (13 past the page's edges on both sides, as HB.panel: what's written in it stands on them)
  c.fill = c:CreateTexture(nil, "BACKGROUND")
  c.fill:SetAllPoints()
  c.art = c:CreateTexture(nil, "BORDER")
  c.art:SetSize(art or 1, h)
  c.art:SetPoint("TOPRIGHT", -13, 0)
  c.over, c.pic = false, false
  local function melt(t, r, g, b, a)   -- nothing at its left, `a` at its right
    if t.SetGradient and CreateColor then t:SetGradient("HORIZONTAL", CreateColor(r, g, b, 0), CreateColor(r, g, b, a)) else t:SetVertexColor(r, g, b, a / 2) end
  end
  function c.paint()
    local r, g, b = ns.MarginUI.rgb("btn")
    c.fill:SetColorTexture(1, 1, 1, 1)
    melt(c.fill, r, g, b, c.over and 0.75 or 0)
    melt(c.art, 0.8, 0.8, 0.8, c.over and 0.75 or 0.5)   -- (the numbers stand on it)
  end
  ns.MarginUI.onTheme(c.paint)
  function c.picture(name)
    local file = art and IT.art(name) or ""
    if c.pic == file then return end
    c.pic = file
    c.art:SetShown(file ~= "")
    if file ~= "" then
      c.art:SetTexture(file)
      IT.artCrop(c.art, file, art / h, 0.8, 0.485)
      c.paint()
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
HB.picks("runs", { { "Yours", "runs" }, { "Leaderboards", "boards" } })
HB.add("dungeons", { key = "runs", label = "Dungeon runs", feature = "dungeons", build = function(p)
  local c = runCard(p, PW, RUN_BIG)
  p.big = c
  p.bandArt, p.bandHigh = false, p.top + RUN_BIG   -- (the newest run's dungeon is the page's picture)
  c:SetPoint("TOPLEFT", -13, -p.top)
  c.name, c.when = text(c, 24, "white"), text(c, 13)   -- (where every page has its name and the line under it)
  c.name:SetPoint("TOPLEFT", 14, 0)
  c.when:SetPoint("TOPLEFT", 14, -33)
  c.time, c.how = text(c, 18), text(c, 13, "grey")
  c.time:SetPoint("BOTTOMLEFT", 14, 38)
  c.how:SetPoint("BOTTOMLEFT", 14, 18)
  c.gold, c.rate = text(c, 18), text(c, 13, "grey")
  p.rows, p.first = {}, 1
  for i = 1, math.floor((PH - p.top - RUN_BIG - 8 - 20) / (RUN_ROW + 4)) do
    local b = runCard(p, PW, RUN_ROW, RUN_ART)
    b:SetPoint("TOPLEFT", -13, -p.top - RUN_BIG - 8 - (i - 1) * (RUN_ROW + 4))
    b.name, b.when = text(b, 13), text(b, 12, "grey")
    b.name:SetPoint("TOPLEFT", 14, -9)
    b.when:SetPoint("TOPLEFT", 14, -26)
    b.time = text(b, 13)
    b.time:SetPoint("LEFT", 230, 0)
    b.rate, b.gold = text(b, 13, nil, "RIGHT"), text(b, 13, nil, "RIGHT")
    b.rate:SetPoint("RIGHT", -14, 0)
    b.gold:SetPoint("RIGHT", -110, 0)
    p.rows[i] = b
  end
  p.none = HB.nothing(p, p.top + 24)
  p:EnableMouseWheel(true)
  p:SetScript("OnMouseWheel", function(_, d)
    local to = math.max(1, math.min(p.first - d, (p.n or 0) - #p.rows + 1))
    if to ~= p.first then p.first = to HB.refresh() end
  end)
  p.win = pageButton(p, "Small window", function() ns.MarginGold.showRuns() end)
  p.win:SetFrameLevel(c:GetFrameLevel() + 2)   -- (on top of the newest run, which is a button too)
  HB.acts(p, p.top)({ p.win })
  p.more = text(p, 12, "grey", "RIGHT")
  p.more:SetPoint("BOTTOMRIGHT", -3, 12)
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
  if not r then p.bandArt = false end
  if r then p.none.say() else
    local best = HB.fitting()
    p.none.say({ title = "No runs yet", line = "Walk into any dungeon. Margin times it boss by boss and counts every coin and drop.", label = "Best one for you right now",
      name = best and best[1], value = best and coins(best[2]), unit = "an hour", art = best and IT.art(best[1]), buttons = { best and { "See its drops", function() HB.open("dungeon", best[1]) end } or { "All dungeons", function() HB.go("dungeons") end },
        best and { "All dungeons", function() HB.go("dungeons") end } or nil } })
  end
  if r then
    local now = d.run == r and not r.clear
    local x = aboutRun(r)
    if now then
      local w = ns.MarginRun and ns.MarginRun.worth and ns.MarginRun.worth(r)
      x.secs = (r.secs or 0) + (r.inAt and time() - r.inAt or 0)
      x.value, x.when, x.time = w and w.total or 0, GREEN .. "you're in it now|r", ""
      x.rate = x.value * 3600 / math.max(x.secs, 60)
    elseif d.run == r then x.value = ns.MarginRun and ns.MarginRun.worth and ns.MarginRun.worth(r).total or x.value end
    p.bandArt = IT.art(x.name) or false
    c.go = x.go or function() HB.open("dungeon", r.w or r.i or x.name) end
    set(c.name, x.title or x.name)
    set(c.when, x.when)
    set(c.time, x.big or ns.MarginGold.clock(x.secs))
    set(c.how, x.time or "")
    set(c.gold, ns.MarginGold.coinsRound(x.value))
    set(c.rate, "~" .. ns.MarginGold.coinsRound(x.rate) .. "/hr" .. (x.top and S("goldHi") .. ", your best here|r" or ""))
    local at = 14 + math.max(130, HB.wide(x.time or "") + 28)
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
HB.add("dungeons", { key = "boards", tab = "runs", pick = true, label = "Leaderboards", feature = "dungeons", build = function(p)
  p.box = HB.panel(p, 0, p.top, PW, PH - p.top, "This week's records")
  p.data, p.first, p.rows, p.heads = {}, 1, {}, {}
  -- the columns, from the right
  local at, x = {}, 13
  for i = #BOARD_COLS, 1, -1 do at[i] = x x = x + BOARD_COLS[i][3] end
  for i, c in ipairs(BOARD_COLS) do
    local t = text(p.box, 12, "label", "RIGHT")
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
    r.name = text(r, 13)
    r.name:SetPoint("LEFT", 9, 0)
    r.name:SetPoint("RIGHT", -(x - 4) - 4, 0)
    for k, c in ipairs(BOARD_COLS) do
      local cell = { top = text(r, 13, c[1] == "mine" and "goldHi" or nil, "RIGHT") }
      if c[1] == "mine" then cell.top:SetPoint("RIGHT", -at[k] + 4, 0) else
        cell.top:SetPoint("TOPRIGHT", -at[k] + 4, -6)
        cell.who = text(r, 12, "grey", "RIGHT")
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
  p.empty = text(p.box, 13, "grey")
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
  return cornerTick(panel, 146, function()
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
    b.who = text(b, 13, "grey", "RIGHT")
    b.who:SetPoint("RIGHT", -13, 0)
    b.name = text(b, 13)
    b.mats = text(b, 13, "grey")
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
  p.craft.more = text(p.craft, 12, "grey")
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
HB.add("trade", { key = "list", tab = "trade", pick = true, label = "Shopping list", feature = "ah", build = function(p)
  p.h = head(p)
  p.clear = HB.button(p, "Clear", function()
    if ns.MarginShop.canUndo() then ns.MarginShop.undoClear() else ns.MarginShop.clear() end
    HB.refresh()
  end)
  p.paste = HB.button(p, "Paste a list", function() ns.MarginShop.open() end)
  local y = p.top + 56
  -- what's left to buy; with something a vendor sells on the list (12/22, Zach's mockup), that in a part of its own; then
  -- the crafts with their materials, or what you already have when it's for no craft
  p.buy = HB.panel(p, 0, y, PW, 32 + BUYROWS * HB.ROW + 8, "To buy")
  p.buy.more = text(p.buy, 12, "grey")
  p.buy.more:SetPoint("LEFT", p.buy.label, "RIGHT", 12, 0)
  p.B = HB.rows(p.buy, { n = BUYROWS, valueW = 100, midW = 50, empty = "", more = p.buy.more })
  p.bags = altsTick(p.buy)
  p.shop = HB.panel(p, 0, y, PW, 32 + SHOPROWS * HB.ROW + 8, "From a vendor")
  p.shop.more = text(p.shop, 12, "grey")
  p.shop.more:SetPoint("LEFT", p.shop.label, "RIGHT", 12, 0)
  p.V = HB.rows(p.shop, { n = SHOPROWS, valueW = 100, midW = 50, empty = "", more = p.shop.more })
  p.offer = cornerTick(p.shop, 170, function() ns.MarginVendor.set(not ns.MarginVendor.on()) end)
  p.have = HB.panel(p, 0, y, PW, 120, "You have")
  p.H = HB.rows(p.have, { n = 12, valueW = 80, empty = "Nothing yet.", more = p.have.note })
  p.craft = HB.panel(p, 0, y, PW, 120, "To craft")
  craftRows(p)
  p.hint = text(p, 13, "grey")
  p.hint:SetPoint("BOTTOMLEFT", 3, 3)
  p.hint:SetPoint("RIGHT", -3, 0)   -- (never past the window)
  p.hint:SetText("Buy these one click at a time at the auction house. Auctionator codes work too.")
  p.none = HB.nothing(p, p.top + 24)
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
      buy[#buy + 1] = { icon = icon(id), item = itemId(id), name = IT.colored(id), sub = MS.whereText(id), mid = tostring(short), value = one and coins(one * short) or grey(IT.own(id) and "can't be traded" or MS.soldAnywhere(id) and "none listed" or "none anywhere"),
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
  else   -- (what you have: only the room it needs, the rest is for what's left to buy)
    local nh = math.max(1, math.min(3, #have))
    n = share(PH - top - low - gaps, { { math.max(nb, l and 6 or 4), 4, HB.ROW, 40 }, { nsh, math.min(nsh, 3), HB.ROW, 40 }, { nh, 1, HB.ROW, 40 } })
  end
  local y = top
  local function put(panel, tall)
    panel:SetPoint("TOPLEFT", 0, -y)
    panel:SetHeight(tall)
    y = y + tall + 10
  end
  set(p.buy.label, #shop > 0 and "At the auction house" or "To buy")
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
  p.B.set(buy, not fresh)
  p.buy:Show()
  local empty = not l and nc == 0   -- (the clear you can still undo: said here too, its button stays)
  p.h.name:SetShown(not empty)
  p.h.sub:SetShown(not empty)
  p.paste:SetShown(not empty)
  p.h.acts({ p.paste, p.clear })
  p.none.say()
  if empty then
    for _, x in ipairs({ p.buy, p.shop, p.have, p.craft, p.hint }) do x:Hide() end
    local b = best()
    local c = HB.yourCrafts()[1] or b and b.craft
    p.none.say({ title = "Nothing on your list", line = undo or "Put a craft's materials on it, or paste a list from margintools.app or Auctionator. Then buy them one click each.",
      label = HB.yourCrafts()[1] and "Your best craft right now" or "The best craft right now", name = c and HB.named(c[1], c[5]), value = c and GREEN .. "+" .. coins(c[2]) .. "|r", unit = "each",
      buttons = c and { { "See its materials", function() HB.open("craft", (c[6] or 0) > 0 and c[6] or c[1]) end }, { "Paste a list", function() MS.open() end } } or { { "Paste a list", function() MS.open() end } } })
  end
end })

-- The gold of your sales: on its way, else waiting in the mail. The number, and the line under it.
function HB.onItsWay(s)
  local gold, n, unknown = 0, 0, 0
  if ns.MarginMail and ns.MarginMail.onWay then gold, n, unknown = ns.MarginMail.onWay() end
  local mail = s and (s.mail or 0) or 0
  if (n or 0) > 0 then return gold > 0 and (GREEN .. "+" .. coins(gold) .. "|r") or plural(n, "sale", "sales"), "on the way to your mail" .. (gold > 0 and (unknown or 0) > 0 and (", " .. unknown .. " more") or "") end
  if mail > 0 then return GREEN .. "+" .. coins(mail) .. "|r", "waiting in the mail" end
  return "", ""
end
HB.add("trade", { key = "auctions", tab = "trade", pick = true, label = "Auctions", feature = "ah", build = function(p)
  p.h = head(p)
  local y = p.top + 56
  p.mine = HB.panel(p, 0, y, PW, 32 + 7 * HB.ROW + 8, "Your auctions")
  p.L = HB.rows(p.mine, { n = 7, valueW = 100, midW = 90, empty = "Shows after your next visit to the auction house." })
  y = y + 229 + GAP
  p.sold = HB.panel(p, 0, y, PW, PH - y - 26, "Sold lately")
  p.D = HB.rows(p.sold, { valueW = 100, midW = 100, empty = "Sales show here once you take their gold from the mail." })
  p.hint = text(p, 13, "grey")
  p.hint:SetPoint("BOTTOMLEFT", 3, 3)
  p.hint:SetPoint("RIGHT", -3, 0)   -- (never past the window)
  p.hint:SetText("Sell, Buy and Cancel stay beside the auction house window, where you use them.")
end, refresh = function(p, _, fresh)
  local s = ns.MarginUndercut.snapshot()
  p.h.set("Auctions", s and s.at and ("As of your last visit, " .. HOME.agoFull(s.at)) or "This character's auctions and sales", HB.onItsWay(s))
  local rows = {}
  for _, e in ipairs(s and s.list or {}) do
    rows[#rows + 1] = { icon = icon(e[1]), item = itemId(e[1]), name = IT.colored(e[1]), sub = "x" .. e[2],
      mid = e[4] == 1 and (RED .. "undercut|r") or e[4] == 0 and grey("cheapest") or "", value = coins(e[3]), go = function() openItem(e[1], "market") end }
  end
  p.L.emptyText = s and s.at and ((s.listed or 0) == 0 and "No auctions listed." or (s.listed .. " listed. Each one shows after your next visit.")) or "Shows after your next visit to the auction house."
  set(p.mine.note, s and s.at and ((s.listed or 0) .. " listed" .. ((s.under or 0) > 0 and (" \194\183 " .. RED .. s.under .. " undercut|r") or "")) or "")
  p.L.set(rows, not fresh)
  rows = {}
  local sales = (gdb() or {}).sales
  for i = #(type(sales) == "table" and sales or {}), 1, -1 do   -- "time,ruleset,market,item,qty,each"
    local at, id, q, one = tostring(sales[i]):match("^(%d+),[^,]*,[^,]*,([^,]+),(%d+),(%d+)")
    id = tonumber(id) or IT.idOf(id)   -- (until 2.0.9 they were saved by name)
    if at and id and #rows < 30 then
      q, one = tonumber(q), tonumber(one)
      rows[#rows + 1] = { icon = icon(id), item = itemId(id), name = IT.colored(id), sub = q > 1 and ("x" .. q) or nil, mid = grey(HOME.agoFull(tonumber(at))), value = coins(one * q),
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
    .. (s.nodes > 0 and (" \194\183 " .. plural(s.nodes, "node", "nodes")) or ""), coins(s.rate), "an hour \194\183 earned " .. coins(s.total))
end
HB.add("gold", { key = "gold", tab = "money", hidden = true, label = "Gold per hour", feature = "gold", build = function(p)
  p.h = head(p)
  local y = p.top + 56
  p.src = HB.panel(p, 0, y, HALF, 32 + 4 * HB.ROW + 8, "Where it came from")
  p.S = HB.rows(p.src, { n = 4, valueW = 110, empty = "Nothing counted yet." })
  p.day = HB.panel(p, HALF + GAP, y, HALF, 148, "Today")
  p.T = HB.rows(p.day, { n = 4, valueW = 110, empty = "Turn the gold ledger on in Settings to see your day." })
  y = y + 148 + GAP
  p.last = HB.panel(p, 0, y, PW, PH - y, "Last sessions")
  p.L = HB.rows(p.last, { valueW = 90, midW = 80, more = p.last.note, empty = "Finished sessions show here." })
  p.pause = pageButton(p, "Pause", function() ns.MarginGold.togglePause() HB.refresh() end)
  p.new = pageButton(p, "New session", function() ns.MarginGold.endSession(" (new session started)") HB.refresh() end)
  p.win = pageButton(p, "Small window", function() ns.MarginGold.show() end)
  p.code = pageButton(p, "Session code", function() ns.MarginGold.copyCode() end)
  p.h.acts({ p.pause, p.new, p.win, p.code })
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
  local none = text(panel, 13, "grey", "CENTER")   -- a day without either yet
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
HB.add("gold", { key = "ahday", tab = "money", hidden = true, label = "AH today", feature = "ledger", build = function(p)
  p.h = head(p)
  local y = p.top + 56
  local w = HB.panel(p, 0, y, PW, 92)
  p.sum = w
  w.a, w.b = text(w, 12, "label"), text(w, 12, "label", "RIGHT")
  ns.MarginUI.sectionLabel(w.a, 12) ns.MarginUI.sectionLabel(w.b, 12)
  w.a:SetPoint("TOPLEFT", 13, -10) w.b:SetPoint("TOPRIGHT", -13, -10)
  w.a:SetText("Earned") w.b:SetText("Spent")
  w.up, w.down = text(w, 18), text(w, 18, nil, "RIGHT")
  w.up:SetPoint("TOPLEFT", 13, -27) w.down:SetPoint("TOPRIGHT", -13, -27)
  w.bar = pushBar(w, 92 - 13 - BAR_H)
  y = y + 92 + GAP
  p.sold = HB.panel(p, 0, y, HALF, PH - y - 28, "Sold")
  p.S = HB.rows(p.sold, { valueW = 84, empty = "Sales show here once you take their gold from the mailbox." })
  p.got = HB.panel(p, HALF + GAP, y, HALF, PH - y - 28, "Bought")
  p.B = HB.rows(p.got, { valueW = 84, empty = "Nothing bought or posted yet." })
  p.way = text(p, 13, "grey")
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

HB.add("gold", { key = "ledger", tab = "money", hidden = true, label = "Ledger", feature = "ledger", build = function(p)
  p.h = head(p)
  p.span = 7
  p.days = HB.panel(p, 0, p.top + 56, PW, 142, "Each day")
  p.bars = {}
  for i = 1, 30 do
    local b = p.days:CreateTexture(nil, "ARTWORK")
    local l = text(p.days, 12, "grey", "CENTER")
    p.bars[i] = { b, l }
  end
  local y = p.top + 56 + 142 + GAP
  p.up = HB.panel(p, 0, y, HALF, PH - y - 28, "Earned")
  p.U = HB.rows(p.up, { valueW = 110, empty = "Nothing yet." })
  p.down = HB.panel(p, HALF + GAP, y, HALF, PH - y - 28, "Spent")
  p.W = HB.rows(p.down, { valueW = 110, empty = "Nothing yet." })
  p.sw = pageButton(p, "", function()
    if p.day then HB.go("ledger") return end   -- (one day: back to all seven)
    p.span = p.span == 7 and 30 or 7
    HB.refresh(true)
  end)
  p.day = false
  p.off = HB.link(p, "Turn off the ledger and clear it", function() ns.MarginLedger.command("off") HB.refresh() end)
  p.off:SetPoint("BOTTOMRIGHT", -3, 2)
end, show = function() return ns.MarginLedger ~= nil and (not ns.MarginLedger.on or ns.MarginLedger.on()) end,
refresh = function(p, day, fresh)   -- day: only that one ("2027-01-01"), its bar lit among the week's
  local LG = ns.MarginLedger
  local y, m, dd = tostring(day or ""):match("^(%d+)-(%d+)-(%d+)$")
  p.day = y and day or false
  if p.day then p.span = 7 end
  local t = LG.totals(p.span, p.day or nil)
  if p.day then
    local noon = time({ year = tonumber(y), month = tonumber(m), day = tonumber(dd), hour = 12 })
    p.h.set(day == date("%Y-%m-%d", time()) and "Today" or date("%A", noon), ns.MarginUI.dateText(noon) .. (t.chars > 0 and " \194\183 " .. plural(t.chars, "character", "characters") or ""),
      t.chars > 0 and LG.signed(t.total) or "", t.chars > 0 and "in all" or "")
  else p.h.set(p.span == 7 and "This week" or "This month", ns.MarginUI.dateText(time() - (p.span - 1) * 86400) .. " to " .. ns.MarginUI.dateText(time())
    .. " \194\183 " .. plural(t.chars, "character", "characters"), t.chars > 0 and LG.signed(t.total) or "", t.chars > 0 and "in all" or "") end
  p.sw.text:SetText(p.day and "The whole week" or p.span == 7 and "Show 30 days" or "Show 7 days")
  ns.MarginUI.refit(p.sw)
  p.h.acts({ p.sw })
  -- the days, oldest first: what you're up over the line in green, what you're down under it in red
  local ledger, sums, high, low = (gdb() or {}).ledger or {}, {}, 0, 0
  for i = 1, p.span do
    local sum = 0
    for _, row in pairs(ledger[date("%Y-%m-%d", time() - (p.span - i) * 86400)] or {}) do for _, c in pairs(row) do sum = sum + c end end
    sums[i] = sum
    high, low = math.max(high, sum), math.min(low, sum)
  end
  local each = 78 / math.max(1, high - low)
  local base = 26 + math.floor(-low * each + 0.5)
  local w = (PW - 40) / p.span
  for i, b in ipairs(p.bars) do
    local on = i <= p.span
    b[1]:SetShown(on and sums[i] ~= 0)
    b[2]:SetShown(on and (p.span == 7 or i == 1 or i == p.span))
    if on then
      b[1]:ClearAllPoints()
      b[1]:SetPoint(sums[i] < 0 and "TOP" or "BOTTOM", p.days, "BOTTOMLEFT", 20 + (i - 0.5) * w, base)
      b[1]:SetSize(p.span == 7 and 40 or 12, math.max(2, math.abs(sums[i]) * each))
      local lit = not p.day or p.day == date("%Y-%m-%d", time() - (p.span - i) * 86400)
      b[1]:SetColorTexture(ns.MarginUI.rgb(sums[i] >= 0 and "pos" or "neg", lit and 1 or 0.3))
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
-- What the bar says when no page has a row on top: the first thing that's ready for you, else the best craft or dungeon.
function HB.answer()
  local l = HB.nextLines and HB.nextLines()[1]
  if l and (l.gold or 0) > 0 then
    return { page = l.section or "all", section = l.section, name = l.name, value = coins(l.gold), unit = l.plus and "profit" or "", line = l.sub or "", go = l.go }
  end
  local b = best()
  local c, d = b and b.craft, b and b.dungeon
  if c then return { page = "crafts", name = (QUALITY[c[5]] or WHITE) .. c[1] .. "|r", value = GREEN .. "+" .. coins(c[2]) .. "|r", unit = "profit each", line = "today's best craft", go = function() HB.open("craft", c[1]) end } end
  if d then return { page = "dungeons", name = d[1], value = coins(d[2]), unit = "an hour each", line = "today's best dungeon", art = IT.art(d[1]), go = function() HB.open("dungeon", d[1]) end } end
end
function HB.find(words)
  HB.open()
  local box = HB.window().find
  box:SetText(words or "")
  if C_Timer and C_Timer.After then C_Timer.After(0, function() if box:IsVisible() then box:SetFocus() end end) else box:SetFocus() end
end
HOME.refresh, HOME.layout = function() HB.later() end, function() HB.refresh() end
HOME.toggle, HOME.bring, HOME.find, HOME.pickHouse, HOME.prebuild = HB.toggle, HB.bring, HB.find, HB.pickHouse, HB.prebuild
HOME.tick = function() end
IT.showItem = function(id) openItem(id, "market") end
IT.showMoves = function() HB.open("moves") end
IT.showDungeons = function() HB.open("dungeons") end
IT.showRoutes = function() HB.open("routes") end
IT.close = function() end
