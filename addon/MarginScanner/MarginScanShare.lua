-- Margin Tools: scans passed on to your guild and party (12/28/2026, Zach: "Build both, and have Sharing data be on
-- automatically"), so prices stay fresh hours away from the auction house and without a /reload.
--   * A full scan that's done goes out to everyone in the guild or party with Margin, about a message a second, on hold in
--     fights and dungeons. It counts like a scan of your own: whichever is newest wins (MarginScan, MarginAuction.now).
--   * At login, prices over half an hour old: Margin asks once, and one member with a newer scan sends it.
--   * One list per auction house in ten minutes in a guild or party, however many people scan.
-- Only prices are sent: no names, no gold, nothing you bought or sold. Off: nothing goes out and nothing is taken in.
--
-- Messages, all beginning "1;":  B;token;house;time;parts;items   a list begins
--                                P;token;number;prices           one part of it
--                                Q;token;house;time              has anyone newer prices than these?

local ns = select(2, ...)   -- Margin Tools' own table: what the files share, so none of it is global
local SS = {}
ns.MarginScanShare = SS
local PREFIX, V = "MarginPx", "1"
SS.PACE = 1.1      -- seconds between two messages: the game lets about one a second through
SS.SIZE = 235      -- letters of prices in one (255 is the most a message can be)
SS.REST = 600      -- seconds between two lists of the same house in one place
SS.OLD = 1800      -- prices older than this are asked about at login; an answer must be this much newer
SS.STALE = 6 * 3600   -- an older scan isn't worth sending

local function clock() return GetServerTime and GetServerTime() or time() end
local function gdb() return ns.MarginGold and ns.MarginGold.db and ns.MarginGold.db() end
function SS.on()
  local d = gdb()
  return d ~= nil and d.shareScans ~= false and not (ns.MarginUI and ns.MarginUI.on and not ns.MarginUI.on("ah"))
end
local function hidden(v) return issecretvalue and issecretvalue(v) or false end
local function log(text)
  local d = MarginScannerDB
  if type(d) ~= "table" then return end
  d.scanLog = type(d.scanLog) == "table" and d.scanLog or {}
  table.insert(d.scanLog, date("%m/%d %H:%M:%S ") .. text)
  while #d.scanLog > 14 do table.remove(d.scanLog, 1) end
end

-- ---------------------------------------------------------------- prices as letters
-- Numbers in fives of bits, smallest first; a letter from the second half of the list means there's more to come.
local LETTERS = "0123456789abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ-_"
local letter, value = {}, {}
for i = 1, #LETTERS do letter[i - 1], value[LETTERS:byte(i)] = LETTERS:sub(i, i), i - 1 end
local function enc(n)
  local s = ""
  repeat
    local d = n % 32
    n = (n - d) / 32
    s = s .. letter[n > 0 and d + 32 or d]
  until n <= 0
  return s
end
-- { [item] = copper } as parts of at most SIZE letters. Each part stands on its own, so a lost one costs only its own items.
function SS.pack(map)
  local ids, out = {}, {}
  for id in pairs(map) do ids[#ids + 1] = id end
  table.sort(ids)
  local part, size, last = {}, 0, 0
  for i, id in ipairs(ids) do
    local one = enc(id - last) .. enc(map[id])
    if size + #one > SS.SIZE then
      out[#out + 1] = table.concat(part)
      part, size, one = {}, 0, enc(id) .. enc(map[id])
    end
    part[#part + 1], size, last = one, size + #one, id
    if i % 32 == 0 then ns.MarginUI.breathe() end
  end
  if size > 0 then out[#out + 1] = table.concat(part) end
  return out, #ids
end
-- Adds a part's prices to `into`: how many, or nil when it isn't one.
function SS.unpack(text, into)
  local id, first, n, count, unit = 0, nil, 0, 0, 1
  local got = {}
  for i = 1, #text do
    local v = value[text:byte(i)]
    if not v then return nil end
    n = n + (v % 32) * unit
    unit = unit * 32
    if unit > 32 ^ 8 then return nil end
    if v < 32 then
      if first == nil then
        first = n
      else
        id = id + first
        if first < 1 or n < 1 then return nil end
        got[id], count, first = n, count + 1, nil
      end
      n, unit = 0, 1
    end
  end
  if first ~= nil or unit ~= 1 then return nil end
  for k, c in pairs(got) do into[k] = c end
  return count
end

-- ---------------------------------------------------------------- sending
local lists = {}      -- lists on their way out, one after another: { ch, house, t, token, parts, i }
local due = {}        -- "GUILD;1:113" -> when an asked-for list goes out
local heard = {}      -- "GUILD;1:113" -> when a list of it last began there, yours or someone's
local coming = {}     -- token -> a list on its way in
local worker = CreateFrame("Frame")
worker:Hide()
SS.worker = worker
local nextAt = 0
local function newToken()
  local t = ""
  for _ = 1, 4 do t = t .. letter[math.random(0, 61)] end
  return t
end
local mine = {}   -- tokens of this session: your own messages come back to you

function SS.places()
  local out = {}
  local guild = IsInGuild and IsInGuild() and true or false
  if guild then out[1] = "GUILD" end
  local n = GetNumGroupMembers and GetNumGroupMembers() or 0
  if n >= 2 and not (IsInRaid and IsInRaid()) then
    local others = not guild
    for i = 1, n - 1 do if not (UnitIsInMyGuild and UnitIsInMyGuild("party" .. i)) then others = true end end
    if others then out[#out + 1] = "PARTY" end
  end
  return out
end
local function raw(body, ch)
  if not (C_ChatInfo and C_ChatInfo.SendAddonMessage) then return "never" end
  local ok, res = pcall(C_ChatInfo.SendAddonMessage, PREFIX, V .. ";" .. body, ch)
  if ok and (res == nil or res == true or res == 0) then return "sent" end
  if ok and (res == 3 or res == 8 or res == 9 or res == false) then return "later" end   -- too many at once
  if ok and res == 11 then return "held" end                                             -- not in this fight or dungeon
  return "never"
end
-- Puts a house's scan in line for a guild or party, unless a list of it went out there a moment ago.
local function queue(ch, house, asked)
  local map, t = ns.MarginScan.scanned(house)
  if not map or clock() - t > SS.STALE then return false end
  local key = ch .. ";" .. house
  if GetTime() - (heard[key] or -1e9) < SS.REST then return false end
  for _, l in ipairs(lists) do if l.ch == ch and l.house == house then return false end end
  local l = { ch = ch, house = house, t = t, token = newToken(), i = 0, at = GetTime(), asked = asked }
  mine[l.token] = true
  lists[#lists + 1] = l
  ns.MarginUI.quietly(function() l.parts, l.n = SS.pack(map) end)
  worker:Show()
  return true
end
function SS.share(house)
  if not SS.on() then return end
  for _, ch in ipairs(SS.places()) do queue(ch, house) end
end
local function busyElsewhere()
  return (InCombatLockdown and InCombatLockdown()) or (IsInInstance and IsInInstance()) or false
end
local function drop(l) for i, x in ipairs(lists) do if x == l then table.remove(lists, i) return end end end
local function step()
  local t = GetTime()
  local l = lists[1]
  if not l then return end
  if not SS.on() or t - l.at > 1800 then drop(l) return end
  if not l.parts then return end   -- still being written
  if busyElsewhere() then nextAt = t + 5 return end
  local body
  if l.i == 0 then body = string.format("B;%s;%s;%d;%d;%d", l.token, l.house, l.t, #l.parts, l.n)
  else body = string.format("P;%s;%d;%s", l.token, l.i, l.parts[l.i]) end
  local how = raw(body, l.ch)
  if how == "sent" then
    if l.i == 0 then heard[l.ch .. ";" .. l.house], l.from = t, t end
    l.i, nextAt = l.i + 1, t + SS.PACE
    if l.i > #l.parts then
      log(string.format("shared %d prices of %s with the %s%s: %d messages in %.0fs", l.n, l.house, l.ch:lower(), l.asked and " (someone asked)" or "", #l.parts + 1, t - l.from))
      drop(l)
    end
  elseif how == "never" then log("sharing stopped: the game wouldn't send it") drop(l)
  else nextAt = t + (how == "held" and 10 or 3) end
end

-- ---------------------------------------------------------------- receiving
local function finish(token, l)
  coming[token] = nil
  local whole = l.got == l.k
  log(string.format("got %d of %d prices of %s from the %s in %.0fs", l.items, l.n, l.house, l.ch:lower(), GetTime() - l.from))
  if l.items > 0 then ns.MarginScan.take(l.house, l.t, l.map, whole) end
end
local function known(house)
  for _, h in ipairs((ns.MarginPrices and ns.MarginPrices.houses) or {}) do if h.key == house then return true end end
  return false
end
function SS.receive(prefix, msg, ch, sender)
  if hidden(prefix) or hidden(msg) or hidden(ch) or hidden(sender) then return end
  if prefix ~= PREFIX or (ch ~= "GUILD" and ch ~= "PARTY") or type(msg) ~= "string" or not SS.on() then return end
  local v, kind, token, rest = msg:match("^(%w+);(%u);(%w%w%w%w);(.*)$")
  if v ~= V or mine[token] then return end
  if kind == "P" then
    local l = coming[token]
    local i, text = rest:match("^(%d+);(.+)$")
    i = tonumber(i)
    if not (l and i) or l.who ~= sender or i < 1 or i > l.k or l.have[i] then return end
    local n = SS.unpack(text, l.map)
    if not n then return end
    l.have[i], l.got, l.items, l.last = true, l.got + 1, l.items + n, GetTime()
    if l.got == l.k then finish(token, l) end
  elseif kind == "B" then
    local house, t, k, n = rest:match("^(%d+:%d+);(%d+);(%d+);(%d+)$")
    t, k, n = tonumber(t), tonumber(k), tonumber(n)
    if not (house and known(house)) or k < 1 or k > 400 or t > clock() + 120 or clock() - t > SS.STALE then return end
    local key = ch .. ";" .. house
    heard[key], due[key] = GetTime(), nil
    -- two at once: the newer one goes on, the other stops
    for j = #lists, 1, -1 do
      local l = lists[j]
      if l.ch == ch and l.house == house and (t > l.t or t == l.t and token < l.token) then table.remove(lists, j) end
    end
    if t > (ns.MarginAuction.seenAt(house) or 0) + 60 then
      coming[token] = { who = sender, ch = ch, house = house, t = t, k = k, n = n, got = 0, items = 0, map = {}, have = {}, from = GetTime(), last = GetTime() }
      worker:Show()
    end
  elseif kind == "Q" then
    local house, t = rest:match("^(%d+:%d+);(%d+)$")
    if not house then return end
    local map, at = ns.MarginScan.scanned(house)
    local key = ch .. ";" .. house
    if map and at > tonumber(t) + SS.OLD and clock() - at < SS.STALE and GetTime() - (heard[key] or -1e9) >= SS.REST and not due[key] then
      due[key] = GetTime() + 2 + math.random() * 10   -- (everyone waits a different while: the first to begin is the only one)
      worker:Show()
    end
  end
end
-- After login, when the prices are old: has anyone newer ones?
function SS.ask()
  local d = gdb()
  local house = d and d.house or ns.MarginHouse and ns.MarginHouse.detected
  if not (SS.on() and house) or busyElsewhere() then return false end
  local at = ns.MarginAuction.seenAt(house) or 0
  if clock() - at < SS.OLD then return false end
  local any = false
  for _, ch in ipairs(SS.places()) do
    local token = newToken()
    mine[token] = true
    if raw(string.format("Q;%s;%s;%d", token, house, at), ch) == "sent" then any = true end
  end
  return any
end

worker:SetScript("OnUpdate", function()
  local t = GetTime()
  for key, at in pairs(due) do
    if t >= at then
      due[key] = nil
      local ch, house = key:match("^(%u+);(.+)$")
      queue(ch, house, true)
      break
    end
  end
  for token, l in pairs(coming) do if t - l.last > 90 then finish(token, l) break end end   -- the rest isn't coming
  if t >= nextAt then step() end
  if not (lists[1] or next(due) or next(coming)) then worker:Hide() end
end)

function SS.reset() lists, due, heard, coming, mine, nextAt = {}, {}, {}, {}, {}, 0 end   -- (for tests)
function SS.state() return #lists, coming, due end

local ev = CreateFrame("Frame")
ev:RegisterEvent("CHAT_MSG_ADDON")
ev:RegisterEvent("PLAYER_LOGIN")
ev:SetScript("OnEvent", function(_, event, ...)
  if event == "CHAT_MSG_ADDON" then SS.receive(...) return end
  if event ~= "PLAYER_LOGIN" then return end
  if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then pcall(C_ChatInfo.RegisterAddonMessagePrefix, PREFIX) end
  if C_Timer and C_Timer.After then C_Timer.After(20, function() SS.ask() end) end
end)
