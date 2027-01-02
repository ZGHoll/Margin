-- Margin Tools: gold per hour while you gather (herbs, mining, skinning, fishing; mobs, dungeons and quests optional).
-- Also keeps a record of each dungeon run (time inside and loot) for Margin's Dungeons tab, and, only if the
-- player turns it on, where gathering nodes were found.
-- Items are valued at auction prices from Prices.lua (made by Margin, margintools.app), at the house you choose
-- (/margin house). Items without a price, and gray items, count at the game's vendor price.
-- Lightweight: it only works when you loot, and the window updates once a second while it is shown.

local ns = select(2, ...)   -- Margin Tools' own table: what the files share, so none of it is global
local MT = {}
ns.MarginGold = MT

local IDLE_PAUSE = 5 * 60          -- the clock stops after 5 minutes with nothing counted
local IDLE_NEW_SESSION = 15 * 60   -- after 15 idle minutes the next loot starts a new session
local HISTORY = 50                 -- sessions kept
local AH_CUT = 0.05                -- auction house cut taken off auction-valued items

-- A run's name: its wing once a boss says which ("Dire Maul: East"), else the instance.
local function runName(x)
  if not x then return "?" end
  return (ns.MarginRun and ns.MarginRun.name and ns.MarginRun.name(x)) or x.i or "?"
end
MT.runName = runName

local CAST_WINDOW = 3              -- seconds between a gathering/skinning cast and its loot
local FISH_WINDOW = 30
local AFTER_CLOSE = 2              -- loot messages can arrive just after the loot window closes
local ITEM_ROWS = 8
local TITLE_FONT = ns.MARGIN_TITLE_FONT   -- trimmed Cinzel (Fonts/), titles and labels only

local GOLDC = "|cffd6b26a"
ns.MarginUI.onTheme(function(S) GOLDC = S.gold end)   -- colour theme
local GetInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
local GetInstant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
local GetIcon = (C_Item and C_Item.GetItemIconByID) or GetItemIcon

local SOURCE_NAMES = { gather = "Gathering", skin = "Skinning", fish = "Fishing", mobs = "Mobs", dungeon = "Dungeons", quest = "Quests" }
local SOURCE_ORDER = { "gather", "skin", "fish", "mobs", "dungeon", "quest" }
local SOURCE_WORDS = { gathering = "gather", skinning = "skin", fishing = "fish", mob = "mobs", dungeons = "dungeon", quests = "quest" }
local RUN_GAP = 10 * 60            -- a dungeon run ends after 10 minutes outside (or an instance reset)
local RUNS_KEPT = 100
local NODES_KEPT = 3000

local db                 -- MarginScannerDB.gold
local avgPrice = {}      -- item id -> average price over all houses (used when no house is chosen)
local castNames = {}     -- spell name -> source
local lastCast           -- { src, at }
local loot = nil         -- the open loot window: { src, closedAt, money, hold }
-- A beast you loot and then skin (12/12/2026): its own drops (coins, cloth, greys, greens) count as Skinning, not
-- as Mobs. Each looted corpse outside dungeons is noted here by its id (GUID) for 5 minutes, Mobs on or off; when
-- the same corpse is skinned, what it dropped moves into the session's Skinning. Beasts you don't skin aren't moved.
local HOLD_SECS, HOLD_MAX = 300, 40
local held = {}          -- corpse guid -> { at, items = { [id] = qty }, money, s (the session it was counted in, or nil) }
local window, refreshItems

local function say(msg)
  DEFAULT_CHAT_FRAME:AddMessage(GOLDC .. "Margin Tools|r: " .. msg)
end

-- ---------------------------------------------------------------- saved data
local charReady
local function setup()
  if type(MarginScannerDB) ~= "table" then MarginScannerDB = {} end
  local g = MarginScannerDB.gold
  if type(g) ~= "table" then g = {} MarginScannerDB.gold = g end
  if type(g.history) ~= "table" then g.history = {} end
  if type(g.sources) ~= "table" then g.sources = { gather = true, skin = true, fish = true, mobs = false } end
  if g.sources.dungeon == nil then g.sources.dungeon = false end   -- 1.4: dungeon and quest loot, off until switched on
  if g.sources.quest == nil then g.sources.quest = false end
  if type(g.runs) ~= "table" then g.runs = {} end                 -- finished dungeon runs (for Margin's Dungeons tab)
  if type(g.nodes) ~= "table" then g.nodes = {} end               -- node positions (on unless /margin nodes off)
  if g.nodeLog == nil then g.nodeLog = true end                    -- 1.4.1: on by default; stays in this file unless uploaded
  if g.compact == nil then g.compact = true end
  if not g.test then g.testlog = nil end   -- the test log only matters while test mode is on
  -- 1.9: this character's own settings, if it has its own (once per login, as soon as the game knows who you are)
  if not charReady and ns.MarginUI.charSettings then
    local who = ns.MarginUI.who()
    if who then charReady = true ns.MarginUI.charSettings(g, who) end
  end
  db = g
  return g
end
MT.setup = setup

local function test(msg)
  if not (db and db.test) then return end
  say((ns.MarginUI.S.grey .. "test:|r ") .. msg)
  db.testlog = db.testlog or {}
  table.insert(db.testlog, date("%H:%M:%S ") .. msg:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
  while #db.testlog > 60 do table.remove(db.testlog, 1) end
end

-- ---------------------------------------------------------------- prices
local function buildAverages()
  wipe(avgPrice)
  local P = ns.MarginPrices and ns.MarginPrices.prices
  if type(P) ~= "table" then return end
  local sum, n = {}, {}
  for _, row in pairs(P) do
    for id, v in pairs(row) do
      sum[id] = (sum[id] or 0) + v
      n[id] = (n[id] or 0) + 1
    end
  end
  for id, v in pairs(sum) do avgPrice[id] = math.floor(v / n[id]) end
end

local function houseInfo(key)
  for i, h in ipairs((ns.MarginPrices and ns.MarginPrices.houses) or {}) do
    if h.key == key then return h, i end
  end
end

-- Realm types share their auction houses, so newer price files list each house once. A house chosen from an
-- older file under another realm type ("2:113") moves to the same house in the new file ("1:113").
local function fixChosenHouse()
  if not (db and db.house) or houseInfo(db.house) then return end
  local id = tostring(db.house):match(":(%d+)$")
  for _, h in ipairs((ns.MarginPrices and ns.MarginPrices.houses) or {}) do
    if id and tostring(h.key):match(":(%d+)$") == id then db.house = h.key return end
  end
end

-- Each character has its own market (12/21/2026): a pick on one no longer moves the others. db.house stays the one in use;
-- db.houseOf[character] is what that character picked, db.houseBase the first pick of all, for characters without one
-- (the same ruleset's market of their own faction).
local function ownHouse()
  local who = ns.MarginHouse and ns.MarginHouse.who and ns.MarginHouse.who()
  if not (db and who) then return end
  local mine = type(db.houseOf) == "table" and db.houseOf[who]
  if mine then
    if houseInfo(mine) then db.house = mine end
    return
  end
  if db.houseBase == nil then db.houseBase = db.house end
  local base = db.houseBase and houseInfo(db.houseBase)
  if not base then return end
  db.house = db.houseBase
  local faction, market = UnitFactionGroup("player"), tostring(base.name or ""):match("^%a+ \194\183 (.+)$")
  local of = tostring(base.name or ""):match("^%a+")
  if market and (of == "Horde" or of == "Alliance") and of ~= faction then
    for _, h in ipairs(ns.MarginPrices.houses) do if h.name == faction .. " \194\183 " .. market then db.house = h.key end end
  end
end
local function keepHouse()   -- this character's own pick
  local who = ns.MarginHouse and ns.MarginHouse.who and ns.MarginHouse.who()
  if not (db and who) then return end
  if type(db.houseOf) ~= "table" then db.houseOf = {} end
  db.houseOf[who] = db.house
  if db.houseBase == nil then db.houseBase = db.house end
end

local ACTIVITY = { busy = true, medium = true, quiet = true }

-- Price files from before 12/21/2026 call the markets Gold, Silver, Copper and Iron, those until 12/23 "PvP Market"; it's
-- just the ruleset now: "Horde · PvP" (Zach: "It can be dropped everywhere".)
local MARKETS_WERE = { Gold = "PvP", Silver = "Normal", Copper = "RP", Iron = "RP PvP" }
function MT.renameMarkets()
  for _, h in ipairs((ns.MarginPrices and ns.MarginPrices.houses) or {}) do
    h.name = tostring(h.name or ""):gsub("(%a+) Market$", function(w) return MARKETS_WERE[w] or w end)
  end
end
MT.renameMarkets()

-- "Horde · PvP" (price files from 4 Dec 2026), "Horde · House 113" (older ones), or for the oldest files,
-- which named every house "Horde Auction House", the faction and the house number.
local function houseName(h)
  local id = tostring(h.key):match(":(%d+)$") or "?"
  local name = tostring(h.name or "")
  if name:find("\194\183", 1, true) then return name end
  local faction = name:match("^(%a+)") or "House"
  return faction .. " \194\183 House " .. id
end

local function houseLabel()
  local h = db and db.house and houseInfo(db.house)
  if h then return houseName(h) .. (ACTIVITY[h.ruleset] and (" (" .. h.ruleset .. ")") or "") end
  return "average of all houses"
end

-- The houses a player can pick from: their own faction's houses that have prices, each house once (realm types
-- share auction houses, so older files listed the same house four times). Usually four buttons.
local function houseChoices()
  local houses = (ns.MarginPrices and ns.MarginPrices.houses) or {}
  local P = (ns.MarginPrices and ns.MarginPrices.prices) or {}
  local faction = UnitFactionGroup and UnitFactionGroup("player")
  local function collect(useFaction)
    local out, seen = {}, {}
    for _, h in ipairs(houses) do
      local id = tostring(h.key):match(":(%d+)$")
      if id and not seen[id] and P[h.key] and next(P[h.key]) ~= nil
        and (not useFaction or tostring(h.name or ""):find(useFaction, 1, true)) then
        seen[id] = true
        out[#out + 1] = { key = h.key, id = id, name = houseName(h), note = ACTIVITY[h.ruleset] and h.ruleset or nil }
      end
    end
    return out
  end
  local out = faction and collect(faction) or {}
  if #out == 0 then out = collect(nil) end
  return out
end

-- Value of one item in copper, and where the value came from ("ah" or "vendor").
-- The cut at a house: 5% at a faction house, 15% at Blackwater (12/11/2026: Blackwater items were valued at 5%).
function MT.cutFor(key)
  for _, h in ipairs((ns.MarginPrices and ns.MarginPrices.houses) or {}) do
    if h.key == key then return tostring(h.name or ""):find("Blackwater", 1, true) and 0.15 or AH_CUT end
  end
  return AH_CUT
end
local function valueOf(id)
  local _, _, quality, _, _, _, _, _, _, _, sell, _, _, bind = GetInfo(id)
  if quality == 0 then return sell or 0, "vendor" end
  local P = ns.MarginPrices and ns.MarginPrices.prices
  local p = db.house and P and P[db.house] and P[db.house][id] or (not db.house and avgPrice[id])
  if p and p > 0 then return math.floor(p * (1 - (db.house and MT.cutFor(db.house) or AH_CUT))), "ah" end
  -- tradeable gear and other drops (12/20/2026, as the site's dungeon values): their normal price at your market,
  -- after the cut, half of it when few are listed; never under the vendor price. Soulbound stays at vendor.
  if db.house and bind ~= 1 and quality and ns.MarginAuction and ns.MarginAuction.normal then
    local n, how = ns.MarginAuction.normal(id, db.house)
    if n and n > 0 and how ~= "rough" then
      local v = math.floor(n * (1 - MT.cutFor(db.house)) * (how == "fair" and 0.5 or 1))
      if v > (sell or 0) then return v, "ah" end
    end
  end
  return sell or 0, "vendor"
end
MT.valueOf = valueOf

-- Smelting hint: extra copper from smelting `qty` of an ore instead of selling it (single-ore bars only).
local function smeltGain(id, qty)
  local S = ns.MarginPrices and ns.MarginPrices.smelting
  if type(S) ~= "table" then return nil end
  for _, s in ipairs(S) do
    local r = s.reagents
    if r and #r == 1 and r[1][1] == id then
      local ore = valueOf(id)
      local bar = valueOf(s.out)
      local perOre = bar * (s.qty or 1) / r[1][2]
      if ore > 0 and perOre > ore * 1.1 then return math.floor((perOre - ore) * qty), s.out end
    end
  end
end

-- ---------------------------------------------------------------- formatting
-- 1.9 (12/17/2026): the game's own coin icons after each number (as the auction house shows money), instead of
-- coloured g, s and c letters. MT.coinsText keeps the letters, for chat lines and codes.
local ICON = {
  g = "|TInterface\\MoneyFrame\\UI-GoldIcon:0:0:1:0|t", s = "|TInterface\\MoneyFrame\\UI-SilverIcon:0:0:1:0|t",
  c = "|TInterface\\MoneyFrame\\UI-CopperIcon:0:0:1:0|t",
}
local function coinParts(copper, short)
  copper = math.floor(copper or 0)
  local g, s, c = math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100
  local parts = {}
  if g > 0 then parts[#parts + 1] = { g >= 1000 and (tostring(g):reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", "")) or g, "g" } end   -- 1,080
  if s > 0 and g < 1000 and not (short and g >= 100) then parts[#parts + 1] = { s, "s" } end
  if c > 0 and g < 10 and not (short and g > 0) then parts[#parts + 1] = { c, "c" } end
  if #parts == 0 then parts[1] = { 0, "s" } end
  return parts
end
local function coins(copper, short)
  local out = {}
  for i, p in ipairs(coinParts(copper, short)) do out[i] = p[1] .. ICON[p[2]] end
  return table.concat(out, " ")
end
local function coinsText(copper, short)
  local out = {}
  local col = { g = ns.MarginUI.S.gold, s = ns.MarginUI.S.soft, c = "|cffeda55f" }
  for i, p in ipairs(coinParts(copper, short)) do out[i] = p[1] .. col[p[2]] .. p[2] .. "|r" end
  return table.concat(out, " ")
end
-- Whole gold once there's a gold or more (lists where the coin icons need the room): 23g 24s -> 23g.
local function coinsRound(c)
  c = math.floor(c or 0)
  return coins(c >= 10000 and math.floor(c / 10000 + 0.5) * 10000 or c, true)
end
MT.coins, MT.coinsText, MT.coinsRound = coins, coinsText, coinsRound

local function clock(seconds)
  seconds = math.floor(seconds or 0)
  local h, m = math.floor(seconds / 3600), math.floor(seconds / 60) % 60
  if h > 0 then return string.format("%d:%02d:%02d", h, m, seconds % 60) end
  return string.format("%d:%02d", m, seconds % 60)
end

-- ---------------------------------------------------------------- sessions
local function zoneNow()
  local name = (GetRealZoneText and GetRealZoneText()) or (GetZoneText and GetZoneText()) or "?"
  return (name ~= "" and name) or "?"
end

local function activeSeconds(s)
  if not s then return 0 end
  local extra = 0
  if s.lastAt and not s.paused then extra = math.min(time() - s.lastAt, IDLE_PAUSE) end
  return (s.active or 0) + math.max(extra, 0)
end

local function totalOf(s)
  local t = 0
  for _, v in pairs(s.by or {}) do t = t + v end
  return t + (s.money or 0)
end

local function topZone(s)
  local best, n = s.zone or "?", 0
  for z, c in pairs(s.zones or {}) do if c > n then best, n = z, c end end
  return best
end

local function perHour(s)
  local secs = activeSeconds(s)
  if secs < 60 then secs = 60 end
  return totalOf(s) * 3600 / secs
end

-- Session code for the site's calculator: MT1:<zone>:<minutes>:<id>*<qty>,...
local function sessionCode(s)
  local parts = {}
  for id, q in pairs(s.items or {}) do parts[#parts + 1] = id .. "*" .. q end
  table.sort(parts)
  local zone = topZone(s):gsub("[:,*]", " ")
  return string.format("MT1:%s:%d:%s", zone, math.floor(activeSeconds(s) / 60 + 0.5), table.concat(parts, ","))
end
MT.sessionCode = sessionCode

local function endSession(reason)
  local s = db.current
  if not s then return end
  db.current = nil
  if (s.loots or 0) == 0 then return end
  -- Time since the last loot only counts if the player was still at it (under 5 minutes ago).
  local trailing = (s.lastAt and not s.paused) and (time() - s.lastAt) or 0
  s.active = (s.active or 0) + ((trailing > 0 and trailing < IDLE_PAUSE) and trailing or 0)
  s.lastAt, s.paused = nil, nil
  s.zone = topZone(s)
  s.zones = nil
  local seen = s.seen or reason == " (reset)"
  s.seen = nil
  table.insert(db.history, s)
  while #db.history > HISTORY do table.remove(db.history, 1) end
  -- 1.7.19: one short line, and only for a session you saw (gold window open while it ran, or /margin gold reset).
  -- Loot counted in the background with the window never opened ends without a word; it's still in your history.
  if not seen then return end
  say(string.format("gold session ended%s: %s in %s, %s per hour, %s. /margin gold code for its session code.", reason or "",
    coins(totalOf(s)), clock(s.active), coins(perHour(s), true), s.zone))
end
MT.endSession = endSession

local finishRun   -- dungeon runs (below)

local function newSession()
  db.current = {
    start = time(), active = 0, lastAt = nil, zone = zoneNow(), zones = {},
    items = {}, itemSrc = {}, by = {}, loots = 0, n = {}, money = 0,
    house = db.house or "avg", priceDate = ns.MarginPrices and ns.MarginPrices.date or "",
  }
  return db.current
end

-- Called once per counted loot window, before its items arrive.
-- ---------------------------------------------------------------- "Track gold per hour?" prompt
-- Asked once per login, on the first gather. Not now = nothing is counted or shown until the next login
-- (or /reload). Never = the window stops opening by itself (same as /margin gold off).
local asked, snoozed = false, false
local askFrame, askTimer

local function answer(choice)
  if askTimer then askTimer:Cancel() askTimer = nil end
  if askFrame then askFrame:Hide() end
  local s = db.current
  if choice == "start" then
    if s then s.pending = nil end
    MT.show()
  elseif choice == "never" then
    if s then s.pending = nil end
    db.autoshow = false
    say("the gold window won't open by itself any more. Type /margin gold to bring it back.")
  elseif choice == "timeout" then
    -- No answer (busy fighting, didn't see it): keep the loot pending and ask again at the next counted loot.
    asked = false
    if s and s.pending then s.askAgain = true end
  else
    if s and s.pending then db.current = nil end   -- the loot so far isn't kept
    snoozed = true
    say("not tracking gold this session. Type /margin gold if you change your mind.")
  end
end

local function promptButton(parent, label, width, choice)
  local b = CreateFrame("Button", nil, parent)   -- 1.7.21: a hairline pill
  b:SetSize(width, 20)
  local fs = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  ns.MarginUI.buttonFont(fs, 11)
  fs:SetPoint("CENTER")
  ns.MarginUI.solidButton(b, fs)
  fs:SetText(label)
  ns.MarginUI.fit(b, fs, 16, width)
  b:SetScript("OnClick", function() answer(choice) end)
  ns.MarginUI.press(b, fs)
  return b
end

local function buildAsk()
  local f = CreateFrame("Frame", "MarginToolsAsk", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
  f:SetSize(276, 66)
  f:SetFrameStrata("DIALOG")
  f:SetClampedToScreen(true)
  local p = db.point
  if p then f:SetPoint(p[1], UIParent, p[2], p[3], p[4]) else f:SetPoint("TOPRIGHT", -220, -200) end
  if f.SetBackdrop then
    f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
    f:SetBackdropColor(ns.MarginUI.rgb("navy", 1))
    f:SetBackdropBorderColor(ns.MarginUI.rgb("line", 1))
  end
  if ns.MarginUI then ns.MarginUI.round(f, 6) end
  local t = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  if TITLE_FONT then t:SetFont(TITLE_FONT, 15, "") end
  t:SetTextColor(ns.MarginUI.rgb("gold"))
  t:SetPoint("TOP", 0, -9)
  t:SetText("Track gold per hour?")
  local start = promptButton(f, "Start", 70, "start")
  start:SetPoint("BOTTOMLEFT", 10, 9)
  local later = promptButton(f, "Not now", 76, "later")
  ns.MarginUI.after(later, start)
  local never = promptButton(f, "Never", 70, "never")
  ns.MarginUI.after(never, later)
  f:Hide()
  return f
end

local function showAsk()
  if not (db.current and db.current.pending) then return end
  if InCombatLockdown and InCombatLockdown() then
    C_Timer.After(2, showAsk)   -- never in the middle of a fight
    return
  end
  askFrame = askFrame or buildAsk()
  askFrame:Show()
  if askTimer then askTimer:Cancel() end
  askTimer = C_Timer.NewTimer(20, function() askTimer = nil answer("timeout") end)
end

local function touchSession(src)
  if snoozed or not ns.MarginUI.on("gold") then return nil end   -- Settings > Features: Gold per hour off counts nothing
  local s = db.current
  local now = time()
  if s and s.lastAt and now - s.lastAt > IDLE_NEW_SESSION then
    endSession(" (idle for 15 minutes)")
    s = nil
  end
  if not s then
    s = newSession()
    if db.autoshow ~= false and not (ns.MarginUI.quiet and ns.MarginUI.quiet()) then   -- Quiet mode: counts, opens on /margin gold
      if asked then
        MT.show()
      else
        asked = true
        s.pending = true    -- counts while the question is up; dropped if the answer is Not now
        showAsk()
      end
    end
  end
  if s.pending and not asked and db.autoshow ~= false and not (ns.MarginUI.quiet and ns.MarginUI.quiet()) then
    asked = true
    showAsk()
  end
  if window and window:IsShown() then s.seen = true end
  if s.paused then return nil end
  if s.lastAt then s.active = (s.active or 0) + math.min(now - s.lastAt, IDLE_PAUSE) end
  s.lastAt = now
  s.loots = (s.loots or 0) + 1
  s.n[src] = (s.n[src] or 0) + 1
  local z = zoneNow()
  s.zones[z] = (s.zones[z] or 0) + 1
  return s
end

local function addItem(id, qty, inRun)
  if ((loot and loot.run) or inRun) and db.run then   -- the dungeon run record counts everything looted inside
    local r = db.run
    r.items[id] = (r.items[id] or 0) + qty
    if ns.MarginRun then ns.MarginRun.changed() end
  end
  local s = db.current
  if inRun then return end   -- (won on a roll after the loot window closed: the run's, not a source's)
  if not (s and loot and loot.counted) or s.paused then return end
  local value = valueOf(id) * qty
  s.items[id] = (s.items[id] or 0) + qty
  s.itemSrc[id] = loot.src
  s.by[loot.src] = (s.by[loot.src] or 0) + value
  test(string.format("counted %dx item %d as %s, worth %s", qty, id, SOURCE_NAMES[loot.src] or loot.src, coins(value)))
  if refreshItems then refreshItems() end
  MT.update()
end

-- ---------------------------------------------------------------- spotting where loot came from
local CAST_SPELLS = {
  gather = { 2366, 2368, 3570, 11993, 2575, 2576, 3564, 10248 },  -- Herb Gathering, Mining (all ranks)
  skin = { 8613, 8617, 8618, 10768 },
  fish = { 7620, 7731, 7732, 18248 },
}
local CAST_FALLBACK = { ["Herb Gathering"] = "gather", ["Herbalism"] = "gather", ["Mining"] = "gather", ["Skinning"] = "skin", ["Fishing"] = "fish" }

local function spellName(id)
  if C_Spell and C_Spell.GetSpellName then return C_Spell.GetSpellName(id) end
  if GetSpellInfo then return (GetSpellInfo(id)) end
end

local function learnCastNames()
  for src, ids in pairs(CAST_SPELLS) do
    for _, id in ipairs(ids) do
      local ok, name = pcall(spellName, id)
      if ok and name then castNames[name] = src end
    end
  end
  for name, src in pairs(CAST_FALLBACK) do castNames[name] = castNames[name] or src end
end

-- What kind of trade good an item is: "gather" for herbs, ore, stone, gems and elementals; "skin" for leather.
local function itemKind(id)
  local _, _, _, _, _, classID, subclassID = GetInstant(id)
  if classID == 3 then return "gather" end
  if classID == 7 then
    if subclassID == 9 or subclassID == 7 or subclassID == 10 then return "gather" end
    if subclassID == 6 then return "skin" end
  end
end

local function lootItemIds()
  local ids = {}
  for i = 1, (GetNumLootItems and GetNumLootItems() or 0) do
    local link = GetLootSlotLink and GetLootSlotLink(i)
    local id = link and tonumber(link:match("item:(%d+)"))
    if id then ids[#ids + 1] = id end
  end
  return ids
end

local function inDungeon()
  if not IsInInstance then return false end
  local inside, kind = IsInInstance()   -- ("and" would keep only the first value)
  return inside and (kind == "party" or kind == "raid") or false
end

local function classify()
  local now = GetTime()
  local recent = lastCast and lastCast.src
  local age = lastCast and now - lastCast.at or 999
  local fishing = IsFishingLoot and IsFishingLoot()
  local guid
  if GetLootSourceInfo then   -- slot 1 can be the coins, so look through every slot for the source
    for slot = 1, math.max(GetNumLootItems and GetNumLootItems() or 0, 1) do
      guid = GetLootSourceInfo(slot)
      if guid then break end
    end
  end
  local kind = type(guid) == "string" and guid:match("^(%a+)%-") or nil
  local ids = lootItemIds()
  local kinds = {}
  for _, id in ipairs(ids) do local k = itemKind(id) if k then kinds[k] = true end end
  local src, why
  if fishing or (recent == "fish" and age <= FISH_WINDOW) then
    src, why = "fish", fishing and "fishing loot" or "after a Fishing cast"
  elseif kind == "Item" then
    src, why = nil, "opened from an item (disenchant, lockbox, clam)"
  elseif recent == "skin" and age <= CAST_WINDOW then
    src, why = "skin", "after a Skinning cast"
  elseif kind == "GameObject" then
    if recent == "gather" and age <= CAST_WINDOW then src, why = "gather", "node, after a gathering cast"
    elseif kinds.gather then src, why = "gather", "node with herbs/ore/gems"
    elseif inDungeon() then src, why = "dungeon", "chest or object in a dungeon"
    else src, why = "mobs", "chest or other object" end
  elseif kind == "Creature" or kind == "Vehicle" then
    if kinds.skin and not kinds.gather and #ids > 0 and not inDungeon() then
      src, why = "skin", "creature loot that is all leather"
    elseif inDungeon() then src, why = "dungeon", "mob in a dungeon"
    else src, why = "mobs", "mob loot" end
  elseif recent == "gather" and age <= CAST_WINDOW then
    src, why = "gather", "after a gathering cast"
  elseif #ids == 0 then
    src, why = nil, "nothing to loot and no source"
  else
    src, why = "mobs", "unknown source"
  end
  test(string.format("loot: source %s, fishing %s, last cast %s (%.1fs ago), %d items -> %s (%s)%s",
    tostring(guid), tostring(fishing and true or false), tostring(lastCast and lastCast.name), age, #ids,
    src and SOURCE_NAMES[src] or "not counted", why, (src and not db.sources[src]) and ", but that source is OFF" or ""))
  return src, guid, kind
end

-- "You receive loot: %sx%d." -> a Lua pattern
local function toPattern(fmt)
  if type(fmt) ~= "string" then return nil end
  local p = fmt:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1")
  p = p:gsub("%%%%s", "(.+)")
  p = p:gsub("%%%%d", "(%%d+)")
  return "^" .. p .. "$"
end
MT.toPattern = toPattern
local LOOT_MULTI = toPattern(LOOT_ITEM_SELF_MULTIPLE or "You receive loot: %sx%d.")
local LOOT_ONE = toPattern(LOOT_ITEM_SELF or "You receive loot: %s.")
local PUSH_MULTI = toPattern(LOOT_ITEM_PUSHED_SELF_MULTIPLE or "You receive item: %sx%d.")   -- quest rewards
local PUSH_ONE = toPattern(LOOT_ITEM_PUSHED_SELF or "You receive item: %s.")

local function parseLootMessage(msg, pushed)
  local link, qty = msg:match(pushed and PUSH_MULTI or LOOT_MULTI)
  if not link then link = msg:match(pushed and PUSH_ONE or LOOT_ONE) qty = 1 end
  local id = link and tonumber(link:match("item:(%d+)"))
  if id then return id, tonumber(qty) or 1 end
end
MT.parseLootMessage = parseLootMessage

-- "Your share of the loot is 1 Gold, 23 Silver, 4 Copper." -> 12304 (copper), in the game's own words for
-- gold, silver and copper (GOLD_AMOUNT is "%d Gold" in English).
local function amountPattern(fmt, fallback)
  fmt = type(fmt) == "string" and fmt or fallback
  return (fmt:gsub("([%(%)%.%+%-%*%?%[%]%^%$])", "%%%1"):gsub("%%d", "(%%d+)"))
end
local MONEY_PARTS = {
  { amountPattern(GOLD_AMOUNT, "%d Gold"), 10000 },
  { amountPattern(SILVER_AMOUNT, "%d Silver"), 100 },
  { amountPattern(COPPER_AMOUNT, "%d Copper"), 1 },
}
function MT.moneyFromText(msg)
  local c = 0
  for _, p in ipairs(MONEY_PARTS) do
    local n = msg:match(p[1])
    if n then c = c + tonumber(n) * p[2] end
  end
  return c
end

local function lootActive()
  if not loot then return false end
  if loot.closedAt and GetTime() - loot.closedAt > AFTER_CLOSE then loot = nil return false end
  return true
end

local function holdCorpse(guid, counted)
  local now, n, oldest = GetTime(), 0, nil
  for g, h in pairs(held) do
    if now - h.at > HOLD_SECS then held[g] = nil
    else
      n = n + 1
      if not oldest or h.at < held[oldest].at then oldest = g end
    end
  end
  if n >= HOLD_MAX and oldest then held[oldest] = nil end
  local h = held[guid] or { items = {}, money = 0 }
  h.at = now
  if counted then h.s = db.current end
  held[guid] = h
end

-- The skinned corpse's drops join Skinning. If Mobs counted them in this session already, they move out of Mobs
-- (and its looted gold), so nothing counts twice.
local function moveDrops(guid)
  local h = held[guid]
  held[guid] = nil
  local s = db.current
  if not (h and s and loot and loot.counted) or s.paused then return end
  if GetTime() - h.at > HOLD_SECS then return end
  local before = h.s == s
  local value = 0
  for id, q in pairs(h.items) do
    local v = valueOf(id) * q
    value = value + v
    if before then
      s.by.mobs = math.max(0, (s.by.mobs or 0) - v)
    else
      s.items[id] = (s.items[id] or 0) + q
    end
    s.itemSrc[id] = "skin"
  end
  local coinsIn = h.money or 0
  if before and coinsIn > 0 then s.money = math.max(0, (s.money or 0) - coinsIn) end
  value = value + coinsIn
  if value <= 0 then return end
  s.by.skin = (s.by.skin or 0) + value
  s.drops = (s.drops or 0) + value
  test("the skinned beast's drops count as Skinning: " .. coins(value) .. (before and " (moved from Mobs)" or ""))
  if refreshItems then refreshItems() end
  MT.update()
end
MT.heldCorpses = function() return held end

local function onLootOpen()
  if loot and not loot.closedAt then return end   -- LOOT_READY and LOOT_OPENED both fire
  if db.run and ns.MarginRun and ns.MarginRun.lootedFrom then pcall(ns.MarginRun.lootedFrom) end   -- a rare's corpse says it's dead
  local src, guid, kind = classify()
  loot = { src = src, money = GetMoney() }
  if src and db.sources[src] then
    loot.counted = touchSession(src) ~= nil
  end
  if type(guid) == "string" and (kind == "Creature" or kind == "Vehicle") then
    if src == "mobs" then
      loot.hold = guid
      holdCorpse(guid, loot.counted)
    elseif src == "skin" and held[guid] then
      moveDrops(guid)
    end
  end
  if src and db.run and db.run.inAt then
    loot.run = true
    db.run.loots = (db.run.loots or 0) + 1
    if not db.run.alone then db.run.size = math.max(db.run.size or 1, GetNumGroupMembers and GetNumGroupMembers() or 1) end   -- (alone: MarginFarm)
  end
  if src == "gather" and ns.MarginRoute and ns.MarginRoute.gathered then
    ns.MarginRoute.gathered(lootItemIds())
  end
  if src == "gather" and db.nodeLog and ns.MarginUI.on("gather") then MT.recordNode() end
end

-- ---------------------------------------------------------------- the window

local function text(parent, template, size, r, g, b)
  local fs = parent:CreateFontString(nil, "OVERLAY", template or "GameFontHighlight")
  if size then
    local font, _, flags = fs:GetFont()
    fs:SetFont(font, size, flags)
  end
  if r then fs:SetTextColor(r, g, b) end
  return fs
end

local function smallButton(parent, label, tipText, onClick)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(16, 16)
  b.label = text(b, "GameFontNormalSmall")
  b.label:SetPoint("CENTER")
  b.label:SetText(label)
  b.label:SetTextColor(ns.MarginUI.rgb("gold"))
  b:SetScript("OnEnter", function(self)
    self.label:SetTextColor(1, 1, 1)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText(tipText)
    GameTooltip:Show()
  end)
  b:SetScript("OnLeave", function(self) self.label:SetTextColor(ns.MarginUI.rgb("gold")) GameTooltip:Hide() end)
  b:SetScript("OnClick", onClick)
  if ns.MarginUI then ns.MarginUI.press(b, b.label) ns.MarginUI.pad(b, 5) end
  return b
end

local function textButton(parent, label, width, onClick)
  local b = CreateFrame("Button", nil, parent)   -- 1.7.21: a hairline pill
  b:SetSize(width, 17)
  b.label = text(b, "GameFontNormalSmall")
  ns.MarginUI.buttonFont(b.label, 9)
  b.label:SetPoint("CENTER")
  ns.MarginUI.solidButton(b, b.label)
  b.label:SetText(label)
  ns.MarginUI.fit(b, b.label, 16, width)
  b:SetScript("OnClick", onClick)
  if ns.MarginUI then ns.MarginUI.press(b, b.label) ns.MarginUI.pad(b, 2) end
  return b
end

-- Bottom-right grip that resizes the window by dragging, like most addons (Margin's windows have fixed layouts: dragging
-- changes its scale), keeping its top-left corner put. Only this window: it was every Margin window at once until 01/01/2027
-- (Zach: "Resizing the route runner resizes the entire Margin window. Needs to be unique."). key: what its size is kept
-- under (nil: by its name). done: what keeps its place.
local keepAnchor = {}
local function sizeGrip(f, pinned, key, done)
  if pinned then keepAnchor[f] = true end
  local g = CreateFrame("Button", nil, f)
  g:SetSize(16, 16)
  g:SetPoint("BOTTOMRIGHT", -2, 2)
  g:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
  g:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
  g:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
  local left, top
  g:SetScript("OnMouseDown", function()
    local eff = f:GetEffectiveScale()
    left, top = f:GetLeft() * eff, f:GetTop() * eff
    g:SetScript("OnUpdate", function()
      local cx = GetCursorPosition()
      local parent = UIParent:GetEffectiveScale()
      local v = MT.setSize(f, (cx - left) / f:GetWidth() / parent, key)
      if not keepAnchor[f] then   -- windows pinned to another frame (the auction house panel) keep their anchor
        f:ClearAllPoints()
        f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left / (v * parent), top / (v * parent))
      end
    end)
  end)
  g:SetScript("OnMouseUp", function()
    if g:GetScript("OnUpdate") and done then done(f) end
    g:SetScript("OnUpdate", nil)
  end)
  g:SetScript("OnEnter", function()
    GameTooltip:SetOwner(g, "ANCHOR_RIGHT")
    GameTooltip:SetText("Drag to resize")
    GameTooltip:AddLine(string.format("This window: %d%%. All of them: Settings > Look.", math.floor(MT.sizeOf(f, key) * 100 + 0.5)), ns.MarginUI.rgb("grey"))
    GameTooltip:Show()
  end)
  g:SetScript("OnLeave", function() GameTooltip:Hide() end)
  return g
end

local function buildWindow()
  local f = CreateFrame("Frame", "MarginToolsGold", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
  f:SetSize(270, 74)
  f:SetFrameStrata("MEDIUM")
  if ns.MarginUI and ns.MarginUI.overHome then ns.MarginUI.overHome(f, "MEDIUM") end
  f:SetClampedToScreen(true)
  f:EnableMouse(true)
  f:SetMovable(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", f.StartMoving)
  f:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    local point, _, rel, x, y = self:GetPoint()
    db.point = { point, rel, x, y }
  end)
  local p = db.point
  if p then f:SetPoint(p[1], UIParent, p[2], p[3], p[4]) else f:SetPoint("TOPRIGHT", -220, -200) end
  if f.SetBackdrop then
    f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
    f:SetBackdropColor(ns.MarginUI.rgb("navy", 1))
    f:SetBackdropBorderColor(ns.MarginUI.rgb("line", 1))
  end
  if ns.MarginUI then ns.MarginUI.round(f, 6) end

  f.title = text(f, "GameFontNormalSmall")
  if TITLE_FONT then f.title:SetFont(TITLE_FONT, 11, "") end
  f.title:SetPoint("TOPLEFT", 9, -7)
  f.title:SetText("GOLD")   -- one window with two tabs (8 Dec): Session here, This week (the ledger)
  f.title:SetTextColor(ns.MarginUI.rgb("gold"))
  f.band = ns.MarginUI.band(f, 21, 1, 1)   -- title band (1.7.13)
  f.saveSpot = function()
    local point, _, rel, x, y = f:GetPoint()
    if point then db.point = { point, rel, x, y } end
  end
  if ns.MarginUI.goldTabs then ns.MarginUI.goldTabs(f, "session") end

  f.close = smallButton(f, "x", "Hide, a route's arrow too (/margin gold brings it back)", function() f:Hide() end)
  f.close:SetPoint("TOPRIGHT", -4, -3)
  f.pause = smallButton(f, "II", "Pause or resume counting", function() MT.togglePause() end)
  f.pause:SetPoint("RIGHT", f.close, "LEFT", -2, 0)
  f.more = smallButton(f, "+", "Show or hide the items", function()
    db.compact = not db.compact
    MT.layout()
  end)
  f.more:SetPoint("RIGHT", f.pause, "LEFT", -2, 0)

  f.rate = text(f, "GameFontNormalLarge", 16, 1, 1, 1)   -- the big number: white (1.9: gold is for buttons and titles)
  f.rate:SetPoint("TOPLEFT", 9, -24)
  f.rateLabel = text(f, "GameFontHighlightSmall", nil, ns.MarginUI.rgb("grey"))
  f.rateLabel:SetPoint("BOTTOMLEFT", f.rate, "BOTTOMRIGHT", 5, 2)
  f.rateLabel:SetText("/hr")
  f.where = text(f, "GameFontHighlightSmall", nil, ns.MarginUI.rgb("grey"))
  f.where:SetPoint("TOPRIGHT", -9, -28)
  f.where:SetPoint("LEFT", f.rateLabel, "RIGHT", 8, 0)   -- (a long zone stops before the number)
  f.where:SetWordWrap(false)
  f.ruler = text(f, "GameFontHighlightSmall")
  f.ruler:Hide()
  f.where:SetJustifyH("RIGHT")
  f.age = text(f, "GameFontHighlightSmall", nil, 0.88, 0.63, 0.38)   -- "Prices are 5 days old" (own line, when shown)
  f.age:SetPoint("TOPLEFT", 9, -64)
  f.age:Hide()
  f.earned = text(f, "GameFontHighlightSmall")
  f.earned:SetPoint("TOPLEFT", 9, -50)
  f.earned:SetWidth(252)
  f.earned:SetJustifyH("LEFT")

  -- expanded part
  f.detail = CreateFrame("Frame", nil, f)
  f.detail:SetPoint("TOPLEFT", 0, -66)
  f.detail:SetPoint("RIGHT")
  f.detail:SetHeight(10)
  local d = f.detail
  d.line = d:CreateTexture(nil, "ARTWORK")
  d.line:SetColorTexture(ns.MarginUI.rgb("line", 0.9))   -- 1.9: a hairline
  d.line:SetPoint("TOPLEFT", 8, 0)
  d.line:SetPoint("TOPRIGHT", -8, 0)
  d.line:SetHeight(1)
  d.sources = text(d, "GameFontHighlightSmall", nil, ns.MarginUI.rgb("grey"))
  d.sources:SetPoint("TOPLEFT", 9, -6)
  d.sources:SetWidth(252)
  d.sources:SetJustifyH("LEFT")
  d.rows = {}
  for i = 1, ITEM_ROWS do
    local r = CreateFrame("Frame", nil, d)
    r:SetSize(252, 16)
    r:SetPoint("TOPLEFT", 9, -22 - (i - 1) * 17)
    -- 1.7.21: each row tinted by the item's quality, like the quick buy and sell windows
    r.bg = r:CreateTexture(nil, "BACKGROUND")
    r.bg:SetPoint("TOPLEFT", -4, 1)
    r.bg:SetPoint("BOTTOMRIGHT", 4, -1)
    r.bg:SetColorTexture(1, 1, 1, 0.08)
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(14, 14)
    r.icon:SetPoint("LEFT")
    r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    r.name = text(r, "GameFontHighlightSmall", 11)
    r.name:SetPoint("LEFT", r.icon, "RIGHT", 5, 0)
    r.name:SetWidth(108)
    r.name:SetJustifyH("LEFT")
    r.name:SetWordWrap(false)
    r.qty = text(r, "GameFontHighlightSmall", nil, ns.MarginUI.rgb("grey"))
    r.qty:SetPoint("LEFT", r.name, "RIGHT", 2, 0)
    r.qty:SetWidth(48)   -- ("smelt x14" on one line)
    r.qty:SetWordWrap(false)
    r.qty:SetJustifyH("RIGHT")
    r.value = text(r, "GameFontHighlightSmall", 11)
    r.value:SetPoint("RIGHT")
    r.value:SetJustifyH("RIGHT")
    r.hint = text(r, "GameFontHighlightSmall", 10, 0.42, 0.85, 0.47)
    r:EnableMouse(true)
    local function enter(self)
      if not self.id then return end
      GameTooltip:SetOwner(self, "ANCHOR_LEFT")
      GameTooltip:SetItemByID(self.id)
      if self.tip then GameTooltip:AddLine(self.tip, 0.42, 0.85, 0.47, true) end
      GameTooltip:Show()
    end
    r:SetScript("OnEnter", enter)
    r.redrawTip = enter   -- (Shift pressed: with that line again, MarginUI)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
    d.rows[i] = r
  end
  d.footer = text(d, "GameFontDisableSmall")
  d.footer:SetJustifyH("LEFT")
  d.code = textButton(d, "Copy session code", 118, function() MT.showCode() end)
  d.reset = textButton(d, "New session", 84, function() endSession(" (new session started)") MT.update() refreshItems() end)
  d.box = CreateFrame("EditBox", nil, d, "InputBoxTemplate")
  d.box:SetSize(240, 18)
  d.box:SetAutoFocus(false)
  d.box:SetScript("OnEscapePressed", function(self) self:ClearFocus() self:Hide() end)
  d.box:SetScript("OnEditFocusLost", function(self) self:Hide() end)
  d.box:Hide()

  local elapsed = 0
  f:SetScript("OnUpdate", function(_, dt)
    elapsed = elapsed + dt
    if elapsed >= 1 then elapsed = 0 MT.update() end
  end)
  f:SetScript("OnShow", function() MT.update() refreshItems() end)
  f:SetScale(MT.sizeOf(f))
  f.grip = sizeGrip(f, false, nil, function()
    local point, _, rel, x, y = f:GetPoint()
    if point then db.point = { point, rel, x, y } end
  end)
  if ns.MarginUI.escapable then ns.MarginUI.escapable(f) end   -- Esc closes it, like every Margin window
  f:Hide()
  return f
end

-- Height of the top part (gold per hour and the earned line, plus the old-prices line when it shows).
function MT.headerHeight()
  return 66 + ((window and window.age and window.age:IsShown()) and 14 or 0)
end

function MT.layout()
  if not window then return end
  local d = window.detail
  -- A running farm route adds its section under the gold per hour (MarginRoute.lua).
  local top = MT.headerHeight() + (ns.MarginRoute and ns.MarginRoute.sectionHeight and ns.MarginRoute.sectionHeight() or 0)
  d:ClearAllPoints()
  d:SetPoint("TOPLEFT", 0, -top)
  d:SetPoint("RIGHT")
  window.more.label:SetText(db.compact and "+" or "-")
  if db.compact then
    d:Hide()
    window:SetHeight(top)
    return
  end
  d:Show()
  local shown = 0
  for _, r in ipairs(d.rows) do if r:IsShown() then shown = shown + 1 end end
  -- (where the gold came from can take two lines: the items start under it)
  local more = math.max(0, math.ceil((tonumber((d.sources:GetStringHeight())) or 0) - 13))
  if rawget(d, "down") ~= more then
    d.down = more
    for i, r in ipairs(d.rows) do r:SetPoint("TOPLEFT", 9, -22 - more - (i - 1) * 17) end
  end
  local y = -22 - more - shown * 17 - 4
  d.footer:ClearAllPoints()
  d.footer:SetPoint("TOPLEFT", 9, y)
  d.code:ClearAllPoints()
  d.code:SetPoint("TOPLEFT", 9, y - 14)
  d.reset:ClearAllPoints()
  ns.MarginUI.after(d.reset, d.code)
  d.box:ClearAllPoints()
  d.box:SetPoint("TOPLEFT", 14, y - 36)
  window:SetHeight(top + (-y) + 14 + 18 + (d.box:IsShown() and 24 or 0) + 8)
end

-- How old the prices in Prices.lua are, in days (nil if unknown). Margin Tools gets new prices every day.
local function priceAgeDays()
  local y, m, d = tostring(ns.MarginPrices and ns.MarginPrices.date or ""):match("^(%d+)-(%d+)-(%d+)")
  if not y then return nil end
  local made = time({ year = tonumber(y), month = tonumber(m), day = tonumber(d), hour = 12 })
  return made and math.floor((time() - made) / 86400) or nil
end
MT.priceAgeDays = priceAgeDays

function MT.update()
  if not (window and window:IsShown()) then return end
  local age = priceAgeDays()
  local old = age and age > 3 or false
  if old then window.age:SetText(string.format("Prices are %d days old: update Margin Tools.", age)) end
  if old ~= window.age:IsShown() then window.age:SetShown(old) MT.layout() end
  local s = db.current
  if not s then
    window.rate:SetText(coins(0))
    window.where:SetText(zoneNow())
    window.earned:SetText("Starts when you gather, skin or fish.")
    window.pause.label:SetText("II")
    return
  end
  window.rate:SetText(coins(perHour(s), true))
  -- the zone beside the time, where both fit
  local at, ruler = s.paused and "|cffff6060paused|r" or clock(activeSeconds(s)), window.ruler
  ruler:SetText(topZone(s) .. " · " .. at)
  local room = 252 - (window.rate:GetStringWidth() or 0) - (window.rateLabel:GetStringWidth() or 0) - 15
  window.where:SetText((ruler:GetStringWidth() or 0) <= room and topZone(s) .. " · " .. at or at)
  local nodes = (s.n.gather or 0) + (s.n.skin or 0)
  local mins = math.max(activeSeconds(s), 60) / 3600
  local bits = { "Earned " .. coins(totalOf(s), true) }
  if nodes > 0 then bits[#bits + 1] = string.format("%d nodes (%d/hr)", nodes, math.floor(nodes / mins + 0.5)) end
  if (s.n.fish or 0) > 0 then bits[#bits + 1] = string.format("%d catch%s", s.n.fish, s.n.fish == 1 and "" or "es") end
  if (s.n.quest or 0) > 0 then bits[#bits + 1] = string.format("%d quest%s", s.n.quest, s.n.quest == 1 and "" or "s") end
  window.earned:SetText(table.concat(bits, " · "))
  window.pause.label:SetText(s.paused and ">" or "II")
end

refreshItems = function()
  if not (window and window:IsShown()) then return end
  local d, s = window.detail, db.current
  local list = {}
  if s then
    for id, q in pairs(s.items) do list[#list + 1] = { id = id, qty = q, value = valueOf(id) * q } end
    table.sort(list, function(a, b) return a.value > b.value end)
    local by = {}
    for _, src in ipairs(SOURCE_ORDER) do
      if (s.by[src] or 0) > 0 then
        local line = SOURCE_NAMES[src] .. " " .. coins(s.by[src], true)
        if src == "skin" and (s.drops or 0) > 0 then
          line = line .. " " .. ns.MarginUI.S.text .. "(" .. coins(s.drops, true) .. " " .. ns.MarginUI.S.text .. "from the beasts' drops)|r"
        end
        by[#by + 1] = line
      end
    end
    if (s.money or 0) > 0 then by[#by + 1] = "Looted gold " .. coins(s.money, true) end
    d.sources:SetText(#by > 0 and table.concat(by, " · ") or "Nothing counted yet.")
  else
    d.sources:SetText("Nothing counted yet.")
  end
  for i, r in ipairs(d.rows) do
    local it = list[i]
    if it then
      local name, _, quality = GetInfo(it.id)
      r.id = it.id
      r.icon:SetTexture(GetIcon(it.id) or 134400)
      local color = quality and ns.MarginUI.RARITY[quality]
      r.name:SetText(name or ("item " .. it.id))
      if color then r.name:SetTextColor(color.r, color.g, color.b) else r.name:SetTextColor(1, 1, 1) end
      if color then r.bg:SetColorTexture(color.r, color.g, color.b, 0.10) else r.bg:SetColorTexture(1, 1, 1, 0.08) end
      r.qty:SetText("x" .. it.qty)
      r.value:SetText(coins(it.value, true))
      local gain, bar = smeltGain(it.id, it.qty)
      if gain and gain > 0 then
        local barName = GetInfo(bar) or "bars"
        r.tip = "Smelt into " .. barName .. ": about " .. coins(gain) .. " more than selling the ore."
        r.qty:SetText("|cff6bd978smelt|r x" .. it.qty)
      else
        r.tip = nil
      end
      r:Show()
    else
      r.id = nil
      r:Hide()
    end
  end
  local date = ns.MarginPrices and ns.MarginPrices.date
  local y, mo, dd = tostring(date or ""):match("^(%d+)-(%d+)-(%d+)")
  if y then date = mo .. "/" .. dd .. "/" .. y end   -- 12/08/2026, as everywhere
  d.footer:SetText("Prices: " .. houseLabel() .. (date and date ~= "" and (" · " .. date) or " · vendor only"))
  MT.layout()
end

function MT.showCode()
  local s = db.current or db.history[#db.history]
  if not s then say("no session yet.") return end
  local box = window.detail.box
  box:SetText(sessionCode(s))
  box:Show()
  MT.layout()
  box:SetFocus()
  box:HighlightText()
  say("session code selected: press Ctrl+C, then paste it into the calculator on " .. (ns.MARGIN_SITE or "margintools.app") .. ".")
end

function MT.show()
  setup()
  if ns.MarginUI and ns.MarginUI.used then ns.MarginUI.used("gold") end
  window = window or buildWindow()
  window:Show()
  if ns.MarginUI and ns.MarginUI.surface then ns.MarginUI.surface(window) end   -- open already, but under the home window
  if db.current then db.current.seen = true end   -- its end gets a line in chat (endSession)
  MT.layout()
end

-- For MarginRoute.lua: the gold window (built if needed), item values, and the current gold per hour.
function MT.window()
  setup()
  window = window or buildWindow()
  return window
end
MT.valueOf = function(id) return valueOf(id) end
function MT.rate()
  local s = db and db.current
  if not s then return nil, 0 end
  return perHour(s), activeSeconds(s)
end

-- For the home screen (MarginHome.lua): the current session (or the last one), and a few helpers.
function MT.summary()
  setup()
  local s, live = db.current, true
  if not s then s, live = db.history[#db.history], false end
  if not s then return nil end
  local nodes = 0
  for _, c in pairs(s.n or {}) do nodes = nodes + c end
  return { rate = perHour(s), total = totalOf(s), secs = activeSeconds(s), zone = topZone(s), nodes = nodes, live = live }
end
function MT.statsOf(s) return { rate = perHour(s), total = totalOf(s), secs = activeSeconds(s), zone = topZone(s), start = s.start } end   -- a finished session (2.0)
MT.coins = function(c, short) return coins(c, short) end
MT.clock = function(secs) return clock(secs) end
MT.houseLabel = function() setup() return houseLabel() end
-- In a sentence or a small space: "Horde PvP" (the ruleset alone wouldn't say what it is).
MT.houseShort = function(name) return (tostring(name or MT.houseLabel()):gsub(" %(.-%)$", ""):gsub(" \194\183 ", " ")) end
-- Window size (Settings -/+ on the home screen, /margin size): one scale for every Margin Tools window, for big
-- screens like 1440p and 4K. Stored as db.scale, 0.7 to 2.
local SCALED = { "MarginToolsSettings", "MarginToolsNote", "MarginToolsDisenchantMore", "MarginToolsHome", "MarginToolsGold", "MarginToolsArrow", "MarginToolsAuctionStrip", "MarginToolsShopPaste", "MarginToolsProfessiontrade", "MarginToolsProfessioncraft", "MarginToolsProfessionmodern", "MarginToolsUploadCode", "MarginToolsLedger", "MarginToolsRuns", "MarginToolsWelcome" }
MT.onScale = {}   -- windows with a size of their own on top of it (Real Quick): functions, called after a change
MT.sizeGrip = function(f, ...) return sizeGrip(f, ...) end
MT.scale = function() setup() return db.scale or 1 end
-- Windows laid out for small text (10 and 11) are a fifth bigger, so theirs is as big as the main window's 12 and 13 (Zach,
-- 01/01/2027: "make sure text size is consistent"); their buttons are made a size smaller (UI.small), so those match too.
local BIGGER = 1.2
local COMPACT = { MarginToolsGold = true, MarginToolsRuns = true, MarginToolsLedger = true, MarginToolsShopPaste = true, MarginToolsProfession = true,
  MarginToolsUploadCode = true, MarginToolsWelcome = true, MarginScannerWelcome = true }
-- (their places were saved in their own, smaller size: the same spot on screen once more)
function MT.samePlaces()
  if db.biggerAt then return end
  db.biggerAt = 1
  local pos = type(db.pos) == "table" and db.pos or {}
  for _, p in pairs({ db.point or false, pos.goldRuns or false, pos.ledger or false, pos.paste or false, pos.upload or false }) do
    if type(p) == "table" then for i = #p - 1, #p do if tonumber(p[i]) then p[i] = p[i] / BIGGER end end end
  end
end
-- A window's own size, as a share of the one they all have: the slider in Settings still makes all of them bigger or smaller.
-- The profession window's panels are one.
local function keyOf(f)
  for _, name in ipairs(SCALED) do if _G[name] == f then return (name:gsub("^(MarginToolsProfession).*", "%1")) end end
end
function MT.sizeOf(f, key)
  setup()
  key = key or keyOf(f)
  local s = type(db.sizes) == "table" and key and tonumber(db.sizes[key]) or 1
  if key and COMPACT[key] then s = s * BIGGER end
  return math.floor(math.max(0.5, math.min(2.5, (db.scale or 1) * s)) * 100 + 0.5) / 100
end
function MT.setSize(f, v, key)
  setup()
  key = key or keyOf(f)
  if not key then return MT.setScale(v) end
  v = math.floor(math.max(0.5, math.min(2.5, v)) * 100 + 0.5) / 100
  db.sizes = type(db.sizes) == "table" and db.sizes or {}
  local share = v / (db.scale or 1) / (COMPACT[key] and BIGGER or 1)
  db.sizes[key] = math.abs(share - 1) > 0.004 and share or nil
  f:SetScale(v)
  for _, name in ipairs(SCALED) do
    local w = _G[name]
    if w and w ~= f and w.SetScale and keyOf(w) == key then w:SetScale(v) end
  end
  return v
end
MT.setScale = function(v)
  setup()
  v = math.floor(math.max(0.7, math.min(2, v)) * 100 + 0.5) / 100   -- smooth: any size from 70% to 200%
  db.scale = v ~= 1 and v or nil
  for _, name in ipairs(SCALED) do
    local f = _G[name]
    if f and f.SetScale then f:SetScale(MT.sizeOf(f)) end
  end
  for _, fn in ipairs(MT.onScale) do pcall(fn, v) end
  return v
end
MT.houseChoices = function() setup() return houseChoices() end
MT.setHouse = function(key)
  setup()
  db.house = key
  keepHouse()
  if ns.MarginAuction and ns.MarginAuction.warm then ns.MarginAuction.warm() end
  say("prices now from: " .. houseLabel() .. ". New loot uses these prices.")
  if refreshItems then refreshItems() end
end
function MT.copyCode()
  MT.show()
  db.compact = false
  MT.layout()
  MT.showCode()
end
function MT.db() setup() return db end

function MT.togglePause()
  local s = db.current
  if not s then say("nothing to pause yet.") return end
  if s.paused then
    s.paused = nil
    s.lastAt = time()
    say("counting again.")
  else
    s.active = activeSeconds(s)
    s.paused = true
    say("paused. The clock is stopped and nothing is counted until you resume.")
  end
  MT.update()
end

-- ---------------------------------------------------------------- commands (/margin gold, /margin house)
local function onOff(word) if word == "on" then return true elseif word == "off" then return false end end

-- Commands of a part turned off in Settings > Features say so instead of opening it (1.9)
local CMD_FEATURE = { gold = "gold", ledger = "ledger", route = "gather", arrow = "gather", sparkle = "gather", nodes = "gather",
  runs = "dungeons", tracker = "dungeons", cd = "cds", cooldowns = "cds", de = "de", note = "note", undercut = "ah", mail = "ah",
  ah = "ah", prof = "craft", profession = "craft", craftnext = "craft", disenchant = "de" }
function MT.command(cmd, rest)
  local fk = CMD_FEATURE[cmd]
  if fk and ns.MarginUI.on and not ns.MarginUI.on(fk) then
    for _, f in ipairs(ns.MarginUI.FEATURES or {}) do
      if f[1] == fk then say(f[2] .. " is turned off. Turn it on in Settings > Features.") end
    end
    return true
  end
  if cmd == "mapdump" then
    setup()
    if rest == "clear" then   -- the grids are large: remove them once they've been sent
      MarginScannerDB.mapdump = nil
      say("map dump cleared from your saved data.")
    else
      MT.mapDump()
    end
    return true
  end
  if cmd == "runs" then setup() MT.runsCommand(rest) return true end
  if cmd == "tracker" then setup() if ns.MarginRun then ns.MarginRun.command(rest) end return true end
  if cmd == "nodes" then
    setup()
    local v = onOff((rest or ""):match("^(%S*)"))
    if v ~= nil then db.nodeLog = v end
    say("recording where you gather nodes is " .. (db.nodeLog and "ON" or "OFF") .. string.format(" (%d saved). ", #db.nodes) ..
      "It helps Margin check its farm routes when you upload your file. /margin nodes on|off")
    return true
  end
  if cmd == "route" then setup() if ns.MarginRoute then ns.MarginRoute.command(rest) end return true end
  if cmd == "arrow" then setup() if ns.MarginRoute then ns.MarginRoute.arrowCommand(rest) end return true end
  if cmd == "minimap" then setup() if ns.MarginMinimap then ns.MarginMinimap.command(rest) end return true end
  if cmd == "ah" then setup() if ns.MarginAuction then ns.MarginAuction.command(rest) end return true end
  if cmd == "ledger" then setup() if ns.MarginLedger then ns.MarginLedger.command(rest) end return true end
  if cmd == "bug" or cmd == "report" then setup() if ns.MarginReport then ns.MarginReport.open() end return true end
  if cmd == "errors" then
    setup()
    local E = ns.MarginErrors
    if not E then return true end
    if (rest or ""):match("^clear") then E.clear() say("error notes cleared.") return true end
    local list = E.list()
    if #list == 0 then say("no Margin Tools errors noted. Thanks for playing bug-free.") return true end
    say(#list .. " Margin Tools error" .. (#list == 1 and "" or "s") .. " noted (they go with your next upload code to help fix them). /margin errors clear")
    for i = #list, math.max(1, #list - 4), -1 do
      local e = list[i]
      say(string.format("%dx in %s: %s", e.n, e.v, e.msg))
    end
    return true
  end
  if cmd == "undercut" then setup() if ns.MarginUndercut then ns.MarginUndercut.command(rest) end return true end
  if cmd == "mail" then setup() if ns.MarginMail then ns.MarginMail.command(rest) end return true end
  if cmd == "craftnext" then
    setup()
    local v = onOff((rest or ""):match("^(%S*)"))
    if v == true then db.craftNext = nil elseif v == false then db.craftNext = false end
    say("Ready to craft in the profession window is " .. (db.craftNext == false and "OFF" or "ON") .. ". /margin craftnext on|off")
    return true
  end
  if cmd == "lag" then if ns.MarginUI then ns.MarginUI.lag(say) end return true end
  if cmd == "perf" then
    setup()
    if ns.MarginUI then
      if (rest or ""):match("^reset") then ns.MarginUI.perfReset() say("perf count reset.") else ns.MarginUI.perfReport(say) end
    end
    return true
  end
  if cmd == "settings" or cmd == "options" or cmd == "config" then setup() if ns.MarginSettings then ns.MarginSettings.toggle() end return true end
  if cmd == "cd" or cmd == "cooldowns" then setup() if ns.MarginCooldowns then ns.MarginCooldowns.command(rest) end return true end
  if cmd == "alts" then setup() if ns.MarginBags then ns.MarginBags.command(rest) end return true end
  if cmd == "art" then setup() if ns.MarginItems and ns.MarginItems.artShow then ns.MarginItems.artShow() end return true end   -- 1.9: loading screens to screenshot
  if cmd == "find" or cmd == "search" then   -- /margin find Runecloth: the home screen's search, filled in
    setup()
    if ns.MarginHome and ns.MarginHome.find then ns.MarginHome.find(rest or "") end
    return true
  end
  if cmd == "esc" then   -- which Margin windows Esc will close, in order (for checking Esc in game)
    local st = ns.MarginUI and ns.MarginUI.escStack and ns.MarginUI.escStack() or {}
    if #st == 0 then say("Esc: no Margin windows open.") return true end
    for i = #st, 1, -1 do
      local w = st[i]
      local ok, strata = pcall(w.GetFrameStrata, w)
      say(string.format("Esc %d: %s (%s, %s)", #st - i + 1, (w.GetName and w:GetName()) or "window", ok and strata or "?", w:IsShown() and "open" or "closed"))
    end
    local p = _G.MarginToolsEscape
    say("Esc helper is " .. ((p and p:IsShown()) and "ready" or "NOT ready"))
    return true
  end
  if cmd == "reset" and (rest or ""):match("^windows?") then
    setup()
    if ns.MarginUI and ns.MarginUI.resetWindows then ns.MarginUI.resetWindows() end
    say("every Margin window is back where it started. Ones that are open move after /reload.")
    return true
  end
  if cmd == "dock" then
    setup()
    if ns.MarginUI and ns.MarginUI.dock then ns.MarginUI.dock() end
    say("the auction house and profession panels are back in their usual spot.")
    return true
  end
  if cmd == "theme" then
    setup()
    local want = ((rest or ""):match("^(%S*)") or ""):lower()
    if ns.MarginUI and ns.MarginUI.THEMES[want] then
      db.theme = want ~= "margin" and want or nil
      if ns.MarginUI.themeName() ~= want then
        ns.MarginUI.reloadPrompt(string.upper(ns.MarginUI.THEMES[want].name) .. " THEME", "Reload your interface to see it.")
      else
        say(ns.MarginUI.THEMES[want].name .. " is already your theme.")
      end
    else
      say("theme: " .. ((ns.MarginUI and ns.MarginUI.THEMES[ns.MarginUI.themeName()] or {}).name or "Margin") .. ". /margin theme margin|graphite")
    end
    return true
  end
  if cmd == "sparkle" then setup() if ns.MarginSparkle then ns.MarginSparkle.command(rest) end return true end
  if cmd == "prof" or cmd == "profession" then setup() if ns.MarginProfession then ns.MarginProfession.command(rest) end return true end
  if cmd == "upload" or cmd == "code" then setup() if ns.MarginHome and ns.MarginHome.uploadCode then ns.MarginHome.uploadCode(rest == "all") end return true end
  if cmd == "list" or cmd == "shop" then setup() if ns.MarginShop then ns.MarginShop.command(rest) end return true end
  if cmd == "de" or cmd == "disenchant" then setup() if ns.MarginDisenchant then ns.MarginDisenchant.command(rest) end return true end
  if cmd == "size" then
    setup()
    local a = (rest or ""):match("^(%S*)")
    local cur = db.scale or 1
    local v = a == "+" and cur + 0.1 or a == "-" and cur - 0.1 or (tonumber(a) and (tonumber(a) > 5 and tonumber(a) / 100 or tonumber(a)))
    if v then MT.setScale(v) end
    say(string.format("window size %d%%. /margin size 120 (from 70 to 200), or drag the bottom-right corner of one window for just that one.",
      math.floor((db.scale or 1) * 100 + 0.5)))
    return true
  end
  if cmd ~= "gold" and cmd ~= "house" then return false end
  setup()
  local a, b = (rest or ""):match("^(%S*)%s*(.-)$")
  if cmd == "house" then
    local choices = houseChoices()
    if #choices == 0 then say("this copy has no auction prices yet, so items count at vendor prices.") return true end
    local n = tonumber(a)
    if a == "avg" or a == "average" or a == "auto" then
      db.house, db.houseBase = nil, nil
      local who = ns.MarginHouse and ns.MarginHouse.who and ns.MarginHouse.who()
      if who and type(db.houseOf) == "table" then db.houseOf[who] = nil end
    elseif n and choices[n] then
      db.house = choices[n].key
      keepHouse()
    else
      if ns.MarginHome and ns.MarginHome.pickHouse then
        ns.MarginHome.pickHouse()
        say("click your auction house at the top of the Margin Tools window.")
      else
        say("pick your auction house: type /margin house and the number.")
        for i, h in ipairs(choices) do
          say(string.format("  %d. %s%s%s", i, h.name, h.note and (" (" .. h.note .. ")") or "",
            db.house == h.key and "  |cff6bd978<- chosen|r" or ""))
        end
      end
      return true
    end
    say("prices now from: " .. houseLabel() .. ". New loot uses these prices.")
    if refreshItems then refreshItems() end
    return true
  end
  if a == "" then
    if window and window:IsShown() then window:Hide() else
      db.autoshow, snoozed, asked = nil, false, true
      if db.current then db.current.pending = nil end
      if askFrame then askFrame:Hide() end
      MT.show()
    end
  elseif a == "code" then
    MT.copyCode()
  elseif a == "test" then
    db.test = not db.test or nil
    say("loot test messages are " .. (db.test and "ON. Loot herbs, ore, a skinned beast and a fish; each loot prints how it was counted." or "OFF") ..
      " (/margin gold test)")
  elseif a == "reset" then
    endSession(" (reset)")
    MT.update()
    if refreshItems then refreshItems() end
  elseif a == "off" then
    db.autoshow = false
    if window then window:Hide() end
    say("the gold window won't open by itself any more. Counting still happens; /margin gold shows it.")
  elseif SOURCE_NAMES[a] or SOURCE_WORDS[a] then
    local key = SOURCE_WORDS[a] or a
    local v = onOff(b)
    if v ~= nil then db.sources[key] = v end
    say(SOURCE_NAMES[key] .. " counts toward gold per hour: " .. (db.sources[key] and "ON" or "OFF") ..
      " (/margin gold " .. key .. " on|off)")
  elseif a == "history" then
    if #db.history == 0 then say("no finished sessions yet.") return true end
    for i = #db.history, math.max(1, #db.history - 4), -1 do
      local s = db.history[i]
      say(string.format("%s  %s  %s/hr  %s  %s", ns.MarginUI.dateText(s.start, true), s.zone or "?",
        coins(perHour(s), true), clock(s.active), coins(totalOf(s), true)))
    end
  else
    say("gold commands: /margin gold (show/hide), /margin gold reset, /margin gold history, /margin gold mobs|dungeons|quests on|off, " ..
      "/margin gold off (don't open by itself), /margin gold test, /margin house, /margin runs, /margin route, /margin nodes on|off")
  end
  return true
end

-- ---------------------------------------------------------------- dungeon runs (1.4)
-- Every visit to a dungeon or raid is kept as a run: the instance, minutes inside, everything looted inside
-- (items and gold), group size, level and, unless switched off (/margin runs class off), your class. Margin uses
-- uploaded runs to show real gold per hour for each dungeon. A run ends after 10 minutes outside, when the
-- instance is reset, when you enter a different instance, or (1.9.6) as you leave once it's cleared. This works whether or not the gold window is used.
local function runValue(r)
  local v = r.money or 0
  for id, q in pairs(r.items or {}) do v = v + valueOf(id) * q end
  return v
end

MT.runValue = runValue
local lastSaid
finishRun = function(reason)
  local r = db.run
  if not r then return end
  db.run = nil
  if r.inAt then r.secs = (r.secs or 0) + (time() - r.inAt) r.inAt = nil end
  r.outAt = nil
  lastSaid = ns.MarginParty and ns.MarginParty.said(r) or nil   -- (for a new run in the same visit)
  -- A wing cleared: what the next one in this same copy needs to know (kept through a /reload or a trip outside)
  if r.clear and ns.MarginRun and ns.MarginRun.hasWings(r) then
    local past = {}
    for w in pairs(r.past or {}) do past[w] = true end
    past[ns.MarginRun.name(r)] = true
    db.part = { id = r.id, zu = r.zu, at = r.clearAt or time(), past = past, fought = r.fought, said = lastSaid }
  end
  -- nothing at all from it (no loot window, no party coin, no roll won, no boss): not a run
  if ((r.loots or 0) == 0 and (r.money or 0) == 0 and not next(r.items or {}) and not r.b) or (r.secs or 0) < 60 then return end
  r.value = runValue(r)
  -- the clear's value (12/20/2026): what was looted up to 5 minutes after the last boss (its own loot); farming on
  -- after that counts in the run, not on the gold per hour and gold boards
  if r.clear and not r.cv then r.cv = r.value end
  r.clearAt = nil
  r.house = (ns.MarginUI.region() == "eu" and "eu:" or "") .. (db.house or "avg")   -- ("eu:1:113": the party boards look its names up there)
  -- the wing it was (Dire Maul East...), and how Margin knew: a boss killed, a boss seen, a learned map or the area
  if ns.MarginRun and ns.MarginRun.hasWings and ns.MarginRun.hasWings(r) then
    local ok, n = pcall(ns.MarginRun.name, r)
    if ok and n and n ~= r.i then r.w = n end
  end
  if ns.MarginParty then pcall(ns.MarginParty.finish, r) end   -- (before the notes below go)
  r.zu, r.zuNew, r.zuN, r.zuLast, r.wg, r.wn, r.wasOut, r.bat = nil, nil, nil, nil, nil, nil, nil, nil   -- (working notes)
  r.batMoney, r.batItems, r.who, r.past, r.fought, r.pinned, r.after, r.hit, r.rs, r.rk = nil, nil, nil, nil, nil, nil, nil, nil, nil, nil
  r.ra, r.fc, r.hand = nil, nil, nil
  table.insert(db.runs, r)
  if ns.MarginUI and ns.MarginUI.used then ns.MarginUI.used("dungeon") end
  while #db.runs > RUNS_KEPT do table.remove(db.runs, 1) end
  pcall(MT.refreshRuns)   -- the Runs tab, if it's open
  local ok, line = pcall(function() return ns.MarginRun and ns.MarginRun.summary(r) end)
  if ok and line then say(line)
  else
    say(string.format("dungeon run saved%s: %s, %s inside, %s (%s per hour).", reason or "", runName(r),
      clock(r.secs), coins(r.value, true), coins(r.value * 3600 / math.max(r.secs, 60), true)))
  end
  if r.re then r.clear, r.cv, r.newBest, r.oldBest = nil, nil, nil, nil end   -- started over partway: never a full clear
end

-- The run goes on from a wing cleared in the same copy: that wing is done, and this one's party clock starts at "at".
local function goOn(r, part, at)
  r.past, r.fought = part.past, part.fought
  r.pm = r.pm or part.said
  r.pin = at + ((GetServerTime and GetServerTime() or time()) - time())
  r.pinned = true
end
-- Back in the same copy after a wing was cleared (you stepped out, or did a /reload): called once the copy is known.
function MT.samePart(r)
  local p = db and db.part
  if type(p) ~= "table" or r.past or r.re or p.id ~= r.id or not p.zu or p.zu ~= r.zu or p.at > (r.start or 0) then return end
  goOn(r, p, p.at)
end
-- A new run without leaving (12/22/2026, Zach: a full Lower and Upper, Live and Undead, in one go). After a cleared wing
-- it's a full run of the next one, from now, or from when you began clearing it if that was earlier. Partway through a
-- run it's only a fresh clock: that run is marked (r.re) and never counts as a full clear.
function MT.nextRun()
  local r = db and db.run
  if not (r and r.inAt) then return false end
  local wings = ns.MarginRun and ns.MarginRun.hasWings(r)
  local clean = wings and not r.re and (r.clear or (r.past and not r.b)) and true or false
  if r.re and r.clear and wings then clean = true end   -- (the wing is dead either way: the next one is a full run)
  local zu, pin, past, fought = r.zu, r.pin, r.past, r.fought
  -- Nothing fought yet and this copy's first run: just the clock again, and still a full run (12/22/2026: a click near
  -- the start cost a whole Scholomance clear its time)
  local key = zu and r.id and (r.id .. ":" .. zu)
  local first = not key or type(db.copies) ~= "table" or not db.copies[key] or db.copies[key] == pin
  local untouched = not (r.re or r.hit or r.b or past or (r.loots or 0) > 0) and first
  finishRun(" (new run)")
  MT.checkInstance()
  local n = db.run
  if not n then return false end
  n.zu, n.pm = zu, lastSaid
  if clean then
    goOn(n, (r.clear or not past) and db.part or { past = past, fought = fought }, time())
    local left = ns.MarginRun.wingsLeft(n)
    if left and #left == 1 then ns.MarginRun.fair(n, left[1][1]) end
  elseif untouched then
    n.pin = (GetServerTime and GetServerTime() or time())
    if key and type(db.copies) == "table" then db.copies[key] = n.pin end
  else
    n.re, n.pin, n.past, n.fought = true, pin or n.pin, past, fought
  end
  if ns.MarginParty then pcall(ns.MarginParty.send, true) end
  return true
end

function MT.checkInstance()
  if not ns.MarginUI.on("dungeons") then   -- Settings > Features: Dungeons off records no runs
    if db.run then finishRun() end   -- one under way ends here, or its clock (and loot) would go on outside
    return
  end
  local r = db.run
  if ns.MarginParty then ns.MarginParty.place(inDungeon()) end
  if inDungeon() then
    local name, _, difficulty, _, maxPlayers, _, _, mapID = GetInstanceInfo()
    local who = ns.MarginUI.who and ns.MarginUI.who() or nil
    if r and (r.id ~= mapID or (r.outAt and time() - r.outAt > RUN_GAP) or (r.who and who and r.who ~= who)) then finishRun() r = nil end
    if not r then
      local _, classFile = UnitClass("player")
      r = { i = name, id = mapID, diff = difficulty, max = maxPlayers, start = time(), secs = 0, items = {}, money = 0,
            loots = 0, lvl = UnitLevel("player"), size = GetNumGroupMembers and math.max(GetNumGroupMembers(), 1) or 1,
            cls = (db.recordClass ~= false) and classFile or nil, who = who }
      db.run = r
      if ns.MarginParty then pcall(ns.MarginParty.start, r) end
    end
    if not r.inAt then r.inAt = time() end
    r.outAt = nil
    if ns.MarginRun then ns.MarginRun.show() end
  elseif r then
    if ns.MarginRun then ns.MarginRun.hide() end
    r.wasOut = true   -- (a different copy of the dungeon is only possible after this)
    if r.inAt then r.secs = (r.secs or 0) + (time() - r.inAt) r.inAt = nil r.outAt = time() end
    -- A cleared run ends as you walk out (1.9.6): it's done, and it then goes up with the very next save. Before, it
    -- waited for a zone change 10 minutes later, and a /reload saved the file before that check ran.
    if r.clear or (r.outAt and time() - r.outAt > RUN_GAP) then finishRun() return end
    -- Not cleared: it ends after 10 minutes outside even if no zone change comes to check (standing in town)
    if C_Timer and C_Timer.After then
      C_Timer.After(RUN_GAP + 5, function()
        local cur = db and db.run
        if cur == r and not cur.inAt and cur.outAt and time() - cur.outAt > RUN_GAP then finishRun() end
      end)
    end
  end
end

-- Where you are, for farming a dungeon alone: after the run itself is settled (MarginFarm)
do
  local check = MT.checkInstance
  function MT.checkInstance()
    check()
    if ns.MarginFarm and ns.MarginFarm.placed and ns.MarginUI.on("dungeons") then pcall(ns.MarginFarm.placed, inDungeon()) end
  end
end

-- Bosses killed during the current run (names, each once): tells Stratholme Live from Undead, Dire Maul East from
-- West or North, so each wing gets its own real clear time on the site.
function MT.noteBoss(name)
  if not ns.MarginUI.on("dungeons") then return end
  local r = db and db.run
  if not (r and type(name) == "string" and name ~= "") then return end
  if issecretvalue and issecretvalue(name) then return end
  -- A boss from a different wing than this run's (you went on from Dire Maul East to West without leaving long
  -- enough to end the run): the East run ends here and West starts with this boss, so neither's gold per hour
  -- carries the other's.
  if ns.MarginRun and ns.MarginRun.bossWing then
    local cur = r.w or ns.MarginRun.bossWing(r)
    local new = ns.MarginRun.bossWing({ i = r.i, id = r.id, b = { name } })
    if new and r.past and r.past[new] then return end   -- a boss left behind in a wing that's done
    if cur and new and new ~= cur then
      local from, zu, pin, cleared, past, fought, hand = r.bat, r.zu, r.pin, r.clear, r.past, r.fought, r.hand
      local moneyOn, itemsOn = 0, {}
      if from and r.batMoney then
        moneyOn = math.max(0, (r.money or 0) - r.batMoney)
        r.money = r.batMoney
        local at = r.batItems or {}
        for id, q in pairs(r.items or {}) do
          local d = q - (at[id] or 0)
          if d > 0 then itemsOn[id] = d r.items[id] = (q - d > 0) and (q - d) or nil end
        end
        if r.inAt and from > r.inAt then r.secs = (r.secs or 0) + (from - r.inAt) r.inAt = nil end
      end
      finishRun(" (new wing)")
      MT.checkInstance()
      r = db.run
      if not r then return end
      -- the new wing's clock runs from the last wing's last boss, not from its own first kill (12/20/2026)
      if from and r.inAt then r.inAt = math.min(r.inAt, math.max(from, r.inAt - 7200)) r.start = r.inAt end
      -- the party's clock: from the last wing's last boss once that wing was cleared, else from the first zone-in
      r.zu, r.pin, r.past, r.fought, r.pm, r.hand = zu, pin or r.pin, past, fought, lastSaid, hand
      if cleared and db.part and from then goOn(r, db.part, from) end
      r.money = (r.money or 0) + moneyOn
      for id, q in pairs(itemsOn) do r.items[id] = (r.items[id] or 0) + q end
      if ns.MarginParty then pcall(ns.MarginParty.copy, r) end
    end
    if new and not r.b then ns.MarginRun.fair(r, new) end   -- (clearing it began earlier than its clock)
  end
  r.b = r.b or {}
  for _, n in ipairs(r.b) do if n == name then return end end
  if #r.b < 20 then r.b[#r.b + 1] = name end
  r.bat = time()
  r.batMoney, r.batItems = r.money or 0, {}   -- (what the run held at this boss: a new wing takes what comes after)
  for id, q in pairs(r.items or {}) do r.batItems[id] = q end
  if ns.MarginParty then pcall(ns.MarginParty.boss, r) end   -- who was there
  if ns.MarginRun then ns.MarginRun.changed() end
end

-- A different copy of the same dungeon (it was reset, or a new group's): the run so far ends and a new one starts.
function MT.newCopy()
  local r = db and db.run
  if not r then return end
  -- since you came back in it was the new copy already: that time is the new run's, not the old one's (12/29/2026)
  local at = r.inAt
  r.inAt = nil
  finishRun(" (new instance)")
  MT.checkInstance()
  local n = db.run
  if at and n and n ~= r and n.inAt then n.start, n.inAt = at, at end
end

local RESET_PATTERN = MT.toPattern(INSTANCE_RESET_SUCCESS or "%s has been reset.")
function MT.onSystemMessage(msg)
  if ns.MarginFarm and ns.MarginFarm.system then pcall(ns.MarginFarm.system, msg) end
  if db.run and not db.run.inAt and RESET_PATTERN and type(msg) == "string" and msg:match(RESET_PATTERN) then
    finishRun(" (instance reset)")
    if ns.MarginRun and ns.MarginRun.shown() then pcall(ns.MarginRun.refresh) end   -- (the farm view stays up outside)
  end
end

-- ---------------------------------------------------------------- quest rewards (1.4, off until switched on)
function MT.onQuestTurnedIn(questID, money)
  if not db.sources.quest then return end
  local s = touchSession("quest")
  if not s then return end
  money = tonumber(money) or 0
  if money > 0 then s.by.quest = (s.by.quest or 0) + money end
  -- Reward items arrive as "You receive item" lines just after the turn-in.
  loot = { src = "quest", counted = true, closedAt = GetTime(), money = GetMoney() }
  test(string.format("quest %s turned in: %s reward money", tostring(questID), coins(money)))
  if refreshItems then refreshItems() end
  MT.update()
end

-- ---------------------------------------------------------------- node positions (1.4, only if turned on)
-- On by default from 1.4.1 (/margin nodes off to stop): each herb or ore node you gather is noted as "map,x,y,item,time" (zone map coordinates 0-100,
-- the main item looted). Margin can use uploaded positions to check and improve its farm routes.
function MT.recordNode()
  local map = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
  local pos = map and C_Map.GetPlayerMapPosition and C_Map.GetPlayerMapPosition(map, "player")
  if not pos then return end
  local x, y = pos.x, pos.y
  if not x and pos.GetXY then x, y = pos:GetXY() end
  if not (x and y) or (x == 0 and y == 0) then return end
  local best
  for _, id in ipairs(lootItemIds()) do
    if itemKind(id) == "gather" then best = id break end
  end
  table.insert(db.nodes, string.format("%d,%.1f,%.1f,%d,%d", map, x * 100, y * 100, best or 0, time()))
  while #db.nodes > NODES_KEPT do table.remove(db.nodes, 1) end
end

-- ---------------------------------------------------------------- the GOLD window's Runs tab (8 Dec)
-- Your dungeon runs, most gold first (then the fastest): where, how long, what it was worth and the gold per hour, with your best time
-- in each dungeon marked. The third half of the GOLD window (Session, This week, Runs): it opens where the others are.
local runsWin
local RUN_ROWS, RUN_ROW = 8, 20
local function buildRunsWindow()
  local f = CreateFrame("Frame", "MarginToolsRuns", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
  f:SetSize(270, 120)   -- the same width as Session and This week, so switching tabs doesn't jump
  f:SetPoint("CENTER", 0, 80)
  f:SetFrameStrata("FULLSCREEN_DIALOG")
  f:SetToplevel(true)
  f:SetClampedToScreen(true)
  f:EnableMouse(true)
  f:SetMovable(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", f.StartMoving)
  f:SetScript("OnDragStop", f.StopMovingOrSizing)
  if ns.MarginUI then ns.MarginUI.place(f, "goldRuns") ns.MarginUI.fade(f) end
  if f.SetBackdrop then
    f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
    f:SetBackdropColor(ns.MarginUI.rgb("navy", 1))
    f:SetBackdropBorderColor(ns.MarginUI.rgb("line", 1))
  end
  ns.MarginUI.round(f, 6)
  f.title = text(f, "GameFontNormalSmall")
  if TITLE_FONT then f.title:SetFont(TITLE_FONT, 11, "") end
  f.title:SetText("GOLD")
  f.band = ns.MarginUI.titleBand(f, f.title, 10, 11)
  f.saveSpot = function() if ns.MarginUI.savePlace then ns.MarginUI.savePlace(f, "goldRuns") end end
  if ns.MarginUI.goldTabs then ns.MarginUI.goldTabs(f, "runs") end
  f.close = ns.MarginUI.close(f)
  f.total = text(f, "GameFontNormalLarge", 16, 1, 1, 1)   -- white, like the other big numbers (1.9)
  f.total:SetPoint("TOPLEFT", 10, -30)
  f.sub = text(f, "GameFontHighlightSmall", nil, ns.MarginUI.rgb("grey"))
  f.sub:SetPoint("TOPLEFT", f.total, "BOTTOMLEFT", 0, -2)
  f.sub:SetWidth(250)
  f.sub:SetJustifyH("LEFT")
  f.rows = {}
  for i = 1, RUN_ROWS do
    local y = -70 - (i - 1) * RUN_ROW
    local r = {}
    r.bg = f:CreateTexture(nil, "BACKGROUND", nil, 1)
    r.bg:SetPoint("TOPLEFT", 8, y + 4)
    r.bg:SetPoint("TOPRIGHT", -8, y + 4)
    r.bg:SetHeight(1)
    r.v = text(f, "GameFontHighlightSmall", 11)
    r.v:SetPoint("TOPRIGHT", -10, y)
    r.v:SetJustifyH("RIGHT")
    -- the name takes the room the numbers leave (cut short with "..."), so the two never run into each other
    r.l = text(f, "GameFontHighlightSmall", 11)
    r.l:SetPoint("TOPLEFT", 10, y)
    r.l:SetPoint("RIGHT", r.v, "LEFT", -8, 0)
    r.l:SetJustifyH("LEFT")
    r.l:SetWordWrap(false)
    f.rows[i] = r
  end
  f.empty = text(f, "GameFontHighlightSmall", nil, ns.MarginUI.rgb("grey"))
  f.empty:SetPoint("TOPLEFT", 10, -72)
  f.empty:SetWidth(250)
  f.empty:SetJustifyH("LEFT")
  f.empty:SetText("No finished runs yet. A run is saved when you leave a dungeon for 10 minutes or reset it.")
  f:SetScale(MT.sizeOf(f))
  if ns.MarginUI.escapable then ns.MarginUI.escapable(f) end
  f:Hide()
  return f
end
function MT.refreshRuns()
  if not (runsWin and runsWin:IsShown() and db) then return end
  local f = runsWin
  local runs = db.runs or {}
  -- the week's runs: how many and what they were worth
  local weekAgo, n, worth = time() - 7 * 86400, 0, 0
  local best = {}
  for _, x in ipairs(runs) do
    if (x.start or 0) >= weekAgo then n = n + 1 worth = worth + (x.value or 0) end
    local k = runName(x)
    -- best: the fastest full clear (12/20/2026: a short visit that cleared nothing was marked before)
    if x.clear and (not best[k] or x.clear < best[k]) then best[k] = x.clear end
  end
  local cur = db.run
  if cur then
    local secs = (cur.secs or 0) + (cur.inAt and (time() - cur.inAt) or 0)
    f.total:SetText(coins(runValue(cur), true))
    f.sub:SetText("Now: " .. runName(cur) .. " \194\183 " .. clock(secs) .. " inside")
  else
    f.total:SetText(n > 0 and coins(worth, true) or (ns.MarginUI.S.grey .. "No runs this week|r"))
    f.sub:SetText(n > 0 and (n .. (n == 1 and " run" or " runs") .. " this week") or "")
  end
  -- most gold first, then the fastest (8 Dec, Zach)
  local order = {}
  for _, x in ipairs(runs) do order[#order + 1] = x end
  table.sort(order, function(p, q)
    if (p.value or 0) ~= (q.value or 0) then return (p.value or 0) > (q.value or 0) end
    return (p.secs or 0) < (q.secs or 0)
  end)
  local shown = 0
  for _, x in ipairs(order) do
    if shown >= RUN_ROWS then break end
    shown = shown + 1
    local r = f.rows[shown]
    local isBest = x.clear ~= nil and best[runName(x)] == x.clear
    r.l:SetText(runName(x) .. (isBest and (" " .. ns.MarginUI.S.gold .. "best|r") or ""))
    -- 1.9: whole gold once there's a gold or more (the coin icons need the room), so the name keeps its space
    local g = coinsRound
    r.v:SetText(clock(x.secs) .. "   " .. g(x.value) .. ns.MarginUI.S.grey .. "  \194\183  " ..
      g((x.value or 0) * 3600 / math.max(x.secs or 60, 60)) .. "/hr|r")
    r.bg:SetColorTexture(ns.MarginUI.rgb("line", 0.6))   -- 1.9: a hairline between rows, no shaded rows
    r.l:Show() r.v:Show() r.bg:Show()
  end
  for i = shown + 1, RUN_ROWS do local r = f.rows[i] r.l:Hide() r.v:Hide() r.bg:Hide() end
  f.empty:SetShown(shown == 0)
  f:SetHeight(70 + math.max(shown, 2) * RUN_ROW + 10)
end
function MT.prebuildRuns() runsWin = runsWin or buildRunsWindow() end
function MT.showRuns()
  setup()
  if ns.MarginUI and ns.MarginUI.used then ns.MarginUI.used("runs") end
  runsWin = runsWin or buildRunsWindow()
  runsWin:Show()
  runsWin:Raise()
  MT.refreshRuns()
end

function MT.runsCommand(rest)
  local a, b = (rest or ""):match("^(%S*)%s*(.-)$")
  if a == "class" then
    local v = onOff(b)
    if v ~= nil then db.recordClass = v end
    say("dungeon runs record your class: " .. (db.recordClass ~= false and "ON" or "OFF") ..
      ". Margin uses it to show which classes clear each dungeon fastest. /margin runs class on|off")
    return
  end
  -- /margin runs: the GOLD window's Runs tab (8 Dec). /margin runs chat: the old lines in chat.
  if a ~= "chat" then
    if runsWin and runsWin:IsShown() then runsWin:Hide() else MT.showRuns() end
    return
  end
  local r = db.run
  if r then
    local secs = (r.secs or 0) + (r.inAt and (time() - r.inAt) or 0)
    say(string.format("current run: %s, %s inside, %s so far.", runName(r), clock(secs), coins(runValue(r), true)))
  end
  if #db.runs == 0 then say("no finished dungeon runs yet. Runs are saved after you leave a dungeon for 10 minutes or reset it.") return end
  for i = #db.runs, math.max(1, #db.runs - 4), -1 do
    local x = db.runs[i]
    say(string.format("%s  %s  %s  %s  %s/hr", ns.MarginUI.dateText(x.start, true), runName(x), clock(x.secs),
      coins(x.value or 0, true), coins((x.value or 0) * 3600 / math.max(x.secs or 60, 60), true)))
  end
end

-- ---------------------------------------------------------------- events
local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
-- your own casts only (the game's "player" version of the event: no calls for everyone else's spells)
if ev.RegisterUnitEvent then ev:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player") else ev:RegisterEvent("UNIT_SPELLCAST_SUCCEEDED") end
ev:RegisterEvent("LOOT_READY")
ev:RegisterEvent("LOOT_OPENED")
ev:RegisterEvent("LOOT_CLOSED")
ev:RegisterEvent("CHAT_MSG_LOOT")
ev:RegisterEvent("PLAYER_MONEY")
ev:RegisterEvent("CHAT_MSG_MONEY")
ev:RegisterEvent("PLAYER_ENTERING_WORLD")
ev:RegisterEvent("ZONE_CHANGED_NEW_AREA")
ev:RegisterEvent("QUEST_TURNED_IN")
ev:RegisterEvent("CHAT_MSG_SYSTEM")
ev:RegisterEvent("ENCOUNTER_END")   -- bosses killed in a run, so Margin can tell a dungeon's wings apart
ev:RegisterEvent("BOSS_KILL")
ev:RegisterEvent("PLAYER_LOGOUT")
ev:SetScript("OnEvent", function(_, event, a1, a2, a3, a4, a5)
  if event == "PLAYER_LOGIN" then
    setup()
    MT.samePlaces()
    learnCastNames()
    buildAverages()
    fixChosenHouse()
    ownHouse()
    -- No house chosen yet: use this server's house when Margin knows it (learned from players' uploads).
    if not db.house and ns.MarginHouse and ns.MarginHouse.houseForMe then
      local mine = ns.MarginHouse.houseForMe()
      if mine and houseInfo(mine) then
        db.house = mine
        say("prices are for your auction house, " .. houseLabel() .. ". /margin house to change it.")
      end
    end
    if db.current and db.current.pending then db.current = nil end   -- a question left unanswered last time
    if db.current and db.current.lastAt and time() - db.current.lastAt > IDLE_NEW_SESSION then
      endSession(" (idle since last time)")
    end
    return
  end
  if not db then return end
  if event == "PLAYER_LOGOUT" then   -- time logged out never counts as time inside a dungeon
    local r = db.run
    local inside = r and r.inAt ~= nil
    if r and r.inAt then r.secs = (r.secs or 0) + (time() - r.inAt) r.inAt = nil r.outAt = time() end
    -- (1.9.6) The game writes the saved file right after this, so a run that's over closes now and goes up with that
    -- save: a cleared one, once its 5 minutes of loot are up or if you're outside; any one after 10 minutes outside.
    -- One still going (inside, not cleared) carries on after a /reload.
    if r and ((r.clear and (not inside or not r.clearAt or time() - r.clearAt > 300))
              or (not inside and r.outAt and time() - r.outAt > RUN_GAP)) then
      pcall(finishRun)
    end
    return
  elseif event == "PLAYER_ENTERING_WORLD" or event == "ZONE_CHANGED_NEW_AREA" then
    MT.checkInstance()
    return
  elseif event == "ENCOUNTER_END" or event == "BOSS_KILL" then
    -- ENCOUNTER_END: id, name, difficulty, group size, success (1); BOSS_KILL: id, name
    if event == "BOSS_KILL" or a5 == 1 then MT.noteBoss(a2) end
    return
  elseif event == "CHAT_MSG_SYSTEM" then
    if issecretvalue and issecretvalue(a1) then return end   -- a hidden (secret) line: leave it
    MT.onSystemMessage(a1)
    return
  elseif event == "QUEST_TURNED_IN" then
    MT.onQuestTurnedIn(a1, a3)
    return
  end
  if event == "UNIT_SPELLCAST_SUCCEEDED" then
    if a1 ~= "player" then return end
    local name = spellName(a3)
    local src = name and castNames[name]
    if src then lastCast = { src = src, at = GetTime(), name = name } end
  elseif event == "LOOT_READY" or event == "LOOT_OPENED" then
    local ok, err = pcall(onLootOpen)
    if not ok and db.test then test("error: " .. tostring(err)) end
  elseif event == "LOOT_CLOSED" then
    if loot then loot.closedAt = GetTime() end
  elseif event == "CHAT_MSG_LOOT" then
    if issecretvalue and issecretvalue(a1) then return end   -- a hidden (secret) line: the money/bag counts cover it
    if lootActive() and loot.hold and held[loot.hold] then   -- a beast's drops, kept in case it's skinned next
      local id, qty = parseLootMessage(a1 or "", false)
      if id then local h = held[loot.hold].items h[id] = (h[id] or 0) + qty end
    end
    if not lootActive() or not (loot.counted or loot.run) then
      if lootActive() then return end   -- a loot window of yours from an item (disenchant, lockbox): not new loot
      -- In a group, an item you win on a roll (or are given by the master looter) arrives long after the loot
      -- window closed (12/11/2026: these were missed, so group runs read low). Inside a run, it's the run's loot.
      if db.run and db.run.inAt and inDungeon() then
        local id, qty = parseLootMessage(a1 or "", false)
        if id then addItem(id, qty, true) end
      end
      return
    end
    local id, qty = parseLootMessage(a1 or "", loot.src == "quest")
    if id then addItem(id, qty) end
  elseif event == "CHAT_MSG_MONEY" then
    -- Your share when someone else in the group loots coins: no loot window of yours is open (with yours open,
    -- PLAYER_MONEY below already counts it). Only inside a run.
    if issecretvalue and issecretvalue(a1) then return end
    if lootActive() or not (db.run and db.run.inAt and inDungeon()) then return end
    local c = MT.moneyFromText(a1 or "")
    if c > 0 then
      db.run.money = (db.run.money or 0) + c
      if ns.MarginRun then ns.MarginRun.changed() end
    end
  elseif event == "PLAYER_MONEY" then
    if not lootActive() or not (loot.counted or loot.run or loot.hold) then return end
    local now = GetMoney()
    local gained = now - (loot.money or now)
    loot.money = now
    if gained <= 0 or loot.src == "quest" then return end   -- quest money is counted from the turn-in itself
    if loot.hold and held[loot.hold] then held[loot.hold].money = (held[loot.hold].money or 0) + gained end
    if loot.run and db.run then
      db.run.money = (db.run.money or 0) + gained
      if ns.MarginRun then ns.MarginRun.changed() end
    end
    if loot.counted and db.current and (loot.src == "mobs" or loot.src == "dungeon") then
      db.current.money = (db.current.money or 0) + gained
      test("counted looted money " .. coins(gained))
    end
  end
end)

-- ---------------------------------------------------------------- map dump (one-off, for Margin's farm routes)
-- /margin mapdump: records where each zone sits on its continent, and which zone each spot on the continent
-- map belongs to (a 300 x 300 grid, read with the same function the world map uses for its zone highlights),
-- so Margin can sort herb and ore spawn points into zones. Runs in small steps so the game doesn't freeze.
-- Saved in MarginScannerDB.mapdump; /reload, then send the file to Margin. /margin mapdump clear removes it again.
local DUMP_SIZE = 300
local DUMP_PER_TICK = 2000

local function vec(x, y)
  if CreateVector2D then return CreateVector2D(x, y) end
  return { x = x, y = y }
end

local function zoneAt(cont, u, v)
  if C_Map.GetMapInfoAtPosition then
    local info = C_Map.GetMapInfoAtPosition(cont, u, v)
    if info and info.mapID and info.mapID ~= cont then return info.mapID end
    return 0
  end
  return 0
end

function MT.mapDump()
  if not (C_Map and C_Map.GetWorldPosFromMapPos and C_Map.GetMapChildrenInfo) then
    say("this game version doesn't have the map functions needed.")
    return
  end
  local out = { made = time(), size = DUMP_SIZE, zones = {}, grids = {},
    shapes = C_Map.GetMapInfoAtPosition and true or false }
  MarginScannerDB.mapdump = out
  local jobs = {}
  for _, cont in ipairs({ 1414, 1415 }) do   -- Kalimdor, Eastern Kingdoms
    local info = C_Map.GetMapInfo(cont)
    local inst, a = C_Map.GetWorldPosFromMapPos(cont, vec(0, 0))
    local _, b = C_Map.GetWorldPosFromMapPos(cont, vec(1, 1))
    if inst and a and b then
      out.grids[cont] = { name = info and info.name, instance = inst, ax = a.x, ay = a.y, bx = b.x, by = b.y, rows = {} }
      jobs[#jobs + 1] = cont
      local zoneType = (Enum and Enum.UIMapType and Enum.UIMapType.Zone) or 3
      for _, z in ipairs(C_Map.GetMapChildrenInfo(cont, zoneType, false) or {}) do
        local _, p = C_Map.GetWorldPosFromMapPos(z.mapID, vec(0, 0))
        local _, q = C_Map.GetWorldPosFromMapPos(z.mapID, vec(1, 1))
        if p and q then out.zones[z.mapID] = { name = z.name, cont = cont, ax = p.x, ay = p.y, bx = q.x, by = q.y } end
      end
    end
  end
  if #jobs == 0 then say("could not read the continents.") return end
  if not out.shapes then say("note: zone shapes aren't available, so only zone rectangles are saved.") end
  say("mapping zones in the background (under a minute)...")
  local ji, row, col, cur = 1, 0, 0, {}
  local ticker
  ticker = C_Timer.NewTicker(0.02, function()
    local done = 0
    while done < DUMP_PER_TICK do
      local cont = jobs[ji]
      if not cont or not out.shapes then
        ticker:Cancel()
        local n = 0
        for _ in pairs(out.zones) do n = n + 1 end
        say(string.format("map dump finished: %d zones. Type /reload, then send Margin your MarginScanner.lua (/margin mapdump clear removes it after).", n))
        return
      end
      local g = out.grids[cont]
      if row >= DUMP_SIZE then
        ji, row, col = ji + 1, 0, 0
      elseif col >= DUMP_SIZE then
        g.rows[row + 1] = table.concat(cur, ",")
        wipe(cur)
        row, col = row + 1, 0
      else
        local z = zoneAt(cont, (col + 0.5) / DUMP_SIZE, (row + 0.5) / DUMP_SIZE)
        local last = cur[#cur]
        local lz, ln = nil, nil
        if last then lz, ln = last:match("^(%d+)%*(%d+)$") end
        if lz and tonumber(lz) == z then cur[#cur] = z .. "*" .. (tonumber(ln) + 1) else cur[#cur + 1] = z .. "*1" end
        col = col + 1
      end
      done = done + 1
    end
  end)
end
