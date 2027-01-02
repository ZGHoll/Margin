-- The window without boxes (Zach, 01/01/2027: "Build all ten"): Plan's one big answer, what moves and how it ends, the gold arrow,
-- pages with nothing on them, the picture behind the tracker, and all of it with animations off.
dofile((arg and arg[0] or ""):match("^(.*[/\\])") and (arg[0]:match("^(.*[/\\])") .. "setup.lua") or "tests/addon/setup.lua")
local A = (ROOT and ROOT .. "/addon/MarginScanner/") or ADDON
for _, f in ipairs({ "MarginHub", "MarginHubFan", "MarginHubPages", "MarginHubPlan", "MarginHubTrade", "MarginHubWhere", "MarginHubRaid", "MarginHubBags", "MarginHubNext", "MarginRaidList", "MarginRequests", "MarginWatch" }) do dofile(A .. f .. ".lua") end
local HB, UI = MarginHub, MarginUI
local d = MarginGold.db()
d.startDone, d.house = true, "1:113"
MarginHouse.detected = "1:113"
local function plain(t) return (tostring(t or ""):gsub("|T[^|]*|t", ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
local function errs(n) check(n, HB.lastError == nil, HB.lastError) HB.lastError = nil end
GetFileIDFromPath = function() return 1 end
MarginItems.reset()
local P = MarginPrices
local R = MarginRoutes[1]
P.dungeons = { ["1:113"] = { { "Stratholme: Live", 323900, 200000, 37, "58-60", 5, 1, { { "Righteous Orb", 213700 }, { "Runecloth", 110500 } } }, { "Ragefire Chasm", 12000, 5000, 20, "13-18", 5, 0, {} } } }
P.best = { ["1:113"] = { craft = { "Runecloth Bag", 5000, "Tailoring", 260, 1, 14046, 7000, 12000, { { 14047, "Runecloth", 5, 7000 } }, 1060 }, flip = { "Peacebloom", 900, 40, 1, 2447, 100, 200, 8, 3, 300 },
  dungeon = { "Stratholme: Live", 323900, 5, "58-60" }, route = { R.id, R.zone, R.prof, 130900, R.skill }, crafts = {}, flips = {} } }
P.hist = { ["1:113"] = "2447:120:14:60:1:1500:1400/1500/1600/1500/1400/1300/1500/1600/1700/1500" }
P.names = "2447^1^Peacebloom|14046^1^Runecloth Bag"
MarginItems.reset()
UnitLevel = function() return 60 end

-- ================ Plan: one answer
HB.toggle() HB.go("home") UI.finishTweens()
local F, p = MarginToolsHub, HB.pages.home.frame
errs("Plan opens")
local function arrows(r) local t = {} for _, b in ipairs(p.rows[r]) do if b:IsShown() then t[#t + 1] = b.x.key:match("^%a+") end end return table.concat(t, " ") end
check("most gold first, the top one is the answer", arrows(1) == "dungeon route craft flip" and p.on == "dungeon", arrows(1))
check("an answer says what it is in words", p.big.line:GetText():find("^5 players, level 58%-60, about 37 minutes a clear. Righteous Orb and Runecloth pay the most%.$") ~= nil, p.big.line:GetText())
check("behind the whole page: its own picture", p.bandArt ~= false and HB.pages.home.whole == true)
local craft = p.rows[1][3]
craft.scripts.OnEnter(craft) UI.finishTweens()
check("the mouse on another: it takes its place, all of it", p.on:find("^craft") ~= nil and plain(p.big.name:GetText()) == "Runecloth Bag" and plain(p.big.unit:GetText()) == "profit each" and p.big.line:GetText():find("About 106 sell a day", 1, true) ~= nil, p.big.line:GetText())
check("the heading goes with it", p.title:GetText() == "Best craft at " .. HB.market() .. " right now" and plain(p.rows[1][1].value:GetText()):find("/hr$") ~= nil and plain(craft.value:GetText()):find("each$") ~= nil, p.title:GetText())
check("two buttons, side by side", p.big.buttons[1]:IsShown() and p.big.buttons[2]:IsShown() and p.big.buttons[2].word == "Add to list")
p.big.buttons[2].scripts.OnClick(p.big.buttons[2])
check("the second puts it on the list", MarginShop.list() ~= nil or #MarginShop.toCraft() > 0)
HB.refresh()
check("a redraw keeps the one you were reading", p.on:find("^craft") ~= nil, p.on)
craft.scripts.OnLeave(craft)
do   -- a route: its map fills the page behind it, nothing outside, and its words
  local layers, files, seen = C_Map.GetMapArtLayers, C_Map.GetMapArtLayerTextures, C_MapExplorationInfo
  C_Map.GetMapArtLayers = function() return { { tileWidth = 256, tileHeight = 256, layerWidth = 1002, layerHeight = 668 } } end
  C_Map.GetMapArtLayerTextures = function() local t = {} for i = 1, 12 do t[i] = 1000 + i end return t end
  C_MapExplorationInfo = { GetExploredMapTextures = function() return { { textureWidth = 300, textureHeight = 200, offsetX = 350, offsetY = 230, fileDataIDs = { 2001, 2002 } } } end }
  local c, made = CreateFrame("Frame"), {}
  local was = c.CreateTexture
  c.CreateTexture = function(...) local t = was(...) made[#made + 1] = t t.SetSize = function(s, w, h) s.W, s.H = w, h end t.SetTexCoord = function(s, a, b, e, f) s.u = { a, b, e, f } end t.SetTexture = function(s, f) s.file = f end return t end
  local draw = HB.zoneArt(c, 0, 858, false, 458)
  check("a zone's map draws", draw(R.map, R, 1.25) == true)
  local area, out, own = 0, 0, 0
  for _, t in ipairs(made) do
    local x, y = t.point[2], t.point[3]
    if x < -0.01 or y > 0.01 or x + t.W > 858.01 or -y + t.H > 458.01 then out = out + 1 end
    if t.u[1] < 0 or t.u[2] > 1.001 or t.u[3] < 0 or t.u[4] > 1.001 then out = out + 1 end
    if (t.file or 0) > 2000 then own = own + 1 else area = area + t.W * t.H end
  end
  check("it fills the page", math.abs(area - 858 * 458) < 5, area)
  check("nothing outside it, what you've explored on it", #made > 0 and out == 0 and own > 0, out .. " " .. own)
  local n = #made
  draw(R.map, R, 1.25)
  check("drawn once", #made == n)
  C_Map.GetMapArtLayers, C_Map.GetMapArtLayerTextures, C_MapExplorationInfo = layers, files, seen
  local b = p.rows[1][2]
  b.scripts.OnEnter(b)
  check("a route's words and its two buttons", p.big.line:GetText():find("minute loop") ~= nil and p.big.buttons[1].word == "See the loop" and p.big.buttons[2].word == "Start route" and p.bandRoute ~= false, p.big.line:GetText())
  b.scripts.OnLeave(b)
end
do   -- level 15: a dungeon for level 15 isn't claimed to be "most", but the empty page suggests it
  UnitLevel = function() return 15 end
  check("the best dungeon for your level", HB.fitting()[1] == "Ragefire Chasm")
  UnitLevel = function() return 60 end
  check("...and at 60", HB.fitting()[1] == "Stratholme: Live")
end
do   -- no house, no prices
  local keep, P0 = d.house, P.best
  d.house, MarginHouse.detected = nil, nil
  HB.refresh(true)
  check("no auction house yet: it says what to do", plain(p.big.name:GetText()) == "Pick your auction house" and p.big.buttons[1].word == "Pick yours", plain(p.big.name:GetText()))
  p.big.buttons[1].scripts.OnClick(p.big.buttons[1])
  check("its button opens them", HB.current() == "house", HB.current())
  d.house, MarginHouse.detected = keep, "1:113"
  P.best = {} HB.go("home") HB.refresh(true)
  check("no prices for it: says so, no button", p.on == "none" or p.rows[2][1]:IsShown(), p.on)
  P.best = P0 HB.refresh(true)
  errs("without prices")
end
do   -- the folded bar says what Plan does
  p.rows[1][1].scripts.OnEnter(p.rows[1][1]) p.rows[1][1].scripts.OnLeave(p.rows[1][1])
  check("the bar has the big answer", HB.picked and plain(HB.picked.name) == "Stratholme: Live", HB.picked and HB.picked.name)
  HB.fold(true, true) errs("folded on Plan") HB.fold(false, true) UI.finishTweens()
end

-- ================ what moves, and where it ends
d.fade = nil
local seen = {}   -- (the mock keeps no alpha: this does)
local function watched(f) if not seen[f] then seen[f] = 1 f.SetAlpha = function(_, a) seen[f] = a end end return seen[f] end
for _, k in ipairs({ "market", "crafts", "gold", "flips", "home" }) do HB.go(k) watched(HB.pages[k].frame) end watched(p.big)
HB.go("market") UI.finishTweens()
local M = HB.pages.market.frame
check("a page that came in stands where it belongs, all there", watched(M) == 1 and M.point[2] == 0, watched(M))
HB.go("home") HB.go("market") HB.go("crafts") UI.finishTweens()
check("clicked on quickly: only the last one is on, whole", HB.pages.crafts.frame:IsShown() and not M:IsShown() and watched(HB.pages.crafts.frame) == 1)
HB.go("all") UI.finishTweens()
local panel
for _, b in ipairs(HB.pages.all.frame.panels) do if b.key == "prices" then panel = b end end
panel.scripts.OnClick(panel)
check("a section grows out of its picture first", HB.growing == true and HB.current() == "all")
HB.go("gold")
check("somewhere else meanwhile: that wins, and the picture is gone", HB.growing == false and HB.current() == "gold" and not F.grow:IsShown(), HB.current())
UI.finishTweens()
check("...for good", HB.current() == "gold")
HB.go("all") panel.scripts.OnClick(panel) UI.finishTweens()
check("left alone: the page is there and the picture gone", HB.tabOf(HB.current()).section == "prices" and not F.grow:IsShown() and watched(HB.pages[HB.current()].frame) == 1, HB.current())
-- a list: the bar glides to the row you're on, the list glides under the wheel
HB.go("market") UI.finishTweens()
local L = M.L
local many = {}
for i = 1, 40 do many[i] = { icon = 1, item = i, name = "Thing " .. i, value = "1", go = function() end } end
L.set(many)
L.rows[3].scripts.OnEnter(L.rows[3]) UI.finishTweens()
check("the bar is on the row under the mouse", L.lit == 3 and L.hi:IsShown() and L.hiY == -L.top - 2 * L.high, tostring(L.hiY))
L.rows[3].scripts.OnLeave(L.rows[3])
-- what you add shows where it landed
MarginShop.clear() HB.refresh() UI.finishTweens()
local clock = GetTime() + 5 GetTime = function() return clock end   -- (the mock's own stands still)
MarginShop.addTable({ make = {}, buy = { { 2447, 5 }, { 13463, 9 } } })
HB.refresh()
check("added: Buy & sell turns gold and says how many", F.gold and F.gold:IsShown() and F.gold.text:GetText() == "2 to buy", F.gold and F.gold.text:GetText())
UI.finishTweens()
check("...for a moment", not F.gold:IsShown())
HB.refresh()
check("a redraw says nothing again", not F.gold:IsShown())
-- the mouse's back button
HB.go("market") HB.go("crafts") UI.finishTweens()
local over = true
F.IsMouseOver = function() return over end
F.mouse.scripts.OnEvent(F.mouse, "GLOBAL_MOUSE_UP", "LeftButton")
check("other buttons: nothing", HB.current() == "crafts")
over = false F.mouse.scripts.OnEvent(F.mouse, "GLOBAL_MOUSE_UP", "Button4")
check("not over the window: nothing (the game's own)", HB.current() == "crafts")
over = true F.mouse.scripts.OnEvent(F.mouse, "GLOBAL_MOUSE_UP", "Button4")
check("its back button goes back a page", HB.current() == "market", HB.current())
-- animations off: the same places, at once
d.fade = false
HB.go("all") panel.scripts.OnClick(panel)
check("animations off: straight to the page", HB.tabOf(HB.current()).section == "prices" and not HB.growing and watched(HB.pages[HB.current()].frame) == 1)
HB.go("home") local b = p.rows[1][1] b.scripts.OnEnter(b) b.scripts.OnLeave(b)
check("...the answer too", watched(p.big) == 1)
d.fade = nil
errs("moving about")

-- ================ nothing there yet
d.runs, d.run, d.nodes = {}, nil, {}
MarginShop.clear() MarginShop.undo = nil
local function empty(key) HB.open(key) UI.finishTweens() errs("empty: " .. key) return HB.pages[key].frame.none end
local n = empty("runs")
check("no runs: what to do, and the best one for you", n:IsShown() and n.title:GetText() == "No runs yet" and plain(n.name:GetText()) == "Stratholme: Live" and n.buttons[1].word == "See its drops")
n.buttons[1].scripts.OnClick(n.buttons[1]) check("its button goes there", HB.current() == "dungeon")
d.runs = { { i = "Stratholme", w = "Stratholme: Live", secs = 2300, clear = 2240, value = 210000, start = time() - 5000, b = {} } }
HB.open("runs")
do
  local p, pic = HB.pages.runs.frame, MarginItems.art("Stratholme: Live")
  check("one run: the page as it is, its dungeon behind it", not n:IsShown() and p.big:IsShown() and pic ~= nil and p.bandArt == pic, tostring(p.bandArt))
  check("...and its card is no box: no picture of its own, no fill until the mouse is on it", not rawget(p.big, "over") and p.big.pic == false)
  p.big.scripts.OnEnter(p.big) check("the mouse lights it", p.big.over == true)
  p.big.scripts.OnLeave(p.big) check("...and off again", p.big.over == false)
end
n = empty("nodes")
check("no spots yet: said, no pickers over nothing", n:IsShown() and n.title:GetText() == "No spots yet" and not HB.pages.nodes.frame.kinds[1]:IsShown())
d.nodes = { "1411,0.5,0.5,2447," .. time() }
HB.open("nodes")
check("the first spot: the list", not n:IsShown() and HB.pages.nodes.frame.box:IsShown() and HB.pages.nodes.frame.kinds[1]:IsShown())
n = empty("list")
local lp = HB.pages.list.frame
check("an empty list: one thing to read, nothing behind it", n:IsShown() and not lp.buy:IsShown() and not lp.have:IsShown() and not lp.h.name:IsShown() and n.buttons[2].word == "Paste a list", n.buttons[2].word)
MarginShop.addTable({ make = {}, buy = { { 2447, 5 } } })
HB.refresh()
check("something on it: the list again", not n:IsShown() and lp.buy:IsShown() and lp.have:IsShown() and lp.h.name:IsShown() and lp.paste:IsShown())
MarginShop.clear() HB.refresh()
check("cleared: still undone from here", n:IsShown() and lp.clear:IsShown() and not lp.buy:IsShown())

-- ================ every rarity in the softer colours, one place
check("green, blue and purple as on the website", UI.QUALITY[2] == "|cff76cf80" and UI.QUALITY[3] == "|cff7fb0ee" and UI.QUALITY[4] == "|cffc39aec" and math.abs(UI.RARITY[4].b - 0xec / 255) < 0.001)
do
  local bad = {}
  for _, f in ipairs({ "MarginBank", "MarginDEQueue", "MarginDisenchant", "MarginGold", "MarginHome", "MarginHubBags", "MarginHubLevel", "MarginHubPages", "MarginItems", "MarginProfession", "MarginRun", "MarginSellQueue" }) do
    local h = io.open(A .. f .. ".lua") local s = h:read("a") h:close()
    if s:find("ITEM_QUALITY_COLORS") or s:find("a335ee") or s:find("0070dd") or s:find("1eff00") then bad[#bad + 1] = f end
  end
  check("none of the game's own left", #bad == 0, table.concat(bad, " "))
end
done()
