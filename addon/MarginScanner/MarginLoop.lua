-- Margin Tools: the loop a farm route runs (2.0). Routes.lua carries every stop in a zone with what grows there, the
-- Full loop's order and a ready-made Short loop. This file turns that into the loop you asked for:
--   Short or Full; only some herbs or veins (Focus); only what you have the skill for; round areas you want to avoid;
--   and either way round.
-- Short and Full as they come cost nothing to make. Anything else is worked out once, when you change it.
-- No windows here: MarginRoute.lua runs the loop, MarginHubPages.lua has the page.

local ns = select(2, ...)   -- Margin Tools' own table: what the files share, so none of it is global
local LP = {}
ns.MarginLoop = LP

-- The same numbers as routes/build_routes.py, so the addon's estimates match the file's.
local SPEED, PATH, GATHER, FOUND = 11, 1.3, 4, 0.6
local BACK = { Herbalism = 600, Mining = 1200 }
-- (a hunting ground has only its one loop: nothing to shorten)
local SHORT = { Herbalism = { 8, 15 }, Mining = { 10, 20 }, Skinning = { 0, 999 } }
-- Skinning is on foot, with a fight, the loot and the knife for each (routes/build_skins.py): what a stop holds is
-- already what's usually there.
local function costs(prof)
  if prof == "Skinning" then return 7, 32, 1 end
  return SPEED, GATHER, FOUND
end
local RIDGE = 5
local RIDGE_COLS, RIDGE_ROWS, RIDGE_WIDE = 58, 39, 15   -- cells of a zone's mountain map, and hex digits a row
local AVOID_YARDS = 200            -- how far round a spot you avoid the loop stays clear
local AVOID_KEEP = 12              -- avoided spots kept per zone
LP.AVOID_YARDS = AVOID_YARDS

-- ---------------------------------------------------------------- what the file says
local parsed = setmetatable({}, { __mode = "k" })
-- A route's stops: { x, y, { [node number] = nodes expected up }, total }, in Full loop order. Nil for a route without
-- them (community routes, older files).
function LP.stops(r)
  if parsed[r] ~= nil then return parsed[r] or nil end
  parsed[r] = false
  if type(r.st) ~= "string" or r.st == "" then return nil end
  local kinds, list = {}, {}
  for k in tostring(r.ks or ""):gmatch("%d+") do kinds[#kinds + 1] = tonumber(k) end
  for part in r.st:gmatch("[^;]+") do
    local x, y, rest = part:match("^(%-?[%d.]+),(%-?[%d.]+)(.*)$")
    local at, total = {}, 0
    for l, n in (rest or ""):gmatch("(%l)(%d+)") do
      local node = kinds[l:byte() - 96]
      if node then at[node] = tonumber(n) / 100 total = total + at[node] end
    end
    if x then list[#list + 1] = { tonumber(x), tonumber(y), at, total } end
  end
  if #list < 3 then return nil end
  parsed[r] = list
  return list
end

-- What grows on a route: { { node = number, name, item, skill, share } }, most common first.
function LP.kinds(r)
  local stops = LP.stops(r)
  if not stops then return {} end
  local by, all = {}, 0
  for _, q in ipairs(stops) do
    for node, n in pairs(q[3]) do by[node] = (by[node] or 0) + n all = all + n end
  end
  local out = {}
  for node, n in pairs(by) do
    local info = ns.MarginRouteItems and ns.MarginRouteItems[node] or {}
    out[#out + 1] = { node = node, name = ns.MarginRouteNodes and ns.MarginRouteNodes[node] or "?", item = info[1], skill = info[3] or 0, share = n / all }
  end
  table.sort(out, function(a, b) if a.share ~= b.share then return a.share > b.share end return a.node < b.node end)
  return out
end

-- ---------------------------------------------------------------- the ground
local function ridgeAt(text, x, y)
  local cx = math.min(RIDGE_COLS - 1, math.max(0, math.floor(x * RIDGE_COLS / 100)))
  local cy = math.min(RIDGE_ROWS - 1, math.max(0, math.floor(y * RIDGE_ROWS / 100)))
  local digit = tonumber(text:sub(cy * RIDGE_WIDE + math.floor(cx / 4) + 1, cy * RIDGE_WIDE + math.floor(cx / 4) + 1), 16) or 0
  return math.floor(digit / 2 ^ (3 - cx % 4)) % 2 == 1
end
LP.ridgeAt = function(map, x, y) local t = ns.MarginRouteRidges and ns.MarginRouteRidges[map] return t and ridgeAt(t, x, y) or false end

-- How many times its length a leg costs: 1 on open ground, up to 5 over mountains.
local function groundCost(text, a, b)
  if not text then return 1 end
  local n = math.max(1, math.ceil(math.max(math.abs(a[1] - b[1]) * RIDGE_COLS, math.abs(a[2] - b[2]) * RIDGE_ROWS) / 100))
  local on = 0
  for i = 1, n do
    local t = (i - 0.5) / n
    if ridgeAt(text, a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t) then on = on + 1 end
  end
  return 1 + (RIDGE - 1) * on / n
end

-- Yards from point p to the leg a-b (all in yards).
local function gap(px, py, ax, ay, bx, by)
  local dx, dy = bx - ax, by - ay
  local len = dx * dx + dy * dy
  local t = len > 0 and math.max(0, math.min(1, ((px - ax) * dx + (py - ay) * dy) / len)) or 0
  local ex, ey = px - ax - dx * t, py - ay - dy * t
  return math.sqrt(ex * ex + ey * ey)
end

-- An avoided area is a spot { x, y } (a circle, AVOID_YARDS round it) or a shape you drew { x1, y1, x2, y2, x3, y3, ... }.
local function inShape(a, x, y)
  local inside, n = false, #a / 2
  local jx, jy = a[n * 2 - 1], a[n * 2]
  for i = 1, n do
    local ix, iy = a[i * 2 - 1], a[i * 2]
    if (iy > y) ~= (jy > y) and x < (jx - ix) * (y - iy) / (jy - iy) + ix then inside = not inside end
    jx, jy = ix, iy
  end
  return inside
end
function LP.covers(a, x, y, size)
  if #a >= 6 then return inShape(a, x, y) end
  local e, s = (x - a[1]) / 100 * size[1], (y - a[2]) / 100 * size[2]
  return e * e + s * s <= AVOID_YARDS * AVOID_YARDS
end
local function side(ax, ay, bx, by, x, y) return (bx - ax) * (y - ay) - (by - ay) * (x - ax) end
-- Does the leg p-q go through it?
local function goesThrough(a, px, py, qx, qy, size)
  if #a < 6 then
    return gap(a[1] / 100 * size[1], a[2] / 100 * size[2], px / 100 * size[1], py / 100 * size[2],
      qx / 100 * size[1], qy / 100 * size[2]) < AVOID_YARDS
  end
  local n = #a / 2
  local jx, jy = a[n * 2 - 1], a[n * 2]
  for i = 1, n do
    local ix, iy = a[i * 2 - 1], a[i * 2]
    if side(px, py, qx, qy, jx, jy) * side(px, py, qx, qy, ix, iy) < 0
      and side(jx, jy, ix, iy, px, py) * side(jx, jy, ix, iy, qx, qy) < 0 then return true end
    jx, jy = ix, iy
  end
  return false
end

-- ---------------------------------------------------------------- the shortest way round
local function twoOpt(cost, order)
  local n = #order
  local better, rounds = true, 0
  while better and rounds < 40 do
    better, rounds = false, rounds + 1
    for i = 1, n - 1 do
      local a = order[i]
      for j = i + 2, i == 1 and n - 1 or n do
        local b, c, e = order[i + 1], order[j], order[j % n + 1]
        if cost[a][b] + cost[c][e] > cost[a][c] + cost[b][e] + 0.001 then
          local lo, hi = i + 1, j
          while lo < hi do order[lo], order[hi] = order[hi], order[lo] lo, hi = lo + 1, hi - 1 end
          better = true
        end
      end
    end
  end
  return order
end

-- Starts from each stop's nearest neighbour, then untangles it.
local function tour(cost, list)
  local left, order = {}, { list[1] }
  for i = 2, #list do left[list[i]] = true end
  for _ = 2, #list do
    local last, near = order[#order], nil
    for k in pairs(left) do
      if not near or cost[last][k] < cost[last][near] or (cost[last][k] == cost[last][near] and k < near) then near = k end
    end
    left[near] = nil
    order[#order + 1] = near
  end
  return twoOpt(cost, order)
end

local function measure(yards, stops, order, back, prof)
  local speed, gather, found = costs(prof)
  local length, up = 0, 0
  for i, a in ipairs(order) do
    length = length + yards[a][order[i % #order + 1]]
    up = up + stops[a].up
  end
  local secs = length * PATH / speed + up * gather
  return secs / 60, up * math.min(1, secs / back) * found * 3600 / math.max(secs, 60)
end

-- A stop's place as text: how the things learned on your runs name it.
function LP.spot(x, y) return string.format("%.1f,%.1f", x, y) end

-- ---------------------------------------------------------------- the loop you asked for
-- o: { full = true, focus = { [node number] = true }, skill = your skill, avoid = { areas }, reverse = true,
--      skip = { [stop] = true } (kept turning up empty), ways = { { x, y, x2, y2, yards you really rode } } }
-- Returns { pts = { x, y, ... }, ni = { node number, ... }, mins, nph, mix = { { item, per node } }, kind = "short" or
-- "full", only = "why there's nothing" } or nil when the route has no stops of its own.
function LP.build(r, o)
  local all = LP.stops(r)
  if not all then return nil end
  o = o or {}
  local focus = o.focus and next(o.focus) and o.focus or nil
  local avoid = o.avoid and #o.avoid > 0 and o.avoid or nil
  local size = ns.MarginRoute and ns.MarginRoute.mapSize and ns.MarginRoute.mapSize(r.map) or { 4000, 2667 }
  local function wanted(node)
    if focus and not focus[node] then return false end
    local info = ns.MarginRouteItems and ns.MarginRouteItems[node]
    return not (o.skill and info and (info[3] or 0) > o.skill)
  end
  local list, custom = {}, avoid ~= nil
  for i, q in ipairs(all) do
    local up, top = 0, nil
    for node, n in pairs(q[3]) do
      if wanted(node) then
        up = up + n
        if not top or n > q[3][top] or (n == q[3][top] and node < top) then top = node end
      else
        custom = true
      end
    end
    local clear = up > 0
    for _, a in ipairs(clear and avoid or {}) do
      if LP.covers(a, q[1], q[2], size) then clear = false break end
    end
    if clear then list[#list + 1] = { i = i, x = q[1], y = q[2], up = up, top = top, at = q[3] } end
  end
  local skip = o.skip and next(o.skip) and o.skip or nil
  if custom and skip then   -- (a loop as it comes keeps its order: the empty ones are taken out of it below)
    for k = #list, 1, -1 do if skip[list[k].i] then table.remove(list, k) end end
  end
  local speed, gather = costs(r.prof)
  local back, want = r.back or BACK[r.prof] or 600, SHORT[r.prof] or SHORT.Herbalism
  local order, mins, nph, kind = {}, nil, nil, "full"
  if not custom then   -- as it comes from the file
    if r.sh and not o.full then
      for i in tostring(r.sh):gmatch("%d+") do order[#order + 1] = tonumber(i) end
      mins, nph, kind = r.sm, r.sn, "short"
    else
      for i = 1, #list do order[i] = i end
      mins, nph = r.fm, r.fn
    end
    if skip then
      local kept = {}
      for _, i in ipairs(order) do if not skip[i] then kept[#kept + 1] = i end end
      if #kept < #order and #kept > 3 then
        local text = ns.MarginRouteRidges and ns.MarginRouteRidges[r.map]
        local function time(loop)
          local length, up = 0, 0
          for k, i in ipairs(loop) do
            local a, b = list[i], list[loop[k % #loop + 1]]
            local e, w = (a.x - b.x) / 100 * size[1], (a.y - b.y) / 100 * size[2]
            length, up = length + math.sqrt(e * e + w * w) * groundCost(text, { a.x, a.y }, { b.x, b.y }), up + a.up
          end
          local secs = length * PATH / speed + up * gather
          return secs, up * math.min(1, secs / back) / secs
        end
        local s0, n0 = time(order)
        local s1, n1 = time(kept)
        order, mins, nph = kept, mins and mins * s1 / s0, nph and nph * n1 / n0
      end
    end
  elseif #list < 3 then
    return { only = #list == 0 and "none" or "few", pts = {}, ni = {}, mins = 0, nph = 0, mix = {}, kind = "full" }
  else
    local yards, cost = {}, {}
    local text = ns.MarginRouteRidges and ns.MarginRouteRidges[r.map]
    for a = 1, #list do yards[a], cost[a] = { [a] = 0 }, { [a] = 0 } end
    for a = 2, #list do
      local p = list[a]
      for b = 1, a - 1 do
        local q = list[b]
        local e, s = (p.x - q.x) / 100 * size[1], (p.y - q.y) / 100 * size[2]
        local d = math.sqrt(e * e + s * s)
        local c = d * groundCost(text, { p.x, p.y }, { q.x, q.y })
        for _, v in ipairs(avoid or {}) do
          if goesThrough(v, p.x, p.y, q.x, q.y, size) then c = c * 8 break end
        end
        yards[a][b], yards[b][a], cost[a][b], cost[b][a] = d, d, c, c
      end
    end
    if o.ways and #o.ways > 0 then   -- a leg you had to go the long way round for costs what you really rode
      local at = {}
      for i, q in ipairs(list) do at[LP.spot(q.x, q.y)] = i end
      for _, w in ipairs(o.ways) do
        local a, b = at[LP.spot(w[1], w[2])], at[LP.spot(w[3], w[4])]
        if a and b and a ~= b and w[5] > cost[a][b] then cost[a][b], cost[b][a] = w[5], w[5] end
      end
    end
    local whole = {}
    for i = 1, #list do whole[i] = i end
    order = tour(cost, whole)
    mins, nph = measure(yards, list, order, back, r.prof)
    if not o.full and mins > want[2] then
      local best = 0
      local keep
      local function shorten(loop)   -- leave out the stop that saves the most running for each node it gives up
        local dropped = 0
        while #loop > 4 do
          local m, per = measure(cost, list, loop, back, r.prof)   -- (timed with the ways round, as the ready-made ones)
          if m < want[1] then return end
          if m <= want[2] and per > best then
            best, keep = per, { mins = m }
            for i, v in ipairs(loop) do keep[i] = v end
          end
          local n, worst, at = #loop, -math.huge, 1
          for j = 1, n do
            local before, here, after = loop[(j - 2) % n + 1], loop[j], loop[j % n + 1]
            local saves = (cost[before][here] + cost[here][after] - cost[before][after]) / (list[here].up + 0.02)
            if saves > worst then worst, at = saves, j end
          end
          table.remove(loop, at)
          dropped = dropped + 1
          if dropped % 10 == 0 then twoOpt(cost, loop) end
        end
      end
      local n = #list
      local near = math.max(6, math.min(n - 1, math.floor(n * 1.5 * want[2] / mins + 0.5)))
      local copy = {}
      for i, v in ipairs(order) do copy[i] = v end
      shorten(copy)
      for s = 0, 5 do   -- and from the stops round a few places, for zones in two halves
        local c = order[math.floor(s * n / 6) + 1]
        local some = {}
        for i = 1, n do some[i] = i end
        table.sort(some, function(a, b) if cost[c][a] ~= cost[c][b] then return cost[c][a] < cost[c][b] end return a < b end)
        for i = n, near + 1, -1 do some[i] = nil end
        shorten(tour(cost, some))
      end
      if keep then
        order = {}
        for i, v in ipairs(keep) do order[i] = v end
        mins, nph, kind = keep.mins, best, "short"
      end
    end
  end
  local plan = { pts = {}, ni = {}, mins = mins, nph = nph, mix = {}, kind = kind, custom = custom }
  local n, up, by = #order, 0, {}
  for k = 1, n do
    local q = list[order[o.reverse and n - k + 1 or k]]
    plan.pts[k * 2 - 1], plan.pts[k * 2], plan.ni[k] = q.x, q.y, q.top
    for node, c in pairs(q.at) do
      if wanted(node) then by[node] = (by[node] or 0) + c up = up + c end
    end
  end
  local nodes = {}
  plan.by = {}   -- how much of what you'd find is what
  for node, c in pairs(by) do nodes[#nodes + 1] = node plan.by[node] = up > 0 and c / up or 0 end
  table.sort(nodes, function(a, b) if by[a] ~= by[b] then return by[a] > by[b] end return a < b end)
  for _, node in ipairs(nodes) do
    local info = ns.MarginRouteItems and ns.MarginRouteItems[node]
    if info and info[1] and info[1] > 0 then plan.mix[#plan.mix + 1] = { info[1], by[node] / up * (info[2] or 1), node } end
  end
  return plan
end

-- ---------------------------------------------------------------- what you picked, per route
-- gold.loops[route id] = { full, reverse, all (show what's above your skill too), focus = { node name = true } }
-- gold.avoid[map] = { { x, y } or { x1, y1, x2, y2, ... }, ... }: for the zone, so both of its routes stay clear.
local function gold() return MarginScannerDB and MarginScannerDB.gold end
function LP.picks(r)
  local g = gold()
  return g and g.loops and g.loops[r.id] or {}
end
function LP.pick(r, key, value)
  local g = gold()
  if not g then return end
  g.loops = g.loops or {}
  local p = g.loops[r.id] or {}
  p[key] = value or nil
  g.loops[r.id] = next(p) and p or nil
end
function LP.toggleFocus(r, name)
  local f = {}
  for k in pairs(LP.picks(r).focus or {}) do f[k] = true end
  f[name] = not f[name] or nil
  LP.pick(r, "focus", next(f) and f or nil)
end
function LP.avoided(map)
  local g = gold()
  return g and g.avoid and g.avoid[map] or {}
end
local function tenth(v) return math.floor(v * 10 + 0.5) / 10 end
local function keepArea(map, area)
  local g = gold()
  if not (g and map) then return end
  g.avoid = g.avoid or {}
  local list = g.avoid[map] or {}
  g.avoid[map] = list
  list[#list + 1] = area
  while #list > AVOID_KEEP do table.remove(list, 1) end
end
function LP.avoid(map, x, y) if x then keepArea(map, { tenth(x), tenth(y) }) end end
-- A shape drawn on the map (x, y, ... as the mouse went). Kept with at most SHAPE_POINTS corners. False when it's too
-- small to be a shape: a click, or a shaky one.
local SHAPE_POINTS = 24
function LP.avoidShape(map, drawn, closer)   -- closer: how many times nearer than the whole zone the map is
  local least = 1.5 / (closer or 1)
  local x0, x1, y0, y1 = 100, 0, 100, 0
  for i = 1, #drawn, 2 do
    x0, x1 = math.min(x0, drawn[i]), math.max(x1, drawn[i])
    y0, y1 = math.min(y0, drawn[i + 1]), math.max(y1, drawn[i + 1])
  end
  if #drawn < 6 or x1 - x0 < least or y1 - y0 < least then return false end
  local n = #drawn / 2
  local step, area = math.max(1, n / SHAPE_POINTS), {}
  for k = 0, math.min(n, SHAPE_POINTS) - 1 do
    local i = math.floor(k * step)
    area[#area + 1], area[#area + 2] = tenth(drawn[i * 2 + 1]), tenth(drawn[i * 2 + 2])
  end
  keepArea(map, area)
  return true
end
function LP.clearAvoided(map)
  local g = gold()
  if g and g.avoid then g.avoid[map] = nil end
end

-- Reverse picked by hand: that way round is kept when the route starts (else it starts the way you're facing).
LP.turned = {}
function LP.turn(r)
  LP.turned[r.id] = true
  LP.pick(r, "reverse", not LP.picks(r).reverse)
end

-- ---------------------------------------------------------------- learned on your own runs (stays on your PC)
-- gold.empty["route id|x,y"] = times in a row you came by and gathered nothing. A stop leaves the loop once that's
-- more than bad luck: the fewer herbs it usually has up, the more visits it takes. Gathering there brings it back.
-- gold.ways["route id,ax,ay,bx,by"] = "yards;x,y,x,y...": how you really got from one stop to the next where the
-- straight line didn't work (MarginRoute.lua records and follows them).
local EMPTY_MIN, EMPTY_MAX, EMPTY_SHARE = 4, 12, 0.25
function LP.emptyKey(r, x, y) return r.id .. "|" .. LP.spot(x, y) end
function LP.empties(r)   -- -> { [stop] = true }, how many
  local g, stops = gold(), LP.stops(r)
  local out, n = {}, 0
  if not (g and g.empty and next(g.empty) and stops) then return out, n end
  for i, q in ipairs(stops) do
    local times = g.empty[LP.emptyKey(r, q[1], q[2])]
    local need = math.max(EMPTY_MIN, math.min(EMPTY_MAX, math.ceil(3 / (FOUND * math.max(q[4], 0.05)))))
    if times and times >= need and n < math.floor(#stops * EMPTY_SHARE) then out[i] = true n = n + 1 end
  end
  return out, n
end
function LP.forgetEmpties(r)
  local g = gold()
  for key in pairs(g and g.empty or {}) do
    if key:sub(1, #r.id + 1) == r.id .. "|" then g.empty[key] = nil end
  end
end
local function waysOf(r)
  local out, g = {}, gold()
  for key, v in pairs(g and g.ways or {}) do
    local ax, ay, bx, by = key:match("^" .. r.id:gsub("%p", "%%%0") .. ",([%d.]+),([%d.]+),([%d.]+),([%d.]+)$")
    local yards = tonumber(tostring(v):match("^(%d+)"))
    if ax and yards then out[#out + 1] = { tonumber(ax), tonumber(ay), tonumber(bx), tonumber(by), yards } end
  end
  return out
end

-- Your skill in a gathering profession, or nil when you don't have it (then nothing is left out).
-- The Skinning spell is called what the skill is, in the game's own language.
function LP.skinName()
  if LP.skinWord == nil then
    local s = C_Spell and C_Spell.GetSpellInfo and C_Spell.GetSpellInfo(8613)
    LP.skinWord = s and s.name or GetSpellInfo and (GetSpellInfo(8613)) or false
  end
  return LP.skinWord
end
function LP.skill(prof)
  if not (GetNumSkillLines and GetSkillLineInfo) then return nil end
  local own = prof == "Skinning" and LP.skinName() or prof
  for i = 1, GetNumSkillLines() do
    local ok, name, _, _, rank, _, bonus = pcall(GetSkillLineInfo, i)
    if ok and (name == prof or name == own) then return tonumber(rank) and tonumber(rank) + (tonumber(bonus) or 0) or nil end
  end
end

-- The loop for a route with your picks. Kept until a pick, your skill or an avoided area changes.
local made = setmetatable({}, { __mode = "k" })
function LP.plan(r)
  if not LP.stops(r) then return nil end
  local p = LP.picks(r)
  local skill = not p.all and LP.skill(r.prof) or nil
  local focus, names = {}, {}
  for i, name in ipairs(ns.MarginRouteNodes or {}) do
    if p.focus and p.focus[name] then focus[i] = true names[#names + 1] = i end
  end
  if r.prof == "Skinning" and p.focus then   -- (beasts are numbered apart from herbs and veins)
    for _, k in ipairs(LP.kinds(r)) do if p.focus[k.name] then focus[k.node] = true names[#names + 1] = k.node end end
    table.sort(names)
  end
  local top = 0   -- only the skill steps on this route matter: a skill-up rarely changes the loop
  if skill then for _, k in ipairs(LP.kinds(r)) do if k.skill <= skill and k.skill > top then top = k.skill end end end
  if skill and top == 0 and r.prof == "Skinning" then skill = nil end   -- (nothing there for you yet: what it will be, not an empty map)
  local spots = {}
  for _, a in ipairs(LP.avoided(r.map)) do spots[#spots + 1] = table.concat(a, ",") end
  local skip = LP.empties(r)
  local gone = {}
  for i in pairs(skip) do gone[#gone + 1] = i end
  table.sort(gone)
  local key = table.concat({ p.full and "full" or "short", p.reverse and "back" or "", skill and top or "all", table.concat(names, "."), table.concat(spots, ";"), table.concat(gone, ".") }, "|")
  local m = made[r]
  if m and m.key == key then return m.plan end
  local plan = LP.build(r, { full = p.full, reverse = p.reverse, skill = skill, focus = focus, avoid = LP.avoided(r.map), skip = skip, ways = waysOf(r) })
  made[r] = { key = key, plan = plan }
  return plan
end
