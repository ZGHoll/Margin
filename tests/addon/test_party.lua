-- Party runs (12/20/2026): who was there, one clock from the first zone-in to the last boss, and names only when
-- "Show me on the leaderboards" is on.
dofile((arg[0]:match("^(.*)/") or ".") .. "/setup.lua")
local SENT = {}
C_ChatInfo = { RegisterAddonMessagePrefix = function() return true end,
  SendAddonMessage = function(p, t, c) SENT[#SENT + 1] = { p, t, c } return 0 end }
local P = { player = { "Su Ln", "PRIEST" }, party1 = { "Ada Vale", "MAGE" }, party2 = { "Bo Reed", "ROGUE" },
  party3 = { "Cy Holt", "WARRIOR" }, party4 = { "Di Marsh", "DRUID" } }
local far = {}
UnitName = function(u) return P[u] and P[u][1] end
UnitClass = function(u) return P[u] and P[u][2], P[u] and P[u][2] end
UnitIsVisible = function(u) return not far[u] end
IsInRaid = function() return false end
GetNumGroupMembers = function() return 5 end
GetServerTime = function() return NOW + 7 end   -- the server's clock isn't your PC's
local guid
UnitGUID = function() return guid end
fireAll("PLAYER_LOGIN")
local d = MarginGold.db()
GetInstanceInfo = function() return "Stratholme", "party", 1, "", 5, 0, false, 329 end
local LIVE = { "The Unforgiven", "Timmy the Cruel", "Malor the Zealous", "Cannon Master Willey", "Archivist Galford", "Balnazzar" }
local function go(inside) IsInInstance = function() return inside, inside and "party" or "none" end fireAll("ZONE_CHANGED_NEW_AREA") end
local function pass(s) NOW = NOW + s GT = GT + s end
local function see(copy) guid = "Creature-0-1-329-" .. copy .. "-10440-" .. math.random(1, 1e6) fireAll("PLAYER_TARGET_CHANGED") end
local function told(name, pin, show, copy) fireAll("CHAT_MSG_ADDON", "MarginTools", table.concat({ "P1", "329", pin, show or "s", copy or "7", name }, ";"), "PARTY", name) end
local function save() if d.run then d.run.loots = 3 end go(false) pass(700) go(true) return d.runs[#d.runs] end
local function clean() IsInInstance = function() return false, "none" end fireAll("ZONE_CHANGED_NEW_AREA") d.run = nil end

-- a full clear, with one addon mate who went in 40 seconds before you and one who has "Show me" off
d.boardOn = true
go(true)
local t0 = NOW + 7
check("clock starts at the zone-in, server time", d.run.pin == t0, d.run.pin)
check("the party is told", #SENT > 0 and SENT[1][3] == "PARTY" and SENT[1][2]:find("Su Ln", 1, true), SENT[1] and SENT[1][2])
see("7")
told("Ada Vale", t0 - 40)
told("Bo Reed", t0 + 20, "h")
pass(1500) go(false) pass(300) go(true)   -- a trip outside doesn't stop it
for i, b in ipairs(LIVE) do pass(60) far.party4 = i < 4 fireAll("BOSS_KILL", i, b) end
far = {}
check("your own clock still skips the trip", d.run.clear == 1500 + 360, d.run.clear)
pass(500)
local r = save()
check("five players", r.pt and #r.pt == 5, r.pt and #r.pt)
check("the first zone-in is the start", r.pin == t0 - 40, r.pin and r.pin - t0)
check("the last boss is the end, the trip outside counted", r.pend == t0 + 1500 + 300 + 360, r.pend and r.pend - t0)
local all = table.concat(r.pt or {}, "|")
check("names, classes, flags", all == "Ada Vale;MAGE;a|Bo Reed;ROGUE;ah|Cy Holt;WARRIOR;|Di Marsh;DRUID;|Su Ln;PRIEST;a", all)
check("no working notes saved", not (r.pm or r.pk or r.pl or r.psw or r.pat or r.bat or r.zu))

-- clearing the way, waiting outside and starting over in the same copy: the clock runs from the first zone-in
clean() pass(100) go(true) see("8")
local first = d.run.pin
d.run.loots = 2 pass(600) go(false) pass(900) go(true) see("8")
check("a new run, the same copy", d.run.pin == first, d.run.pin - first)
for i, b in ipairs(LIVE) do pass(10) fireAll("BOSS_KILL", i, b) end
r = save()
check("so the party time has the wait in it", r.pend and r.pend - r.pin == 600 + 900 + 60, r.pend and r.pend - r.pin)

-- a mate's old copy, a stranger's nonsense and other channels change nothing
clean() pass(100) go(true) see("9")
local pin = d.run.pin
told("Ada Vale", pin - 3000, "s", "8")
fireAll("CHAT_MSG_ADDON", "MarginTools", "P1;329;1;s;9;Bo Reed", "PARTY", "x")
fireAll("CHAT_MSG_ADDON", "MarginTools", "P1;329;" .. (pin - 50) .. ";s;9;Cy Holt", "GUILD", "x")
fireAll("CHAT_MSG_ADDON", "MarginTools", "rubbish", "PARTY", "x")
for i, b in ipairs(LIVE) do pass(100) fireAll("BOSS_KILL", i, b) end
r = save()
check("another copy's, an impossible and a guild message: ignored", r.pin == pin and #r.pt == 5, r.pin and r.pin - pin)

-- not a party run: someone swapped, four people, a raid, someone never there, no full clear
local function try(why, f)
  clean() pass(100) far = {} go(true) see(tostring(math.random(100, 1e6)))
  for i, b in ipairs(LIVE) do pass(100) if f then f(i) end if not (why == "no full clear" and i == 6) then fireAll("BOSS_KILL", i, b) end end
  local x = save()
  check(why .. ": not a party run", x.pt == nil and x.pin == nil and x.pend == nil, x.pt and table.concat(x.pt, "|"))
  P.party4 = { "Di Marsh", "DRUID" } far = {}
  GetNumGroupMembers = function() return 5 end IsInRaid = function() return false end
end
try("swapped", function(i) if i == 4 then P.party4 = { "Ed Fox", "DRUID" } end end)
try("four people", function(i) if i == 3 then GetNumGroupMembers = function() return 4 end end end)
try("a raid", function() IsInRaid = function() return true end end)
try("never there", function() far.party4 = true end)
try("no full clear")
try("a hidden name", function(i) if i == 2 then P.party4 = nil end end)

-- "Show me" off: nothing about the party is kept, and turning it off clears what was
check("some runs have names", (function() for _, x in ipairs(d.runs) do if x.pt then return true end end end)())
d.boardOn = nil
MarginParty.forget(d)
check("off: gone from every saved run", (function() for _, x in ipairs(d.runs) do if x.pt or x.pin then return false end end return true end)())
clean() pass(100) go(true) see("55")
check("off: the party hears \"hide me\"", SENT[#SENT][2]:find(";h;", 1, true) ~= nil, SENT[#SENT][2])
for i, b in ipairs(LIVE) do pass(100) fireAll("BOSS_KILL", i, b) end
r = save()
check("off: no names kept", r.pt == nil and r.clear ~= nil)

-- two wings without leaving: the second one's clocks don't start at its own first boss
d.boardOn = true
clean() pass(100) go(true) see("60")
pin = d.run.pin
told("Bo Reed", pin, "h", "60")
for i, b in ipairs(LIVE) do pass(100) d.run.loots = 1 fireAll("BOSS_KILL", i, b) end
pass(240) fireAll("BOSS_KILL", 20, "Baroness Anastari")
check("the next wing's own clock: from the last wing's last boss", MarginRun.secs(d.run) == 240, MarginRun.secs(d.run))
check("the party's too, now the first wing is cleared (12/22/2026)", d.run.pin == pin + #LIVE * 100, d.run.pin - pin)

for i, b in ipairs({ "Magistrate Barthilas", "Nerub'enkan", "Maleki the Pallid", "Ramstein the Gorger", "Baron Rivendare" }) do pass(100) d.run.loots = 1 fireAll("BOSS_KILL", 30 + i, b) end
go(false)
check("hide my name goes on to the second wing", table.concat(d.runs[#d.runs].pt or {}, "|"):find("Bo Reed;ROGUE;ah", 1, true) ~= nil, table.concat(d.runs[#d.runs].pt or {}, "|"))
check("without the first wing's clock", d.runs[#d.runs].pin == pin + #LIVE * 100, d.runs[#d.runs].pin - pin)
go(true)

-- names in two parts, and nothing breaks without the newer functions or when the game refuses a message
UnitName = function() return "Su", "Ln" end
check("first and last name given apart", MarginParty.nameOf("player") == "Su Ln")
UnitName = function(u) return P[u] and P[u][1] end
C_ChatInfo.SendAddonMessage = function() error("refused") end
check("a refused message is no error", pcall(MarginParty.send, true))
check("/margin party", pcall(SlashCmdList.MARGINSCANNER, "party") and lastChat():find("last message", 1, true) ~= nil, lastChat())
C_ChatInfo, GetServerTime, UnitIsVisible, IsInRaid = nil, nil, nil, nil
clean() go(true)
check("no new functions: still runs", d.run ~= nil and d.run.pin == NOW, d.run and d.run.pin)
done()
