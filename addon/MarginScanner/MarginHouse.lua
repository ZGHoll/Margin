-- Margin Tools: which auction house is yours, with no guessing.
-- Blizzard names every Forever auction house just "Alliance/Horde/Blackwater Auction House", so players can't tell
-- which house number is theirs. Two ways Margin Tools finds out:
--   1. Listings you browse. WoW Forever has the classic auction house, where an exact listing (item, stack size and
--      buyout) almost always exists at one house only. The daily price file carries a few hundred recent listings
--      per house (MarginPrices.ids); the first one you see tells Margin Tools your house.
--   2. Your server. Each browse also notes a few listings with your server's name and faction. When you upload your
--      file, Margin matches them with its hourly data and learns which house belongs to which server, for everyone
--      (MarginPrices.realms).
-- Nothing else about the listings is kept, and nothing leaves your computer unless you upload your file.

local MH = {}
MarginHouse = MH

local KEEP = 30                      -- listings kept per server and faction (the newest)

local function db()
  return MarginScannerDB
end

local function realmKey()
  local realm = GetRealmName and GetRealmName() or nil
  local faction = UnitFactionGroup and UnitFactionGroup("player") or nil
  if not realm or realm == "" or not faction then return nil end
  return realm .. "|" .. faction
end

-- Saved as ["Realm|Faction"] = "time:item.stack.buyout,..." (newest first).
local function note(sigs)
  local d = db()
  local key = realmKey()
  if not (d and key) or #sigs == 0 then return end
  if type(d.ahSeen) ~= "table" then d.ahSeen = {} end
  local old = d.ahSeen[key]
  local list, seen = {}, {}
  for _, sig in ipairs(sigs) do
    local s = sig:gsub(":", ".")
    if not seen[s] then seen[s] = true list[#list + 1] = s end
  end
  if type(old) == "string" then
    for s in (old:match("^%d+:(.*)$") or ""):gmatch("[^,]+") do
      if #list >= KEEP then break end
      if s:find(".", 1, true) and not seen[s] then seen[s] = true list[#list + 1] = s end
    end
  end
  while #list > KEEP do table.remove(list) end
  d.ahSeen[key] = time() .. ":" .. table.concat(list, ",")
end

-- "item:stack:buyout" -> house key, from the price file (read once, when first needed).
local sigHouse
local function fingerprints()
  if sigHouse then return sigHouse end
  sigHouse = {}
  for house, text in pairs((MarginPrices and MarginPrices.ids) or {}) do
    if type(text) == "string" then
      for sig in text:gmatch("[^,]+") do sigHouse[sig] = house end
    end
  end
  return sigHouse
end

-- Listings on the current Browse page as "item:stack:buyout", and the cheapest buyout per item seen this session
-- (for the pricing helper).
MH.lowest = {}
local function pageListings()
  local out = {}
  if not (GetNumAuctionItems and GetAuctionItemInfo) then return out end
  local n = GetNumAuctionItems("list") or 0
  for i = 1, math.min(n, 50) do
    local _, _, count, _, _, _, _, _, _, buyout, _, _, _, _, _, _, itemId = GetAuctionItemInfo("list", i)
    if itemId and buyout and buyout > 0 and count and count > 0 then
      out[#out + 1] = itemId .. ":" .. count .. ":" .. buyout
      local each = buyout / count
      if not MH.lowest[itemId] or each < MH.lowest[itemId] then MH.lowest[itemId] = each end
    end
  end
  return out
end

-- The house for this character from the price file's server list (MarginPrices.realms["Realm|Faction"] = "1:113").
function MH.houseForMe()
  local key = realmKey()
  local map = MarginPrices and MarginPrices.realms
  return key and map and map[key] or nil
end

-- The house recognised at the auction house this session (nil until a fingerprint matches), and how.
MH.detected, MH.how = nil, nil
local listeners = {}
function MH.onDetect(f) listeners[#listeners + 1] = f end

local function setDetected(house, how)
  if not house or MH.detected == house then return end
  MH.detected, MH.how = house, how
  for _, f in ipairs(listeners) do pcall(f, house, how) end
end

function MH.check()
  if not MH.detected then
    local mine = MH.houseForMe()
    if mine then setDetected(mine, "server") end
  end
end

local ev = CreateFrame("Frame")
pcall(ev.RegisterEvent, ev, "AUCTION_ITEM_LIST_UPDATE")
pcall(ev.RegisterEvent, ev, "AUCTION_HOUSE_SHOW")
ev:SetScript("OnEvent", function(_, event)
  if event == "AUCTION_HOUSE_SHOW" then MH.check() return end
  local ok, sigs = pcall(pageListings)
  if not ok or not sigs then return end
  note(sigs)
  local map, votes = fingerprints(), {}
  for _, sig in ipairs(sigs) do
    local house = map[sig]
    if house then votes[house] = (votes[house] or 0) + 1 end
  end
  local best, n = nil, 0
  for house, v in pairs(votes) do if v > n then best, n = house, v end end
  if best then setDetected(best, "listings") else MH.check() end
end)
