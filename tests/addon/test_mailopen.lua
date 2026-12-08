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
done()
