-- Margin Tools: items, price moves and the home screen's own views (1.9, 12/18/2026).
--  * Price moves since yesterday (Prices.lua "moves"): only items with a Solid or Fair price whose move is bigger than
--    their own usual day-to-day swing (worked out in update_data.py), so a few percent of ordinary churn never shows.
--  * Item names for the home search (Prices.lua "names"), so any priced item can be found, seen before or not.
--  * The views that open inside the home window, under its search box: an item's price (like its page on the site),
--    all price moves, the best dungeons (each opening on its loading screen) and every farm route.
-- Nothing here does any work until it's asked: the names list and each house's moves are read on first use.

local ns = select(2, ...)   -- Margin Tools' own table: what the files share, so none of it is global
local IT = {}
-- Forever has only C_Item.GetItemInfo (the old global is gone); older clients and the tests the global.
local function GetItemInfo(id) local f = (C_Item and C_Item.GetItemInfo) or _G.GetItemInfo if f then return f(id) end end
ns.MarginItems = IT

local function gdb() return ns.MarginGold and ns.MarginGold.db and ns.MarginGold.db() end
local function myHouse()
  local d = gdb()
  return (d and d.house) or (ns.MarginHouse and ns.MarginHouse.detected)
end
local function coins(c) return (ns.MarginGold and ns.MarginGold.coins and ns.MarginGold.coins(c, true)) or tostring(c) end
local function S(k) return (ns.MarginUI.S and ns.MarginUI.S[k]) or "|cffffffff" end
local WHITE = "|cffffffff"
local QUALITY = { [0] = "|cff9d9d9d", "|cffffffff", "|cff1eff00", "|cff0070dd", "|cffa335ee", "|cffff8000" }

-- ---------------------------------------------------------------- data
local moveCache, histCache = {}, {}
-- { [id] = { yesterday, today } } and the ids biggest move first, at a house
function IT.moves(house)
  house = house or myHouse()
  if not house then return {}, {} end
  local c = moveCache[house]
  if not c then
    local by, order = {}, {}
    local text = ns.MarginPrices and ns.MarginPrices.moves and ns.MarginPrices.moves[house]
    if type(text) == "string" then
      for id, a, b in text:gmatch("(%d+):(%d+):(%d+)") do
        id = tonumber(id)
        by[id] = { tonumber(a), tonumber(b) }
        order[#order + 1] = id
      end
    end
    c = { by = by, order = order }
    moveCache[house] = c
  end
  return c.by, c.order
end
function IT.move(id, house)
  local by = IT.moves(house)
  local m = id and by[id]
  if m then return m[1], m[2] end
end
-- "-47%" / "+12%": a plain hyphen (the game fonts may lack the minus sign)
function IT.pct(from, to)
  if not (from and to and from > 0) then return "" end
  local x = (to / from - 1) * 100
  local p = math.floor(math.abs(x) + 0.5)
  return (p == 0 and "" or (x > 0 and "+" or "-")) .. p .. "%"
end
-- The busiest items' card data at a house: { sold (or nil), here, all, cheapest house index, cheapest price, line }
function IT.hist(id, house)
  house = house or myHouse()
  if not (id and house) then return nil end
  local c = histCache[house]
  if not c then
    c = {}
    local text = ns.MarginPrices and ns.MarginPrices.hist and ns.MarginPrices.hist[house]
    if type(text) == "string" then
      for row in text:gmatch("[^;]+") do
        local iid, sold, here, all, ci, cp, line = row:match("^(%d+):(%d*):(%d+):(%d+):(%d*):(%d*):([%d/]+)$")
        if iid then
          local pts = {}
          for v in line:gmatch("%d+") do pts[#pts + 1] = tonumber(v) end
          c[tonumber(iid)] = { sold = sold ~= "" and tonumber(sold) or nil, here = tonumber(here), all = tonumber(all),
            cheapAt = ci ~= "" and tonumber(ci) or nil, cheap = cp ~= "" and tonumber(cp) or nil, line = pts }
        end
      end
    end
    histCache[house] = c
  end
  return c[id]
end

function IT.hists(house) IT.hist(0, house) return histCache[house or myHouse() or ""] or {} end   -- all of them (2.0's Market page)

-- Names of every priced item: { id, quality, name, low } (read once, when the search first needs them)
local names, nameOf
function IT.names()
  if names then return names end
  names, nameOf = {}, {}
  local text = ns.MarginPrices and ns.MarginPrices.names
  if type(text) == "string" then
    for id, q, name in text:gmatch("(%d+)%^(%d)%^([^|]+)") do
      id = tonumber(id)
      local e = { id = id, q = tonumber(q), name = name, low = name:lower() }
      names[#names + 1] = e
      nameOf[id] = e
    end
  end
  return names
end
function IT.name(id)
  if ns.MarginVersions.is(id) then   -- (gear "of the Bear": its own name, the item's quality)
    local n, q = IT.name(ns.MarginVersions.base(id))
    return ns.MarginVersions.name(id) or n, q
  end
  local n, _, q
  if GetItemInfo then n, _, q = GetItemInfo(id) end   -- (not "GetItemInfo and ...": that keeps only the name)
  if type(n) == "string" then return n, q end
  IT.names()
  local e = nameOf and nameOf[id]
  if e then return e.name, e.q end
  IT.missing = true   -- (asked for just now: the window draws again in a second)
  return "Item " .. tostring(id), 1
end
-- An item's number by its exact name: auction mail only says names (nil: not one Margin or the game knows).
local idBy
function IT.idOf(name)
  if type(name) ~= "string" or name == "" then return nil end
  local get = C_Item and C_Item.GetItemInfoInstant
  local ok, id = pcall(get or function() end, name)
  id = ok and tonumber(id) or nil
  if id then return id end
  if not idBy then
    idBy = {}
    for _, e in ipairs(IT.names()) do idBy[e.name] = idBy[e.name] or e.id end
  end
  return idBy[name]
end
function IT.colored(id)
  local n, q = IT.name(id)
  return (QUALITY[q or 1] or WHITE) .. n .. "|r"
end
-- Today's price at your house when the file knows it (the busiest items' last point, or a move's today), else nil.
function IT.today(id, house)
  local n = ns.MarginAuction and ns.MarginAuction.now and ns.MarginAuction.now(id, house, true)   -- the tooltip's own number
  if n then return n end
  local h = IT.hist(id, house)
  local last = h and h.line[#h.line]
  if last and last > 0 then return last end
  local _, t = IT.move(id, house)
  return t
end

-- What's up today (Zach, 12/29/2026): herbs, ore, cloth, leather and enchanting materials, each as one number since
-- yesterday. Only what's gathered, looted or disenchanted: the game's own item kinds put bars with ore and Mooncloth with
-- cloth, and those move for other reasons.
IT.GROUPS = { { "herb", "Herbs" }, { "ore", "Ore" }, { "cloth", "Cloth" }, { "leather", "Leather" }, { "ench", "Enchanting" } }
local GROUP = {}
for key, ids in pairs({
  herb = "765 785 2447 2449 2450 2452 2453 3355 3356 3357 3358 3369 3818 3819 3820 3821 4625 8153 8831 8836 8838 8839 8845 8846 " ..
    "13463 13464 13465 13466 13467 13468 19726 248821 248823",
  ore = "2770 2771 2772 2775 2776 3858 7911 10620 11370 248815",
  cloth = "2589 2592 4306 4338 14047 14256",
  leather = "783 2318 2319 2934 4232 4234 4235 4304 4461 5082 5784 5785 6470 6471 7286 7287 7392 7428 8154 8165 8167 8169 8170 8171 " ..
    "12607 15408 15412 15414 15415 15416 15417 15419 15422 15423 20498 20500 20501 248824 248825 249427 249428 249429",
  ench = "10938 10939 10940 10978 10998 11082 11083 11084 11134 11135 11137 11138 11139 11174 11175 11176 11177 11178 14343 14344 " ..
    "16202 16203 16204 20725",
}) do for id in ids:gmatch("%d+") do GROUP[tonumber(id)] = key end end
function IT.group(id) return GROUP[id] end
-- What's in a group that sells, the most gold traded first: { id, yesterday, now, sold a day }. And the group's own change
-- since yesterday, each item counting by how many of it sell (nil: not known). One odd listing isn't a move, so an item more
-- than five times dearer or twenty times cheaper than yesterday is on the list and not in the number.
function IT.groupMoves(key, house)
  local list, before, after = {}, 0, 0
  for id, h in pairs(IT.hists(house)) do
    if GROUP[id] == key and (h.sold or 0) > 0 then
      local was, now = h.line[#h.line - 1], IT.today(id, house) or h.line[#h.line]
      if was and was > 0 and now and now > 0 then
        list[#list + 1] = { id, was, now, h.sold }
        if now <= was * 5 and now * 20 >= was then before, after = before + was * h.sold, after + now * h.sold end
      end
    end
  end
  table.sort(list, function(a, b)
    local x, y = a[3] * a[4], b[3] * b[4]
    if x ~= y then return x > y end
    return a[1] < b[1]
  end)
  return list, before > 0 and after / before - 1 or nil
end
-- "Herbs +2%": the number in white, never red or green (green is only for profit).
function IT.groupLabel(word, key)
  local _, m = IT.groupMoves(key)
  return m and word .. "  " .. WHITE .. IT.pct(1, 1 + m) .. "|r" or word
end

-- ---------------------------------------------------------------- the views inside the home window
local view            -- the frame (made on first use)
local host            -- the home window
local current         -- what it shows: { kind, arg }
local PAD = 8
-- What getting one costs: at the auction house (today's price, else the usual one), or from the vendor who always stocks it
-- when that's cheaper. Never the game's own purchase price: it has one for things no vendor sells (Soul Dust: 1 copper).
-- Second: how sure the auction house's price is.
function IT.cost(id)
  local usual, sure
  if ns.MarginAuction and ns.MarginAuction.normal then usual, sure = ns.MarginAuction.normal(id) end
  local ah = IT.today(id) or usual
  local v = ns.MarginVendor and ns.MarginVendor.stocked and ns.MarginVendor.stocked(id)
  if v and v > 0 and (not ah or v < ah) then return v, "vendor" end
  return ah and ah > 0 and ah or nil, sure
end

local function fs(parent, size, color)
  local f = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  if ns.MARGIN_TEXT_FONT then f:SetFont(ns.MARGIN_TEXT_FONT, size or 11, "") end
  if f.SetShadowOffset then f:SetShadowOffset(0, 0) end
  if color then f:SetTextColor(color[1], color[2], color[3]) end
  f:SetJustifyH("LEFT")
  return f
end
local function button(parent, label, onClick)
  local MA = ns.MarginAuction
  local b = MA and MA.goldButton and MA.goldButton(parent, label, onClick)
  if not b then
    b = CreateFrame("Button", nil, parent)
    b:SetHeight(20)
    b:SetScript("OnClick", onClick)
  end
  return b
end

local ROWS = 15
local ROW_H = 22
local ROW_W = 560 - 2 - 2 * PAD   -- a list row across the home window
local function build(f, top)
  local v = CreateFrame("Frame", nil, f, BackdropTemplateMixin and "BackdropTemplate" or nil)
  v:SetPoint("TOPLEFT", 1, -top)
  v:SetPoint("BOTTOMRIGHT", -1, 1)
  v:SetFrameLevel((f:GetFrameLevel() or 1) + 15)   -- over the sections, under the search's list
  v:EnableMouse(true)
  v.bg = v:CreateTexture(nil, "BACKGROUND")
  v.bg:SetAllPoints()
  v.bg:SetColorTexture(ns.MarginUI.rgb("navy", 1))
  ns.MarginUI.onTheme(function() v.bg:SetColorTexture(ns.MarginUI.rgb("navy", 1)) end)
  -- the heading line (a section label, as everywhere) and a note on the right
  v.label = fs(v, 10)
  ns.MarginUI.sectionLabel(v.label, 10)
  v.label:SetPoint("TOPLEFT", PAD + 2, -8)
  v.note = fs(v, 10, ns.MarginUI.C.grey)
  v.note:SetPoint("TOPRIGHT", -PAD - 2, -8)
  v.note:SetJustifyH("RIGHT")
  v.back = button(v, "Back", function() IT.close() end)
  v.back:SetPoint("BOTTOMLEFT", PAD + 2, 10)
  if ns.MarginUI.fit then ns.MarginUI.fit(v.back, rawget(v.back, "text"), 24, 50) end
  v.extra = button(v, "", function() end)
  ns.MarginUI.after(v.extra, v.back)
  v.extra:Hide()

  -- the item card
  local card = CreateFrame("Frame", nil, v)
  card:SetAllPoints()
  v.card = card
  card.icon = card:CreateTexture(nil, "ARTWORK")
  card.icon:SetSize(32, 32)
  card.icon:SetPoint("TOPLEFT", PAD + 2, -10)
  card.name = fs(card, 15)
  card.name:SetPoint("TOPLEFT", card.icon, "TOPRIGHT", 10, -1)
  card.where = fs(card, 10, ns.MarginUI.C.grey)
  card.where:SetPoint("TOPLEFT", card.name, "BOTTOMLEFT", 0, -3)
  card.big = fs(card, 22, { 1, 1, 1 })
  card.big:SetPoint("TOPLEFT", card.icon, "BOTTOMLEFT", 0, -10)
  card.vs = fs(card, 11)
  card.vs:SetPoint("TOPLEFT", card.big, "BOTTOMLEFT", 0, -4)
  -- the 10-day line: one short line per day, drawn with the game's line textures
  card.chart = CreateFrame("Frame", nil, card)
  card.chart:SetPoint("TOPLEFT", card.vs, "BOTTOMLEFT", 0, -10)
  card.chart:SetSize(500, 70)
  card.segs = {}
  card.from = fs(card, 9, ns.MarginUI.C.grey)
  card.from:SetPoint("TOPLEFT", card.chart, "BOTTOMLEFT", 0, -3)
  card.span = fs(card, 9, ns.MarginUI.C.grey)
  card.span:SetPoint("TOP", card.chart, "BOTTOM", 0, -3)
  card.to = fs(card, 9, ns.MarginUI.C.grey)
  card.to:SetPoint("TOPRIGHT", card.chart, "BOTTOMRIGHT", 0, -3)
  card.facts = {}
  for i = 1, 6 do
    local l, r = fs(card, 11, ns.MarginUI.C.grey), fs(card, 11)
    card.facts[i] = { l, r }
  end

  -- lists (moves, dungeons, routes): rows with a name, a middle and a value; dungeon rows carry their art
  v.rows = {}
  for i = 1, ROWS do
    local b = CreateFrame("Button", nil, v)
    b:SetHeight(ROW_H)
    b:SetPoint("TOPLEFT", PAD, -24 - (i - 1) * ROW_H)
    b:SetPoint("TOPRIGHT", -PAD, -24 - (i - 1) * ROW_H)
    b.art = b:CreateTexture(nil, "BACKGROUND")
    b.art:SetAllPoints()
    b.art:Hide()
    b.shade = b:CreateTexture(nil, "BORDER")
    b.shade:SetAllPoints()
    b.shade:SetColorTexture(ns.MarginUI.rgb("navy", 0.78))
    b.shade:Hide()
    b.hot = b:CreateTexture(nil, "BORDER")
    b.hot:SetAllPoints()
    b.hot:SetColorTexture(ns.MarginUI.rgb("btnHot", 0.6))
    b.hot:Hide()
    b.line = b:CreateTexture(nil, "ARTWORK")
    b.line:SetColorTexture(ns.MarginUI.rgb("line", 0.9))
    b.line:SetHeight(1)
    b.line:SetPoint("BOTTOMLEFT")
    b.line:SetPoint("BOTTOMRIGHT")
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetSize(16, 16)
    b.icon:SetPoint("LEFT", 2, 0)
    b.name = fs(b, 11)
    b.name:SetPoint("LEFT", 24, 0)
    b.mid = fs(b, 11, ns.MarginUI.C.grey)
    b.mid:SetPoint("RIGHT", -86, 0)
    b.mid:SetJustifyH("RIGHT")
    b.value = fs(b, 11)
    b.value:SetPoint("RIGHT", -4, 0)
    b.value:SetJustifyH("RIGHT")
    b:SetScript("OnEnter", function() b.hot:Show() end)
    b:SetScript("OnLeave", function() b.hot:Hide() end)
    b:Hide()
    v.rows[i] = b
  end
  -- a dungeon's opened view: its loading screen, fading back as its drops come up (option B, 12/18/2026)
  local open = CreateFrame("Frame", nil, v)
  open:SetPoint("LEFT", PAD, 0)
  open:SetPoint("RIGHT", -PAD, 0)
  open:SetHeight(196)
  open.art = open:CreateTexture(nil, "BACKGROUND")
  open.art:SetAllPoints()
  open.shade = open:CreateTexture(nil, "BORDER")
  open.shade:SetAllPoints()
  open.shade:SetColorTexture(ns.MarginUI.rgb("navy", 1))
  open.lines = {}
  for i = 1, 11 do
    local l = fs(open, 11)
    l:SetPoint("TOPLEFT", 10, -10 - (i - 1) * 17)
    l:SetWidth(470)
    open.lines[i] = l
  end
  open:Hide()
  v.open = open
  v:Hide()
  if v.SetScript then v:SetScript("OnMouseWheel", function(_, d) IT.scroll(d) end) end
  if v.EnableMouseWheel then v:EnableMouseWheel(true) end
  return v
end

local function ensure()
  host = host or MarginToolsHome
  if not host then return nil end
  if not view then
    -- under the search box (the home window's own layout: 44 px title, 24 px box, 8 px gap)
    view = build(host, 44 + 24 + PAD)
    if host.HookScript then host:HookScript("OnHide", function() IT.close() end) end
  end
  return view
end
function IT.frame() return view end   -- tests
function IT.shown() return view and view:IsShown() and current and current.kind or nil end

local function clearLists(v)
  for _, b in ipairs(v.rows) do b:Hide() b.art:Hide() b.shade:Hide() b:SetScript("OnClick", nil) end
  v.open:Hide()
end
local function setButtons(v, label, onClick)
  if label then
    v.extra:SetLabel(label)
    v.extra:SetScript("OnClick", onClick)
    if ns.MarginUI.fit then ns.MarginUI.fit(v.extra, rawget(v.extra, "text"), 24, 60) end
    v.extra:Show()
  else
    v.extra:Hide()
  end
end

-- ---- an item's price
local function houseLabel(i)
  local h = ns.MarginPrices and ns.MarginPrices.houses and ns.MarginPrices.houses[i]
  local n = h and tostring(h.name or "") or ""
  return ns.MarginGold and ns.MarginGold.houseShort and ns.MarginGold.houseShort(n) or n
end
local function drawLine(card, pts)
  for _, s in ipairs(card.segs) do s:Hide() end
  local lo, hi, n = nil, nil, #pts
  for _, p in ipairs(pts) do if p > 0 then lo = math.min(lo or p, p) hi = math.max(hi or p, p) end end
  if not lo or n < 2 or not card.chart.CreateLine then return false end
  local w, h = 500, 70
  local function y(p) return hi == lo and h / 2 or (p - lo) / (hi - lo) * (h - 6) + 3 end
  local k = 0
  for i = 2, n do
    local a, b = pts[i - 1], pts[i]
    if a > 0 and b > 0 then
      k = k + 1
      local s = card.segs[k]
      if not s then
        s = card.chart:CreateLine(nil, "ARTWORK")
        if s.SetThickness then s:SetThickness(2) end
        card.segs[k] = s
      end
      s:SetColorTexture(ns.MarginUI.rgb("goldHi", 1))
      s:SetStartPoint("BOTTOMLEFT", card.chart, (i - 2) / (n - 1) * w, y(a))
      s:SetEndPoint("BOTTOMLEFT", card.chart, (i - 1) / (n - 1) * w, y(b))
      s:Show()
    end
  end
  return k > 0
end

function IT.showItem(id)
  local v = ensure()
  if not v then return end
  current = { kind = "item", arg = id }
  clearLists(v)
  v.card:Show()
  v.label:SetText("")
  v.note:SetText("")
  local c = v.card
  local house = myHouse()
  local hl = ns.MarginGold and ns.MarginGold.houseShort and ns.MarginGold.houseShort() or ""
  local icon = (C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(id)) or (GetItemIcon and GetItemIcon(id))
  c.icon:SetTexture(icon or "Interface\\Icons\\INV_Misc_QuestionMark")
  c.name:SetText(IT.colored(id))
  local normal, sure
  if ns.MarginAuction and ns.MarginAuction.normal then normal, sure = ns.MarginAuction.normal(id) end   -- (both values)
  local h = IT.hist(id, house)
  local today = IT.today(id, house)
  local was = IT.move(id, house)
  if today then
    c.where:SetText("Market price at " .. hl)
    c.big:SetText(coins(today))
  elseif normal then
    c.where:SetText((sure == "rough" and "Around this at " or "Usually this at ") .. hl)
    c.big:SetText(coins(normal))
  else
    c.where:SetText("Not traded at " .. (hl ~= "" and hl or "your market") .. " lately")
    c.big:SetText("")
  end
  -- "-47% today · 38% below its normal price of 16g 32s"
  local bits = {}
  if was and today then bits[#bits + 1] = WHITE .. IT.pct(was, today) .. " today|r" end
  if today and normal and sure ~= "rough" then
    local p = math.floor(math.abs(today / normal - 1) * 100 + 0.5)
    if p < 1 then bits[#bits + 1] = S("grey") .. "right at its normal price|r"
    else bits[#bits + 1] = S("grey") .. p .. "% " .. (today > normal and "above" or "below") .. " its normal price of |r" .. coins(normal) end
  end
  c.vs:SetText(table.concat(bits, S("grey") .. " \194\183 |r"))
  -- the 10-day line, for the busiest items
  local drawn = h and drawLine(c, h.line)
  c.chart:SetShown(drawn and true or false)
  if drawn then
    c.from:SetText(ns.MarginUI.dateText and ns.MarginUI.dateText(time() - (#h.line - 1) * 86400) or "")
    c.span:SetText("Last " .. #h.line .. " days")
    c.to:SetText("Today")
  else
    c.from:SetText("") c.span:SetText("") c.to:SetText("")
  end
  -- the facts under it
  local facts = {}
  if h and h.cheapAt and h.cheap then facts[#facts + 1] = { "Cheapest market today", houseLabel(h.cheapAt) .. S("grey") .. " \194\183 |r" .. coins(h.cheap) } end
  if h then facts[#facts + 1] = { "Listed here / everywhere", h.here .. " / " .. h.all } end
  if h and h.sold then facts[#facts + 1] = { "Sold a day here", "about " .. h.sold } end
  if normal and today then facts[#facts + 1] = { "Normal price", coins(normal) .. (sure == "fair" and (S("grey") .. "  (fair: little history)|r") or "") } end
  local vendor
  if GetItemInfo then vendor = select(11, GetItemInfo(id)) end
  if type(vendor) == "number" and vendor > 0 then facts[#facts + 1] = { "Vendor", coins(vendor) } end
  local have = ns.MarginBags and ns.MarginBags.counts and ns.MarginBags.counts(id) or 0
  if have > 0 then facts[#facts + 1] = { "On your characters", tostring(have) } end
  local anchor = drawn and c.from or c.vs
  for i, row in ipairs(c.facts) do
    local f = facts[i]
    row[1]:ClearAllPoints()
    row[1]:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, i == 1 and -14 or -6)
    row[2]:ClearAllPoints()
    row[2]:SetPoint("LEFT", row[1], "LEFT", 250, 0)
    row[1]:SetText(f and f[1] or "")
    row[2]:SetText(f and f[2] or "")
    if f then anchor = row[1] end
  end
  local added = 0
  setButtons(v, "Add to shopping list", function()
    if not (ns.MarginShop and ns.MarginShop.addTable) then return end
    ns.MarginShop.addTable({ make = {}, buy = { { id, 1 } } })
    added = added + 1
    v.extra:SetLabel("Added " .. added)
    if ns.MarginHome and ns.MarginHome.refresh then pcall(ns.MarginHome.refresh) end
  end)
  v:Show()
  if view.Raise then view:Raise() end
end

-- ---- lists
local list, first = {}, 1
-- How many rows fit above Back: the home window is shorter with few sections. The rest scroll.
local function fits()
  local h = ns.MarginHome and tonumber(ns.MarginHome.height)
  if not h then return ROWS end
  return math.max(1, math.min(ROWS, math.floor((h - (44 + 24 + PAD) - 1 - 24 - 38) / ROW_H)))
end
IT.fits = fits   -- tests
local function drawList()
  local v = view
  local n = fits()
  for i, b in ipairs(v.rows) do
    local r = i <= n and list[first + i - 1]
    if r then
      b.name:SetText(r.name or "")
      b.mid:SetText(r.mid or "")
      b.value:SetText(r.value or "")
      if r.icon then b.icon:SetTexture(r.icon) b.icon:Show() b.name:SetPoint("LEFT", 24, 0)
      else b.icon:Hide() b.name:SetPoint("LEFT", 6, 0) end
      local tiles = rawget(b, "tiles") or {}
      b.tiles = tiles
      for _, t in ipairs(tiles) do t:Hide() end
      if r.tiles then   -- the zone's map, one tile per column across the row
        local n = #r.tiles
        for k, file in ipairs(r.tiles) do
          local t = tiles[k]
          if not t then t = b:CreateTexture(nil, "BACKGROUND") tiles[k] = t end
          t:ClearAllPoints()
          t:SetPoint("TOPLEFT", b, "TOPLEFT", (k - 1) / n * ROW_W, 0)
          t:SetSize(ROW_W / n, ROW_H)
          t:SetTexture(file)
          if t.SetTexCoord then t:SetTexCoord(0, 1, 0.42, 0.58) end
          t:Show()
        end
        b.art:Hide() b.shade:Show()
      elseif r.art then
        b.art:SetTexture(r.art)
        if b.art.SetTexCoord then b.art:SetTexCoord(0, 1, 0.42, 0.58) end   -- a band from the middle of the picture
        b.art:Show() b.shade:Show()
      else b.art:Hide() b.shade:Hide() end
      b:SetScript("OnClick", r.go and function() r.go(i) end or nil)
      b:Show()
    else
      b:Hide()
    end
  end
  v.note:SetText(#list > n and ((first) .. "-" .. math.min(#list, first + n - 1) .. " of " .. #list .. S("grey") .. "  (scroll)|r") or (v.note:GetText() or ""))
end
function IT.scroll(delta)
  if not (view and view:IsShown() and current and current.kind ~= "item") or #list <= fits() then return end
  first = math.max(1, math.min(#list - fits() + 1, first - (delta or 0) * 3))
  drawList()
end
local function showList(kind, label, note, rows, extra, extraGo)
  local v = ensure()
  if not v then return end
  current = { kind = kind }
  v.card:Hide()
  clearLists(v)
  list, first = rows, 1
  v.label:SetText(label)
  v.note:SetText(note or "")
  setButtons(v, extra, extraGo)
  drawList()
  v:Show()
  if v.Raise then v:Raise() end
end

-- All price moves at your house, biggest first.
function IT.showMoves()
  local by, order = IT.moves()
  local rows = {}
  for _, id in ipairs(order) do
    local m = by[id]
    local icon = (C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(id)) or (GetItemIcon and GetItemIcon(id))
    rows[#rows + 1] = { name = IT.colored(id), mid = coins(m[2]), value = WHITE .. IT.pct(m[1], m[2]) .. "|r", icon = icon,
      go = function() IT.showItem(id) end }
  end
  showList("moves", "ALL PRICE MOVES", "since yesterday \194\183 items that trade often", rows)
  if #rows == 0 then view.rows[1].name:SetText(S("grey") .. "Nothing moved more than it usually does since yesterday.|r") view.rows[1]:Show() end
end

-- ---- dungeons, each with its loading screen (the game's own picture, from your game files)
-- The dungeon's name without its wing ("Stratholme: Undead" -> "Stratholme"), and the game's picture for it: a
-- loading screen where the game has one (checked with GetFileIDFromPath, so a missing file is never drawn), else the
-- Adventure Guide's picture of the dungeon, else none. The names are the game files' own: "Strathome" is Blizzard's spelling.
local ART_NAMES = {
  ["Blackrock Spire"] = { "BlackrockSpire", "BlackRockSpire" }, ["Blackrock Depths"] = { "BlackrockDepths", "BlackRockDepths" },
  ["Dire Maul"] = { "DireMaul" }, ["Stratholme"] = { "Strathome", "Stratholme" }, ["Scholomance"] = { "Scholomance" },
  ["Scarlet Monastery"] = { "Monastery", "ScarletMonastery" }, ["Zul'Farrak"] = { "ZulFarrak" }, ["Sunken Temple"] = { "SunkenTemple", "TempleOfAtalHakkar" },
  ["Maraudon"] = { "Maraudon" }, ["Uldaman"] = { "Uldaman" }, ["Razorfen Downs"] = { "RazorfenDowns" },
  ["Razorfen Kraul"] = { "RazorfenKraul" }, ["Gnomeregan"] = { "Gnomeregan" }, ["The Stockade"] = { "Stockade", "StormwindStockade" },
  ["Stormwind Stockade"] = { "Stockade", "StormwindStockade" },   -- (the game's own name for it, in players' runs)
  ["Blackfathom Deeps"] = { "BlackfathomDeeps" }, ["Shadowfang Keep"] = { "ShadowfangKeep", "Shadowfang" },
  ["The Deadmines"] = { "Deadmines" }, ["Wailing Caverns"] = { "WailingCaverns" }, ["Ragefire Chasm"] = { "RagefireChasm", "OrgrimmarInstance" },
}
-- Forever's own dungeons (12/29/2026): their loading screens are wide ones, known by number (from the game's own tables).
local WIDE = {
  ["Blackmaw Hold"] = 7963784, ["The Shaper's Terrace"] = 7963783, ["The Drowned City"] = 7963741, ["Krol'dok Stronghold"] = 7963780,
  ["Alcaz Prison"] = 7963734, ["The Hall of Thanes"] = 7963781, ["Excavation Site"] = 7963777,
}
local isWide = {}
for _, id in pairs(WIDE) do isWide[id] = true end
local EJ_NAMES = { ["Sunken Temple"] = "Atal'Hakkar", ["The Stockade"] = "Stockade", ["Stormwind Stockade"] = "Stockade" }
local artCache, tileCache, blockCache = {}, {}, {}
-- ---------------------------------------------------------------- the item card (Zach, 12/23/2026: "Use Margin's own card")
-- Beside a row of the auction house window's Buy and Sell lists while the mouse is on it: what the item does (the game's
-- own lines) and what helps you buy or sell it. info(entry) gives { id, bag, slot, rows = { { label, value }, ... }, note }.
-- One frame, made the first time; it follows the list, so when the row gets another item the card does too.
local CARD_W, CARD_PAD, CARD_LINES, CARD_ROWS = 240, 11, 18, 4
local card
local function lineColor(c)
  local r, g, b = c and c.r or 1, c and c.g or 1, c and c.b or 1
  if g > 0.9 and r < 0.3 and b < 0.3 then return ns.MarginUI.rgb("pos") end        -- Use:, Equip:
  if r > 0.9 and g < 0.3 and b < 0.3 then return ns.MarginUI.rgb("neg") end        -- what you can't use yet
  if r > 0.9 and g > 0.9 and b > 0.9 then return ns.MarginUI.rgb("btnText") end
  if r == g and g == b then return ns.MarginUI.rgb("grey") end
  return r, g, b
end
-- The game's lines for it, without its vendor price: { { left, color, right, rightColor }, ... }, whether the game is still
-- fetching them, and its name in full. From the bag slot when there is one: gear "of the Owl" differs from piece to piece.
local function cardLines(id, bag, slot)
  local T, data = C_TooltipInfo, nil
  if not T then return {}, false end
  if bag and slot and T.GetBagItem then
    local ok, d = pcall(T.GetBagItem, bag, slot)
    if ok and type(d) == "table" and d.id == ns.MarginVersions.base(id) then data = d end
  end
  local link = ns.MarginVersions.link(id)
  if not data and link and T.GetHyperlink then
    local ok, d = pcall(T.GetHyperlink, link)
    if ok and type(d) == "table" then data = d end
  end
  id = ns.MarginVersions.base(id)
  if not data and T.GetItemByID then
    local ok, d = pcall(T.GetItemByID, id)
    if ok and type(d) == "table" then data = d end
  end
  if not (data and type(data.lines) == "table" and data.lines[1]) then return {}, true end
  local kinds = Enum and Enum.TooltipDataLineType
  local price, fetching = kinds and kinds.SellPrice, rawget(_G, "RETRIEVING_ITEM_INFO") or "Retrieving item information"
  local out, loading, title = {}, false, nil
  for i, l in ipairs(data.lines) do
    if TooltipUtil and TooltipUtil.SurfaceArgs then pcall(TooltipUtil.SurfaceArgs, l) end
    local left, right = l.leftText, l.rightText
    if issecretvalue and (issecretvalue(left) or issecretvalue(right)) then left = nil end
    if type(left) == "string" then
      if left:find(fetching, 1, true) then loading = true
      elseif i == 1 then
        local c = l.leftColor
        local function hex(v) return math.max(0, math.min(255, math.floor((v or 1) * 255 + 0.5))) end
        title = c and string.format("|cff%02x%02x%02x%s|r", hex(c.r), hex(c.g), hex(c.b), (left:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))) or nil
      elseif i > 1 and not (price and l.type == price) and #out < CARD_LINES then
        left = left:gsub("^%s+", ""):gsub("%s+$", "")
        if left ~= "" then
          out[#out + 1] = { left, l.leftColor, type(right) == "string" and right ~= "" and right or nil, l.rightColor }
        end
      end
    end
  end
  return out, loading, title
end
local function makeCard()
  local f = CreateFrame("Frame", "MarginToolsItemCard", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
  f:SetFrameStrata("TOOLTIP")
  f:SetClampedToScreen(true)
  f:SetWidth(CARD_W)
  f:SetHeight(100)
  if f.SetBackdrop then
    f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
    f:SetBackdropColor(ns.MarginUI.rgb("navy", 1))
    f:SetBackdropBorderColor(ns.MarginUI.rgb("line", 1))
  end
  if ns.MarginUI.round then ns.MarginUI.round(f, 6) end
  f.icon = f:CreateTexture(nil, "ARTWORK")
  f.icon:SetSize(28, 28)
  f.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)   -- without the icon's own border
  f.icon:SetPoint("TOPLEFT", CARD_PAD, -10)
  f.name = fs(f, 13)
  f.name:SetWordWrap(true)
  f.name:SetWidth(CARD_W - 2 * CARD_PAD - 37)
  f.name:SetPoint("LEFT", f.icon, "RIGHT", 9, 0)
  -- the lighter part under it: rounded with the card's corners, its top squared off by a plain strip
  f.low = f:CreateTexture(nil, "BACKGROUND", nil, -5)
  f.low:SetPoint("BOTTOMLEFT", 1, 1)
  f.low:SetPoint("BOTTOMRIGHT", -1, 1)
  if not (ns.MarginUI.roundTexture and ns.MarginUI.roundTexture(f.low, 6, ns.MarginUI.rgb("soft", 1))) then f.low:SetColorTexture(ns.MarginUI.rgb("soft", 1)) end
  f.lowTop = f:CreateTexture(nil, "BACKGROUND", nil, -4)
  f.lowTop:SetPoint("TOPLEFT", f.low, "TOPLEFT")
  f.lowTop:SetPoint("TOPRIGHT", f.low, "TOPRIGHT")
  f.lowTop:SetHeight(8)
  f.lowTop:SetColorTexture(ns.MarginUI.rgb("soft", 1))
  f.rule = f:CreateTexture(nil, "ARTWORK")
  f.rule:SetPoint("TOPLEFT", f.low, "TOPLEFT")
  f.rule:SetPoint("TOPRIGHT", f.low, "TOPRIGHT")
  f.rule:SetHeight(1)
  f.rule:SetColorTexture(ns.MarginUI.rgb("line", 1))
  f.lines, f.rows = {}, {}
  for i = 1, CARD_ROWS do
    local r = { label = fs(f, 11), value = fs(f, 11) }
    r.label:SetTextColor(ns.MarginUI.rgb("grey"))
    r.value:SetTextColor(1, 1, 1)
    r.value:SetJustifyH("RIGHT")
    r.label:SetPoint("TOPLEFT", f.low, "TOPLEFT", CARD_PAD - 1, -8 - (i - 1) * 18)
    r.value:SetPoint("TOPRIGHT", f.low, "TOPRIGHT", 1 - CARD_PAD, -8 - (i - 1) * 18)
    f.rows[i] = r
  end
  f.note = fs(f, 10)
  f.note:SetTextColor(ns.MarginUI.rgb("grey"))
  f.note:SetWordWrap(true)
  f.note:SetWidth(CARD_W - 2 * CARD_PAD)
  f:Hide()
  return f
end
-- The item's own lines, from the top down; returns how far down they end, and whether a line couldn't be measured yet.
local function drawLines(f, list)
  local y, unsure = 46, false
  y = math.max(y, 18 + (f.name:GetStringHeight() or 0))   -- (a long name on two or three lines)
  for i = 1, math.max(#list, #f.lines) do
    local l, t = f.lines[i], list[i]
    if t and not l then
      l = { left = fs(f, 11), right = fs(f, 11) }
      l.left:SetWordWrap(true)
      l.right:SetJustifyH("RIGHT")
      f.lines[i] = l
    end
    if t then
      l.right:SetText(t[3] or "")
      l.right:SetTextColor(lineColor(t[4]))
      l.left:SetWidth(CARD_W - 2 * CARD_PAD - (t[3] and (l.right:GetStringWidth() or 0) + 8 or 0))
      l.left:SetText(t[1])
      -- "(2 Min Cooldown)" on a line of its own rather than split over two, when that takes no more room
      local head, tail = t[1]:match("^(.+%S)%s+(%([^()]+%))$")
      if head then
        local tall = l.left:GetStringHeight() or 0
        l.left:SetText(head .. "\n" .. tail)
        if (l.left:GetStringHeight() or 0) > tall + 1 then l.left:SetText(t[1]) end
      end
      l.left:SetTextColor(lineColor(t[2]))
      l.left:ClearAllPoints() l.left:SetPoint("TOPLEFT", CARD_PAD, -y)
      l.right:ClearAllPoints() l.right:SetPoint("TOPRIGHT", -CARD_PAD, -y)
      l.left:Show() l.right:Show()
      local h = l.left:GetStringHeight() or 0
      if h < 1 then h, unsure = 13, true end
      y = y + h + 3
    else l.left:Hide() l.right:Hide() end
  end
  return y + (list[1] and 5 or 2), unsure
end
local now = {}   -- what it shows: the row and its info, the item, its text, when it was drawn
local function drawCard(f)
  local e = now.row and rawget(now.row, "entry")
  now.entry, now.drawnAt = e and e.id, GetTime()
  local ok, d = pcall(now.info, e)
  if not (e and ok and type(d) == "table") then f:Hide() return end
  -- its text: read when the item changes, and again while the game is still fetching it
  local key = d.id .. ":" .. tostring(d.bag) .. ":" .. tostring(d.slot)
  if now.key ~= key then now.key, now.list, now.loading, now.tries = key, nil, nil, 0 end
  if not now.list or (now.loading and now.tries < 20) then
    now.list, now.loading, now.title = cardLines(d.id, d.bag, d.slot)
    now.tries = now.tries + 1
  end
  local name = now.title or IT.colored(d.id)
  local pic = IT.iconFor(d.id)
  local sig = { key, name, tostring(pic), now.loading and "" or #now.list, d.note or "" }
  for _, l in ipairs(now.list) do sig[#sig + 1] = l[1] end
  for _, r in ipairs(d.rows) do sig[#sig + 1] = r[1] sig[#sig + 1] = r[2] end
  sig = table.concat(sig, "|")
  if now.sig == sig then return end
  now.sig = sig
  f.icon:SetTexture(pic or 134400)
  f.name:SetText(name)
  local y, unsure = drawLines(f, now.list)
  if unsure then now.sig = nil end   -- (laid out again next time)
  for i, r in ipairs(f.rows) do
    local v = d.rows[i]
    r.label:SetText(v and v[1] or "") r.value:SetText(v and v[2] or "")
  end
  local low = 11 + #d.rows * 18
  f.note:SetText(d.note or "")
  if d.note then
    f.note:ClearAllPoints()
    f.note:SetPoint("TOPLEFT", f.low, "TOPLEFT", CARD_PAD - 1, -10 - #d.rows * 18)
    low = low + (f.note:GetStringHeight() or 12) + 8
  end
  f.low:SetHeight(low)
  f:SetHeight(y + low + 1)
end
function IT.cardHide(row) if card and (not row or now.row == row) then now.row = nil card:Hide() end end
-- (window: the card goes beside it, for things that sit side by side in it)
function IT.card(row, info, window)
  if not (row and rawget(row, "entry")) then return end
  if not card then
    card = makeCard()
    local since = 0
    card:SetScript("OnUpdate", function(f, dt)
      since = since + (dt or 0)
      if since < 0.1 then return end
      since = 0
      local r = now.row
      if not (r and r:IsVisible() and (now.pad or r:IsMouseOver())) then IT.cardHide() return end   -- (closed, or the list got shorter)
      local e = rawget(r, "entry")
      if (e and e.id) ~= now.entry or GetTime() - now.drawnAt >= 0.5 then drawCard(f) end   -- (another item in this row: at once)
    end)
  end
  local f = card
  now.row, now.info = row, info
  now.pad = not row:IsMouseOver()   -- reached with a controller: it stays until the D-pad moves on
  -- as big as the window it's beside, level with the row; on the window's other side when there's no room
  local mine, whole = tonumber((row:GetEffectiveScale())) or 1, tonumber((UIParent:GetEffectiveScale())) or 1
  f:SetScale(whole > 0 and mine / whole or 1)
  local right, edge = tonumber((row:GetRight())), tonumber((UIParent:GetRight()))
  local far = window and right and tonumber((window:GetRight()))
  local over, back = far and far - right or 0, far and (tonumber((row:GetLeft())) or 0) - (tonumber((window:GetLeft())) or 0) or 0
  f:ClearAllPoints()
  if right and edge and (right + over + 12 + CARD_W) * mine > edge * whole then f:SetPoint("RIGHT", row, "LEFT", -12 - back, 0)
  else f:SetPoint("LEFT", row, "RIGHT", 12 + over, 0) end
  f:Show()
  drawCard(f)
end
IT.cardFrame = function() return card end   -- tests
-- The lines Buy and Sell share: the usual price here and how many sell a day (the market's busiest items only).
function IT.cardPrices(rows, id)
  local usual, sure = nil, nil
  if ns.MarginAuction and ns.MarginAuction.normal then usual, sure = ns.MarginAuction.normal(id) end
  if usual then rows[#rows + 1] = { "Usual price", (sure == "rough" and "~" or "") .. coins(usual) } end
  local h = IT.hist(id)
  if h and h.sold and h.sold > 0 then
    rows[#rows + 1] = { "Sold a day", (tostring(math.floor(h.sold)):reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", "")) }
  end
  return rows
end

function IT.reset() moveCache, histCache, names, nameOf, artCache, tileCache, blockCache = {}, {}, nil, nil, {}, {}, {} end   -- tests
local function ejArt(base)
  if not (EJ_GetNumTiers and EJ_SelectTier and EJ_GetInstanceByIndex) then return nil end
  local want = (EJ_NAMES[base] or base):lower()
  local found
  local was = EJ_GetCurrentTier and select(2, pcall(EJ_GetCurrentTier)) or nil   -- (put the journal back where it was)
  pcall(function()
    for tier = 1, EJ_GetNumTiers() do
      EJ_SelectTier(tier)
      for _, raid in ipairs({ false, true }) do
        local i = 1
        while true do
          local _, name, _, bg, _, lore = EJ_GetInstanceByIndex(i, raid)
          if not name then break end
          local low = tostring(name):lower()
          if low:find(want, 1, true) or want:find(low, 1, true) then found = lore or bg break end
          i = i + 1
        end
        if found then return end
      end
      if found then return end
    end
  end)
  if type(was) == "number" then pcall(EJ_SelectTier, was) end
  return found
end
function IT.art(dungeon)
  local base = tostring(dungeon or ""):match("^(.-):") or tostring(dungeon or "")
  if artCache[base] ~= nil then return artCache[base] or nil end
  local pick = WIDE[base] or false
  for _, n in ipairs(pick and {} or ART_NAMES[base] or { (base:gsub("[^%a]", "")) }) do
    local path = "Interface\\Glues\\LoadingScreens\\LoadScreen" .. n
    if GetFileIDFromPath and GetFileIDFromPath(path) then pick = path break end
  end
  if not pick then pick = ejArt(base) or false end
  artCache[base] = pick
  return pick or nil
end

-- The part of a dungeon's picture that fills a card shape times as wide as it's high, never stretched: across, how much of
-- the picture's width; mid, how far down its middle is. Only from the painting itself: on the old screens (4 to 3) the
-- game's logo reaches 23% down and the frame starts at 80%, on the wide ones (16 to 9) a plain border does, at 16% and 84%.
function IT.artCrop(t, file, shape, across, mid)
  if not t.SetTexCoord then return end
  local kind, top, bottom = 4 / 3, 0.235, 0.795
  if isWide[file] then kind, top, bottom = 16 / 9, 0.165, 0.835 end
  local tall = math.min(bottom - top, across / shape * kind)
  across = tall * shape / kind
  mid = math.max(top + tall / 2, math.min(bottom - tall / 2, mid))
  t:SetTexCoord(0.5 - across / 2, 0.5 + across / 2, mid - tall / 2, mid + tall / 2)
end

-- ---- this week's leaderboards (Prices.lua "boards", from players' uploaded full clears)
-- The week starts Tuesday 16:00 UTC (8 AM Pacific in winter), as on margintools.app.
function IT.weekStart(now)
  now = now or time()
  local u = date("!*t", now)
  local start = now - ((u.wday - 3) % 7) * 86400 - (u.hour * 3600 + u.min * 60 + u.sec) + 16 * 3600
  if start > now then start = start - 7 * 86400 end
  return start
end
-- Your best full clear of a dungeon this week: { clear secs, gold per hour, gold } (each nil when none)
function IT.myBest(dungeon)
  local d = gdb()
  local from = IT.weekStart()
  local fast, gph, gold
  for _, r in ipairs(d and d.runs or {}) do
    if r.clear and (r.start or 0) >= from and (r.w or r.i) == dungeon then
      local v = r.cv or r.value or 0   -- (the clear's value: loot farmed on after it doesn't count)
      if not fast or r.clear < fast then fast = r.clear end
      local rate = v * 3600 / math.max(r.clear, 60)
      if v > 0 and (not gph or rate > gph) then gph = rate end
      if v > 0 and (not gold or v > gold) then gold = v end
    end
  end
  return fast, gph, gold
end
-- Where a value would rank on a board (lower is better for "fast"): a number, or nil past the 10th.
function IT.rank(list, value, lowerBetter)
  if not value then return nil end
  local better = 0
  for _, e in ipairs(list or {}) do
    if (lowerBetter and e[2] < value) or (not lowerBetter and e[2] > value) then better = better + 1 end
  end
  if better >= 10 then return nil end
  return better + 1
end
function IT.boardLines(dungeon)
  local b = ns.MarginPrices and ns.MarginPrices.boards and ns.MarginPrices.boards[dungeon]
  local clock = ns.MarginGold and ns.MarginGold.clock or function(x) return tostring(x) end
  local mf, mg, mo = IT.myBest(dungeon)
  local lines = { S("grey") .. "THIS WEEK'S BOARD|r" }
  local function who(n) return (n and n ~= "") and (WHITE .. n .. "|r") or (S("grey") .. "A Margin player|r") end
  local function line(label, list, mine, fmt, lower)
    local top = list and list[1]
    local t = label .. ": " .. (top and (who(top[1]) .. " " .. WHITE .. fmt(top[2]) .. "|r") or (S("grey") .. "no full clears yet|r"))
    if mine then
      local rk = IT.rank(list, mine, lower)
      t = t .. S("grey") .. " \194\183 yours " .. fmt(mine) .. (rk and (" (#" .. rk .. ")") or " (not in the top 10)") .. "|r"
    end
    return t
  end
  lines[#lines + 1] = line("Fastest", b and b.fast, mf, function(x) return clock(x) end, true)
  lines[#lines + 1] = line("Gold per hour", b and b.gph, mg, function(x) return "~" .. coins(x) end)
  lines[#lines + 1] = line("Gold in one run", b and b.gold, mo, function(x) return coins(x) end)
  return lines
end

local function openDungeon(r, rowIndex)
  local v = view
  local o = v.open
  -- under the row you clicked, the rows below it make way
  for i = rowIndex + 1, ROWS do v.rows[i]:Hide() end
  o:ClearAllPoints()
  o:SetPoint("TOPLEFT", v.rows[rowIndex], "BOTTOMLEFT", 0, -2)
  o:SetPoint("TOPRIGHT", v.rows[rowIndex], "BOTTOMRIGHT", 0, -2)
  local art = IT.art(r.d[1])
  for _, l in ipairs(o.lines) do l:SetText("") end
  local lines = {
    S("grey") .. "MOST VALUABLE DROPS (A CLEAR)|r",
  }
  for _, drop in ipairs(r.d[8] or {}) do lines[#lines + 1] = drop[1] .. S("grey") .. " \194\183 |r" .. coins(drop[2]) end
  lines[#lines + 1] = S("grey") .. (r.d[7] == 1 and "Clear time from players' own recorded runs." or "Clear time estimated from the dungeon's mobs until players record runs.") .. "|r"
  lines[#lines + 1] = ""
  for _, l in ipairs(IT.boardLines(r.d[1])) do lines[#lines + 1] = l end
  for i, t in ipairs(lines) do if o.lines[i] then o.lines[i]:SetText(t) end end
  if art then
    o.art:SetTexture(art)
    if o.art.SetTexCoord then o.art:SetTexCoord(0, 1, 0.2, 0.8) end
    o.art:Show()
    -- the loading screen first, then it fades back and the drops come up (Animations and sounds; else at once)
    local function apply(k)
      o.shade:SetAlpha(0.9 * k)
      for _, l in ipairs(o.lines) do l:SetAlpha(k) end
    end
    if ns.MarginUI.tween then ns.MarginUI.tween("dungeonArt", 0, 1, 0.5, apply) else apply(1) end
  else
    o.art:Hide()
    o.shade:SetAlpha(0.9)
    for _, l in ipairs(o.lines) do l:SetAlpha(1) end
  end
  o:Show()
end

function IT.showDungeons()
  local house = myHouse()
  local all = house and ns.MarginPrices and ns.MarginPrices.dungeons and ns.MarginPrices.dungeons[house] or {}
  local rows = {}
  for _, d in ipairs(all) do
    local r = { d = d }
    r.name = WHITE .. d[1] .. "|r" .. S("grey") .. "  " .. (d[5] ~= "" and d[5] or "") .. "|r"
    r.mid = d[4] .. " min" .. S("grey") .. " \194\183 |r" .. coins(d[3]) .. S("grey") .. " a run|r"
    r.value = WHITE .. "~" .. coins(d[2]) .. "/hr|r"
    r.art = IT.art(d[1])
    r.go = function()
      local again = current and current.open == d[1]
      view.open:Hide()
      if again then current.open = nil first = 1 drawList() return end
      -- it moves to the top of the list, its loading screen opening under it
      for k, x in ipairs(list) do if x == r then first = k end end
      drawList()
      current.open = d[1]
      openDungeon(r, 1)
    end
    rows[#rows + 1] = r
  end
  showList("dungeons", "BEST DUNGEONS", "gold per hour for one player of the usual group", rows)
  if #rows == 0 then   -- (no auction house picked yet is the usual reason for a new player, not an old file)
    view.rows[1].name:SetText(S("grey") .. (house and "No dungeon values in this price file. Update Margin Tools for today's."
      or "Pick your auction house first: /margin house") .. "|r")
    view.rows[1]:Show()
  end
end

-- ---- a zone's own map art (the world map's tiles from your game files), for the route rows (12/18/2026)
-- A band from the middle row of tiles, one texture per column: { fileID, ... } and the column count, or nil.
function IT.zoneTiles(map)
  if not map then return nil end
  if tileCache[map] ~= nil then return tileCache[map] or nil end
  local pick = false
  pcall(function()
    local layers = C_Map and C_Map.GetMapArtLayers and C_Map.GetMapArtLayers(map)
    local L = layers and layers[1]
    local files = C_Map.GetMapArtLayerTextures and C_Map.GetMapArtLayerTextures(map, 1)
    if not (L and files and #files > 0 and (L.tileWidth or 0) > 0) then return end
    local cols = math.ceil(L.layerWidth / L.tileWidth)
    local rowsN = math.ceil(L.layerHeight / L.tileHeight)
    local mid = math.floor((rowsN - 1) / 2)
    local band = {}
    for c = 1, cols do band[c] = files[mid * cols + c] end
    if #band == cols then pick = band end
  end)
  tileCache[map] = pick
  return pick or nil
end

-- The middle of a zone's map, twice as wide as it's tall, for the home window's ROUTE card (12/21/2026):
-- { files, columns, rows } with the files row by row, or nil. Only whole tiles from the middle (the edge ones are part empty).
function IT.zoneBlock(map)
  if not map then return nil end
  if blockCache[map] ~= nil then return blockCache[map] or nil end
  local pick = false
  pcall(function()
    local layers = C_Map and C_Map.GetMapArtLayers and C_Map.GetMapArtLayers(map)
    local L = layers and layers[1]
    local files = C_Map.GetMapArtLayerTextures and C_Map.GetMapArtLayerTextures(map, 1)
    if not (L and files and #files > 0 and (L.tileWidth or 0) > 0 and (L.tileHeight or 0) > 0) then return end
    local cols, rowsN = math.ceil(L.layerWidth / L.tileWidth), math.ceil(L.layerHeight / L.tileHeight)
    local rh = math.max(1, math.min(math.floor(rowsN / 2), math.floor(cols / 2)))
    local cw = math.min(cols, rh * 2)
    local c0, r0 = math.floor((cols - cw) / 2), math.floor((rowsN - rh) / 2)
    local out = {}
    for r = 0, rh - 1 do
      for c = 1, cw do out[#out + 1] = files[(r0 + r) * cols + c0 + c] end
    end
    if #out == cw * rh then pick = { files = out, cols = cw, rows = rh } end
  end)
  blockCache[map] = pick
  return pick or nil
end
-- An item's id, by name when the price file has no id for it (files from before 1.9.8, a dungeon's drops).
function IT.idFor(id, name)
  if not (id and id > 0) and type(name) == "string" and name ~= "" then
    local text = ns.MarginPrices and ns.MarginPrices.names
    local function find(n)
      local at = type(text) == "string" and (text:find("^" .. n .. "|", 1, true) or (text:sub(-#n - 1) == "^" .. n and #text - #n))
      return at and tonumber(text:sub(math.max(1, at - 14), at - 1):match("(%d+)%^%d$"))
    end
    id = find(name)
    if not id then   -- "Glowstar Rod of Healing": the plain item has the same icon
      local plain = name:match("^(.+) of .+$")
      id = plain and find(plain)
    end
  end
  return id and id > 0 and id or nil
end
function IT.iconFor(id, name)
  id = ns.MarginVersions.base(IT.idFor(id, name))
  if not id then return nil end
  return (C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(id)) or (GetItemIcon and GetItemIcon(id)) or nil
end

-- ---- every farm route, best gold per hour first (click one to start it)
function IT.showRoutes()
  local all = ns.MarginRoute and ns.MarginRoute.allRanked and ns.MarginRoute.allRanked() or {}
  local rows = {}
  for _, x in ipairs(all) do
    local r = x.route
    rows[#rows + 1] = {
      name = WHITE .. r.zone .. "|r" .. S("grey") .. "  " .. ns.MarginRoute.fullWord(r) .. "|r",
      mid = "skill " .. (r.skill or 0) .. S("grey") .. " \194\183 |r" .. math.floor((r.mins or 0) + 0.5) .. " min loop",
      value = x.est and x.est > 0 and (WHITE .. "~" .. coins(x.est) .. "/hr|r") or (S("grey") .. "no price yet|r"),
      tiles = IT.zoneTiles(r.map),
      go = function() if ns.MarginRoute and ns.MarginRoute.start then ns.MarginRoute.start(r) end IT.close() end,
    }
  end
  showList("routes", "FARM ROUTES", "click one to start it", rows)
  if #rows == 0 then view.rows[1].name:SetText(S("grey") .. "No routes in this copy. Update Margin Tools for the latest.|r") view.rows[1]:Show() end
end

function IT.close()
  current = nil
  if view then view:Hide() end
end

-- ---------------------------------------------------------------- /margin art: the loading screens, full screen
-- One dungeon at a time, as big as the screen, so you can take a screenshot of each (Print Screen) for
-- margintools.app. Click (or any key) for the next; Esc stops.
local artWin, artList, artAt
function IT.artShow()
  artList = {}
  local seen = {}
  local house = myHouse()
  local src = (house and ns.MarginPrices and ns.MarginPrices.dungeons and ns.MarginPrices.dungeons[house]) or {}
  local bases = {}
  for _, d in ipairs(src) do bases[#bases + 1] = d[1] end
  for name in pairs(ART_NAMES) do bases[#bases + 1] = name end
  for _, n in ipairs(bases) do
    local base = tostring(n):match("^(.-):") or n
    local art = not seen[base] and IT.art(base)
    seen[base] = true
    if art then artList[#artList + 1] = { base, art } end
  end
  table.sort(artList, function(a, b) return a[1] < b[1] end)
  if #artList == 0 then
    DEFAULT_CHAT_FRAME:AddMessage(S("gold") .. "Margin Tools|r: no loading screens found in your game files.")
    return
  end
  if not artWin then
    artWin = CreateFrame("Button", "MarginToolsArt", UIParent)
    artWin:SetAllPoints(UIParent)
    artWin:SetFrameStrata("FULLSCREEN_DIALOG")
    artWin.bg = artWin:CreateTexture(nil, "BACKGROUND")
    artWin.bg:SetAllPoints()
    artWin.bg:SetColorTexture(0, 0, 0, 1)
    artWin.pic = artWin:CreateTexture(nil, "ARTWORK")
    artWin.pic:SetAllPoints()
    artWin.cap = fs(artWin, 12, ns.MarginUI.C.grey)
    artWin.cap:SetPoint("BOTTOM", 0, 12)
    artWin:SetScript("OnClick", function() IT.artNext() end)
    if ns.MarginUI.escapable then ns.MarginUI.escapable(artWin) end
  end
  artAt = 0
  artWin:Show()
  IT.artNext()
end
function IT.artNext()
  if not (artWin and artList) then return end
  artAt = artAt + 1
  local a = artList[artAt]
  if not a then artWin:Hide() return end
  artWin.pic:SetTexture(a[2])
  artWin.cap:SetText(a[1] .. "  (" .. artAt .. " of " .. #artList .. ")   Print Screen, then click for the next. Esc stops.")
end
