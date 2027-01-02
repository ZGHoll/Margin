-- Running a farm route in 2.0: laps, the way you start, moving on, empty stops, the ways you really ride, the menu.
dofile((arg[0]:match("^(.*)/") or ".") .. "/setup.lua")
C_Map.GetWorldPosFromMapPos = function(m, v) return 1, { x = -v.y * 3400, y = -v.x * 5100 } end
local LP, MR = MarginLoop, MarginRoute
local r for _, q in ipairs(MarginRoutes) do if q.id == "1447-h" then r = q end end
local d = MarginScannerDB.gold
local NOW, FACE, SAID = 1000, nil, {}
GetTime = function() return NOW end
GetPlayerFacing = function() return FACE end
GetNumSkillLines = function() return 1 end
GetSkillLineInfo = function() return "Herbalism", nil, nil, 300, 0, 0 end
DEFAULT_CHAT_FRAME = { AddMessage = function(_, t) SAID[#SAID + 1] = t end }
MarginSparkle.here = nil
PMAP = r.map
local function at(x, y) PX, PY = x / 100, y / 100 MR.update() end
local function pt(i) return r.pts[i * 2 - 1], r.pts[i * 2] end
local base = LP.plan(r)
local n = #base.ni
PX, PY = base.pts[1] / 100, base.pts[2] / 100

-- the way you're facing decides which way round
local function towards(ax, ay, bx, by) return (math.atan2 or math.atan)(-(bx - ax) * 51, -(by - ay) * 34) end   -- counter-clockwise from north
local function begin(face, quiet) MR.stop() FACE = face MR.start(r, true, quiet) end
FACE = towards(base.pts[1], base.pts[2], base.pts[3], base.pts[4])
begin(FACE)
check("facing along the loop: that way round", not LP.picks(r).reverse)
FACE = towards(base.pts[1], base.pts[2], base.pts[n * 2 - 1], base.pts[n * 2])
begin(FACE)
check("facing the other way: the other way round", LP.picks(r).reverse == true and #r.ni == n)
begin(FACE + math.pi, true)
check("after a /reload the way round stays", LP.picks(r).reverse == true)
LP.turn(r)
begin(FACE)
check("Reverse picked by hand is kept", not LP.picks(r).reverse)
LP.turned = {}
FACE = nil

-- once round is a lap, wherever you started
begin(nil)
local first = (MR.index() - 2) % n + 1   -- (standing on it: reached at once)
MR.gathered({ 13463 }) MR.gathered({ 13463 }) NOW = NOW + 30 MR.gathered({ 818, 13463 }) MR.gathered({ 2770 })   -- (the second is the same node)
SAID = {}
for k = 1, n do NOW = NOW + 20 at(pt((first - 1 + k) % n + 1)) end
local laps = 0
for _, t in ipairs(SAID) do if t:find("lap 1: ", 1, true) then laps = laps + 1 end end
check("a lap is said once", laps == 1, table.concat(SAID, " / "))
check("with your herbs, not the vein", SAID[1] and SAID[1]:find("2 herbs", 1, true) ~= nil, SAID[1])
local win = MarginGold.window()
check("the window says lap 2", win ~= nil)

-- it moves on near a stop, but not while a node is right there
begin(nil)
local i = MR.index()
local x, y = pt(i)
MarginSparkle.here = "Dreamfoil"
at(x + 0.9, y)   -- 46 yards
check("a node right there: the arrow stays", MR.index() == i)
MarginSparkle.here = nil
MR.update()
check("picked: on to the next", MR.index() == i % n + 1)
d.seeYards = 150
check("measured tracking moves on sooner", MR.nearYards() == 105)
d.seeYards = 300
check("within reason", MR.nearYards() == 110)
d.seeYards = nil
-- measuring it
MR.command("range")
PX = PX + 0.02
MR.gathered({ 13463 })
check("range is measured by a gather", d.seeYards == 102, tostring(d.seeYards))
MR.command("range off")
check("and can be put back", d.seeYards == nil and MR.nearYards() == 60)

-- empty stops: come by often enough with nothing gathered and it drops out; gathering brings it back
d.empty = nil
local q = LP.stops(r)[tonumber(r.sh:match("^%d+"))]
local key = LP.emptyKey(r, q[1], q[2])
d.empty = { [key] = 3 }
check("three times is bad luck", select(2, LP.empties(r)) == 0)
d.empty[key] = 12
check("twelve isn't", select(2, LP.empties(r)) == 1)
local less = LP.plan(r)
check("the loop is the same one without it", #less.ni == n - 1 and less.mins <= base.mins, #less.ni .. " of " .. n)
local gone = true
for k = 1, #less.ni do if less.pts[k * 2 - 1] == q[1] and less.pts[k * 2] == q[2] then gone = false end end
check("and it's that stop", gone)
for _, s in ipairs(LP.stops(r)) do d.empty[LP.emptyKey(r, s[1], s[2])] = 50 end
check("never more than a quarter", select(2, LP.empties(r)) <= #LP.stops(r) / 4)
LP.forgetEmpties(r)
check("brought back", next(d.empty) == nil and #LP.plan(r).ni == n)
d.empty[key] = 12
PX, PY = q[1] / 100, q[2] / 100
MR.gathered({ 13463 })
check("gathering there: not empty", d.empty[key] == nil)
begin(nil)
check("standing there right after: not counted as empty", d.empty[key] == nil)
NOW = NOW + 5000
begin(nil)
check("starting on a stop: not counted either", d.empty[key] == nil)
local function comeBy() for k = 0, #r.ni - 1 do local j = (MR.index() - 1) % #r.ni + 1 at(pt(j)) if r.pts[j * 2 - 1] == q[1] and r.pts[j * 2] == q[2] then return end end end
comeBy()
check("coming by later, nothing there: counted", d.empty[key] == 1, tostring(d.empty[key]))
for _ = 1, 6 do MR.changed() end
check("picking about in the menu there: still once", d.empty[key] == 1, tostring(d.empty[key]))
GetNumSkillLines = function() return 0 end
NOW = NOW + 5000 begin(nil) comeBy() 
check("without the profession: nothing learned", d.empty[key] == 1, tostring(d.empty[key]))
GetNumSkillLines = function() return 1 end
d.empty = {}
LP.toggleFocus(r, "Dreamfoil")
NOW = NOW + 5000
begin(nil) at(pt(MR.index()))
check("with a Focus nothing counts as empty", next(d.empty) == nil)
LP.toggleFocus(r, "Dreamfoil")

-- the way you really ride
d.ways, d.empty = nil, nil
MR.stop()
local a
for k = 1, n do
  local x1, y1 = base.pts[k * 2 - 1], base.pts[k * 2]
  local m = k % n + 1
  local x2, y2 = base.pts[m * 2 - 1], base.pts[m * 2]
  local yards = math.sqrt(((x2 - x1) * 51) ^ 2 + ((y2 - y1) * 34) ^ 2)
  if yards > 230 and yards < 500 then a = { k, m, x1, y1, x2, y2, yards } break end
end
check("(a leg long enough to test)", a ~= nil)
local function ride(...)   -- places to go through, 10 yards a step, away from every other stop's catch-up
  local p = { ... }
  for s = 1, #p - 1 do
    local ex, ey = (p[s + 1][1] - p[s][1]) * 51, (p[s + 1][2] - p[s][2]) * 34
    local steps = math.ceil(math.sqrt(ex * ex + ey * ey) / 10)
    for t = 1, steps do at(p[s][1] + (p[s + 1][1] - p[s][1]) * t / steps, p[s][2] + (p[s + 1][2] - p[s][2]) * t / steps) end
  end
end
-- only these two stops and one far off, so nothing else is in the way
local own = { id = "t-1", map = r.map, zone = "Test", prof = "Herbalism", pts = { a[3], a[4], a[5], a[6], 97, 97 }, ni = { 1, 1, 1 } }
PX, PY = a[3] / 100, a[4] / 100
MR.start(own, true)
local dx, dy = (a[5] - a[3]) * 51, (a[6] - a[4]) * 34
local side = { (a[3] + a[5]) / 2 - dy * 0.6 / 51, (a[4] + a[6]) / 2 + dx * 0.6 / 34 }
ride({ a[3], a[4] }, side, { a[5], a[6] })
local ways = 0 for _ in pairs(d.ways or {}) do ways = ways + 1 end
check("a way round is kept", ways == 1, ways)
local bent = MR.wayBetween(1, 2)
check("with its bend about where it was", bent and #bent <= 3 and math.abs(bent[math.ceil(#bent / 2)][1] - side[1]) < 1.5, bent and #bent)
local other = MR.wayBetween(2, 1)
check("and it works the other way round", other and #other == #bent and other[1][1] == bent[#bent][1])
PX, PY = a[3] / 100, a[4] / 100
MR.stop() MR.start(own, true)
ride({ a[3], a[4] }, { a[5], a[6] })
check("riding straight there forgets it", next(d.ways) == nil)

-- a good ride along the loop, corners and all, is no detour
d.ways, d.legs, d.seeYards = nil, nil, 150
local zig = { id = "t-2", map = r.map, zone = "Test", prof = "Herbalism", pts = {}, ni = {} }
for k = 0, 11 do zig.pts[k * 2 + 1], zig.pts[k * 2 + 2], zig.ni[k + 1] = 20 + math.floor((k + 1) / 2) * 90 / 51, 20 + math.floor(k / 2) * 90 / 34, 1 end
PX, PY = zig.pts[1] / 100, zig.pts[2] / 100
MR.start(zig, true)
do local p = {} for k = 1, 12 do p[k] = { zig.pts[k * 2 - 1], zig.pts[k * 2] } end ride(unpack and unpack(p) or table.unpack(p)) end
local slow = 0 for _, v in pairs(d.legs or {}) do if tonumber(v:match("^%d+")) > 0 then slow = slow + 1 end end
check("no detour learned from a good ride", next(d.ways or {}) == nil and slow == 0, slow)
d.seeYards = nil
-- started from another zone: it begins when you get there
MR.stop()
PMAP = 1
MR.start(r, true)
NOW = NOW + 900
PMAP = r.map
PX, PY = pt(9) PX, PY = PX / 100, PY / 100
MR.update()
local got = MR.index()
check("arriving: starts at the nearest stop", got == 10 or got == 8, got)
check("and the lap clock with it", MR.lapClock() == "0:00", MR.lapClock())
-- a loop worked out again keeps your way round
LP.toggleFocus(r, "Dreamfoil") LP.toggleFocus(r, "Golden Sansam")
for try = 1, 6 do
  LP.forgetEmpties(r) d.empty = {}
  begin(nil)
  local m, old = #r.ni, {}
  for k = 1, m do old[LP.spot(pt(k))] = k end
  local s = LP.stops(r)
  for _, z in ipairs(s) do if LP.spot(z[1], z[2]) == LP.spot(pt(try * 3)) then d.empty[LP.emptyKey(r, z[1], z[2])] = 50 end end
  local from = MR.index()
  for k = 0, m do at(pt((MR.index() - 1) % #r.ni + 1)) if #r.ni ~= m then break end end
  local sum, last = 0, nil
  for k = 1, #r.ni do local h = old[LP.spot(pt(k))] if h and last then sum = sum + ((h - last) % m <= m / 2 and 1 or -1) end last = h or last end
  if sum <= 0 then check("same way round after dropping a stop, try " .. try, false, sum .. " " .. #r.ni .. "/" .. m) end
end
LP.toggleFocus(r, "Dreamfoil") LP.toggleFocus(r, "Golden Sansam")
d.empty = {}

-- the menu
MR.stop()
check("no route: no menu", #MR.menuItems() == 0)
PX, PY = 0.5, 0.5
begin(nil)
local function item(name) for _, m in ipairs(MR.menuItems()) do if m[1] == name then return m end end end
for _, name in ipairs({ "Skip this stop", "Reverse", "Avoid where I am", "Focus", "Full loop", "Stop route" }) do check("menu: " .. name, item(name) ~= nil) end
check("no empty stops: nothing to bring back", item("Bring back empty stops") == nil)
local before = MR.index()
item("Skip this stop")[3]()
check("skip skips", MR.index() == before % #r.ni + 1)
item("Full loop")[3]()
check("the full loop, on the go", #r.ni == #LP.stops(r) and item("Short loop") ~= nil)
item("Short loop")[3]()
item("Avoid where I am")[3]()
check("the spot you're in is avoided", #LP.avoided(r.map) == 1 and MR.running() == r)
LP.clearAvoided(r.map)
MR.menu()
check("the menu opens with a row each", MarginToolsRouteMenu:IsShown() and #MarginToolsRouteMenu.items == #MR.menuItems(), #MarginToolsRouteMenu.items)
-- hidden with its window, and back with it (Zach, 01/01/2027)
local win, arrow = MarginGold.window(), MarginToolsArrow
local function ran(f, ev) if ev == "OnShow" then f:Show() else f:Hide() end end
check("the arrow shows while the route runs", arrow:IsShown() and MR.word(r) == "Stop route")
check("no circle behind it", rawget(arrow, "glow") == nil)
ran(win, "OnHide")
check("the window hidden: the arrow too, and the menu", not arrow:IsShown() and not MarginToolsRouteMenu:IsShown() and MR.hidden())
check("the route goes on, its page shows it again", MR.running() == r and MR.word(r) == "Show route")
MR.update() MR.arrowCommand("on")
check("nothing brings the arrow back by itself", not arrow:IsShown())
ran(win, "OnShow")
check("the window back: the arrow too", arrow:IsShown() and not MR.hidden() and MR.word(r) == "Stop route")
MR.arrowCommand("off") ran(win, "OnHide") ran(win, "OnShow")
check("an arrow turned off stays off", not arrow:IsShown())
MR.arrowCommand("on")
ran(win, "OnHide") MR.stop() MR.start(r)
check("a route started again shows all of it", arrow:IsShown() and win:IsShown() and not MR.hidden())
ran(win, "OnHide") MR.press(r)
check("Show route opens the window", win:IsShown() and MR.running() == r)
item("Stop route")[3]()
check("stop stops, and closes the menu", MR.running() == nil and not MarginToolsRouteMenu:IsShown())
done()
