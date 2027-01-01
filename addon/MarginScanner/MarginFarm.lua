-- Margin Tools: farming a dungeon alone (12/29/2026, Zach: "adjust our dungeon tracker to also track gold farm style clears",
-- "it's not just ZF that can be solo farmed"). A farm skips most of the dungeon, so a full clear's boss count and best time say
-- nothing about it. Alone in a dungeon the tracker is about this run against your usual one there: the bosses you usually kill
-- (learned from your own last runs, so any route fits), gold per hour with the reset and the walk back in, and how many fresh
-- copies you've used this hour. Back outside it stays: how the run went, Reset, then the session once you stop.
-- Everything comes from the runs MarginGold already keeps; only where you are in a session is new (db.farm), and it stays here.
local ns = select(2, ...)   -- Margin Tools' own table: what the files share, so none of it is global
ns.MarginFarm = ns.MarginFarm or {}
local MF, MR = ns.MarginFarm, ns.MarginRun
local S = ns.MarginUI.S

local BREAK = 300        -- outside between two runs: the reset and the walk back count, this much of it at most
local STOP = 900         -- this long without going back in: you're done
local ONCE = 180         -- (someone who went in alone just once isn't farming: the window goes sooner)
local LIMIT, HOUR = 5, 3600   -- fresh copies of one dungeon an hour (the game's hotfix of 11/20/2026)
local ITSELF = 1800      -- a dungeon nobody is in starts fresh by itself after about this long
local USUAL, BOSSES = 10, 5   -- your usual time and gold: the middle of your last ten; which bosses: your last five

local function gdb() return ns.MarginGold and ns.MarginGold.db and ns.MarginGold.db() end
local function run() local d = gdb() return d and d.run end
local function coins(c) return ns.MarginGold.coins(math.floor((c or 0) + 0.5), true) end
local function grey(t) return S.grey .. t .. "|r" end
local function hi(t) return S.goldHi .. t .. "|r" end
local function server() return GetServerTime and GetServerTime() or time() end
local function who() return ns.MarginUI.who and ns.MarginUI.who() or "?" end
local function inAny() return IsInInstance ~= nil and (IsInInstance()) and true or false end
local function myClass() local _, c = UnitClass("player") return c end
local function median(t)
  if #t == 0 then return nil end
  table.sort(t)
  local m = math.floor(#t / 2)
  return #t % 2 == 1 and t[m + 1] or (t[m] + t[m + 1]) / 2
end

-- ---------------------------------------------------------------- alone, also with a group that isn't in here
-- (12/30/2026, a tester in Zul'Farrak: someone in your group who stands outside, or is offline, isn't farming with you)
local function hidden(v) return issecretvalue ~= nil and issecretvalue(v) or false end
local function ask(f, ...)
  if not f then return nil end
  local t = { pcall(f, ...) }
  for i = 1, 5 do if hidden(t[i]) then return nil end end
  if t[1] then return t[2], t[3], t[4], t[5] end
end
local function group() return GetNumGroupMembers and (GetNumGroupMembers() or 0) or 0 end
-- Surely somewhere else: offline, or the game puts them on another map. Not knowing isn't enough.
local function away(unit, id)
  if ask(UnitIsConnected, unit) == false then return true end
  if ask(UnitIsVisible, unit) then return false end
  local _, _, _, map = ask(UnitPosition, unit)
  if type(map) == "number" then return map ~= id end
  local theirs = C_Map and ask(C_Map.GetBestMapForUnit, unit)
  local info = theirs and ask(C_Map.GetMapInfo, theirs)
  return type(info) == "table" and info.mapType == 3 and theirs ~= ask(C_Map.GetBestMapForUnit, "player") or false   -- (3: a zone)
end
-- How many of your group may be in here with you, you included.
function MF.here(id)
  local n, raid = group(), IsInRaid and IsInRaid()
  if n < 2 then return 1 end
  local c = 1
  for i = 1, raid and n or n - 1 do
    local unit = (raid and "raid" or "party") .. i
    if not (raid and ask(UnitIsUnit, unit, "player")) and not away(unit, id) then c = c + 1 end
  end
  return c
end

-- ---------------------------------------------------------------- your runs alone
-- Nobody with you, and not a raid: a saved run, or the one you're in.
function MF.solo(r)
  if not r or (r.size or 1) > 1 or r.pt or (r.max or 5) > 10 then return false end
  if r.value ~= nil then return r.size == 1 end
  return group() < 2 or r.alone == true
end
-- The name a run goes by. In a dungeon with wings, before anything has said which one: the one you farmed last.
function MF.name(r)
  if not r then return nil end
  if r.value ~= nil then return not r.w and r.fn or ns.MarginGold.runName(r) end
  local n = MR.name(r)
  r.fn = nil
  if n == r.i and MR.hasWings(r) then
    local d = gdb()
    for i = #(d.runs or {}), 1, -1 do
      local o = d.runs[i]
      if o.id == r.id and (o.w or o.fn) and MF.solo(o) then r.fn = o.w or o.fn return r.fn end   -- (noted, so the saved run is found under it)
    end
  end
  return n
end
-- Your solo runs of one dungeon, oldest first. mine: only this character's class (an alt's farm is another farm).
function MF.runs(name, mine)
  local out, cls = {}, mine and myClass()
  for _, r in ipairs((gdb() or {}).runs or {}) do
    if MF.solo(r) and (r.value or 0) > 0 and MF.name(r) == name and not (cls and r.cls and r.cls ~= cls) then out[#out + 1] = r end
  end
  return out
end
-- What a run there usually takes and brings: seconds, copper, over how many. except: a run that isn't counted.
function MF.usual(name, except)
  local secs, value, list = {}, {}, MF.runs(name, true)
  for i = #list, 1, -1 do
    if list[i] ~= except and #secs < USUAL then secs[#secs + 1] = list[i].secs or 0 value[#value + 1] = list[i].value or 0 end
  end
  return median(secs), median(value), #secs
end
-- The bosses you usually kill there, in the order you do: on at least half of your last five runs. Without runs of your
-- own, what most players who farm it kill (the price file). Second: whether it's yours.
function MF.usualBosses(name)
  local list, n, at, seen = MF.runs(name, true), 0, {}, {}
  for i = #list, math.max(1, #list - BOSSES + 1), -1 do
    n = n + 1
    for k, b in ipairs(list[i].b or {}) do
      seen[b] = (seen[b] or 0) + 1
      at[b] = (at[b] or 0) + k
    end
  end
  local out = {}
  if n == 0 then
    for _, x in ipairs(ns.MarginPrices and type(ns.MarginPrices.soloKills) == "table" and ns.MarginPrices.soloKills[name] or {}) do
      if x[2] >= 50 then out[#out + 1] = x[1] end
    end
    return out, false
  end
  for b, c in pairs(seen) do if c * 2 >= n then out[#out + 1] = b end end
  table.sort(out, function(a, b)
    local x, y = at[a] / seen[a], at[b] / seen[b]
    if x ~= y then return x < y end
    return a < b
  end)
  return out, true
end
-- Your days of farming it, the newest first: { at, n, secs (with the walks back in), value, best (the quickest whole run),
-- last, runs }. A night that goes past midnight stays one day.
local function walk(gap) return gap and gap > 0 and gap <= STOP and math.min(gap, BREAK) or 0 end   -- (longer than that and you had stopped)
function MF.days(name, mine)
  local out, cur, before = {}, nil, nil
  for _, r in ipairs(MF.runs(name, mine)) do
    local gap = before and (r.start or 0) - (before.start or 0) - (before.secs or 0)
    local on = gap and gap >= -60 and gap <= STOP
    local day = on and cur.day or date("%Y%m%d", r.start or 0)
    if not cur or cur.day ~= day then
      cur = { day = day, at = r.start or 0, n = 0, secs = 0, value = 0, runs = {} }
      table.insert(out, 1, cur)
    end
    cur.n = cur.n + 1
    cur.secs = cur.secs + (r.secs or 0) + walk(gap)
    cur.value = cur.value + (r.value or 0)
    cur.runs[cur.n] = r
    cur.last = r
    before = r
  end
  for _, d in ipairs(out) do
    local each = d.value / d.n   -- (one you gave up on isn't your best time)
    for _, r in ipairs(d.runs) do if (r.value or 0) * 2 >= each and (not d.best or r.secs < d.best) then d.best = r.secs end end
  end
  return out
end
-- Copper an hour. each: what a whole run brings; nobody gets more of those in an hour than the game gives fresh copies.
function MF.rate(value, secs, each)
  if secs <= 0 then return 0 end
  local v = value * 3600 / secs
  if each and each > 0 and not MF.noLimit() then v = math.min(v, each * LIMIT) end
  return v
end
-- Today there, with the run going on: { n (finished), value, secs }
local function today(name, r)
  local d = MF.days(name, true)[1]
  local now = date("%Y%m%d", time())
  local f = (gdb() or {}).farm
  local on = d and (d.day == now or f and f.day == d.day)
  local t = { n = on and d.n or 0, value = on and d.value or 0, secs = on and d.secs or 0, day = on and d or nil }
  if r then
    local l = t.day and t.day.last
    local gap = l and (r.start or 0) - (l.start or 0) - (l.secs or 0)
    t.whole = t.value + MR.worth(r).total
    t.all = t.secs + MR.secs(r) + walk(gap)
  else t.whole, t.all = t.value, t.secs end
  return t
end
MF.today = today

-- ---------------------------------------------------------------- fresh copies
-- The game doesn't say which copy of a dungeon you're in (12/29/2026: a creature's number is hidden inside), so it's counted
-- by how you got there: going in is a new copy, unless it's the one you left and nothing has reset it. Kept for each
-- character: db.fresh[who][dungeon] = { at = { when you went into each }, left, reset }.
local function book(name)
  local d = gdb()
  if not (d and name) then return nil end
  d.fresh = type(d.fresh) == "table" and d.fresh or {}
  local mine = type(d.fresh[who()]) == "table" and d.fresh[who()] or {}
  d.fresh[who()] = mine
  mine[name] = type(mine[name]) == "table" and mine[name] or { at = {} }
  return mine[name]
end
MF.book = book
local cur = false   -- the dungeon you're in
local function counted(r)
  if (r.max or 5) > 10 then return end
  cur = r.i or false
  local b = book(r.i)
  if not b or r.fc then return end
  r.fc = true
  local now = server()
  local same = #b.at > 0 and not b.reset and (not b.left or now - b.left < ITSELF)
  b.left, b.reset = nil, nil
  if same then return end
  for i = #b.at, 1, -1 do if now - b.at[i] >= HOUR then table.remove(b.at, i) end end
  b.at[#b.at + 1] = now
end
local function left()
  local b = cur and book(cur)
  if b then b.left = server() end
  cur = false
end
-- Been in more than the limit within an hour: then it isn't one here. Asked again after a day.
function MF.noLimit()
  local at = (gdb() or {}).farmNoLimit
  return type(at) == "number" and server() - at < 86400 and server() >= at
end
-- How many copies of it you've been in within the hour, and the seconds until another opens when that's all of them. nil
-- where there turns out to be no limit: nothing is said about it then.
function MF.copies(name)
  local d = gdb()
  if not d or not name or MF.noLimit() then return nil end
  local now, at, sure = server(), {}, 0
  for _, t in ipairs((book(name) or { at = {} }).at) do
    if now - t < HOUR then
      at[#at + 1] = t
      if now - t < HOUR - 120 then sure = sure + 1 end
    end
  end
  if sure > LIMIT then d.farmNoLimit = now return nil end
  table.sort(at)
  return #at, #at >= LIMIT and math.max(1, at[#at - LIMIT + 1] + HOUR - now) or 0
end

-- ---------------------------------------------------------------- where you are in it (db.farm)
-- { id, i, who, day, out (when you left), opens (when the next copy does), reset, closed (the x), done, why }
local asked, askedAt
local function farm()
  local d = gdb()
  local f = d and d.farm
  if type(f) ~= "table" or f.who ~= who() then return nil end
  return f
end
MF.state = farm
-- Farm or Full clear, remembered for each dungeon.
function MF.full(r)
  local d = gdb()
  return d and type(d.farmFull) == "table" and r and d.farmFull[r.i or ""] == true or false
end
function MF.setFull(r, on)
  local d = gdb()
  if not (d and r and r.i) then return end
  d.farmFull = type(d.farmFull) == "table" and d.farmFull or {}
  d.farmFull[r.i] = on and true or nil
end
local function lastRun(f)   -- the newest one saved there
  local d = gdb()
  for i = #(d.runs or {}), 1, -1 do
    local r = d.runs[i]
    if r.id == f.id and MF.solo(r) and (r.value or 0) > 0 then return r end
    if (r.start or 0) < (f.at or 0) - STOP then return nil end
  end
end
-- The run you've just walked out of, saved or not yet; its dungeon's name.
local function lately(f)
  local r = run()
  if r and not r.inAt and r.id == f.id and MF.solo(r) and MR.secs(r) >= 60 then return r, MF.name(r) end
  local o = lastRun(f)
  return o, MF.name(o)
end
-- When it's over: you haven't gone back in for a while (while you wait for a fresh copy, a while after it opens).
local function over(f)
  if not f.out then return false end
  local last, name = lately(f)
  local t = name and today(name)
  local days = name and MF.days(name, true) or {}
  local once = (t and t.n or 0) + (last and last.value == nil and 1 or 0) < 2 and not (days[2] and time() - days[2].at < 7 * 86400)
  local stop = f.out + (once and ONCE or STOP)
  local _, wait = MF.copies(f.i)
  if wait and wait > 0 then f.opens = time() + wait end
  if f.opens and not once then stop = math.max(stop, f.opens + BREAK) end
  return time() >= stop, once
end
local function howItWent(f)   -- name, the day, its worth
  local o = lastRun(f)
  local name = MF.name(o)
  local t = name and today(name)
  if t and t.day and t.n > 1 then return name, t.day end
end
function MF.long(secs)   -- "1h 03m", "52 min"
  local m = math.floor(secs / 60 + 0.5)
  return m >= 60 and string.format("%dh %02dm", math.floor(m / 60), m % 60) or m .. " min"
end
-- Over without its card having been seen (you went into something else): one line in chat.
local function finish(f, r)
  local d = gdb()
  d.farm = nil
  if not r then MR.hide() end   -- (outside, or in a battleground: nothing of it stays up)
  -- two dungeons farmed in turn: not a line at every swap
  local other = r and r.id ~= f.id and MF.days(MF.name(r), true)[1]
  if other and time() - (other.last.start or 0) - (other.last.secs or 0) < HOUR then return end
  local name, day = howItWent(f)
  if name and not f.done and not f.closed and MR.on() then
    DEFAULT_CHAT_FRAME:AddMessage(S.gold .. "Margin Tools|r: " .. name .. " farm: " .. day.n .. " runs in " .. MF.long(day.secs) .. ", " .. coins(day.value) .. " \194\183 ~"
      .. ns.MarginGold.coinsRound(MF.rate(day.value, day.secs, day.value / day.n)) .. "/hr.")
  end
end
-- In a group whose others are all somewhere else: asked every 15 seconds. A minute of it and you're farming (the first one in
-- waits for the rest that long); twice in a row without being sure, and you aren't alone any more.
local EVERY, SURE = 15, 60
local watch = CreateFrame("Frame")
watch:Hide()
watch.run, watch.since, watch.unsure, watch.acc = false, false, 0, 0
local function look()
  local r = watch.run
  if not r or run() ~= r or not r.inAt or group() < 2 or r.pt then watch.run = false watch:Hide() return end
  local n = MF.here(r.id)
  if n > 1 then
    watch.since, watch.unsure = false, watch.unsure + 1
    if r.alone and watch.unsure >= 2 then
      r.alone, r.size = nil, n
      gdb().farm = nil
      if MR.shown() then MR.refresh() end
    end
    return
  end
  watch.since, watch.unsure = watch.since or GetTime(), 0
  if r.alone or GetTime() - watch.since < SURE then return end
  r.alone, r.size = true, 1
  MF.entered(r)
  if MR.shown() then MR.refresh() end
end
watch:SetScript("OnUpdate", function(_, dt)
  watch.acc = watch.acc + dt
  if watch.acc < EVERY then return end
  watch.acc = 0
  pcall(look)
end)
MF.watch = watch   -- (for tests)
-- Going into a dungeon, or back into it.
function MF.entered(r)
  local d, f = gdb(), farm()
  if not (d and r) then return end
  counted(r)
  if group() > 1 and not r.pt and (r.max or 5) <= 10 then
    -- (the next run of a farm with them outside: no minute to wait)
    if not r.alone and f and f.id == r.id and f.with and MF.here(r.id) == 1 then r.alone, r.size = true, 1 end
    if watch.run ~= r then watch.run, watch.since, watch.unsure, watch.acc = r, MF.here(r.id) == 1 and GetTime(), 0, 0 end
    watch:Show()
  end
  local closed = nil
  if f and (f.id ~= r.id or f.done or f.out and over(f)) then
    if f.id == r.id and f.closed and time() - (f.out or time()) <= STOP then closed = true end   -- (you closed it: a slow walk back doesn't open it)
    finish(f, r) f = nil
  end
  if not MF.solo(r) then d.farm = nil return end
  if not f then
    f = { id = r.id, i = r.i, who = who(), at = r.start, day = date("%Y%m%d", r.start or time()), closed = closed }
    d.farm = f
  end
  f.with = group() > 1 and group() or nil
  if f.hand or r.hand then f.hand, r.hand = true, true end   -- (you opened it yourself: for the whole session)
  if f.closed then r.hideTracker = true end   -- (the x is for the whole session)
  f.out, f.reset, f.why, f.opens = nil, nil, nil, nil
end
-- Outside, as often as the game says so. A corpse run is still the run.
function MF.outside()
  local d, f = gdb(), farm()
  if not f then return end
  local r = run()
  if r and not MF.solo(r) then d.farm = nil MR.hide() return end
  if r then MF.name(r) end
  f.out = f.out or time()
  if inAny() then finish(f) return end   -- (a battleground)
  if UnitIsDeadOrGhost and UnitIsDeadOrGhost("player") then return end
  if not f.done and over(f) then MF.stop() end
  if MF.view(r) then MR.open() end
end
local woke = false
function MF.placed(inside)
  if not woke then   -- just logged in (or a /reload): what was over by then doesn't come back
    woke = true
    local f = farm()
    if f and (f.done or time() - (f.out or f.at or 0) > STOP) then gdb().farm = nil end
  end
  if not inside then left() end
  if inside then
    MF.entered(run())
    local r = run()
    if r and r.hideTracker then MR.hide() elseif MR.shown() then MR.refresh() end
  else MF.outside() end
end

-- ---------------------------------------------------------------- the reset
local function pattern(text) return ns.MarginGold.toPattern and type(text) == "string" and ns.MarginGold.toPattern(text) or nil end
function MF.canReset() return ResetInstances ~= nil and not inAny() and (group() < 2 or not UnitIsGroupLeader or UnitIsGroupLeader("player") and true or false) end
function MF.reset()
  local f = farm()
  if not f or f.reset or not MF.canReset() then return end
  asked, askedAt, f.why = true, GetTime(), nil
  ResetInstances()
  MR.refresh()
  if C_Timer and C_Timer.After then
    C_Timer.After(3, function()   -- (the game says nothing when there's nothing to reset)
      if asked and GetTime() - askedAt >= 2.9 then asked = nil f.why = "nothing to reset" MR.refresh() end
    end)
  end
end
-- What the game says in chat about a reset (it can be by your own macro or an alt's, too).
function MF.system(msg)
  if type(msg) ~= "string" then return end
  local f = farm()
  local name = msg:match(pattern(INSTANCE_RESET_SUCCESS or "%s has been reset.") or "^$")
  local said = false
  if name then
    local mine = ((gdb() or {}).fresh or {})[who()]
    if type(mine) == "table" and type(mine[name]) == "table" then mine[name].reset = true end
  end
  if not f then return end
  if name then
    if name == f.i or asked then f.reset, f.why, asked, said = true, nil, nil, true book(f.i).reset = true end
  else
    for text, why in pairs({ [INSTANCE_RESET_FAILED or "Cannot reset %s.  There are players still inside the instance."] = "someone's still inside",
        [INSTANCE_RESET_FAILED_OFFLINE or "Cannot reset %s.  There are players offline in your party."] = "someone's offline",
        [INSTANCE_RESET_FAILED_ZONING or "Cannot reset %s.  There are players in your party attempting to zone into an instance."] = "someone's going in" }) do
      if msg:match(pattern(text) or "^$") then f.why, asked, said = why, nil, true end
    end
  end
  if said and MR.shown() then MR.refresh() end
end

-- ---------------------------------------------------------------- the tracker's farm view
-- What the window shows: "in" (farming now), "out" (just back outside), "done" (the session's card), nil: the tracker as it is.
function MF.view(r)
  local f = farm()
  if not f or f.closed or not (ns.MarginHub and ns.MarginHub.pick) or ns.MarginUI.on and not ns.MarginUI.on("dungeons") then return nil end
  if not f.hand and not MR.on() then return nil end
  if r and r.inAt then return MF.solo(r) and not MF.full(r) and not r.hideTracker and "in" or nil end
  if MF.full(f) or not f.hand and ns.MarginUI.quiet and ns.MarginUI.quiet() then return nil end
  if f.done then return "done" end
  if not f.out then return nil end
  local last = lately(f)
  return last and "out" or nil
end
-- /margin tracker check: why the farm view is or isn't there, in one line to pass on. No names in it.
function MF.why()
  local d, r, f, n = gdb(), run(), farm(), group()
  local get = C_AddOns and C_AddOns.GetAddOnMetadata or GetAddOnMetadata
  local ver = get and get("MarginScanner", "Version") or "?"
  local where = r and r.inAt and tostring(r.i) .. " (" .. tostring(r.id) .. ")" or inAny() and "inside, but no run started" or "outside"
  local why
  if ns.MarginUI.on and not ns.MarginUI.on("dungeons") then why = "Dungeons is off in Settings > Features"
  elseif f and f.hand and not f.closed and MF.view(r) then why = nil   -- (opened by hand: the two below don't count)
  elseif d.runTracker == false then why = "the dungeon tracker is off (/margin tracker on)"
  elseif r and r.inAt then
    if ns.MarginUI.quiet and ns.MarginUI.quiet() and not MR.shown() then why = "Quiet mode is on"
    elseif r.hideTracker or f and f.closed then why = "you closed it with the x (/margin tracker opens it)"
    elseif MF.full(r) then why = "Full clear is picked for this dungeon"
    elseif (r.max or 5) > 10 then why = "it's for dungeons, not raids"
    elseif r.pt or not MF.solo(r) then
      local c = MF.here(r.id)
      why = n < 2 and "you had a group earlier in this run" or c > 1 and c - 1 .. " of your group may be in here with you" or "your group is elsewhere: it opens after a minute"
    end
  elseif ns.MarginUI.quiet and ns.MarginUI.quiet() then why = "Quiet mode is on"
  elseif not (f and f.out) then why = "it opens when you go into a dungeon alone" end
  return ver .. " \194\183 " .. where .. " \194\183 group of " .. math.max(1, n) .. " \194\183 " .. (why and "farm view: no, " .. why or MF.view(r) and "farm view: yes" or "farm view: no, and it should be there")
end
-- The Farm / Full clear switch is there whenever you're alone inside.
function MF.switched(r) return farm() ~= nil and r ~= nil and r.inAt ~= nil and MF.solo(r) end

local V   -- the view's own frame, inside the tracker's window
local W, PAD = 236, 10
local function build(win)
  local HB = ns.MarginHub
  local f = CreateFrame("Frame", nil, win)
  f:SetPoint("TOPLEFT", 0, -26)
  f:SetPoint("TOPRIGHT", 0, -26)
  f:SetHeight(100)
  f.farm, f.full = HB.pick(f, "Farm", 20), HB.pick(f, "Full clear", 20)
  f.farm:SetPoint("TOPLEFT", PAD, -8)
  ns.MarginUI.after(f.full, f.farm)
  f.farm:SetScript("OnClick", function() local r = run() if MF.full(r) then ns.MarginUI.click() MF.setFull(r, false) MR.refresh() end end)
  f.full:SetScript("OnClick", function() local r = run() if not MF.full(r) then ns.MarginUI.click() MF.setFull(r, true) MR.refresh() end end)
  local t = HB.text
  f.word, f.note = t(f, 12, "white"), t(f, 11, "grey", "RIGHT")
  f.time, f.gold = t(f, 21, "white"), t(f, 18, "white", "RIGHT")
  f.how, f.usual = t(f, 11, "grey"), t(f, 11, "grey", "RIGHT")
  f.after = t(f, 12, "white")
  f.rules, f.rows, f.bosses, f.ways = {}, {}, {}, {}
  for i = 1, 3 do
    f.rules[i] = f:CreateTexture(nil, "ARTWORK")
    f.rules[i]:SetHeight(1)
    f.rows[i] = { t(f, 12, "grey"), t(f, 12, "white", "RIGHT") }
  end
  ns.MarginUI.onTheme(function() for _, x in ipairs(f.rules) do x:SetColorTexture(ns.MarginUI.rgb("line", 1)) end end)
  f.more = CreateFrame("Button", nil, f)
  f.more:SetHeight(16)
  f.more.text = t(f.more, 12, "goldHi")
  f.more.text:SetPoint("LEFT")
  f.more:SetScript("OnClick", function() ns.MarginUI.click() f.all = not f.all MR.refresh() end)
  f.more:SetScript("OnEnter", function() f.more.text:SetTextColor(1, 1, 1) end)
  f.more:SetScript("OnLeave", function() f.more.text:SetTextColor(ns.MarginUI.rgb("goldHi")) end)
  f.all = false
  f.reset = ns.MarginAuction.goldButton(f, "Reset the dungeon", MF.reset)
  f.reset:HookScript("OnEnter", function()
    GameTooltip:SetOwner(f.reset, "ANCHOR_RIGHT")
    GameTooltip:SetText("Reset the dungeon")
    GameTooltip:AddLine("The game's own reset, in one click: every dungeon you've been in alone and aren't saved to starts fresh.", 1, 1, 1, true)
    GameTooltip:Show()
  end)
  f.reset:HookScript("OnLeave", function() GameTooltip:Hide() end)
  for i = 1, 2 do
    local b = CreateFrame("Button", nil, f)
    b:SetHeight(18)
    b.l, b.v = t(b, 12, "white"), t(b, 12, "white", "RIGHT")
    b.v:SetPoint("RIGHT")
    b.l:SetPoint("LEFT")
    b.l:SetPoint("RIGHT", b.v, "LEFT", -6, 0)
    b.go = false
    b:SetScript("OnClick", function() if b.go then ns.MarginUI.click() b.go() end end)
    b:SetScript("OnEnter", function() b.l:SetTextColor(ns.MarginUI.rgb("goldHi")) end)
    b:SetScript("OnLeave", function() b.l:SetTextColor(1, 1, 1) end)
    f.ways[i] = b
  end
  -- the clock and the countdown every second; the gold per hour, and whether you've stopped, every ten
  f.acc, f.ten, f.kind = 0, 0, false
  f:SetScript("OnUpdate", function(_, dt)
    f.acc = f.acc + dt
    if f.acc < 1 then return end
    f.ten, f.acc = f.ten + f.acc, 0
    MF.tick()
  end)
  f:Hide()
  return f
end
function MF.tick()
  if not V then return end
  local r = run()
  if V.kind == "in" then ns.MarginUI.setText(V.time, ns.MarginGold.clock(MR.secs(r)))
  elseif V.kind == "wait" then
    local s = farm()
    local _, wait = MF.copies(s and s.i)
    if not wait or wait <= 0 then MR.refresh() else ns.MarginUI.setText(V.time, ns.MarginGold.clock(wait)) end
  end
  if V.ten < 10 then return end
  V.ten = 0
  if V.kind == "out" or V.kind == "wait" then MF.stop() end
  if V.kind == "in" then MR.refresh() end
end
-- You've stopped: the session's card, until you close it. Never opened in a fight.
function MF.stop()
  local d, f = gdb(), farm()
  if not f or f.done or not f.out then return end
  local is, once = over(f)
  if not is or InCombatLockdown and InCombatLockdown() then return end
  -- (only for someone who had it up: not closed, not on Full clear, not in Quiet mode)
  if once or f.closed or not (V and V.kind) or MF.full(f) or not f.hand and ns.MarginUI.quiet and ns.MarginUI.quiet() or not howItWent(f) then d.farm = nil MR.hide() return end
  f.done = true
  if MR.shown() then MR.refresh() end
end
-- The x: inside, the tracker stays away for the rest of this session; on the card, it's over.
function MF.close()
  local d, f = gdb(), farm()
  if not f then return end
  if f.done then d.farm = nil else f.closed, f.hand = true, nil end
end
-- /margin tracker, and Small window on the Solo farms page. bySwitch: only turned back on, so the settings say when it opens.
function MF.reopen(bySwitch)
  local f = farm()
  if not f then return false end
  f.closed = nil
  if not bySwitch then f.hand = true end
  return true
end
-- Going (back) into what you're farming with a window you opened yourself.
function MF.byHand(r)
  local f = farm()
  return f and r and f.hand == true and not f.closed and not f.done and f.id == r.id and not (f.out and over(f)) or false
end

-- What to do while the next copy isn't open: your bags, and a route in the zone you're standing in.
local function meanwhile()
  local out = {}
  local ok, A = pcall(function() return ns.MarginBags and ns.MarginBags.answers and ns.MarginBags.answers() end)
  local v = ok and A and A.sell and A.sell.total or 0
  if v > 0 and ns.MarginUI.on("ah") then out[1] = { "Sell what you carry", coins(v), function() ns.MarginHub.open("bags") end } end
  local map = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
  for _, x in ipairs(map and ns.MarginUI.on("gather") and ns.MarginRoute and ns.MarginRoute.allRanked and ns.MarginRoute.allRanked() or {}) do
    local r = x.route
    local sk = r.map == map and ns.MarginLoop and ns.MarginLoop.skill and ns.MarginLoop.skill(r.prof)
    if sk and (r.skill or 0) <= sk and (x.est or 0) > 0 then
      out[#out + 1] = { ns.MarginHub.routeName(r), "~" .. ns.MarginGold.coinsRound(x.est) .. "/hr", function() ns.MarginHub.open("route", r.id) end }
      break
    end
  end
  return out
end
MF.meanwhile = meanwhile

local function put(fs, side, y, text) fs:ClearAllPoints() fs:SetPoint(side == "l" and "TOPLEFT" or "TOPRIGHT", side == "l" and PAD or -PAD, y) ns.MarginUI.setText(fs, text) fs:Show() end
local function rule(i, y) local t = V.rules[i] t:ClearAllPoints() t:SetPoint("TOPLEFT", 1, y) t:SetPoint("TOPRIGHT", -1, y) t:Show() end
local function clean()
  for _, x in ipairs({ V.word, V.note, V.time, V.gold, V.how, V.usual, V.after, V.more, V.reset, V.farm, V.full }) do x:Hide() end
  for _, x in ipairs(V.rules) do x:Hide() end
  for _, x in ipairs(V.rows) do x[1]:Hide() x[2]:Hide() end
  for _, x in ipairs(V.bosses) do x[1]:Hide() x[2]:Hide() x[3]:Hide() if x[4] then x[4]:Hide() end end
  for _, x in ipairs(V.ways) do x:Hide() end
end
-- "Today, 4 runs", gold per hour with the walk back in, fresh copies: under both views.
local function totals(y, t, r, id)
  local n = t.n + (r and 1 or 0)
  local rows = { { "Today, " .. n .. (n == 1 and " run" or " runs"), coins(t.whole) } }
  if t.all >= 180 then rows[2] = { "With the walk back in", hi("~" .. ns.MarginGold.coinsRound(MF.rate(t.whole, t.all, t.n > 0 and t.value / t.n or nil)) .. "/hr") } end
  local used = MF.copies(id)
  if used then rows[#rows + 1] = { "Fresh copies used", math.min(used, LIMIT) .. " of " .. LIMIT .. " this hour" } end
  for i, x in ipairs(rows) do
    put(V.rows[i][1], "l", y, x[1])
    put(V.rows[i][2], "r", y, x[2])
    y = y - 18
  end
  return y
end
local TICK, DRAGON = "|TInterface\\RaidFrame\\ReadyCheck-Ready:12:12:0:0|t", "|A:nameplates-icon-elite-silver:14:14|a"
local function bossRow(i, y, b)
  local x = V.bosses[i]
  if not x then x = { ns.MarginHub.text(V, 12, "white"), ns.MarginHub.text(V, 12, "white", "RIGHT"), ns.MarginHub.text(V, 12, "white") } V.bosses[i] = x end
  put(x[1], "l", y, (b.killed or b.skip) and grey(b.name) or b.name)
  x[1]:SetPoint("TOPLEFT", PAD + 16, y)
  put(x[3], "l", y, b.killed and TICK or "")
  if b.secret then   -- (a name the game hides from addons: shown, never read)
    if not x[4] then x[4] = ns.MarginHub.text(V, 12, "white") end
    x[1]:Hide()
    x[4]:ClearAllPoints()
    x[4]:SetPoint("TOPLEFT", PAD + 16, y)
    x[4]:SetTextColor(ns.MarginUI.rgb(b.killed and "grey" or "white"))
    pcall(x[4].SetText, x[4], b.secret[1])
    x[4]:Show()
  end
  put(x[2], "r", y, b.rare and ((b.here and S.gold .. "here|r " or "") .. DRAGON) or not b.secret and MR.noteFor(run(), b) or "")
  x[1]:SetPoint("RIGHT", x[2], "LEFT", -6, 0)   -- (a long name ends before what's said at its right)
  return y - 17
end
-- What the boss list says: your usual ones in your order, anything else you've killed, rares you've seen; and what's skipped.
function MF.bossRows(r, name)
  local all = MR.bosses(r)
  local by, out, taken, skip = {}, {}, {}, {}
  for _, b in ipairs(all) do by[b.name] = b end
  local usual, mine = MF.usualBosses(name)
  for _, n in ipairs(usual) do
    out[#out + 1] = { name = n, killed = by[n] and by[n].killed or false, usual = true }
    taken[n] = true
  end
  for _, b in ipairs(all) do
    if not taken[b.name] then
      if b.killed or b.rare and b.here then out[#out + 1] = { name = b.name, killed = b.killed, rare = b.rare, here = b.here, secret = b.secret }
      elseif not b.rare then skip[#skip + 1] = { name = b.name, skip = true } end
    end
  end
  return out, skip, mine
end

local function inside(win, r, compact)
  local name = MF.name(r)
  MR.title(name)
  local t = today(name, r)
  local secs, value, n = MF.usual(name)
  local y = -34
  V.farm.pick(true) V.full.pick(false) V.farm:Show() V.full:Show()
  put(V.note, "r", -12, "run " .. t.n + 1)
  put(V.time, "l", y - 4, ns.MarginGold.clock(MR.secs(r)))
  put(V.gold, "r", y - 6, coins(MR.worth(r).total))
  y = y - 31
  put(V.how, "l", y, n > 0 and "usually " .. ns.MarginGold.clock(secs) or "your first run alone here")
  put(V.usual, "r", y, n > 0 and "usually |r" .. coins(value) or "")
  y = y - 20
  local rows, skip, mine = MF.bossRows(r, name)
  if not compact and #rows + #skip > 0 then
    rule(1, y)
    y = y - 8
    for i, b in ipairs(rows) do y = bossRow(i, y, b) end
    if V.all then for i, b in ipairs(skip) do y = bossRow(#rows + i, y, b) end end
    if #skip > 0 then
      local usual = false
      for _, b in ipairs(rows) do if b.usual then usual = true end end
      ns.MarginUI.setText(V.more.text, V.all and "Show fewer" or (usual or mine) and "+ " .. #skip .. " you skip" or #skip .. " bosses here")
      V.more:ClearAllPoints()
      if #rows > 0 then y = y - 2 end
      V.more:SetPoint("TOPLEFT", PAD + 16, y + 1)
      V.more:SetWidth((V.more.text:GetStringWidth() or 60) + 6)
      V.more:Show()
      y = y - 17
    end
    y = y - 3
  end
  rule(2, y)
  return totals(y - 8, t, r, r.i)
end
local function outside(win, compact)
  local f = farm()
  local last, name = lately(f)
  MR.title(name)
  local cur = last.value == nil and last or nil   -- (not saved yet: it is once you reset it, or after ten minutes)
  local t = today(name, cur)
  local used, wait = MF.copies(f.i)
  local y = -10
  local function resetRow()
    if f.reset then put(V.after, "l", y - 2, "It's reset. Go back in.") y = y - 24 return end
    V.reset:ClearAllPoints()
    V.reset:SetPoint("TOPLEFT", PAD, y)
    local ready = MF.canReset()
    if ready then V.reset:Enable() else V.reset:Disable() end
    V.reset:SetAlpha(ready and 1 or 0.45)
    V.reset:Show()
    put(V.note, "r", y - 4, f.why or "")
    y = y - 30
  end
  if used and wait > 0 then   -- that was the last one for now
    V.kind = "wait"
    f.opens = time() + wait
    put(V.word, "l", y, "All " .. used .. " copies used this hour")
    y = y - 17
    put(V.time, "l", y, ns.MarginGold.clock(wait))
    put(V.usual, "r", y - 9, "until the next one opens")
    y = y - 32
    if not f.reset then rule(1, y) y = y - 9 resetRow() end
    rule(2, y)
    y = y - 9
    local ways = meanwhile()
    if #ways > 0 and not compact then
      put(V.how, "l", y, "Meanwhile")
      y = y - 17
      for i, w in ipairs(ways) do
        local b = V.ways[i]
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", PAD, y + 1)
        b:SetPoint("RIGHT", V, "RIGHT", -PAD, 0)
        ns.MarginUI.setText(b.l, w[1])
        ns.MarginUI.setText(b.v, w[2] .. grey(" >"))
        b.go = w[3]
        b:Show()
        y = y - 18
      end
      y = y - 3
      rule(3, y)
      y = y - 9
    end
    return totals(y, t, cur)
  end
  local value = cur and MR.worth(cur).total or last.value
  local secs = MR.secs(last)
  local usually, _, n = MF.usual(name, last)
  local top = t.n + (cur and 1 or 0) > 1
  for _, o in ipairs(t.day and t.day.runs or {}) do if o ~= last and (o.value or 0) >= value then top = false end end
  put(V.word, "l", y, "Run " .. math.max(1, t.n + (cur and 1 or 0)) .. " done")
  put(V.note, "r", y, "")
  put(V.usual, "r", y, top and hi("your best today") or "")
  y = y - 17
  put(V.time, "l", y, ns.MarginGold.clock(secs))
  put(V.gold, "r", y - 2, coins(value))
  y = y - 27
  local off = n > 0 and math.floor(secs - usually + 0.5) or 0
  put(V.how, "l", y, n == 0 and "your first run alone here" or off == 0 and "as fast as usual" or ns.MarginGold.clock(math.abs(off)) .. (off < 0 and " faster than usual" or " slower than usual"))
  y = y - 20
  rule(1, y)
  y = y - 9
  resetRow()
  rule(2, y)
  return totals(y - 8, t, cur, f.i)
end
-- The day's card, like a cleared dungeon's: "5 runs", what they made, the best drop.
local function done(f)
  local name, day = howItWent(f)
  if not name then return false end
  MR.title(name)
  local top
  for _, r in ipairs(day.runs) do
    for _, it in ipairs(MR.worth(r).items) do if not top or it.value / it.qty > top.value / top.qty then top = it end end
  end
  MR.paintCard({ name = name, word = "farm done", time = day.n .. " runs", gold = day.value, rate = MF.rate(day.value, day.secs, day.value / day.n),
    how = "in " .. MF.long(day.secs) .. (day.best and ", best " .. ns.MarginGold.clock(day.best) or ""), drop = top and top.value > 0 and { id = top.id, qty = 1, value = top.value / top.qty } or nil, alone = true, mine = true })
  return true
end
-- Draws it into the tracker's window and says so; false: the tracker draws itself.
function MF.draw(win, r)
  if not (ns.MarginHub and ns.MarginHub.pick) then return false end
  local kind = MF.view(r)
  if not kind and not r then   -- no run and nothing to say about the last one: an empty window isn't left standing
    if V then V.kind = false V:Hide() end
    MR.hide()
    return true
  end
  if not kind and not V then if not MF.switched(r) then return false end end
  V = V or build(win)
  MF.frame = V
  clean()
  V.kind = kind or false
  if not kind then
    V:SetShown(MF.switched(r) and not r.clear)   -- (Full clear: only the switch, above the tracker as it is)
    if V:IsShown() then
      V.farm.pick(false) V.full.pick(true) V.farm:Show() V.full:Show()
    end
    return false
  end
  local d = gdb()
  if kind == "in" then   -- (a full clear still counts as one while you farm)
    local bosses, total = MR.bosses(r)
    local dead = 0
    for _, b in ipairs(bosses) do if b.killed and not b.extra then dead = dead + 1 end end
    MR.checkClear(r, dead, total)
  end
  MR.blank()
  if kind == "done" then
    V:Hide()
    if not done(farm()) then d.farm = nil MR.hide() return true end
    win:SetHeight(26 + MR.CARD_H + 10)
    return true
  end
  V:Show()
  local y = kind == "in" and inside(win, r, d.runCompact) or outside(win, d.runCompact)
  V:SetHeight(-y)
  win:SetHeight(26 - y + 14)   -- (room for the resize corner)
  return true
end
-- How far down the tracker starts when the switch is above it.
function MF.room(r) return V and V:IsShown() and not V.kind and MF.switched(r) and 28 or 0 end

local ev = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_UNGHOST", "PLAYER_ALIVE", "GROUP_ROSTER_UPDATE", "PLAYER_REGEN_ENABLED", "PLAYER_LOGOUT" }) do pcall(ev.RegisterEvent, ev, e) end
ev:SetScript("OnEvent", function(_, event)
  if event == "PLAYER_LOGOUT" then   -- (time logged out is time outside)
    if cur then left() end
    local f = farm()
    if f then f.out = f.out or time() end
    return
  end
  if ns.MarginUI.on and not ns.MarginUI.on("dungeons") or not farm() then return end
  local r = run()
  if event == "GROUP_ROSTER_UPDATE" then
    if r and r.inAt then if not MF.solo(r) then gdb().farm = nil if MR.shown() then MR.refresh() end end
    elseif group() > math.max(1, farm().with or 1) and not farm().done then gdb().farm = nil MR.hide() end   -- (off to something else)
  elseif event == "PLAYER_REGEN_ENABLED" then if not (r and r.inAt) then pcall(MF.stop) end
  elseif not inAny() then pcall(MF.outside) end
end)
