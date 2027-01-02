-- Margin Tools: Farm > Where to go (Zach, 01/01/2027: "condense our menus"). Farm routes, dungeons and dungeons farmed alone in one
-- list, best gold an hour first: what your level and your Herbalism or Mining can do. The picks beside the tabs are each kind's own
-- page. Another kind of place goes in with HB.farmKinds: a function that adds its rows.
local ns = select(2, ...)   -- Margin Tools' own table: what the files share, so none of it is global
local HB, IT = ns.MarginHub, ns.MarginItems
local S, coins = HB.S, HB.coins
local PW, PH = HB.PW, HB.PH
local WHITE = "|cffffffff"
local function grey(t) return S("grey") .. t .. "|r" end
local function gdb() return ns.MarginGold and ns.MarginGold.db and ns.MarginGold.db() end
local function level() return tonumber(UnitLevel and UnitLevel("player")) or 0 end
local function levels(d)   -- a dungeon's, as numbers
  local from, to = tostring(d[5]):match("^(%d+)%D+(%d+)")
  return tonumber(from) or 0, tonumber(to) or 60
end

-- Each adds { pay = copper an hour, kind, ... } to out. all: whatever your level and skills are.
HB.farmKinds = {
  function(out, all)   -- farm routes: the best one of each zone and profession
    if not (ns.MarginUI.on("gather") and ns.MarginRoute and ns.MarginRoute.allRanked) then return end
    local skill = { Herbalism = ns.MarginLoop.skill("Herbalism") or false, Mining = ns.MarginLoop.skill("Mining") or false }
    local had = {}
    for _, x in ipairs(ns.MarginRoute.allRanked()) do
      local r = x.route
      local sk, key = skill[r.prof], r.prof .. tostring(r.map)
      if (x.est or 0) > 0 and not had[key] and (all or sk and (r.skill or 0) <= sk) then
        had[key] = true
        out[#out + 1] = { pay = x.est, kind = "route", x = x }
      end
    end
  end,
  function(out, all)   -- dungeons within two levels of yours (the site's rule)
    if not ns.MarginUI.on("dungeons") then return end
    local lv = level()
    for _, d in ipairs(HB.dungeonList()) do
      local from, to = levels(d)
      if (d[2] or 0) > 0 and (all or lv <= 0 or from <= lv + 2 and to >= lv - 2) then out[#out + 1] = { pay = d[2], kind = "dungeon", d = d } end
    end
  end,
  function(out, all)   -- alone: where you've farmed yourself, and what players made once you're past the dungeon's own levels
    if not (ns.MarginUI.on("dungeons") and ns.MarginFarm and ns.MarginFarm.list) then return end
    local top = {}
    for _, d in ipairs(HB.dungeonList()) do top[d[1]] = select(2, levels(d)) end
    for _, e in ipairs(ns.MarginFarm.list()) do
      local pay = e.mine and e.mine.rate or e.rate
      if pay > 0 and (all or e.mine or level() >= (top[e.name] or 60)) then out[#out + 1] = { pay = pay, kind = "alone", e = e } end
    end
  end,
}
-- The list, worked out once a minute and when something it goes by changes (80 routes). Second answer: nothing fits you, so it's everything.
local list, listFor, listAll = {}, nil, false
function HB.farmList(fresh)
  local d, M = gdb(), ns.MarginLoop
  local key = table.concat({ tostring(d and d.house), tostring(ns.MarginPrices and ns.MarginPrices.time), level(), tostring(M.skill("Herbalism") or 0), tostring(M.skill("Mining") or 0),
    tostring(ns.MarginUI.on("gather")), tostring(ns.MarginUI.on("dungeons")), d and #(d.runs or {}) or 0, math.floor(GetTime() / 60) }, " ")
  if key == listFor and not fresh then return list, listAll end
  list, listFor, listAll = {}, key, false
  for _, add in ipairs(HB.farmKinds) do pcall(add, list, false) end
  if not list[1] then
    listAll = true
    for _, add in ipairs(HB.farmKinds) do pcall(add, list, true) end
  end
  for i, x in ipairs(list) do x.at = i end
  table.sort(list, function(a, b) if a.pay ~= b.pay then return a.pay > b.pay end return a.at < b.at end)
  return list, listAll
end
-- The best farm route you can do, the same on Plan as here (nil without Herbalism or Mining).
function HB.bestRoute()
  local l, any = HB.farmList()
  for _, x in ipairs(any and {} or l) do if x.kind == "route" then return x.x end end
end
function HB.topFarm() local l = HB.farmList() return l[1] and l[1].pay end   -- (what the opening screen says)

HB.farmRow = {
  route = function(x, here)
    local r, row = x.x.route, HB.routeRow(x.x)
    local ore = r.prof == "Mining"
    local id = r.mix and r.mix[1] and r.mix[1][1] or ore and 2770 or 765
    local mins = math.floor((ns.MarginRoute.info(r) or 0) + 0.5)
    return { icon = IT.iconFor(id) or "Interface\\Icons\\INV_Misc_QuestionMark", name = row.name, go = row.go, also = row.also, route = r, open = "See the loop",
      sub = (r.map == here and S("goldHi") .. "you're here|r" .. grey(" \194\183 ") or "") .. (ore and "Ore" or "Herbs") .. grey(" \194\183 skill " .. (r.skill or 1) .. "+" .. (mins > 0 and " \194\183 a " .. mins .. " minute loop" or "")) }
  end,
  dungeon = function(x)
    local d = x.d
    return { art = IT.art(d[1]), name = WHITE .. d[1] .. "|r", unit = "an hour each", open = "See its drops", go = function() HB.open("dungeon", d[1]) end,
      sub = "Dungeon" .. grey(" \194\183 " .. (d[6] and d[6] .. " players \194\183 " or "") .. "level " .. d[5] .. " \194\183 " .. d[4] .. " minutes a clear") }
  end,
  alone = function(x)
    local e = x.e
    local mins = e.mine and math.floor(e.mine.secs / 60 + 0.5) or e.mins
    return { art = IT.art(e.name), name = WHITE .. e.name .. "|r", open = "See the farm", go = function() HB.open("farm", e.name) end,
      sub = "Solo" .. grey(" \194\183 " .. (e.mine and "what you made yourself" or "what players made") .. ((mins or 0) > 0 and " \194\183 " .. mins .. " minutes a run" or "")) }
  end,
}
HB.add("farm", { key = "where", first = true, label = "Where to go", hero = true, show = function() return ns.MarginUI.on("gather") or ns.MarginUI.on("dungeons") end, build = function(p)
  local top = HB.hero(p, { unit = "an hour", open = "Show me" })
  p.box = HB.panel(p, 0, p.top, PW, PH - p.top, "For your level and skills, best gold an hour first")
  p.L = top.add(HB.rows(p.box, { valueW = 100, more = p.box.note, tall = true, empty = "No prices for this market yet. Update Margin Tools to get them." }))
end, refresh = function(p, _, fresh)
  local all, any = HB.farmList(fresh)
  local here = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player") or nil
  local rows, most = {}, all[1] and all[1].pay or 1
  for i, x in ipairs(all) do
    local r = HB.farmRow[x.kind](x, here)
    r.value, r.big, r.part = coins(x.pay), coins(x.pay), (x.pay / most) ^ 0.6 * 0.96
    rows[i] = r
  end
  ns.MarginUI.setText(p.box.label, ns.MarginHub.title(any and "Nothing for your level and skills yet, so here's everything" or "For your level and skills, best gold an hour first"))
  p.L.set(rows, not fresh)
end })
