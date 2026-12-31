-- Margin Tools party runs (12/20/2026), for the leaderboards' Parties and Guilds: who was in a dungeon run, and one
-- clock for the whole party. Adds to the run MarginGold records:
--   pin   when the party's clock started: the first zone-in (server time) the party's addons know of
--   pend  when the last boss died (server time). Nothing pauses this clock; your own timer is unchanged
--   pt    the five players, "Name;CLASS;flags" (a: has Margin Tools, h: has "Show me on the leaderboards" off)
-- Kept only with "Show me on the leaderboards" on, for a full clear by the same five from the first boss to the last,
-- each of them near at one boss or more. One upload is enough for the whole party.
-- The party's addons tell each other when they zoned in, over the game's addon channel. The game may refuse that in
-- a boss fight: it's sent again after, and without it the clock is your own.

local ns = select(2, ...)   -- Margin Tools' own table: what the files share, so none of it is global
local MP = {}
ns.MarginParty = MP

local PREFIX, VERSION = "MarginTools", "P1"
local COPY_KEPT = 86400      -- a dungeon copy's first zone-in is remembered for a day
local FULL = 5
local enteredAt, inside       -- when you last went into an instance; whether you're in one
local lastSent, lastResult = 0, nil

local function gdb() return ns.MarginGold and ns.MarginGold.db and ns.MarginGold.db() end
local function run() local d = gdb() return d and d.run end
local function now() return GetServerTime and GetServerTime() or time() end
local function hidden(v) return issecretvalue and issecretvalue(v) end

-- "First Last" for a unit: Forever characters have both. Nil when the game won't say yet.
function MP.nameOf(unit)
  local ok, a, b = pcall(UnitName, unit)
  if not ok or hidden(a) or hidden(b) or type(a) ~= "string" or a == "" or a == (UNKNOWNOBJECT or "Unknown") then return nil end
  if not a:find(" ", 1, true) and type(b) == "string" and b ~= "" then a = a .. " " .. b end
  a = a:gsub('[;|"\\%c]', "")
  return a ~= "" and a or nil
end
local function classOf(unit)
  local ok, _, c = pcall(UnitClass, unit)
  if not ok or hidden(c) or type(c) ~= "string" then return "" end
  return c
end

-- The party of five now, { name = { c = class, near = in sight } }; nil when it isn't five, or is a raid, or a name
-- isn't known.
local function roster()
  if (GetNumGroupMembers and GetNumGroupMembers() or 0) ~= FULL or (IsInRaid and IsInRaid()) then return nil end
  local out, n = {}, 0
  for _, unit in ipairs({ "player", "party1", "party2", "party3", "party4" }) do
    local name = MP.nameOf(unit)
    if not name or out[name] then return nil end
    local near = unit == "player"
    if not near and UnitIsVisible then
      local ok, v = pcall(UnitIsVisible, unit)
      near = ok and not hidden(v) and v and true or false
    end
    out[name] = { c = classOf(unit), near = near }
    n = n + 1
  end
  return n == FULL and out or nil
end
local function keyOf(list)
  local names = {}
  for n in pairs(list) do names[#names + 1] = n end
  table.sort(names)
  return table.concat(names, ";")
end

-- ---------------------------------------------------------------- telling the party
function MP.send(force)
  local r, d = run(), gdb()
  if not (r and r.pin and C_ChatInfo and C_ChatInfo.SendAddonMessage) then return end
  if (GetNumGroupMembers and GetNumGroupMembers() or 0) < 2 or (IsInRaid and IsInRaid()) then return end
  if not force and GetTime() - lastSent < 5 then return end
  local me = MP.nameOf("player")
  if not me then return end
  lastSent = GetTime()
  local ok, res = pcall(C_ChatInfo.SendAddonMessage, PREFIX,
    table.concat({ VERSION, tostring(r.id or 0), tostring(r.pin), d.boardOn and "s" or "h", r.zu or "", me }, ";"), "PARTY")
  lastResult = ok and res or "error"
end
function MP.receive(prefix, text, channel)
  if hidden(prefix) or hidden(text) or hidden(channel) then return end
  if prefix ~= PREFIX or channel ~= "PARTY" or type(text) ~= "string" then return end
  local r = run()
  if not r then return end
  local v, id, pin, show, zu, name = text:match("^(%w+);(%d+);(%d+);([sh]);(%w*);([^;]+)$")
  pin = tonumber(pin)
  if v ~= VERSION or tonumber(id) ~= r.id or name == MP.nameOf("player") then return end
  if not pin or pin > now() + 60 or pin < now() - COPY_KEPT then return end
  r.pm = r.pm or {}
  local new = not r.pm[name]
  r.pm[name] = { pin = pin, hide = show == "h" or nil, zu = zu ~= "" and zu or nil }
  if new then MP.send() end   -- they may have come in after your last word
end

-- ---------------------------------------------------------------- the run
function MP.place(inIt)
  inIt = inIt and true or false
  if inIt and not inside then enteredAt = now() end
  inside = inIt
end
function MP.start(r)
  r.pin = enteredAt or now()
  MP.send(true)
end
-- Which copy of the dungeon this is, once a creature has told: the copy's first zone-in is the start, so clearing
-- the way, waiting outside and going back in doesn't start a fresh clock.
function MP.copy(r)
  local d = gdb()
  if not (d and r and r.zu and r.id and r.pin) then return end
  d.copies = type(d.copies) == "table" and d.copies or {}
  local t = now()
  for k, at in pairs(d.copies) do if type(at) ~= "number" or t - at > COPY_KEPT then d.copies[k] = nil end end
  if r.pinned then MP.send() return end   -- a later wing of the same visit has its own start (MarginGold.nextRun)
  local key = r.id .. ":" .. r.zu
  if d.copies[key] and d.copies[key] < r.pin then r.pin = d.copies[key] else d.copies[key] = r.pin end
  MP.send()
end
function MP.boss(r)
  r.pat = now()
  local list = roster()
  if not list then r.psw = true return end   -- not five, or someone's name isn't known: no party run
  local key = keyOf(list)
  if not r.pk then r.pk, r.pl = key, list
  elseif r.pk ~= key then r.psw = true return end
  for n, m in pairs(list) do
    if m.near then r.pl[n].near = true end
    if m.c ~= "" then r.pl[n].c = m.c end
  end
end
function MP.clear(r)
  r.pend = r.pat or now()
  MP.send(true)
  if C_Timer and C_Timer.After then C_Timer.After(3, function() MP.send(true) end) end   -- (refused in the boss fight)
end
-- What the party's addons said, for the next run of the same visit: who has Margin and who hides their name. Without it
-- someone with "Show me on the leaderboards" off was named in the second wing (12/22/2026). Their clocks aren't kept.
function MP.said(r)
  local out
  for n, m in pairs(r and r.pm or {}) do out = out or {} out[n] = { pin = m.pin, hide = m.hide } end
  return out
end
-- The run is being saved: what the party's addons said goes in, the working notes go out.
function MP.finish(r)
  local d = gdb()
  local ok = d and d.boardOn and r.pin and r.pend and r.pk and r.pl and not r.psw and not r.re
  if ok then for _, m in pairs(r.pl) do if not m.near then ok = false end end end
  if ok then
    local me, list = MP.nameOf("player"), {}
    for n, m in pairs(r.pl) do
      local told = r.pm and r.pm[n]
      if told and told.zu and told.zu == r.zu and told.pin < r.pin then r.pin = told.pin end
      list[#list + 1] = n .. ";" .. (m.c or "") .. ";" .. ((told or n == me) and "a" or "") .. (told and told.hide and "h" or "")
    end
    table.sort(list)
    r.pt = list
  else r.pin, r.pend = nil, nil end
  r.pm, r.pk, r.pl, r.psw, r.pat = nil, nil, nil, nil, nil
end
-- "Show me on the leaderboards" turned off: the names leave the saved runs too, so no later upload carries them.
function MP.forget(d)
  for _, r in ipairs(type(d) == "table" and type(d.runs) == "table" and d.runs or {}) do r.pt, r.pin, r.pend = nil, nil, nil end
end

-- /margin party: what Margin knows about this run's party (to check it in the game).
function MP.command()
  local function say(t) DEFAULT_CHAT_FRAME:AddMessage(ns.MarginUI.S.gold .. "Margin Tools|r: " .. t) end
  local r, d = run(), gdb()
  if not (r and r.pin) then say("no dungeon run going. Go into a dungeon first.") return end
  say(string.format("%s: the party's clock started %s ago.%s", r.i or "Dungeon", ns.MarginGold.clock(math.max(0, (r.pend or now()) - r.pin)),
    r.pend and " Stopped at the last boss." or ""))
  local list = roster()
  if not list then say("not a full party of five.") else
    for n, m in pairs(list) do
      local told = r.pm and r.pm[n]
      say("  " .. n .. (m.c ~= "" and (", " .. m.c:sub(1, 1) .. m.c:sub(2):lower()) or "") .. (m.near and "" or ", not in sight") ..
        (n == MP.nameOf("player") and "" or told and ", has Margin Tools" or ", Margin Tools not heard from"))
    end
  end
  if r.psw then say("this run won't count for a party: the five changed, or weren't five at a boss.") end
  if not (d and d.boardOn) then say("\"Show me on the leaderboards\" is off, so this run won't be on the party boards.") end
  say("last message to the party: " .. (lastSent == 0 and "none yet" or tostring(lastResult)) .. ", this copy: " .. tostring(r.zu or "not known yet"))
end
if ns.MarginCommands then
  ns.MarginCommands.party = { run = MP.command, help = { "/margin party", "your dungeon party and its clock, as the leaderboards will see them" } }
end

local ev = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_LOGIN", "CHAT_MSG_ADDON", "GROUP_ROSTER_UPDATE", "PLAYER_REGEN_ENABLED" }) do pcall(ev.RegisterEvent, ev, e) end
local unsaid = false   -- the party changed in a fight: told after it
ev:SetScript("OnEvent", function(_, event, a1, a2, a3)
  if event == "PLAYER_LOGIN" then
    if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then pcall(C_ChatInfo.RegisterAddonMessagePrefix, PREFIX) end
    return
  end
  if ns.MarginUI.on and not ns.MarginUI.on("dungeons") then return end
  local r = run()
  if not r then return end
  if event == "CHAT_MSG_ADDON" then pcall(MP.receive, a1, a2, a3)
  elseif event == "GROUP_ROSTER_UPDATE" then
    if InCombatLockdown and InCombatLockdown() then unsaid = true else MP.send() end
  elseif unsaid then unsaid = false MP.send() end
end)
