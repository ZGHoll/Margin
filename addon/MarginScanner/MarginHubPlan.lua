-- Margin Tools: what pays most and what's ready for you, for the opening screen (MarginHubFan.lua). Each section has the best thing in
-- it under its name; along the bottom is what's ready for you (MarginHubNext.lua), then what you picked in Settings > Look. It was a
-- section of its own, Plan, for a day (Zach, 01/01/2027: "to me it feels almost... not worth it?"). Nothing here buys, posts or cancels.
local ns = select(2, ...)   -- Margin Tools' own table: what the files share, so none of it is global
local HB, IT, HOME, UI = ns.MarginHub, ns.MarginItems, ns.MarginHome, ns.MarginUI
local S, coins, text, set = HB.S, HB.coins, HB.text, UI.setText
local PW = HB.PW
local GREEN = "|cff72d68f"
UI.onTheme(function(s) GREEN = s.green or GREEN end)
local MOST, HIGH, NOTCH, GAP = 5, 44, 10, 3   -- arrows a row; how high one is; its point; the gap between two
local function grey(t) return S("grey") .. t .. "|r" end
local function gdb() return ns.MarginGold and ns.MarginGold.db and ns.MarginGold.db() end
local function whole(n) return math.floor((n or 0) + 0.5) end
local function commas(n)
  local t, k = tostring(whole(n)), 1
  while k > 0 do t, k = t:gsub("^(%d+)(%d%d%d)", "%1,%2") end
  return t
end
local function up(c) return GREEN .. "+" .. coins(c) .. "|r" end
local function sells(ten)   -- how many sell a day (a price file's tenths), as a sentence
  if not ten or ten < 0 then return "" end
  return ten < 10 and " Less than one sells a day." or ten < 20 and " About one sells a day." or " About " .. commas(ten / 10) .. " sell a day."
end

-- ---------------------------------------------------------------- what pays
-- An answer: { key, name, short (on its arrow), value, num (what the row goes by), unit, line (what the window says at the bottom),
-- go (what a click does), hide (a line of Next up), tick (gives it again, for what moves by the second) }.
local function routeAnswer(r, est, can)
  local mins, stops = whole(ns.MarginRoute.info(r)), type(r.pts) == "table" and math.floor(#r.pts / 2) or 0
  return { key = "route" .. tostring(r.id), name = r.zone, value = (est or 0) > 0 and coins(est) or "", num = est or 0, unit = (est or 0) > 0 and "an hour" or "", per = (est or 0) > 0 and "/hr" or nil,
    go = function() HB.open("route", r.id) end,
    line = (r.prof == "Mining" and "Ore" or "Herbs") .. ((r.skill or 0) > 0 and ", skill " .. r.skill .. " and up" or "") .. "."
      .. (mins > 0 and " A " .. mins .. " minute loop" .. (stops > 0 and " with " .. stops .. " stops" or "") .. (can and ", and you have the skill for it." or ".") or "") }
end
local function dungeonAnswer(d)   -- a row of HB.dungeonList
  local drops, players = {}, d[6] or 5
  for _, x in ipairs(type(d[8]) == "table" and d[8] or {}) do if #drops < 2 and x[1] then drops[#drops + 1] = x[1] end end
  return { key = "dungeon", name = d[1], value = coins(d[2]), num = d[2], unit = "an hour" .. (players > 1 and " each" or ""), per = "/hr", go = function() HB.open("dungeon", d[1]) end,
    line = players .. " players, level " .. d[5] .. ", about " .. d[4] .. " minutes a clear."
      .. (#drops == 2 and " " .. drops[1] .. " and " .. drops[2] .. " pay the most." or #drops == 1 and " " .. drops[1] .. " pays the most." or "") }
end
local function aloneAnswer(e, pay)   -- a dungeon you farm by yourself
  local mins = e.mine and whole(e.mine.secs / 60) or e.mins
  return { key = "dungeon", name = e.name, value = coins(pay), num = pay, unit = "an hour", per = "/hr", go = function() HB.open("farm", e.name) end,
    line = "Alone, " .. (e.mine and "what you made there yourself" or "what players made") .. ((mins or 0) > 0 and ", about " .. mins .. " minutes a run" or "") .. "." }
end
local function craftAnswer(c, mine)
  local id = (c[6] or 0) > 0 and c[6] or nil
  return { key = "craft" .. (id or c[1]), name = HB.named(c[1], c[5]), value = up(c[2]), num = c[2], unit = "profit each", per = "each", section = "crafting", go = function() HB.open("craft", mine and id or c[1]) end,
    line = c[3] .. ((c[4] or 0) > 0 and " " .. c[4] or "") .. (mine and (c.cd and ", and your cooldown is ready." or ", and one of your characters can make it.") or ".") .. sells(c[10]) }
end
local function flipAnswer()
  local b = HB.best()
  local f, daily, less = b and b.flip, HB.liveFlips()
  local key = f and f[1]
  if daily then   -- (your scan has the last word, also when nothing is left)
    local x = daily[1] or less[1]
    key = x and (x.file and f and f[1] or x.id)
    f = x and HB.asFlip(x)
  end
  if not f then return end
  local n = f[9] or 1
  return { key = "flip", name = HB.named(f[1], f[4]), value = up(f[2]), num = f[2], unit = n > 1 and "for " .. commas(n) .. " of them" or "profit", per = n > 1 and "for " .. commas(n) or nil, section = "prices",
    go = function() HB.open("flip", key) end,
    line = "Listed " .. f[3] .. "% under what " .. (n > 1 and "they usually go" or "it usually goes") .. " for. Buy " .. (n > 1 and "them" or "it") .. " at the auction house and post " .. (n > 1 and "them" or "it") .. " again." }
end
-- The best thing in each section, shown under its name on the opening screen: the first row of its own list.
local TOP = {}
function TOP.crafting()
  local b = HB.best()
  if not b then return end
  for _, c in ipairs((HB.yourCrafts())) do   -- one you can make now and buy everything for (no room for "also needs" there)
    if not IT.alsoNeeds(c[9], 3) and not (c.cd and not c.cd.ready) then return craftAnswer(c, true) end
  end
  return b.craft and craftAnswer(b.craft)
end
function TOP.gathering()
  if not UI.on("gather") then return end
  local b, x = HB.best(), HB.bestRoute and HB.bestRoute()
  if x then return routeAnswer(x.route, x.est, true) end
  local r = b and b.route and HB.routeById(b.route[1])
  return r and routeAnswer(r, b.route[4])
end
function TOP.dungeons()
  if not UI.on("dungeons") then return end
  local x = HB.farmList and HB.farmList("dungeons")[1]
  if x then return x.kind == "alone" and aloneAnswer(x.e, x.pay) or dungeonAnswer(x.d) end
end
function TOP.prices() if UI.on("ah") then return flipAnswer() end end
local memo   -- (one draw asks for each a few times)
function HB.top(section)
  if not TOP[section] or not HB.house() then return end   -- (no auction house picked: no prices to go by)
  if memo and memo[section] ~= nil then return memo[section] or nil end
  local ok, x = pcall(TOP[section])
  x = ok and x or nil
  if memo then memo[section] = x or false end
  return x
end
function HB.oneDraw(fn, ...)   -- while fn runs, each is worked out once
  memo = {}
  local ok, err = pcall(fn, ...)
  memo = nil
  if not ok then error(err, 0) end
end
-- The best of each kind, most gold first (what the folded bar can say).
function HB.worth()
  local out = {}
  for _, k in ipairs({ "gathering", "dungeons", "crafting", "prices" }) do
    local x = HB.top(k)
    if x then out[#out + 1] = x x.at = #out end
  end
  table.sort(out, function(a, c) if a.num ~= c.num then return a.num > c.num end return a.at < c.at end)
  return out
end

-- ---------------------------------------------------------------- what's ready for you, then what you picked (Settings > Look)
local function readyAnswer(l)
  return { key = "next" .. l.key, name = l.short or l.name, value = (l.gold or 0) > 0 and (l.plus and up(l.gold) or coins(l.gold)) or "", num = l.gold or 0, unit = l.unit or "",
    line = l.say or "", section = l.section, hide = l.key, go = l.go or false, note = l.key:find("^cd:") and "ready now" or nil }
end
local TILES = {}
function TILES.shop()
  local l = UI.on("ah") and ns.MarginShop.list()
  if not l then return end
  local n, cost = 0, 0
  for _, e in ipairs(l.buy) do
    local short = e[2] - ns.MarginShop.owned(e[1])
    if short > 0 then n, cost = n + 1, cost + (HB.priceOf(e[1]) or 0) * short end
  end
  local function open() HB.go("list") end
  return { key = "shop", name = "Shopping list", value = n == 0 and GREEN .. "All bought|r" or n .. " to buy", unit = cost > 0 and "for about " .. ns.MarginGold.coinsRound(cost) or "", section = "trade", go = open,
    line = n == 0 and "You have everything that's on it." or "What your crafts and your raid still need from the auction house." }
end
function TILES.cds()
  if not UI.on("cds") then return end
  local seen, ready, first = {}, 0, nil
  for _, c in ipairs(ns.MarginCooldowns.list()) do
    local id = (c.acct or 0) .. "|" .. c.key .. "|" .. tostring(c.char)
    if not seen[id] then
      seen[id] = true
      if c.ready then ready = ready + 1 end
      if not c.ready and (not first or c.readyAt < first.readyAt) then first = c end
    end
  end
  if ready == 0 and not first then return end
  local function open() HB.go("yours") end
  local soon = first and ns.MarginCooldowns.short(first) .. " in " .. ns.MarginCooldowns.left(first.readyAt - time())
  return { key = "cds", name = "Cooldowns", value = ready > 0 and GREEN .. ready .. " ready|r" or soon, section = "crafting", go = open,
    line = ready > 0 and ("On all your characters." .. (soon and " Next up: " .. soon .. "." or "")) or "The next one on any of your characters.", buttons = { { "Open it", open } }, tick = TILES.cds }
end
function TILES.gold()
  local s = UI.on("gold") and ns.MarginGold.summary()
  if not s then return end
  local function open() HB.go("gold") end
  return { key = "gold", name = "Gold per hour", value = coins(s.rate), unit = s.live and "an hour right now" or "an hour last time", per = "/hr", go = open, section = "gold",
    line = (s.zone or "?") .. ", " .. ns.MarginGold.clock(s.secs) .. ", " .. ns.MarginGold.coinsRound(s.total) .. " earned.", tick = s.live and TILES.gold or nil }
end
function TILES.auctions()
  if not UI.on("ah") then return end
  local s = ns.MarginUndercut and ns.MarginUndercut.snapshot and ns.MarginUndercut.snapshot()
  local gold, n = 0, 0
  if ns.MarginMail and ns.MarginMail.onWay then gold, n = ns.MarginMail.onWay() end
  if (n or 0) == 0 and not (s and s.at and (s.listed or 0) > 0) then return end
  local function open() HB.go("auctions") end
  local way = (n or 0) > 0
  return { key = "auctions", name = "Your auctions", value = way and (gold > 0 and up(gold) or n .. (n == 1 and " sale" or " sales")) or s.listed .. " up", unit = way and "on the way to your mail" or "", section = "trade", go = open,
    line = s and s.at and ((s.listed or 0) .. " listed" .. ((s.under or 0) > 0 and ", " .. s.under .. " undercut" or "") .. ". Checked " .. HOME.agoFull(s.at) .. ".") or "" }
end
function TILES.runs()
  local d = gdb()
  local r = UI.on("dungeons") and d and d.runs and d.runs[#d.runs]
  if not r then return end
  local x = HB.aboutRun(r)
  local function open() HB.go("runs") end
  return { key = "runs", name = x.title or x.name, value = ns.MarginGold.coinsRound(x.value), unit = "on your last run", go = open,
    line = (x.said or ns.MarginGold.clock(x.secs)) .. ", " .. ns.MarginGold.coinsRound(x.rate) .. " an hour." .. (x.time and " " .. x.time:gsub("^%l", string.upper) .. "." or "") }
end
function TILES.moves()
  local by, order = IT.moves()
  local id = UI.on("moves") and order[1]
  if not id then return end
  local m = by[id]
  local function open() HB.go("moves") end
  return { key = "moves", name = IT.colored(id), value = IT.pct(m[1], m[2]), unit = "since yesterday", section = "prices", go = open,
    line = "From " .. coins(m[1]) .. " to " .. coins(m[2]) .. ". It moved the most today." }
end
function TILES.routes(had)
  if not UI.on("gather") then return end
  local here = ns.MarginRoute.routesHere()[1]
  local r = ns.MarginRoute.running() or here and here.route
  if not r or had["route" .. tostring(r.id)] then return end
  local x = routeAnswer(r, here and here.route == r and here.est or nil, false)
  if x.value == "" then x.value, x.unit = ns.MarginRoute.running() == r and GREEN .. "Running|r" or "In this zone", "" else x.unit = "an hour, in this zone" end
  return x
end
local function yours(had, room)
  local out = {}
  local function on(k)
    if k == "shop" or k == "cds" then return HOME.rowOn() end
    if k == "moves" then return HOME.movesOn() end
    return HOME.tileOn(k)
  end
  for _, k in ipairs({ "shop", "cds", "gold", "auctions", "runs", "moves", "routes" }) do
    if #out < room and on(k) then
      local ok, x = pcall(TILES[k], had)
      if ok and x then out[#out + 1] = x end
    end
  end
  return out
end

-- ---------------------------------------------------------------- the bottom of the opening screen
-- On an arrow: a smaller size, then without the words every one of its kind starts with.
local function fitted(f, name, room)
  local plain = name:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
  local color = name:match("^(|c%x%x%x%x%x%x%x%x)")
  if HB.wide(plain, 10) > room then
    for _, cut in ipairs({ "^Flask of the ", "^Flask of ", "^Elixir of the ", "^Elixir of ", "^Greater ", "^Scarlet Monastery: ", "^Pattern: ", "^Plans: ", "^Formula: " }) do
      local less = plain:gsub(cut, cut:find("Scarlet") and "SM: " or "")
      if less ~= plain then plain = less break end
    end
  end
  local size = HB.wide(plain, 11) <= room and 11 or 10
  if ns.MARGIN_TEXT_FONT then f:SetFont(ns.MARGIN_TEXT_FONT, size, "") end
  set(f, color and color .. plain .. "|r" or plain)
end
local function buildArrow(p)
  local b = CreateFrame("Button", nil, p)
  b:SetHeight(HIGH)
  b.x, b.over = false, false
  b.shape = HB.arrow(b, NOTCH)
  b.name, b.value = text(b, 11), text(b, 12)
  b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  function b.paint()
    b.shape.color(b.over and "btnHot" or "btn")
    b.name:SetTextColor(UI.rgb(b.over and "white" or "btnText"))
  end
  UI.onTheme(function() b.paint() end)
  b:SetScript("OnEnter", function() b.over = true b.paint() end)
  b:SetScript("OnLeave", function() b.over = false b.paint() end)
  b:SetScript("OnHide", function() b.over = false end)
  b:SetScript("OnClick", function(_, button)
    local x = b.x
    if not x then return end
    if button == "RightButton" then if x.hide then HB.hideNext(x.hide) HB.refresh() end return end
    UI.click()
    if x.go then x.go() end
  end)
  HB.says(b, function()
    local x = b.x
    if not x then return end
    local line, also = x.line or "", x.hide and "Right-click hides it for today." or ""
    local both = (line .. " " .. also):gsub("^ ", ""):gsub(" $", "")
    return HB.firstFit(HB.SAYROOM, both, line ~= "" and line or also)
  end)
  return b
end
local function fill(p, list)   -- a row of arrows, as wide as the page (a few: no wider than they need to be)
  local n = math.min(#list, MOST)
  local w = n > 0 and math.min(270, (PW + (n - 1) * (NOTCH - GAP)) / n) or 0
  for j = 1, MOST do
    local b, x = p.arrows[j], list[j]
    b.x = x or false
    b:SetShown(x ~= nil)
    if x then
      local left = (j > 1 and NOTCH or 0) + 12
      b:ClearAllPoints()
      b:SetPoint("TOPLEFT", (j - 1) * (w - NOTCH + GAP), -18)
      b:SetWidth(w)
      b.shape.join(j > 1)
      b.name:SetPoint("TOPLEFT", left, -8)
      b.name:SetPoint("RIGHT", -NOTCH - 2, 0)
      b.value:SetPoint("TOPLEFT", left, -24)
      b.value:SetPoint("RIGHT", -NOTCH - 2, 0)
      fitted(b.name, x.short or x.name, w - left - NOTCH - 4)
      p.worth(b, x)
      b.paint()
    end
  end
  return n
end
-- p: a frame as wide as a page, 62 high. p.draw() fills it, p.tick() only what moves by the second.
function HB.buildLow(p)
  p.label = text(p, 12)
  p.label:SetPoint("TOPLEFT", 1, 0)
  p.arrows = {}
  for j = 1, MOST do p.arrows[j] = buildArrow(p) p.arrows[j]:Hide() end
  function p.worth(b, x)
    if (x.value or "") == "" then set(b.value, x.note and grey(x.note) or "") return end
    set(b.value, x.value .. (x.per and grey(x.per:sub(1, 1) == "/" and x.per or " " .. x.per) or ""))
  end
  -- Start here, until Got it; the weekly competition, while one runs (never both: Start here first)
  local s = CreateFrame("Frame", nil, p)
  s:SetAllPoints()
  p.start = s
  s.chips = {}
  for i, c in ipairs({ { "gather", "Gather" }, { "craft", "Craft" }, { "trade", "Trade" } }) do
    local b = HB.pick(s, c[2])
    b.key = c[1]
    if i == 1 then b:SetPoint("TOPLEFT", 0, -24) else UI.after(b, s.chips[i - 1]) end
    b:SetScript("OnClick", function() HOME.startPick(c[1]) HB.refresh() end)
    s.chips[i] = b
  end
  s.got = HB.button(s, "Got it", function() HOME.startGot() HB.refresh() end)
  s.got:SetPoint("LEFT", s.chips[3], "RIGHT", 16, 0)
  s.got:SetHeight(s.chips[3]:GetHeight())
  s.t, s.t2 = text(s, 12), text(s, 12)
  s.t:SetPoint("LEFT", s.got, "RIGHT", 20, 9)
  s.t2:SetPoint("LEFT", s.got, "RIGHT", 20, -9)
  s.t2:SetText("Click a name to go in. /margin opens this window any time.")
  local c = CreateFrame("Frame", nil, p)
  c:SetPoint("TOPRIGHT", 0, 4)
  c:SetSize(PW, 20)
  p.comp = c
  c.x = UI.close(c, function() HOME.closeCompetition() HB.refresh() end)
  c.x:ClearAllPoints()
  c.x:SetPoint("RIGHT", 2, 0)
  c.how = HB.link(c, "How to enter", function() HOME.compRules() end)
  c.how:SetPoint("RIGHT", c.x, "LEFT", -10, 0)
  c.t = text(c, 12, nil, "RIGHT")
  c.t:SetPoint("RIGHT", c.how, "LEFT", -10, 0)
  function p.draw()
    local starting, comp = HOME.startShown(), HOME.competition()
    s:SetShown(starting)
    c:SetShown(comp ~= nil and not starting)
    local list, total = {}, 0
    if starting then
      set(s.t, HB.house() and "Under each name is the best it has at your auction house right now." or "Pick your auction house below, and each name shows the best it has there.")
      for _, b in ipairs(s.chips) do b.pick(HOME.startPicked(b.key)) if not b.on then b.text:SetTextColor(UI.rgb("btnText")) end end
      set(p.label, S("white") .. "Start here: what do you do for gold?|r Pick any that fit.")
    else
      if not HB.house() then
        list[1] = { key = "none", name = "Pick your auction house", value = "", note = "one click", line = "Then every section here shows the best it has there.", go = function() HB.go("house") end }
      elseif not HB.best() then
        list[1] = { key = "none", name = "No prices for it yet", value = "", note = "update the addon", line = "Update Margin Tools, and what pays most at " .. HB.market() .. " shows here." }
      end
      local own = #list
      if HOME.nextOn() and HB.nextLines then
        local l, sum = HB.nextLines()
        total = sum
        for _, x in ipairs(l) do if #list < MOST then list[#list + 1] = readyAnswer(x) end end
      end
      local ready = #list - own
      local had, top = {}, HB.top("gathering")
      if top then had[top.key] = true end
      for _, x in ipairs(yours(had, MOST - #list)) do list[#list + 1] = x end
      local sum = total > 0 and ns.MarginGold.coins(total, true) or nil
      if comp then
        local most = PW - c.how:GetWidth() - 60 - HB.wide("Ready for you, 1,234 56 in all", 12)
        local prize = S("goldHi") .. comp.prize .. "|r"
        local name = comp.dungeon:gsub("^Stratholme", "Strat")
        set(c.t, HB.firstFit(most, "Fastest full party in " .. comp.dungeon .. " wins " .. prize .. grey(" \194\183 " .. HOME.compEnds(comp)), "Fastest full party in " .. comp.dungeon .. " wins " .. prize, name .. ": win " .. prize))
      end
      set(p.label, own > 0 and "Start with this" or ready > 0 and "Ready for you" .. (sum and ", " .. sum .. " in all" or "") or #list > 0 and "Yours" or "")
    end
    p.label:SetShown(starting or #list > 0)
    fill(p, list)
  end
  function p.tick()
    for _, b in ipairs(p.arrows) do
      local x = b.x and b.x.tick and b.x.tick({})
      if x then b.x = x p.worth(b, x) end
    end
  end
end
