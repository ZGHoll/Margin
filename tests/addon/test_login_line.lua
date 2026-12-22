-- The one login chat line (2.0): only when there's something to do, at most two things, each once a day per character.
dofile((arg[0]:match("^(.*)/") or ".") .. "/setup.lua")
local after = {}
local realAfter = C_Timer.After
C_Timer.After = function(t, f) after[#after + 1] = { t, f } end
CHAT = {}
fireAll("PLAYER_LOGIN")
C_Timer.After = realAfter
table.sort(after, function(a, b) return a[1] < b[1] end)
local H, CD, MM, MU = MarginHome, MarginCooldowns, MarginMail, MarginUndercut
local d = MarginGold.db()
check("waiting for the line right after login", H.loginPending() == true)
MarginGold.priceAgeDays = function() return 1 end
d.mailWaiting, d.myAuctions, d.loginSaid, d.cds, d.cdSaid = nil, nil, nil, {}, nil
local ME = "Suln-"
local function said() local n = #CHAT return n, tostring(CHAT[n] or ""):gsub("|T.-|t", "$"):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "") end
-- a login again: the pending flag comes from PLAYER_LOGIN, the timers are run by hand
local function login()
  local keep, t = C_Timer.After, {}
  C_Timer.After = function(s, f) t[#t + 1] = { s, f } end
  fireAll("PLAYER_LOGIN")
  C_Timer.After = keep
  table.sort(t, function(a, b) return a[1] < b[1] end)
  CHAT = {}
  CD.check()          -- what the timer at 6 seconds does
  H.loginLine()       -- and the one at 10
  return said()
end
local n, line = login()
check("nothing to do: nothing said", n == 0, line)
check("no longer waiting", H.loginPending() == false)

-- gold waiting in the mail
local function sales(list) d.mailWaiting = { [ME] = { won = 0, sold = 0, back = 0, onway = list } } end
sales({ { name = "A", gold = 300000, due = NOW - 60 }, { name = "B", gold = 150000, due = NOW - 30 }, { name = "C", gold = 990000, due = NOW + 1800 } })
n, line = login()
check("two arrived, the third is still on its way", n == 1 and line:find("2 auctions sold: 45", 1, true) and line:find("is waiting in your mail.", 1, true), line)
n = login()
check("a /reload doesn't say it again", n == 0)
NOW = NOW + 86400
n, line = login()
check("the next day it does, with the third", n == 1 and line:find("3 auctions sold", 1, true), line)
sales({ { name = "A", due = NOW - 5 } })
n, line = login()
check("one sale, amount not known", n == 1 and line:find("1 auction sold: the gold is waiting in your mail.", 1, true), line)
sales({ { name = "A", due = NOW - 4 }, { name = "B", gold = 50000, due = NOW - 4 } })
n, line = login()
check("part of it known", line:find("2 auctions sold: at least 5", 1, true), line)
sales({ { name = "A", gold = 50000, due = NOW - 31 * 86400 } })
check("mail the game has thrown away isn't promised", (login()) == 0)
d.mailCollect = false sales({ { name = "A", gold = 5, due = NOW - 3 } })
check("mail help off: not mentioned", (login()) == 0)
d.mailCollect = nil d.mailWaiting = nil

-- cooldowns: part of the line, not a second one
d.cds = { [ME] = { mooncloth = { name = "Mooncloth", readyAt = NOW - 10 } } }
n, line = login()
check("your cooldown", n == 1 and line:find("Mooncloth is ready.", 1, true), line)
check("said once, ever", (login()) == 0)
d.cds["Zachalt-"] = { transmute = { name = "Transmute", readyAt = NOW - 5 } }
n, line = login()
check("an alt's, by name", n == 1 and line:find("Transmute is ready on Zachalt.", 1, true), line)
d.cds["Zachalt-"].transmute.readyAt, d.cds[ME].mooncloth.readyAt = NOW - 4, NOW - 4
n, line = login()
check("two of them", n == 1 and line:find("Cooldowns ready: ", 1, true) and line:find("Transmute on Zachalt", 1, true), line)
CHAT = {} d.cds[ME].mooncloth.readyAt = NOW - 3 CD.check()
check("later in the session: its own line, as before", #CHAT == 1 and CHAT[1]:find("cooldown ready"), CHAT[1])
d.cdAlerts = false d.cds[ME].mooncloth.readyAt = NOW - 2
check("cooldown alerts off: not in the line", (login()) == 0)
d.cdAlerts = nil

-- old prices, undercuts, and never more than two
MarginGold.priceAgeDays = function() return 4 end
n, line = login()
check("old prices, once", n == 1 and line:find("Your prices are 4 days old. Update Margin Tools for today's.", 1, true), line)
d.loginSaid = nil MarginGold.priceAgeDays = function() return 2 end
check("two days old isn't news", (login()) == 0)
d.myAuctions = { [ME] = { under = 2, at = NOW - 3600 } }
n, line = login()
check("undercut", n == 1 and line:find("2 items you have up for sale were undercut when you last checked.", 1, true), line)
d.myAuctions[ME] = { under = 1, at = NOW - 49 * 3600 }
check("older than any auction can last: nothing", (login()) == 0)
d.myAuctions[ME].at = NOW - 7200
sales({ { name = "A", gold = 50000, due = NOW - 1 } })
MarginGold.priceAgeDays = function() return 9 end
n, line = login()
check("one line, two things, the most useful first", n == 1 and line:find("1 auction sold.*9 days old") and not line:find("undercut"), line)
n, line = login()
check("what didn't fit comes next time", n == 1 and line:find("1 item you have up for sale was undercut", 1, true), line)

-- switches
d.loginSaid = nil d.loginLine = false d.cds[ME].mooncloth.readyAt = NOW - 1
n, line = login()
check("switched off: only the cooldown alert, as always", n == 1 and line:find("cooldown ready", 1, true), line)
d.loginLine = nil d.quiet = true
check("Quiet mode: nothing", (login()) == 0)
d.quiet = nil
d.features = d.features or {}
local on = MarginUI.on
MarginUI.on = function(k) return k ~= "ah" end
MarginGold.priceAgeDays = function() return 0 end
check("auction house part off: no mail, no undercuts", (login()) == 0)
MarginUI.on = on
check("a character of its own", d.loginSaid == nil or d.loginSaid["Other-"] == nil)
done()
