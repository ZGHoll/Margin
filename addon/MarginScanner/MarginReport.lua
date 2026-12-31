-- Margin Tools: Report a bug (Zach, 12/23/2026). A small window with Margin's Discord to copy (addons can't open links)
-- and a short summary for the post: version, prices, level, class, market, what's turned off, Margin's own errors.
-- Never a character name or gold. Opened from the bottom of Settings, or /margin bug. And the auction house timer's times.
local ns = select(2, ...)   -- Margin Tools' own table: what the files share, so none of it is global
ns.MarginReport = ns.MarginReport or {}
local MR = ns.MarginReport
local HB, K = ns.MarginHub, ns.MarginHubRaid and ns.MarginHubRaid.kit
MR.LINK = "margintools.app/discord"
local ERRORS, PER_LINE, LINE_H = 3, 56, 16   -- the newest errors shown; letters that fit a line of the box, on the safe side

local function meta(key)
  local get = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
  return get and get("MarginScanner", key) or ""
end

function MR.summary()
  local out = {}
  local version = tostring(meta("Version"))
  local y, m, d = tostring(ns.MarginPrices and ns.MarginPrices.date or ""):match("^(%d+)-(%d+)-(%d+)")
  out[1] = "Margin Tools " .. version .. (y and (" \194\183 prices " .. m .. "/" .. d .. "/" .. y) or "")
  local who = {}
  local level, class = UnitLevel and UnitLevel("player"), UnitClass and UnitClass("player")
  if level and class then who[1] = "Level " .. level .. " " .. class end
  local label = MarginScannerDB and MarginScannerDB.gold and MarginScannerDB.gold.house and ns.MarginGold.houseShort()
  who[#who + 1] = label or "No auction house picked"
  out[2] = table.concat(who, " \194\183 ")
  local off = {}
  for _, f in ipairs(ns.MarginUI.FEATURES or {}) do if not ns.MarginUI.on(f[1]) then off[#off + 1] = f[2] end end
  out[3] = "Turned off: " .. (#off > 0 and table.concat(off, ", ") or "nothing")
  local list, week = {}, time() - 7 * 86400
  for _, e in ipairs(ns.MarginErrors and ns.MarginErrors.list() or {}) do if (e.t or 0) >= week then list[#list + 1] = e end end
  table.sort(list, function(a, b) return a.t > b.t end)
  out[4] = "Margin errors: " .. (#list == 0 and "none" or #list .. " this week")
  for i = 1, math.min(ERRORS, #list) do
    local e = list[i]
    out[#out + 1] = e.n .. "x in " .. e.v .. ": " .. e.msg
  end
  return table.concat(out, "\n")
end

local function lines(s)
  local n = 0
  for l in (s .. "\n"):gmatch("(.-)\n") do n = n + math.max(1, math.ceil(#l / PER_LINE)) end
  return n
end

-- An edit box that's only there to be copied: a click selects all of it, and typing over it puts the text back.
local function copyOnly(e, get)
  e:SetScript("OnTextChanged", function(self, user) if user then self:SetText(get()) self:HighlightText() end end)
  e:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)
  e:SetScript("OnEditFocusLost", function(self) self:HighlightText(0, 0) end)
  e:SetScript("OnMouseUp", function(self) self:SetFocus() self:HighlightText() end)
end

local win
local function build()
  local f = K.window("REPORT A BUG", 240)
  local function step(y, words, hint)
    local a = K.text(f, 12, "white")
    a:SetPoint("TOPLEFT", 13, -y)
    a:SetText(words)
    local b = K.text(f, 11, "grey", "RIGHT")
    b:SetPoint("TOPRIGHT", -13, -y)
    b:SetText(hint)
  end
  step(38, "1. Open Margin's Discord in your browser", "Ctrl+C to copy")
  f.box = K.field(f, 56)
  copyOnly(f.box, function() return MR.LINK end)
  step(96, "2. Paste this into your post in #bug-reports", "Click, then Ctrl+C")
  local b = CreateFrame("Frame", nil, f)
  b:SetPoint("TOPLEFT", 12, -114)
  b:SetPoint("TOPRIGHT", -12, -114)
  b:SetHeight(80)
  b:EnableMouse(true)
  b.edge = b:CreateTexture(nil, "BACKGROUND")
  b.edge:SetAllPoints()
  b.hole = b:CreateTexture(nil, "BORDER")
  b.hole:SetPoint("TOPLEFT", 1, -1)
  b.hole:SetPoint("BOTTOMRIGHT", -1, 1)
  ns.MarginUI.onTheme(function()
    b.edge:SetColorTexture(ns.MarginUI.rgb("btnHot", 1))
    b.hole:SetColorTexture(ns.MarginUI.rgb("navy", 1))
  end)
  local e = CreateFrame("EditBox", nil, b)
  e:SetMultiLine(true)
  e:SetAutoFocus(false)
  e:SetFontObject(ChatFontNormal or GameFontHighlight)
  if ns.MARGIN_TEXT_FONT then e:SetFont(ns.MARGIN_TEXT_FONT, 12, "") end
  e:SetWidth(K.W - 24 - 16)
  e:SetPoint("TOPLEFT", 8, -8)
  copyOnly(e, function() return f.said end)
  e:SetScript("OnEscapePressed", function() f:Hide() end)
  b:SetScript("OnMouseDown", function() e:SetFocus() e:HighlightText() end)
  f.panel, f.text = b, e
  f.note = K.text(f, 11, "grey")
  f.note:SetPoint("TOPLEFT", b, "BOTTOMLEFT", 1, -9)
  f.note:SetText("Then add what happened. Your character's name and gold aren't in it.")
  return f
end

function MR.open()
  if not (HB and K) then return end
  win = win or build()
  win.said = MR.summary()
  win.text:SetText(win.said)
  win.text:SetCursorPosition(0)
  local h = lines(win.said) * LINE_H + 16
  win.panel:SetHeight(h)
  win:SetHeight(114 + h + 34)
  win.box:SetText(MR.LINK)
  win.box:SetCursorPosition(0)
  K.show(win)
  win.box:SetFocus()
  win.box:HighlightText()
  return win
end
MR.window = function() return win end

-- ---------------------------------------------------------------- the auction house timer's times, to paste in Discord
-- For testers (Zach, 12/27/2026: "How can a tester provide the input?"): their saved file has names, mail and gold in it, so
-- it's never the thing to send. This has item names, times and which addon asked for something in between; nothing else.
-- /margin ah timer copy, and by itself when the timer is turned off.
local KINDS = { { "Buy", "bought" }, { "Sell", "posted" }, { "Cancel", "canceled" } }
local TIMESH = 12   -- lines the box shows; the rest scrolls
local function saved()
  local d = ns.MarginGold and ns.MarginGold.db and ns.MarginGold.db()
  return d and type(d.ahTimes) == "table" and d.ahTimes or {}
end
function MR.times()
  local list, out = saved(), {}
  if #list == 0 then return nil end
  local head = { "Margin timer", tostring(meta("Version")) }
  if MarginScannerDB and MarginScannerDB.gold and MarginScannerDB.gold.house then head[#head + 1] = ns.MarginGold.houseShort() end
  out[1] = table.concat(head, " \194\183 ")
  local _, home, world
  if GetNetStats then _, _, home, world = GetNetStats() end
  local fps = GetFramerate and GetFramerate()
  if home and world and fps then out[2] = string.format("Latency %.0f ms home, %.0f ms world \194\183 %.0f fps", home, world, fps) end
  for _, k in ipairs(KINDS) do
    local t, none = {}, 0
    for _, l in ipairs(list) do
      if l:find("^%S+ %S+ " .. k[1] .. " ") then
        local s = tonumber(l:match(k[2] .. " (%d+%.%d+)s"))
        if s then t[#t + 1] = s else none = none + 1 end
      end
    end
    table.sort(t)
    if #t + none > 0 then
      out[#out + 1] = k[1] .. " " .. (#t + none) .. ": " .. (#t > 1 and string.format("usually %.2fs, slowest %.2fs", t[math.ceil(#t / 2)], t[#t]) or t[1] and string.format("%.2fs", t[1]) or "none answered")
        .. (#t > 0 and none > 0 and (", " .. none .. " without an answer") or "")
    end
  end
  out[#out + 1] = ""
  for _, l in ipairs(list) do out[#out + 1] = (l:gsub("|", "")) end
  return table.concat(out, "\n")
end

local slow
local function buildTimes()
  local f = K.window("AUCTION HOUSE TIMES", 240)
  f:SetParent(UIParent)   -- (at the auction house, with Margin's own window closed)
  f:SetFrameStrata("FULLSCREEN_DIALOG")
  f:ClearAllPoints()
  f:SetPoint("CENTER", UIParent, "CENTER", 0, 60)
  local b = CreateFrame("Frame", nil, f)
  b:SetPoint("TOPLEFT", 12, -36)
  b:SetPoint("TOPRIGHT", -12, -36)
  b:EnableMouse(true)
  b.edge = b:CreateTexture(nil, "BACKGROUND")
  b.edge:SetAllPoints()
  b.hole = b:CreateTexture(nil, "BORDER")
  b.hole:SetPoint("TOPLEFT", 1, -1)
  b.hole:SetPoint("BOTTOMRIGHT", -1, 1)
  ns.MarginUI.onTheme(function()
    b.edge:SetColorTexture(ns.MarginUI.rgb("btnHot", 1))
    b.hole:SetColorTexture(ns.MarginUI.rgb("navy", 1))
  end)
  local sf = CreateFrame("ScrollFrame", nil, b)
  sf:SetPoint("TOPLEFT", 8, -8)
  sf:SetPoint("BOTTOMRIGHT", -8, 8)
  local e = CreateFrame("EditBox", nil, sf)
  e:SetMultiLine(true)
  e:SetAutoFocus(false)
  e:SetFontObject(ChatFontNormal or GameFontHighlight)
  if ns.MARGIN_TEXT_FONT then e:SetFont(ns.MARGIN_TEXT_FONT, 12, "") end
  e:SetWidth(K.W - 24 - 16)
  sf:SetScrollChild(e)
  copyOnly(e, function() return f.said end)
  e:SetScript("OnEscapePressed", function() f:Hide() end)
  b:SetScript("OnMouseDown", function() e:SetFocus() e:HighlightText() end)
  f.at = 0
  local function wheel(_, d)
    f.at = math.max(0, math.min(f.at - d * LINE_H * 3, sf:GetVerticalScrollRange() or 0))
    sf:SetVerticalScroll(f.at)
  end
  for _, x in ipairs({ b, e }) do x:EnableMouseWheel(true) x:SetScript("OnMouseWheel", wheel) end
  f.panel, f.scroll, f.text = b, sf, e
  f.note = K.text(f, 12, "grey")
  f.note:SetPoint("TOPLEFT", b, "BOTTOMLEFT", 1, -10)
  f.note:SetPoint("RIGHT", f, "RIGHT", -13, 0)
  f.note:SetWordWrap(true)
  f.note:SetText("Press Ctrl+C, then paste it in Margin's Discord.\nIt has item names, times and addon names. Not your name or gold.")
  return f
end
MR.timesWindow = function() return slow end
function MR.openTimes()
  if not (HB and K) then return end
  local t = MR.times()
  if not t then
    DEFAULT_CHAT_FRAME:AddMessage(ns.MarginUI.S.gold .. "Margin Tools|r: no times yet. Turn it on with /margin ah timer, then buy, post or cancel at the auction house.")
    return
  end
  slow = slow or buildTimes()
  slow:SetScale(ns.MarginGold.scale and ns.MarginGold.scale() or 1)
  slow.said = t
  slow.text:SetText(t)
  slow.text:SetCursorPosition(0)
  slow.at = 0
  slow.scroll:SetVerticalScroll(0)
  local h = math.min(TIMESH, lines(t)) * LINE_H + 16
  slow.panel:SetHeight(h)
  slow:SetHeight(36 + h + 10 + 32 + 12)
  K.show(slow)
  slow.text:SetFocus()
  slow.text:HighlightText()
  return slow
end

-- Margin Tools: Cultivate reads these by their old global names (it's its own download, so an older one can meet a newer Margin Tools). Only there with Cultivate installed.
if C_AddOns and C_AddOns.DoesAddOnExist and C_AddOns.DoesAddOnExist("MarginCultivate") then
  for _, name in ipairs({ "MarginCommands", "MarginGold", "MarginRoute", "MarginRouteNodes", "MarginRoutes", "MarginSettings", "MarginSparkle" }) do _G[name] = ns[name] end
end
