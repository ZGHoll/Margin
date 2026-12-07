-- Margin Tools route sparkle: while a farm route is running, the herb or ore node the game picks out near you (its
-- "soft target") gets a Margin gold sparkle, and the route arrow says "Here: Peacebloom". WoW: Forever has retail's
-- soft-target system; Margin only turns on the parts it needs while a route runs and puts them back afterwards.
-- Settings can't change in combat, so that waits until the fight ends. /margin sparkle on|off.

local SP = {}
MarginSparkle = SP

local GOLDC = "|cffd6b26a"
local function say(t) DEFAULT_CHAT_FRAME:AddMessage(GOLDC .. "Margin Tools|r: " .. t) end
local function gdb() return MarginGold and MarginGold.db and MarginGold.db() end
local function on() local d = gdb() return not (d and d.sparkle == false) end
-- Cultivate (1.7.17): druids on Forever can gather herbs with Cultivate. While it's off cooldown, herbs near you
-- sparkle (route or not, Herbalism or not) until you use it. Settings > Routes and gathering, or
-- /margin sparkle cultivate on|off.
local cultReady = false
local function cultOn() local d = gdb() return not (d and d.cultivateSparkle == false) end
local function allOn() return cultReady and cultOn() and on() end
SP.allOn = allOn

-- The game settings the sparkle needs: interact soft-targeting on, and a nameplate on the soft target to hang the
-- sparkle from. Only changed if they're off; the old values are kept and put back when the route stops.
-- Range and arc: pick nodes up to 40 yards away, all around you (not only straight ahead).
-- Icons: the game's own marker above the object it picked out (shows without nameplates, which WoW: Forever doesn't
-- give game objects here).
local CVARS = { SoftTargetInteract = "3", SoftTargetNameplateInteract = "1", SoftTargetInteractRange = "40",
  SoftTargetInteractArc = "2", SoftTargetIconGameObject = "1", SoftTargetIconInteract = "1" }
local function getCVar(n)
  if C_CVar and C_CVar.GetCVar then return C_CVar.GetCVar(n) end
  return GetCVar and GetCVar(n)
end
local function setCVar(n, v)
  if C_CVar and C_CVar.SetCVar then return pcall(C_CVar.SetCVar, n, v) end
  if SetCVar then return pcall(SetCVar, n, v) end
end

-- /margin sparkle range 60: try a longer reach (the game may cap it; other addons quote about 40 yards).
local function rangeWanted()
  local d = gdb()
  return tostring(d and tonumber(d.sparkleRange) or 40)
end

local pending   -- "on" / "off" waiting for combat to end
local function apply(want)
  local d = gdb()
  if not d then return end
  if InCombatLockdown and InCombatLockdown() then pending = want return end
  pending = nil
  if want == "on" then
    d.sparkleOld = d.sparkleOld or {}
    for n, v in pairs(CVARS) do
      if n == "SoftTargetInteractRange" then v = rangeWanted() end
      local cur = getCVar(n)
      if cur ~= nil and cur ~= v then
        if d.sparkleOld[n] == nil then d.sparkleOld[n] = cur end
        setCVar(n, v)
      end
    end
  else
    for n, v in pairs(d.sparkleOld or {}) do setCVar(n, v) end
    d.sparkleOld = nil
  end
end

-- Herb and ore names Margin's routes use (from Routes.lua).
local nodeNames
local function isNode(name)
  if not nodeNames then
    nodeNames = {}
    for _, n in ipairs(MarginRouteNodes or {}) do nodeNames[n] = true end
  end
  return name and nodeNames[name]
end

-- Ore nodes are veins and deposits (Copper Vein, Truesilver Deposit, Ooze Covered Thorium Vein); the rest are herbs.
function SP.isOre(name) return name:find("Vein", 1, true) ~= nil or name:find("Deposit", 1, true) ~= nil end

-- ---------------------------------------------------------------- the sparkle
local spark
local function build()
  local f = CreateFrame("Frame", "MarginToolsSparkle", UIParent)
  f:SetSize(72, 72)
  f:SetFrameStrata("BACKGROUND")
  f.glow = f:CreateTexture(nil, "ARTWORK")
  f.glow:SetAllPoints()
  f.glow:SetTexture("Interface\\Cooldown\\star4")
  f.glow:SetBlendMode("ADD")
  f.glow:SetVertexColor(0.95, 0.80, 0.42, 0.9)
  f.ring = f:CreateTexture(nil, "OVERLAY")
  f.ring:SetPoint("CENTER")
  f.ring:SetSize(46, 46)
  f.ring:SetTexture("Interface\\Cooldown\\starburst")
  f.ring:SetBlendMode("ADD")
  f.ring:SetVertexColor(0.84, 0.70, 0.42, 0.7)
  f.label = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  f.label:SetPoint("BOTTOM", f, "TOP", 0, 2)
  f.label:SetTextColor(0.95, 0.86, 0.6)
  -- a slow turn and a gentle pulse
  local spin = f.glow.CreateAnimationGroup and f.glow:CreateAnimationGroup()
  if spin and spin.CreateAnimation then
    local r = spin:CreateAnimation("Rotation")
    if r then r:SetDegrees(-360) r:SetDuration(6) end
    spin:SetLooping("REPEAT")
    spin:Play()
  end
  local pulse = f.ring.CreateAnimationGroup and f.ring:CreateAnimationGroup()
  if pulse and pulse.CreateAnimation then
    local a = pulse:CreateAnimation("Alpha")
    if a then a:SetFromAlpha(0.35) a:SetToAlpha(0.9) a:SetDuration(0.9) end
    pulse:SetLooping("BOUNCE")
    pulse:Play()
  end
  f:Hide()
  return f
end

SP.here = nil   -- the route node the game has picked out near you (its name), or nil

-- The node the game has soft-targeted. WoW: Forever doesn't give addons a soft-targeted game object's name, but its
-- GUID ("GameObject-0-...-<object ID>-...") has the object ID, which Routes.lua maps to the node's name.
local function softNode()
  local guid = UnitGUID and UnitGUID("softinteract")
  local kind, id
  if guid then kind, id = guid:match("^(%a+)%-%d+%-%d+%-%d+%-%d+%-(%d+)") end
  local name = kind == "GameObject" and MarginRouteNodeIDs and MarginRouteNodeIDs[tonumber(id)] or nil
  if not name and UnitExists and UnitExists("softinteract") then name = UnitName("softinteract") end
  return name, guid
end
SP.softNode = softNode

-- The nameplate the game gave the soft target (to hang the sparkle on): by unit token, or by matching its GUID.
local function plateFor(guid)
  local NP = C_NamePlate
  if not NP then return nil end
  local plate = NP.GetNamePlateForUnit and NP.GetNamePlateForUnit("softinteract")
  if plate or not (guid and NP.GetNamePlates) then return plate end
  for _, p in ipairs(NP.GetNamePlates() or {}) do
    local token = p.namePlateUnitToken or (p.UnitFrame and p.UnitFrame.unit)
    if token and UnitGUID(token) == guid then return p end
  end
  return nil
end

local function update()
  local running = MarginRoute and MarginRoute.running and MarginRoute.running()
  local all = allOn()
  local name, guid
  if running or all then name, guid = softNode() end
  if not isNode(name) then name = nil end
  -- only nodes for the route you're running: no thorium vein sparkle on a herb route (unless every node is on)
  if name and running and running.prof and SP.isOre(name) ~= (running.prof == "Mining") then
    if not (all and not SP.isOre(name)) then name = nil end   -- Cultivate ready: herbs count on an ore route too
  end
  if name and not running and all and SP.isOre(name) then name = nil end   -- Cultivate is herbs only
  SP.here = name
  if not (name and on()) then
    if spark then spark:Hide() end
    return
  end
  local plate = plateFor(guid)
  if not plate then   -- no nameplate to hang it on: the arrow still says "Here"
    if spark then spark:Hide() end
    return
  end
  spark = spark or build()
  spark:ClearAllPoints()
  spark:SetPoint("CENTER", plate, "CENTER", 0, 10)
  spark.label:SetText(name)   -- (the game's font has no star symbol)
  spark:Show()
end
SP.update = update

-- MarginRoute calls this when a route starts or stops.
local poll   -- the four-times-a-second look, below
function SP.onRoute(running)
  local want = (running or allOn()) and on()
  if want then apply("on") else apply("off") end
  if poll then if want then poll:Show() else poll:Hide() end end
  update()
end
local function routeNow() return MarginRoute and MarginRoute.running and MarginRoute.running() end
-- Is Cultivate known and off cooldown? Forever's Cultivate is spell 20552 (by name as a fallback).
local CULTIVATE = 20552
-- Known by this character? (Several ways: clients differ in which of these they have.)
function SP.knows(id)
  if IsPlayerSpell and IsPlayerSpell(id) then return true end
  if IsSpellKnown and IsSpellKnown(id) then return true end
  if IsSpellKnownOrOverridesKnown and IsSpellKnownOrOverridesKnown(id) then return true end
  if C_SpellBook and C_SpellBook.IsSpellKnown then local ok, r = pcall(C_SpellBook.IsSpellKnown, id) if ok and r then return true end end
  if C_SpellBook and C_SpellBook.IsSpellInSpellBook then local ok, r = pcall(C_SpellBook.IsSpellInSpellBook, id) if ok and r then return true end end
  return false
end
local cultID
local function cultivateID()
  if cultID ~= nil then return cultID or nil end
  if SP.knows(CULTIVATE) then cultID = CULTIVATE return CULTIVATE end
  local id
  if C_Spell and C_Spell.GetSpellInfo then
    local ok, info = pcall(C_Spell.GetSpellInfo, "Cultivate")
    if ok and type(info) == "table" then id = info.spellID end
  end
  if not id and GetSpellInfo then id = select(7, GetSpellInfo("Cultivate")) end
  cultID = id or false
  return id
end
local function cultivateReady()
  local id = cultivateID()
  if not id then return false end
  if not SP.knows(id) then return false end
  local start, dur
  if C_Spell and C_Spell.GetSpellCooldown then
    local ok, cd = pcall(C_Spell.GetSpellCooldown, id)
    if ok and type(cd) == "table" then start, dur = cd.startTime, cd.duration end
  elseif GetSpellCooldown then
    start, dur = GetSpellCooldown(id)
  end
  return (start or 0) == 0 or (dur or 0) <= 1.5   -- (1.5 s: only the global cooldown)
end
function SP.checkCultivate()
  local was = cultReady
  cultReady = cultOn() and on() and cultivateReady() or false
  if cultReady == was then return end
  if cultReady then say("Margin sees Cultivate off CD. Turning on node sparkles until used.") end
  SP.onRoute(routeNow())
end
function SP.setCultivate(v)
  local d = gdb()
  if not d then return end
  d.cultivateSparkle = (v == false) and false or nil
  SP.checkCultivate()
end

-- Also look four times a second while a route runs (the game doesn't always announce a new soft target).
poll = CreateFrame("Frame")
poll:Hide()   -- shown only while a route runs (SP.onRoute): no work every frame otherwise
local since = 0
poll:SetScript("OnUpdate", function(_, dt)
  since = since + dt
  if since < 0.25 then return end
  since = 0
  if routeNow() or allOn() then pcall(update) end
end)

local ev = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_SOFT_INTERACT_CHANGED", "NAME_PLATE_UNIT_ADDED", "NAME_PLATE_UNIT_REMOVED",
    "PLAYER_REGEN_ENABLED", "PLAYER_LOGOUT", "PLAYER_ENTERING_WORLD" }) do
  pcall(ev.RegisterEvent, ev, e)
end
ev:SetScript("OnEvent", function(_, event)
  if event == "PLAYER_REGEN_ENABLED" then
    if pending then apply(pending) end
    return
  end
  if event == "PLAYER_LOGOUT" then apply("off") return end   -- never leave the settings changed
  if event == "PLAYER_ENTERING_WORLD" then cultID = nil pcall(SP.checkCultivate) return end
  pcall(update)
end)

-- /margin sparkle on|off
function SP.command(rest)
  local d = gdb()
  if not d then return end
  local a = ((rest or ""):match("^(%S*)") or ""):lower()
  if a == "debug" then
    local running = MarginRoute and MarginRoute.running and MarginRoute.running()
    local name, guid = softNode()
    local plate = plateFor(guid)
    local plates = C_NamePlate and C_NamePlate.GetNamePlates and #(C_NamePlate.GetNamePlates() or {}) or 0
    say(string.format("sparkle %s, route running %s, in combat %s", on() and "ON" or "OFF", tostring(running ~= nil),
      tostring(InCombatLockdown and InCombatLockdown() or false)))
    for n in pairs(CVARS) do say(n .. " = " .. tostring(getCVar(n))) end
    say(string.format("game's soft target: %s (%s); a route node: %s; nameplate: %s", tostring(name),
      tostring(UnitGUID and UnitGUID("softinteract") or "no guid"), tostring(isNode(name) and true or false), tostring(plate ~= nil) .. " (" .. plates .. " nameplates shown)"))
    say("your target: " .. tostring(UnitName and UnitName("target") or "none") .. " (a target of your own can take the soft target's place)")
    local cs, cd = "?", "?"
    if C_Spell and C_Spell.GetSpellCooldown then
      local ok, c = pcall(C_Spell.GetSpellCooldown, CULTIVATE)
      if ok and type(c) == "table" then cs, cd = tostring(c.startTime), tostring(c.duration) end
    elseif GetSpellCooldown then cs, cd = GetSpellCooldown(CULTIVATE) end
    say(string.format("Cultivate (20552): class %s, known %s, cooldown start %s duration %s, ready %s, setting %s, sparkles on %s",
      tostring(UnitClass and select(2, UnitClass("player"))), tostring(SP.knows(CULTIVATE)), tostring(cs), tostring(cd),
      tostring(cultivateReady()), cultOn() and "on" or "off", tostring(allOn())))
    return
  end
  if a == "range" then
    local yards = tonumber((rest or ""):match("range%s+(%d+)"))
    if yards and yards >= 5 and yards <= 100 then
      d.sparkleRange = yards
      local running = MarginRoute and MarginRoute.running and MarginRoute.running()
      if running then apply("on") setCVar("SoftTargetInteractRange", tostring(yards)) end
      say("the sparkle now reaches up to " .. yards .. " yards" .. (running and "" or " (from your next route)") ..
        ". The game may not go that far: walk away from a herb and see where the sparkle stops.")
    else
      say("the sparkle reaches up to " .. rangeWanted() .. " yards. /margin sparkle range 60 to try further (5 to 100).")
    end
    return
  end
  if a == "cultivate" then
    local b = ((rest or ""):match("^%S+%s+(%S+)") or ""):lower()
    SP.setCultivate(b ~= "off")
    say("herb sparkle while Cultivate is ready: " .. (cultOn() and "ON" or "OFF") .. ". /margin sparkle cultivate on|off")
    return
  end
  if a == "on" then d.sparkle = nil elseif a == "off" then d.sparkle = false end
  local running = MarginRoute and MarginRoute.running and MarginRoute.running()
  SP.onRoute(running ~= nil)
  say("the gold sparkle on route nodes near you is " .. (d.sparkle == false and "OFF" or "ON") .. ". /margin sparkle on|off")
end

-- Cultivate: look when cooldowns change or you cast, and every few seconds (a cooldown ending has no event of its
-- own). Only for druids.
local cev = CreateFrame("Frame")
for _, e in ipairs({ "SPELL_UPDATE_COOLDOWN", "UNIT_SPELLCAST_SUCCEEDED", "SPELLS_CHANGED", "PLAYER_LOGIN" }) do pcall(cev.RegisterEvent, cev, e) end
local function isDruid() return UnitClass and select(2, UnitClass("player")) == "DRUID" end
cev:SetScript("OnEvent", function(_, event, unit)
  if not isDruid() then return end
  if event == "UNIT_SPELLCAST_SUCCEEDED" and unit ~= "player" then return end
  if event == "SPELLS_CHANGED" then cultID = nil end
  pcall(SP.checkCultivate)
  if event == "PLAYER_LOGIN" and C_Timer and C_Timer.NewTicker then
    C_Timer.NewTicker(5, function() pcall(SP.checkCultivate) end)
  end
end)
