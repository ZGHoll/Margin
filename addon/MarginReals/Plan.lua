-- Margin Tools: Real Quick. The road to your item: which dungeons to run on which day so you have enough by the day you picked, in the
-- least time. Only dungeons with a time: your own (two full clears or more), other players' real ones, or Margin's estimate ("about").

local R = select(2, ...)
if R.off then return end
local M = R.M

local EXTRA = 5      -- minutes a run costs besides its own time (getting there): fewer, longer runs win a near tie. Never shown.
R.DAYS = { 1, 2, 3, 7 }

local function house() local d = M.MarginGold.db() return d and d.house or M.MarginHouse and M.MarginHouse.detected end
local function median(t) table.sort(t) local n = #t return n % 2 == 1 and t[(n + 1) / 2] or (t[n / 2] + t[n / 2 + 1]) / 2 end
-- How long a dungeon takes: minutes, and whose time that is ("yours", "players", "about"). nil: nobody knows yet.
function R.minutes(d)
  local g, own = M.MarginGold.db(), {}
  for _, r in ipairs(g and g.runs or {}) do
    if r.clear and r.clear > 300 and not r.re and (r.w == d.key or r.id == d.map and not r.w and not d.key:find(":", 1, true)) then own[#own + 1] = r.clear / 60 end
  end
  if #own >= 2 then return math.max(1, math.floor(median(own) + 0.5)), "yours" end
  local P = M.MarginPrices
  local all = P and P.dungeons or {}
  local function look(t) for _, x in ipairs(t or {}) do if x[1] == d.key and (tonumber(x[4]) or 0) > 0 then return x end end end
  local x = look(all[house() or ""])
  if not x then for _, t in pairs(all) do x = x or look(t) end end   -- (the times are the same in every market; a list can be cut short)
  if x then return x[4], x[7] == 1 and "players" or "about" end
end
-- Every dungeon for this character: what's left in it today and how long it takes. Best for your time first, no time known last, done last.
function R.list(c)
  local out, today = {}, (R.today())
  local level = c.level or 60   -- (the same one R.leftAll goes by)
  for i, d in ipairs(R.DUNGEONS) do
    local mins, whose = R.minutes(d)
    local left = R.left(c, d, today)
    out[#out + 1] = { d = d, i = i, left = left, total = R.total(d), mins = mins, whose = whose, rate = mins and left / mins * 60 or nil,
      skip = c.skip[d.key] or false, low = level < d.low }
  end
  local function rank(x) return x.left == 0 and 5 or (x.skip or x.low) and 4 or not x.mins and 3 or 1 end
  table.sort(out, function(a, b)
    local p, q = rank(a), rank(b)
    if p ~= q then return p < q end
    if p == 1 and a.rate ~= b.rate then return a.rate > b.rate end
    if p == 3 and a.left ~= b.left then return a.left > b.left end
    return a.i < b.i
  end)
  return out
end

-- The least time that gives at least `need` Reals from `list` (R.list) in `days` days, each dungeon once a day, today only what's left.
-- { days = { { runs = { { x, reals, mins, after } }, mins, reals }, ... }, sum, mins, runs, enough }
function R.plan(list, need, days, have)
  local units = {}   -- every run there could be: { x, reals, mins, when = 1 (today only) or nil }
  for _, x in ipairs(list) do
    if x.mins and not x.skip and not x.low then
      local same = x.left == x.total
      if x.left > 0 and not same then units[#units + 1] = { x = x, n = x.left, mins = x.mins, when = 1 } end
      for _ = same and 1 or 2, days do if x.total > 0 then units[#units + 1] = { x = x, n = x.total, mins = x.mins } end end
    end
  end
  need = math.max(0, math.floor(need))
  -- best[k]: the cheapest way to k Reals or more (k counted up to `need`); how[i][k]: whether unit i is in it
  local best, how = { [0] = 0 }, {}
  for i, u in ipairs(units) do
    how[i] = {}
    local cost = u.mins + EXTRA
    for k = need, 1, -1 do
      local from = math.max(0, k - u.n)
      if best[from] and best[from] + cost < (best[k] or math.huge) - 1e-6 then best[k] = best[from] + cost how[i][k] = true end
    end
  end
  local picked = {}
  local enough = best[need] ~= nil
  if enough then
    local k = need
    for i = #units, 1, -1 do if k > 0 and how[i][k] then picked[#picked + 1] = units[i] k = math.max(0, k - units[i].n) end end
  else for _, u in ipairs(units) do picked[#picked + 1] = u end end   -- not enough in time: everything there is
  -- onto the days, longest first, each to the day with the least to do so far that hasn't got that dungeon yet
  table.sort(picked, function(a, b)
    if (a.when or 9) ~= (b.when or 9) then return (a.when or 9) < (b.when or 9) end
    if a.mins ~= b.mins then return a.mins > b.mins end
    return a.x.i < b.x.i
  end)
  local P = { days = {}, sum = 0, mins = 0, runs = #picked, enough = enough }
  for i = 1, days do P.days[i] = { runs = {}, mins = 0, reals = 0, has = {} } end
  for _, u in ipairs(picked) do
    local on
    for i = 1, u.when or days do
      local d = P.days[i]
      -- (one you had some of today already can't be today's fresh one)
      if not d.has[u.x] and not (i == 1 and not u.when and u.x.left ~= u.x.total) and (not on or d.mins < P.days[on].mins) then on = i end
    end
    local d = P.days[on or days]
    d.has[u.x] = true
    d.runs[#d.runs + 1] = { x = u.x, n = u.n, mins = u.mins }
    d.mins, d.reals, P.mins, P.sum = d.mins + u.mins, d.reals + u.n, P.mins + u.mins, P.sum + u.n
  end
  local after = have or 0
  for _, d in ipairs(P.days) do
    table.sort(d.runs, function(a, b) local p, q = a.n / a.mins, b.n / b.mins if p ~= q then return p > q end return a.x.i < b.x.i end)
    for _, r in ipairs(d.runs) do after = after + r.n r.after = after end
    d.after = after
  end
  return P
end

-- The road as it's drawn: for your item, by the day you picked (or the soonest that's two hours a day or less).
local kept = {}   -- the last road, and what it was worked out from: a redraw with nothing new costs nothing
function R.road(c)
  local list, t = R.list(c), { c.have, tostring(c.goal), tostring(c.by), (R.today()), tostring((R.goal(c))) }
  for _, x in ipairs(list) do t[#t + 1] = x.i .. ":" .. x.left .. ":" .. x.total .. ":" .. (x.mins or 0) .. (x.skip and "s" or x.low and "l" or "") end
  local key = table.concat(t, " ")
  if kept.key ~= key then kept.key, kept.road = key, R.work(c, list) end
  return kept.road
end
function R.work(c, list)
  local cost, name = R.goal(c)
  local road = { cost = cost, name = name, list = list }
  if not cost then return road end
  road.need = cost - c.have
  if road.need <= 0 then road.done = true return road end
  local today = (R.today())
  local days = c.by and c.by >= today and c.by - today + 1   -- (a day that has passed: the soonest that fits, as if none was picked)
  if not days then
    for _, n in ipairs(R.DAYS) do
      local p = R.plan(road.list, road.need, n, c.have)
      local most = 0
      for _, d in ipairs(p.days) do most = math.max(most, d.mins) end
      days = n
      if p.enough and most <= 120 then break end
    end
  end
  road.days = math.min(days, 7)
  road.plan = R.plan(road.list, road.need, road.days, c.have)
  if road.days > 1 then   -- "Want it today?"
    local p = R.plan(road.list, road.need, 1, c.have)
    if p.enough then road.now = p end
  end
  return road
end
-- Day i of the road (1 is now) in words. A day starts at the reset, so after midnight the next one is still on today's date.
function R.dayName(i)
  if i == 1 then return "Today" end
  local at = time() + select(2, R.today()) + 60 + (i - 2) * 86400
  if date("%j", at) == date("%j", time()) then return "After the reset" end
  return date("%j", at) == date("%j", time() + 86400) and "Tomorrow" or date("%A", at)
end
function R.by(days)
  local c, today = R.me()
  if not c then return end
  c.by = today + days - 1
  R.changed()
end
-- "1 h 12 min"
function R.time(m)
  m = math.floor(m + 0.5)
  if m < 60 then return m .. " min" end
  return math.floor(m / 60) .. " h" .. (m % 60 > 0 and " " .. m % 60 .. " min" or "")
end
-- What you earn a day, from the last seven days you had this addon (a week you didn't play counts too). nil before there's anything.
function R.aDay(c, today)
  local sum, first = 0, nil
  for d, n in pairs(c.days) do
    if d > today - 7 then sum = sum + n end
    if not first or d < first then first = d end
  end
  if not first or sum == 0 then return nil end
  return sum / math.min(7, today - first + 1)
end
