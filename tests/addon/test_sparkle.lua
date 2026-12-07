-- Route sparkle: settings turned on only while a route runs (and put back), the sparkle on the game's soft target
-- when it's a route node, the arrow saying "Here".
dofile((arg[0]:match("^(.*)/") or ".") .. "/setup.lua")
CV = { SoftTargetInteract = "0", SoftTargetNameplateInteract = "0", SoftTargetInteractRange = "10", SoftTargetInteractArc = "0" }
C_CVar = { GetCVar = function(n) return CV[n] end, SetCVar = function(n, v) CV[n] = v end }
SOFT = nil
UnitExists = function(u) return u == "softinteract" and SOFT ~= nil end
UnitName = function(u) if u == "softinteract" then return SOFT end return "Suln" end
PLATE = CreateFrame("Frame")
C_NamePlate = { GetNamePlateForUnit = function(u) return u == "softinteract" and SOFT and PLATE or nil end }

local r = MarginRoutes[1]
PMAP = r.map
MarginRoute.start(r, true)
check("route on: soft targeting turned on", CV.SoftTargetInteract == "3" and CV.SoftTargetNameplateInteract == "1")
check("route on: 40 yards, all around", CV.SoftTargetInteractRange == "40" and CV.SoftTargetInteractArc == "2")
SOFT = "Peacebloom"
fireAll("PLAYER_SOFT_INTERACT_CHANGED")
check("route node near you is noticed", MarginSparkle.here == "Peacebloom", MarginSparkle.here)
check("sparkle shows on it", MarginToolsSparkle and MarginToolsSparkle.shown)
-- a vein on a herb route doesn't count (and a herb on an ore route)
SOFT = r.prof == "Mining" and "Peacebloom" or "Small Thorium Vein"
fireAll("PLAYER_SOFT_INTERACT_CHANGED")
check("other profession's node: no sparkle", MarginSparkle.here == nil and not MarginToolsSparkle.shown, MarginSparkle.here)
SOFT = "Peacebloom"
fireAll("PLAYER_SOFT_INTERACT_CHANGED")
-- WoW: Forever: no name for a soft-targeted game object, only its GUID (object 1617 = Silverleaf)
SOFT = nil
UnitGUID = function(u) if u == "softinteract" then return SOFTGUID end end
SOFTGUID = "GameObject-0-34806-1-11332127-1617-BC1324A54B"
PLATES = { { namePlateUnitToken = "nameplate3" } }
C_NamePlate.GetNamePlateForUnit = function() return nil end
C_NamePlate.GetNamePlates = function() return PLATES end
local ug = UnitGUID
UnitGUID = function(u) if u == "nameplate3" then return SOFTGUID end return ug(u) end
fireAll("PLAYER_SOFT_INTERACT_CHANGED")
check("node recognised from its GUID", MarginSparkle.here == "Silverleaf", MarginSparkle.here)
check("sparkle on its nameplate (found by GUID)", MarginToolsSparkle.shown)
SOFTGUID = nil
SOFT = "Mailbox"
fireAll("PLAYER_SOFT_INTERACT_CHANGED")
check("not a node: no sparkle", MarginSparkle.here == nil and not MarginToolsSparkle.shown)
SOFT = "Peacebloom"
fireAll("PLAYER_SOFT_INTERACT_CHANGED")
MarginRoute.stop()
check("route off: settings put back", CV.SoftTargetInteract == "0" and CV.SoftTargetNameplateInteract == "0" and CV.SoftTargetInteractRange == "10" and CV.SoftTargetInteractArc == "0")
check("route off: sparkle gone", MarginSparkle.here == nil and not MarginToolsSparkle.shown)
-- in combat the change waits for the fight to end
InCombatLockdown = function() return true end
MarginRoute.start(r, true)
check("in combat: nothing changed yet", CV.SoftTargetInteract == "0")
InCombatLockdown = function() return false end
fireAll("PLAYER_REGEN_ENABLED")
check("after combat: turned on", CV.SoftTargetInteract == "3")
fireAll("PLAYER_LOGOUT")
check("logging out puts settings back", CV.SoftTargetInteract == "0")
MarginRoute.stop()
-- every node, always (1.7.17): no route, any profession
UnitGUID = ug
C_NamePlate.GetNamePlateForUnit = function(u) return u == "softinteract" and SOFT and PLATE or nil end
SOFT = "Small Thorium Vein"
fireAll("PLAYER_SOFT_INTERACT_CHANGED")
check("no route: no sparkle by default", MarginSparkle.here == nil)
MarginSparkle.setAll(true)
check("every node on: soft targeting turned on with no route", CV.SoftTargetInteract == "3")
fireAll("PLAYER_SOFT_INTERACT_CHANGED")
check("every node on: a vein sparkles with no route", MarginSparkle.here == "Small Thorium Vein" and MarginToolsSparkle.shown, MarginSparkle.here)
MarginRoute.start(r, true)
SOFT = r.prof == "Mining" and "Peacebloom" or "Small Thorium Vein"
fireAll("PLAYER_SOFT_INTERACT_CHANGED")
check("every node on: the other profession's node sparkles on a route too", MarginSparkle.here == SOFT, MarginSparkle.here)
MarginRoute.stop()
check("route stops: still on (every node)", CV.SoftTargetInteract == "3")
MarginSparkle.setAll(false)
check("every node off: settings put back", CV.SoftTargetInteract == "0")
done()
