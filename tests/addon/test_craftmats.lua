-- Who brings which material for a craft request, and what's left to craft on the shopping list (12/27/2026, a tester's
-- list): every item before you say yes, the materials under each craft, and only what they don't bring to buy.
dofile((arg[0]:match("^(.*)/") or ".") .. "/setup.lua")
local ADDON = ROOT .. "/addon/MarginScanner/"
AuctionHouseFrame = nil
local SENT = {}
C_ChatInfo = { RegisterAddonMessagePrefix = function() end, SendAddonMessage = function(p, t, c) SENT[#SENT + 1] = t return REFUSE and t:find(REFUSE, 1, true) and 3 or 0 end }
IsInGuild = function() return true end
GetNumGroupMembers = function() return 1 end
IsInRaid = function() return false end
PlaySoundFile = function() end
UnitName = function() return "Mira Vale" end
local clock, tick = 1800000000, 1000
GetServerTime = function() return clock end
time = function() return clock end
GetTime = function() return tick end
local function pass(s) clock = clock + s tick = tick + s end
for _, f in ipairs({ "MarginHub", "MarginHubFan", "MarginHubPages", "MarginHubPlan", "MarginHubTrade", "MarginHubWhere", "MarginHubRaid", "MarginHubBags", "MarginHubNext", "MarginRaidList", "MarginRequests" }) do dofile(ADDON .. f .. ".lua") end
MarginHouse.detected, MarginHouse.confirmed = "1:113", true
local d, RQ, HB, HR, MS = MarginGold.db(), MarginRequests, MarginHub, MarginHubRaid, MarginShop
d.house = "1:113"
local WHO = "Mira Vale-Forever"
MarginBags.who = function() return WHO end
MarginBags.on = function() return false end
MarginParty = MarginParty or {}
MarginParty.nameOf = function() return WHO:match("^[^-]+") end
local N = { [1] = "Flask A", [2] = "Elixir B", [3] = "Elixir C", [4] = "Potion D", [5] = "Tea E", [11] = "Herb", [12] = "Vial", [13] = "Lotus", [14] = "Oil", [15] = "Leaf" }
C_Item.GetItemNameByID = function(id) return N[id] end
GetItemInfo = function(id) return N[id], nil, 1 end
local PRICE = { [11] = 100, [12] = 10, [13] = 5000, [14] = 40, [15] = 7 }
MarginAuction.normal = function(id) return PRICE[id] end
local HAVE, BANK = {}, {}
MS.have = function(id) return HAVE[id] or 0 end
C_Item.GetItemCount = function(id, bank) return (HAVE[id] or 0) + (bank and BANK[id] or 0) end
local function it(n) return { N[n], 1, "", 0, "potion", 0 } end
MarginPrices.raid = { hours = 4, items = { [1] = it(1), [2] = it(2), [3] = it(3), [4] = it(4), [5] = it(5) }, prices = {},
  recipes = { [1] = "1:11*20+13*1+12*1", [2] = "1:11*2+15*2+12*1", [3] = "1:15*2+12*1", [4] = "2:14*3+12*1", [5] = "nonsense" },
  specs = { { "Priest", "Holy", "Healer", { { 1, 2, 1 }, { 2, 5, 1 }, { 3, 5, 1 }, { 4, 5, 1 }, { 5, 1, 1 } } } } }
local function plain(t) return (tostring(t or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T[^|]*|t", "*")) end
local function hear(t, from, ch) RQ.receive("MarginCraft", t, ch or "GUILD", from or "Brann Oakes") end
local function buys() local o = {} for _, e in ipairs((MS.list() or { buy = {} }).buy) do o[#o + 1] = e[1] .. "x" .. e[2] end table.sort(o) return table.concat(o, " ") end
local function crafts()   -- "2 Flask A for Brann Oakes: 40 Herb bring, 2 Lotus buy; ..."
  local o = {}
  for _, c in ipairs(MS.toCraft()) do
    local m = {}
    for _, x in ipairs(c.mats or {}) do m[#m + 1] = x[2] .. " " .. N[x[1]] .. " " .. x[3] end
    o[#o + 1] = c.n .. " " .. (N[c.id] or c.name) .. (c.who and " for " .. c.who or "") .. (#m > 0 and ": " .. table.concat(m, ", ") or "")
  end
  return table.concat(o, "; ")
end
local A = function() return MarginToolsCraftAlert end

-- ---- what things are made of
check("a recipe that comes with the prices", RQ.recipe(1) == nil and RQ.matsOf(1) and RQ.matsOf(1).mats[1][2] == 20 and RQ.matsOf(4).many == 2)
check("none, or one that isn't a recipe: nil", RQ.matsOf(5) == nil and RQ.matsOf(99) == nil)
local list, unknown = RQ.materials({ { 1, 2 }, { 2, 5 }, { 4, 5 }, { 5, 1 } })
check("counted together; a potion made two at a time takes three crafts for five", #list == 5 and list[1][1] == 11 and list[1][2] == 50 and list[3][1] == 12 and list[3][2] == 10 and list[5][2] == 9 and #unknown == 1, #list)
local raid = MarginPrices.raid.recipes MarginPrices.raid.recipes = nil
check("a price file from before: no recipes, no error", RQ.matsOf(1) == nil)

-- ---- asking
d.raid = { who = { [WHO] = "Priest|Holy" } }
HB.open("raid")
local f = RQ.openAsk(HB.pages.raid.frame.spec)
check("without recipes there's no Some of each", f.some.shown == false and HB.lastError == nil, HB.lastError)
MarginPrices.raid.recipes = raid
HAVE[11] = 60 HAVE[13] = 1 HAVE[15] = 100
f = RQ.openAsk(HB.pages.raid.frame.spec)
check("with them there is", f.some.shown == true)
for _, e in ipairs(f.items) do if e[1] ~= 5 then f.want[e[1]] = true end end
f.items = { { 1, 2 }, { 2, 5 }, { 3, 5 }, { 4, 5 }, { 5, 1 } }
f.some.scripts.OnClick(f.some)
local g = f.beside
check("it opens the list of materials beside the window", g and g:IsShown() and f.side == true)
check("ticked: what you have enough of", f.brings(11) and f.brings(15) and not f.brings(13) and not f.brings(12) and not f.brings(14))
check("each says how many it takes and how many you have", g.rows[1].name:GetText() == "50 Herb" and plain(g.rows[1].value:GetText()) == "you have 60" and plain(g.rows[2].value:GetText()) == "you have 1" and plain(g.rows[3].value:GetText()) == "none", plain(g.rows[2].value:GetText()))
check("what you'd pay them back", plain(g.sum:GetText()) == "You pay them back about" and plain(g.cost:GetText()):find("1") ~= nil, plain(g.cost:GetText()))
g.rows[2].tick.scripts.OnClick(g.rows[2].tick)
check("a tick of your own stays", f.brings(13) == true)
local how, ids = f.deal()
check("some of each: which ones go with it", how == "s" and table.concat(ids, ",") == "11,13,15", table.concat(ids or {}, ","))
check("in words, for Discord", RQ.words({ { 1, 2 }, { 3, 1 } }, "s", { 11, 13 }) == "Looking for a crafter: 2x Flask A, 1x Elixir C. I'll bring 40x Herb, 2x Lotus and pay for the rest.", RQ.words({ { 1, 2 }, { 3, 1 } }, "s", { 11, 13 }))
for _, id in ipairs({ 12, 14 }) do f.bring[id] = true end
check("all ticked is the same as having them", f.deal() == "h")
for _, id in ipairs({ 11, 12, 13, 14, 15 }) do f.bring[id] = false end
check("none ticked is the same as paying", f.deal() == "p")
f.want[5] = true for _, id in ipairs({ 11, 12, 13, 14, 15 }) do f.bring[id] = true end f.draw()
check("something Margin has no recipe for: never \"all of it\"", f.deal() == "s" and plain(g.sum:GetText()) == "They buy what Tea E takes, too.", plain(g.sum:GetText()))
f.want[5] = nil
g:Hide()
check("closed with its x: the pick stays, a click opens it again", f.side == false and f.mats == "s")
f.some.scripts.OnClick(f.some)
check("open again", f.side and g:IsShown())
f.have.scripts.OnClick(f.have)
check("I have them closes it", not g:IsShown() and f.mats == "h")
f.some.scripts.OnClick(f.some)
f.bring = { [11] = true, [13] = true, [15] = true }
f.draw()
SENT = {}
f.go.scripts.OnClick(f.go)
local o = RQ.mine()
check("sent: what you bring first, then the ask older versions understand", #SENT == 2 and SENT[1] == "1;M;" .. o.id .. ";11,13,15" and SENT[2] == "1;A;" .. o.id .. ";p;1x2,2x5,3x5,4x5", table.concat(SENT, " / "))
check("no error so far", HB.lastError == nil, HB.lastError)
-- many materials: more than one message, none too long
o.brings = {} for i = 1, 60 do o.brings[i] = 100000 + i end
SENT = {} hear("1;H", "Late Comer") pass(70)
local long, ms = 0, 0
for _, t in ipairs(SENT) do long = math.max(long, #t) if t:find("^1;M") then ms = ms + 1 end end
check("split over messages the game lets through", ms >= 2 and long <= 250, ms .. " / " .. long)
REFUSE = ";M;" d.req.out, d.req.askedAt = nil, nil
check("refused: not asked at all, rather than asked wrong", RQ.ask({ { 1, 1 } }, "GUILD", "s", { 11 }) == nil and RQ.mine() == nil)
REFUSE = nil
RQ.cancel()

-- ---- being asked
RQ.learn("Alchemy", { [1] = { qty = 1, reagents = { { id = 11, qty = 20 }, { id = 13, qty = 1 }, { id = 12, qty = 1 } } }, [2] = { qty = 1, reagents = { { id = 11, qty = 2 }, { id = 15, qty = 2 }, { id = 12, qty = 1 } } },
  [3] = { qty = 1, reagents = { { id = 15, qty = 2 }, { id = 12, qty = 1 } } }, [4] = { qty = 2, reagents = { { id = 14, qty = 3 }, { id = 12, qty = 1 } } } }, 300)
HAVE, BANK = {}, {}
hear("1;M;7;11,13,0,99999999")
check("what they bring waits for the ask", next(d.req.inb) == nil)
hear("1;A;7;p;1x2,2x5,3x5,4x5,5x1")
local K1 = "Brann Oakes#7"
local e = d.req.inb[K1]
check("kept with it", e and e.mats == "s" and e.brings[11] and e.brings[13] and not e.brings[99999999] and #e.items == 4 and e.other[1][1] == 5)
check("RQ.brings", RQ.brings(e, 11) and not RQ.brings(e, 12) and RQ.brings({ mats = "h" }, 1) and not RQ.brings({ mats = "p" }, 1))
check("the alert: every item, what they bring, how much of it you can make", A():IsShown() and A().line:GetText() == "Brann Oakes needs 5 items" and A().strip[5].icon.shown and not A().strip[6].icon.shown
  and A().sub:GetText() == "Brings 2 of 5 materials. You can make 4 of the 5." and A().see.shown, A().sub:GetText())
A().see.scripts.OnClick(A().see)
local p = HB.pages.requests.frame
check("See it all opens that request", HB.current() == "requests" and p.open == K1 and HB.lastError == nil, HB.lastError)
A():Hide()
local function col(side) local t = {} for _, l in ipairs(p.lines) do if l.shown and l[side].shown then local c = l[side] t[#t + 1] = plain((c.label:GetText() or "") .. (c.name:GetText() or "") .. ((c.value:GetText() or "") ~= "" and " = " .. c.value:GetText() or "")) end end return table.concat(t, " | ") end
check("all of it at the left, also what you can't make", col("L") == "TO MAKE | 2 Flask A | 5 Elixir B | 5 Elixir C | 5 Potion D | 1 Tea E = you can't make it | You can make 4 of the 5.", col("L"))
check("at the right what you buy with its price, then what they bring", col("R"):find("^YOU BUY, THEY PAY YOU BACK = about .* | 15 Vial = .* | 20 Leaf = .* | 9 Oil = .* | BRANN OAKES BRINGS | 50 Herb | 2 Lotus$") ~= nil, col("R"))
check("the row says it short", plain(p.rows[1].name:GetText()) == "Brann Oakes needs 5 items" and plain(p.rows[1].sub:GetText()):find("^brings 2 of 5 materials") ~= nil, plain(p.rows[1].sub:GetText()))
p.rows[1].scripts.OnClick(p.rows[1])
check("a click closes it, and it stays closed", p.open == false and not p.lines[1].shown)
HB.refresh()
check("(also after a redraw)", p.open == false)
p.rows[1].scripts.OnClick(p.rows[1])
check("and opens it again", p.open == K1 and p.lines[1].shown)

-- told again, by someone who bought a newer version meanwhile, or who had it all along
hear("1;M;7;11,13") hear("1;A;7;p;1x2,2x5,3x5,4x5,5x1")
check("told again: the same, no second one", d.req.inb[K1] == e and e.mats == "s")

-- ---- onto the shopping list
MS.clear() MS.undo = nil
RQ.answer(K1) RQ.toCrafts(K1)
check("only what they don't bring is bought", buys() == "12x15 14x9 15x20", buys())
check("each craft with its own materials, and whose it is", crafts() == "2 Flask A for Brann Oakes: 40 Herb bring, 2 Lotus bring, 2 Vial buy; 5 Elixir B for Brann Oakes: 10 Herb bring, 10 Leaf buy, 5 Vial buy; "
  .. "5 Elixir C for Brann Oakes: 10 Leaf buy, 5 Vial buy; 3 Potion D for Brann Oakes: 9 Oil buy, 3 Vial buy", crafts())
HB.open("list")
p = HB.pages.list.frame
check("the page opens without errors", HB.lastError == nil, HB.lastError)
local shown = 0 for _, b in ipairs(p.C) do if b.shown then shown = shown + 1 end end
check("all four crafts, in full", shown == 4 and p.craft.shown and not p.have.shown and plain(p.C[1].name:GetText()) == "2 Flask A" and plain(p.C[1].mats:GetText()) == "40 Herb, 2 Lotus, 2 Vial" and plain(p.C[1].who:GetText()) == "for Brann Oakes", shown)
check("a potion made two at a time says how many potions", plain(p.C[4].name:GetText()) == "6 Potion D", plain(p.C[4].name:GetText()))
check("what each colour means", plain(p.craft.note:GetText()) == "you have it   to buy   they bring it", plain(p.craft.note:GetText()))
-- what you have goes to one craft at a time
HAVE[15], HAVE[12] = 10, 100 MS.forgetFor() HB.refresh()
check("ten leaves cover one of the two that need ten", crafts():find("10 Leaf have, 5 Vial have; 5 Elixir C for Brann Oakes: 10 Leaf buy", 1, true) ~= nil, crafts())
check("what a material on the list is for", MS.forText(14) == "for Potion D" and MS.forText(15) == "for 2 crafts" and MS.forText(12) == "for all 4 crafts" and MS.forText(11) == nil and #select(2, MS.forText(15)) == 2, MS.forText(12))

-- the bug: someone who brings everything, on an empty list
MS.clear() MS.undo = nil
hear("1;A;8;h;2x5,3x3", "Zul Marrow")
if A():IsShown() then A():Hide() end
RQ.answer("Zul Marrow#8") RQ.toCrafts("Zul Marrow#8")
HB.open("list")
check("nothing to buy, and the crafts are there all the same", MS.list() == nil and #p.crafts == 2 and p.craft.shown and plain(p.h.sub:GetText()) == "Nothing to buy. 2 crafts to make.", plain(p.h.sub:GetText()))
MS.addTable({ make = { { 3, 2 } }, buy = { { 15, 4 }, { 12, 2 } } })
check("your own beside theirs, not mixed", crafts() == "5 Elixir B for Zul Marrow: 10 Herb bring, 10 Leaf bring, 5 Vial bring; 3 Elixir C for Zul Marrow: 6 Leaf bring, 3 Vial bring; 2 Elixir C: 4 Leaf have, 2 Vial have", crafts())
-- the list clears itself once all is bought: the crafts stay until they're made
MS.clear(true)
check("everything bought: the crafts stay on the page", MS.list() == nil and #MS.toCraft() == 3)

-- ---- making them
HAVE[3] = 1 fireAll("BAG_UPDATE_DELAYED")
check("one made: theirs first", crafts():find("2 Elixir C for Zul Marrow", 1, true) ~= nil and crafts():find("; 2 Elixir C:", 1, true) ~= nil, crafts())
HAVE[3] = 3 fireAll("BAG_UPDATE_DELAYED")
check("theirs done: off the list, yours stays", not crafts():find("Elixir C for", 1, true) and crafts():find("2 Elixir C:", 1, true) ~= nil, crafts())
HAVE[3] = 0 fireAll("BAG_UPDATE_DELAYED")
check("handed over: they don't come back", not crafts():find("Elixir C for", 1, true) and crafts():find("2 Elixir C:", 1, true) ~= nil, crafts())
BANK[2] = 0 HAVE[2] = 0
WHO = "Alt Reed-Forever" HAVE[3] = 9 fireAll("BAG_UPDATE_DELAYED")
check("another character who carries nine: not made now", crafts():find("2 Elixir C:", 1, true) ~= nil, crafts())
HAVE[3], BANK[3] = 0, 9 fireAll("BAG_UPDATE_DELAYED") HAVE[3], BANK[3] = 9, 0 fireAll("BAG_UPDATE_DELAYED")
check("into the bank and back: not made either", crafts():find("2 Elixir C:", 1, true) ~= nil, crafts())
WHO = "Mira Vale-Forever" HAVE[3], BANK[3] = 0, 0 fireAll("BAG_UPDATE_DELAYED")
HAVE[3] = 1 fireAll("BAG_UPDATE_DELAYED")
check("one of yours made", crafts():find("1 Elixir C:", 1, true) ~= nil, crafts())
MS.loading = true HAVE[3] = 0 fireAll("BAG_UPDATE_DELAYED") HAVE[3] = 1 MS.loading = nil fireAll("BAG_UPDATE_DELAYED")
check("bags that read empty for a moment at login: not made twice", crafts():find("1 Elixir C:", 1, true) ~= nil, crafts())
MS.loading = true fireAll("PLAYER_LOGIN")
check("(a login starts that wait, and it ends)", MS.loading == nil)
HAVE[3] = 0 MS.dropCraft(3)
-- Done on their request takes their crafts off, and only theirs
MS.addTable({ make = { { 2, 4 } }, buy = { { 15, 8 } } })
HAVE[2] = 2 fireAll("BAG_UPDATE_DELAYED")
check("two of theirs made", crafts():find("^3 Elixir B for Zul Marrow") ~= nil and crafts():find("4 Elixir B:", 1, true) ~= nil, crafts())
RQ.drop("Zul Marrow#8")
check("Done: theirs go, yours are all still to make", crafts():find("Zul", 1, true) == nil and crafts():find("^4 Elixir B:") ~= nil, crafts())
MS.clear() MS.undo = nil
-- an entry kept by an older version
d.crafts = { { id = 3, n = 4, base = 0, at = clock } } HAVE[3] = 1
check("a craft kept by an older version still counts", MS.toCraft()[1].n == 3)
HAVE[3] = 0 fireAll("BAG_UPDATE_DELAYED")
check("and keeps what was made", MS.toCraft()[1].n == 3, MS.toCraft()[1].n)
MS.clear() MS.undo = nil HAVE = {}

-- ---- the longest there can be: eight items, yours on the page too
local many = {} for i = 21, 28 do N[i] = "Thing " .. i many[i] = { qty = 1, reagents = { { id = i + 100, qty = 1 }, { id = i + 200, qty = 2 }, { id = i + 300, qty = 3 } } } N[i + 100], N[i + 200], N[i + 300] = "M" .. i, "O" .. i, "Q" .. i end
RQ.learn("Alchemy", many, 300)
d.req.out = { id = 5, at = clock, me = "Mira Vale", ch = "GUILD", mats = "h", items = { { 21, 1 }, { 22, 1 }, { 23, 1 }, { 24, 1 }, { 25, 1 }, { 26, 1 } }, by = {} }
pass(100) hear("1;A;70;p;21x1,22x1,23x1,24x1,25x1,26x1,27x1,28x1", "Big Asker") if A():IsShown() then A():Hide() end
hear("1;A;71;h;21x1", "Small Asker") if A():IsShown() then A():Hide() end
d.req.inb["Big Asker#70"].at = clock + 5
HB.open("home") HB.open("requests")
p = HB.pages.requests.frame
check("the newest is open, without errors", p.open == "Big Asker#70" and HB.lastError == nil, HB.lastError)
check("your own keeps to four lines and says there's more", p.out[4].shown and not p.out[5].shown and plain(p.mine.note:GetText()):find("1%-4 of 6") ~= nil, plain(p.mine.note:GetText()))
local n = 0 for _, l in ipairs(p.lines) do if l.shown then n = n + 1 end end
check("as many lines as fit, and it says how many there are", n > 3 and n < 25 and p.lineMax == 25 - n + 1 and plain(p.box.note:GetText()):find("^lines 1%-" .. n .. " of 25") ~= nil, plain(p.box.note:GetText()))
for i = 1, 40 do p.box.scripts.OnMouseWheel(p.box, -1) end
check("scrolls to the last one, then on to the next request", p.lineFirst == 1 or p.lineFirst == p.lineMax, p.lineFirst)
check("no errors at all", HB.lastError == nil, HB.lastError)
RQ.answer("Big Asker#70") RQ.toCrafts("Big Asker#70")
HB.open("list")
p = HB.pages.list.frame
local cn, bn = 0, 0 for _, b in ipairs(p.C) do if b.shown then cn = cn + 1 end end for _, b in ipairs(p.B.rows) do if b.shown then bn = bn + 1 end end
check("24 materials and 8 crafts: both parts get rows and say there's more", cn >= 2 and bn >= 3 and plain(p.buy.more:GetText()):find("of 24") ~= nil and plain(p.craft.more:GetText()):find("of 8") ~= nil, bn .. "/" .. cn .. " " .. plain(p.buy.more:GetText()) .. " " .. plain(p.craft.more:GetText()))
-- what you have of the materials you'd buy, and that you said yes
HAVE[321] = 3
HB.open("requests", "Big Asker#70")
check("the materials you already have say so", table.concat((function() local t = {} for _, l in ipairs(HB.pages.requests.frame.lines) do t[#t + 1] = plain(l.R.name:GetText()) end return t end)(), " "):find("3 Q21  you have it", 1, true) ~= nil)
check("and the row that you said yes", plain(HB.pages.requests.frame.rows[1].sub:GetText()):find("^you said yes, pays for yours") ~= nil, plain(HB.pages.requests.frame.rows[1].sub:GetText()))
HB.open("list")
check("inside the page", (p.craft.h or 0) >= 0 and HB.lastError == nil, HB.lastError)
-- ---- the pretend one (/margin crafts test): all of it, and nobody hears
MS.clear() MS.undo = nil d.req = { inb = {} }
N[13510], N[13444] = "Flask T", "Potion M"
MarginPrices.raid.recipes[13510], MarginPrices.raid.recipes[13444] = "1:11*20+13*1", "1:14*2+12*1"
pass(200) SENT = {}
RQ.command("test")
check("the pretend request is up like a real one", A():IsShown() and A().line:GetText() == "Test Player needs 2 items" and A().sub:GetText() == "Brings 2 of 4 materials. You can make all of it.", A().sub:GetText())
A().yes.scripts.OnClick(A().yes)
RQ.toCrafts("Test Player#0")
check("onto the shopping list like a real one", buys() == "12x5 13x2" and #MS.toCraft() == 2, buys())
RQ.check()
check("nothing of it was sent", #SENT == 0, table.concat(SENT, " / "))
RQ.command("test")
check("again: a new one, its old crafts gone", d.req.inb["Test Player#0"] and not d.req.inb["Test Player#0"].yes and #MS.toCraft() == 0, #MS.toCraft())
RQ.drop("Test Player#0")
done()
