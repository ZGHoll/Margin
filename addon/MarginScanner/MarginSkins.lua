-- Margin Tools: skinning (12/29/2026, Zach: "We need to add skinning."). Four things:
--   the hunting grounds of Skins.lua, put with the herb and ore routes, so the list, the map, the arrow, Focus and the
--     areas you avoid work the same for them;
--   what a beast is worth: what one skin gives on average and what it drops itself, at your auction house's prices;
--   your own pace: once you've skinned 20 in a ground, its gold per hour goes by how fast you really were;
--   the skins you take (gold.skins), as text: "map,x,y,creature,level,time,item*how many+item*how many". They go in your
--     uploads like herb spots do ("Share with Margin"; /margin nodes off stops both): where, which beast and what it
--     gave, nothing about you. That's how places nobody has data for, like Mount Hyjal, get in.
-- No windows here: MarginHubPages.lua has the pages.

local ns = select(2, ...)   -- Margin Tools' own table: what the files share, so none of it is global
ns.takeIn("MarginUI", "MarginPrices", "MarginRoutes", "MarginRouteNodes", "MarginRouteItems", "MarginRouteNodeIDs", "MarginRouteRidges", "MarginSkinData")
local SK = {}
ns.MarginSkins = SK

local BASE = 1000                      -- a beast's number among the route nodes: far above every herb and vein
local KEPT = 2000                      -- skins kept (an upload code carries them all: only a player's newest upload counts)
local PACE_NEED, PACE_GAP, PACE_OF, NEAR = 20, 300, 300, 130   -- skins before your pace counts; a longer pause isn't hunting; it goes by a
                                                               -- zone's newest 300; yards from a stop
local ROW = "^(%d+),([%d.]+),([%d.]+),(%d+),(%d+),(%d+),([%d*+]+)$"

local function gold() return MarginScannerDB and MarginScannerDB.gold end

-- The Skinning a beast takes: nothing special up to level 10, ten a level up to 20, then five times its level.
function SK.skillFor(level) return level <= 10 and 1 or level <= 20 and (level - 10) * 10 or level * 5 end

-- ---------------------------------------------------------------- the hunting grounds
local beasts = {}                      -- node number -> { creature, name, low, high, skin text, own text }
do
  local D = ns.MarginSkinData
  if type(D) == "table" and D.beasts and D.grounds then
    ns.MarginRoutes, ns.MarginRouteNodes, ns.MarginRouteItems = ns.MarginRoutes or {}, ns.MarginRouteNodes or {}, ns.MarginRouteItems or {}
    local have = {}
    for _, r in ipairs(ns.MarginRoutes) do have[r.id] = true end
    for i, b in ipairs(D.beasts) do
      local item, n = tostring(b[5]):match("^(%d+):([%d.]+)")
      beasts[BASE + i] = b
      ns.MarginRouteNodes[BASE + i] = b[2]
      ns.MarginRouteItems[BASE + i] = { tonumber(item) or 0, tonumber(n) or 0, SK.skillFor(b[4]) }
    end
    for _, r in ipairs(D.grounds) do
      r.prof, r.mins = "Skinning", r.fm
      if not have[r.id] then ns.MarginRoutes[#ns.MarginRoutes + 1] = r end
    end
  end
end
local leather = {}                     -- every item a skin is known to give
for _, b in pairs(beasts) do for id in tostring(b[5]):gmatch("(%d+):") do leather[tonumber(id)] = true end end
function SK.is(r) return r ~= nil and r.prof == "Skinning" end
function SK.what(r) return tostring(r.what or "Skins") .. (r.where and " (" .. r.where .. ")" or "") end   -- "Turtles (north)": the zone has more of them
function SK.levels(r) return r.low == r.high and "level " .. r.low or "level " .. r.low .. " to " .. r.high end
-- An estimate reads as one: whole gold from a gold up.
function SK.round(c)
  c = c or 0
  return c >= 10000 and math.floor(c / 10000 + 0.5) * 10000 or math.floor(c / 100 + 0.5) * 100
end

-- Where they stand, for the map: { { x, y }, ... }
local spots = setmetatable({}, { __mode = "k" })
function SK.spots(r)
  if not spots[r] then
    local l = {}
    for x, y in tostring(r.sp or ""):gmatch("([%d.]+),([%d.]+)") do l[#l + 1] = { tonumber(x), tonumber(y) } end
    spots[r] = l
  end
  return spots[r]
end
-- What of its zone a ground takes up: its middle in percent, and how many times closer the map can come.
local views = setmetatable({}, { __mode = "k" })
function SK.view(r)
  if not views[r] then
    local x1, x2, y1, y2 = 100, 0, 100, 0
    for _, p in ipairs(SK.spots(r)) do x1, x2, y1, y2 = math.min(x1, p[1]), math.max(x2, p[1]), math.min(y1, p[2]), math.max(y2, p[2]) end
    if x2 < x1 then x1, x2, y1, y2 = 0, 100, 0, 100 end
    views[r] = { (x1 + x2) / 2, (y1 + y2) / 2, math.max(1, math.min(3.6, 72 / math.max(x2 - x1, y2 - y1, 1))) }
  end
  return views[r]
end

-- ---------------------------------------------------------------- what a beast is worth
-- What you'd get for one, after the auction house's cut; never less than a vendor pays. Read from the price file alone:
-- asking the game about hundreds of items at once would make it stutter.
local function price(id, vendor)
  local d, G = gold(), ns.MarginGold
  local house = d and d.house
  local P, c = ns.MarginPrices and ns.MarginPrices.prices, nil
  if house then
    local p = P and P[house] and P[house][id]
    local n, how
    if ns.MarginAuction and ns.MarginAuction.normal then n, how = ns.MarginAuction.normal(id, house) end
    -- (8 times its usual price or more today is somebody's hope: every Scorpid Stinger up for 2g, 40 copper the day before, 01/01/2027)
    if p and p > 0 then c = n and n > 0 and p >= 8 * n and n or p
    elseif n and n > 0 and how ~= "rough" then c = how == "fair" and n * 0.5 or n end   -- (few listed: half, as for dungeon drops)
    if c and G and G.cutFor then c = c * (1 - G.cutFor(house)) end
  elseif G and G.averageOf then
    c = (G.averageOf(id) or 0) * 0.95
  end
  return math.max(vendor or 0, c or 0)
end
-- What sells less in a day than an hour of skinning can give (the price file's skinSold): { [item] = sold a day }. So many
-- of it count at the auction house's price, the rest at a vendor's: one grey tooth listed at 1g isn't 8g an hour.
local slow = {}
local worth, worthFor, worthOf = {}, nil, nil
local function clear()   -- (worked out again only for another house or another price file)
  local house, P = (gold() or {}).house or "", ns.MarginPrices and ns.MarginPrices.prices or false
  if worthFor == house and worthOf == P then return end
  worth, worthFor, worthOf, slow = {}, house, P, {}
  local text = ns.MarginPrices and type(ns.MarginPrices.skinSold) == "table" and ns.MarginPrices.skinSold[house]
  for id, n in tostring(text or ""):gmatch("(%d+):(%d+)") do slow[tonumber(id)] = tonumber(n) end
end
local function beastWorth(node)        -- -> { skin = copper, own = copper, slow = { { item, how many, copper over a vendor's, "skin" or "own" }, ... } }
  local w = worth[node]
  if w then return w end
  w = { skin = 0, own = 0, slow = {} }
  local function add(kind, id, n, vendor)
    local each = price(id, vendor)
    w[kind] = w[kind] + each * n
    if slow[id] and each > (vendor or 0) then w.slow[#w.slow + 1] = { id, n, each - (vendor or 0), kind } end
  end
  local b = beasts[node]
  if b then
    for id, n in tostring(b[5]):gmatch("(%d+):([%d.]+)") do add("skin", tonumber(id), tonumber(n)) end
    for id, n, v in tostring(b[6]):gmatch("(%d+):([%d.]+):(%d+)") do add("own", tonumber(id), tonumber(n), tonumber(v)) end
  end
  worth[node] = w
  return w
end
local shares = setmetatable({}, { __mode = "k" })
local function sharesOf(r, by)         -- how much of a ground each beast is; by: only those (your picks)
  if by then return by end
  if not shares[r] then
    local s = {}
    for _, k in ipairs(ns.MarginLoop.kinds(r)) do s[k.node] = k.share end
    shares[r] = s
  end
  return shares[r]
end
-- How much of an hour's worth of an item a day of buyers takes (1: all of it). q: how many one beast gives.
local function sells(r, id, q)
  local perHour = (q or 0) * (r.fn or 0)
  return slow[id] and perHour > 0 and math.min(1, slow[id] / perHour) or 1
end
-- An average beast of a ground: copper from its skin, copper from what it drops itself.
function SK.each(r, by)
  clear()
  local sum, some, much = { skin = 0, own = 0 }, {}, {}
  for node, share in pairs(sharesOf(r, by)) do
    local w = beastWorth(node)
    sum.skin, sum.own = sum.skin + w.skin * share, sum.own + w.own * share
    for _, s in ipairs(w.slow) do
      some[#some + 1] = { s[1], s[2] * share * s[3], s[4] }
      much[s[1]] = (much[s[1]] or 0) + s[2] * share
    end
  end
  for _, s in ipairs(some) do sum[s[3]] = sum[s[3]] - s[2] * (1 - sells(r, s[1], much[s[1]])) end
  return sum.skin, sum.own
end
-- What one gives on average, what's worth most first: { { item, how many, copper }, ... }
function SK.gives(r, by)
  clear()
  local n, out = {}, {}
  for node, share in pairs(sharesOf(r, by)) do
    for id, q in tostring((beasts[node] or {})[5]):gmatch("(%d+):([%d.]+)") do
      id = tonumber(id)
      n[id] = (n[id] or 0) + tonumber(q) * share
    end
  end
  for id, q in pairs(n) do out[#out + 1] = { id, q, price(id) * q * sells(r, id, q) } end
  table.sort(out, function(a, b) if a[3] ~= b[3] then return a[3] > b[3] end if a[2] ~= b[2] then return a[2] > b[2] end return a[1] < b[1] end)
  return out
end

-- ---------------------------------------------------------------- your own pace
local function yards(size, ax, ay, bx, by)
  local e, s = (ax - bx) / 100 * size[1], (ay - by) / 100 * size[2]
  return math.sqrt(e * e + s * s)
end
local read = {}                        -- your skins by zone, and each ground's pace
local function take(row)
  local m, x, y, _, _, at = tostring(row):match(ROW)
  m = tonumber(m)
  if not m then return end
  local l = read.by[m] or {}
  read.by[m] = l
  l[#l + 1] = { x = tonumber(x), y = tonumber(y), at = tonumber(at) }
  read.pace[m] = nil
end
local function rowsOf(map)
  local list = (gold() or {}).skins
  list = type(list) == "table" and list or {}
  local n, last = #list, list[#list]
  if read.list ~= list or read.n ~= n or read.last ~= last then
    -- one more skin is just added: reading them all again after each would cost a moment while you're out there
    if read.list == list and n > 1 and list[n - 1] == read.last and (n == read.n or n == read.n + 1) then take(last)
    else
      read = { by = {}, pace = {} }
      for _, row in ipairs(list) do take(row) end
      for _, l in pairs(read.by) do table.sort(l, function(a, b) return a.at < b.at end) end
    end
    read.list, read.n, read.last = list, n, last
  end
  read.pace[map] = read.pace[map] or {}
  return read.by[map] or {}, read.pace[map]
end
-- How many an hour you skin there, and how many skins that goes by; nil until there are 20.
function SK.pace(r)
  local rows, known = rowsOf(r.map)
  if known[r] == nil then
    known[r] = false
    local size = #rows >= PACE_NEED and ns.MarginRoute and ns.MarginRoute.mapSize and ns.MarginRoute.mapSize(r.map)
    if size then
      local n, gaps, secs, last = 0, 0, 0, nil
      for i = math.max(1, #rows - PACE_OF + 1), #rows do
        local q, here = rows[i], false
        for _, s in ipairs(ns.MarginLoop.stops(r) or {}) do
          if yards(size, q.x, q.y, s[1], s[2]) <= NEAR then here = true break end
        end
        if here then
          n = n + 1
          local gap = last and q.at - last or nil
          if gap and gap >= 0 and gap <= PACE_GAP then gaps, secs = gaps + 1, secs + gap end
          last = q.at
        end
      end
      if n >= PACE_NEED and gaps >= PACE_NEED / 2 and secs > 0 then known[r] = { math.max(10, math.min(240, gaps * 3600 / secs)), n } end
    end
  end
  local p = known[r]
  if p then return p[1], p[2] end
end
-- Minutes a loop and beasts an hour, as much faster or slower than the estimate as you are there. (With some beasts
-- ticked there are fewer to skin, however fast you are, so it's never simply your number.)
function SK.paced(r, mins, perHour)
  local own = SK.pace(r)
  if not (own and mins and perHour and (r.fn or 0) > 0) then return mins, perHour end
  return mins * r.fn / own, perHour * own / r.fn
end
function SK.estimate(r, perHour, by)   -- (rounded here, so it reads the same wherever it's shown)
  local skin, own = SK.each(r, by)
  return SK.round((skin + own) * (perHour or 0))
end

-- ---------------------------------------------------------------- the skins you take
local done, doneAt = {}, 0             -- corpses counted (a loot window opened again isn't a second skin)
local function secret(v) return issecretvalue and issecretvalue(v) or false end
local function levelOf(guid)
  for _, unit in ipairs({ "target", "mouseover" }) do
    local g = UnitGUID and UnitGUID(unit)
    if g and not secret(g) and g == guid then
      local l = UnitLevel(unit)
      if type(l) == "number" and not secret(l) and l > 0 then return l end
    end
  end
  return 0
end
-- From MarginGold.lua: a corpse's loot opened right after your Skinning cast.
function SK.looted(guid)
  local d = gold()
  if type(guid) ~= "string" or secret(guid) or (IsInInstance and (IsInInstance())) then return end
  local npc = tonumber(guid:match("^%a+%-%d+%-%d+%-%d+%-%d+%-(%d+)%-"))
  if not (d and npc) then return end
  for _, g in ipairs(done) do if g == guid then return end end
  local got, skin = {}, false
  for i = 1, GetNumLootItems and GetNumLootItems() or 0 do
    local link = GetLootSlotLink and GetLootSlotLink(i)
    local id = link and not secret(link) and tonumber(tostring(link):match("item:(%d+)"))
    local n = GetLootSlotInfo and select(3, GetLootSlotInfo(i))
    if id then
      got[#got + 1] = id .. "*" .. (type(n) == "number" and not secret(n) and n > 0 and math.floor(n) or 1)
      skin = skin or leather[id] or ns.MarginGold.itemKind(id) == "skin"
    end
  end
  if not skin then return end                  -- (whatever that was, nothing came off a beast)
  doneAt = doneAt % 10 + 1
  done[doneAt] = guid
  if ns.MarginRoute and ns.MarginRoute.skinned then ns.MarginRoute.skinned() end
  if not d.nodeLog or not ns.MarginUI.on("gather") then return end
  local map, x, y = ns.MarginRoute.playerPos()
  if not (map and x and y) or (x == 0 and y == 0) then return end
  d.skins = type(d.skins) == "table" and d.skins or {}
  table.insert(d.skins, string.format("%d,%.1f,%.1f,%d,%d,%d,%s", map, x * 100, y * 100, npc, levelOf(guid), time(), table.concat(got, "+")))
  while #d.skins > KEPT do table.remove(d.skins, 1) end
end
-- For an upload code: all of them, or nil when there are none or you don't share.
function SK.codeLines()
  local d = gold()
  local list = d and d.nodeLog and type(d.skins) == "table" and d.skins or {}
  local out = {}
  for i = 1, #list do
    if tostring(list[i]):match(ROW) then out[#out + 1] = list[i] end
  end
  return #out > 0 and out or nil
end
