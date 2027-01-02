-- Margin Tools: leveling a profession for the least gold (Zach's pick, 12/29/2026: "Level up", a tab beside Best crafts).
-- From your own skill to 300, five points at a time: for each stretch the recipe that costs least at today's prices, what
-- a vendor pays for the results taken off. Worked out here from MarginLevelRecipes (when a recipe turns yellow and gray,
-- tools/level_recipes.py) and your auction house's prices; no guide's route is in it.
--  * Recipes from trainers and the ones you know; one from a recipe item only when it saves more than it costs.
--  * A material you can make yourself for less is made: the list then has what goes into it.
--  * Buy the first step / Add all of it: what's needed goes on the shopping list, which takes off what you own.
--  * A step you've bought for stays, whatever prices do (gold.level), until you've outgrown it.
local ns = select(2, ...)   -- Margin Tools' own table: what the files share, so none of it is global
ns.MarginLevel = ns.MarginLevel or {}
local LV = ns.MarginLevel
local BLOCK, TOP = 5, 300
local function gdb() return ns.MarginGold and ns.MarginGold.db and ns.MarginGold.db() end
local function who() return (ns.MarginBags and ns.MarginBags.who and ns.MarginBags.who()) or "?" end

-- ---------------------------------------------------------------- the recipes
local parsed = {}
function LV.recipes(prof)
  local text = type(ns.MarginLevelRecipes) == "table" and ns.MarginLevelRecipes[prof]
  if type(text) ~= "string" then return nil end
  if parsed[prof] and parsed[prof].text == text then return parsed[prof] end
  local list = { text = text, by = {} }
  for item, many, learn, yellow, gray, vendor, from, mats, name in text:gmatch("(%d+):(%d+):(%d+):(%d+):(%d+):(%d+):(%d+):([%d%*%+]+):([^|]*)") do
    local r = { item = tonumber(item), many = tonumber(many), learn = tonumber(learn), yellow = tonumber(yellow), gray = tonumber(gray),
      vendor = tonumber(vendor), from = tonumber(from), mats = {}, name = name ~= "" and name or nil }
    for id, n in mats:gmatch("(%d+)%*(%d+)") do r.mats[#r.mats + 1] = { tonumber(id), tonumber(n) } end
    list[#list + 1] = r
    if r.gray > 0 and r.item > 0 and not (list.by[r.item] and list.by[r.item].from == 1) then list.by[r.item] = r end   -- (gray 0: a cooldown)
  end
  parsed[prof] = list
  return list
end
-- Your professions Margin can level: { { name, skill }, ... }, the ones with points to go first.
function LV.mine()
  local out = {}
  for name, skill in tostring(ns.MarginHome and ns.MarginHome.professions and ns.MarginHome.professions() or ""):gmatch("([^,:]+):(%d+)") do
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
  local c, sure = ns.MarginItems.cost(id)
  if not c then return nil end
  if sure == "vendor" then return c, ANY end
  local h = ns.MarginItems.hist(id)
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
  for _, x in ipairs(ns.MarginRequests and ns.MarginRequests.all and ns.MarginRequests.all() or {}) do if not x.char then known[x.id] = true end end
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
  local function mine(id)
    own[id] = own[id] or ns.MarginShop and ns.MarginShop.owned and ns.MarginShop.owned(id) or 0
    return own[id]
  end
  local function take(id, n, need, make)   -- what has to be bought for n of it, made ones taken apart
    local c = cost[id]
    if c and c[2] then
      local have = math.min(mine(id), n)   -- (made some already: those come first)
      if have > 0 then
        own[id], n = own[id] - have, n - have
        need.ready[#need.ready + 1] = { id, have, have, 0 }
        if n == 0 then return end
      end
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
      s.need, s.make, s.buy = { by = {}, ready = {} }, { by = {} }, 0
      for _, m in ipairs(x.r.mats) do take(m[1], m[2] * s.n, s.need, s.make) end
      if x.recipe and not bought[x] then bought[x] = true s.recipe = x.recipe s.buy = x.recipe end
      for i, id in ipairs(s.need) do   -- (bags, bank and alts first)
        local n = s.need.by[id]
        local have = math.min(mine(id), n)
        own[id] = own[id] - have
        s.need[i] = { id, n, have, cost[id] and math.floor(cost[id][1] * (n - have) + 0.5) or 0 }
        s.buy = s.buy + s.need[i][4]
      end
      for _, m in ipairs(s.need.ready) do s.need[#s.need + 1] = m end
      s.need.by, s.need.ready, s.make.by = nil, nil, nil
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
  local sig = table.concat({ prof, skill, d and d.house or "", ns.MarginHouse and ns.MarginHouse.rev or 0, tostring(ns.MarginPrices and ns.MarginPrices.time),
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
  ns.MarginShop.setPart("level:" .. plan.prof, wants)
  LV.reset()
  return #wants
end

-- ---------------------------------------------------------------- what an item is used in (its page's "Recipes")
local users, usersOf
-- Every recipe with it among the materials: { { prof, r, takes }, ... }, nil for none.
function LV.uses(id)
  if usersOf ~= ns.MarginLevelRecipes then
    users, usersOf = {}, ns.MarginLevelRecipes
    for prof in pairs(type(ns.MarginLevelRecipes) == "table" and ns.MarginLevelRecipes or {}) do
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
-- What one craft of r makes at today's prices, after the auction house's cut, as Best crafts. nil: something has no price.
function LV.profit(r)
  local cost, get, missing = LV.sums(r)
  return get and missing == 0 and math.floor(get - cost + 0.5) or nil
end
-- What one craft of r costs, what you get for it after the cut (nil: no price to go by), how many of its materials have no
-- price, and each material: { id, how many, what they cost together (nil: no price) }.
function LV.sums(r)
  local cost, missing, mats = 0, 0, {}
  for i, m in ipairs(r.mats) do
    local c = ns.MarginItems.cost(m[1])
    if c then cost = cost + c * m[2] elseif not ns.MarginItems.own(m[1]) then missing = missing + 1 end   -- (one you get yourself isn't missing a price: LV's footnote)
    mats[i] = { m[1], m[2], c and c * m[2] }
  end
  local usual, sure = ns.MarginAuction.normal(r.item)
  if not usual or sure == "rough" then return cost, nil, missing, mats end
  local d = gdb()
  local cut = 1 - (ns.MarginGold.cutFor and ns.MarginGold.cutFor(d and d.house or "") or 0.05)
  return cost, math.min(usual, ns.MarginItems.today(r.item) or usual) * r.many * cut, missing, mats
end
-- The ones with a price for the result and everything in them, best profit first.
function LV.usesPriced(id)
  local out = {}
  local mine = {}
  for _, x in ipairs(ns.MarginRequests and ns.MarginRequests.all and ns.MarginRequests.all() or {}) do mine[x.id] = x.char and x.char .. " knows it" or "you know it" end
  for _, u in ipairs(LV.uses(id) or {}) do
    local profit = LV.profit(u.r)
    if profit then out[#out + 1] = { prof = u.prof, r = u.r, takes = u.takes, profit = profit, who = mine[u.r.item] } end
  end
  table.sort(out, function(a, b) if a.profit ~= b.profit then return a.profit > b.profit end return a.r.item < b.r.item end)
  return out
end

-- ---------------------------------------------------------------- a recipe's tooltip (Zach's pick, 12/29/2026: "Is this recipe
-- worth it?"): what one costs to make and what you get for it, after how many crafts it has paid for itself and what each makes.
-- Shift: every material with its price, and who of yours knows it or could learn it ("Same length", 12/30/2026).
local taught, taughtOf, left = nil, nil, nil
local function teachNext()   -- one profession; false when all are in
  if taughtOf ~= ns.MarginLevelRecipes then
    taught, taughtOf, left = {}, ns.MarginLevelRecipes, {}
    for prof in pairs(type(ns.MarginLevelRecipes) == "table" and ns.MarginLevelRecipes or {}) do left[#left + 1] = prof end
  end
  local prof = table.remove(left)
  if not prof then return false end
  local by, more = {}, type(ns.MarginRecipeItems) == "table" and ns.MarginRecipeItems[prof]
  for _, r in ipairs(LV.recipes(prof)) do
    if r.from > 1 and r.item > 0 then taught[r.from] = { prof = prof, r = r } end
    by[r.item] = r
  end
  for id, craft in (type(more) == "string" and more or ""):gmatch("(%d+)%*(%d+)") do   -- (Hyjal's plans, and others the recipes don't name)
    local r = by[tonumber(craft)]
    if r then taught[tonumber(id)] = taught[tonumber(id)] or { prof = prof, r = r } end
  end
  return true
end
function LV.teaches(id)   -- { prof, r } for a recipe, pattern or formula, nil for anything else
  while teachNext() do end
  return taught[id]
end
do   -- read quietly after login, a profession at a time, so the first tooltip doesn't have to
  local f = CreateFrame("Frame")
  f:RegisterEvent("PLAYER_LOGIN")
  f:SetScript("OnEvent", function()
    local function go() if teachNext() then C_Timer.After(0.25, go) end end
    if C_Timer and C_Timer.After then C_Timer.After(8, go) end
  end)
end
-- One of your characters has that profession, at that skill?
function LV.someone(prof, skill)
  local d = gdb()
  LV.noteSkills()
  for _, s in pairs(d and type(d.skills) == "table" and d.skills or {}) do
    local at = tonumber((("," .. tostring(s)):match("," .. prof .. ":(%d+)")))
    if at and at >= (skill or 0) then return true end
  end
  return false
end
-- Your characters and their professions, saved as each one plays (gold.skills: "Alchemy:300,Cooking:120").
function LV.noteSkills()
  local d, mine = gdb(), ns.MarginHome and ns.MarginHome.professions and ns.MarginHome.professions() or ""
  if not d or mine == "" then return end
  d.skills = type(d.skills) == "table" and d.skills or {}
  d.skills[who()] = mine
end
-- "Lina knows it", "Bram could learn it": this character first, two of each at most.
function LV.crew(prof, r)
  local d, me = gdb(), who()
  local knows, could = {}, {}
  local saved, skills = d and type(d.recipes) == "table" and d.recipes or {}, d and type(d.skills) == "table" and d.skills or {}
  local keys, seen = {}, {}
  for _, t in ipairs({ saved, skills }) do for k in pairs(t) do if not seen[k] then seen[k] = true keys[#keys + 1] = k end end end
  table.sort(keys, function(a, b) if (a == me) ~= (b == me) then return a == me end return a < b end)
  for _, k in ipairs(keys) do
    local has = false
    for _, line in pairs(type(saved[k]) == "table" and saved[k] or {}) do has = has or ("|" .. tostring(line)):find("|" .. r.item .. "=", 1, true) ~= nil end
    local name = k == me and "you" or k:match("^(.-)%-") or k
    if has then knows[#knows + 1] = name
    else
      local level = tonumber(("," .. tostring(skills[k] or "")):match("," .. prof .. ":(%d+)"))
      if level and r.learn > 0 and level >= r.learn then could[#could + 1] = name end
    end
  end
  local out = {}
  local function say(list, one, verb)
    if #list == 0 then return end
    local n = {}
    for i = 1, math.min(2, #list) do n[i] = list[i] end
    local t = table.concat(n, " and ") .. (#list > 2 and " and " .. #list - 2 .. " more" or "")
    out[#out + 1] = t:gsub("^you", "You") .. " " .. ((#list == 1 and list[1] ~= "you") and one or verb)
  end
  say(knows, "knows it", "know it")
  say(could, "could learn it", "could learn it")
  return #out > 0 and table.concat(out, " \194\183 ") or "Nobody of yours knows it yet"
end
-- "Costs on recipes" in the settings; until it's set by hand it goes with "Prices on items", so nobody who turned those off gets these.
function LV.tipOn()
  local d = gdb()
  if d and d.recipeTip ~= nil then return d.recipeTip end
  return not (d and d.priceTip == false)
end
local tips = {}   -- (a tooltip is put together several times a second)
local function sum(x, id)
  local t = tips[id]
  if t and GetTime() - t.at <= 5 then return t end
  t = { at = GetTime(), who = LV.crew(x.prof, x.r) }
  tips[id] = t
  local get
  t.cost, get, t.missing, t.mats = LV.sums(x.r)
  t.get = get and math.floor(get + 0.5)
  t.made = get and t.missing == 0 and math.floor(get - t.cost + 0.5) or nil
  t.price = ns.MarginItems.cost(id)   -- the recipe's own
  t.also = ns.MarginItems.alsoNeeds(x.r.mats)
  table.sort(t.mats, function(a, b) if (a[3] or 0) ~= (b[3] or 0) then return (a[3] or 0) > (b[3] or 0) end return a[1] < b[1] end)
  return t
end
-- priced: Margin's price line for the recipe itself is already on the tooltip. Without it these start with Margin's name.
function LV.tooltipLine(tt, priced)
  if not tt.GetItem or not LV.tipOn() or not (ns.MarginUI.on == nil or ns.MarginUI.on("ah")) then return end
  local _, link = tt:GetItem()
  if type(link) ~= "string" or issecretvalue and issecretvalue(link) then return end
  local id = tonumber(link:match("item:(%d+)"))
  local x = id and LV.teaches(id)
  if not x then return end
  local t, S = sum(x, id), ns.MarginUI.S
  -- (silver above 100 gold too, unlike elsewhere: costs, what you get and what's left should add up)
  local function coins(c) if c >= 10000 then return ns.MarginGold.coins(math.floor(c / 100 + 0.5) * 100) end return ns.MarginGold.coins(c, true) end
  local function g(s) return S.grey .. s .. "|r" end
  local more, any = ns.MarginUI.more and ns.MarginUI.more(), false
  local function row(a, b) tt:AddDoubleLine(a, b) any = true end
  local each = t.made and (t.made > 0 and g("makes ") .. "|cff72d68f+" .. coins(t.made) .. "|r" or g("loses ") .. coins(-t.made)) .. g(" each") or ""
  local gets = t.get and coins(t.get) .. (x.r.many > 1 and g(" for " .. x.r.many) or "")
  if t.cost > 0 then
    local over = t.missing > 0 and "over " or ""
    local why = t.missing > 0 and g(t.missing .. (t.missing == 1 and " material has no price" or " materials have no price"))
      or not t.get and g("no price for what it makes") or nil
    if priced then
      row(g("Costs " .. over) .. coins(t.cost) .. g(" to make"), why or g("you get ") .. gets)
    else
      row((S.gold or "") .. "Margin|r", g("costs " .. over) .. coins(t.cost) .. g(" to make"))
      if why then tt:AddLine(why) else row(g("You get ") .. gets, each) end
    end
  end
  if t.made and t.made > 0 and t.price then
    local after = S.goldHi .. "Pays for itself after " .. math.max(1, math.ceil(t.price / t.made)) .. "|r"
    if priced then row(after, each) else tt:AddLine(after) end
  elseif t.made and priced then
    row(g(t.made > 0 and "No price for it now" or "Doesn't pay at today's prices"), each)
  end
  if t.cost > 0 and t.also and not more then tt:AddLine(g(t.also:gsub("^a", "A"))) any = true end   -- (the footnote; under Shift it's in the list)
  if more then
    tt:AddLine(" ")
    for _, m in ipairs(t.mats) do tt:AddDoubleLine("|cffffffff" .. m[2] .. "x " .. (ns.MarginItems.name(m[1])) .. "|r", m[3] and coins(m[3]) or g(ns.MarginItems.own(m[1]) and "can't be traded" or "no price")) end
    tt:AddLine(" ")
    tt:AddLine(g(t.who))
    any = true
  end
  return any or nil
end
