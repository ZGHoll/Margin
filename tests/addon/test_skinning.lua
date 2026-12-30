-- 12/29/2026: skinning in Gathering ("We need to add skinning."): hunting grounds among the routes, what a beast is worth,
-- your own pace, the skins you take and what of them goes into an upload code.
dofile((arg[0]:match("^(.*)/") or ".") .. "/setup.lua")
fireAll("PLAYER_LOGIN")
C_Map.GetWorldPosFromMapPos = function(m, v) return 1, { x = v.x * 4000, y = v.y * 6000 } end
GetPlayerFacing = function() return nil end
local LP, MR, SK, MT = MarginLoop, MarginRoute, MarginSkins, MarginGold
local d = MarginScannerDB.gold
d.autoshow = false
local SKILLS = {}
GetNumSkillLines = function() return #SKILLS end
GetSkillLineInfo = function(i) return SKILLS[i][1], false, false, SKILLS[i][2], 0, 0, 300 end
local grounds, herbs = {}, 0
for _, r in ipairs(MarginRoutes) do if SK.is(r) then grounds[#grounds + 1] = r elseif r.prof == "Herbalism" then herbs = herbs + 1 end end
check("the grounds are among the routes, the herbs still there", #grounds >= 90 and herbs > 20, #grounds)
check("no herb or vein took a beast's number", #MarginRouteNodes < 1000 and MarginRouteNodes[1001] ~= nil)
check("skill for a level", SK.skillFor(5) == 1 and SK.skillFor(10) == 1 and SK.skillFor(15) == 50 and SK.skillFor(20) == 100 and SK.skillFor(60) == 300)

-- ---- every ground makes a loop, has a price and says where it is
local bad
for _, r in ipairs(grounds) do
  local ks = LP.kinds(r)
  local plan = LP.build(r, {})
  if not (plan and #plan.pts >= 6 and #ks > 0 and MR.estimate(r) > 0 and #SK.spots(r) > 5 and r.skill > 0 and SK.gives(r)[1]) then bad = r.id end
end
check("every ground: a loop, beasts, spots, gold", not bad, bad)
local fs for _, r in ipairs(grounds) do if r.zone == "Winterspring" and r.what == "Frostsabers" then fs = r end end
check("Frostsabers in Winterspring", fs ~= nil and SK.levels(fs) == "level 55 to 60" and MR.wordOf(fs) == "frostsabers")
local sum = 0 for _, k in ipairs(LP.kinds(fs)) do sum = sum + k.share end
check("who lives there adds up", math.abs(sum - 1) < 1e-6, sum)
check("whole gold from a gold up, silver under it", SK.round(276543) == 280000 and SK.round(12345) == 10000 and SK.round(4567) == 4600)

-- ---- gold: what a skin gives and what it drops itself, never under what a vendor pays
local h = d.house
local skin, own = SK.each(fs)
local mins, nph = MR.info(fs)
check("the estimate is beasts an hour times one of them", MR.estimate(fs) == SK.round(nph * (skin + own)), MR.estimate(fs))
check("a loop's minutes, where a route's are read", fs.mins == fs.fm)
check("minutes and beasts are the ground's own", mins == fs.fm and nph == fs.fn)
local vendorOnly = 0
do
  local keep = MarginPrices.prices
  local normal = MarginAuction.normal
  MarginPrices.prices, MarginAuction.normal = {}, function() end
  local s, o = SK.each(fs)
  check("without auction prices: only what a vendor pays for its own drops", s == 0 and o > 0, s .. " " .. o)
  vendorOnly = o
  MarginPrices.prices, MarginAuction.normal = keep, normal
end
check("prices back: worth more again", select(1, SK.each(fs)) == skin and own >= vendorOnly)

-- ---- ticking beasts and the areas you avoid, like a herb route
local first = LP.kinds(fs)[1]
LP.pick(fs, "focus", { [first.name] = true })
local plan = LP.plan(fs)
check("a ticked beast: only its stops, its own gold", plan and #plan.pts > 0 and plan.by[first.node] == 1, plan and #plan.pts)
local m2, n2 = MR.info(fs)
check("fewer beasts an hour with only one kind", n2 > 0 and n2 < nph, n2)
LP.pick(fs, "focus", nil)
check("everything again", select(2, MR.info(fs)) == nph)

-- ---- only for skinners, unless you ask
local map = fs.map
C_Map.GetBestMapForUnit = function() return map end
local at = { x = 0.5, y = 0.5 }
C_Map.GetPlayerMapPosition = function() return { GetXY = function() return at.x, at.y end, x = at.x, y = at.y } end
SKILLS = { { "Herbalism", 300 } }
local function profs(list) local o = {} for _, x in ipairs(list) do o[#o + 1] = x.route.prof end return table.concat(o, ",") end
check("a herbalist sees no hunting grounds in this zone", not profs(MR.routesHere()):find("Skinning"), profs(MR.routesHere()))
check("asked for, they're there", profs(MR.routesHere(true)):find("Skinning") ~= nil)
SKILLS = { { "Skinning", 300 } }
check("a skinner gets them first", profs(MR.routesHere()):find("^Skinning,Skinning") ~= nil, profs(MR.routesHere()))

-- ---- a run
MR.start(fs, true)
check("the route runs", MR.running() == fs and MR.nearYards() < 60, MR.nearYards())
local opts = MR.menuItems()
check("a running ground has a menu without Short or Full", #opts >= 5 and not opts[5][1]:find("loop"), opts[5] and opts[5][1])
check("the other route has a name", MR.wordOf(MR.nextRoute()) ~= "" and MR.nextRoute() ~= fs)

-- ---- the skins you take
local links = {}
GetNumLootItems = function() return #links end
GetLootSlotLink = function(i) return links[i][1] end
GetLootSlotInfo = function(i) return nil, links[i][3] or "x", links[i][2], nil, 1 end
GetLootSourceInfo = function(i) return links[i][4], links[i][2] end
local function open() fireAll("LOOT_READY") fireAll("LOOT_OPENED") fireAll("LOOT_CLOSED") end
local function cast() fireAll("UNIT_SPELLCAST_SUCCEEDED", "player", "cast", 8613) end
local target
UnitGUID = function(u) return u == "target" and target or nil end
UnitLevel = function() return 57 end
local function leather(guid, n) links = { { "|cffffffff|Hitem:8170::::|h[Rugged Leather]|h|r", n, "Rugged Leather", guid } } end
local BEAR = "Creature-0-3110-1-55-7431-00001"
d.skins = nil
local spot = LP.stops(fs)[1]
at = { x = spot[1] / 100, y = spot[2] / 100 }
target = BEAR
cast() leather(BEAR, 2) open()
check("a skin is saved: where, which beast, its level, what it gave", d.skins and #d.skins == 1 and d.skins[1]:match("^" .. map .. ",[%d.]+,[%d.]+,7431,57,%d+,8170%*2$") ~= nil, d.skins and d.skins[1])
open()
check("the same corpse opened again isn't another", #d.skins == 1)
do local t = GetTime GetTime = function() return t() + 60 end end
leather("Creature-0-3110-1-55-7431-00002", 1) open()
check("leather that's only loot isn't a skin", #d.skins == 1, #d.skins)
IsInInstance = function() return true, "party" end
cast() leather("Creature-0-3110-1-55-7431-00003", 1) open()
check("in a dungeon nothing is saved", #d.skins == 1)
IsInInstance = function() return false, "none" end
d.nodeLog = false
cast() leather("Creature-0-3110-1-55-7431-00004", 1) open()
check("Share with Margin off: not saved, nothing for a code", #d.skins == 1 and SK.codeLines() == nil)
d.nodeLog = true
issecretvalue = function(v) return v == "hidden" end
SK.looted("hidden")
check("a hidden creature is left alone", #d.skins == 1)
issecretvalue = nil
check("no name in what's saved", not d.skins[1]:find("%a"), d.skins[1])

-- ---- your own pace after 20
local base = time() - 86400
d.skins = {}
for i = 1, 19 do d.skins[i] = string.format("%d,%.1f,%.1f,7431,57,%d,8170*1", map, spot[1], spot[2], base + i * 30) end
check("19 skins: still the estimate", SK.pace(fs) == nil and select(2, MR.info(fs)) == fs.fn)
d.skins[20] = string.format("%d,%.1f,%.1f,7431,57,%d,8170*1", map, spot[1], spot[2], base + 20 * 30)
local mine, count = SK.pace(fs)
check("20: your pace, one each 30 seconds", mine == 120 and count == 20, mine)
check("and the page's numbers go by it", select(2, MR.info(fs)) == 120 and math.abs(MR.info(fs) - fs.fm * fs.fn / 120) < 1e-6, MR.info(fs))
for i = 21, 30 do d.skins[i] = string.format("%d,%.1f,%.1f,7431,57,%d,8170*1", map, spot[1], spot[2], base + 7200 + (i - 20) * 30) end
LP.pick(fs, "focus", { [first.name] = true })
check("one beast ticked: still fewer an hour, at your speed", math.abs(select(2, MR.info(fs)) - n2 * 120 / fs.fn) < 1e-6 and select(2, MR.info(fs)) < 120, select(2, MR.info(fs)))
LP.pick(fs, "focus", nil)
check("a two hour break isn't hunting time", SK.pace(fs) == 120, SK.pace(fs))
local far = nil for _, r in ipairs(grounds) do if r.map == map and r ~= fs and r.what == "Bears" then far = r end end
check("another ground of the zone keeps its estimate", far and SK.pace(far) == nil)
d.skins[31] = "broken" d.skins[32] = "1,2"
check("a broken line does nothing", SK.pace(fs) == 120)
check("a code carries the good ones", #SK.codeLines() == 30, #SK.codeLines())
for i = 1, 500 do d.skins[i] = string.format("%d,50.0,50.0,7431,57,%d,8170*1", map, base + i) end
check("and only the newest 400", #SK.codeLines() == 400 and SK.codeLines()[400] == d.skins[500])
MR.stop()
done()
