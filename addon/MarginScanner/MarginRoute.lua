-- Margin Tools: farm routes (1.4). /margin route picks a herb or ore route for the zone you're in (from Routes.lua,
-- the same routes as the Farm routes section on margintools.app) and walks you round it: the next point, how far
-- and which way. With TomTom installed, the next point is also a TomTom arrow. Lightweight: the small window
-- updates four times a second only while a route is running.

local MR = {}
MarginRoute = MR

local ARRIVE_YARDS = 30            -- a point counts as reached within 30 yards
local TICK = 0.25
local GOLDC = "|cffd6b26a"
local atan2 = math.atan2 or math.atan

local route, idx, frame, tomtomUid
local sizes = {}                   -- map id -> { width, height } in yards

local function say(msg)
  DEFAULT_CHAT_FRAME:AddMessage(GOLDC .. "Margin Tools|r: " .. msg)
end

local function db()
  return MarginScannerDB and MarginScannerDB.gold
end

local function vec(x, y)
  if CreateVector2D then return CreateVector2D(x, y) end
  return { x = x, y = y }
end

-- Zone size in yards, from the map's corners (cached).
local function mapSize(map)
  if sizes[map] ~= nil then return sizes[map] end
  local size = false
  if C_Map and C_Map.GetWorldPosFromMapPos then
    local _, a = C_Map.GetWorldPosFromMapPos(map, vec(0, 0))
    local _, b = C_Map.GetWorldPosFromMapPos(map, vec(1, 1))
    if a and b then size = { math.abs(a.x - b.x), math.abs(a.y - b.y) } end
  end
  sizes[map] = size
  return size
end

local function playerPos()
  local map = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
  local pos = map and C_Map.GetPlayerMapPosition and C_Map.GetPlayerMapPosition(map, "player")
  if not pos then return map end
  local x, y = pos.x, pos.y
  if not x and pos.GetXY then x, y = pos:GetXY() end
  return map, x, y
end

local function point(i)
  local p = route.pts
  return p[i * 2 - 1], p[i * 2]
end

local function count()
  return math.floor(#route.pts / 2)
end

-- Which gathering professions the character has ("Herbalism", "Mining").
local function professions()
  local have = {}
  if GetNumSkillLines and GetSkillLineInfo then
    for i = 1, GetNumSkillLines() do
      local ok, name = pcall(GetSkillLineInfo, i)
      if ok and name then have[name] = true end
    end
  end
  return have
end

local COMPASS = { "N", "NE", "E", "SE", "S", "SW", "W", "NW" }

-- Distance (yards) and direction from the player to the next point; nil if not on the route's map.
local function guidance()
  local map, px, py = playerPos()
  if not px or map ~= route.map then return nil, map end
  local tx, ty = point(idx)
  local size = mapSize(route.map)
  if not size then return nil, map end
  local east = (tx / 100 - px) * size[1]
  local north = -(ty / 100 - py) * size[2]
  local dist = math.sqrt(east * east + north * north)
  local bearing = atan2(east, north)                           -- clockwise from north
  local compass = COMPASS[(math.floor((bearing / (2 * math.pi)) * 8 + 0.5) % 8) + 1]
  local turn
  local facing = GetPlayerFacing and GetPlayerFacing()
  if facing then
    local rel = (-bearing) - facing                              -- WoW facing runs counter-clockwise from north
    rel = (rel + math.pi) % (2 * math.pi) - math.pi
    if math.abs(rel) < math.pi / 8 then turn = "ahead"
    elseif math.abs(rel) > math.pi * 7 / 8 then turn = "behind you"
    elseif rel > 0 then turn = "to your left" else turn = "to your right" end
  end
  return dist, map, compass, turn
end

-- ---------------------------------------------------------------- TomTom
local function clearArrow()
  if tomtomUid and TomTom and TomTom.RemoveWaypoint then pcall(TomTom.RemoveWaypoint, TomTom, tomtomUid) end
  tomtomUid = nil
end

local function setArrow()
  clearArrow()
  if not (route and TomTom and TomTom.AddWaypoint) then return end
  local x, y = point(idx)
  local ok, uid = pcall(TomTom.AddWaypoint, TomTom, route.map, x / 100, y / 100, {
    title = string.format("Margin route: point %d of %d", idx, count()),
    persistent = false, minimap = true, world = true, crazy = true, from = "Margin Tools",
  })
  if ok then tomtomUid = uid end
end

-- ---------------------------------------------------------------- the window
local function label(parent, template, r, g, b)
  local fs = parent:CreateFontString(nil, "OVERLAY", template or "GameFontHighlightSmall")
  if r then fs:SetTextColor(r, g, b) end
  fs:SetJustifyH("LEFT")
  return fs
end

local function button(parent, text, width, onClick)
  local b = CreateFrame("Button", nil, parent, BackdropTemplateMixin and "BackdropTemplate" or nil)
  b:SetSize(width, 18)
  if b.SetBackdrop then
    b:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
    b:SetBackdropColor(0.10, 0.14, 0.22, 1)
    b:SetBackdropBorderColor(0.84, 0.70, 0.42, 0.6)
  end
  local fs = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  fs:SetPoint("CENTER")
  fs:SetText(text)
  b:SetScript("OnClick", onClick)
  return b
end

local function build()
  local f = CreateFrame("Frame", "MarginToolsRoute", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
  f:SetSize(270, 92)
  f:SetFrameStrata("MEDIUM")
  f:SetClampedToScreen(true)
  f:EnableMouse(true)
  f:SetMovable(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", f.StartMoving)
  f:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local p, _, rel, x, y = self:GetPoint()
    if db() then db().routePoint = { p, rel, x, y } end
  end)
  local p = db() and db().routePoint
  if p then f:SetPoint(p[1], UIParent, p[2], p[3], p[4]) else f:SetPoint("TOPRIGHT", -220, -300) end
  if f.SetBackdrop then
    f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
    f:SetBackdropColor(0.055, 0.082, 0.137, 0.96)
    f:SetBackdropBorderColor(0.84, 0.70, 0.42, 0.9)
  end
  f.title = label(f, "GameFontNormalSmall", 0.84, 0.70, 0.42)
  if MARGIN_TITLE_FONT then f.title:SetFont(MARGIN_TITLE_FONT, 11, "") end
  f.title:SetPoint("TOPLEFT", 9, -7)
  f.title:SetText("MARGIN TOOLS  |cff9ba2b8· ROUTE|r")
  f.what = label(f, "GameFontHighlightSmall", 0.61, 0.64, 0.72)
  f.what:SetPoint("TOPRIGHT", -9, -8)
  f.what:SetJustifyH("RIGHT")
  f.next = label(f, "GameFontNormal", 1, 1, 1)
  f.next:SetPoint("TOPLEFT", 9, -24)
  f.next:SetWidth(252)
  f.info = label(f, "GameFontHighlightSmall", 0.61, 0.64, 0.72)
  f.info:SetPoint("TOPLEFT", 9, -44)
  f.info:SetWidth(252)
  f.skip = button(f, "Skip point", 76, function() MR.advance(true) end)
  f.skip:SetPoint("BOTTOMLEFT", 9, 8)
  f.other = button(f, "Other route", 80, function() MR.other() end)
  f.other:SetPoint("LEFT", f.skip, "RIGHT", 6, 0)
  f.stop = button(f, "Stop", 50, function() MR.stop() end)
  f.stop:SetPoint("LEFT", f.other, "RIGHT", 6, 0)
  local elapsed = 0
  f:SetScript("OnUpdate", function(_, dt)
    elapsed = elapsed + dt
    if elapsed >= TICK then elapsed = 0 MR.update() end
  end)
  f:Hide()
  return f
end

function MR.update()
  if not (frame and route) then return end
  local dist, map, compass, turn = guidance()
  local x, y = point(idx)
  frame.what:SetText(string.format("%s · %s", route.zone, route.prof))
  if not dist then
    frame.next:SetText("Go to " .. route.zone)
    frame.info:SetText(string.format("Route starts at %.1f, %.1f. %s", x, y, map and "" or "(no map position here)"))
    return
  end
  if dist <= ARRIVE_YARDS then MR.advance() return end
  frame.next:SetText(string.format("Next: %.1f, %.1f  ·  %s, %d yd%s", x, y, compass or "?", math.floor(dist + 0.5),
    turn and (", " .. turn) or ""))
  frame.info:SetText(string.format("Point %d of %d · loop about %d min · about %d nodes/hr%s", idx, count(),
    math.floor((route.mins or 0) + 0.5), route.nph or 0, tomtomUid and " · TomTom arrow on" or ""))
end

-- ---------------------------------------------------------------- running a route
local function nearestPoint()
  local map, px, py = playerPos()
  if map ~= route.map or not px then return 1 end
  local best, bestD = 1, math.huge
  for i = 1, count() do
    local x, y = point(i)
    local d = (x / 100 - px) ^ 2 + (y / 100 - py) ^ 2
    if d < bestD then best, bestD = i, d end
  end
  return best
end

function MR.start(r)
  route = r
  idx = nearestPoint()
  frame = frame or build()
  frame:Show()
  if db() then db().route = r.id end
  setArrow()
  MR.update()
  say(string.format("%s route in %s: %d points, a loop of about %d minutes (%s). Starting at the nearest point.%s",
    r.prof, r.zone, count(), math.floor((r.mins or 0) + 0.5), r.top or "", TomTom and "" or
    " Install TomTom for an arrow to each point."))
end

function MR.advance(skipped)
  if not route then return end
  idx = idx % count() + 1
  if idx == 1 and not skipped then say("loop finished, starting the next one.") end
  setArrow()
  MR.update()
end

function MR.stop()
  clearArrow()
  route = nil
  if frame then frame:Hide() end
  if db() then db().route = nil end
end

-- Routes for a zone (map id), the player's gathering professions first.
local function routesFor(map)
  local list, have = {}, professions()
  for _, r in ipairs(MarginRoutes or {}) do
    if r.map == map then list[#list + 1] = r end
  end
  table.sort(list, function(a, b)
    local ha, hb = have[a.prof] and 1 or 0, have[b.prof] and 1 or 0
    if ha ~= hb then return ha > hb end
    return a.prof < b.prof
  end)
  return list
end

function MR.other()
  if not route then return end
  local list = routesFor(route.map)
  for i, r in ipairs(list) do
    if r == route and #list > 1 then MR.start(list[i % #list + 1]) return end
  end
  say("there's only one route in " .. route.zone .. ".")
end

local WORDS = { herb = "Herbalism", herbs = "Herbalism", herbalism = "Herbalism", ore = "Mining", mining = "Mining", mine = "Mining" }

function MR.command(rest)
  local a = ((rest or ""):match("^(%S*)") or ""):lower()
  if a == "stop" then MR.stop() say("route stopped.") return end
  if a == "skip" then MR.advance(true) return end
  if not MarginRoutes or #MarginRoutes == 0 then say("this copy has no routes.") return end
  for _, r in ipairs(MarginRoutes) do      -- a route code from the site, like 1411-h
    if r.id:lower() == a then MR.start(r) return end
  end
  local map = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
  local list = routesFor(map)
  if a == "list" or #list == 0 then
    if #list == 0 then say("no route for this zone. Routes cover 36 zones; see Farm routes on " .. (MARGIN_SITE or "margintools.app") .. ".") end
    for _, r in ipairs(list) do
      say(string.format("  %s: %s, skill %d+, loop about %d min, about %d nodes/hr (%s)  /margin route %s",
        r.zone, r.prof, r.skill or 0, math.floor((r.mins or 0) + 0.5), r.nph or 0, r.top or "", r.id))
    end
    return
  end
  local want = WORDS[a]
  for _, r in ipairs(list) do
    if not want or r.prof == want then MR.start(r) return end
  end
  say("no " .. want .. " route for this zone. /margin route list shows what there is.")
end

-- Resume a running route after /reload.
local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_ENTERING_WORLD")
ev:SetScript("OnEvent", function()
  local id = db() and db().route
  if id and not route then
    for _, r in ipairs(MarginRoutes or {}) do
      if r.id == id then MR.start(r) return end
    end
  end
end)
