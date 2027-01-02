-- Margin Tools: a goal to save for, opened from Gold (Zach's pick, 12/29/2026). A name and an amount, how far all your characters
-- together are, what the last seven days brought in, and the quickest way to the rest at today's prices. Each character's gold
-- is noted as you play it (gold.purse) and never leaves your PC. Hide takes it off that page; Settings > Gold brings it back.
local ns = select(2, ...)   -- Margin Tools' own table: what the files share, so none of it is global
local HB, IT = ns.MarginHub, ns.MarginItems
ns.MarginGoal = ns.MarginGoal or {}
local GO = ns.MarginGoal
local S, coins, text = HB.S, HB.coins, HB.text
local PW, PH, GAP = HB.PW, HB.PH, HB.GAP
local WHITE = "|cffffffff"
local function grey(t) return S("grey") .. t .. "|r" end
local function gdb() return ns.MarginGold and ns.MarginGold.db and ns.MarginGold.db() end

-- ---------------------------------------------------------------- how much you have
function GO.note(event)
  local d, c = gdb(), GetMoney and GetMoney()
  if not d or type(c) ~= "number" or issecretvalue and issecretvalue(c) then return end
  d.purse = type(d.purse) == "table" and d.purse or {}
  local me = ns.MarginBags and ns.MarginBags.who and ns.MarginBags.who() or "?"
  if c == 0 and event ~= "PLAYER_MONEY" and (d.purse[me] or 0) > 0 then return end   -- (not known yet at login, or gone again at logout)
  d.purse[me] = c
end
function GO.have()   -- copper on all your characters, and how many of them are known
  GO.note()
  local d, sum, n = gdb(), 0, 0
  for _, c in pairs(d and type(d.purse) == "table" and d.purse or {}) do if type(c) == "number" then sum, n = sum + c, n + 1 end end
  return sum, n
end
-- What came in less what went out, each of the last seven days (today last), and a day on average. Days before the ledger
-- started don't count against you.
function GO.week()
  local days, sum, first = {}, 0, nil
  local ledger = (gdb() or {}).ledger
  ledger = type(ledger) == "table" and ledger or {}
  for i = 1, 7 do
    local c, row = 0, ledger[date("%Y-%m-%d", time() - (7 - i) * 86400)]
    if row then
      first = first or i
      for _, who in pairs(row) do for _, v in pairs(who) do c = c + v end end
    end
    days[i], sum = c, sum + c
  end
  return days, first and sum / (8 - first) or 0
end
-- The best dungeon for your level and the best route your Herbalism or Mining can farm, with the hours they need for the rest.
function GO.ways(left)
  local out, level = {}, tonumber(UnitLevel and UnitLevel("player")) or 0
  for _, x in ipairs(ns.MarginUI.on("dungeons") and HB.dungeonList() or {}) do
    local from, to = tostring(x[5]):match("^(%d+)%D+(%d+)")
    from, to = tonumber(from) or 0, tonumber(to) or 60
    if x[2] > 0 and (level <= 0 or from <= level + 2 and to >= level - 2) then
      out[1] = { name = x[1], rate = x[2], go = function() HB.open("dungeon", x[1]) end }
      break
    end
  end
  for _, x in ipairs(ns.MarginUI.on("gather") and ns.MarginRoute and ns.MarginRoute.allRanked and ns.MarginRoute.allRanked() or {}) do   -- (best first)
    local r = x.route
    local sk = ns.MarginLoop and ns.MarginLoop.skill and ns.MarginLoop.skill(r.prof)
    if sk and (r.skill or 0) <= sk and (x.est or 0) > 0 then
      out[#out + 1] = { name = HB.routeName(r), rate = x.est, go = function() HB.open("route", r.id) end }
      break
    end
  end
  for _, w in ipairs(out) do w.hours = left / w.rate end
  table.sort(out, function(x, y) return x.rate > y.rate end)
  return out
end
-- "1000", "1,000g", "1.5k": gold typed as you'd say it, in copper.
function GO.parse(t)
  t = tostring(t or ""):lower():gsub("[,%s]", "")
  local n, k = t:match("^([%d%.]+)(k?)g?o?l?d?$")
  n = tonumber(n)
  if not n or n <= 0 then return nil end
  n = math.floor(n * (k == "k" and 1000 or 1) + 0.5)
  return n > 0 and n <= 999999 and n * 10000 or nil
end
local function whole(c)   -- "612g", gold only once it's a gold
  return c >= 10000 and coins(math.floor(c / 10000) * 10000) or coins(c)
end
local function hours(h) return h < 1 and "under an hour" or h < 1.5 and "about an hour" or "about " .. math.floor(h + 0.5) .. " hours" end

GO.whole = whole

-- What you made each of the last seven days, as bars in a panel: a day you spent more than came in hangs under the line.
-- pick(day): a click on one (day as the ledger has it, "2027-01-01").
function HB.dayBars(panel, pick)
  local o, w = { cols = {} }, (PW - 26) / 7
  local zero = panel:CreateTexture(nil, "ARTWORK", nil, -1)
  zero:SetHeight(1)
  zero:SetPoint("LEFT", 13, 0)
  zero:SetPoint("RIGHT", -13, 0)
  for i = 1, 7 do
    local c = { bar = panel:CreateTexture(nil, "ARTWORK"), sum = text(panel, 11, nil, "CENTER"), day = text(panel, 11, "grey", "CENTER") }
    c.x = 13 + (i - 0.5) * w
    c.bar:SetWidth(w - 14)
    c.day:SetPoint("BOTTOM", panel, "BOTTOMLEFT", c.x, 9)
    if pick then
      local b = CreateFrame("Button", nil, panel)
      b:SetPoint("BOTTOMLEFT", c.x - w / 2 + 2, 2)
      b:SetSize(w - 4, 110)
      b.hot = b:CreateTexture(nil, "BORDER")
      b.hot:SetAllPoints()
      b.hot:SetColorTexture(1, 1, 1, 0.05)
      b.hot:Hide()
      b:SetScript("OnEnter", function() b.hot:Show() end)
      b:SetScript("OnLeave", function() b.hot:Hide() end)
      b:SetScript("OnHide", function() b.hot:Hide() end)
      b:SetScript("OnClick", function() ns.MarginUI.click() pick(date("%Y-%m-%d", time() - (7 - i) * 86400)) end)
      HB.says(b, function() return date("%A", time() - (7 - i) * 86400) .. ": everything that came in and went out." end)
      c.button = b
    end
    o.cols[i] = c
  end
  function o.set(days, high)   -- high: the panel's height
    local most, least, at = 0, 0, 27
    for i = 1, 7 do most, least = math.max(most, days[i]), math.min(least, days[i]) end
    local each = (high - 82) / math.max(1, most - least)
    local base = at + (least < 0 and math.floor(-least * each + 0.5) or 0)
    zero:SetPoint("BOTTOM", panel, "BOTTOM", 0, base)
    zero:SetColorTexture(ns.MarginUI.rgb("btnHot", 1))
    for i, c in ipairs(o.cols) do
      local v = days[i]
      c.bar:SetShown(v ~= 0)
      c.bar:SetHeight(math.max(2, math.abs(v) * each))
      c.bar:SetColorTexture(ns.MarginUI.rgb(v < 0 and "neg" or i == 7 and "btnMain" or "btnHot", v < 0 and 0.55 or 1))
      c.bar:ClearAllPoints()
      c.bar:SetPoint(v < 0 and "TOP" or "BOTTOM", panel, "BOTTOMLEFT", c.x, base)
      c.sum:ClearAllPoints()   -- (over the bar, over the line for one under it)
      c.sum:SetPoint("BOTTOM", panel, "BOTTOMLEFT", c.x, base + (v > 0 and math.max(2, v * each) or 0) + 5)
      ns.MarginUI.setText(c.sum, v == 0 and "" or (v < 0 and "-" or "") .. whole(math.abs(v)))
      ns.MarginUI.setText(c.day, i == 7 and WHITE .. "Today|r" or date("%a", time() - (7 - i) * 86400))
      if c.button then c.button:SetHeight(high - 34) end
    end
  end
  return o
end

-- ---------------------------------------------------------------- the page
local BAR, TIP = 46, 18
local function field(parent, w, hint)
  local e = CreateFrame("EditBox", nil, parent)
  e:SetSize(w, 24)
  e:SetAutoFocus(false)
  e:SetFontObject(ChatFontNormal or GameFontHighlight)
  if ns.MARGIN_TEXT_FONT then e:SetFont(ns.MARGIN_TEXT_FONT, 13, "") end
  e:SetTextColor(1, 1, 1)
  e:SetTextInsets(8, 8, 0, 0)
  e.edge = e:CreateTexture(nil, "BACKGROUND")
  e.edge:SetAllPoints()
  e.hole = e:CreateTexture(nil, "BORDER")
  e.hole:SetPoint("TOPLEFT", 1, -1)
  e.hole:SetPoint("BOTTOMRIGHT", -1, 1)
  e.hint = text(e, 13, "grey")
  e.hint:SetPoint("LEFT", 9, 0)
  e.hint:SetText(hint)
  local function look(key) e.edge:SetColorTexture(ns.MarginUI.rgb(key, 1)) end
  ns.MarginUI.onTheme(function() look("btnHot") e.hole:SetColorTexture(ns.MarginUI.rgb("navy", 1)) end)
  e:SetScript("OnEditFocusGained", function() look("goldHi") end)
  e:SetScript("OnEditFocusLost", function() look("btnHot") end)
  e:SetScript("OnTextChanged", function(self) self.hint:SetShown((self:GetText() or "") == "") end)
  if ns.MarginController.ignore then ns.MarginController.ignore(e) end
  return e
end
-- two arrows, one in the other: how far you are, over all of it
local function arrow(f, sub)
  local a = { f:CreateTexture(nil, "ARTWORK", nil, sub), f:CreateTexture(nil, "ARTWORK", nil, sub) }
  a[1]:SetPoint("TOPLEFT")
  a[1]:SetHeight(BAR)
  a[2]:SetTexture(ns.MarginUI.MEDIA .. "ButtonTip")
  a[2]:SetSize(TIP, BAR)
  a[2]:SetPoint("TOPLEFT", a[1], "TOPRIGHT")
  function a.width(w) a[1]:SetWidth(math.max(1, w - TIP)) end
  return a
end
HB.add("gold", { key = "goal", tab = "money", hidden = true, label = "Goal", show = function() local d = gdb() return not (d and d.goalOn == false) end, build = function(p)
  p.h = HB.head(p, p.top)
  p.bar = CreateFrame("Frame", nil, p)
  p.bar:SetSize(PW, BAR)
  p.bar:SetPoint("TOPLEFT", 0, -p.top - 54)
  p.bar.all, p.bar.done = arrow(p.bar, 0), arrow(p.bar, 1)
  p.bar.all.width(PW)
  p.bar.pct, p.bar.left = text(p.bar, 15), text(p.bar, 12, "grey", "RIGHT")
  p.bar.pct:SetPoint("LEFT", 13, 0)
  p.bar.left:SetPoint("RIGHT", -TIP - 13, 0)
  ns.MarginUI.onTheme(function()
    local r, g, b = ns.MarginUI.rgb("soft")
    p.bar.all[1]:SetColorTexture(r, g, b, 1)
    p.bar.all[2]:SetVertexColor(r, g, b, 1)
    local a, c = { ns.MarginUI.rgb("goldDim") }, { ns.MarginUI.rgb("btnMain") }
    if p.bar.done[1].SetGradient and CreateColor then
      p.bar.done[1]:SetColorTexture(1, 1, 1, 1)
      p.bar.done[1]:SetGradient("HORIZONTAL", CreateColor(a[1], a[2], a[3], 1), CreateColor(c[1], c[2], c[3], 1))
    else p.bar.done[1]:SetColorTexture(c[1], c[2], c[3], 1) end
    p.bar.done[2]:SetVertexColor(c[1], c[2], c[3], 1)
  end)
  local y = p.top + 54 + BAR + GAP
  p.week = HB.panel(p, 0, y, PW, 164, "What you made each day, last 7 days")
  p.week.note:SetText("after what you spent")
  p.days = HB.dayBars(p.week)
  p.cols = p.days.cols
  y = y + 164 + GAP
  p.quick = HB.panel(p, 0, y, PW, 32 + 2 * HB.ROW + 6, "Quickest way there from here")
  p.quick.note:SetText("at today's prices")
  p.Q = HB.rows(p.quick, { n = 2, valueW = 110, midW = 130, empty = "Nothing for your level and skills at today's prices." })
  -- a name and an amount
  p.form = HB.panel(p, 0, p.top + 54, PW, 112, "What are you saving for?")
  p.name = field(p.form, 260, "Epic mount")
  p.name:SetPoint("TOPLEFT", 13, -34)
  p.name:SetMaxLetters(30)
  p.much = field(p.form, 120, "1000")
  p.much:SetPoint("LEFT", p.name, "RIGHT", 10, 0)
  p.much:SetMaxLetters(10)
  local g = text(p.form, 12, "grey")
  g:SetPoint("LEFT", p.much, "RIGHT", 8, 0)
  g:SetText("gold")
  p.wrong = text(p.form, 11, "grey")
  p.wrong:SetPoint("BOTTOMLEFT", 14, 12)
  p.editing = false
  local function save()
    local d, c = gdb(), GO.parse(p.much:GetText())
    if not (d and c) then ns.MarginUI.setText(p.wrong, "How much gold? A number, like 1000.") p.much:SetFocus() return end
    local n = (p.name:GetText() or ""):gsub("|", ""):gsub("^%s+", ""):gsub("%s+$", "")
    d.goal = { n ~= "" and n or "My goal", c }
    p.editing = false
    p.name:ClearFocus() p.much:ClearFocus()
    HB.refresh(true)
  end
  local function stop()
    p.name:ClearFocus() p.much:ClearFocus()
    p.editing = false
    HB.refresh()
  end
  for _, e in ipairs({ p.name, p.much }) do e:SetScript("OnEnterPressed", save) e:SetScript("OnEscapePressed", stop) end
  p.name:SetScript("OnTabPressed", function() p.much:SetFocus() end)
  p.much:SetScript("OnTabPressed", function() p.name:SetFocus() end)
  p.save = HB.button(p.form, "Save", save)
  p.save:SetPoint("LEFT", g, "RIGHT", 16, 0)
  p.change = HB.button(p, "Change goal", function()
    if p.editing then stop() return end
    p.editing = true
    HB.refresh()
    p.name:SetFocus()
  end)
  p.change:SetPoint("BOTTOMLEFT", 0, 6)
  p.hide = HB.button(p, "Hide", function()
    local d = gdb()
    if d then d.goalOn = false end
    p.editing = false
    HB.open("money")
  end)
  p.hide:HookScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText("Takes your goal off the Gold page. Settings > Gold brings it back.", 1, 1, 1, 1, true)
    GameTooltip:Show()
  end)
  p.hide:HookScript("OnLeave", function() GameTooltip:Hide() end)
end, refresh = function(p, _, fresh)
  local d = gdb()
  local goal = d and type(d.goal) == "table" and tonumber(d.goal[2]) and d.goal or nil
  if fresh then p.editing = false end
  local form = p.editing or not goal
  p.form:SetShown(form)
  for _, w in ipairs({ p.bar, p.week, p.quick }) do w:SetShown(not form) end
  p.change:SetShown(goal ~= nil)
  p.change:SetLabel(form and "Cancel" or "Change goal")
  p.hide:ClearAllPoints()
  if goal then ns.MarginUI.after(p.hide, p.change) else p.hide:SetPoint("BOTTOMLEFT", 0, 6) end
  if form then
    if p.asked ~= form then
      p.name:SetText(goal and goal[1] or "") p.much:SetText(goal and tostring(math.floor(goal[2] / 10000)) or "")
      ns.MarginUI.setText(p.wrong, "All your characters' gold counts towards it. Nothing leaves your PC.")
    end
    p.asked = form
    p.h.set(goal and "Change goal" or "A goal to save for", goal and "A new name, a new amount, or both" or "A name and an amount: Margin shows how far you are and the quickest way there", "", "")
    return
  end
  p.asked = false
  local have, n = GO.have()
  local left = math.max(0, goal[2] - have)
  local days, pace = GO.week()
  local far = math.min(1, have / goal[2])
  local due = left > 0 and pace >= 100 and math.ceil(left / pace) or nil
  p.h.set(goal[1], n > 1 and "Your " .. n .. " characters together" or "Your other characters count once you've played them", whole(math.min(have, goal[2])) .. S("grey") .. " of " .. "|r" .. whole(goal[2]),
    left == 0 and S("goldHi") .. "you're there|r" or due and (due > 99 and "a long way at your pace" or "about " .. due .. (due == 1 and " day" or " days") .. " at your pace") or "")
  p.h.big:SetFont(ns.MARGIN_TEXT_FONT or "Fonts\\FRIZQT__.TTF", 20, "")
  local wide = TIP * 2 + far * (PW - TIP * 2)
  ns.MarginUI.tween("goal", fresh and 0 or p.wide or wide, wide, 0.4, function(v) p.bar.done.width(v) end)
  p.wide = wide
  local pct = far >= 1 and 100 or math.min(99, math.floor(far * 100))
  local inside = wide > 70
  p.bar.pct:SetPoint("LEFT", inside and 13 or wide + 8, 0)
  if inside then p.bar.pct:SetTextColor(ns.MarginUI.rgb("onGold")) else p.bar.pct:SetTextColor(1, 1, 1) end
  ns.MarginUI.setText(p.bar.pct, pct .. "%")
  ns.MarginUI.setText(p.bar.left, left > 0 and PW - wide > 130 and whole(left) .. grey(" to go") or "")
  p.days.set(days, 164)
  local rows = {}
  for i, w in ipairs(left > 0 and GO.ways(left) or {}) do
    if i <= 2 then rows[i] = { name = w.name, mid = grey(hours(w.hours)), value = "~" .. coins(w.rate) .. "/hr", go = w.go } end
  end
  p.quick:SetShown(left > 0)
  p.Q.set(rows, not fresh)
end })

local ev = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_LOGIN", "PLAYER_MONEY", "PLAYER_LOGOUT" }) do pcall(ev.RegisterEvent, ev, e) end
ev:SetScript("OnEvent", function(_, event) pcall(GO.note, event) end)
