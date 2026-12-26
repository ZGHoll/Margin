-- NoriHasAVoice: reads everything the characters you pick say in chat out loud (whispers, guild, party, raid, say,
-- yell, emotes, channels), in a voice for each one's race and gender. From 1.7 also Battle.net whispers from the friends
-- you pick by BattleTag (/nv add Name#1234), wherever they write from, while you're in the game.
-- Nori's characters are on the list from the start, on every install (taking one off with /nv remove sticks).
-- Add more in game with /nv add <name> (see /nv), or list them here.
local START = { "Norilline Fyrwen", "Lori Ninne" }   -- WoW: Forever names are first and last
local RATE = -1       -- speed, -10 (slow) to 10 (fast); /nv speed changes it
local VOLUME = 100    -- 0 to 200; /nv volume changes it (the game may cap speech at 100)
local function volume() return (NoriHasAVoiceDB and tonumber(NoriHasAVoiceDB.volume)) or VOLUME end
local function rate() return (NoriHasAVoiceDB and tonumber(NoriHasAVoiceDB.rate)) or RATE end

-- Words that mark a voice, for when a race-and-gender voice pack is installed later.
local FEMALE_WORDS = { "female", "zira", "hazel", "susan", "eva", "catherine", "heera", "linda", "aria", "jenny", "sonia", "libby", "natasha", "clara", "samantha", "karen", "moira", "tessa", "fiona", "victoria" }
local MALE_WORDS = { "male", "david", "mark", "george", "james", "richard", "ravi", "sean", "guy", "ryan", "daniel", "alex", "fred", "tom" }

local function hasWord(name, words)
  for _, w in ipairs(words) do if name:find(w, 1, true) then return true end end
  return false
end

local function voices()
  return (C_VoiceChat and C_VoiceChat.GetTtsVoices and C_VoiceChat.GetTtsVoices()) or {}
end

-- Best voice for race and gender: one naming both (a voice pack), then any of that gender, then the first voice.
-- The game's race names to the words a voice is named with (Undead is "Scourge" to the game; spaces dropped).
local RACE_WORD = { scourge = "undead", nightelf = "nightelf", bloodelf = "bloodelf", highmountaintauren = "tauren" }
local function pickVoice(race, female)
  local list = voices()
  race = (race or ""):lower():gsub("[%s_%-]", "")
  race = RACE_WORD[race] or race
  local want = female and FEMALE_WORDS or MALE_WORDS
  local genderOnly
  for _, v in ipairs(list) do
    local n = (v.name or ""):lower()
    -- "male" also sits inside "female", so check a male voice isn't a female one
    local isGender = hasWord(n, want) and (female or not n:find("female", 1, true))
    if isGender and race ~= "" and n:gsub("[%s_%-]", ""):find(race, 1, true) then return v end
    if isGender and not genderOnly then genderOnly = v end
  end
  return genderOnly or list[1]
end

-- Chat text as plain words: links keep their name, colours and icons go.
local function clean(text)
  text = text:gsub("|H.-|h%[?(.-)%]?|h", "%1")
  text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
  text = text:gsub("|T.-|t", ""):gsub("{.-}", "")
  return text
end

local function speak(voice, text)
  if not voice or text == "" then return end
  if Enum and Enum.VoiceTtsDestination then
    C_VoiceChat.SpeakText(voice.voiceID, text, Enum.VoiceTtsDestination.LocalPlayback, rate(), volume())
  else
    C_VoiceChat.SpeakText(voice.voiceID, text, rate(), volume(), true)
  end
end

-- Names are kept lower case, without the realm, first and last name ("norilline fyrwen").
local function key(name)
  local n = ((name or ""):match("^([^%-]+)") or ""):lower()
  return (n:gsub("^%s+", ""):gsub("%s+$", ""):gsub("%s+", " "))
end
local function cap(name) return (name:gsub("(%a)([%w']*)", function(a, b) return a:upper() .. b end)) end
local function names()
  NoriHasAVoiceDB = NoriHasAVoiceDB or {}
  NoriHasAVoiceDB.names = NoriHasAVoiceDB.names or {}
  NoriHasAVoiceDB.removed = NoriHasAVoiceDB.removed or {}
  if not NoriHasAVoiceDB.v15 then   -- 1.5 test build listed the last names as characters
    NoriHasAVoiceDB.names.fyrwen, NoriHasAVoiceDB.names.ninne, NoriHasAVoiceDB.v15 = nil, nil, true
  end
  for _, n in ipairs(START) do
    if not NoriHasAVoiceDB.removed[key(n)] then NoriHasAVoiceDB.names[key(n)] = true end
  end
  return NoriHasAVoiceDB.names
end
local function say(msg) print("|cffe6c35cNoriHasAVoice:|r " .. msg) end
-- A voice picked for one character (/nv voice <name> <number>), else the best for their race and gender.
local function chosen()
  NoriHasAVoiceDB = NoriHasAVoiceDB or {}
  NoriHasAVoiceDB.voice = NoriHasAVoiceDB.voice or {}
  return NoriHasAVoiceDB.voice
end
local function voiceFor(name, race, female)
  local id = chosen()[name]
  if id then for _, v in ipairs(voices()) do if v.voiceID == id then return v end end end
  return pickVoice(race, female)
end
-- Is this sender on the list? By full name; if the game only gives a first name, by first name.
local function listed(sender)
  local k = key(sender)
  local list = names()
  if list[k] then return k end
  if not k:find(" ", 1, true) then
    for n in pairs(list) do if n:match("^(%S+)") == k then return n end end
  end
end
local function listText()
  local t = {}
  for n in pairs(names()) do t[#t + 1] = cap(n) end
  table.sort(t)
  return #t > 0 and table.concat(t, ", ") or "nobody yet"
end

-- ---------------------------------------------------------------- Battle.net friends (1.7, 12/25/2026)
-- A Battle.net whisper reaches the game while you're in it, from the desktop app, another game or WoW. Its sender comes
-- as a protected tag addons can't read, so the friend is looked up by the whisper's account id: their BattleTag, and,
-- when they're in WoW, the character they're on. A BattleTag on the list ("friend#1234") or that character reads it out.
-- Battle.net whispers can be turned off with /nv bnet off. Nothing works while the game is closed: addons only run in it.
local function isTag(n) return type(n) == "string" and n:find("#%d+$") ~= nil end
local function bnetOn() return not (NoriHasAVoiceDB and NoriHasAVoiceDB.bnet == false) end
-- What the game knows of a Battle.net account: { tag = "Friend#1234", char = "Thornwick Vale", race = "Troll", guid = ... }
local function bnetFriend(id)
  if type(id) ~= "number" then return nil end
  if C_BattleNet and C_BattleNet.GetAccountInfoByID then
    local ok, a = pcall(C_BattleNet.GetAccountInfoByID, id)
    if ok and type(a) == "table" then
      local g = type(a.gameAccountInfo) == "table" and a.gameAccountInfo or {}
      local char = g.characterName
      if type(char) ~= "string" or char == "" then char = nil end
      return { tag = a.battleTag, char = char, race = g.raceName, guid = g.playerGuid }
    end
  end
  if BNGetFriendInfoByID then   -- older clients
    local ok, _, _, tag, _, char = pcall(BNGetFriendInfoByID, id)
    if ok and tag then return { tag = tag, char = (type(char) == "string" and char ~= "") and char or nil } end
  end
end
-- The list entry a Battle.net friend matches: their BattleTag, else the character they're on. nil when neither is on it.
local function listedFriend(friend)
  if not friend then return nil end
  if type(friend.tag) == "string" and names()[key(friend.tag)] then return key(friend.tag) end
  if friend.char then return listed(friend.char) end
end
-- Online Battle.net friends, for /nv friends: { { tag, char }, ... }
local function onlineFriends()
  local out = {}
  local n = BNGetNumFriends and select(1, BNGetNumFriends()) or 0
  for i = 1, n do
    local ok, a = pcall(C_BattleNet and C_BattleNet.GetFriendAccountInfo or function() end, i)
    if ok and type(a) == "table" and a.battleTag then
      local g = type(a.gameAccountInfo) == "table" and a.gameAccountInfo or {}
      if g.isOnline or a.lastOnlineTime == nil then   -- (lastOnlineTime is only set for friends who are offline)
        out[#out + 1] = { tag = a.battleTag, char = (type(g.characterName) == "string" and g.characterName ~= "") and g.characterName or nil }
      end
    end
  end
  table.sort(out, function(x, y) return x.tag:lower() < y.tag:lower() end)
  return out
end

local f = CreateFrame("Frame")
-- Every kind of chat a player can type in. (Their text emotes, like /dance, aren't read: those are game lines.)
for _, e in ipairs({ "CHAT_MSG_WHISPER", "CHAT_MSG_SAY", "CHAT_MSG_YELL", "CHAT_MSG_EMOTE", "CHAT_MSG_GUILD",
    "CHAT_MSG_OFFICER", "CHAT_MSG_PARTY", "CHAT_MSG_PARTY_LEADER", "CHAT_MSG_RAID", "CHAT_MSG_RAID_LEADER",
    "CHAT_MSG_RAID_WARNING", "CHAT_MSG_INSTANCE_CHAT", "CHAT_MSG_INSTANCE_CHAT_LEADER", "CHAT_MSG_CHANNEL",
    "CHAT_MSG_BN_WHISPER" }) do
  pcall(f.RegisterEvent, f, e)
end
-- On this client a chat line can come in hidden (a "secret" value, e.g. in an instance); those are left alone.
local function hidden(v) return issecretvalue and v ~= nil and issecretvalue(v) end
-- Race and gender from a character's id: race "" and female when the game can't say.
local function raceOf(guid)
  if guid and GetPlayerInfoByGUID and not hidden(guid) then
    local ok, _, _, _, englishRace, sex = pcall(GetPlayerInfoByGUID, guid)
    if ok then return englishRace or "", sex ~= 2 end
  end
  return "", true
end
-- A Battle.net whisper (arg 13 is the sender's account id; their name, arg 2, is a tag addons can't read).
local function bnetWhisper(text, id)
  if not bnetOn() or hidden(text) or hidden(id) or type(text) ~= "string" then return end
  local friend = bnetFriend(id)
  local who = listedFriend(friend)
  if not who then return end
  local race, female = raceOf(friend.guid)
  if race == "" and type(friend.race) == "string" then race = friend.race end   -- in WoW but not seen yet: their race's name
  -- a voice picked for the BattleTag, else for the character they're on, else for race and gender
  local id2 = chosen()[who] or (friend.char and chosen()[listed(friend.char) or key(friend.char)])
  local voice
  if id2 then for _, v in ipairs(voices()) do if v.voiceID == id2 then voice = v end end end
  local ok, err = pcall(speak, voice or pickVoice(race, female), clean(text))
  if not ok then say("couldn't speak (" .. tostring(err) .. ").") end
end
f:SetScript("OnEvent", function(_, event, text, sender, _, _, _, _, _, _, _, _, _, guid, bnID)
  if event == "CHAT_MSG_BN_WHISPER" then return bnetWhisper(text, bnID) end
  if hidden(text) or hidden(sender) or hidden(guid) then return end
  if type(sender) ~= "string" or type(text) ~= "string" then return end
  local who = listed(sender)
  if not who then return end
  local race, female = "", true   -- the message says the sender's race and gender; female if it doesn't
  if guid and GetPlayerInfoByGUID then
    local _, _, _, englishRace, sex = GetPlayerInfoByGUID(guid)
    if englishRace then race = englishRace end
    if sex then female = (sex == 3) end
  end
  local ok, err = pcall(speak, voiceFor(who, race, female), clean(text or ""))
  if not ok then say("couldn't speak (" .. tostring(err) .. ").") end
end)

-- /nv add <name>, /nv remove <name>, /nv list. With a whisper target or a target selected, /nv add on its own adds them.
SLASH_NORIHASAVOICE1 = "/nv"
SlashCmdList.NORIHASAVOICE = function(msg)
  local cmd, rest = (msg or ""):match("^%s*(%S*)%s*(.-)%s*$")
  cmd = (cmd or ""):lower()
  if cmd == "add" or cmd == "remove" then
    local n = key(rest ~= "" and rest or (UnitIsPlayer and UnitIsPlayer("target") and UnitName("target")) or "")
    if n == "" then say("/nv " .. cmd .. " <name>, or target them first. A Battle.net friend: /nv " .. cmd .. " Name#1234 (/nv friends).") return end
    names()[n] = (cmd == "add") or nil
    NoriHasAVoiceDB.removed[n] = (cmd == "remove") or nil
    say((cmd == "add" and "reading chat from " or "no longer reading ") .. cap(n) .. ". Now: " .. listText() .. ".")
    if cmd == "add" and isTag(n) and not bnetOn() then say("Battle.net whispers are off: /nv bnet on.") end
  elseif cmd == "friends" then   -- online Battle.net friends, with the BattleTag to add them by
    local list = onlineFriends()
    if #list == 0 then say("no Battle.net friends online.") return end
    for _, x in ipairs(list) do
      say((names()[key(x.tag)] and "[on the list] " or "") .. x.tag .. (x.char and (" (on " .. x.char .. ")") or ""))
    end
    say("add one: /nv add Name#1234")
  elseif cmd == "bnet" then   -- /nv bnet on|off
    NoriHasAVoiceDB = NoriHasAVoiceDB or {}
    local v = rest:lower()
    if v == "on" then NoriHasAVoiceDB.bnet = nil elseif v == "off" then NoriHasAVoiceDB.bnet = false end
    say("Battle.net whispers are " .. (bnetOn() and "on" or "off") .. ". /nv bnet on|off")
  elseif cmd == "voices" then
    for _, v in ipairs(voices()) do say(v.voiceID .. ": " .. tostring(v.name)) end
    if #voices() == 0 then say("no voices found.") end
    say("pick one for a character: /nv voice <name> <number> (then /nv hear <name> to listen)")
  elseif cmd == "voice" then
    local who, num = rest:match("^(.-)%s+(%d+)$")
    if not who then say("/nv voice <name> <number>. /nv voices lists the numbers.") return end
    local id = tonumber(num)
    local found
    for _, v in ipairs(voices()) do if v.voiceID == id then found = v end end
    if not found then say("no voice " .. num .. ". /nv voices lists them.") return end
    who = listed(who) or key(who)
    chosen()[who] = id
    say(cap(who) .. " now speaks as " .. tostring(found.name) .. ".")
    pcall(speak, found, "Hey mon. Dis be how " .. cap(who) .. " sounds now.")
  elseif cmd == "hear" then
    local n = listed(rest) or key(rest)
    if n == "" then say("/nv hear <name>") return end
    pcall(speak, voiceFor(n, "troll", true), "Hey mon. Dis be " .. cap(n) .. ".")
  elseif cmd == "test" then
    local race, female = (rest ~= "" and rest or "troll"), true
    local ok, err = pcall(speak, pickVoice(race, female), "Hey mon, dis be a test.")
    if not ok then say("couldn't speak (" .. tostring(err) .. ").") end
  elseif cmd == "volume" or cmd == "vol" then   -- /nv volume 60 (0 to 200), or + / - for 10 louder or quieter
    NoriHasAVoiceDB = NoriHasAVoiceDB or {}
    local v = tonumber(rest)
    if rest == "+" or rest == "up" then v = volume() + 10 elseif rest == "-" or rest == "down" then v = volume() - 10 end
    if not v then say("volume is " .. volume() .. ". /nv volume 0-200, or /nv volume + / -") return end
    v = math.max(0, math.min(200, math.floor(v + 0.5)))
    NoriHasAVoiceDB.volume = v
    say("volume " .. v .. ".")
    if v > 0 then pcall(speak, pickVoice("troll", false), "Hey mon. Dis loud enough?") end
  elseif cmd == "speed" then   -- /nv speed -10 (slow) to 10 (fast)
    NoriHasAVoiceDB = NoriHasAVoiceDB or {}
    local v = tonumber(rest)
    if not v then say("speed is " .. rate() .. ". /nv speed -10 (slow) to 10 (fast)") return end
    NoriHasAVoiceDB.rate = math.max(-10, math.min(10, math.floor(v + 0.5)))
    say("speed " .. NoriHasAVoiceDB.rate .. ".")
    pcall(speak, pickVoice("troll", false), "Hey mon. Dis be how fast I talk now.")
  elseif cmd == "list" then
    say("reading chat from " .. listText() .. ".")
  else
    say("reading chat from " .. listText() .. ".")
    say("/nv add <name> · /nv remove <name> · /nv list (add or remove with no name uses your target)")
    say("Battle.net friends: /nv add Name#1234 · /nv friends · /nv bnet on|off (" .. (bnetOn() and "on" or "off") .. ")")
    say("/nv volume 0-200 · /nv speed -10 to 10 · /nv voices · /nv voice <name> <number> · /nv hear <name> · /nv test [race]")
  end
end
