-- Margin Tools loaded the way the game does it (12/31/2026): every file of the .toc, in its order, with the addon's own table. What the files share stays in that
-- table: only the few globals the game or another addon needs are left. Every page still opens, also with Margin Tools: Cultivate beside it.
PRIVATE = {}                                                    -- (wow.lua hands this to each file; the other tests get _G)
local HERE = (arg[0]:match("^(.*)/") or ".")
local CULTIVATE = false
C_AddOns = { DoesAddOnExist = function(n) return n == "MarginCultivate" and CULTIVATE end, GetAddOnMetadata = function() return "2.1" end, IsAddOnLoaded = function() return false end }
GetCurrentRegion = function() return 1 end
dofile(HERE .. "/setup.lua")
local A = ROOT .. "/addon/MarginScanner/"
local done1 = {}                                                -- what setup.lua loaded already
for f in io.lines(HERE .. "/setup.lua") do local n = f:match('^dofile%(ADDON %.%. "([%w]+%.lua)"%)') if n then done1[n] = true end end
local files, late = {}, {}
for line in io.lines(A .. "MarginScanner.toc") do local n = line:match("^([%w]+%.lua)%s*$") if n then files[#files + 1] = n if not done1[n] then late[#late + 1] = n end end end
check("the .toc's files", #files > 50 and files[1] == "MarginUI.lua", #files)
local DATA = { ["Prices.lua"] = true, ["PricesEU.lua"] = true, ["Accounts.lua"] = true }
local first                                                     -- the first of Margin's own files after the prices and routes
do local after for _, n in ipairs(files) do if n == "PricesEU.lua" then after = true elseif after and not first and n:find("^Margin") then first = n end end end
for _, n in ipairs(late) do if not DATA[n] then dofile(A .. n) end end
local N = PRIVATE
fireAll("PLAYER_LOGIN")

-- ---- the globals
local FRAMES_OK = { MarginToolsHome = true }
local function left()
  local t = {}
  for k, v in pairs(_G) do
    if type(k) == "string" and (k:find("^Margin") or k:find("^MARGIN")) and not (type(v) == "table" and v.scripts) and not FRAMES_OK[k] then t[#t + 1] = k end
  end
  table.sort(t)
  return table.concat(t, " ")
end
local WANT = "MarginScannerDB MarginTools MarginTools_OnAddonCompartmentClick MarginTools_OnAddonCompartmentEnter MarginTools_OnAddonCompartmentLeave"
check("only what the game and other addons need is global", left() == WANT, left())
check("MarginTools is the way in from outside", MarginTools == N and N.MarginGold and N.MarginUI and N.MarginRun and N.MarginHome.find ~= nil)
check("the prices and routes are in Margin's own table", N.MarginPrices and N.MarginPrices.houses and #N.MarginRoutes > 50 and N.MarginRouteNodes and N.MarginRouteItems, N.MarginRoutes and #N.MarginRoutes)
check("nothing leaked into the addon's table from the game", rawget(N, "GetItemInfo") == nil and rawget(N, "CreateFrame") == nil)

-- ---- Europe: its price file asks for the region by the old name, and takes the US prices' place
do
  local h = io.open(A .. "PricesEU.lua") local src = h:read("a") h:close()
  if not src:find("MarginUI.region", 1, true) then   -- (the repo's copy is empty: what addon/prices_lua.py and the Windows app write)
    src = '-- Margin Tools price file\nif not (MarginUI and MarginUI.region and MarginUI.region() == "eu") then return end\nMarginPrices = { date = "eu", houses = {} }\n'
  end
  local function load2(region)
    GetCurrentRegionName, GetCurrentRegion = nil, function() return region end
    local ns = {}
    assert(loadfile(A .. "MarginUI.lua"))("MarginScanner", ns)
    MarginPrices = { date = "us", houses = {} }
    assert(load(src))("MarginScanner", ns)
    MarginSkinData = nil
    assert(loadfile(A .. first))("MarginScanner", ns)
    return ns
  end
  check("Europe gets Europe's prices", load2(3).MarginPrices.date ~= "us", load2(3).MarginPrices.date)
  check("the US keeps its own", load2(1).MarginPrices.date == "us")
  check("and neither leaves anything behind", rawget(_G, "MarginUI") == nil and rawget(_G, "MarginPrices") == nil)
  MarginTools = N
end

-- ---- the cooldowns the Windows app writes, set as a plain global
MarginAccounts = { v = 1, list = { { n = 2, saved = NOW, cds = {} } } }
N.takeIn("MarginAccounts")
check("the Windows app's file is taken in", rawget(_G, "MarginAccounts") == nil and N.MarginAccounts and #N.MarginAccounts.list == 1)

-- ---- every page opens
local HB, bad, n = N.MarginHub, {}, 0
N.MarginGold.db().startDone = true
for key in pairs(HB.pages) do
  HB.lastError = nil n = n + 1
  local ok, e = pcall(HB.open, key)
  if not ok or HB.lastError then bad[#bad + 1] = key .. ": " .. tostring(ok and HB.lastError or e) end
end
check("every page opens (" .. n .. ")", n > 20 and #bad == 0, table.concat(bad, " | "))
local ok, e = pcall(SlashCmdList.MARGINSCANNER or SlashCmdList.MARGIN or next({ SlashCmdList }) and select(2, next(SlashCmdList)), "help")
check("/margin answers", ok, e)
do   -- the search key in Bindings.xml runs in the globals
  local h = io.open(A .. "Bindings.xml") local xml = h:read("a") h:close()
  local code = xml:match('MARGINTOOLS_SEARCH"[^>]*>(.-)</Binding>')
  local called local was = N.MarginHome.find N.MarginHome.find = function(t) called = t end
  assert(load((code:gsub("&quot;", '"'))))()
  N.MarginHome.find = was
  check("the search key still finds Margin", called == "", code)
end

-- ---- Margin Tools: Cultivate, an older copy: it reads the old names, and only then are they there
check("without Cultivate none of its names", rawget(_G, "MarginSparkle") == nil and rawget(_G, "MarginGold") == nil)
CULTIVATE = true
dofile(A .. "MarginReport.lua")
check("with it they are, and nothing else", left() == "MarginCommands MarginGold MarginRoute MarginRouteNodes MarginRoutes " .. WANT:gsub("^MarginScannerDB ", "MarginScannerDB MarginSettings MarginSparkle "), left())
check("the same tables", MarginGold == N.MarginGold and MarginSettings == N.MarginSettings and MarginRoutes == N.MarginRoutes)
done()
