-- What's ready for you, on Plan (12/29/2026; arrows in its second row since 01/01/2027): each only when there's something, most gold
-- first, clicks that only open pages, right-click hides one for today.
dofile((arg[0]:match("^(.*)/") or ".") .. "/setup.lua")
local A = ROOT .. "/addon/MarginScanner/"
AuctionHouseFrame = nil
for _, f in ipairs({ "MarginHub", "MarginHubFan", "MarginHubPages", "MarginHubPlan", "MarginHubTrade", "MarginHubWhere", "MarginHubRaid", "MarginHubBags", "MarginHubNext", "MarginRaidList", "MarginRequests" }) do dofile(A .. f .. ".lua") end
fireAll("PLAYER_LOGIN")
local HB, d = MarginHub, MarginGold.db()
d.house, d.startDone = "1:113", true
MarginHouse.detected = "1:113"
C_Item.GetItemNameByID = function(id) return ({ [14342] = "Mooncloth", [14256] = "Felcloth", [13468] = "Black Lotus", [14047] = "Runecloth", [13463] = "Dreamfoil" })[id] end
C_Item.GetItemInfo = function(id) return C_Item.GetItemNameByID(tonumber(id)) end
local function plain(t) return (tostring(t or ""):gsub("|T[^|]*|t", ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
local function keys() local t = {} for _, l in ipairs((HB.nextLines())) do t[#t + 1] = l.key end return table.concat(t, " ") end
local empty = { sell = { total = 0 }, de = { total = 0 }, vendor = { total = 0 }, keep = { total = 0, list = 0, raid = 0 }, stacks = 0, total = 0 }
local ANS = empty
MarginBags.answers = function() return ANS end
MarginCooldowns.list = function() return {} end
check("nothing to do: no lines", keys() == "", keys())
HB.open("home")
local p = HB.pages.home.frame
local low = p.rows[2]
local function arrows(r) local t = {} for _, b in ipairs(r) do if b:IsShown() then t[#t + 1] = b.x.key end end return table.concat(t, " ") end
check("...and no such arrows", not arrows(low):find("next", 1, true), arrows(low))

-- a sale that has arrived, one that hasn't, and gold seen in the mailbox
local me = MarginBags.who()
local way = { { name = "Runecloth", gold = 50000, due = NOW - 7300 }, { name = "Dreamfoil", gold = 20000, due = NOW + 900 } }
MarginMail.onWay = function() return 70000, 2, 0, 0, way end
MarginUndercut.snapshot = function() return { at = NOW, mail = 30000, mailCount = 2, mailAt = NOW - 100, under = 0, list = {} } end
local l = HB.nextLines()
check("the mail: what arrived, not what's still on its way", #l == 1 and l[1].gold == 80000 and l[1].name == "Take 3 sales out of the mailbox" and l[1].mid == "waiting 2h", l[1] and l[1].name .. l[1].mid)
check("no button: the game's own Open All does that", l[1].act == nil and l[1].go == nil)
-- undercut
MarginUndercut.snapshot = function() return { at = NOW, under = 2, list = { { 13468, 1, 66400, 1 }, { 14047, 40, 520, 0 }, { 13463, 20, 4000, 1 } } } end
way = {}
l = HB.nextLines()
check("undercut: how many, which, what they're listed for", #l == 1 and l[1].name == "2 of your auctions are undercut" and l[1].gold == 66400 + 80000 and l[1].sub == "Black Lotus, Dreamfoil. Put them back up in three clicks", l[1].sub)
-- a ready cooldown, with and without its material
MarginCooldowns.list = function() return { { key = "mooncloth", name = "Mooncloth", me = true, ready = true, readyAt = NOW - 5 }, { key = "alchemy", name = "Transmute", me = false, ready = true, readyAt = 1 }, { key = "salt", name = "Salt Shaker", me = true, ready = false, readyAt = NOW + 50 } } end
MarginCooldowns.item = function(c) return c.key == "mooncloth" and 14342 or nil end
MarginRequests.matsOf = function(id) return id == 14342 and { many = 1, mats = { { 14256, 2 } } } or nil end
local have = 2 MarginShop.have = function() return have end
HB.yourCrafts = function() return { { "Mooncloth", 342500, "Tailoring", 250, 1, 14342 } } end
l = HB.nextLines()
check("yours that's ready, most gold first", l[1].key == "cd:mooncloth" and l[1].gold == 342500 and #l == 2, keys())
check("you have what it takes", l[1].sub == "your cooldown is ready, and you have the 2 Felcloth", l[1].sub)
have = 1
check("or what's missing", HB.nextLines()[1].sub == "your cooldown is ready, you need 1 Felcloth", HB.nextLines()[1].sub)
-- bags
ANS = { sell = { total = 453700, { id = 13463 }, { id = 14047 }, { id = 13468 }, { id = 14342 } }, de = { total = 28400, { id = 1 }, { id = 2 } }, vendor = { total = 0 }, keep = { total = 0 }, stacks = 9, total = 0 }
l = HB.nextLines()
check("things to post and to disenchant", keys() == "post cd:mooncloth under de", keys())
check("names what fits", l[1].sub:find("^Dreamfoil, Runecloth") and l[1].sub:find("more$"), l[1].sub)
ANS.sell.total = 9000
check("under a gold in all: not worth a line", not keys():find("post"), keys())
ANS.sell.total = 453700

-- on Plan
HB.refresh()
check("four arrows first, and what it all comes to", arrows(low):find("^nextpost nextcd:mooncloth nextunder nextde") ~= nil and plain(low.label:GetText()):find("ready for you") ~= nil, arrows(low) .. " / " .. plain(low.label:GetText()))
check("Your auctions after them only while there's room", not arrows(low):find("auctions") or #p.rows[2] >= 5)
local went HB.showSell = function() went = "sell" end
low[1].scripts.OnClick(low[1], "LeftButton")
check("a click opens its page", went == "sell")
low[1].scripts.OnEnter(low[1])   -- (the mock's timers run at once: the mouse has rested)
check("the mouse resting on one: it's the big answer, its number and a sentence", p.on == "nextpost" and plain(p.big.name:GetText()) == "Post 4 things" and plain(p.big.unit:GetText()) == "from your bags" and plain(p.big.line:GetText()):find("^Dreamfoil") ~= nil, plain(p.big.line:GetText()))
went = nil p.big.buttons[1].scripts.OnClick(p.big.buttons[1])
check("so does its button", went == "sell")
local cancels = 0 C_AuctionHouse = C_AuctionHouse or {} C_AuctionHouse.CancelAuction = function() cancels = cancels + 1 end
local row for _, b in ipairs(low) do if b.x and b.x.hide == "under" then row = b end end
row.scripts.OnClick(row, "LeftButton")
check("undercut: only opens Auctions", HB.current() == "auctions" and cancels == 0, HB.current())
HB.go("home")
low[1].scripts.OnClick(low[1], "RightButton")
check("right-click: gone for today", not keys():find("post") and not arrows(low):find("nextpost", 1, true), keys())
NOW = NOW + 86400
check("back tomorrow", keys():find("post") ~= nil, keys())
d.homeNext = false HB.refresh()
check("switched off: none of them", not arrows(low):find("next", 1, true), arrows(low))
d.homeNext = nil
d.startDone = nil d.start = nil
done()
