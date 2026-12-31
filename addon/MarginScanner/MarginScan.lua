-- Margin Tools: prices straight from the auction house you're standing at (12/28/2026, Zach: "I think we should have the
-- ability to scan, and then yes, live scan and maybe micro updates").
--   1. A scan: the game's own browse search, one category after another (trade goods first), a page at a time. It says
--      how many of an item are for sale and what the cheapest costs; the market price is worked out from that and the
--      price file (SC.guess). It starts by itself when the house opens (Zach: "Have the addon do it every single time the
--      AH is opened?"), waits while you click, and goes out to guild and party when it's done (MarginScanShare.lua).
--      The game's "every listing" list was tried first: 300,000 of them made the game itself stutter for four minutes
--      (Zach: "There was a LOT of stuttering"), and it's only allowed every 15 minutes.
--   2. What you look at: an item's own search gives its exact price at once.
--   3. Small updates: while the house is open and you aren't clicking, your own items (bags, shopping list, auctions) are
--      asked about again, all in one search. Never while you're about to buy, post or cancel.
-- Whichever is newest wins, the hourly price file included (MarginAuction.now). Kept per auction house in
-- MarginScannerDB.scan, never uploaded (guild and party get it). Prices are only kept for a house that was recognised, by
-- its listings or by a scan's prices, so the goblins' prices never pass for your own house's.

local ns = select(2, ...)   -- Margin Tools' own table: what the files share, so none of it is global
local SC = {}
ns.MarginScan = SC
SC.EVERY = 45          -- seconds between two small updates
SC.CALM = 10           -- ... and this long without a click
SC.KEYS = 80           -- items in one small update
SC.BUDGET = 2          -- milliseconds a frame for the scan's own work
SC.HOLD = 3            -- seconds without a click before a scan asks for its next page
SC.ANSWER = 8          -- seconds to wait for a page before asking for that category again
SC.TRIES = 3           -- ... this many times in all
SC.LOST = 6            -- a scan gives up after this many of its searches were cut off by others
SC.FRESH = 120         -- prices older than this start a scan when the auction house opens
SC.AGAIN = 600         -- ... and older than this while it stays open
SC.KEEP = 24 * 3600    -- an older scan is thrown away
SC.ENOUGH = 200        -- items to compare before a house is recognised by its prices

local function AH() return C_AuctionHouse end
local function clock() return GetServerTime and GetServerTime() or time() end
local function say(t) DEFAULT_CHAT_FRAME:AddMessage(ns.MarginUI.S.gold .. "Margin Tools|r: " .. t) end
local function commas(n)
  local s, k = tostring(math.floor(n + 0.5)), 1
  while k > 0 do s, k = s:gsub("^(%d+)(%d%d%d)", "%1,%2") end
  return s
end
local function open() return AuctionHouseFrame ~= nil and AuctionHouseFrame:IsShown() == true end
local function featureOn() return not (ns.MarginUI and ns.MarginUI.on) or ns.MarginUI.on("ah") end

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
    if n % 64 == 0 then ns.MarginUI.breathe() end
  end
  if not read[house] then read[house] = { t = tonumber(d.t), map = map } end   -- (a new scan may have come in meanwhile)
  return read[house]
end

-- The newest price of an item seen at a house (nil: none listed then) and when that was (nil: never looked).
function SC.price(id, house)
  local s = scanOf(house)
  local p, t = s and s.map[id], s and s.t
  if s and not p and SC.gear(id) then t = nil end   -- (a scan leaves most weapons and armor out: not the same as none listed)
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

function SC.forget(all) read = {} if all then live = {} if SC.forgetOrder then SC.forgetOrder() end end end   -- (for tests)

-- A house's last full scan, your own or one from the guild or party: { [item] = copper } and when (nil: none).
function SC.scanned(house)
  local s = house and scanOf(house)
  if s then return s.map, s.t end
end
-- A scan someone passed on. Not all of it came: what did counts, but a missing item doesn't mean none is listed.
-- here: this PC's own scan, already working in pieces.
function SC.take(house, t, map, whole, here)
  if whole then
    local s = scanOf(house)
    if s and s.t >= t then return end
    local function keep()
      local out = {}
      for id, c in pairs(map) do
        out[#out + 1] = id .. ":" .. c
        if #out % 64 == 0 then ns.MarginUI.breathe() end
      end
      local d = MarginScannerDB
      d.scan = type(d.scan) == "table" and d.scan or {}
      if d.scan[house] and (tonumber(d.scan[house].t) or 0) >= t then return end   -- (your own came in meanwhile)
      d.scan[house] = { t = t, n = #out, p = table.concat(out, ",") }
      read[house] = { t = t, map = map }
    end
    if here then keep() else ns.MarginUI.quietly(keep) end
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
  local A, MH = AH(), ns.MarginHouse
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

-- What an item goes for (what the cheapest 20% cost, as the price file has it), from its cheapest listing now: `low`,
-- and what the price file had for both, `was` and `wasLow` (nil: not known).
function SC.guess(low, was, wasLow)
  if not was then return low end
  if low >= was then return low end                        -- the cheaper ones are gone
  wasLow = math.min(wasLow or was / 1.25, was)
  if low >= wasLow then return was end                     -- nobody went lower than it was
  return math.max(low, was * (low / wasLow) ^ SC.PULL)     -- somebody did: part of the way down with them
end
SC.PULL = 0.5

-- ---------------------------------------------------------------- the scan
local job          -- the scan under way
local worker = CreateFrame("Frame")
worker:Hide()
SC.worker = worker   -- (for tests)
local function ms() if SC.clock then return SC.clock() end return debugprofilestop and debugprofilestop() or GetTime() * 1000 end   -- (SC.clock: for tests)
local usual = 1 / 60   -- seconds a frame takes without a scan, for the log
local after            -- the ten seconds after a scan, to compare it with: { line, frames, time, worst, slow }
local SLOW = 0.05      -- a frame you feel
local function pace(dt)
  usual = usual + (math.min(dt, 0.1) - usual) * 0.05
  local a = after
  if not a then return end
  a.frames, a.time, a.worst, a.slow = a.frames + 1, a.time + dt, math.max(a.worst, dt), a.slow + (dt > SLOW and 1 or 0)
  if a.time < 10 then return end
  after = nil
  local l = type(MarginScannerDB) == "table" and MarginScannerDB.scanLog
  for i, s in ipairs(type(l) == "table" and l or {}) do
    if s == a.line then l[i] = s .. string.format(" | 10s after it: %.0f ms, slowest %.0f ms, %d over 50", a.time / a.frames * 1000, a.worst * 1000, a.slow) end
  end
end

-- The game's item classes, a few to a search. The last one is small on purpose: every single item you look at makes the
-- game go through the whole list of the last search again.
-- Weapons and armor only from rare up: the green and white ones were most of the pages (12/28/2026: 50 pages, 41 seconds,
-- and still not through armor), and their price is the hourly file's. Yours are looked up on their own when you sell them.
local CLASSES = { { 7, 5 }, { 0, 8, 3 }, { 9 }, { 2, 4, rare = true }, { 1, 6, 11, 12, 13, 15 } }
SC.CLASSES = CLASSES
local PAGES = { 9, 8, 14, 6, 3 }   -- pages each took, about; what the last scan found from then on (MarginScannerDB.scanPages)
local function gear(id)
  local class = C_Item and C_Item.GetItemInfoInstant and select(6, C_Item.GetItemInfoInstant(id))
  return class == 2 or class == 4
end

-- ---------------------------------------------------------------- deals
-- What a scan found listed well under its usual price, for the Flips page (Zach, 12/29/2026: from your own scan, not the
-- price file). The site's rules (market_flips in update_data.py): a flip is cheap by itself, so not when the whole market
-- came down to that price, and not when it's so cheap that it's bait. Kept by category, each as soon as it's in:
-- MarginScannerDB.deals[house][category] = { t = when, p = "item:cheapest,..." }.
SC.DEAL, SC.BAIT, SC.FELL, SC.LEAST = 0.75, 0.25, 0.7, 5000   -- (LEAST: 50 silver on one, after the cut)
local function cheap(low, usual, now)
  return low <= math.min(usual, now or usual) * SC.DEAL and low >= usual * SC.BAIT and (now or usual) >= usual * SC.FELL
end
local found, foundSig = nil, nil
-- { { id, low, usual, gain }, ... }, the most profit on one first, and when it was scanned. nil: no scan newer than the
-- price file (which has read the whole house itself, and knows how many are that cheap).
function SC.deals(house)
  local all = type(MarginScannerDB) == "table" and type(MarginScannerDB.deals) == "table" and MarginScannerDB.deals[house or ""]
  if type(all) ~= "table" then return nil end
  local MH, made, at, sig = ns.MarginHouse, tonumber(ns.MarginPrices and ns.MarginPrices.time) or 0, nil, { house, ns.MarginHouse.rev }
  for i = 1, #CLASSES do
    local c = all[i]
    local t = type(c) == "table" and type(c.p) == "string" and tonumber(c.t) or nil
    if t and t >= made then at = math.min(at or t, t) sig[#sig + 1] = i .. "@" .. t end
  end
  if not at then return nil end
  sig = table.concat(sig, " ")
  if sig == foundSig then return found, at end
  local list, cut, off = {}, 1 - (ns.MarginGold.cutFor and ns.MarginGold.cutFor(house) or 0.05), time() - clock()   -- (off: this PC's clock)
  for i = 1, #CLASSES do
    local c = all[i]
    if sig:find(" " .. i .. "@", 1, true) then
      for id, low in c.p:gmatch("(%d+):(%d+)") do
        id, low = tonumber(id), tonumber(low)
        -- you've looked at it since: bought up, or not that cheap any more
        if low == 0 then low = nil   -- (several versions of it: the scan can't say which)
        elseif MH.sawIn(id, house) and MH.seenAt[id] - off >= c.t then low = MH.lowest[id] end
        local usual, sure = ns.MarginAuction.normal(id, house)
        local gain = low and usual and math.floor(usual * cut) - low or 0
        if gain >= SC.LEAST and sure == "solid" and cheap(low, usual) then list[#list + 1] = { id = id, low = low, usual = usual, gain = gain } end
      end
    end
  end
  table.sort(list, function(a, b) if a.gain ~= b.gain then return a.gain > b.gain end return a.id < b.id end)
  found, foundSig = list, sig
  return list, at
end

-- Is one of the price file's own flips still there? id, its quality and what each cost then. "yes": a scan since saw it at
-- that price, "no": it's gone, nil: no scan since has looked (most green gear is left out of a scan).
function SC.still(id, q, each, house)
  local all = type(MarginScannerDB) == "table" and type(MarginScannerDB.deals) == "table" and MarginScannerDB.deals[house or ""]
  if type(all) ~= "table" then return nil end
  if gear(id) and ns.MarginVersions.has(id, house) then return nil end   -- (a scan sees the gloves, not which version)
  local MH, made, whole = ns.MarginHouse, tonumber(ns.MarginPrices and ns.MarginPrices.time) or 0, true
  for i = 1, #CLASSES do
    local c = all[i]
    if type(c) == "table" and type(c.p) == "string" and (tonumber(c.t) or 0) >= made then
      local low = tonumber(("," .. c.p .. ","):match("," .. id .. ":(%d+),"))
      if low then
        if low == 0 then return nil end
        if MH.sawIn(id, house) and MH.seenAt[id] - (time() - clock()) >= c.t then low = MH.lowest[id] end   -- (looked at since)
        return low and low <= each * 1.001 and "yes" or "no"
      end
    else whole = false end
  end
  if gear(id) and (q or 0) < 3 then return nil end
  return whole and "no" or nil
end

local function log(j, how)
  local d = MarginScannerDB
  if type(d) ~= "table" then return end
  d.scanLog = type(d.scanLog) == "table" and d.scanLog or {}
  local line = date("%m/%d %H:%M:%S ") .. how .. string.format(": %d items in %d pages, %d asked again, done %.1fs (%.1fs of it waiting for you), %d frames of %.0f ms (%.0f before), slowest %.0f ms, %d over 50, Margin's own at most %.1f ms, %.1f as a page comes in%s [%s]",
    j.count, j.pages, j.again, GetTime() - j.at, j.held, j.frames, j.frames > 0 and j.time / j.frames * 1000 or 0, j.usual * 1000, j.worst * 1000, j.slow, j.own, j.inPage, j.auto and ", by itself" or "", j.scores or "")
  table.insert(d.scanLog, line)
  after = { line = line, frames = 0, time = 0, worst = 0, slow = 0 }
  while #d.scanLog > 10 do table.remove(d.scanLog, 1) end
end

local function stop(how, text)
  local j = job
  job = nil
  worker:Hide()
  if not j then return end
  log(j, how)
  if text and not j.auto then say(text) end
  if how ~= "done" and j.auto then SC.quit = true end   -- not tried again until the house is opened again
  if how == "done" and ns.MarginScanShare then pcall(ns.MarginScanShare.share, j.house) end
  if SC.changed then pcall(SC.changed) end
end

SC.gear = gear
-- How far a scan is, 0 to 1 (nil: none is running). Never backwards.
function SC.state()
  if not job then return nil end
  local had = type(MarginScannerDB) == "table" and type(MarginScannerDB.scanPages) == "table" and MarginScannerDB.scanPages or PAGES
  local sofar, all = 0, 0
  for i, c in ipairs(job.order) do
    local most = tonumber(had[c]) or PAGES[c]
    if i < job.class then most = job.took[c] or most sofar = sofar + most
    elseif i == job.class then most = math.max(most, job.page + 1) sofar = sofar + job.page end
    all = all + most
  end
  job.far = math.max(job.far, math.min(0.99, sofar / math.max(1, all)))
  return job.far
end
-- A scan's page is on its way: not the answer Sell waits for.
function SC.reading() return job ~= nil and job.sent ~= nil end

-- What was read longest ago goes first, so short visits (buying and selling, and off again) add up to the whole house
-- instead of reading the same first pages every time.
local lastRead = {}   -- house -> { [category] = when }, this session
local function order()
  local MH, d, list = ns.MarginHouse, ns.MarginGold and ns.MarginGold.db and ns.MarginGold.db(), {}
  local at = lastRead[MH.confirmed or d and d.house or MH.detected or ""] or {}
  for i = 1, #CLASSES do list[i] = i end
  table.sort(list, function(a, b)
    local x, y = at[a] or 0, at[b] or 0
    if x ~= y then return x < y end
    return a < b
  end)
  return list
end
function SC.forgetOrder() lastRead = {} end   -- (for tests)
local function begin(auto)
  job = { at = GetTime(), auto = auto, class = 1, page = 0, pages = 0, again = 0, tries = 0, held = 0, count = 0, frames = 0, time = 0, worst = 0, slow = 0, own = 0, inPage = 0,
    usual = usual, low = {}, made = {}, rows = {}, took = {}, far = 0, order = order() }
  worker:Show()
  if SC.changed then pcall(SC.changed) end
end
-- Mid-purchase: one that hangs (a price asked for and never confirmed) only counts for ten seconds.
local function buying()
  local p = ns.MarginShop and ns.MarginShop.pending
  return p and GetTime() - (p.askedAt or p.buyAt or p.at or 0) < 10 or ns.MarginShop ~= nil and ns.MarginShop.queued ~= nil
end
local function can() local A = AH() return A and A.SendBrowseQuery and A.GetBrowseResults and A.HasFullBrowseResults and ns.MarginHouse end

function SC.start()
  if not can() then say("this version of the game can't scan the auction house.") return false end
  if not featureOn() then say("Auction house is off in Settings > Features.") return false end
  if not open() then say("open the auction house first, then scan.") return false end
  if job then job.auto = nil return false end   -- (already on it: say so when it's done)
  SC.micro.yours = nil   -- (you searched yourself before, but now you want this)
  begin()
  return true
end

-- By itself, when the prices are old and the game's own search list isn't in use.
function SC.auto()
  local MH, d = ns.MarginHouse, ns.MarginGold and ns.MarginGold.db and ns.MarginGold.db()
  if job or SC.quit or not (d and d.autoScan ~= false and featureOn() and open() and can()) or SC.inUse() then return false end
  local house = MH.confirmed or d.house or MH.detected
  local at = house and ns.MarginAuction.seenAt(house)
  local old = SC.visited and SC.AGAIN or SC.FRESH
  SC.visited = true
  if at and clock() - at < old then return false end
  begin(true)
  return true
end

-- Which house is this? Its prices say: for every house in the price file, how many items' cheapest one costs about the
-- same (15%) here.
local function score(house, low)
  local same, all = 0, 0
  ns.MarginAuction.eachFile(house, function(id, copper, was)
    local m = low[id]
    if m and m[2] >= 5 then
      all = all + 1
      if math.abs(m[1] / (was or copper) - 1) <= 0.15 then same = same + 1 end
    end
  end)
  return all >= SC.ENOUGH and same / all or 0
end
local function whichHouse(j)
  local MH, d = ns.MarginHouse, ns.MarginGold and ns.MarginGold.db and ns.MarginGold.db()
  if MH.confirmed then return MH.confirmed end   -- told by its listings this visit
  local mine = d and d.house or MH.detected
  local points, bits, known = {}, {}, (ns.MarginPrices and ns.MarginPrices.houses) or {}
  if mine then points[1] = { mine, score(mine, j.low) } end
  if not (points[1] and points[1][2] >= 0.6) then   -- not clearly your own: look at all of them
    for _, h in ipairs(known) do if h.key ~= mine then points[#points + 1] = { h.key, score(h.key, j.low) } end end
  end
  table.sort(points, function(a, b) return a[2] > b[2] end)
  for i = 1, math.min(3, #points) do bits[i] = string.format("%s %.0f%%", points[i][1], points[i][2] * 100) end
  j.scores = table.concat(bits, ", ")
  local best, second = points[1], points[2]
  if best and best[2] >= 0.2 and (best[1] == mine or best[2] >= 1.25 * (second and second[2] or 0)) then
    MH.confirmed = best[1]
    return best[1]
  end
end

-- A category is in: its prices count at once. In pieces, a few milliseconds a frame.
local function settle(j)
  local MH, now = ns.MarginHouse, time()
  local low, n = {}, 0
  for _, r in ipairs(j.rows) do
    local id, each = r.itemKey and r.itemKey.itemID, r.minPrice
    if id and each and each > 0 then
      local m = low[id]
      if not m then low[id] = { each, r.totalQuantity or 1, r.containsOwnerItem }
      else
        m[2], m[4] = m[2] + (r.totalQuantity or 1), true
        if each < m[1] then m[1], m[3] = each, r.containsOwnerItem end
      end
      low[id][5] = j.order[j.class]
    end
    n = n + 1
    if n % 32 == 0 then ns.MarginUI.breathe() end
  end
  j.rows, n = {}, 0
  for id, m in pairs(low) do
    j.low[id] = m
    MH.total[id] = { m[2], now }
    -- (yours may be the cheapest: that item's own search tells. And gear that comes in several versions has no one lowest
    -- price: the one Sell looked up stays, or it would change under your mouse)
    if not m[3] and not (m[4] and gear(id)) then MH.setLow(id, m[1], true) end
    n = n + 1
    if n % 32 == 0 then ns.MarginUI.breathe() end
  end
  MH.rev = MH.rev + 1
  j.count = j.count + n
  j.house = j.house or whichHouse(j)
  if not j.house then return end
  -- what each goes for, from the price file's own order; all the categories so far when the house was only told now
  local todo, map, deals = j.told and low or j.low, {}, {}
  for i = j.told and j.class or 1, j.class do deals[j.order[i]] = {} end
  local best = ns.MarginPrices and type(ns.MarginPrices.best) == "table" and ns.MarginPrices.best[j.house]
  local flips = {}   -- the price file's own: what each costs now is kept either way, to tell whether it's still there
  for _, f in ipairs(type(best) == "table" and type(best.flips) == "table" and best.flips or {}) do flips[f[5] or 0] = true end
  j.told = true
  local was = ns.MarginAuction.fileOf(j.house)
  n = 0
  for id, m in pairs(todo) do
    local w = was[id]
    local usually, sure = ns.MarginAuction.normal(id, j.house)
    -- one to three for sale, at 8 times the usual price or more: someone moving gold, not a price (as the price file does it)
    if not (usually and sure ~= "rough" and m[2] <= 3 and m[1] >= usually * 8) then
      local each = math.max(1, math.floor(SC.guess(m[1], w and w[1], w and w[2]) + 0.5))
      map[id], j.made[id] = each, each
    end
    -- (yours may be the cheapest; and a kind of gear in several versions has no one usual price)
    if not m[3] and not (m[4] and gear(id)) and deals[m[5]] and (flips[id] or sure == "solid" and cheap(m[1], usually, w and w[1])) then
      table.insert(deals[m[5]], id .. ":" .. math.floor(m[1]))
    elseif m[4] and flips[id] and gear(id) and deals[m[5]] then table.insert(deals[m[5]], id .. ":0")   -- (0: there, no telling which version)
    end
    n = n + 1
    if n % 32 == 0 then ns.MarginUI.breathe() end
  end
  local d = MarginScannerDB
  d.deals = type(d.deals) == "table" and d.deals or {}
  d.deals[j.house] = type(d.deals[j.house]) == "table" and d.deals[j.house] or {}
  for c, l in pairs(deals) do d.deals[j.house][c] = { t = clock(), p = table.concat(l, ",") } end
  SC.take(j.house, clock(), map, false)
  lastRead[j.house] = lastRead[j.house] or {}
  lastRead[j.house][j.order[j.class]] = clock()
end
local function finish(j)
  if not j.house then return "house not recognised", "Margin couldn't tell which auction house this is, so the prices stay as they were." end
  local house, t = j.house, clock()
  SC.take(house, t, j.made, true, true)
  SC.last = { house = house, n = j.count, at = GetTime() }
  MarginScannerDB.scanPages = j.took
  local name = ns.MarginAuction.houseName and ns.MarginGold.houseShort(ns.MarginAuction.houseName(house)) or house
  return "done", string.format("prices for %s items at %s are live (%.0f seconds).", commas(j.count), name, GetTime() - j.at)
end

-- You're about to buy, post or cancel (or just did): the auction house takes one thing at a time, and it's yours. The
-- mouse moving over one of the three windows counts (and two seconds after), or resting on its button for up to ten seconds.
local mx, my, moved = nil, nil, -1e9
local function watchMouse()
  local x, y
  if GetCursorPosition then x, y = GetCursorPosition() end
  if x ~= mx or y ~= my then
    if mx then moved = GetTime() end
    mx, my = x, y
  end
end
local function yours()
  if GetTime() - (ns.MarginHouse.clicked or -1e9) < SC.HOLD then return true end
  if buying() then return true end
  for _, q in ipairs({ ns.MarginSellQueue, ns.MarginBuyQueue, ns.MarginUndercut }) do
    local w = q and q.window and q.window()
    local ago = GetTime() - moved
    if w and ago < 10 and w:IsShown() then
      local b = rawget(w, "button")
      if ago < 2 and w:IsMouseOver() == true or b and b:IsMouseOver() == true then return true end
    end
  end
  if ns.MarginSellQueue and ns.MarginSellQueue.browsing and ns.MarginSellQueue.browsing() then return true end   -- (its own search is out)
  return SC.inUse()
end
-- The game's Buy tab shows whatever the last search found, and it's the tab the auction house opens on. A scan's searches
-- stay out of it: it keeps the list it has until another search goes out.
local hushed
local function hush(on)
  local f = AuctionHouseFrame and rawget(AuctionHouseFrame, "BrowseResultsFrame")
  if type(f) ~= "table" or not f.UnregisterEvent or (hushed or false) == on then return end
  hushed = on
  for _, e in ipairs({ "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED", "AUCTION_HOUSE_BROWSE_RESULTS_ADDED" }) do
    if on then f:UnregisterEvent(e) else f:RegisterEvent(e) end
  end
end
local asking = false
local function ask(j)
  hush(true)
  local A, sort = AH(), Enum and Enum.AuctionHouseSortOrder or {}
  ns.MarginHouse.own, asking = true, true   -- (Margin's search, not yours)
  ns.MarginHouse.quiet()
  local ok, err
  if j.page == 0 then
    local filters = {}
    for i, c in ipairs(CLASSES[j.order[j.class]]) do filters[i] = { classID = c } end
    local quality = {}
    if CLASSES[j.order[j.class]].rare then
      local F = Enum and Enum.AuctionHouseFilter or {}
      quality = { F.RareQuality, F.EpicQuality, F.LegendaryQuality }
    end
    ok, err = pcall(A.SendBrowseQuery, { searchString = "", filters = quality, itemClassFilters = filters,
      sorts = { { sortOrder = sort.Price or 0, reverseSort = false }, { sortOrder = sort.Name or 1, reverseSort = false } } })
  else
    ok, err = pcall(A.RequestMoreBrowseResults)
  end
  ns.MarginHouse.own, asking = nil, false
  if not ok then stop("refused (" .. tostring(err) .. ")", "the game wouldn't start a scan.") return end
  j.sent, j.asked, SC.micro.list = GetTime(), true, true   -- (the game's list is a scan's now)
end
local function restart(j)   -- the category from its first page
  j.page, j.rows, j.sent, j.again, j.tries = 0, {}, nil, j.again + 1, j.tries + 1
  if j.tries >= SC.TRIES then stop("no answer", "the auction house didn't answer. Try again in a moment.") end
end

-- A page came in. `added`: only what's new; without it the game went over its whole list (the first page, or an item you
-- looked at).
local function page(added)
  local j, A = job, AH()
  if not (j and j.sent) then return end
  local all, from = not added, ms()
  added = added or A.GetBrowseResults() or {}
  local full = A.HasFullBrowseResults()
  if #added == 0 and not full or all and j.page > 0 and #added <= #j.rows then return end   -- (nothing new in it)
  -- another search's list? The first row says
  local id = added[1] and added[1].itemKey and added[1].itemKey.itemID
  local class, ours = id and C_Item and C_Item.GetItemInfoInstant and select(6, C_Item.GetItemInfoInstant(id)), false
  for _, c in ipairs(CLASSES[j.order[j.class]]) do if c == class then ours = true end end
  if class and not ours then return end
  if all then j.rows = added else for _, r in ipairs(added) do j.rows[#j.rows + 1] = r end end
  j.page, j.pages, j.sent, j.tries, j.inPage = j.page + 1, j.pages + 1, nil, 0, math.max(j.inPage, ms() - from)
  if full then j.co = coroutine.create(function() settle(j) end) end
end
-- Another search went out: the rest of this category won't come. Asked again, unless another addon keeps at it.
local function lost()
  if not (job and job.asked and not job.co and not job.ending) then return end
  if job.again >= SC.LOST then stop("other searches in the way", "another addon keeps searching the auction house. Try again when it's done.") return end
  job.page, job.rows, job.sent, job.again = 0, {}, nil, job.again + 1
end

local function step(j, dt)
  watchMouse()
  if j.co then
    local more, err = ns.MarginUI.piece(j.co, SC.BUDGET)
    if err then error(err, 0) end
    if more then return end
    j.co = nil
    if j.ending then stop(j.how, j.text) return end
    j.took[j.order[j.class]] = j.page
    j.class, j.page, j.asked = j.class + 1, 0, nil
    if j.class > #CLASSES then
      j.ending = true
      j.co = coroutine.create(function() j.how, j.text = finish(j) end)
    end
    return
  end
  if SC.micro.yours then stop("stopped for your own search", "the scan stopped for your own search. What it had is kept.") return end
  if j.sent then
    if GetTime() - j.sent > SC.ANSWER then restart(j) end
    return
  end
  local A = AH()
  j.waits = yours()
  if j.waits then j.held, j.waited = j.held + dt, (j.waited or 0) + dt return end
  j.waited = 0
  if A.IsThrottledMessageSystemReady and A.IsThrottledMessageSystemReady() == false then j.gap = 0 return end
  -- Sell or Buy still has something without a price: half a second for it to ask first, each time the house is free
  -- (12/29/2026: a scan took every turn, and the end of a shopping list waited 13 seconds for its prices)
  if (j.gap or 0) < 0.5 and (ns.MarginBuyQueue and ns.MarginBuyQueue.needsPrice() or ns.MarginSellQueue and ns.MarginSellQueue.needsPrice()) then
    j.gap = (j.gap or 0) + dt
    return
  end
  j.gap = 0
  ask(j)
end
worker:SetScript("OnUpdate", function(_, dt)
  local j = job
  if not j then worker:Hide() return end
  dt = dt or 0
  if j.frames > 0 or j.asked then j.frames, j.time, j.worst, j.slow = j.frames + 1, j.time + dt, math.max(j.worst, dt), j.slow + (dt > SLOW and 1 or 0) end
  local from = ms()
  local ok, err = pcall(step, j, dt)
  j.own = math.max(j.own, ms() - from)
  if not ok then stop("error (" .. tostring(err) .. ")", "the scan stopped: " .. tostring(err)) end
end)

-- ---------------------------------------------------------------- small updates
local micro = { at = 0 }
SC.micro = micro
-- The game's list is a scan's, up to thousands of items long: not to be gone through again each time it changes.
function SC.scanList() return micro.list == true end
local function mine()
  local keys, seen, MH = {}, {}, ns.MarginHouse
  local function take(list)
    for _, e in ipairs(type(list) == "table" and list or {}) do
      local id = type(e) == "table" and e.id
      -- (gear "of the Bear" is searched by its own version, one at a time: MarginSellQueue)
      if id and not ns.MarginVersions.is(id) and not seen[id] and #keys < SC.KEYS and time() - (MH.seenAt[id] or 0) >= SC.EVERY - 5 then
        seen[id] = true
        keys[#keys + 1] = id
      end
    end
  end
  for _, m in ipairs({ { ns.MarginBuyQueue, "queue" }, { ns.MarginSellQueue, "queue" }, { ns.MarginUndercut, "rows" } }) do
    if m[1] and m[1][m[2]] then
      local ok, list = pcall(m[1][m[2]])
      if ok then take(list) end
    end
  end
  return keys, seen
end
local function overButton()
  for _, q in ipairs({ ns.MarginBuyQueue, ns.MarginSellQueue, ns.MarginUndercut }) do
    local w = q and q.window and q.window()
    if w and w:IsShown() and w:IsMouseOver() then return true end
  end
  return false
end
-- You've searched in the auction house's own window, or are buying from one item's listings: an update would get in the way.
function SC.inUse()
  if micro.yours then return true end
  if buying() then return true end
  for _, n in ipairs({ "CommoditiesBuyFrame", "ItemBuyFrame" }) do
    local f = AuctionHouseFrame and rawget(AuctionHouseFrame, n)
    if type(f) == "table" and f.IsShown and f:IsShown() then return true end
  end
  return false
end
function SC.update()
  local A, MH = AH(), ns.MarginHouse
  local d = ns.MarginGold and ns.MarginGold.db and ns.MarginGold.db()
  if not (d and d.liveAH ~= false and featureOn() and open() and A and A.SearchForItemKeys and A.MakeItemKey and MH) then return false end
  if job or SC.inUse() or overButton() then return false end
  local t = GetTime()
  if t - micro.at < SC.EVERY or t - math.max(MH.clicked or 0, micro.opened or 0) < SC.CALM then return false end
  if A.IsThrottledMessageSystemReady and A.IsThrottledMessageSystemReady() == false then return false end
  micro.at = t
  local ids, asked = mine()
  if #ids == 0 then return false end
  local keys = {}
  for i, id in ipairs(ids) do keys[i] = A.MakeItemKey(id) end
  hush(true)
  MH.quiet()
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
  for id in pairs(q.ids) do if not back[id] then ns.MarginHouse.setLow(id, nil) end end
end

local function hook()
  local A = AH()
  if micro.hooked or not (A and hooksecurefunc) then return end
  micro.hooked = true
  for _, n in ipairs({ "SendBrowseQuery", "SearchForItemKeys", "SearchForFavorites" }) do
    if type(A[n]) == "function" then
      pcall(hooksecurefunc, A, n, function()
        if not (ns.MarginHouse and ns.MarginHouse.own) then
          micro.asked = nil
          hush(false)   -- (its answer is still to come)
          if n == "SearchForFavorites" then lost() return end   -- (the game does that by itself when the house opens)
          -- yours comes out of the game's own window; other addons search too
          local from = debugstack and debugstack(2)
          if not from or from:find("Blizzard_AuctionHouseUI", 1, true) then micro.yours = true end
        end
        if not asking then micro.list = nil lost() end
      end)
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
local GREY, WHITE = ns.MarginUI.S.grey, "|cffffffff"
local function fileDay()   -- a price file that only says its date
  local y, m, d = tostring(ns.MarginPrices and ns.MarginPrices.date or ""):match("^(%d+)-(%d+)-(%d+)")
  return y and ("from " .. m .. "/" .. d .. "/" .. y) or "of today"
end
local function barText()
  local MA, MH = ns.MarginAuction, ns.MarginHouse
  local part = SC.state()
  -- (only once it has waited a while: the mouse passing by turned the words over and back)
  if part then return ((job.waited or 0) > 2 and job.asked and "Scan waits for you " or "Scanning ") .. WHITE .. math.floor(part * 100) .. "%|r", part end
  local d = ns.MarginGold and ns.MarginGold.db and ns.MarginGold.db()
  local mine = d and d.house or MH and MH.detected
  local house = MH and MH.confirmed or mine
  if not house then return "Pick your auction house to see its prices", nil end
  local name = house == mine and "Prices" or ns.MarginGold.houseShort(MA.houseName(house))
  local at = MA.seenAt(house)
  local text = name .. " " .. WHITE .. (MA.ago(at) or fileDay()) .. "|r"
  local l = SC.last
  if l and l.house == house and GetTime() - l.at < 60 then text = text .. " \194\183 " .. commas(l.n) .. " items" end
  return text, nil
end
SC.barText = barText

local function drawBar(bar)
  local text, part = barText()
  local watch = part == nil and ns.MarginWatch and ns.MarginWatch.bar and ns.MarginWatch.bar() or nil   -- "2 you watch are cheap now" [Show]
  if watch then text = ns.MarginUI.S.goldHi .. watch .. "|r" end
  bar.show:SetShown(watch ~= nil)
  local side = watch and bar.show or bar.go
  if bar.side ~= side then
    bar.side = side
    bar.text:SetPoint("RIGHT", side, "LEFT", -6, 0)
  end
  ns.MarginUI.setText(bar.text, text)
  local idle = part == nil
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
  if not (host and ns.MarginAuction and ns.MarginAuction.goldButton) then return nil end
  local bar = CreateFrame("Frame", nil, host, BackdropTemplateMixin and "BackdropTemplate" or nil)
  bar.host, bar.over, bar.idle, bar.fillW, bar.under = host, over or false, false, 0, false
  bar:SetHeight(30)
  bar:EnableMouse(true)
  if bar.SetBackdrop then
    bar:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
    bar:SetBackdropColor(ns.MarginUI.rgb("navy", 1))
    bar:SetBackdropBorderColor(ns.MarginUI.rgb("line", 1))
  end
  if ns.MarginUI.round then ns.MarginUI.round(bar, 6) end
  bar.go = ns.MarginAuction.goldButton(bar, "Scan", function() SC.start() end)
  bar.go:SetPoint("RIGHT", -8, 0)
  bar.show = ns.MarginAuction.goldButton(bar, "Show", function() ns.MarginWatch.show() end)
  ns.MarginUI.before(bar.show, bar.go)
  bar.show:Hide()
  bar.side = false
  bar.text = bar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  local font, _, flags = bar.text:GetFont()
  if font then bar.text:SetFont(font, 10, flags) end
  bar.text:SetPoint("LEFT", 8, 0)
  bar.text:SetPoint("RIGHT", bar.go, "LEFT", -6, 0)
  bar.text:SetJustifyH("LEFT")
  bar.text:SetWordWrap(false)
  bar.text:SetTextColor(ns.MarginUI.rgb("grey"))
  bar.fill = bar:CreateTexture(nil, "OVERLAY")
  bar.fill:SetPoint("BOTTOMLEFT", 4, 1)
  bar.fill:SetHeight(2)
  bar.fill:SetColorTexture(ns.MarginUI.rgb("goldFill", 1))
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
for _, e in ipairs({ "AUCTION_HOUSE_SHOW", "AUCTION_HOUSE_CLOSED", "AUCTION_HOUSE_BROWSE_RESULTS_UPDATED",
    "AUCTION_HOUSE_BROWSE_RESULTS_ADDED", "AUCTION_HOUSE_BROWSE_FAILURE", "PLAYER_LOGIN", "PLAYER_LOGOUT" }) do pcall(ev.RegisterEvent, ev, e) end
ev:SetScript("OnEvent", function(_, event, added)
  if event == "PLAYER_LOGIN" then   -- old scans don't sit in the saved file for good
    local s = type(MarginScannerDB) == "table" and MarginScannerDB.scan
    if type(s) == "table" then
      for house, x in pairs(s) do if type(x) ~= "table" or clock() - (tonumber(x.t) or 0) > SC.KEEP then s[house] = nil end end
    end
  elseif event == "PLAYER_LOGOUT" then   -- (also a /reload)
    if job then log(job, "cut off by a reload in category " .. job.class .. ", page " .. job.page .. (job.sent and ", waiting for an answer" or job.waits and ", waiting for you" or "")) end
  elseif event == "AUCTION_HOUSE_SHOW" then
    if not featureOn() then return end
    after = nil   -- (opening the house is slow by itself: not what comes after a scan)
    hook()
    micro.yours, micro.asked, micro.list, micro.opened, micro.at, SC.quit, SC.visited = nil, nil, nil, GetTime(), GetTime(), nil, nil
    ticker:Show()
  elseif event == "AUCTION_HOUSE_CLOSED" then
    ticker:Hide()
    hush(false)
    if job and not job.ending then stop("closed", "the auction house closed before the scan was done. What it had is kept.") end
    ns.MarginAuction.fileOf()   -- (not needed until the next visit)
  elseif event == "AUCTION_HOUSE_BROWSE_RESULTS_ADDED" then
    if SC.reading() then page(type(added) == "table" and added or {}) else answered() end
  elseif event == "AUCTION_HOUSE_BROWSE_FAILURE" then
    if SC.reading() then restart(job) end
  elseif SC.reading() then page()
  else answered() end
end)
