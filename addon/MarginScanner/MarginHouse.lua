-- Margin Tools: which auction house is yours, with no guessing.
-- Blizzard names every Forever auction house just "Alliance/Horde/Blackwater Auction House", so players can't tell
-- which house number is theirs. Two ways Margin Tools finds out:
--   1. Listings you look at. Every auction ID belongs to one house only. The daily price file carries a few hundred
--      recent auction IDs per house (MarginPrices.ids) for the busiest items (ore, herbs, cloth...); the first one
--      you see when you click into an item tells Margin Tools your house.
--   2. A house recognised before is remembered per character (WoW Forever gives addons no server name, so houses
--      can't be matched to servers).
-- Nothing about the listings is kept.

-- ---------------------------------------------------------------- gear with a random name
-- Gear with a random name ("Potent Belt of the Tiger", Zach, 12/29/2026). Every version sells for something
-- else, so the plain item has no price: each version has its own, matched by the bonus id in the item's link.
-- A version gets a number of its own, the item's plus a million for each bonus id, so everything that keeps a price by
-- item number (Sell, your own prices, what was just seen at the auction house) keeps one a version. An ordinary item's
-- number is under a million and stays as it is: MV.base(number) is always the item itself.
-- (In this file and not one of its own: the game only finds a new file when it's restarted, and Sell can't do without this
-- after an update and a /reload.)
local ns = select(2, ...)   -- Margin Tools' own table: what the files share, so none of it is global
local MV = {}
ns.MarginVersions = MV
do
local STEP = 1000000

function MV.base(id) return id and id > STEP and id % STEP or id end
function MV.is(id) return (id or 0) > STEP end

-- Which bonus ids are versions, and how the price file spells them (two letters each).
local LETTERS = "0123456789abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ-_"
local VALUE = {}
for i = 1, 64 do VALUE[LETTERS:byte(i)] = i - 1 end
local spelled, spelledFrom
local function codes()
  local text = ns.MarginPrices and ns.MarginPrices.versionIds
  if type(text) ~= "string" then return {} end
  if spelledFrom ~= text then
    spelled, spelledFrom = {}, text
    local n = 0
    for b in text:gmatch("%d+") do
      local hi, lo = math.floor(n / 64) + 1, n % 64 + 1
      spelled[tonumber(b)] = LETTERS:sub(hi, hi) .. LETTERS:sub(lo, lo)
      n = n + 1
    end
  end
  return spelled
end

-- A link's number: a version's own when it's one Margin has prices of, else the item's. And the item's.
-- item:id:enchant:4 gems:suffix:unique:level:spec:modifiers:context:how many bonus ids:them...
local links = {}   -- version -> a link of it, for its name
function MV.of(link)
  local list = type(link) == "string" and link:match("item:([%d:%-]+)")
  if not list then return nil end
  local id, rest = list:match("^(%d+):?(.*)$")
  id = tonumber(id)
  local count, bonus = rest:match("^" .. ("[^:]*:"):rep(11) .. "(%d+):(.*)$")
  if not count then return id, id end
  local known, found, n = codes(), nil, 0
  for b in bonus:gmatch("([^:]*):?") do
    n = n + 1
    if n > tonumber(count) then break end
    b = tonumber(b)
    if b and known[b] then
      if found then return id, id end   -- (two at once: not one the price file knows)
      found = b
    end
  end
  if not found then return id, id end
  local v = id + found * STEP
  if link:find("%[.") and not link:find("[]", 1, true) then links[v] = link end   -- (its name can come later than the link)
  return v, id
end
-- What's in a bag slot or at an auction house location, by its link.
function MV.at(loc)
  if not (C_Item and C_Item.GetItemLink and loc) then return nil end
  local ok, link = pcall(C_Item.GetItemLink, loc)
  return ok and MV.of(link) or nil
end
function MV.link(v) return links[v] end
function MV.name(v)
  local link = links[v]
  return link and link:match("%[(.-)%]") or nil
end

-- { usual, now } of a version at a house, copper each (now: false when none was listed). From the price file: one string
-- a house, "item:" and six letters a version, read only for the item you ask about.
-- Does the price file keep this item by version there?
function MV.has(id, house)
  local all = ns.MarginPrices and ns.MarginPrices.versions
  local text = id and type(all) == "table" and all[house or ""]
  if type(text) ~= "string" then return false end
  id = MV.base(id)
  return (text:find("^" .. id .. ":") or text:find(";" .. id .. ":", 1, true)) ~= nil
end
local cache, cacheOf = {}, nil
local function price(a, b)
  if a == 46 then return false end   -- "."
  return math.floor(100 * math.exp(0.004 * (VALUE[a] * 64 + VALUE[b])) + 0.5)
end
function MV.price(v, house)
  local all = ns.MarginPrices and ns.MarginPrices.versions
  local text = MV.is(v) and type(all) == "table" and all[house or ""]
  if type(text) ~= "string" then return nil end
  if cacheOf ~= text then cache, cacheOf = {}, text end
  local got = cache[v]
  if got ~= nil then return got or nil end
  cache[v] = false
  local id = v % STEP
  local at = text:find("^" .. id .. ":") and #tostring(id) + 2 or select(2, text:find(";" .. id .. ":", 1, true))
  local code = codes()[math.floor(v / STEP)]
  if not (at and code) then return nil end
  if text:byte(at) == 58 then at = at + 1 end
  local stop = (text:find(";", at, true) or #text + 1) - 1
  for i = at, stop - 5, 6 do
    if text:sub(i, i + 1) == code then
      local a, b, c, d = text:byte(i + 2, i + 5)
      cache[v] = { price(a, b), price(c, d) }
      break
    end
  end
  return cache[v] or nil
end

-- What selling one brings after the auction house's cut: its usual price, or today's when that's lower.
function MV.gets(v, house)
  local p = MV.price(v, house)
  if not p then return nil end
  local cut = ns.MarginGold and ns.MarginGold.cutFor and house and ns.MarginGold.cutFor(house) or 0.05
  return math.floor(math.min(p[1], p[2] or p[1]) * (1 - cut))
end
-- What these cost is what others ask for them, and a piece can sit for days: selling has to beat disenchanting clearly.
MV.SURE = 0.6
end

-- ---------------------------------------------------------------- your auction house
local MH = {}
ns.MarginHouse = MH


local function db()
  return MarginScannerDB
end

local function realmKey()
  local realm = GetRealmName and GetRealmName() or nil
  local faction = UnitFactionGroup and UnitFactionGroup("player") or nil
  if not realm or realm == "" or not faction then return nil end
  return realm .. "|" .. faction
end

-- auction ID -> house key, from the price file (read once, when first needed).
local idHouse
local function fingerprints()
  if idHouse then return idHouse end
  idHouse = {}
  for house, text in pairs((ns.MarginPrices and ns.MarginPrices.ids) or {}) do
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
MH.seenIn = {}   -- item -> the auction house that was in (nil: not known yet)
MH.total = {}   -- item -> { how many are for sale, time() }, from the last browse search it was in (MarginScan)
MH.rev = 0   -- goes up when a lowest price changed: the windows draw again then. quiet: a scan's, told once for all of them
local function setLow(itemID, each, quiet)
  if not itemID then return end
  if not quiet and (not MH.seenAt[itemID] or MH.lowest[itemID] ~= ((each and each > 0) and each or nil)) then MH.rev = MH.rev + 1 end
  MH.seenAt[itemID] = time()
  MH.seenIn[itemID] = MH.confirmed
  -- nothing but your own listings (or none): there's no one else's price to beat, so forget the old one
  MH.lowest[itemID] = (each and each > 0) and each or nil
end
MH.setLow = setLow
-- Is an item's lowest price from this house? Every house has its own, and only the last one you saw is kept.
function MH.sawIn(id, house)
  if not (house and MH.confirmed == house and MH.seenAt[id]) then return false end
  return MH.seenIn[id] == house or MH.seenIn[id] == nil and MH.seenAt[id] >= (MH.visitAt or 0)
end

-- The game puts everyone asking the same price on one line, yours included. That line still counts when someone else is on
-- it (12/28/2026: Sell matches the lowest price now, so your next stack would have been priced off the line above).
local function others(info)
  if not info.containsOwnerItem then return true end
  if info.numOwnerItems then return (info.quantity or 1) > info.numOwnerItems end
  return (info.totalNumberOfOwners or 1) > 1
end

local function fromItemSearch(itemKey)
  local out = {}
  local AH = C_AuctionHouse
  if not (AH and AH.GetNumItemSearchResults and AH.GetItemSearchResultInfo and itemKey) then return out end
  local best
  local kinds, unknown = {}, false   -- gear "of the Bear": the cheapest of each version, told by the listings' links
  local n = AH.GetNumItemSearchResults(itemKey) or 0
  for i = 1, math.min(n, 200) do
    local info = AH.GetItemSearchResultInfo(itemKey, i)
    if info then
      if info.auctionID and i <= 50 then out[#out + 1] = info.auctionID end
      if not info.itemLink then unknown = true end
      if info.buyoutAmount and others(info) then
        local each = info.buyoutAmount / math.max(info.quantity or 1, 1)
        if not best or each < best then best = each end
        local v = ns.MarginVersions.of(info.itemLink)
        if v and ns.MarginVersions.is(v) then kinds[v] = math.min(kinds[v] or each, each) end
      end
    end
  end
  local full = not AH.HasFullItemSearchResults or AH.HasFullItemSearchResults(itemKey) ~= false
  if n > 0 or full then setLow(itemKey.itemID, best) end   -- (as below)
  for v, each in pairs(kinds) do setLow(v, each) end
  -- the version it was asked for isn't among them, and nothing's missing: none listed
  local v = MH.asked
  if v and ns.MarginVersions.base(v) == itemKey.itemID then
    if not kinds[v] and full and n <= 200 and not unknown then setLow(v, nil) end
    if kinds[v] or full then MH.asked = nil end
  end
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
      if info.unitPrice and others(info) and (not best or info.unitPrice < best) then best = info.unitPrice end
    end
  end
  -- (nothing in it and more to come isn't "none listed": the price stays until the list is really there)
  if n > 0 or not AH.HasFullCommoditySearchResults or AH.HasFullCommoditySearchResults(itemID) ~= false then setLow(itemID, best) end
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
  if not (AH and AH.GetBrowseResults) or ns.MarginScan and ns.MarginScan.scanList() then return end   -- (a scan reads its own pages)
  -- One item can come in several rows, one for each version of it ("of the Eagle", "of the Bear"): the cheapest of them is
  -- its lowest, and they're counted together. (The last row used to win: the dearest version, as they come cheapest first.)
  local low, many = {}, {}
  for _, r in ipairs(AH.GetBrowseResults() or {}) do
    local id = r.itemKey and r.itemKey.itemID
    if id and r.totalQuantity then many[id] = (many[id] or 0) + r.totalQuantity end
    if id and r.minPrice and not r.containsOwnerItem and (r.minPrice > 0 or not low[id]) then   -- (0: a version with none listed)
      low[id] = (low[id] or 0) > 0 and math.min(low[id], r.minPrice) or r.minPrice
    end   -- (browse rows with yours in them: wait for that item's own search)
  end
  for id, n in pairs(many) do MH.total[id] = { n, time() } end
  for id, each in pairs(low) do setLow(id, each) end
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
  local map = ns.MarginPrices and ns.MarginPrices.realms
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
  if best then MH.confirmed = best setDetected(best, "listings") else MH.check() end   -- (confirmed: seen on this visit)
end

local ev = CreateFrame("Frame")
for _, e in ipairs({ "ITEM_SEARCH_RESULTS_UPDATED", "COMMODITY_SEARCH_RESULTS_UPDATED", "OWNED_AUCTIONS_UPDATED",
    "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED", "AUCTION_HOUSE_BROWSE_RESULTS_ADDED", "AUCTION_HOUSE_SHOW" }) do
  pcall(ev.RegisterEvent, ev, e)   -- older clients may not have every event
end
ev:SetScript("OnEvent", function(_, event, a1)
  if event == "AUCTION_HOUSE_SHOW" then MH.confirmed, MH.visitAt = nil, time() MH.check() return end
  if event == "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED" or event == "AUCTION_HOUSE_BROWSE_RESULTS_ADDED" then pcall(fromBrowse) return end
  local ok, ids = pcall(function()
    if event == "ITEM_SEARCH_RESULTS_UPDATED" then return fromItemSearch(a1)
    elseif event == "COMMODITY_SEARCH_RESULTS_UPDATED" then return fromCommoditySearch(a1)
    else return fromOwned() end
  end)
  if ok and ids then match(ids) end
  if event == "COMMODITY_SEARCH_RESULTS_UPDATED" and ns.MarginScan then pcall(ns.MarginScan.fromSearch, a1) end
   -- (no server notes: WoW Forever gives addons no server name)
end)

-- ---------------------------------------------------------------- /margin ah timer
-- Where the time of a one-click buy or post goes (Zach, 12/23/2026: "Can we add a timer to show between clicks?"). Off
-- unless turned on. One chat line each: from the click to the price, to bought or posted, to the auction house taking the
-- next one, with what else was sent meanwhile and by whom. The last 60 are kept in gold.ahTimes (never uploaded), also
-- when it's turned off: a second press by mistake doesn't lose them. Turned on another day, it starts over.
local clock = { frame = CreateFrame("Frame") }
clock.frame:Hide()
local SENDS = { "SendSearchQuery", "SearchForItemKeys", "SendBrowseQuery", "QueryOwnedAuctions", "QueryBids", "RequestMoreCommoditySearchResults",
  "RequestMoreItemSearchResults", "RequestMoreBrowseResults", "CancelCommoditiesPurchase",
  "ReplicateItems" }
local function goldDb() return ns.MarginGold and ns.MarginGold.db and ns.MarginGold.db() end
function MH.timing() local d = goldDb() return d and d.ahTimer == true or false end
-- Free, as far as a button shows it. A scan's page and every lookup Margin makes by itself keep the house busy for almost a
-- second each, half of it after the answer is in, and a button that turned grey each time only flickered (Zach, 12/28 and
-- 12/29/2026: "price flashing during scans"). So only your own click greys it, until the house has dealt with that one. A
-- click still checks for real, and makes everything of Margin's wait.
MH.clicked, MH.quietAt = nil, nil   -- your last click on Buy, Post or Cancel; Margin's last question of its own
function MH.quiet() MH.quietAt = GetTime() end
function MH.looksFree()
  local AH = C_AuctionHouse
  if not (AH and AH.IsThrottledMessageSystemReady) then return true end
  local ok, v = pcall(AH.IsThrottledMessageSystemReady)
  if not ok or v ~= false then return true end
  local mine = MH.clicked or -1e9
  return GetTime() - mine > 3 or (MH.quietAt or -1e9) > mine
end
-- "MarginScanner/MarginBuyQueue.lua:166": the first addon file in a stack that isn't this one.
local function sender()
  for addon, file, line in tostring(debugstack and debugstack(3, 12, 0) or ""):gmatch("AddOns/([^/\n]+)/([^\n]-%.lua)[^\n]-:(%d+)") do
    if file ~= "MarginHouse.lua" then return addon .. "/" .. file:match("[^/]*$") .. ":" .. line end
  end
  return "the game"
end
local function hookSends()
  local AH = C_AuctionHouse
  if clock.hooked or not (AH and hooksecurefunc and MH.timing()) then return end
  clock.hooked = true
  for _, n in ipairs(SENDS) do
    if type(AH[n]) == "function" then
      pcall(hooksecurefunc, AH, n, function()
        local r = clock.run
        if r and #r.sent < 8 then r.sent[#r.sent + 1] = string.format("%s +%.2f %s", n, GetTime() - r.at.click, sender()) end
      end)
    end
  end
end
local WORDS = { buy = { "Buy", "bought" }, sell = { "Sell", "posted" }, cancel = { "Cancel", "canceled" } }
local function finish()
  local r = clock.run
  if not r then return end
  clock.run = nil
  clock.frame:Hide()
  local d = goldDb()
  if not d then return end
  local a, w = r.at, WORDS[r.kind]
  local function from(stage) return a[stage] and string.format("%.2fs", a[stage] - a.click) end
  local bits = {}
  local function add(t) bits[#bits + 1] = t end
  if a.sent and a.sent - a.click > 0.01 then add("sent " .. from("sent")) end
  if a.price then add("price " .. from("price")) end
  add(a.done and (w[2] .. " " .. from("done")) or ("no answer" .. (r.why and (" (" .. r.why .. ")") or "")))
  if a.free then add("ready again " .. from("free")) end
  if r.clicks > 1 then add(r.clicks .. " clicks") end
  if r.gap then add(string.format("%.2fs after the last click", r.gap)) end
  if r.worst > 0.05 then add(string.format("slowest frame %d ms", r.worst * 1000 + 0.5)) end
  if r.dropped > 0 then add(r.dropped .. " dropped by the auction house") end
  if #r.sent > 0 then add(#r.sent .. " other " .. (#r.sent == 1 and "request" or "requests")) end
  local name = ns.MarginVersions.name(r.id) or C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(ns.MarginVersions.base(r.id)) or ("Item " .. tostring(r.id))
  local line = w[1] .. " " .. name .. ": " .. table.concat(bits, " \194\183 ")
  DEFAULT_CHAT_FRAME:AddMessage(ns.MarginUI.S.gold .. "Margin timer|r: " .. line)
  d.ahTimes = type(d.ahTimes) == "table" and d.ahTimes or {}
  table.insert(d.ahTimes, date("%m/%d %H:%M:%S ") .. line .. (#r.sent > 0 and (" [" .. table.concat(r.sent, "; ") .. "]") or "") .. (r.how and (" {" .. r.how .. "}") or ""))
  while #d.ahTimes > 60 do table.remove(d.ahTimes, 1) end
end
clock.frame:SetScript("OnUpdate", function(_, dt)
  local r = clock.run
  if not r then clock.frame:Hide() return end
  if dt > r.worst and GetTime() > r.at.click then r.worst = dt end
  if r.at.free and GetTime() - r.at.free > 1 or GetTime() - r.at.click > 12 then finish() end
end)
local function houseReady()
  local AH = C_AuctionHouse
  local ok, v = pcall(AH and AH.IsThrottledMessageSystemReady or function() return true end)
  return not ok or v ~= false
end
-- stage: "click" (a new one, or one more on the same), "sent", "price", "done". how/why: a word on it.
function MH.time(kind, stage, id, word)
  if not MH.timing() then return end
  local t, r = GetTime(), clock.run
  if stage == "click" then
    hookSends()
    if r and r.kind == kind and r.id == id and not r.at.done then r.clicks = r.clicks + 1
    else
      finish()
      r = { kind = kind, id = id, at = { click = t }, clicks = 1, worst = 0, dropped = 0, sent = {}, gap = clock.last and t - clock.last < 60 and t - clock.last or nil }
      clock.run = r
      clock.frame:Show()
    end
    r.why = word or r.why
    clock.last = t
    return
  end
  if not (r and r.kind == kind and r.id == id) or r.at[stage] then return end
  r.at[stage] = t
  if stage == "sent" then r.how, r.why = word, nil end
  if stage == "done" and houseReady() then r.at.free = t end
end
for _, e in ipairs({ "AUCTION_HOUSE_SHOW", "AUCTION_HOUSE_THROTTLED_SYSTEM_READY", "AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED", "AUCTION_HOUSE_CLOSED" }) do pcall(clock.frame.RegisterEvent, clock.frame, e) end
clock.frame:SetScript("OnEvent", function(_, event)
  local r = clock.run
  if event == "AUCTION_HOUSE_SHOW" then   -- so you know it's running before you click
    if MH.timing() then DEFAULT_CHAT_FRAME:AddMessage(ns.MarginUI.S.gold .. "Margin timer|r: running. Buy, post or cancel and each one's times show here.") end
    return
  end
  if not r then return end
  if event == "AUCTION_HOUSE_CLOSED" then finish()
  elseif event == "AUCTION_HOUSE_THROTTLED_MESSAGE_DROPPED" then r.dropped = r.dropped + 1
  elseif event == "AUCTION_HOUSE_THROTTLED_SYSTEM_READY" and r.at.done and not r.at.free then r.at.free = GetTime() end
end)
function MH.timerCommand()
  local d = goldDb()
  if not d then return end
  if d.ahTimer then finish() d.ahTimer = nil
  else
    d.ahTimer = true
    local lastOne = type(d.ahTimes) == "table" and d.ahTimes[#d.ahTimes]
    if type(lastOne) ~= "string" or lastOne:sub(1, 5) ~= date("%m/%d") then d.ahTimes = nil end
  end
  DEFAULT_CHAT_FRAME:AddMessage(ns.MarginUI.S.gold .. "Margin Tools|r: the auction house timer is " .. (d.ahTimer and "ON: buy or post with one click and each one's times show here. /margin ah timer again when you're done: it opens your times, ready to copy." or "OFF."))
  if not d.ahTimer and type(d.ahTimes) == "table" and #d.ahTimes > 0 and ns.MarginReport and ns.MarginReport.openTimes then ns.MarginReport.openTimes() end
end
