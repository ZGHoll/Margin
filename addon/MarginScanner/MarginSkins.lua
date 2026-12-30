-- Margin Tools: skinning (12/29/2026, Zach: "We need to add skinning."). Four things:
--   the hunting grounds of Skins.lua, put with the herb and ore routes, so the list, the map, the arrow, Focus and the
--     areas you avoid work the same for them;
--   what a beast is worth: what one skin gives on average and what it drops itself, at your auction house's prices;
--   your own pace: once you've skinned 20 in a ground, its gold per hour goes by how fast you really were;
--   the skins you take (gold.skins), as text: "map,x,y,creature,level,time,item*how many+item*how many". They go in your
--     uploads like herb spots do ("Share with Margin"; /margin nodes off stops both): where, which beast and what it
--     gave, nothing about you. That's how places nobody has data for, like Mount Hyjal, get in.
-- No windows here: MarginHubPages.lua has the pages.

local SK = {}
MarginSkins = SK

local BASE = 1000                      -- a beast's number among the route nodes: far above every herb and vein
local KEPT, IN_CODE = 2000, 400        -- skins kept, and how many of the newest an upload code carries
local PACE_NEED, PACE_GAP, NEAR = 20, 300, 130   -- skins before your pace counts; a longer pause isn't hunting; yards from a stop
local ROW = "^(%d+),([%d.]+),([%d.]+),(%d+),(%d+),(%d+),([%d*+]+)$"

local function gold() return MarginScannerDB and MarginScannerDB.gold end

-- The Skinning a beast takes: nothing special up to level 10, ten a level up to 20, then five times its level.
function SK.skillFor(level) return level <= 10 and 1 or level <= 20 and (level - 10) * 10 or level * 5 end

-- ---------------------------------------------------------------- the hunting grounds
local beasts = {}                      -- node number -> { creature, name, low, high, skin text, own text }
do
  local D = MarginSkinData
  if type(D) == "table" and D.beasts and D.grounds then
    MarginRoutes, MarginRouteNodes, MarginRouteItems = MarginRoutes or {}, MarginRouteNodes or {}, MarginRouteItems or {}
    local have = {}
    for _, r in ipairs(MarginRoutes) do have[r.id] = true end
    for i, b in ipairs(D.beasts) do
      local item, n = tostring(b[5]):match("^(%d+):([%d.]+)")
      beasts[BASE + i] = b
      MarginRouteNodes[BASE + i] = b[2]
      MarginRouteItems[BASE + i] = { tonumber(item) or 0, tonumber(n) or 0, SK.skillFor(b[4]) }
    end
    for _, r in ipairs(D.grounds) do
      r.prof, r.mins = "Skinning", r.fm
      if not have[r.id] then MarginRoutes[#MarginRoutes + 1] = r end
    end
  end
end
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

-- ---------------------------------------------------------------- what a beast is worth
-- What you'd get for one, after the auction house's cut; never less than a vendor pays. Read from the price file alone:
-- asking the game about hundreds of items at once would make it stutter.
local function price(id, vendor)
  local d, G = gold(), MarginGold
  local house = d and d.house
  local P, c = MarginPrices and MarginPrices.prices, nil
  if house then
    local p = P and P[house] and P[house][id]
    if p and p > 0 then c = p
    elseif MarginAuction and MarginAuction.normal then
      local n, how = MarginAuction.normal(id, house)
      if n and n > 0 and how ~= "rough" then c = how == "fair" and n * 0.5 or n end   -- (few listed: half, as for dungeon drops)
    end
    if c and G and G.cutFor then c = c * (1 - G.cutFor(house)) end
  elseif G and G.averageOf then
    c = (G.averageOf(id) or 0) * 0.95
  end
  return math.max(vendor or 0, c or 0)
end
local worth, worthFor, worthOf = {}, nil, nil
local function clear()   -- (worked out again only for another house or another price file)
  local house, P = (gold() or {}).house or "", MarginPrices and MarginPrices.prices or false
  if worthFor == house and worthOf == P then return end
  worth, worthFor, worthOf = {}, house, P
end
local function beastWorth(node)        -- -> { skin = copper, own = copper }
  local w = worth[node]
  if w then return w end
  w = { skin = 0, own = 0 }
  local b = beasts[node]
  if b then
    for id, n in tostring(b[5]):gmatch("(%d+):([%d.]+)") do w.skin = w.skin + price(tonumber(id)) * tonumber(n) end
    for id, n, v in tostring(b[6]):gmatch("(%d+):([%d.]+):(%d+)") do w.own = w.own + price(tonumber(id), tonumber(v)) * tonumber(n) end
  end
  worth[node] = w
  return w
end
local shares = setmetatable({}, { __mode = "k" })
local function sharesOf(r, by)         -- how much of a ground each beast is; by: only those (your picks)
  if by then return by end
  if not shares[r] then
    local s = {}
    for _, k in ipairs(MarginLoop.kinds(r)) do s[k.node] = k.share end
    shares[r] = s
  end
  return shares[r]
end
-- An average beast of a ground: copper from its skin, copper from what it drops itself.
function SK.each(r, by)
  clear()
  local skin, own = 0, 0
  for node, share in pairs(sharesOf(r, by)) do
    local w = beastWorth(node)
    skin, own = skin + w.skin * share, own + w.own * share
  end
  return skin, own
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
  for id, q in pairs(n) do out[#out + 1] = { id, q, price(id) * q } end
  table.sort(out, function(a, b) if a[3] ~= b[3] then return a[3] > b[3] end if a[2] ~= b[2] then return a[2] > b[2] end return a[1] < b[1] end)
  return out
end

-- ---------------------------------------------------------------- your own pace
local function yards(size, ax, ay, bx, by)
  local e, s = (ax - bx) / 100 * size[1], (ay - by) / 100 * size[2]
  return math.sqrt(e * e + s * s)
end
local read = { key = nil }             -- your skins by zone, and each ground's pace, until there's a new skin
local function rowsOf(map)
  local list = (gold() or {}).skins or {}
  local key = #list .. "|" .. tostring(list[#list])
  if read.key ~= key then
    read = { key = key, by = {}, pace = setmetatable({}, { __mode = "k" }) }
    for _, row in ipairs(list) do
      local m, x, y, npc, level, at, got = tostring(row):match(ROW)
      m = tonumber(m)
      if m then
        read.by[m] = read.by[m] or {}
        table.insert(read.by[m], { x = tonumber(x), y = tonumber(y), npc = tonumber(npc), level = tonumber(level), at = tonumber(at), got = got })
      end
    end
    for _, l in pairs(read.by) do table.sort(l, function(a, b) return a.at < b.at end) end
  end
  return read.by[map] or {}, read
end
SK.rows = function(map) return (rowsOf(map)) end
-- How many an hour you skin there, and how many skins that goes by; nil until there are 20.
function SK.pace(r)
  local rows, now = rowsOf(r.map)
  if now.pace[r] == nil then
    now.pace[r] = false
    local size = #rows >= PACE_NEED and MarginRoute and MarginRoute.mapSize and MarginRoute.mapSize(r.map)
    if size then
      local n, gaps, secs, last = 0, 0, 0, nil
      for _, q in ipairs(rows) do
        local here = false
        for _, s in ipairs(MarginLoop.stops(r) or {}) do
          if yards(size, q.x, q.y, s[1], s[2]) <= NEAR then here = true break end
        end
        if here then
          n = n + 1
          local gap = last and q.at - last or nil
          if gap and gap >= 0 and gap <= PACE_GAP then gaps, secs = gaps + 1, secs + gap end
          last = q.at
        end
      end
      if n >= PACE_NEED and gaps >= PACE_NEED / 2 and secs > 0 then now.pace[r] = { math.max(10, math.min(240, gaps * 3600 / secs)), n } end
    end
  end
  local p = now.pace[r]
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
  doneAt = doneAt % 10 + 1
  done[doneAt] = guid
  if MarginRoute and MarginRoute.skinned then MarginRoute.skinned() end
  if not d.nodeLog or not MarginUI.on("gather") then return end
  local map, x, y = MarginRoute.playerPos()
  if not (map and x and y) or (x == 0 and y == 0) then return end
  local got = {}
  for i = 1, GetNumLootItems and GetNumLootItems() or 0 do
    local link = GetLootSlotLink and GetLootSlotLink(i)
    local id = link and not secret(link) and tonumber(tostring(link):match("item:(%d+)"))
    local n = GetLootSlotInfo and select(3, GetLootSlotInfo(i))
    if id then got[#got + 1] = id .. "*" .. (type(n) == "number" and not secret(n) and n > 0 and math.floor(n) or 1) end
  end
  if #got == 0 then return end
  d.skins = type(d.skins) == "table" and d.skins or {}
  table.insert(d.skins, string.format("%d,%.1f,%.1f,%d,%d,%d,%s", map, x * 100, y * 100, npc, levelOf(guid), time(), table.concat(got, "+")))
  while #d.skins > KEPT do table.remove(d.skins, 1) end
end
-- For an upload code: the newest ones, or nil when there are none or you don't share.
function SK.codeLines()
  local d = gold()
  local list = d and d.nodeLog and type(d.skins) == "table" and d.skins or {}
  local out = {}
  for i = math.max(1, #list - IN_CODE + 1), #list do
    if tostring(list[i]):match(ROW) then out[#out + 1] = list[i] end
  end
  return #out > 0 and out or nil
end
