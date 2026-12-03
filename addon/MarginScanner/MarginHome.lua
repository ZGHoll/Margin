-- Margin Tools: the home screen. /mt opens it: one panel with a tile for each part of the addon (gold per hour,
-- farm routes, dungeon runs, your auction house, helping Margin, settings), so nobody has to remember commands.
-- It only does work while it's open (it refreshes once a second).

local HOME = {}
MarginHome = HOME

local GOLD = { 0.84, 0.70, 0.42 }
local GREY = { 0.61, 0.64, 0.72 }
local GREEN = { 0.42, 0.85, 0.47 }
local GOLDC, GREYC, WHITEC, GREENC = "|cffd6b26a", "|cff9ba2b8", "|cffffffff", "|cff6bd978"
local W, TILE_W, TILE_H, PAD = 560, 268, 132, 8

local frame, tiles

local MONTHS = { "Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec" }
local function priceDate()   -- "2026-12-03" -> "3 Dec"
  local y, m, d = tostring(MarginPrices and MarginPrices.date or ""):match("^(%d+)-(%d+)-(%d+)")
  return y and (tonumber(d) .. " " .. (MONTHS[tonumber(m)] or m)) or "?"
end

local function say(msg) DEFAULT_CHAT_FRAME:AddMessage(GOLDC .. "Margin Tools|r: " .. msg) end
local function G() return MarginGold end
local function gdb() return G() and G().db and G().db() end
local function sdb() return MarginScannerDB end

local function fontString(parent, template, size, color)
  local fs = parent:CreateFontString(nil, "OVERLAY", template or "GameFontHighlightSmall")
  if size then
    local font, _, flags = fs:GetFont()
    fs:SetFont(font, size, flags)
  end
  if color then fs:SetTextColor(color[1], color[2], color[3]) end
  fs:SetJustifyH("LEFT")
  fs:SetWordWrap(false)
  return fs
end

local function titleFont(fs, size)
  if MARGIN_TITLE_FONT then fs:SetFont(MARGIN_TITLE_FONT, size, "") end
  fs:SetTextColor(GOLD[1], GOLD[2], GOLD[3])
end

local function backdrop(f, bg, edge)
  if not f.SetBackdrop then return end
  f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
  f:SetBackdropColor(bg[1], bg[2], bg[3], bg[4])
  f:SetBackdropBorderColor(edge[1], edge[2], edge[3], edge[4])
end

-- A small bordered button with gold text (white on hover).
local function button(parent, label, onClick)
  local b = CreateFrame("Button", nil, parent, BackdropTemplateMixin and "BackdropTemplate" or nil)
  backdrop(b, { 0.08, 0.11, 0.18, 1 }, { GOLD[1], GOLD[2], GOLD[3], 0.7 })
  b.label = fontString(b, "GameFontHighlightSmall", nil, GOLD)
  b.label:SetPoint("CENTER")
  b.label:SetText(label)
  b:SetSize(b.label:GetStringWidth() + 16, 18)
  b:SetScript("OnEnter", function(self) self.label:SetTextColor(1, 1, 1) end)
  b:SetScript("OnLeave", function(self) self.label:SetTextColor(GOLD[1], GOLD[2], GOLD[3]) end)
  b:SetScript("OnClick", onClick)
  function b:SetLabel(text)
    self.label:SetText(text)
    self:SetWidth(self.label:GetStringWidth() + 16)
  end
  return b
end

local function row(buttons, parent, y)
  local x = 10
  for _, b in ipairs(buttons) do
    b:ClearAllPoints()
    b:SetPoint("BOTTOMLEFT", parent, "BOTTOMLEFT", x, y or 10)
    x = x + b:GetWidth() + 6
  end
end

local function tile(parent, col, rowIndex, title)
  local t = CreateFrame("Frame", nil, parent, BackdropTemplateMixin and "BackdropTemplate" or nil)
  t:SetSize(TILE_W, TILE_H)
  t:SetPoint("TOPLEFT", PAD + col * (TILE_W + PAD), -44 - rowIndex * (TILE_H + PAD))
  backdrop(t, { 1, 1, 1, 0.02 }, { GOLD[1], GOLD[2], GOLD[3], 0.35 })
  t.title = fontString(t, "GameFontNormalSmall")
  titleFont(t.title, 11)
  t.title:SetPoint("TOPLEFT", 10, -9)
  t.title:SetText(title)
  t.note = fontString(t, "GameFontHighlightSmall", 10, GREY)
  t.note:SetPoint("TOPRIGHT", -10, -10)
  t.note:SetJustifyH("RIGHT")
  t.lines = {}
  for i = 1, 4 do
    local l = fontString(t, "GameFontHighlightSmall", 11)
    l:SetPoint("TOPLEFT", 10, -12 - i * 16)
    l:SetWidth(TILE_W - 20)
    t.lines[i] = l
  end
  return t
end

local function setLines(t, list)
  for i = 1, 4 do t.lines[i]:SetText(list[i] or "") end
end

-- ---------------------------------------------------------------- the tiles
local function buildGold(parent)
  local t = tile(parent, 0, 0, "GOLD PER HOUR")
  t.big = fontString(t, "GameFontNormalLarge", 20, GREEN)
  t.big:SetPoint("TOPLEFT", 10, -28)
  t.open = button(t, "Open window", function() if G() then G().show() end end)
  t.hist = button(t, "History", function() if G() then G().command("gold", "history") end end)
  t.code = button(t, "Session code", function() if G() then G().copyCode() end end)
  row({ t.open, t.hist, t.code }, t)
  return t
end

local function buildRoutes(parent)
  local t = tile(parent, 1, 0, "FARM ROUTES")
  t.a = button(t, "Start herb route", function() end)
  t.b = button(t, "Start ore route", function() end)
  t.all = button(t, "All zones", function()
    say("routes cover 36 zones: open Farm routes on " .. (MARGIN_SITE or "margintools.app") .. " to see them all, or type /mt route list in a zone.")
  end)
  return t
end

local function buildRuns(parent)
  local t = tile(parent, 0, 1, "DUNGEON RUNS")
  t.all = button(t, "All runs", function() if G() then G().command("runs", "") end end)
  row({ t.all }, t)
  return t
end

local function buildHouse(parent)
  local t = tile(parent, 1, 1, "YOUR AUCTION HOUSE")
  t.change = button(t, "Change house", function() if G() then G().command("house", "") end end)
  row({ t.change }, t)
  return t
end

local function buildHelp(parent)
  local t = tile(parent, 0, 2, "HELP MARGIN")
  t.note:SetText("thank you")
  t.scan = button(t, "Scan now", function() SlashCmdList.MARGINSCANNER("scan") end)
  t.how = button(t, "How to upload", function()
    say("after /reload or logging out, upload WTF\\Account\\<your account>\\SavedVariables\\MarginScanner.lua at " ..
      (MARGIN_SITE or "margintools.app") .. "/upload.html. It keeps Margin's prices, routes and dungeon numbers accurate for everyone.")
  end)
  row({ t.scan, t.how }, t)
  return t
end

-- Settings: each line is a clickable ON/OFF switch.
local SETTINGS = {
  { "Floating route arrow", function(d) return d.arrow ~= false end, function(d, v) d.arrow = v if MarginRoute and MarginRoute.running() then MarginRoute.arrowCommand(v and "on" or "off") end end },
  { "Record node positions", function(d) return d.nodeLog ~= false end, function(d, v) d.nodeLog = v end },
  { "Count dungeon loot", function(d) return d.sources.dungeon end, function(d, v) d.sources.dungeon = v end },
  { "Count quest rewards", function(d) return d.sources.quest end, function(d, v) d.sources.quest = v end },
  { "Class in dungeon runs", function(d) return d.recordClass ~= false end, function(d, v) d.recordClass = v end },
}

local function buildSettings(parent)
  local t = tile(parent, 1, 2, "SETTINGS")
  t.switches = {}
  for i, s in ipairs(SETTINGS) do
    local b = CreateFrame("Button", nil, t)
    b:SetSize(TILE_W - 20, 16)
    b:SetPoint("TOPLEFT", 10, -12 - i * 17)
    b.name = fontString(b, "GameFontHighlightSmall", 11)
    b.name:SetPoint("LEFT")
    b.name:SetText(s[1])
    b.state = fontString(b, "GameFontNormalSmall", 11)
    b.state:SetPoint("RIGHT")
    b:SetScript("OnClick", function()
      local d = gdb()
      if d then s[3](d, not s[2](d)) HOME.refresh() end
    end)
    b:SetScript("OnEnter", function(self) self.name:SetTextColor(1, 1, 1) end)
    b:SetScript("OnLeave", function(self) self.name:SetTextColor(0.92, 0.91, 0.87) end)
    t.switches[i] = b
  end
  return t
end

-- ---------------------------------------------------------------- refresh
local function refreshGold(t)
  local s = G() and G().summary and G().summary()
  if not s then
    t.big:SetText("")
    t.note:SetText("")
    setLines(t, { "", "", "No farming yet. Gather, skin or fish and", "the gold per hour starts by itself." })
    return
  end
  t.note:SetText(string.format("%s · %s%s", s.zone or "?", G().clock(s.secs), s.live and "" or " · last"))
  t.big:SetText(G().coins(s.rate, true) .. GREYC .. "  per hour|r")
  setLines(t, { "", "", string.format("Earned %s%s", G().coins(s.total, true), s.nodes > 0 and (" · " .. s.nodes .. " nodes") or "") })
end

local function startButton(b, item)
  if not item then b:Hide() return end
  b:SetLabel(item.route.prof == "Mining" and "Start ore route" or "Start herb route")
  b:SetScript("OnClick", function() if MarginRoute then MarginRoute.start(item.route) end HOME.refresh() end)
  b:Show()
end

local function refreshRoutes(t)
  local list = MarginRoute and MarginRoute.routesHere and MarginRoute.routesHere() or {}
  local running = MarginRoute and MarginRoute.running and MarginRoute.running()
  t.note:SetText(list[1] and list[1].route.zone or (GetZoneText and GetZoneText() or ""))
  if #list == 0 then
    setLines(t, { "No route for this zone yet.", GREYC .. "Routes cover 36 zones, and new zones fill in|r", GREYC .. "from players' uploads.|r" })
    t.a:Hide() t.b:Hide()
    row({ t.all }, t)
    return
  end
  local lines = {}
  for i = 1, math.min(#list, 2) do
    local x = list[i]
    lines[i] = string.format("%s · %d points · %d min loop%s", x.route.prof == "Mining" and "Ore" or "Herbs", x.points,
      math.floor((x.route.mins or 0) + 0.5), x.est and x.est > 0 and (" · " .. WHITEC .. "~" .. G().coins(x.est, true) .. "/hr|r") or "")
  end
  if running then lines[3] = GREENC .. "Running: " .. running.zone .. (running.prof == "Mining" and " ore" or " herbs") .. "|r" end
  setLines(t, lines)
  startButton(t.a, list[1])
  startButton(t.b, list[2])
  local shown = {}
  for _, b in ipairs({ t.a, t.b, t.all }) do if b:IsShown() then shown[#shown + 1] = b end end
  row(shown, t)
end

local function refreshRuns(t)
  local d = gdb()
  local runs = d and d.runs or {}
  local current = d and d.run
  t.note:SetText(#runs > 0 and ("last " .. math.min(#runs, 3)) or "")
  local lines = {}
  if current then
    local secs = (current.secs or 0) + (current.inAt and (time() - current.inAt) or 0)
    lines[#lines + 1] = GREENC .. "Now: " .. (current.i or "?") .. " · " .. G().clock(secs) .. "|r"
  end
  for i = #runs, math.max(1, #runs - 2), -1 do
    local r = runs[i]
    if #lines >= 3 then break end
    lines[#lines + 1] = string.format("%s · %s · %s%s %s(%s/hr)|r", r.i or "?", G().clock(r.secs or 0), WHITEC,
      G().coins(r.value or 0, true), GREYC, G().coins((r.value or 0) * 3600 / math.max(r.secs or 60, 60), true))
  end
  if #lines == 0 then
    lines = { "No dungeon runs yet. Each dungeon visit is", "saved by itself: time inside and the loot." }
  end
  setLines(t, lines)
end

local function refreshHouse(t)
  local d = gdb()
  local mine = MarginHouse and MarginHouse.houseForMe and MarginHouse.houseForMe()
  local label = G() and G().houseLabel and G().houseLabel() or "?"
  t.note:SetText(d and d.house and mine == d.house and "found for you" or "")
  local date = priceDate()
  local age = G() and G().priceAgeDays and G().priceAgeDays()
  setLines(t, {
    WHITEC .. label .. "|r",
    d and d.house and (mine == d.house and GREYC .. "Your server's house|r" or GREYC .. "Chosen by you|r")
      or GREYC .. "No house chosen: average of all houses|r",
    (age and age > 3) and ("|cffe0a060Prices of " .. date .. ": update Margin Tools|r") or (GREYC .. "Prices of " .. date .. "|r"),
  })
end

local function refreshHelp(t)
  local d, g = sdb(), gdb()
  local items = 0
  if d and d.items then for _ in pairs(d.items) do items = items + 1 end end
  local scanned = d and d.scanned and date("%d %b", d.scanned) or "never"
  setLines(t, {
    string.format("Last scan: %s · %d items", scanned, items),
    string.format("%d nodes · %d dungeon runs saved", g and #g.nodes or 0, g and #g.runs or 0),
    GREYC .. "Upload your file at " .. (MARGIN_SITE or "margintools.app") .. "/upload|r",
  })
end

local function refreshSettings(t)
  local d = gdb()
  if not d then return end
  for i, s in ipairs(SETTINGS) do
    local on = s[2](d) and true or false
    t.switches[i].state:SetText(on and "ON" or "OFF")
    if on then t.switches[i].state:SetTextColor(GREEN[1], GREEN[2], GREEN[3])
    else t.switches[i].state:SetTextColor(GREY[1], GREY[2], GREY[3]) end
  end
end

function HOME.refresh()
  if not (frame and frame:IsShown()) then return end
  local d = gdb()
  frame.date:SetText(GREYC .. "Prices of " .. priceDate() .. " · |r" .. GOLDC .. (MARGIN_SITE or "margintools.app") .. "|r")
  local ok, err = pcall(function()
    refreshGold(tiles.gold)
    refreshRoutes(tiles.routes)
    refreshRuns(tiles.runs)
    refreshHouse(tiles.house)
    refreshHelp(tiles.help)
    refreshSettings(tiles.settings)
  end)
  if not ok and d and d.debug then say("home screen: " .. tostring(err)) end
end

-- ---------------------------------------------------------------- the panel
local function build()
  local f = CreateFrame("Frame", "MarginToolsHome", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
  f:SetSize(W, 44 + 3 * (TILE_H + PAD) + PAD)
  f:SetPoint("CENTER", 0, 60)
  f:SetFrameStrata("DIALOG")
  f:SetClampedToScreen(true)
  f:EnableMouse(true)
  f:SetMovable(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", f.StartMoving)
  f:SetScript("OnDragStop", f.StopMovingOrSizing)
  backdrop(f, { 0.055, 0.082, 0.137, 0.97 }, { GOLD[1], GOLD[2], GOLD[3], 0.95 })
  f.title = fontString(f, "GameFontNormalLarge")
  titleFont(f.title, 16)
  f.title:SetPoint("TOPLEFT", 12, -12)
  f.title:SetText("MARGIN TOOLS")
  f.close = CreateFrame("Button", nil, f)
  f.close:SetSize(18, 18)
  f.close:SetPoint("TOPRIGHT", -8, -10)
  f.close.x = fontString(f.close, "GameFontNormal", 13, GOLD)
  f.close.x:SetPoint("CENTER")
  f.close.x:SetText("x")
  f.close:SetScript("OnClick", function() f:Hide() end)
  f.date = fontString(f, "GameFontHighlightSmall", 11)
  f.date:SetPoint("RIGHT", f.close, "LEFT", -8, 0)
  f.line = f:CreateTexture(nil, "ARTWORK")
  f.line:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 0.35)
  f.line:SetPoint("TOPLEFT", 0, -36)
  f.line:SetPoint("TOPRIGHT", 0, -36)
  f.line:SetHeight(1)
  tiles = {
    gold = buildGold(f), routes = buildRoutes(f), runs = buildRuns(f),
    house = buildHouse(f), help = buildHelp(f), settings = buildSettings(f),
  }
  local elapsed = 0
  f:SetScript("OnUpdate", function(_, dt)
    elapsed = elapsed + dt
    if elapsed >= 1 then elapsed = 0 HOME.refresh() end
  end)
  f:SetScript("OnShow", function() HOME.refresh() end)
  if UISpecialFrames then table.insert(UISpecialFrames, "MarginToolsHome") end   -- Escape closes it
  f:Hide()
  return f
end

function HOME.tiles() return tiles end   -- for tests

function HOME.toggle()
  frame = frame or build()
  if frame:IsShown() then frame:Hide() else frame:Show() HOME.refresh() end
end
