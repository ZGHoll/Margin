-- Margin Tools: items on your characters (1.7.0). Margin remembers what each character carries in their bags, and in
-- their bank whenever the bank is open, so item tooltips can say "You have 34: Suln 20 (bank 10) · Zachalt 4".
-- Kept in MarginScannerDB.gold.inv (this account only, never uploaded). Settings > Tooltips, /margin alts.
local ns = select(2, ...)   -- Margin Tools' own table: what the files share, so none of it is global
ns.MarginBags = ns.MarginBags or {}
local MB = ns.MarginBags
local GOLDC, GREYC = ns.MarginUI.S.gold, ns.MarginUI.S.grey
ns.MarginUI.onTheme(function(S) GOLDC = S.gold GREYC = S.grey end)   -- colour theme
local MAX_NAMES = 3   -- characters named on the tooltip; the rest are "+N more"

local function gdb() return ns.MarginGold and ns.MarginGold.db and ns.MarginGold.db() end
local function say(msg) DEFAULT_CHAT_FRAME:AddMessage(GOLDC .. "Margin Tools|r: " .. msg) end
local function who() return (UnitName and UnitName("player") or "?") .. "-" .. (GetRealmName and GetRealmName() or "") end
function MB.who() return who() end   -- this character's key ("Name-Realm"), as the counts use it
local function shortName(key) return (key:match("^(.-)%-") or key) end
function MB.on() local d = gdb() return not (d and d.altCounts == false) end

-- ---------------------------------------------------------------- reading bags and bank
local function numSlots(bag)
  local C = C_Container
  if C and C.GetContainerNumSlots then return C.GetContainerNumSlots(bag) or 0 end
  return GetContainerNumSlots and GetContainerNumSlots(bag) or 0
end
local function slotItem(bag, slot)
  local C = C_Container
  if C and C.GetContainerItemInfo then
    local i = C.GetContainerItemInfo(bag, slot)
    if type(i) == "table" then return i.itemID, i.stackCount or 1 end
    return nil
  end
  if GetContainerItemInfo then
    local _, count, _, _, _, _, _, _, _, id = GetContainerItemInfo(bag, slot)
    return id, count or 1
  end
end
local function count(bagList)
  local out = {}
  for _, bag in ipairs(bagList) do
    for slot = 1, numSlots(bag) do
      local id, n = slotItem(bag, slot)
      if id then out[id] = (out[id] or 0) + (n or 1) end
    end
  end
  return out
end
local function bagIds() return ns.MarginUI.carriedBags() end
local function bankIds() return ns.MarginUI.bankBags() end

-- ---------------------------------------------------------------- one answer for each thing in your bags (Zach, 12/29/2026)
-- Every stack goes to the best of: sell (the auction house, after its cut), disenchant (only what the Disenchant window
-- itself would queue), vendor, or keep (your list or a raid needs it, or you always keep it). Anything Margin can't say
-- something sure about is in none of them.
--  * Vendor is only for what's safe to sell in one click: gray things, and things the auction house is known to pay less
--    for. Never soulbound, never blue or better, never what you eat, drink or use, never what vendors always stock (you
--    bought that on purpose: a mining pick, thread, arrows).
local CONSUMABLE, TOOLS = 0, { [2901] = true, [5956] = true, [6219] = true, [6256] = true, [7005] = true, [10498] = true,
  [6218] = true, [6339] = true, [11130] = true, [11145] = true, [16207] = true }   -- (picks, hammers, rods)
local function neverSell()
  local d = gdb()
  if not d then return {} end
  d.neverSell = type(d.neverSell) == "table" and d.neverSell or {}
  return d.neverSell
end
function MB.keeps(id) return neverSell()[ns.MarginVersions.base(id)] == true end
function MB.keep(id, on)
  neverSell()[ns.MarginVersions.base(id)] = on and true or nil
  if ns.MarginAuction and ns.MarginAuction.bagsChanged then ns.MarginAuction.bagsChanged() end
end
-- What you need yourself: id -> { how many, "list" or "raid" }. The shopping list, and the raid page once you've picked a
-- spec there on this character.
function MB.needed()
  local out = {}
  local l = ns.MarginShop and ns.MarginShop.list and ns.MarginShop.list()
  for _, e in ipairs(l and l.buy or {}) do
    if tonumber(e[1]) and (tonumber(e[2]) or 0) > 0 then out[e[1]] = { e[2], "list" } end
  end
  local HR = ns.MarginHubRaid
  if HR and HR.picked and ns.MarginUI.on("raid") and HR.picked() then
    for _, x in ipairs(HR.lines(HR.spec())) do
      if x.on and not (out[x.id] and out[x.id][1] >= x.n) then out[x.id] = { x.n, out[x.id] and "list" or "raid" } end
    end
  end
  return out
end
function MB.answers()
  local d = gdb()
  local A = { sell = { total = 0 }, de = { total = 0 }, vendor = { total = 0 }, keep = { total = 0, list = 0, raid = 0 }, stacks = 0, unsure = 0 }
  local MA, V = ns.MarginAuction, ns.MarginVersions
  if not (d and MA and MA.normal) then return A end
  local info = C_Item and C_Item.GetItemInfo or GetItemInfo
  local house, cut = d.house or ns.MarginHouse and ns.MarginHouse.detected, MA.cut and MA.cut() or 0.05
  local need = MB.needed()
  local queued, DQ = {}, ns.MarginDEQueue
  if DQ and DQ.scan and ns.MarginUI.on("de") and DQ.knowsDE and DQ.knowsDE() then
    for _, e in ipairs((DQ.scan())) do queued[e.bag .. ":" .. e.slot] = e.de end
  end
  local by, placed = {}, false
  local function put(group, id, n, value, bag, slot, link, more)
    local g, k = A[group], group .. id
    local e = by[k]
    if not e then
      e = { id = id, count = 0, value = 0, link = link, slots = {} }
      for x, v in pairs(more or {}) do e[x] = v end
      by[k] = e
      g[#g + 1] = e
    end
    placed = true
    e.count, e.value = e.count + n, e.value + value
    e.slots[#e.slots + 1] = { bag, slot }
    g.total = g.total + value
  end
  for _, bag in ipairs(bagIds()) do
    for slot = 1, numSlots(bag) do
      local i = C_Container and C_Container.GetContainerItemInfo and C_Container.GetContainerItemInfo(bag, slot)
      local base = type(i) == "table" and i.itemID
      if base then
        placed = false
        local n, link, bound = i.stackCount or 1, i.hyperlink, i.isBound
        local _, _, quality, _, _, _, _, _, _, _, vendor, class = info(link or base)
        quality, vendor = i.quality or quality, tonumber(vendor) or 0
        local id = not bound and V.of(link) or base
        if MB.keeps(base) then put("keep", base, n, 0, bag, slot, link, { why = "always" })
        elseif queued[bag .. ":" .. slot] then put("de", id, n, queued[bag .. ":" .. slot], bag, slot, link)
        else
          local w = need[base]
          local part = false
          if w and w[1] > 0 then   -- (what's over goes with the rest, but never to a vendor: a click there sells the whole stack)
            local k = math.min(n, w[1])
            part = true
            put("keep", base, k, 0, bag, slot, link, { why = w[2] })
            w[1], n = w[1] - k, n - k
          end
          if n > 0 and not bound then
            local own = MA.ownPrice and MA.ownPrice(id)
            local each, sure = own, nil
            if not own and (not V.is(id) or V.has(id, house)) then each, sure = MA.normal(id) end
            -- today's price, as everywhere else (one odd listing far above the usual isn't one); only what both prices are
            -- under goes to a vendor
            local now = each and not own and not V.is(id) and ns.MarginItems and ns.MarginItems.today and ns.MarginItems.today(id) or nil
            local most = math.max(each or 0, now or 0)
            if now and now <= each * 1.5 then each = now end
            local gets = each and math.floor(each * (1 - cut)) or nil
            if gets and V.is(id) and not own then gets = V.gets(id, house) most = 0 end
            if gets and gets <= vendor and most * (1 - cut) > vendor then gets = math.floor(most * (1 - cut)) end   -- (a dip: worth keeping for its usual price)
            if gets and gets > vendor and gets * n >= 100 then put("sell", id, n, gets * n, bag, slot, link)
            elseif vendor > 0 and not part and (quality == 0 or sure ~= "rough" and gets and gets <= vendor and (quality or 9) <= 2 and class and class ~= CONSUMABLE
                and not TOOLS[base] and not (ns.MarginVendor and ns.MarginVendor.stocked and ns.MarginVendor.stocked(base))) then
              put("vendor", base, n, vendor * n, bag, slot, link)
            elseif not placed then A.unsure = A.unsure + 1 end   -- (no price, or yours to use: the page says how many)
          end
        end
        if placed then A.stacks = A.stacks + 1 end
      end
    end
  end
  local function dearest(a, b) if a.value ~= b.value then return a.value > b.value end return a.id < b.id end
  table.sort(A.sell, dearest) table.sort(A.de, dearest) table.sort(A.vendor, dearest)
  for _, e in ipairs(A.keep) do if A.keep[e.why] then A.keep[e.why] = A.keep[e.why] + 1 end end
  A.total = A.sell.total + A.de.total + A.vendor.total
  return A
end
-- At a vendor: that group, sold with one click. At most 12 stacks each time, so all of it can still be bought back.
MB.BUYBACK = 12
function MB.toVendor(answers)
  local out, total, n = {}, 0, 0
  for _, e in ipairs((answers or MB.answers()).vendor) do
    for _, s in ipairs(e.slots) do
      if n < MB.BUYBACK then
        local i = C_Container.GetContainerItemInfo(s[1], s[2])
        if type(i) == "table" and i.itemID == e.id and not i.isLocked and not i.isBound then
          n = n + 1
          local value = math.floor(e.value / e.count + 0.5) * (i.stackCount or 1)
          out[n] = { id = e.id, n = i.stackCount or 1, bag = s[1], slot = s[2], value = value }
          total = total + value
        end
      end
    end
  end
  return out, total
end

local function mine()
  local d = gdb()
  if not d then return nil end
  d.inv = type(d.inv) == "table" and d.inv or {}
  local key = who()
  d.inv[key] = type(d.inv[key]) == "table" and d.inv[key] or {}
  -- the faction, so shopping lists only count characters who can reach the same auction house
  local f = UnitFactionGroup and UnitFactionGroup("player")
  if f then d.inv[key].faction = f end
  return d.inv[key]
end
function MB.myFaction() return UnitFactionGroup and UnitFactionGroup("player") or nil end
local bankOpen = false
function MB.scanBags()
  if not MB.on() then return end
  local e = mine()
  if not e then return end
  e.bags, e.at = count(bagIds()), time()
  if bankOpen then e.bank, e.bankAt = count(bankIds()), time() end
end
function MB.scanBank()
  if not MB.on() then return end
  local e = mine()
  if not e then return end
  e.bank, e.bankAt = count(bankIds()), time()
end

-- ---------------------------------------------------------------- counts
-- For an item: total across your characters and the per-character split, this character first.
function MB.counts(id)
  local d = gdb()
  if not (d and type(d.inv) == "table" and id) then return 0, {} end
  local me, total, rows = who(), 0, {}
  for key, e in pairs(d.inv) do
    local bags = e.bags and e.bags[id] or 0
    local bank = e.bank and e.bank[id] or 0
    if bags + bank > 0 then
      total = total + bags + bank
      rows[#rows + 1] = { key = key, name = shortName(key), bags = bags, bank = bank, me = key == me, faction = e.faction,
                          realm = key:match("%-(.*)$") or "" }
    end
  end
  table.sort(rows, function(a, b)
    if a.me ~= b.me then return a.me end
    return (a.bags + a.bank) > (b.bags + b.bank)
  end)
  return total, rows
end

-- The tooltip line (MarginUI's one tooltip pass). Shown when any character has some, not only this one's bags.
function MB.tooltipLine(tt, noShow)
  if not (MB.on() and tt and tt.GetItem) or not (ns.MarginUI.more and ns.MarginUI.more()) then return end   -- (with Shift: 12/28/2026)
  local _, link = tt:GetItem()
  local id = link and tonumber(link:match("item:(%d+)"))
  if not id then return end
  local total, rows = MB.counts(id)
  if total == 0 then return end
  -- Only this character, only in the bags: the game already shows the stack, so say nothing.
  if #rows == 1 and rows[1].me and rows[1].bank == 0 then return end
  local parts = {}
  for i, r in ipairs(rows) do
    if i > MAX_NAMES then parts[#parts + 1] = "+" .. (#rows - MAX_NAMES) .. " more" break end
    local n = r.bags + r.bank
    parts[#parts + 1] = r.name .. " " .. n .. (r.bank > 0 and (" (bank " .. r.bank .. ")") or "")
  end
  tt:AddDoubleLine(GREYC .. "You have " .. total .. "|r", GREYC .. table.concat(parts, " \194\183 ") .. "|r")
  if not noShow then tt:Show() end
  return true
end

-- /margin alts: what Margin remembers per character; /margin alts forget Name; /margin alts on|off
function MB.command(rest)
  local d = gdb()
  if not d then return end
  local a, b = (rest or ""):match("^(%S*)%s*(.-)%s*$")
  a = (a or ""):lower()
  if a == "off" then
    d.altCounts, d.inv = false, nil
    say("item counts on your characters are OFF (and forgotten). /margin alts on")
    return
  elseif a == "on" then
    d.altCounts = nil
    MB.scanBags()
    say("item counts on your characters are ON. Log in on each character (and open their bank) to count it.")
    return
  elseif a == "forget" and b ~= "" then
    local gone = 0
    for key in pairs(d.inv or {}) do
      if shortName(key):lower() == b:lower() or key:lower() == b:lower() then d.inv[key] = nil gone = gone + 1 for _, t in ipairs({ "purse", "skills" }) do if type(d[t]) == "table" then d[t][key] = nil end end end
    end
    say(gone > 0 and ("forgot " .. b .. ".") or ("no character called " .. b .. "."))
    return
  end
  local keys = {}
  for key in pairs(d.inv or {}) do keys[#keys + 1] = key end
  table.sort(keys)
  if #keys == 0 then say("no characters counted yet.") return end
  for _, key in ipairs(keys) do
    local e, n = d.inv[key], 0
    for _ in pairs(e.bags or {}) do n = n + 1 end
    say(shortName(key) .. ": " .. n .. " kinds of item in the bags" .. (e.bank and " \194\183 bank seen " .. ns.MarginUI.dateText(e.bankAt or 0) or " \194\183 bank not seen yet"))
  end
  say("/margin alts forget <name> \194\183 /margin alts off")
end

-- ---------------------------------------------------------------- wiring
local ev = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_LOGIN", "BAG_UPDATE_DELAYED", "BANKFRAME_OPENED", "BANKFRAME_CLOSED", "PLAYERBANKSLOTS_CHANGED" }) do
  pcall(ev.RegisterEvent, ev, e)
end
local queued = false
local function later(fn)
  if queued then return end
  queued = true
  local run = function() queued = false pcall(fn) end
  if C_Timer and C_Timer.After then C_Timer.After(0.3, run) else run() end
end
ev:SetScript("OnEvent", function(_, event)
  if event == "BANKFRAME_OPENED" then bankOpen = true MB.scanBank() MB.scanBags()
  elseif event == "BANKFRAME_CLOSED" then bankOpen = false
  elseif event == "PLAYERBANKSLOTS_CHANGED" then if bankOpen then MB.scanBank() end
  else later(MB.scanBags) end
end)
