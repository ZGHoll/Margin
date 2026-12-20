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
    { i = "Maraudon", start = now - 3000, secs = 2080, clear = 2000, value = 43000 },
    { i = "Dire Maul", start = now - 2000, secs = 2997, value = 45600 },
    { i = "Maraudon", start = now - 1000, secs = 1753, clear = 1700, value = 43000 },
    { i = "Maraudon", start = now - 500, secs = 300, value = 0 },   -- a short visit, no clear: never "best"
  }
  SlashCmdList.MARGINSCANNER("runs")
  local R = MarginToolsRuns
  check("/margin runs opens the Runs tab", R and R.shown)
  check("it has the three tabs", rawget(R, "tabs") and R.tabs.session and R.tabs.week and R.tabs.runs)
  check("most gold first", R.rows[1].l.text:find("Dire Maul", 1, true) ~= nil, R.rows[1].l.text)
  check("same gold: the faster one first", R.rows[2].l.text:find("Maraudon", 1, true) ~= nil and R.rows[2].v.text:find("29:13", 1, true) ~= nil, R.rows[2].v.text)
  check("best time marked", R.rows[2].l.text:find("best", 1, true) ~= nil and not R.rows[3].l.text:find("best", 1, true), R.rows[3].l.text)
  check("four runs this week", tostring(R.sub.text):find("4 runs this week", 1, true) ~= nil, R.sub.text)
  R.tabs.session.scripts.OnClick(R.tabs.session)
  check("Session tab: gold per hour, Runs hides", MarginToolsGold.shown and not R.shown)
end
-- In a group, loot won on a roll and your share of coins someone else looted arrive with no loot window of yours
-- open: inside a run they count (12/11/2026, group runs read low before)
do
  local iii = IsInInstance
  IsInInstance = function() return true, "party" end
  d.run = { i = "Stratholme", id = 329, start = time(), secs = 0, inAt = time(), items = {}, money = 0, loots = 0 }
  fireAll("CHAT_MSG_LOOT", "You receive loot: |cffa335ee|Hitem:13505::::::::60:::::|h[Runeblade of Baron Rivendare]|h|r.")
  check("a roll won after the loot window closed counts in the run", d.run.items[13505] == 1, d.run.items[13505])
  fireAll("CHAT_MSG_LOOT", "You receive item: |cffffffff|Hitem:2589::::::::60:::::|h[Linen Cloth]|h|rx5.")
  check("a quest item handed to you doesn't", d.run.items[2589] == nil)
  fireAll("CHAT_MSG_MONEY", "Your share of the loot is 1 Gold, 23 Silver, 4 Copper.")
  check("your share of split coins counts", d.run.money == 12304, d.run.money)
  check("money text read in the game's words", MarginGold.moneyFromText("Your share of the loot is 45 Silver.") == 4500)
  d.run.inAt = nil
  fireAll("CHAT_MSG_MONEY", "Your share of the loot is 9 Silver.")
  check("outside the run (zoned out): not counted", d.run.money == 12304, d.run.money)
  IsInInstance = iii
  d.run = nil
end
-- Blackwater's cut is 15%, a faction house's 5% (12/11/2026: everything was valued at 5%)
do
  local old = MarginPrices
  MarginPrices = { houses = { { key = "1:116", name = "Blackwater \194\183 Gold Market" }, { key = "1:113", name = "Horde \194\183 Gold Market" } },
    prices = { ["1:116"] = { [12359] = 10000 }, ["1:113"] = { [12359] = 10000 } }, smelting = {} }
  check("Blackwater cut 15%", MarginGold.cutFor("1:116") == 0.15)
  check("faction house cut 5%", MarginGold.cutFor("1:113") == 0.05)
  local h = d.house
  d.house = "1:116"
  check("an item at Blackwater is worth its price less 15%", MarginGold.valueOf(12359) == 8500, MarginGold.valueOf(12359))
  d.house = "1:113"
  check("at a faction house, less 5%", MarginGold.valueOf(12359) == 9500, MarginGold.valueOf(12359))
  d.house = h
  MarginPrices = old
end
done()
