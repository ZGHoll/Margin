-- 2.0's farm route loops: Short and Full, Focus, skill, avoided areas, reverse, and a running route that changes.
dofile((arg[0]:match("^(.*)/") or ".") .. "/setup.lua")
C_Map.GetWorldPosFromMapPos = function(m, v) return 1, { x = v.x * 4000, y = v.y * 6000 } end
local LP, MR = MarginLoop, MarginRoute
local function byId(id) for _, r in ipairs(MarginRoutes) do if r.id == id then return r end end end
local az = byId("1447-h")
local g = MarginScannerDB.gold
GetNumSkillLines = function() return 0 end
GetPlayerFacing = function() return nil end   -- (which way round to start: test_route_run.lua)

local short, full = LP.build(az, {}), LP.build(az, { full = true })
check("Short is shorter than Full", #short.ni < #full.ni and short.mins < full.mins and short.kind == "short", #short.ni)
check("Full has every stop", #full.ni == #LP.stops(az))
check("as they come, the numbers are the file's", short.mins == az.sm and full.nph == az.fn)
check("a node for every point", #short.pts == 2 * #short.ni and MarginRouteNodes[short.ni[1]] ~= nil)
local back = LP.build(az, { reverse = true })
check("reverse runs the same stops the other way", back.pts[1] == short.pts[#short.pts - 1] and back.pts[#back.pts] == short.pts[2] and #back.pts == #short.pts)

local kinds = LP.kinds(az)
local sum = 0
for _, k in ipairs(kinds) do sum = sum + k.share end
check("what grows there adds up", math.abs(sum - 1) < 1e-6 and kinds[1].share >= kinds[2].share and kinds[1].skill > 0)
local one = LP.build(az, { focus = { [kinds[1].node] = true } })
local clean = true
for _, n in ipairs(one.ni) do if n ~= kinds[1].node then clean = false end end
check("Focus: only that herb's stops", clean and #one.ni > 3 and #one.mix == 1 and one.mix[1][1] == kinds[1].item)
check("Focus: still a short loop", one.mins <= 15 and one.nph > 0, one.mins)
local seen, twice = {}, false
for i = 1, #one.ni do local k = one.pts[i * 2 - 1] .. "," .. one.pts[i * 2] twice = twice or seen[k] seen[k] = true end
check("no stop twice", not twice)
local low = LP.build(az, { skill = 1 })
check("no skill for any of it: says so", low.only == "none" and #low.pts == 0)
local size = MR.mapSize(az.map)
local a = { short.pts[1], short.pts[2] }
local round = LP.build(az, { avoid = { a } })
local near = false
for i = 1, #round.ni do
  local e, s = (round.pts[i * 2 - 1] - a[1]) / 100 * size[1], (round.pts[i * 2] - a[2]) / 100 * size[2]
  if e * e + s * s <= LP.AVOID_YARDS ^ 2 then near = true end
end
check("an avoided area has no stop", not near and #round.ni > 3)
check("a route without stops (community): nil", LP.build({ id = "x", map = 1, prof = "Mining", pts = "1,1,2,2,3,3" }, {}) == nil)
check("a broken stop list: nil, no error", LP.build({ id = "y", map = 1, prof = "Mining", ks = "1", st = "a;;1,2" }, {}) == nil)
for _, r in ipairs(MarginRoutes) do
  local p = LP.build(r, {})
  if r.st and (#p.ni < 4 or not p.mins or not p.nph or #p.mix == 0) then check("every route has a loop: " .. r.id, false) end
end
-- the mountains line up with the planner's: some of the map is ridge, most stops aren't
local ridge, on = 0, 0
for x = 0, 99, 5 do for y = 0, 99, 5 do if LP.ridgeAt(az.map, x, y) then ridge = ridge + 1 end end end
for _, q in ipairs(LP.stops(az)) do if LP.ridgeAt(az.map, q[1], q[2]) then on = on + 1 end end
check("mountains on the map, not under the stops", ridge > 20 and ridge < 300 and on <= #LP.stops(az) * 0.1, ridge .. " / " .. on)

-- picks are kept per route; the running route follows them
LP.toggleFocus(az, kinds[1].name)
check("the pick is saved by name", g.loops["1447-h"].focus[kinds[1].name] == true)
check("the same loop isn't worked out twice", LP.plan(az) == LP.plan(az))
PMAP, PX, PY = az.map, 0.5, 0.5
MR.start(az, true)
check("runs the focused loop", MR.running() == az and #az.ni == #LP.plan(az).ni)
LP.toggleFocus(az, kinds[1].name)
check("no picks left: nothing saved", g.loops["1447-h"] == nil)
MR.changed()
check("changing it mid-run switches the loop", #az.ni == #short.ni and MR.index() >= 1 and MR.index() <= #az.ni)
LP.pick(az, "full", true) MR.changed()
check("Full mid-run", #az.ni == #full.ni)
MR.changed(12345)
check("a change in another zone leaves it alone", MR.running() == az)
GetNumSkillLines = function() return 1 end
GetSkillLineInfo = function() return "Herbalism", nil, nil, 1, 0, 0 end
MR.changed()
check("nothing left: the route stops and says so", MR.running() == nil and lastChat():find("nothing left", 1, true) ~= nil)
MR.start(az)
check("starting it then says why not", MR.running() == nil and lastChat():find("nothing to gather", 1, true) ~= nil)
LP.pick(az, "all", true) MR.start(az, true)
check("showing all brings it back", MR.running() == az)
MR.stop()
g.loops = nil
GetNumSkillLines = function() return 0 end
LP.avoid(az.map, 50.04, 40.06)
check("avoided spots are kept for the zone", LP.avoided(az.map)[1][1] == 50 and LP.avoided(az.map)[1][2] == 40.1)
for i = 1, 20 do LP.avoid(az.map, i, i) end
check("only the latest are kept", #LP.avoided(az.map) == 12)
LP.clearAvoided(az.map)
-- a shape you draw
check("a shaky click isn't a shape", LP.avoidShape(az.map, { 50, 50, 50.3, 50.2, 50.1, 50.4 }) == false and #LP.avoided(az.map) == 0)
local ring = {}
for k = 1, 90 do ring[#ring + 1] = 40 + 12 * math.cos(k / 90 * 2 * math.pi) ring[#ring + 1] = 60 + 12 * math.sin(k / 90 * 2 * math.pi) end
check("a long drawing is kept small", LP.avoidShape(az.map, ring) == true and #LP.avoided(az.map)[1] <= 48, #(LP.avoided(az.map)[1] or {}))
local plan, into = LP.plan(az), 0
for i = 1, #plan.ni do if LP.covers(LP.avoided(az.map)[1], plan.pts[i * 2 - 1], plan.pts[i * 2], size) then into = into + 1 end end
check("no stop inside the shape", into == 0 and #plan.ni > 3, into)
check("outside it is outside", not LP.covers(LP.avoided(az.map)[1], 80, 20, size))
LP.clearAvoided(az.map)
local list = MR.allRanked()
check("the list still ranks every route", #list == #MarginRoutes and list[1].est >= list[#list].est)
done()
