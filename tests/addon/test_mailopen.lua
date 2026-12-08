-- Collect all on Forever: an unopened auction mail reads as empty (no gold) until it's opened. Margin opens it,
-- then takes the gold.
dofile((arg[0]:match("^(.*)/") or ".") .. "/setup.lua")
fireAll("PLAYER_LOGIN")
local MM = MarginMail
MailFrame = CreateFrame("Frame") MailFrame:Show()
C_Timer = C_Timer or {}
local timers = {}
C_Timer.After = function(_, fn) timers[#timers + 1] = fn end
local function run() local n = 0 while #timers > 0 and n < 500 do local fn = table.remove(timers, 1) fn() n = n + 1 end end
MAIL = {
  { sender = "Horde Auction House", subject = "Auction successful: Roasted Quail (2)", real = 4200, money = 0, items = 0, read = false },
  { sender = "Horde Auction House", subject = "Auction successful: Small Brilliant Shard (2)", real = 9100, money = 0, items = 0, read = false },
  { sender = "Horde Auction House", subject = "Auction successful: Superior Mana Potion", real = 1500, money = 0, items = 0, read = false },
}
GetInboxNumItems = function() return #MAIL end
GetInboxHeaderInfo = function(i) local m = MAIL[i] return nil, nil, m.sender, m.subject, m.money, 0, 30, m.items, m.read end
GetInboxInvoiceInfo = function() return nil end
local opened = 0
GetInboxText = function(i) local m = MAIL[i] if not m.read then m.read = true m.money = m.real opened = opened + 1 end return "" end
local took = 0
TakeInboxMoney = function(i) took = took + MAIL[i].money table.remove(MAIL, i) end
MM.collect()
run()
check("each unopened sale mail opened", opened == 3, opened)
check("and its gold taken", took == 14800 and #MAIL == 0, took)
check("done", not MM.collecting())
-- an opened mail that really is empty is left alone (no loop)
MAIL = { { sender = "Horde Auction House", subject = "Auction successful: Linen Cloth", real = 0, money = 0, items = 0, read = true } }
opened = 0
MM.collect()
run()
check("an empty, opened notice: nothing to do", opened == 0 and not MM.collecting())
-- the server takes a moment to send what's inside (8 Dec): a sale and an expired item, both still empty right
-- after opening, then filled in 1.5 seconds later. Both are still collected.
C_Timer.After = function(secs, fn) timers[#timers + 1] = function() GT = GT + (secs or 0) fn() end end
local pendingFill = {}
MAIL = {
  { sender = "Horde Auction House", subject = "Auction expired: Citrine", real = 0, realItems = 1, money = 0, items = 0, read = false },
  { sender = "Horde Auction House", subject = "Auction successful: Waylaid Crate: Artisan Parts", real = 571, money = 0, items = 0, read = false },
}
GetInboxText = function(i)
  local m = MAIL[i]
  if not m.read then m.read = true opened = opened + 1 pendingFill[#pendingFill + 1] = { m = m, at = GT + 1.5 } end
  return ""
end
local oldGT = GetTime
GetTime = function()
  for _, f in ipairs(pendingFill) do if GT >= f.at then f.m.money, f.m.items = f.m.real, f.m.realItems or 0 end end
  return GT
end
local tookItem = 0
TakeInboxItem = function(i) tookItem = tookItem + 1 table.remove(MAIL, i) end
GetInboxItem = function(i, a) local m = MAIL[i] if m and a == 1 and m.items > 0 then return "Citrine", nil, nil, 1 end end
GetContainerNumFreeSlots = GetContainerNumFreeSlots or function() return 10, 0 end
took, opened = 0, 0
MM.collect()
run()
check("slow server: both opened", opened == 2, opened)
check("slow server: the sale's gold taken", took == 571, took)
check("slow server: the expired item taken", tookItem == 1, tookItem)
check("slow server: inbox empty, done", #MAIL == 0 and not MM.collecting(), #MAIL)
GetTime = oldGT
-- a busy server (8 Dec, again): a take is answered a second later, and any take while it's busy is ignored.
-- Collect all waits for each answer, so the last two still come out.
do
  local busyUntil, pending = 0, {}
  GetTime = function()
    for k = #pending, 1, -1 do
      local p = pending[k]
      if GT >= p.at then
        for idx, m in ipairs(MAIL) do if m == p.m then table.remove(MAIL, idx) break end end
        table.remove(pending, k)
      end
    end
    return GT
  end
  local function slowTake(i, what)
    if GT < busyUntil then return end   -- ignored: still busy
    busyUntil = GT + 1.0
    pending[#pending + 1] = { m = MAIL[i], at = GT + 1.0 }
    if what == "gold" then took = took + MAIL[i].money else tookItem = tookItem + 1 end
  end
  TakeInboxMoney = function(i) slowTake(i, "gold") end
  TakeInboxItem = function(i) slowTake(i, "item") end
  MAIL = {
    { sender = "Horde Auction House", subject = "Auction expired: Citrine", money = 0, items = 1, read = true },
    { sender = "Horde Auction House", subject = "Auction successful: Waylaid Crate: Artisan Parts", money = 571, items = 0, read = true },
  }
  took, tookItem = 0, 0
  MM.collect()
  run()
  check("busy server: the sale's gold taken", took == 571, took)
  check("busy server: the expired item taken", tookItem == 1, tookItem)
  check("busy server: inbox empty", #MAIL == 0, #MAIL)
  GetTime = oldGT
end
done()
