-- Margin Tools: Report a bug (Zach, 12/23/2026). A small window with Margin's Discord to copy (addons can't open links)
-- and a short summary for the post: version, prices, level, class, market, what's turned off, Margin's own errors.
-- Never a character name or gold. Opened from the bottom of Settings, or /margin bug.
MarginReport = MarginReport or {}
local MR = MarginReport
local HB, K = MarginHub, MarginHubRaid and MarginHubRaid.kit
MR.LINK = "margintools.app/discord"
local ERRORS, PER_LINE, LINE_H = 3, 56, 16   -- the newest errors shown; letters that fit a line of the box, on the safe side

local function meta(key)
  local get = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
  return get and get("MarginScanner", key) or ""
end

function MR.summary()
  local out = {}
  local version = tostring(meta("Version"))
  local y, m, d = tostring(MarginPrices and MarginPrices.date or ""):match("^(%d+)-(%d+)-(%d+)")
  out[1] = "Margin Tools " .. version .. (y and (" \194\183 prices " .. m .. "/" .. d .. "/" .. y) or "")
  local who = {}
  local level, class = UnitLevel and UnitLevel("player"), UnitClass and UnitClass("player")
  if level and class then who[1] = "Level " .. level .. " " .. class end
  local label = MarginScannerDB and MarginScannerDB.gold and MarginScannerDB.gold.house and MarginGold.houseLabel and MarginGold.houseLabel()
  who[#who + 1] = label and tostring(label):gsub(" %(.-%)$", "") or "No auction house picked"
  out[2] = table.concat(who, " \194\183 ")
  local off = {}
  for _, f in ipairs(MarginUI.FEATURES or {}) do if not MarginUI.on(f[1]) then off[#off + 1] = f[2] end end
  out[3] = "Turned off: " .. (#off > 0 and table.concat(off, ", ") or "nothing")
  local list, week = {}, time() - 7 * 86400
  for _, e in ipairs(MarginErrors and MarginErrors.list() or {}) do if (e.t or 0) >= week then list[#list + 1] = e end end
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
  MarginUI.onTheme(function()
    b.edge:SetColorTexture(MarginUI.rgb("btnHot", 1))
    b.hole:SetColorTexture(MarginUI.rgb("navy", 1))
  end)
  local e = CreateFrame("EditBox", nil, b)
  e:SetMultiLine(true)
  e:SetAutoFocus(false)
  e:SetFontObject(ChatFontNormal or GameFontHighlight)
  if MARGIN_TEXT_FONT then e:SetFont(MARGIN_TEXT_FONT, 12, "") end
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
