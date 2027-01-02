-- Margin Tools: Farm > Solo (Zach's pick, 12/29/2026). What players really made farming each dungeon alone, from
-- their own runs with the reset and the walk back in, best paid first; yours beside it. A farm has no number until enough
-- players have run it (three runs by two of them), and says so. The hourly price file has it (MarginPrices.solo).
local ns = select(2, ...)   -- Margin Tools' own table: what the files share, so none of it is global
local HB, IT, MF = ns.MarginHub, ns.MarginItems, ns.MarginFarm
local S, coins, text = HB.S, HB.coins, HB.text
local PW, PH, GAP = HB.PW, HB.PH, HB.GAP
local set = ns.MarginUI.setText
local function gdb() return ns.MarginGold and ns.MarginGold.db and ns.MarginGold.db() end
local function grey(t) return S("grey") .. t .. "|r" end
local function perHour(c) return "~" .. ns.MarginGold.coinsRound(c) .. "/hr" end
local function plural(n, one, many) return HB.commas and HB.commas(n) .. " " .. (n == 1 and one or many) or n .. " " .. (n == 1 and one or many) end
local function solo() local d = gdb() local h = d and d.house or ns.MarginHouse and ns.MarginHouse.detected return h and ns.MarginPrices and type(ns.MarginPrices.solo) == "table" and ns.MarginPrices.solo[h] or {} end

-- The farms people talk about, so the page says where to go before there are runs of them, and how each is done.
local KNOWN = {
  { "Zul'Farrak", "Antu'sul, Theka, Zum'rah and Velratha, then back out" },
  { "Maraudon", "from the Scepter: Gizlock, Rotgrip, Theradras" },
  { "Dire Maul: East", "Hydrospawn, Zevrim and Alzzin, or the lashers for their herbs" },
  { "Dire Maul: North", "leave the guards alive and kill only King Gordok" },
  { "Stratholme: Undead", "the streets, no bosses" },
  { "Scarlet Monastery", "one wing, over and over" },
}
local HOW = {}
for _, k in ipairs(KNOWN) do HOW[k[1]] = k[2] end
-- What's done there, in a line: from what players kill, once that's known.
local function about(name)
  local often = {}
  for _, x in ipairs(ns.MarginPrices and type(ns.MarginPrices.soloKills) == "table" and ns.MarginPrices.soloKills[name] or {}) do
    if x[2] >= 50 then often[#often + 1] = x[1] end
  end
  if #often > 3 then return "usually " .. #often .. " bosses, then back out" end
  if #often > 0 then return "usually " .. (#often > 1 and table.concat(often, ", ", 1, #often - 1) .. " and " or "") .. often[#often] end
  return HOW[name] or "hardly a boss: everything else in there"
end
-- Your own there: { rate, runs, secs (a run, on average) } over your last sessions, or nil.
local function mine(name)
  local n, value, secs, each = 0, 0, 0, 0
  for i, d in ipairs(MF.days(name)) do
    if i > 5 then break end
    n, value, secs = n + d.n, value + d.value, secs + d.secs
    for _, r in ipairs(d.runs) do each = each + (r.secs or 0) end
  end
  if n < 2 then return nil end
  return { rate = MF.rate(value, secs, value / n), runs = n, secs = each / n }
end
-- { name, rate (0: no number yet), mins, runs, players, mine }: what the price file has, then yours, then the known ones.
function MF.list(cls)
  local out, by = {}, {}
  for _, x in ipairs(solo()) do
    local v = x
    if cls then local c = x[7] and x[7][cls] v = c and { x[1], c[1], c[2], c[3], c[4], c[5] } or { x[1], 0, 0, 0, 0, 0 } end
    if not cls or v[5] > 0 then
      local e = { name = x[1], rate = v[2], mins = v[4], runs = v[5], players = v[6], mine = mine(x[1]) }
      out[#out + 1], by[x[1]] = e, e
    end
  end
  for _, r in ipairs((gdb() or {}).runs or {}) do
    local name = MF.solo(r) and MF.name(r)
    if name and not by[name] then
      by[name] = true
      local m = mine(name)
      if m then out[#out + 1] = { name = name, rate = 0, mins = 0, runs = 0, players = 0, mine = m } end
    end
  end
  for _, k in ipairs(cls and {} or KNOWN) do
    if type(by[k[1]]) ~= "table" and not (by[k[1]] and mine(k[1])) then out[#out + 1] = { name = k[1], rate = 0, mins = 0, runs = 0, players = 0 } end
  end
  local at = {}
  for i, e in ipairs(out) do at[e] = i end
  table.sort(out, function(a, b)
    if (a.rate > 0) ~= (b.rate > 0) then return a.rate > 0 end
    if a.rate ~= b.rate then return a.rate > b.rate end
    local x, y = a.mine and a.mine.rate or 0, b.mine and b.mine.rate or 0
    if x ~= y then return x > y end
    return at[a] < at[b]
  end)
  return out
end

local ROW, ART = 54, 330
HB.add("farm", { key = "farms", tab = "where", pick = true, label = "Solo farms", feature = "dungeons", build = function(p)
  p.cls = false
  p.me, p.all = HB.pick(p, "For your class"), HB.pick(p, "Any class")
  p.me:SetPoint("TOPRIGHT", 0, -p.top)
  ns.MarginUI.before(p.all, p.me)
  for _, b in ipairs({ p.all, p.me }) do
    b:SetScript("OnClick", function(self)
      local to = self == p.me
      if to == p.cls then return end
      ns.MarginUI.click()
      p.cls, p.first = to, 1
      HB.refresh()
    end)
  end
  p.rows, p.first = {}, 1
  local low = p.top + 32   -- (under the line that says whose numbers these are, and the two picks beside it)
  for i = 1, math.floor((PH - low - 20) / (ROW + 4)) do
    local b = HB.runCard(p, PW, ROW, ART)
    b:SetPoint("TOPLEFT", -13, -low - (i - 1) * (ROW + 4))
    b.name, b.how = text(b, 13, "white"), text(b, 11, "grey")
    b.name:SetPoint("TOPLEFT", 14, -11)
    b.how:SetPoint("TOPLEFT", 14, -30)
    b.mins = text(b, 13, "white", "RIGHT")
    b.rate, b.you = text(b, 13, "white", "RIGHT"), text(b, 11, "grey", "RIGHT")
    b.rate:SetPoint("TOPRIGHT", -14, -11)
    b.you:SetPoint("TOPRIGHT", -14, -30)
    b.mins:SetPoint("RIGHT", -170, 0)
    p.rows[i] = b
  end
  p:EnableMouseWheel(true)
  p:SetScript("OnMouseWheel", function(_, d)
    local to = math.max(1, math.min(p.first - d, (p.n or 0) - #p.rows + 1))
    if to ~= p.first then p.first = to HB.refresh() end
  end)
  p.note, p.more = text(p, 12, "grey"), text(p, 11, "grey", "RIGHT")
  p.note:SetPoint("TOPLEFT", 3, -p.top - 6)
  p.more:SetPoint("BOTTOMRIGHT", -3, 6)
end, refresh = function(p, _, fresh)
  local class, cls = UnitClass("player")
  if fresh then p.first = 1 end
  set(p.me.text, "For a " .. tostring(class or ""):lower())
  ns.MarginUI.fit(p.me, p.me.text, 30, 50)
  p.all.pick(not p.cls) p.me.pick(p.cls)
  local list = MF.list(p.cls and cls or nil)
  p.n = #list
  p.first = math.max(1, math.min(p.first, p.n - #p.rows + 1))
  for i, b in ipairs(p.rows) do
    local e = list[p.first + i - 1]
    b:SetShown(e ~= nil)
    if e then
      b.picture(e.name)
      b.go = function() HB.open("farm", e.name) end
      set(b.name, e.name)
      set(b.how, about(e.name))
      set(b.mins, e.mins > 0 and e.mins .. " min" or "")
      -- players' number, yours under it; only yours yet: that's the one; nobody's: said once, in the middle of the row
      local theirs, m = e.runs > 0 and plural(e.runs, "run", "runs") .. " by " .. plural(e.players, "player", "players") or "", e.mine
      if e.rate > 0 then
        set(b.rate, perHour(e.rate))
        set(b.you, m and S("goldHi") .. "you: " .. perHour(m.rate) .. "|r" or theirs)
      elseif m then
        set(b.rate, S("goldHi") .. perHour(m.rate) .. "|r")
        set(b.you, "yours, " .. plural(m.runs, "run", "runs"))
      else
        set(b.rate, grey(e.runs > 0 and "not enough runs yet" or "no players' runs yet"))
        set(b.you, theirs)
      end
      b.rate:SetPoint("TOPRIGHT", -14, b.you:GetText() == "" and -20 or -11)
    end
  end
  set(p.note, p.n == 0 and "No " .. tostring(class or ""):lower() .. " has synced a run of a dungeon alone yet." or (list[1].rate > 0 or #solo() > 0) and "What players really made alone, the walk back in included." or "Each gets its number once enough players have farmed it alone. Yours shows after two runs.")
  set(p.more, p.n > #p.rows and p.first .. "-" .. math.min(p.n, p.first + #p.rows - 1) .. " of " .. p.n .. " \194\183 scroll" or "")
end })

-- One farm: what players make and kill there, and your own sessions.
local KILLS, KROW, SROW = 8, 20, 25
HB.add("farm", { key = "farm", tab = "farms", hidden = true, feature = "dungeons", build = function(p)
  local c = HB.runCard(p, PW, 98)
  p.big = c
  c:SetPoint("TOPLEFT", -13, -p.top)
  c.name, c.sub, c.you = text(c, 20, "white"), text(c, 12, "grey"), text(c, 12, "goldHi")
  c.name:SetPoint("TOPLEFT", 14, -15)
  c.sub:SetPoint("TOPLEFT", 14, -43)
  c.you:SetPoint("TOPLEFT", 14, -67)
  c.rate = text(c, 20, "white", "RIGHT")
  c.rate:SetPoint("TOPRIGHT", -14, -15)
  p.kills = HB.panel(p, 0, p.top + 98 + GAP, PW, 100, "What players kill")
  p.k = {}
  for i = 1, KILLS do
    local r = { text(p.kills, 12, "white"), p.kills:CreateTexture(nil, "ARTWORK"), p.kills:CreateTexture(nil, "OVERLAY"), text(p.kills, 12, "grey", "RIGHT") }
    local y = -34 - (i - 1) * KROW
    r[1]:SetPoint("TOPLEFT", 13, y)
    r[2]:SetPoint("TOPLEFT", 200, y - 5)
    r[2]:SetSize(PW - 330, 4)
    r[3]:SetPoint("TOPLEFT", r[2], "TOPLEFT")
    r[3]:SetHeight(4)
    r[4]:SetPoint("TOPRIGHT", -13, y)
    p.k[i] = r
  end
  ns.MarginUI.onTheme(function() for _, r in ipairs(p.k) do r[2]:SetColorTexture(ns.MarginUI.rgb("line", 1)) end end)
  p.no = text(p.kills, 12, "grey")
  p.no:SetPoint("TOPLEFT", 13, -34)
  p.yours = HB.panel(p, 0, p.top + 220, PW, 100, "Your sessions")
  p.s = {}
  for i = 1, 6 do
    local y = -34 - (i - 1) * SROW
    local r = { text(p.yours, 12, "white"), text(p.yours, 12, "grey"), text(p.yours, 12, "grey", "RIGHT"), text(p.yours, 12, "white", "RIGHT") }
    r[1]:SetPoint("TOPLEFT", 13, y)
    r[2]:SetPoint("TOPLEFT", 200, y)
    r[3]:SetPoint("TOPRIGHT", -130, y)
    r[4]:SetPoint("TOPRIGHT", -13, y)
    p.s[i] = r
  end
  p.none = text(p.yours, 12, "grey")
  p.none:SetPoint("TOPLEFT", 13, -34)
  p.none:SetText("None yet. Go in alone: the tracker times each run and counts what you loot.")
  p.win = HB.button(p, "Small window", function()
    MF.reopen()
    local r = (gdb() or {}).run
    if r then r.hideTracker = nil end
    if MF.view(r) then ns.MarginRun.open(true) else ns.MarginRun.show(true) end
  end)
  p.win:SetPoint("BOTTOMLEFT", 0, 6)
end, refresh = function(p, name)
  name = tostring(name)
  local e
  for _, x in ipairs(MF.list()) do if x.name == name then e = x end end
  local c = p.big
  p.bandArt = ns.MarginItems.art(name) or false
  set(c.name, name .. ", alone")
  set(c.rate, e and e.rate > 0 and perHour(e.rate) or "")
  local d = gdb()
  local bits = { e and e.runs > 0 and plural(e.runs, "run", "runs") .. " by " .. plural(e.players, "player", "players") or "no players' runs yet" }
  if e and e.mins > 0 then bits[#bits + 1] = "about " .. e.mins .. " min" end
  local m = e and e.mine or mine(name)
  -- (only where a run is short enough for the limit to matter)
  local mins = e and e.mins > 0 and e.mins or m and m.secs / 60 or 0
  if not MF.noLimit() and mins <= 13 then bits[#bits + 1] = "5 fresh copies an hour" end
  set(c.sub, table.concat(bits, " \194\183 "))
  set(c.you, m and "You: " .. perHour(m.rate) .. " over " .. m.runs .. " runs, " .. ns.MarginGold.clock(m.secs) .. " on average" or grey((about(name):gsub("^%l", string.upper)) .. "."))
  -- what they kill: the usual ones in gold, what most walk past in grey. Without players' runs, what you do.
  local kills, own = ns.MarginPrices and type(ns.MarginPrices.soloKills) == "table" and ns.MarginPrices.soloKills[name], false
  if not kills or #kills == 0 then
    local runs, n, at = MF.runs(name), {}, {}
    kills, own = {}, #runs > 0
    for _, r in ipairs(runs) do for i, b in ipairs(r.b or {}) do n[b] = (n[b] or 0) + 1 at[b] = (at[b] or 0) + i end end
    for b, k in pairs(n) do kills[#kills + 1] = { b, math.floor(100 * k / #runs + 0.5) } end
    table.sort(kills, function(a, b)   -- (as often: in the order you kill them)
      if a[2] ~= b[2] then return a[2] > b[2] end
      local x, y = at[a[1]] / n[a[1]], at[b[1]] / n[b[1]]
      if x ~= y then return x < y end
      return a[1] < b[1]
    end)
  end
  set(p.kills.label, own and "What you kill" or "What players kill")
  local n = math.min(#kills, KILLS)
  for i, r in ipairs(p.k) do
    local k = kills[i]
    for _, x in ipairs(r) do x:SetShown(k ~= nil) end
    if k then
      local often = k[2] >= 50
      set(r[1], often and k[1] or grey(k[1]))
      r[3]:SetColorTexture(ns.MarginUI.rgb(often and "goldHi" or "grey", 1))
      r[3]:SetWidth(math.max(2, r[2]:GetWidth() * math.min(100, k[2]) / 100))
      set(r[4], k[2] >= 100 and "every run" or k[2] .. (own and "% of your runs" or "% of runs"))
    end
  end
  p.no:SetShown(n == 0)
  set(p.no, (own or e and e.runs > 0) and "Hardly a boss. The gold comes from everything else in there." or "Once players have farmed it, this says which bosses they kill and which they walk past.")
  local tall = 34 + math.max(1, n) * KROW + 8
  p.kills:SetHeight(tall)
  local y = p.top + 98 + GAP + tall + GAP
  p.yours:ClearAllPoints()
  p.yours:SetPoint("TOPLEFT", 0, -y)
  local days = MF.days(name)
  local f = MF.state()
  local running = f and d and d.run and d.run.inAt or MF.view(d and d.run) ~= nil
  p.win:SetShown(running and true or false)
  local room = PH - y - (running and 32 or 0)
  local fit = math.max(1, math.min(#p.s, math.floor((room - 36) / SROW)))
  set(p.yours.note, #days > fit and "the last " .. fit .. " of " .. #days or "")
  p.yours:SetHeight(38 + math.max(1, math.min(fit, #days)) * SROW - 2)
  for i, r in ipairs(p.s) do
    local s = i <= fit and days[i] or nil
    for _, x in ipairs(r) do x:SetShown(s ~= nil) end
    if s then
      set(r[1], s.day == date("%Y%m%d", time()) and "Today" or ns.MarginUI.dateText(s.at))
      set(r[2], s.n == 1 and "1 run, " .. MF.long(s.secs) or s.n .. " runs in " .. MF.long(s.secs))
      set(r[3], s.n > 1 and s.best and "best " .. ns.MarginGold.clock(s.best) or "")
      set(r[4], perHour(MF.rate(s.value, s.secs, s.value / s.n)))
    end
  end
  p.none:SetShown(#days == 0)
end })

-- Your runs, with a session of farming as one line: the runs, or { farm = name, day = its day }, the newest first.
local function folded(d)   -- (two full clears of a day aren't a farm: each keeps its own line)
  if d.n < 2 then return false end
  for _, r in ipairs(d.runs) do if not r.clear then return true end end
  return d.n > 2
end
function MF.entries(list)
  local out, day = {}, {}
  local seen = {}
  for _, r in ipairs(list) do
    local name = r.value ~= nil and MF.solo(r) and (r.value or 0) > 0 and MF.name(r)
    if name and not seen[name] then
      seen[name] = true
      for _, d in ipairs(MF.days(name)) do if folded(d) then for _, x in ipairs(d.runs) do day[x] = d end end end
    end
  end
  local put = {}
  for _, r in ipairs(list) do
    local d = day[r]
    if not d then out[#out + 1] = r
    elseif not put[d] then put[d] = true out[#out + 1] = { farm = MF.name(r), day = d } end
  end
  return out
end
