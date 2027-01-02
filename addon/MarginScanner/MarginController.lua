-- Margin Tools: playing with a controller (Zach, 12/23/2026: "Are our buttons pressable with a controller?").
-- WoW: Forever's own controller mode (Options > Gamepad) walks the D-pad from button to button, but only in windows that
-- sign up with it: the game's own do, an addon's have to. It finds the buttons in them by itself; A presses, B closes, the
-- triggers go to the window beside it. ConsolePort has its own list, which Margin's windows go on too.
-- With a mouse and keyboard nothing here does any work.
--   * Signing up and off isn't allowed in a fight. A window still signed up when one starts would hold on to the D-pad and
--     the face buttons, so they're all signed off as it begins; they're back the next time they open.
--   * X on a row of Sell, Buy or Disenchant is the right-click there (skip it).
--   * At the end of a list the D-pad scrolls it; on a slider left and right move it.
local ns = select(2, ...)   -- Margin Tools' own table: what the files share, so none of it is global
ns.MarginController = {}
local C = ns.MarginController

local wins = {}       -- window -> { focus, close, rows, joined }
local todo = {}       -- what the game still has to be told about (lists, sliders, things to pass over)
local handed = 0      -- GetTime() when a window that had the controls closed: the one that takes its place gets them
local HAND = 0.3

-- The game's list of windows, or nil without its controller mode.
local function manager()
  local I, G = InputUtil, GamepadMode
  local M = type(G) == "table" and G.FrameControlsManager
  if not (M and M.FrameShown and M.FrameHidden and I and I.IsGamepadUIEnabled) then return nil end
  local ok, on = pcall(I.IsGamepadUIEnabled)
  return ok and on and M or nil
end
function C.on() return manager() ~= nil end

local function fighting()
  if InCombatLockdown and InCombatLockdown() then return true end
  local R, T = C_RestrictedActions, Enum and Enum.AddOnRestrictionType
  if R and R.IsAddOnRestrictionActive and T and T.Combat then
    local ok, on = pcall(R.IsAddOnRestrictionActive, T.Combat)
    return ok and on == true
  end
  return false
end

-- The button the D-pad is on.
local function current()
  local S = SmartNavigation
  if S and S.GetCurrentButton then return S:GetCurrentButton() end
end

-- ---------------------------------------------------------------- lists, sliders, and what to pass over
local function onEdge(button, way, fn)
  local D = SMART_NAV_INPUT_DIRECTION
  if D and D[way] and SmartNavigation_AddJumpNavigationOverride then SmartNavigation_AddJumpNavigationOverride(button, D[way], fn) end
end
local DO = {
  -- fn returning true: the D-pad stays where it is, on the item that moved under it
  list = function(t)
    for _, b in ipairs(t.all) do
      onEdge(b, "DOWN", function() local r = t.rows() return b == r[#r] and t.step(1) or nil end)
      onEdge(b, "UP", function() return b == t.rows()[1] and t.step(-1) or nil end)
    end
  end,
  slider = function(t)
    onEdge(t.s, "LEFT", function() t.step(-1) return true end)
    onEdge(t.s, "RIGHT", function() t.step(1) return true end)
    t.s.OnSmartNavClick = function() end   -- a press would jump it to wherever the mouse was left
  end,
  ignore = function(t)
    if SmartNavigation_MarkFrameIgnoredContainerFrame then SmartNavigation_MarkFrameIgnoredContainerFrame(t.f) end
  end,
}
local function tell()
  if #todo == 0 or not manager() or fighting() then return end
  local now = todo
  todo = {}
  for _, t in ipairs(now) do pcall(DO[t.kind], t) end
end
local function later(t)
  todo[#todo + 1] = t
  -- a page made while its window is open and signed up; otherwise it waits for that
  for _, w in pairs(wins) do if w.joined then C_Timer.After(0, tell) return end end
end
-- rows(): the rows showing now. step(1 or -1): scrolls by one, true when it moved. all: every row there is.
function C.list(all, rows, step) later({ kind = "list", all = all, rows = rows, step = step }) end
function C.slider(s, step) later({ kind = "slider", s = s, step = step }) end
function C.ignore(f) if f then later({ kind = "ignore", f = f }) end end

-- ---------------------------------------------------------------- signing windows up
local function join(f)
  local w, M = wins[f], manager()
  if not (w and M) or w.joined or w.resting or fighting() or not f:IsVisible() then return end
  tell()
  w.joined = true
  local focus = w.focus or GetTime() - handed <= HAND
  handed = 0
  M:FrameShown(f, false, focus)
end
local function leave(f)
  local w, M = wins[f], manager()
  if not (w and w.joined) then return end
  if not M then w.joined = false return end
  if fighting() then return end   -- (signed off as the fight began, unless it came without warning: then when it ends)
  if M.isUIFocused and M:GetActiveFrame() == f then handed = GetTime() end
  w.joined = false
  M:FrameHidden(f)
end

-- Up, but not for the controller right now (the home window folded into its bar): the D-pad stays with your character.
function C.rest(f, on)
  local w = wins[f]
  if not w or w.resting == on then return end
  w.resting = on
  if on then leave(f) else C_Timer.After(0, function() join(f) end) end
end
-- focus: it takes the controls when it opens (one you opened yourself); without it the triggers go there.
-- close(): what B does. rows: its rows answer to X.
function C.add(f, opts)
  if not f or wins[f] then return end
  local w = { focus = opts.focus and true or false, joined = false, resting = false }
  wins[f] = w
  f.SmartNavigationCloseHandler = function() opts.close() return true end
  f:HookScript("OnShow", function() C_Timer.After(0, function() join(f) end) end)
  f:HookScript("OnHide", function() leave(f) end)
  if opts.rows and f.EnableGamePadButton and not fighting() then
    f:SetScript("OnGamePadButtonDown", function(_, key)
      if key ~= (GAMEPAD_FACE_LEFT or "PAD3") then return end
      local M = manager()
      if not (M and M.isUIFocused and M:GetActiveFrame() == f) then return end   -- (X is for playing, or for another window)
      local b = current()
      local click = b and rawget(b, "entry") and b:GetScript("OnClick")
      if click then click(b, "RightButton") end
    end)
    f:EnableGamePadButton(true)
    f:SetPropagateKeyboardInput(true)   -- every button still does what it does, too
  end
  local P = ConsolePort
  if P and P.AddInterfaceCursorFrame then pcall(P.AddInterfaceCursorFrame, P, f) end
  if f:IsVisible() then join(f) end
end

-- "Right-click: skip" as it reads with a controller.
function C.hint(text, word)
  if not C.on() then return text end
  local icon = _G["KEY_ABBR_" .. (GAMEPAD_FACE_LEFT or "PAD3")]   -- the game's own small picture of that button
  return (type(icon) == "string" and icon ~= "" and icon or "X") .. ": " .. word
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_REGEN_DISABLED")
ev:RegisterEvent("PLAYER_REGEN_ENABLED")
ev:SetScript("OnEvent", function(_, event)
  local M = manager()
  if not M then return end
  for f, w in pairs(wins) do
    if w.joined and (event == "PLAYER_REGEN_DISABLED" or not f:IsVisible()) then
      w.joined = false
      M:FrameHidden(f)
    end
  end
end)
C.wins = wins   -- tests
