-- Farm routes: points stay as text until a route starts, then unpack; starting and updating a route works.
dofile((arg[0]:match("^(.*)/") or ".") .. "/setup.lua")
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
done()
