-- Margin Tools: the minimap button. Left-click opens the home screen, right-click a menu of Margin's windows; drag it round
-- the minimap's edge. /margin minimap off hides it (or the switch in the home screen's Settings). No libraries:
-- minimap button collectors (MinimapButtonButton and the like) can still pick it up, as it's a named minimap child.

local ns = select(2, ...)   -- Margin Tools' own table: what the files share, so none of it is global
local MM = {}
ns.MarginMinimap = MM

local ICON = "Interface\\AddOns\\MarginScanner\\Media\\Icon"
local button

local function db() return MarginScannerDB and MarginScannerDB.gold end

-- Right-click (1.9, 12/18/2026): a small menu of Margin's windows, in Margin's look, so everything is one click away
-- instead of set up ahead (it replaces the two "Minimap right-click" settings). Shift+right-click opens the sticky
-- note, as before. Left-click is always the home screen.
local function home() if ns.MarginHome and not (MarginToolsHome and MarginToolsHome:IsShown()) then ns.MarginHome.toggle() end end
MM.MENU = {
  { "Home", function() if ns.MarginHome then ns.MarginHome.toggle() end end, "click" },
  { "Gold per hour", function() SlashCmdList.MARGINSCANNER("gold") end, nil, "gold" },
  { "Routes", function() home() if ns.MarginItems then ns.MarginItems.showRoutes() end end, nil, "gather" },
  { "Shopping list", function() if ns.MarginShop then ns.MarginShop.open() end end, nil, "ah" },
  { "Disenchant", function() if ns.MarginDEQueue then ns.MarginDEQueue.toggle() end end, nil, "de" },
  false,   -- a line
  { "Sync with the site", function() if ns.MarginHome and ns.MarginHome.sync then ns.MarginHome.sync() end end, "reloads" },
  { "Settings", function() if ns.MarginSettings then ns.MarginSettings.toggle() end end },
}
local menu
local MW, IH = 190, 22
local function buildMenu()
  local UI = ns.MarginUI
  local f = CreateFrame("Frame", "MarginToolsMinimapMenu", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
  f:SetFrameStrata("FULLSCREEN_DIALOG")
  f:SetClampedToScreen(true)
  f:EnableMouse(true)
  -- the same fill, edge and 6 px corners as Margin's other windows
  local edge = f:CreateTexture(nil, "BACKGROUND")
  edge:SetAllPoints()
  edge:SetColorTexture(UI.rgb("line", 1))
  local bg = f:CreateTexture(nil, "BORDER")
  bg:SetPoint("TOPLEFT", 1, -1)
  bg:SetPoint("BOTTOMRIGHT", -1, 1)
  bg:SetColorTexture(UI.rgb("navy", 1))
  if UI.roundTexture and UI.roundTexture(edge, 6, UI.rgb("line", 1)) then UI.roundTexture(bg, 6, UI.rgb("navy", 1)) end
  f.items = {}
  local y = -5
  for _, m in ipairs(MM.MENU) do
    if m then
      local b = CreateFrame("Button", nil, f)
      b:SetHeight(IH)
      b:SetPoint("TOPLEFT", 5, y)
      b:SetPoint("TOPRIGHT", -5, y)
      b.hot = b:CreateTexture(nil, "ARTWORK")
      b.hot:SetAllPoints()
      b.hot:SetColorTexture(UI.rgb("btnOn", 1))
      b.hot:Hide()
      b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
      if UI.menuFont then UI.menuFont(b.text, 12) end
      b.text:SetPoint("LEFT", 9, 0)
      b.text:SetText(m[1])
      if m[3] then
        b.note = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        if UI.menuFont then UI.menuFont(b.note, 10) end
        b.note:SetTextColor(UI.rgb("grey"))
        b.note:SetPoint("RIGHT", -8, 0)
        b.note:SetText(m[3])
      end
      b:SetScript("OnEnter", function() b.hot:Show() end)
      b:SetScript("OnLeave", function() b.hot:Hide() end)
      b:SetScript("OnClick", function() f:Hide() pcall(m[2]) end)
      f.items[#f.items + 1] = b
      y = y - IH
    else
      local l = f:CreateTexture(nil, "ARTWORK")
      f.sep = l
      l:SetColorTexture(UI.rgb("line", 1))
      l:SetHeight(1)
      l:SetPoint("TOPLEFT", 9, y - 4)
      l:SetPoint("TOPRIGHT", -9, y - 4)
      y = y - 9
    end
  end
  f:SetSize(MW, -y + 5)
  if UI.escapable then UI.escapable(f) end
  -- a click anywhere else closes it (where the game says so)
  pcall(f.RegisterEvent, f, "GLOBAL_MOUSE_DOWN")
  f:SetScript("OnEvent", function(self)
    if self:IsShown() and not (self.IsMouseOver and self:IsMouseOver()) and not (button and button.IsMouseOver and button:IsMouseOver()) then self:Hide() end
  end)
  f:Hide()
  return f
end
-- Only the entries whose part is on (Settings > Features), stacked with no gaps.
local function layMenu(f)
  local y, k = -5, 0
  for _, m in ipairs(MM.MENU) do
    if m then
      k = k + 1
      local b = f.items[k]
      local on = not m[4] or ns.MarginUI.on(m[4])
      b:ClearAllPoints()
      if on then
        b:SetPoint("TOPLEFT", 5, y)
        b:SetPoint("TOPRIGHT", -5, y)
        b:Show()
        y = y - IH
      else
        b:Hide()
      end
    else
      local l = rawget(f, "sep")
      if l then l:ClearAllPoints() l:SetPoint("TOPLEFT", 9, y - 4) l:SetPoint("TOPRIGHT", -9, y - 4) end
      y = y - 9
    end
  end
  f:SetHeight(-y + 5)
end
function MM.menu(anchor)   -- anchor: the addon drawer's entry, when the click came from there
  menu = menu or buildMenu()
  if menu:IsShown() then menu:Hide() return menu end
  layMenu(menu)
  menu:ClearAllPoints()
  if type(anchor) == "table" and anchor.GetLeft then menu:SetPoint("TOPRIGHT", anchor, "BOTTOMLEFT", 0, 0)
  elseif button then menu:SetPoint("TOPRIGHT", button, "BOTTOMLEFT", 6, 6) else menu:SetPoint("CENTER") end
  if menu.SetClampedToScreen then menu:SetClampedToScreen(true) end
  menu:Show()
  if menu.Raise then menu:Raise() end
  return menu
end

local function place()
  if not (button and Minimap) then return end
  local angle = math.rad((db() and db().minimapAngle) or 215)
  local radius = (Minimap:GetWidth() / 2) + 5
  button:ClearAllPoints()
  button:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * radius, math.sin(angle) * radius)
end

local function build()
  local b = CreateFrame("Button", "MarginToolsMinimapButton", Minimap)
  b:SetSize(31, 31)
  b:SetFrameStrata("MEDIUM")
  b:SetFrameLevel(8)
  b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  b:RegisterForDrag("LeftButton")
  b:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
  local bg = b:CreateTexture(nil, "BACKGROUND")
  bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
  bg:SetSize(20, 20)
  bg:SetPoint("CENTER", 0, 1)
  local icon = b:CreateTexture(nil, "ARTWORK")
  icon:SetTexture(ICON)
  icon:SetSize(20, 20)
  icon:SetPoint("CENTER", 0, 1)
  b.icon = icon
  local border = b:CreateTexture(nil, "OVERLAY")
  border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
  border:SetSize(53, 53)
  border:SetPoint("TOPLEFT")
  b:SetScript("OnClick", function(_, which) MM.click(which) end)
  b:SetScript("OnMouseDown", function() icon:SetSize(18, 18) end)
  b:SetScript("OnMouseUp", function() icon:SetSize(20, 20) end)
  -- Drag round the edge of the minimap.
  b:SetScript("OnDragStart", function(self)
    self:SetScript("OnUpdate", function()
      local mx, my = Minimap:GetCenter()
      local scale = Minimap:GetEffectiveScale()
      local cx, cy = GetCursorPosition()
      cx, cy = cx / scale, cy / scale
      local d = db()
      if d then d.minimapAngle = math.deg(math.atan2 and math.atan2(cy - my, cx - mx) or math.atan(cy - my, cx - mx)) end
      place()
    end)
  end)
  b:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil) end)
  b:SetScript("OnEnter", function(self) MM.tip(self, "ANCHOR_LEFT", true) end)
  b:SetScript("OnLeave", function() GameTooltip:Hide() end)
  return b
end
-- What a click does, on the minimap button and on Margin's entry in the game's addon drawer (1.9) alike.
function MM.click(which, anchor)
  if which == "RightButton" then
    if IsShiftKeyDown and IsShiftKeyDown() then
      if ns.MarginNote and ns.MarginUI.on("note") then pcall(ns.MarginNote.toggle) end
    else
      MM.menu(anchor)
    end
  elseif ns.MarginHome then
    ns.MarginHome.toggle()
  end
end
function MM.tip(owner, anchor, onMinimap)
  GameTooltip:SetOwner(owner, anchor or "ANCHOR_LEFT")
  GameTooltip:AddLine("Margin Tools", ns.MarginUI.rgb("gold"))
  GameTooltip:AddLine("Left-click: home screen", 1, 1, 1)
  GameTooltip:AddLine("Right-click: Margin's windows", 1, 1, 1)
  if ns.MarginUI.on("note") then GameTooltip:AddLine("Shift+right-click: sticky note", 1, 1, 1) end
  local n, w
  if ns.MarginMail and ns.MarginMail.waiting then n, w = ns.MarginMail.waiting() end
  if n and n > 0 then GameTooltip:AddLine(MM.mailText(n, w), 1, 1, 1) end
  if onMinimap then GameTooltip:AddLine("Drag to move · /margin minimap off to hide", ns.MarginUI.rgb("grey")) end
  GameTooltip:Show()
end
-- The game's addon drawer by the minimap (the .toc names these three).
function MarginTools_OnAddonCompartmentClick(_, which, entry) pcall(MM.click, which, entry) end
function MarginTools_OnAddonCompartmentEnter(_, entry) if entry then pcall(MM.tip, entry, "ANCHOR_LEFT") end end
function MarginTools_OnAddonCompartmentLeave() GameTooltip:Hide() end

-- "3 auction mails waiting (2 won, 1 sold)"
function MM.mailText(n, w)
  local parts = {}
  if w then
    if (w.won or 0) > 0 then parts[#parts + 1] = w.won .. " won" end
    if (w.sold or 0) > 0 then parts[#parts + 1] = w.sold .. " sold" end
    if (w.back or 0) > 0 then parts[#parts + 1] = w.back .. " back" end
  end
  return "|TInterface\\Minimap\\Tracking\\Mailbox:14:14|t " .. n .. (n == 1 and " auction mail waiting" or " auction mails waiting") ..
    (#parts > 0 and (" (" .. table.concat(parts, ", ") .. ")") or "")
end
function MM.mailBadge() end   -- (no envelope on the button: the count is on the home screen and in the tooltip)

function MM.refresh()
  local d = db()
  if not Minimap then return end
  local show = not (d and d.minimap == false)
  if show then
    button = button or build()
    place()
    button:Show()
    MM.mailBadge()
  elseif button then
    button:Hide()
  end
end

function MM.command(rest)
  local v = (rest or ""):lower():match("^(%S*)")
  local d = db()
  if d and (v == "on" or v == "off") then d.minimap = v == "on" end
  MM.refresh()
  DEFAULT_CHAT_FRAME:AddMessage((ns.MarginUI.S.gold .. "Margin Tools|r: minimap button ") ..
    ((d and d.minimap == false) and "OFF" or "ON") .. ". /margin minimap on|off")
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:SetScript("OnEvent", function()
  -- After MarginGold has set up its saved settings.
  if C_Timer and C_Timer.After then C_Timer.After(0, MM.refresh) else MM.refresh() end
end)
