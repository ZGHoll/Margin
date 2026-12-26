-- NoriHasAVoice (its own addon): chat from the characters on the list read out loud, and from 1.7 Battle.net whispers
-- from friends on the list by BattleTag, or by the WoW character they're on.
dofile((arg[0]:match("^(.*)/") or ".") .. "/setup.lua")
SPOKEN = {}
VOICES = { { voiceID = 1, name = "Microsoft Zira (female)" }, { voiceID = 2, name = "Microsoft David (male)" },
  { voiceID = 3, name = "Troll Female" }, { voiceID = 4, name = "Troll Male" }, { voiceID = 5, name = "Undead Female" } }
C_VoiceChat = { GetTtsVoices = function() return VOICES end,
  SpeakText = function(id, text) SPOKEN[#SPOKEN + 1] = { id = id, text = text } end }
Enum = Enum or {}
Enum.VoiceTtsDestination = { LocalPlayback = 1 }
SAID = {}
local realPrint = print
print = function(m) if tostring(m):find("NoriHasAVoice", 1, true) then SAID[#SAID + 1] = tostring(m) else realPrint(m) end end
local function lastSaid() return SAID[#SAID] or "" end
local function lastSpoken() return SPOKEN[#SPOKEN] end
-- Battle.net: id 7 is Friend in the desktop app, id 8 is a friend on a WoW character, id 9 someone not on the list
ACCOUNTS = {
  [7] = { battleTag = "Friend#1234", gameAccountInfo = { clientProgram = "App", isOnline = true } },
  [8] = { battleTag = "Nori#5678", gameAccountInfo = { clientProgram = "WoW", isOnline = true, characterName = "Norilline Fyrwen",
          raceName = "Troll", playerGuid = "Player-1-0001" } },
  [10] = { battleTag = "Gone#2222", lastOnlineTime = 1, gameAccountInfo = { isOnline = false } },
  [9] = { battleTag = "Stranger#1111", gameAccountInfo = { clientProgram = "WoW", isOnline = true, characterName = "Somebody Else" } },
}
C_BattleNet = { GetAccountInfoByID = function(id) return ACCOUNTS[id] end,
  GetFriendAccountInfo = function(i) return ({ ACCOUNTS[9], ACCOUNTS[7], ACCOUNTS[10], ACCOUNTS[8] })[i] end }
BNGetNumFriends = function() return 4, 3 end
GetPlayerInfoByGUID = function(g)
  if g == "Player-1-0001" then return "Priest", "PRIEST", "Troll", "Troll", 3, "Norilline Fyrwen" end
  if g == "Player-1-0002" then return "Mage", "MAGE", "Undead", "Scourge", 2, "Lori Ninne" end
end

local before = #FRAMES
dofile(ROOT .. "/addon/NoriHasAVoice/NoriHasAVoice.lua")
local NF = FRAMES[before + 1]
local function fire(ev, ...) return rawget(NF, "scripts").OnEvent(NF, ev, ...) end
-- a chat event's arguments: text, sender, then nine we don't use, then guid (12) and the Battle.net id (13)
local function chat(ev, text, sender, guid, bn) return fire(ev, text, sender, "", "", "", "", 0, 0, "", 0, 1, guid, bn) end
local function nv(msg) SlashCmdList.NORIHASAVOICE(msg) end

local src = io.open(ROOT .. "/addon/NoriHasAVoice/NoriHasAVoice.lua"):read("*a")
check("registers CHAT_MSG_BN_WHISPER", src:find('"CHAT_MSG_BN_WHISPER"', 1, true) ~= nil)

-- ---- what worked before still works
chat("CHAT_MSG_WHISPER", "hey mon", "Norilline Fyrwen-Forever", "Player-1-0001")
check("a listed character's whisper is read", lastSpoken() and lastSpoken().text == "hey mon" and lastSpoken().id == 3, lastSpoken() and lastSpoken().id)
local n = #SPOKEN
chat("CHAT_MSG_SAY", "hello", "Random Person", nil)
check("someone not on the list isn't read", #SPOKEN == n)

-- ---- Battle.net
n = #SPOKEN
chat("CHAT_MSG_BN_WHISPER", "from the app", "|Kq7|k", "", 7)
check("a friend not on the list isn't read", #SPOKEN == n)
nv("add Friend#1234")
check("added by BattleTag", lastSaid():find("Friend#1234", 1, true) ~= nil, lastSaid())
chat("CHAT_MSG_BN_WHISPER", "from the |cff00ff00app|r", "|Kq7|k", "", 7)
check("their whisper from the desktop app is read, colours stripped", lastSpoken() and lastSpoken().text == "from the app", lastSpoken() and lastSpoken().text)
check("no character: the first female voice", lastSpoken().id == 1, lastSpoken().id)
nv("voice Friend#1234 2")
chat("CHAT_MSG_BN_WHISPER", "now as David", "|Kq7|k", "", 7)
check("a voice picked for the BattleTag is used", lastSpoken().id == 2 and lastSpoken().text == "now as David", lastSpoken().id)
nv("add friend#1234")
check("BattleTags are matched whatever the case", NoriHasAVoiceDB.names["friend#1234"] == true)

chat("CHAT_MSG_BN_WHISPER", "in game", "|Kq8|k", "", 8)
check("a friend in WoW on a listed character is read (no BattleTag needed)", lastSpoken().text == "in game")
check("their character's race and gender pick the voice", lastSpoken().id == 3, lastSpoken().id)
ACCOUNTS[8].gameAccountInfo.playerGuid = nil
ACCOUNTS[8].gameAccountInfo.raceName = "Undead"
chat("CHAT_MSG_BN_WHISPER", "not seen yet", "|Kq8|k", "", 8)
check("not seen yet: the race's name, female", lastSpoken().id == 5, lastSpoken().id)
ACCOUNTS[8].gameAccountInfo.playerGuid = "Player-1-0001"

n = #SPOKEN
chat("CHAT_MSG_BN_WHISPER", "hi", "|Kq9|k", "", 9)
check("a stranger in WoW isn't read", #SPOKEN == n)
chat("CHAT_MSG_BN_WHISPER", "hi", "|Kq99|k", "", 99)
check("an unknown account isn't read, and nothing breaks", #SPOKEN == n)
chat("CHAT_MSG_BN_WHISPER", "hi", "|Kq7|k", "", nil)
check("no account id: nothing", #SPOKEN == n)
issecretvalue = function(v) return v == "SECRET" end
chat("CHAT_MSG_BN_WHISPER", "SECRET", "|Kq7|k", "", 7)
check("a hidden line is left alone", #SPOKEN == n)
issecretvalue = nil
chat("CHAT_MSG_BN_WHISPER", "", "|Kq7|k", "", 7)
check("an empty line says nothing", #SPOKEN == n)

-- ---- off and on
nv("bnet off")
check("/nv bnet off", lastSaid():find("off", 1, true) ~= nil and NoriHasAVoiceDB.bnet == false)
chat("CHAT_MSG_BN_WHISPER", "muted", "|Kq7|k", "", 7)
check("off: Battle.net whispers aren't read", #SPOKEN == n)
chat("CHAT_MSG_WHISPER", "still here", "Norilline Fyrwen", "Player-1-0001")
check("off: game chat still is", lastSpoken().text == "still here")
nv("bnet on")
chat("CHAT_MSG_BN_WHISPER", "back on", "|Kq7|k", "", 7)
check("/nv bnet on", lastSpoken().text == "back on" and NoriHasAVoiceDB.bnet == nil)
nv("bnet")
check("/nv bnet says which", lastSaid():find("are on", 1, true) ~= nil, lastSaid())

-- ---- /nv friends
SAID = {}
nv("friends")
local all = table.concat(SAID, "\n")
check("/nv friends lists BattleTags, A to Z", all:find("Nori#5678 (on Norilline Fyrwen)", 1, true) ~= nil
  and all:find("Nori#5678", 1, true) < all:find("Stranger#1111", 1, true) and all:find("Friend#1234", 1, true) ~= nil, all)
check("offline friends aren't listed", all:find("Gone#2222", 1, true) == nil, all)
check("and marks who is on the list", all:find("[on the list] Friend#1234", 1, true) ~= nil, all)
BNGetNumFriends = function() return 0, 0 end
nv("friends")
check("nobody online says so", lastSaid():find("no Battle.net friends online", 1, true) ~= nil)
C_BattleNet = nil
BNGetNumFriends = nil
nv("friends")
check("without the Battle.net API: says so, no error", lastSaid():find("no Battle.net friends online", 1, true) ~= nil)
n = #SPOKEN
chat("CHAT_MSG_BN_WHISPER", "hi", "|Kq7|k", "", 7)
check("without the Battle.net API: nothing read, no error", #SPOKEN == n)

-- ---- removing
C_BattleNet = { GetAccountInfoByID = function(id) return ACCOUNTS[id] end }
nv("remove Friend#1234")
n = #SPOKEN
chat("CHAT_MSG_BN_WHISPER", "gone", "|Kq7|k", "", 7)
check("removed: not read", #SPOKEN == n and NoriHasAVoiceDB.names["friend#1234"] == nil)
SAID = {}
nv("")
check("/nv help mentions Battle.net", table.concat(SAID, "\n"):find("Name#1234", 1, true) ~= nil)
done()
