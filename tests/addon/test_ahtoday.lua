-- Today's AH Ledger (12/28/2026): what every change of gold at the auction house was for, and that it adds up to the copper.
dofile((arg[0]:match("^(.*)/") or ".") .. "/setup.lua")
C_AuctionHouse = C_AuctionHouse or {}
local AH = C_AuctionHouse
local depositEach, cancelCost, info = 250, 0, {}
AH.StartCommoditiesPurchase = function() end
AH.ConfirmCommoditiesPurchase = function() end
AH.PlaceBid = function() end
AH.PostItem = function() return false end
AH.ConfirmPostItem = function() end
AH.PostCommodity = function() return false end
AH.ConfirmPostCommodity = function() end
AH.CancelAuction = function() end
AH.CalculateItemDeposit = function() return depositEach end
AH.CalculateCommodityDeposit = function(_, _, n) return depositEach and depositEach * n end
AH.GetCancelCost = function() return cancelCost end
AH.GetAuctionInfoByID = function(id) return info[id] end
C_Item.GetItemID = function() return 2589 end
-- the ledger again, now that there's something to hook (setup's own copy stops listening)
hooksecurefunc = function(t, name, fn)
  if type(t) == "string" then return end
  local old = t[name]
  t[name] = function(...) local a, b = old(...) fn(...) return a, b end
end
for _, f in ipairs(FRAMES) do
  local sc = rawget(f, "scripts")
  if sc and sc.OnEvent and debug.getinfo(sc.OnEvent, "S").source:find("MarginLedger.lua", 1, true) then sc.OnEvent = nil end
end
dofile(ROOT .. "/addon/MarginScanner/MarginLedger.lua")
local LG, now = MarginLedger, 1000
MONEY = 1000000
GetMoney = function() return MONEY end
GetTime = function() return now end
local function gain(c) MONEY = MONEY + c fireAll("PLAYER_MONEY") end
fireAll("PLAYER_LOGIN")
local d = MarginGold.db()
d.ledger, d.ahToday, d.ledgerOn = nil, nil, nil
local function line(kind, id) for _, x in ipairs(d.ahToday and d.ahToday.list or {}) do if x.k == kind and x.i == id then return x end end end
local function adds()   -- the lines against the ledger's own totals
  local t, up, down = LG.ahToday(), 0, 0
  for _, x in ipairs(t.sold) do up = up + x.g end
  for _, l in ipairs({ t.bought, t.fees }) do for _, x in ipairs(l) do down = down - x.g end end
  return t.earned == up + t.soldBefore and t.spent == down + t.boughtBefore, t.earned .. "=" .. up .. "+" .. t.soldBefore .. " " .. t.spent .. "=" .. down .. "+" .. t.boughtBefore
end

local t = LG.ahToday()
check("nothing yet", t.earned == 0 and t.spent == 0 and t.chars == 0 and #t.sold == 0)
fireAll("AUCTION_HOUSE_SHOW")
-- a stack of cloth: the house says what it comes to, then takes it
AH.StartCommoditiesPurchase(2589, 40) fireAll("COMMODITY_PRICE_UPDATED", 50, 2000)
AH.ConfirmCommoditiesPurchase(2589, 40) gain(-2000)
check("bought a stack: its item, how many, what it cost", line("buy", 2589) and line("buy", 2589).q == 40 and line("buy", 2589).g == -2000)
AH.StartCommoditiesPurchase(2589, 10) fireAll("COMMODITY_PRICE_UPDATED", 60, 600) AH.ConfirmCommoditiesPurchase(2589, 10) gain(-600)
check("again: the same line, two purchases", line("buy", 2589).q == 50 and line("buy", 2589).n == 2 and line("buy", 2589).g == -2600 and #line("buy", 2589).t == 2 and line("buy", 2589).t[1][3] == -600)
-- a sword: its own auction
info[77] = { itemKey = { itemID = 765 }, itemLink = "|cff1eff00|Hitem:765|h[Sword of the Bear]|h|r" }
AH.PlaceBid(77, 120000) gain(-120000)
check("bought gear: by its full name", line("buy", 765) and line("buy", 765).m == "Sword of the Bear" and line("buy", 765).g == -120000)
AH.PlaceBid(78, 5000) gain(-5000)
check("an auction the game says nothing about is still counted", line("buy", nil) and line("buy", nil).g == -5000)
-- posts: the deposit, one auction each, and two at once
AH.PostItem({}, 2, 1, nil, 900) gain(-250)
AH.PostItem({}, 2, 1, nil, 900) AH.PostCommodity({}, 2, 3, 40) gain(-1000)
check("deposits: three auctions, two of them in one go", line("fee", nil) and line("fee", nil).n == 3 and line("fee", nil).g == -1250, line("fee", nil) and line("fee", nil).n)
AH.PostItem({}, 2, 1, nil, 5) AH.ConfirmPostItem({}, 2, 1, nil, 5) gain(-250)
check("a post the game asked about counts once", line("fee", nil).n == 4)
now = now + 20
AH.PostItem({}, 2, 1, nil, 900) now = now + 20
AH.StartCommoditiesPurchase(2589, 5) fireAll("COMMODITY_PRICE_UPDATED", 50, 250) AH.ConfirmCommoditiesPurchase(2589, 5) gain(-250)
check("a post that never went up doesn't take a later purchase's gold", line("buy", 2589).q == 55 and line("fee", nil).n == 4)
depositEach = nil
AH.PostItem({}, 2, 1, nil, 900) gain(-321)
check("a deposit the game didn't say beforehand", line("fee", nil).n == 5 and line("fee", nil).g == -1821, line("fee", nil).g)
AH.CalculateItemDeposit = function() error("no item there") end
AH.PostItem({}, 2, 1, nil, 900) gain(-1)
AH.CalculateItemDeposit = function() return depositEach end
check("the game can't say because the item has gone: still a deposit", line("fee", nil).n == 6 and line("fee", nil).g == -1822)
depositEach = 250
AH.StartCommoditiesPurchase(2589, 7) fireAll("COMMODITY_PRICE_UPDATED", 50, 350) AH.ConfirmCommoditiesPurchase(2589, 7) fireAll("COMMODITY_PURCHASE_FAILED")
gain(-350)
check("a purchase that failed isn't one; gold spent on something else is said as such", line("buy", 2589).q == 55 and line("other", nil) and line("other", nil).g == -350)
AH.StartCommoditiesPurchase(2589, 2) fireAll("COMMODITY_PRICE_UPDATED", 50, 100) AH.ConfirmCommoditiesPurchase(2589, 2) gain(-104)
check("a price that came out different: what was really paid", line("buy", 2589).q == 57 and line("buy", 2589).g == -2600 - 250 - 104, line("buy", 2589).g)
cancelCost = 400 AH.CancelAuction(5) gain(-400)
check("canceling with a bid on it costs", line("cancel", nil) and line("cancel", nil).g == -400)
cancelCost = 0 AH.CancelAuction(6)
check("a free cancel is nothing", line("cancel", nil).n == 1)
check("so far it adds up", adds())
fireAll("AUCTION_HOUSE_CLOSED")

-- the mailbox: sales, a bid back, a friend's gold
local MAIL = {
  { "Horde Auction House", "Auction successful: Wool Cloth (20)", 9500, { "seller", "Wool Cloth", nil, 10000, 10000, 0, 500, nil, nil, 20 } },
  { "Horde Auction House", "Auction successful: Wool Cloth (20)", 9500, { "seller", "Wool Cloth", nil, 10000, 10000, 0, 500, nil, nil, 20 } },
  { "Horde Auction House", "Outbid on Sword", 5000 },
  { "Friend", "for you", 9500 },
  { "Horde Auction House", "Auction expired: Sword", 0 },
}
GetInboxHeaderInfo = function(i) local m = MAIL[i] return nil, nil, m[1], m[2], m[3], 0, 29, 0 end
GetInboxInvoiceInfo = function(i) local v = MAIL[i][4] if v then return v[1], v[2], v[3], v[4], v[5], v[6], v[7], v[8], v[9], v[10] end end
C_Item.GetItemInfoInstant = function(n) return n == "Wool Cloth" and 2592 or nil end
fireAll("MAIL_SHOW")
LG.mailHint(1) LG.mailHint(2) gain(9500) gain(9500)   -- (Open All: the second is asked for before the first arrives)
check("two sales taken quickly are both sales", line("sale", 2592) and line("sale", 2592).q == 40 and line("sale", 2592).n == 2 and line("sale", 2592).g == 19000, line("sale", 2592) and line("sale", 2592).g)
LG.mailHint(4) gain(9500)
check("a friend's gold isn't a sale, whatever it comes to", line("sale", 2592).n == 2 and LG.totals(1).bySource.mail == 9500)
LG.mailHint(3) gain(5000)
check("a bid that comes back is taken off what was spent", line("back", nil) and line("back", nil).g == 5000)
LG.mailHint(5)
MAIL[1][3] = 0
LG.mailHint(1) gain(7000)
check("a mail that hides its gold until it's taken", line("sale", 2592).n == 3 and line("sale", 2592).g == 26000)
fireAll("MAIL_CLOSED")
local ok, sums = adds()
check("it all adds up to the copper", ok, sums)
t = LG.ahToday()
check("earned and spent are the gold that moved", t.earned == 26000 and t.spent == 2600 + 250 + 104 + 120000 + 5000 + 1822 + 350 + 400 - 5000, t.earned .. " " .. t.spent)
check("counts", t.sales == 3 and t.buys == 6 and t.chars == 1, t.sales .. " " .. t.buys)
check("the biggest first", t.bought[1].i == 765 and t.bought[#t.bought].i == 2589)

-- the page
AuctionHouseFrame = nil
for _, f in ipairs({ "MarginHub", "MarginHubFan", "MarginHubPages", "MarginHubPlan", "MarginHubTrade", "MarginHubWhere", "MarginHubGoal", "MarginHubMoney", "MarginHubRaid", "MarginHubBags", "MarginHubNext", "MarginRaidList", "MarginRequests" }) do dofile(ROOT .. "/addon/MarginScanner/" .. f .. ".lua") end
local HB = MarginHub
d.startDone = true
HB.open("ahday")
local p = HB.pages.ahday.frame
check("the page is there, under Gold's one tab", HB.current() == "ahday" and HB.tabOf("ahday").key == "money" and HB.pages.ahday.section == "gold")
check("no error", not HB.lastError, HB.lastError)
local function rows(L) local o = {} for _, b in ipairs(L.rows) do if b.shown then o[#o + 1] = b.name:GetText() end end return table.concat(o, "|") end
check("sold and bought, the deposits last", rows(p.S):find("Wool Cloth", 1, true) == nil and #p.S.data == 1 and #p.B.data == 7 and p.B.data[4].name:find("1 bid back", 1, true) ~= nil and p.B.data[5].name:find("Deposits on 6 auctions", 1, true) ~= nil, #p.B.data .. " " .. tostring(p.B.data[5] and p.B.data[5].name))
check("gear keeps its full name", p.B.data[1].name:find("Sword of the Bear", 1, true) ~= nil, p.B.data[1].name)
check("the bar: more spent, so red pushes into green", p.sum.bar.ahead == false)
MarginUI.finishTweens()
check("the bar sits where the two meet", math.abs(p.sum.bar.at - 26000 / (26000 + t.spent)) < 0.001, p.sum.bar.at)
local tip = {}
p.S.data[1].tip({ SetText = function(_, x) tip[#tip + 1] = x end, AddDoubleLine = function(_, a, b) tip[#tip + 1] = a .. "=" .. b end, AddLine = function(_, x) tip[#tip + 1] = x end })
check("the mouse over a line: each time it sold", #tip == 4 and tip[2]:find("M", 1, true) ~= nil, table.concat(tip, "/"))
-- a sale while you look: the page follows
fireAll("AUCTION_HOUSE_SHOW")
AH.StartCommoditiesPurchase(2589, 1) fireAll("COMMODITY_PRICE_UPDATED", 50, 50) AH.ConfirmCommoditiesPurchase(2589, 1) gain(-50)
check("the page follows along", p.B.data[3].sub == "x58", p.B.data[3].sub)
fireAll("AUCTION_HOUSE_CLOSED")
for i = 1, 20 do AH.PlaceBid(78, 10) gain(-10) end
check("only the last dozen times are kept, the count is whole", #line("buy", nil).t == 12 and line("buy", nil).n == 21)

-- gold from before the lines were kept, another character, and the next day
local day = date("%Y-%m-%d", time())
d.ahToday = nil
d.ledger[day]["Other-Horde"] = { ah = 500, ahbuy = -100 }
HB.refresh(true)
t = LG.ahToday()
check("from before the lines: said as such, still whole", #t.sold == 0 and t.soldBefore == 26500 and t.chars == 2 and p.S.data[1].name:find("Earlier today", 1, true) ~= nil and p.h.sub:GetText():find("2 characters", 1, true) ~= nil, p.h.sub:GetText())
d.ahToday = { day = "2020-01-01", list = { { k = "sale", i = 1, q = 1, n = 1, g = 5, t = {} } } }
check("yesterday's lines aren't today's", #LG.ahToday().sold == 0)
fireAll("AUCTION_HOUSE_SHOW") AH.PlaceBid(78, 10) gain(-10) fireAll("AUCTION_HOUSE_CLOSED")
check("the first gold of a day starts a new list", d.ahToday.day == day and #d.ahToday.list == 1)
d.ledger[day] = nil d.ahToday = nil HB.refresh(true)
check("a day with nothing: no number, no bar", p.h.big:GetText() == "" and #p.S.data == 0 and p.sum.bar.at == false and not HB.lastError, HB.lastError)
d.ledger["2020-05-01"] = { ["A-Horde"] = { ah = 700, ahbuy = -300, loot = 5 }, ["B-Horde"] = { ah = 1 } }
d.ledger["2020-05-02"] = { ["A-Horde"] = { loot = 5 } }
fireAll("PLAYER_LOGIN")
check("after 30 days a day keeps only its auction house totals", d.ledger["2020-05-01"] == nil and d.ahDays["2020-05-01"][1] == 701 and d.ahDays["2020-05-01"][2] == 300 and d.ahDays["2020-05-02"] == nil)

-- ---- Your ledger on the website: one line in the saved file, for the Windows app
do
  local function ago(n) return date("%Y-%m-%d", NOW - n * 86400) end
  local function flat(x) return (x:gsub("-", "")) end
  local keepL, keepT, keepD, keepI, keepA, keepF = d.ledger, d.ahToday, d.ahDays, d.ahItems, d.ahAll, d.ahFrom
  local function fields(l) local o = {} for f in (tostring(l) .. ";"):gmatch("(.-);") do o[#o + 1] = f end return o end
  d.ledger, d.ahToday, d.ahDays, d.ahItems, d.ahAll, d.ahFrom = nil, nil, nil, nil, nil, nil
  check("site: nothing to tell yet", LG.siteLine() == nil)
  d.ledger = { [day] = { ["Suln-Horde"] = { ah = 820300, ahbuy = -732200, loot = 999 }, ["Other-Horde"] = { ah = 36 } }, [ago(2)] = { ["Suln-Horde"] = { ahbuy = -36 } }, [ago(3)] = { ["Suln-Horde"] = { loot = 500 } } }
  local f = fields(LG.siteLine())
  check("site: ten parts, from the first day to today", #f == 10 and f[1] == "a1" and f[2] == flat(ago(2)) and f[3] == flat(day) and f[4] == "" and f[5] == "", table.concat(f, "|"))
  check("site: the days, all characters together, in base 36", f[6] == ".10,,hkz4.foyw", f[6])
  local function n36(x) return tonumber(x, 36) or 0 end
  local up, down = f[6]:match(",([^,%.]*)%.([^,%.]*)$")
  check("site: to the copper", n36(up) == 820336 and n36(down) == 732200, up .. " " .. down)
  check("site: no names, no other gold", not LG.siteLine():find("Suln", 1, true) and not LG.siteLine():find("999", 1, true))
  -- what sold and what was bought
  local t0 = NOW
  local function on_day(n, fn) NOW = t0 - n * 86400 fn() NOW = t0 end
  d.ledger = nil
  local function buy(id, q, g) fireAll("AUCTION_HOUSE_SHOW") AH.StartCommoditiesPurchase(id, q) fireAll("COMMODITY_PRICE_UPDATED", 1, g) AH.ConfirmCommoditiesPurchase(id, q) gain(-g) fireAll("AUCTION_HOUSE_CLOSED") end
  on_day(20, function() buy(100, 5, 9000) end)
  on_day(6, function() buy(200, 2, 800) buy(300, 1, 700) end)
  buy(200, 1, 100) buy(400, 9, 50) buy(500, 1, 20) buy(600, 1, 10)
  f = fields(LG.siteLine())
  check("site: today's three most", f[7] == "b5k.1.2s,bb4.9.1e,bdw.1.k", f[7])
  check("site: seven days, an item's days added up", f[8] == "b5k.3.p0,b8c.1.jg,bb4.9.1e", f[8])
  check("site: thirty days", f[9] == "b2s.5.6y0,b5k.3.p0,b8c.1.jg", f[9])
  check("site: all time, and since when items count", f[10] == f[9] and f[4] == flat(ago(20)), f[10] .. " " .. f[4])
  NOW = t0 + 12 * 86400
  f = fields(LG.siteLine())
  check("site: a day without the auction house: today's empty, the rest still there", f[7] == "" and f[8] == "" and f[9] == "b5k.3.p0,b8c.1.jg,bb4.9.1e" and f[10]:find("^b2s%.") and f[3] == flat(date("%Y-%m-%d", NOW)), table.concat(f, "|"))
  fireAll("PLAYER_LOGIN")
  check("site: a day over 30 days old goes from the item days, not from all time", d.ahItems[date("%Y-%m-%d", t0 - 20 * 86400)] == nil and d.ahAll.b100[2] == 9000)
  NOW = t0
  -- years
  d.ahDays = {}
  for n = 1, 500 do d.ahDays[ago(n)] = { 3600, 36 } end
  d.ahDays[ago(7)] = { 100, -50 }
  f = fields(LG.siteLine())
  local _, commas = f[6]:gsub(",", "")
  check("site: a year of days, everything before as one sum", commas == 365 and n36(f[5]:match("^(.-)%.")) == 135 * 3600 and n36(f[5]:match("%.(.*)$")) == 135 * 36 and f[2] == flat(ago(500)), commas .. " " .. f[5])
  check("site: a bid back on a day without buying counts as earned", f[6]:find(",46.,", 1, true) ~= nil)
  -- the shapes the server checks (cloudflare/worker.js, goldLine): one part that isn't right and it keeps nothing
  local fits = f[1] == "a1" and #f[2] == 8 and #f[3] == 8 and #f[4] == 8 and f[2] <= f[3] and not LG.siteLine():find("[^0-9a-z;,%.]")
  for x in (f[6] .. ","):gmatch("(.-),") do if x ~= "" and not x:match("^[0-9a-z]*%.[0-9a-z]*$") then fits = false end end
  for i = 7, 10 do for x in (f[i] .. ","):gmatch("(.-),") do if x ~= "" and not x:match("^[sb][0-9a-z]+%.[0-9a-z]+%.[0-9a-z]+$") then fits = false end end end
  check("site: written the way the server checks it", fits)
  check("site: it fits what the server takes", #LG.siteLine() < 7000, #LG.siteLine())
  -- a busy trader's file stays small
  d.ahAll = {}
  for i = 1, 600 do d.ahAll["s" .. i] = { 1, i } end
  buy(9999, 1, 100000)
  local n = 0 for _ in pairs(d.ahAll) do n = n + 1 end
  check("site: the smallest items go once there are hundreds", n == 400 and d.ahAll.b9999 and d.ahAll.s600 and not d.ahAll.s5, n)
  MarginScannerDB = MarginScannerDB or {}
  fireAll("PLAYER_LOGOUT")
  check("site: the line is saved on the way out", type(MarginScannerDB.ahLine) == "string" and MarginScannerDB.ahLine:find("^a1;") ~= nil)
  d.ledgerOn = false fireAll("PLAYER_LOGOUT")
  check("site: with the ledger off there's no line", MarginScannerDB.ahLine == nil)
  d.ledgerOn = nil
  d.ledger, d.ahToday, d.ahDays, d.ahItems, d.ahAll, d.ahFrom = keepL, keepT, keepD, keepI, keepA, keepF
end

LG.command("off")
check("turned off: all of it is gone, and the page too", d.ahToday == nil and d.ahDays == nil and d.ahItems == nil and d.ahAll == nil and d.ahFrom == nil and HB.current() ~= "ahday")
fireAll("AUCTION_HOUSE_SHOW") AH.PlaceBid(78, 10) gain(-10) fireAll("AUCTION_HOUSE_CLOSED")
check("off: nothing is noted", d.ahToday == nil and d.ledger == nil)
LG.command("on")
done()
