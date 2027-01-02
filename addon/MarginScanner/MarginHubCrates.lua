-- Margin Tools: Waylaid Crates, a tab beside Best crafts (Zach's pick, 12/29/2026). Each crate takes one bundle and gives
-- Merchant's Favor: the cheapest bundle for it at today's prices, bought or made, and what a point of Favor costs that way.
-- Click a line to pick it, then Add to shopping list. Nothing is bought from here.
local ns = select(2, ...)   -- Margin Tools' own table: what the files share, so none of it is global
local HB, IT = ns.MarginHub, ns.MarginItems
ns.MarginCrates = ns.MarginCrates or {}
local MC = ns.MarginCrates
local S, coins, text = HB.S, HB.coins, HB.text
local PW, PH = HB.PW, HB.PH
local function grey(t) return S("grey") .. t .. "|r" end
local function gdb() return ns.MarginGold and ns.MarginGold.db and ns.MarginGold.db() end

local list, listOf
-- { name, favor, { { id, n }, ... } } for every crate
function MC.list()
  if listOf == ns.MarginCrateList and list then return list end
  list, listOf = {}, ns.MarginCrateList
  for name, favor, fill in tostring(ns.MarginCrateList or ""):gmatch("([^|:]+):(%d+):([%d%*%+]+)") do
    local c = { name = name, favor = tonumber(favor), fill = {} }
    for id, n in fill:gmatch("(%d+)%*(%d+)") do c.fill[#c.fill + 1] = { tonumber(id), tonumber(n) } end
    list[#list + 1] = c
  end
  return list
end
-- What making one costs, when one of your characters knows it, or has the skill to learn it from a trainer.
local function made(id)
  local LV = ns.MarginLevel
  for prof in pairs(LV and type(ns.MarginLevelRecipes) == "table" and ns.MarginLevelRecipes or {}) do
    local r = LV.recipes(prof).by[id]
    if r and (r.from == 1 and LV.someone(prof, r.learn) or ns.MarginRequests and ns.MarginRequests.recipe and ns.MarginRequests.recipe(id)) then
      local sum = 0
      for _, m in ipairs(r.mats) do
        local c = IT.cost(m[1])
        if not c then return nil end
        sum = sum + c * m[2]
      end
      return sum / r.many, r
    end
  end
end
-- Each crate's cheapest bundle: { crate, id, n, cost, each (for one Favor), recipe (made, not bought) }, the cheapest Favor first.
-- What has fewer listed than a bundle takes only counts when nothing else fills the crate.
function MC.best()
  local out = {}
  for _, c in ipairs(MC.list()) do
    local best
    for _, b in ipairs(c.fill) do
      local buy, sure = IT.cost(b[1])
      local h = IT.hist(b[1])
      local thin = buy ~= nil and sure ~= "vendor" and (h and h.here and h.here < b[2] or sure == "rough" and buy >= 200)
      local make, r = made(b[1])
      local cost, how = buy, nil
      if make and (not buy or thin or make < buy) then cost, how, thin = make, r, false end
      if cost then
        local x = { crate = c, id = b[1], n = b[2], cost = math.floor(cost * b[2] + 0.5), recipe = how, thin = thin }
        if not best or (best.thin and not thin) or best.thin == thin and x.cost < best.cost then best = x end
      end
    end
    if best then
      best.each = best.cost / c.favor
      out[#out + 1] = best
    end
  end
  table.sort(out, function(a, b) if a.each ~= b.each then return a.each < b.each end return a.crate.name < b.crate.name end)
  return out
end
-- The crates in this character's bags and bank: name -> how many.
function MC.mine()
  local d, out, n = gdb(), {}, 0
  local e = d and type(d.inv) == "table" and ns.MarginBags and d.inv[ns.MarginBags.who()]
  for _, t in ipairs({ e and e.bags or false, e and e.bank or false }) do
    for id, k in pairs(type(t) == "table" and t or {}) do
      local name = tonumber(id) and (IT.name(tonumber(id))) or ""
      local crate = tostring(name):match("^Waylaid Crate: (.+)$")
      if crate then out[crate] = (out[crate] or 0) + k n = n + k end
    end
  end
  return out, n
end
-- { make, buy } for the shopping list: these crates, how many of each.
function MC.wants(picked)
  local make, buy, by, n = {}, {}, {}, 0
  local function add(id, k) if by[id] then by[id][2] = by[id][2] + k else by[id] = { id, k } buy[#buy + 1] = by[id] end end
  for _, x in ipairs(MC.best()) do
    local k = picked[x.crate.name]
    if k then
      n = n + k
      if x.recipe then
        make[#make + 1] = { x.id, math.ceil(x.n * k / x.recipe.many) }   -- (crafts, not items)
        for _, m in ipairs(x.recipe.mats) do add(m[1], math.ceil(x.n * k / x.recipe.many) * m[2]) end
      else add(x.id, x.n * k) end
    end
  end
  return make, buy, n
end

HB.add("crafting", { key = "crates", label = "Crates", after = "level", build = function(p)
  p.h = HB.head(p, p.top)
  p.box = HB.panel(p, 0, p.top + 54, PW, PH - p.top - 54 - 36, "Cheapest Favor first")
  p.L = HB.rows(p.box, { valueW = 110, more = p.box.note, tall = true })
  p.picked, p.only, p.done = {}, false, false
  p.add = HB.button(p, "Add to shopping list", function()
    local mine, n = MC.mine()
    local picks = next(p.picked) and p.picked or n > 0 and mine or nil
    if not picks then return end
    local make, buy, k = MC.wants(picks)
    if #buy == 0 then return end
    ns.MarginShop.addTable({ make = make, buy = buy })
    p.picked, p.done = {}, k
    HB.refresh()
  end, true)
  p.add:SetPoint("BOTTOMLEFT", 0, 6)
  p.mine = HB.button(p, "Only the crates I have", function() p.only = not p.only HB.refresh(true) end)
  ns.MarginUI.after(p.mine, p.add)
  p.where = text(p, 12, "grey", "RIGHT")
  p.where:SetPoint("BOTTOMRIGHT", -3, 12)
  p.where:SetText("Hand in: " .. (UnitFactionGroup and UnitFactionGroup("player") == "Alliance" and "Three Corners, Redridge" or "west of the Crossroads"))
end, refresh = function(p, _, fresh)
  local mine, n = MC.mine()
  if fresh then p.done = false end
  if n == 0 then p.only = false end
  local rows = {}
  for _, x in ipairs(MC.best()) do
    local c = x.crate
    if not p.only or mine[c.name] then
      local on = p.picked[c.name] ~= nil
      rows[#rows + 1] = { icon = IT.iconFor(x.id), item = x.id, on = on,
        name = (x.recipe and grey("make ") or "") .. x.n .. " " .. IT.colored(x.id),
        sub = c.name .. (mine[c.name] and " \194\183 |r" .. S("goldHi") .. (mine[c.name] > 1 and mine[c.name] .. " in your bags" or "in your bags") .. "|r" .. S("grey") or "")
          .. " \194\183 " .. coins(x.cost) .. grey(" for " .. c.favor .. " Favor") .. (x.thin and grey(", few listed") or ""),
        value = coins(math.max(1, math.floor(x.each + 0.5))) .. grey(" a Favor"),
        go = function()
          p.picked[c.name] = not on and (mine[c.name] or 1) or nil
          p.done = false
          HB.refresh()
        end }
    end
  end
  p.h.set("Waylaid Crates", "The cheapest way to fill each, and what one Favor costs you. Click the ones you want.", "", "")
  p.L.emptyText = "No prices for this market yet."
  p.L.set(rows, not fresh)
  if #rows <= #p.L.rows then ns.MarginUI.setText(p.box.note, "") end
  local k = 0
  for _ in pairs(p.picked) do k = k + 1 end
  p.add:SetLabel(p.done and "On your list" or k > 0 and "Add " .. k .. " to shopping list" or n > 0 and "Add what your crates need" or "Add to shopping list")
  local can = k > 0 or n > 0
  p.add:SetEnabled(can)
  p.add:SetAlpha(can and 1 or 0.45)
  p.mine:SetShown(n > 0)
  p.mine:SetLabel(p.only and "All crates" or "Only the crates I have")
end })
