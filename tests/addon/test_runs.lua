-- Dungeon runs note the bosses killed (each once), so each wing of Stratholme or Dire Maul gets its own clear time.
dofile((arg[0]:match("^(.*)/") or ".") .. "/setup.lua")
fireAll("PLAYER_LOGIN")
local d = MarginGold.db()
d.run = { i = "Stratholme", id = 329, start = time(), secs = 0, items = {}, money = 0, loots = 0 }
fireAll("ENCOUNTER_END", 1, "Baron Rivendare", 1, 5, 1)
fireAll("ENCOUNTER_END", 2, "Maleki the Pallid", 1, 5, 0)   -- a wipe doesn't count
fireAll("BOSS_KILL", 1, "Baron Rivendare")                    -- the same boss twice is noted once
fireAll("BOSS_KILL", 3, "Nerub'enkan")
check("bosses noted", d.run.b and #d.run.b == 2 and d.run.b[1] == "Baron Rivendare" and d.run.b[2] == "Nerub'enkan", d.run.b and #d.run.b)
d.run = nil
fireAll("BOSS_KILL", 4, "Hogger")
check("no run, nothing noted", d.run == nil)
-- the GOLD window's Runs tab (8 Dec): your runs, newest first, with your best time in each dungeon marked
do
  local now = time()
  d.runs = {
    { i = "Maraudon", start = now - 3000, secs = 2080, value = 43000 },
    { i = "Dire Maul", start = now - 2000, secs = 2997, value = 45600 },
    { i = "Maraudon", start = now - 1000, secs = 1753, value = 43000 },
  }
  SlashCmdList.MARGINSCANNER("runs")
  local R = MarginToolsRuns
  check("/margin runs opens the Runs tab", R and R.shown)
  check("it has the three tabs", rawget(R, "tabs") and R.tabs.session and R.tabs.week and R.tabs.runs)
  check("most gold first", R.rows[1].l.text:find("Dire Maul", 1, true) ~= nil, R.rows[1].l.text)
  check("same gold: the faster one first", R.rows[2].l.text:find("Maraudon", 1, true) ~= nil and R.rows[2].v.text:find("29:13", 1, true) ~= nil, R.rows[2].v.text)
  check("best time marked", R.rows[2].l.text:find("best", 1, true) ~= nil and not R.rows[3].l.text:find("best", 1, true), R.rows[3].l.text)
  check("three runs this week", tostring(R.sub.text):find("3 runs this week", 1, true) ~= nil, R.sub.text)
  R.tabs.session.scripts.OnClick(R.tabs.session)
  check("Session tab: gold per hour, Runs hides", MarginToolsGold.shown and not R.shown)
end
done()
