-- Farm routes: points stay as text until a route starts, then unpack; starting and updating a route works.
dofile((arg[0]:match("^(.*)/") or ".") .. "/setup.lua")
-- a zone about 4,000 yards across, like the game's (the shared setup's is small)
C_Map.GetWorldPosFromMapPos = function(m, v) return 1, { x = v.x * 4000, y = v.y * 4000 } end
local r   -- always the same one: its areas lie far apart (in a dense one, like Durotar, a detour passes others)
for _, x in ipairs(MarginRoutes) do if x.id == "1423-h" then r = x end end
r.st, r.sh = nil, nil   -- the route's own points, as for a community route (test_loop.lua has the 2.0 loops)
check("routes load as text (low memory)", type(r.pts) == "string" and type(r.ni) == "string")
local n = MarginRoute.pointCount(r)
check("point count from text", n > 2, n)
PMAP = r.map
local here = MarginRoute.routesHere()
check("routes for this zone", #here > 0 and here[1].points > 0, #here)
local ok, err = pcall(MarginRoute.start, r, true)
check("starting a route works", ok, err)
check("its points are unpacked", type(r.pts) == "table" and #r.pts == n * 2, type(r.pts))
check("node names line up", type(r.ni) == "table" and #r.ni == n, type(r.ni) == "table" and #r.ni)
ok, err = pcall(MarginRoute.update)
check("route updates without errors", ok, err)
check("it's the running route", MarginRoute.running() == r)
-- standing in another area of the route (away from the arrow): that area counts as reached, the arrow moves on
local n = MarginRoute.pointCount(r)
local far = (MarginRoute.index() + math.floor(n / 2) - 1) % n + 1
PX, PY = r.pts[far * 2 - 1] / 100, r.pts[far * 2] / 100
ok, err = pcall(MarginRoute.update)
check("updates fine from another area", ok, err)
check("that area counts as reached, arrow moves past it", MarginRoute.index() == far % n + 1, MarginRoute.index() .. " vs " .. (far % n + 1))
ok, err = pcall(MarginRoute.update)
check("staying there doesn't bounce back", ok and MarginRoute.index() == far % n + 1, MarginRoute.index())

-- leg timing: walk to the next area the long way round (a detour), then the next one straight
local function walk(path)   -- path: {x, y} in map 0-1; steps of about 20 yards, an update each step
  for k = 2, #path do
    local ax, ay, bx, by = path[k - 1][1], path[k - 1][2], path[k][1], path[k][2]
    local steps = math.max(1, math.ceil(math.sqrt(((bx - ax) * 4000) ^ 2 + ((by - ay) * 4000) ^ 2) / 20))
    for i = 1, steps do PX, PY = ax + (bx - ax) * i / steps, ay + (by - ay) * i / steps MarginRoute.update() end
  end
end
local function pt(i) return { r.pts[i * 2 - 1] / 100, r.pts[i * 2] / 100 } end
local function yd(a, b) return math.sqrt(((a[1] - b[1]) * 4000) ^ 2 + ((a[2] - b[2]) * 4000) ^ 2) end
-- a leg over 100 yards (shorter ones are checked from a distance as you pass, and time nothing)
local from
for i = 1, n do if yd(pt(i), pt(i % n + 1)) > 100 and yd(pt(i % n + 1), pt((i + 1) % n + 1)) > 100 then from = i break end end
PX, PY = pt(from)[1], pt(from)[2]
MarginRoute.stop() MarginRoute.start(r, true)   -- (starts at the nearest area: that one, reached)
local a, b = pt(from), pt(MarginRoute.index())
check("a leg is being timed", MarginRoute.leg() and MarginRoute.leg().from == from, MarginRoute.leg() and MarginRoute.leg().from)
-- out sideways three times the leg's length, then in: well over twice the straight line
local side = { (a[1] + b[1]) / 2 + (b[2] - a[2]) * 1.5, (a[2] + b[2]) / 2 - (b[1] - a[1]) * 1.5 }
walk({ a, side, b })
local legs = MarginScannerDB.gold.legs or {}
local key = string.format("%s,%.1f,%.1f,%.1f,%.1f", r.id, a[1] * 100, a[2] * 100, b[1] * 100, b[2] * 100)
do
  check("the detour is noted as slow", legs[key] == "1,0", tostring(legs[key]))
end
local c = pt(MarginRoute.index())
local key2 = string.format("%s,%.1f,%.1f,%.1f,%.1f", r.id, b[1] * 100, b[2] * 100, c[1] * 100, c[2] * 100)
walk({ b, c })
do
  check("a straight leg is noted as ok", legs[key2] == "0,1" or (MarginScannerDB.gold.legs or {})[key2] == "0,1", tostring((MarginScannerDB.gold.legs or {})[key2]))
end
-- a teleport mid-leg spoils it
local d0 = pt(MarginRoute.index())
PX, PY = 0.01, 0.01 MarginRoute.update()
check("a jump spoils the leg", MarginRoute.leg() == nil or MarginRoute.leg().spoiled, MarginRoute.leg() and tostring(MarginRoute.leg().spoiled))
-- Triple check (8 Dec)
do
  PX, PY = pt(1)[1], pt(1)[2]
  MarginRoute.start(r, true)
  -- walk to area 3 the normal way: arrow on 4
  for k = 1, 3 do PX, PY = pt(k)[1], pt(k)[2] MarginRoute.update() end
  local at = MarginRoute.index()
  check("walked areas 1 to 3: arrow on 4", at == 4, at)
  -- walk back through area 2 (done this loop): never sent back, no loop counted
  PX, PY = pt(2)[1], pt(2)[2] MarginRoute.update()
  check("back through a done area: arrow stays ahead", MarginRoute.index() == 4, MarginRoute.index())
  -- on a flight path over areas ahead: no progress
  UnitOnTaxi = function() return true end
  PX, PY = pt(6)[1], pt(6)[2] MarginRoute.update()
  check("flying over an area: not counted", MarginRoute.index() == 4, MarginRoute.index())
  UnitOnTaxi = function() return false end
  UnitIsDeadOrGhost = function() return true end
  PX, PY = pt(4)[1], pt(4)[2] MarginRoute.update()
  check("a ghost at the next area: not counted", MarginRoute.index() == 4, MarginRoute.index())
  UnitIsDeadOrGhost = function() return false end
  MarginRoute.update()
  check("alive again: counted", MarginRoute.index() == 5, MarginRoute.index())
  -- past the end of the loop through an area ahead: one loop counted, arrow on the area after it
  if n >= 6 then
    for k = 5, n - 1 do PX, PY = pt(k)[1], pt(k)[2] MarginRoute.update() end
    PX, PY = pt(n)[1], pt(n)[2] MarginRoute.update()
    check("loop end: arrow back on area 1", MarginRoute.index() == 1, MarginRoute.index())
  end
  -- a route with one area can't start
  local one = { id = "x-1", map = r.map, zone = "Test", prof = "Mining", pts = "50.0,50.0" }
  MarginRoute.stop()
  MarginRoute.start(one, true)
  check("a one-area route doesn't start", MarginRoute.running() == nil)
end
-- a zone wider than it's tall: the world's y runs east-west, so the width comes from it (12/11/2026: swapped)
do
  local g = C_Map.GetWorldPosFromMapPos
  C_Map.GetWorldPosFromMapPos = function(m, v) return 1, { x = 1000 - v.y * 2000, y = 3000 - v.x * 4000 } end
  local sz = MarginRoute.mapSize(99999)
  check("map width from the east-west axis, height from north-south", sz and sz[1] == 4000 and sz[2] == 2000, sz and (sz[1] .. "x" .. sz[2]))
  C_Map.GetWorldPosFromMapPos = g
end
done()
