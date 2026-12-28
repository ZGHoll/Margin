-- Margin Tools: crafts done for other players (Margin Certified, its first part; Zach's idea, 12/27/2026). When a craft
-- request ends in a trade, both sides remember it: the crafter as a craft done, the one who asked as a craft received,
-- with one question, once: was everything as agreed?
--  * Only trades between two people with a craft request between them. Every other trade is looked at and forgotten.
--  * A trade counts when the game says it's complete, or when both bags' counts say so; never because both accepted.
--  * Someone who took the materials and never handed anything over is asked about too, two hours later.
--  * It all stays on this PC: nothing here is sent or uploaded.
-- Kept in gold.crafted: made and got = { { ask, who, me, at, n = { [item] = how many } }, ... } (got also: need, mats, due,
-- asked, ans = "good" | "problem"), kept = requests over for the page but maybe not yet for the trade (a day at most).

local MC = {}
MarginCrafters = MC
local RQ, HB, HR, CD, IT = MarginRequests, MarginHub, MarginHubRaid, MarginCooldowns, MarginItems
local text = HB.text
local MOST, DAY, LATE, SLOTS = 500, 86400, 7200, 6   -- crafts kept, how long a request can still be traded for, when a trade that never came is asked about, slots that change hands (the 7th only shows an item)
local ORANGE = "|cffe8a35c"
local function gdb() return MarginGold and MarginGold.db and MarginGold.db() end
local function now() return GetServerTime and GetServerTime() or time() end
local function hidden(v) return issecretvalue and issecretvalue(v) end
local function me() return MarginParty.nameOf("player") end
local function say(t) DEFAULT_CHAT_FRAME:AddMessage(MarginUI.S.gold .. "Margin Tools|r: " .. t) end
local function itemName(id) return HR.info(id)[1] end
local function have(id) return (C_Item and C_Item.GetItemCount and C_Item.GetItemCount(id)) or (GetItemCount and GetItemCount(id)) or 0 end

local function store()
  local d = gdb()
  if not d then return { made = {}, got = {}, kept = {} } end
  d.crafted = type(d.crafted) == "table" and d.crafted or {}
  for _, k in ipairs({ "made", "got", "kept" }) do d.crafted[k] = type(d.crafted[k]) == "table" and d.crafted[k] or {} end
  return d.crafted
end
local function find(list, ask, who)
  for i = #list, 1, -1 do if list[i].ask == ask and RQ.sameName(list[i].who, who) then return list[i] end end
end
local function add(list, r)
  list[#list + 1] = r
  while #list > MOST do table.remove(list, 1) end
  return r
end
-- A request that left the page (done, taken back, replaced) can still be traded for: remembered for a day.
-- own: it was yours; otherwise only one you said yes to.
function MC.keep(e, own)
  if type(e) ~= "table" or type(e.items) ~= "table" or e.test or not (own or e.yes) then return end
  local k = store().kept
  for i = #k, 1, -1 do if now() - (k[i].e.at or 0) > DAY or k[i].e == e then table.remove(k, i) end end
  k[#k + 1] = { e = e, own = own and true or nil }
  while #k > 20 do table.remove(k, 1) end
end

-- ---------------------------------------------------------------- what a trade changed hands
local open, closing, last
local function side(info, link, idAt)
  local out = {}
  if not info then return out end
  for i = 1, SLOTS do
    local r = { pcall(info, i) }   -- name, texture, how many, ...
    local id, n = r[idAt + 1], r[4]
    if r[1] and not hidden(id) and not hidden(n) then
      if type(id) ~= "number" and link then
        local ok, l = pcall(link, i)
        id = ok and not hidden(l) and type(l) == "string" and tonumber(l:match("item:(%d+)")) or nil
      end
      if type(id) == "number" and id > 0 then out[id] = (out[id] or 0) + math.max(1, tonumber(n) or 1) end
    end
  end
  return out
end
-- Each time someone accepts: what's in the window, and how many of each you have. (The window is empty once it closes.)
local function agree(t)
  t.gave, t.got, t.had = side(GetTradePlayerItemInfo, GetTradePlayerItemLink, 8), side(GetTradeTargetItemInfo, GetTradeTargetItemLink, 7), {}
  for _, l in ipairs({ t.gave, t.got }) do for id in pairs(l) do t.had[id] = have(id) end end
end
local function bagsAgree(t)
  local any = false
  for id, before in pairs(t.had) do
    local change = (t.got[id] or 0) - (t.gave[id] or 0)
    if change ~= 0 then
      if have(id) ~= before + change then return false end
      any = true
    end
  end
  return any
end

-- You made it: counted on the request it was for.
local function crafter(t)
  local function take(e)
    if e.test or not RQ.sameName(e.who, t.who) then return false end   -- (any of your characters can hand it over)
    local r
    for _, x in ipairs(e.items) do
      local n = t.gave[x[1]]
      if n then
        r = r or find(store().made, e.id, t.who) or add(store().made, { ask = e.id, who = t.who, me = me(), n = {} })
        r.at = now()
        r.n[x[1]] = (r.n[x[1]] or 0) + n
      end
    end
    return r ~= nil
  end
  for _, e in pairs(RQ.asks()) do if take(e) then return true end end
  local k = store().kept
  for i = #k, 1, -1 do if not k[i].own and now() - (k[i].e.at or 0) <= DAY and take(k[i].e) then return true end end
end
-- You got it (or handed over the materials for it).
local function canMake(o, id, who)
  for _, n in ipairs(type(o.by) == "table" and type(o.by[id]) == "table" and o.by[id] or {}) do if RQ.sameName(n, who) then return true end end
  return false
end
local function buyer(t)
  local function take(o)
    local knows = false
    for _, x in ipairs(o.items) do knows = knows or canMake(o, x[1], t.who) end
    for name in pairs(RQ.folk) do knows = knows or RQ.sameName(name, t.who) end
    if not knows then return false end   -- (a friend who happened to have one isn't a crafter)
    local r = find(store().got, o.id, t.who)
    local got, gave = false, false
    for _, x in ipairs(o.items) do
      local n = t.got[x[1]]
      if n then
        r = r or add(store().got, { ask = o.id, who = t.who, me = me(), n = {} })
        r.n[x[1]] = (r.n[x[1]] or 0) + n
        got = true
      end
    end
    if not got then
      for _, m in ipairs((RQ.materials(o.items))) do
        if t.gave[m[1]] then
          r = r or add(store().got, { ask = o.id, who = t.who, me = me(), n = {} })
          r.mats, gave = true, true
        end
      end
    end
    if not got and not gave then return false end
    r.at = now()
    -- everything they can make is here: ask now. Otherwise in a while: more may be on its way
    local all = got
    for _, x in ipairs(o.items) do
      if canMake(o, x[1], t.who) then
        local n = 0
        for _, g in ipairs(store().got) do if g.ask == o.id then n = n + (g.n[x[1]] or 0) end end
        all = all and n >= x[2]
      end
    end
    r.due = all and now() or now() + LATE
    return true
  end
  local o = RQ.mine()
  if o and take(o) then return true end
  local k = store().kept
  for i = #k, 1, -1 do local e = k[i].e if k[i].own and e.me == me() and now() - (e.at or 0) <= DAY and take(e) then return true end end
end
local function finish(t)
  if t.over then return end
  t.over = true
  if not RQ.on() then return end
  t.made, t.bought = crafter(t), buyer(t)
  if t.made or t.bought then
    if HB.shown and HB.shown() then HB.refresh() end
    C_Timer.After(1, function() pcall(MC.check) end)
  end
end
local function settle(t)
  t.bags = bagsAgree(t)
  if t.said or t.bags then finish(t) end
end
local function complete(kind, words)   -- "Trade complete.", in any language
  if hidden(kind) or hidden(words) then return false end
  if words ~= nil and words == _G.ERR_TRADE_COMPLETE then return true end
  local ok, name = pcall(function() return GetGameMessageInfo and GetGameMessageInfo(kind) end)
  return ok and not hidden(name) and name == "ERR_TRADE_COMPLETE"
end

-- ---------------------------------------------------------------- the one question
local toast
local function several(r)   -- "your 2 Flask of the Titans", "your 5 items"
  local id, kinds = nil, 0
  for k in pairs(r.n) do kinds = kinds + 1 if not id or k < id then id = k end end
  if kinds == 1 then return r.n[id] .. " " .. itemName(id), id end
  local all = 0
  for _, n in pairs(r.n) do all = all + n end
  return kinds .. " items", id
end
local function build()
  local W = 340
  local f = CD.buildToast("MarginToolsCraftDone", W, "CRAFT DONE")
  f:SetScript("OnMouseUp", nil)   -- (a click beside the buttons isn't an answer)
  f.icon = f:CreateTexture(nil, "ARTWORK")
  f.icon:SetSize(30, 30)
  f.icon:SetPoint("TOPLEFT", 12, -32)
  f.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  f.text:Hide()
  f.line = text(f, 13, "white")
  f.line:SetWidth(W - 64)
  f.line:SetWordWrap(true)
  f.line:SetPoint("TOPLEFT", 52, -31)
  f.sub = text(f, 12, "grey")
  f.sub:SetPoint("TOPLEFT", f.line, "BOTTOMLEFT", 0, -4)
  f.r = false
  local function answer(a)
    return function()
      local r = f.r
      f.r = false
      f.dismiss()
      if not r then return end
      r.ans = a
      if a == "problem" and not r.test then say("noted, only on this PC. You'll see it beside " .. r.who .. "'s name when you ask for crafts.") end
      if RQ.windowDraw then RQ.windowDraw() end
    end
  end
  f.good = HB.button(f, "All good", answer("good"))
  f.good:SetPoint("BOTTOMLEFT", 12, 12)
  f.bad = HB.button(f, "Problem", answer("problem"))
  MarginUI.after(f.bad, f.good)
  f:HookScript("OnHide", function() f.r = false C_Timer.After(1, function() pcall(MC.check) end) end)
  return f
end
local function ask(r)
  toast = toast or build()
  local f = toast
  f.r, r.asked = r, true
  local got = next(r.n) ~= nil
  local what, id = several(r)
  f.title:SetText(got and "CRAFT DONE" or "YOUR MATERIALS")
  f.icon:SetShown(got)
  if id then f.icon:SetTexture(IT.iconFor(id, itemName(id))) end
  f.line:SetPoint("TOPLEFT", got and 52 or 12, -31)
  f.line:SetWidth(340 - (got and 64 or 28))
  local line = got and (r.who .. " made your " .. what) or (r.who .. " has your materials")
  MarginUI.setText(f.line, line)
  MarginUI.setText(f.sub, got and "Was everything as agreed?" or "Did you get your items?")
  local lines = HB.wide(line, 13) > 340 - (got and 70 or 34) and 2 or 1
  CD.showToast(f, 31 + math.max(30, lines * 16 + 18) + 12 + 26 + 12)
end
-- The next craft to ask about, oldest first: never in a fight or a dungeon, never twice.
function MC.check()
  if not RQ.on() or RQ.busy() or toast and toast:IsShown() then return end
  for _, r in ipairs(store().got) do
    if not r.asked and r.due and r.due <= now() then ask(r) return end
  end
end

-- ---------------------------------------------------------------- what it comes to
-- How many crafts you did, for how many players, and when the last one was (all your characters together).
function MC.record()
  local n, people, seen, at = 0, 0, {}, nil
  for _, r in ipairs(store().made) do
    n = n + 1
    if not seen[r.who] then seen[r.who] = true people = people + 1 end
    at = math.max(at or 0, r.at or 0)
  end
  return n, people, at
end
-- How it went between you and a crafter: "made 2 for you", or when there was a problem. nil: nothing yet.
function MC.with(name)
  local n, bad = 0, nil
  for _, r in ipairs(store().got) do
    if RQ.sameName(r.who, name) then
      if r.ans == "problem" then bad = math.max(bad or 0, r.at or 0) elseif next(r.n) then n = n + 1 end
    end
  end
  if bad then return ORANGE .. "problem on " .. MarginUI.dateText(bad) .. "|r" end
  return n > 0 and ("made " .. n .. " for you") or nil
end

-- ---------------------------------------------------------------- wiring
-- /margin crafts trade: what Margin saw of the last trade. /margin crafts trade test: a pretend question.
function MC.command(rest)
  if rest:find("test") then
    if RQ.busy() then say("the question shows outside of fights and dungeons.") return end
    if toast and toast:IsShown() then return end
    ask({ who = "Test Player", at = now(), n = { [13510] = 2 }, test = true })
    return
  end
  if not last then say("no trade seen since you logged in.") return end
  local function list(l) local t = {} for id, n in pairs(l or {}) do t[#t + 1] = n .. " " .. itemName(id) end table.sort(t) return #t > 0 and table.concat(t, ", ") or "nothing" end
  say("last trade: " .. (last.who or "no name") .. ". You gave " .. list(last.gave) .. ", you got " .. list(last.got) .. ".")
  say("the game said it's complete: " .. (last.said and "yes" or "no") .. ". Your bags agree: " .. (last.bags and "yes" or "no") .. ". Counted: "
    .. (last.made and "a craft you did" or last.bought and "a craft for you" or "no, there was no craft request for it") .. ".")
end
local ev = CreateFrame("Frame")
for _, e in ipairs({ "TRADE_SHOW", "TRADE_ACCEPT_UPDATE", "TRADE_CLOSED", "UI_INFO_MESSAGE", "PLAYER_LOGIN", "PLAYER_REGEN_ENABLED", "PLAYER_ENTERING_WORLD" }) do pcall(ev.RegisterEvent, ev, e) end
ev:SetScript("OnEvent", function(_, event, a1, a2)
  if event == "UI_INFO_MESSAGE" then
    local t = open or closing
    if not t or t.over or not t.gave or not complete(a1, a2) then return end
    t.said = true
    if t == closing then finish(t) end   -- (still open: when it closes)
  elseif event == "TRADE_SHOW" then
    if not RQ.on() then return end
    open = { who = MarginParty.nameOf("NPC") }
  elseif event == "TRADE_ACCEPT_UPDATE" then
    if not open or hidden(a1) or hidden(a2) then return end
    if a1 == 1 or a2 == 1 then
      open.who = open.who or MarginParty.nameOf("NPC")
      agree(open)
    end
  elseif event == "TRADE_CLOSED" then
    local t = open
    if not t then return end   -- (it can come twice)
    open, closing, last = nil, t, t
    if not (t.gave and t.who) then t.over = true return end
    C_Timer.After(2, function() settle(t) if closing == t then closing = nil end end)   -- (the bags need a moment)
  elseif event == "PLAYER_LOGIN" then
    C_Timer.After(40, function() pcall(MC.check) end)
  else
    local d = gdb()
    if d and type(d.crafted) == "table" then C_Timer.After(5, function() pcall(MC.check) end) end
  end
end)
