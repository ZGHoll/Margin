-- Margin Tools: Next up, on Home (Zach's pick, 12/29/2026). What brings you gold right now, most first: sales waiting in the
-- mail, a ready cooldown, undercut auctions, things to post, things to disenchant. Its buttons only open pages: nothing buys,
-- posts or cancels from here. Right-click a line: hidden for today. The whole panel: Settings > Look.
local ns = select(2, ...)   -- Margin Tools' own table: what the files share, so none of it is global
local HB, IT = ns.MarginHub, ns.MarginItems
local S, coins, text = HB.S, HB.coins, HB.text
local LEAST = 10000   -- posting or disenchanting for less than a gold in all isn't worth a line
local GREEN = "|cff6bd978"
ns.MarginUI.onTheme(function(s) GREEN = s.green or GREEN end)
local function grey(t) return S("grey") .. t .. "|r" end
local function gdb() return ns.MarginGold and ns.MarginGold.db and ns.MarginGold.db() end
local function who() return (ns.MarginBags and ns.MarginBags.who and ns.MarginBags.who()) or "?" end
local function name(id) return (IT.name(id)) end
local function icon(id) return IT.iconFor(id) or "Interface\\Icons\\INV_Misc_QuestionMark" end

-- hidden today: character and line -> the day
local function hidden(key)
  local d = gdb()
  local t = d and type(d.nextHide) == "table" and d.nextHide
  return t and t[who() .. "|" .. key] == ns.MarginUI.dateText(time()) or false
end
function HB.hideNext(key)
  local d = gdb()
  if not d then return end
  local today = ns.MarginUI.dateText(time())
  local t = {}
  for k, v in pairs(type(d.nextHide) == "table" and d.nextHide or {}) do if v == today then t[k] = v end end   -- (yesterday's go)
  t[who() .. "|" .. key] = today
  d.nextHide = t
end

-- "Dreamfoil, Runecloth, Mooncloth and 7 more", as many names as fit in the line
local function names(list, room)
  local best
  for n = 1, math.min(3, #list) do
    local t = {}
    for i = 1, n do t[i] = list[i] end
    local line = table.concat(t, ", ") .. (#list > n and " and " .. (#list - n) .. " more" or "")
    if best and HB.wide(line, 11) > room then break end
    best = line
  end
  return best or ""
end

local ROOM = 330   -- for the grey line, in the panel's own size
local function mail(out)
  local MM, MU = ns.MarginMail, ns.MarginUndercut
  if not (MM and MM.onWay) then return end
  local n, gold, since = 0, 0, nil
  local _, _, _, _, list = MM.onWay()
  for _, o in ipairs(list or {}) do
    if (o.due or 0) <= time() then n, gold = n + 1, gold + (o.gold or 0) if not since or o.due < since then since = o.due end end
  end
  local s = MU and MU.snapshot and MU.snapshot()
  if s and (s.mail or 0) > 0 then
    n, gold = n + math.max(s.mailCount or 0, 1), gold + s.mail
    if s.mailAt and (not since or s.mailAt < since) then since = s.mailAt end
  end
  if n == 0 then return end
  local ago = since and time() - since or 0
  out[#out + 1] = { key = "mail", icon = "Interface\\Icons\\INV_Letter_15", name = n == 1 and "Take your sale out of the mailbox" or "Take " .. n .. " sales out of the mailbox", short = n == 1 and "1 sale in the mail" or n .. " sales in the mail",
    sub = "at any mailbox", gold = gold, mid = ago >= 3600 and "waiting " .. (ago >= 86400 and math.floor(ago / 86400) .. "d" or math.floor(ago / 3600) .. "h") or "" }
end
local function cooldowns(out)
  if not (ns.MarginUI.on("cds") and ns.MarginCooldowns and ns.MarginCooldowns.list) then return end
  local seen = {}
  for _, c in ipairs(ns.MarginCooldowns.list()) do
    if c.ready and c.me and not c.acct and not seen[c.key] then
      seen[c.key] = true
      local id = ns.MarginCooldowns.item and ns.MarginCooldowns.item(c)
      local craft
      for _, x in ipairs(id and HB.yourCrafts and (HB.yourCrafts()) or {}) do if x[6] == id then craft = x end end
      local sub = "your cooldown is ready"
      local r = id and ns.MarginRequests and ns.MarginRequests.matsOf and ns.MarginRequests.matsOf(id)
      if r and #r.mats > 0 then
        local short, main = nil, nil
        for _, m in ipairs(r.mats) do
          local have = ns.MarginShop.have(m[1])
          if have < m[2] and not short then short = { m[1], m[2] - have } end
          if not main then main = m end
        end
        if short then sub = sub .. ", you need " .. short[2] .. " " .. name(short[1])
        else sub = sub .. (#r.mats == 1 and ", and you have the " .. main[2] .. " " .. name(main[1]) or ", and you have everything for it") end
      end
      out[#out + 1] = { key = "cd:" .. c.key, item = id, icon = ns.MarginCooldowns.icon(c), name = "Make " .. (id and name(id) or ns.MarginCooldowns.short(c)), sub = sub,
        gold = craft and craft[2] or nil, plus = true, act = "Open", go = function() if craft then HB.open("craft", id) else HB.go("yours") end end }
    end
  end
end
local function undercut(out)
  local s = ns.MarginUndercut and ns.MarginUndercut.snapshot and ns.MarginUndercut.snapshot()
  if not (s and (s.under or 0) > 0) then return end
  local list, gold, pic = {}, 0, nil
  for _, e in ipairs(type(s.list) == "table" and s.list or {}) do
    if e[4] == 1 then
      list[#list + 1] = name(e[1])
      gold, pic = gold + (e[3] or 0) * (e[2] or 1), pic or icon(e[1])
    end
  end
  if #list == 0 then return end
  out[#out + 1] = { key = "under", icon = pic, name = #list == 1 and list[1] .. " is undercut" or #list .. " of your auctions are undercut", short = #list .. " undercut",
    sub = (#list == 1 and "Put it" or names(list, ROOM - 150) .. ". Put them") .. " back up in three clicks", gold = gold, act = "Show", go = function() HB.go("auctions") end }
end
local function bags(out)
  if not (ns.MarginBags and ns.MarginBags.answers) then return end
  local A = ns.MarginBags.answers()
  if #A.sell > 0 and A.sell.total >= LEAST then
    local list = {}
    for i, e in ipairs(A.sell) do list[i] = name(e.id) end
    out[#out + 1] = { key = "post", icon = icon(A.sell[1].id), name = #list == 1 and "Post " .. list[1] or "Post " .. #list .. " things from your bags", short = #list == 1 and "Post " .. list[1] or "Post " .. #list .. " things",
      sub = #list == 1 and "it's in your bags" or names(list, ROOM), gold = A.sell.total, act = "Show", go = function() HB.showSell() end }
  end
  if #A.de > 0 and A.de.total >= LEAST then
    out[#out + 1] = { key = "de", icon = "Interface\\Icons\\INV_Enchant_Disenchant", name = "Disenchant " .. (#A.de == 1 and name(A.de[1].id) or #A.de .. " things"),
      sub = "worth more in dust than sold", gold = A.de.total, act = "Open", go = function() ns.MarginDEQueue.open() end }
  end
end

-- The lines, most gold first, and what they come to.
function HB.nextLines()
  local out, total = {}, 0
  if ns.MarginUI.on("ah") then mail(out) undercut(out) bags(out) end
  cooldowns(out)
  local keep = {}
  for _, l in ipairs(out) do if not hidden(l.key) then keep[#keep + 1] = l total = total + (l.gold or 0) end end
  for i, l in ipairs(keep) do l.at = i end
  table.sort(keep, function(a, b) if (a.gold or 0) ~= (b.gold or 0) then return (a.gold or 0) > (b.gold or 0) end return a.at < b.at end)
  return keep, total
end

local MAX = 5
function HB.buildNext(p)
  local b = HB.panel(p, 0, 0, HB.PW, 36 + MAX * HB.TALL, "Next up")
  b.L = HB.rows(b, { n = MAX, valueW = 100, tall = true, act = 62, right = function(r) HB.hideNext(r.key) HB.refresh() end })
  return b
end
-- At y with this much room: how high it is (0: nothing to do, or no room for a line).
function HB.drawNext(b, y, room, fresh)
  local lines = HB.nextLines()
  local n = math.min(#lines, MAX, math.floor((room - 36) / HB.TALL))
  b:SetShown(n > 0)
  if n <= 0 then return 0 end
  b:ClearAllPoints()
  b:SetPoint("TOPLEFT", 0, -y)
  b:SetHeight(36 + n * HB.TALL)
  b.L.show(n)
  for _, l in ipairs(lines) do
    l.value = l.gold and l.gold > 0 and (l.plus and GREEN .. "+" .. coins(l.gold) .. "|r" or coins(l.gold)) or ""
    if l.sub then l.sub = grey(l.sub) end
  end
  ns.MarginUI.setText(b.note, n < #lines and grey(n .. " of " .. #lines) or "")   -- (what they come to is at the top of the page)
  b.L.set(lines, not fresh)
  return 36 + n * HB.TALL
end
