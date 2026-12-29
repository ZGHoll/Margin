-- Scans passed on in the guild and party (MarginScanShare.lua), and the scan that starts by itself.
dofile("tests/addon/setup.lua")
local SS, SC, MA, MH, AH = MarginScanShare, MarginScan, MarginAuction, MarginHouse, C_AuctionHouse
local T, C = 5000, 1798000000
GetTime = function() return T end
GetServerTime = function() return C end
time = function(t) if t then return os.time(t) end return C end
local d = MarginScannerDB.gold
d.house = "1:113"
MarginPrices.houses = { { key = "1:113", name = "Horde \194\183 PvP" }, { key = "1:121", name = "Blackwater \194\183 PvP" } }
MarginPrices.normal = { ["1:113"] = "1001:100,1002:200,1003:300,250612:75000", ["1:121"] = "1001:100" }
MarginPrices.now = { ["1:113"] = "101,202,303,75100,", ["1:121"] = "100," }
MarginPrices.time = C - 4 * 3600
local guild, group, sent, answer = true, 0, {}, 0
IsInGuild = function() return guild end
GetNumGroupMembers = function() return group end
IsInRaid = function() return false end
UnitIsInMyGuild = function() return false end
C_ChatInfo = { RegisterAddonMessagePrefix = function() end, SendAddonMessage = function(p, t, c) if answer == 0 then sent[#sent + 1] = { p, t, c } end return answer end }
local function run(secs, step)
  local till = T + secs
  while T < till do
    T, C = T + (step or 0.5), C + (step or 0.5)
    if MarginUI.quietFrame:IsShown() then MarginUI.quietFrame.scripts.OnUpdate(MarginUI.quietFrame, 0.5) end
    if SS.worker:IsShown() then SS.worker.scripts.OnUpdate(SS.worker, 0.5) end
  end
end
local function scan(house, t, map) local o = {} for id, c in pairs(map) do o[#o + 1] = id .. ":" .. c end MarginScannerDB.scan = MarginScannerDB.scan or {} MarginScannerDB.scan[house] = { t = t, n = #o, p = table.concat(o, ",") } SC.forget() end
local function from(who, list, ch) for _, m in ipairs(list) do SS.receive(m[1], m[2], ch or m[3], who) end end

-- ---- prices as letters
local map = {}
for i = 1, 900 do map[i * 37 + (i % 5)] = (i * 7919) % 9999999 + 1 end
map[282000] = 99999999
local parts, n = SS.pack(map)
local back, long, same = {}, 0, true
for _, p in ipairs(parts) do long = math.max(long, #p) SS.unpack(p, back) end
for id, c in pairs(map) do if back[id] ~= c then same = false end end
for id in pairs(back) do if not map[id] then same = false end end
check("prices come back the same", same and n == 901, n)
check("every part fits in a message", long <= SS.SIZE and #parts > 10, long)
local one = {}
check("a part stands on its own", SS.unpack(parts[3], one) > 0 and next(one) and map[next(one)] == one[next(one)])
check("junk is no part", SS.unpack("!!", {}) == nil and SS.unpack("Z", {}) == nil and SS.unpack("5", {}) == nil and SS.unpack(("Z"):rep(200), {}) == nil)

-- ---- a scan goes out, one message at a time
local mine = { [1001] = 90, [1002] = 210, [250612] = 70000, [5555] = 42 }
for i = 1, 400 do mine[20000 + i] = 1000 + i end
scan("1:113", C, mine)
SS.share("1:113")
run(2)
check("a list begins right away", #sent >= 1 and sent[1][1] == "MarginPx" and sent[1][2]:find("^1;B;%w%w%w%w;1:113;%d+;%d+;404$") and sent[1][3] == "GUILD", sent[1] and sent[1][2])
check("about one message a second", #sent <= 3, #sent)
IsInInstance = function() return true end
local held = #sent
run(30)
check("nothing in a dungeon", #sent == held, #sent - held)
IsInInstance = function() return false end
answer = 3 run(20)
check("too many at once: it waits", #sent == held)
answer = 0 run(120)
local wire = sent
local k = tonumber(wire[1][2]:match(";(%d+);404$"))
check("then all of it, each part once", #wire == k + 1 and not SS.worker:IsShown(), #wire .. " of " .. k + 1)
local most = 0 for _, m in ipairs(wire) do most = math.max(most, #m[2]) end
check("no message too long", most <= 255, most)
check("it's in the log", MarginScannerDB.scanLog[#MarginScannerDB.scanLog]:find("shared 404 prices of 1:113 with the guild", 1, true), MarginScannerDB.scanLog[#MarginScannerDB.scanLog])
sent = {}
C = C + 100 scan("1:113", C, mine) SS.share("1:113") run(20)
check("not again within ten minutes", #sent == 0, #sent)
from("Alt", wire)
check("your own messages coming back do nothing", next((select(2, SS.state()))) == nil)

-- ---- someone else's, on another PC
local function newPC() SS.reset() SC.forget(true) MarginScannerDB.scan = {} sent = {} end
newPC()
check("before: the price file", MA.now(1001) == 101)
from("Alt", wire) run(5)
check("after: their scan, everywhere", MA.now(1001) == 90 and MA.now(250612) == 70000 and select(2, MA.now(1001)) > C - 1000, MA.now(1001))
check("what they didn't find isn't listed", MA.now(1003) == nil, MA.now(1003))
check("an item without a usual price too", MarginScan.price(5555, "1:113") == 42)
check("kept for the next login", MarginScannerDB.scan["1:113"] and MarginScannerDB.scan["1:113"].n == 404)
SC.forget()
check("read again after a /reload", MA.now(1002) == 210)
check("nothing is passed on again", #sent == 0)
-- an older one changes nothing
local newer = { [1001] = 77 }
scan("1:113", C, newer) SS.reset()
from("Alt", wire) run(5)
check("your newer scan stays", MA.now(1001) == 77)
-- parts missing
newPC()
local some = {} for i, m in ipairs(wire) do if i ~= 3 then some[#some + 1] = m end end
from("Alt", some) run(120)
check("a lost part: the rest counts", MA.now(1001) == 90 and MA.now(1003) == 303, tostring(MA.now(1001)) .. " " .. tostring(MA.now(1003)))
-- junk, other channels, the switch
newPC()
SS.receive("MarginPx", "1;B;abcd;1:999;" .. C .. ";3;10", "GUILD", "Alt")
SS.receive("MarginPx", "1;B;abcd;1:113;" .. (C + 9999) .. ";3;10", "GUILD", "Alt")
SS.receive("MarginPx", "1;B;abcd;1:113;" .. C .. ";9999;10", "GUILD", "Alt")
SS.receive("MarginPx", "hello", "GUILD", "Alt")
SS.receive("MarginPx", wire[1][2], "WHISPER", "Alt")
check("unknown houses, the future and nonsense are ignored", next((select(2, SS.state()))) == nil)
SS.receive("MarginPx", wire[1][2], "GUILD", "Alt") SS.receive("MarginPx", wire[2][2], "GUILD", "Someone")
local _, coming = SS.state()
check("only the one who began it can go on", coming[next(coming)].got == 0)
newPC()
d.shareScans = false
from("Alt", wire) run(5)
check("switched off: nothing in", MA.now(1001) == 101)
scan("1:113", C, mine) SS.share("1:113") run(10)
check("switched off: nothing out", #sent == 0 and SS.ask() == false)
d.shareScans = nil
check("both are settings of their own", MarginUI.SETTINGS.shareScans == "boolean" and MarginUI.SETTINGS.autoScan == "boolean")

-- ---- two at once, and asking
newPC()
scan("1:113", C - 100, mine) SS.share("1:113") run(3)
SS.receive("MarginPx", "1;B;abcd;1:113;" .. math.floor(C) .. ";3;10", "GUILD", "Alt")
check("someone has a newer one: yours stops", SS.state() == 0)
newPC()
check("old prices: asked about once logged in", SS.ask() == true and sent[1][2]:find("^1;Q;%w%w%w%w;1:113;%d+$") ~= nil, sent[1] and sent[1][2])
MarginPrices.time = C - 600
check("fresh ones aren't", SS.ask() == false)
MarginPrices.time = C - 4 * 3600
newPC()
scan("1:113", C - 60, mine)
SS.receive("MarginPx", "1;Q;abcd;1:113;" .. math.floor(C - 7200), "GUILD", "Alt")
run(1.5)
check("asked: not everybody at once", #sent == 0)
run(13)
check("...but soon", #sent > 0 and sent[1][2]:find("^1;B;") ~= nil)
newPC()
scan("1:113", C - 60, mine)
SS.receive("MarginPx", "1;Q;abcd;1:113;" .. math.floor(C - 7200), "GUILD", "Alt")
SS.receive("MarginPx", "1;B;efgh;1:113;" .. math.floor(C - 30) .. ";3;10", "GUILD", "Someone")
run(15)
check("someone else answered first: you don't", #sent == 0, #sent)
newPC()
scan("1:113", C - 60, mine)
SS.receive("MarginPx", "1;Q;abcd;1:113;" .. math.floor(C - 600), "GUILD", "Alt") run(15)
check("theirs is nearly as new: no answer", #sent == 0)

-- ---- party
guild, group = false, 3
check("a party without a guild", SS.places()[1] == "PARTY" and #SS.places() == 1)
guild = true
check("guild, and a party with others in it", #SS.places() == 2)
UnitIsInMyGuild = function() return true end
check("a party of guildmates hears it in the guild", #SS.places() == 1)
group = 0

-- ---- the scan that starts by itself
newPC()
local asked, listed = 0, 0
AH.ReplicateItems = function() asked = asked + 1 end
AH.GetNumReplicateItems = function() return listed end
AH.GetReplicateItemInfo = function(i) return "n", 1, 5, 1, true, 1, "", 0, 0, 500, 0, nil, nil, nil, nil, 0, 1001 + i % 3, true end
AH.IsThrottledMessageSystemReady = function() return true end
MarginScannerDB.scanAsked = nil
MH.clicked = -1e9
AuctionHouseFrame:Show() fireAll("AUCTION_HOUSE_SHOW")
local function tick() T, C = T + 2.1, C + 2.1 SC.ticker.scripts.OnUpdate(SC.ticker, 2.1) end
MarginPrices.time = C - 300
tick()
check("prices 5 minutes old: no scan", asked == 0 and SC.state() == nil)
MarginPrices.time = C - 3600
MH.clicked = T
tick()
check("not while you're clicking", asked == 0)
T, C = T + 5, C + 5 tick()
check("an hour old: it starts by itself", asked == 1 and SC.state() == "asking", asked)
local lines = 0
local was = DEFAULT_CHAT_FRAME.AddMessage
DEFAULT_CHAT_FRAME.AddMessage = function() lines = lines + 1 end
for _ = 1, 12000 do T, C = T + 0.02, C + 0.02 SC.worker.scripts.OnUpdate(SC.worker, 0.02) if not SC.state() then break end end
check("no answer: not a word in chat", SC.state() == nil and lines == 0, lines)
tick() tick()
check("and not again until the house is opened again", asked == 1, asked)
fireAll("AUCTION_HOUSE_CLOSED") fireAll("AUCTION_HOUSE_SHOW")
tick()
check("opened again: tried again", asked == 2, asked)
DEFAULT_CHAT_FRAME.AddMessage = was
d.autoScan = false
fireAll("AUCTION_HOUSE_CLOSED")
for _ = 1, 12000 do T, C = T + 0.02, C + 0.02 SC.worker.scripts.OnUpdate(SC.worker, 0.02) if not SC.state() then break end end
fireAll("AUCTION_HOUSE_SHOW") tick()
check("switched off: only when you click Scan", asked == 2, asked)
d.autoScan = nil
done()
