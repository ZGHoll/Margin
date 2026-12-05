-- Margin Tools: shared pieces for a fast, consistent feel (1.5.1).
--   MarginUI.setText(fs, text)   only touches a font string when its text really changes (no re-measuring)
--   MarginUI.press(button, label) a pressed look on mouse-down, the same on every Margin button (+ optional click sound)
--   MarginUI.pad(frame, px)       a bigger click area around small controls, without changing how they look
--   MarginUI.close(parent)        the one close button every Margin window uses
--   MarginUI.place(frame, key)    windows remember where you put them
--   MarginUI.fade(frame)          a 0.1 s fade-in when a window opens (Settings > General)
--   MarginUI.timed(name, fn, ...) runs fn and adds its time to /margin perf
MarginUI = MarginUI or {}
local UI = MarginUI
local GOLD = { 0.84, 0.70, 0.42 }

local function gdb() return MarginGold and MarginGold.db and MarginGold.db() end

-- ---------------------------------------------------------------- text only when it changes
-- (compares with what the font string shows now, so it stays right even when other code sets the text directly)
function UI.setText(fs, text)
  if not fs then return end
  text = text or ""
  if fs:GetText() == text then return end
  fs:SetText(text)
end

-- ---------------------------------------------------------------- pressed look and click sound
local SOUND = (SOUNDKIT and SOUNDKIT.U_CHAT_SCROLL_BUTTON) or 1115
function UI.click()
  local d = gdb()
  if d and d.clickSound and PlaySound then pcall(PlaySound, SOUND, "SFX") end
end

local pressedBy = setmetatable({}, { __mode = "k" })
-- label: the button's font string (nudged 1 px down-right while pressed); shade: a texture darkened while pressed
function UI.press(b, label, shade)
  if not (b and b.HookScript) or pressedBy[b] then return b end
  pressedBy[b] = { label = label, shade = shade }
  b:HookScript("OnMouseDown", function(self)
    local p = pressedBy[self]
    if p.label then
      local pt, rel, rp, x, y = p.label:GetPoint()
      if pt then p.at = { pt, rel, rp, x or 0, y or 0 } p.label:SetPoint(pt, rel, rp, (x or 0) + 1, (y or 0) - 1) end
    end
    if p.shade and p.shade.SetAlpha then p.shade:SetAlpha(0.75) end
  end)
  b:HookScript("OnMouseUp", function(self)
    local p = pressedBy[self]
    if p.label and p.at then p.label:SetPoint(p.at[1], p.at[2], p.at[3], p.at[4], p.at[5]) p.at = nil end
    if p.shade and p.shade.SetAlpha then p.shade:SetAlpha(1) end
  end)
  b:HookScript("OnClick", UI.click)
  return b
end

-- ---------------------------------------------------------------- bigger click areas
function UI.pad(f, px)
  px = px or 4
  if f and f.SetHitRectInsets then f:SetHitRectInsets(-px, -px, -px, -px) end
  return f
end

-- ---------------------------------------------------------------- one close button
function UI.close(parent, onClick)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(16, 16)
  b:SetPoint("TOPRIGHT", -8, -8)
  b.x = b:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  local font, _, flags = b.x:GetFont()
  if font then b.x:SetFont(font, 13, flags) end
  b.x:SetPoint("CENTER", 0, 0)
  b.x:SetText("x")
  b.x:SetTextColor(GOLD[1], GOLD[2], GOLD[3])
  b:SetScript("OnEnter", function(self) self.x:SetTextColor(1, 1, 1) end)
  b:SetScript("OnLeave", function(self) self.x:SetTextColor(GOLD[1], GOLD[2], GOLD[3]) end)
  b:SetScript("OnClick", onClick or function() parent:Hide() end)
  UI.pad(b, 6)
  UI.press(b, b.x)
  return b
end

-- ---------------------------------------------------------------- remembered positions
-- Saved per window in MarginScannerDB.gold.pos[key] = { point, relativePoint, x, y }.
function UI.place(f, key)
  if not (f and key) then return end
  local d = gdb()
  local p = d and type(d.pos) == "table" and d.pos[key]
  if type(p) == "table" and p[1] then
    f:ClearAllPoints()
    f:SetPoint(p[1], UIParent, p[2] or p[1], tonumber(p[3]) or 0, tonumber(p[4]) or 0)
  end
  f:HookScript("OnDragStop", function(self)
    local dd = gdb()
    if not dd then return end
    local point, _, rel, x, y = self:GetPoint()
    if not point then return end
    dd.pos = type(dd.pos) == "table" and dd.pos or {}
    dd.pos[key] = { point, rel, math.floor((x or 0) + 0.5), math.floor((y or 0) + 0.5) }
  end)
end

-- ---------------------------------------------------------------- fade-in
local fading = {}
local fader = CreateFrame("Frame")
local FADE = 0.1
local function fadeStep(_, dt)
  local any = false
  for f, a in pairs(fading) do
    a = a + dt / FADE
    if a >= 1 then f:SetAlpha(1) fading[f] = nil else f:SetAlpha(a) fading[f] = a any = true end
  end
  if not any then fader:SetScript("OnUpdate", nil) end
end
function UI.fade(f)
  if not (f and f.HookScript) then return end
  f:HookScript("OnShow", function(self)
    local d = gdb()
    if d and d.fade == false then self:SetAlpha(1) return end
    fading[self] = 0
    self:SetAlpha(0)
    fader:SetScript("OnUpdate", fadeStep)
  end)
end

-- ---------------------------------------------------------------- /margin perf
-- Time per part over the last minute (milliseconds), plus Margin's memory. Costs nothing measurable: two clock reads.
local perf, window = {}, { start = GetTime and GetTime() or 0 }
UI.perf = perf
function UI.timed(name, fn, ...)
  local clock = debugprofilestop
  if not clock then return fn(...) end
  local t0 = clock()
  local r1, r2, r3 = fn(...)
  local p = perf[name]
  if not p then p = { ms = 0, n = 0, max = 0 } perf[name] = p end
  local ms = clock() - t0
  p.ms, p.n = p.ms + ms, p.n + 1
  if ms > p.max then p.max = ms end
  return r1, r2, r3
end
function UI.perfReport(say)
  local now = GetTime and GetTime() or 0
  local secs = math.max(1, now - (window.start or now))
  if UpdateAddOnMemoryUsage then pcall(UpdateAddOnMemoryUsage) end
  local mem = GetAddOnMemoryUsage and select(2, pcall(GetAddOnMemoryUsage, "MarginScanner"))
  say(string.format("over the last %d s%s:", math.floor(secs + 0.5), type(mem) == "number" and string.format(", memory %.1f MB", mem / 1024) or ""))
  local names = {}
  for k in pairs(perf) do names[#names + 1] = k end
  table.sort(names, function(a, b) return perf[a].ms > perf[b].ms end)
  if #names == 0 then say("nothing measured yet: open a Margin window, the auction house or a profession, then try again.") end
  for _, k in ipairs(names) do
    local p = perf[k]
    say(string.format("  %s: %.1f ms in %d runs (%.2f ms each, slowest %.1f ms, %.2f ms per second)", k, p.ms, p.n,
      p.ms / math.max(p.n, 1), p.max, p.ms / secs))
  end
  say("/margin perf reset starts a new count.")
end
function UI.perfReset()
  for k in pairs(perf) do perf[k] = nil end
  window.start = GetTime and GetTime() or 0
end

-- ---------------------------------------------------------------- one tooltip hook
-- Margin's price line and disenchant line go on item tooltips (and items linked in chat) in one pass with one redraw.
local function itemTooltip(tt)
  if not (tt and tt.GetItem) then return end
  local added = false
  if MarginAuction and MarginAuction.tooltipLine then
    local ok, r = pcall(MarginAuction.tooltipLine, tt, true)
    added = added or (ok and r)
  end
  if MarginDisenchant and MarginDisenchant.addLines then
    local _, link = tt:GetItem()
    if link then
      local ok, r = pcall(MarginDisenchant.addLines, tt, link, true)
      added = added or (ok and r)
    end
  end
  if added then tt:Show() end
end
UI.itemTooltip = itemTooltip
local function timedTooltip(tt) UI.timed("tooltips", itemTooltip, tt) end
if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
  TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tt)
    if tt == GameTooltip or tt == ItemRefTooltip then timedTooltip(tt) end
  end)
else
  for _, tt in ipairs({ GameTooltip, ItemRefTooltip }) do
    if tt and tt.HookScript then tt:HookScript("OnTooltipSetItem", timedTooltip) end
  end
end
