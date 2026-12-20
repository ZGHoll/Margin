-- Found in the last read through before 1.9.0 (12/19/2026): each of these went wrong once.
dofile((arg[0]:match("^(.*)/") or ".") .. "/setup.lua")
local UI, MS, SH = MarginUI, MarginSettings, MarginShare
fireAll("PLAYER_LOGIN")
local d = MarginGold.db()
d.house = "1:113"

-- Dungeons off during a run: it ends there, and nothing after it counts toward it
d.runs = {}
d.run = { i = "Deadmines", id = 36, start = time() - 1800, secs = 0, inAt = time() - 1800, items = {}, money = 500, loots = 3, size = 1 }
MS.setFeature("dungeons", false)
check("the run under way is closed", d.run == nil)
check("with its real time", #d.runs == 1 and d.runs[1].secs >= 1799 and d.runs[1].secs < 1860, d.runs[1] and d.runs[1].secs)
d.run = { i = "Deadmines", id = 36, start = time() - 120, secs = 0, inAt = time() - 120, items = {}, money = 5, loots = 1, size = 1 }
MarginGold.checkInstance()   -- off through a pasted code or another character's settings: the next zone change closes it
check("closed at the next zone change too", d.run == nil)
MS.setFeature("dungeons", true)

-- Auction house off: its windows don't come back at the next redraw
check("sell, buy and undercut on", MarginSellQueue.on() and MarginBuyQueue.on() and MarginUndercut.on())
MS.setFeature("ah", false)
check("all three off with the auction house", not MarginSellQueue.on() and not MarginBuyQueue.on() and not MarginUndercut.on())
MS.setFeature("ah", true)
check("and back", MarginSellQueue.on() and MarginBuyQueue.on() and MarginUndercut.on())

-- Gold per hour off closes its window and the session
MarginGold.show()
d.current = { start = time(), active = 60, zones = {}, items = {}, itemSrc = {}, by = {}, loots = 2, n = {}, money = 10, zone = "x", house = "avg" }
d.history = d.history or {}
MS.setFeature("gold", false)
check("gold window closed", not MarginToolsGold:IsShown())
check("session ended, kept in history", d.current == nil and #d.history >= 1)
MS.setFeature("gold", true)

-- "Got it" with the picks you already had leaves what you set by hand alone
MS.applyDoing({ gather = true })
check("Gather only: cooldowns stay on (their alerts are for everyone)", UI.on("cds"))
check("Gather only: crafting off", not UI.on("craft"))
UI.setFeature("craft", true) d.profHelp = nil d.startDone = nil
MarginHome.toggle()
local start = MarginHome.tiles().start
MarginHome.refresh()
start.got.scripts.OnClick(start.got)
check("Got it, same picks: your own changes stay", UI.on("craft") and d.profHelp ~= false)
d.doingOff = { ["feat:cds"] = true } UI.setFeature("cds", false)
MS.keepOn()
check("cooldowns turned off by an older pick come back", UI.on("cds"))

-- item names keep their colour, and the vendor price shows
local real = GetItemInfo
GetItemInfo = function(id) if id == 777 then return "Epic Thing", nil, 4, nil, nil, nil, nil, nil, nil, nil, 12345 end return real(id) end
check("an epic is purple", MarginItems.colored(777):find("a335ee", 1, true) ~= nil, MarginItems.colored(777))
MarginItems.showItem(777)
local facts = {}
for _, f in ipairs(MarginItems.frame().card.facts) do facts[#facts + 1] = tostring(f[1].text) end
check("Vendor line", table.concat(facts, "|"):find("Vendor", 1, true) ~= nil, table.concat(facts, "|"))
GetItemInfo = real

-- best dungeons: opening and closing the last row shows the whole list again
local all = {}
for i = 1, 12 do all[i] = { "Dungeon " .. i, 10000 * (20 - i), 5000, 30, "50-60", 5, 0, {} } end
MarginPrices.dungeons = MarginPrices.dungeons or {}
MarginPrices.dungeons["1:113"] = all
MarginHome.height = 900
MarginItems.showDungeons()
local v = MarginItems.frame()
check("first row first", tostring(v.rows[1].name.text):find("Dungeon 1|r", 1, true) ~= nil, v.rows[1].name.text)
v.rows[12].scripts.OnClick(v.rows[12])
check("the 12th opens at the top", tostring(v.rows[1].name.text):find("Dungeon 12", 1, true) ~= nil)
v.rows[1].scripts.OnClick(v.rows[1])
check("closed: from the first again", tostring(v.rows[1].name.text):find("Dungeon 1|r", 1, true) ~= nil and v.rows[12].shown, v.rows[1].name.text)
-- a short home window shows fewer rows and scrolls to the rest
MarginHome.height = 410
MarginItems.showDungeons()
local fit = MarginItems.fits()
check("fewer rows in a short window", fit < 15 and fit >= 8 and (fit >= 12 or not v.rows[fit + 1].shown), fit)
MarginHome.height = 300
MarginItems.showDungeons() MarginItems.scroll(-5)
check("scrolls to the last", tostring(v.rows[MarginItems.fits()].name.text):find("Dungeon 12", 1, true) ~= nil)

-- a pasted settings code can't bring unknown switches, or stop herbs and ore counting
d.sources = { gather = true, skin = true, fish = true, mobs = false }
local keep = d.homeTiles
d.homeTiles = { a1 = true, a2 = true, a3 = true, a4 = true, a5 = true, a6 = true, gold = true }
d.sources = { mobs = true }
local code = SH.encode({ homeTiles = d.homeTiles, sources = { mobs = true, evil = true }, features = { nonsense = false, de = false } })
d.homeTiles = keep d.sources = { gather = true, skin = true, fish = true, mobs = false }
local r = SH.read(code)
check("only real tiles", r and r.set.homeTiles.gold and not r.set.homeTiles.a1)
check("only real parts", r.set.features.de == false and r.set.features.nonsense == nil)
check("gathering still counts", r.set.sources.gather and r.set.sources.skin and r.set.sources.fish and r.set.sources.mobs and r.set.sources.evil == nil)
-- a shopping list with a silly number
check("a huge quantity is left out", MarginShop.parse("MARGIN1;buy=2589x" .. string.rep("9", 400)) == nil)
check("a real one isn't", MarginShop.parse("MARGIN1;buy=2589x20").buy[1][2] == 20)
done()
