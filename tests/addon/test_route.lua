-- Farm routes: points stay as text until a route starts, then unpack; starting and updating a route works.
dofile((arg[0]:match("^(.*)/") or ".") .. "/setup.lua")
-- a zone about 4,000 yards across, like the game's (the shared setup's is small)
C_Map.GetWorldPosFromMapPos = function(m, v) return 1, { x = v.x * 4000, y = v.y * 4000 } end
local r = MarginRoutes[1]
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
MarginRoute.update()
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
done()
