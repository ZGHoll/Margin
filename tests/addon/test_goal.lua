-- A goal to save for, a tab in Gold (12/29/2026).
dofile((arg[0]:match("^(.*)/") or ".") .. "/setup.lua")
local A = ROOT .. "/addon/MarginScanner/"
AuctionHouseFrame = nil
for _, f in ipairs({ "MarginHub", "MarginHubFan", "MarginHubPages", "MarginHubPlan", "MarginHubTrade", "MarginHubWhere", "MarginHubRaid", "MarginRaidList", "MarginRequests", "MarginHubGoal", "MarginHubMoney" }) do dofile(A .. f .. ".lua") end
local MONEY = 3120000
GetMoney = function() return MONEY end
fireAll("PLAYER_LOGIN")
local HB, IT, GO, g = MarginHub, MarginItems, MarginGoal, MarginGold.db()
g.house, g.startDone, MarginHouse.detected = "1:113", true, "1:113"
local function plain(t) return (tostring(t or ""):gsub("|T[^|]*|t", ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end

-- an amount, as you'd type it
local P = GO.parse
check("amounts", P("1000") == 10000000 and P("1,000g") == 10000000 and P("1.5k") == 15000000 and P(" 40 gold") == 400000)
check("not amounts", not P("") and not P("a lot") and not P("0") and not P("-5") and not P("1e9") and not P("1.2.3") and not P("99999999") and not P("0.2") and not P(nil))

-- what you have: each character's own, noted as you play it
check("this character's gold is noted at login", type(g.purse) == "table" and next(g.purse) ~= nil and select(2, next(g.purse)) == 3120000)
g.purse["Bram Stone"] = 3000000
local have, n = GO.have()
check("all characters together", have == 6120000 and n == 2, have)
MONEY = 3130000 fireAll("PLAYER_MONEY")
check("money moved: noted", (GO.have()) == 6130000)
MONEY = 3120000 fireAll("PLAYER_MONEY")
MONEY = 0 fireAll("PLAYER_LOGIN") fireAll("PLAYER_LOGOUT")
check("0 at login or logout: not known yet, the last one stays", (GO.have()) == 6120000)
fireAll("PLAYER_MONEY")
check("really spent it all", (GO.have()) == 3000000)
MONEY = 3120000 fireAll("PLAYER_MONEY")
local secret = issecretvalue
issecretvalue = function() return true end MONEY = 5 GO.note() issecretvalue = secret MONEY = 3120000
check("a hidden amount is left alone", (GO.have()) == 6120000)

-- the week
local function day(i) return date("%Y-%m-%d", time() - i * 86400) end
g.ledger = {}
local days, pace = GO.week()
check("no ledger yet: no pace", pace == 0 and #days == 7 and days[7] == 0)
g.ledger = { [day(3)] = { Lina = { ah = 600000, vendor = -100000 }, Bram = { loot = 100000 } }, [day(1)] = { Lina = { ah = -200000 } }, [day(0)] = { Lina = { loot = 400000 } }, [day(9)] = { Lina = { loot = 99000000 } } }
days, pace = GO.week()
check("days add up, spent is minus, older ones left out", days[4] == 600000 and days[6] == -200000 and days[7] == 400000 and days[1] == 0)
check("a day on average since it started", pace == 200000, pace)

-- the quickest way
MarginPrices.dungeons = { ["1:113"] = { { "Low Place", 990000, 200000, 12, "10-15", 5, 0, {} }, { "Stratholme: Live", 845700, 460000, 33, "58-60", 5, 1, {} }, { "Scholomance", 700000, 400000, 34, "58-60", 5, 0, {} } } }
UnitLevel = function() return 60 end
local function R(id, zone, prof, sk, est) return { route = { id = id, zone = zone, prof = prof, skill = sk, map = 17 }, est = est } end
local herb, mine
MarginLoop.skill = function(prof) if prof == "Mining" then return mine end return herb end
MarginRoute.allRanked = function() return { R("pl", "Plaguelands", "Herbalism", 285, 400000), R("si", "Silithus", "Mining", 230, 390000), R("bl", "Blasted Lands", "Herbalism", 210, 344900), R("ha", "Hinterlands", "Herbalism", 205, 200000) } end
check("neither herbs nor ore: no route you couldn't farm", #GO.ways(3880000) == 1)
herb, mine = 250, 65
local w = GO.ways(3880000)
check("the best dungeon for your level, then the route", #w == 2 and w[1].name == "Stratholme: Live" and w[2].name:find("Blasted Lands", 1, true) ~= nil, w[1] and w[1].name)
check("hours for what's left", math.abs(w[1].hours - 3880000 / 845700) < 0.001)

-- the page
HB.open("goal") HB.refresh(true)
local p = HB.pages.goal.frame
check("no goal yet: the form, nothing else", p.form:IsShown() and not p.bar:IsShown() and not p.week:IsShown() and not p.quick:IsShown())
p.name:SetText("Epic |cffff0000mount") p.much:SetText("lots")
p.much.scripts.OnEnterPressed(p.much)
check("not a number: says so, keeps what you typed", g.goal == nil and p.form:IsShown() and p.wrong:GetText():find("How much", 1, true) ~= nil and p.much:GetText() == "lots")
p.much:SetText("1000") p.much.scripts.OnEnterPressed(p.much)
check("saved, no codes in the name", g.goal and g.goal[2] == 10000000 and not g.goal[1]:find("|", 1, true), g.goal and g.goal[1])
check("the page takes over", not p.form:IsShown() and p.bar:IsShown() and p.week:IsShown() and p.quick:IsShown())
check("how far: 61%, never rounded up", p.bar.pct:GetText() == "61%", p.bar.pct:GetText())
check("days at your pace", plain(p.h.under:GetText()):find("about 20 days", 1, true) ~= nil, p.h.under:GetText())
check("two ways there", #p.Q.data == 2 and plain(p.Q.data[1].mid) == "about 5 hours", p.Q.data[1] and p.Q.data[1].mid)
p.Q.data[1].go()
check("a way opens its page", HB.current() == "dungeon")
HB.open("goal")
p.change.scripts.OnClick(p.change)
check("Change goal: the form with what you had", p.form:IsShown() and p.much:GetText() == "1000")
p.much.scripts.OnEscapePressed(p.much)
check("Escape: nothing changed", not p.form:IsShown() and g.goal[2] == 10000000)
p.change.scripts.OnClick(p.change) p.much:SetText("7") p.change.scripts.OnClick(p.change)
check("Cancel: nothing changed", not p.form:IsShown() and g.goal[2] == 10000000 and p.change.text:GetText() == "Change goal")
p.change.scripts.OnClick(p.change) p.much:SetText("500") p.save.scripts.OnClick(p.save)
check("there: said, no way needed", g.goal[2] == 5000000 and p.bar.pct:GetText() == "100%" and plain(p.h.under:GetText()):find("you're there", 1, true) ~= nil and not p.quick:IsShown())
g.goal = { "Nearly", 6120001 } HB.refresh(true)
check("a copper short isn't there", p.bar.pct:GetText() == "99%")
g.goal, MONEY, g.purse = { "Far", 9999990000 }, 0, {} HB.refresh(true)
check("nothing yet: 0%, beside the bar", p.bar.pct:GetText() == "0%")
g.ledger = { [day(0)] = { Lina = { loot = -400000 } } } HB.refresh(true)
check("losing gold: no days promised", plain(p.h.under:GetText()) == "")
g.goal, g.ledger = { 1, "x" }, 5
HB.refresh(true)
check("a broken save: asks again", p.form:IsShown())
g.goal, g.ledger = { "Mount", 10000000 }, {}
HB.open("goal") p.hide.scripts.OnClick(p.hide)
check("Hide: the tab goes, you're on Gold", g.goalOn == false and HB.current() ~= "goal" and not HB.pages.goal.show())
g.goalOn = nil
check("Settings brings it back", HB.pages.goal.show() == true)
check("nothing it does shows an error", #(g.errors or {}) == 0, g.errors and g.errors[1] and tostring(g.errors[1].m or g.errors[1][1] or g.errors[1]))
done()
