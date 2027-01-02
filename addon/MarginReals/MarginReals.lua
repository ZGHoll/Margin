-- Margin Tools: Real Quick (Zach, 01/01/2027: "track the Undermine Reals earned by the player, show what bosses are left for the day").
-- An addon of its own that needs Margin Tools (2.1 or newer). This file counts: what you have, what you earned each day, and which bosses
-- you've had today. Plan.lua works out the shortest runs to your item, Window.lua draws them, Data.lua says who gives what.
--  * The game has no list of what you've had already. So: a boss dies (the game says which, by number), and when Reals come in right
--    after, they're that boss's. Reals nobody can be found for still count for the dungeon you're in ("loose"). A click sets any of it right.
--  * Everything stays on this PC, in this addon's own saved file (MarginRealsDB). Nothing is uploaded.

local R = select(2, ...)

local function say(t) DEFAULT_CHAT_FRAME:AddMessage("|cffd6b26aMargin Tools|r: " .. t) end
R.say = say
local M = MarginTools
if type(M) ~= "table" or not M.MarginUI or not M.MarginHub then
  R.off = true   -- (the other files stop here too)
  local f = CreateFrame("Frame")
  f:RegisterEvent("PLAYER_LOGIN")
  f:SetScript("OnEvent", function() say("Real Quick needs Margin Tools 2.1 or newer. Update Margin Tools and it's there.") end)
  return
end
R.M = M

local KEEP = 60        -- days of earnings kept for each character
local db               -- MarginRealsDB, once it's loaded
local BOSS, BY_NAME, DUNGEON = {}, {}, {}   -- the game's number for a fight -> its boss; a name -> its boss; a key -> its dungeon
for _, d in ipairs(R.DUNGEONS) do
  DUNGEON[d.key] = d
  for i, b in ipairs(d.bosses) do
    local boss = { id = b[1][1], name = b[2], n = b[3] or 1, d = d, short = b.short }
    d.bosses[i] = boss
    for _, id in ipairs(b[1]) do BOSS[id] = boss end
    BY_NAME[b[2]] = boss
    for _, other in ipairs(b.also or {}) do BY_NAME[other] = boss end
  end
end
R.BOSS, R.DUNGEON = BOSS, DUNGEON

-- ---------------------------------------------------------------- saved things
local function DB()
  if db then return db end
  MarginRealsDB = type(MarginRealsDB) == "table" and MarginRealsDB or {}
  db = MarginRealsDB
  for _, k in ipairs({ "chars", "cost", "worth", "more", "maybe", "crates", "clock" }) do if type(db[k]) ~= "table" then db[k] = {} end end
  return db
end
R.db = DB
local function serverTime() return GetServerTime and GetServerTime() or time() end
-- Today, as a number that goes up by one at the daily reset (the same number all day, also when the clocks change), and the seconds left of
-- it. Another reset than the one we knew of is believed once the game has said it for a minute: a wrong time mustn't clear a day's bosses.
function R.today()
  local clocks, region, now = DB().clock, GetCurrentRegion and GetCurrentRegion() or 1, serverTime()
  local k = type(clocks[region]) == "table" and clocks[region] or {}
  clocks[region] = k
  local left = C_DateAndTime and C_DateAndTime.GetSecondsUntilDailyReset and C_DateAndTime.GetSecondsUntilDailyReset()
  if not left and GetQuestResetTime then left = GetQuestResetTime() end
  local known = k.reset and k.reset - now or 0   -- what's left going by what it said before
  if type(left) ~= "number" or left <= 0 or left > 86400 then
    if known > 0 and known <= 86400 then return k.day, known end
    left = (15 * 3600 - now % 86400 - 1) % 86400 + 1   -- (the American reset, if the game doesn't say)
  end
  local reset, o = now + left, k.other
  if k.day and known > 120 and known <= 86400 and math.abs(reset - k.reset) > 300 then
    if not (o and math.abs(o.reset - reset) < 120) then k.other = { reset = reset, at = now } return k.day, known end
    if now - o.at < 60 then return k.day, known end
  end
  k.day, k.reset, k.other = math.floor((reset + 600) / 86400), reset, nil
  return k.day, left
end
local function char(who)
  local c = DB().chars[who]
  if type(c) ~= "table" then
    c = { have = 0, total = 0, spent = 0, days = {}, got = {}, loose = {}, skip = {}, since = time(), first = (R.today()) }   -- first: its first day
    db.chars[who] = c
  end
  return c
end
-- The character you're on, with yesterday's bosses cleared away. nil before the game knows your name.
function R.me()
  local who = M.MarginUI.who()
  if not who then return nil end
  local c, today = char(who), (R.today())
  if c.day ~= today then
    if today > (c.day or 0) then c.got, c.loose, c.hand = {}, {}, nil end
    c.day = today
    for d in pairs(c.days) do if d < today - KEEP then c.days[d] = nil end end
  end
  return c, today, who
end

-- ---------------------------------------------------------------- how many
function R.amount()
  local i = C_CurrencyInfo and C_CurrencyInfo.GetCurrencyInfo and C_CurrencyInfo.GetCurrencyInfo(R.CURRENCY)
  if type(i) ~= "table" then return nil, R.MOST end
  local most = tonumber(i.maxQuantity) or 0
  return tonumber(i.quantity) or 0, most > 0 and most or R.MOST
end
function R.worth(b) return DB().worth[b.id] or b.n end
-- A dungeon's bosses: the known ones, then any it turned out to have too.
function R.bosses(d)
  local more = DB().more[d.key]
  if type(more) ~= "table" or not next(more) then return d.bosses end
  local out = {}
  for _, b in ipairs(d.bosses) do out[#out + 1] = b end
  for id, x in pairs(more) do
    if not BOSS[id] then BOSS[id] = { id = id, name = x[1], n = x[2], d = d } BY_NAME[x[1]] = BY_NAME[x[1]] or BOSS[id] end
    if BOSS[id].d == d then out[#out + 1] = BOSS[id] end
  end
  return out
end
function R.total(d)
  local n = 0
  for _, b in ipairs(R.bosses(d)) do n = n + R.worth(b) end
  return n
end
function R.has(c, b) return c.got[b.id] ~= nil end
-- Reals a dungeon still has for this character today.
function R.left(c, d, today)
  local n = R.total(d)
  if c.day ~= (today or (R.today())) then return n end
  for _, b in ipairs(R.bosses(d)) do if c.got[b.id] then n = n - R.worth(b) end end
  return math.max(0, n - (c.loose[d.key] or 0))
end
function R.leftAll(c, today, every)   -- every: also in the dungeons left out of the road
  local n = 0
  for _, d in ipairs(R.DUNGEONS) do if (every or not c.skip[d.key]) and (c.level or 60) >= d.low then n = n + R.left(c, d, today) end end
  return n
end
-- Your click on a boss: had it today, or not after all.
function R.toggle(b)
  local c = R.me()
  if not c then return end
  c.hand = c.hand or {}
  c.hand[b.id] = not c.got[b.id] or nil
  if c.got[b.id] then c.got[b.id] = nil
  else
    c.got[b.id] = R.worth(b)
    local loose = (c.loose[b.d.key] or 0) - R.worth(b)   -- (Reals nobody could be found for: now somebody is)
    c.loose[b.d.key] = loose > 0 and loose or nil
  end
  R.changed()
end

-- ---------------------------------------------------------------- whose Reals were those?
-- c.kills: bosses that died and haven't given anything yet, { id, name, map, at }. Kept with the character, so dying, walking back in or a
-- /reload before you've looted loses nothing; gone after an hour, or once you're in another dungeon.
local HOUR = 3600
local function ours(k) local b = BOSS[k.id] return b and b.d.map == k.map and b or nil end
local function here()
  if not (IsInInstance and select(1, IsInInstance())) then return nil end
  return (select(8, GetInstanceInfo()))
end
local function waiting(c)
  if type(c.kills) ~= "table" then c.kills = {} end
  local map, now = here(), serverTime()
  for i = #c.kills, 1, -1 do
    local k = c.kills[i]
    if type(k) ~= "table" or now - (k.at or 0) > HOUR or map and k.map ~= map then table.remove(c.kills, i) end
  end
  return c.kills
end
-- The dungeon you're in. One place can be several (Stratholme): what you killed last says which, else the dungeon tracker.
function R.where()
  local map = here()
  if not map then return nil end
  local first, n
  for _, d in ipairs(R.DUNGEONS) do if d.map == map then first, n = first or d, (n or 0) + 1 end end
  if not first or n == 1 then return first end
  local c = R.me()
  local last = c and DUNGEON[c.last or ""]
  if last and last.map == map and serverTime() - (c.lastAt or 0) < 3 * HOUR then return last end
  local g = M.MarginGold.db()
  local r = g and g.run
  local d = r and r.id == map and DUNGEON[r.w or M.MarginRun.bossWing(r) or ""]
  return d or nil, first
end
function R.killed(id, name)
  id = tonumber(id)
  local map, c = here(), R.me()
  if not (id and map and c) then return end
  if R.said and R.said.id == id and GetTime() - R.said.at < 10 then return end   -- (the game says it twice)
  R.said = { id = id, at = GetTime() }
  for _, d in ipairs(R.DUNGEONS) do if d.map == map then R.bosses(d) end end   -- (the ones it learned are known from here on)
  local b = BOSS[id]
  if b and b.d.map ~= map then b = nil end
  if b then c.last, c.lastAt = b.d.key, serverTime() end
  local kills = waiting(c)
  for i = #kills, 1, -1 do if b and ours(kills[i]) == b or kills[i].id == id then table.remove(kills, i) end end   -- (an earlier visit's)
  if type(name) ~= "string" or issecretvalue and issecretvalue(name) then name = nil end
  if b and name and not BY_NAME[name] then BY_NAME[name] = b b.said = name end   -- (its name in your language)
  -- its Reals can come in a moment before the game says it's dead
  local early = R.early
  if b and early and early.d.map == map and GetTime() - early.at < 10 and early.n == R.worth(b) and not c.got[b.id] then
    R.early = nil
    local loose = (c.loose[early.d.key] or 0) - early.n
    c.loose[early.d.key] = loose > 0 and loose or nil
    c.got[b.id] = early.n
    R.changed()
    return
  end
  kills[#kills + 1] = { id = id, name = name, map = map, at = serverTime() }
  R.changed()
end
-- A boss that gave another number than we thought, or one we didn't know: believed the second time, then remembered on this PC.
local function twice(id, n)
  local m = DB().maybe[id]
  if m ~= n then db.maybe[id] = n return false end
  db.maybe[id] = nil
  return true
end
function R.learn(k, n, d)
  local b = ours(k)
  if b then
    if n == R.worth(b) then db.maybe[b.id] = nil
    elseif twice(b.id, n) then db.worth[b.id] = n ~= b.n and n or nil end
    return b
  end
  if not (d and k.name and twice(k.id, n)) then return nil end
  db.more[d.key] = db.more[d.key] or {}
  db.more[d.key][k.id] = { k.name, n }
  R.bosses(d)
  return BOSS[k.id]
end
local function place(c, n, full)   -- full: you can't hold more, so it may have given more than you got (nothing to learn from that)
  if not here() then return end   -- a quest, or a satchel opened in town
  local kills = waiting(c)
  -- dead, and nothing from them yet: the newest first
  local wait, known = {}, 0
  for i = #kills, 1, -1 do
    local k = kills[i]
    local b = ours(k)
    if not (b and c.got[b.id] or k.no) then wait[#wait + 1] = k if b then known = known + 1 end end
  end
  local function take(k, got)
    local b = ours(k)
    if not full then b = R.learn(k, got, b and b.d or (R.where())) end
    if not b then k.no = true return false end   -- (one kill says it once)
    for i = #kills, 1, -1 do if kills[i] == k then table.remove(kills, i) end end
    c.got[b.id] = got
    return true
  end
  -- the newest that gives exactly this many; else the newest ones that do together (two corpses looted at once)
  for _, k in ipairs(wait) do local b = ours(k) if b and R.worth(b) == n then take(k, n) return end end
  local some, sum = {}, 0
  for _, k in ipairs(wait) do
    local b = ours(k)
    if b and sum + R.worth(b) <= n then some[#some + 1] = k sum = sum + R.worth(b) end
  end
  if sum == n or known > 1 then
    for _, k in ipairs(some) do take(k, R.worth(ours(k))) end
    n = n - sum
    if n == 0 then return end
  elseif wait[1] and (full and known == 1 or serverTime() - wait[1].at < 120) then   -- just one it can be: then that's what it gives now
    local one = wait[1]
    if known == 1 then for _, k in ipairs(wait) do if ours(k) then one = k end end end
    if take(one, n) then return end
  end
  -- you'd checked it off by hand before it died: that was it
  for i = #kills, 1, -1 do
    local b = ours(kills[i])
    if b and c.got[b.id] and c.hand and c.hand[b.id] and R.worth(b) == n then c.hand[b.id] = nil table.remove(kills, i) return end
  end
  local d, maybe = R.where()
  d = d or maybe
  if d then
    c.loose[d.key] = (c.loose[d.key] or 0) + n
    R.early = { d = d, n = n, at = GetTime() }
  end
end

-- ---------------------------------------------------------------- Reals come and go
local quiet = true   -- until you're in the world: what the game says then is what you had, not something you earned
function R.count()
  local c, today = R.me()
  local now, most = R.amount()
  if not (c and now) then return end
  local was = c.have or 0
  c.most, c.cls, c.level = most, UnitClass and select(2, UnitClass("player")) or c.cls, UnitLevel and UnitLevel("player") or c.level
  if now == was then return end
  c.have = now
  if quiet then R.changed() return end
  if now - was >= 50 then   -- no boss or quest gives this many: something you gave back to him
    c.spent = math.max(0, (c.spent or 0) - (now - was))
  elseif now > was then
    c.total, c.days[today] = (c.total or 0) + now - was, (c.days[today] or 0) + now - was
    place(c, now - was, now >= most)
  else
    c.spent = (c.spent or 0) + was - now
    R.paid = { n = was - now, at = GetTime() }
    R.boughtIt()   -- (your bags can have said so before your purse did)
  end
  R.changed()
end

-- ---------------------------------------------------------------- what you're saving for
function R.item(id) for _, x in ipairs(R.ITEMS) do if x[1] == id then return x end end end
function R.cost(id) return DB().cost[id] or id == R.CRATE.id and R.CRATE.cost or (R.item(id) or {})[2] end
function R.itemName(id)
  local n = C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(id)
  if not n and C_Item and C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(id) end
  return n or (R.item(id) or {})[5] or ("Item " .. id)
end
local function owned(id) return (C_Item and C_Item.GetItemCount and C_Item.GetItemCount(id, true)) or 0 end
-- The items this character can use.
function R.items(cls)
  local out = {}
  for _, x in ipairs(R.ITEMS) do if not x[6] or (" " .. x[6] .. " "):find(" " .. tostring(cls) .. " ", 1, true) then out[#out + 1] = x end end
  return out
end
function R.save(id)   -- an item, "most" (as many as you can hold) or nil
  local c = R.me()
  if not c then return end
  c.goal, c.owned, c.bought = id, type(id) == "number" and owned(id) or nil, nil
  c.by = nil   -- (when you want it: picked again for this one)
  R.changed()
end
function R.goal(c)   -- what it costs, its name; nil without one
  if c.goal == "most" then return c.most or R.MOST, "As many as you can hold" end
  if type(c.goal) == "number" and R.cost(c.goal) then return R.cost(c.goal), R.itemName(c.goal) end
end
-- Bought it? Reals went, and there's one more of it than when you picked it.
function R.boughtIt()
  local c = R.me()
  if not (c and type(c.goal) == "number" and R.paid and GetTime() - R.paid.at < 20) then return end
  if R.paid.n >= (R.cost(c.goal) or 0) and owned(c.goal) > (c.owned or 0) then
    c.bought, c.goal, c.owned, R.paid = c.goal, nil, nil, nil
    R.changed()
  end
end
-- At his window: what things really cost today, so a patch can't make the plan wrong.
function R.readShop()
  local num = GetMerchantNumItems and GetMerchantNumItems() or 0
  for i = 1, num do
    local link = GetMerchantItemLink and GetMerchantItemLink(i)
    local id = link and tonumber(link:match("item:(%d+)"))
    if id and (R.item(id) or id == R.CRATE.id) and (GetMerchantItemCostInfo(i) or 0) == 1 then
      local _, n, costs = GetMerchantItemCostItem(i, 1)
      if type(costs) == "string" and costs:find("currency:" .. R.CURRENCY, 1, true) and tonumber(n) and n > 0 then
        local usual = id == R.CRATE.id and R.CRATE.cost or R.item(id)[2]
        DB().cost[id] = n ~= usual and n or nil
      end
    end
  end
  R.changed()
end

-- ---------------------------------------------------------------- what a crate is worth: the ones you opened yourself
local crate = { n = nil, loot = nil, at = 0 }
local function crateLoot()
  if not (GetNumLootItems and GetLootSourceInfo and crate.n and crate.n > 0) then return end
  local got, any = {}, false
  for slot = 1, GetNumLootItems() or 0 do
    local from = GetLootSourceInfo(slot)
    if type(from) == "string" and not (issecretvalue and issecretvalue(from)) and from:find("^Item%-") then
      local link = GetLootSlotLink and GetLootSlotLink(slot)
      local id, n = link and tonumber(link:match("item:(%d+)")), select(3, GetLootSlotInfo(slot))
      if id then got[id], any = (got[id] or 0) + (tonumber(n) or 1), true end
    end
  end
  if any then crate.loot, crate.at = got, GetTime() end
end
function R.crates()   -- called when your bags settled: one crate fewer right after one was looted
  local n = owned(R.CRATE.id)
  local was = crate.n
  crate.n = n
  if was and n < was and crate.loot and GetTime() - crate.at < 8 then
    local c = DB().crates
    c.n = (c.n or 0) + was - n
    c.items = type(c.items) == "table" and c.items or {}
    for id, q in pairs(crate.loot) do c.items[id] = (c.items[id] or 0) + q end
    R.changed()
  end
  if was ~= n then crate.loot = nil end
end
R.ENOUGH = 3   -- crates opened before their worth is shown
function R.crateWorth()   -- copper for one, how many that's from
  local c = DB().crates
  local n, v = c.n or 0, 0
  if n < R.ENOUGH then return nil, n end
  for id, q in pairs(c.items or {}) do v = v + (M.MarginGold.valueOf(id) or 0) * q end
  return v / n, n
end

-- ---------------------------------------------------------------- beside the bosses in Margin's dungeon tracker
local COIN = "|TInterface\\AddOns\\MarginReals\\Media\\Coin:12:12:0:0|t"
R.COIN = COIN
local read = {}
local function journal(map)   -- the game's own names for a dungeon's fights, in its language: once for each
  local find = C_EncounterJournal and C_EncounterJournal.GetInstanceForGameMap   -- (1.60.1 came without a journal: this is for when there's one)
  if not map or read[map] or not (find and EJ_GetEncounterInfoByIndex) then return end
  read[map] = true
  local ok, inst = pcall(find, map)
  for i = 1, ok and inst and inst > 0 and 30 or 0 do
    local fine, name, _, _, _, _, _, id = pcall(EJ_GetEncounterInfoByIndex, i, inst)
    if not (fine and name) then break end
    if BOSS[id or 0] then BY_NAME[name] = BOSS[id] end
  end
end
function R.byName(name, map)
  journal(map)
  local b = type(name) == "string" and not (issecretvalue and issecretvalue(name)) and BY_NAME[name]
  return b and (not map or b.d.map == map) and b or nil
end
function R.note(r, row)   -- what the tracker writes at a boss's right: a coin is a Real still to get; nil: nothing
  if DB().tracker == false or row.rare then return nil end
  local b = R.byName(row.name, r and r.id)
  local c = b and R.me()
  if not c then return nil end
  if c.got[b.id] then return nil end   -- (had today: the band under the clock counts them)
  for _, k in ipairs(row.killed and waiting(c) or {}) do
    if ours(k) == b then return M.MarginUI.S.goldHi .. "none yet|r " .. string.rep(COIN, R.worth(b)) end
  end
  return string.rep(COIN, R.worth(b))
end
if M.MarginRun and M.MarginRun.notes then M.MarginRun.notes[#M.MarginRun.notes + 1] = function(r, row) return R.note(r, row) end end
-- The band under the tracker's clock: how many of this dungeon's Reals you've had today, green once it's all of them (Zach, 01/01/2027: "I'm
-- all done with Reals for the day too, and there's no indication for it"). The grey coins that stood there said nothing.
local DONE = "|TInterface\\RaidFrame\\ReadyCheck-Ready:13:13:0:0|t |cff6bd978"
function R.band(r)
  if DB().tracker == false then return nil end
  local d = r and R.DUNGEON[M.MarginRun.name(r) or ""]
  local c, today = R.me()
  if not (d and c) or (c.level or 60) < d.low then return nil end
  local all, left = R.total(d), R.left(c, d)
  if left > 0 then return COIN .. " Reals today", (all - left) .. " of " .. all, false end
  if R.leftAll(c, today, true) <= 0 then return DONE .. "Done with Reals for today|r", "", true end
  return DONE .. "Done with Reals here today|r", "|cff6bd978" .. all .. " of " .. all .. "|r", true
end
if M.MarginRun and M.MarginRun.bands then M.MarginRun.bands[#M.MarginRun.bands + 1] = function(r) return R.band(r) end end
-- On the card a finished dungeon leaves (Zach, 01/01/2027: "be sure to show that all Reals have been gotten somehow"): a green check once
-- you have every one of them, else how many, and whose are still there, because the list of bosses is gone by then.
local CHECK = "|TInterface\\RaidFrame\\ReadyCheck-Ready:15:15:0:0|t"
function R.cardNote(r)
  if DB().tracker == false then return nil end
  local d = r and R.DUNGEON[M.MarginRun.name(r) or ""]
  local c = d and R.me()
  if not c then return nil end
  local all, left = R.total(d), R.left(c, d)
  if left <= 0 then return CHECK .. " |cff6bd978All " .. all .. " Reals|r" end
  local loot, rest = {}, {}
  for _, b in ipairs(R.bosses(d)) do
    if not c.got[b.id] then
      local dead = false
      for _, k in ipairs(waiting(c)) do if ours(k) == b then dead = true end end
      local t = dead and loot or rest
      t[#t + 1] = b.short or b.name
    end
  end
  local list = #loot > 0 and loot or rest
  local under = list[1] and (#loot > 0 and "Not looted yet: " or "Still there: ") .. list[1] .. (list[2] and (#list == 2 and " and " .. list[2] or ", " .. list[2] .. " and " .. #list - 2 .. " more") or "") or nil
  return COIN .. " " .. M.MarginUI.S.goldHi .. (all - left) .. " of " .. all .. " Reals|r", under
end
if M.MarginRun and M.MarginRun.cardNotes then M.MarginRun.cardNotes[#M.MarginRun.cardNotes + 1] = function(r) return R.cardNote(r) end end

-- Something changed: the windows that are open, and the tracker.
function R.changed()
  if R.draw then R.draw() end
  if M.MarginRun and M.MarginRun.shown and M.MarginRun.shown() then pcall(M.MarginRun.refresh) end
end

-- ---------------------------------------------------------------- events
local ev = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "CURRENCY_DISPLAY_UPDATE", "ENCOUNTER_END", "BOSS_KILL", "BAG_UPDATE_DELAYED", "LOOT_READY", "MERCHANT_SHOW", "PLAYER_LEVEL_UP",
  "GET_ITEM_INFO_RECEIVED" }) do pcall(ev.RegisterEvent, ev, e) end
local names = false
ev:SetScript("OnEvent", function(_, event, a, b, _, _, won)
  if event == "CURRENCY_DISPLAY_UPDATE" then if a == nil or a == R.CURRENCY then R.count() end
  elseif event == "ENCOUNTER_END" then if won == 1 or won == true then R.killed(a, b) end
  elseif event == "BOSS_KILL" then R.killed(a, b)
  elseif event == "BAG_UPDATE_DELAYED" then R.crates() R.boughtIt()
  elseif event == "PLAYER_LEVEL_UP" then
    local c = R.me()
    if c and tonumber(a) then c.level = tonumber(a) R.changed() end
  elseif event == "LOOT_READY" then crateLoot()
  elseif event == "MERCHANT_SHOW" then
    local id = UnitGUID and UnitGUID("npc")
    if type(id) == "string" and not (issecretvalue and issecretvalue(id)) and id:find("%-" .. R.SELLER.npc .. "%-") then R.readShop() end
  elseif event == "GET_ITEM_INFO_RECEIVED" then   -- a name came in: once for all of them
    if (R.item(a) or a == R.CRATE.id) and not names then
      names = true
      C_Timer.After(0.3, function() names = false if R.draw then R.draw() end end)
    end
  elseif event == "PLAYER_ENTERING_WORLD" then
    R.early, R.said = nil, nil
    quiet = true
    R.count()
    quiet = false
    R.crates()
    local c = R.me()
    if c then waiting(c) end   -- (what died in another dungeon is over)
    if R.start then R.start() end
  end
end)
-- (tests)
R.kills = function() local c = R.me() return c and waiting(c) or {} end
R.frame = ev
