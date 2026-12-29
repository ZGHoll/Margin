-- Margin Tools: prices straight from the auction house you're standing at (12/28/2026, Zach: "I think we should have the
-- ability to scan, and then yes, live scan and maybe micro updates").
--   1. A full scan (/margin ah scan): every listing in the house, read a few milliseconds a frame, and the market price of
--      each item worked out as the price file does it: what the cheapest 20% for sale costs.
--   2. What you look at: an item's own search gives its exact price at once.
--   3. Small updates: while the house is open and you aren't clicking, your own items (bags, shopping list, auctions) are
--      asked about again, all in one search. Never while you're about to buy, post or cancel.
-- Whichever is newest wins, the hourly price file included (MarginAuction.now). Kept per auction house in
-- MarginScannerDB.scan, never uploaded. Prices are only kept for a house that was recognised: by its listings, or a full
-- scan by its prices, so the goblins' prices never pass for your own house's.

local SC = {}
MarginScan = SC
SC.BUDGET = 4          -- milliseconds a frame for the scan's own work
SC.EVERY = 45          -- seconds between two small updates
SC.CALM = 10           -- ... and this long without a click
SC.KEYS = 80           -- items in one small update
SC.ANSWER = 30         -- seconds to wait for a full scan's listings
SC.KEEP = 24 * 3600    -- an older scan is thrown away
SC.ENOUGH = 200        -- items to compare before a house is recognised by its prices

local function AH() return C_AuctionHouse end
local function clock() return GetServerTime and GetServerTime() or time() end
local function say(t) DEFAULT_CHAT_FRAME:AddMessage(MarginUI.S.gold .. "Margin Tools|r: " .. t) end
local function commas(n)
  local s, k = tostring(math.floor(n + 0.5)), 1
  while k > 0 do s, k = s:gsub("^(%d+)(%d%d%d)", "%1,%2") end
  return s
end
local function open() return AuctionHouseFrame ~= nil and AuctionHouseFrame:IsShown() == true end
local function featureOn() return not (MarginUI and MarginUI.on) or MarginUI.on("ah") end

-- What the cheapest 20% of the units for sale cost each: the price file's own rule (update_data.py, market_snapshot).
-- units: { [price each] = how many }. total: how many are for sale in all, when `units` is only the cheapest of them.
-- nil when they don't reach the 20%.
function SC.market(units, total)
  local prices, sum = {}, 0
  for each, qty in pairs(units) do prices[#prices + 1] = each sum = sum + qty end
  if #prices == 0 then return nil end
  table.sort(prices)
  local target, got = math.max(total or 0, sum) * 0.2, 0
  for _, each in ipairs(prices) do
    got = got + units[each]
    if got >= target then return each end
  end
end

-- ---------------------------------------------------------------- what's known
local read = {}   -- house -> { t =, map = { [item] = copper } }, from the saved text
local live = {}   -- house -> { [item] = { copper or false (none listed), time } }, this session's own looks

local function scanOf(house)
  local s = read[house]
  if s ~= nil then return s or nil end
  local d = type(MarginScannerDB) == "table" and type(MarginScannerDB.scan) == "table" and MarginScannerDB.scan[house]
  read[house] = false
  if type(d) ~= "table" or type(d.p) ~= "string" or not tonumber(d.t) then return nil end
  local map = {}
  for id, c in d.p:gmatch("(%d+):(%d+)") do map[tonumber(id)] = tonumber(c) end
  read[house] = { t = tonumber(d.t), map = map }
  return read[house]
end

-- The newest price of an item seen at a house (nil: none listed then) and when that was (nil: never looked).
function SC.price(id, house)
  local s = scanOf(house)
  local p, t = s and s.map[id], s and s.t
  local l = live[house] and live[house][id]
  if l and (not t or l[2] >= t) then p, t = l[1] or nil, l[2] end
  return p, t
end

-- For an item the price file has no usual price of. Not for weapons and armor: their versions ("of the Eagle") share an
-- item id and sell for very different prices.
function SC.only(id, house)
  local p, t = SC.price(id, house)
  if not p then return nil end
  local class = C_Item and C_Item.GetItemInfoInstant and select(6, C_Item.GetItemInfoInstant(id))
  if not class or class == 2 or class == 4 then return nil end
  return p, t
end

local function setLive(house, id, price)
  live[house] = live[house] or {}
  live[house][id] = { price or false, clock() }
end

-- An item's own search came in (MarginHouse): its exact price, when all of it is there, or the 20% can be told from how
-- many the last browse search said are for sale.
function SC.fromSearch(id)
  local A, MH = AH(), MarginHouse
  local house = MH and MH.confirmed
  if not (house and id and A and A.GetNumCommoditySearchResults) then return end
  local full = A.HasFullCommoditySearchResults and A.HasFullCommoditySearchResults(id)
  local total = MH.total and MH.total[id]
  if total and time() - total[2] > 120 then total = nil end
  if not (full or total) then return end
  local n, units = A.GetNumCommoditySearchResults(id) or 0, {}
  for i = 1, math.min(n, 1000) do
    local r = A.GetCommoditySearchResultInfo(id, i)
    if r and (r.unitPrice or 0) > 0 then units[r.unitPrice] = (units[r.unitPrice] or 0) + math.max(r.quantity or 1, 1) end
  end
  if n == 0 then if full then setLive(house, id, nil) end return end
  local each = SC.market(units, not full and total[1] or nil)
  if each then setLive(house, id, each) end
end

-- ---------------------------------------------------------------- the full scan
local job          -- the scan under way
local worker = CreateFrame("Frame")
worker:Hide()
SC.worker = worker   -- (for tests)
local ms = debugprofilestop or function() return GetTime() * 1000 end

local function log(j, how)
  local d = MarginScannerDB
  if type(d) ~= "table" then return end
  d.scanLog = type(d.scanLog) == "table" and d.scanLog or {}
  table.insert(d.scanLog, date("%m/%d %H:%M:%S ") .. how .. string.format(": %d of %d listings, %d items, answered %.1fs, done %.1fs, slowest frame %.0f ms%s%s",
    j.i or 0, j.n or 0, j.count or 0, j.answered or 0, GetTime() - j.at, (j.worst or 0) * 1000, j.other and ", another addon's scan" or "", j.scores and (" [" .. j.scores .. "]") or ""))
  while #d.scanLog > 10 do table.remove(d.scanLog, 1) end
end

local function stop(how, text)
  local j = job
  job = nil
  worker:Hide()
  if not j then return end
  log(j, how)
  if text and not j.other then say(text) end
  if SC.changed then pcall(SC.changed) end
end

-- Whether a scan is running, and how far along it is: "asking", or "reading" with 0 to 1.
function SC.state()
  if not job then return nil end
  return job.stage == "asking" and "asking" or "reading", job.n and job.n > 0 and job.i / job.n or 0
end

local function begin(other)
  job = { at = GetTime(), stage = "asking", i = 0, items = {}, worst = 0, other = other }
  worker:Show()
end

function SC.start()
  local A = AH()
  if not (A and A.ReplicateItems and A.GetNumReplicateItems and A.GetReplicateItemInfo) then say("this version of the game can't scan the whole auction house.") return false end
  if not featureOn() then say("Auction house is off in Settings > Features.") return false end
  if not open() then say("open the auction house first, then scan.") return false end
  if job and not job.other then return false end
  -- the list from a moment ago is still coming in: a new scan would read that one again and call it new
  if GetTime() - (SC.heardAt or -1e9) < 60 then say("a scan just came in. Try again in a minute.") return false end
  begin()
  local ok, err = pcall(A.ReplicateItems)
  if not ok then stop("refused (" .. tostring(err) .. ")", "the game wouldn't start a scan.") return false end
  if SC.changed then pcall(SC.changed) end
  return true
end

-- Which house is this? Its prices say: for every house in the price file, how many items cost about the same (15%) here.
local function score(house, made)
  local same, all = 0, 0
  MarginAuction.eachFile(house, function(id, copper)
    local m = made[id]
    if m and m[2] >= 5 then
      all = all + 1
      if math.abs(m[1] / copper - 1) <= 0.15 then same = same + 1 end
    end
  end)
  return all >= SC.ENOUGH and same / all or 0
end

local function whichHouse(scores)
  local best, second
  for _, s in ipairs(scores) do
    if not best or s[2] > best[2] then best, second = s, best elseif not second or s[2] > second[2] then second = s end
  end
  local MH, d = MarginHouse, MarginGold and MarginGold.db and MarginGold.db()
  local mine = d and d.house or MH and MH.detected
  if best and best[2] >= 0.2 and (best[1] == mine or best[2] >= 1.25 * (second and second[2] or 0)) then return best[1] end
  return MH and MH.confirmed   -- told by its listings this visit
end

local STAGES = {}
function STAGES.asking(j)
  local n = AH().GetNumReplicateItems() or 0
  if j.heard and n > 0 then j.n, j.stage, j.answered = n, "reading", GetTime() - j.at return end
  if GetTime() - j.at > SC.ANSWER then
    stop("no answer", "the auction house didn't answer. It may only allow a full scan every 15 minutes or so: try again a bit later.")
  end
end
function STAGES.reading(j)
  local A, items = AH(), j.items
  local stopAt = ms() + SC.BUDGET
  repeat
    for _ = 1, 40 do
      if j.i >= j.n then
        local n = A.GetNumReplicateItems() or 0
        if n > j.n then j.n = n else j.stage, j.made, j.count = "pricing", {}, 0 return end
      end
      local _, _, count, _, _, _, _, _, _, buyout, _, _, _, _, _, _, id = A.GetReplicateItemInfo(j.i)
      j.i = j.i + 1
      if id and count and count > 0 and buyout and buyout > 0 then   -- (0: only bids)
        local each, it = buyout / count, items[id]
        if not it then it = { units = {}, n = 0 } items[id] = it end
        it.units[each] = (it.units[each] or 0) + count
        it.n = it.n + 1
        j.good = (j.good or 0) + 1
      end
    end
  until ms() >= stopAt
end
function STAGES.pricing(j)
  local stopAt = ms() + SC.BUDGET
  repeat
    local id, it = next(j.items)
    if not id then j.items, j.stage, j.h, j.points = nil, "house", 0, {} return end
    j.items[id] = nil
    local each = SC.market(it.units)
    if each then j.made[id] = { math.max(1, math.floor(each + 0.5)), it.n } j.count = j.count + 1 end
  until ms() >= stopAt
end
function STAGES.house(j)   -- one a frame
  j.h = j.h + 1
  local h = ((MarginPrices and MarginPrices.houses) or {})[j.h]
  if h then j.points[#j.points + 1] = { h.key, score(h.key, j.made) } return end
  local bits = {}
  table.sort(j.points, function(a, b) return a[2] > b[2] end)
  for i = 1, math.min(3, #j.points) do bits[i] = string.format("%s %.0f%%", j.points[i][1], j.points[i][2] * 100) end
  j.scores = table.concat(bits, ", ")
  -- a list that broke off, or one with nothing readable in it, isn't the house's prices
  if (j.good or 0) < j.n * 0.5 then stop("cut short", "the scan broke off, so the prices stay as they were.") return end
  local house = whichHouse(j.points)
  if not house then stop("house not recognised", "Margin couldn't tell which auction house this is, so the prices stay as they were.") return end
  j.house, j.stage = house, "saving"
end
function STAGES.saving(j)
  local out, map = {}, {}
  for id, m in pairs(j.made) do
    local usual, sure = MarginAuction.normal(id, j.house)
    -- one to three listings at 8 times the usual price or more: someone moving gold, not a price (as the price file does it)
    if not (usual and sure ~= "rough" and m[2] <= 3 and m[1] >= usual * 8) then
      out[#out + 1], map[id] = id .. ":" .. m[1], m[1]
    end
  end
  local d, t = MarginScannerDB, clock()
  d.scan = type(d.scan) == "table" and d.scan or {}
  d.scan[j.house] = { t = t, n = j.n, p = table.concat(out, ",") }
  read[j.house] = { t = t, map = map }
  if MarginHouse then MarginHouse.confirmed = j.house end
  local name = MarginAuction.houseName and MarginGold.houseShort(MarginAuction.houseName(j.house)) or j.house
  stop("done", string.format("scanned %s listings in %.0f seconds. Prices for %s items at %s are live.", commas(j.n), GetTime() - j.at,
    commas(#out), name))
end
worker:SetScript("OnUpdate", function(_, dt)
  local j = job
  if not j then worker:Hide() return end
  if GetTime() > j.at and (dt or 0) > j.worst then j.worst = dt end
  local ok, err = pcall(STAGES[j.stage], j)
  if not ok then stop("error (" .. tostring(err) .. ")", "the scan stopped: " .. tostring(err)) end
end)

-- ---------------------------------------------------------------- small updates
local micro = { at = 0 }
SC.micro = micro
local function mine()
  local keys, seen, MH = {}, {}, MarginHouse
  local function take(list)
    for _, e in ipairs(type(list) == "table" and list or {}) do
      local id = type(e) == "table" and e.id
      if id and not seen[id] and #keys < SC.KEYS and time() - (MH.seenAt[id] or 0) >= SC.EVERY - 5 then
        seen[id] = true
        keys[#keys + 1] = id
      end
    end
  end
  for _, m in ipairs({ { MarginBuyQueue, "queue" }, { MarginSellQueue, "queue" }, { MarginUndercut, "rows" } }) do
    if m[1] and m[1][m[2]] then
      local ok, list = pcall(m[1][m[2]])
      if ok then take(list) end
    end
  end
  return keys, seen
end
local function overButton()
  for _, q in ipairs({ MarginBuyQueue, MarginSellQueue, MarginUndercut }) do
    local w = q and q.window and q.window()
    if w and w:IsShown() and w:IsMouseOver() then return true end
  end
  return false
end
-- You're using the auction house's own search list, or buying from one item's listings: an update would replace it.
local function inUse()
  if micro.yours then return true end
  if MarginShop and (MarginShop.pending or MarginShop.queued) then return true end
  for _, n in ipairs({ "BrowseResultsFrame", "CommoditiesBuyFrame", "ItemBuyFrame" }) do
    local f = AuctionHouseFrame and rawget(AuctionHouseFrame, n)
    if type(f) == "table" and f.IsShown and f:IsShown() then return true end
  end
  return false
end
function SC.update()
  local A, MH = AH(), MarginHouse
  local d = MarginGold and MarginGold.db and MarginGold.db()
  if not (d and d.liveAH ~= false and featureOn() and open() and A and A.SearchForItemKeys and A.MakeItemKey and MH) then return false end
  if (job and job.stage == "asking") or inUse() or overButton() then return false end
  local t = GetTime()
  if t - micro.at < SC.EVERY or t - math.max(MH.clicked or 0, micro.opened or 0) < SC.CALM then return false end
  if A.IsThrottledMessageSystemReady and A.IsThrottledMessageSystemReady() == false then return false end
  micro.at = t
  local ids, asked = mine()
  if #ids == 0 then return false end
  local keys = {}
  for i, id in ipairs(ids) do keys[i] = A.MakeItemKey(id) end
  MH.own = true   -- (Margin's search, not yours)
  local ok = pcall(A.SearchForItemKeys, keys, { { sortOrder = (Enum and Enum.AuctionHouseSortOrder and Enum.AuctionHouseSortOrder.Price) or 0, reverseSort = false } })
  MH.own = nil
  micro.asked = ok and { ids = asked, at = t } or nil
  return ok
end
-- The answer: MarginHouse has read the lowest prices already. What didn't come back has none listed.
local function answered()
  local A, q = AH(), micro.asked
  if not q then return end
  if A.HasFullBrowseResults and not A.HasFullBrowseResults() then return end
  micro.asked = nil
  if GetTime() - q.at > 10 then return end
  local back, any = {}, false
  for _, r in ipairs((A.GetBrowseResults and A.GetBrowseResults()) or {}) do
    if r.itemKey and r.itemKey.itemID then
      if not q.ids[r.itemKey.itemID] then return end   -- (another search's answer)
      back[r.itemKey.itemID], any = true, true
    end
  end
  if not any then return end
  for id in pairs(q.ids) do if not back[id] then MarginHouse.setLow(id, nil) end end
end

local function hook()
  local A = AH()
  if micro.hooked or not (A and hooksecurefunc) then return end
  micro.hooked = true
  for _, n in ipairs({ "SendBrowseQuery", "SearchForItemKeys" }) do
    if type(A[n]) == "function" then
      pcall(hooksecurefunc, A, n, function() if not (MarginHouse and MarginHouse.own) then micro.yours, micro.asked = true, nil end end)
    end
  end
end

local ticker = CreateFrame("Frame")
ticker:Hide()
SC.ticker = ticker
ticker:SetScript("OnUpdate", function(_, dt)
  micro.wait = (micro.wait or 0) + (dt or 0)
  if micro.wait < 2 then return end
  micro.wait = 0
  if not open() then ticker:Hide() return end
  pcall(SC.update)
end)

local ev = CreateFrame("Frame")
for _, e in ipairs({ "AUCTION_HOUSE_SHOW", "AUCTION_HOUSE_CLOSED", "REPLICATE_ITEM_LIST_UPDATE", "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED",
    "AUCTION_HOUSE_BROWSE_RESULTS_ADDED", "PLAYER_LOGIN" }) do pcall(ev.RegisterEvent, ev, e) end
ev:SetScript("OnEvent", function(_, event)
  if event == "PLAYER_LOGIN" then   -- old scans don't sit in the saved file for good
    local s = type(MarginScannerDB) == "table" and MarginScannerDB.scan
    if type(s) == "table" then
      for house, x in pairs(s) do if type(x) ~= "table" or clock() - (tonumber(x.t) or 0) > SC.KEEP then s[house] = nil end end
    end
  elseif event == "AUCTION_HOUSE_SHOW" then
    if not featureOn() then return end
    hook()
    micro.yours, micro.asked, micro.opened, micro.at = nil, nil, GetTime(), GetTime()
    ticker:Show()
  elseif event == "AUCTION_HOUSE_CLOSED" then
    ticker:Hide()
    if job and job.stage == "asking" then stop("closed", "the auction house closed before the scan started.") end
  elseif event == "REPLICATE_ITEM_LIST_UPDATE" then
    if not featureOn() then return end
    -- the game says this again and again while it loads item names: one reading each list is enough
    local quiet = GetTime() - (SC.heardAt or -1e9)
    SC.heardAt = GetTime()
    if job then job.heard = true
    elseif open() and quiet > 300 then begin(true) job.heard = true end   -- another addon scanned: the same list, for free
  else answered() end
end)
