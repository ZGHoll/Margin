-- How your own auctions and crafts really do (Zach, 12/29/2026): MarginTrades, the Auctions page, a craft's page, and
-- Price moves by kind.
dofile((arg[0]:match("^(.*)/") or ".") .. "/setup.lua")
local ADDON = ((arg[0]:match("^(.*)/") or ".")) .. "/../../addon/MarginScanner/"
for _, f in ipairs({ "MarginHub", "MarginHubPages", "MarginHubRaid", "MarginRaidList", "MarginRequests" }) do dofile(ADDON .. f .. ".lua") end
fireAll("PLAYER_LOGIN")
local TR, MM, IT, HB = MarginTrades, MarginMail, MarginItems, MarginHub
local d = MarginGold.db()
d.house = "1:113"
local H = 3600
local now = time()
local real = time
time = function(t) return t and real(t) or now end
local NAMES = { [2592] = "Wool Cloth", [14047] = "Runecloth", [10214] = "Potent Belt", [12360] = "Arcanite Bar", [12359] = "Thorium Bar", [12363] = "Arcane Crystal" }
local BY = {} for id, n in pairs(NAMES) do BY[n] = id end
GetItemInfoInstant = nil
C_Item.GetItemInfoInstant = function(x) local id = tonumber(x) or BY[x] if NAMES[id or 0] then return id, "", "", "", 1, 7 end end
C_Item.GetItemNameByID = function(id) return NAMES[id] end
local plain = GetItemInfo
GetItemInfo = function(id) if NAMES[id] then return NAMES[id], nil, 1, nil, nil, nil, nil, 20 end return plain(id) end
C_Item.GetItemInfo = GetItemInfo
C_Item.GetItemID = function(loc) return loc.id end
local function posts() return d.posts and d.posts[MarginTrades and next(d.posts) or ""] or {} end
local function n(t) local c = 0 for _ in pairs(t) do c = c + 1 end return c end

-- ---------------------------------------------------------------- posting
local function post(auction, item, qty, each) TR.posting({ id = item }, 2, qty, nil, each) fireAll("AUCTION_HOUSE_AUCTION_CREATED", auction) end
post(1, 10214, 1, 21500)
check("a post is known by its number, with what it is", posts()[1] and posts()[1].i == 10214 and posts()[1].e == 21500 and posts()[1].q == 1 and posts()[1].t == now)
now = now + 3 * H
check("how long it's been up", TR.upFor(10214) == 3 * H and TR.span(3 * H) == "3h")
check("times in plain words", TR.span(40 * 60) == "40 min" and TR.span(20) == "a minute" and TR.span(3 * 86400) == "3 days" and TR.span(3590) == "1h" and TR.span(47 * H) == "47h")
check("an item that isn't up has no time", TR.upFor(2592) == nil)

-- ---------------------------------------------------------------- the mail
local MAIL, INV = {}, {}
GetInboxNumItems = function() return #MAIL end
GetInboxHeaderInfo = function(i) local m = MAIL[i] if not m then return end return nil, nil, m.from or "Horde Auction House", m.s, m.g or 0, 0, 30 - (now - m.at) / 86400, m.items or 0, true end
GetInboxInvoiceInfo = function(i) local v = MAIL[i] and MAIL[i].inv if v then return "seller", v[1], nil, v[2], v[2], 0, 0, 0, 0, v[3] end end
GetInboxItem = function(i) local m = MAIL[i] if m.back then return NAMES[m.back[1]], m.back[1], nil, m.back[2] end end
local function sale(name, qty, total, soldAt, gold) return { s = "Auction successful: " .. name .. (qty > 1 and " (" .. qty .. ")" or ""), g = gold or math.floor(total * 0.95), at = soldAt + H, inv = { name, total, qty } } end
local function log() return d.sellLog or {} end
local sold = now - 2 * H   -- an hour after it went up
MAIL = { sale("Potent Belt", 1, 21500, sold) }
TR.mail(1)
check("a sale: when, what, for how much and how long it took", log()[1] == string.format("%d,10214,1,20425,3600,s", sold), log()[1])
check("the auction it was is done", posts()[1] == nil)
TR.mail(1) TR.mail(1)
check("asked for again (the game didn't answer the first time): once", #log() == 1)

-- two alike arriving together are two, each asked for more than once
post(2, 2592, 20, 100) post(3, 2592, 20, 100)
now = now + H
local two = now - 600
MAIL = { sale("Wool Cloth", 20, 2000, two), sale("Wool Cloth", 20, 2000, two) }
now = now + H
TR.mail(1) TR.mail(1) table.remove(MAIL, 1) TR.mail(1) TR.mail(1)
check("two alike at the same time are both counted, once each", #log() == 3 and n(posts()) == 0, #log() .. " " .. n(posts()))

-- one that came back, one that was canceled, a friend's mail, something bought
post(4, 10214, 1, 21500) post(5, 14047, 200, 500)
now = now + 24 * H
MAIL = { { s = "Auction expired: Potent Belt", at = now, items = 1, back = { 10214, 1 } }, { s = "Auction cancelled: Runecloth (200)", at = now, items = 1, back = { 14047, 200 } },
  { from = "Lina", s = "Auction successful: Wool Cloth", at = now, g = 100 }, { s = "Auction won: Wool Cloth", at = now, items = 1, back = { 2592, 5 } } }
TR.canceled(5) TR.mail(1) TR.mail(2) TR.mail(3) TR.mail(4)
check("one nobody bought came back", #log() == 4 and log()[4] == string.format("%d,10214,1,0,,b", now), log()[#log()])
check("canceled, bought and a friend's mail are none of it", posts()[5] == nil and posts()[4] == nil and #log() == 4)
post(5, 14047, 200, 500) now = now + 24 * H
TR.canceled(5)
check("one you took down has no time any more", TR.upFor(14047) == nil)
TR.owned({ { { id = 14047, name = "Runecloth", commodity = true, auctions = { { id = 5, qty = 180, each = 500 } } } } }, {})
check("a cancel that didn't go through: it's still up", TR.upFor(14047) == 24 * H and posts()[5].q == 200)
TR.canceled(5) TR.owned({ {}, {} }, {})
check("gone from your list after a cancel: no time, kept until its mail", TR.upFor(14047) == nil and posts()[5] ~= nil)
MAIL = { { s = "Auction cancelled: Runecloth (180)", at = now, items = 1, back = { 14047, 180 } } } TR.mail(1)
check("then forgotten", posts()[5] == nil)

-- canceled, but your list was read before the house had done it: the mail says so
post(50, 14047, 9, 500) TR.canceled(50)
TR.owned({ { { id = 14047, name = "Runecloth", auctions = { { id = 50, qty = 9, each = 500 } } } } }, {}) TR.owned({ {}, {} }, {})
local before = #log()
MAIL = { { s = "Auction cancelled: Runecloth (9)", at = now, items = 1, back = { 14047, 9 } } } TR.mail(1)
check("a cancel's mail forgets it, and it's not one that came back", posts()[50] == nil and #log() == before)
-- the game's answer takes a while, and its days left stand still meanwhile
MAIL = { sale("Wool Cloth", 7, 700, now - 2 * H) }
TR.mail(1) MAIL[1].at = MAIL[1].at + 12 now = now + 12 TR.mail(1)
check("the same mail asked for again 12 seconds later is still one", #log() == before + 1) table.remove(d.sellLog)
post(51, 2592, 5, 100) now = now + 60 * H
check("up longer than an auction can be: it has ended, no time shown", TR.upFor(2592) == nil) d.posts[next(d.posts)][51] = nil
-- a sale the house still shows says exactly which auction and when
post(6, 14047, 100, 500) now = now + H post(7, 14047, 100, 500) now = now + H
TR.owned({ { { id = 14047, name = "Runecloth", auctions = { { id = 7, qty = 100, each = 500 } } } } }, { { id = 6, item = 14047, qty = 100, left = H - 60 } })
TR.owned({ { { id = 14047, name = "Runecloth", auctions = { { id = 7, qty = 100, each = 500 } } } } }, { { id = 6, item = 14047, qty = 100, left = H - 61 } })
check("the same sale read twice is one", #posts()[6].h == 1)
local at = now - 60
now = now + H
MAIL = { sale("Runecloth", 100, 50000, at + 30) }
TR.mail(1)
check("it goes with the auction the house named, not the newest", posts()[6] == nil and posts()[7] ~= nil and log()[#log()]:find("," .. (2 * H - 60) .. ",s$") ~= nil, log()[#log()])
-- part of a stack
now = now + 60
MAIL = { sale("Runecloth", 30, 15000, now - H) } TR.mail(1)
check("part of a stack: the rest is still up", posts()[7] and posts()[7].s == 30 and #log() == 6)
-- posted before this version, or on nothing known: counted, without a time
MAIL = { sale("Arcanite Bar", 1, 400000, now - H) } TR.mail(1)
check("one Margin didn't see go up counts, without a time", log()[#log()]:find(",12360,1,380000,,s$") ~= nil, log()[#log()])
MAIL = { sale("Something Unheard Of", 1, 100, now - H) } TR.mail(1)
check("a name nobody knows is left out", #log() == 7)
MAIL = { sale("Wool Cloth", 1, 1000, now - H, 0) } MAIL[1].from = "Blackwater Auction House" TR.mail(1)
check("gold not shown yet: the price less the house's cut", log()[#log()]:find(",2592,1,850,,s$") ~= nil, log()[#log()])
MarginUI.on = MarginUI.on or function() return true end
local onWas = MarginUI.on
MarginUI.on = function(k) return k ~= "ah" end
post(8, 2592, 1, 5) MAIL = { sale("Wool Cloth", 2, 1000, now - H) } TR.mail(1)
check("Auction house off: nothing is kept", #log() == 8 and posts()[8] == nil)
MarginUI.on = onWas

-- ---------------------------------------------------------------- what a fresh look found (12/29/2026)
local function reset() d.posts, d.sellLog, d.mailSeen = nil, nil, nil end
reset()
post(60, 14047, 100, 500) now = now + H post(61, 14047, 100, 500) now = now + H
TR.canceled(61)
MAIL = { { s = "Auction cancelled: Runecloth (100)", at = now, items = 1, back = { 14047, 100 } } } TR.mail(1)
check("two stacks up, one taken down: the other one's time stays", posts()[60] ~= nil and posts()[61] == nil and TR.upFor(14047) == 2 * H)
MAIL = { { s = "Auction successful: Runecloth (100)", at = now + H, g = 0 } } now = now + H TR.mail(1)
check("a sale taken without opening it: at your own price, less the cut", log()[1] and log()[1]:find(",14047,100,47500,") ~= nil, log()[1])
reset()
MAIL = { { s = "Auction successful: Wool Cloth (2)", at = now, g = 0 } } TR.mail(1)
check("nor known at all: sold, without an amount", log()[1] and log()[1]:find(",2592,2,0,,s$") ~= nil, log()[1])
-- the deposit comes back with the gold: it was yours already
reset()
MAIL = { { s = "Auction successful: Wool Cloth", at = now, g = 95300, inv = { "Wool Cloth", 100000, 1 } } }
local plainInv = GetInboxInvoiceInfo
GetInboxInvoiceInfo = function() return "seller", "Wool Cloth", nil, 100000, 100000, 300, 5000, 0, 0, 1 end TR.mail(1)
check("what a sale brought leaves out the deposit", log()[1]:find(",2592,1,95000,") ~= nil, log()[1])
MAIL[1].at = now - 500 GetInboxInvoiceInfo = function() return "seller", "Wool Cloth", nil, 100000, 100000, 300, 0, 0, 0, 1 end TR.mail(1)
check("also when the game leaves out its cut", log()[2]:find(",2592,1,95000,") ~= nil, log()[2])
GetInboxInvoiceInfo = plainInv
-- gear with a name of its own
reset()
C_Item.GetItemLink = function(loc) return loc.link end
TR.posting({ id = 10214, link = "|cff1eff00|Hitem:10214::::::::52:::1:1234:|h[Potent Belt of the Tiger]|h|r" }, 2, 1, nil, 21500) fireAll("AUCTION_HOUSE_AUCTION_CREATED", 62)
TR.owned({ { { id = 10214, name = "Potent Belt", auctions = { { id = 62, qty = 1, each = 21500 } } } } }, {})
now = now + 3 * H
MAIL = { sale("Potent Belt of the Tiger", 1, 21500, now - 2 * H) } TR.mail(1)
check("a piece \"of the Tiger\" that sold counts for its item, with its time", log()[1] and log()[1]:find(",10214,1,20425,3600,s$") ~= nil, log()[1])
C_Item.GetItemLink = nil
-- three alike, 50 seconds apart, taken oldest first and newest first
for _, order in ipairs({ { 1, 1, 1 }, { 3, 2, 1 } }) do
  reset()
  MAIL = { sale("Wool Cloth", 20, 2000, now - 2 * H), sale("Wool Cloth", 20, 2000, now - 2 * H + 50), sale("Wool Cloth", 20, 2000, now - 2 * H + 100) }
  for _, i in ipairs(order) do TR.mail(i) TR.mail(i) table.remove(MAIL, i) end
  check("three alike 50 seconds apart are three", #log() == 3, #log())
end
-- full bags: the mail can't be emptied, and is asked for again after a /reload
reset()
MAIL = { { s = "Auction expired: Potent Belt", at = now, items = 1, back = { 10214, 1 } } } TR.mail(1)
local make = CreateFrame   -- (the second copy must not listen along with the first)
CreateFrame = function() return setmetatable({}, { __index = function() return function() end end }) end
dofile(ADDON .. "MarginTrades.lua")
CreateFrame = make
MarginTrades.mail(1) now = now + 5 * 86400 MarginTrades.mail(1)
check("the same mail after a /reload, and days later, is still one", #log() == 1, #log())
MarginTrades = TR
-- your list never read (undercut check off): old ones go when you post
reset()
for i = 1, 30 do post(100 + i, 2592, 1, 5) end now = now + 60 * 86400 post(200, 2592, 1, 5)
check("old ones are cleared when you post, too", n(posts()) == 1, n(posts()))
-- five of one piece in one click are five auctions
reset()
TR.posting({ id = 10214 }, 2, 5, nil, 100) for i = 1, 5 do fireAll("AUCTION_HOUSE_AUCTION_CREATED", 300 + i) end
check("five of one piece: one each", posts()[301].q == 1 and posts()[302].q == 1 and posts()[305].q == 1, posts()[301].q)
reset()

-- ---------------------------------------------------------------- what it adds up to
local function put(...) d.sellLog = { ... } end
local function s(id, ago, secs, gold, qty) return string.format("%d,%d,%d,%d,%s,s", now - ago, id, qty or 1, gold or 100, secs or "") end
local function b(id, ago, qty) return string.format("%d,%d,%d,0,,b", now - ago, id, qty or 1) end
put(s(2592, 40 * 86400, 60), s(2592, 5 * H, 2400), s(2592, 4 * H, 600), s(2592, 3 * H, 9000), s(2592, 2 * H))
local usual, of = TR.usual(2592)
check("the middle time of the last 30 days, and of how many", usual == 2400 and of == 3 and TR.stats()[2592].sold == 4, tostring(usual) .. " " .. of)
put(b(10214, 9 * H), s(10214, 8 * H, 60), b(10214, 7 * H), b(10214, 6 * H), b(10214, 5 * H), b(10214, 4 * H), s(10214, 3 * H, 60), b(10214, 2 * H))
local back, last = TR.returns(10214)
check("came back 5 of the last 6 times", back == 5 and last == 6, tostring(back) .. " of " .. tostring(last))
put(b(10214, 2 * H), b(10214, H))
check("two are too few to say so", TR.returns(10214) == nil)
put(s(2592, H, 60), b(2592, 2 * H))
check("half isn't most", TR.returns(2592) == nil)
local many = {} for i = 1, 2005 do many[i] = s(2592, 2100 - i, 60) end d.sellLog = many
MAIL = { sale("Wool Cloth", 3, 3000, now - H) } TR.mail(1)
check("kept to a sensible length", #d.sellLog == 2000 and d.sellLog[2000]:find(",2592,3,") ~= nil)

-- the page
local function page(key, arg) HB.open(key, arg) HB.refresh(true) return HB.pages[key].frame end
local function row(L, i) local r = L.data[i] return r and r.name or "", r and r.sub or "", r and r.value or "", r end
d.posts, d.sellLog = nil, nil
post(20, 2592, 40, 100) post(21, 10214, 1, 21500)
now = now + 14 * H
d.myAuctions = d.myAuctions or {}
MarginUndercut.snapshot = function() return { at = now - 60, listed = 3, under = 1, list = { { 2592, 40, 100, 1 }, { 10214, 1, 21500, 0 }, { 14047, 5, 500 } } } end
put(s(2592, 5 * H, 7200, 3000, 10), s(2592, 4 * H, 14400, 5000, 10), s(2592, 4 * H, 14400, 5000, 10), b(10214, 3 * H), b(10214, 2 * H), b(10214, H), s(10214, 4 * H, 60, 9000))
local p = page("auctions")
local _, sub, _, r = row(p.L, 1)
check("up much longer than yours usually take is said", sub:find("up 14h", 1, true) and sub:find("longer than usual, yours sell in 4h", 1, true) and r.mid:find("undercut"), sub)
_, sub = row(p.L, 2)
check("one that mostly comes back is said", sub:find("came back 3 of the last 4 times", 1, true), sub)
check("undercut first, then the one worth a look, then the rest", row(p.L, 1):find("Wool Cloth") and row(p.L, 2):find("Potent Belt") and row(p.L, 3):find("Runecloth"))
_, sub = row(p.L, 3)
check("one Margin knows nothing about says nothing it can't know", not sub:find("up ") and not sub:find("yours"), sub)
local name, value
name, sub, value, r = row(p.D, 1)
check("the most gold first: sold, how long, gold", sub:find("30 of 30", 1, true) and sub:find("about 4h each", 1, true) and value:find("^|cff72d68f%+"), sub .. value)
local full = r.part
name, sub, value, r = row(p.D, 2)
check("mostly came back", sub:find("1 of 4", 1, true) and sub:find("the rest came back", 1, true) and r.part < full, sub)
check("in all", p.sold.note:GetText():find("31 of 34") ~= nil and p.sold.label:GetText():find("HOW THEY DO") ~= nil, p.sold.note:GetText())
d.sellLog = nil
d.sales = { string.format("%d,1,H,Wool Cloth,3,100", now - 60), string.format("%d,1,H,14047,2,500", now - 30), string.format("%d,1,H,Nothing Known,2,500", now - 20) }
p = page("auctions")
check("nothing yet: your last sales, the ones saved by name too", #p.D.data == 2 and row(p.D, 2):find("Wool Cloth") ~= nil and p.sold.label:GetText() == "SOLD LATELY", #p.D.data)
_, sub = row(p.L, 1)
check("no sale of yours yet: only how long it's up", sub:find("up 14h") and not sub:find("yours"), sub)
MarginTrades = nil
p = page("auctions")
check("right after an update, before the game was restarted: the page still opens", #p.L.data == 3 and #p.D.data == 2)
MarginTrades = TR

-- ---------------------------------------------------------------- what you paid, made and sold
local function day(ago) return date("%Y-%m-%d", now - ago * 86400) end
d.ahItems = { [day(0)] = { b12363 = { 2, 200000 } }, [day(1)] = { b12363 = { 10, 800000 }, s12363 = { 5, 1 } }, [day(40)] = { b12359 = { 5, 5000 } } }
C_Item.GetItemCount = function() return 0 end
check("what you paid: your newest purchases, as many as it takes", TR.paid(12363, 1) == 100000 and TR.paid(12363, 4) == 1000000 / 12, TR.paid(12363, 4))
C_Item.GetItemCount = function(id) return id == 12363 and 9 or 0 end
check("or as many as you still have", TR.paid(12363, 1) == 1000000 / 12)
C_Item.GetItemCount = function() return 0 end
check("nothing bought in 30 days: not known", TR.paid(12359, 1) == nil and TR.paid(99999, 1) == nil)
local cost = IT.cost
IT.cost = function(id) if id == 12359 then return 1500 elseif id == 12363 then return 120000 elseif id == 2592 then return 40, "vendor" end end
local all, any, list = TR.materials({ { 12359, 1 }, { 12363, 1 }, { 2592, 3 } })
check("a material you never bought goes in at today's price, and says so", all == 1500 + 100000 + 120 and any == true and list[1][4] == "today" and list[2][4] == "paid" and list[3][4] == "vendor" and list[3][3] == 120)
all, any = TR.materials({ { 12363, 1 }, { 777, 1 } })
check("a material with no price at all: no total", all == nil and any == false)
MarginUI.on = function(k) return k ~= "ledger" end
check("the gold ledger off: nothing about what you paid", TR.paid(12363, 1) == nil)
MarginUI.on = onWas

d.recipes = { [MarginBags.who()] = { Alchemy = "12360=1:12359*1+12363*1" } }
C_TradeSkillUI = C_TradeSkillUI or {}
C_TradeSkillUI.GetRecipeSchematic = function(id) if id == 17187 then return { outputItemID = 12360, quantityMin = 1 } end error("no such recipe") end
d.madeLog, d.sellLog = nil, nil
local function cast(spell, unit) fireAll("UNIT_SPELLCAST_SUCCEEDED", unit or "player", "guid", spell) end
cast(17187)
check("a cast that isn't a craft you started is nothing", d.madeLog == nil)
TR.crafting(17187) cast(17187) cast(17187) cast(5) cast(17187, "party1")
check("each one made is noted with what its materials cost you", #(d.madeLog or {}) == 1 and d.madeLog[1] == string.format("%d,12360,2,101500", now), d.madeLog and d.madeLog[1])
pcall(TR.crafting, 1) cast(17187)
check("another recipe started: the first one's casts don't count any more", d.madeLog[1]:find(",12360,2,") ~= nil)
local t0 = now
put(string.format("%d,12360,1,150000,60,s", t0 - 5), string.format("%d,12360,1,150000,60,s", t0 + H), string.format("%d,12360,3,600000,60,s", t0 + 2 * H), string.format("%d,2592,3,1,60,s", t0 + H))
now = t0 + 3 * H
local days, made, gone, profit = TR.madeAndSold(12360)
local got, spent = 0, 0
for _, x in ipairs(days) do got, spent = got + x.got, spent + x.cost end
check("only what you made since counts as sold: not the one before, not two of the three", made == 2 and gone == 2 and got == 150000 + 200000 and spent == 203000 and profit == got - spent, made .. " " .. gone .. " " .. got .. " " .. spent)
check("something you never made has no list", #(TR.madeAndSold(2592)) == 0 and select(2, TR.madeAndSold(2592)) == 0)

local kept, soldLog = d.madeLog, d.sellLog
d.madeLog = nil
TR.crafting(17187) cast(17187) IT.cost = function(id) return id == 12359 and 10 or id == 2592 and 1 or 120000 end
d.recipes[MarginBags.who()].Tailoring = "2592=1:14047*1"
MarginRequests.recipe(2592)
C_TradeSkillUI.GetRecipeSchematic = function() return { outputItemID = 2592, quantityMin = 1 } end
TR.crafting(5) for i = 1, 900 do cast(5) end
check("900 bolts are one line, and don't push the rest out", #d.madeLog <= 3 and d.madeLog[1]:find(",12360,1,") ~= nil and d.madeLog[#d.madeLog]:find(",2592,900,") ~= nil, #d.madeLog)
d.madeLog, d.sellLog = kept, soldLog

-- its page
local today = IT.today
IT.today = function(id) return ({ [12360] = 260000, [12359] = 1500, [12363] = 120000 })[id] end
local normal = MarginAuction.normal
MarginAuction.normal = function(id) local v = IT.today(id) if v then return v, "sure" end end
p = page("craft", 12360)
local function find(L, what) for _, x in ipairs(L.data) do if (x.name or ""):find(what, 1, true) then return x end end end
check("two columns, the headline goes by what you paid", p.now:IsShown() and p.mine:IsShown() and p.h.under:GetText() == "profit each, with what you paid", p.h.under:GetText())
local bar, crystal, make = find(p.L, "Thorium Bar"), find(p.L, "Arcane Crystal"), find(p.L, "You make")
check("today's price beside what you paid", bar and crystal and bar.sub:find("none bought in 30 days", 1, true) and not crystal.sub:find("bought") and bar.name:find("^|c") and crystal.mid ~= crystal.value and crystal.mid ~= "", bar and bar.sub)
check("what's left in both", make and make.mid:find("^|cff72d68f%+") and make.value:find("^|cff72d68f%+") and make.mid ~= make.value)
do   -- how many: both columns are for all of them, the headline stays for one (12/29/2026)
  local was, one = p.h.big:GetText(), { today = make.mid, paid = make.value }
  p.step.more.scripts.OnClick(p.step.more) p.step.more.scripts.OnClick(p.step.more)
  local three = find(p.L, "You make")
  check("three of them: both columns, not the headline", p.step.n == 3 and p.box.label:GetText() == "MATERIALS FOR 3" and find(p.L, "Arcane Crystal").sub:find("x3", 1, true) and three.mid ~= one.today and three.value ~= one.paid and p.h.big:GetText() == was, p.box.label:GetText())
  p.step.less.scripts.OnClick(p.step.less) p.step.less.scripts.OnClick(p.step.less)
  three = find(p.L, "You make")
  check("back to one: as it was", three.mid == one.today and three.value == one.paid)
end
check("the panel is as tall as its rows, the rest is what you sold", p.made:IsShown() and #p.M.data == #days and p.made.note:GetText():find("2 made") and p.made.note:GetText():find("2 sold"), p.made.note:GetText())
d.recipes = { [MarginBags.who()] = { Alchemy = "12360=4:12359*1+12363*1" } }
p = page("craft", 12360)
check("one that makes several: a craft's profit, not each one's", p.h.under:GetText() == "profit a craft, with what you paid" and p.box.label:GetText() == "ONE CRAFT MAKES 4", p.h.under:GetText() .. " " .. p.box.label:GetText())
d.recipes = { [MarginBags.who()] = { Alchemy = "12360=1:12359*1+12363*1" } }
d.ahItems = { [day(0)] = { b12363 = { 1, 400000 } } }
p = page("craft", 12360)
check("bought too dear: the loss is said, in red", (p.h.big:GetText() or ""):find("^|cffff7b7b%-") ~= nil, p.h.big:GetText())
d.ahItems = nil
p = page("craft", 12360)
check("nothing bought: one column, as it was", not p.now:IsShown() and p.h.under:GetText() == "profit each" and find(p.L, "Materials in all") ~= nil and find(p.L, "Thorium Bar").mid == "")
MarginTrades = nil
p = page("craft", 12360)
check("before the restart after an update: the page as it was", not p.made:IsShown() and find(p.L, "You make") ~= nil)
MarginTrades = TR
IT.cost, IT.today, MarginAuction.normal = cost, today, normal

-- ---------------------------------------------------------------- what's up today
local hists, tod = IT.hists, IT.today
IT.today = function() return nil end
local H1 = { [2447] = { sold = 100, line = { 50, 100, 110 } }, [765] = { sold = 10, line = { 100, 50 } }, [8831] = { sold = 1, line = { 10, 9000 } }, [2770] = { sold = 50, line = { 200, 190 } },
  [2840] = { sold = 900, line = { 100, 900 } }, [2592] = { sold = 5, line = { 70 } }, [2589] = { sold = 0, line = { 70, 80 } }, [14342] = { sold = 9, line = { 1, 2 } } }
IT.hists = function() return H1 end
local herbs, m = IT.groupMoves("herb")
check("a kind's change counts each by how many sell; one odd price is listed but not counted", #herbs == 3 and math.abs(m - ((110 * 100 + 50 * 10) / (100 * 100 + 100 * 10) - 1)) < 1e-9, m)
check("the most gold traded first", herbs[1][1] == 2447 and herbs[2][1] == 8831 and herbs[3][1] == 765)
check("bars aren't ore, Mooncloth isn't cloth", IT.group(248821) == "herb" and IT.group(248823) == "herb" and IT.group(248815) == "ore" and IT.group(2840) == nil and IT.group(14342) == nil and IT.group(2770) == "ore")
local _, cloth = IT.groupMoves("cloth")
check("nothing from yesterday to compare with: no number", cloth == nil and IT.groupLabel("Cloth", "cloth") == "Cloth")
check("the number in white, signed", IT.groupLabel("Ore", "ore") == "Ore  |cffffffff-5%|r", IT.groupLabel("Ore", "ore"))
p = page("moves")
check("Price moves opens on All", p.picks[1].on and p.picks[1]:IsShown() and p.box.label:GetText() == "MOVING TODAY" and p.picks[2].text:GetText():find("^Herbs  |cffffffff%+5%%|r$"), p.picks[2].text:GetText())
p.picks[2].scripts.OnClick(p.picks[2])
name, sub, value = row(p.L, 1)
check("a kind lists what's in it", p.picks[2].on and not p.picks[1].on and #p.L.data == 3 and value == "|cffffffff+10%|r" and sub:find("yesterday") and sub:find("~100 a day"), sub)
p.picks[4].scripts.OnClick(p.picks[4])
check("a kind without prices from yesterday says so", #p.L.data == 0 and p.L.emptyText:find("cloth"), p.L.emptyText)
p.picks[1].scripts.OnClick(p.picks[1])
check("and back to All", p.box.label:GetText() == "MOVING TODAY")
IT.hists = function() return {} end
p = page("moves")
check("no prices from yesterday at all: the page as it was", not p.picks[1]:IsShown())
IT.hists = function() return H1 end
p = page("routes")
local ore for _, k in ipairs(p.kinds) do if k.kind == "ore" then ore = k end end
check("Gathering's picks carry the same numbers", ore.text:GetText() == "Ore  |cffffffff-5%|r", ore.text:GetText())
MarginUI.on = function(k) return k ~= "moves" end
HB.refresh(true)
check("Price moves off: only the words", ore.text:GetText() == "Ore")
MarginUI.on = onWas
IT.hists, IT.today = hists, tod

time = real
done()
