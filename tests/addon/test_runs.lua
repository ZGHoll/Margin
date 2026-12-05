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
done()
