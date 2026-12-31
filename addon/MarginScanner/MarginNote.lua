-- Margin Tools: Sticky note (1.7.21). A small note on your screen in your Margin theme's colours: type anything (what to
-- buy, a route, a reminder), drag it by its title, resize it from the corner. It stays up, across reloads and
-- logins, until you close it with its x. Escape doesn't close it. /margin note opens it again with your text.
-- /margin note <text> adds a line. The text, spot and size are kept for every character.
local ns = select(2, ...)   -- Margin Tools' own table: what the files share, so none of it is global
local MN = {}
ns.MarginNote = MN

local W, H = 200, 140
local function gdb() return ns.MarginGold and ns.MarginGold.db and ns.MarginGold.db() end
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
  if ns.MarginUI.overHome then ns.MarginUI.overHome(f, "MEDIUM") end
  f:SetToplevel(true)
  f:SetClampedToScreen(true)
  f:EnableMouse(true)
  f:SetMovable(true)
  f:SetResizable(true)
  if f.SetResizeBounds then f:SetResizeBounds(140, 80, 600, 600)
  elseif f.SetMinResize then f:SetMinResize(140, 80) f:SetMaxResize(600, 600) end
  if f.SetBackdrop then
    f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
    f:SetBackdropColor(ns.MarginUI.rgb("navy", 1))
    f:SetBackdropBorderColor(ns.MarginUI.rgb("line", 1))
  end
  if ns.MarginUI.round then ns.MarginUI.round(f, 6) end
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", f.StartMoving)
  f:SetScript("OnDragStop", f.StopMovingOrSizing)
  f:HookScript("OnHide", f.StopMovingOrSizing)
  if ns.MarginUI.place then ns.MarginUI.place(f, "note") end

  -- Margin's title style in the theme's gold; the note's colours all come from the theme (MarginUI), so it
  -- matches Margin, Graphite and the rest
  f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  f.title:SetText("STICKY NOTE")
  if ns.MarginUI.titleBand then f.band = ns.MarginUI.titleBand(f, f.title, 10, 11) else f.title:SetPoint("TOPLEFT", 10, -7) end
  f.title:SetTextColor(ns.MarginUI.rgb("gold"))
  f.close = ns.MarginUI.close(f, function() MN.close() end)
  if f.close then f.close:ClearAllPoints() f.close:SetPoint("TOPRIGHT", -4, -3) end

  -- the text: scrolls when it's longer than the note; click anywhere in the note to type
  -- (no scroll bar: it drew as grey boxes; the mouse wheel scrolls, and typing keeps the cursor in view)
  local sf = CreateFrame("ScrollFrame", nil, f)
  sf:SetPoint("TOPLEFT", 10, -28)
  sf:SetPoint("BOTTOMRIGHT", -10, 12)
  local e = CreateFrame("EditBox", nil, sf)
  e:SetMultiLine(true)
  e:SetAutoFocus(false)
  e:SetFontObject(ChatFontNormal or GameFontHighlightSmall)
  e:SetTextColor(1, 1, 1)   -- what you type: white
  e:SetWidth((f:GetWidth() or W) - 20)
  e:SetMaxLetters(4000)
  e:SetText(n.text or "")
  e:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)   -- Escape stops typing; the note stays
  e:SetScript("OnTextChanged", function(_, user) if user then save() end end)
  e:SetScript("OnEditFocusLost", save)
  e:SetScript("OnCursorChanged", function(_, _, y, _, h)   -- keep the line you're typing on in view
    y = -(y or 0)
    local top, view = sf:GetVerticalScroll() or 0, sf:GetHeight() or 0
    if y < top then sf:SetVerticalScroll(y)
    elseif y + (h or 0) > top + view then sf:SetVerticalScroll(y + (h or 0) - view) end
  end)
  sf:SetScrollChild(e)
  sf:EnableMouseWheel(true)
  sf:SetScript("OnMouseWheel", function(self, delta)
    local max = self:GetVerticalScrollRange() or 0
    self:SetVerticalScroll(math.max(0, math.min(max, (self:GetVerticalScroll() or 0) - delta * 20)))
  end)
  f.scroll, f.edit = sf, e
  f:SetScript("OnMouseDown", function() e:SetFocus() end)
  sf:EnableMouse(true)
  sf:SetScript("OnMouseDown", function() e:SetFocus() e:SetCursorPosition(#(e:GetText() or "")) end)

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
  grip:SetScript("OnMouseDown", function() ns.MarginUI.startSizing(f, "BOTTOMRIGHT", sized) end)
  grip:SetScript("OnMouseUp", function() if f.stopSizing then f.stopSizing() end end)
  f:HookScript("OnSizeChanged", function(self, w)   -- (hooked: the light on its top edge follows the size too)
    local ew = math.floor(math.max(60, (w or W) - 20))
    if ew ~= self.editW then self.editW = ew self.edit:SetWidth(ew) end   -- re-wrap only when the width changes
  end)
  f.grip = grip
  if ns.MarginGold and ns.MarginGold.scale then f:SetScale(ns.MarginGold.scale()) end
  if ns.MarginUI.escapable then ns.MarginUI.escapable(f) end   -- Esc closes it, like every Margin window you open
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

function MN.toggle() if ns.MarginUI and ns.MarginUI.used then ns.MarginUI.used("note") end if win and ns.MarginUI and ns.MarginUI.surface and ns.MarginUI.surface(win) then return end if win and win:IsShown() then MN.close() else MN.open() end end

-- /margin note: open (or close) it. /margin note <text>: add a line and open it.
function MN.command(rest)
  rest = (rest or ""):gsub("^%s+", ""):gsub("%s+$", "")
  if rest == "" then MN.toggle() return end
  local f = MN.open()
  local t = f.edit:GetText() or ""
  f.edit:SetText((t ~= "" and (t:gsub("\n+$", "") .. "\n") or "") .. rest)
  save()
end

if ns.MarginCommands then
  ns.MarginCommands.note = { run = MN.command, help = { "/margin note [text]", "a sticky note that stays on screen until you close it" } }
end

-- Open again after a reload or login if it was up.
local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:SetScript("OnEvent", function()
  if ns.MarginUI.on and not ns.MarginUI.on("note") then return end   -- Settings > Features (1.9)
  local n = store()
  if n and n.open then MN.open() end
end)

-- for tests
function MN.window() return win end
