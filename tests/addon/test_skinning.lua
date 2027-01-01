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

-- a route code from the website: the same place, or the nearest one when it moved a little since; never another's
do
  local m, x, y = fs.id:match("^(%d+)%-s(%d%d)(%d%d)$")
  check("a code says where", m ~= nil and #fs.id == 10, fs.id)
  check("its own", MR.byId(fs.id) == fs and MR.byId(fs.id:upper()) == fs)
  check("moved a little: still it", MR.byId(string.format("%s-s%02d%02d", m, x + 3, y - 2)) == fs)
  local far = MR.byId(string.format("%s-s%02d%02d", m, (x + 50) % 100, (y + 50) % 100))
  check("half a map away: not that one", far ~= fs)
  check("another zone, or nothing: nothing", MR.byId("9999-s5050") == nil and MR.byId(nil) == nil and MR.byId("herbs") == nil and MR.byId("1452-s5") == nil)
  check("a herb route's code as before", MR.byId("1411-h") ~= nil and MR.byId("1411-h").prof == "Herbalism")
end

-- what sells less in a day than an hour gives (the price file's skinSold): that much at its price, the rest at a vendor's
do
  local kodo for _, r in ipairs(grounds) do if r.zone == "Mulgore" and r.what == "Kodos" then kodo = r end end
  local keep, had, was, h = MarginPrices.prices, MarginPrices.skinSold, d.house, "1:1"
  d.house = h
  local function with(sold, prices)
    MarginPrices.prices = { [h] = prices or { [4779] = 20000 } }   -- (a grey tooth somebody listed at 2g)
    MarginPrices.skinSold = sold and { [h] = sold } or nil
    local s, o = SK.each(kodo)
    return o * kodo.fn, s * kodo.fn
  end
  local all, none, some = with(nil), with("4779:0"), with("4779:2")
  check("one listed at a silly price: an hour of skinning isn't worth it", all > 30000 and none < 5000, all .. " " .. none)
  check("two sell a day: two count", math.abs((some - none) - 2 * (20000 * (1 - MT.cutFor(h)) - 13)) < 2, some - none)
  check("sells every day: nothing taken off", with("999:0") == all and with("4779:9999") == all)
  local id = SK.gives(kodo)[1][1]
  local _, skins = with(nil, { [id] = 1000 })
  local _, fewer = with(id .. ":1", { [id] = 1000 })
  check("a skin nobody buys counts less too, in the list of what one gives as well", fewer < skins and math.abs(SK.gives(kodo)[1][3] * kodo.fn - fewer) < 1, skins .. " " .. fewer)
  -- today's price a fortune over its usual one: it counts as the usual one
  local normal = MarginAuction.normal
  MarginAuction.normal = function(id) if id == 4779 then return 200, "good" end end
  local hoped = with(nil)
  MarginAuction.normal = function(id) if id == 4779 then return 4000, "good" end end
  local dear = with(nil)
  MarginAuction.normal = normal
  check("100 times its usual price today: the usual one counts; 5 times: today's", hoped < all / 20 and dear == all, hoped .. " " .. dear .. " " .. all)
  MarginPrices.prices, MarginPrices.skinSold, d.house = keep, had, was
  check("back as it was", select(1, SK.each(fs)) == skin)
end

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
check("however many: an upload replaces the one before, so none may be missing", #SK.codeLines() == 500)

-- ---- what a fresh reader found (12/29/2026)
-- a second corpse looted right after a skin is its own, and can still be skinned
d.skins = {}
local A2, B2 = "Creature-0-3110-1-55-7431-0000A", "Creature-0-3110-1-55-7431-0000B"
do local t = GetTime GetTime = function() return t() + 60 end end
cast() leather(A2, 1) open()
links = { { "|cffffffff|Hitem:12208::::|h[Tender Wolf Meat]|h|r", 1, "Tender Wolf Meat", B2 } } open()
check("meat from the next corpse isn't a skin", #d.skins == 1, #d.skins)
cast() leather(B2, 3) open()
check("and that corpse's own skin is saved after it", #d.skins == 2 and d.skins[2]:find("8170*3", 1, true) ~= nil, d.skins[2])
-- values the game hides
issecretvalue = function(v) return v == B2 .. "x" or v == 57 end
cast() leather(B2 .. "x", 1) open()
check("a hidden corpse is left alone", #d.skins == 2)
target = "Creature-0-3110-1-55-7431-0000C"
cast() leather(target, 1) open()
check("a hidden level is saved as none", #d.skins == 3 and d.skins[3]:find(",7431,0,", 1, true) ~= nil, d.skins[3])
issecretvalue = nil
-- added one by one, or read all at once: the same
d.skins = {}
for i = 1, 40 do
  d.skins[#d.skins + 1] = string.format("%d,%.1f,%.1f,7431,57,%d,8170*1", map, spot[1], spot[2], base + i * 60)
  SK.pace(fs)
end
check("your pace after each new skin", SK.pace(fs) == 60, SK.pace(fs))

-- ---- one ground's page
for _, f in ipairs({ "MarginHub", "MarginHubPages", "MarginHubRaid", "MarginRaidList", "MarginRequests" }) do dofile(ROOT .. "/addon/MarginScanner/" .. f .. ".lua") end
local HB = MarginHub
SKILLS = { { "Skinning", 300 } }
local function page(r)
  HB.open("route", r.id) HB.refresh(true)
  check("the page opens without an error", HB.lastError == nil, HB.lastError)
  HB.lastError = nil
  return HB.pages.route.frame
end
local function plain(t) return (tostring(t:GetText()):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
local p = page(fs)
check("the page says your own pace, not the estimate", plain(p.h.under):find("you skin 60 an hour here", 1, true) ~= nil and plain(p.pace) == "By your own pace here.", plain(p.h.under))
d.skins = {}
p = page(fs)
check("without skins it says it's an estimate, and what changes that", plain(p.pace):find("After 20 skins", 1, true) ~= nil)
d.nodeLog = false p = page(fs)
check("Share with Margin off: no promise it can't keep", plain(p.pace) == "The pace is an estimate.", plain(p.pace))
d.nodeLog = true
SKILLS = { { "Skinning", 200 } }
p = page(fs)
check("not for your skill yet: what it will be, and when it opens", plain(p.hint) == "Opens at Skinning " .. fs.skill and #LP.plan(fs).pts > 0, plain(p.hint))
SKILLS = { { "Skinning", 300 } }
local lots for _, r in ipairs(grounds) do if #LP.kinds(r) > 6 then lots = r break end end
p = page(lots)
check("more beasts than lines: the last says how many more", plain(p.kinds[6].name) == "and " .. #LP.kinds(lots) - 5 .. " more" and not p.kinds[6].kind and not p.kinds[7]:IsShown(), plain(p.kinds[6].name))
check("the map is closer on a ground", p.map.view[3] > 1)
local herb for _, r in ipairs(MarginRoutes) do if r.prof == "Herbalism" then herb = r break end end
p = page(herb)
check("a herb route after it is as it always was", p.map.view[3] == 1 and plain(p.focus.label) == "FOCUS" and not p.gh:IsShown() and not p.pace:IsShown() and not p.gives[1]:IsShown() and p.kinds[1].tick:IsShown() ~= false)
check("a small shape on a closer map counts as a shape", LP.avoidShape(map, { 50, 50, 50.6, 50, 50.6, 50.6, 50, 50.6 }, 3.6) == true and LP.avoidShape(map, { 50, 50, 50.6, 50, 50.6, 50.6, 50, 50.6 }) == false)
LP.clearAvoided(map)

-- ---- a German game
LP.skinWord = "K\195\188rschnerei"
SKILLS = { { "K\195\188rschnerei", 300 } }
check("Skinning in the game's own language", LP.skill("Skinning") == 300 and profs(MR.routesHere()):find("^Skinning") ~= nil)
LP.skinWord = nil
MR.stop()
done()
