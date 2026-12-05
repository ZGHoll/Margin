-- Margin Tools: the minimap button. Left-click opens the home screen, right-click the gold window; drag it round
-- the minimap's edge. /margin minimap off hides it (or the switch in the home screen's Settings). No libraries:
-- minimap button collectors (MinimapButtonButton and the like) can still pick it up, as it's a named minimap child.

local MM = {}
MarginMinimap = MM

local ICON = "Interface\\AddOns\\MarginScanner\\Media\\Icon"
local button

local function db() return MarginScannerDB and MarginScannerDB.gold end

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
  b:SetScript("OnClick", function(_, which)
    if which == "RightButton" then
      SlashCmdList.MARGINSCANNER("gold")
    elseif MarginHome then
      MarginHome.toggle()
    end
  end)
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
  b:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:AddLine("Margin Tools", MarginUI.rgb("gold"))
    GameTooltip:AddLine("Left-click: home screen", 1, 1, 1)
    GameTooltip:AddLine("Right-click: gold per hour window", 1, 1, 1)
    GameTooltip:AddLine("Drag to move · /margin minimap off to hide", MarginUI.rgb("grey"))
    GameTooltip:Show()
  end)
  b:SetScript("OnLeave", function() GameTooltip:Hide() end)
  return b
end

function MM.refresh()
  local d = db()
  if not Minimap then return end
  local show = not (d and d.minimap == false)
  if show then
    button = button or build()
    place()
    button:Show()
  elseif button then
    button:Hide()
  end
end

function MM.command(rest)
  local v = (rest or ""):lower():match("^(%S*)")
  local d = db()
  if d and (v == "on" or v == "off") then d.minimap = v == "on" end
  MM.refresh()
  DEFAULT_CHAT_FRAME:AddMessage((MarginUI.S.gold .. "Margin Tools|r: minimap button ") ..
    ((d and d.minimap == false) and "OFF" or "ON") .. ". /margin minimap on|off")
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:SetScript("OnEvent", function()
  -- After MarginGold has set up its saved settings.
  if C_Timer and C_Timer.After then C_Timer.After(0, MM.refresh) else MM.refresh() end
end)
