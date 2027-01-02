-- Margin Tools: Plan, one answer (Zach's pick on the website, 01/01/2027: "I like One answer a lot"; the same here the same day).
-- What pays most fills the page on its own picture: its name, its number, a line or two and what to do about it. Under it two rows
-- of arrows: what else pays, and what's ready for you (MarginHubNext.lua). Rest the mouse on one and it takes its place; a click
-- opens it. Nothing here buys, posts or cancels.
local ns = select(2, ...)   -- Margin Tools' own table: what the files share, so none of it is global
local HB, IT, HOME, UI = ns.MarginHub, ns.MarginItems, ns.MarginHome, ns.MarginUI
local S, coins, text, set = HB.S, HB.coins, HB.text, UI.setText
local PW, PH = HB.PW, HB.PH
local GREEN = "|cff72d68f"
UI.onTheme(function(s) GREEN = s.green or GREEN end)
local MOST, HIGH, NOTCH, GAP = 5, 44, 10, 3   -- arrows a row; how high one is; its point; the gap between two
local REST, PAST = 0.13, 0.35                 -- this long on an arrow before it takes the big one's place; longer on your way up from the row under it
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
-- An answer: { key, name, short (on its arrow), value, num (what the row goes by), unit, line, art or route (its picture), go (what a
-- click does), buttons = { { word, what it does }, ... }, hide (a line of Next up), tick (gives it again, for what moves by the second) }.
local function toList(c)   -- a craft's second button: one more of it on the shopping list with each click
  return function(p)
    local x = HB.adder(p, c)
    return x and { x[1], x[2] } or nil
  end
end
local function routeAnswer(r, est, can)
  local mins, stops = whole(ns.MarginRoute.info(r)), type(r.pts) == "table" and math.floor(#r.pts / 2) or 0
  local running = ns.MarginRoute.running() == r
  local function run() if running then ns.MarginRoute.stop() else ns.MarginRoute.start(r) end HB.refresh() end
  local function open() HB.open("route", r.id) end
  return { key = "route" .. tostring(r.id), name = r.zone, value = (est or 0) > 0 and coins(est) or "", num = est or 0, unit = (est or 0) > 0 and "an hour" or "", per = (est or 0) > 0 and "/hr" or nil, head = "Best farm route at ", route = r, go = open,
    line = (r.prof == "Mining" and "Ore" or "Herbs") .. ((r.skill or 0) > 0 and ", skill " .. r.skill .. " and up" or "") .. "."
      .. (mins > 0 and " A " .. mins .. " minute loop" .. (stops > 0 and " with " .. stops .. " stops" or "") .. (can and ", and you have the skill for it." or ".") or ""),
    buttons = { { "See the loop", open }, { running and "Stop route" or "Start route", run } } }
end
local function dungeonAnswer(d)   -- { name, an hour, players, levels }
  local full
  for _, x in ipairs(HB.dungeonList()) do if x[1] == d[1] then full = x end end
  local drops = {}
  for _, x in ipairs(full and type(full[8]) == "table" and full[8] or {}) do if #drops < 2 and x[1] then drops[#drops + 1] = x[1] end end
  local players = d[3] or 5
  local function open() HB.open("dungeon", d[1]) end
  return { key = "dungeon", name = d[1], value = coins(d[2]), num = d[2], unit = "an hour" .. (players > 1 and " each" or ""), per = "/hr", head = "Best dungeon at ", art = IT.art(d[1]), go = open,
    line = players .. " players" .. ((d[4] or "") ~= "" and ", level " .. d[4] or "") .. (full and ", about " .. full[4] .. " minutes a clear" or "") .. "."
      .. (#drops == 2 and " " .. drops[1] .. " and " .. drops[2] .. " pay the most." or #drops == 1 and " " .. drops[1] .. " pays the most." or ""),
    buttons = { { "See its drops", open } } }
end
local function craftAnswer(c, mine)
  local id = (c[6] or 0) > 0 and c[6] or nil
  local function open() HB.open("craft", mine and id or c[1]) end
  return { key = "craft" .. (id or c[1]), name = HB.named(c[1], c[5]), value = up(c[2]), num = c[2], unit = "profit each", per = "each", head = mine and "Your best craft at " or "Best craft at ", section = "crafting", go = open,
    line = c[3] .. ((c[4] or 0) > 0 and " " .. c[4] or "") .. (mine and (c.cd and ", and your cooldown is ready." or ", and one of your characters can make it.") or ".") .. sells(c[10]),
    buttons = { { "Open it", open }, toList(c) } }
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
  local function open() HB.open("flip", key) end
  return { key = "flip", name = HB.named(f[1], f[4]), value = up(f[2]), num = f[2], unit = n > 1 and "for " .. commas(n) .. " of them" or "profit", per = n > 1 and "for " .. commas(n) or nil, head = "Best to buy low at ", section = "prices", go = open,
    line = "Listed " .. f[3] .. "% under what " .. (n > 1 and "they usually go" or "it usually goes") .. " for. Buy " .. (n > 1 and "them" or "it") .. " at the auction house and post " .. (n > 1 and "them" or "it") .. " again.",
    buttons = { { "Open it", open } } }
end
-- The best of each kind, most gold first. ready: crafts that are in the row under it already (a cooldown of yours that's ready).
local function worth(ready)
  local b, out = HB.best(), {}
  if not b then return out end
  local function put(x) if x then out[#out + 1] = x end end
  if UI.on("gather") then
    local x, est = HB.bestRoute and HB.bestRoute(), nil   -- (one you can do, as Farm has it)
    local r = x and x.route
    if r then est = x.est elseif b.route then r, est = HB.routeById(b.route[1]), b.route[4] end
    if r then put(routeAnswer(r, est, x ~= nil)) end
  end
  if UI.on("dungeons") and b.dungeon then put(dungeonAnswer(b.dungeon)) end
  local own
  for _, c in ipairs((HB.yourCrafts())) do   -- (one you can make now and buy everything for)
    if not IT.alsoNeeds(c[9], 3) and not (c.cd and not c.cd.ready) and not (ready and ready[c[6]]) then own = c break end
  end
  if own then put(craftAnswer(own, true)) end
  if b.craft and not (own and own[6] == b.craft[6] and (own[6] or 0) > 0) and not (ready and ready[b.craft[6]]) then put(craftAnswer(b.craft)) end
  if UI.on("ah") then put(flipAnswer()) end
  for i, x in ipairs(out) do x.at = i end
  table.sort(out, function(a, c) if a.num ~= c.num then return a.num > c.num end return a.at < c.at end)
  return out
end

-- ---------------------------------------------------------------- what's ready for you, then what you picked (Settings > Look)
local function readyAnswer(l)
  return { key = "next" .. l.key, name = l.short or l.name, value = (l.gold or 0) > 0 and (l.plus and up(l.gold) or coins(l.gold)) or "", num = l.gold or 0, unit = l.unit or "",
    line = l.say or "", section = l.section, hide = l.key, go = l.go or false, buttons = l.go and { { l.act == "Show" and "Show" or "Open it", l.go } } or {} }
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
    line = n == 0 and "You have everything that's on it." or "What your crafts and your raid still need from the auction house.", buttons = { { "Open it", open } } }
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
    line = (s.zone or "?") .. ", " .. ns.MarginGold.clock(s.secs) .. ", " .. ns.MarginGold.coinsRound(s.total) .. " earned.", buttons = { { "Open it", open } }, tick = s.live and TILES.gold or nil }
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
    line = s and s.at and ((s.listed or 0) .. " listed" .. ((s.under or 0) > 0 and ", " .. s.under .. " undercut" or "") .. ". Checked " .. HOME.agoFull(s.at) .. ".") or "", buttons = { { "Show", open } } }
end
function TILES.runs()
  local d = gdb()
  local r = UI.on("dungeons") and d and d.runs and d.runs[#d.runs]
  if not r then return end
  local x = HB.aboutRun(r)
  local function open() HB.go("runs") end
  return { key = "runs", name = x.title or x.name, value = ns.MarginGold.coinsRound(x.value), unit = "on your last run", art = IT.art(x.name), go = open,
    line = (x.said or ns.MarginGold.clock(x.secs)) .. ", " .. ns.MarginGold.coinsRound(x.rate) .. " an hour." .. (x.time and " " .. x.time:gsub("^%l", string.upper) .. "." or ""), buttons = { { "Your runs", open } } }
end
function TILES.moves()
  local by, order = IT.moves()
  local id = UI.on("moves") and order[1]
  if not id then return end
  local m = by[id]
  local function open() HB.go("moves") end
  return { key = "moves", name = IT.colored(id), value = IT.pct(m[1], m[2]), unit = "since yesterday", section = "prices", go = open,
    line = "From " .. coins(m[1]) .. " to " .. coins(m[2]) .. ". It moved the most today.", buttons = { { "See them all", open } } }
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

-- ---------------------------------------------------------------- the page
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
  b.x, b.over, b.row = false, false, 1
  b.shape = HB.arrow(b, NOTCH)
  b.name, b.value = text(b, 11), text(b, 12)
  b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  function b.paint()
    local on = b.x and p.on == b.x.key
    b.shape.color((on or b.over) and "btnHot" or "btn")
    if on then b.name:SetTextColor(1, 1, 1) else b.name:SetTextColor(UI.rgb("btnText")) end
  end
  b:SetScript("OnEnter", function()
    b.over = true
    b.paint()
    p.turn = p.turn + 1
    local mine, x = p.turn, b.x
    C_Timer.After(b.row == 1 and p.low and PAST or REST, function() if p.turn == mine and b.over and b.x == x and x and p:IsShown() then p.answer(x) end end)
  end)
  b:SetScript("OnLeave", function() b.over = false b.paint() end)
  b:SetScript("OnHide", function() b.over = false end)
  b:SetScript("OnClick", function(_, button)
    local x = b.x
    if not x then return end
    if button == "RightButton" then if x.hide then HB.hideNext(x.hide) HB.refresh() end return end
    UI.click()
    if x.go then x.go() else p.answer(x) end
  end)
  HB.says(b, function() return b.x and (b.x.hide and "Click opens it, right-click hides it for today." or "Click opens it.") end)
  return b
end
local function buildHome(p)
  p.on, p.turn, p.x, p.added, p.low, p.best = false, 0, false, {}, false, false   -- (low: the big one is from the second row)
  p.title = text(p, 12)
  -- Start here, until Got it; the weekly competition, while one runs (never both: Start here first)
  p.start = HB.panel(p, 0, 0, PW, 112)
  do
    local s = p.start
    s.h = text(s, 14, "white")
    s.h:SetPoint("TOPLEFT", 13, -6)
    s.h:SetText("Start here: what do you do for gold? Pick any that fit.")
    s.chips = {}
    for i, c in ipairs({ { "gather", "Gather" }, { "craft", "Craft" }, { "trade", "Trade" } }) do
      local b = HB.pick(s, c[2])
      b.key = c[1]
      if i == 1 then b:SetPoint("TOPLEFT", 13, -32) else UI.after(b, s.chips[i - 1]) end
      b:SetScript("OnClick", function() HOME.startPick(c[1]) HB.refresh() end)
      s.chips[i] = b
    end
    s.t = text(s, 12)
    s.t:SetPoint("TOPLEFT", 13, -66)
    s.t:SetText("Below is what pays most at your auction house right now.")
    s.t2 = text(s, 12)
    s.t2:SetPoint("TOPLEFT", 13, -83)
    s.t2:SetText("The names along the top have the rest. /margin opens this window any time.")
    s.got = HB.button(s, "Got it", function() HOME.startGot() HB.refresh() end)
    s.got:SetPoint("LEFT", s.chips[3], "RIGHT", 16, 0)
  end
  p.comp = HB.panel(p, 0, 0, PW, 30)
  p.comp.t = text(p.comp, 12)
  p.comp.t:SetPoint("LEFT", 13, 0)
  p.comp.x = UI.close(p.comp, function() HOME.closeCompetition() HB.refresh() end)
  p.comp.x:ClearAllPoints()
  p.comp.x:SetPoint("RIGHT", -12, 0)
  p.comp.how = HB.link(p.comp, "How to enter", function() HOME.compRules() end)
  p.comp.how:SetPoint("RIGHT", p.comp.x, "LEFT", -12, 0)
  p.comp.t:SetPoint("RIGHT", p.comp.how, "LEFT", -12, 0)
  -- the big one
  local a = CreateFrame("Frame", nil, p)
  p.big = a
  a:SetSize(PW, 170)
  a.name = text(a, 38, "white")
  a.name:SetPoint("TOPLEFT", 0, 0)
  a.value = text(a, 29)
  a.value:SetPoint("TOPLEFT", 1, -46)
  a.unit = text(a, 14)
  a.unit:SetPoint("BOTTOMLEFT", a.value, "BOTTOMRIGHT", 8, 2)
  a.line = text(a, 13)
  a.line:SetPoint("TOPLEFT", 1, -84)
  a.line:SetWidth(430)
  a.line:SetWordWrap(true)
  if a.line.SetSpacing then a.line:SetSpacing(4) end
  a.buttons = {}
  for i = 1, 2 do
    local b = HB.button(a, "", function() local x = a.buttons[i].x if x then x[2]() end end)
    b.x, b.word = false, ""
    if i == 1 then b:SetPoint("TOPLEFT", 0, -139) end
    a.buttons[i] = b
  end
  p.rows = {}
  for i = 1, 2 do
    local r = { label = text(p, 12) }
    for j = 1, MOST do r[j] = buildArrow(p) r[j].row = i r[j]:Hide() end
    p.rows[i] = r
  end
  function p.answer(x, quiet)   -- quiet: the same one with its new numbers
    local other = p.on ~= x.key
    p.on, p.x = x.key, x
    p.low = false
    for i, r in ipairs(p.rows) do for j = 1, MOST do if r[j].x then r[j].paint() if i == 2 and r[j].x.key == x.key then p.low = true end end end end
    set(p.title, x.key == p.best and "What pays most at " .. HB.market() .. " right now" or p.low and (x.hide and "Ready for you" or "Yours") or (x.head or "What pays most at ") .. HB.market() .. " right now")
    if ns.MARGIN_TEXT_FONT then
      local size = 38
      while size > 20 and HB.wide(x.name, size) > PW - 130 do size = size - 3 end
      a.name:SetFont(ns.MARGIN_TEXT_FONT, size, "")
    end
    set(a.name, HB.onArt(x.name))
    set(a.value, x.value or "")
    set(a.unit, (x.value or "") ~= "" and x.unit or "")
    set(a.line, x.line or "")
    local prev
    for i, b in ipairs(a.buttons) do
      local w = x.buttons and x.buttons[i]
      if type(w) == "function" then w = w(p) end
      b.x = w or false
      b:SetShown(w ~= nil)
      if w then
        if b.word ~= w[1] then b.word = w[1] b:SetLabel(w[1]) UI.fit(b, b.text, 34, 60) end
        if prev then UI.after(b, prev) end
        prev = b
      end
    end
    p.bandArt, p.bandRoute = x.art or x.section and HB.sectionArt(x.section) or false, x.route or false
    HB.band()
    HB.picked = x.go and { page = "home", name = x.name, value = x.value or "", unit = (x.value or "") ~= "" and x.unit or "", line = x.line or "", go = x.go, open = x.buttons[1] and x.buttons[1][1], art = p.bandArt or nil, route = x.route } or nil
    if other and not quiet then UI.tween("answer", 0.15, 1, 0.16, function(v) a:SetAlpha(v) end) end
  end
end
local function fill(p, r, list, y, label)   -- a row of arrows, as wide as the page (a few: no wider than they need to be)
  local n = math.min(#list, MOST)
  r.label:SetShown(n > 0)
  set(r.label, label)
  r.label:ClearAllPoints()
  r.label:SetPoint("TOPLEFT", 1, -y)
  local w = n > 0 and math.min(270, (PW + (n - 1) * (NOTCH - GAP)) / n) or 0
  for j = 1, MOST do
    local b, x = r[j], list[j]
    b.x = x or false
    b:SetShown(x ~= nil)
    if x then
      local left = (j > 1 and NOTCH or 0) + 12
      b:ClearAllPoints()
      b:SetPoint("TOPLEFT", (j - 1) * (w - NOTCH + GAP), -y - 18)
      b:SetWidth(w)
      b.shape.join(j > 1)
      b.name:SetPoint("TOPLEFT", left, -8)
      b.name:SetPoint("RIGHT", -NOTCH - 2, 0)
      b.value:SetPoint("TOPLEFT", left, -24)
      b.value:SetPoint("RIGHT", -NOTCH - 2, 0)
      fitted(b.name, x.short or x.name, w - left - NOTCH - 4)
      set(b.value, (x.value or "") .. ((x.value or "") ~= "" and x.per and grey(x.per:sub(1, 1) == "/" and x.per or " " .. x.per) or ""))
      b.paint()
    end
  end
  return n
end
local function refreshHome(p, _, fresh)
  local starting, comp = HOME.startShown(), HOME.competition()
  local best = HB.best()
  p.start:SetShown(starting)
  p.comp:SetShown(comp ~= nil and not starting)
  if starting then for _, b in ipairs(p.start.chips) do b.pick(HOME.startPicked(b.key)) if not b.on then b.text:SetTextColor(UI.rgb("btnText")) end end
  elseif comp then set(p.comp.t, "Fastest full party in " .. comp.dungeon .. " wins " .. S("goldHi") .. comp.prize .. "|r" .. grey(" \194\183 " .. HOME.compEnds(comp))) end
  local y = starting and 0 or comp and 36 or 5
  p.title:SetShown(not starting)
  p.title:ClearAllPoints()
  p.title:SetPoint("TOPLEFT", 1, -y)
  -- the two rows, from the bottom up: with only one, the picture gets the room
  local lines, total, ready = {}, 0, {}
  if not starting and HOME.nextOn() and HB.nextLines then lines, total = HB.nextLines() end
  for i = 1, math.min(#lines, MOST) do if lines[i].item then ready[lines[i].item] = true end end
  local a = worth(ready)
  local b, had = {}, {}
  for _, x in ipairs(a) do had[x.key] = true end
  for i = 1, math.min(#lines, MOST) do b[i] = readyAnswer(lines[i]) end
  local own = starting and {} or yours(had, MOST - #b)
  for _, x in ipairs(own) do b[#b + 1] = x end
  local sum = total > 0 and ns.MarginGold.coins(total, true) or nil
  local label = #own == 0 and "Ready for you" .. (sum and ", " .. sum .. " in all" or "") or "Yours" .. (sum and ", " .. sum .. " ready for you" or "")
  local low = PH - 15 - HIGH - 18
  local second = fill(p, p.rows[2], b, low, label) > 0
  fill(p, p.rows[1], a, second and low - 81 or low, "Pays most")
  p.big:ClearAllPoints()
  p.big:SetPoint("TOPLEFT", 0, -(starting and 128 or comp and 82 or 62))
  -- the same one with its new numbers, else the first there is
  p.best = a[1] and a[1].key or false
  local now
  for _, l in ipairs({ a, b }) do for i = 1, math.min(#l, MOST) do if l[i].key == p.on and not fresh then now = now or l[i] end end end
  now = now or a[1] or b[1]
  if not best and (not now or not HB.house()) then
    local function open() HB.go("house") end
    local none = not HB.house()
    now = { key = "none", name = none and "Pick your auction house" or "No prices for it yet", value = "", section = "plan", go = none and open or false,
      line = none and "Then this page says what pays most there, out of everything Margin knows." or "Update Margin Tools, and what pays most at " .. HB.market() .. " shows here.", buttons = none and { { "Pick yours", open } } or {} }
  end
  if now then p.answer(now, not fresh) end
end
HB.add("plan", { key = "home", first = true, label = "Home", whole = true, build = buildHome, refresh = refreshHome,
  tick = function(p)   -- only what moves by the second
    for _, r in ipairs(p.rows) do
      for j = 1, MOST do
        local b = r[j]
        local x = b.x and b.x.tick and b.x.tick({})
        if x then
          b.x = x
          set(b.value, (x.value or "") .. ((x.value or "") ~= "" and x.per and grey(x.per) or ""))
          if p.on == x.key then p.answer(x, true) end
        end
      end
    end
  end })
HB.worth = worth   -- (for the bar and the tests)
