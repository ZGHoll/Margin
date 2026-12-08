-- Margin Tools: Sticky note (1.7.21). A small note on your screen in your Margin theme's colours: type anything (what to
-- buy, a route, a reminder), drag it by its title, resize it from the corner. It stays up, across reloads and
-- logins, until you close it with its x. Escape doesn't close it. /margin note opens it again with your text.
-- /margin note <text> adds a line. The text, spot and size are kept for every character.
local MN = {}
MarginNote = MN

local W, H = 200, 140
local function gdb() return MarginGold and MarginGold.db and MarginGold.db() end
local function store()
  local d = gdb()
  if not d then return nil end
  d.note = type(d.note) == "table" and d.note or { text = "", open = false }
  return d.note
end

local win
local function save()
  local n = store()
  if not (n and win) then return end
  n.text = win.edit:GetText() or ""
end

local function build()
  local f = CreateFrame("Frame", "MarginToolsNote", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
  local n = store() or {}
  f:SetSize(tonumber(n.w) or W, tonumber(n.h) or H)
  f:SetPoint("CENTER", UIParent, "CENTER", 260, 120)
  f:SetFrameStrata("MEDIUM")
  f:SetToplevel(true)
  f:SetClampedToScreen(true)
  f:EnableMouse(true)
  f:SetMovable(true)
  f:SetResizable(true)
  if f.SetResizeBounds then f:SetResizeBounds(140, 80, 600, 600)
  elseif f.SetMinResize then f:SetMinResize(140, 80) f:SetMaxResize(600, 600) end
  if f.SetBackdrop then
    f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
    f:SetBackdropColor(MarginUI.rgb("navy", 0.95))
    f:SetBackdropBorderColor(MarginUI.rgb("gold", 0.9))
  end
  if MarginUI.round then MarginUI.round(f, 6) end
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", f.StartMoving)
  f:SetScript("OnDragStop", f.StopMovingOrSizing)
  f:HookScript("OnHide", f.StopMovingOrSizing)
  if MarginUI.place then MarginUI.place(f, "note") end

  -- Margin's title style in the theme's gold; the note's colours all come from the theme (MarginUI), so it
  -- matches Margin, Graphite and the rest
  f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  f.title:SetText("STICKY NOTE")
  if MarginUI.titleBand then f.band = MarginUI.titleBand(f, f.title, 10, 11) else f.title:SetPoint("TOPLEFT", 10, -7) end
  f.title:SetTextColor(MarginUI.rgb("gold"))
  f.close = MarginUI.close(f, function() MN.close() end)
  if f.close then f.close:ClearAllPoints() f.close:SetPoint("TOPRIGHT", -4, -4) end

  -- the text: scrolls when it's longer than the note; click anywhere in the note to type
  local sf = CreateFrame("ScrollFrame", nil, f, "UIPanelScrollFrameTemplate")
  sf:SetPoint("TOPLEFT", 8, -26)
  sf:SetPoint("BOTTOMRIGHT", -24, 10)
  local e = CreateFrame("EditBox", nil, sf)
  e:SetMultiLine(true)
  e:SetAutoFocus(false)
  e:SetFontObject(ChatFontNormal or GameFontHighlightSmall)
  e:SetTextColor(1, 1, 1)   -- what you type: white
  e:SetWidth((f:GetWidth() or W) - 34)
  e:SetMaxLetters(4000)
  e:SetText(n.text or "")
  e:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)   -- Escape stops typing; the note stays
  e:SetScript("OnTextChanged", function(_, user) if user then save() end end)
  e:SetScript("OnEditFocusLost", save)
  sf:SetScrollChild(e)
  f.scroll, f.edit = sf, e
  f:SetScript("OnMouseDown", function() e:SetFocus() end)
  sf:EnableMouse(true)
  sf:SetScript("OnMouseDown", function() e:SetFocus() e:SetCursorPosition(#(e:GetText() or "")) end)
  local bar = sf.ScrollBar or (sf.GetName and sf:GetName() and _G[sf:GetName() .. "ScrollBar"])
  if type(bar) == "table" and bar.SetAlpha then bar:SetAlpha(0.6) end

  -- resize from the bottom corner
  local grip = CreateFrame("Button", nil, f)
  grip:SetSize(12, 12)
  grip:SetPoint("BOTTOMRIGHT", -1, 1)
  grip:SetFrameLevel(f:GetFrameLevel() + 5)
  grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
  grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
  grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
  local function sized()
    local s = store()
    if s then s.w, s.h = math.floor((f:GetWidth() or W) + 0.5), math.floor((f:GetHeight() or H) + 0.5) end
  end
  grip:SetScript("OnMouseDown", function() MarginUI.startSizing(f, "BOTTOMRIGHT", sized) end)
  grip:SetScript("OnMouseUp", function() if f.stopSizing then f.stopSizing() end end)
  f:SetScript("OnSizeChanged", function(self, w)
    local ew = math.floor(math.max(60, (w or W) - 34))
    if ew ~= self.editW then self.editW = ew self.edit:SetWidth(ew) end   -- re-wrap only when the width changes
  end)
  f.grip = grip
  if MarginGold and MarginGold.scale then f:SetScale(MarginGold.scale()) end
  f:Hide()
  return f
end

function MN.open()
  win = win or build()
  local n = store()
  if n then n.open = true end
  win:Show()
  return win
end

function MN.close()
  save()
  local n = store()
  if n then n.open = false end
  if win then win:Hide() end
end

function MN.toggle() if win and win:IsShown() then MN.close() else MN.open() end end

-- /margin note: open (or close) it. /margin note <text>: add a line and open it.
function MN.command(rest)
  rest = (rest or ""):gsub("^%s+", ""):gsub("%s+$", "")
  if rest == "" then MN.toggle() return end
  local f = MN.open()
  local t = f.edit:GetText() or ""
  f.edit:SetText((t ~= "" and (t:gsub("\n+$", "") .. "\n") or "") .. rest)
  save()
end

if MarginCommands then
  MarginCommands.note = { run = MN.command, help = { "/margin note [text]", "a sticky note that stays on screen until you close it" } }
end

-- Open again after a reload or login if it was up.
local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:SetScript("OnEvent", function()
  local n = store()
  if n and n.open then MN.open() end
end)

-- for tests
function MN.window() return win end
