-- Crafts done for others (12/27/2026): a craft request that ends in a trade is remembered on both sides, and the one who
-- asked gets one question. Only finished trades, only between two people with a request between them, nothing sent.
dofile((arg[0]:match("^(.*)/") or ".") .. "/setup.lua")
local ADDON = ROOT .. "/addon/MarginScanner/"
AuctionHouseFrame = nil
local SENT, SAID = {}, {}
C_ChatInfo = { RegisterAddonMessagePrefix = function() end, SendAddonMessage = function(p, t, c) SENT[#SENT + 1] = t return 0 end }
IsInGuild = function() return true end
GetNumGroupMembers = function() return 1 end
IsInRaid = function() return false end
PlaySoundFile = function() end
DEFAULT_CHAT_FRAME = { AddMessage = function(_, t) SAID[#SAID + 1] = t end }
local clock, tick = 1800000000, 1000
GetServerTime = function() return clock end
time = function() return clock end
GetTime = function() return tick end
-- timers wait their turn here: the bags of a trade are looked at a moment after it closes
local timers = {}
C_Timer.After = function(s, f) timers[#timers + 1] = { tick + s, f } end
local function pass(s)
  clock, tick = clock + s, tick + s
  for _ = 1, 20 do
    local ran = false
    for i = #timers, 1, -1 do if timers[i] and timers[i][1] <= tick then local f = table.remove(timers, i)[2] ran = true f() end end
    if not ran then break end
  end
end
for _, f in ipairs({ "MarginHub", "MarginHubPages", "MarginHubRaid", "MarginRaidList", "MarginRequests", "MarginCrafters" }) do dofile(ADDON .. f .. ".lua") end
MarginHouse.detected, MarginHouse.confirmed = "1:113", true
local d, RQ, MC, HB = MarginGold.db(), MarginRequests, MarginCrafters, MarginHub
d.house = "1:113"
local NPC = "Brann Oakes"
MarginParty = MarginParty or {}
MarginParty.nameOf = function(u) return u == "NPC" and NPC or "Mira Vale" end
C_Item = C_Item or {}
C_Item.GetItemCount = function(id) return BAG[id] or 0 end
ERR_TRADE_COMPLETE = "Trade complete."
local MINE, THEIRS = {}, {}
GetTradePlayerItemInfo = function(i) local x = MINE[i] if x then return "x", 1, x[2], 1, nil, false, false, x[1] end end
GetTradeTargetItemInfo = function(i) local x = THEIRS[i] if x then return "x", 1, x[2], 1, true, nil, x[1] end end
GetTradePlayerItemLink = function(i) return MINE[i] and "|Hitem:" .. MINE[i][1] .. ":0|h" end
GetTradeTargetItemLink = function(i) return THEIRS[i] and "|Hitem:" .. THEIRS[i][1] .. ":0|h" end
-- how: "done" (message and bags), "bags" (no message), "said" (bags changed otherwise too), "cancel", "early" (message before it closes)
local function trade(with, give, get, how)
  NPC = with
  for _, x in ipairs(give) do BAG[x[1]] = math.max(BAG[x[1]] or 0, x[2]) end
  fireAll("TRADE_SHOW")
  MINE, THEIRS = give, get
  fireAll("TRADE_ACCEPT_UPDATE", 0, 1) fireAll("TRADE_ACCEPT_UPDATE", 1, 1)
  if how == "early" then fireAll("UI_INFO_MESSAGE", 1, "Trade complete.") end
  MINE, THEIRS = {}, {}
  fireAll("TRADE_ACCEPT_UPDATE", 0, 0)
  fireAll("TRADE_CLOSED") fireAll("TRADE_CLOSED")
  if how ~= "cancel" then
    for _, x in ipairs(give) do BAG[x[1]] = BAG[x[1]] - x[2] end
    for _, x in ipairs(get) do BAG[x[1]] = (BAG[x[1]] or 0) + x[2] end
  end
  if how == "said" then for _, x in ipairs(give) do BAG[x[1]] = BAG[x[1]] + 1 end end
  if how == "done" or how == "said" then fireAll("UI_INFO_MESSAGE", 1, "Trade complete.") end
  if how == "cancel" then fireAll("UI_INFO_MESSAGE", 2, "Quest progress") end
  pass(3)
end
local function hear(t, from) RQ.receive("MarginCraft", t, "GUILD", from or "Brann Oakes") end
local function Q() return MarginToolsCraftDone end
local function up() return Q() ~= nil and Q():IsShown() and not Q().st.leaving end
local function press(b) b.scripts.OnClick(b) Q().scripts.OnUpdate(Q(), 1) pass(2) end
local function made() return d.crafted and d.crafted.made or {} end
local function got() return d.crafted and d.crafted.got or {} end

-- ============ you're the crafter
RQ.learn("Alchemy", { [4] = { qty = 1, reagents = { { id = 11, qty = 3 } } }, [1] = { qty = 1, reagents = { { id = 9, qty = 2 } } } })
trade("Brann Oakes", { { 4, 5 } }, {}, "done")
check("a trade without a request: not kept", #made() == 0 and #got() == 0)
hear("1;A;111111;h;4x5,1x2")
if MarginToolsCraftAlert then MarginToolsCraftAlert:Hide() end
trade("Brann Oakes", { { 4, 5 } }, {}, "cancel")
check("both accepted, then cancelled: not a craft", #made() == 0)
trade("Tolan Reed", { { 4, 5 } }, {}, "done")
check("the right item to someone else: not a craft", #made() == 0)
trade("Brann Oakes", { { 99, 1 } }, {}, "done")
check("something else to the one who asked: not a craft", #made() == 0)
trade("Brann Oakes", { { 4, 5 } }, {}, "done")
check("handed over: a craft done", #made() == 1 and made()[1].who == "Brann Oakes" and made()[1].ask == 111111 and made()[1].n[4] == 5, #made())
trade("Brann Oakes", { { 1, 2 } }, {}, "bags")
check("the rest in a second trade is the same craft, and the bags alone are enough", #made() == 1 and made()[1].n[1] == 2)
check("the crafter isn't asked anything", Q() == nil)
-- taken back, or removed, before the trade
hear("1;A;222222;h;4x1", "Tolan Reed") if MarginToolsCraftAlert then MarginToolsCraftAlert:Hide() end
RQ.answer("Tolan Reed#222222")
hear("1;X;222222", "Tolan Reed")
check("they took it back", d.req.inb["Tolan Reed#222222"] == nil)
trade("Tolan Reed", { { 4, 1 } }, {}, "said")
check("... but you'd said yes, and made it: counts", #made() == 2 and made()[2].ask == 222222)
hear("1;A;333333;h;4x1", "Zul Marrow") if MarginToolsCraftAlert then MarginToolsCraftAlert:Hide() end
RQ.drop("Zul Marrow#333333")
trade("Zul Marrow", { { 4, 1 } }, {}, "done")
check("removed without a yes: not counted", #made() == 2)
hear("1;A;444444;h;4x1", "Pip Lowendale") if MarginToolsCraftAlert then MarginToolsCraftAlert:Hide() end
RQ.answer("Pip Lowendale#444444") RQ.drop("Pip Lowendale#444444")
pass(90000)
trade("Pip Lowendale", { { 4, 1 } }, {}, "done")
check("a day later it's another matter", #made() == 2)
hear("1;A;555555;h;4x1", "Brann Oakes") if MarginToolsCraftAlert then MarginToolsCraftAlert:Hide() end
trade("Brann Oakes", { { 4, 1 } }, {}, "early")
local n, people, last = MC.record()
check("your record: crafts, players, the last one", n == 3 and people == 2 and last and clock - last < 60, n .. " " .. people)
hear("1;A;565656;h;4x1", "Tolan") if MarginToolsCraftAlert then MarginToolsCraftAlert:Hide() end
trade("Tolan Reed", { { 4, 1 } }, {}, "done")
check("a request under a first name only is still theirs", #made() == 4)

-- ============ you asked
pass(200)
check("asked", RQ.ask({ { 1, 2 }, { 4, 5 } }, "GUILD", "h"))
local id = RQ.mine().id
trade("Ann Bell", {}, { { 4, 5 } }, "done")
check("a friend who had one isn't a crafter", #got() == 0 and not up())
hear("1;Y;" .. id .. ";1,4", "Tolan Reed") if MarginToolsCraftAlert then MarginToolsCraftAlert:Hide() end
trade("Tolan Reed", {}, { { 4, 5 } }, "done")
check("part of it: kept, not asked yet", #got() == 1 and got()[1].n[4] == 5 and not up())
InCombatLockdown = function() return true end
trade("Tolan Reed", {}, { { 1, 2 } }, "done")
check("all of it, in a fight: the question waits", #got() == 1 and not up())
InCombatLockdown = function() return false end
fireAll("PLAYER_REGEN_ENABLED") pass(6)
check("... then comes, with who and what", up() and Q().line:GetText() == "Tolan Reed made your 2 items" and Q().sub:GetText() == "Was everything as agreed?", Q() and Q().line:GetText())
check("a click beside the buttons isn't an answer", Q().scripts.OnMouseUp == nil)
press(Q().good)
check("all good: kept, and gone", got()[1].ans == "good" and not Q():IsShown())
fireAll("PLAYER_ENTERING_WORLD") pass(6)
check("never asked twice", not up())
check("seen beside their name next time", MC.with("Tolan Reed") == "made 1 for you" and MC.with("Zul Marrow") == nil, MC.with("Tolan Reed"))

-- materials handed over, and nothing back
pass(200)
RQ.ask({ { 4, 1 } }, "GUILD", "h")
id = RQ.mine().id
hear("1;Y;" .. id .. ";4", "Zul Marrow") if MarginToolsCraftAlert then MarginToolsCraftAlert:Hide() end
trade("Zul Marrow", { { 11, 3 } }, {}, "done")
RQ.cancel()
fireAll("PLAYER_ENTERING_WORLD") pass(6)
check("materials handed over: no question yet, also after Cancel request", #got() == 2 and got()[2].mats and not up())
pass(7300) fireAll("PLAYER_ENTERING_WORLD") pass(6)
check("two hours and nothing back: asked", up() and Q().line:GetText() == "Zul Marrow has your materials" and Q().sub:GetText() == "Did you get your items?", Q().line:GetText())
SAID = {}
press(Q().bad)
check("a problem: kept here, said once, sent to nobody", got()[2].ans == "problem" and #SAID == 1 and SAID[1]:find("only on this PC", 1, true))
check("... and it shows beside their name", MC.with("Zul Marrow"):find("problem on ", 1, true) ~= nil)
local sent = table.concat(SENT, "\n")
check("nothing about crafts done goes out", not sent:find("problem", 1, true) and not sent:find("good", 1, true))

-- materials, cancelled, then the item after all
pass(200)
RQ.ask({ { 4, 1 } }, "GUILD", "h")
id = RQ.mine().id
hear("1;Y;" .. id .. ";4", "Tolan Reed") if MarginToolsCraftAlert then MarginToolsCraftAlert:Hide() end
trade("Tolan Reed", { { 11, 3 } }, {}, "done")
RQ.cancel()
trade("Tolan Reed", {}, { { 4, 1 } }, "done")
check("the item after Cancel request: asked right away, by its name", up() and Q().line:GetText():find("^Tolan Reed made your 1 ") ~= nil, Q().line:GetText())
Q().close.scripts.OnClick(Q().close) Q().scripts.OnUpdate(Q(), 1) pass(2)
check("closed: no answer, and not asked again", got()[3].ans == nil and got()[3].asked and not up())

-- ============ the windows
HB.open("requests")
local p = HB.pages.requests.frame
local function plain(t) return (t:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
check("your record is on the page, and takes no room from the requests", plain(p.rec:GetText()) == "You've done 4 crafts for 2 players \194\183 only you see this" and -p.box.point[3] == p.top, plain(p.rec:GetText()))
d.crafted = nil
HB.refresh()
check("no crafts yet: no record", p.rec:GetText() == "")
-- off
d.craftAsk = false
hear("1;A;666666;h;4x1")
trade("Brann Oakes", { { 4, 1 } }, {}, "done")
check("craft requests off: nothing is looked at", d.crafted == nil or #made() == 0)
d.craftAsk = nil
-- what the game may hold back
GetTradePlayerItemInfo = function() return nil end
GetTradeTargetItemInfo, GetTradePlayerItemLink = nil, nil
trade("Brann Oakes", { { 4, 1 } }, {}, "done")
check("no trade info: no error, nothing kept", #made() == 0)
SAID = {}
MC.command("trade")
check("/margin crafts trade says what it saw", #SAID == 2 and SAID[1]:find("Brann Oakes", 1, true) and SAID[2]:find("complete: yes", 1, true), SAID[2])
MC.command("trade test")
check("/margin crafts trade test: a pretend question, not kept", up() and Q().line:GetText():find("^Test Player made your 2 ") ~= nil)
press(Q().bad)
check("... whatever you press", #got() == 0)
done()
