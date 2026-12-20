-- Margin Tools: what an item disenchants into, on its tooltip.
-- One short line by default ("Margin: disenchant ~16s 36c (Soul Dust, Astral)"); hold Shift for every material
-- with its chance and the vendor price. Values use the auction prices of your chosen house (Prices.lua), after
-- the auction house cut. Odds are WoW Classic's disenchanting tables (the same as margintools.app's Disenchant
-- section), not yet confirmed for Forever. /margin de on|off|full, or the switch in Settings.

local DE = {}
-- Forever has only C_Item.GetItemInfo (the old global is gone); older clients and the tests the global.
local function GetItemInfo(id) local f = (C_Item and C_Item.GetItemInfo) or _G.GetItemInfo if f then return f(id) end end
MarginDisenchant = DE

-- Materials: id -> { name, short name, quality }.
local STRANGE, SOUL, VISION, DREAM, ILLUSION = 10940, 11083, 11137, 11176, 16204
local LME, GME, LAE, GAE, LMYE, GMYE, LNE, GNE, LEE, GEE = 10938, 10939, 10998, 11082, 11134, 11135, 11174, 11175, 16202, 16203
local SGLIM, LGLIM, SGLOW, LGLOW, SRAD, LRAD, SBRIL, LBRIL, NEXUS = 10978, 11084, 11138, 11139, 11177, 11178, 14343, 14344, 20725
local MATS = {
  [STRANGE] = { "Strange Dust", "Strange Dust", 1 }, [SOUL] = { "Soul Dust", "Soul Dust", 1 },
  [VISION] = { "Vision Dust", "Vision Dust", 1 }, [DREAM] = { "Dream Dust", "Dream Dust", 1 },
  [ILLUSION] = { "Illusion Dust", "Illusion Dust", 1 },
  [LME] = { "Lesser Magic Essence", "Magic", 2 }, [GME] = { "Greater Magic Essence", "Magic", 2 },
  [LAE] = { "Lesser Astral Essence", "Astral", 2 }, [GAE] = { "Greater Astral Essence", "Astral", 2 },
  [LMYE] = { "Lesser Mystic Essence", "Mystic", 2 }, [GMYE] = { "Greater Mystic Essence", "Mystic", 2 },
  [LNE] = { "Lesser Nether Essence", "Nether", 2 }, [GNE] = { "Greater Nether Essence", "Nether", 2 },
  [LEE] = { "Lesser Eternal Essence", "Eternal", 2 }, [GEE] = { "Greater Eternal Essence", "Eternal", 2 },
  [SGLIM] = { "Small Glimmering Shard", "Glimmering Shard", 3 }, [LGLIM] = { "Large Glimmering Shard", "Glimmering Shard", 3 },
  [SGLOW] = { "Small Glowing Shard", "Glowing Shard", 3 }, [LGLOW] = { "Large Glowing Shard", "Glowing Shard", 3 },
  [SRAD] = { "Small Radiant Shard", "Radiant Shard", 3 }, [LRAD] = { "Large Radiant Shard", "Radiant Shard", 3 },
  [SBRIL] = { "Small Brilliant Shard", "Brilliant Shard", 3 }, [LBRIL] = { "Large Brilliant Shard", "Brilliant Shard", 3 },
  [NEXUS] = { "Nexus Crystal", "Nexus Crystal", 4 },
}
DE.MATS = MATS

-- Green items: { highest item level, dust {id, min, max}, essence {id, min, max}, shard id or nil }.
local GREEN = {
  { 15, { STRANGE, 1, 2 }, { LME, 1, 2 }, nil },
  { 20, { STRANGE, 2, 3 }, { GME, 1, 2 }, SGLIM },
  { 25, { STRANGE, 4, 6 }, { LAE, 1, 2 }, SGLIM },
  { 30, { SOUL, 1, 2 }, { GAE, 1, 2 }, LGLIM },
  { 35, { SOUL, 2, 5 }, { LMYE, 1, 2 }, SGLOW },
  { 40, { VISION, 1, 2 }, { GMYE, 1, 2 }, LGLOW },
  { 45, { VISION, 2, 5 }, { LNE, 1, 2 }, SRAD },
  { 50, { DREAM, 1, 2 }, { GNE, 1, 2 }, LRAD },
  { 55, { DREAM, 2, 5 }, { LEE, 1, 2 }, SBRIL },
  { 60, { ILLUSION, 1, 2 }, { GEE, 1, 2 }, LBRIL },
  { 65, { ILLUSION, 2, 5 }, { GEE, 2, 3 }, LBRIL },
}
local BLUE = { { 25, SGLIM }, { 30, LGLIM }, { 35, SGLOW }, { 40, LGLOW }, { 45, SRAD }, { 50, LRAD }, { 55, SBRIL }, { 65, LBRIL } }
local EPIC = { { 45, { { SRAD, 1, 2, 4 } } }, { 50, { { LRAD, 1, 2, 4 } } }, { 55, { { SBRIL, 1, 2, 4 } } },
  { 60, { { NEXUS, 1, 1, 1 } } }, { 80, { { NEXUS, 1, 1, 2 } } } }
local SKILL = { { 20, 1 }, { 25, 25 }, { 30, 50 }, { 35, 75 }, { 40, 100 }, { 45, 125 }, { 50, 150 }, { 55, 175 }, { 60, 200 }, { 999, 225 } }
local NO_DE = { INVTYPE_BODY = true, INVTYPE_TABARD = true, INVTYPE_BAG = true, INVTYPE_QUIVER = true,
  INVTYPE_AMMO = true, INVTYPE_NON_EQUIP = true, INVTYPE_NON_EQUIP_IGNORE = true, [""] = true }

-- { {material id, chance, min, max}, ... } for an item, or nil if it can't be disenchanted.
function DE.outcomes(quality, level, weapon)
  if quality == 2 then
    if level < 5 then return nil end
    for _, g in ipairs(GREEN) do
      if level <= g[1] then
        local dust, ess, shard = g[2], g[3], g[4]
        local dc, ec
        if weapon then dc, ec = 0.20, shard and 0.75 or 0.80 else dc, ec = shard and 0.75 or 0.80, 0.20 end
        local out = { { dust[1], dc, dust[2], dust[3] }, { ess[1], ec, ess[2], ess[3] } }
        if shard then out[3] = { shard, 0.05, 1, 1 } end
        return out
      end
    end
  elseif quality == 3 then
    if level < 11 then return nil end
    for _, b in ipairs(BLUE) do
      if level <= b[1] then
        if level >= 56 then return { { b[2], 0.995, 1, 1 }, { NEXUS, 0.005, 1, 1 } } end
        return { { b[2], 1, 1, 1 } }
      end
    end
  elseif quality == 4 then
    if level < 40 then return nil end
    for _, e in ipairs(EPIC) do
      if level <= e[1] then return e[2] end
    end
  end
  return nil
end

function DE.skill(level)
  for _, s in ipairs(SKILL) do if level <= s[1] then return s[2] end end
  return 225
end

local function getInfo(item)
  if C_Item and C_Item.GetItemInfo then return C_Item.GetItemInfo(item) end
  if GetItemInfo then return GetItemInfo(item) end
end

-- Expected copper from disenchanting an item link, its outcomes, the skill needed and its vendor price.
function DE.value(link)
  local _, _, quality, level, _, _, _, _, slot, _, sell, classID = getInfo(link)
  if not quality or (classID ~= 2 and classID ~= 4) or NO_DE[slot or ""] or not level then return nil end
  local out = DE.outcomes(quality, level, classID == 2)
  if not out then return nil end
  local G = MarginGold
  local total = 0
  for _, o in ipairs(out) do
    local each = G and G.valueOf and G.valueOf(o[1]) or 0
    total = total + o[2] * (o[3] + o[4]) / 2 * each
  end
  return math.floor(total), out, DE.skill(level), sell or 0
end

-- ---------------------------------------------------------------- the tooltip
local QUALITY = { [1] = "|cffffffff", [2] = "|cff1eff00", [3] = "|cff0070dd", [4] = "|cffa335ee" }
local GOLDC, GREYC, GREENC = "|cffd6b26a", "|cff9ba2b8", "|cff6bd978"
MarginUI.onTheme(function(S) GOLDC = S.gold GREYC = S.grey end)   -- colour theme

local function db() return MarginGold and MarginGold.db and MarginGold.db() end

local function coins(c)
  if MarginGold and MarginGold.coins then return MarginGold.coins(c, true) end
  return tostring(c)
end

local function shortNames(out)
  local names, seen = {}, {}
  for _, o in ipairs(out) do
    if o[2] >= 0.2 then
      local n = MATS[o[1]] and MATS[o[1]][2] or "?"
      if not seen[n] then seen[n] = true names[#names + 1] = n end
    end
  end
  return table.concat(names, ", ")
end

function DE.addLines(tooltip, link, noShow)
  local d = db()
  if not link or (d and d.deTooltip == false) then return end
  local value, out, skill, sell = DE.value(link)
  if not value then return end
  local full = (d and d.deFull) or (IsShiftKeyDown and IsShiftKeyDown())
  if not full then
    tooltip:AddDoubleLine(GOLDC .. "Margin: disenchant|r", GREENC .. "~" .. coins(value) .. "|r " .. GREYC .. "(" .. shortNames(out) .. ")|r")
    if not noShow then tooltip:Show() end
    return true
  end
  tooltip:AddLine(" ")
  tooltip:AddLine(GOLDC .. "Margin Tools · disenchants into|r")
  for _, o in ipairs(out) do
    local m = MATS[o[1]] or { "Item " .. o[1], "?", 1 }
    local amount = o[3] == o[4] and (o[3] > 1 and (o[3] .. " ") or "") or (o[3] .. "-" .. o[4] .. " ")
    local pct = o[2] >= 0.995 and "" or (math.floor(o[2] * 100 + 0.5) .. "%  ")
    tooltip:AddLine("   " .. GREYC .. pct .. "|r" .. (QUALITY[m[3]] or "|cffffffff") .. amount .. m[1] .. "|r")
  end
  local better = value >= sell
  tooltip:AddDoubleLine((better and GREENC or "|cffffffff") .. "Disenchant ~" .. coins(value) .. "|r",
    (better and GREYC or GREENC) .. "vendor " .. coins(sell) .. "|r")
  tooltip:AddLine(GREYC .. "Enchanting " .. skill .. " · Classic odds, not yet confirmed for Forever|r")
  if not noShow then tooltip:Show() end
  return true
end

local function fromTooltip(tooltip)
  if not tooltip or not tooltip.GetItem then return end
  local _, link = tooltip:GetItem()
  if link then pcall(DE.addLines, tooltip, link) end
end

DE.fromTooltip = fromTooltip   -- (the one tooltip hook for all of Margin's lines is in MarginUI.lua)

-- Pressing or releasing Shift redraws the tooltip with the full list (or back to one line).
local ev = CreateFrame("Frame")
ev:RegisterEvent("MODIFIER_STATE_CHANGED")
ev:SetScript("OnEvent", function(_, _, key)
  if MarginUI.on and not MarginUI.on("de") then return end   -- Settings > Features (1.9)
  if not (key == "LSHIFT" or key == "RSHIFT") then return end
  if GameTooltip and GameTooltip:IsShown() and GameTooltip.GetItem and select(2, GameTooltip:GetItem()) then
    if GameTooltip.RefreshData then pcall(GameTooltip.RefreshData, GameTooltip) end
  end
end)

-- /margin de on|off|full|short
function DE.command(rest)
  local d = db()
  if not d then return end
  local a = ((rest or ""):match("^(%S*)") or ""):lower()
  if a == "" or a == "queue" then   -- /margin de: the disenchant queue
    if MarginDEQueue then MarginDEQueue.toggle() end
    return
  end
  if a == "on" then d.deTooltip = nil elseif a == "off" then d.deTooltip = false
  elseif a == "full" then d.deFull = true elseif a == "short" then d.deFull = nil end
  DEFAULT_CHAT_FRAME:AddMessage(GOLDC .. "Margin Tools|r: disenchant value on item tooltips is " ..
    (d.deTooltip == false and "OFF" or (d.deFull and "ON (full list)" or "ON (one line; hold Shift for the full list)")) ..
    ". /margin de on|off|full|short")
end
