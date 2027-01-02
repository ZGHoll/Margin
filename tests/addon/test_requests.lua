-- Craft requests (12/22/2026): two players on the guild channel. Only what your characters can make, only from guild or
-- party, one alert at a time, never in combat or a dungeon; nothing kept from people who take it back.
dofile((arg[0]:match("^(.*)/") or ".") .. "/setup.lua")
local ADDON = ROOT .. "/addon/MarginScanner/"
AuctionHouseFrame = nil
local SENT, SOUNDS = {}, 0
C_ChatInfo = { RegisterAddonMessagePrefix = function() end, SendAddonMessage = function(p, t, c) SENT[#SENT + 1] = { p, t, c } return 0 end }
IsInGuild = function() return true end
GetNumGroupMembers = function() return 1 end
IsInRaid = function() return false end
PlaySoundFile = function(f) SOUNDS = SOUNDS + 1 SOUNDFILE = f end
UnitName = function() return "Mira Vale" end
local clock, tick = 1800000000, 1000
GetServerTime = function() return clock end
time = function() return clock end
GetTime = function() return tick end
local function pass(s) clock = clock + s tick = tick + s end
for _, f in ipairs({ "MarginHub", "MarginHubFan", "MarginHubPages", "MarginHubPlan", "MarginHubTrade", "MarginHubWhere", "MarginHubRaid", "MarginHubBags", "MarginHubNext", "MarginRaidList", "MarginRequests" }) do dofile(ADDON .. f .. ".lua") end
MarginHouse.detected, MarginHouse.confirmed = "1:113", true
local d, RQ, HB, HR = MarginGold.db(), MarginRequests, MarginHub, MarginHubRaid
d.house = "1:113"
MarginPrices.raid = { hours = 4, items = { [1] = { "Flask A", 1, "", 120, "flask", 0 }, [4] = { "Potion D", 1, "", 0, "potion", 0 }, [6] = { "Rune E", 2, "", 0, "rune", 0 }, [7] = { "Bound F", 2, "", 0, "potion", 1 } },
  specs = { { "Priest", "Holy", "Healer", { { 1, 0, 1 }, { 4, 10, 1 }, { 6, 6, 1 }, { 7, 2, 1 } } } }, prices = {} }
MarginParty = MarginParty or {}
MarginParty.nameOf = function() return "Mira Vale" end
local function hear(t, ch, from) RQ.receive("MarginCraft", t, ch or "GUILD", from or "Brann Oakes") end
local function count(t) local n = 0 for _ in pairs(t) do n = n + 1 end return n end
local A = function() return MarginToolsCraftAlert end

-- your recipes
hear("1;A;111111;h;4x5")
check("nothing you can make: not kept, no alert", d.req == nil or count(d.req.inb) == 0 and A() == nil)
RQ.learn("Alchemy", { [4] = { qty = 2, reagents = { { id = 11, qty = 3 }, { id = 12, qty = 1 } } }, [44] = { qty = 1, reagents = {} } })
local r = RQ.recipe(4)
check("a recipe is kept with what it takes", r and r.many == 2 and r.mats[1][1] == 11 and r.mats[1][2] == 3 and r.char == nil)
check("part of an id isn't it", RQ.recipe(44) ~= nil and RQ.recipe(14) == nil and RQ.recipe(444) == nil)
d.recipes["Zul Reed-Realm"] = { Alchemy = "1=1:9*1" }
check("an alt's recipe counts, and says whose", RQ.recipe(1).char == "Zul Reed")

-- being asked
hear("1;A;111111;h;4x5,99x2")
local key = "Brann Oakes#111111"
check("asked: kept, only what you can make", d.req.inb[key] and #d.req.inb[key].items == 1 and d.req.inb[key].items[1][2] == 5)
check("the alert is up, with a blip", A() and A():IsShown() and SOUNDS == 1 and A().line:GetText() == "Brann Oakes needs 2 items", A() and A().line:GetText())
check("both items on it, the one you can't make dim, and it says so", A().strip[1].n:GetText() == "5" and A().strip[2].n:GetText() == "2" and A().strip[2].icon.shown and not A().strip[3].icon.shown
  and A().sub:GetText() == "Brings all the materials. You can make 1 of the 2." and A().yes.text:GetText() == "I can make 1", A().sub:GetText())
hear("1;A;111111;h;4x5")
check("told again: no second alert or blip", SOUNDS == 1 and count(d.req.inb) == 1)
hear("1;A;222222;p;4x9", "GUILD", "Tolan Reed")
check("another waits for the first to go", SOUNDS == 1 and A().line:GetText():find("Brann", 1, true))
SENT = {}
A().yes.scripts.OnClick(A().yes)
check("I can make it: said to the guild", SENT[1] and SENT[1][1] == "MarginCraft" and SENT[1][2] == "1;Y;111111;4" and SENT[1][3] == "GUILD" and d.req.inb[key].yes, SENT[1] and SENT[1][2])
A().scripts.OnUpdate(A(), 1)
check("then the next one shows", A():IsShown() and A().line:GetText():find("Tolan Reed", 1, true) ~= nil and SOUNDS == 2, A().line:GetText())
hear("1;X;222222", "GUILD", "Brann Oakes")
check("only the one who asked can take it back", count(d.req.inb) == 2)
hear("1;X;222222", "GUILD", "Tolan Reed")
check("taken back: gone", count(d.req.inb) == 1)
A():Hide()
-- a new ask replaces that person's old one; no alert twice in a minute
hear("1;A;333333;h;4x1")
check("one ask per person", count(d.req.inb) == 1 and d.req.inb["Brann Oakes#333333"] ~= nil and SOUNDS == 2)
-- busy
pass(120)
InCombatLockdown = function() return true end
hear("1;A;444444;h;4x1")
check("in combat it waits", SOUNDS == 2 and not A():IsShown() and d.req.inb["Brann Oakes#444444"] ~= nil)
InCombatLockdown = function() return false end
fireAll("PLAYER_REGEN_ENABLED")
check("... and shows after", SOUNDS == 3 and A():IsShown())
A():Hide()
-- what's not an ask
local before = count(d.req.inb)
hear("1;A;5;x;4x1", nil, "X Y") hear("2;A;5;h;4x1", nil, "X Y") hear("junk", nil, "X Y") hear("1;A;5;h;4x0", nil, "X Y") hear("1;A;5;h;4x1", "WHISPER", "X Y") hear("1;A;5;h;4x1", nil, "Mira Vale") hear("1;A;5;h;4x1", nil, "Mira Vale-Realm")
RQ.receive("MarginTools", "1;A;5;h;4x1", "GUILD", "X Y")
check("junk, other channels and your own echo: nothing", count(d.req.inb) == before)
hear("1;A;6;h;4x1", nil, "Ann Bell-Forever")
check("a realm on the name is left off", d.req.inb["Ann Bell#6"] ~= nil)
A():Hide()
for i = 1, 30 do hear("1;A;" .. (700 + i) .. ";h;4x1", nil, "Crowd " .. i) pass(1) end
check("never more than 20 kept", count(d.req.inb) == 20, count(d.req.inb))
pass(86401)
check("a day old: gone", #RQ.inbox() == 0)
d.craftAsk = false
hear("1;A;8;h;4x1", nil, "Off Test")
check("switched off: nothing", count(d.req.inb) == 0)
d.craftAsk = nil
-- materials onto the shopping list
MarginShop.clear() MarginShop.undo = nil
hear("1;A;9;p;4x5", nil, "Pay Er")
RQ.toCrafts("Pay Er#9")
local l = MarginShop.list()
check("add to my crafts: enough crafts, and the materials", l and l.make[1][1] == 4 and l.make[1][2] == 3 and l.buy[1][2] == 9 and l.buy[2][2] == 3 and d.req.inb["Pay Er#9"].added)

-- asking
if A():IsShown() then A():Hide() end
MarginToolsHome = nil
HB.open("raid")
check("no errors on the Raid page", HB.lastError == nil, HB.lastError)
local p = HB.pages.raid.frame
check("the link is there", p.ask and p.ask:IsShown())
local f = RQ.openAsk(p.spec)
check("what a crafter could make: no runes, nothing bound", #f.items == 2 and f.items[1][1] == 1 and f.items[2][1] == 4, #f.items)
SENT = {}
f.go.scripts.OnClick(f.go)
check("nothing ticked: said, nothing sent", #SENT == 0 and f.note:GetText():find("Tick", 1, true) ~= nil)
f.rows[2].tick.scripts.OnClick()
f.go.scripts.OnClick(f.go)
local o = RQ.mine()
check("asked", o and SENT[1][2] == "1;A;" .. o.id .. ";h;4x10" and SENT[1][3] == "GUILD" and not f:IsShown() and HB.current() == "requests", SENT[1] and SENT[1][2])
check("the Requests page draws", HB.lastError == nil, HB.lastError)
local ok, why = RQ.ask({ { 4, 1 } }, "GUILD", "h")
check("not again right away", not ok and why:find("2 min", 1, true) ~= nil, why)
SOUNDS = 0
if A():IsShown() then A():Hide() end
hear("1;Y;" .. o.id .. ";4,1", nil, "Tolan Reed")
hear("1;Y;" .. o.id .. ";4", nil, "Tolan Reed")
hear("1;Y;12;4", nil, "Ann Bell")
check("answered: who, once, and only yours", #o.by[4] == 1 and o.by[4][1] == "Tolan Reed" and o.by[1] == nil and SOUNDS == 1)
local q = HB.pages.requests.frame
check("the page says who can", q.out[1].value:GetText():find("Tolan Reed can", 1, true) ~= nil and q.out[1].tell:IsShown(), q.out[1].value:GetText())
-- someone logs in later
local After, waits = C_Timer.After, {}
C_Timer.After = function(s, fn) waits[#waits + 1] = { s, fn } end
pass(20) SENT = {} hear("1;H", nil, "Late Comer") hear("1;H", nil, "Late Two")
check("just asked: a login isn't told at once, but isn't forgotten", #SENT == 0 and #waits == 1 and waits[1][1] >= 42 and waits[1][1] <= 46, #waits)
pass(45) waits[1][2]()
check("... it's told when the minute is up", #SENT == 1 and SENT[1][2]:find("^1;A;" .. o.id) ~= nil, #SENT)
pass(5) SENT, waits = {}, {} hear("1;H", nil, "Late Three")
check("one more right after: told too", #waits == 1)
RQ.mine().ch = "PARTY" waits[1][2]() RQ.mine().ch = "GUILD"
C_Timer.After = After
SENT = {}
pass(100) hear("1;H", nil, "Late Comer")
check("a crafter logging in is told", #SENT == 1 and SENT[1][2]:find("^1;A;" .. o.id) ~= nil, #SENT)
SENT = {} RQ.cancel()
check("cancelled: everyone's told", SENT[1][2] == "1;X;" .. o.id and RQ.mine() == nil)
-- who's on, and what they can make
SENT = {}
RQ.learn("Alchemy", { [4] = { qty = 2, reagents = { { id = 11, qty = 3 }, { id = 12, qty = 1 } } } }, 285)
pass(70) hear("1;Q;1,4,6", nil, "Ann Bell") hear("1;Q;1,4,6", nil, "Ann Bell")
check("asked who can: your characters' professions, once", #SENT == 1 and SENT[1][2] == "1;K;Alchemy:285:1+4", SENT[1] and SENT[1][2])
hear("1;K;Alchemy:300:1+4,Cooking:225:", nil, "Tolan Reed") hear("1;K;Alchemy:120:", nil, "Low Bie") hear("1;K;Alchemy:260:4", nil, "Brann Oakes") hear("1;K;junk", nil, "X Y")
local w, by = RQ.crafters({ { 1, 1 }, { 4, 1 } })
check("the ones who can first, with their level", #w == 3 and w[1].name == "Tolan Reed" and w[1].level == 300 and w[1].n == 2 and w[2].name == "Brann Oakes" and w[3].n == 0, #w)
check("and who for each item", table.concat(by[4], ",") == "Brann Oakes,Tolan Reed" and #by[1] == 1)
pass(70) SENT = {}
f = RQ.openAsk(p.spec)
check("opening the window asks who's on", SENT[1] and SENT[1][2] == "1;Q;1,4", SENT[1] and SENT[1][2])
check("whoever doesn't answer any more is gone", #RQ.crafters({ { 4, 1 } }) == 0)
hear("1;K;Alchemy:300:1+4,Cooking:225:", nil, "Tolan Reed") hear("1;K;Alchemy:260:4", nil, "Brann Oakes")
check("the window lists them", f.folk[1].name:GetText():find("Tolan Reed", 1, true) and f.folk[1].name:GetText():find("Alchemy 300", 1, true) and f.folk[1].value:GetText():find("all of it", 1, true) ~= nil and f.rows[2].value:GetText():find("Brann Oakes +1", 1, true) ~= nil, f.rows[2].value:GetText())
-- the one you click stays picked (Zach, 12/22/2026)
local painted, paintWas, whispered, whisperWas = {}, MarginUI.paint, nil, RQ.whisper
MarginUI.paint = function(fill, st) painted[fill] = st return paintWas(fill, st) end
RQ.whisper = function(n) whispered = n end
local function lit() local o = {} for i, b in ipairs(f.folk) do if painted[b.fill] == "on" then o[#o + 1] = b.id end end return table.concat(o, ",") end
f.draw()
check("nobody picked at first", lit() == "", lit())
f.folk[2].scripts.OnClick(f.folk[2])
check("a click whispers them and keeps them lit", whispered == "Brann Oakes" and lit() == "Brann Oakes", lit())
check("and says who Ask goes to", f.note:GetText():find("Whispering Brann Oakes", 1, true) and f.note:GetText():find("everyone here", 1, true) ~= nil, f.note:GetText())
hear("1;K;Alchemy:300:1+4", nil, "Aaa First")
check("still the same person when the list moves", lit() == "Brann Oakes" and f.folk[3].id == "Brann Oakes", lit())
f.folk[1].scripts.OnClick(f.folk[1])
check("another click moves it", whispered == "Aaa First" and lit() == "Aaa First", lit())
RQ.folk["Aaa First"] = nil f.draw()
check("gone offline: nobody lit, the usual note", lit() == "" and f.note:GetText():find("Whispering", 1, true) == nil, f.note:GetText())
f:Hide() f = RQ.openAsk(p.spec)
check("opened again: nobody picked", lit() == "", lit())
MarginUI.paint, RQ.whisper = paintWas, whisperWas
check("opened again: not asked again right away", #SENT == 1)
f:Hide()
d.craftAsk = false SENT = {} hear("1;Q;1,4", nil, "Late Q") d.craftAsk = nil
check("switched off: nobody hears what you can make", #SENT == 0)
-- the review's cases (12/22/2026)
if A():IsShown() then A():Hide() end
d.req.inb = {} pass(200) SOUNDS = 0
hear("1;A;51;h;4x5", nil, "Re Ask") hear("1;A;52;h;4x6", nil, "Re Ask") hear("1;X;51", nil, "Re Ask")
A().scripts.OnUpdate(A(), 1)
check("asked again while the first is on screen: the new one takes its place", A():IsShown() and A().key == "Re Ask#52" and count(d.req.inb) == 1, A().key)
hear("1;X;52", nil, "Re Ask") A().scripts.OnUpdate(A(), 1)
check("taken back while on screen: the alert goes", not A():IsShown())
hear("1;A;53;h;4x5", nil, "Yes Man") RQ.answer("Yes Man#53") SENT = {} hear("1;A;53;h;4x5", nil, "Yes Man")
check("they ask again after you said yes: said again", SENT[1] and SENT[1][2] == "1;Y;53;4")
GetGuildInfo = function() return "Other Guild" end d.req.inb["Yes Man#53"].guild, d.req.inb["Yes Man#53"].yes = "First Guild", nil
SENT = {} RQ.answer("Yes Man#53")
check("a character in another guild doesn't answer there", #SENT == 0 and not d.req.inb["Yes Man#53"].yes)
GetGuildInfo = nil A():Hide() d.req.inb = {}
-- refused takeback
d.req.askedAt = nil RQ.ask({ { 4, 1 } }, "GUILD", "h")
local real, id = C_ChatInfo.SendAddonMessage, RQ.mine().id
C_ChatInfo.SendAddonMessage = function() return 3 end RQ.cancel() C_ChatInfo.SendAddonMessage = real
SENT = {} fireAll("PLAYER_REGEN_ENABLED")
check("a refused takeback is said when it can be, once", RQ.mine() == nil and #SENT == 1 and SENT[1][2] == "1;X;" .. id and d.req.back == nil, #SENT)
-- the same question from many: one answer; never more than six a minute
pass(120) SENT = {}
for i = 1, 30 do hear("1;Q;4", nil, "Asker " .. i) end
check("the same question from 30 people: one answer", #SENT == 1, #SENT)
for i = 1, 30 do hear("1;Q;4," .. i, nil, "Asker " .. i) end
check("at most six answers a minute", #SENT == 6, #SENT)
-- who's on: only while they are, and only where you ask
for k in pairs(RQ.folk) do RQ.folk[k] = nil end
hear("1;K;Schmiedek\195\188nste:200:4", "PARTY", "Party Pal") hear("1;K;Alchemy:300:4", nil, "Guild Pal")
local all, g = RQ.crafters({ { 4, 1 } }), RQ.crafters({ { 4, 1 } }, "GUILD")
check("asking the guild lists the guild", #all == 2 and #g == 1 and g[1].name == "Guild Pal")
check("any language's profession names", RQ.crafters({ { 4, 1 } }, "PARTY")[1].prof == "Schmiedek\195\188nste")
pass(601)
check("gone after ten minutes without a word", #RQ.crafters({ { 4, 1 } }) == 0)
-- a dropped profession
RQ.learn("Tailoring", { [77] = { qty = 1, reagents = {} } }, 100)
GetProfessions = function() return nil, nil end RQ.tidy()
check("the game's list not loaded: nothing goes", RQ.recipe(77) ~= nil)
GetProfessions = function() return 1, nil, nil, nil end GetProfessionInfo = function() return "Alchemy", 0, 299 end RQ.tidy()
check("a dropped profession goes, the other has today's level", RQ.recipe(77) == nil and RQ.recipe(4) ~= nil and d.profLevel[MarginBags.who()].Alchemy == 299)
-- cancelled while the other one was offline
d.req = nil SENT = {}
hear("1;A;70;h;4x5", nil, "Off Line") hear("1;A;71;h;4x5", "PARTY", "Pal Two") if A():IsShown() then A():Hide() end
RQ.check()
local said = {} for _, m in ipairs(SENT) do said[m[3]] = m[2] end
check("at login: are these still wanted?", said.GUILD == "1;S;Off Line#70" and (said.PARTY == nil or said.PARTY == "1;S;Pal Two#71"), said.GUILD)
hear("1;X;70", nil, "Off Line")
check("no longer: it goes, the other stays", d.req.inb["Off Line#70"] == nil and d.req.inb["Pal Two#71"] ~= nil)
d.req.askedAt = nil pass(200) RQ.ask({ { 4, 1 } }, "GUILD", "h")
local ME, id = RQ.mine().me, RQ.mine().id
SENT = {} hear("1;S;" .. ME .. "#" .. id .. ",Some One#5", nil, "Craft Er")
check("still wanted: nothing said, and not for somebody else's", #SENT == 0)
RQ.cancel() SENT = {} hear("1;S;" .. ME .. "#" .. id, nil, "Craft Er") hear("1;S;" .. ME .. "#" .. id, nil, "Craft Er")
check("cancelled: said once", #SENT == 1 and SENT[1][2] == "1;X;" .. id, #SENT)
SENT = {} RQ.sayGone()
check("you log in later: said again", #SENT == 1 and SENT[1][2] == "1;X;" .. id)
d.req.gone[id].at = d.req.gone[id].at - 90000 SENT = {} RQ.sayGone()
check("after a day it's forgotten", #SENT == 0 and next(d.req.gone) == nil)
local fh = io.open((SOUNDFILE:gsub("\\", "/"):gsub("^Interface/AddOns", "addon")), "rb")
check("the sound is ours and in the download", fh ~= nil, SOUNDFILE) if fh then fh:close() end
d.req = nil
-- the page stays while you empty it
hear("1;A;60;h;4x5", nil, "Last One") A():Hide() HB.open("requests") RQ.drop("Last One#60")
check("removing the last one stays on the page", HB.current() == "requests" and HB.lastError == nil, HB.lastError)
pass(700)
SENT = {} RQ.hello() RQ.hello()
check("hello once, not at every reload", #SENT == 1 and SENT[1][2] == "1;H")
-- your other characters (a player got one on an alt, not on the main)
do
  local whoWas, nameWas, guildWas = MarginBags.who, MarginParty.nameOf, GetGuildInfo
  local char, g = "Alt Reed", "Alpha"
  MarginBags.who = function() return char .. "-Realm" end
  MarginParty.nameOf = function() return char end
  GetGuildInfo = function() return g end
  d.req, d.recipes = nil, { ["Alt Reed-Realm"] = { Alchemy = "4=2:11*3" } }
  local function hellos() SENT = {} RQ.hello() local n = 0 for _, x in ipairs(SENT) do if x[2] == "1;H" then n = n + 1 end end return n end
  check("the alt says hello, not again at a reload", hellos() == 1 and hellos() == 0)
  pass(60) char = "Main Vale"
  check("the main does too, a minute later", hellos() == 1 and hellos() == 0)
  pass(60) char = "Alt Reed"
  check("and the alt when you're back on it", hellos() == 1)
  A():Hide() pass(700)
  hear("1;A;901;h;4x5", nil, "Asker Two")
  check("shown on the alt", A():IsShown() and A().sub:GetText():find("You can make it", 1, true) ~= nil, A().sub:GetText())
  A():Hide() local n = SOUNDS
  hear("1;A;901;h;4x5", nil, "Asker Two") RQ.remind()
  check("once there", not A():IsShown() and SOUNDS == n)
  char = "Main Vale" RQ.remind()
  check("then once on the main, saying whose recipe it is", A():IsShown() and SOUNDS == n + 1 and A().sub:GetText():find("Your Alt Reed can make it", 1, true) ~= nil, A().sub:GetText())
  A():Hide() RQ.remind() hear("1;A;901;h;4x5", nil, "Asker Two")
  check("not again after that", not A():IsShown() and SOUNDS == n + 1)
  char, g = "Third One", "Beta" RQ.remind()
  check("not on a character in another guild", not A():IsShown())
  char, g = "Fourth One", "Alpha" hear("1;A;901;h;4x5", nil, "Asker Two") RQ.remind()
  check("told again by them: once too", A():IsShown() and SOUNDS == n + 2, SOUNDS - n)
  A():Hide()
  -- one that waited in a dungeon and was lost with the logout
  local inWas = IsInInstance
  IsInInstance = function() return true end
  pass(100) hear("1;A;902;h;4x1", nil, "Asker Three")
  check("in a dungeon it isn't counted as seen", not A():IsShown() and not (d.req.inb["Asker Three#902"].seen or {})["Fourth One-Realm"])
  hear("1;A;902;h;4x1", nil, "Asker Three")
  IsInInstance = inWas
  RQ.flush()
  check("shown once when you're out", A():IsShown() and SOUNDS == n + 3)
  A():Hide()
  check("... not twice", not A():IsShown() and SOUNDS == n + 3)
  -- several at login: one alert
  char = "Fifth One" n = SOUNDS RQ.remind() A():Hide() RQ.remind()
  check("several waiting at login: one alert", SOUNDS == n + 1, SOUNDS - n)
  -- answered or removed: over, on every character
  RQ.answer("Asker Three#902") RQ.drop("Asker Two#901")
  char = "Sixth One" RQ.remind()
  check("answered or removed: no alert on the next character", not A():IsShown())
  hear("1;A;901;h;4x5", nil, "Asker Two")
  check("removed stays removed when they say it again", d.req.inb["Asker Two#901"] == nil and not A():IsShown())
  pass(100) hear("1;A;903;h;4x5", nil, "Asker Two")
  check("a new one from them does show", d.req.inb["Asker Two#903"] ~= nil and A():IsShown())
  pass(90000) hear("1;A;904;h;4x5", nil, "Asker Two") RQ.drop("Asker Two#904")
  check("what you removed is forgotten after a day", d.req.no["Asker Two#901"] == nil and d.req.no["Asker Two#904"] ~= nil)
  A():Hide()
  MarginBags.who, MarginParty.nameOf, GetGuildInfo = whoWas, nameWas, guildWas
  d.req = nil RQ.learn("Alchemy", { [4] = { qty = 2, reagents = { { id = 11, qty = 3 } } } })
end
C_ChatInfo.SendAddonMessage = function() return 3 end
pass(300)
ok, why = RQ.ask({ { 4, 1 } }, "GUILD", "h")
check("the game refuses: said, nothing kept", not ok and why:find("didn't let", 1, true) ~= nil and RQ.mine() == nil)
C_ChatInfo.SendAddonMessage = function(p, t, c) SENT[#SENT + 1] = { p, t, c } return 0 end
IsInGuild = function() return false end
f = RQ.openAsk(p.spec)
check("no guild or party: said, Discord still works", f.note:GetText():find("Join a guild", 1, true) ~= nil and RQ.words({ { 4, 10 } }, "h") == "Looking for a crafter: 10x Potion D. I have the materials.")
local long = {}
for i = 1, 8 do long[i] = { 9999990 + i, 999 } end
IsInGuild = function() return true end SENT = {}
RQ.ask(long, "GUILD", "h")
check("the longest ask fits a message", #SENT[1][2] <= 255, #SENT[1][2])
-- 12/27/2026: your own messages come back to you, maybe under your first name only
IsInGuild = function() return true end
d.req = nil pass(400) SENT = {}
if A() and A():IsShown() then A():Hide() end
MarginParty.nameOf = function() return "Mira Vale" end
RQ.ask({ { 4, 2 } }, "GUILD", "h")
local mine = SENT[#SENT][2]
hear(mine, nil, "Mira Vale") hear(mine, nil, "Mira") hear(mine, nil, "Mira-") hear(mine, nil, "Mira-Realm")
check("your own ask coming back isn't a request, whatever part of your name it carries", count(d.req.inb) == 0 and not (A() and A():IsShown()), count(d.req.inb))
hear(mine, nil, "Mira Stone")
check("somebody else with your first name still counts", d.req.inb["Mira Stone#" .. RQ.mine().id] ~= nil)
d.req.inb = {} if A():IsShown() then A():Hide() end
pass(61) hear("1;A;999111;h;4x1", nil, "Mira")
check("and a first name alone with something you didn't say", d.req.inb["Mira#999111"] ~= nil)
d.req.inb = {} if A():IsShown() then A():Hide() end
-- a list of asks can't make you send a row of messages
SENT = {} pass(100)
local made = {} for i = 1, 25 do made[i] = "Mira Vale#" .. (700000 + i) end
hear("1;S;" .. table.concat(made, ","), nil, "Craft Er")
check("asks you never made: no answer", #SENT == 0, #SENT)
d.req.gone = {} for i = 1, 25 do d.req.gone[700000 + i] = { ch = "GUILD", me = "Mira Vale", at = clock } end
hear("1;S;" .. table.concat(made, ","), nil, "Craft Er")
check("asks that are over: 6 answers a minute at most", #SENT == 6, #SENT)
hear("1;S;" .. table.concat(made, ","), nil, "Craft Er")
check("asked again at once: still 6", #SENT == 6, #SENT)
pass(61) SENT = {} hear("1;S;Mira#700020", nil, "Craft Er")
check("a minute later again, and by first name too", #SENT == 1 and SENT[1][2] == "1;X;700020", #SENT)
-- a new ask takes the old one's place: who was offline and asks about the old one hears it's over
d.req = nil pass(400) SENT = {}
RQ.ask({ { 4, 1 } }, "GUILD", "h") local first = RQ.mine().id
pass(400) RQ.ask({ { 4, 3 } }, "GUILD", "h") local second = RQ.mine().id
SENT = {} hear("1;S;Mira Vale#" .. first .. ",Mira Vale#" .. second, nil, "Craft Er")
check("replaced: over; the new one isn't", #SENT == 1 and SENT[1][2] == "1;X;" .. first, SENT[1] and SENT[1][2])
SENT = {} RQ.sayGone()
check("a replaced one isn't said again at every login", #SENT == 0, #SENT)
-- your yes again, when they say it again: 6 a minute at most as well
d.req = nil pass(400)
for i = 1, 9 do hear("1;A;" .. (800000 + i) .. ";h;4x1", nil, "Buyer " .. string.char(64 + i)) if A():IsShown() then A():Hide() end RQ.answer("Buyer " .. string.char(64 + i) .. "#" .. (800000 + i)) end
SENT = {} for i = 1, 9 do hear("1;A;" .. (800000 + i) .. ";h;4x1", nil, "Buyer " .. string.char(64 + i)) end
check("nine say theirs again at once: six yeses", #SENT == 6 and SENT[1][2]:find("^1;Y;"), #SENT)

-- ---- the second reader's finds before 2.0.9 (12/29/2026)
do
  local MS = MarginShop
  local function buys(id) for _, e in ipairs((MS.list() or { buy = {} }).buy) do if e[1] == id then return e[2] end end return 0 end
  local function crafts() local n = 0 for _, c in ipairs(MS.crafts()) do if c.id == 4 then n = n + c.n end end return n end
  local function yesAdd(who, id) if A():IsShown() then A():Hide() end RQ.answer(who .. "#" .. id) RQ.toCrafts(who .. "#" .. id) end
  local function fresh() MS.clear() MS.undo = nil d.req = nil pass(400) if A():IsShown() then A():Hide() end end
  RQ.learn("Alchemy", { [4] = { qty = 2, reagents = { { id = 11, qty = 3 }, { id = 12, qty = 1 } } } })
  fresh()
  hear("1;A;100001;p;4x10", nil, "Bob Reed") yesAdd("Bob Reed", 100001)
  check("a request's crafts and materials go on the list", crafts() == 5 and buys(11) == 15 and buys(12) == 5, crafts() .. " " .. buys(11) .. " " .. buys(12))
  MS.addTable({ make = {}, buy = { { 11, 7 } } })
  pass(300) local c0 = #CHAT hear("1;A;100002;p;4x16", nil, "Bob Reed")
  check("they changed it: the old one is off the list, yours stays", crafts() == 0 and buys(11) == 7 and buys(12) == 0, crafts() .. " " .. buys(11) .. " " .. buys(12))
  local told = 0 for i = c0 + 1, #CHAT do if CHAT[i]:find("Bob Reed changed their request", 1, true) then told = told + 1 end end
  check("...and it says so, once", told == 1, told)
  yesAdd("Bob Reed", 100002)
  check("the new one counts once", crafts() == 8 and buys(11) == 31, crafts() .. " " .. buys(11))
  hear("1;X;100002", nil, "Bob Reed")
  check("taken back: nothing of it left, yours stays", crafts() == 0 and buys(11) == 7 and count(d.req.inb) == 0 and CHAT[#CHAT]:find("took back their request", 1, true) ~= nil, CHAT[#CHAT])
  -- Remove (or Done) by hand, and one that was never added
  hear("1;A;100003;p;4x10", nil, "Ann Reed") yesAdd("Ann Reed", 100003)
  hear("1;A;100004;p;4x2", nil, "Cid Reed") if A():IsShown() then A():Hide() end c0 = #CHAT
  RQ.drop("Ann Reed#100003")
  check("removed: its materials too", buys(11) == 7 and buys(12) == 0 and crafts() == 0)
  hear("1;X;100004", nil, "Cid Reed")
  check("one that wasn't on the list goes without a word", #CHAT == c0 and buys(11) == 7, CHAT[#CHAT])
  -- a material taken off by hand and added again for yourself isn't the request's any more
  hear("1;A;100005;p;4x10", nil, "Dot Reed") yesAdd("Dot Reed", 100005)
  MS.dropBuy(11) MS.addTable({ make = {}, buy = { { 11, 4 } } }) RQ.drop("Dot Reed#100005")
  check("taken off by hand, added again: yours", buys(11) == 4 and buys(12) == 0, buys(11))
  -- cleared and undone: still knows what's whose
  fresh()
  hear("1;A;100006;p;4x10", nil, "Eve Reed") yesAdd("Eve Reed", 100006)
  MS.clear() RQ.drop("nobody#1") check("cleared", buys(11) == 0) MS.undoClear() check("undone", buys(11) == 15)
  RQ.drop("Eve Reed#100006")
  check("after Clear and Undo: goes the same", buys(11) == 0 and MS.list() == nil and crafts() == 0)
  -- a day later
  hear("1;A;100007;p;4x10", nil, "Fay Reed") yesAdd("Fay Reed", 100007)
  hear("1;A;100008;p;4x10", nil, "Gil Reed") if A():IsShown() then A():Hide() end
  pass(90000) RQ.inbox()
  check("a day later: the one you're making stays, the other goes", d.req.inb["Fay Reed#100007"] ~= nil and d.req.inb["Gil Reed#100008"] == nil)
  for i = 1, 25 do pass(70) hear("1;A;" .. (200000 + i) .. ";p;4x1", nil, "Many " .. string.char(64 + i)) if A():IsShown() then A():Hide() end end
  check("a full inbox never drops the one you're making", d.req.inb["Fay Reed#100007"] ~= nil and count(d.req.inb) == 20, count(d.req.inb))
  pass(7 * 86400) RQ.inbox()
  check("a week later it's gone, materials too", count(d.req.inb) == 0 and buys(11) == 0)

  -- opening one low in the list keeps it in view; scrolling lets go of it
  fresh()
  RQ.learn("Alchemy", { [4] = { qty = 2, reagents = { { id = 11, qty = 3 }, { id = 12, qty = 1 } } }, [5] = { qty = 1, reagents = { { id = 13, qty = 1 } } }, [6] = { qty = 1, reagents = { { id = 14, qty = 1 } } },
    [7] = { qty = 1, reagents = { { id = 15, qty = 1 } } }, [8] = { qty = 1, reagents = { { id = 16, qty = 1 } } } })
  for i = 1, 6 do pass(100) hear("1;A;" .. (300000 + i) .. ";p;4x5,5x5,6x5,7x5,8x5", nil, "Buyer " .. string.char(64 + i)) if A():IsShown() then A():Hide() end end
  HB.open("requests")
  local q = HB.pages.requests.frame
  local function lines() local n = 0 for _, l in ipairs(q.lines) do if l.shown then n = n + 1 end end return n end
  local function drawn(key) for _, b in ipairs(q.rows) do if b.shown and b.key == key then return true end end return false end
  local bad
  for i = 1, 6 do
    q.open, q.first = false, 1 HB.refresh()
    local b = q.rows[i]
    if b.key then local k = b.key b.scripts.OnClick(b) if not (q.open == k and drawn(k) and lines() > 4) then bad = (bad or "") .. i .. " " end end
  end
  check("whichever you click opens, in view", bad == nil, bad)
  q.box.scripts.OnMouseWheel(q.box, 1) q.box.scripts.OnMouseWheel(q.box, 1) q.box.scripts.OnMouseWheel(q.box, 1) q.box.scripts.OnMouseWheel(q.box, 1)
  q.box.scripts.OnMouseWheel(q.box, 1) q.box.scripts.OnMouseWheel(q.box, 1)
  check("the wheel still scrolls the list", q.first == 1, q.first)
  -- "See it all" with Margin's window closed: that request, opened
  HB.toggle() check("closed", not HB.shown())
  pass(100) hear("1;A;300010;p;4x5,5x5", nil, "Hal Reed") pass(100) hear("1;A;300011;p;4x5,5x5", nil, "Ida Reed")
  A().see.scripts.OnClick(A().see)
  check("See it all from a closed window opens the one on the alert", HB.shown() and q.open == "Hal Reed#300010" and drawn("Hal Reed#300010") and lines() > 1, tostring(q.open))
end
done()
