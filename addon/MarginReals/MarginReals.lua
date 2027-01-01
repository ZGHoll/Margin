-- Margin Tools: Undermine Reals (Zach, 01/01/2027: "track the Undermine Reals earned by the player, show what bosses are left for the day").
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
  f:SetScript("OnEvent", function() say("Undermine Reals needs Margin Tools 2.1 or newer. Update Margin Tools and it's there.") end)
  return
end
R.M = M

local KEEP = 60        -- days of earnings kept for each character
local db               -- MarginRealsDB, once it's loaded
local BOSS, BY_NAME, DUNGEON = {}, {}, {}   -- the game's number for a fight -> its boss; a name -> its boss; a key -> its dungeon
for _, d in ipairs(R.DUNGEONS) do
  DUNGEON[d.key] = d
  for i, b in ipairs(d.bosses) do
    local boss = { id = b[1][1], name = b[2], n = b[3] or 1, d = d }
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
  for _, k in ipairs({ "chars", "cost", "worth", "more", "maybe", "crates" }) do if type(db[k]) ~= "table" then db[k] = {} end end
  return db
end
R.db = DB
local function serverTime() return GetServerTime and GetServerTime() or time() end
-- Today, as a number that goes up by one at the daily reset (the same number all day, also when the clocks change).
function R.today()
  local left = C_DateAndTime and C_DateAndTime.GetSecondsUntilDailyReset and C_DateAndTime.GetSecondsUntilDailyReset()
  if not left and GetQuestResetTime then left = GetQuestResetTime() end
  local now = serverTime()
  if not left or left < 0 then left = (15 * 3600 - now % 86400) % 86400 end   -- (the American reset, if the game doesn't say)
  return math.floor((now + left + 600) / 86400), left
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
    c.day, c.got, c.loose = today, {}, {}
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
function R.leftAll(c, today)
  local n = 0
  for _, d in ipairs(R.DUNGEONS) do if not c.skip[d.key] then n = n + R.left(c, d, today) end end
  return n
end
-- Your click on a boss: had it today, or not after all.
function R.toggle(b)
  local c = R.me()
  if not c then return end
  if c.got[b.id] then c.got[b.id] = nil
  else
    c.got[b.id] = R.worth(b)
    local loose = (c.loose[b.d.key] or 0) - R.worth(b)   -- (Reals nobody could be found for: now somebody is)
    c.loose[b.d.key] = loose > 0 and loose or nil
  end
  R.changed()
end

-- ---------------------------------------------------------------- whose Reals were those?
local kills = {}   -- this visit's bosses that haven't given anything yet: { id, name, map, at, boss = one of ours or nil }
local function here()
  if not (IsInInstance and select(1, IsInInstance())) then return nil end
  return (select(8, GetInstanceInfo()))
end
-- The dungeon you're in. One place can be several (Stratholme): what you killed last says which, else the dungeon tracker.
function R.where()
  local map = here()
  if not map then return nil end
  local first, n
  for _, d in ipairs(R.DUNGEONS) do if d.map == map then first, n = first or d, (n or 0) + 1 end end
  if not first or n == 1 then return first end
  if R.last and R.last.map == map then return R.last end
  local g = M.MarginGold.db()
  local r = g and g.run
  local d = r and r.id == map and DUNGEON[r.w or M.MarginRun.bossWing(r) or ""]
  return d or nil, first
end
function R.killed(id, name)
  id = tonumber(id)
  local map = here()
  if not (id and map) then return end
  for _, d in ipairs(R.DUNGEONS) do if d.map == map then R.bosses(d) end end   -- (the ones it learned are known from here on)
  local b = BOSS[id]
  if b and b.d.map ~= map then b = nil end
  if b then R.last = b.d end
  for _, k in ipairs(kills) do if (b and k.boss == b or k.id == id) then return end end   -- (the game can say it twice)
  if type(name) ~= "string" or issecretvalue and issecretvalue(name) then name = nil end
  if b and name and not BY_NAME[name] then BY_NAME[name] = b b.said = name end   -- (its name in your language)
  -- its Reals can come in a moment before the game says it's dead
  local c, early = R.me(), R.early
  if c and b and early and early.d.map == map and GetTime() - early.at < 10 and early.n == R.worth(b) and not c.got[b.id] then
    R.early = nil
    local loose = (c.loose[early.d.key] or 0) - early.n
    c.loose[early.d.key] = loose > 0 and loose or nil
    c.got[b.id] = early.n
    R.changed()
    return
  end
  kills[#kills + 1] = { id = id, name = name, map = map, at = GetTime(), boss = b }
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
  if k.boss then
    if n == R.worth(k.boss) then db.maybe[k.boss.id] = nil
    elseif twice(k.boss.id, n) then db.worth[k.boss.id] = n ~= k.boss.n and n or nil end
    return k.boss
  end
  if not (d and k.name and twice(k.id, n)) then return nil end
  db.more[d.key] = db.more[d.key] or {}
  db.more[d.key][k.id] = { k.name, n }
  R.bosses(d)
  return BOSS[k.id]
end
local function place(c, n)
  local map = here()
  if not map then return end   -- a quest, or a satchel opened in town
  -- dead, and nothing from them yet: the newest first
  local wait, known = {}, 0
  for i = #kills, 1, -1 do
    local k = kills[i]
    if not (k.boss and c.got[k.boss.id]) then wait[#wait + 1] = k if k.boss then known = known + 1 end end
  end
  local function take(k, got)
    local b = R.learn(k, got, k.boss and k.boss.d or (R.where()))
    if not b then return false end
    for i = #kills, 1, -1 do if kills[i] == k then table.remove(kills, i) end end
    c.got[b.id] = got
    return true
  end
  -- the newest that gives exactly this many; else the newest ones that do together (two corpses looted at once)
  for _, k in ipairs(wait) do if k.boss and R.worth(k.boss) == n then take(k, n) return end end
  local some, sum = {}, 0
  for _, k in ipairs(wait) do if k.boss and sum + R.worth(k.boss) <= n then some[#some + 1] = k sum = sum + R.worth(k.boss) end end
  if sum == n or known > 1 then
    for _, k in ipairs(some) do take(k, R.worth(k.boss)) end
    n = n - sum
    if n == 0 then return end
  elseif wait[1] and GetTime() - wait[1].at < 120 then   -- just one it can be: then that's what it gives now
    local one = wait[1]
    if known == 1 then for _, k in ipairs(wait) do if k.boss then one = k end end end
    if take(one, n) then return end
  end
  -- you'd checked it off by hand before it died: that was it
  for i = #kills, 1, -1 do
    local k = kills[i]
    if k.boss and c.got[k.boss.id] and R.worth(k.boss) == n and GetTime() - k.at < 120 then table.remove(kills, i) return end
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
  c.most, c.cls = most, UnitClass and select(2, UnitClass("player")) or c.cls
  if now == was then return end
  c.have = now
  if quiet then R.changed() return end
  if now > was then
    c.total, c.days[today] = (c.total or 0) + now - was, (c.days[today] or 0) + now - was
    place(c, now - was)
  else
    c.spent = (c.spent or 0) + was - now
    R.paid = { n = was - now, at = GetTime() }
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
local GONE = "|TInterface\\AddOns\\MarginReals\\Media\\CoinGone:12:12:0:0|t"
R.COIN, R.GONE = COIN, GONE
local read = {}
local function journal(map)   -- the game's own names for a dungeon's fights, in its language: once for each
  if not map or read[map] or not (EJ_GetInstanceForMap and EJ_GetEncounterInfoByIndex) then return end
  read[map] = true
  local ok, inst = pcall(EJ_GetInstanceForMap, map)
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
function R.note(r, row)   -- what the tracker writes at a boss's right; nil: nothing
  if DB().tracker == false or row.rare then return nil end
  local b = R.byName(row.name, r and r.id)
  local c = b and R.me()
  if not c then return nil end
  if c.got[b.id] then return string.rep(GONE, R.worth(b)) end
  for _, k in ipairs(kills) do
    if k.boss == b and row.killed then return M.MarginUI.S.goldHi .. "no Real yet|r " .. string.rep(COIN, R.worth(b)) end
  end
  return string.rep(COIN, R.worth(b))
end
if M.MarginRun and M.MarginRun.notes then M.MarginRun.notes[#M.MarginRun.notes + 1] = function(r, row) return R.note(r, row) end end

-- Something changed: the windows that are open, and the tracker.
function R.changed()
  if R.draw then R.draw() end
  if M.MarginRun and M.MarginRun.shown and M.MarginRun.shown() then pcall(M.MarginRun.refresh) end
end

-- ---------------------------------------------------------------- events
local ev = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "CURRENCY_DISPLAY_UPDATE", "ENCOUNTER_END", "BOSS_KILL", "BAG_UPDATE_DELAYED", "LOOT_READY", "MERCHANT_SHOW",
  "GET_ITEM_INFO_RECEIVED" }) do pcall(ev.RegisterEvent, ev, e) end
local names = false
ev:SetScript("OnEvent", function(_, event, a, b, _, _, won)
  if event == "CURRENCY_DISPLAY_UPDATE" then if a == nil or a == R.CURRENCY then R.count() end
  elseif event == "ENCOUNTER_END" then if won == 1 or won == true then R.killed(a, b) end
  elseif event == "BOSS_KILL" then R.killed(a, b)
  elseif event == "BAG_UPDATE_DELAYED" then R.crates() R.boughtIt()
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
    if not here() then kills, R.last, R.early = {}, nil, nil elseif kills[1] and kills[1].map ~= here() then kills, R.last = {}, nil end
    quiet = true
    R.count()
    quiet = false
    R.crates()
    if R.start then R.start() end
  end
end)
-- (tests)
R.kills = function() return kills end
R.frame = ev
