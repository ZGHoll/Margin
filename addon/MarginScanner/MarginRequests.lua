-- Margin Tools 2.0: craft requests (Zach's idea, 12/22/2026). Ask your guild or party to craft something from your raid
-- list; players whose characters know the recipe get an alert like the cooldown one, a little larger, with a soft blip.
--  * Player to player over the game's own addon channel: nothing of it is ever uploaded, and it works only while you're
--    both online. A crafter who logs in later is told then, while the one asking is still on.
--  * Only an ask from your guild or party, only for something one of your characters can make, one ask per person.
--  * Never in combat, a dungeon or a raid: it waits until you're out.
--  * Off: Settings > Professions > Craft requests (nothing is shown, and nobody hears what you can make).
-- Messages (prefix MarginCraft): "1;A;<ask>;<h|p>;<item>x<n>,..." asks (h: has the materials, p: pays for yours),
-- "1;Q;<item>,..." who can make these? and "1;K;<profession>:<level>:<item>+<item>,..." what my characters can,
-- "1;Y;<ask>;<item>,..." I can make these, "1;X;<ask>" taken back, "1;S;<name>#<ask>,..." still wanted?, "1;H" just logged in, any asks?
-- Kept in gold.req: out (your ask), inb (the ones you got). gold.recipes[character][profession]: what each can make,
-- gold.profLevel the same way: its level when last opened.

local RQ = {}
MarginRequests = RQ
local HB, HR = MarginHub, MarginHubRaid
local CD, IT = MarginCooldowns, MarginItems
local text, coins, S = HB.text, HB.coins, HB.S
local PREFIX, V = "MarginCraft", "1"
local MOST, KEPT, HOLD, INBOX = 8, 86400, 120, 20   -- items an ask, how long one lasts, seconds between asks, asks kept
local GREEN = "|cff72d68f"
local function grey(t) return S("grey") .. t .. "|r" end
local function set(f, t) MarginUI.setText(f, t) end
local function gdb() return MarginGold and MarginGold.db and MarginGold.db() end
local function now() return GetServerTime and GetServerTime() or time() end
local function hidden(v) return issecretvalue and issecretvalue(v) end
local function me() return MarginParty.nameOf("player") end
local function who() return MarginBags and MarginBags.who and MarginBags.who() or "?" end
local function say(t) DEFAULT_CHAT_FRAME:AddMessage(MarginUI.S.gold .. "Margin Tools|r: " .. t) end
local function itemName(id) return HR.info(id)[1] end
local function redraw() if HB.shown and HB.shown() then HB.refresh() end end

local function store()
  local d = gdb()
  if not d then return { inb = {} } end
  d.req = type(d.req) == "table" and d.req or {}
  d.req.inb = type(d.req.inb) == "table" and d.req.inb or {}
  return d.req
end
function RQ.on() local d = gdb() return MarginUI.on("craft") and not (d and d.craftAsk == false) end

-- ---------------------------------------------------------------- what your characters can make
-- Read when you open a profession (MarginProfession has just been through its recipes): "made=many:item*n+item*n|..."
function RQ.learn(prof, byMade, level)
  local d = gdb()
  if not (d and byMade and next(byMade)) then return end
  d.recipes = type(d.recipes) == "table" and d.recipes or {}
  local mine = type(d.recipes[who()]) == "table" and d.recipes[who()] or {}
  d.recipes[who()] = mine
  local out = {}
  for made, r in pairs(byMade) do
    local mats = {}
    for _, g in ipairs(r.reagents or {}) do mats[#mats + 1] = g.id .. "*" .. g.qty end
    out[#out + 1] = made .. "=" .. (r.qty or 1) .. ":" .. table.concat(mats, "+")
  end
  table.sort(out)
  mine[prof or "?"] = table.concat(out, "|")
  d.profLevel = type(d.profLevel) == "table" and d.profLevel or {}
  d.profLevel[who()] = type(d.profLevel[who()]) == "table" and d.profLevel[who()] or {}
  d.profLevel[who()][prof or "?"] = level and level > 0 and level or nil
end
-- { char (nil: this one), many, mats = { { id, n } } } for an item one of your characters can make, else nil.
function RQ.recipe(id)
  local d = gdb()
  local found
  for key, profs in pairs(d and type(d.recipes) == "table" and d.recipes or {}) do
    for _, line in pairs(type(profs) == "table" and profs or {}) do
      local many, mats = ("|" .. tostring(line)):match("|" .. id .. "=(%d+):([%d%*%+]*)")
      if many and (not found or key == who()) then
        found = { many = math.max(1, tonumber(many)), mats = {}, char = key ~= who() and (key:match("^(.-)%-") or key) or nil }
        for i, n in mats:gmatch("(%d+)%*(%d+)") do found.mats[#found.mats + 1] = { tonumber(i), tonumber(n) } end
      end
    end
  end
  return found
end
local function knowsAny()
  local d = gdb()
  return d and type(d.recipes) == "table" and next(d.recipes) ~= nil
end

-- ---------------------------------------------------------------- sending
local lastResult = "nothing sent yet"
local function send(body, channel)
  if channel == "GUILD" and not (IsInGuild and IsInGuild()) then return false end
  if channel == "PARTY" and ((GetNumGroupMembers and GetNumGroupMembers() or 0) < 2 or (IsInRaid and IsInRaid())) then return false end
  if not (C_ChatInfo and C_ChatInfo.SendAddonMessage) then return false end
  local ok, res = pcall(C_ChatInfo.SendAddonMessage, PREFIX, V .. ";" .. body, channel)
  local good = ok and (res == nil or res == true or res == 0)
  lastResult = good and "sent" or ("refused (" .. tostring(res) .. ")")
  return good
end
-- Who's online with Margin and can craft (Zach, 12/22/2026: "WHO can make what when you're going to request"). Asked
-- when the request window opens, once a minute at most; each one's own Margin answers. Kept until you log out.
-- An answer counts for 10 minutes, or until someone asked again doesn't answer (they logged off).
-- folk[name] = { chs = { [channel] = when }, profs = { { name, level, can = { [item] = when } } } }
local FRESH = 600
local folk, asked = {}, {}
local function forgetOld(ch, before)
  for name, e in pairs(folk) do
    if e.chs[ch] and e.chs[ch] < before then e.chs[ch] = nil end
    if not next(e.chs) then folk[name] = nil end
  end
end
RQ.folk = folk
function RQ.lookAround(items)
  local ids = {}
  for i, e in ipairs(items) do if i <= 10 then ids[i] = e[1] end end
  table.sort(ids)
  local body = table.concat(ids, ",")
  if body == "" then return end
  for ch, can in pairs(RQ.places()) do
    local last = asked[ch]
    if can and not (last and last.body == body and GetTime() - last.at < 60) and not (last and GetTime() - last.at < 10) then
      if send("Q;" .. body, ch) then
        local at = GetTime()
        asked[ch] = { at = at, body = body }
        -- (whoever answered these same items in the last minute doesn't repeat it)
        C_Timer.After(8, function() forgetOld(ch, at - 65) if RQ.windowDraw then RQ.windowDraw() end end)
      end
    end
  end
end
-- What your own characters can do, best match first: "Alchemy:300:4+9,Cooking:225:"
local function mySkills(list)
  local d, by = gdb(), {}
  for key, profs in pairs(d and type(d.recipes) == "table" and d.recipes or {}) do
    for prof, line in pairs(type(profs) == "table" and profs or {}) do
      local name = tostring(prof):gsub("[:;,|%+%c]", "")
      local lv = d.profLevel and type(d.profLevel[key]) == "table" and tonumber(d.profLevel[key][prof]) or 0
      local e = by[name] or { name = name, level = 0, can = {}, n = 0 }
      by[name] = e
      e.level = math.max(e.level, lv)
      for id in list:gmatch("%d+") do
        if not e.can[id] and ("|" .. tostring(line)):find("|" .. id .. "=", 1, true) then e.can[id] = true e.n = e.n + 1 end
      end
    end
  end
  local out = {}
  for _, e in pairs(by) do if e.name ~= "" then out[#out + 1] = e end end
  table.sort(out, function(a, b) if a.n ~= b.n then return a.n > b.n end if a.level ~= b.level then return a.level > b.level end return a.name < b.name end)
  local t, len = {}, 0
  for i = 1, math.min(4, #out) do
    local ids = {}
    for id in pairs(out[i].can) do ids[#ids + 1] = id end
    table.sort(ids)
    local s = out[i].name .. ":" .. out[i].level .. ":" .. table.concat(ids, "+")
    if len + #s < 230 then t[#t + 1] = s len = len + #s + 1 end
  end
  return table.concat(t, ",")
end
-- Everyone in the channel hears an answer and keeps it, so the same question isn't answered twice in a minute, and one
-- player never answers more than 6 times a minute. Those who can't make any of it answer later: in a big guild the
-- useful answers come first and they don't all come at once.
local said, times = {}, {}
local function gotQ(channel, list)
  local t, key = GetTime(), channel .. list
  if said[key] and t - said[key] < 60 then return end
  while times[1] and t - times[1] > 60 do table.remove(times, 1) end
  if #times >= 6 then return end
  local mine = mySkills(list)
  if mine == "" then return end
  said[key] = t
  times[#times + 1] = t
  C_Timer.After(mine:find(":%d+:%d") and math.random() * 2 or 2 + math.random() * 4, function() send("K;" .. mine, channel) end)
end
local function gotK(sender, channel, list)
  local t = GetTime()
  local e = { chs = { [channel] = t }, profs = {} }
  for prof, lv, ids in list:gmatch("([^:;,|%c]+):(%d+):([%d%+]*)") do
    if #e.profs < 4 then
      local p = { name = prof:sub(1, 24), level = math.min(999, tonumber(lv)), can = {} }
      for id in ids:gmatch("%d+") do p.can[tonumber(id)] = t end
      e.profs[#e.profs + 1] = p
    end
  end
  if #e.profs == 0 then return end
  local old, n = folk[sender], 0
  for _ in pairs(folk) do n = n + 1 end
  if not old and n >= 200 then return end
  if old then   -- what they said a moment ago about other items still holds
    for ch, at in pairs(old.chs) do e.chs[ch] = e.chs[ch] or at end
    for _, p in ipairs(e.profs) do for _, o in ipairs(old.profs) do if o.name == p.name then
      for id, at in pairs(o.can) do if t - at < FRESH then p.can[id] = p.can[id] or at end end
    end end end
  end
  folk[sender] = e
  if RQ.windowDraw then RQ.windowDraw() end
end
-- For a set of items: people who can craft, most of them first. { name, prof, level, n }, and by item { names }.
function RQ.crafters(items, ch)   -- ch: only people on that channel
  local out, by, t = {}, {}, GetTime()
  forgetOld("GUILD", t - FRESH)
  forgetOld("PARTY", t - FRESH)
  for name, e in pairs(folk) do if not ch or e.chs[ch] then
    local best, bestN, any = nil, 0, {}
    for _, p in ipairs(e.profs) do
      local n = 0
      for _, x in ipairs(items) do if p.can[x[1]] then n = n + 1 any[x[1]] = true end end
      if not best or n > bestN then best, bestN = p, n end
    end
    local all = 0
    for id in pairs(any) do all = all + 1 by[id] = by[id] or {} table.insert(by[id], name) end
    out[#out + 1] = { name = name, prof = best.name, level = best.level, n = all }
  end end
  for _, l in pairs(by) do table.sort(l) end
  table.sort(out, function(a, b) if a.n ~= b.n then return a.n > b.n end if a.level ~= b.level then return a.level > b.level end return a.name < b.name end)
  return out, by
end
function RQ.places()   -- where you can ask now
  return { GUILD = IsInGuild and IsInGuild() and true or false,
    PARTY = (GetNumGroupMembers and GetNumGroupMembers() or 0) >= 2 and not (IsInRaid and IsInRaid()) }
end
-- Your own ask, while it lasts and on the character that made it.
function RQ.mine()
  local o = store().out
  if type(o) ~= "table" then return nil end
  if now() - (o.at or 0) > KEPT then store().out = nil return nil end
  return o.me == me() and o or nil
end
local lastTold = -999
local function tell(o)
  lastTold = GetTime()
  local items = {}
  for _, e in ipairs(o.items) do items[#items + 1] = e[1] .. "x" .. e[2] end
  return send("A;" .. o.id .. ";" .. o.mats .. ";" .. table.concat(items, ","), o.ch)
end
-- Someone just came online or joined the party: said again for them, once for everyone who did, a minute apart at most.
-- (Inside that minute it waits for its turn. Before 2.0.1 it was dropped, and they never heard.)
local telling = false
local function tellSoon()
  if telling then return end
  telling = true
  C_Timer.After(math.max(0, 60 - (GetTime() - lastTold)) + 2 + math.random() * 4, function()
    telling = false
    local o = RQ.on() and RQ.mine()
    if o then tell(o) end
  end)
end
-- items: { { id, n } }. True, or nil and why not.
function RQ.ask(items, channel, mats)
  local st, old = store(), RQ.mine()
  if #items == 0 then return nil, "Tick what you need first." end
  if #items > MOST then return nil, "Up to " .. MOST .. " items at a time." end
  if st.askedAt and now() - st.askedAt < HOLD and now() >= st.askedAt then
    return nil, "You can ask again in " .. math.max(1, math.ceil((HOLD - (now() - st.askedAt)) / 60)) .. " min."
  end
  local name = me()
  if not name then return nil, "The game hasn't said your name yet. Try again." end
  local o = { id = math.random(100000, 999999), at = now(), me = name, ch = channel, mats = mats == "p" and "p" or "h", items = {}, by = {} }
  for i, e in ipairs(items) do o.items[i] = { e[1], e[2] } end
  if not tell(o) then return nil, "The game didn't let that through. Try again outside a dungeon." end
  if old then send("X;" .. old.id, old.ch) end   -- (a new ask replaces it on their side anyway)
  st.out, st.askedAt = o, now()
  redraw()
  return true
end
-- A takeback the game refused (a boss fight, say) is said again when it can be.
local function takeBack(o)
  local st = store()
  st.back = not send("X;" .. o.id, o.ch) and { id = o.id, ch = o.ch, me = o.me, at = now() } or nil
end
function RQ.again()
  local b = store().back
  if type(b) ~= "table" then return end
  if now() - (b.at or 0) > KEPT then store().back = nil return end
  if b.me == me() and send("X;" .. b.id, b.ch) then store().back = nil end
end
-- Taken back while a crafter was offline: they'd never hear. So it's said once more each time you log in, for as long as
-- they could still have it, and answered when they ask at their own login (RQ.check).
function RQ.sayGone()
  local st = store()
  for id, g in pairs(type(st.gone) == "table" and st.gone or {}) do
    if now() - (g.at or 0) > KEPT then st.gone[id] = nil elseif g.me == me() then send("X;" .. id, g.ch) end
  end
end
function RQ.cancel()
  local o = RQ.mine()
  if o then
    takeBack(o)
    local st = store()
    st.gone = type(st.gone) == "table" and st.gone or {}
    st.gone[o.id] = { ch = o.ch, me = o.me, at = now() }
  end
  store().out = nil
  redraw()
end
local function guild() return GetGuildInfo and GetGuildInfo("player") or nil end
-- Whether this character can still answer: in the guild it was asked in, or the character whose party it was.
function RQ.reach(e)
  if e.ch == "GUILD" then return e.guild == nil or e.guild == guild() end
  return e.me == nil or e.me == me()
end
local function sendYes(e)
  local ids = {}
  for _, x in ipairs(e.items) do ids[#ids + 1] = x[1] end
  return RQ.reach(e) and send("Y;" .. e.id .. ";" .. table.concat(ids, ","), e.ch)
end
-- At login: are the ones on your list still wanted? Only whoever asked answers, and only when it isn't.
function RQ.check()
  local by = {}
  for _, e in pairs(store().inb) do if RQ.reach(e) then
    local l, one = by[e.ch] or {}, e.who .. "#" .. e.id
    by[e.ch] = l
    if #l > 0 and #l[#l] + #one < 230 then l[#l] = l[#l] .. "," .. one else l[#l + 1] = one end
  end end
  for ch, l in pairs(by) do for _, line in ipairs(l) do send("S;" .. line, ch) end end
end
local saidGone = {}
local function gotS(channel, list)
  for name, id in list:gmatch("([^,#]+)#(%d+)") do
    id = tonumber(id)
    local o = RQ.mine()
    if name == me() and not (o and o.id == id) and GetTime() - (saidGone[id] or -999) > 30 then
      saidGone[id] = GetTime()
      C_Timer.After(1 + math.random() * 2, function() send("X;" .. id, channel) end)
    end
  end
end
function RQ.answer(key)
  local e = store().inb[key]
  if not e then return end
  if sendYes(e) then e.yes = true
  else say("the game didn't let that through. Whisper " .. e.who .. " instead, or try again outside a dungeon.") end
  redraw()
end
-- Removed stays removed, however often they say it again (as long as an ask lasts).
function RQ.drop(key)
  local st = store()
  st.inb[key] = nil
  st.no = type(st.no) == "table" and st.no or {}
  for k, at in pairs(st.no) do if now() - at > KEPT then st.no[k] = nil end end
  st.no[key] = now()
  redraw()
end
function RQ.whisper(name)
  local f = (ChatFrameUtil and ChatFrameUtil.SendTell) or ChatFrame_SendTell
  if f then pcall(f, name) end
end
-- What you said yes to, onto your shopping list: its materials to buy (when they pay for yours) and the craft itself.
function RQ.toCrafts(key)
  local e = store().inb[key]
  if not e or not MarginShop then return end
  local make, buy = {}, {}
  for _, x in ipairs(e.items) do
    local r = RQ.recipe(x[1])
    if r then
      local crafts = math.ceil(x[2] / r.many)
      make[#make + 1] = { x[1], crafts }
      if e.mats == "p" then for _, m in ipairs(r.mats) do buy[#buy + 1] = { m[1], m[2] * crafts } end end
    end
  end
  if #make == 0 then return end
  MarginShop.addTable({ make = make, buy = buy })
  e.added = true
  redraw()
end
-- What the materials come to at your market, or nil when one has no price.
function RQ.cost(items)
  local sum = 0
  for _, x in ipairs(items) do
    local r = RQ.recipe(x[1])
    for _, m in ipairs(r and r.mats or {}) do
      local u = MarginAuction.normal(m[1]) or (MarginProfession and MarginProfession.vendorPrice(m[1]))
      if not u or u == 0 then return nil end
      sum = sum + u * m[2] * math.ceil(x[2] / r.many)
    end
  end
  return sum > 0 and sum or nil
end
-- The asks you have, newest first; waiting: the ones you haven't answered.
function RQ.inbox()
  local out, waiting, st = {}, 0, store()
  for k, e in pairs(st.inb) do
    if type(e) ~= "table" or type(e.items) ~= "table" or now() - (e.at or 0) > KEPT then st.inb[k] = nil
    else
      out[#out + 1] = { key = k, e = e }
      if not e.yes then waiting = waiting + 1 end
    end
  end
  table.sort(out, function(a, b) if a.e.at ~= b.e.at then return a.e.at > b.e.at end return a.key < b.key end)
  return out, waiting
end
local function listText(items, most)
  local t = {}
  for i = 1, math.min(#items, most or 2) do t[i] = items[i][2] .. " " .. itemName(items[i][1]) end
  return table.concat(t, ", ") .. (#items > #t and (" and " .. (#items - #t) .. " more") or "")
end
RQ.listText = listText

-- ---------------------------------------------------------------- the alert
local SOUND = "Interface\\AddOns\\MarginScanner\\Media\\Craft.ogg"   -- our own (tools/craft_sound.py)
local function blip()
  local d = gdb()
  if d and d.craftBlip == false then return end
  if PlaySoundFile then pcall(PlaySoundFile, SOUND, "SFX") end
end
local queue, alert = {}, nil
local function busy()
  if InCombatLockdown and InCombatLockdown() then return true end
  return IsInInstance and IsInInstance() and true or false
end
local AW = 340   -- (the cooldown alert is 260)
local function buildAlert()
  local f = CD.buildToast("MarginToolsCraftAlert", AW, "CRAFT REQUEST")
  f.icon = f:CreateTexture(nil, "ARTWORK")
  f.icon:SetSize(30, 30)
  f.icon:SetPoint("TOPLEFT", 12, -32)
  f.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  f.text:ClearAllPoints()
  f.text:Hide()
  f.line = text(f, 13, "white")
  f.line:SetPoint("TOPLEFT", 52, -31)
  f.line:SetWidth(AW - 64)
  f.line:SetWordWrap(true)
  f.sub = text(f, 12, "grey")
  f.sub:SetPoint("TOPLEFT", f.line, "BOTTOMLEFT", 0, -4)
  f.sub:SetWidth(AW - 64)
  f.yes = HB.button(f, "I can make it", function() local a = f.act f.dismiss() if a then a() end end, true)
  f.yes:SetPoint("BOTTOMLEFT", 12, 12)
  f.no = HB.button(f, "Not now", function() f.dismiss() end)
  MarginUI.after(f.no, f.yes)
  f.act = false
  f:HookScript("OnHide", function() if RQ.flush then RQ.flush() end end)
  return f
end
-- One at a time: the next shows when this one is gone. It stays up until you dismiss it, like the cooldown one.
function RQ.flush()
  if #queue == 0 or busy() or (alert and alert:IsShown()) then return end
  local q = table.remove(queue, 1)
  local e = q.key and store().inb[q.key]
  if q.key and not e then return RQ.flush() end   -- taken back meanwhile
  if e then e.seen = type(e.seen) == "table" and e.seen or {} e.seen[who()] = true end
  alert = alert or buildAlert()
  local f = alert
  f.key = q.key or false
  f.title:SetText(q.title)
  f.icon:SetTexture(IT.iconFor(q.icon, itemName(q.icon)))
  set(f.line, q.line)
  set(f.sub, q.sub)
  set(f.yes.text, q.yes)
  MarginUI.refit(f.yes)
  set(f.no.text, q.no)
  MarginUI.refit(f.no)
  f.act = q.act
  local lines = HB.wide(q.line, 13) > AW - 70 and 2 or 1   -- (a line wraps a little before its edge)
  CD.showToast(f, 31 + math.max(30, math.max(f.line:GetStringHeight() or 0, lines * 16) + 4 + 14) + 12 + 26 + 12)
  blip()
  if q.say then say(q.say) end
end
local function notify(q)
  queue[#queue + 1] = q
  if #queue > 5 then table.remove(queue, 1) end
  RQ.flush()
end

-- ---------------------------------------------------------------- receiving
local alerted = {}   -- when each person last raised an alert (one a minute at most)
local function readItems(t)
  local out, seen = {}, {}
  for id, n in tostring(t):gmatch("(%d+)x(%d+)") do
    id, n = tonumber(id), tonumber(n)
    if id > 0 and id < 10000000 and n > 0 and not seen[id] and #out < MOST then seen[id] = true out[#out + 1] = { id, math.min(999, n) } end
  end
  return out
end
-- Which of your other characters makes it (nil: this one). Asked for when it's shown: it depends on who you're on.
local function maker(items)
  for _, x in ipairs(items) do
    local r = RQ.recipe(x[1])
    if r and r.char then return r.char end
  end
end
RQ.maker = maker
-- An ask you haven't answered shows once on each of your characters that can answer it (a player saw one on an alt,
-- then nothing on the main, 12/22/2026). more: how many others wait beside it.
local function raise(key, e, more)
  if e.yes or not RQ.reach(e) or type(e.seen) == "table" and e.seen[who()] then return end
  if alert and alert:IsShown() and alert.key == key then return end
  for _, q in ipairs(queue) do if q.key == key then return end end
  local alt = maker(e.items)
  local sub = (e.mats == "h" and "Has the materials." or "Pays for your materials.") .. " " .. (alt and ("Your " .. alt .. " can make it.") or "You can make it.")
  notify({ key = key, title = "CRAFT REQUEST", icon = e.items[1][1], line = e.who .. " needs " .. listText(e.items, 1), sub = sub,
    yes = "I can make it", no = "Not now", act = function() RQ.answer(key) end,
    say = e.who .. " needs " .. listText(e.items) .. ". It's under Crafting > Requests" .. (more and more > 0 and (", with " .. more .. " more") or "") .. "." })
end
-- At login: the newest one this character hasn't shown yet, never a row of them.
function RQ.remind()
  if not RQ.on() then return end
  local new = {}
  for _, x in ipairs((RQ.inbox())) do
    local e = x.e
    if not e.yes and RQ.reach(e) and not (type(e.seen) == "table" and e.seen[who()]) then new[#new + 1] = x end
  end
  if #new == 0 then return end
  for i = 2, #new do
    local e = new[i].e
    e.seen = type(e.seen) == "table" and e.seen or {}
    e.seen[who()] = true
  end
  raise(new[1].key, new[1].e, #new - 1)
end
local function gotAsk(sender, channel, id, mats, list)
  local st, items = store(), {}
  for _, x in ipairs(readItems(list)) do if RQ.recipe(x[1]) then items[#items + 1] = x end end
  local key, before, gone = sender .. "#" .. id, nil, {}
  for k, e in pairs(st.inb) do
    if e.who == sender then if k == key then before = e else st.inb[k] = nil gone[k] = true end end
  end
  -- their old ask still on screen or waiting its turn: this one takes its place
  local up = alert and alert:IsShown() and gone[alert.key]
  for i = #queue, 1, -1 do if gone[queue[i].key] then up = true table.remove(queue, i) end end
  if alert and alert:IsShown() and gone[alert.key] then alert.act = false alert.dismiss() end
  if #items == 0 or type(st.no) == "table" and st.no[key] and now() - st.no[key] < KEPT then return end
  if before then   -- told again (they or you just logged in): your yes again too, they may have missed it
    before.at = now()
    if before.yes then C_Timer.After(1 + math.random() * 3, function() sendYes(before) end) else raise(key, before) end
    return
  end
  local all = RQ.inbox()
  if #all >= INBOX then st.inb[all[#all].key] = nil end
  st.inb[key] = { who = sender, id = id, at = now(), ch = channel, mats = mats, items = items, me = me(), guild = channel == "GUILD" and guild() or nil }
  redraw()
  if not up and alerted[sender] and GetTime() - alerted[sender] < 60 then return end
  alerted[sender] = GetTime()
  raise(key, st.inb[key])
end
local function gotYes(sender, id, list)
  local o = RQ.mine()
  if not o or o.id ~= id then return end
  local new
  for x in list:gmatch("%d+") do
    x = tonumber(x)
    for _, e in ipairs(o.items) do
      if e[1] == x then
        local by = type(o.by[x]) == "table" and o.by[x] or {}
        local known = false
        for _, n in ipairs(by) do known = known or n == sender end
        if not known and #by < 5 then by[#by + 1] = sender new = new or e end
        o.by[x] = by
      end
    end
  end
  if not new then return end
  redraw()
  notify({ title = "CRAFT REQUEST", icon = new[1], line = sender .. " can make your " .. itemName(new[1]), sub = "Whisper them to set it up.",
    yes = "Whisper", no = "OK", act = function() RQ.whisper(sender) end })
end
function RQ.receive(prefix, msg, channel, sender)
  if hidden(prefix) or hidden(msg) or hidden(channel) or hidden(sender) then return end
  if prefix ~= PREFIX or (channel ~= "GUILD" and channel ~= "PARTY") or type(msg) ~= "string" or type(sender) ~= "string" then return end
  sender = sender:gsub("%-[^%- ]+$", ""):gsub('[;|"\\%c]', "")
  if sender == "" or sender == me() or not RQ.on() then return end
  local v, kind, rest = msg:match("^(%w+);(%u);?(.*)$")
  if v ~= V then return end
  if kind == "A" then
    local id, mats, list = rest:match("^(%d+);([hp]);([%dx,]+)$")
    if id then gotAsk(sender, channel, tonumber(id), mats, list) end
  elseif kind == "X" then
    local key = sender .. "#" .. (rest:match("^%d+$") or "")
    if alert and alert:IsShown() and alert.key == key then alert.act = false alert.dismiss() end
    if store().inb[key] then store().inb[key] = nil redraw() end
  elseif kind == "Y" then
    local id, list = rest:match("^(%d+);([%d,]+)$")
    if id then gotYes(sender, tonumber(id), list) end
  elseif kind == "S" then
    gotS(channel, rest)
  elseif kind == "Q" then
    if rest:find("^[%d,]+$") then gotQ(channel, rest) end
  elseif kind == "K" then
    gotK(sender, channel, rest)
  elseif kind == "H" then
    local o = RQ.mine()
    if o and o.ch == channel then tellSoon() end
  end
end
-- At login: professions this character no longer has go, and the levels are today's. Only when the game's list is there
-- and agrees with at least one we know, so a list that isn't loaded yet never wipes anything.
function RQ.tidy()
  local d = gdb()
  local mine = d and type(d.recipes) == "table" and d.recipes[who()]
  if not (type(mine) == "table" and GetProfessions and GetProfessionInfo) then return end
  local list, has, agree = { pcall(GetProfessions) }, {}, false
  for i = 2, 8 do
    if list[1] and list[i] then
      local ok, name, _, level = pcall(GetProfessionInfo, list[i])
      if ok and type(name) == "string" then has[name] = tonumber(level) or 0 agree = agree or mine[name] ~= nil end
    end
  end
  if not agree then return end
  local lv = type(d.profLevel) == "table" and type(d.profLevel[who()]) == "table" and d.profLevel[who()] or {}
  for prof in pairs(mine) do
    if not has[prof] then mine[prof], lv[prof] = nil, nil elseif has[prof] > 0 then lv[prof] = has[prof] end
  end
end
-- (A /reload isn't a login, so not again within 10 minutes; another character always is one.)
function RQ.hello()
  local st = store()
  if not RQ.on() then return end
  if not (st.login and st.loginBy == who() and now() - st.login < 600 and now() >= st.login) then
    st.login, st.loginBy = now(), who()
    RQ.sayGone()
    RQ.check()
  end
  if not knowsAny() then return end
  if st.hello and st.helloBy == who() and now() - st.hello < 600 and now() >= st.hello then return end
  if send("H", "GUILD") then st.hello, st.helloBy = now(), who() end
end

-- ---------------------------------------------------------------- asking: from the Raid page
local K = HR.kit
local asking
local function chip(f, label, onClick)
  local b = CreateFrame("Button", nil, f)
  b:SetHeight(24)
  b.fill = MarginUI.pill(b, false, true)   -- arrows, joined (Zach, 12/22/2026)
  b.text = text(b, 12, "grey")
  MarginUI.word(b, b.text)
  b.text:SetText(label)
  MarginUI.fit(b, b.text, 22, 40)
  b:SetScript("OnClick", function() MarginUI.click() onClick() end)
  MarginUI.press(b, b.text)
  function b.lit(on, can)
    MarginUI.paint(b.fill, on and "on" or "normal")
    if on then b.text:SetTextColor(1, 1, 1) else b.text:SetTextColor(MarginUI.rgb("grey")) end
    b:SetAlpha(can == false and 0.4 or 1)
  end
  return b
end
-- The same words for people without Margin.
function RQ.words(items, mats)
  local t = {}
  for i, e in ipairs(items) do t[i] = e[2] .. "x " .. itemName(e[1]) end
  return "Looking for a crafter: " .. table.concat(t, ", ") .. (mats == "h" and ". I have the materials." or ". I'll pay for your materials.")
end
local ASKROWS, FOLKROWS = 10, 4
function RQ.openAsk(spec)
  if not asking then
    local f = K.window("ASK FOR CRAFTS", 200)
    f.rows, f.want, f.mats, f.ch = {}, {}, "h", "GUILD"
    f.none = text(f, 12, "grey")
    f.none:SetPoint("TOPLEFT", 13, -36)
    f.none:SetText("Nothing on this list needs crafting: you have it all.")
    local function picked()
      local out = {}
      for _, e in ipairs(f.items) do if f.want[e[1]] then out[#out + 1] = e end end
      return out
    end
    local function pick(id) f.want[id] = not f.want[id] or nil f.why = false f.draw() end
    for i = 1, ASKROWS do
      local b = K.itemRow(f, 30 + (i - 1) * 26, pick)
      b.tick = HR.tickBox(b)
      b.tick:ClearAllPoints()
      b.tick:SetPoint("LEFT", 7, 0)
      b.tick:SetScript("OnClick", function() if b.id then MarginUI.click() pick(b.id) end end)
      b.icon:ClearAllPoints()
      b.icon:SetPoint("LEFT", 32, 0)
      b.left = 58
      b.name:SetPoint("LEFT", b.left, 0)
      f.rows[i] = b
    end
    -- who's on: a click whispers them and keeps them picked (f.sel, by name: the list can move), until the window opens again
    f.whoL = text(f, 10, "grey")
    MarginUI.sectionLabel(f.whoL, 10)
    f.whoL:SetText("ONLINE WITH MARGIN")
    f.whoMore = text(f, 11, "grey", "RIGHT")
    f.whoNone = text(f, 12, "grey")
    f.folk = {}
    for i = 1, FOLKROWS do
      local b = K.itemRow(f, 0, function(name) f.sel = name f.draw() RQ.whisper(name) end)
      b.fill = MarginUI.pill(b, false, true)   -- an arrow: brighter when picked, dimmer under the mouse
      function b.lit(hot) MarginUI.paint(b.fill, b.id and b.id == f.sel and "on" or hot and "normal" or "off") end
      b:SetScript("OnEnter", function() b.lit(true) end)
      b:SetScript("OnLeave", function() b.lit() end)
      b.value:SetPoint("RIGHT", -14, 0)
      b.icon:Hide()
      b.name:SetPoint("LEFT", 7, 0)
      MarginUI.press(b, b.name)
      f.folk[i] = b
    end
    f.askL = text(f, 12, "grey") f.askL:SetText("Ask")
    f.guild = chip(f, "Guild", function() f.ch = "GUILD" f.why = false f.draw() end)
    f.party = chip(f, "Party", function() f.ch = "PARTY" f.why = false f.draw() end)
    MarginUI.after(f.party, f.guild)
    f.matL = text(f, 12, "grey") f.matL:SetText("Materials")
    f.have = chip(f, "I have them", function() f.mats = "h" f.draw() end)
    f.pay = chip(f, "I'll pay for yours", function() f.mats = "p" f.draw() end)
    MarginUI.after(f.pay, f.have)
    f.note = K.note(f, 0)
    f.first, f.firstF = 1, 1
    f.rowsMore = text(f, 11, "grey", "RIGHT")
    for _, b in ipairs(f.rows) do
      b:EnableMouseWheel(true)
      b:SetScript("OnMouseWheel", function(_, d) f.first = f.first - d f.draw() end)
    end
    for _, b in ipairs(f.folk) do
      b:EnableMouseWheel(true)
      b:SetScript("OnMouseWheel", function(_, d) f.firstF = f.firstF - d f.draw() end)
    end
    f.go = HB.button(f, "Ask", function()
      local ok, why = RQ.ask(picked(), f.ch, f.mats)
      if ok then f:Hide() HB.open("requests") else f.why = why f.draw() end
    end, true)
    f.go:SetPoint("BOTTOMLEFT", 12, 12)
    f.words = HB.button(f, "Copy for Discord", function()
      local l = picked()
      if #l == 0 then f.why = "Tick what you need first." f.draw() return end
      HR.showCopy("COPY FOR DISCORD", RQ.words(l, f.mats), "Press Ctrl+C, then paste it anywhere: for people without Margin.")
    end)
    MarginUI.after(f.words, f.go)
    function f.draw()
      local n, can = #f.items, RQ.places()
      if not can[f.ch] then f.ch = can.GUILD and "GUILD" or can.PARTY and "PARTY" or f.ch end
      local people, by = RQ.crafters(f.items, f.ch)
      f.first = math.max(1, math.min(f.first, n - ASKROWS + 1))
      f.firstF = math.max(1, math.min(f.firstF, #people - FOLKROWS + 1))
      for i, b in ipairs(f.rows) do
        local e = f.items[f.first + i - 1]
        if e then
          local l = by[e[1]]
          K.paint(b, e[1], l and (GREEN .. l[1] .. (#l > 1 and (" +" .. (#l - 1)) or "") .. "|r") or "", e[2], 170)
          b.tick.mark:SetShown(f.want[e[1]] == true)
        else b.id = false b:Hide() end
      end
      f.none:SetShown(n == 0)
      local y = 30 + math.max(1, math.min(n, ASKROWS)) * 26 + 12
      set(f.rowsMore, n > ASKROWS and (f.first .. "-" .. (f.first + ASKROWS - 1) .. " of " .. n .. " \194\183 scroll") or "")
      f.rowsMore:ClearAllPoints() f.rowsMore:SetPoint("TOPRIGHT", -13, -y + 6)
      if n > ASKROWS then y = y + 14 end
      f.whoL:ClearAllPoints() f.whoL:SetPoint("TOPLEFT", 13, -y)
      f.whoMore:ClearAllPoints() f.whoMore:SetPoint("TOPRIGHT", -13, -y)
      y = y + 18
      local sel = false
      for _, w in ipairs(people) do sel = sel or w.name == f.sel end
      for i, b in ipairs(f.folk) do
        local w = people[f.firstF + i - 1]
        b:SetShown(w ~= nil)
        b.id = w and w.name or false
        b.lit(b:IsMouseOver())
        if w then
          b:ClearAllPoints()
          b:SetPoint("TOPLEFT", 6, -y - (i - 1) * 24) b:SetPoint("TOPRIGHT", -6, -y - (i - 1) * 24)
          set(b.name, w.name .. grey("  " .. w.prof .. (w.level > 0 and (" " .. w.level) or "")))
          set(b.value, w.n > 0 and (GREEN .. "can make " .. (w.n == n and n > 1 and "all of it" or w.n) .. "|r") or grey("none of these"))
        end
      end
      set(f.whoL, #people > 0 and "ONLINE WITH MARGIN, CLICK TO WHISPER" or "ONLINE WITH MARGIN")
      set(f.whoMore, #people > FOLKROWS and (f.firstF .. "-" .. (f.firstF + FOLKROWS - 1) .. " of " .. #people .. " \194\183 scroll") or "")
      set(f.whoNone, #people > 0 and "" or not (can.GUILD or can.PARTY) and "" or f.looking and "Looking..." or "No crafters with Margin online right now.")
      f.whoNone:ClearAllPoints() f.whoNone:SetPoint("TOPLEFT", 13, -y - 5)
      y = y + math.max(1, math.min(#people, FOLKROWS)) * 24 + 10
      f.askL:ClearAllPoints() f.askL:SetPoint("TOPLEFT", 13, -y - 5)
      f.guild:ClearAllPoints() f.guild:SetPoint("TOPLEFT", 82, -y)
      f.matL:ClearAllPoints() f.matL:SetPoint("TOPLEFT", 13, -y - 35)
      f.have:ClearAllPoints() f.have:SetPoint("TOPLEFT", 82, -y - 30)
      f.guild.lit(can[f.ch] and f.ch == "GUILD", can.GUILD)
      f.party.lit(can[f.ch] and f.ch == "PARTY", can.PARTY)
      f.have.lit(f.mats == "h")
      f.pay.lit(f.mats == "p")
      local any = can.GUILD or can.PARTY
      set(f.note, f.why or (not any and "Join a guild or party to ask here, or copy it for Discord.")
        or sel and ("Whispering " .. f.sel .. ".\nAsk still goes to everyone here who can make it.")
        or "Players here with Margin who know the recipe get it. They see your name and what you need.")
      f.note:ClearAllPoints()
      f.note:SetPoint("TOPLEFT", 13, -y - 62)
      f.go:SetAlpha(any and 1 or 0.4)
      f:SetHeight(y + 62 + 32 + 10 + 26 + 12)
    end
    asking = f
  end
  local f = asking
  f.items, f.why, f.first, f.firstF, f.sel = {}, false, 1, 1, nil
  for _, x in ipairs(HR.lines(spec)) do
    if x.on and not x.bound and x.short > 0 and x.it[5] ~= "rune" then f.items[#f.items + 1] = { x.id, x.short } end
  end
  local keep = {}
  for _, e in ipairs(f.items) do keep[e[1]] = f.want[e[1]] end
  f.want = keep
  RQ.lookAround(f.items)
  f.looking = next(folk) == nil
  RQ.windowDraw = function() if f:IsShown() then f.draw() end end
  C_Timer.After(7, function() f.looking = false RQ.windowDraw() end)
  f.draw()
  K.show(f)
  return f
end

-- ---------------------------------------------------------------- Crafting > Requests
local PW, PH, GAP = HB.PW, HB.PH, 10
local function ago(at)
  local m = math.max(0, math.floor((now() - at) / 60))
  return m < 1 and "just now" or m < 60 and (m .. " min ago") or (math.floor(m / 60) .. "h ago")
end
local IN_H, OUT_H = 44, 26
HB.add("crafting", { key = "requests", label = "Requests", show = function()
  return RQ.on() and (RQ.mine() ~= nil or next(store().inb) ~= nil or HB.current() == "requests")   -- (emptied while you look: it stays)
end, build = function(p)
  p.mine = HB.panel(p, 0, p.top, PW, 32 + MOST * OUT_H + 8, "You asked for")
  p.cancel = HB.link(p.mine, "Cancel request", function() MarginUI.click() RQ.cancel() end)
  p.cancel:SetPoint("TOPRIGHT", -10, -7)
  p.out = {}
  for i = 1, MOST do
    local b = K.itemRow(p.mine, 32 + (i - 1) * OUT_H)
    b.tell = HB.link(b, "Whisper", function() if b.name1 then MarginUI.click() RQ.whisper(b.name1) end end)
    b.tell:SetPoint("RIGHT", -6, 0)
    b.name1, b.all = false, false
    b:SetScript("OnEnter", function(self)   -- everyone who can, when there's more than one
      if not (GameTooltip and self.all and #self.all > 1) then return end
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:AddLine("Can make it")
      for _, n in ipairs(self.all) do GameTooltip:AddLine(n, 1, 1, 1) end
      GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    p.out[i] = b
  end
  p.box = HB.panel(p, 0, p.top, PW, PH - p.top, "For you to make")
  p.rows, p.first, p.data = {}, 1, {}
  for i = 1, 8 do
    local b = CreateFrame("Frame", nil, p.box)
    b:SetHeight(IN_H)
    b:SetPoint("TOPLEFT", 4, -30 - (i - 1) * IN_H)
    b:SetPoint("TOPRIGHT", -4, -30 - (i - 1) * IN_H)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetSize(28, 28)
    b.icon:SetPoint("LEFT", 9, 0)
    b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    b.name = text(b, 12, "white")
    b.name:SetPoint("TOPLEFT", 47, -8)
    b.sub = text(b, 12, "grey")
    b.sub:SetPoint("TOPLEFT", 47, -24)
    b.key = false
    local function act(fn) return function() if b.key then MarginUI.click() fn(b.key) end end end
    b.last = HB.link(b, "Remove", act(RQ.drop))
    b.last:SetPoint("RIGHT", -6, 0)
    b.yes = HB.link(b, "I can make it", act(RQ.answer))
    b.tell = HB.link(b, "Whisper", act(function(k) local e = store().inb[k] if e then RQ.whisper(e.who) end end))
    b.add = HB.link(b, "Add to my crafts", act(RQ.toCrafts))
    p.rows[i] = b
  end
  p.none = text(p.box, 12, "grey")
  p.none:SetPoint("TOPLEFT", 13, -36)
  p.none:SetText("Nobody has asked for something you can make.")
  p.box:EnableMouseWheel(true)
  p.box:SetScript("OnMouseWheel", function(_, d) p.first = math.max(1, p.first - d) HB.refresh() end)
end, refresh = function(p)
  local o, y = RQ.mine(), p.top
  p.mine:SetShown(o ~= nil)
  if o then
    for i, b in ipairs(p.out) do
      local e = o.items[i]
      if e then
        local by = type(o.by[e[1]]) == "table" and o.by[e[1]] or {}
        K.paint(b, e[1], "", e[2])
        b.name1, b.all = by[1] or false, by
        b.tell:SetShown(by[1] ~= nil)
        b.value:ClearAllPoints()
        if by[1] then b.value:SetPoint("RIGHT", b.tell, "LEFT", -14, 0) else b.value:SetPoint("RIGHT", -8, 0) end
        b.name:SetPoint("RIGHT", -290, 0)
        set(b.value, by[1] and (GREEN .. by[1] .. (#by > 1 and (" and " .. (#by - 1) .. " more") or "") .. " can|r") or grey("waiting"))
      else b.id, b.name1 = false, false b:Hide() end
    end
    local h = 32 + #o.items * OUT_H + 8
    p.mine:SetHeight(h)
    y = y + h + GAP
  end
  local list = RQ.inbox()
  local room = PH - y
  local fits = math.max(1, math.min(#p.rows, math.floor((room - 36) / IN_H)))
  p.box:ClearAllPoints()
  p.box:SetPoint("TOPLEFT", 0, -y)
  p.box:SetHeight(room)
  p.first = math.max(1, math.min(p.first, #list - fits + 1))
  p.none:SetShown(#list == 0)
  if p.box.note then set(p.box.note, #list > fits and (p.first .. "-" .. math.min(#list, p.first + fits - 1) .. " of " .. #list .. " \194\183 scroll") or "") end
  for i, b in ipairs(p.rows) do
    local x = i <= fits and list[p.first + i - 1]
    b.key = x and x.key or false
    b:SetShown(x and true or false)
    if x then
      local e = x.e
      b.icon:SetTexture(IT.iconFor(e.items[1][1], itemName(e.items[1][1])))
      local reach, alt = RQ.reach(e), RQ.maker(e.items)   -- (asked in another character's guild or party: only a whisper gets there)
      b.yes:SetShown(not e.yes and reach)
      b.tell:SetShown(e.yes == true or not reach)
      b.add:SetShown(e.yes == true and not e.added and MarginUI.on("ah"))
      set(b.last.text, e.yes and "Done" or "Remove")
      MarginUI.refit(b.last)
      local prev = b.last
      for _, l in ipairs({ b.yes, b.tell, b.add }) do
        if l:IsShown() then l:ClearAllPoints() MarginUI.before(l, prev) prev = l end
      end
      b.name:SetPoint("RIGHT", prev, "LEFT", -12, 0)
      b.sub:SetPoint("RIGHT", prev, "LEFT", -12, 0)
      local cost = e.mats == "p" and RQ.cost(e.items)
      set(b.name, listText(e.items))
      set(b.sub, e.who .. ", " .. (e.mats == "h" and "has the materials" or cost and ("pays for yours: about " .. coins(cost)) or "pays for yours")
        .. (alt and (", " .. alt .. " can make it") or "") .. grey(" \194\183 " .. ago(e.at)))
    end
  end
end })

-- ---------------------------------------------------------------- wiring
-- /margin crafts: what was sent last, and a test alert.
local function command(rest)
  if tostring(rest or ""):lower():find("test") then
    notify({ title = "CRAFT REQUEST", icon = 13444, line = "Test Player needs 4 Major Mana Potion", sub = "Has the materials. You can make it.",
      yes = "I can make it", no = "Not now", act = function() end })
    if busy() then say("the test alert shows once you're out of combat and out of the dungeon.") end
    return
  end
  local n = 0
  local d = gdb()
  for _, profs in pairs(d and type(d.recipes) == "table" and d.recipes or {}) do for _, l in pairs(profs) do n = n + select(2, l:gsub("=", "")) end end
  say("craft requests are " .. (RQ.on() and "on" or "off") .. ". Margin knows " .. n .. " recipes of yours (open a profession to add its own). Last message: " .. lastResult .. ".")
end
RQ.command = command
if MarginCommands then
  MarginCommands.crafts = { run = command, help = { "/margin crafts", "craft requests: what Margin knows you can make; /margin crafts test shows the alert" } }
end
local ev = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_LOGIN", "CHAT_MSG_ADDON", "PLAYER_REGEN_ENABLED", "PLAYER_ENTERING_WORLD", "GROUP_ROSTER_UPDATE", "TRADE_SKILL_SHOW" }) do pcall(ev.RegisterEvent, ev, e) end
local party = 0
ev:SetScript("OnEvent", function(_, event, a1, a2, a3, a4)
  if event == "PLAYER_LOGIN" then
    if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then pcall(C_ChatInfo.RegisterAddonMessagePrefix, PREFIX) end
    C_Timer.After(15, function() pcall(RQ.tidy) pcall(RQ.again) pcall(RQ.hello) end)
    C_Timer.After(25, function() pcall(RQ.remind) end)   -- (after they've had time to say it's no longer wanted)
  elseif event == "TRADE_SKILL_SHOW" then
    if RQ.on() then C_Timer.After(2, function() pcall(MarginProfession.learnOpen) end) end
  elseif event == "CHAT_MSG_ADDON" then
    if not hidden(a1) and a1 == PREFIX then pcall(RQ.receive, a1, a2, a3, a4) end
  elseif event == "GROUP_ROSTER_UPDATE" then
    local n = GetNumGroupMembers and GetNumGroupMembers() or 0
    local o = n > party and RQ.on() and RQ.mine()
    party = n
    if o and o.ch == "PARTY" and not busy() then tellSoon() end   -- someone new in the party
  else   -- out of the fight, or somewhere else
    local st = gdb() and store()
    if #queue > 0 or st and st.back then C_Timer.After(3, function() pcall(RQ.flush) if not busy() then pcall(RQ.again) end end) end
  end
end)
