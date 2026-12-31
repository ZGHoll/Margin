-- Margin Tools: farm routes. /margin route picks a herb or ore route for the zone you're in (Routes.lua, the same
-- routes as Farm routes on margintools.app) and walks you round it, with no other addons needed:
--   * a part of the gold window: an arrow to the next stop, its node and distance, a bar round the loop, your lap's
--     time and nodes, and Options (skip, reverse, avoid, focus, loop length, stop);
--   * a floating gold arrow (drag it anywhere, right-click skips a stop; /margin arrow off hides it);
--   * the route on the minimap (the way ahead) and the world map (what you've done fades).
-- Kept quiet on purpose (Zach, 12/21/2026: "a little too cluttered"): the line and your next stop, the rest in the menu.
-- It learns from your runs: stops that keep being empty drop out (MarginLoop.lua), and where the straight line didn't
-- work, the way you really rode is what the line and the arrow follow next time (gold.ways). Both stay on your PC.
-- TomTom's arrow can be added as well (/margin route tomtom on), but isn't needed.
-- Updates ten times a second only while a route is running.

local ns = select(2, ...)   -- Margin Tools' own table: what the files share, so none of it is global
local MR = {}
ns.MarginRoute = MR

local ARRIVE_YARDS = 45            -- standing in a stop: within 45 yards of its middle
-- The arrow moves on before that, once your tracking shows what's there. How far tracking reaches isn't something the
-- game tells an addon (people quote 100 to 185 yards), so it starts careful; /margin route range measures yours. A
-- stop's nodes can be STOP_SPREAD yards from its middle, so that much comes off.
local NEAR_YARDS, STOP_SPREAD = 60, 45
-- Your herb and ore tracking shows a node well before you reach it, so you can tell a spot is empty from a distance.
-- Once you've come within SEEN_YARDS of the point and then head away from it (PASSED_YARDS further than your
-- closest), Margin takes it as checked and moves on, so you never have to drive onto an empty spot.
local SEEN_YARDS = 90
local PASSED_YARDS = 20
local closest                      -- your closest distance so far to the current point
local TICK = 0.1
local MEDIA = "Interface\\AddOns\\MarginScanner\\Media\\"
local GREY = ns.MarginUI.C.grey
local GOLD_HI = ns.MarginUI.C.goldHi
local GOLDC = "|cffd6b26a"
ns.MarginUI.onTheme(function(S) GOLDC = S.gold end)   -- colour theme
local GREYC = "|cff9ba2b8"
ns.MarginUI.onTheme(function(S) GREYC = S.grey end)   -- colour theme
local SECTION_HEIGHT = 58
local atan2 = math.atan2 or math.atan
local TWO_PI = 2 * math.pi

local route, idx, loops, startedAt
local section, floater, mini, worldLayer, tomtomUid
local arrowLive = { section = false, floater = false }   -- which arrows point somewhere (they turn every frame)
local sizes = {}                   -- map id -> { width, height } in yards
local world = { under = {}, over = {}, tips = {} }   -- the world map's pieces, reused
local origin = 1                   -- the stop this run started at: passing it again is a lap
local away                         -- started from another zone: it begins once you get there
local lap = { t = 0, n = 0 }       -- this lap: when it began, nodes gathered
local drawWorld                    -- defined with the world map pieces below

local function say(msg)
  DEFAULT_CHAT_FRAME:AddMessage(GOLDC .. "Margin Tools|r: " .. msg)
end

local function db()
  return MarginScannerDB and MarginScannerDB.gold
end

local function vec(x, y)
  if CreateVector2D then return CreateVector2D(x, y) end
  return { x = x, y = y }
end

-- Zone size in yards, from the map's corners (cached).
local function mapSize(map)
  if sizes[map] ~= nil then return sizes[map] end
  local size = false
  if C_Map and C_Map.GetWorldPosFromMapPos then
    local _, a = C_Map.GetWorldPosFromMapPos(map, vec(0, 0))
    local _, b = C_Map.GetWorldPosFromMapPos(map, vec(1, 1))
    -- the world's x runs north-south and its y east-west, so a map's width (east-west) is the y difference
    -- (12/11/2026: they were the wrong way round, so distances and the arrow were off in any zone that isn't square)
    if a and b then size = { math.abs(a.y - b.y), math.abs(a.x - b.x) } end
  end
  if size then sizes[map] = size end   -- (a failed lookup isn't kept: it's tried again next time)
  return size
end

MR.mapSize = mapSize   -- for tests

local function playerPos()
  local map = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
  local pos = map and C_Map.GetPlayerMapPosition and C_Map.GetPlayerMapPosition(map, "player")
  if not pos then return map end
  local x, y = pos.x, pos.y
  if not x and pos.GetXY then x, y = pos:GetXY() end
  return map, x, y
end

local function count() return math.floor(#route.pts / 2) end
local function point(i) return route.pts[i * 2 - 1], route.pts[i * 2] end
local function nodeName(i)
  local n = route.ni and route.ni[i]
  return n and ns.MarginRouteNodes and ns.MarginRouteNodes[n] or nil
end

-- Which gathering professions the character has ("Herbalism", "Mining").
local function professions()
  local have = {}
  if GetNumSkillLines and GetSkillLineInfo then
    for i = 1, GetNumSkillLines() do
      local ok, name = pcall(GetSkillLineInfo, i)
      if ok and name then have[name] = true end
    end
  end
  local own = ns.MarginLoop and ns.MarginLoop.skinName and ns.MarginLoop.skinName()
  if own and have[own] then have.Skinning = true end   -- (German, French...)
  return have
end

-- The route's estimated gold per hour at your auction house: nodes per hour x the usual value of a node.
-- (2.0) For the loop you'd run: the Short one unless you picked something else for this route.
local function loopInfo(r)   -- -> minutes, nodes an hour, mix, how much is what (only with picks of yours)
  local L = ns.MarginLoop
  local skins = ns.MarginSkins and ns.MarginSkins.is(r)
  if L and r.st then
    if next(L.picks(r)) or #L.avoided(r.map) > 0 then
      local plan = L.plan(r)
      if plan then
        local mins, nph = plan.mins, plan.nph
        if skins then mins, nph = ns.MarginSkins.paced(r, mins, nph) end
        return mins, nph, plan.mix, plan.by
      end
    end
    if skins then
      local mins, nph = ns.MarginSkins.paced(r, r.fm, r.fn)
      return mins, nph, r.mix
    end
    return r.sm or r.fm or r.mins, r.sn or r.fn or r.nph, r.mix   -- (as it comes: no need to unpack every route)
  end
  return r.mins, r.nph, r.mix
end
MR.info = loopInfo

local function estimate(r)
  local _, nph, mix, by = loopInfo(r)
  if ns.MarginSkins and ns.MarginSkins.is(r) then return ns.MarginSkins.estimate(r, nph, by) end
  if not (mix and ns.MarginGold and ns.MarginGold.valueOf) then return nil end
  local per = 0
  for _, m in ipairs(mix) do per = per + ns.MarginGold.valueOf(m[1]) * m[2] end
  return per * (nph or 0)
end
MR.estimate = estimate

local function coins(c)
  c = math.floor((c or 0) + 0.5)
  local g, s = math.floor(c / 10000), math.floor(c % 10000 / 100)
  if g > 0 then return g .. "g" .. (g < 100 and s > 0 and (" " .. s .. "s") or "") end
  return s .. "s"
end

-- The way you really rode from one stop to the next, when it wasn't the straight line (either way round), or nil.
local function wayBetween(a, b)
  local d = db()
  if not (d and d.ways and next(d.ways)) then return nil end
  local ax, ay = point(a)
  local bx, by = point(b)
  local there = d.ways[string.format("%s,%.1f,%.1f,%.1f,%.1f", route.id, ax, ay, bx, by)]
  local back = not there and d.ways[string.format("%s,%.1f,%.1f,%.1f,%.1f", route.id, bx, by, ax, ay)]
  local nums = {}
  for v in (tostring(there or back or ""):match(";(.*)$") or ""):gmatch("[^,]+") do nums[#nums + 1] = tonumber(v) end
  local out = {}
  for i = 1, #nums - 1, 2 do
    local k = back and #nums - i or i
    out[#out + 1] = { nums[k], nums[k + 1] }
  end
  return out[1] and out or nil
end
MR.wayBetween = function(...) return wayBetween(...) end   -- for tests

local function yardsApart(ax, ay, bx, by)   -- between two places on the route's map (map %)
  local size = mapSize(route.map)
  if not size then return nil end
  local e, s = (bx - ax) / 100 * size[1], (by - ay) / 100 * size[2]
  return math.sqrt(e * e + s * s)
end

-- What the arrow aims at: the next stop, or the next bend of the way you rode there before.
local way                          -- { to = stop, at = bend, the bends }
local function aim(px, py)
  local n = count()
  local tx, ty = point(idx)
  if not way or way.to ~= idx then
    way = wayBetween((idx - 2) % n + 1, idx) or {}
    way.to, way.at = idx, 1
  end
  while way[way.at] do
    local b = way[way.at]
    local after = way[way.at + 1] or { tx, ty }
    local here = yardsApart(px, py, b[1], b[2])
    -- there, or already nearer to what comes after it than it is: on to the next
    if not here or (here > 30 and yardsApart(px, py, after[1], after[2]) > yardsApart(b[1], b[2], after[1], after[2])) then break end
    way.at = way.at + 1
  end
  local b = way[way.at]
  return b and b[1] or tx, b and b[2] or ty
end

-- Where the next stop is: yards away, angle to turn (radians, + = left), or nil off the map.
local lastBearing = nil   -- toward it, from the last full update (the arrow turns every frame from it)
local function guidance()
  lastBearing = nil
  local map, px, py = playerPos()
  if not px or map ~= route.map then return nil end
  local size = mapSize(route.map)
  if not size then return nil end
  local sx, sy = point(idx)
  local dist = yardsApart(px * 100, py * 100, sx, sy)
  local tx, ty = aim(px * 100, py * 100)
  local east = (tx / 100 - px) * size[1]
  local north = -(ty / 100 - py) * size[2]
  local bearing = atan2(east, north)                                -- clockwise from north
  lastBearing = bearing
  local facing = GetPlayerFacing and GetPlayerFacing()
  local rel
  if facing then                                                      -- WoW facing runs counter-clockwise from north
    rel = ((-bearing) - facing + math.pi) % TWO_PI - math.pi
  end
  return dist, rel
end

-- Yards from you to route point i (nil when you're not in the route's zone).
local function yardsTo(i)
  local map, px, py = playerPos()
  local size = mapSize(route.map)
  if not (px and size and map == route.map) then return nil end
  local x, y = point(i)
  local e, s = (x / 100 - px) * size[1], (y / 100 - py) * size[2]
  return math.sqrt(e * e + s * s)
end

-- ---------------------------------------------------------------- leg timing (1.7.5)
-- Routes are ordered by straight-line distance, which can't see ridges or cliffs. While you follow a route, Margin
-- measures how far you really travel between two areas next to each other on the loop. A leg you had to go a long
-- way round for counts as slow; uploads carry the counts (gold.legs), and the hourly update reorders a route around
-- legs that several runs found slow. Stored per leg as "slow,ok" under "route,ax,ay,bx,by" (map %, one decimal).
local LEG_MIN_YARDS = 40           -- shorter legs say nothing (you wander that much grabbing herbs)
local LEG_SLOW, LEG_OK = 2.0, 1.5  -- travelled / straight: 2x or more is a detour; 1.5x or less is a clear path
local LEG_MAX_SECONDS = 600        -- longer than this: you stopped for something else
local LEG_STEP_MAX = 60            -- one tick moving further than this: a teleport or flight path, not travel
local LEG_KEEP = 300               -- legs kept in your saved file
-- Where it wasn't the straight line, the way you rode is kept too, and followed next time.
local WAY_FROM, WAY_MOST = 1.3, 4   -- travelled / straight: less is as good as straight, more is wandering about
local WAY_STEP, WAY_TOLERANCE = 15, 18   -- yards between the points noted, and how far a bend must stick out
local WAY_BENDS, WAYS_KEEP = 10, 200
local leg                          -- the leg in progress: { from, to, t, travelled, x, y, spoiled }
local function legKey(a, b)
  local ax, ay = point(a)
  local bx, by = point(b)
  return string.format("%s,%.1f,%.1f,%.1f,%.1f", route.id, ax, ay, bx, by)
end
local function legYards(a, b)
  local size = mapSize(route.map)
  if not size then return nil end
  local ax, ay = point(a)
  local bx, by = point(b)
  local e, s = (bx - ax) / 100 * size[1], (by - ay) / 100 * size[2]
  return math.sqrt(e * e + s * s)
end
local function legStart(from, to)
  if route.prof == "Skinning" then leg = nil return end   -- (between fights the way there says nothing about the ground)
  -- (the arrow moves on before you stand on a stop: the yards you were still short of it aren't a detour)
  leg = { from = from, to = to, t = GetTime and GetTime() or 0, travelled = 0, lead = yardsTo(from) or 0 }
end
local function legTrack(map, px, py)
  if not leg then return end
  if map ~= route.map or not px then leg.spoiled = true return end
  if (UnitOnTaxi and UnitOnTaxi("player")) or (UnitIsDeadOrGhost and UnitIsDeadOrGhost("player")) then leg.spoiled = true end
  local size = mapSize(route.map)
  if not size then return end
  if leg.x then
    local e, s = (px - leg.x) * size[1], (py - leg.y) * size[2]
    local step = math.sqrt(e * e + s * s)
    if step > LEG_STEP_MAX then leg.spoiled = true else leg.travelled = leg.travelled + step end
  end
  leg.x, leg.y = px, py
  leg.path = leg.path or {}
  if not leg.kept or leg.travelled - leg.kept >= WAY_STEP then
    leg.kept = leg.travelled
    if #leg.path < 200 then leg.path[#leg.path + 1] = { px * 100, py * 100 } end
  end
end
-- The bends that matter in a ridden path: points more than WAY_TOLERANCE yards off the line without them.
local function bends(path, first, last, out)
  local a, b = path[first], path[last]
  local size = mapSize(route.map)
  local ax, ay, bx, by = a[1] * size[1] / 100, a[2] * size[2] / 100, b[1] * size[1] / 100, b[2] * size[2] / 100
  local dx, dy = bx - ax, by - ay
  local len = dx * dx + dy * dy
  local far, at = WAY_TOLERANCE, nil
  for i = first + 1, last - 1 do
    local x, y = path[i][1] * size[1] / 100 - ax, path[i][2] * size[2] / 100 - ay
    local t = len > 0 and math.max(0, math.min(1, (x * dx + y * dy) / len)) or 0
    local d = math.sqrt((x - dx * t) ^ 2 + (y - dy * t) ^ 2)
    if d > far then far, at = d, i end
  end
  if at then
    bends(path, first, at, out)
    out[#out + 1] = path[at]
    bends(path, at, last, out)
  end
  return out
end
local function keepWay(l, straight)
  local d, ratio = db(), l.travelled / straight
  local key = legKey(l.from, l.to)
  local ax, ay = point(l.from)
  local bx, by = point(l.to)
  local back = string.format("%s,%.1f,%.1f,%.1f,%.1f", route.id, bx, by, ax, ay)
  if ratio < WAY_FROM then   -- the straight line works after all: forget the way round
    if d.ways then d.ways[key], d.ways[back] = nil, nil end
    return
  end
  if ratio > WAY_MOST or not l.path or #l.path < 3 then return end
  d.ways = d.ways or {}
  local old = d.ways[key] or d.ways[back]
  local before = old and tonumber(old:match("^(%d+)"))
  if before and l.travelled > before * 0.95 then return end   -- (kept: the shortest you've ridden)
  local list = bends(l.path, 1, #l.path, {})
  if #list == 0 or #list > WAY_BENDS then return end
  if not old then
    local n = 0
    for _ in pairs(d.ways) do n = n + 1 end
    if n >= WAYS_KEEP then d.ways[next(d.ways)] = nil end   -- (full: one makes room)
  end
  local t = {}
  for _, q in ipairs(list) do t[#t + 1] = string.format("%.1f,%.1f", q[1], q[2]) end
  d.ways[back] = nil
  d.ways[key] = string.format("%d;%s", math.floor(l.travelled + 0.5), table.concat(t, ","))
end
-- The leg ends at the area it was heading for: note it as slow or ok.
local function legFinish(reached)
  local l = leg
  leg = nil
  local d = db()
  if not (l and d and not l.spoiled and l.to == reached) then return end
  local straight = legYards(l.from, l.to)
  local secs = (GetTime and GetTime() or 0) - l.t
  if not straight or straight < LEG_MIN_YARDS or secs > LEG_MAX_SECONDS then return end
  l.travelled = math.max(straight, l.travelled + (yardsTo(reached) or 0) - l.lead)   -- (and reached before you stand on it)
  keepWay(l, straight)
  local ratio = l.travelled / straight
  local slow = ratio >= LEG_SLOW
  if not slow and ratio > LEG_OK then return end   -- in between: says nothing either way
  d.legs = d.legs or {}
  local key = legKey(l.from, l.to)
  local a, b = tostring(d.legs[key] or "0,0"):match("^(%d+),(%d+)$")
  a, b = tonumber(a) or 0, tonumber(b) or 0
  if slow then a = a + 1 else b = b + 1 end
  if not d.legs[key] then
    local n = 0
    for _ in pairs(d.legs) do n = n + 1 end
    if n >= LEG_KEEP then return end
  end
  d.legs[key] = math.min(a, 99) .. "," .. math.min(b, 99)
end
MR.legTrack = function(...) return legTrack(...) end   -- for tests
MR.leg = function() return leg end

-- Grabbing herbs you see on the minimap pulls you off the route. If a point a little further along is now clearly
-- closer than the one the arrow shows, jump ahead to it instead of sending you back.
local LOOK_AHEAD = 8
local recent = {}   -- areas just reached (the last 3): you're still standing in them, so they don't count again
local function noteReached(i)
  table.insert(recent, 1, i)
  recent[4] = nil
end
local function wasRecent(i)
  for _, r in ipairs(recent) do if r == i then return true end end
  return false
end
-- On to another stop. Passing the place this run began ends the lap; true when that changed the loop (empty stops
-- left out).
local lapDone
local function moveTo(new)
  local n = count()
  local toStart, step = (origin - idx) % n, (new - idx) % n
  idx = new
  if toStart > 0 and toStart <= step then return lapDone() end
end
-- You came by a stop: note it as empty unless you gathered there (MR.gathered) or did so too recently for it to be back.
local found = {}                   -- stop -> when you last gathered there, or it was last counted (this session)
local fresh                        -- just started or re-picked: the stop you happen to stand on doesn't count
local BACK_SECONDS = { Herbalism = 600, Mining = 1200 }
local EMPTY_KEEP = 400
local function cameBy(i)
  local d = db()
  if fresh or not (d and ns.MarginLoop and route.st) or route.prof == "Skinning" then fresh = nil return end   -- (beasts someone else just killed come back)
  local x, y = point(i)
  local key = ns.MarginLoop.emptyKey(route, x, y)
  -- with a Focus, or mostly nodes above your skill there, gathering nothing says nothing about the stop
  if next(ns.MarginLoop.picks(route).focus or {}) then return end
  local skill = ns.MarginLoop.skill(route.prof)
  if not skill then return end   -- (a character that can't gather it learns nothing for the ones that can)
  for _, q in ipairs(ns.MarginLoop.stops(route) or {}) do
    if q[1] == x and q[2] == y then
      local can = 0
      for node, up in pairs(q[3]) do
        local info = ns.MarginRouteItems and ns.MarginRouteItems[node]
        if not (info and (info[3] or 0) > skill) then can = can + up end
      end
      if can < q[4] * 0.6 then return end
    end
  end
  local now = GetTime and GetTime() or 0
  if found[key] and now - found[key] < (BACK_SECONDS[route.prof] or 600) then return end
  found[key] = now
  d.empty = d.empty or {}
  if not d.empty[key] then
    local n, least = 0, nil
    for k, v in pairs(d.empty) do n = n + 1 if not least or v < d.empty[least] then least = k end end
    if n >= EMPTY_KEEP then d.empty[least] = nil end   -- (full: the one that says least makes room)
  end
  d.empty[key] = math.min((d.empty[key] or 0) + 1, 99)
end
local function catchUp()
  local here = yardsTo(idx)
  if not here or here <= ARRIVE_YARDS then return end
  local n = count()
  -- Standing in another area of the route ahead of the arrow (gathering away from it): that area counts as reached,
  -- and the arrow moves on from there. Only ahead, up to half the loop: walking back through an area you already
  -- did this loop never sends you back or counts a loop (8 Dec triple check).
  local inside, insideD = nil, ARRIVE_YARDS
  for k = 1, math.floor(n / 2) do
    local i = (idx - 1 + k) % n + 1
    if not wasRecent(i) then
      local d = yardsTo(i)
      if d and d <= insideD then inside, insideD = i, d end
    end
  end
  if inside then   -- reached: point at the area after it (once per update, no chain reaction)
    noteReached(inside)
    cameBy(inside)
    if not moveTo(inside % n + 1) then legStart(inside, idx) end
    closest = nil
    if MR.retarget then MR.retarget() end
    drawWorld()
    return
  end
  local best, bestD = nil, here - 40
  for k = 1, math.min(LOOK_AHEAD, n - 1) do
    local i = (idx - 1 + k) % n + 1
    local d = yardsTo(i)
    if d and d < bestD and not wasRecent(i) then best, bestD = i, d end   -- (never back to one you just left)
  end
  if best then
    moveTo(best)
    leg = nil   -- skipped ahead: this leg isn't the one between two neighbours any more
    closest = nil
    drawWorld()
  end
end

-- ---------------------------------------------------------------- shared pieces
local function fontString(parent, template, size, color)
  local fs = parent:CreateFontString(nil, "OVERLAY", template or "GameFontHighlightSmall")
  if size then
    local font, _, flags = fs:GetFont()
    fs:SetFont(font, size, flags)
  end
  if color then fs:SetTextColor(color[1], color[2], color[3]) end
  fs:SetJustifyH("LEFT")
  return fs
end

local function arrowTexture(parent, size)
  local t = parent:CreateTexture(nil, "ARTWORK")
  t:SetTexture(MEDIA .. "Arrow")
  t:SetSize(size, size)
  return t
end

-- Your next stop on a map: a bright ring round a dot, dark between, so it reads over any ground. (The Dot picture has
-- a dark rim of its own.)
local function nextMark(parent)
  local parts = {}
  for i, look in ipairs({ { 1, GOLD_HI }, { 0.5, { ns.MarginUI.rgb("navy") } }, { 0.3, GOLD_HI } }) do
    local t = parent:CreateTexture(nil, "OVERLAY", nil, i)
    t:SetTexture(MEDIA .. "Dot")
    t:SetVertexColor(look[2][1], look[2][2], look[2][3], 1)
    t.part = look[1]
    parts[i] = t
  end
  local mark = {}
  function mark.show(to, corner, x, y, size)
    for _, t in ipairs(parts) do
      t:SetSize(size * t.part, size * t.part)
      t:ClearAllPoints()
      t:SetPoint("CENTER", to, corner, x, y)
      t:Show()
    end
  end
  function mark.hide() for _, t in ipairs(parts) do t:Hide() end end
  return mark
end

-- ---------------------------------------------------------------- Options: everything that isn't the next stop
local menu
local MENU_W, MENU_ROW = 214, 22
-- What's in it now: { label, note, what it does }.
function MR.menuItems()
  local LP, r = ns.MarginLoop, route
  if not r then return {} end
  local list = { { "Skip this stop", "", function() MR.advance(true) end } }
  if LP and LP.stops(r) then
    local picks = LP.picks(r)
    local names = {}
    for name in pairs(picks.focus or {}) do names[#names + 1] = name end
    table.sort(names)
    list[#list + 1] = { "Reverse", "", function() LP.turn(r) MR.changed() end }
    local map, px, py = playerPos()
    if px and map == r.map then
      list[#list + 1] = { "Avoid where I am", "", function()
        LP.avoid(r.map, px * 100, py * 100)
        MR.changed(r.map)
      end }
    end
    list[#list + 1] = { "Focus", #names == 0 and "all" or #names == 1 and names[1] or #names .. " picked",
      function() if ns.MarginHub then ns.MarginHub.open("route", r.id) end end }
    local mins = picks.full and r.sm or r.fm
    if r.prof ~= "Skinning" then list[#list + 1] = { picks.full and "Short loop" or "Full loop", mins and next(picks.focus or {}) == nil and math.floor(mins + 0.5) .. " min" or "",
      function() LP.pick(r, "full", not picks.full) MR.changed() end } end
    local _, gone = LP.empties(r)
    if gone > 0 then
      list[#list + 1] = { "Bring back empty stops", tostring(gone), function() LP.forgetEmpties(r) MR.changed() end }
    end
  end
  if MR.hasOther() then list[#list + 1] = { "Other route", MR.fullWord(MR.nextRoute()), function() MR.other() end } end
  list[#list + 1] = { "Stop route", "", function() MR.stop() end, true }   -- (true: under a line)
  return list
end
local function buildMenu()
  local UI = ns.MarginUI
  local f = CreateFrame("Frame", "MarginToolsRouteMenu", UIParent)
  f:SetFrameStrata("FULLSCREEN_DIALOG")
  f:SetClampedToScreen(true)
  f:EnableMouse(true)
  local edge = f:CreateTexture(nil, "BACKGROUND")
  edge:SetAllPoints()
  edge:SetColorTexture(UI.rgb("line", 1))
  local bg = f:CreateTexture(nil, "BORDER")
  bg:SetPoint("TOPLEFT", 1, -1)
  bg:SetPoint("BOTTOMRIGHT", -1, 1)
  bg:SetColorTexture(UI.rgb("navy", 1))
  if UI.roundTexture and UI.roundTexture(edge, 6, UI.rgb("line", 1)) then UI.roundTexture(bg, 6, UI.rgb("navy", 1)) end
  f.rule = f:CreateTexture(nil, "ARTWORK")
  f.rule:SetColorTexture(UI.rgb("line", 1))
  f.rule:SetHeight(1)
  f.items = {}
  if UI.escapable then UI.escapable(f) end
  pcall(f.RegisterEvent, f, "GLOBAL_MOUSE_DOWN")   -- a click anywhere else closes it
  f:SetScript("OnEvent", function(self)
    if self:IsShown() and not (self.IsMouseOver and self:IsMouseOver())
      and not (section and section.options.IsMouseOver and section.options:IsMouseOver()) then self:Hide() end
  end)
  f:Hide()
  return f
end
local function menuRow(f, i)
  local b = f.items[i]
  if b then return b end
  b = CreateFrame("Button", nil, f)
  b:SetHeight(MENU_ROW)
  b.hot = b:CreateTexture(nil, "ARTWORK")
  b.hot:SetAllPoints()
  b.hot:SetColorTexture(ns.MarginUI.rgb("btnOn", 1))
  b.hot:Hide()
  b.note = fontString(b, "GameFontHighlightSmall")
  ns.MarginUI.menuFont(b.note, 10)
  b.note:SetTextColor(ns.MarginUI.rgb("grey"))
  b.note:SetPoint("RIGHT", -8, 0)
  b.text = fontString(b, "GameFontHighlightSmall")
  ns.MarginUI.menuFont(b.text, 12)
  b.text:SetPoint("LEFT", 9, 0)
  b:SetScript("OnEnter", function() b.hot:Show() end)
  b:SetScript("OnLeave", function() b.hot:Hide() end)
  b:SetScript("OnClick", function()
    f:Hide()
    ns.MarginUI.click()
    b.go()
  end)
  f.items[i] = b
  return b
end
function MR.menu(anchor)
  menu = menu or buildMenu()
  if menu:IsShown() then menu:Hide() return menu end
  local list = MR.menuItems()
  if #list == 0 then return menu end
  local y = -5
  for i, m in ipairs(list) do
    local b = menuRow(menu, i)
    if m[4] then
      menu.rule:ClearAllPoints()
      menu.rule:SetPoint("TOPLEFT", 9, y - 4)
      menu.rule:SetPoint("TOPRIGHT", -9, y - 4)
      y = y - 9
    end
    b:ClearAllPoints()
    b:SetPoint("TOPLEFT", 5, y)
    b:SetPoint("TOPRIGHT", -5, y)
    y = y - MENU_ROW
    b.text:SetText(m[1])
    b.note:SetText(m[2])
    b.go = m[3]
    b:Show()
  end
  for i = #list + 1, #menu.items do menu.items[i]:Hide() end
  menu:SetSize(MENU_W, 5 - y)
  menu:SetScale(ns.MarginGold and ns.MarginGold.scale and ns.MarginGold.scale() or 1)
  menu:ClearAllPoints()
  if anchor then menu:SetPoint("TOPRIGHT", anchor, "BOTTOMRIGHT", 0, -4) else menu:SetPoint("CENTER") end
  menu:Show()
  if menu.Raise then menu:Raise() end
  return menu
end

-- ---------------------------------------------------------------- C: the route's part of the gold window
local BAR_W = 213                  -- the window is 270 wide: 48 in, 9 from its right edge
local function buildSection(win)
  local s = CreateFrame("Frame", nil, win)
  s:SetPoint("TOPLEFT", 0, -66)
  s:SetPoint("RIGHT")
  s:SetHeight(SECTION_HEIGHT)
  s.line = s:CreateTexture(nil, "ARTWORK")
  s.line:SetColorTexture(ns.MarginUI.rgb("line", 0.9))   -- 1.9: a hairline
  s.line:SetPoint("TOPLEFT", 8, 0)
  s.line:SetPoint("TOPRIGHT", -8, 0)
  s.line:SetHeight(1)
  s.arrow = arrowTexture(s, 28)
  s.arrow:SetPoint("CENTER", s, "TOPLEFT", 25, -29)
  s.dist = fontString(s, "GameFontHighlight", 13)
  s.dist:SetPoint("TOPRIGHT", -9, -9)
  s.dist:SetJustifyH("RIGHT")
  s.next = fontString(s, "GameFontHighlight", 13)
  s.next:SetPoint("TOPLEFT", 48, -9)
  s.next:SetPoint("TOPRIGHT", s.dist, "TOPLEFT", -8, 0)
  s.next:SetWordWrap(false)
  s.barBg = s:CreateTexture(nil, "BORDER")
  s.barBg:SetColorTexture(ns.MarginUI.rgb("bar", 1))
  s.barBg:SetPoint("TOPLEFT", 48, -28)
  s.barBg:SetSize(BAR_W, 4)
  s.bar = s:CreateTexture(nil, "ARTWORK")
  s.bar:SetColorTexture(ns.MarginUI.rgb("goldFill", 1))
  s.bar:SetPoint("TOPLEFT", s.barBg, "TOPLEFT")
  s.bar:SetHeight(4)
  s.lap = fontString(s, "GameFontHighlightSmall", nil, GREY)
  s.lap:SetPoint("TOPLEFT", 48, -38)
  s.options = CreateFrame("Button", nil, s)
  s.options:SetHeight(18)
  s.options:SetPoint("TOPRIGHT", -9, -36)
  s.options.text = fontString(s.options, "GameFontHighlightSmall")
  ns.MarginUI.buttonFont(s.options.text, 10)
  s.options.text:SetTextColor(ns.MarginUI.rgb("goldHi"))
  s.options.text:SetPoint("RIGHT", -11, 0)
  s.options.text:SetText("Options")
  ns.MarginUI.fit(s.options, s.options.text, 11, 10)
  local down = arrowTexture(s.options, 9)   -- it opens a menu
  down:SetPoint("RIGHT", 0, 0)
  down:SetRotation(math.pi)
  s.options:SetScript("OnEnter", function(self) self.text:SetTextColor(1, 1, 1) end)
  s.options:SetScript("OnLeave", function(self) self.text:SetTextColor(ns.MarginUI.rgb("goldHi")) end)
  s.options:SetScript("OnClick", function(self) ns.MarginUI.click() MR.menu(self) end)
  ns.MarginUI.press(s.options, s.options.text)
  ns.MarginUI.pad(s.options, 4)
  s:Hide()
  return s
end

function MR.sectionHeight()
  if route and section and section:IsShown() then
    -- Sits under the gold window's top part, which grows by a line when prices are old.
    section:ClearAllPoints()
    section:SetPoint("TOPLEFT", 0, -((ns.MarginGold and ns.MarginGold.headerHeight and ns.MarginGold.headerHeight()) or 66))
    section:SetPoint("RIGHT")
    return SECTION_HEIGHT
  end
  return 0
end

-- ---------------------------------------------------------------- A: the floating arrow
local function buildFloater()
  local f = CreateFrame("Frame", "MarginToolsArrow", UIParent)
  f:SetSize(170, 104)
  f:SetFrameStrata("MEDIUM")
  f:SetClampedToScreen(true)
  f:EnableMouse(true)
  f:SetMovable(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", f.StartMoving)
  f:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local p, _, rel, x, y = self:GetPoint()
    if db() then db().arrowPoint = { p, rel, x, y } end
  end)
  local p = db() and db().arrowPoint
  if p then f:SetPoint(p[1], UIParent, p[2], p[3], p[4]) else f:SetPoint("TOP", UIParent, "TOP", 0, -150) end
  f.glow = f:CreateTexture(nil, "BACKGROUND")
  f.glow:SetTexture(MEDIA .. "Dot")
  f.glow:SetVertexColor(ns.MarginUI.rgb("navy", 0.45))
  f.glow:SetSize(74, 74)
  f.glow:SetPoint("TOP", 0, 2)
  f.arrow = arrowTexture(f, 60)
  f.arrow:SetPoint("CENTER", f.glow, "CENTER")
  f.dist = fontString(f, "GameFontHighlight", 16)
  f.dist:SetPoint("TOP", f.glow, "BOTTOM", 0, 0)
  f.dist:SetJustifyH("CENTER")
  f.dist:SetShadowOffset(1, -1)
  f.title = fontString(f, "GameFontHighlight", 12)
  f.title:SetPoint("TOP", f.dist, "BOTTOM", 0, -3)
  f.title:SetJustifyH("CENTER")
  f.title:SetShadowOffset(1, -1)
  f:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine("Right-click to skip this stop", 1, 1, 1)
    GameTooltip:AddLine("Drag to move the arrow", ns.MarginUI.rgb("grey"))
    GameTooltip:Show()
  end)
  f:SetScript("OnLeave", function() GameTooltip:Hide() end)
  f:SetScript("OnMouseUp", function(_, button)
    if button == "RightButton" then MR.advance(true) end
  end)
  f:SetScale(ns.MarginGold and ns.MarginGold.scale and ns.MarginGold.scale() or 1)
  f:Hide()
  return f
end

-- ---------------------------------------------------------------- B: the route on the minimap
-- Minimap sizes in yards across, by zoom level (indoor and outdoor), as the game draws them.
local MINI_INDOOR = { [0] = 300, 240, 180, 120, 80, 50 }
local MINI_OUTDOOR = { [0] = 466 + 2 / 3, 400, 333 + 1 / 3, 266 + 2 / 3, 200, 133 + 1 / 3 }
local MINI_AHEAD, MINI_LINES = 4, 16   -- stops drawn ahead of you, and lines at most (a way with bends takes several)

local function minimapRadius()
  local zoom = Minimap:GetZoom()
  local indoors = GetCVar and tonumber(GetCVar("minimapZoom")) ~= zoom and tonumber(GetCVar("minimapInsideZoom")) == zoom
  local across = (indoors and MINI_INDOOR or MINI_OUTDOOR)[zoom] or 466
  return across / 2
end

local function buildMini()
  if not Minimap then return nil end
  local m = CreateFrame("Frame", nil, Minimap)
  m:SetAllPoints()
  m:SetFrameLevel(Minimap:GetFrameLevel() + 5)
  m.lines = {}
  if m.CreateLine then
    for i = 1, MINI_LINES do
      local l = m:CreateLine(nil, "ARTWORK")
      l:SetThickness(1.5)
      l:Hide()
      m.lines[i] = l
    end
  end
  m.next = nextMark(m)
  m.dot = m:CreateTexture(nil, "OVERLAY")   -- the next stop when it's off the minimap: at its edge, the right way
  m.dot:SetTexture(MEDIA .. "Dot")
  m.dot:SetSize(8, 8)
  return m
end

-- The part of the line a -> b that lies inside a circle of radius r around the minimap's centre (nil if none),
-- so a route line still shows when its far end is off the minimap.
local function clip(ax, ay, bx, by, r)
  local dx, dy = bx - ax, by - ay
  local A = dx * dx + dy * dy
  if A == 0 then return nil end
  local B = 2 * (ax * dx + ay * dy)
  local C = ax * ax + ay * ay - r * r
  local disc = B * B - 4 * A * C
  if disc <= 0 then return nil end
  local sq = math.sqrt(disc)
  local t1, t2 = math.max(0, (-B - sq) / (2 * A)), math.min(1, (-B + sq) / (2 * A))
  if t1 >= t2 then return nil end
  return ax + dx * t1, ay + dy * t1, ax + dx * t2, ay + dy * t2
end

local function updateMini(px, py)
  if not mini then return end
  local size = mapSize(route.map)
  local map = playerPos()
  if not (size and px and map == route.map) then mini:Hide() return end
  mini:Show()
  local radius = minimapRadius()
  local half = Minimap:GetWidth() / 2
  local scale = half / radius
  local rotate = GetCVar and GetCVar("rotateMinimap") == "1"
  local facing = rotate and GetPlayerFacing and GetPlayerFacing() or 0
  local cosF, sinF = math.cos(facing), math.sin(facing)
  local function place(x, y)   -- map % -> pixels from the minimap's middle
    local east, south = (x / 100 - px) * size[1], (y / 100 - py) * size[2]
    if rotate then east, south = east * cosF - south * sinF, east * sinF + south * cosF end
    return east * scale, -south * scale
  end
  -- from you, along the way ahead: the next stop, then the few after it
  local n, used = count(), 0
  local fx, fy = 0, 0
  local function to(x, y, alpha)
    local tx, ty = place(x, y)
    local l = mini.lines[used + 1]
    local x1, y1, x2, y2 = clip(fx, fy, tx, ty, half - 4)
    if l and x1 then
      used = used + 1
      l:SetColorTexture(GOLD_HI[1], GOLD_HI[2], GOLD_HI[3], alpha)
      l:SetStartPoint("CENTER", Minimap, x1, y1)
      l:SetEndPoint("CENTER", Minimap, x2, y2)
      l:Show()
    end
    fx, fy = tx, ty
  end
  for k = 0, math.min(MINI_AHEAD, n - 1) - 1 do
    local i = (idx - 1 + k) % n + 1
    local bent = k == 0 and way and way.to == idx and way or k > 0 and wayBetween((i - 2) % n + 1, i) or nil
    for b = k == 0 and bent and bent.at or 1, bent and #bent or 0 do to(bent[b][1], bent[b][2], 0.8) end
    local x, y = point(i)
    to(x, y, 0.8)
  end
  for i = used + 1, #mini.lines do mini.lines[i]:Hide() end
  local sx, sy = place(point(idx))
  local far = math.sqrt(sx * sx + sy * sy)
  local on = far <= half - 8
  mini.dot:SetShown(not on)
  if on then mini.next.show(Minimap, "CENTER", sx, sy, 16) return end
  mini.next.hide()
  local k = (half - 6) / far
  mini.dot:SetVertexColor(GOLD_HI[1], GOLD_HI[2], GOLD_HI[3], 1)
  mini.dot:ClearAllPoints()
  mini.dot:SetPoint("CENTER", Minimap, "CENTER", sx * k, sy * k)
end

-- ---------------------------------------------------------------- B: the route on the world map
-- OpenMap (seamless world map addon) support, from its documented API (OpenMapAPI, docs/api.md): while its stitched
-- map shows, the canvas no longer matches the route's zone, so each point is placed with OM.CanvasFromWorldPos
-- and drawn above OpenMap's art (OM.ArtTopLevel).
local function openMap()
  local OM = OpenMapAPI
  if not (OM and OM.major == 1 and OM.CanvasFromWorldPos) then return nil end
  -- stitched (several zones on one map): place points by world position. Older OpenMap builds have no IsStitched:
  -- then go by what the map shows: anything but the route's own zone counts as stitched.
  if OM.IsStitched then
    local ok, st = pcall(OM.IsStitched)
    if ok and st then return OM end
    if ok then return nil end
  end
  if WorldMapFrame and WorldMapFrame.GetMapID and route and WorldMapFrame:GetMapID() ~= route.map then return OM end
end

local swapAxes                     -- does GetWorldPosFromMapPos give x and y the other way round from UnitPosition?
local function worldOrder()
  if swapAxes ~= nil then return swapAxes end
  if not UnitPosition then return false end
  local a, b = UnitPosition("player")
  local map, px, py = playerPos()
  if not (a and px and C_Map and C_Map.GetWorldPosFromMapPos) then return false end
  local _, w = C_Map.GetWorldPosFromMapPos(map, vec(px, py))
  if not w then return false end
  swapAxes = math.abs(w.x - a) + math.abs(w.y - b) > math.abs(w.y - a) + math.abs(w.x - b)
  return swapAxes
end

-- Where a place on the route's map (map %) goes on the canvas: x, y in 0..1 from the canvas's top left (nil if unknown).
local function canvasSpot(x, y, OM)
  if not OM then return x / 100, y / 100 end
  local cont, w = C_Map.GetWorldPosFromMapPos(route.map, vec(x / 100, y / 100))
  if not (cont and w) then return nil end
  if worldOrder() then return OM.CanvasFromWorldPos(cont, w.y, w.x) end
  return OM.CanvasFromWorldPos(cont, w.x, w.y)
end

function drawWorld()
  if not (worldLayer and WorldMapFrame and WorldMapFrame.GetMapID) then return end
  local OM = openMap()
  local show = route and WorldMapFrame:IsShown() and (OM or WorldMapFrame:GetMapID() == route.map)
  worldLayer:SetShown(show and true or false)
  if not show then return end
  if OM and OM.ArtTopLevel then
    local top = OM.ArtTopLevel()
    if top and worldLayer:GetFrameLevel() <= top then worldLayer:SetFrameLevel(top + 1) end
  elseif WorldMapFrame.GetCanvas then
    -- Stay above everything else on the map (zone art overlays, explored areas, other addons' layers): some maps
    -- put their art on frames higher than ours, which hid the route under the map.
    local canvas, top = WorldMapFrame:GetCanvas(), 0
    local kids = { canvas:GetChildren() }
    for _, k in ipairs(kids) do
      if k ~= worldLayer and k.GetFrameLevel then local lv = k:GetFrameLevel() if lv > top then top = lv end end
    end
    if worldLayer:GetFrameLevel() <= top then worldLayer:SetFrameLevel(math.min(top + 1, 9000)) end
  end
  local w, h = worldLayer:GetWidth(), worldLayer:GetHeight()
  -- for /margin route debug (typing it can close the map, so keep what we saw while it was open)
  MR.lastMap = { at = time and time() or 0, map = WorldMapFrame:GetMapID(), w = w, h = h, level = worldLayer:GetFrameLevel(),
    stitched = OM and true or false, alpha = worldLayer.GetEffectiveAlpha and worldLayer:GetEffectiveAlpha() or 1,
    visible = worldLayer.IsVisible and worldLayer:IsVisible() or false }
  if w == 0 then return end
  local n = count()
  local thin = OM and 1.5 or math.max(w / 620, 1.5)
  local lines, tips = 0, 0
  local function place(x, y)
    local sx, sy = canvasSpot(x, y, OM)
    if sx then return { sx * w, -sy * h } end
  end
  local function stroke(list, i, layer, a, b, thick, red, green, blue, alpha)
    local l = list[i]
    if not l then l = worldLayer:CreateLine(nil, layer) list[i] = l end
    l:SetColorTexture(red, green, blue, alpha)
    l:SetThickness(thick)
    l:SetStartPoint("TOPLEFT", worldLayer, a[1], a[2])
    l:SetEndPoint("TOPLEFT", worldLayer, b[1], b[2])
    l:Show()
  end
  -- a thin line with a dark edge, an arrowhead now and then; what you've done this lap fades
  local cur, since = (idx - origin) % n, 1e9
  local apart, longer = w * 0.09, w * 0.012
  for k = 0, n - 1 do
    local i = (origin - 1 + k) % n + 1
    local done = k < cur - 1
    local x, y = point(i)
    local from = place(x, y)
    local path = wayBetween(i, i % n + 1) or {}
    path[#path + 1] = { point(i % n + 1) }
    for _, q in ipairs(path) do
      local to = place(q[1], q[2])
      if from and to and worldLayer.CreateLine then
        lines = lines + 1
        if done then
          stroke(world.under, lines, "BORDER", from, to, thin * 2.2, 0, 0, 0, 0.2)
          stroke(world.over, lines, "ARTWORK", from, to, thin, GOLD_HI[1], GOLD_HI[2], GOLD_HI[3], 0.45)
        else
          stroke(world.under, lines, "BORDER", from, to, thin * 2.2, 0, 0, 0, 0.45)
          stroke(world.over, lines, "ARTWORK", from, to, thin, GOLD_HI[1], GOLD_HI[2], GOLD_HI[3], 0.95)
        end
        local e, up = to[1] - from[1], to[2] - from[2]
        local len = math.sqrt(e * e + up * up)
        since = since + len
        if not done and since >= apart and len >= longer then
          since, tips = 0, tips + 1
          local t = world.tips[tips]
          if not t then
            t = worldLayer:CreateTexture(nil, "OVERLAY")
            t:SetTexture(MEDIA .. "Arrow")
            world.tips[tips] = t
          end
          t:SetSize(thin * 8, thin * 8)
          t:SetRotation(-atan2(e, up))
          t:ClearAllPoints()
          t:SetPoint("CENTER", worldLayer, "TOPLEFT", (from[1] + to[1]) / 2, (from[2] + to[2]) / 2)
          t:Show()
        end
      end
      from = to
    end
  end
  for i = lines + 1, #world.over do
    world.over[i]:Hide()
    if world.under[i] then world.under[i]:Hide() end
  end
  for i = tips + 1, #world.tips do world.tips[i]:Hide() end
  -- your next stop
  world.next = world.next or nextMark(worldLayer)
  local at = place(point(idx))
  if at then world.next.show(worldLayer, "TOPLEFT", at[1], at[2], thin * 11) else world.next.hide() end
end

local function buildWorld()
  if not (WorldMapFrame and WorldMapFrame.GetCanvas) then return nil end
  local canvas = WorldMapFrame:GetCanvas()
  local layer = CreateFrame("Frame", nil, canvas)
  layer:SetAllPoints(canvas)
  layer:SetFrameLevel(canvas:GetFrameLevel() + 20)
  worldLayer = layer
  if hooksecurefunc then
    if WorldMapFrame.OnMapChanged then hooksecurefunc(WorldMapFrame, "OnMapChanged", drawWorld) end
    WorldMapFrame:HookScript("OnShow", drawWorld)
  end
  local OM = OpenMapAPI
  if OM and OM.major == 1 and OM.RegisterCallback then   -- redraw when OpenMap pans, zooms or switches maps
    local hook = {}
    function hook.redraw() drawWorld() end
    pcall(OM.RegisterCallback, hook, "OpenMap_ViewChanged", "redraw")
    pcall(OM.RegisterCallback, hook, "OpenMap_StitchedChanged", "redraw")
  end
  return layer
end

-- ---------------------------------------------------------------- TomTom (optional, off unless switched on)
local function clearTomTom()
  if tomtomUid and TomTom and TomTom.RemoveWaypoint then pcall(TomTom.RemoveWaypoint, TomTom, tomtomUid) end
  tomtomUid = nil
end

local function setTomTom()
  clearTomTom()
  if not (route and db() and db().tomtom and TomTom and TomTom.AddWaypoint) then return end
  local x, y = point(idx)
  local ok, uid = pcall(TomTom.AddWaypoint, TomTom, route.map, x / 100, y / 100, {
    title = string.format("Margin route: stop %d of %d", idx, count()),
    persistent = false, minimap = false, world = false, crazy = true, from = "Margin Tools",
  })
  if ok then tomtomUid = uid end
end

-- ---------------------------------------------------------------- update
local function showPieces()
  local win = ns.MarginGold and ns.MarginGold.window and ns.MarginGold.window()
  if win then
    section = section or buildSection(win)
    section:Show()
    if not win:IsShown() then ns.MarginGold.show() end
    ns.MarginGold.layout()
  end
  floater = floater or buildFloater()
  floater:SetShown(not (db() and db().arrow == false))
  mini = mini or buildMini()
  if not worldLayer then buildWorld() end
  drawWorld()
end

local GOLDC_HERE = ns.MarginUI.S.goldHi   -- the arrow's "Here" text
ns.MarginUI.onTheme(function(S) GOLDC_HERE = S.goldHi end)   -- colour theme
local updating = false   -- MR.update can be reached again from inside itself (advance -> update): once at a time
local function setT(fs, t) if ns.MarginUI then ns.MarginUI.setText(fs, t) else fs:SetText(t) end end
-- On a flight path or dead (a ghost running back): areas you pass over aren't gathered, so the route doesn't move on.
local function paused()
  return ((UnitOnTaxi and UnitOnTaxi("player")) or (UnitIsDeadOrGhost and UnitIsDeadOrGhost("player"))) and true or false
end
MR.paused = paused
-- How near a stop the arrow moves on: careful until /margin route range has measured your tracking.
function MR.nearYards()
  if route and route.prof == "Skinning" then return ARRIVE_YARDS end   -- (no tracking dots to go by: you go there)
  local seen = db() and tonumber(db().seeYards)
  return seen and math.max(ARRIVE_YARDS, math.min(seen - STOP_SPREAD, 110)) or NEAR_YARDS
end
function MR.lapClock(secs)
  secs = math.floor(secs or (GetTime and GetTime() or 0) - lap.t)
  return string.format("%d:%02d", math.floor(secs / 60), secs % 60)
end
function MR.countText(n)
  local ore = route and route.prof == "Mining"
  if route and route.prof == "Skinning" then return n .. (n == 1 and " skin" or " skins") end
  return n .. " " .. (ore and (n == 1 and "vein" or "veins") or (n == 1 and "herb" or "herbs"))
end
local function updateBody()
  if not route then return end
  if away then MR.arrive() end
  do local m, x, y = playerPos() legTrack(m, x, y) end
  local hold = paused()
  if hold then closest = nil else catchUp() end
  if not route then return end
  local dist, rel = guidance()
  local map, px, py = playerPos()
  local n = count()
  local node = nodeName(idx)
  local here = ns.MarginSparkle and ns.MarginSparkle.here   -- the game has picked out a route node near you
  -- close enough for tracking to show what's there: on to the next (but not away from a node you're standing by)
  if dist and dist <= MR.nearYards() and not here and not hold then MR.advance() return end
  if dist and not hold then
    closest = math.min(closest or dist, dist)
    if closest <= SEEN_YARDS and dist >= closest + PASSED_YARDS then MR.advance(false, true) return end
  end
  local rot = rel or 0
  local name = node or "Next stop"
  if section and section:IsShown() then
    local s = section
    arrowLive.section = dist ~= nil
    setT(s.next, dist and name or "Go to " .. route.zone)
    setT(s.dist, dist and math.floor(dist + 0.5) .. " yd" or "")
    s.arrow:SetRotation(dist and rot or 0)
    if dist then s.arrow:SetVertexColor(1, 1, 1, 1) else s.arrow:SetVertexColor(0.6, 0.6, 0.6, 0.6) end
    s.bar:SetWidth(math.max(BAR_W * ((idx - origin) % n) / n, 1))
    setT(s.lap, away and "" or "Lap " .. loops .. " · " .. MR.lapClock() .. " · " .. MR.countText(lap.n))
  end
  if floater and floater:IsShown() then
    arrowLive.floater = (not here) and dist ~= nil
    if here then   -- you're there
      setT(floater.dist, GOLDC_HERE .. "Here|r")
      setT(floater.title, here)
      floater.arrow:SetRotation(0)
      floater.arrow:SetVertexColor(1, 0.86, 0.45, 1)
    elseif dist then
      setT(floater.dist, math.floor(dist + 0.5) .. " yd")
      setT(floater.title, name)
      floater.arrow:SetRotation(rot)
      floater.arrow:SetVertexColor(1, 1, 1, 1)
    else
      setT(floater.dist, "Go to " .. route.zone)
      setT(floater.title, "")
      floater.arrow:SetRotation(0)
      floater.arrow:SetVertexColor(0.6, 0.6, 0.6, 0.6)
    end
  end
  updateMini(px, py)
  -- The world map is drawn when it opens or changes map (hooks below); here only when the next area changes.
  local drawKey = tostring(route.id) .. ":" .. idx
  if WorldMapFrame and WorldMapFrame:IsShown() and drawKey ~= MR.drawnKey then MR.drawnKey = drawKey drawWorld() end
end
function MR.update()
  if updating then return end
  updating = true
  local ok, err = pcall(updateBody)
  updating = false
  if not ok then error(err, 0) end
end

-- ---------------------------------------------------------------- running a route
local function nearestPoint()
  local map, px, py = playerPos()
  if map ~= route.map or not px then return 1 end
  local best, bestD = 1, math.huge
  for i = 1, count() do
    local x, y = point(i)
    local d = yardsApart(px * 100, py * 100, x, y) or (x / 100 - px) ^ 2 + (y / 100 - py) ^ 2
    if d < bestD then best, bestD = i, d end
  end
  return best
end

-- Every frame: only the arrows turn (your facing changes fastest; one cheap call). Ten times a second: everything
-- else (distance, area, minimap dots), as before.
local function turnArrows()
  if not (lastBearing and GetPlayerFacing) then return end
  local facing = GetPlayerFacing()
  if not facing then return end
  local rot = ((-lastBearing) - facing + math.pi) % TWO_PI - math.pi
  if arrowLive.section and section and section:IsShown() then section.arrow:SetRotation(rot) end
  if arrowLive.floater and floater and floater:IsShown() then floater.arrow:SetRotation(rot) end
end
-- The ticker only runs while a route does (a hidden frame gets no OnUpdate): nothing every frame otherwise.
local ticker = CreateFrame("Frame")
ticker:Hide()
MR.ticker = ticker
local elapsed = 0
ticker:SetScript("OnUpdate", function(_, dt)
  if not route then ticker:Hide() return end
  elapsed = elapsed + dt
  if elapsed >= TICK then
    elapsed = 0
    if ns.MarginUI then ns.MarginUI.timed("route (10 a second)", MR.update) else MR.update() end
  else
    turnArrows()
  end
end)

-- Routes keep their points as text ("56.6,41.3,...") until one is started: unpacking every route at login would
-- take about 10 times the memory.
local function unpackRoute(r)
  if type(r.pts) == "string" then
    local t = {}
    for v in r.pts:gmatch("[^,]+") do t[#t + 1] = tonumber(v) end
    r.pts = t
  end
  if type(r.ni) == "string" then
    local t = {}
    for v in r.ni:gmatch("[^,]+") do t[#t + 1] = tonumber(v) end
    r.ni = t
  end
  return r
end
MR.unpackRoute = unpackRoute
-- Extension contract (Margin Tools: Cultivate draws herb spots on the minimap with these): keep names and meaning.
MR.mapSize = mapSize               -- (map) -> { yards east-west, yards north-south } or false
MR.minimapRadius = minimapRadius   -- () -> yards from the minimap's centre to its edge
MR.playerPos = playerPos           -- () -> map, x, y (0-1)
local counted = setmetatable({}, { __mode = "k" })   -- counted once per route (the home screen asks every redraw)
local function pointCount(r)
  if type(r.pts) == "table" then return math.floor(#r.pts / 2) end
  if counted[r] then return counted[r] end
  if ns.MarginLoop and r.st then   -- the loop it would run as it comes: the Short one, else every stop
    counted[r] = select(2, tostring(r.sh or r.st):gsub(r.sh and "," or ";", "")) + 1
    return counted[r]
  end
  local commas = select(2, tostring(r.pts or ""):gsub(",", ","))
  counted[r] = math.floor((commas + 1) / 2)
  return counted[r]
end
MR.pointCount = pointCount

-- The points to run: the loop you picked (MarginLoop.lua), or the route's own when it has no stops. False: your picks
-- leave nothing to run round.
local using                        -- the plan the route runs now, and how many empty stops it left out
local usingGone = 0
local function usePlan(r)
  local plan = ns.MarginLoop and ns.MarginLoop.plan(r)
  using, usingGone = plan, plan and select(2, ns.MarginLoop.empties(r)) or 0
  if not plan then unpackRoute(r) return true end
  if plan.only then return false end
  r.pts, r.ni = plan.pts, plan.ni
  return true
end
-- Which way round to start: the one that goes on the way you're facing. Not when you picked Reverse by hand.
local function faceForward()
  local LP = ns.MarginLoop
  if not (LP and LP.stops(route)) or LP.turned[route.id] or count() < 3 then return end
  local map, px = playerPos()
  local size, facing = mapSize(route.map), GetPlayerFacing and GetPlayerFacing()
  if not (px and size and facing and map == route.map) then return end
  local n = count()
  local x, y = point(idx)
  local function along(i)   -- 1: straight ahead of you, -1: behind you
    local tx, ty = point(i)
    local e, up = (tx - x) * size[1], -(ty - y) * size[2]
    local len = math.sqrt(e * e + up * up)
    return len > 0 and (e * -math.sin(facing) + up * math.cos(facing)) / len or 0
  end
  if along((idx - 2) % n + 1) > along(idx % n + 1) + 0.3 then
    LP.pick(route, "reverse", not LP.picks(route).reverse)
    usePlan(route)
    idx = nearestPoint()
  end
end
local function newLap()
  lap.t, lap.n = GetTime and GetTime() or 0, 0
end
-- Does this loop go round the other way than the one you're on? (A loop worked out again can come out either way.)
local function otherWay(pts)
  local at = {}
  for i = 1, count() do at[ns.MarginLoop.spot(point(i))] = i end
  local n, sum, last = count(), 0, nil
  for i = 1, #pts, 2 do
    local here = at[ns.MarginLoop.spot(pts[i], pts[i + 1])]
    if here and last then sum = sum + ((here - last) % n <= n / 2 and 1 or -1) end
    last = here or last
  end
  return sum < 0
end
-- Round once: say how it went, and leave out what your runs have shown to be empty.
function lapDone()
  say("lap " .. loops .. ": " .. MR.lapClock() .. ", " .. MR.countText(lap.n) .. ".")
  loops = loops + 1
  newLap()
  local plan = ns.MarginLoop and ns.MarginLoop.plan(route)
  if plan and not plan.only and plan ~= using then
    if otherWay(plan.pts) then
      ns.MarginLoop.pick(route, "reverse", not ns.MarginLoop.picks(route).reverse)
      plan = ns.MarginLoop.plan(route)
    end
    local x, y = point(idx)
    local gone = select(2, ns.MarginLoop.empties(route)) - usingGone
    using, usingGone = plan, usingGone + gone
    route.pts, route.ni = plan.pts, plan.ni
    local best, bestD = 1, math.huge   -- carry on at the stop you were headed for, or the one nearest to it
    for i = 1, count() do
      local a, b = point(i)
      local d = yardsApart(x, y, a, b) or 0
      if d < bestD then best, bestD = i, d end
    end
    idx, origin, recent, leg, way = best, best, {}, nil, nil
    if gone > 0 then say(gone .. (gone == 1 and " stop that keeps" or " stops that keep") .. " being empty left out. Options brings " .. (gone == 1 and "it" or "them") .. " back.") end
    return true
  end
  origin = idx
end
-- You gathered something (MarginGold.lua, ids = what was in it): it counts for this lap, and the stop there isn't empty.
local lastNode                     -- { x, y, when }: a vein that takes several hits is one vein
function MR.gathered(ids)
  if not route then return end
  local LP, d = ns.MarginLoop, db()
  local map, px, py = playerPos()
  if MR.measuring and px and map == route.map then
    local yards = yardsApart(MR.measuring[1], MR.measuring[2], px * 100, py * 100)
    MR.measuring = nil
    if d and yards and yards >= 30 and yards <= 250 then
      d.seeYards = math.floor(yards + 0.5)
      say("you saw it from " .. d.seeYards .. " yards. The arrow now moves on " .. math.floor(MR.nearYards() + 0.5) .. " yards from a stop.")
    else
      say("that didn't look right (" .. math.floor((yards or 0) + 0.5) .. " yards), so nothing changed. /margin route range to try again.")
    end
  end
  local now = GetTime and GetTime() or 0
  if px and lastNode and now - lastNode[3] < 20 and (yardsApart(lastNode[1], lastNode[2], px * 100, py * 100) or 99) < 4 then
    lastNode[3] = now
    return
  end
  if LP and LP.stops(route) then   -- an ore vein on a herb route doesn't count (a gem or a stone with the ore is fine)
    local grows = #(ids or {}) == 0
    for _, k in ipairs(LP.kinds(route)) do
      for _, id in ipairs(ids or {}) do if k.item == id then grows = true end end
    end
    if not grows then return end
  end
  lastNode = px and { px * 100, py * 100, now } or nil
  lap.n = lap.n + 1
  if not (LP and LP.stops(route) and px and map == route.map) then return end
  local best, bestD = nil, 130
  for _, q in ipairs(LP.stops(route)) do
    local yards = yardsApart(px * 100, py * 100, q[1], q[2])
    if yards and yards < bestD then best, bestD = q, yards end
  end
  if best then
    local key = LP.emptyKey(route, best[1], best[2])
    found[key] = GetTime and GetTime() or 0
    if d and d.empty then d.empty[key] = nil end
  end
end
-- A beast skinned (MarginSkins.lua): on a hunting ground's loop it counts for the lap.
function MR.skinned()
  if route and route.prof == "Skinning" and playerPos() == route.map then lap.n = lap.n + 1 end
end
-- Started from another zone, and now you're there: that's where it begins.
function MR.arrive()
  local map, px = playerPos()
  if not px or map ~= route.map then return end
  local how = away
  away = nil
  idx = nearestPoint()
  if how == "start" then faceForward() end
  origin, fresh, recent, leg, way, closest = idx, true, {}, nil, nil, nil
  newLap()
  MR.drawnKey = nil
  drawWorld()
end
-- A pick changed: a route you're on goes on with the new loop, from the nearest area.
function MR.changed(map)
  if not route or (map and route.map ~= map) then return end
  if not usePlan(route) then
    MR.stop()
    say("nothing left on that route with those picks, so it stopped.")
    return
  end
  recent, leg, closest, way = {}, nil, nil, nil
  idx = nearestPoint()
  origin, fresh = idx, true
  newLap()
  MR.drawnKey = nil
  setTomTom()
  drawWorld()
  MR.update()
end

function MR.start(r, quiet, resume)   -- resume: after a /reload, the way round stays as it was
  if not r or pointCount(r) < 2 then
    if not quiet then say("that route has no areas to walk. Pick another (/margin route list).") end
    return
  end
  if not usePlan(r) then
    if not quiet then say("nothing to gather there yet at your skill, or with what you picked. The route's page shows it all.") end
    return
  end
  if ns.MarginUI and ns.MarginUI.used then ns.MarginUI.used("route") end
  route = r
  ticker:Show()
  recent = {}
  if ns.MarginSparkle and ns.MarginSparkle.onRoute then pcall(ns.MarginSparkle.onRoute, true) end
  idx = nearestPoint()
  away = playerPos() ~= r.map and (resume and "resume" or "start") or nil
  if not resume then faceForward() end
  origin, fresh = idx, true
  leg, way = nil, nil
  loops = 1
  newLap()
  closest = nil
  startedAt = time()
  if db() then db().route = r.id end
  showPieces()
  setTomTom()
  MR.update()
  if not quiet then
    say(string.format("%s %s: %d stops, about %d minutes a lap. Right-click the arrow to skip a stop.",
      r.zone, MR.wordOf(r), count(), math.floor((loopInfo(r) or 0) + 0.5)))
  end
end

MR.retarget = setTomTom   -- (used by catchUp, which sits above setTomTom)
function MR.index() return idx end   -- for tests and debug

-- passed: checked from a distance (your tracking showed it empty), not reached, so it ends no timed leg.
function MR.advance(skipped, passed)
  if not route then return end
  noteReached(idx)
  closest = nil
  local reached = idx
  if skipped or passed then leg = nil else legFinish(reached) end
  if not skipped then cameBy(reached) end
  local changed = moveTo(idx % count() + 1)
  if not (skipped or passed or changed) then legStart(reached, idx) end
  setTomTom()
  drawWorld()
  MR.update()
end

function MR.stop()
  clearTomTom()
  route = nil
  leg, way, away, MR.measuring = nil, nil, nil, nil
  if menu then menu:Hide() end
  if ns.MarginSparkle and ns.MarginSparkle.onRoute then pcall(ns.MarginSparkle.onRoute, false) end
  if section then section:Hide() end
  if floater then floater:Hide() end
  if mini then mini:Hide() end
  if worldLayer then worldLayer:Hide() end
  if db() then db().route = nil end
  if ns.MarginGold and ns.MarginGold.layout then ns.MarginGold.layout() end
end

-- Routes for a zone (map id), the player's gathering professions first. Hunting grounds only with Skinning, unless
-- they're asked for (all): there can be three in a zone, and nobody else can use them.
local function routesFor(map, all)
  local list, have = {}, professions()
  for _, r in ipairs(ns.MarginRoutes or {}) do
    if r.map == map and (all or r.prof ~= "Skinning" or have.Skinning) then list[#list + 1] = r end
  end
  table.sort(list, function(a, b)
    local ha, hb = have[a.prof] and 1 or 0, have[b.prof] and 1 or 0
    if ha ~= hb then return ha > hb end
    if a.prof ~= b.prof then return a.prof < b.prof end
    return tostring(a.id) < tostring(b.id)
  end)
  return list
end

-- For the home screen: the routes in the zone you're in (your professions first), with their estimates.
function MR.routesHere(all)
  local map = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
  local list = {}
  for _, r in ipairs(routesFor(map, all)) do
    list[#list + 1] = { route = r, points = pointCount(r), est = estimate(r) }
  end
  return list
end
function MR.running() return route end
-- Every route, best gold per hour at your house first (routes without a price last): the home screen's All zones.
function MR.allRanked()
  local list = {}
  for _, r in ipairs(ns.MarginRoutes or {}) do list[#list + 1] = { route = r, est = estimate(r) or 0 } end
  table.sort(list, function(a, b)
    if a.est ~= b.est then return a.est > b.est end
    if a.route.zone ~= b.route.zone then return tostring(a.route.zone) < tostring(b.route.zone) end
    return tostring(a.route.id) < tostring(b.route.id)   -- (a zone can have three hunting grounds that pay the same)
  end)
  return list
end

-- ... and which one, when the zone has more of the same: "turtles (north)".
function MR.fullWord(r) return MR.wordOf(r) .. (r and r.where and " (" .. r.where .. ")" or "") end
-- What a route is for, in a word or two: "herbs", "ore", "frostsabers".
function MR.wordOf(r)
  if not r then return "" end
  return r.prof == "Mining" and "ore" or r.prof == "Skinning" and tostring(r.what or "skins"):lower() or "herbs"
end
function MR.nextRoute()
  local list = route and routesFor(route.map, route.prof == "Skinning") or {}
  for i, r in ipairs(list) do if r == route and #list > 1 then return list[i % #list + 1] end end
end
function MR.hasOther() return MR.nextRoute() ~= nil end
function MR.other()
  if not route then return end
  local r = MR.nextRoute()
  if r then MR.start(r) return end
  say("there's only one route in " .. route.zone .. ".")
end

local WORDS = { herb = "Herbalism", herbs = "Herbalism", herbalism = "Herbalism", ore = "Mining", mining = "Mining", mine = "Mining", skins = "Skinning", skinning = "Skinning", skin = "Skinning" }

local function onOff(v)
  v = (v or ""):lower()
  if v == "on" then return true elseif v == "off" then return false end
end

function MR.arrowCommand(rest)
  local v = onOff((rest or ""):match("^(%S*)"))
  if db() and v ~= nil then db().arrow = v end
  local on = not (db() and db().arrow == false)
  if floater and route then floater:SetShown(on) end
  say("floating route arrow " .. (on and "ON" or "OFF") .. ". Drag it to move it; right-click it to skip a stop. /margin arrow on|off")
end

-- The route with this code. A place to skin is named by where it is (1428-s6034), and it can have moved a little between
-- the website's hourly list and this addon's own: then it's the nearest one of that zone, never just any.
function MR.byId(id)
  id = tostring(id or ""):lower()
  for _, r in ipairs(ns.MarginRoutes or {}) do if r.id:lower() == id then return r end end
  local zone, x, y = id:match("^(%d+)%-s(%d%d)(%d%d)$")
  local best, how = nil, 12 * 12
  for _, r in ipairs(zone and ns.MarginRoutes or {}) do
    local z, rx, ry = r.id:match("^(%d+)%-s(%d%d)(%d%d)$")
    if z == zone then
      local far = (rx - x) ^ 2 + (ry - y) ^ 2
      if far <= how then best, how = r, far end
    end
  end
  return best
end

function MR.command(rest)
  local a, b = (rest or ""):match("^(%S*)%s*(.-)$")
  a = (a or ""):lower()
  if a == "stop" then MR.stop() say("route stopped.") return end
  if a == "skip" then MR.advance(true) return end
  if a == "range" then   -- how far your tracking shows a herb: stand where its dot first appears, then go and pick it
    local map, px, py = playerPos()
    if b == "off" then
      if db() then db().seeYards = nil end
      MR.measuring = nil
      say("back to moving on " .. NEAR_YARDS .. " yards from a stop.")
    elseif not (route and px and map == route.map) then
      say("start a route and type this in its zone.")
    else
      MR.measuring = { px * 100, py * 100 }
      say("noted. Type this the moment a dot shows up at the edge of your tracking, then ride straight to it and gather it.")
    end
    return
  end
  if a == "debug" then
    local map, px, py = playerPos()
    local function shown(list) local n = 0 for _, x in pairs(list or {}) do if x:IsShown() then n = n + 1 end end return n end
    say(string.format("route %s · you on map %s at %s · CreateLine %s · rotate %s",
      route and route.id or "none", tostring(map), px and string.format("%.3f,%.3f", px, py) or "?",
      tostring(Minimap and Minimap.CreateLine ~= nil), tostring(GetCVar and GetCVar("rotateMinimap"))))
    say(string.format("minimap: layer %s, lines %d/%d, radius %s",
      tostring(mini and mini:IsShown()), mini and shown(mini.lines) or 0,
      mini and #mini.lines or 0, tostring(Minimap and minimapRadius())))
    local wm = WorldMapFrame
    say("OpenMap: " .. (OpenMapAPI and ("v" .. tostring(OpenMapAPI.version) .. (openMap() and ", stitched" or ", not stitched")) or "not loaded") ..
      " · axes swapped " .. tostring(swapAxes))
    say(string.format("world map: open %s, map %s, layer %s, size %s, lines %d",
      tostring(wm and wm:IsShown()), tostring(wm and wm.GetMapID and wm:GetMapID()), tostring(worldLayer and worldLayer:IsShown()),
      worldLayer and string.format("%dx%d", worldLayer:GetWidth(), worldLayer:GetHeight()) or "-", shown(world.over)))
    local lm = MR.lastMap
    if lm then
      say(string.format("last time the world map showed this route (%ds ago): map %s, size %dx%d, layer level %d, visible %s, alpha %.2f",
        (time and time() or 0) - lm.at, tostring(lm.map), lm.w, lm.h, lm.level, tostring(lm.visible), lm.alpha))
    else
      say("the world map hasn't shown this route yet this session (open the map on the route's zone, then run this again)")
    end
    return
  end
  if a == "arrow" then MR.arrowCommand(b) return end
  if a == "tomtom" then
    local v = onOff(b)
    if db() and v ~= nil then db().tomtom = v or nil end
    say("TomTom arrow for routes: " .. ((db() and db().tomtom) and "ON" or "OFF") ..
      " (not needed: Margin Tools has its own arrow). /margin route tomtom on|off")
    if route then setTomTom() end
    return
  end
  if not ns.MarginRoutes or #ns.MarginRoutes == 0 then say("this copy has no routes.") return end
  local code = MR.byId(a)      -- a route code from the site, like 1411-h
  if code then MR.start(code) return end
  local map = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
  local list = routesFor(map, WORDS[a] == "Skinning")
  if a == "list" or #list == 0 then
    if #list == 0 then say("no route for this zone yet. See Farm routes on " .. (ns.MARGIN_SITE or "margintools.app") .. " for the zones with routes.") end
    for _, r in ipairs(list) do
      local est = estimate(r)
      say(string.format("  %s %s: skill %d+, about %d min a loop%s  " .. GREYC .. "/margin route %s|r",
        r.zone, MR.fullWord(r), r.skill or 0, math.floor((loopInfo(r) or 0) + 0.5),
        est and est > 0 and (", about " .. coins(est) .. "/hr") or "", r.id))
    end
    return
  end
  local want = WORDS[a]
  for _, r in ipairs(list) do
    if not want or r.prof == want then MR.start(r) return end
  end
  say("no " .. want .. " route for this zone. /margin route list shows what there is.")
end

-- Resume a running route after /reload.
local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_ENTERING_WORLD")
ev:SetScript("OnEvent", function()
  if ns.MarginUI.on and not ns.MarginUI.on("gather") then return end   -- Settings > Features (1.9)
  local id = db() and db().route
  if id and not route then
    local r = MR.byId(id)
    if r then MR.start(r, true, true) end
  end
end)
