-- 1.7.19: a gold session counted in the background (window never opened) ends without a word; one you saw ends
-- with one short line, the session code one command away (/margin gold code).
dofile((arg[0]:match("^(.*)/") or ".") .. "/setup.lua")
local db = MarginGold.db()
local function session(seen)
  db.current = { start = NOW - 4000, active = 4000, lastAt = NOW - 1000, zone = "Un'Goro Crater", zones = { ["Un'Goro Crater"] = 5 },
    items = { [11018] = 20, [10286] = 5 }, itemSrc = {}, by = {}, loots = 5, n = {}, money = 0, house = "avg", seen = seen }
end
local before = #db.history
CHAT = {}
session(nil)
MarginGold.endSession(" (idle for 15 minutes)")
check("background session: no chat", #CHAT == 0, CHAT[1])
check("background session: still kept", #db.history == before + 1)
session(true)
MarginGold.endSession(" (idle for 15 minutes)")
check("seen session: one line", #CHAT == 1)
check("short, no code in chat", lastChat():find("MT1:", 1, true) == nil and lastChat():find("/margin gold code", 1, true) ~= nil, lastChat())
check("seen flag not saved", db.history[#db.history].seen == nil)
session(nil)
MarginGold.endSession(" (reset)")
check("reset always says it", #CHAT == 2)
-- opening the window marks the running session
session(nil)
MarginGold.show()
check("window opened: session seen", db.current.seen == true)
done()
