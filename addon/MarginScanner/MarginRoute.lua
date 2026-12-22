-- Margin Tools: farm routes. /margin route picks a herb or ore route for the zone you're in (Routes.lua, the same
-- routes as Farm routes on margintools.app) and walks you round it, with no other addons needed:
--   * a ROUTE section in the gold window: an arrow to the next point, its node, distance and direction, a progress
--     bar round the loop, and the route's estimated gold per hour next to yours;
--   * a floating gold arrow (drag it anywhere; /margin arrow off hides it);
--   * the route on the minimap and the world map.
-- TomTom's arrow can be added as well (/margin route tomtom on), but isn't needed.
-- Updates ten times a second only while a route is running.

local MR = {}
MarginRoute = MR

local ARRIVE_YARDS = 45            -- an area counts as reached within 45 yards of its middle (your tracking shows the rest)
local AREA_RADIUS = 50             -- how big the ring around the next area is drawn on the minimap
-- Your herb and ore tracking shows a node well before you reach it, so you can tell a spot is empty from a distance.
-- Once you've come within SEEN_YARDS of the point and then head away from it (PASSED_YARDS further than your
-- closest), Margin takes it as checked and moves on, so you never have to drive onto an empty spot.
local SEEN_YARDS = 90
local PASSED_YARDS = 20
local closest                      -- your closest distance so far to the current point
local TICK = 0.1
local MEDIA = "Interface\\AddOns\\MarginScanner\\Media\\"
local GOLD = MarginUI.C.gold
local GREY = MarginUI.C.grey
local GOLDC = "|cffd6b26a"
MarginUI.onTheme(function(S) GOLDC = S.gold end)   -- colour theme
local GREYC = "|cff9ba2b8"
MarginUI.onTheme(function(S) GREYC = S.grey end)   -- colour theme
local SECTION_HEIGHT = 104
local atan2 = math.atan2 or math.atan
local TWO_PI = 2 * math.pi

local route, idx, loops, startedAt
local section, floater, mini, worldLayer, tomtomUid
local arrowLive = { section = false, floater = false }   -- which arrows point somewhere (they turn every frame)
local sizes = {}                   -- map id -> { width, height } in yards
local worldDots, worldLines = {}, {}
local drawWorld                    -- defined with the world map pieces below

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
    -- the world's x runs north-south and its y east-west, so a map's width (east-west) is the y difference
    -- (12/11/2026: they were the wrong way round, so distances and the arrow were off in any zone that isn't square)
    if a and b then size = { math.abs(a.y - b.y), math.abs(a.x - b.x) } end
  end
  if size then sizes[map] = size end   -- (a failed lookup isn't kept: it's tried again next time)
  return size
end

MR.mapSize = mapSize   -- for tests

local function playerPos()
  local map = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
  local pos = map and C_Map.GetPlayerMapPosition and C_Map.GetPlayerMapPosition(map, "player")
  if not pos then return map end
  local x, y = pos.x, pos.y
  if not x and pos.GetXY then x, y = pos:GetXY() end
  return map, x, y
end

local function count() return math.floor(#route.pts / 2) end
local function point(i) return route.pts[i * 2 - 1], route.pts[i * 2] end
local function nodeName(i)
  local n = route.ni and route.ni[i]
  return n and MarginRouteNodes and MarginRouteNodes[n] or nil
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

-- The route's estimated gold per hour at your auction house: nodes per hour x the usual value of a node.
-- (2.0) For the loop you'd run: the Short one unless you picked something else for this route.
local function loopInfo(r)   -- -> minutes, nodes an hour, mix
  local L = MarginLoop
  if L and r.st then
    if next(L.picks(r)) or #L.avoided(r.map) > 0 then
      local plan = L.plan(r)
      if plan then return plan.mins, plan.nph, plan.mix end
    end
    return r.sm or r.fm or r.mins, r.sn or r.fn or r.nph, r.mix   -- (as it comes: no need to unpack every route)
  end
  return r.mins, r.nph, r.mix
end
MR.info = loopInfo
local function estimate(r)
  local _, nph, mix = loopInfo(r)
  if not (mix and MarginGold and MarginGold.valueOf) then return nil end
  local per = 0
  for _, m in ipairs(mix) do per = per + MarginGold.valueOf(m[1]) * m[2] end
  return per * (nph or 0)
end

local function coins(c)
  c = math.floor((c or 0) + 0.5)
  local g, s = math.floor(c / 10000), math.floor(c % 10000 / 100)
  if g > 0 then return g .. "g" .. (g < 100 and s > 0 and (" " .. s .. "s") or "") end
  return s .. "s"
end

local COMPASS = { "north", "northeast", "east", "southeast", "south", "southwest", "west", "northwest" }

-- Where the next point is: yards away, compass word, angle to turn (radians, + = left), or nil off the map.
local lastBearing = nil   -- toward the next area, from the last full update (the arrow turns every frame from it)
local function guidance()
  lastBearing = nil
  local map, px, py = playerPos()
  if not px or map ~= route.map then return nil end
  local tx, ty = point(idx)
  local size = mapSize(route.map)
  if not size then return nil end
  local east = (tx / 100 - px) * size[1]
  local north = -(ty / 100 - py) * size[2]
  local dist = math.sqrt(east * east + north * north)
  local bearing = atan2(east, north)                                -- clockwise from north
  lastBearing = bearing
  local compass = COMPASS[(math.floor(bearing / TWO_PI * 8 + 0.5) % 8) + 1]
  local facing = GetPlayerFacing and GetPlayerFacing()
  local rel
  if facing then                                                      -- WoW facing runs counter-clockwise from north
    rel = ((-bearing) - facing + math.pi) % TWO_PI - math.pi
  end
  return dist, compass, rel
end

-- Yards from you to route point i (nil when you're not in the route's zone).
local function yardsTo(i)
  local map, px, py = playerPos()
  local size = mapSize(route.map)
  if not (px and size and map == route.map) then return nil end
  local x, y = point(i)
  local e, s = (x / 100 - px) * size[1], (y / 100 - py) * size[2]
  return math.sqrt(e * e + s * s)
end

-- ---------------------------------------------------------------- leg timing (1.7.5)
-- Routes are ordered by straight-line distance, which can't see ridges or cliffs. While you follow a route, Margin
-- measures how far you really travel between two areas next to each other on the loop. A leg you had to go a long
-- way round for counts as slow; uploads carry the counts (gold.legs), and the hourly update reorders a route around
-- legs that several runs found slow. Stored per leg as "slow,ok" under "route,ax,ay,bx,by" (map %, one decimal).
local LEG_MIN_YARDS = 40           -- shorter legs say nothing (you wander that much grabbing herbs)
local LEG_SLOW, LEG_OK = 2.0, 1.5  -- travelled / straight: 2x or more is a detour; 1.5x or less is a clear path
local LEG_MAX_SECONDS = 600        -- longer than this: you stopped for something else
local LEG_STEP_MAX = 60            -- one tick moving further than this: a teleport or flight path, not travel
local LEG_KEEP = 300               -- legs kept in your saved file
local leg                          -- the leg in progress: { from, to, t, travelled, x, y, spoiled }
local function legKey(a, b)
  local ax, ay = point(a)
  local bx, by = point(b)
  return string.format("%s,%.1f,%.1f,%.1f,%.1f", route.id, ax, ay, bx, by)
end
local function legYards(a, b)
  local size = mapSize(route.map)
  if not size then return nil end
  local ax, ay = point(a)
  local bx, by = point(b)
  local e, s = (bx - ax) / 100 * size[1], (by - ay) / 100 * size[2]
  return math.sqrt(e * e + s * s)
end
local function legStart(from, to)
  leg = { from = from, to = to, t = GetTime and GetTime() or 0, travelled = 0 }
end
local function legTrack(map, px, py)
  if not leg then return end
  if map ~= route.map or not px then leg.spoiled = true return end
  if (UnitOnTaxi and UnitOnTaxi("player")) or (UnitIsDeadOrGhost and UnitIsDeadOrGhost("player")) then leg.spoiled = true end
  local size = mapSize(route.map)
  if not size then return end
  if leg.x then
    local e, s = (px - leg.x) * size[1], (py - leg.y) * size[2]
    local step = math.sqrt(e * e + s * s)
    if step > LEG_STEP_MAX then leg.spoiled = true else leg.travelled = leg.travelled + step end
  end
  leg.x, leg.y = px, py
end
-- The leg ends at the area it was heading for: note it as slow or ok.
local function legFinish(reached)
  local l = leg
  leg = nil
  local d = db()
  if not (l and d and not l.spoiled and l.to == reached) then return end
  local straight = legYards(l.from, l.to)
  local secs = (GetTime and GetTime() or 0) - l.t
  if not straight or straight < LEG_MIN_YARDS or secs > LEG_MAX_SECONDS then return end
  local ratio = l.travelled / straight
  local slow = ratio >= LEG_SLOW
  if not slow and ratio > LEG_OK then return end   -- in between: says nothing either way
  d.legs = d.legs or {}
  local key = legKey(l.from, l.to)
  local a, b = tostring(d.legs[key] or "0,0"):match("^(%d+),(%d+)$")
  a, b = tonumber(a) or 0, tonumber(b) or 0
  if slow then a = a + 1 else b = b + 1 end
  if not d.legs[key] then
    local n = 0
    for _ in pairs(d.legs) do n = n + 1 end
    if n >= LEG_KEEP then return end
  end
  d.legs[key] = math.min(a, 99) .. "," .. math.min(b, 99)
end
MR.legTrack = function(...) return legTrack(...) end   -- for tests
MR.leg = function() return leg end

-- Grabbing herbs you see on the minimap pulls you off the route. If a point a little further along is now clearly
-- closer than the one the arrow shows, jump ahead to it instead of sending you back.
local LOOK_AHEAD = 8
local recent = {}   -- areas just reached (the last 3): you're still standing in them, so they don't count again
local function noteReached(i)
  table.insert(recent, 1, i)
  recent[4] = nil
end
local function wasRecent(i)
  for _, r in ipairs(recent) do if r == i then return true end end
  return false
end
local function catchUp()
  local here = yardsTo(idx)
  if not here or here <= ARRIVE_YARDS then return end
  local n = count()
  -- Standing in another area of the route ahead of the arrow (gathering away from it): that area counts as reached,
  -- and the arrow moves on from there. Only ahead, up to half the loop: walking back through an area you already
  -- did this loop never sends you back or counts a loop (8 Dec triple check).
  local inside, insideD = nil, ARRIVE_YARDS
  for k = 1, math.floor(n / 2) do
    local i = (idx - 1 + k) % n + 1
    if not wasRecent(i) then
      local d = yardsTo(i)
      if d and d <= insideD then inside, insideD = i, d end
    end
  end
  if inside then   -- reached: point at the area after it (once per update, no chain reaction)
    noteReached(inside)
    local new = inside % n + 1
    if new < idx then loops = loops + 1 end   -- went past the end of the loop
    idx = new
    legStart(inside, idx)
    closest = nil
    if MR.retarget then MR.retarget() end
    drawWorld()
    return
  end
  local best, bestD = nil, here - 40
  for k = 1, math.min(LOOK_AHEAD, n - 1) do
    local i = (idx - 1 + k) % n + 1
    local d = yardsTo(i)
    if d and d < bestD then best, bestD = i, d end
  end
  if best then
    if best < idx then loops = loops + 1 end
    idx = best
    leg = nil   -- skipped ahead: this leg isn't the one between two neighbours any more
    closest = nil
    drawWorld()
  end
end

local function turnWords(rel)
  if not rel then return nil end
  local a = math.abs(rel)
  if a < math.pi / 12 then return "ahead"
  elseif a > math.pi * 11 / 12 then return "behind you"
  elseif a < math.pi / 3 then return rel > 0 and "slightly left" or "slightly right"
  else return rel > 0 and "to your left" or "to your right" end
end

-- ---------------------------------------------------------------- shared pieces
local function fontString(parent, template, size, color)
  local fs = parent:CreateFontString(nil, "OVERLAY", template or "GameFontHighlightSmall")
  if size then
    local font, _, flags = fs:GetFont()
    fs:SetFont(font, size, flags)
  end
  if color then fs:SetTextColor(color[1], color[2], color[3]) end
  fs:SetJustifyH("LEFT")
  return fs
end

local function titleFont(fs, size)
  if MARGIN_TITLE_FONT then fs:SetFont(MARGIN_TITLE_FONT, size, "") end
  fs:SetTextColor(GOLD[1], GOLD[2], GOLD[3])
end

-- A button (1.9: the same navy-and-light-gold button as every other; these were bare gold links).
local function link(parent, label, onClick)
  local b = CreateFrame("Button", nil, parent)
  b.label = fontString(b, "GameFontHighlightSmall", nil, GOLD)
  if MarginUI and MarginUI.buttonFont then MarginUI.buttonFont(b.label, 10) end   -- (every link: the button font at 10)
  b.label:SetPoint("CENTER")
  b.label:SetText(label)
  b:SetHeight(18)
  if MarginUI then MarginUI.fit(b, b.label, 18) MarginUI.solidButton(b, b.label) end
  b:SetScript("OnClick", onClick)
  if MarginUI then MarginUI.press(b, b.label) MarginUI.pad(b, 2) end
  return b
end

local function arrowTexture(parent, size)
  local t = parent:CreateTexture(nil, "ARTWORK")
  t:SetTexture(MEDIA .. "Arrow")
  t:SetSize(size, size)
  return t
end

-- ---------------------------------------------------------------- C: the ROUTE section in the gold window
local function buildSection(win)
  local s = CreateFrame("Frame", nil, win)
  s:SetPoint("TOPLEFT", 0, -66)
  s:SetPoint("RIGHT")
  s:SetHeight(SECTION_HEIGHT)
  s.line = s:CreateTexture(nil, "ARTWORK")
  s.line:SetColorTexture(MarginUI.rgb("line", 0.9))   -- 1.9: a hairline
  s.line:SetPoint("TOPLEFT", 8, 0)
  s.line:SetPoint("TOPRIGHT", -8, 0)
  s.line:SetHeight(1)
  s.title = fontString(s, "GameFontNormalSmall")
  MarginUI.sectionLabel(s.title, 10)   -- 1.9: a section label, like the home screen's
  s.title:SetPoint("TOPLEFT", 9, -7)
  s.loop = fontString(s, "GameFontHighlightSmall", nil, GREY)
  s.loop:SetPoint("TOPRIGHT", -9, -7)
  s.loop:SetJustifyH("RIGHT")
  s.ring = s:CreateTexture(nil, "BORDER")
  s.ring:SetTexture(MEDIA .. "Ring")
  s.ring:SetSize(44, 44)
  s.ring:SetAlpha(0)   -- 2.0: no circle round the arrow (it still holds the arrow's place)
  s.ring:SetPoint("TOPLEFT", 9, -22)
  s.arrow = arrowTexture(s, 26)
  s.arrow:SetPoint("CENTER", s.ring, "CENTER")
  s.next = fontString(s, "GameFontHighlight", 12)
  s.next:SetPoint("TOPLEFT", s.ring, "TOPRIGHT", 10, -3)
  s.next:SetWidth(196)
  s.next:SetWordWrap(false)
  s.where = fontString(s, "GameFontHighlightSmall", nil, GREY)
  s.where:SetPoint("TOPLEFT", s.next, "BOTTOMLEFT", 0, -3)
  s.where:SetWidth(196)
  s.where:SetWordWrap(false)
  s.barBg = s:CreateTexture(nil, "BORDER")
  s.barBg:SetColorTexture(MarginUI.rgb("bar", 1))
  s.barBg:SetPoint("TOPLEFT", s.where, "BOTTOMLEFT", 0, -6)
  s.barBg:SetSize(196, 4)
  s.bar = s:CreateTexture(nil, "ARTWORK")
  s.bar:SetColorTexture(MarginUI.rgb("goldFill", 1))
  s.bar:SetPoint("TOPLEFT", s.barBg, "TOPLEFT")
  s.bar:SetHeight(4)
  s.est = fontString(s, "GameFontHighlightSmall", nil, GREY)
  s.est:SetPoint("TOPLEFT", 9, -72)
  s.you = fontString(s, "GameFontHighlightSmall")
  s.you:SetPoint("TOPRIGHT", -9, -72)
  s.you:SetJustifyH("RIGHT")
  s.skip = link(s, "Skip area", function() MR.advance(true) end)
  s.skip:SetPoint("TOPLEFT", 9, -86)
  s.other = link(s, "Other route", function() MR.other() end)
  MarginUI.after(s.other, s.skip)
  s.stop = link(s, "Stop", function() MR.stop() say("route stopped.") end)
  MarginUI.after(s.stop, s.other)
  s:Hide()
  return s
end

function MR.sectionHeight()
  if route and section and section:IsShown() then
    -- Sits under the gold window's top part, which grows by a line when prices are old.
    section:ClearAllPoints()
    section:SetPoint("TOPLEFT", 0, -((MarginGold and MarginGold.headerHeight and MarginGold.headerHeight()) or 66))
    section:SetPoint("RIGHT")
    return SECTION_HEIGHT
  end
  return 0
end

-- ---------------------------------------------------------------- A: the floating arrow
local function buildFloater()
  local f = CreateFrame("Frame", "MarginToolsArrow", UIParent)
  f:SetSize(170, 104)
  f:SetFrameStrata("MEDIUM")
  f:SetClampedToScreen(true)
  f:EnableMouse(true)
  f:SetMovable(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", f.StartMoving)
  f:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local p, _, rel, x, y = self:GetPoint()
    if db() then db().arrowPoint = { p, rel, x, y } end
  end)
  local p = db() and db().arrowPoint
  if p then f:SetPoint(p[1], UIParent, p[2], p[3], p[4]) else f:SetPoint("TOP", UIParent, "TOP", 0, -150) end
  f.glow = f:CreateTexture(nil, "BACKGROUND")
  f.glow:SetTexture(MEDIA .. "Dot")
  f.glow:SetVertexColor(MarginUI.rgb("navy", 0.45))
  f.glow:SetSize(74, 74)
  f.glow:SetPoint("TOP", 0, 2)
  f.arrow = arrowTexture(f, 60)
  f.arrow:SetPoint("CENTER", f.glow, "CENTER")
  f.title = fontString(f, "GameFontNormal")
  titleFont(f.title, 12)
  f.title:SetPoint("TOP", f.glow, "BOTTOM", 0, -2)
  f.title:SetJustifyH("CENTER")
  f.title:SetShadowOffset(1, -1)
  f.dist = fontString(f, "GameFontHighlight", 13)
  f.dist:SetPoint("TOP", f.title, "BOTTOM", 0, -2)
  f.dist:SetJustifyH("CENTER")
  f.dist:SetShadowOffset(1, -1)
  f:SetScript("OnMouseUp", function(_, button)
    if button == "RightButton" then MR.advance(true) end
  end)
  f:SetScale(MarginGold and MarginGold.scale and MarginGold.scale() or 1)
  f:Hide()
  return f
end

-- ---------------------------------------------------------------- B: the route on the minimap
-- Minimap sizes in yards across, by zoom level (indoor and outdoor), as the game draws them.
local MINI_INDOOR = { [0] = 300, 240, 180, 120, 80, 50 }
local MINI_OUTDOOR = { [0] = 466 + 2 / 3, 400, 333 + 1 / 3, 266 + 2 / 3, 200, 133 + 1 / 3 }
local MINI_DOTS = 6                -- points drawn ahead of you (and the last one passed)

local function minimapRadius()
  local zoom = Minimap:GetZoom()
  local indoors = GetCVar and tonumber(GetCVar("minimapZoom")) ~= zoom and tonumber(GetCVar("minimapInsideZoom")) == zoom
  local across = (indoors and MINI_INDOOR or MINI_OUTDOOR)[zoom] or 466
  return across / 2
end

local function buildMini()
  if not Minimap then return nil end
  local m = CreateFrame("Frame", nil, Minimap)
  m:SetAllPoints()
  m:SetFrameLevel(Minimap:GetFrameLevel() + 5)
  local dots, lines = {}, {}
  m.dots, m.lines = dots, lines
  for i = 1, MINI_DOTS + 1 do
    local d = m:CreateTexture(nil, "OVERLAY")
    d:SetTexture(MEDIA .. "Dot")
    m.dots[i] = d
    if m.CreateLine then
      local l = m:CreateLine(nil, "ARTWORK")
      l:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 0.75)
      l:SetThickness(2)
      m.lines[i] = l
    end
  end
  m.ring = m:CreateTexture(nil, "OVERLAY")
  m.ring:SetTexture(MEDIA .. "Ring")
  m.ring:SetSize(16, 16)
  if m.CreateLine then           -- a fainter line from you to the next area, so you always see which way to go
    m.lead = m:CreateLine(nil, "ARTWORK")
    m.lead:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 0.45)
    m.lead:SetThickness(2)
  end
  return m
end

-- The part of the line a -> b that lies inside a circle of radius r around the minimap's centre (nil if none),
-- so a route line still shows when its far end is off the minimap.
local function clip(ax, ay, bx, by, r)
  local dx, dy = bx - ax, by - ay
  local A = dx * dx + dy * dy
  if A == 0 then return nil end
  local B = 2 * (ax * dx + ay * dy)
  local C = ax * ax + ay * ay - r * r
  local disc = B * B - 4 * A * C
  if disc <= 0 then return nil end
  local sq = math.sqrt(disc)
  local t1, t2 = math.max(0, (-B - sq) / (2 * A)), math.min(1, (-B + sq) / (2 * A))
  if t1 >= t2 then return nil end
  return ax + dx * t1, ay + dy * t1, ax + dx * t2, ay + dy * t2
end

local function updateMini(px, py)
  if not mini then return end
  local size = mapSize(route.map)
  local map = playerPos()
  if not (size and px and map == route.map) then mini:Hide() return end
  mini:Show()
  local radius = minimapRadius()
  local half = Minimap:GetWidth() / 2
  local scale = half / radius
  local rotate = GetCVar and GetCVar("rotateMinimap") == "1"
  local facing = rotate and GetPlayerFacing and GetPlayerFacing() or 0
  local cosF, sinF = math.cos(facing), math.sin(facing)
  local n = count()
  local spots = {}
  for k = 0, MINI_DOTS do                     -- k = 0 is the last point passed, 1 the next, then the ones after
    local i = ((idx - 1 + k - 1) % n) + 1
    local x, y = point(i)
    local east = (x / 100 - px) * size[1]
    local south = (y / 100 - py) * size[2]
    if rotate then east, south = east * cosF - south * sinF, east * sinF + south * cosF end
    local ox, oy = east * scale, -south * scale
    spots[k] = { ox, oy, math.sqrt(ox * ox + oy * oy) <= half - 4 }
  end
  for k = 0, MINI_DOTS do
    local d, s = mini.dots[k + 1], spots[k]
    if s[3] then
      d:ClearAllPoints()
      d:SetPoint("CENTER", Minimap, "CENTER", s[1], s[2])
      local big = k == 1
      d:SetSize(big and 9 or 7, big and 9 or 7)
      if k == 0 then d:SetVertexColor(0.55, 0.57, 0.64, 0.9)
      else d:SetVertexColor(GOLD[1], GOLD[2], GOLD[3], big and 1 or 0.7) end
      d:Show()
    else
      d:Hide()
    end
    local l = mini.lines[k + 1]
    if l then
      local nxt = spots[k + 1]
      local x1, y1, x2, y2
      if nxt then x1, y1, x2, y2 = clip(s[1], s[2], nxt[1], nxt[2], half - 4) end
      if x1 then
        l:SetStartPoint("CENTER", Minimap, x1, y1)
        l:SetEndPoint("CENTER", Minimap, x2, y2)
        l:Show()
      else
        l:Hide()
      end
    end
  end
  local s = spots[1]
  if mini.lead then
    local x1, y1, x2, y2 = clip(0, 0, s[1], s[2], half - 4)
    if x1 then
      mini.lead:SetStartPoint("CENTER", Minimap, x1, y1)
      mini.lead:SetEndPoint("CENTER", Minimap, x2, y2)
      mini.lead:Show()
    else
      mini.lead:Hide()
    end
  end
  -- The next area off the edge of the minimap: show its dot pinned to the edge, in the right direction.
  local d1 = mini.dots[2]
  if not s[3] then
    local len = math.sqrt(s[1] * s[1] + s[2] * s[2])
    if len > 0 then
      local k = (half - 6) / len
      d1:ClearAllPoints()
      d1:SetPoint("CENTER", Minimap, "CENTER", s[1] * k, s[2] * k)
      d1:SetSize(9, 9)
      d1:SetVertexColor(GOLD[1], GOLD[2], GOLD[3], 1)
      d1:Show()
    end
  end
  mini.ring:ClearAllPoints()
  mini.ring:SetPoint("CENTER", Minimap, "CENTER", s[1], s[2])
  local ring = math.max(16, AREA_RADIUS * 2 * scale)
  mini.ring:SetSize(ring, ring)
  mini.ring:SetShown(s[3])
end

-- ---------------------------------------------------------------- B: the route on the world map
-- OpenMap (seamless world map addon) support, from its documented API (OpenMapAPI, docs/api.md): while its stitched
-- map shows, the canvas no longer matches the route's zone, so each point is placed with OM.CanvasFromWorldPos
-- and drawn above OpenMap's art (OM.ArtTopLevel).
local function openMap()
  local OM = OpenMapAPI
  if not (OM and OM.major == 1 and OM.CanvasFromWorldPos) then return nil end
  -- stitched (several zones on one map): place points by world position. Older OpenMap builds have no IsStitched:
  -- then go by what the map shows: anything but the route's own zone counts as stitched.
  if OM.IsStitched then
    local ok, st = pcall(OM.IsStitched)
    if ok and st then return OM end
    if ok then return nil end
  end
  if WorldMapFrame and WorldMapFrame.GetMapID and route and WorldMapFrame:GetMapID() ~= route.map then return OM end
end

local swapAxes                     -- does GetWorldPosFromMapPos give x and y the other way round from UnitPosition?
local function worldOrder()
  if swapAxes ~= nil then return swapAxes end
  if not UnitPosition then return false end
  local a, b = UnitPosition("player")
  local map, px, py = playerPos()
  if not (a and px and C_Map and C_Map.GetWorldPosFromMapPos) then return false end
  local _, w = C_Map.GetWorldPosFromMapPos(map, vec(px, py))
  if not w then return false end
  swapAxes = math.abs(w.x - a) + math.abs(w.y - b) > math.abs(w.y - a) + math.abs(w.x - b)
  return swapAxes
end

-- Where route point i goes on the canvas: x, y in 0..1 from the canvas's top left (nil if unknown).
local function canvasSpot(i, OM)
  local x, y = point(i)
  if not OM then return x / 100, y / 100 end
  local cont, w = C_Map.GetWorldPosFromMapPos(route.map, vec(x / 100, y / 100))
  if not (cont and w) then return nil end
  if worldOrder() then return OM.CanvasFromWorldPos(cont, w.y, w.x) end
  return OM.CanvasFromWorldPos(cont, w.x, w.y)
end

function drawWorld()
  if not (worldLayer and WorldMapFrame and WorldMapFrame.GetMapID) then return end
  local OM = openMap()
  local show = route and WorldMapFrame:IsShown() and (OM or WorldMapFrame:GetMapID() == route.map)
  worldLayer:SetShown(show and true or false)
  if not show then return end
  if OM and OM.ArtTopLevel then
    local top = OM.ArtTopLevel()
    if top and worldLayer:GetFrameLevel() <= top then worldLayer:SetFrameLevel(top + 1) end
  elseif WorldMapFrame.GetCanvas then
    -- Stay above everything else on the map (zone art overlays, explored areas, other addons' layers): some maps
    -- put their art on frames higher than ours, which hid the route under the map.
    local canvas, top = WorldMapFrame:GetCanvas(), 0
    local kids = { canvas:GetChildren() }
    for _, k in ipairs(kids) do
      if k ~= worldLayer and k.GetFrameLevel then local lv = k:GetFrameLevel() if lv > top then top = lv end end
    end
    if worldLayer:GetFrameLevel() <= top then worldLayer:SetFrameLevel(math.min(top + 1, 9000)) end
  end
  local w, h = worldLayer:GetWidth(), worldLayer:GetHeight()
  -- for /margin route debug (typing it can close the map, so keep what we saw while it was open)
  MR.lastMap = { at = time and time() or 0, map = WorldMapFrame:GetMapID(), w = w, h = h, level = worldLayer:GetFrameLevel(),
    stitched = OM and true or false, alpha = worldLayer.GetEffectiveAlpha and worldLayer:GetEffectiveAlpha() or 1,
    visible = worldLayer.IsVisible and worldLayer:IsVisible() or false }
  if w == 0 then return end
  local n = count()
  local spots = {}
  for i = 1, n do
    local sx, sy = canvasSpot(i, OM)
    spots[i] = sx and { sx * w, -sy * h } or false
  end
  local size = OM and 8 or math.max(w / 160, 6)
  for i = 1, math.max(n, #worldDots) do
    local d, l = worldDots[i], worldLines[i]
    if i > n then
      if d then d:Hide() end
      if l then l:Hide() end
    else
      if not d then
        d = worldLayer:CreateTexture(nil, "OVERLAY")
        d:SetTexture(MEDIA .. "Dot")
        worldDots[i] = d
      end
      if not l and worldLayer.CreateLine then
        l = worldLayer:CreateLine(nil, "ARTWORK")
        l:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 0.8)
        worldLines[i] = l
      end
      local a, b = spots[i], spots[i % n + 1]
      if a then
        d:SetSize(i == idx and size * 1.6 or size, i == idx and size * 1.6 or size)
        d:SetVertexColor(GOLD[1], GOLD[2], GOLD[3], 1)
        d:ClearAllPoints()
        d:SetPoint("CENTER", worldLayer, "TOPLEFT", a[1], a[2])
        d:Show()
      else
        d:Hide()
      end
      if l then
        if a and b then
          l:SetThickness(OM and 2 or math.max(w / 500, 2))
          l:SetStartPoint("TOPLEFT", worldLayer, a[1], a[2])
          l:SetEndPoint("TOPLEFT", worldLayer, b[1], b[2])
          l:Show()
        else
          l:Hide()
        end
      end
    end
  end
end

local function buildWorld()
  if not (WorldMapFrame and WorldMapFrame.GetCanvas) then return nil end
  local canvas = WorldMapFrame:GetCanvas()
  local layer = CreateFrame("Frame", nil, canvas)
  layer:SetAllPoints(canvas)
  layer:SetFrameLevel(canvas:GetFrameLevel() + 20)
  worldLayer = layer
  if hooksecurefunc then
    if WorldMapFrame.OnMapChanged then hooksecurefunc(WorldMapFrame, "OnMapChanged", drawWorld) end
    WorldMapFrame:HookScript("OnShow", drawWorld)
  end
  local OM = OpenMapAPI
  if OM and OM.major == 1 and OM.RegisterCallback then   -- redraw when OpenMap pans, zooms or switches maps
    local hook = {}
    function hook.redraw() drawWorld() end
    pcall(OM.RegisterCallback, hook, "OpenMap_ViewChanged", "redraw")
    pcall(OM.RegisterCallback, hook, "OpenMap_StitchedChanged", "redraw")
  end
  return layer
end

-- ---------------------------------------------------------------- TomTom (optional, off unless switched on)
local function clearTomTom()
  if tomtomUid and TomTom and TomTom.RemoveWaypoint then pcall(TomTom.RemoveWaypoint, TomTom, tomtomUid) end
  tomtomUid = nil
end

local function setTomTom()
  clearTomTom()
  if not (route and db() and db().tomtom and TomTom and TomTom.AddWaypoint) then return end
  local x, y = point(idx)
  local ok, uid = pcall(TomTom.AddWaypoint, TomTom, route.map, x / 100, y / 100, {
    title = string.format("Margin route: area %d of %d", idx, count()),
    persistent = false, minimap = false, world = false, crazy = true, from = "Margin Tools",
  })
  if ok then tomtomUid = uid end
end

-- ---------------------------------------------------------------- update
local function showPieces()
  local win = MarginGold and MarginGold.window and MarginGold.window()
  if win then
    section = section or buildSection(win)
    section:Show()
    if not win:IsShown() then MarginGold.show() end
    MarginGold.layout()
  end
  floater = floater or buildFloater()
  floater:SetShown(not (db() and db().arrow == false))
  mini = mini or buildMini()
  if not worldLayer then buildWorld() end
  drawWorld()
end

local GOLDC_HERE = MarginUI.S.goldHi   -- the arrow's "Here" text
MarginUI.onTheme(function(S) GOLDC_HERE = S.goldHi end)   -- colour theme
local updating = false   -- MR.update can be reached again from inside itself (advance -> update): once at a time
local function setT(fs, t) if MarginUI then MarginUI.setText(fs, t) else fs:SetText(t) end end
-- On a flight path or dead (a ghost running back): areas you pass over aren't gathered, so the route doesn't move on.
local function paused()
  return ((UnitOnTaxi and UnitOnTaxi("player")) or (UnitIsDeadOrGhost and UnitIsDeadOrGhost("player"))) and true or false
end
MR.paused = paused
local function updateBody()
  if not route then return end
  do local m, x, y = playerPos() legTrack(m, x, y) end
  local hold = paused()
  if hold then closest = nil else catchUp() end
  local dist, compass, rel = guidance()
  local map, px, py = playerPos()
  local n = count()
  local x, y = point(idx)
  local node = nodeName(idx)
  if dist and dist <= ARRIVE_YARDS and not hold then MR.advance() return end
  if dist and not hold then
    closest = math.min(closest or dist, dist)
    if closest <= SEEN_YARDS and dist >= closest + PASSED_YARDS then MR.advance(false, true) return end
  end
  local rot = rel or 0
  if section and section:IsShown() then
    local s = section
    setT(s.title, "ROUTE " .. GREYC .. "·|r " .. string.upper(route.zone .. " " .. (route.prof == "Mining" and "ore" or "herbs")))
    setT(s.loop, "loop " .. loops)
    setT(s.next, string.format("Next area: |cffffffff%d of %d|r%s", idx, n, node and (GREYC .. " · " .. node .. "|r") or ""))
    if dist then
      local turn = turnWords(rel)
      setT(s.where, string.format("%d yd %s · %.1f, %.1f", math.floor(dist + 0.5), turn or compass, x, y))
      s.arrow:SetRotation(rot)
      s.arrow:SetVertexColor(1, 1, 1, 1)
      arrowLive.section = true
    else
      arrowLive.section = false
      setT(s.where, string.format("Go to %s (starts at %.1f, %.1f)", route.zone, x, y))
      s.arrow:SetRotation(0)
      s.arrow:SetVertexColor(0.6, 0.6, 0.6, 0.6)
    end
    s.bar:SetWidth(math.max(196 * (idx - 1) / n, 1))
    local est = estimate(route)
    setT(s.est, est and est > 0 and (("Route estimate " .. MarginUI.S.text) .. coins(est) .. "/hr|r") or
      string.format("About %d nodes/hr · loop %d min", math.floor((select(2, loopInfo(route)) or 0) + 0.5), math.floor((loopInfo(route) or 0) + 0.5)))
    local mine, secs
    if MarginGold and MarginGold.rate then mine, secs = MarginGold.rate() end
    if est and est > 0 and mine and secs and secs >= 300 then
      local pct = math.floor((mine / est - 1) * 100 + 0.5)
      setT(s.you, pct >= 0 and string.format("|cff6bd978You: %d%% above|r", pct) or string.format("|cffe0a060You: %d%% below|r", -pct))
    else
      setT(s.you, "")
    end
  end
  if floater and floater:IsShown() then
    local here = MarginSparkle and MarginSparkle.here
    setT(floater.title, string.upper(string.format("Area %d of %d%s", idx, n, node and (" · " .. node) or "")))
    arrowLive.floater = (not here) and dist ~= nil
    if here then   -- the game has picked out a route node near you: you're there
      setT(floater.dist, GOLDC_HERE .. "Here: " .. here .. "|r")
      floater.arrow:SetRotation(0)
      floater.arrow:SetVertexColor(1, 0.86, 0.45, 1)
    elseif dist then
      setT(floater.dist, string.format("%d yd", math.floor(dist + 0.5)))
      floater.arrow:SetRotation(rot)
      floater.arrow:SetVertexColor(1, 1, 1, 1)
    else
      setT(floater.dist, "Go to " .. route.zone)
      floater.arrow:SetRotation(0)
      floater.arrow:SetVertexColor(0.6, 0.6, 0.6, 0.6)
    end
  end
  updateMini(px, py)
  -- The world map is drawn when it opens or changes map (hooks below); here only when the next area changes.
  local drawKey = tostring(route.id) .. ":" .. idx
  if WorldMapFrame and WorldMapFrame:IsShown() and drawKey ~= MR.drawnKey then MR.drawnKey = drawKey drawWorld() end
end
function MR.update()
  if updating then return end
  updating = true
  local ok, err = pcall(updateBody)
  updating = false
  if not ok then error(err, 0) end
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

-- Every frame: only the arrows turn (your facing changes fastest; one cheap call). Ten times a second: everything
-- else (distance, area, minimap dots), as before.
local function turnArrows()
  if not (lastBearing and GetPlayerFacing) then return end
  local facing = GetPlayerFacing()
  if not facing then return end
  local rot = ((-lastBearing) - facing + math.pi) % TWO_PI - math.pi
  if arrowLive.section and section and section:IsShown() then section.arrow:SetRotation(rot) end
  if arrowLive.floater and floater and floater:IsShown() then floater.arrow:SetRotation(rot) end
end
-- The ticker only runs while a route does (a hidden frame gets no OnUpdate): nothing every frame otherwise.
local ticker = CreateFrame("Frame")
ticker:Hide()
MR.ticker = ticker
local elapsed = 0
ticker:SetScript("OnUpdate", function(_, dt)
  if not route then ticker:Hide() return end
  elapsed = elapsed + dt
  if elapsed >= TICK then
    elapsed = 0
    if MarginUI then MarginUI.timed("route (10 a second)", MR.update) else MR.update() end
  else
    turnArrows()
  end
end)

-- Routes keep their points as text ("56.6,41.3,...") until one is started: unpacking every route at login would
-- take about 10 times the memory.
local function unpackRoute(r)
  if type(r.pts) == "string" then
    local t = {}
    for v in r.pts:gmatch("[^,]+") do t[#t + 1] = tonumber(v) end
    r.pts = t
  end
  if type(r.ni) == "string" then
    local t = {}
    for v in r.ni:gmatch("[^,]+") do t[#t + 1] = tonumber(v) end
    r.ni = t
  end
  return r
end
MR.unpackRoute = unpackRoute
-- Extension contract (Margin Tools: Cultivate draws herb spots on the minimap with these): keep names and meaning.
MR.mapSize = mapSize               -- (map) -> { yards east-west, yards north-south } or false
MR.minimapRadius = minimapRadius   -- () -> yards from the minimap's centre to its edge
MR.playerPos = playerPos           -- () -> map, x, y (0-1)
local counted = setmetatable({}, { __mode = "k" })   -- counted once per route (the home screen asks every redraw)
local function pointCount(r)
  if type(r.pts) == "table" then return math.floor(#r.pts / 2) end
  if counted[r] then return counted[r] end
  if MarginLoop and r.st then   -- the loop it would run as it comes: the Short one, else every stop
    counted[r] = select(2, tostring(r.sh or r.st):gsub(r.sh and "," or ";", "")) + 1
    return counted[r]
  end
  local commas = select(2, tostring(r.pts or ""):gsub(",", ","))
  counted[r] = math.floor((commas + 1) / 2)
  return counted[r]
end
MR.pointCount = pointCount

-- The points to run: the loop you picked (MarginLoop.lua), or the route's own when it has no stops. False: your picks
-- leave nothing to run round.
local function usePlan(r)
  local plan = MarginLoop and MarginLoop.plan(r)
  if not plan then unpackRoute(r) return true end
  if plan.only then return false end
  r.pts, r.ni = plan.pts, plan.ni
  return true
end
-- A pick changed: a route you're on goes on with the new loop, from the nearest area.
function MR.changed(map)
  if not route or (map and route.map ~= map) then return end
  if not usePlan(route) then
    MR.stop()
    say("nothing left on that route with those picks, so it stopped.")
    return
  end
  recent, leg, closest = {}, nil, nil
  idx = nearestPoint()
  MR.drawnKey = nil
  setTomTom()
  drawWorld()
  MR.update()
end

function MR.start(r, quiet)
  if not r or pointCount(r) < 2 then
    if not quiet then say("that route has no areas to walk. Pick another (/margin route list).") end
    return
  end
  if not usePlan(r) then
    if not quiet then say("nothing to gather there yet at your skill, or with what you picked. The route's page shows it all.") end
    return
  end
  if MarginUI and MarginUI.used then MarginUI.used("route") end
  route = r
  ticker:Show()
  recent = {}
  if MarginSparkle and MarginSparkle.onRoute then pcall(MarginSparkle.onRoute, true) end
  idx = nearestPoint()
  leg = nil
  loops = 1
  closest = nil
  startedAt = time()
  if db() then db().route = r.id end
  showPieces()
  setTomTom()
  MR.update()
  if not quiet then
    say(string.format("%s %s route: %d areas, about %d minutes a loop. Starting at the nearest one. Head for each area and grab what your tracking shows; it moves on once you pass.",
      r.zone, r.prof == "Mining" and "ore" or "herb", count(), math.floor((loopInfo(r) or 0) + 0.5)))
  end
end

MR.retarget = setTomTom   -- (used by catchUp, which sits above setTomTom)
function MR.index() return idx end   -- for tests and debug

-- passed: checked from a distance (your tracking showed it empty), not reached, so it ends no timed leg.
function MR.advance(skipped, passed)
  if not route then return end
  noteReached(idx)
  closest = nil
  local reached = idx
  if skipped or passed then leg = nil else legFinish(reached) end
  idx = idx % count() + 1
  if not (skipped or passed) then legStart(reached, idx) end
  if idx == 1 then
    loops = loops + 1
    if not skipped then say("loop finished, starting loop " .. loops .. ".") end
  end
  setTomTom()
  drawWorld()
  MR.update()
end

function MR.stop()
  clearTomTom()
  route = nil
  leg = nil
  if MarginSparkle and MarginSparkle.onRoute then pcall(MarginSparkle.onRoute, false) end
  if section then section:Hide() end
  if floater then floater:Hide() end
  if mini then mini:Hide() end
  if worldLayer then worldLayer:Hide() end
  if db() then db().route = nil end
  if MarginGold and MarginGold.layout then MarginGold.layout() end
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

-- For the home screen: the routes in the zone you're in (your professions first), with their estimates.
function MR.routesHere()
  local map = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
  local list = {}
  for _, r in ipairs(routesFor(map)) do
    list[#list + 1] = { route = r, points = pointCount(r), est = estimate(r) }
  end
  return list
end
function MR.running() return route end
-- Every route, best gold per hour at your house first (routes without a price last): the home screen's All zones.
function MR.allRanked()
  local list = {}
  for _, r in ipairs(MarginRoutes or {}) do list[#list + 1] = { route = r, est = estimate(r) or 0 } end
  table.sort(list, function(a, b)
    if a.est ~= b.est then return a.est > b.est end
    return tostring(a.route.zone) < tostring(b.route.zone)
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

local function onOff(v)
  v = (v or ""):lower()
  if v == "on" then return true elseif v == "off" then return false end
end

function MR.arrowCommand(rest)
  local v = onOff((rest or ""):match("^(%S*)"))
  if db() and v ~= nil then db().arrow = v end
  local on = not (db() and db().arrow == false)
  if floater and route then floater:SetShown(on) end
  say("floating route arrow " .. (on and "ON" or "OFF") .. ". Drag it to move it; right-click it to skip an area. /margin arrow on|off")
end

function MR.command(rest)
  local a, b = (rest or ""):match("^(%S*)%s*(.-)$")
  a = (a or ""):lower()
  if a == "stop" then MR.stop() say("route stopped.") return end
  if a == "skip" then MR.advance(true) return end
  if a == "debug" then
    local map, px, py = playerPos()
    local function shown(list) local n = 0 for _, x in pairs(list or {}) do if x:IsShown() then n = n + 1 end end return n end
    say(string.format("route %s · you on map %s at %s · CreateLine %s · rotate %s",
      route and route.id or "none", tostring(map), px and string.format("%.3f,%.3f", px, py) or "?",
      tostring(Minimap and Minimap.CreateLine ~= nil), tostring(GetCVar and GetCVar("rotateMinimap"))))
    say(string.format("minimap: layer %s, dots %d, lines %d/%d, radius %s",
      tostring(mini and mini:IsShown()), mini and shown(mini.dots) or 0, mini and shown(mini.lines) or 0,
      mini and #mini.lines or 0, tostring(Minimap and minimapRadius())))
    local wm = WorldMapFrame
    say("OpenMap: " .. (OpenMapAPI and ("v" .. tostring(OpenMapAPI.version) .. (openMap() and ", stitched" or ", not stitched")) or "not loaded") ..
      " · axes swapped " .. tostring(swapAxes))
    say(string.format("world map: open %s, map %s, layer %s, size %s, dots %d, lines %d",
      tostring(wm and wm:IsShown()), tostring(wm and wm.GetMapID and wm:GetMapID()), tostring(worldLayer and worldLayer:IsShown()),
      worldLayer and string.format("%dx%d", worldLayer:GetWidth(), worldLayer:GetHeight()) or "-", shown(worldDots), shown(worldLines)))
    local lm = MR.lastMap
    if lm then
      say(string.format("last time the world map showed this route (%ds ago): map %s, size %dx%d, layer level %d, visible %s, alpha %.2f",
        (time and time() or 0) - lm.at, tostring(lm.map), lm.w, lm.h, lm.level, tostring(lm.visible), lm.alpha))
    else
      say("the world map hasn't shown this route yet this session (open the map on the route's zone, then run this again)")
    end
    return
  end
  if a == "arrow" then MR.arrowCommand(b) return end
  if a == "tomtom" then
    local v = onOff(b)
    if db() and v ~= nil then db().tomtom = v or nil end
    say("TomTom arrow for routes: " .. ((db() and db().tomtom) and "ON" or "OFF") ..
      " (not needed: Margin Tools has its own arrow). /margin route tomtom on|off")
    if route then setTomTom() end
    return
  end
  if not MarginRoutes or #MarginRoutes == 0 then say("this copy has no routes.") return end
  for _, r in ipairs(MarginRoutes) do      -- a route code from the site, like 1411-h
    if r.id:lower() == a then MR.start(r) return end
  end
  local map = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
  local list = routesFor(map)
  if a == "list" or #list == 0 then
    if #list == 0 then say("no route for this zone yet. See Farm routes on " .. (MARGIN_SITE or "margintools.app") .. " for the zones with routes.") end
    for _, r in ipairs(list) do
      local est = estimate(r)
      say(string.format("  %s %s: skill %d+, about %d min a loop%s  " .. GREYC .. "/margin route %s|r",
        r.zone, r.prof == "Mining" and "ore" or "herbs", r.skill or 0, math.floor((loopInfo(r) or 0) + 0.5),
        est and est > 0 and (", about " .. coins(est) .. "/hr") or "", r.id))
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
  if MarginUI.on and not MarginUI.on("gather") then return end   -- Settings > Features (1.9)
  local id = db() and db().route
  if id and not route then
    for _, r in ipairs(MarginRoutes or {}) do
      if r.id == id then MR.start(r, true) return end
    end
  end
end)
