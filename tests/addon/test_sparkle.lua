-- Route sparkle: settings turned on only while a route runs (and put back), the sparkle on the game's soft target
-- when it's a route node, the arrow saying "Here".
dofile((arg[0]:match("^(.*)/") or ".") .. "/setup.lua")
CV = { SoftTargetInteract = "0", SoftTargetNameplateInteract = "0" }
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
SOFT = "Peacebloom"
fireAll("PLAYER_SOFT_INTERACT_CHANGED")
check("route node near you is noticed", MarginSparkle.here == "Peacebloom", MarginSparkle.here)
check("sparkle shows on it", MarginToolsSparkle and MarginToolsSparkle.shown)
SOFT = "Mailbox"
fireAll("PLAYER_SOFT_INTERACT_CHANGED")
check("not a node: no sparkle", MarginSparkle.here == nil and not MarginToolsSparkle.shown)
SOFT = "Peacebloom"
fireAll("PLAYER_SOFT_INTERACT_CHANGED")
MarginRoute.stop()
check("route off: settings put back", CV.SoftTargetInteract == "0" and CV.SoftTargetNameplateInteract == "0")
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
done()
