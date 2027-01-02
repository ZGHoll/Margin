-- Margin Tools: Gold on one page (Zach, 01/01/2027: "condense our menus"). Your goal, today, this session and the week. Each part
-- opens its own: the goal's page, today at the auction house, gold per hour, and a click on a day everything that came and went.
local ns = select(2, ...)   -- Margin Tools' own table: what the files share, so none of it is global
local HB, GO = ns.MarginHub, ns.MarginGoal
local S, coins, text = HB.S, HB.coins, HB.text
local PW, PH, GAP = HB.PW, HB.PH, HB.GAP
local set = ns.MarginUI.setText
local HALF = (PW - GAP) / 2
local GREEN, RED = "|cff72d68f", "|cffff7b7b"
local function grey(t) return S("grey") .. t .. "|r" end
local function gdb() return ns.MarginGold and ns.MarginGold.db and ns.MarginGold.db() end
local function ledgerOn() return ns.MarginLedger ~= nil and ns.MarginUI.on("ledger") and (not ns.MarginLedger.on or ns.MarginLedger.on()) end
local function goalOn() local d = gdb() return not (d and d.goalOn == false) end

local GOAL_H, MID_H = 62, 32 + 4 * HB.ROW + 8
local function corner(b, word, go, says)   -- a panel's own button, in its corner
  local l = HB.link(b, word, go)
  l:SetPoint("TOPRIGHT", -9, -6)
  HB.says(l, says)
  return l
end
local function session(p)   -- what moves by the second
  local s = ns.MarginUI.on("gold") and ns.MarginGold.summary() or nil
  local rows = {}
  if s then
    local cur = gdb().current
    set(p.b.label, ns.MarginHub.title(s.live and (cur and cur.paused and "This session, paused" or "This session") or "Last session"))
    rows[1] = { name = s.zone or "?", sub = ns.MarginGold.clock(s.secs), value = coins(s.total) }
    rows[2] = { name = "An hour", value = GREEN .. "~" .. ns.MarginGold.coinsRound(s.rate) .. "|r" }
    local by, src = {}, { gather = "Herbs and ore", skin = "Skinning", fish = "Fishing", mobs = "Mobs", dungeon = "Dungeons", quest = "Quests" }
    local x = cur or gdb().history[#gdb().history]
    for k, n in pairs(src) do local c = x and type(x.by) == "table" and x.by[k] or 0 if c > 0 then by[#by + 1] = { name = n, c = c } end end
    table.sort(by, function(a, b) if a.c ~= b.c then return a.c > b.c end return a.name < b.name end)
    for i = 1, math.min(2, #by) do rows[#rows + 1] = { name = by[i].name, value = coins(by[i].c) } end
  else set(p.b.label, "THIS SESSION") end
  p.B.set(rows, true)
end
HB.add("gold", { key = "money", label = "Today and week", show = function() return ns.MarginUI.on("gold") or ledgerOn() or goalOn() end, build = function(p)
  p.h = HB.head(p, p.top)
  local g = HB.panel(p, 0, p.top + 56, PW, GOAL_H, "Goal")
  p.goal = g
  g.bar, g.done = g:CreateTexture(nil, "ARTWORK", nil, 1), g:CreateTexture(nil, "ARTWORK", nil, 2)
  for _, t in ipairs({ g.bar, g.done }) do t:SetPoint("TOPLEFT", 13, -38) t:SetHeight(8) end
  g.bar:SetWidth((HB.LOOK == "open" and PW - 2 or PW - 26))
  ns.MarginUI.onTheme(function() g.bar:SetColorTexture(ns.MarginUI.rgb("btn", 1)) g.done:SetColorTexture(ns.MarginUI.rgb("btnMain", 1)) end)
  g.say = text(g, 12, "grey")
  g.say:SetPoint("BOTTOMLEFT", 13, 13)
  g.say:SetText("Saving for something? Give it a name and an amount, and see how far you are.")
  g.open = corner(g, "Set a goal", function() HB.go("goal") end, function() return HB.pageSays("goal") end)
  g.word = ""
  g.note:ClearAllPoints()
  g.note:SetPoint("RIGHT", g.open, "LEFT", -12, 0)
  p.a = HB.panel(p, 0, 0, HALF, MID_H, "Today")
  p.A = HB.rows(p.a, { n = 4, valueW = 110, empty = "Nothing in or out yet today." })
  corner(p.a, "Auction ledger", function() HB.go("ahday") end, function() return HB.pageSays("ahday") end)
  p.b = HB.panel(p, 0, 0, HALF, MID_H, "This session")
  p.B = HB.rows(p.b, { n = 4, valueW = 110, empty = "Starts by itself when you gather, skin or fish." })
  corner(p.b, "Gold per hour", function() HB.go("gold") end, function() return HB.pageSays("gold") end)
  p.w = HB.panel(p, 0, 0, PW, 160, "This week")
  local all = corner(p.w, "The whole week", function() HB.go("ledger") end, function() return HB.pageSays("ledger") end)
  p.w.note:ClearAllPoints()
  p.w.note:SetPoint("RIGHT", all, "LEFT", -12, 0)
  p.w.note:SetText("click a day for everything in and out")
  p.W = HB.dayBars(p.w, function(day) HB.go("ledger", day) end)
  p.off = text(p, 12, "grey")
  p.off:SetText("Your day and your week show here with the gold ledger on: Settings > Gold.")
end, tick = session, refresh = function(p, _, fresh)
  local led, ses = ledgerOn(), ns.MarginUI.on("gold")
  local t = led and ns.MarginLedger.totals(1) or nil
  p.h.set("Gold", "Every character, on this PC only", t and t.chars > 0 and ns.MarginLedger.signed(t.total) or "", t and t.chars > 0 and "today" or "")
  local y = p.top + 56
  -- what you're saving for
  p.goal:SetShown(goalOn())
  if goalOn() then
    local g, goal = p.goal, gdb() and type(gdb().goal) == "table" and tonumber(gdb().goal[2]) and gdb().goal or nil
    set(g.label, ns.MarginHub.title(goal and goal[1] or "Goal"))
    g.bar:SetShown(goal ~= nil)
    g.done:SetShown(goal ~= nil)
    g.say:SetShown(goal == nil)
    local word = goal and "Your goal" or "Set a goal"
    if g.word ~= word then g.word = word g.open:SetLabel(word) ns.MarginUI.fit(g.open, g.open.text, 24, 34) end
    if goal then
      local have = GO.have()
      g.done:SetWidth(math.max(1, ((HB.LOOK == "open" and PW - 2 or PW - 26)) * math.min(1, have / goal[2])))
      set(g.note, "|cffffffff" .. GO.whole(math.min(have, goal[2])) .. "|r" .. grey(" of ") .. "|cffffffff" .. GO.whole(goal[2]) .. "|r")
    else set(g.note, "") end
    y = y + GOAL_H + GAP
  end
  -- today beside this session (one of them off: the other has the whole width)
  p.a:SetShown(led)
  p.b:SetShown(ses)
  p.off:SetShown(not led)
  if led then
    p.a:SetPoint("TOPLEFT", 0, -y)
    p.a:SetWidth(ses and HALF or PW)
    local rows = {}
    for _, s in ipairs(ns.MarginLedger.SOURCES) do
      local c = t.bySource[s[1]] or 0
      if c ~= 0 then rows[#rows + 1] = { name = s[2], c = c, value = (c > 0 and GREEN .. "+" or RED .. "-") .. coins(math.abs(c)) .. "|r" } end
    end
    table.sort(rows, function(a, b) if (a.c > 0) ~= (b.c > 0) then return a.c > 0 end if a.c ~= b.c then return math.abs(a.c) > math.abs(b.c) end return a.name < b.name end)   -- what came in, then what went out
    if #rows > 4 then   -- (the smallest ones on one line)
      table.sort(rows, function(a, b) return math.abs(a.c) > math.abs(b.c) end)
      local rest = 0
      for i = #rows, 4, -1 do rest = rest + rows[i].c rows[i] = nil end
      table.sort(rows, function(a, b) return a.c > b.c end)
      rows[4] = { name = "Everything else", value = (rest > 0 and GREEN .. "+" or rest < 0 and RED .. "-" or "") .. coins(math.abs(rest)) .. (rest ~= 0 and "|r" or "") }
    end
    p.A.set(rows, not fresh)
  end
  if ses then
    p.b:SetPoint("TOPLEFT", led and HALF + GAP or 0, -y)
    p.b:SetWidth(led and HALF or PW)
    session(p)
  end
  if led or ses then y = y + MID_H + GAP end
  p.w:SetShown(led)
  if led then
    p.w:SetPoint("TOPLEFT", 0, -y)
    p.w:SetHeight(math.min(190, PH - y))
    p.W.set((GO.week()), math.min(190, PH - y))
  else p.off:SetPoint("TOPLEFT", 3, -y - 6) end
end })
