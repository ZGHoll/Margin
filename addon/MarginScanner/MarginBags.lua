-- Margin Tools: items on your characters (1.7.0). Margin remembers what each character carries in their bags, and in
-- their bank whenever the bank is open, so item tooltips can say "You have 34: Suln 20 (bank 10) · Zachalt 4".
-- Kept in MarginScannerDB.gold.inv (this account only, never uploaded). Settings > Tooltips, /margin alts.
MarginBags = MarginBags or {}
local MB = MarginBags
local GOLDC, GREYC = MarginUI.S.gold, MarginUI.S.grey
MarginUI.onTheme(function(S) GOLDC = S.gold GREYC = S.grey end)   -- colour theme
local MAX_NAMES = 3   -- characters named on the tooltip; the rest are "+N more"

local function gdb() return MarginGold and MarginGold.db and MarginGold.db() end
local function say(msg) DEFAULT_CHAT_FRAME:AddMessage(GOLDC .. "Margin Tools|r: " .. msg) end
local function who() return (UnitName and UnitName("player") or "?") .. "-" .. (GetRealmName and GetRealmName() or "") end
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
local function bagIds()
  local t = {}
  for b = 0, (NUM_BAG_SLOTS or 4) do t[#t + 1] = b end
  return t
end
local function bankIds()
  local t = { BANK_CONTAINER or -1 }
  local first = (NUM_BAG_SLOTS or 4) + 1
  for b = first, first + (NUM_BANKBAGSLOTS or 6) - 1 do t[#t + 1] = b end
  return t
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
  if not (MB.on() and tt and tt.GetItem) then return end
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
  tt:AddDoubleLine(GOLDC .. "You have " .. total .. "|r", GREYC .. table.concat(parts, " \194\183 ") .. "|r")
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
      if shortName(key):lower() == b:lower() or key:lower() == b:lower() then d.inv[key] = nil gone = gone + 1 end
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
    say(shortName(key) .. ": " .. n .. " kinds of item in the bags" .. (e.bank and " \194\183 bank seen " .. date("%d %b", e.bankAt or 0) or " \194\183 bank not seen yet"))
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
