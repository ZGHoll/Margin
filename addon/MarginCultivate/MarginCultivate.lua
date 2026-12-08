-- Margin Tools: Cultivate. Druids on WoW: Forever can gather herbs with Cultivate (spell 20552). While it's off
-- cooldown: herbs near you get Margin's gold sparkle (route or not, Herbalism or not), and the herb spots Margin knows
-- for this zone (from its farm routes) show on the minimap. Both clear the moment Cultivate goes on cooldown.
-- Needs Margin Tools (MarginScanner) and uses only its extension contract:
--   MarginSparkle.setHerbsAnywhere(key, on), MarginSparkle.isOre(name)
--   MarginRoute.mapSize(map), MarginRoute.minimapRadius(), MarginRoute.playerPos()
--   MarginRoutes, MarginRouteNodes (Routes.lua), MarginCommands (MarginScanner.lua), MarginSettings.GROUPS,
--   MarginGold.db() (settings are kept in Margin Tools' saved settings)
-- /margin cultivate, /margin cultivate on|off, sparkle on|off, minimap on|off, debug.

local MC = {}
MarginCultivate = MC

local CULTIVATE = 20552
local MAX_PINS = 30
local GOLDC = "|cffd6b26a"
local HERB = { 0.47, 0.85, 0.45 }   -- the minimap herb spots: green, so they don't look like route dots
local DOT = "Interface\\AddOns\\MarginScanner\\Media\\Dot"

local function say(t) DEFAULT_CHAT_FRAME:AddMessage(GOLDC .. "Margin Tools|r: " .. t) end
local function gdb() return MarginGold and MarginGold.db and MarginGold.db() end
local function sparkleOn() local d = gdb() return not (d and d.cultivateSparkle == false) end
local function minimapOn() local d = gdb() return not (d and d.cultivateMinimap == false) end
local function isDruid() return UnitClass and select(2, UnitClass("player")) == "DRUID" end

-- ---------------------------------------------------------------- is Cultivate ready?
-- Known by this character? (Several ways: clients differ in which of these they have.)
function MC.knows(id)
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
  if MC.knows(CULTIVATE) then cultID = CULTIVATE return CULTIVATE end
  local id
  if C_Spell and C_Spell.GetSpellInfo then
    local ok, info = pcall(C_Spell.GetSpellInfo, "Cultivate")
    if ok and type(info) == "table" then id = info.spellID end
  end
  if not id and GetSpellInfo then id = select(7, GetSpellInfo("Cultivate")) end
  cultID = id or false
  return id
end

local function cooldown(id)
  if C_Spell and C_Spell.GetSpellCooldown then
    local ok, cd = pcall(C_Spell.GetSpellCooldown, id)
    if ok and type(cd) == "table" then return cd.startTime, cd.duration end
  elseif GetSpellCooldown then
    return GetSpellCooldown(id)
  end
end

local function cultivateReady()
  local id = cultivateID()
  if not (id and MC.knows(id)) then return false end
  local start, dur = cooldown(id)
  return (start or 0) == 0 or (dur or 0) <= 1.5   -- (1.5 s: only the global cooldown)
end

-- ---------------------------------------------------------------- herb spots on the minimap
-- Every herb point on Margin's Herbalism routes for a zone, once per zone (points closer than 0.3% merged).
local spotsByMap = {}
local function nums(v)
  if type(v) == "table" then return v end
  local t = {}
  for x in (v or ""):gmatch("[^,]+") do t[#t + 1] = tonumber(x) end
  return t
end
function MC.spots(map)
  if spotsByMap[map] then return spotsByMap[map] end
  local list, seen = {}, {}
  for _, r in ipairs(MarginRoutes or {}) do
    if r.map == map and r.prof == "Herbalism" then
      local pts, ni = nums(r.pts), nums(r.ni)
      for i = 1, math.floor(#pts / 2) do
        local x, y = pts[i * 2 - 1], pts[i * 2]
        local name = MarginRouteNodes and MarginRouteNodes[ni[i] or 0]
        local key = math.floor(x / 0.3) .. ":" .. math.floor(y / 0.3)
        if x and y and not seen[key] and not (name and MarginSparkle and MarginSparkle.isOre(name)) then
          seen[key] = true
          list[#list + 1] = { x, y, name }
        end
      end
    end
  end
  spotsByMap[map] = list
  return list
end

local mini
local function buildMini()
  if not Minimap then return nil end
  local m = CreateFrame("Frame", "MarginCultivateMinimap", Minimap)
  m:SetAllPoints()
  m:SetFrameLevel((Minimap:GetFrameLevel() or 0) + 6)
  m.pins = {}
  for i = 1, MAX_PINS do
    local p = CreateFrame("Frame", nil, m)
    p:SetSize(8, 8)
    p.t = p:CreateTexture(nil, "OVERLAY")
    p.t:SetAllPoints()
    p.t:SetTexture(DOT)
    p.t:SetVertexColor(HERB[1], HERB[2], HERB[3], 0.95)
    if p.EnableMouse then p:EnableMouse(true) end
    p:SetScript("OnEnter", function(self)
      if not GameTooltip then return end
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:AddLine(self.herb or "Herb spot", HERB[1], HERB[2], HERB[3])
      GameTooltip:AddLine("A herb spot from Margin's routes. Cultivate is ready.", 0.8, 0.8, 0.8, true)
      GameTooltip:Show()
    end)
    p:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    p:Hide()
    m.pins[i] = p
  end
  m:Hide()
  return m
end

-- Where each spot sits on the minimap right now (offsets from its centre, nearest first).
function MC.layout()
  local MR = MarginRoute
  if not (MR and MR.playerPos and MR.mapSize and MR.minimapRadius and Minimap) then return {} end
  local map, px, py = MR.playerPos()
  local size = map and MR.mapSize(map)
  if not (size and px and py) then return {} end
  local half = Minimap:GetWidth() / 2
  local scale = half / MR.minimapRadius()
  local rotate = GetCVar and GetCVar("rotateMinimap") == "1"
  local facing = rotate and GetPlayerFacing and GetPlayerFacing() or 0
  local cosF, sinF = math.cos(facing), math.sin(facing)
  local out = {}
  for _, s in ipairs(MC.spots(map)) do
    local east = (s[1] / 100 - px) * size[1]
    local south = (s[2] / 100 - py) * size[2]
    if rotate then east, south = east * cosF - south * sinF, east * sinF + south * cosF end
    local ox, oy = east * scale, -south * scale
    local dist = math.sqrt(ox * ox + oy * oy)
    if dist <= half - 4 then out[#out + 1] = { ox, oy, s[3], dist } end
  end
  table.sort(out, function(a, b) return a[4] < b[4] end)
  return out
end

local function drawMini()
  if not mini then return end
  local spots = MC.layout()
  for i = 1, MAX_PINS do
    local p, s = mini.pins[i], spots[i]
    if s then
      p:ClearAllPoints()
      p:SetPoint("CENTER", Minimap, "CENTER", s[1], s[2])
      p.herb = s[3]
      p:Show()
    else
      p:Hide()
    end
  end
  MC.shownPins = math.min(#spots, MAX_PINS)
end

-- Redraw five times a second while shown (you move, the minimap turns or zooms).
local since = 0
local function onUpdate(_, dt)
  since = since + dt
  if since < 0.2 then return end
  since = 0
  pcall(drawMini)
end

-- ---------------------------------------------------------------- on and off
MC.ready = false
local function apply()
  local sp = MC.ready and sparkleOn()
  if MarginSparkle and MarginSparkle.setHerbsAnywhere then pcall(MarginSparkle.setHerbsAnywhere, "cultivate", sp) end
  local mm = MC.ready and minimapOn()
  if mm then
    mini = mini or buildMini()
    if mini then
      mini:SetScript("OnUpdate", onUpdate)
      mini:Show()
      pcall(drawMini)
    end
  elseif mini then
    mini:SetScript("OnUpdate", nil)
    mini:Hide()
    MC.shownPins = 0
  end
end

function MC.check()
  local was = MC.ready
  MC.ready = isDruid() and (sparkleOn() or minimapOn()) and cultivateReady() or false
  if MC.ready == was then return end
  if MC.ready then say("Margin sees Cultivate off CD. Turning on node sparkles until used.") end
  apply()
end

-- ---------------------------------------------------------------- settings and commands
-- A setting change applies at once, without the "off CD" message again.
local function quietCheck() MC.ready = isDruid() and (sparkleOn() or minimapOn()) and cultivateReady() or false apply() end
local function setSparkle(v) local d = gdb() if d then if v == false then d.cultivateSparkle = false else d.cultivateSparkle = nil end end quietCheck() end
local function setMinimap(v) local d = gdb() if d then if v == false then d.cultivateMinimap = false else d.cultivateMinimap = nil end end quietCheck() end
MC.setSparkle, MC.setMinimap = setSparkle, setMinimap

local function onOff(v) return v and "ON" or "OFF" end
function MC.debug()
  local s, d = cooldown(CULTIVATE)
  local map = MarginRoute and MarginRoute.playerPos and MarginRoute.playerPos()
  say(string.format("Cultivate (20552): class %s, known %s, cooldown start %s duration %s, ready %s; sparkle %s, minimap %s; herb spots here %d, on the minimap %d",
    tostring(UnitClass and select(2, UnitClass("player"))), tostring(MC.knows(CULTIVATE)), tostring(s), tostring(d),
    tostring(cultivateReady()), onOff(sparkleOn()), onOff(minimapOn()), map and #MC.spots(map) or 0, MC.shownPins or 0))
end

function MC.command(rest)
  local a, b = (rest or ""):lower():match("^(%S*)%s*(%S*)")
  if a == "debug" then MC.debug() return end
  if a == "on" or a == "off" then setSparkle(a == "on") setMinimap(a == "on")
  elseif a == "sparkle" and (b == "on" or b == "off") then setSparkle(b == "on")
  elseif a == "minimap" and (b == "on" or b == "off") then setMinimap(b == "on") end
  say(string.format("while Cultivate is ready: herb sparkle %s, herb spots on the minimap %s. Cultivate is %s. /margin cultivate on|off, sparkle on|off, minimap on|off",
    onOff(sparkleOn()), onOff(minimapOn()), cultivateReady() and "ready" or "on cooldown"))
end

if MarginCommands then
  MarginCommands.cultivate = { run = MC.command, help = { "/margin cultivate", "druids: herb sparkle and minimap spots while Cultivate is ready" } }
end

-- Two rows in Margin's Settings, under Routes and gathering.
if MarginSettings and MarginSettings.GROUPS then
  for _, g in ipairs(MarginSettings.GROUPS) do
    if g[1] == "ROUTES AND GATHERING" then
      local rows, at = g[2], #g[2] + 1
      for i, r in ipairs(rows) do if r.label == "Gold sparkle on nodes" then at = i + 1 end end
      table.insert(rows, at, { kind = "switch", label = "Herb spots on the minimap when Cultivate is ready",
        hint = "Druids: Margin's known herb spots for this zone, until Cultivate goes on cooldown",
        get = function(d) return d.cultivateMinimap ~= false end, set = function(_, v) setMinimap(v) end })
      table.insert(rows, at, { kind = "switch", label = "Herb sparkle when Cultivate is ready",
        hint = "Druids: herbs near you sparkle until Cultivate goes on cooldown",
        get = function(d) return d.cultivateSparkle ~= false end, set = function(_, v) setSparkle(v) end })
      break
    end
  end
end

-- Look when cooldowns change (Cultivate going on cooldown clears everything at once), when spells change, and every
-- few seconds (a cooldown ending has no event of its own). Only for druids.
local ev = CreateFrame("Frame")
for _, e in ipairs({ "SPELL_UPDATE_COOLDOWN", "SPELLS_CHANGED", "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD" }) do pcall(ev.RegisterEvent, ev, e) end
local ticking
ev:SetScript("OnEvent", function(_, event)
  if not isDruid() then return end
  if event == "SPELLS_CHANGED" or event == "PLAYER_ENTERING_WORLD" then cultID = nil end
  pcall(MC.check)
  if not ticking and C_Timer and C_Timer.NewTicker then
    ticking = true
    C_Timer.NewTicker(5, function() pcall(MC.check) end)
  end
end)
