-- Margin Tools: leveling a profession for the least gold (Zach's pick, 12/29/2026: "Level up", a tab beside Best crafts).
-- From your own skill to 300, five points at a time: for each stretch the recipe that costs least at today's prices, what
-- a vendor pays for the results taken off. Worked out here from MarginLevelRecipes (when a recipe turns yellow and gray,
-- tools/level_recipes.py) and your auction house's prices; no guide's route is in it.
--  * Recipes from trainers and the ones you know; one from a recipe item only when it saves more than it costs.
--  * A material you can make yourself for less is made: the list then has what goes into it.
--  * Buy the first step / Add all of it: what's needed goes on the shopping list, which takes off what you own.
--  * A step you've bought for stays, whatever prices do (gold.level), until you've outgrown it.
MarginLevel = MarginLevel or {}
local LV = MarginLevel
local BLOCK, TOP = 5, 300
local function gdb() return MarginGold and MarginGold.db and MarginGold.db() end
local function who() return (MarginBags and MarginBags.who and MarginBags.who()) or "?" end

-- ---------------------------------------------------------------- the recipes
local parsed = {}
function LV.recipes(prof)
  local text = type(MarginLevelRecipes) == "table" and MarginLevelRecipes[prof]
  if type(text) ~= "string" then return nil end
  if parsed[prof] and parsed[prof].text == text then return parsed[prof] end
  local list = { text = text, by = {} }
  for item, many, learn, yellow, gray, vendor, from, mats, name in text:gmatch("(%d+):(%d+):(%d+):(%d+):(%d+):(%d+):(%d+):([%d%*%+]+):([^|]*)") do
    local r = { item = tonumber(item), many = tonumber(many), learn = tonumber(learn), yellow = tonumber(yellow), gray = tonumber(gray),
      vendor = tonumber(vendor), from = tonumber(from), mats = {}, name = name ~= "" and name or nil }
    for id, n in mats:gmatch("(%d+)%*(%d+)") do r.mats[#r.mats + 1] = { tonumber(id), tonumber(n) } end
    list[#list + 1] = r
    if r.item > 0 and not (list.by[r.item] and list.by[r.item].from == 1) then list.by[r.item] = r end
  end
  parsed[prof] = list
  return list
end
-- Your professions Margin can level: { { name, skill }, ... }, the ones with points to go first.
function LV.mine()
  local out = {}
  for name, skill in tostring(MarginHome and MarginHome.professions and MarginHome.professions() or ""):gmatch("([^,:]+):(%d+)") do
    if LV.recipes(name) then out[#out + 1] = { name, tonumber(skill) } end
  end
  table.sort(out, function(a, b)
    local x, y = a[2] < TOP, b[2] < TOP
    if x ~= y then return x end
    if x and a[1] ~= b[1] and (a[1] == "Cooking") ~= (b[1] == "Cooking") then return b[1] == "Cooking" end
    return a[1] < b[1]
  end)
  return out
end

-- ---------------------------------------------------------------- the plan
-- One of an item, and how many the way counts on being for sale: what's listed now where that's known, else a guess by how
-- sure its price is. Nobody finds 400 of something that has 12 up, however cheap those are.
local ANY, BLACK_FORGE = 1e9, { [11371] = true, [11370] = true }   -- (Dark Iron: made and used only inside Blackrock Depths)
local function price(id)
  if BLACK_FORGE[id] then return nil end
  local c, sure = MarginItems.cost(id)
  if not c then return nil end
  if sure == "vendor" then return c, ANY end
  local h = MarginItems.hist(id)
  if sure == "rough" and not (c < 200 and h) then return nil end   -- (under 2 silver every price is "rough": linen, silverleaf)
  return c, h and h.here and h.here > 0 and h.here or sure == "solid" and 80 or 30
end
-- The chance that a craft gives a point: certain until it's yellow, then less and less until it's gray.
local function chance(r, skill)
  if skill < r.learn or skill >= r.gray then return 0 end
  if skill < r.yellow then return 1 end
  return (r.gray - skill) / math.max(1, r.gray - r.yellow)
end
LV.chance = chance

local function build(prof, skill)
  local list = LV.recipes(prof)
  local known = {}
  for _, x in ipairs(MarginRequests and MarginRequests.all and MarginRequests.all() or {}) do if not x.char then known[x.id] = true end end
  local cost = {}   -- item -> { copper each, made from (a recipe) or nil, how many are for sale }
  local function one(id, learn, deep)
    if cost[id] then return cost[id] end
    local buy, up = price(id)
    local r = deep < 3 and list.by[id] or nil
    local best = buy and { buy, nil, up } or nil
    if r and r.learn <= math.max(learn, skill) and (r.from == 1 or known[id]) then
      local sum = 0
      for _, m in ipairs(r.mats) do
        local c = one(m[1], learn, deep + 1)
        sum = sum and c and sum + c[1] * m[2] or nil
      end
      if sum and (not best or sum / r.many < best[1]) then best = { sum / r.many, r } end
    end
    if best then cost[id] = best end
    return best
  end
  local blocks = math.ceil((TOP - skill) / BLOCK)
  local free, sold = {}, {}
  for _, r in ipairs(list) do
    if r.gray > skill then
      local each = 0
      for _, m in ipairs(r.mats) do
        local c = one(m[1], r.learn, 0)
        each = each and c and each + c[1] * m[2] or nil
      end
      if each then
        local x = { r = r, each = each, net = each - r.vendor * r.many, cost = {}, n = {} }
        for b = 1, blocks do
          local at = skill + (b - 1) * BLOCK
          local to = math.min(TOP, at + BLOCK)
          -- (every point of the five: a recipe that turns gray or can't be learned yet halfway isn't one for them)
          local first, last = chance(r, at), chance(r, to - 1)
          if first > 0 and last > 0.05 then
            local n = 0
            for s = at, to - 1 do n = n + 1 / chance(r, s) end
            x.n[b], x.cost[b] = n, n * x.net
          end
        end
        if next(x.n) then
          if r.from == 1 or r.item > 0 and known[r.item] then free[#free + 1] = x
          else
            x.recipe = r.from > 1 and price(r.from) or nil
            if x.recipe then sold[#sold + 1] = x end
          end
        end
      end
    end
  end
  -- what one craft takes off the auction house, made materials taken apart
  local function raw(x)
    if x.raw then return x.raw end
    x.raw = {}
    local function add(id, n)
      local c = cost[id]
      if c and c[2] then for _, m in ipairs(c[2].mats) do add(m[1], n / c[2].many * m[2]) end
      else x.raw[id] = (x.raw[id] or 0) + n end
    end
    for _, m in ipairs(x.r.mats) do add(m[1], m[2]) end
    return x.raw
  end
  local pick = {}
  for b = 1, blocks do
    for _, x in ipairs(free) do
      if x.cost[b] and (not pick[b] or x.cost[b] < pick[b].cost[b]) then pick[b] = x end
    end
  end
  -- a recipe you'd have to buy: only when it saves clearly more than it costs, or nothing else gets you past there
  for _ = 1, 6 do
    local best, most
    for _, x in ipairs(sold) do
      if not x.taken then
        local save = -x.recipe
        for b in pairs(x.cost) do
          if not pick[b] then save = save + 1e9 - x.cost[b] elseif pick[b].cost[b] > x.cost[b] then save = save + pick[b].cost[b] - x.cost[b] end
        end
        if save > math.max(500, x.recipe * 0.25) and (not most or save > most) then best, most = x, save end
      end
    end
    if not best then break end
    best.taken = true
    free[#free + 1] = best
    for b in pairs(best.cost) do if not pick[b] or pick[b].cost[b] > best.cost[b] then pick[b] = best end end
  end
  -- the way itself: the cheapest that's really for sale in those numbers; the recipe before it goes on while it costs about
  -- the same, so there are fewer things to buy
  local used, last = {}, nil
  local function enough(x, b)
    for id, n in pairs(raw(x)) do
      local up = cost[id] and cost[id][3] or ANY
      if up < ANY and (used[id] or 0) + n * x.n[b] > up then return false end
    end
    return true
  end
  for b = 1, blocks do
    local best
    for _, x in ipairs(free) do
      if x.cost[b] and (not best or x.cost[b] < best.cost[b]) and enough(x, b) then best = x end
    end
    if best and last and last ~= best and last.cost[b] and last.cost[b] <= best.cost[b] + math.abs(best.cost[b]) * 0.15 + 3000 and enough(last, b) then best = last end
    pick[b] = best or pick[b]
    last = pick[b]
    if last then for id, n in pairs(raw(last)) do used[id] = (used[id] or 0) + n * last.n[b] end end
  end
  -- a step you've bought for stays
  local kept = LV.kept(prof)
  if kept and skill >= (kept[2] or 0) and skill < (kept[3] or 0) then
    for _, l in ipairs({ free, sold }) do for _, x in ipairs(l) do
      if (x.r.item > 0 and x.r.item or x.r.name) == kept[1] then
        for b = 1, blocks do if skill + (b - 1) * BLOCK < kept[3] and x.cost[b] then pick[b] = x end end
      end
    end end
  end
  local steps, total = {}, 0
  for b = 1, blocks do
    local x, from, to = pick[b] or false, skill + (b - 1) * BLOCK, math.min(TOP, skill + b * BLOCK)
    local last = steps[#steps]
    if not (last and last.x == x) then
      last = { x = x, from = from, to = to, n = 0 }
      steps[#steps + 1] = last
    end
    last.to = to
    if x then last.n = last.n + x.n[b] end
  end
  local own, bought = {}, {}
  local function take(id, n, need, make)   -- what has to be bought for n of it, made ones taken apart
    local c = cost[id]
    if c and c[2] then
      local m = make.by[id]
      if m then m[2] = m[2] + n else make.by[id] = { id, n } make[#make + 1] = make.by[id] end
      for _, m in ipairs(c[2].mats) do take(m[1], math.ceil(n / c[2].many) * m[2], need, make) end
      return
    end
    need.by[id] = (need.by[id] or 0) + n
    if need.by[id] == n then need[#need + 1] = id end
  end
  for _, s in ipairs(steps) do
    local x = s.x
    if x then
      s.n = math.ceil(s.n - 1e-6)
      s.r = x.r
      s.need, s.make, s.buy = { by = {} }, { by = {} }, 0
      for _, m in ipairs(x.r.mats) do take(m[1], m[2] * s.n, s.need, s.make) end
      if x.recipe and not bought[x] then bought[x] = true s.recipe = x.recipe s.buy = x.recipe end
      for i, id in ipairs(s.need) do   -- (bags, bank and alts first)
        local n = s.need.by[id]
        own[id] = own[id] or MarginShop and MarginShop.owned and MarginShop.owned(id) or 0
        local have = math.min(own[id], n)
        own[id] = own[id] - have
        s.need[i] = { id, n, have, cost[id] and math.floor(cost[id][1] * (n - have) + 0.5) or 0 }
        s.buy = s.buy + s.need[i][4]
      end
      s.need.by, s.make.by = nil, nil
      s.known = x.r.item > 0 and known[x.r.item] or false
      s.back = x.r.vendor * x.r.many * s.n
      total = total + s.buy - s.back
    end
  end
  return { prof = prof, skill = skill, steps = steps, total = math.max(0, total) }
end
local made, madeFor
-- the step you've bought for: { item or enchant, from, to }
function LV.kept(prof)
  local d = gdb()
  local k = d and type(d.level) == "table" and d.level[who() .. "|" .. prof]
  return type(k) == "table" and k or nil
end
function LV.plan(prof, skill)
  if not LV.recipes(prof) then return nil end
  local d, kept = gdb(), LV.kept(prof)
  local sig = table.concat({ prof, skill, d and d.house or "", MarginHouse and MarginHouse.rev or 0, tostring(MarginPrices and MarginPrices.time),
    LV.bags or 0, kept and tostring(kept[1]) .. kept[3] or "" }, "|")
  if madeFor ~= sig then made, madeFor = build(prof, skill), sig end
  return made
end
function LV.reset() made, madeFor = nil, nil end
do   -- (what you own changed: worked out again the next time the page draws)
  local f = CreateFrame("Frame")
  f:RegisterEvent("BAG_UPDATE_DELAYED")
  f:SetScript("OnEvent", function() LV.bags = (LV.bags or 0) + 1 end)
end

-- What's needed for these steps goes on the shopping list, in place of what this profession put there before.
function LV.toList(plan, first)
  local by, order = {}, {}
  local function add(id, n) if not by[id] then by[id] = 0 order[#order + 1] = id end by[id] = by[id] + n end
  for _, s in ipairs(plan.steps) do
    if s.r then
      if s.recipe then add(s.r.from, 1) end
      for _, m in ipairs(s.need) do add(m[1], m[2]) end
      if first then
        local d = gdb()
        if d then
          d.level = type(d.level) == "table" and d.level or {}
          d.level[who() .. "|" .. plan.prof] = { s.r.item > 0 and s.r.item or s.r.name, s.from, s.to }
        end
        break
      end
    end
  end
  local wants = {}
  for i, id in ipairs(order) do wants[i] = { id, by[id] } end
  MarginShop.setPart("level:" .. plan.prof, wants)
  LV.reset()
  return #wants
end

-- ---------------------------------------------------------------- what an item is used in (its page's "Recipes")
local users, usersOf
-- Every recipe with it among the materials: { { prof, r, takes }, ... }, nil for none.
function LV.uses(id)
  if usersOf ~= MarginLevelRecipes then
    users, usersOf = {}, MarginLevelRecipes
    for prof in pairs(type(MarginLevelRecipes) == "table" and MarginLevelRecipes or {}) do
      for _, r in ipairs(LV.recipes(prof)) do
        for _, m in ipairs(r.item > 0 and r.mats or {}) do   -- (an enchant can't be sold)
          users[m[1]] = users[m[1]] or {}
          table.insert(users[m[1]], { prof = prof, r = r, takes = m[2] })
        end
      end
    end
  end
  return users[id]
end
-- The ones with a price for the result and everything in them, best profit first: after the auction house's cut, as Best crafts.
function LV.usesPriced(id)
  local out, d = {}, gdb()
  local cut = 1 - (MarginGold.cutFor and MarginGold.cutFor(d and d.house or "") or 0.05)
  local mine = {}
  for _, x in ipairs(MarginRequests and MarginRequests.all and MarginRequests.all() or {}) do mine[x.id] = x.char and x.char .. " knows it" or "you know it" end
  for _, u in ipairs(LV.uses(id) or {}) do
    local usual, sure = MarginAuction.normal(u.r.item)
    local cost = 0
    for _, m in ipairs(u.r.mats) do
      local c = MarginItems.cost(m[1])
      cost = cost and c and cost + c * m[2] or nil
    end
    if usual and sure ~= "rough" and cost then
      local sells = math.min(usual, MarginItems.today(u.r.item) or usual) * u.r.many * cut
      out[#out + 1] = { prof = u.prof, r = u.r, takes = u.takes, profit = math.floor(sells - cost + 0.5), who = mine[u.r.item] }
    end
  end
  table.sort(out, function(a, b) if a.profit ~= b.profit then return a.profit > b.profit end return a.r.item < b.r.item end)
  return out
end
