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
done()
