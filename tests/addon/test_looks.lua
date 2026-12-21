-- One look everywhere (8 Dec): window fills, greys, title sizes and the x in a title band are the same in every
-- window, and the auction house window's three tabs share one title bar.
dofile((arg[0]:match("^(.*)/") or ".") .. "/setup.lua")
local dir = (arg[0]:match("^(.*)/tests/") or ".") .. "/addon/MarginScanner/"
local files = {}
for _, f in ipairs({ "MarginAuction", "MarginBank", "MarginBuyQueue", "MarginCooldowns", "MarginCraftTime", "MarginDEQueue", "MarginDisenchant",
    "MarginGold", "MarginHome", "MarginLedger", "MarginMail", "MarginNote", "MarginProfession", "MarginRun", "MarginScanner",
    "MarginSellQueue", "MarginSettings", "MarginShop", "MarginUI" }) do
  local h = io.open(dir .. f .. ".lua") if h then files[f] = h:read("a") h:close() end
end
local fills, greys, sizes = {}, {}, {}
for name, src in pairs(files) do
  for a in src:gmatch('SetBackdropColor%(%a*%.?rgb%("navy%d?", *([%d.]+)%)') do fills[#fills + 1] = name .. ":" .. a end
  for k in src:gmatch('rgb%("(navy%d?)", *0%.9%d%)') do if k ~= "navy" then fills[#fills + 1] = name .. ":" .. k end end
  -- Blizzard's grey only for item quality (poor items), never as Margin's text grey
  for line in src:gmatch("[^\n]*9d9d9d[^\n]*") do
    if not line:find("QUALITY", 1, true) and not line:find("Grey items", 1, true) then greys[#greys + 1] = name end
  end
  for n in src:gmatch("titleBand%([^)]-, *%d+, *(%d+)%)") do sizes[n] = (sizes[n] or 0) + 1 end
end
local badFill = {}
for _, x in ipairs(fills) do if not x:match(":0%.97$") then badFill[#badFill + 1] = x end end
check("every window: the theme's navy at 97%", #badFill == 0, table.concat(badFill, " "))
check("one grey: the theme's", #greys == 0, table.concat(greys, " "))
check("title bands: 11 or the default", next(sizes) == nil or (sizes["11"] and not next(sizes, next(sizes))), "")
check("Settings title at 11", files.MarginSettings:find('SetFont(MARGIN_TITLE_FONT, 11, "")', 1, true) ~= nil)

-- the x in a window with a title band sits in the band (16 px box, 3 down), whichever was made first
local f = CreateFrame("Frame", nil, UIParent)
f.title = f:CreateFontString()
MarginUI.titleBand(f, f.title, 10, 11)
local c = MarginUI.close(f)
local p = rawget(c, "point")
check("x made after the band: in it", p and p[1] == "TOPRIGHT" and p[2] == -4 and p[3] == -3, p and table.concat({ tostring(p[1]), tostring(p[2]), tostring(p[3]) }, ","))
local g = CreateFrame("Frame", nil, UIParent)
g.close = MarginUI.close(g)
g.title = g:CreateFontString()
MarginUI.titleBand(g, g.title)
p = rawget(g.close, "point")
check("x made before the band: moved into it", p and p[1] == "TOPRIGHT" and p[2] == -4 and p[3] == -3)
local h = CreateFrame("Frame", nil, UIParent)
p = rawget(MarginUI.close(h), "point")
check("no band: 8 in, as before", p and p[2] == -8 and p[3] == -8)

-- the auction house window: the Auctions tab has the Sell and Buy title bar
do
  fireAll("AUCTION_HOUSE_SHOW")
  MarginAuction.pickTab("auctions")
  MarginAuction.redraw()
  local s = _G.MarginToolsAuctionStrip
  if s and MarginAuction.tabbed() then
    local tp = rawget(s.title, "point")
    check("Auctions tab: title in a band", rawget(s, "tabBand") and rawget(s.tabBand, "shown") and tp and tp[2] == s.tabBand, tp and tostring(tp[2]))
    local cp = rawget(s.close, "point")
    check("Auctions tab: x where Sell and Buy have it", cp and cp[1] == "TOPRIGHT" and cp[2] == -4 and cp[3] == -3)
  else
    check("an auction house window to test", false)
  end
end
-- buttons: 20 high (the welcome screen's Get started is the one bigger), links in the button font at 10
do
  local bad = {}
  for _, name in ipairs({ "MarginProfession", "MarginBuyQueue", "MarginMail", "MarginShop" }) do
    if files[name] and files[name]:find(":SetHeight%(18%)") then bad[#bad + 1] = name end
  end
  check("pills 20 high", #bad == 0, table.concat(bad, " "))
  local small = {}
  for name, src in pairs(files) do
    for n in src:gmatch("buttonFont%([%w_.]-%.text, *(%d+)%)") do
      if n ~= "10" and n ~= "11" and n ~= "9" then small[#small + 1] = name .. ":" .. n end
    end
  end
  check("link and button text sizes from one set", #small == 0, table.concat(small, " "))
  check("profession Clear at 10", files.MarginProfession:find("buttonFont(p.clear.text, 10)", 1, true) ~= nil)
  check("no Blizzard yellow for the recipe name", not files.MarginProfession:find('p.name:SetText(r.name', 1, true))
end
-- 1.9: buttons turn the same corner as the windows (Zach, 12/19/2026), and so do their hover highlights
do
  local loose = {}
  for name, src in pairs(files) do
    if src:find("roundTexture%([^)]-, *10[,)]") then loose[#loose + 1] = name end
  end
  check("no pill-round corners left", #loose == 0, table.concat(loose, " "))
  local b = CreateFrame("Button", nil, UIParent)
  local got = {}
  local real = MarginUI.roundTexture
  MarginUI.roundTexture = function(t, radius, ...) got[#got + 1] = radius return real(t, radius, ...) end
  MarginUI.pill(b, false)
  MarginUI.roundTexture = real
  check("buttons use the window corner", got[1] == MarginUI.BTN and MarginUI.BTN == "button", tostring(got[1]))
  check("the button corner is the windows' art", files.MarginUI:find('button = { MEDIA .. "Round6", MEDIA .. "RoundEdge6"', 1, true) ~= nil)
end
done()
