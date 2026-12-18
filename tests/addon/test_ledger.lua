-- Gold ledger: gold changes sorted by source, per character per day, 30 days kept, off clears it.
dofile((arg[0]:match("^(.*)/") or ".") .. "/setup.lua")
MONEY = 100000
GetMoney = function() return MONEY end
local function gain(c) MONEY = MONEY + c fireAll("PLAYER_MONEY") end
fireAll("PLAYER_LOGIN")

-- one GOLD window, two tabs (8 Dec): This week swaps the ledger in where gold per hour was, and back
do
  MarginGold.show()
  local G1 = MarginToolsGold
  check("gold window has the tabs", rawget(G1, "tabs") and G1.tabs.session and G1.tabs.week)
  G1.tabs.week.scripts.OnClick(G1.tabs.week)
  check("This week: the ledger shows, gold per hour hides", MarginToolsLedger and MarginToolsLedger.shown and not G1.shown)
  local L1 = MarginToolsLedger
  L1.tabs.session.scripts.OnClick(L1.tabs.session)
  check("Session: back to gold per hour", G1.shown and not L1.shown)
  check("1.9: the tabs are the title (no GOLD word beside them)", G1.title.text == "" and L1.title.text == "" and rawget(G1, "tabs") and rawget(L1, "tabs"))
  G1:Hide()
end
fireAll("LOOT_OPENED") gain(1500) fireAll("LOOT_CLOSED")
fireAll("MERCHANT_SHOW") gain(2000) gain(-300) fireAll("MERCHANT_CLOSED")
fireAll("QUEST_TURNED_IN") gain(4500)
fireAll("AUCTION_HOUSE_SHOW") gain(-1200) fireAll("AUCTION_HOUSE_CLOSED")
-- an auction sale taken from the mailbox
GetInboxInvoiceInfo = function() return "seller" end
fireAll("MAIL_SHOW")
MarginLedger.onMoney()   -- (no change: just makes sure nothing is counted twice)
local hintFrom = nil
MarginLedger.mailHint(1)   -- Take money from an auction-sold mail (the game calls TakeInboxMoney; Margin is hooked to it)
gain(31840)
GetInboxInvoiceInfo = function() return nil end
MarginLedger.mailHint(2)   -- gold a friend mailed
gain(2500) fireAll("MAIL_CLOSED")
gain(50)   -- nothing open: other

local t = MarginLedger.totals(7)
check("looted gold", t.bySource.loot == 1500, t.bySource.loot)
check("vendor sales", t.bySource.vendor == 2000, t.bySource.vendor)
check("vendor spending", t.bySource.spent == -300, t.bySource.spent)
check("quest reward", t.bySource.quest == 4500, t.bySource.quest)
check("auction buys", t.bySource.ahbuy == -1200, t.bySource.ahbuy)
check("auction sales from the mail", t.bySource.ah == 31840, t.bySource.ah)
check("other mail gold", t.bySource.mail == 2500, t.bySource.mail)
check("other", t.bySource.other == 50, t.bySource.other)
check("total", t.total == 1500 + 2000 - 300 + 4500 - 1200 + 31840 + 2500 + 50, t.total)
check("one character", t.chars == 1 and t.byChar.Suln ~= nil)

-- a second character the same day
UnitName = function() return "Bankalt" end
gain(1000)
t = MarginLedger.totals(7)
check("two characters", t.chars == 2 and t.byChar.Bankalt == 1000, t.chars)

-- the home screen line and the window
check("home line", MarginLedger.homeLine():find("This week") ~= nil, MarginLedger.homeLine())
MarginLedger.toggle()
check("window opens", MarginToolsLedger.shown)
check("window total", tostring(MarginToolsLedger.total.text):find("+", 1, true) ~= nil, MarginToolsLedger.total.text)

-- old days are dropped (30 days kept)
local d = MarginGold.db()
d.ledger["2000-01-01"] = { ["Suln-Horde"] = { loot = 999 } }
fireAll("PLAYER_LOGIN")
check("old days dropped", d.ledger["2000-01-01"] == nil)

-- off stops it and clears it
MarginLedger.command("off")
check("off clears", d.ledger == nil and d.ledgerOn == false)
gain(500)
check("off: nothing counted", d.ledger == nil)
check("home line hidden when off", MarginLedger.homeLine() == nil)
done()
