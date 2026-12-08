-- Margin Tools: Cultivate (its own addon, needs Margin Tools): while Cultivate is off cooldown, herb sparkles and
-- herb spots on the minimap; both clear the moment it goes on cooldown.
dofile((arg[0]:match("^(.*)/") or ".") .. "/setup.lua")
CV = { SoftTargetInteract = "0", SoftTargetNameplateInteract = "0", SoftTargetInteractRange = "10", SoftTargetInteractArc = "0" }
C_CVar = { GetCVar = function(n) return CV[n] end, SetCVar = function(n, v) CV[n] = v end }
SOFT = nil
UnitExists = function(u) return u == "softinteract" and SOFT ~= nil end
UnitName = function(u) if u == "softinteract" then return SOFT end return "Suln" end
PLATE = CreateFrame("Frame")
C_NamePlate = { GetNamePlateForUnit = function(u) return u == "softinteract" and SOFT and PLATE or nil end }
UnitClass = function() return "Druid", "DRUID" end
CD = 0
C_Spell = { GetSpellInfo = function() return nil end,
  GetSpellCooldown = function() return { startTime = CD > 0 and 1 or 0, duration = CD } end }
IsPlayerSpell = function(id) return id == 20552 end
-- standing in the middle of the first herb route's first point, zone 1000 x 1000 yards
local r
for _, x in ipairs(MarginRoutes) do if x.prof == "Herbalism" then r = x break end end
local p1x, p1y = r.pts:match("^([%d.]+),([%d.]+)")
PMAP, PX, PY = r.map, tonumber(p1x) / 100, tonumber(p1y) / 100
C_Map.GetWorldPosFromMapPos = function(_, v) return 0, { x = v.x * 1000, y = v.y * 1000 } end
GetCVar = function(n) return CV[n] end

dofile(ROOT .. "/addon/MarginCultivate/MarginCultivate.lua")
check("loads as an extension", MarginCultivate and MarginCommands.cultivate ~= nil)
local found = 0
for _, g in ipairs(MarginSettings.GROUPS) do for _, row in ipairs(g[2]) do
  if row.label and row.label:find("Cultivate", 1, true) then found = found + 1 end end end
check("two rows in Settings", found == 2, found)

local spots = MarginCultivate.spots(r.map)
check("herb spots for this zone from the routes", #spots > 10, #spots)
local veins = 0
for _, s in ipairs(spots) do if s[3] and MarginSparkle.isOre(s[3]) then veins = veins + 1 end end
check("herb spots only", veins == 0)

CHAT = {}
fireAll("SPELL_UPDATE_COOLDOWN")
check("ready: the message", lastChat():find("Margin sees Cultivate off CD. Turning on node sparkles until used.", 1, true) ~= nil, lastChat())
check("ready: soft targeting on with no route", CV.SoftTargetInteract == "3")
SOFT = "Peacebloom"
fireAll("PLAYER_SOFT_INTERACT_CHANGED")
check("ready: a herb sparkles", MarginSparkle.here == "Peacebloom" and MarginToolsSparkle.shown)
check("ready: herb spots on the minimap", MarginCultivateMinimap and MarginCultivateMinimap.shown and (MarginCultivate.shownPins or 0) > 0, MarginCultivate.shownPins)
check("the nearest spot is under you", #MarginCultivate.layout() > 0 and MarginCultivate.layout()[1][4] < 1)
local n = #CHAT
fireAll("SPELL_UPDATE_COOLDOWN")
check("the message once", #CHAT == n)

-- Cultivate goes on cooldown: everything clears on that event
CD = 600
fireAll("SPELL_UPDATE_COOLDOWN")
check("on cooldown: minimap spots gone at once", not MarginCultivateMinimap.shown and MarginCultivate.shownPins == 0)
check("on cooldown: settings put back", CV.SoftTargetInteract == "0")
fireAll("PLAYER_SOFT_INTERACT_CHANGED")
check("on cooldown: no sparkle", MarginSparkle.here == nil)

-- the global cooldown alone doesn't count
CD = 1.5
fireAll("SPELL_UPDATE_COOLDOWN")
check("global cooldown only: still ready", MarginCultivate.ready == true)

-- settings: minimap off keeps the sparkle; both off is nothing; no repeat message on a setting change
n = #CHAT
MarginCultivate.command("minimap off")
check("minimap off: spots hidden, sparkle stays", not MarginCultivateMinimap.shown and CV.SoftTargetInteract == "3")
MarginCultivate.command("sparkle off")
check("both off: nothing on", MarginCultivate.ready == false and CV.SoftTargetInteract == "0")
MarginCultivate.command("on")
check("back on: both", MarginCultivateMinimap.shown and CV.SoftTargetInteract == "3")
check("/margin cultivate routes through Margin", (function() SlashCmdList.MARGINSCANNER("cultivate debug") return lastChat():find("Cultivate (20552)", 1, true) ~= nil end)(), lastChat())

-- not a druid: nothing
CD = 600
fireAll("SPELL_UPDATE_COOLDOWN")
UnitClass = function() return "Mage", "MAGE" end
CD = 0
fireAll("SPELL_UPDATE_COOLDOWN")
check("not a druid: nothing", MarginCultivate.ready == false)
done()
