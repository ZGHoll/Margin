-- Margin Tools: which auction house is yours, with no guessing.
-- Blizzard names every Forever auction house just "Alliance/Horde/Blackwater Auction House", so players can't tell
-- which house number is theirs. Two ways Margin Tools finds out:
--   1. Listings you look at. Every auction ID belongs to one house only. The daily price file carries a few hundred
--      recent auction IDs per house (MarginPrices.ids) for the busiest items (ore, herbs, cloth...); the first one
--      you see when you click into an item tells Margin Tools your house.
--   2. A house recognised before is remembered per character (WoW Forever gives addons no server name, so houses
--      can't be matched to servers).
-- Nothing about the listings is kept.

local MH = {}
MarginHouse = MH

local KEEP = 30                      -- auction IDs kept per server and faction (the newest)

local function db()
  return MarginScannerDB
end

local function realmKey()
  local realm = GetRealmName and GetRealmName() or nil
  local faction = UnitFactionGroup and UnitFactionGroup("player") or nil
  if not realm or realm == "" or not faction then return nil end
  return realm .. "|" .. faction
end

-- Saved as ["Realm|Faction"] = "time:id,id,id" (newest first).
local function note(ids)
  local d = db()
  local key = realmKey()
  if not (d and key) or #ids == 0 then return end
  if type(d.ahSeen) ~= "table" then d.ahSeen = {} end
  local old = d.ahSeen[key]
  local list, seen = {}, {}
  for _, id in ipairs(ids) do
    if not seen[id] then seen[id] = true list[#list + 1] = id end
  end
  if type(old) == "string" then
    for id in (old:match("^%d+:(.*)$") or ""):gmatch("%d+") do
      id = tonumber(id)
      if #list >= KEEP then break end
      if id and not seen[id] then seen[id] = true list[#list + 1] = id end
    end
  end
  while #list > KEEP do table.remove(list) end
  d.ahSeen[key] = time() .. ":" .. table.concat(list, ",")
end

-- auction ID -> house key, from the price file (read once, when first needed).
local idHouse
local function fingerprints()
  if idHouse then return idHouse end
  idHouse = {}
  for house, text in pairs((MarginPrices and MarginPrices.ids) or {}) do
    if type(text) == "string" then
      for id in text:gmatch("%d+") do idHouse[tonumber(id)] = house end
    end
  end
  return idHouse
end

-- Cheapest price each in the latest search, per item (for the pricing helper). Each search replaces the last one:
-- a running "cheapest ever this session" kept undercutting listings that had already sold. Your own listings
-- don't count (the helper would undercut you).
MH.lowest, MH.seenAt = {}, {}
local function setLow(itemID, each)
  if not itemID then return end
  MH.seenAt[itemID] = time()
  -- nothing but your own listings (or none): there's no one else's price to beat, so forget the old one
  MH.lowest[itemID] = (each and each > 0) and each or nil
end
MH.setLow = setLow

local function fromItemSearch(itemKey)
  local out = {}
  local AH = C_AuctionHouse
  if not (AH and AH.GetNumItemSearchResults and AH.GetItemSearchResultInfo and itemKey) then return out end
  local best
  for i = 1, math.min(AH.GetNumItemSearchResults(itemKey) or 0, 50) do
    local info = AH.GetItemSearchResultInfo(itemKey, i)
    if info then
      if info.auctionID then out[#out + 1] = info.auctionID end
      if info.buyoutAmount and not info.containsOwnerItem then
        local each = info.buyoutAmount / math.max(info.quantity or 1, 1)
        if not best or each < best then best = each end
      end
    end
  end
  setLow(itemKey.itemID, best)
  return out
end

-- Commodity listings come in pages, cheapest first. Normal browsing reads the first 50; a one-click check reads the
-- whole list (asking the game for more until it has it all), because the listings that last are the pricey ones.
local checking = nil   -- item ID of a one-click check in progress
local function fromCommoditySearch(itemID)
  local out = {}
  local AH = C_AuctionHouse
  if not (AH and AH.GetNumCommoditySearchResults and AH.GetCommoditySearchResultInfo and itemID) then return out end
  local all = checking == itemID
  local n = AH.GetNumCommoditySearchResults(itemID) or 0
  local best
  for i = 1, all and math.min(n, 2000) or math.min(n, 50) do
    local info = AH.GetCommoditySearchResultInfo(itemID, i)
    if info then
      if info.auctionID then out[#out + 1] = info.auctionID end
      if info.unitPrice and not info.containsOwnerItem and (not best or info.unitPrice < best) then best = info.unitPrice end
    end
  end
  setLow(itemID, best)
  if all and AH.HasFullCommoditySearchResults and not AH.HasFullCommoditySearchResults(itemID)
      and AH.RequestMoreCommoditySearchResults then
    AH.RequestMoreCommoditySearchResults(itemID)
  elseif all then
    checking = nil
  end
  return out
end

local function fromOwned()
  local out = {}
  local AH = C_AuctionHouse
  if not (AH and AH.GetNumOwnedAuctions and AH.GetOwnedAuctionInfo) then return out end
  for i = 1, math.min(AH.GetNumOwnedAuctions() or 0, 20) do
    local info = AH.GetOwnedAuctionInfo(i)
    if info and info.auctionID then out[#out + 1] = info.auctionID end
  end
  return out
end

local function fromBrowse()
  local AH = C_AuctionHouse
  if not (AH and AH.GetBrowseResults) then return end
  for _, r in ipairs(AH.GetBrowseResults() or {}) do
    if r.itemKey and r.minPrice and not r.containsOwnerItem then setLow(r.itemKey.itemID, r.minPrice) end   -- (browse rows with yours in them: wait for that item's own search)
  end
end

-- One click "check": search the auction house for a busy item, so its listings can be matched.
function MH.searchFor(itemID)
  local AH = C_AuctionHouse
  if not (AH and AH.SendSearchQuery and AH.MakeItemKey) then return false end
  local sorts = { { sortOrder = (Enum and Enum.AuctionHouseSortOrder and Enum.AuctionHouseSortOrder.Price) or 0, reverseSort = false } }
  checking = itemID
  AH.SendSearchQuery(AH.MakeItemKey(itemID), sorts, false)
  return true
end

-- The house for this character from the price file's server list (MarginPrices.realms["Realm|Faction"] = "1:113").
function MH.houseForMe()
  local key = realmKey()
  local map = MarginPrices and MarginPrices.realms
  return key and map and map[key] or nil
end

-- The house recognised at the auction house this session (nil until something matches), and how.
MH.detected, MH.how, MH.seen = nil, nil, 0
local listeners = {}
function MH.onDetect(f) listeners[#listeners + 1] = f end

-- Once recognised from listings, the house is remembered (MarginScannerDB.myHouse) so it stays confirmed after a
-- reload. WoW Forever gives addons no server name (players pick a ruleset), so it's kept per character
-- ("Name|Faction"), or per server and faction where the game does name the server.
local function charKey()
  local realm = GetRealmName and GetRealmName() or ""
  local faction = UnitFactionGroup and UnitFactionGroup("player") or nil
  if not faction then return nil end
  if realm ~= "" then return realm .. "|" .. faction end
  local name = UnitName and UnitName("player") or nil
  return name and ("@" .. name .. "|" .. faction) or nil
end
MH.who = charKey
local function remember(house)
  local d, key = db(), charKey()
  if not (d and key and house) then return end
  if type(d.myHouse) ~= "table" then d.myHouse = {} end
  d.myHouse[key] = house
end

local function setDetected(house, how)
  if not house or MH.detected == house then return end
  MH.detected, MH.how = house, how
  if how == "listings" then remember(house) end
  for _, f in ipairs(listeners) do pcall(f, house, how) end
end

function MH.check()
  if MH.detected then return end
  local d, key = db(), charKey()
  local saved = d and key and type(d.myHouse) == "table" and d.myHouse[key]
  if saved then setDetected(saved, "saved") return end
  local mine = MH.houseForMe()
  if mine then setDetected(mine, "server") end
end

-- The house remembered for this character's server and faction (nil if never recognised here).
function MH.remembered()
  local d, key = db(), charKey()
  return d and key and type(d.myHouse) == "table" and d.myHouse[key] or nil
end

local function match(ids)
  MH.seen = MH.seen + #ids
  if #ids > 0 then MH.lastIds = { ids[1], ids[2], ids[3] } end
  local map, votes = fingerprints(), {}
  for _, id in ipairs(ids) do
    local house = map[id]
    if house then votes[house] = (votes[house] or 0) + 1 end
  end
  local best, n = nil, 0
  for house, v in pairs(votes) do if v > n then best, n = house, v end end
  if best then setDetected(best, "listings") else MH.check() end
end

local ev = CreateFrame("Frame")
for _, e in ipairs({ "ITEM_SEARCH_RESULTS_UPDATED", "COMMODITY_SEARCH_RESULTS_UPDATED", "OWNED_AUCTIONS_UPDATED",
    "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED", "AUCTION_HOUSE_BROWSE_RESULTS_ADDED", "AUCTION_HOUSE_SHOW" }) do
  pcall(ev.RegisterEvent, ev, e)   -- older clients may not have every event
end
ev:SetScript("OnEvent", function(_, event, a1)
  if event == "AUCTION_HOUSE_SHOW" then MH.check() return end
  if event == "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED" or event == "AUCTION_HOUSE_BROWSE_RESULTS_ADDED" then pcall(fromBrowse) return end
  local ok, ids = pcall(function()
    if event == "ITEM_SEARCH_RESULTS_UPDATED" then return fromItemSearch(a1)
    elseif event == "COMMODITY_SEARCH_RESULTS_UPDATED" then return fromCommoditySearch(a1)
    else return fromOwned() end
  end)
  if ok and ids then match(ids) end   -- (no server notes: WoW Forever gives addons no server name)
end)
