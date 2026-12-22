-- Each character keeps its own market (12/21/2026).
dofile("tests/addon/setup.lua")
local d = MarginGold.db()
local who, faction = "Suln", "Horde"
UnitName = function() return who end
GetRealmName = function() return "" end
UnitFactionGroup = function() return faction end
MarginPrices.houses = { { key = "1:113", name = "Horde \194\183 PvP Market", ruleset = "busy" }, { key = "1:114", name = "Horde \194\183 Normal Market", ruleset = "busy" },
  { key = "1:110", name = "Alliance \194\183 PvP Market", ruleset = "busy" }, { key = "1:116", name = "Blackwater \194\183 PvP Market", ruleset = "quiet" } }
local function login(n, f) who, faction = n, f or "Horde" fireAll("PLAYER_LOGIN") end
d.houseOf, d.houseBase, d.house = nil, nil, "1:113"
login("Main") check("nothing changes for the character you play", d.house == "1:113" and d.houseBase == "1:113")
login("Alt") check("a new character starts on your usual market", d.house == "1:113")
MarginGold.setHouse("1:114")
login("Main") check("an alt's pick stays the alt's", d.house == "1:113", d.house)
login("Alt") check("and is there when it's back", d.house == "1:114", d.house)
login("Ally", "Alliance") check("the other faction: the same ruleset's market", d.house == "1:110", d.house)
MarginGold.setHouse("1:116") login("Main") login("Ally", "Alliance") check("Blackwater can be picked", d.house == "1:116", d.house)
d.houseBase = "1:116" login("Third") check("Blackwater as the usual one isn't swapped", d.house == "1:116", d.house)
d.houseOf["@Gone|Horde"] = "9:999" login("Gone") check("a market that's gone: no error", d.house ~= nil and d.house ~= "9:999")
d.houseOf, d.houseBase, d.house = nil, nil, nil
login("Fresh") check("no market yet: still none", d.house == nil, tostring(d.house))
MarginGold.setHouse("1:114") login("Fresh2") check("the first pick is the usual one from then on", d.house == "1:114", tostring(d.house))
done()
