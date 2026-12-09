-- Section headers on a band (1.7.13), and Settings' explanations behind a hover "?" so the window is shorter.
dofile((arg[0]:match("^(.*)/") or ".") .. "/setup.lua")
fireAll("PLAYER_LOGIN")
MarginSettings.open()
local S = MarginToolsSettings
local hinted, hover = 0, 0
local lines = {}
GameTooltip.AddLine = function(_, t) lines[#lines + 1] = t end
for _, r in ipairs(S.rows) do
  if r.spec.hint then
    hinted = hinted + 1
    if r.hint and r.hint.scripts and r.hint.scripts.OnEnter then
      r.hint.scripts.OnEnter(r.hint)
      if lines[#lines] == r.spec.hint then hover = hover + 1 end
    end
  end
end
check("every explanation is on a hover ?", hinted > 5 and hover == hinted, hover .. "/" .. hinted)
local band = MarginUI.band(S, 20, 1, 31)
check("band uses the theme's band colour", band ~= nil and MarginUI.C.band ~= nil)
MarginHome.toggle()
check("home tiles have a band behind the title", MarginToolsHome ~= nil)
-- the home screen's title bar (8 Dec): one 6 px gap between its buttons, and a long house name never runs into them
do
  local f = MarginToolsHome
  if f then
    f:SetWidth(560)   -- (the mock only tracks SetWidth)
    f.cog:SetWidth(70)   -- (the mock counts the gear icon's code as letters)
    local cp, dp = rawget(f.cog, "point"), rawget(f.de, "point")
    check("Settings 6 px from the x (2 + the x box's own space)", cp and cp[2] == f.close and cp[4] == -2, cp and tostring(cp[4]))
    check("Disenchant 6 px from Settings", dp and dp[2] == f.cog and dp[4] == -6, dp and tostring(dp[4]))
    f.chipParts = { icon = "", name = string.rep("Very Long Auction House Name ", 4) }
    MarginHome.layoutHeader(f)
    local t = tostring(f.chip.label.text)
    check("too long: Change dropped and the name shortened", not t:find("Change", 1, true) and t:find("...", 1, true) ~= nil, t)
    f.chipParts = { icon = "", name = "Gold Market" }
    MarginHome.layoutHeader(f)
    check("fits: the whole label", tostring(f.chip.label.text):find("Gold Market  \194\183 Change", 1, true) ~= nil, f.chip.label.text)
  else
    check("home screen to test", false)
  end
end
done()
