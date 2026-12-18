-- Dungeon leaderboards in the addon (1.9): the opt-in name for uploads, and this week's board with your rank.
dofile((arg[0]:match("^(.*)/") or ".") .. "/setup.lua")
local IT, S = MarginItems, MarginSettings
local d = MarginGold.db()
d.house = "1:113"
local function spec(label)
  for _, g in ipairs(S.GROUPS) do for _, s in ipairs(g[2]) do if s.label == label and not s.feature then return s end end end
end
-- the name only goes in uploads when "Show me" is on and a name is set
spec("Leaderboard name").set(d, "Thornwick")
check("a name alone isn't shared", d.board == nil)
spec("Show me on the leaderboards").set(d, true)
check("on: uploads carry the name", d.board == "Thornwick", d.board)
spec("Leaderboard name").set(d, "  ")
check("a blank name: nothing shared", d.board == nil)
spec("Leaderboard name").set(d, "Thornwick")
spec("Show me on the leaderboards").set(d, false)
check("off: the name stays saved, not shared", d.board == nil and d.boardName == "Thornwick")
-- the settings row is a text box
MarginSettings.open()
local box
for _, r in ipairs(MarginToolsSettings.rows) do if r.spec.kind == "text" then box = r.ctl end end
box.text = "Velaine"
box.scripts.OnEnterPressed(box)
check("typing a name saves it", d.boardName == "Velaine")

-- the week starts Tuesday 16:00 UTC
local fri = os.time({ year = 2026, month = 12, day = 18, hour = 18, isdst = false }) - (os.time() - os.time(os.date("!*t")))
local ws = IT.weekStart(fri)
local u = os.date("!*t", ws)
check("week start: a Tuesday at 16:00 UTC", u.wday == 3 and u.hour == 16 and u.min == 0, os.date("!%c", ws))
check("within the last week", fri - ws >= 0 and fri - ws < 7 * 86400)

-- this week's board, with your rank
NOW = IT.weekStart(NOW) + 3 * 86400   -- (the tests' clock: three days into a week)
MarginPrices.boards = { ["Scholomance"] = {
  fast = { { "Thornwick", 1500 }, { "", 1600 }, { "Velaine", 1700 } },
  gph = { { "Velaine", 2120000 }, { "Thornwick", 1500000 } },
  gold = { { "", 880000 } } } }
d.runs = { { i = "Scholomance", start = NOW - 3600, clear = 1650, secs = 1700, value = 600000 },
  { i = "Scholomance", start = NOW - 9 * 86400, clear = 1000, secs = 1100, value = 999999 },   -- last week
  { i = "Scholomance", start = NOW - 1800, secs = 900, value = 99999999 } }                     -- not a full clear
local fast, gph, gold = IT.myBest("Scholomance")
check("your best this week: full clears only", fast == 1650 and gold == 600000, tostring(fast) .. " " .. tostring(gold))
local lines = IT.boardLines("Scholomance")
check("fastest line: leader and your rank", lines[2]:find("Thornwick", 1, true) and lines[2]:find("(#3)", 1, true), lines[2])
check("a player who didn't opt in", lines[4]:find("A Margin player", 1, true), lines[4])
check("gold per hour rank", lines[3]:find("(#3)", 1, true), lines[3])
check("rank past 10", IT.rank({ {1,1},{1,1},{1,1},{1,1},{1,1},{1,1},{1,1},{1,1},{1,1},{1,1} }, 9, true) == nil)
local none = IT.boardLines("Maraudon")
check("no board yet: says so", none[2]:find("no full clears yet", 1, true), none[2])
-- in the dungeon list's opened view
MarginPrices.dungeons = { ["1:113"] = { { "Scholomance", 740000, 270000, 34, "58-60", 5, 0, {} } } }
MarginHome.toggle()
IT.showDungeons()
local V = IT.frame()
V.rows[1].scripts.OnClick(V.rows[1])
local all = {}
for _, l in ipairs(V.open.lines) do all[#all + 1] = tostring(l.text) end
check("opened dungeon shows this week's board", table.concat(all, "\n"):find("THIS WEEK'S BOARD", 1, true), table.concat(all, " / "))
done()
