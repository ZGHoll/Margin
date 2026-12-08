-- Margin Tools: the minimap button. Left-click opens the home screen, right-click the gold window; drag it round
-- the minimap's edge. /margin minimap off hides it (or the switch in the home screen's Settings). No libraries:
-- minimap button collectors (MinimapButtonButton and the like) can still pick it up, as it's a named minimap child.

local MM = {}
MarginMinimap = MM

local ICON = "Interface\\AddOns\\MarginScanner\\Media\\Icon"
local button

local function db() return MarginScannerDB and MarginScannerDB.gold end

-- What right-click and Shift+right-click open (Settings > General > Minimap right-click, Minimap Shift+right-click).
-- Left-click is always the home screen.
MM.RIGHT = {
  { "gold", "Gold per hour", function() SlashCmdList.MARGINSCANNER("gold") end },
  { "de", "Disenchant queue", function() if MarginDEQueue then MarginDEQueue.toggle() end end },
  { "settings", "Settings", function() if MarginSettings then MarginSettings.toggle() end end },
  { "ledger", "Gold ledger", function() if MarginLedger then MarginLedger.toggle() end end },
  { "shop", "Shopping list", function() if MarginShop then MarginShop.open() end end },
  { "cds", "Cooldowns", function() SlashCmdList.MARGINSCANNER("cd") end },
  { "tracker", "Dungeon tracker", function() SlashCmdList.MARGINSCANNER("tracker") end },
  { "note", "Sticky note", function() if MarginNote then MarginNote.toggle() end end },
  { "none", "Nothing", function() end },
}
-- slot "shift": Shift+right-click (saved as minimapShiftRight, Sticky note unless you pick another)
local SLOT = { right = { key = "minimapRight", default = "gold" }, shift = { key = "minimapShiftRight", default = "note" } }
function MM.rightChoice(slot)
  local sl = SLOT[slot or "right"] or SLOT.right
  local want = db() and db()[sl.key] or sl.default
  for _, o in ipairs(MM.RIGHT) do if o[1] == want then return o end end
  for _, o in ipairs(MM.RIGHT) do if o[1] == sl.default then return o end end
  return MM.RIGHT[1]
end
-- Settings' chip: a click moves to the next choice, a right-click back to the one before.
function MM.cycleRight(step, slot)
  local d = db()
  if not d then return end
  local sl = SLOT[slot or "right"] or SLOT.right
  local cur, n = MM.rightChoice(slot), #MM.RIGHT
  for i, o in ipairs(MM.RIGHT) do
    if o == cur then d[sl.key] = MM.RIGHT[((i - 1 + (step or 1)) % n) + 1][1] break end
  end
  if d[sl.key] == sl.default then d[sl.key] = nil end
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
  b:SetScript("OnClick", function(_, which)
    if which == "RightButton" then
      pcall(MM.rightChoice((IsShiftKeyDown and IsShiftKeyDown()) and "shift" or "right")[3])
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
    local r = MM.rightChoice()
    GameTooltip:AddLine("Right-click: " .. (r[1] == "none" and "nothing (Settings > Minimap right-click)" or r[2]:lower()), 1, 1, 1)
    local sr = MM.rightChoice("shift")
    if sr[1] ~= "none" then GameTooltip:AddLine("Shift+right-click: " .. sr[2]:lower(), 1, 1, 1) end
    local n, w = MarginMail and MarginMail.waiting and MarginMail.waiting()
    if n and n > 0 then GameTooltip:AddLine(MM.mailText(n, w), 1, 1, 1) end
    GameTooltip:AddLine("Drag to move · /margin minimap off to hide", MarginUI.rgb("grey"))
    GameTooltip:Show()
  end)
  b:SetScript("OnLeave", function() GameTooltip:Hide() end)
  return b
end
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
  DEFAULT_CHAT_FRAME:AddMessage((MarginUI.S.gold .. "Margin Tools|r: minimap button ") ..
    ((d and d.minimap == false) and "OFF" or "ON") .. ". /margin minimap on|off")
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:SetScript("OnEvent", function()
  -- After MarginGold has set up its saved settings.
  if C_Timer and C_Timer.After then C_Timer.After(0, MM.refresh) else MM.refresh() end
end)
