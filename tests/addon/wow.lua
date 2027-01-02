-- Minimal stand-ins for the WoW API, so Margin Tools' Lua files can run outside the game (tests only).
-- Lua 5.3 refuses tonumber() with no value; some local runners (texlua) allow it. Refuse it everywhere, so a
-- test that passes here also passes on GitHub.
do
  local raw = tonumber
  tonumber = function(...)
    if select("#", ...) == 0 then error("bad argument #1 to 'tonumber' (value expected)", 2) end
    return raw(...)
  end
end
-- The game hands each of an addon's files its name and the addon's own table. Here that table is _G, so the tests can call Margin's parts by their plain names;
-- test_private.lua loads the addon the way the game does and checks what's left in the globals.
do
  local raw = dofile
  dofile = function(p)
    if type(p) == "string" and p:find("addon/MarginScanner/", 1, true) then return assert(loadfile(p))("MarginScanner", PRIVATE or _G) end
    if type(p) == "string" and p:find("addon/MarginReals/", 1, true) then REALS = REALS or {} return assert(loadfile(p))("MarginReals", REALS) end   -- (Margin Tools: Real Quick)
    return raw(p)
  end
end
-- Frames: any method the stand-in doesn't know returns a do-nothing function, so the addon's code must not read
-- its own fields back from frames (keep state in plain tables), which is also good practice in the real game.
local T = 1000
function GetTime() return T end
local EPOCH = 1800000000
time = function(t) if t then return os.time(t) end return EPOCH end
local realdate = os.date
date = function(f, t) return realdate(f, t or EPOCH) end
wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
tinsert = table.insert
unpack = table.unpack
CHAT = {}
DEFAULT_CHAT_FRAME = { AddMessage = function(_, m) CHAT[#CHAT+1] = m print("CHAT: " .. m) end }
ALLOBJS = {}
COLOR_LOG = nil   -- a test sets this to a table to record every colour the addon sets: { method, r, g, b }
local COLOR_METHODS = { SetBackdropColor = true, SetBackdropBorderColor = true, SetColorTexture = true, SetTextColor = true }
local function obj()
  local o = { shown = false, text = "" }
  ALLOBJS[#ALLOBJS + 1] = o
  return setmetatable(o, { __index = function(t, k)
    if k == "Show" then return function(s)
      local was = s.shown
      s.shown = true
      local sc = rawget(s, "scripts") if sc and sc.OnShow then sc.OnShow(s) end
      local h = rawget(s, "hooks") if not was and h and h.OnShow then h.OnShow(s) end
    end end
    if k == "Hide" then return function(s)
      local was = s.shown
      s.shown = false
      if was then
        local sc = rawget(s, "scripts") if sc and sc.OnHide then sc.OnHide(s) end
        local h = rawget(s, "hooks") if h and h.OnHide then h.OnHide(s) end
      end
    end end
    if k == "IsShown" then return function(s) return s.shown end end
    if k == "SetEnabled" then return function(s, on) rawset(s, "off_", not on) end end
    if k == "Enable" or k == "Disable" then return function(s) rawset(s, "off_", k == "Disable") end end
    if k == "IsEnabled" then return function(s) return rawget(s, "off_") ~= true end end
    if k == "SetText" then return function(s, x) s.text = x end end
    if k == "GetText" then return function(s) return s.text end end
    if k == "GetFont" then return function() return "Fonts\\FRIZQT__.TTF", 12, "" end end
    -- like the game: SetScript replaces the script and drops any HookScript hooks on it
    if k == "SetScript" then return function(s, n, f) local sc = rawget(s, "scripts") or {} rawset(s, "scripts", sc) sc[n] = f
      local h = rawget(s, "hooks") if h then h[n] = nil end end end
    if k == "HookScript" then return function(s, n, f)
      local h = rawget(s, "hooks") or {} rawset(s, "hooks", h)
      local prev = h[n]
      h[n] = prev and function(...) prev(...) return f(...) end or f
    end end
    if k == "CreateFontString" or k == "CreateTexture" then return function() return obj() end end
    if k == "GetPoint" then return function() return "TOPRIGHT", nil, "TOPRIGHT", -1, -2 end end
    if k == "GetStringHeight" then return function() return 10 end end
    -- a button's width follows SetWidth when it's been set (so layouts that add widths up can be checked)
    if k == "SetWidth" then return function(s, w) rawset(s, "_w", w) end end
    if k == "GetWidth" then return function(s) return rawget(s, "_w") or 140 end end
    if k == "GetStringWidth" then return function(s)   -- about 6 px a letter, colour codes not counted
      local t = tostring(rawget(s, "text") or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
      return rawget(s, "text") and #t * 6 or 140 end end
    if k == "GetHeight" then return function() return 140 end end
    if k == "SetAttribute" then return function(s, a, v) local t = rawget(s, "_attr") or {} rawset(s, "_attr", t) t[a] = v end end
    if k == "GetAttribute" then return function(s, a) local t = rawget(s, "_attr") return t and t[a] end end
    if k == "SetShown" then return function(s, v) s.shown = v and true or false end end
    if k == "SetRotation" then return function(s, r) s.rotation = r end end
    if k == "SetVertexColor" then return function(s, r, g, b, a) s.color = {r, g, b, a} if COLOR_LOG then COLOR_LOG[#COLOR_LOG + 1] = { k, r, g, b } end end end
    if COLOR_METHODS[k] then return function(s, r, g, b) if COLOR_LOG then COLOR_LOG[#COLOR_LOG + 1] = { k, r, g, b } end end end
    if k == "SetPoint" then return function(s, ...) s.point = {...} end end
    if k == "CreateLine" then return function() return obj() end end
    if k == "GetFrameLevel" then return function(s) return rawget(s, "_level") or 1 end end
    if k == "SetFrameLevel" then return function(s, v) rawset(s, "_level", v) end end
    if k == "SetFrameStrata" then return function(s, v) rawset(s, "_strata", v) end end
    if k == "GetFrameStrata" then return function(s) return rawget(s, "_strata") or "MEDIUM" end end
    return function() end
  end })
end
FRAMES = {}
function CreateFrame(kind, name) local f = obj() FRAMES[#FRAMES+1] = f if name then _G[name] = f end return f end
UIParent = obj(); GameTooltip = obj()
ITEM_QUALITY_COLORS = { [0]={r=.6,g=.6,b=.6}, [1]={r=1,g=1,b=1}, [2]={r=0,g=1,b=0} }
LOOT_ITEM_SELF = "You receive loot: %s."
LOOT_ITEM_SELF_MULTIPLE = "You receive loot: %sx%d."
local ITEMS = { [3358] = {"Khadgar's Whisker",1,30,7,9}, [2770] = {"Copper Ore",1,5,7,7}, [2840] = {"Copper Bar",1,10,7,7},
  [2318] = {"Light Leather",1,15,7,6}, [6303] = {"Raw Slitherskin Mackerel",1,1,0,0}, [3300] = {"Rabbit's Foot",0,40,15,0} }
-- { name, quality, vendor price, class, subclass, bind (14th return: 1 = soulbound) }; tests add their own via MOCK_ITEMS
MOCK_ITEMS = ITEMS
function GetItemInfo(id) local i = ITEMS[id] if not i then return end return i[1], nil, i[2], nil, nil, nil, nil, nil, nil, nil, i[3], nil, nil, i[6] end
function GetItemInfoInstant(id) local i = ITEMS[id] if not i then return end return id, nil, nil, nil, nil, i[4], i[5] end
function GetItemIcon() return 1 end
SPELLS = { [2366] = "Herb Gathering", [2575] = "Mining", [8613] = "Skinning", [7620] = "Fishing" }
function GetSpellInfo(id) return SPELLS[id] end
LOOT = {}; SOURCE = nil; FISH = false; MONEY = 0; ZONE = "Felwood"; INST = false
function GetNumLootItems() return #LOOT end
function GetLootSlotLink(i) return "|cffffffff|Hitem:" .. LOOT[i] .. "::|h[x]|h|r" end
function GetLootSourceInfo() return SOURCE end
function IsFishingLoot() return FISH end
function GetMoney() return MONEY end
function GetRealZoneText() return ZONE end
function IsInInstance() return INST end
GetPhysicalScreenSize = function() return 1920, 1080 end
