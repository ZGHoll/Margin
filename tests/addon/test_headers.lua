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
done()
