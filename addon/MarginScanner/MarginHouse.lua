-- Margin Tools: which auction house is yours, with no guessing.
-- Blizzard names every Forever auction house just "Alliance/Horde/Blackwater Auction House", so players can't tell
-- which house number is theirs. While you look around the auction house, this notes a few auction IDs (numbers
-- the game gives each listing) with your server's name and faction. When you upload your file, Margin matches those
-- IDs with its hourly data and learns which house belongs to which server, for everyone: the site can then offer
-- "pick your server", and the addon picks your house by itself.
-- Nothing else about the listings is kept, and nothing leaves your computer unless you upload your file.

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
    for id in (old:match(":(.*)$") or ""):gmatch("%d+") do
      id = tonumber(id)
      if #list >= KEEP then break end
      if id and not seen[id] then seen[id] = true list[#list + 1] = id end
    end
  end
  while #list > KEEP do table.remove(list) end
  d.ahSeen[key] = time() .. ":" .. table.concat(list, ",")
end

local function idsFromItemSearch(itemKey)
  local out = {}
  local AH = C_AuctionHouse
  if not (AH and AH.GetNumItemSearchResults and AH.GetItemSearchResultInfo and itemKey) then return out end
  for i = 1, math.min(AH.GetNumItemSearchResults(itemKey) or 0, 10) do
    local info = AH.GetItemSearchResultInfo(itemKey, i)
    if info and info.auctionID then out[#out + 1] = info.auctionID end
  end
  return out
end

local function idsFromCommoditySearch(itemID)
  local out = {}
  local AH = C_AuctionHouse
  if not (AH and AH.GetNumCommoditySearchResults and AH.GetCommoditySearchResultInfo and itemID) then return out end
  for i = 1, math.min(AH.GetNumCommoditySearchResults(itemID) or 0, 10) do
    local info = AH.GetCommoditySearchResultInfo(itemID, i)
    if info and info.auctionID then out[#out + 1] = info.auctionID end
  end
  return out
end

local function idsFromOwned()
  local out = {}
  local AH = C_AuctionHouse
  if not (AH and AH.GetNumOwnedAuctions and AH.GetOwnedAuctionInfo) then return out end
  for i = 1, math.min(AH.GetNumOwnedAuctions() or 0, 10) do
    local info = AH.GetOwnedAuctionInfo(i)
    if info and info.auctionID then out[#out + 1] = info.auctionID end
  end
  return out
end

-- The house for this character from the price file's server list (MarginPrices.realms["Realm|Faction"] = "1:113").
function MH.houseForMe()
  local key = realmKey()
  local map = MarginPrices and MarginPrices.realms
  return key and map and map[key] or nil
end

local ev = CreateFrame("Frame")
for _, e in ipairs({ "ITEM_SEARCH_RESULTS_UPDATED", "COMMODITY_SEARCH_RESULTS_UPDATED", "OWNED_AUCTIONS_UPDATED" }) do
  pcall(ev.RegisterEvent, ev, e)   -- older clients may not have every event
end
ev:SetScript("OnEvent", function(_, event, a1)
  local ok, ids = pcall(function()
    if event == "ITEM_SEARCH_RESULTS_UPDATED" then return idsFromItemSearch(a1)
    elseif event == "COMMODITY_SEARCH_RESULTS_UPDATED" then return idsFromCommoditySearch(a1)
    else return idsFromOwned() end
  end)
  if ok and ids then note(ids) end
end)
