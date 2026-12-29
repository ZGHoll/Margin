-- Margin Tools: prices straight from the auction house you're standing at (12/28/2026, Zach: "I think we should have the
-- ability to scan, and then yes, live scan and maybe micro updates").
--   1. A full scan (/margin ah scan): every listing in the house, read a few milliseconds a frame, and the market price of
--      each item worked out as the price file does it: what the cheapest 20% for sale costs.
--      It starts by itself when the house opens and the prices are over 15 minutes old (Zach: "Have the addon do it every
--      single time the AH is opened?"), and goes out to guild and party when it's done (MarginScanShare.lua).
--   2. What you look at: an item's own search gives its exact price at once.
--   3. Small updates: while the house is open and you aren't clicking, your own items (bags, shopping list, auctions) are
--      asked about again, all in one search. Never while you're about to buy, post or cancel.
-- Whichever is newest wins, the hourly price file included (MarginAuction.now). Kept per auction house in
-- MarginScannerDB.scan, never uploaded (guild and party get it: MarginScanShare.lua). Prices are only kept for a house that was recognised: by its listings, or a full
-- scan by its prices, so the goblins' prices never pass for your own house's.

local SC = {}
MarginScan = SC
SC.BUDGET = 4          -- milliseconds a frame for the scan's own work: the most while you're clicking (it starts at half)
SC.MOST = 10           -- ... and otherwise, when frames have that much to spare
SC.EVERY = 45          -- seconds between two small updates
SC.CALM = 10           -- ... and this long without a click
SC.KEYS = 80           -- items in one small update
SC.ANSWER = 180        -- seconds to wait for a full scan's listings (they took 53 for 298,737 of them, 12/28/2026)
SC.LIMIT = 900         -- the game answers one full scan in about this long (6 minutes after one it stayed silent, 12/28/2026)
SC.FRESH = 900         -- prices older than this start a scan by themselves when the auction house opens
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
  local map, n = {}, 0
  read[house] = nil   -- (not "none" while it's being read in pieces)
  for id, c in d.p:gmatch("(%d+):(%d+)") do
    map[tonumber(id)] = tonumber(c)
    n = n + 1
    if n % 64 == 0 then MarginUI.breathe() end
  end
  if not read[house] then read[house] = { t = tonumber(d.t), map = map } end   -- (a new scan may have come in meanwhile)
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

function SC.scannedAt(house) local s = house and scanOf(house) return s and s.t or nil end

-- For an item the price file has no usual price of. Not for weapons and armor: their versions ("of the Eagle") share an
-- item id and sell for very different prices.
function SC.only(id, house)
  local p, t = SC.price(id, house)
  if not p then return nil end
  local class = C_Item and C_Item.GetItemInfoInstant and select(6, C_Item.GetItemInfoInstant(id))
  if not class or class == 2 or class == 4 then return nil end
  return p, t
end

function SC.forget(all) read = {} if all then live = {} end end   -- (for tests)

-- A house's last full scan, your own or one from the guild or party: { [item] = copper } and when (nil: none).
function SC.scanned(house)
  local s = house and scanOf(house)
  if s then return s.map, s.t end
end
-- A scan someone passed on. Not all of it came: what did counts, but a missing item doesn't mean none is listed.
function SC.take(house, t, map, whole)
  if whole then
    local s = scanOf(house)
    if s and s.t >= t then return end
    MarginUI.quietly(function()
      local out = {}
      for id, c in pairs(map) do
        out[#out + 1] = id .. ":" .. c
        if #out % 64 == 0 then MarginUI.breathe() end
      end
      local d = MarginScannerDB
      d.scan = type(d.scan) == "table" and d.scan or {}
      if d.scan[house] and (tonumber(d.scan[house].t) or 0) >= t then return end   -- (your own came in meanwhile)
      d.scan[house] = { t = t, n = #out, p = table.concat(out, ",") }
      read[house] = { t = t, map = map }
    end)
  else
    live[house] = live[house] or {}
    for id, c in pairs(map) do
      local l = live[house][id]
      if not l or l[2] < t then live[house][id] = { c, t } end
    end
  end
  if SC.changed then pcall(SC.changed) end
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
local function ms() if SC.clock then return SC.clock() end return debugprofilestop and debugprofilestop() or GetTime() * 1000 end   -- (SC.clock: for tests)
local usual = 1 / 60   -- seconds a frame takes without the scan (see pace)

local function log(j, how)
  local d = MarginScannerDB
  if type(d) ~= "table" then return end
  d.scanLog = type(d.scanLog) == "table" and d.scanLog or {}
  table.insert(d.scanLog, date("%m/%d %H:%M:%S ") .. how .. string.format(": %d of %d listings, %d items, answered %.1fs, done %.1fs, slowest frame %.0f ms, Margin's own at most %.1f ms, %d frames of %.0f ms before, %.1fs of work%s%s",
    j.i or 0, j.n or 0, j.count or 0, j.answered or 0, GetTime() - j.at, (j.worst or 0) * 1000, j.own or 0, j.frames or 0, usual * 1000, (j.work or 0) / 1000, j.other and ", another addon's scan" or j.auto and ", by itself" or "", j.scores and (" [" .. j.scores .. "]") or ""))
  while #d.scanLog > 10 do table.remove(d.scanLog, 1) end
end

local function stop(how, text)
  local j = job
  job = nil
  worker:Hide()
  if not j then return end
  log(j, how)
  if text and not (j.other or j.auto) then say(text) end
  if j.auto and how ~= "done" then SC.quit = true end   -- not tried again until the house is opened again
  if how == "done" and MarginScanShare then pcall(MarginScanShare.share, j.house) end
  if SC.changed then pcall(SC.changed) end
end

-- Whether a scan is running, and how far along it is: "asking", or "reading" with 0 to 1.
function SC.state()
  if not job then return nil end
  return job.stage == "asking" and "asking" or "reading", job.n and job.n > 0 and job.i / job.n or 0
end

local function begin(other)
  job = { at = GetTime(), asked = clock(), stage = "asking", i = 0, items = {}, worst = 0, other = other }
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
  if SC.again() > 0 then say("the game allows a full scan about every 15 minutes. The next one is in " .. math.ceil(SC.again() / 60) .. " min.") return false end
  begin()
  local ok, err = pcall(A.ReplicateItems)
  if not ok then stop("refused (" .. tostring(err) .. ")", "the game wouldn't start a scan.") return false end
  if SC.changed then pcall(SC.changed) end
  return true
end

-- By itself, when the house has been open a moment, the prices are old and you aren't in the middle of something.
function SC.auto()
  local A, MH, d = AH(), MarginHouse, MarginGold and MarginGold.db and MarginGold.db()
  if not (d and d.autoScan ~= false and featureOn() and open() and A and A.ReplicateItems and A.GetNumReplicateItems and MH) then return false end
  if job or SC.quit or SC.again() > 0 then return false end
  local house = MH.confirmed or d.house or MH.detected
  local at = house and MarginAuction.seenAt(house)
  if at and clock() - at < SC.FRESH then return false end
  if GetTime() - (MH.clicked or -1e9) < 3 or MarginShop and (MarginShop.pending or MarginShop.queued) then return false end
  if A.IsThrottledMessageSystemReady and A.IsThrottledMessageSystemReady() == false then return false end
  begin()
  job.auto = true
  local ok, err = pcall(A.ReplicateItems)
  if not ok then stop("refused (" .. tostring(err) .. ")") return false end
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

-- Seconds until another full scan is worth asking for: a minute after any (its list is still coming in), and a quarter of an
-- hour after the last one the game answered, a /reload or another addon's scan included.
function SC.again()
  local d = type(MarginScannerDB) == "table" and tonumber(MarginScannerDB.scanAsked)
  local left = math.max(60 - (GetTime() - (SC.heardAt or -1e9)), d and math.min(SC.LIMIT, SC.LIMIT - (clock() - d)) or 0)
  return left > 0 and left or 0
end

-- How long to work this frame. The scan takes only what frames have to spare: a little more each frame while the game keeps
-- its usual pace (or 60 frames a second, if it runs faster than that), and less as soon as it doesn't.
local function pace(dt)   -- a frame without the scan in it
  usual = usual + (math.min(dt, 0.1) - usual) * 0.05
end
local function budget(j, dt)
  if SC.BUDGET < 0 then return SC.BUDGET end
  local ms = j.ms or SC.BUDGET / 2
  -- the usual pace changes too (you tabbed out, walked off): quicker frames are always the game's own doing, slower ones
  -- are when the scan is hardly in them
  if dt < usual or ms <= 1.5 then pace(dt) end
  if dt > math.max(usual * 1.2, 1 / 60 + 0.001) then
    j.cap = ms * 0.85   -- too much: from here on it only feels its way up, so it doesn't happen again a moment later
    ms = math.max(1, ms * 0.7)
  else
    ms = math.min(SC.MOST, ms + ((j.cap and ms >= j.cap) and 0.004 or 0.2))
  end
  if GetTime() - (MarginHouse and MarginHouse.clicked or -1e9) < 5 then ms = math.min(ms, SC.BUDGET) end
  j.ms = ms
  return ms
end
local STAGES = {}
function STAGES.asking(j)
  local n = AH().GetNumReplicateItems() or 0
  if j.heard and n > 0 then j.n, j.stage, j.answered = n, "reading", GetTime() - j.at return end
  if GetTime() - j.at > SC.ANSWER then
    stop("no answer", j.closed and "the listings didn't come in. Leave the auction house open until the scan is done, about a minute and a half."
      or "the auction house didn't answer. It may only allow a full scan every 15 minutes or so: try again a bit later.")
  end
end
function STAGES.reading(j, left)
  local A, items = AH(), j.items
  local stopAt = ms() + left
  repeat
    for _ = 1, 10 do   -- (about a quarter of a millisecond)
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
function STAGES.pricing(j, left)
  local stopAt = ms() + left
  repeat
    local id, it = next(j.items)
    if not id then j.items, j.stage = nil, "finishing" return end
    j.items[id] = nil
    local each = SC.market(it.units)
    if each then j.made[id] = { math.max(1, math.floor(each + 0.5)), it.n } j.count = j.count + 1 end
  until ms() >= stopAt
end
-- Which house it is, and saving it. In pieces: it goes through every house's prices (12/28/2026, one house a frame hitched).
-- Returns how it went and what to say.
local function finish(j)
  -- a list that broke off, or one with nothing readable in it, isn't the house's prices
  if (j.good or 0) < j.n * 0.5 then return "cut short", "the scan broke off, so the prices stay as they were. Leave the auction house open until it's done." end
  local points, bits = {}, {}
  for _, h in ipairs((MarginPrices and MarginPrices.houses) or {}) do points[#points + 1] = { h.key, score(h.key, j.made) } end
  table.sort(points, function(a, b) return a[2] > b[2] end)
  for i = 1, math.min(3, #points) do bits[i] = string.format("%s %.0f%%", points[i][1], points[i][2] * 100) end
  j.scores = table.concat(bits, ", ")
  local house = whichHouse(points)
  if not house then return "house not recognised", "Margin couldn't tell which auction house this is, so the prices stay as they were." end
  local out, map = {}, {}
  for id, m in pairs(j.made) do
    local usually, sure = MarginAuction.normal(id, house)
    -- one to three listings at 8 times the usual price or more: someone moving gold, not a price (as the price file does it)
    if not (usually and sure ~= "rough" and m[2] <= 3 and m[1] >= usually * 8) then
      out[#out + 1], map[id] = id .. ":" .. m[1], m[1]
      if #out % 64 == 0 then MarginUI.breathe() end
    end
  end
  local d, t = MarginScannerDB, clock()
  d.scan = type(d.scan) == "table" and d.scan or {}
  d.scan[house] = { t = t, n = j.n, p = table.concat(out, ",") }
  read[house] = { t = t, map = map }
  if MarginHouse then MarginHouse.confirmed = house end
  SC.last, j.house = { house = house, n = j.n, at = GetTime() }, house
  local name = MarginAuction.houseName and MarginGold.houseShort(MarginAuction.houseName(house)) or house
  return "done", string.format("scanned %s listings in %.0f seconds. Prices for %s items at %s are live.", commas(j.n), GetTime() - j.at, commas(#out), name)
end
function STAGES.finishing(j, left)
  j.co = j.co or coroutine.create(function() j.how, j.text = finish(j) end)
  local more, err = MarginUI.piece(j.co, left)
  if err then error(err, 0) end
  if not more then stop(j.how, j.text) end
end
worker:SetScript("OnUpdate", function(_, dt)
  local j = job
  if not j then worker:Hide() return end
  if GetTime() > j.at and (dt or 0) > j.worst then j.worst = dt end
  if j.stage == "asking" then pace(dt or 0) end
  local left, from, stage = j.stage ~= "asking" and budget(j, dt or 0) or 0, ms(), j.stage
  local ok, err = pcall(STAGES[stage], j, left)
  local took = ms() - from
  if stage ~= "asking" then j.frames, j.work = (j.frames or 0) + 1, (j.work or 0) + took end
  if took > (j.own or 0) then j.own = took end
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
  if not job then pace(dt or 0) end
  micro.wait = (micro.wait or 0) + (dt or 0)
  if micro.wait < 2 then return end
  micro.wait = 0
  if not open() then ticker:Hide() return end
  if not SC.auto() then pcall(SC.update) end
end)

-- ---------------------------------------------------------------- the slim bar
-- Under the auction house window, the same on Sell, Buy and Auctions (Zach, 12/28/2026, "1 Slim bar" of two): how old the
-- prices are, and Scan. One a window, hung off it, so it comes and goes with its tab.
local GREY, WHITE = MarginUI.S.grey, "|cffffffff"
local function fileDay()   -- a price file that only says its date
  local y, m, d = tostring(MarginPrices and MarginPrices.date or ""):match("^(%d+)-(%d+)-(%d+)")
  return y and ("from " .. m .. "/" .. d .. "/" .. y) or "of today"
end
local function barText()
  local MA, MH = MarginAuction, MarginHouse
  local how, part = SC.state()
  if how == "asking" and not job.other then return "Waiting for the listings " .. WHITE .. math.floor(GetTime() - job.at) .. "s|r", 0 end
  if how and not job.other then return "Scanning " .. WHITE .. math.floor(part * 100) .. "%|r", part end
  local d = MarginGold and MarginGold.db and MarginGold.db()
  local mine = d and d.house or MH and MH.detected
  local house = MH and MH.confirmed or mine
  if not house then return "Pick your auction house to see its prices", nil end
  local name = house == mine and "Prices" or MarginGold.houseShort(MA.houseName(house))
  local at = MA.seenAt(house)
  local text = name .. " " .. WHITE .. (MA.ago(at) or fileDay()) .. "|r"
  local l = SC.last
  if l and l.house == house and GetTime() - l.at < 60 then text = text .. " \194\183 " .. commas(l.n) .. " listings"
  elseif SC.again() > 60 then text = text .. " \194\183 next scan in " .. math.ceil(SC.again() / 60) .. " min" end
  return text, nil
end
SC.barText = barText

local function drawBar(bar)
  local text, part = barText()
  MarginUI.setText(bar.text, text)
  local idle = part == nil and SC.again() <= 0
  if bar.idle ~= idle then
    bar.idle = idle
    bar.go:SetAlpha(idle and 1 or 0.45)
  end
  local w = part and math.floor(part * ((bar:GetWidth() or 0) - 8)) or 0
  if bar.fillW ~= w then
    bar.fillW = w
    bar.fill:SetShown(w > 0)
    if w > 0 then bar.fill:SetWidth(w) end
  end
  -- under Buy's own bar (Paste a list) while that one shows
  local over = bar.over and bar.over() or bar.host
  if bar.under ~= over then
    bar.under = over
    bar:ClearAllPoints()
    bar:SetPoint("TOPLEFT", over, "BOTTOMLEFT", 0, -4)
    bar:SetPoint("TOPRIGHT", over, "BOTTOMRIGHT", 0, -4)
  end
end
local bars = {}
SC.bars = bars
function SC.bar(host, over)
  if not (host and MarginAuction and MarginAuction.goldButton) then return nil end
  local bar = CreateFrame("Frame", nil, host, BackdropTemplateMixin and "BackdropTemplate" or nil)
  bar.host, bar.over, bar.idle, bar.fillW, bar.under = host, over or false, false, 0, false
  bar:SetHeight(30)
  bar:EnableMouse(true)
  if bar.SetBackdrop then
    bar:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
    bar:SetBackdropColor(MarginUI.rgb("navy", 1))
    bar:SetBackdropBorderColor(MarginUI.rgb("line", 1))
  end
  if MarginUI.round then MarginUI.round(bar, 6) end
  bar.go = MarginAuction.goldButton(bar, "Scan", function() SC.start() end)
  bar.go:SetPoint("RIGHT", -8, 0)
  bar.text = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  local font, _, flags = bar.text:GetFont()
  if font then bar.text:SetFont(font, 10, flags) end
  bar.text:SetPoint("LEFT", 8, 0)
  bar.text:SetPoint("RIGHT", bar.go, "LEFT", -6, 0)
  bar.text:SetJustifyH("LEFT")
  bar.text:SetWordWrap(false)
  bar.text:SetTextColor(MarginUI.rgb("grey"))
  bar.fill = bar:CreateTexture(nil, "OVERLAY")
  bar.fill:SetPoint("BOTTOMLEFT", 4, 1)
  bar.fill:SetHeight(2)
  bar.fill:SetColorTexture(MarginUI.rgb("goldFill", 1))
  bar.fill:Hide()
  local wait = 0
  bar:SetScript("OnUpdate", function(_, dt)
    wait = wait + (dt or 0)
    if wait < 0.2 then return end
    wait = 0
    drawBar(bar)
  end)
  bar:SetScript("OnShow", function() drawBar(bar) end)
  bars[#bars + 1] = bar
  drawBar(bar)
  return bar
end
function SC.changed() for _, b in ipairs(bars) do if b:IsVisible() then drawBar(b) end end end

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
    micro.yours, micro.asked, micro.opened, micro.at, SC.quit = nil, nil, GetTime(), GetTime(), nil
    ticker:Show()
  elseif event == "AUCTION_HOUSE_CLOSED" then
    ticker:Hide()
    if job then job.closed = true end   -- (the listings can still come in)
  elseif event == "REPLICATE_ITEM_LIST_UPDATE" then
    if not featureOn() then return end
    -- the game says this again and again while it loads item names: one reading each list is enough
    local quiet = GetTime() - (SC.heardAt or -1e9)
    SC.heardAt = GetTime()
    if job and not job.heard and type(MarginScannerDB) == "table" then MarginScannerDB.scanAsked = job.asked end
    if job then job.heard = true
    elseif open() and quiet > 300 then begin(true) job.heard, MarginScannerDB.scanAsked = true, clock() end   -- another addon scanned: the same list, for free
  else answered() end
end)
