-- Playing with a controller (MarginController.lua): Margin's windows sign up with WoW: Forever's controller mode and with
-- ConsolePort, never in a fight, and nothing at all happens without one. The stand-in below follows the game's own code
-- (Blizzard_GamepadSharedUtility, Blizzard_GamepadSmartNavigation, 1.60.1): it is not a real controller.
dofile((arg[0]:match("^(.*)/") or ".") .. "/setup.lua")
local A = ROOT .. "/addon/MarginScanner/"
local C = MarginController
local t, fight, pad = 100, false, false
GetTime = function() return t end
InCombatLockdown = function() return fight end

-- ---- the game's controller mode
local calls, blocked = {}, 0
local function protected(name, fn) return function(...) if fight then blocked = blocked + 1 return end calls[#calls + 1] = name return fn(...) end end
InputUtil = { IsGamepadUIEnabled = function() return pad end }
SMART_NAV_INPUT_DIRECTION = { UP = { dirKey = "up" }, DOWN = { dirKey = "down" }, LEFT = { dirKey = "left" }, RIGHT = { dirKey = "right" } }
SmartNavigation_AddJumpNavigationOverride = protected("override", function(b, d, fn) b["smartNavigationOverride-" .. d.dirKey] = fn end)
SmartNavigation_MarkFrameIgnoredContainerFrame = protected("ignore", function(f) f.smartNavigationIgnoredContainerFrame = true end)
local M = { shownFrames = {}, isUIFocused = false }
local function at(f) for i, x in ipairs(M.shownFrames) do if x == f then return i end end end
M.FrameShown = protected("shown", function(self, f, popup, focus)
  assert(self == M and popup == false)
  if at(f) then return false end
  table.insert(M.shownFrames, f)
  M.isUIFocused = true
  if focus or not M.focusedFrame then M.focusedFrame = f end
end)
M.FrameHidden = protected("hidden", function(self, f)
  assert(self == M)
  local i = at(f)
  if not i then return false end
  table.remove(M.shownFrames, i)
  if M.focusedFrame == f then M.focusedFrame = M.shownFrames[1] end
  if #M.shownFrames == 0 then M.isUIFocused = false end
end)
M.GetActiveFrame = function() return M.focusedFrame end
GamepadMode = { FrameControlsManager = M }
local on
SmartNavigation = { GetCurrentButton = function() return on end }
local function way(b, d) local v = rawget(b, "smartNavigationOverride-" .. d) if type(v) == "function" then return v() end return v end

-- a window as the addon makes them (the stand-in frames don't answer IsVisible)
local function window()
  local f = CreateFrame("Frame")
  f.IsVisible = function() return f.shown end
  return f
end

-- ---- mouse and keyboard: nothing happens
local f = window()
local shut = 0
C.add(f, { focus = true, close = function() shut = shut + 1 f:Hide() end })
f:Show() f:Hide()
check("without a controller nothing is asked of the game", #calls == 0 and #M.shownFrames == 0, #calls)
check("and the hint keeps its words", C.hint("Right-click: skip", "skip") == "Right-click: skip")
local keep = GamepadMode
GamepadMode = nil
pad = true
f:Show() f:Hide()
check("a client without the controller mode: no error", not C.on())
GamepadMode = keep

-- ---- with one
f:Show()
check("an opened window signs up and takes the controls", at(f) and M.focusedFrame == f)
f:Show()
check("once", #M.shownFrames == 1)
check("B closes it", f.SmartNavigationCloseHandler(f) == true and shut == 1 and not f:IsShown())
check("and it's signed off", not at(f) and not M.isUIFocused)
local side = window()
C.add(side, { close = function() end })
f:Show()
t = t + 5
side:Show()
check("a panel beside another window doesn't take the controls", at(side) and M.focusedFrame == f)
side:Hide() f:Hide()

-- ---- the auction house's tabs: Sell goes, Buy comes, and the controls go with it
local house, buy = window(), window()
C.add(house, { focus = true, close = function() end })
C.add(buy, { close = function() end })
house:Show() t = t + 5 side:Show()
M.focusedFrame = side
side:Hide() buy:Show()
check("the tab that takes over has the controls", M.focusedFrame == buy, M.focusedFrame == house and "the window beside it" or "?")
M.focusedFrame = house
buy:Hide() side:Show()
check("not when they were in another window", M.focusedFrame == house)
side:Hide() house:Hide()

-- ---- fights: nothing is asked during one, and no window keeps the D-pad through it
f:Show()
fireAll("PLAYER_REGEN_DISABLED")   -- (the game still allows it at this moment)
fight = true
check("signed off as a fight starts", not at(f) and f:IsShown())
local before = #calls
f:Hide() side:Show() side:Hide() side:Show()
check("nothing during it", #calls == before and blocked == 0, blocked)
fight = false
fireAll("PLAYER_REGEN_ENABLED")
check("a window opened in a fight doesn't take the controls after it", #M.shownFrames == 0)
side:Hide()
f:Show()
check("opened again after it: signed up again", at(f) and M.focusedFrame == f)
fight = true f:Hide()   -- a fight with no warning, and closed in it
check("closed in a fight without warning: not asked then", at(f) and blocked == 0)
fight = false fireAll("PLAYER_REGEN_ENABLED")
check("signed off when it ends", not at(f))

-- ---- X is the right-click of a row
local rows, clicked = window(), {}
C.add(rows, { rows = true, close = function() end })
local press = rawget(rows, "scripts").OnGamePadButtonDown
local r = CreateFrame("Button")
r.entry = { id = 1 }
r.GetScript = function(_, n) return rawget(r, "scripts")[n] end
r:SetScript("OnClick", function(self, b) clicked[#clicked + 1] = self == r and b end)
rows:Show()
on = r
press(rows, "PAD1")
check("A isn't X", #clicked == 0)
press(rows, "PAD3")
check("X skips the row the D-pad is on", #clicked == 1 and clicked[1] == "RightButton", #clicked)
r.entry = nil press(rows, "PAD3")
check("an empty row: nothing", #clicked == 1)
r.entry = { id = 1 } on = CreateFrame("Button") press(rows, "PAD3")
check("another button: nothing", #clicked == 1)
on = r M.isUIFocused = false press(rows, "PAD3")
check("while you're playing: nothing", #clicked == 1)
M.isUIFocused = true M.focusedFrame = f press(rows, "PAD3")
check("in another window: nothing", #clicked == 1)
M.focusedFrame = rows pad = false press(rows, "PAD3")
check("without the controller mode: nothing", #clicked == 1)
pad = true rows:Hide()
check("the hint names the button", C.hint("Right-click: skip", "skip") == "X: skip", C.hint("x", "skip"))
KEY_ABBR_PAD3 = "|A:Gamepad_Gen_3_32:14:14|a"
check("with the game's picture of it", C.hint("x", "skip") == KEY_ABBR_PAD3 .. ": skip")

-- ---- lists and sliders
local b1, b2, b3, first = CreateFrame("Button"), CreateFrame("Button"), CreateFrame("Button"), 1
local showing = { b1, b2, b3 }
C.list({ b1, b2, b3 }, function() return showing end, function(d)
  local to = math.max(1, math.min(first + d, 5))
  if to == first then return false end
  first = to
  return true
end)
check("nothing is set before a window is signed up", rawget(b3, "smartNavigationOverride-down") == nil)
f:Show()
check("in the middle the D-pad moves as usual", way(b2, "down") == nil and way(b2, "up") == nil and first == 1)
check("at the end it scrolls and stays", way(b3, "down") == true and first == 2)
for _ = 1, 9 do way(b3, "down") end
check("at the last line it goes on to the next button", way(b3, "down") == nil and first == 5)
for _ = 1, 4 do way(b1, "up") end
check("and back up", first == 1 and way(b1, "up") == nil)
showing = { b1, b2 }
check("a shorter list: its own last row", way(b2, "down") == true and way(b3, "down") == nil)
local s, value = CreateFrame("Frame"), 4
C.slider(s, function(d) value = value + d end)   -- (made while a window is open: set at once)
check("left and right move a slider", way(s, "right") == true and value == 5 and way(s, "left") == true and value == 4)
check("pressing it does nothing", rawget(s, "OnSmartNavClick")() == nil and value == 4)
local grip = CreateFrame("Button")
C.ignore(grip)
check("the resize corner is passed over", rawget(grip, "smartNavigationIgnoredContainerFrame") == true)
f:Hide()

-- ---- ConsolePort
local given = {}
ConsolePort = { AddInterfaceCursorFrame = function(self, x) assert(self == ConsolePort) given[#given + 1] = x return true end }
local cp = window()
C.add(cp, { close = function() end })
check("ConsolePort is told about the window", #given == 1 and given[1] == cp)
ConsolePort.AddInterfaceCursorFrame = function() error("changed") end
check("an error in it stays out of Margin", pcall(C.add, window(), { close = function() end }))
ConsolePort = nil

-- ---- Margin's own windows
dofile(A .. "MarginHub.lua")
dofile(A .. "MarginHubFan.lua")
dofile(A .. "MarginHubPages.lua") dofile(A .. "MarginHubPlan.lua") dofile(A .. "MarginHubTrade.lua") dofile(A .. "MarginHubWhere.lua") dofile(A .. "MarginHubGoal.lua") dofile(A .. "MarginHubMoney.lua")
dofile(A .. "MarginHubRaid.lua")
MarginSellQueue.make() MarginBuyQueue.make()
check("Sell and Buy are signed up", C.wins[MarginToolsSellQueue] and C.wins[MarginToolsBuyQueue] and not C.wins[MarginToolsBuyQueue].focus)
check("Auctions too", C.wins[MarginToolsAuctionStrip] ~= nil)
MarginHub.open("plan")
check("the main window takes the controls", C.wins[MarginToolsHub] and C.wins[MarginToolsHub].focus == true)
MarginToolsHub.SmartNavigationCloseHandler()
check("B closes the main window", not MarginToolsHub:IsShown())
local shutHouse = 0
HideUIPanel = function(x) if x == AuctionHouseFrame then shutHouse = shutHouse + 1 end end
MarginToolsSellQueue.SmartNavigationCloseHandler() MarginToolsAuctionStrip.SmartNavigationCloseHandler()
check("B beside the auction house closes the auction house", shutHouse == 2, shutHouse)
check("nothing was asked of the game in a fight, ever", blocked == 0, blocked)
done()
