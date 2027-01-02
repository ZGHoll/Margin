-- One look everywhere (8 Dec): window fills, greys, title sizes and the x in a title band are the same in every
-- window, and the auction house window's three tabs share one title bar.
dofile((arg[0]:match("^(.*)/") or ".") .. "/setup.lua")
local dir = (arg[0]:match("^(.*)/tests/") or ".") .. "/addon/MarginScanner/"
local files = {}
for _, f in ipairs({ "MarginAuction", "MarginBank", "MarginBuyQueue", "MarginCooldowns", "MarginCraftTime", "MarginDEQueue", "MarginDisenchant",
    "MarginGold", "MarginHome", "MarginHub", "MarginHubFan", "MarginHubPages", "MarginHubPlan", "MarginHubTrade", "MarginHubWhere", "MarginHubRaid", "MarginHubBags", "MarginHubNext", "MarginHubLevel", "MarginHubCrates", "MarginHubGoal", "MarginHubMoney", "MarginHubFarms", "MarginFarm", "MarginWatch", "MarginRaidList", "MarginRequests", "MarginReport", "MarginLedger", "MarginMail", "MarginNote", "MarginProfession", "MarginRun", "MarginScanner",
    "MarginSellQueue", "MarginSettings", "MarginShop", "MarginUI" }) do
  local h = io.open(dir .. f .. ".lua") if h then files[f] = h:read("a") h:close() end
end
local fills, greys, sizes = {}, {}, {}
for name, src in pairs(files) do
  for a in src:gmatch('SetBackdropColor%(%a*%.?rgb%("navy%d?", *([%d.]+)%)') do fills[#fills + 1] = name .. ":" .. a end
  for k in src:gmatch('rgb%("(navy%d?)", *0%.9%d%)') do if k ~= "navy" then fills[#fills + 1] = name .. ":" .. k end end
  -- Blizzard's grey only for item quality (poor items), never as Margin's text grey
  for line in src:gmatch("[^\n]*9d9d9d[^\n]*") do
    if not line:find("QUALITY", 1, true) and not line:find("ffffff\", \"76cf80", 1, true) and not line:find("Grey items", 1, true) then greys[#greys + 1] = name end
  end
  for n in src:gmatch("titleBand%([^)]-, *%d+, *(%d+)%)") do sizes[n] = (sizes[n] or 0) + 1 end
end
local badFill = {}
for _, x in ipairs(fills) do if not x:match(":1$") then badFill[#badFill + 1] = x end end
check("every window: the theme's navy, solid", #badFill == 0, table.concat(badFill, " "))
check("one grey: the theme's", #greys == 0, table.concat(greys, " "))
check("title bands: 11 or the default", next(sizes) == nil or (sizes["11"] and not next(sizes, next(sizes))), "")
check("Settings title at 11", files.MarginSettings:find('SetFont(ns.MARGIN_TITLE_FONT, 11, "")', 1, true) ~= nil)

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
-- buttons: 20 high, their words at 12 (buttonFont adds one): 11, or 9 in the windows that are a fifth bigger (01/01/2027)
do
  local bad = {}
  for _, name in ipairs({ "MarginProfession", "MarginBuyQueue", "MarginMail", "MarginShop" }) do
    if files[name] and files[name]:find(":SetHeight%(18%)") then bad[#bad + 1] = name end
  end
  check("pills 20 high", #bad == 0, table.concat(bad, " "))
  local small = {}
  for name, src in pairs(files) do
    for n in src:gmatch("buttonFont%([%w_.]-%.text, *(%d+)%)") do
      if n ~= "11" and n ~= "9" then small[#small + 1] = name .. ":" .. n end
    end
  end
  check("link and button text sizes from one set", #small == 0, table.concat(small, " "))
  check("profession Clear at 9, in its bigger window", files.MarginProfession:find("buttonFont(p.clear.text, 9)", 1, true) ~= nil and files.MarginGold:find("MarginToolsProfession = true", 1, true) ~= nil)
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
  -- flat buttons (Zach, 12/21/2026): one solid colour, one paint function, light text, gold words only on hover
  local C = MarginUI.C
  local fill, second = MarginUI.pill(b, false)
  check("an ordinary button is one flat colour", second == nil and fill.color[1] == C.btn[1] and fill.color[4] == 1)
  local lab = b:CreateFontString()
  local tc
  lab.SetTextColor = function(_, r, g, bl) tc = r .. "," .. g .. "," .. bl end
  local key = function(k) local c = MarginUI.C[k] return c[1] .. "," .. c[2] .. "," .. c[3] end
  local h = CreateFrame("Button", nil, UIParent)
  local hooks = {}
  h.HookScript = function(_, n, f) hooks[n] = f end
  MarginUI.solidButton(h, lab)
  check("its words are light", tc == key("btnText"), tc)
  hooks.OnEnter(h)
  check("gold words under the mouse", tc == key("goldHi"), tc)
  hooks.OnHide(h)
  check("hidden while hovered: light again when it's back", tc == key("btnText"), tc)
  fill = MarginUI.pill(b, true)
  check("the main button has the logo's gold", fill.color[1] == C.btnMain[1] and fill.color[3] == C.btnMain[3])
  check("a tag is rounded, not an arrow", MarginUI.tips[fill] == nil)
  -- a button is an arrow: a body and its point, always the same colour (Zach, 12/21/2026)
  local af = MarginUI.pill(b, false, true)
  local tip = MarginUI.tips[af]
  check("a button has a point", tip ~= nil and af.point[1] == "BOTTOMRIGHT" and af.point[2] < 0)
  for _, st in ipairs({ "normal", "hot", "main", "mainHot" }) do
    MarginUI.paint(af, st)
    check("the point matches the body: " .. st, tip.color[1] == af.color[1] and tip.color[2] == af.color[2] and tip.color[3] == af.color[3])
  end
  check("every button made by Margin is an arrow", MarginUI.tips[h.pillFill] ~= nil)
  -- side by side, they slot into each other like the site's (Zach, 12/21/2026)
  do
    local function mk() local n = CreateFrame("Button", nil, UIParent) local fs = n:CreateFontString() fs:SetPoint("CENTER") MarginUI.solidButton(n, fs) MarginUI.fit(n, fs, 20) n:Show() return n end
    local one, two = mk(), mk()
    local w = two:GetWidth()
    local at
    two.SetPoint = function(_, ...) at = { ... } end
    MarginUI.after(two, one)
    local notch = MarginUI.notches[two.pillFill]
    check("the one behind has a notch", MarginUI.isJoined(two) and notch ~= nil and not MarginUI.isJoined(one))
    check("and sits against the point", at[1] == "LEFT" and at[2] == one and at[4] == -5, tostring(at[4]))
    check("with room for its words", two:GetWidth() == w + 6, two:GetWidth() .. " " .. w)
    MarginUI.paint(two.pillFill, "main")
    check("the notch has the button's colour", notch.color[1] == two.pillFill.color[1] and notch.color[1] == C.btnMain[1])
    one:Hide()
    MarginUI.after(two, one)
    check("the one in front is hidden: square again", not MarginUI.isJoined(two) and two:GetWidth() == w)
    one:Show()
    MarginUI.after(two, one)
    check("and back", MarginUI.isJoined(two))
    MarginUI.alone(two)
    check("alone: square", not MarginUI.isJoined(two))
    MarginUI.before(one, two)
    check("placed from the right end: the same pair", MarginUI.isJoined(two))
  end
  fill = MarginUI.tab(b, false)
  check("a tab is an arrow; one you're not on is an ordinary button (Zach, 12/23/2026)", MarginUI.tips[fill] ~= nil and fill.color[1] == C.btn[1] and fill.color[4] == 1)
  fill = MarginUI.tab(b, true)
  check("the tab you're on: a brighter box", fill.color[1] == C.btnHot[1] and fill.color[4] == 1 and C.btnHot[1] > C.btn[1])
  -- a client that can't slice textures: a plain box in the same colour, no point
  local box, plain = CreateFrame("Button", nil, UIParent), {}
  local make = box.CreateTexture
  box.CreateTexture = function(self, ...) local t = make(self, ...) t.SetTextureSliceMargins = false plain[#plain + 1] = t return t end
  local rt, lt = MarginUI.roundTexture, MarginUI.litTexture
  MarginUI.roundTexture, MarginUI.litTexture = function() return false end, function() return false end
  fill = MarginUI.pill(box, false, true)
  MarginUI.roundTexture, MarginUI.litTexture = rt, lt
  check("no slicing: one plain box", #plain == 1 and MarginUI.tips[fill] == nil and fill.color[1] == C.btn[1])
  -- nobody paints a button on their own
  local own = {}
  for name, src in pairs(files) do
    if name ~= "MarginUI" and src:find('SetVertexColor%(MarginUI%.rgb%(on and "btnOn"') then own[#own + 1] = name end
  end
  check("every button is painted by MarginUI.paint", #own == 0, table.concat(own, " "))
  for _, n in ipairs({ "ButtonBody", "ButtonTip", "ButtonMid", "ButtonNotch" }) do
    local t = io.open(dir .. "Media/" .. n .. ".tga", "rb")
    check("texture " .. n .. " is there", t ~= nil)
    if t then t:close() end
  end
  -- windows are flat (Zach, 12/21/2026): solid, no glow, and a panel on them is a clear step lighter
  local w = CreateFrame("Frame", nil, UIParent)
  w.GetParent = function() return UIParent end
  MarginUI.round(w, 6)
  local tile = CreateFrame("Frame", nil, w)
  tile.GetParent = function() return w end
  MarginUI.round(tile, 6)
  check("no glow on a window", MarginUI.lit == nil and rawget(w, "litGlow") == nil)
  local thin = {}
  for name, src in pairs(files) do if src:find('rgb%("navy", 0%.9%d*%)') then thin[#thin + 1] = name end end
  check("nothing shows through a window", #thin == 0, table.concat(thin, " "))
  for key, t in pairs(MarginUI.THEMES) do
    local step = (t.soft[1] + t.soft[2] + t.soft[3] - t.navy[1] - t.navy[2] - t.navy[3]) / 3 * 255
    check("a panel stands out from the window: " .. key, step >= 14, step)
  end
  check("the button corner is the windows' art", files.MarginUI:find('button = { MEDIA .. "Round6", MEDIA .. "RoundEdge6"', 1, true) ~= nil)
end
do   -- the logo goes with the theme (Zach, 01/01/2027: "Have the Margin logo match the theme being used")
  local t, grey, v = CreateFrame("Frame"):CreateTexture(), nil, nil
  t.SetDesaturated = function(_, on) grey = on end
  t.SetVertexColor = function(_, r) v = r end
  MarginUI.applyTheme("margin") MarginUI.logo(t)
  check("navy: the gold logo", grey == false and v == 1)
  MarginUI.applyTheme("graphite")
  check("Graphite: a dim grey one", grey == true and v < 1, v)
  MarginUI.applyTheme("margin")
  check("and back", grey == false and v == 1)
  local typed = {}
  for name, text in pairs(files) do if name ~= "MarginUI" and (text:find('Media\\\\Logo"', 1, true) or text:find('Media\\\\Icon"', 1, true) or text:find('MEDIA .. "Logo"', 1, true) or text:find('MEDIA .. "Icon"', 1, true)) then typed[#typed + 1] = name end end
  check("nobody draws it without", #typed == 0, table.concat(typed, ","))
end
-- One size for each kind of text in the window's pages: 24, 18, 15, 13, 12 (Zach, 01/01/2027: "make sure text size is consistent")
do
  local OK, bad, seen = { ["24"] = true, ["18"] = true, ["15"] = true, ["13"] = true, ["12"] = true }, {}, 0
  for _, f in ipairs({ "MarginHub", "MarginHubBags", "MarginHubCrates", "MarginHubFan", "MarginHubFarms", "MarginHubGoal", "MarginHubLevel", "MarginHubMoney", "MarginHubNext", "MarginHubPages", "MarginHubPlan", "MarginHubRaid", "MarginHubTrade", "MarginHubWhere", "MarginWatch" }) do
    local h = assert(io.open("addon/MarginScanner/" .. f .. ".lua")) local n = 0
    for line in h:lines() do
      n = n + 1
      for size in line:gmatch("%f[%w]text%([%w_%.]+, *(%d+)") do seen = seen + 1 if not OK[size] then bad[#bad + 1] = f .. ":" .. n .. " " .. size end end
      for size in line:gmatch("sectionLabel%([%w_%.]+, *(%d+)") do if not OK[size] then bad[#bad + 1] = f .. ":" .. n .. " " .. size end end
    end
    h:close()
  end
  check("the window's pages: five sizes of text", seen > 120 and #bad == 0, table.concat(bad, ", "))
end
-- and nothing under 12 in the small windows (the ones that are a fifth bigger, MarginGold.lua's COMPACT, have theirs at 10 and 11)
do
  local bad, seen = {}, 0
  for _, f in ipairs({ "MarginAuction", "MarginBank", "MarginCooldowns", "MarginCraftTime", "MarginDEQueue", "MarginMail", "MarginRaidList", "MarginReport", "MarginRequests", "MarginRun", "MarginScan", "MarginSellQueue", "MarginShare", "MarginVendor" }) do
    local h = assert(io.open("addon/MarginScanner/" .. f .. ".lua")) local src = h:read("a") h:close()
    for _, pat in ipairs({ "%f[%w]fs%([%w_%.]+, *([%d%.]+)", "%f[%w]text%([%w_%.]+, *([%d%.]+)", "%f[%w]words%([%w_%.]+, *([%d%.]+)", "SetFont%([^%)\n]-, *([%d%.]+), *[%w\"]", "sized%(.-, *(%d+)%)\n", "menuFont%([%w_%.]+, *(%d+)%)" }) do
      for n in src:gmatch(pat) do seen = seen + 1 if tonumber(n) < 12 then bad[#bad + 1] = f .. " " .. n end end
    end
  end
  check("the small windows: nothing under 12", seen > 60 and #bad == 0, seen .. ": " .. table.concat(bad, ", "))
end
done()
