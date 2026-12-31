-- Margin Tools: the home screen. /margin opens it: one panel with a tile for each part of the addon (gold per hour,
-- farm routes, dungeon runs, your auction house, helping Margin, settings), so nobody has to remember commands.
-- It only does work while it's open (it refreshes once a second).

local ns = select(2, ...)   -- Margin Tools' own table: what the files share, so none of it is global
local HOME = {}
-- Forever has only C_Item.GetItemInfo (the old global is gone); older clients and the tests the global.
local function GetItemInfo(id) local f = (C_Item and C_Item.GetItemInfo) or _G.GetItemInfo if f then return f(id) end end
_G["BINDING_NAME_MARGINTOOLS_SEARCH"] = "Search items and windows"   -- Bindings.xml; Settings > General > Search key
local picking = false        -- the banner shows the house picker (after "Change house" or /margin house)
ns.MarginHome = HOME

local GOLD = ns.MarginUI.C.gold
local GREY = ns.MarginUI.C.grey
local GREEN = { 0.42, 0.85, 0.47 }
local GOLDC, GREYC, WHITEC, GREENC = "|cffd6b26a", "|cff9ba2b8", "|cffffffff", "|cff6bd978"
ns.MarginUI.onTheme(function(S) GOLDC = S.gold GREYC = S.grey end)   -- colour theme
local W, TILE_W, TILE_H, PAD = 560, 268, 132, 8
local BAND_H = 22                    -- the header band across the top of each tile (1.7.13)
local BEST_H = 90                    -- the "Today's best" banner across the top
local SEARCH_H = 24                  -- the search box under the title (1.7.6)
local BEST_Y = 44 + SEARCH_H + PAD   -- where the banner starts
local TOP = BEST_Y + BEST_H + PAD    -- where the tiles start (HOME.layout moves it for Start here and Moving today)
local START_H = 132                  -- Start here (1.9): shown until "Got it"
local COMP_H = 38                    -- the weekly dungeon competition's notice, while one runs and until its x
local MOVES_H = 84                   -- Moving today (1.9): two rows of two, so the window still fits a 1080p screen
local MOVE_ROWS = 2                  -- rows per column
local QUALITY = { [0] = "|cff9d9d9d", "|cffffffff", "|cff1eff00", "|cff0070dd", "|cffa335ee", "|cffff8000" }

local frame, tiles
local build   -- the panel (below); declared here for the search's /margin find

local MONTHS = { "Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec" }
local function say(msg) DEFAULT_CHAT_FRAME:AddMessage(GOLDC .. "Margin Tools|r: " .. msg) end
local function G() return ns.MarginGold end
local function gdb() return G() and G().db and G().db() end

-- "Prices updated today" / "yesterday" / "3 days ago". The price file's date is in UTC, so a file made this evening
-- (Pacific) can carry tomorrow's date: anything not older than a day reads as today.
local function priceWhen()
  local age = G() and G().priceAgeDays and G().priceAgeDays()
  if not age then return "Prices: vendor only" end
  if age <= 0 then return "Prices updated today" end
  if age == 1 then return "Prices updated yesterday" end
  return "Prices updated " .. age .. " days ago"
end

local function sdb() return MarginScannerDB end

-- set text only when it changes (MarginUI.setText)
-- How many zones have a route (counted once from Routes.lua, not written into the text).
local zoneCount
local function routeZones()
  if not zoneCount then
    local seen, n = {}, 0
    for _, r in ipairs(ns.MarginRoutes or {}) do if r.map and not seen[r.map] then seen[r.map] = true n = n + 1 end end
    zoneCount = n
  end
  return zoneCount
end
local function setT(fs, t) if ns.MarginUI then ns.MarginUI.setText(fs, t) else fs:SetText(t) end end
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
  if ns.MARGIN_TITLE_FONT then fs:SetFont(ns.MARGIN_TITLE_FONT, size, "") end
  fs:SetTextColor(ns.MarginUI.rgb("goldHi"))   -- 1.9: the logo's light gold
end

-- radius: 6 for windows and tiles (default), 4 for buttons (MarginUI.round: slightly rounded corners)
local function backdrop(f, bg, edge, radius)
  if not f.SetBackdrop then return end
  f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
  f:SetBackdropColor(bg[1], bg[2], bg[3], bg[4])
  f:SetBackdropBorderColor(edge[1], edge[2], edge[3], edge[4])
  if ns.MarginUI then ns.MarginUI.round(f, radius or 6) end
end

-- A small bordered button with gold text (white on hover).
local function button(parent, label, onClick)
  -- 1.7.21: a hairline pill with a clean label (Inter), like the site's tabs
  -- 8 Dec: the same solid gold pill as the quick windows' main button (one kind of button everywhere)
  local b = CreateFrame("Button", nil, parent)
  b.label = fontString(b, "GameFontHighlightSmall")
  ns.MarginUI.buttonFont(b.label, 10)
  b.label:SetPoint("CENTER", 0, 0)
  b.label:SetText(label)
  b:SetHeight(20)
  ns.MarginUI.fit(b, b.label, 22)
  ns.MarginUI.solidButton(b, b.label)
  b:SetScript("OnClick", onClick)
  if ns.MarginUI then ns.MarginUI.press(b, b.label) ns.MarginUI.pad(b, 2) end
  function b:SetLabel(text)
    self.label:SetText(text)
    ns.MarginUI.fit(self, self.label, rawget(self, "fitPad") or 22)
  end
  return b
end

-- A tile's buttons, left to right, each hanging off the one before (so they stay apart when the heading font loads
-- and they're measured again). They always fit inside the tile: when the labels are too wide (the heading font's
-- capitals run wider than the game's font), the row steps the label size down until they do. Laid out again
-- once the font is in (MarginUI.afterRefit) and whenever the tile is shown.
local rows = setmetatable({}, { __mode = "k" })
local function lay(parent)
  local r = rows[parent]
  if not r then return end
  local buttons, y = r.buttons, r.y
  local avail = (parent.GetWidth and parent:GetWidth() or 0) - 20
  local function total()
    local w = 0
    for _, b in ipairs(buttons) do w = w + (b:GetWidth() or 0) end
    return w + math.max(0, #buttons - 1) * 6
  end
  if avail > 0 then
    -- one size for every button on the home screen; a row that's too wide trims the padding
    for _, step in ipairs({ { 10, 22 }, { 10, 16 }, { 10, 12 }, { 9, 12 } }) do   -- labels are kept short enough to fit
      for _, b in ipairs(buttons) do
        if b.label and (rawget(b, "fontSize") ~= step[1] or rawget(b, "fitPad") ~= step[2]) then
          b.fontSize, b.fitPad = step[1], step[2]
          ns.MarginUI.buttonFont(b.label, step[1])
          ns.MarginUI.fit(b, b.label, step[2])
        end
      end
      if total() <= avail then break end
    end
  end
  for i, b in ipairs(buttons) do
    b:ClearAllPoints()
    if i == 1 then b:SetPoint("BOTTOMLEFT", parent, "BOTTOMLEFT", 10, y or 10)
    else ns.MarginUI.after(b, buttons[i - 1]) end
  end
end
local function row(buttons, parent, y)
  local first = not rows[parent]
  rows[parent] = { buttons = buttons, y = y }
  lay(parent)
  if first and parent.HookScript then parent:HookScript("OnShow", lay) end
end
ns.MarginUI.afterRefit(function() for p in pairs(rows) do lay(p) end end)

-- 1.9 (Option C): no boxes. A section is its label and a hairline above it; the right column has a line on its left.
local function dividers(t, left)
  t.divTop = ns.MarginUI.divider(t, true)
  t.divTop:SetPoint("TOPLEFT", t, "TOPLEFT", -PAD / 2, PAD / 2)
  t.divTop:SetPoint("TOPRIGHT", t, "TOPRIGHT", PAD / 2, PAD / 2)
  if left then
    t.divLeft = ns.MarginUI.divider(t, false)
    t.divLeft:SetPoint("TOPLEFT", t, "TOPLEFT", -PAD / 2, PAD / 2)
    t.divLeft:SetPoint("BOTTOMLEFT", t, "BOTTOMLEFT", -PAD / 2, -PAD / 2)
  end
end
local function sectionTitle(t, title)
  t.band = ns.MarginUI.band(t, BAND_H)
  t.band.line:SetAlpha(0)   -- the line goes above the section, not under its label
  t.title = fontString(t, "GameFontNormalSmall")
  ns.MarginUI.sectionLabel(t.title, 10)
  t.title:SetPoint("LEFT", t.band, "LEFT", 9, -1)
end
local function tile(parent, col, rowIndex, title)
  local t = CreateFrame("Frame", nil, parent, BackdropTemplateMixin and "BackdropTemplate" or nil)
  t:SetSize(TILE_W, TILE_H)
  t:SetPoint("TOPLEFT", PAD + col * (TILE_W + PAD), -TOP - rowIndex * (TILE_H + PAD))
  dividers(t, true)
  sectionTitle(t, title)
  t.title:SetText(title)
  t.note = fontString(t, "GameFontHighlightSmall", 10, GREY)
  t.note:SetPoint("RIGHT", t.band, "RIGHT", -9, 0)
  t.note:SetPoint("LEFT", t.title, "RIGHT", 8, 0)   -- never over the heading: a long note is cut short with "..."
  t.note:SetJustifyH("RIGHT")
  t.note:SetWordWrap(false)
  t.lines = {}
  for i = 1, 4 do
    local l = fontString(t, "GameFontHighlightSmall", 11)
    l:SetPoint("TOPLEFT", 10, -16 - i * 16)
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
  t.big = fontString(t, "GameFontNormalLarge", 20, { 1, 1, 1 })   -- 1.9: white; green is only for profit
  t.big:SetPoint("TOPLEFT", 10, -32)
  t.open = button(t, "Open", function() if G() then G().show() end end)
  t.hist = button(t, "History", function() if G() then G().command("gold", "history") end end)
  t.code = button(t, "Code", function() if G() then G().copyCode() end end)   -- the session code (tooltip says so)
  t.code:HookScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText("Session code", 1, 1, 1)
    GameTooltip:AddLine("Copy this session's code, to paste on margintools.app", ns.MarginUI.rgb("grey"))
    GameTooltip:Show()
  end)
  t.code:HookScript("OnLeave", function() GameTooltip:Hide() end)
  t.ledger = button(t, "Ledger", function() if ns.MarginLedger then ns.MarginLedger.toggle() end end)
  row({ t.open, t.hist, t.code, t.ledger }, t)
  -- The ledger's one line (line 4): click it for the ledger window.
  t.ledgerHit = CreateFrame("Button", nil, t)
  t.ledgerHit:SetPoint("TOPLEFT", t.lines[4], "TOPLEFT", 0, 2)
  t.ledgerHit:SetSize(TILE_W - 20, 16)
  t.ledgerHit:SetScript("OnClick", function() if ns.MarginLedger then ns.MarginLedger.toggle() end end)
  return t
end

local function buildRoutes(parent)
  local t = tile(parent, 1, 0, "FARM ROUTES")
  t.a = button(t, "Herb route", function() end)
  t.b = button(t, "Ore route", function() end)
  t.all = button(t, "All zones", function() if ns.MarginItems then ns.MarginItems.showRoutes() end end)   -- 1.9: in this window
  return t
end

local function buildRuns(parent)
  local t = tile(parent, 0, 1, "DUNGEON RUNS")
  t.all = button(t, "All runs", function() if G() then G().command("runs", "") end end)
  t.best = button(t, "Best dungeons", function() if ns.MarginItems then ns.MarginItems.showDungeons() end end)   -- 1.9
  row({ t.all, t.best }, t)
  return t
end

-- Shopping list from margintools.app (MarginShop.lua). Your auction house moved up into the title bar.
local function buildShop(parent)
  local t = tile(parent, 1, 1, "SHOPPING LIST")
  t.paste = button(t, "Paste list", function() if ns.MarginShop then ns.MarginShop.open() end end)
  t.clear = button(t, "Clear", function()
    local MS = ns.MarginShop
    if MS and MS.canUndo and MS.canUndo() then MS.undoClear() elseif MS then MS.clear() end
    HOME.refresh()
  end)
  row({ t.paste, t.clear }, t)
  return t
end

-- Help Margin: a slim bar under the tiles (scan, saved spots and runs, upload code).
local BAR_H = 32   -- room around its buttons
local function buildHelp(parent)
  local t = CreateFrame("Frame", nil, parent, BackdropTemplateMixin and "BackdropTemplate" or nil)
  t:SetPoint("TOPLEFT", PAD, -TOP - 3 * (TILE_H + PAD))
  t:SetSize(W - 2 * PAD, BAR_H)
  dividers(t, false)   -- 1.9 (Option C): an open bar under a hairline
  t.title = fontString(t, "GameFontNormalSmall")
  ns.MarginUI.sectionLabel(t.title, 10)
  t.title:SetPoint("LEFT", 10, 0)
  t.title:SetText("HELP MARGIN")
  t.text = fontString(t, "GameFontHighlightSmall", 10, GREY)
  t.text:SetPoint("LEFT", t.title, "RIGHT", 8, 0)
  t.scan = button(t, "Scan now", function() SlashCmdList.MARGINSCANNER("scan") end)
  t.code = button(t, "Upload code", function() HOME.uploadCode() end)
  t.sync = button(t, "Sync", function() HOME.sync() end)
  t.scan:SetPoint("RIGHT", t, "RIGHT", -8, 0)
  ns.MarginUI.before(t.code, t.scan)
  ns.MarginUI.before(t.sync, t.code)
  t.text:SetPoint("RIGHT", t.sync, "LEFT", -8, 0)   -- long counts shorten instead of running under the buttons
  t.text:SetJustifyH("LEFT")
  if t.text.SetWordWrap then t.text:SetWordWrap(false) end
  t.sync:HookScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText("Sync")
    GameTooltip:AddLine("Saves your Margin data now (your UI reloads for a few seconds), so " .. (ns.MARGIN_SITE or "margintools.app") ..
      " picks it up by itself in Chrome, Edge or Opera once you've chosen your file on its Upload page. Logging out saves it too.",
      GREY[1], GREY[2], GREY[3], true)
    GameTooltip:Show()
  end)
  t.sync:HookScript("OnLeave", function() GameTooltip:Hide() end)
  t.code:HookScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText("Help Margin")
    GameTooltip:AddLine("Paste the code at " .. (ns.MARGIN_SITE or "margintools.app") .. "/upload, or upload your whole " ..
      "SavedVariables\\MarginScanner.lua there after a /reload. It keeps prices, routes and dungeon numbers accurate for everyone.",
      GREY[1], GREY[2], GREY[3], true)
    GameTooltip:Show()
  end)
  t.code:HookScript("OnLeave", function() GameTooltip:Hide() end)
  return t
end

-- Profession cooldowns (MarginCooldowns): every character's, ready first. Each line: name and character, then
-- "Ready" or how long.
local CD_ROWS = 4
local function buildCooldowns(parent)
  local t = tile(parent, 0, 2, "COOLDOWNS")
  t.right = {}
  for i = 1, CD_ROWS do
    local r = fontString(t, "GameFontHighlightSmall", 11)
    r:SetPoint("TOPRIGHT", -10, -12 - i * 16)
    r:SetJustifyH("RIGHT")
    t.right[i] = r
    t.lines[i]:SetWidth(TILE_W - 100)
  end
  -- Show all: the cooldowns window, every character's (8 Dec streamline: reachable from home, not only /margin cd)
  t.open = button(t, "Show all", function() if ns.MarginCooldowns and ns.MarginCooldowns.toggle then ns.MarginCooldowns.toggle() end end)
  row({ t.open }, t)
  return t
end

-- Your auctions: this character's listings, undercuts and sales waiting in the mail, from the last visit to the
-- auction house and mailbox (MarginUndercut.snapshot). Settings moved to the cog in the title bar.
local function buildAuctions(parent)
  local t = tile(parent, 1, 2, "YOUR AUCTIONS")
  return t
end

-- ---------------------------------------------------------------- Start here (1.9, 12/18/2026)
-- Once, until "Got it": what Margin is in three lines, with "What do you do for gold?" (the welcome picker's question,
-- merged in: it was a separate pop-up before). Picking nothing changes nothing (MarginSettings.applyDoing).
local DOING = { { "gather", "Gather" }, { "craft", "Craft" }, { "trade", "Trade" } }
local startPicks = {}
function HOME.startShown()
  local d = gdb()
  return d ~= nil and d.startDone ~= true
end
local function seedStart()   -- start from what you picked before (the 1.8 picker, or Settings)
  if HOME.startSeeded then return end
  HOME.startSeeded = true
  local d = gdb()
  for k, v in pairs(d and type(d.doing) == "table" and d.doing or {}) do startPicks[k] = v and true or nil end
end
function HOME.startPicked(key) seedStart() return startPicks[key] and true or false end
function HOME.startPick(key) seedStart() startPicks[key] = not startPicks[key] or nil end
function HOME.startGot()
  local d = gdb()
  if d then d.startDone = true end
  local any = next(startPicks) ~= nil
  -- the same picks as before change nothing: what you've since set by hand in Settings stays
  local had, same = d and type(d.doing) == "table" and d.doing or {}, true
  for _, k in ipairs({ "gather", "craft", "trade" }) do if (had[k] and true or false) ~= (startPicks[k] and true or false) then same = false end end
  if any and not same and ns.MarginSettings and ns.MarginSettings.applyDoing then pcall(ns.MarginSettings.applyDoing, startPicks) end
end
local function buildStart(parent)
  local t = CreateFrame("Frame", nil, parent, BackdropTemplateMixin and "BackdropTemplate" or nil)
  t:SetSize(W - 2 * PAD, START_H)
  backdrop(t, { ns.MarginUI.C.btnFill[1], ns.MarginUI.C.btnFill[2], ns.MarginUI.C.btnFill[3], 0.9 }, { ns.MarginUI.C.line[1], ns.MarginUI.C.line[2], ns.MarginUI.C.line[3], 1 })
  t.head = fontString(t, "GameFontNormal", 13, { 1, 1, 1 })
  t.head:SetPoint("TOPLEFT", 12, -10)
  t.head:SetText("Start here: Margin in 30 seconds")
  t.ask = fontString(t, "GameFontHighlightSmall", 11)
  t.ask:SetPoint("TOPLEFT", 12, -32)
  t.ask:SetText("What do you do for gold?")
  t.chips = {}
  for i, c in ipairs(DOING) do
    local b = CreateFrame("Button", nil, t)
    b.label = fontString(b, "GameFontHighlightSmall")
    ns.MarginUI.buttonFont(b.label, 10)
    b.label:SetPoint("CENTER")
    b.label:SetText(c[2])
    b:SetHeight(18)
    ns.MarginUI.fit(b, b.label, 20, 52)
    b.key = c[1]
    b:SetScript("OnClick", function() startPicks[c[1]] = not startPicks[c[1]] or nil HOME.paintStart() end)
    if i == 1 then b:SetPoint("LEFT", t.ask, "RIGHT", 10, 0) else b:SetPoint("LEFT", t.chips[i - 1], "RIGHT", 6, 0) end
    t.chips[i] = b
  end
  t.lines = {}
  local text = {
    "1. " .. GOLDC .. "Today's best|r just below: the best craft, flip, dungeon and route at your market now.",
    "2. " .. GOLDC .. "Moving today|r: what went up or down since yesterday (hotfixes show up here).",
    "3. " .. GOLDC .. "Hover any item|r for its usual price. Type an item above for its full price.",
  }
  for i = 1, 3 do
    local l = fontString(t, "GameFontHighlightSmall", 11)
    l:SetPoint("TOPLEFT", 12, -36 - i * 16)
    l:SetWidth(W - 2 * PAD - 24)
    l:SetText(text[i])
    t.lines[i] = l
  end
  t.got = button(t, "Got it", function()
    HOME.startGot()
    HOME.layout()
  end)
  t.got:SetPoint("BOTTOMLEFT", 12, 9)
  t.small = fontString(t, "GameFontHighlightSmall", 10, GREY)
  t.small:SetPoint("LEFT", t.got, "RIGHT", 10, 0)
  t.small:SetText("/margin opens this window any time. Settings has the rest.")
  return t
end
function HOME.paintStart()
  local t = tiles and tiles.start
  if not t then return end
  for _, b in ipairs(t.chips) do
    if not rawget(b, "painted") then b.painted = true b.fill = ns.MarginUI.pill(b, false) end
    local on = startPicks[b.key] and true or false
    ns.MarginUI.paint(rawget(b, "fill"), on and "on" or "normal")
    if on then b.label:SetTextColor(1, 1, 1) else b.label:SetTextColor(ns.MarginUI.rgb("grey")) end
  end
end
local function refreshStart(t)
  if not t:IsShown() then return end
  if not rawget(t, "seeded") then   -- start from what you picked before (the 1.8 picker, or Settings)
    t.seeded = true
    local d = gdb()
    for k, v in pairs(d and type(d.doing) == "table" and d.doing or {}) do startPicks[k] = v and true or nil end
  end
  HOME.paintStart()
end

-- ---------------------------------------------------------------- the weekly dungeon competition (12/20/2026)
-- One line under the search while one runs (MarginPrices.competition, from the site), gone with its x until the next.
local function compKey(c) return tostring(c.dungeon) .. "|" .. tostring(c.ends) end
function HOME.competition()
  local c = ns.MarginPrices and ns.MarginPrices.competition
  if type(c) ~= "table" or not (c.dungeon and c.prize and c.starts and c.ends) or not ns.MarginUI.on("dungeons") then return nil end
  local now, d = time(), gdb()
  if now < c.starts or now >= c.ends or (d and d.compSeen == compKey(c)) then return nil end
  return c
end
local function compEnds(c)
  return "ends " .. (c.ends - time() < 6.5 * 86400 and date("%A", c.ends) or ns.MarginUI.dateText(c.ends))
end
HOME.compEnds = compEnds
function HOME.closeCompetition()
  local c, d = HOME.competition(), gdb()
  if c and d then d.compSeen = compKey(c) end
end
function HOME.compRules()
  local c = HOME.competition()
  if not c then return end
  say("the fastest full party in " .. GOLDC .. c.dungeon .. "|r wins " .. GOLDC .. c.prize .. "|r, " .. compEnds(c) .. "." ..
    ((c.open or "") ~= "" and (" Open to " .. c.open .. ".") or ""))
  say("  1. A party of five, at least two on Margin Tools with \"Show me on the leaderboards\" on (Settings).")
  say("  2. Kill every boss. The clock runs from the first of you in to the last boss.")
  say("  3. Those two sync or upload the run, and the times agree. Full rules: " .. (ns.MARGIN_SITE or "margintools.app") .. ", Dungeons > Leaderboards.")
end
local function buildComp(parent)
  local t = CreateFrame("Frame", nil, parent)
  t:SetSize(W - 2 * PAD, COMP_H)
  t.head = fontString(t, "GameFontHighlightSmall", 12, { 1, 1, 1 })
  t.head:SetPoint("TOPLEFT", 10, -4)
  t.head:SetWidth(W - 2 * PAD - 150)
  t.sub = fontString(t, "GameFontHighlightSmall", 10, GREY)
  t.sub:SetPoint("TOPLEFT", 10, -21)
  t.sub:SetWidth(W - 2 * PAD - 150)
  t.x = ns.MarginUI.close(t, function()
    HOME.closeCompetition()
    HOME.layout()
  end)
  t.x:ClearAllPoints()
  t.x:SetPoint("RIGHT", -10, 0)
  t.how = button(t, "How to enter", HOME.compRules)
  t.how:SetPoint("RIGHT", t.x, "LEFT", -10, 0)
  return t
end
local function refreshComp(t)
  local c = HOME.competition()
  if not c then return end
  t.head:SetText("Fastest full party wins " .. GOLDC .. c.prize .. "|r")
  t.sub:SetText(c.dungeon .. " \194\183 " .. compEnds(c) .. ((c.open or "") ~= "" and (" \194\183 " .. c.open) or ""))
end

-- ---------------------------------------------------------------- Moving today (1.9)
-- What moved since yesterday at your market, biggest first: only items that trade often (a Solid or Fair price)
-- whose move is bigger than their own usual swing (MarginItems). Click one for its price.
function HOME.movesOn()
  if not ns.MarginUI.on("moves") then return false end
  local d = gdb()
  return not (d and d.homeMoves == false)
end
-- Next up: what brings you gold right now (Zach, 12/29/2026).
function HOME.nextOn()
  local d = gdb()
  return not (d and d.homeNext == false)
end
-- The row under it: cooldowns beside the shopping list (Zach, 12/23/2026).
function HOME.rowOn()
  local d = gdb()
  return not (d and d.homeRow == false)
end
local function buildMoves(parent)
  local t = CreateFrame("Frame", nil, parent)
  t:SetSize(W - 2 * PAD, MOVES_H)
  dividers(t, false)
  sectionTitle(t, "MOVING TODAY")
  t.title:SetText("MOVING TODAY")
  t.note = fontString(t, "GameFontHighlightSmall", 10, GREY)
  t.note:SetPoint("RIGHT", t.band, "RIGHT", -9, 0)
  t.note:SetJustifyH("RIGHT")
  t.note:SetText("since yesterday \194\183 items that trade often")
  t.rows = {}
  local colW = (W - 2 * PAD - 20) / 2
  for i = 1, MOVE_ROWS * 2 do
    local col, r = math.floor((i - 1) / MOVE_ROWS), (i - 1) % MOVE_ROWS
    local b = CreateFrame("Button", nil, t)
    b:SetSize(colW - 10, 16)
    b:SetPoint("TOPLEFT", 10 + col * (colW + 10), -24 - r * 16)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetSize(14, 14)
    b.icon:SetPoint("LEFT")
    b.name = fontString(b, "GameFontHighlightSmall", 11)
    b.name:SetPoint("LEFT", 20, 0)
    b.name:SetWidth(colW - 140)
    b.pct = fontString(b, "GameFontHighlightSmall", 11, { 1, 1, 1 })
    b.pct:SetPoint("RIGHT", 0, 0)
    b.pct:SetJustifyH("RIGHT")
    b.price = fontString(b, "GameFontHighlightSmall", 11)
    b.price:SetPoint("RIGHT", -44, 0)
    b.price:SetJustifyH("RIGHT")
    b:Hide()
    t.rows[i] = b
  end
  t.empty = fontString(t, "GameFontHighlightSmall", 11, GREY)
  t.empty:SetPoint("TOPLEFT", 10, -28)
  t.all = button(t, "All price moves", function() if ns.MarginItems then ns.MarginItems.showMoves() end end)
  row({ t.all }, t, 4)
  return t
end
local function refreshMoves(t)
  if not t:IsShown() then return end
  local IT = ns.MarginItems
  local by, order = {}, {}
  if IT then by, order = IT.moves() end
  for i, b in ipairs(t.rows) do
    local id = order[i]
    local m = id and by[id]
    if m then
      local icon = (C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(id)) or (GetItemIcon and GetItemIcon(id))
      b.icon:SetTexture(icon)
      setT(b.name, IT.colored(id))
      setT(b.price, G().coins(m[2], true))
      setT(b.pct, IT.pct(m[1], m[2]))
      b:SetScript("OnClick", function() IT.showItem(id) end)
      b:Show()
    else
      b:Hide()
    end
  end
  t.empty:SetText(#order == 0 and "Nothing moved more than it usually does since yesterday." or "")
  if #order == 0 then t.all:Hide() else t.all:Show() end
end

-- ---------------------------------------------------------------- today's best (from the daily price file)
local function bestFor()
  local d = gdb()
  local key = d and d.house
  if not key and ns.MarginPrices and ns.MarginPrices.houses and ns.MarginPrices.houses[1] then return nil, nil end
  return key and ns.MarginPrices and ns.MarginPrices.best and ns.MarginPrices.best[key] or nil, key
end

-- The cards' pictures (12/21/2026): the dungeon's loading screen, the zone's map, or the item's icon as tall as the
-- card, each fading into the card toward the left, where the words are. Set only when the pick changed. A picture the
-- game doesn't have leaves the plain card. PICTURE: a little dimmed, so the words read over snow and light paintings too.
local PICTURE, FADE = 0.7, 0.2
local function cardArt(c, icon, file, block)
  local key = icon and ("icon" .. tostring(icon)) or block and block.files[1] or file or ""
  if c.artKey == key then return end
  c.artKey = key
  for _, x in ipairs(c.tiles) do x:Hide() end
  c.art:SetShown(not icon and not block and file ~= nil)
  c.icon:SetShown(icon ~= nil)
  c.shade:SetShown(key ~= "")
  if icon then
    c.icon:SetTexture(icon)
  elseif block then
    local w, h = c.artW / block.cols, c.artH / block.rows
    for i, f in ipairs(block.files) do
      local x = c.tiles[i]
      if not x then
        x = c:CreateTexture(nil, "BORDER")
        x:SetVertexColor(PICTURE, PICTURE, PICTURE)
        c.tiles[i] = x
      end
      x:ClearAllPoints()
      x:SetPoint("TOPLEFT", c.card, "TOPLEFT", ((i - 1) % block.cols) * w, -math.floor((i - 1) / block.cols) * h)
      x:SetSize(w, h)
      x:SetTexture(f)
      x:Show()
    end
  elseif file then
    c.art:SetTexture(file)
    ns.MarginItems.artCrop(c.art, file, c.artW / c.artH, 0.8, 0.485)   -- the painting's middle, without its frame
  end
  -- the fade covers the picture and one pixel more on the left, so no edge shows there
  c.shade:SetWidth(icon and c.artH + 1 or c.artW)
end
local function buildCard(c, w, h)
  c.artW, c.artH, c.tiles = w, h, {}
  c.card = c:CreateTexture(nil, "BACKGROUND")
  c.card:SetPoint("TOPLEFT", -5, 5)
  c.card:SetSize(w, h)
  c.art = c:CreateTexture(nil, "BORDER")
  c.art:SetAllPoints(c.card)
  c.art:SetVertexColor(PICTURE, PICTURE, PICTURE)
  c.art:Hide()
  c.icon = c:CreateTexture(nil, "BORDER")
  c.icon:SetSize(h, h)
  c.icon:SetPoint("TOPRIGHT", c.card, "TOPRIGHT", 0, 0)
  c.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
  c.icon:SetVertexColor(PICTURE, PICTURE, PICTURE)
  c.icon:Hide()
  c.shade = c:CreateTexture(nil, "ARTWORK")
  c.shade:SetPoint("TOPRIGHT", c.card, "TOPRIGHT", 0, 0)
  c.shade:SetHeight(h)
  c.shade:SetWidth(w)
  c.shade:Hide()
  ns.MarginUI.onTheme(function()
    local r, g, b = ns.MarginUI.rgb("soft")   -- the panels' own colour, solid, so the fade starts from exactly it
    c.card:SetColorTexture(r, g, b, 1)
    if c.shade.SetGradient and CreateColor then
      c.shade:SetColorTexture(1, 1, 1, 1)
      c.shade:SetGradient("HORIZONTAL", CreateColor(r, g, b, 1), CreateColor(r, g, b, FADE))
    else
      c.shade:SetColorTexture(r, g, b, 0.7)
    end
  end)
end
HOME.buildCard, HOME.cardArt = buildCard, cardArt   -- 2.0

local function buildBest(parent)
  local t = CreateFrame("Frame", nil, parent, BackdropTemplateMixin and "BackdropTemplate" or nil)
  t:SetPoint("TOPLEFT", PAD, -BEST_Y)
  t:SetSize(W - 2 * PAD, BEST_H)
  -- 1.9 (Option C): an open section like the rest, a hairline above it
  dividers(t, false)
  sectionTitle(t)
  t.note = fontString(t, "GameFontHighlightSmall", 10, GREY)
  t.note:SetPoint("RIGHT", t.band, "RIGHT", -9, 0)
  t.note:SetPoint("LEFT", t.title, "RIGHT", 8, 0)   -- never over the heading: a long note is cut short with "..."
  t.note:SetJustifyH("RIGHT")
  t.note:SetWordWrap(false)
  t.cols = {}
  local colW = (W - 2 * PAD - 8) / 4   -- the four cards run the width of the section
  for i, label in ipairs({ "CRAFT", "FLIP", "DUNGEON", "ROUTE" }) do
    local c = CreateFrame("Frame", nil, t)
    c:SetSize(colW - 6, 60)
    c:SetPoint("TOPLEFT", 10 + (i - 1) * colW, -28)
    buildCard(c, colW - 4, 62)
    c.label = fontString(c, "GameFontHighlightSmall", 9, GREY)
    c.label:SetPoint("TOPLEFT")
    c.label:SetText(label)
    c.name = fontString(c, "GameFontHighlightSmall", 11)
    c.name:SetPoint("TOPLEFT", 0, -12)
    c.name:SetWidth(colW - 8)
    c.value = fontString(c, "GameFontNormalSmall", 11, GREEN)
    c.value:SetPoint("TOPLEFT", 0, -26)
    c.sub = fontString(c, "GameFontHighlightSmall", 9, GREY)
    c.sub:SetPoint("TOPLEFT", 0, -40)
    c.sub:SetWidth(colW - 8)
    t.cols[i] = c
  end
  -- 1.9: a small button like every other (it was a bare gold link)
  -- 1.9: the DUNGEON column opens the best dungeons list
  t.dungeonHit = CreateFrame("Button", nil, t.cols[3])
  t.dungeonHit:SetAllPoints(t.cols[3].card)
  t.dungeonHit:SetScript("OnClick", function() if ns.MarginItems then ns.MarginItems.showDungeons() end end)
  t.dungeonHit:SetScript("OnEnter", function(self)
    t.cols[3].name:SetTextColor(ns.MarginUI.rgb("goldHi"))
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    GameTooltip:SetText("See the best dungeons", 1, 1, 1)
    GameTooltip:Show()
  end)
  t.dungeonHit:SetScript("OnLeave", function() t.cols[3].name:SetTextColor(1, 1, 1) GameTooltip:Hide() end)
  t.start = button(t.cols[4], "Start", function() end)
  -- under the money, inside the card's corner (beside ROUTE it was squeezed under "prices updated", 1.9.8)
  t.start:SetPoint("BOTTOMRIGHT", t.cols[4].card, "BOTTOMRIGHT", -2, 2)
  t.cols[4].sub:SetWidth(colW - 13 - (t.start:GetWidth() or 60))
  t.start:Hide()
  -- House picker: shown in place of the columns until a house is chosen, or after "Change house".
  t.picks = {}
  t.hint = fontString(t, "GameFontHighlightSmall", 10, GREY)
  t.hint:SetPoint("BOTTOMLEFT", 10, 9)
  t.hint:SetWidth(W - 2 * PAD - 20)
  t.hint:SetJustifyH("LEFT")
  t.keep = button(t, "Keep current", function() picking = false HOME.refresh() end)
  t.keep:SetPoint("TOPRIGHT", -10, -8)
  return t
end

local function showColumns(t, on)
  for _, c in ipairs(t.cols) do if on then c:Show() else c:Hide() end end
  for _, b in ipairs(t.picks) do b:Hide() end
  t.hint:SetText("")
  t.keep:Hide()
  if on then t.note:Show() else t.note:Hide() end
end

local function refreshPicker(t)
  showColumns(t, false)
  local d = gdb()
  local choices = G() and G().houseChoices and G().houseChoices() or {}
  local mine = ns.MarginHouse and ns.MarginHouse.houseForMe and ns.MarginHouse.houseForMe()
  local faction = UnitFactionGroup and UnitFactionGroup("player")
  t.title:SetText("PICK YOUR AUCTION HOUSE" .. (faction and (GREYC .. " · " .. string.upper(faction) .. "|r") or ""))
  if #choices == 0 then
    t.hint:SetText("This copy has no auction prices yet. Update Margin Tools to get them.")
    return
  end
  for i, h in ipairs(choices) do
    local b = t.picks[i]
    if not b then
      b = button(t, "", function(self) picking = false G().setHouse(self.key) HOME.refresh() end)
      b:SetHeight(30)
      t.picks[i] = b
    end
    b.key = h.key
    local label = (tostring(h.name):match("\194\183 (.+)$") or ("House " .. h.id)) .. (h.note and (GREYC .. "  " .. h.note .. "|r") or "")
    if mine == h.key then label = label .. GREENC .. "  yours|r" end
    if d and d.house == h.key then label = GREENC .. "> |r" .. label end
    b:SetLabel(label)
    ns.MarginUI.menuFont(b.label, 11)   -- a house name is a longer label: Inter, like menus
    ns.MarginUI.fit(b, b.label, 28, 110)
    b:ClearAllPoints()   -- each hangs off the one before, so they stay apart when they're measured again
    if i == 1 then b:SetPoint("TOPLEFT", 10, -32) else ns.MarginUI.after(b, t.picks[i - 1]) end
    b:Show()
  end
  if d and d.house then t.keep:Show() end
  t.hint:SetText(mine and "Margin recognised yours: pick the green one." or
    (choices[1].note and "Not sure? Pick the first one: it's the busiest. You can change it any time."
      or "Not sure? Pick any for now. You can change it any time."))
end

local function refreshBest(t)
  local d0 = gdb()
  if picking or not (d0 and d0.house) then refreshPicker(t) return end
  showColumns(t, true)
  local best, key = bestFor()
  local label = G() and G().houseLabel and G().houseLabel() or ""
  t.title:SetText("TODAY'S BEST" .. (key and (GREYC .. " · |r" .. string.upper(label:gsub(" %(.-%)$", ""))) or ""))
  local coins = function(c) return G().coins(c, true) end
  local cols = t.cols
  local IT = ns.MarginItems
  local function fill(c, name, value, sub, icon, file, block)
    cardArt(c, icon, file, block)
    c.name:SetText(name or GREYC .. "-|r")
    c.value:SetText(value or "")
    c.sub:SetText(sub or "")
  end
  if not best then
    t.note:SetText("")
    fill(cols[1], "Not in this price file", nil, "Update Margin Tools for today's")
    for i = 2, 4 do fill(cols[i]) end
    t.start:Hide()
    return
  end
  local date = G().priceAgeDays and G().priceAgeDays()
  -- old prices say so here too (the title bar's date makes way for the Disenchant button)
  t.note:SetText((date and date >= 3) and ("|cffe0a060" .. priceWhen():gsub("^Prices", "prices") .. ": update Margin Tools|r")
    or (priceWhen():gsub("^Prices", "prices")))
  local c = best.craft
  if c then fill(cols[1], (QUALITY[c[5]] or WHITEC) .. c[1] .. "|r", "+" .. coins(c[2]) .. " each", c[3] .. (c[4] > 0 and (" " .. c[4]) or ""), IT and IT.iconFor(c[6], c[1]))
  else fill(cols[1]) end
  local f = best.flip
  if f then fill(cols[2], (QUALITY[f[4]] or WHITEC) .. f[1] .. "|r", "+" .. coins(f[2]), f[3] .. "% below normal", IT and IT.iconFor(f[5], f[1]))   -- (1.9: "· worth checking" was always cut off)
  else fill(cols[2], nil, nil, "no good flip right now") end
  local dn = best.dungeon
  if dn then fill(cols[3], WHITEC .. dn[1] .. "|r", "~" .. coins(dn[2]) .. "/hr", dn[3] .. " players" .. (dn[4] ~= "" and (" · level " .. dn[4]) or ""), nil, IT and IT.art(dn[1]))
  else fill(cols[3]) end
  local r = best.route
  if r then
    local route
    for _, x in ipairs(ns.MarginRoutes or {}) do if x.id == r[1] then route = x break end end
    fill(cols[4], WHITEC .. r[2] .. (r[3] == "Mining" and " ore" or " herbs") .. "|r", "~" .. coins(r[4]) .. "/hr",
      (r[5] > 0 and ("skill " .. r[5] .. "+") or r[3]), nil, nil, IT and route and IT.zoneBlock(route.map))
    if route and ns.MarginRoute then
      t.start:SetScript("OnClick", function() ns.MarginRoute.start(route) HOME.refresh() end)
      t.start:Show()
    else
      t.start:Hide()
    end
  else
    fill(cols[4])
    t.start:Hide()
  end
end

-- One chat line at login (Settings: "Login message"), only when there's something to do: gold waiting in the mail, a
-- cooldown that came back, old prices, or auctions that were undercut. At most two of them, each once a day per
-- character (a /reload logs in too), and nothing at all on the other days (Zach, 12/21/2026).
local loginPending = false
local function loginOn() local d = gdb() return d and d.loginLine ~= false and d.quiet ~= true or false end
-- MarginCooldowns.lua asks: a cooldown found ready while this is true goes in the login line instead of its own.
function HOME.loginPending() return loginPending and loginOn() end
local function whoAmI() return (UnitName and UnitName("player") or "?") .. "-" .. (GetRealmName and GetRealmName() or "") end
-- { what, which one, text }, the most useful first.
function HOME.loginParts()
  local out, now = {}, time()
  local ah = not ns.MarginUI.on or ns.MarginUI.on("ah")
  if ah and ns.MarginMail and ns.MarginMail.onWay and ns.MarginMail.on() then
    local n, gold, unknown, newest = 0, 0, 0, 0
    local _, _, _, _, list = ns.MarginMail.onWay()
    for _, o in ipairs(list or {}) do
      local due = o.due or 0
      if due <= now and now - due < 30 * 86400 then   -- (the game keeps mail 30 days)
        n, newest = n + 1, math.max(newest, due)
        if o.gold then gold = gold + o.gold else unknown = unknown + 1 end
      end
    end
    if n > 0 then
      out[#out + 1] = { "mail", n .. "|" .. newest, (n == 1 and "1 auction sold: " or n .. " auctions sold: ") ..
        (gold > 0 and ((unknown > 0 and "at least " or "") .. G().coins(gold, true) .. " is") or "the gold is") .. " waiting in your mail." }
    end
  end
  local cds = ns.MarginCooldowns and ns.MarginCooldowns.held or {}
  if #cds > 0 then
    out[#out + 1] = { "cd", nil, #cds == 1 and (cds[1].name .. " is ready" .. (cds[1].me and "" or " on " .. cds[1].char) .. ".")
      or ("Cooldowns ready: " .. (function()
        local t = {}
        for k = 1, math.min(#cds, 4) do t[k] = cds[k].name .. (cds[k].me and "" or " on " .. cds[k].char) end
        return table.concat(t, ", ") .. (#cds > 4 and " and " .. (#cds - 4) .. " more" or "")
      end)() .. ".") }
  end
  local watched, which = 0, nil
  if ns.MarginWatch and ns.MarginWatch.hits then watched, which = ns.MarginWatch.hits() end
  if watched > 0 then
    out[#out + 1] = { "watch", which, watched == 1 and "1 item you watch is under your price." or watched .. " items you watch are under your price." }
  end
  local age = G() and G().priceAgeDays and G().priceAgeDays()
  if age and age >= 3 then
    out[#out + 1] = { "old", "", string.format("Your prices are %d days old. Update Margin Tools for today's.", age) }
  end
  local snap = ah and ns.MarginUndercut and ns.MarginUndercut.on() and ns.MarginUndercut.snapshot() or nil
  if snap and (snap.under or 0) > 0 and now - (snap.at or 0) < 48 * 3600 then   -- (no auction lasts longer than 48 hours)
    out[#out + 1] = { "under", tostring(snap.at), snap.under == 1 and "1 item you have up for sale was undercut when you last checked."
      or snap.under .. " items you have up for sale were undercut when you last checked." }
  end
  return out
end
function HOME.loginLine()
  local d = gdb()
  local on = HOME.loginPending()
  loginPending = false
  if not (d and on) then return end
  d.loginSaid = type(d.loginSaid) == "table" and d.loginSaid or {}
  local me, today = whoAmI(), date("%Y%m%d")
  local said = type(d.loginSaid[me]) == "table" and d.loginSaid[me] or {}
  d.loginSaid[me] = said
  local bits = {}
  for _, p in ipairs(HOME.loginParts()) do
    local key = p[2] and (today .. "|" .. p[2])   -- nil: MarginCooldowns.lua already says each one only once
    if #bits < 2 and (not key or said[p[1]] ~= key) then
      if key then said[p[1]] = key end
      bits[#bits + 1] = p[3]
    end
  end
  if ns.MarginCooldowns then ns.MarginCooldowns.held = nil end
  if #bits > 0 then say(table.concat(bits, " ")) end
end

local loginEv = CreateFrame("Frame")
loginEv:RegisterEvent("PLAYER_LOGIN")
loginEv:SetScript("OnEvent", function(_, event)
  if event ~= "PLAYER_LOGIN" or not (C_Timer and C_Timer.After) then return end
  loginPending = true
  C_Timer.After(10, function() pcall(HOME.loginLine) end)   -- after the login spam, and the cooldown check at 6 seconds
  -- Build Margin's windows quietly a little after login, so the first open (or tab) is instant: one window every
  -- half second, so no single frame carries them all, and never during a fight.
  local steps = {
    function() if HOME.prebuild then HOME.prebuild() end end,
    function() if ns.MarginSettings and ns.MarginSettings.prebuild then ns.MarginSettings.prebuild() end end,
    function() if ns.MarginLedger and ns.MarginLedger.prebuild then ns.MarginLedger.prebuild() end end,
    function() if ns.MarginGold and ns.MarginGold.prebuildRuns then ns.MarginGold.prebuildRuns() end end,
    function() if ns.MarginSellQueue and ns.MarginSellQueue.prebuild then ns.MarginSellQueue.prebuild() end end,
    function() if ns.MarginBuyQueue and ns.MarginBuyQueue.prebuild then ns.MarginBuyQueue.prebuild() end end,
    function() if ns.MarginUndercut and ns.MarginUndercut.prebuild then ns.MarginUndercut.prebuild() end end,
  }
  local i = 0
  local function prebuild()
    if InCombatLockdown and InCombatLockdown() then C_Timer.After(5, prebuild) return end
    i = i + 1
    if steps[i] then pcall(steps[i]) C_Timer.After(0.5, prebuild) end
  end
  C_Timer.After(0.5, function() if ns.MarginAuction and ns.MarginAuction.warm then ns.MarginAuction.warm() end end)   -- the first tooltip read 11,000 prices at once
  C_Timer.After(3, prebuild)   -- the home screen and Settings first, so a click right after a reload opens at once
end)

-- ---------------------------------------------------------------- refresh
local function refreshGold(t)
  local s = G() and G().summary and G().summary()
  if not s then
    setT(t.big, "")
    setT(t.note, "")
    local ledger = ns.MarginLedger and ns.MarginLedger.homeLine and ns.MarginLedger.homeLine()
    setLines(t, { "", "", ledger and "No farming yet: gather, skin or fish." or "No farming yet. Gather, skin or fish and",
      ledger or "the gold per hour starts by itself." })
    t.ledgerHit:SetShown(ledger ~= nil)
    t.ledger:SetShown(ledger ~= nil)
    return
  end
  setT(t.note, string.format("%s · %s%s", s.zone or "?", G().clock(s.secs), s.live and "" or " · last"))
  setT(t.big, G().coins(s.rate, true) .. GREYC .. "  per hour|r")
  local ledger = ns.MarginLedger and ns.MarginLedger.homeLine and ns.MarginLedger.homeLine()
  setLines(t, { "", "", string.format("Earned %s%s", G().coins(s.total, true), s.nodes > 0 and (" · " .. s.nodes .. " nodes") or ""), ledger })
  t.ledgerHit:SetShown(ledger ~= nil)
  t.ledger:SetShown(ledger ~= nil)
end

local function startButton(b, item)
  if not item then b:Hide() return end
  b:SetLabel(item.route.prof == "Mining" and "Ore route" or item.route.prof == "Skinning" and "Skins" or "Herb route")
  b:SetScript("OnClick", function() if ns.MarginRoute then ns.MarginRoute.start(item.route) end HOME.refresh() end)
  b:Show()
end

local function refreshRoutes(t)
  local list = ns.MarginRoute and ns.MarginRoute.routesHere and ns.MarginRoute.routesHere() or {}
  local running = ns.MarginRoute and ns.MarginRoute.running and ns.MarginRoute.running()
  t.note:SetText(list[1] and list[1].route.zone or (GetZoneText and GetZoneText() or ""))
  if #list == 0 then
    setLines(t, { "No route for this zone yet.", GREYC .. "Routes cover " .. routeZones() .. " zones, and new zones fill in|r", GREYC .. "from players' uploads.|r" })
    t.a:Hide() t.b:Hide()
    row({ t.all }, t)
    return
  end
  local lines = {}
  for i = 1, math.min(#list, 2) do
    local x = list[i]
    lines[i] = string.format("%s · %d areas · %d min loop%s", x.route.prof == "Mining" and "Ore" or x.route.what or "Herbs", x.points,
      math.floor((x.route.mins or 0) + 0.5), x.est and x.est > 0 and (" · " .. WHITEC .. "~" .. G().coins(x.est, true) .. "/hr|r") or "")
  end
  if running then lines[3] = GREENC .. "Running: " .. running.zone .. " " .. ns.MarginRoute.wordOf(running) .. "|r" end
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
    lines[#lines + 1] = GREENC .. "Now: " .. G().runName(current) .. " · " .. G().clock(secs) .. "|r"
  end
  for i = #runs, math.max(1, #runs - 2), -1 do
    local r = runs[i]
    if #lines >= 3 then break end
    -- 1.9: whole gold (the coin icons are wider than letters), so a line fits its section
    lines[#lines + 1] = string.format("%s · %s · %s%s %s· %s/hr|r", G().runName(r), G().clock(r.secs or 0), WHITEC,
      G().coinsRound(r.value or 0), GREYC, G().coinsRound((r.value or 0) * 3600 / math.max(r.secs or 60, 60)))
  end
  if #lines == 0 then   -- 1.9: says how it fills, and where to go meanwhile
    lines = { "No runs yet.", GREYC .. "Walk into any dungeon: Margin times the run|r", GREYC .. "and counts every coin and drop.|r" }
    t.all:Hide()
    if t.best.SetLabel then t.best:SetLabel("See the best dungeons") end
    row({ t.best }, t)
  else
    t.all:Show()
    if t.best.SetLabel then t.best:SetLabel("Best dungeons") end
    row({ t.all, t.best }, t)
  end
  setLines(t, lines)
end

local function refreshShop(t)
  local MS = ns.MarginShop
  local l = MS and MS.list()
  if not l then
    t.note:SetText("")
    local undo = MS and MS.undoText and MS.undoText()
    if undo then   -- 10 s after Clear: Undo where Clear was (12/16)
      setLines(t, { undo, GREYC .. "Undo puts it back as it was.|r" })
      if t.clear.SetLabel then t.clear:SetLabel("Undo") end
      t.clear:Show()
      row({ t.paste, t.clear }, t)
      return
    end
    setLines(t, { "Nothing on your list.", GREYC .. "In a profession window, press Add to shopping|r",
      GREYC .. "list, or paste one from margintools.app.|r" })
    t.clear:Hide()
    row({ t.paste }, t)
    return
  end
  if t.clear.SetLabel then t.clear:SetLabel("Clear") end
  local title = MS.title()
  t.note:SetText(title and (#l.make == 1 and title or (#l.make .. " crafts")) or "")
  local todo, cost = {}, 0
  for _, e in ipairs(l.buy) do
    local short = e[2] - MS.owned(e[1])
    if short > 0 then
      todo[#todo + 1] = e
      local each = ns.MarginAuction and ns.MarginAuction.normal and ns.MarginAuction.normal(e[1])
      if each then cost = cost + each * short end
    end
  end
  local lines = {}
  if #todo == 0 then
    lines[1] = GREENC .. "Everything's bought.|r"
    lines[2] = GREYC .. "It clears when you next close the auction house.|r"
  else
    lines[1] = #todo .. " of " .. #l.buy .. (#l.buy == 1 and " material" or " materials") .. " still to buy"
    for i = 1, math.min(#todo, 2) do
      local e = todo[i]
      lines[#lines + 1] = GREYC .. MS.name(e[1]) .. "  " .. math.min(MS.owned(e[1]), e[2]) .. " / " .. e[2] .. "|r"
    end
    if cost > 0 and #lines < 4 then lines[#lines + 1] = GREYC .. "About|r " .. G().coins(cost, true) .. GREYC .. " left to spend|r" end
  end
  setLines(t, lines)
  t.clear:Show()
  row({ t.paste, t.clear }, t)
end

-- The title bar's buttons, one 6 px gap apart (8 Dec: they sat 3, 6 and 8 px apart, and a long house name ran
-- into Disenchant). The house button gets the room left between the title and the buttons on the right: if its
-- label doesn't fit, " · Change" goes first (the tooltip says it), then the house name is shortened with "...".
local GAP = 6
function HOME.layoutHeader(f)
  f = f or frame
  local parts = f and rawget(f, "chipParts")
  if not parts then return end
  local right = 8 + 16 + 2 + (f.cog:GetWidth() or 0)   -- the x and Settings
  if f.de:IsShown() then right = right + GAP + (f.de:GetWidth() or 0)
  elseif f.date:IsShown() then right = right + 10 + (f.date:GetStringWidth() or 0) end
  local left = 40 + (f.title:GetStringWidth() or 0) + 9
  local room = (f:GetWidth() or W) - left - right - GAP
  local function try(label) f.chip:SetLabel(label) return (f.chip:GetWidth() or 0) <= room end
  if parts.plain then if try(parts.name) then return end
  elseif try(parts.icon .. parts.name .. "  \194\183 Change") or try(parts.icon .. parts.name) then return end
  -- still too wide: the name, shortened
  local name = parts.name
  while #name > 4 do
    name = name:sub(1, #name - 1):gsub("[\128-\191]+$", ""):gsub("[\192-\255]$", "")   -- (never half a letter)
    if try(parts.icon .. name .. "...") then return end
  end
end
if ns.MarginUI and ns.MarginUI.afterRefit then ns.MarginUI.afterRefit(function() if frame then HOME.layoutHeader(frame) end end) end

-- Title bar: your auction house (click to change) and how old the prices are.
local function refreshHeader(f)
  local d = gdb()
  if d and d.house then
    local label = G() and G().houseShort and G().houseShort() or "?"
    local known = (ns.MarginHouse and ns.MarginHouse.remembered and ns.MarginHouse.remembered() == d.house)
      or (ns.MarginHouse and ns.MarginHouse.detected == d.house)
    -- dark text on the solid gold pill (8 Dec): no colour codes, they'd vanish on gold
    -- 1.9: a small green dot (your house is known) instead of the ready-check tick
    f.chipParts = { icon = known and "|TInterface\\AddOns\\MarginScanner\\Media\\Dot:8:8:0:0:64:64:0:64:0:64:107:217:120|t " or "", name = label }
  else
    f.chipParts = { icon = "", name = "Pick your auction house", plain = true }
  end
  HOME.layoutHeader(f)
  local age = G() and G().priceAgeDays and G().priceAgeDays()
  setT(f.date, (age and age >= 3) and ("|cffe0a060" .. priceWhen() .. ": update Margin Tools|r") or (GREYC .. priceWhen() .. "|r"))
end

local function refreshHelp(t)
  local d, g = sdb(), gdb()
  local scanned = d and d.scanned and ("Scanned " .. ns.MarginUI.dateText(d.scanned)) or "Not scanned yet"
  local nodes, runs = g and #g.nodes or 0, g and #g.runs or 0
  setT(t.text, string.format("%s \194\183 %d %s \194\183 %d %s", scanned, nodes, nodes == 1 and "node" or "nodes",
    runs, runs == 1 and "run" or "runs"))
end

local function refreshCooldowns(t)
  local CDm = ns.MarginCooldowns
  local list = CDm and CDm.list and CDm.list() or {}
  local chars = {}
  for _, c in ipairs(list) do chars[c.char] = true end
  local n = 0
  for _ in pairs(chars) do n = n + 1 end
  t.note:SetText(n > 0 and (n .. (n == 1 and " character" or " characters")) or "")
  if #list == 0 then
    setLines(t, { "No cooldowns seen yet.", GREYC .. "Mooncloth, transmutes, the Salt Shaker and the like|r",
      GREYC .. "show here once each crafter logs in.|r" })
    for i = 1, CD_ROWS do t.right[i]:SetText("") end
    return
  end
  local now = time()
  for i = 1, CD_ROWS do
    local c = list[i]
    if i == CD_ROWS and #list > CD_ROWS then
      setT(t.lines[i], GREYC .. "+" .. (#list - CD_ROWS + 1) .. " more|r")
      setT(t.right[i], "")
    elseif c then
      setT(t.lines[i], c.name .. GREYC .. " \194\183 " .. c.char .. "|r")
      setT(t.right[i], c.ready and (GREENC .. "Ready|r") or (GREYC .. "in " .. CDm.left(c.readyAt - now) .. "|r"))
    else
      setT(t.lines[i], "")
      setT(t.right[i], "")
    end
  end
end

-- The fuller wording for the Your auctions card: "just now", "1 min ago", "18 mins ago", "2 hrs ago", "3 days ago"
local function agoFull(at)
  local m = math.floor((time() - (at or 0)) / 60)
  local function n(v, one, many) return v .. " " .. (v == 1 and one or many) .. " ago" end
  if m < 1 then return "just now" elseif m < 60 then return n(m, "min", "mins")
  elseif m < 1440 then return n(math.floor(m / 60), "hr", "hrs") else return n(math.floor(m / 1440), "day", "days") end
end
local function ago(at)
  local m = math.floor((time() - (at or 0)) / 60)
  if m < 2 then return "just now" elseif m < 60 then return m .. " min ago"
  elseif m < 1440 then return math.floor(m / 60) .. " h ago" else return math.floor(m / 1440) .. " d ago" end
end
-- "+38g 40s on the way · next due in ~35 min" (MarginMail.onWay), or nil when nothing's on the way.
local function onWayLine(money)
  local gold, n, unknown, nextIn = 0, 0, 0, nil
  if ns.MarginMail and ns.MarginMail.onWay then gold, n, unknown, nextIn = ns.MarginMail.onWay() end
  if (n or 0) == 0 then return nil end
  local amount = gold > 0 and (GREENC .. "+" .. money(gold) .. "|r") or (n .. (n == 1 and " sale" or " sales"))
  if gold > 0 and unknown > 0 then amount = amount .. GREYC .. " +" .. unknown .. " more|r" end
  local when
  if nextIn and nextIn > 60 then when = "next due in ~" .. math.ceil(nextIn / 60) .. " min"
  else when = "should be in your mail now" end
  return amount .. " on the way " .. GREYC .. "\194\183 " .. when .. "|r"
end
-- Hover: what's in your mailbox now (sales, purchases, returns), then each sale on the way: the item (its icon and
-- quality colour; a name that's still loading fills in a moment later), its amount and when it's due.
local function onWayTooltip(owner, money, tries)
  local _, n, _, _, list = 0, 0, 0, nil, {}
  if ns.MarginMail and ns.MarginMail.onWay then _, n, _, _, list = ns.MarginMail.onWay() end
  local waitN, w = 0, nil
  if ns.MarginMail and ns.MarginMail.waiting then waitN, w = ns.MarginMail.waiting() end
  if (n or 0) == 0 and (waitN or 0) == 0 then return end
  GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
  if (waitN or 0) > 0 and w then
    GameTooltip:AddLine("In your mailbox now", GOLD[1], GOLD[2], GOLD[3])
    local function add(k, one, many) local c = w[k] or 0 if c > 0 then GameTooltip:AddLine(c .. " " .. (c == 1 and one or many), 1, 1, 1) end end
    add("sold", "sale", "sales")
    add("won", "purchase", "purchases")
    add("back", "returned auction", "returned auctions")
    if (n or 0) > 0 then GameTooltip:AddLine(" ") end
  end
  if (n or 0) > 0 then GameTooltip:AddLine("Gold on the way", GOLD[1], GOLD[2], GOLD[3]) end
  local loading = false
  for _, o in ipairs(list) do
    local id, name, q, icon
    if ns.MarginMail.itemOf then id, name, q, icon = ns.MarginMail.itemOf(o) else name = o.name end
    if id and not name then loading = true end
    local hex = q and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q] and ITEM_QUALITY_COLORS[q].hex
    local label = name or (GREYC .. "Loading...|r")
    if hex and name then label = hex .. name .. "|r" end
    local left = (icon and ("|T" .. icon .. ":14:14:0:0|t ") or "") .. label .. ((o.qty and o.qty > 1) and (" \195\151" .. o.qty) or "")
    local secs = (o.due or 0) - time()
    local when = secs > 60 and ("~" .. math.ceil(secs / 60) .. " min") or "in your mail"
    local right = o.gold and (GREENC .. "+" .. money(o.gold) .. "|r " .. GREYC .. when .. "|r") or (GREYC .. "amount unknown \194\183 " .. when .. "|r")
    GameTooltip:AddDoubleLine(left, right, 1, 1, 1, 1, 1, 1)
  end
  if (n or 0) > 0 then
    GameTooltip:AddLine("After the 5% auction house cut. Sale gold reaches your mailbox about an hour after it sells.", 0.6, 0.6, 0.6, true)
  end
  GameTooltip:Show()
  -- a name still loading: show it again once it's in (while you're still pointing at the tile)
  if loading and (tries or 0) < 5 and C_Timer and C_Timer.After then
    C_Timer.After(0.4, function()
      if GameTooltip:IsOwned(owner) then pcall(onWayTooltip, owner, money, (tries or 0) + 1) end
    end)
  end
end
HOME.onWayTooltip, HOME.agoFull = onWayTooltip, agoFull   -- 2.0
local function refreshAuctions(t)
  local s = ns.MarginUndercut and ns.MarginUndercut.snapshot and ns.MarginUndercut.snapshot()
  local coins = G() and G().coins
  local function money(c) return coins and coins(c, true) or tostring(c) end
  if not rawget(t, "hoverSet") and t.SetScript then
    t.hoverSet = true
    t:EnableMouse(true)
    t:SetScript("OnEnter", function(self) pcall(onWayTooltip, self, money) end)
    t:SetScript("OnLeave", function() GameTooltip:Hide() end)
  end
  -- most useful first; the tile has four lines
  local lines = {}
  local waitN, waitW
  if ns.MarginMail and ns.MarginMail.waiting then waitN, waitW = ns.MarginMail.waiting() end
  if waitN and waitN > 0 and ns.MarginMinimap and ns.MarginMinimap.mailText then lines[#lines + 1] = ns.MarginMinimap.mailText(waitN, waitW) end
  local way = onWayLine(money)
  if way then lines[#lines + 1] = way end
  if not (s and (s.at or s.mailAt)) then
    if #lines == 0 then lines[#lines + 1] = "Nothing seen yet on this character." end
    lines[#lines + 1] = GREYC .. "Open the Auctions tab to check for undercuts.|r"
    if #lines < 4 then lines[#lines + 1] = GREYC .. "Visit a mailbox to add up your sales.|r" end
    setLines(t, lines)
    t.note:SetText("")
    return
  end
  if (s.mail or 0) > 0 then lines[#lines + 1] = GREENC .. "+" .. money(s.mail) .. "|r waiting in the mail"
  elseif not way then
    lines[#lines + 1] = (s.sold or 0) > 0 and (s.sold .. (s.sold == 1 and " sale" or " sales") .. " on the way to your mail")
      or (GREYC .. "No sales waiting in the mail.|r")
  end
  if s.at then
    if (s.listed or 0) == 0 then
      lines[#lines + 1] = "No auctions listed."
    else
      local under = (s.under or 0) > 0 and (" \194\183 |cffe57b6b" .. s.under .. " undercut|r")
        or ((s.checked or 0) >= (s.items or 0) and (" \194\183 " .. GREENC .. "none undercut|r") or "")
      lines[#lines + 1] = s.listed .. " listed" .. under
    end
  end
  -- when each was last seen, one per line so neither is cut off (9 Dec: "Seen at the auction house 18 min ago,
  -- mailbox..." ran off the card): "Auction House: 18 mins ago", then "Mailbox: 5 mins ago". The card holds 4 lines;
  -- with room for only one more, the auction house one shows (it's what "listed" and "undercut" come from).
  local seen = {}
  if s.at then seen[#seen + 1] = "Auction House: " .. agoFull(s.at) end
  if s.mailAt then seen[#seen + 1] = "Mailbox: " .. agoFull(s.mailAt) end
  for _, l in ipairs(seen) do
    if #lines >= 4 then break end
    lines[#lines + 1] = GREYC .. l .. "|r"
  end
  setLines(t, lines)
  t.note:SetText("")
end

-- Once a second only the gold numbers change; the other tiles redraw when their data does (shown, a click, zone,
-- bags, money, a run saved) and every 10 seconds as a safety net.
function HOME.tick()
  if not (frame and frame:IsShown()) then return end
  local ok, err = pcall(function()
    if ns.MarginUI then ns.MarginUI.timed("home screen (gold, each second)", refreshGold, tiles.gold) else refreshGold(tiles.gold) end
  end)
  local d = gdb()
  if not ok and d and d.debug then say("home screen: " .. tostring(err)) end
end
local function fullRefresh()
  if not (frame and frame:IsShown()) then return end
  local d = gdb()
  pcall(refreshHeader, frame)
  local ok, err = pcall(function()
    refreshStart(tiles.start)
    refreshMoves(tiles.moves)
    refreshBest(tiles.best)
    refreshGold(tiles.gold)
    refreshRoutes(tiles.routes)
    refreshRuns(tiles.runs)
    refreshShop(tiles.shop)
    refreshHelp(tiles.help)
    refreshCooldowns(tiles.cds)
    refreshAuctions(tiles.auctions)
  end)
  if not ok and d and d.debug then say("home screen: " .. tostring(err)) end
end
local function placeDE(f)
  if not (f and f.de) then return end
  local can = ns.MarginDEQueue and ns.MarginDEQueue.knowsDE and ns.MarginDEQueue.knowsDE() and ns.MarginUI.on("de")
  if can == (f.de:IsShown() and true or false) and f.deSet then return end
  f.deSet = true
  f.date:ClearAllPoints()
  -- No room for both: with the Disenchant button, the price date goes (Today's best below still shows it).
  f.date:SetPoint("RIGHT", f.cog, "LEFT", -10, 0)
  if can then f.de:Show() f.date:Hide() else f.de:Hide() f.date:Show() end
  if HOME.layoutHeader then pcall(HOME.layoutHeader, f) end
end
function HOME.refresh()
  if frame then pcall(placeDE, frame) end
  -- a competition that started or ended since the window was laid out (layout comes back here, then they agree)
  if frame and tiles and tiles.comp and (HOME.competition() ~= nil) ~= (tiles.comp:IsShown() and true or false) then HOME.layout() return end
  if ns.MarginUI then ns.MarginUI.timed("home screen", fullRefresh) else fullRefresh() end
end

-- ---------------------------------------------------------------- which tiles (Settings > Home screen tiles)
-- Six places, six tiles: pick any (fewer is fine: the window gets shorter). Kept in the order below.
HOME.TILES = { { "gold", "Gold per hour" }, { "routes", "Farm routes" }, { "runs", "Dungeon runs" }, { "shop", "Shopping list" },
  { "cds", "Cooldowns" }, { "auctions", "Your auctions" } }   -- the ledger is the Gold tile's This week line (8 Dec)
local DEFAULT_TILES = { gold = true, routes = true, runs = true, shop = true, cds = true, auctions = true }
-- The ledger tile is gone (8 Dec: it's the Gold tile's This week line). Whoever had it gets Cooldowns in its place.
local function dropLedgerTile(d)
  local pick = d and type(d.homeTiles) == "table" and d.homeTiles
  if not (pick and pick.ledger) then return end
  pick.ledger = nil
  local n = 0
  for _ in pairs(pick) do n = n + 1 end
  if n < 6 then pick.cds = true end
end
-- Each section belongs to a part of Margin (Settings > Features): a part turned off takes its section with it.
local TILE_FEATURE = { gold = "gold", routes = "gather", runs = "dungeons", shop = "ah", cds = "cds", auctions = "ah" }
function HOME.tileOn(kind)
  if TILE_FEATURE[kind] and not ns.MarginUI.on(TILE_FEATURE[kind]) then return false end
  local d = gdb()
  dropLedgerTile(d)
  local pick = d and type(d.homeTiles) == "table" and d.homeTiles or DEFAULT_TILES
  return pick[kind] and true or false
end
function HOME.setTile(kind, on)
  local d = gdb()
  if not d then return false end
  local pick = {}
  for k, v in pairs(type(d.homeTiles) == "table" and d.homeTiles or DEFAULT_TILES) do pick[k] = v end
  if on then
    local n = 0
    for _ in pairs(pick) do n = n + 1 end
    if not pick[kind] and n >= 6 then return false end   -- six places: turn one off first
    pick[kind] = true
  else
    pick[kind] = nil
  end
  d.homeTiles = pick
  HOME.layout()
  return true
end
function HOME.layout()
  if not (frame and tiles) then return end
  -- 1.9: Start here (until "Got it") and Moving today (Settings) push today's best and the sections down
  local y = 44 + SEARCH_H + PAD
  if HOME.competition() then
    tiles.comp:ClearAllPoints()
    tiles.comp:SetPoint("TOPLEFT", PAD, -y)
    tiles.comp:Show()
    refreshComp(tiles.comp)
    y = y + COMP_H + PAD
  else
    tiles.comp:Hide()
  end
  if HOME.startShown() then
    tiles.start:ClearAllPoints()
    tiles.start:SetPoint("TOPLEFT", PAD, -y)
    tiles.start:Show()
    y = y + START_H + PAD
  else
    tiles.start:Hide()
  end
  BEST_Y = y
  tiles.best:ClearAllPoints()
  tiles.best:SetPoint("TOPLEFT", PAD, -BEST_Y)
  y = y + BEST_H + PAD
  local screen = UIParent and UIParent.GetHeight and UIParent:GetHeight() or 0
  local scale = frame.GetScale and frame:GetScale() or 1
  local room = screen >= 500 and scale > 0 and screen / scale - 20 or nil
  -- the competition's line on a 1080p screen: Moving today makes room for it (until its x), not a row of sections
  local squeezed = false
  if room and HOME.competition() then
    local on = 0
    for _, k in ipairs(HOME.TILES) do if tiles[k[1]] and HOME.tileOn(k[1]) then on = on + 1 end end
    local rest = y + math.ceil(on / 2) * (TILE_H + PAD) + BAR_H + PAD + 10
    squeezed = rest <= room and rest + MOVES_H + PAD > room
  end
  if HOME.movesOn() and not squeezed then
    tiles.moves:ClearAllPoints()
    tiles.moves:SetPoint("TOPLEFT", PAD, -y)
    tiles.moves:Show()
    y = y + MOVES_H + PAD
  else
    tiles.moves:Hide()
  end
  TOP = y
  local n = 0
  for _, k in ipairs(HOME.TILES) do
    local t = tiles[k[1]]
    if t then
      if HOME.tileOn(k[1]) then
        t:ClearAllPoints()
        t:SetPoint("TOPLEFT", PAD + (n % 2) * (TILE_W + PAD), -TOP - math.floor(n / 2) * (TILE_H + PAD))
        local dl = rawget(t, "divLeft")
        if dl then dl:SetShown(n % 2 == 1) end
        t:Show()
        n = n + 1
      else
        t:Hide()
      end
    end
  end
  local rows = math.ceil(n / 2)
  -- never taller than the screen (Start here and Moving today add height): the last row of sections waits until
  -- there's room (after Got it, or a smaller Window size)
  if room then
    while rows > 1 and TOP + rows * (TILE_H + PAD) + BAR_H + PAD + 10 > room do
      rows = rows - 1
      local keep, k = rows * 2, 0
      for _, kk in ipairs(HOME.TILES) do
        local t = tiles[kk[1]]
        if t and t:IsShown() then k = k + 1 if k > keep then t:Hide() end end
      end
    end
  end
  tiles.help:ClearAllPoints()
  tiles.help:SetPoint("TOPLEFT", PAD, -TOP - rows * (TILE_H + PAD))
  -- never shorter than an item's card (410): with one row of sections and no Moving today it would run out at the bottom
  HOME.height = math.max(410, TOP + rows * (TILE_H + PAD) + BAR_H + PAD + 10)
  frame:SetHeight(HOME.height)
  HOME.refresh()
end

-- ---------------------------------------------------------------- search (the box under the title)
-- Type part of a name: Margin's windows and settings, farm routes, and items on any of your characters (with their
-- normal price at your house; at the auction house, picking one searches it). /margin find <text> opens it filled in.
local searchIndex, itemEntries
local function searchList()
  local out = {}
  -- (a window of a part turned off in Settings > Features isn't offered)
  local WIN_FEATURE = { ["Gold per hour"] = "gold", ["Gold per hour history"] = "gold", ["Gold ledger"] = "ledger", ["Today's AH Ledger"] = "ledger",
    ["Dungeon runs"] = "dungeons", ["Profession cooldowns"] = "cds", ["Raid consumables"] = "raid", ["Shopping list: paste from margintools.app"] = "ah",
    ["Disenchant queue"] = "de", ["Farm route for this zone"] = "gather" }
  local function add(kind, name, go, sub)
    if kind == "Window" and WIN_FEATURE[name] and not ns.MarginUI.on(WIN_FEATURE[name]) then return end
    if kind == "Route" and not ns.MarginUI.on("gather") then return end
    out[#out + 1] = { kind = kind, name = name, low = name:lower(), go = go, sub = sub }
  end
  local function cmd(c) return function() SlashCmdList.MARGINSCANNER(c) end end
  add("Window", "Gold per hour", function() if G() then G().show() end end)
  add("Window", "Gold per hour history", function() if G() then G().command("gold", "history") end end)
  add("Window", "Gold ledger", function() if ns.MarginLedger then ns.MarginLedger.toggle() end end)
  if ns.MarginLedger then add("Window", "Today's AH Ledger", function() ns.MarginHub.open("ahday") end) end
  add("Window", "Dungeon runs", function() if G() then G().command("runs", "") end end)
  add("Window", "Profession cooldowns", cmd("cd"))
  if ns.MarginHubRaid then add("Window", "Raid consumables", function() ns.MarginHub.open("raid") end) end
  add("Window", "Counts on your characters (alts)", cmd("alts"))
  add("Window", "Shopping list: paste from margintools.app", function() if ns.MarginShop then ns.MarginShop.open() end end)
  add("Window", "Upload code", function() HOME.uploadCode() end)
  add("Window", "Sync with margintools.app (reloads your UI)", function() HOME.sync() end)
  add("Window", "Disenchant queue", function() if ns.MarginDEQueue then ns.MarginDEQueue.toggle() end end)
  add("Window", "Scan items for Margin", cmd("scan"))
  add("Window", "Pick your auction house", function() HOME.pickHouse() end)
  add("Window", "Settings", function() if ns.MarginSettings then ns.MarginSettings.toggle(frame) end end)
  add("Window", "Dock panels back in place", cmd("dock"))
  add("Window", "Welcome window", cmd("about"))
  add("Window", "Farm route for this zone", cmd("route"))
  for _, g in ipairs((ns.MarginSettings and ns.MarginSettings.GROUPS) or {}) do
    for _, spec in ipairs(g[2] or {}) do
      if spec.label then add("Setting", spec.label, function() if ns.MarginSettings then ns.MarginSettings.openAt(g[1], frame) end end, g[1] and g[1]:lower()) end
    end
  end
  for _, r in ipairs(ns.MarginRoutes or {}) do
    add("Route", r.zone .. " " .. (ns.MarginRoute and ns.MarginRoute.wordOf(r) or "route"), function() if ns.MarginRoute and ns.MarginRoute.start then ns.MarginRoute.start(r) end end,
      "skill " .. (r.skill or 0) .. (r.where and " \194\183 " .. r.where or ""))
  end
  -- items on any character (names the game already knows), and on the shopping list
  local ids = {}
  local d = gdb()
  for _, e in pairs((d and type(d.inv) == "table" and d.inv) or {}) do
    for id in pairs(e.bags or {}) do ids[id] = true end
    for id in pairs(e.bank or {}) do ids[id] = true end
  end
  if ns.MarginShop and ns.MarginShop.list then for _, l in ipairs((ns.MarginShop.list() or {}).buy or {}) do if l[1] then ids[l[1]] = true end end end
  local added = {}   -- (one whose name isn't known yet stays in the priced list below, so it can still be found)
  for id in pairs(ids) do
    local name = (C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(id)) or (GetItemInfo and GetItemInfo(id))
    if type(name) == "string" then add("Item", name, function() HOME.itemPick(id, name) end) out[#out].id = id added[id] = true end
  end
  -- 1.9: every item with a price, seen before or not (the price file's names; built once, they don't change)
  if not itemEntries and ns.MarginItems then
    itemEntries = {}
    for _, e in ipairs(ns.MarginItems.names()) do
      itemEntries[#itemEntries + 1] = { kind = "Item", name = e.name, low = e.low, id = e.id,
        go = function() HOME.itemPick(e.id, e.name) end }
    end
  end
  for _, e in ipairs(itemEntries or {}) do if not added[e.id] then out[#out + 1] = e end end
  return out
end
function HOME.itemPick(id, name)
  if AuctionHouseFrame and AuctionHouseFrame:IsShown() and ns.MarginShop and ns.MarginShop.search then ns.MarginShop.search(id) return end
  if ns.MarginItems and ns.MarginItems.showItem then ns.MarginItems.showItem(id) return end   -- 1.9: its price, in this window
  local normal = ns.MarginAuction and ns.MarginAuction.normal and ns.MarginAuction.normal(id)
  local total = ns.MarginBags and ns.MarginBags.counts and ns.MarginBags.counts(id) or 0
  local coins = G() and G().coins
  say(name .. ": " .. (normal and ("normal price " .. (coins and coins(normal, true) or normal) .. " at your auction house") or "no normal price at your house yet") ..
    (total > 0 and (", you have " .. total .. " across your characters") or "") .. ".")
end
local KIND_RANK = { Window = 0, Item = 1, Route = 2, Setting = 3 }
local function editDistance(a, b)   -- letters to change to turn a into b (typo matching)
  local prev = {}
  for j = 0, #b do prev[j] = j end
  for i = 1, #a do
    local cur = { [0] = i }
    for j = 1, #b do
      cur[j] = math.min(prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + ((a:byte(i) == b:byte(j)) and 0 or 1))
    end
    prev = cur
  end
  return prev[#b]
end
function HOME.search(text)
  local q = (text or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
  if q == "" then return {} end
  -- 1.9: a code pasted here (a shopping list, or a friend's settings) is offered as the one result
  if ns.MarginHubRaid and ns.MarginHubRaid.isCode and ns.MarginHubRaid.isCode(text) then   -- 2.0: a friend's raid list, looked at first
    if not ns.MarginUI.on("raid") then return {} end
    local l, why = ns.MarginHubRaid.read(text)
    local name = l and string.format("Raid list for %s %s (%d %s)", l.spec[2], l.spec[1], #l.items, #l.items == 1 and "item" or "items") or why
    return { { kind = "Code", name = name, low = name:lower(), go = function() if l then ns.MarginHubRaid.paste(text) end end } }
  end
  if q:find("^margin1;") or q:find("^marginset1;") or q:find("^[^%^]*%^.+;") then
    local r = ns.MarginShare and ns.MarginShare.read and ns.MarginShare.read(text)
    if not r then return {} end
    if r.kind == "list" then
      if not ns.MarginUI.on("ah") then return {} end
      local name = string.format("Add this shopping list (%d %s)", r.n, r.n == 1 and "item" or "items")
      return { { kind = "Code", name = name, low = name:lower(), go = function()
        if ns.MarginShare.apply(r) then say(string.format("added %d %s to your shopping list.", r.n, r.n == 1 and "item" or "items")) end
      end } }
    end
    local name = "Settings code: open Share to look before using it"
    return { { kind = "Code", name = name, low = name:lower(), go = function()
      if ns.MarginSettings and ns.MarginSettings.openAt then ns.MarginSettings.openAt("SHARE", _G.MarginToolsHome) end
      local pg = ns.MarginShare.page and ns.MarginShare.page()
      if pg and pg.inp then pg.inp:SetText(text) ns.MarginShare.refresh() end
    end } }
  end
  searchIndex = searchIndex or searchList()
  local words = {}
  for w in q:gmatch("%S+") do words[#words + 1] = w end
  local hits = {}
  for _, x in ipairs(searchIndex) do
    local hay = x.sub and (x.low .. " " .. x.sub:lower()) or x.low   -- (thousands of items: no new strings for them)
    local all = true
    for _, w in ipairs(words) do if not hay:find(w, 1, true) then all = false break end end
    if all then
      local at = x.low:find(words[1], 1, true)
      local tier = x.low == q and 0 or at == 1 and 1 or at and 2 or 3
      hits[#hits + 1] = { x = x, score = tier * 10 + (KIND_RANK[x.kind] or 5) }
    end
  end
  if #hits == 0 and #q >= 3 then   -- nothing matched: a typo? close spellings, marked "Did you mean"
    local seenName = {}
    local first = q:sub(1, 1)
    for _, x in ipairs(searchIndex) do
      local total, ok = 0, x.kind ~= "Item" or x.low:sub(1, 1) == first   -- (thousands of items: same first letter only)
      for _, w in ipairs(ok and words or {}) do
        local best = 99
        for nw in x.low:gmatch("[%w']+") do
          if math.abs(#nw - #w) <= 2 then
            local d = editDistance(w, nw:sub(1, #w + 2))
            if d < best then best = d end
          end
        end
        if best > (#w >= 5 and 2 or 1) then ok = false break end
        total = total + best
      end
      if ok and seenName[x.low] then ok = false end   -- one row per name
      if ok then seenName[x.low] = true end
      if ok then hits[#hits + 1] = { x = setmetatable({ kind = "Did you mean" }, { __index = x }), score = total * 10 + (KIND_RANK[x.kind] or 5) } end
    end
  end
  table.sort(hits, function(a, b) if a.score ~= b.score then return a.score < b.score end return #a.x.name < #b.x.name end)
  local out = {}
  for i = 1, math.min(7, #hits) do out[i] = hits[i].x end
  return out
end
local SEARCH_ROWS = 7
local function buildSearch(f, x, y, w, h)   -- (2.0 puts it on its own page, in its own size)
  local box = CreateFrame("EditBox", nil, f, BackdropTemplateMixin and "BackdropTemplate" or nil)
  box:SetPoint("TOPLEFT", x or PAD, -(y or 44))
  box:SetSize(w or (W - 2 * PAD), h or SEARCH_H)
  box:SetAutoFocus(false)
  box:SetFontObject(ChatFontNormal or GameFontHighlight)
  box:SetTextInsets(26, 8, 0, 0)
  backdrop(box, { 0, 0, 0, 0.35 }, { ns.MarginUI.C.line[1], ns.MarginUI.C.line[2], ns.MarginUI.C.line[3], 1 })
  box.icon = box:CreateTexture(nil, "OVERLAY")
  box.icon:SetTexture("Interface\\Common\\UI-Searchbox-Icon")
  box.icon:SetSize(14, 14)
  box.icon:SetPoint("LEFT", 8, -1)
  box.hint = fontString(box, "GameFontHighlightSmall", 11, GREY)
  box.hint:SetPoint("LEFT", 26, 0)
  box.hint:SetText("Search items, windows, settings and routes")
  if w and ns.MARGIN_TEXT_FONT then   -- 2.0: the window's own font
    box:SetFont(ns.MARGIN_TEXT_FONT, 13, "")
    box.hint:SetFont(ns.MARGIN_TEXT_FONT, 12, "")
  end
  local list = CreateFrame("Frame", nil, f, BackdropTemplateMixin and "BackdropTemplate" or nil)
  list:SetPoint("TOPLEFT", box, "BOTTOMLEFT", 0, -2)
  list:SetPoint("TOPRIGHT", box, "BOTTOMRIGHT", 0, -2)
  list:SetFrameLevel((f:GetFrameLevel() or 1) + 20)
  backdrop(list, { ns.MarginUI.C.navy[1], ns.MarginUI.C.navy[2], ns.MarginUI.C.navy[3], 0.99 }, { ns.MarginUI.C.line[1], ns.MarginUI.C.line[2], ns.MarginUI.C.line[3], 1 })
  list:Hide()
  list.rows, list.hits, list.sel = {}, {}, 1
  local function pick(i)
    local x = list.hits[i]
    if not x then return end
    box:SetText("")
    box:ClearFocus()
    list:Hide()
    pcall(x.go)
  end
  local function mark()
    for i, b in ipairs(list.rows) do if i == list.sel then b.bg:Show() else b.bg:Hide() end end
  end
  for i = 1, SEARCH_ROWS do
    local b = CreateFrame("Button", nil, list)
    b:SetHeight(20)
    b:SetPoint("TOPLEFT", 4, -4 - (i - 1) * 20)
    b:SetPoint("TOPRIGHT", -4, -4 - (i - 1) * 20)
    b.bg = b:CreateTexture(nil, "BACKGROUND")
    b.bg:SetAllPoints()
    b.bg:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 0.14)
    b.bg:Hide()
    b.name = fontString(b, "GameFontHighlightSmall", 11)
    b.name:SetPoint("LEFT", 6, 0)
    b.icon = b:CreateTexture(nil, "ARTWORK")   -- an item's own icon
    b.icon:SetSize(16, 16)
    b.icon:SetPoint("LEFT", 5, 0)
    if b.icon.SetTexCoord then b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93) end   -- without the icon's own border
    b.icon:Hide()
    b.kind = fontString(b, "GameFontHighlightSmall", 9, GOLD)
    b.kind:SetPoint("RIGHT", -6, 0)
    b:SetScript("OnClick", function() pick(i) end)
    b:SetScript("OnEnter", function() list.sel = i mark() end)
    list.rows[i] = b
  end
  local function update()
    local text = box:GetText() or ""
    box.hint:SetShown(text == "" and not box:HasFocus())
    list.hits = HOME.search(text)
    if #list.hits == 0 then list:Hide() return end
    list.sel = 1
    -- with items in the results every name starts after the icons, so they line up; without, none is moved
    local anyItem = false
    for _, x in ipairs(list.hits) do if x.id then anyItem = true end end
    for i, b in ipairs(list.rows) do
      local x = list.hits[i]
      if x then
        local icon = x.id and ((C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(x.id)) or (GetItemIcon and GetItemIcon(x.id)))
        if icon then b.icon:SetTexture(icon) end
        b.icon:SetShown(icon and true or false)
        b.name:SetPoint("LEFT", anyItem and 27 or 6, 0)
        -- items in their rarity colour, typo matches too; windows, settings and routes stay white
        local shown = x.id and ns.MarginItems and ns.MarginItems.colored and ns.MarginItems.colored(x.id) or x.name
        b.name:SetText(shown .. (x.sub and (GREYC .. "  " .. x.sub .. "|r") or ""))
        -- 1.9: an item shows its price at your market (and its move today) where the others show their kind
        local IT = ns.MarginItems
        local price = x.kind == "Item" and x.id and IT and (IT.today(x.id) or (ns.MarginAuction and ns.MarginAuction.normal and ns.MarginAuction.normal(x.id)))
        if price then
          local was, now = IT.move(x.id)
          b.kind:SetText(WHITEC .. G().coins(price, true) .. "|r" .. (was and (GREYC .. "  " .. IT.pct(was, now) .. "|r") or ""))
        else
          b.kind:SetText(string.upper(x.kind))
        end
        b:Show()
      else
        b:Hide()
      end
    end
    list:SetHeight(8 + #list.hits * 20)
    list:Show()
    mark()
  end
  box:SetScript("OnTextChanged", update)
  box:SetScript("OnEditFocusGained", function() searchIndex = nil box.hint:Hide() update() end)   -- fresh each time
  box:SetScript("OnEditFocusLost", function() box.hint:SetShown((box:GetText() or "") == "") end)
  box:SetScript("OnEscapePressed", function(self) self:SetText("") self:ClearFocus() list:Hide() end)
  box:SetScript("OnEnterPressed", function() pick(list.sel) end)
  box:SetScript("OnKeyDown", function(_, key)
    if not list:IsShown() then return end
    if key == "DOWN" then list.sel = math.min(#list.hits, list.sel + 1) mark()
    elseif key == "UP" then list.sel = math.max(1, list.sel - 1) mark() end
  end)
  if box.SetPropagateKeyboardInput then box:SetPropagateKeyboardInput(false) end
  f.search, f.results = box, list
  return box
end
HOME.buildSearch = buildSearch
function HOME.freshSearch() searchIndex, itemEntries = nil, nil end   -- tests
function HOME.find(text)
  searchIndex = nil   -- fresh: bags and settings may have changed
  frame = frame or build()
  if not frame:IsShown() then frame:Show() HOME.refresh() end
  frame.search:SetText(text or "")
  -- a moment later: opened with a key, that key's own letter would land in the box
  local box = frame.search
  if C_Timer and C_Timer.After then C_Timer.After(0, function() if frame:IsShown() then box:SetFocus() end end) else box:SetFocus() end
end

-- ---------------------------------------------------------------- the panel
build = function()
  local f = CreateFrame("Frame", "MarginToolsHome", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
  f:SetSize(W, TOP + 3 * (TILE_H + PAD) + BAR_H + PAD + 10)   -- the Help Margin bar, +10: room for the resize grip (HOME.layout)
  f:SetPoint("CENTER", 0, 60)
  f:SetFrameStrata("FULLSCREEN")   -- above other addons' buttons (its own pop-ups use FULLSCREEN_DIALOG, above it)
  f:SetClampedToScreen(true)
  f:EnableMouse(true)
  f:SetMovable(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", f.StartMoving)
  f:SetScript("OnDragStop", f.StopMovingOrSizing)
  backdrop(f, { ns.MarginUI.C.navy[1], ns.MarginUI.C.navy[2], ns.MarginUI.C.navy[3], 0.97 }, { ns.MarginUI.C.line[1], ns.MarginUI.C.line[2], ns.MarginUI.C.line[3], 1 })
  f.title = fontString(f, "GameFontNormalLarge")
  titleFont(f.title, 16)
  -- the logo (the site's mark, no background) left of the name
  f.logo = f:CreateTexture(nil, "ARTWORK")
  f.logo:SetTexture("Interface\\AddOns\\MarginScanner\\Media\\Logo")
  f.logo:SetSize(24, 24)
  f.title:SetPoint("TOPLEFT", 40, -12)
  f.logo:SetPoint("RIGHT", f.title, "LEFT", -6, 2)   -- +2: level with the capitals, like the chip
  f.title:SetText("Margin Tools")   -- (the heading font's small letters are small capitals)
  f.close = ns.MarginUI.close(f)
  f.close:SetPoint("TOPRIGHT", -8, -10)
  -- Settings live behind this button (the settings window opens beside the home screen).
  f.cog = button(f, "Settings", function()
    if ns.MarginSettings then ns.MarginSettings.toggle(f) end   -- a second click closes it
  end)
  f.cog:SetPoint("RIGHT", f.close, "LEFT", -2, 0)   -- (the x sits in a 16 px box: the space it leaves is the same 6 px)
  -- The disenchant queue, for characters who can disenchant (shown by HOME.refresh)
  f.de = button(f, "Disenchant", function() if ns.MarginDEQueue then ns.MarginDEQueue.toggle() end end)
  ns.MarginUI.before(f.de, f.cog)
  f.de:Hide()
  f.date = fontString(f, "GameFontHighlightSmall", 11)
  f.date:SetPoint("RIGHT", f.cog, "LEFT", -10, 0)
  -- Your auction house, next to the name: click it to change.
  f.chip = button(f, "", function() HOME.pickHouse() end)
  f.chip:SetPoint("LEFT", f.title, "RIGHT", 9, 2)   -- +2: level with the capitals (the title font has room below for descenders)
  f.chip:HookScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    GameTooltip:SetText("Your auction house")
    GameTooltip:AddLine("Margin Tools prices everything at this house. Click to change it.", ns.MarginUI.C.grey[1], ns.MarginUI.C.grey[2], ns.MarginUI.C.grey[3], true)
    GameTooltip:Show()
  end)
  f.chip:HookScript("OnLeave", function() GameTooltip:Hide() end)
  f:SetScale((G() and G().scale and G().scale()) or 1)
  if G() and G().sizeGrip then f.grip = G().sizeGrip(f) end   -- drag the bottom-right corner to resize
  f.line = f:CreateTexture(nil, "ARTWORK")
  f.line:SetColorTexture(ns.MarginUI.rgb("line", 0.9))   -- 1.9: a hairline, not gold
  f.line:SetPoint("TOPLEFT", 0, -36)
  f.line:SetPoint("TOPRIGHT", 0, -36)
  f.line:SetHeight(1)
  tiles = {
    comp = buildComp(f), start = buildStart(f), moves = buildMoves(f),
    best = buildBest(f),
    gold = buildGold(f), routes = buildRoutes(f), runs = buildRuns(f),
    shop = buildShop(f), help = buildHelp(f), auctions = buildAuctions(f), cds = buildCooldowns(f),
  }
  buildSearch(f)
  local elapsed, full = 0, 0
  f:SetScript("OnUpdate", function(_, dt)
    elapsed, full = elapsed + dt, full + dt
    if full >= 10 then full, elapsed = 0, 0 HOME.refresh()
    elseif elapsed >= 1 then elapsed = 0 HOME.tick() end
  end)
  f:HookScript("OnHide", function() if ns.MarginUI.homeClosed then ns.MarginUI.homeClosed() end end)
  f:HookScript("OnShow", function() HOME.refresh() end)   -- HookScript: SetScript would wipe the Esc hook added above
  if ns.MarginUI.escapable then ns.MarginUI.escapable(f) end   -- Esc closes it (the last-opened Margin window first)
  if ns.MarginUI then ns.MarginUI.place(f, "home") ns.MarginUI.fade(f) end
  f:Hide()
  frame = f
  HOME.layout()
  return f
end

-- ---------------------------------------------------------------- upload code (/margin upload)
-- All your saved herb and ore spots, as text to paste on margintools.app/upload: no file to find. Always all of
-- them: the hourly update uses each player's latest upload, so a code with only new spots would drop the older ones.
-- MARGINUP1;n=map,x,y,item,time/map,x,y,item,time/...;l=route,ax,ay,bx,by,slow,ok/...
local codeWin
local function buildCode(all)
  local d = gdb()
  local nodes = d and d.nodes or {}
  local since = 0
  local parts, newest = {}, since
  for _, n in ipairs(nodes) do
    local when = tonumber(tostring(n):match(",(%d+)$") or "0") or 0
    if when > since then
      parts[#parts + 1] = n
      if when > newest then newest = when end
    end
  end
  return parts, newest, #nodes
end

-- Your crafting professions and skill levels ("Tailoring:175,Enchanting:120"), so the site can rank what you can make.
local CRAFTS = { Alchemy = 1, Blacksmithing = 1, Cooking = 1, Enchanting = 1, Engineering = 1, Leatherworking = 1,
  Tailoring = 1, ["First Aid"] = 1, Jewelcrafting = 1, Inscription = 1 }
-- The game's own numbers for them, so a game in another language still reads.
local LINES = { [171] = "Alchemy", [164] = "Blacksmithing", [185] = "Cooking", [333] = "Enchanting", [202] = "Engineering",
  [165] = "Leatherworking", [197] = "Tailoring", [129] = "First Aid", [755] = "Jewelcrafting", [773] = "Inscription" }
local lastProfs   -- the last list the game gave this session
local function professions()
  local out, seen = {}, {}
  local function add(name, rank, line)
    name = LINES[line or 0] or name
    if name and CRAFTS[name] and not seen[name] and (rank or 0) > 0 then seen[name] = true out[#out + 1] = name .. ":" .. math.floor(rank) end
  end
  if GetProfessions and GetProfessionInfo then
    local list = { GetProfessions() }
    for i = 1, 6 do
      local idx = list[i]
      if idx then local name, _, rank, _, _, _, line = GetProfessionInfo(idx) add(name, rank, line) end
    end
  end
  if GetNumSkillLines and GetSkillLineInfo then
    for i = 1, GetNumSkillLines() or 0 do
      local name, header, _, rank = GetSkillLineInfo(i)
      if not header then add(name, rank) end
    end
  end
  -- Forever's list is empty around a loading screen, so also when the file is saved: keep what it said before
  -- (12/21/2026: the empty one was saved over it, and no level ever reached the site).
  if #out > 0 then lastProfs = table.concat(out, ",") end
  return lastProfs or ""
end
HOME.professions = professions

-- Who you are, for margintools.app: your auction house, professions and class, the same h=, p= and k= the upload code
-- carries. Saved in the file as MarginScannerDB.sync, so uploading MarginScanner.lua syncs you too (1.7.22). The
-- character you last logged out on (or reloaded) is the one the site picks up.
-- your level, for Dungeons and Plan on margintools.app (nil when the game hasn't said yet)
function HOME.level()
  local lv = UnitLevel and UnitLevel("player")
  if issecretvalue and issecretvalue(lv) then return nil end
  return type(lv) == "number" and lv >= 1 and lv <= 60 and lv or nil
end
function HOME.syncLine()
  local d = gdb()
  local house = ns.MarginUI.houseMark(d and d.house)
  local profs = professions()
  local classToken
  if UnitClass then classToken = select(2, UnitClass("player")) end
  local parts = {}
  if house then parts[#parts + 1] = "h=" .. house end
  if profs ~= "" then parts[#parts + 1] = "p=" .. profs end
  if type(classToken) == "string" and classToken:match("^%u+$") then parts[#parts + 1] = "k=" .. classToken end
  local lv = HOME.level()
  if lv then parts[#parts + 1] = "lv=" .. lv end
  return table.concat(parts, ";")
end
function HOME.saveSync()
  if type(MarginScannerDB) ~= "table" then return end
  if ns.MarginLevel and ns.MarginLevel.noteSkills then pcall(ns.MarginLevel.noteSkills) end   -- (for "Bram could learn it")
  local ok, line = pcall(HOME.syncLine)
  -- whose line it is (never sent): the same character keeps its professions when the game hasn't listed them yet
  local me = UnitGUID and UnitGUID("player")
  if type(me) ~= "string" or (issecretvalue and issecretvalue(me)) then me = nil end
  if ok and line and line ~= "" then
    local old = me and MarginScannerDB.syncWho == me and tostring(MarginScannerDB.sync or ""):match("p=[^;]+")
    if old and not line:find("p=", 1, true) then
      local h, rest = line:match("^(h=[^;]+;?)(.*)$")
      line = (h and h:gsub(";$", "") .. ";" or "") .. old .. ((rest or line) ~= "" and ";" .. (rest or line) or "")
    end
    MarginScannerDB.sync, MarginScannerDB.syncWho = line, me
  end
  -- this week's counts for a file upload too (nil when sharing is off or nothing was used)
  local ok2, usage = pcall(ns.MarginUI.usageLine)
  MarginScannerDB.usage = ok2 and usage or nil
end
do
  local syncEv = CreateFrame("Frame")
  for _, e in ipairs({ "PLAYER_LOGOUT", "PLAYER_ENTERING_WORLD", "SKILL_LINES_CHANGED" }) do pcall(syncEv.RegisterEvent, syncEv, e) end
  syncEv:SetScript("OnEvent", function(_, event)
    HOME.saveSync()
    if event == "PLAYER_ENTERING_WORLD" then C_Timer.After(10, HOME.saveSync) end   -- the list arrives a little later
  end)
end

-- The two steps under what the code carries, each with a gold numbered circle like the site's.
local function stepRow(parent, n)
  local row = CreateFrame("Frame", nil, parent)
  row:SetSize(330, 18)   -- (row.dot / row.num / row.text are set once, right below)
  row.dot = row:CreateTexture(nil, "ARTWORK")
  row.dot:SetTexture("Interface\\AddOns\\MarginScanner\\Media\\Dot")
  row.dot:SetSize(16, 16)
  row.dot:SetPoint("LEFT", 0, 0)
  row.dot:SetVertexColor(GOLD[1], GOLD[2], GOLD[3], 1)
  row.num = fontString(row, "GameFontNormalSmall", 10, { 0.06, 0.08, 0.14 })
  row.num:SetPoint("CENTER", row.dot, "CENTER", 0, 0)
  row.num:SetText(tostring(n))
  row.text = fontString(row, "GameFontHighlightSmall", 11)
  row.text:SetPoint("LEFT", row.dot, "RIGHT", 7, 0)
  return row
end
local function showSteps(f, on)
  local s1, s2 = rawget(f, "step1"), rawget(f, "step2")   -- rawget: plain fields, not frame methods
  if not s1 then
    s1 = stepRow(f, 1)
    s1:SetPoint("TOPLEFT", f.text, "BOTTOMLEFT", 0, -8)
    s2 = stepRow(f, 2)
    s2:SetPoint("TOPLEFT", s1, "BOTTOMLEFT", 0, -3)
    rawset(f, "step1", s1) rawset(f, "step2", s2)
  end
  s1.text:SetText("Press " .. GOLDC .. "Ctrl+C|r (the code is already selected)")
  s2.text:SetText("Paste it at " .. GOLDC .. (ns.MARGIN_SITE or "margintools.app") .. "/upload|r. It sends by itself.")
  s1:SetShown(on) s2:SetShown(on)
end
local uploadCounted = false   -- counted once a session (opening it again mustn't change the code)
-- Your saved dungeon runs for the code (r=, 12/20/2026): the same runs a file upload carries, so a pasted code counts
-- for the leaderboards and the dungeon numbers too. One run per "/", its fields by ",", lists (bosses, loot, party)
-- by "+". Text is kept to letters, digits, space and ' - : . (anything else as %XX, read back on the site).
local RUN_NUMS = { "id", "start", "secs", "clear", "size", "lvl", "money", "loots", "value", "cv", "pin", "pend" }
local function esc(s) return (tostring(s or ""):gsub("[^%w '%-:%.]", function(c) return string.format("%%%02X", c:byte()) end)) end
local function num(v) v = tonumber(v) return v and v >= 0 and tostring(math.floor(v + 0.5)) or "" end
function HOME.runLines(d)
  local out = {}
  for _, r in ipairs(type(d) == "table" and type(d.runs) == "table" and d.runs or {}) do
    if type(r) == "table" and type(r.i) == "string" and r.i ~= "" and tonumber(r.secs) then
      local f = { esc(r.i), esc(r.w) }
      for _, k in ipairs(RUN_NUMS) do f[#f + 1] = num(r[k]) end
      -- the class stays home with "Share with Margin" off (as auto sync strips it from runs saved before)
      f[#f + 1] = (d.recordClass ~= false and type(r.cls) == "string" and r.cls:match("^%u+$")) or ""
      f[#f + 1] = esc(r.house)
      local b = {}
      for _, n in ipairs(type(r.b) == "table" and r.b or {}) do if #b < 20 then b[#b + 1] = esc(n) end end
      f[#f + 1] = table.concat(b, "+")
      local items = {}
      for id, q in pairs(type(r.items) == "table" and r.items or {}) do
        if tonumber(id) and tonumber(q) then items[#items + 1] = num(id) .. ":" .. num(q) end
      end
      table.sort(items)
      f[#f + 1] = table.concat(items, "+")
      local pt = {}
      for _, p in ipairs(type(r.pt) == "table" and r.pt or {}) do   -- "Name;CLASS;flags" (only with "Show me" on)
        local name, cls, flags = tostring(p):match("^([^;]+);(%u*);(%l*)$")
        if name and #pt < 5 then pt[#pt + 1] = esc(name) .. "*" .. cls .. "*" .. flags end
      end
      f[#f + 1] = table.concat(pt, "+")
      out[#out + 1] = table.concat(f, ",")
    end
  end
  return out
end

local function showCode(all)
  local d = gdb()
  if not uploadCounted and ns.MarginUI and ns.MarginUI.used then uploadCounted = true ns.MarginUI.used("upload") end
  if not d then return end
  if not codeWin then
    local f = CreateFrame("Frame", "MarginToolsUploadCode", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    f:SetSize(360, 196)
    f:SetPoint("CENTER", 0, 140)
    if ns.MarginUI then ns.MarginUI.fade(f) end
    f:SetFrameStrata("FULLSCREEN_DIALOG")   -- above the home screen it opens from
    f:SetToplevel(true)
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    if ns.MarginUI then ns.MarginUI.place(f, "upload") end
    backdrop(f, { ns.MarginUI.C.navy[1], ns.MarginUI.C.navy[2], ns.MarginUI.C.navy[3], 0.97 }, { ns.MarginUI.C.line[1], ns.MarginUI.C.line[2], ns.MarginUI.C.line[3], 1 })
    f.title = fontString(f, "GameFontNormalSmall")
    f.title:SetText("MARGIN TOOLS  " .. GREYC .. "\194\183 UPLOAD CODE|r")
    f.band = ns.MarginUI.titleBand(f, f.title, 10, 11)
    f.close = ns.MarginUI.close(f)
    f.text = fontString(f, "GameFontHighlightSmall", 11)
    f.text:SetPoint("TOPLEFT", 10, -32)
    f.text:SetWidth(340)
    f.text:SetWordWrap(true)
    f.box = CreateFrame("EditBox", nil, f, "InputBoxTemplate")
    f.box:SetSize(326, 22)
    f.box:SetPoint("BOTTOMLEFT", 18, 42)
    f.box:SetAutoFocus(false)
    f.box:SetMaxLetters(0)
    f.box:SetScript("OnEscapePressed", function() f:Hide() end)
    f.box:SetScript("OnTextChanged", function(b, user)
      if not user or b:GetText() == (f.code or "") then return end
      -- Ctrl+X: the cut leaves the box empty, so you can see the code has gone to your clipboard.
      if b:GetText() == "" and (f.cutting or (IsControlKeyDown and IsControlKeyDown())) then
        f.cutting = nil
        f.copied = true
        f.text:SetText(GREENC .. "Copied.|r Now paste it at " .. GOLDC .. (ns.MARGIN_SITE or "margintools.app") .. "/upload|r. It sends by itself.")
        return
      end
      b:SetText(f.code or "") b:SetCursorPosition(0) b:HighlightText()   -- anything else typed: the code comes back
    end)
    f.box:SetScript("OnEditFocusGained", function(b) b:HighlightText() end)
    f.box:SetScript("OnMouseUp", function(b) b:SetFocus() b:HighlightText() end)
    -- Addons can't use the clipboard themselves, so Ctrl+C (or Ctrl+X) is yours; this just says it worked.
    -- Ctrl+X cuts the code to the clipboard and leaves the box empty (see OnTextChanged).
    f.box:HookScript("OnKeyDown", function(b, key)
      local k = key and key:upper()
      if k == "X" and IsControlKeyDown and IsControlKeyDown() and (f.code or "") ~= "" then f.cutting = true end
      if ((k == "C" and b:GetText() ~= "") or (k == "X" and f.cutting)) and IsControlKeyDown and IsControlKeyDown() and (f.code or "") ~= "" then
        f.copied = true
        f.text:SetText(GREENC .. "Copied.|r Now paste it at " .. GOLDC .. (ns.MARGIN_SITE or "margintools.app") .. "/upload|r. It sends by itself.")
      end
    end)
    f.all = button(f, "Include all saved spots", function() showCode(true) end)
    f.all:SetPoint("BOTTOMLEFT", 12, 12)
    f.hint = fontString(f, "GameFontHighlightSmall", 10, GREY)
    f.hint:SetPoint("BOTTOMRIGHT", -12, 16)
    f.hint:SetJustifyH("RIGHT")
    f.hint:SetText("Ctrl+X: copy and clear")
    if ns.MarginUI.escapable then ns.MarginUI.escapable(f) end
    if G() and G().scale then f:SetScale(G().scale()) end
    codeWin = f
  end
  local f = codeWin
  local parts, newest, total = buildCode(all)
  -- The code also carries your auction house, so pasting it sets your market on margintools.app too.
  local house = ns.MarginUI.houseMark(d.house)
  local profs = professions()
  local errs, nerrs = "", 0
  if ns.MarginErrors and ns.MarginErrors.code then errs, nerrs = ns.MarginErrors.code() end
  -- Route legs you've followed (l=route,ax,ay,bx,by,slow,ok/...): slow ones help reorder routes around ridges.
  local legs = {}
  for key, v in pairs(d.legs or {}) do
    if tostring(key):match("^[%w%-]+,[%d.]+,[%d.]+,[%d.]+,[%d.]+$") and tostring(v):match("^%d+,%d+$") then legs[#legs + 1] = key .. "," .. v end
  end
  table.sort(legs)
  -- Disenchant results (x=item.times.mat:total:hits,mat:total:hits/...): what Forever really gives.
  local dex = {}
  for key, v in pairs(MarginScannerDB and type(MarginScannerDB.disenchant) == "table" and MarginScannerDB.disenchant or {}) do
    local item = tostring(key):match("^d:(%d+)$")
    local times, mats = tostring(v):match("^(%d+);([%d:,]+)$")
    if item and times and #dex < 400 then dex[#dex + 1] = item .. "." .. times .. "." .. mats end
  end
  table.sort(dex)
  -- your class with your professions: margintools.app shows it as a coloured letter in its header (kept on that device)
  local classToken
  if UnitClass then classToken = select(2, UnitClass("player")) end
  local klass = (profs ~= "" and type(classToken) == "string" and classToken:match("^%u+$")) and (";k=" .. classToken) or ""
  local lv = HOME.level()
  if lv then klass = klass .. ";lv=" .. lv end
  local extra = (house and (";h=" .. house) or "") .. (profs ~= "" and (";p=" .. profs) or "") .. klass .. (nerrs > 0 and (";e=" .. errs) or "") ..
    (#legs > 0 and (";l=" .. table.concat(legs, "/")) or "") .. (#dex > 0 and (";x=" .. table.concat(dex, "/")) or "")
  -- what you used this week (counts only; with "Share with Margin" on): u=ah:12,gold:5
  local usage = ns.MarginUI.usageLine and ns.MarginUI.usageLine()
  if usage then extra = extra .. ";u=" .. usage end
  -- your auction sales from mail (s=time,ruleset,market,item,qty,each/...; with "Share with Margin" on): real sales
  -- that correct the hourly sales counts
  local sales = ns.MarginMail and ns.MarginMail.saleLines and ns.MarginMail.saleLines() or nil
  if sales then extra = extra .. ";s=" .. table.concat(sales, "/") end
  -- the skins you took (sk=map,x,y,creature,level,time,item*n+item*n/...; with "Share with Margin" on): like herb spots
  local skins = ns.MarginSkins and ns.MarginSkins.codeLines() or nil
  if skins then extra = extra .. ";sk=" .. table.concat(skins, "/") end
  -- your dungeon runs (r=) and leaderboard name (b=, only with "Show me on the leaderboards" on): like a file upload
  local runs = HOME.runLines(d)
  if #runs > 0 then extra = extra .. ";r=" .. table.concat(runs, "/") end
  if type(d.board) == "string" and d.board ~= "" then extra = extra .. ";b=" .. esc(d.board:sub(1, 24)) end
  local errNote = nerrs > 0 and ("\n" .. GREYC .. "Includes " .. nerrs .. " Margin error" .. (nerrs == 1 and "" or "s") .. " from this week to help fix bugs.|r") or ""
  if sales then errNote = errNote .. "\n" .. GREYC .. "Includes " .. #sales .. " auction sale" .. (#sales == 1 and "" or "s") .. " (item, amount, price) to make sales counts real.|r" end
  if skins then errNote = errNote .. "\n" .. GREYC .. "Includes " .. #skins .. " skin" .. (#skins == 1 and "" or "s") .. " (where, which beast, what it gave) for the Skins pages.|r" end
  if #runs > 0 then errNote = errNote .. "\n" .. GREYC .. "Includes " .. #runs .. " dungeon run" .. (#runs == 1 and "" or "s") .. " (for the leaderboards and dungeon gold).|r" end
  local version = tostring(((C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata or function() return "" end)("MarginScanner", "Version") or "")
  if #parts == 0 and (house or nerrs > 0 or #legs > 0 or #dex > 0 or usage or sales or skins or #runs > 0) then
    f.code = "MARGINUP1;v=" .. version .. extra
    f.text:SetText("No gathered spots saved yet" ..
      (house and (". This code sets your auction house" .. (profs ~= "" and " and professions" or "")) or ". This code sends your notes") .. " on " .. GOLDC .. (ns.MARGIN_SITE or "margintools.app") .. "|r." .. errNote)
    showSteps(f, true)
    f.box:Show()
    f.box:SetText(f.code)
    f.box:SetCursorPosition(0)
    f.box:SetFocus()
    f.box:HighlightText()
    f.all:Hide()
  elseif #parts == 0 then
    f.code = ""
    f.text:SetText(total == 0 and ("No gathered spots saved yet. Gather herbs or ore (in the Riverglades, Mount Hyjal or " ..
      "Shen'dralas they help most), then come back here.") or
      "No gathered spots saved.")
    f.box:SetText("")
    f.box:Hide()
    showSteps(f, false)
    f.all:Hide()
  else
    f.code = "MARGINUP1;v=" .. version .. extra .. ";n=" .. table.concat(parts, "/")
    f.text:SetText(WHITEC .. #parts .. (#parts == 1 and " gathered spot" or " gathered spots") .. "|r" ..
      (house and ", your auction house" or "") .. (profs ~= "" and ", your professions" or "") .. "." .. errNote)
    showSteps(f, true)
    f.box:Show()
    f.box:SetText(f.code)
    f.box:SetCursorPosition(0)
    f.box:SetFocus()
    f.box:HighlightText()
    f.all:Hide()
  end
  f:Show()
  f:Raise()
end
function HOME.uploadCode(all) showCode(all) end
-- Sync (12/17/2026): WoW only writes MarginScanner.lua on a reload or logout, so Sync reloads the UI; the site reads the
-- file by itself (Chrome and Edge). Only ever from your click, and never in combat (it says so instead).
function HOME.sync()
  if InCombatLockdown and InCombatLockdown() then
    say("Sync reloads your UI, so it waits for you: click it again once you're out of combat.")
    return
  end
  pcall(HOME.saveSync)
  if ns.MarginUI and ns.MarginUI.used then pcall(ns.MarginUI.used, "sync") end
  if ReloadUI then ReloadUI() end
end

function HOME.tiles() return tiles end   -- for tests

function HOME.pickHouse()
  picking = true
  frame = frame or build()
  if not frame:IsShown() then frame:Show() end
  HOME.refresh()
end

function HOME.prebuild() frame = frame or build() end
function HOME.toggle()
  if ns.MarginUI and ns.MarginUI.used then ns.MarginUI.used("home") end
  frame = frame or build()
  if frame:IsShown() then frame:Hide() else frame:Show() HOME.refresh() end
end

-- Data the tiles show changed: redraw once (several events in a row make one redraw, a tenth of a second later).
local homeEv, pending = CreateFrame("Frame"), false
for _, e in ipairs({ "ZONE_CHANGED_NEW_AREA", "BAG_UPDATE_DELAYED", "PLAYER_MONEY" }) do pcall(homeEv.RegisterEvent, homeEv, e) end
homeEv:SetScript("OnEvent", function()
  if pending or not (frame and frame:IsShown()) then return end
  if C_Timer and C_Timer.After then
    pending = true
    C_Timer.After(0.1, function() pending = false HOME.refresh() end)
  else
    HOME.refresh()
  end
end)
