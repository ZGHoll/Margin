-- The weekly dungeon competition's one line in the home window (12/20/2026): only while one runs, gone with its x until
-- the next one, never with Dungeons turned off.
dofile((arg[0]:match("^(.*)/") or ".") .. "/setup.lua")
fireAll("PLAYER_LOGIN")
local d = MarginGold.db()
d.startDone = true
check("none: nothing", MarginHome.competition() == nil)
SlashCmdList.MARGINSCANNER("")
MarginHome.layout()
local h0 = MarginHome.height
check("window opens without one", h0 ~= nil)
MarginPrices.competition = { dungeon = "Stratholme: Live", prize = "500 gold", open = "Horde PvP parties for now", starts = NOW + 100, ends = NOW + 4 * 86400 }
MarginHome.refresh()
check("not started: nothing", MarginHome.competition() == nil and MarginHome.height == h0)
NOW = NOW + 200
MarginHome.refresh()
check("it starts while the window is open: the line shows", MarginHome.competition() ~= nil and MarginHome.height == h0 + 46, MarginHome.height - h0)
local x, how, texts = nil, nil, {}
-- a 1080p screen has room for everything but the line: Moving today steps aside, every section stays
do
  local gh = UIParent.GetHeight
  UIParent.GetHeight = function() return 768 end
  MarginHome.layout()
  check("1080p: no section goes", MarginHome.height == h0 + 46 - 92, MarginHome.height - h0)
  local c = MarginPrices.competition
  MarginPrices.competition = nil
  MarginHome.refresh()
  check("1080p: without it, as before", MarginHome.height == h0, MarginHome.height - h0)
  MarginPrices.competition = c
  UIParent.GetHeight = gh
  MarginHome.layout()
end
for _, f in ipairs(FRAMES) do
  local l = rawget(f, "label")
  if l and l.text == "How to enter" then how = f end
end
check("the button is there", how ~= nil)
local n = #CHAT
how.scripts.OnClick(how)
local said = table.concat(CHAT, "\n", n + 1)
check("how to enter: prize, dungeon, who and the rules", said:find("500 gold", 1, true) and said:find("Stratholme: Live", 1, true)
  and said:find("Horde PvP parties for now", 1, true) and said:find("every boss", 1, true), said)
x = rawget(how, "parent") and rawget(how.parent, "x")
if not x then for _, f in ipairs(FRAMES) do if rawget(f, "how") == how then x = rawget(f, "x") end end end
check("the x is there", x ~= nil)
x.scripts.OnClick(x)
check("x: gone, and the window is as it was", MarginHome.competition() == nil and MarginHome.height == h0)
MarginPrices.competition.ends = MarginPrices.competition.ends + 7 * 86400
MarginHome.refresh()
check("the next one shows", MarginHome.competition() ~= nil)
NOW = MarginPrices.competition.ends
MarginHome.refresh()
check("over: gone by itself", MarginHome.competition() == nil and MarginHome.height == h0)
NOW = NOW - 1000
MarginUI.setFeature("dungeons", false)
check("Dungeons off: nothing", MarginHome.competition() == nil)
MarginUI.setFeature("dungeons", true)
MarginPrices.competition = { dungeon = "X" }
check("half a notice: nothing", MarginHome.competition() == nil)
done()
