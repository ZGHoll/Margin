-- Selling and buying while a scan runs (Zach, 12/29/2026: "we're still seeing some price flashing during scans"). A scan is
-- played against the windows with the auction house's real timing (from /margin ah timer: an answer after about 0.35 s, free
-- again after about 0.9 s), and everything on screen that changes is counted: nothing may, except what you did yourself.
local root = (arg[0]:match("^(.*)/") or ".")
local TAB, MODE = arg[1], arg[2]
if not TAB then   -- every case in a game of its own
  local bad = 0
  for _, c in ipairs({ "sell none", "buy none", "sell quick", "buy quick", "sell slow", "buy slow" }) do
    local ok = os.execute((arg[-1] or "lua") .. ' "' .. arg[0] .. '" ' .. c)
    if not (ok == true or ok == 0) then bad = bad + 1 end
  end
  print("test_scanflash.lua: " .. (6 - bad) .. " passed, " .. bad .. " failed")
  os.exit(bad == 0 and 0 or 1)
end
dofile(root .. "/setup.lua")
local SC, MA, MH, AH, SQ, BQ, MS = MarginScan, MarginAuction, MarginHouse, C_AuctionHouse, MarginSellQueue, MarginBuyQueue, MarginShop
local T, C = 1000, 1798507206
GetTime = function() return T end
GetServerTime = function() return math.floor(C + T - 1000) end
time = function(t) if t then return os.time(t) end return math.floor(C + T - 1000) end
debugprofilestop = nil
math.randomseed(7)
MarginScannerDB.gold.house = "1:113"
MarginPrices.houses = { { key = "1:113", name = "Horde \194\183 PvP" } }
local ids, now, lowest = {}, {}, {}
for i = 1, 600 do
  local p = 1000 + 37 * i
  ids[i], now[i], lowest[1000 + i] = (1000 + i) .. ":" .. p, tostring(p), math.floor(p * (0.86 + math.random() * 0.2))
end
MarginPrices.normal, MarginPrices.now, MarginPrices.time = { ["1:113"] = table.concat(ids, ",") }, { ["1:113"] = table.concat(now, ",") .. "," }, C - 3000
local bag = {}
for i = 1, 8 do bag[i] = { itemID = 1000 + 10 * i, stackCount = 5 * i } end
C_Container = { GetContainerNumSlots = function(b) return b == 0 and #bag or 0 end, GetContainerItemInfo = function(b, s) return b == 0 and bag[s] or nil end }
ItemLocation = { CreateFromBagAndSlot = function(_, b, s) return { bag = b, slot = s } end }
C_Item.GetItemID = function() end
C_Item.GetItemInfoInstant = function(id) return id, nil, nil, nil, nil, ({ 7, 7, 0, 9, 1, 7 })[id % 6 + 1] end
C_Item.GetItemCount = function() return 0 end

-- the auction house: one question at a time; one that finds it busy is lost
local busy, answers, lost, browse, comm = 0, {}, 0, { rows = {}, full = true }, {}
local function send(f, always)
  if T < busy and not always then lost = lost + 1 return end
  busy = T + 0.85 + math.random() * 0.1
  answers[#answers + 1] = { at = T + 0.3 + math.random() * 0.1, f = f }
  answers[#answers + 1] = { at = busy, f = function() fireAll("AUCTION_HOUSE_THROTTLED_SYSTEM_READY") end }
end
AH.IsThrottledMessageSystemReady = function() return T >= busy end
AH.MakeItemKey = function(id) return { itemID = id } end
AH.HasFullBrowseResults = function() return browse.full end
AH.GetBrowseResults = function() return browse.rows end
local function row(id) return { itemKey = { itemID = id }, minPrice = lowest[id], totalQuantity = 40 } end
local function page()
  local new = {}
  for i = #browse.rows + 1, math.min(#browse.all, #browse.rows + 50) do new[#new + 1] = row(browse.all[i]) end
  for _, r in ipairs(new) do browse.rows[#browse.rows + 1] = r end
  browse.full = #browse.rows >= #browse.all
  return new
end
AH.SendBrowseQuery = function(q) send(function()
  local want, all = {}, {}
  for _, f in ipairs(q.itemClassFilters) do want[f.classID] = true end
  for id in pairs(lowest) do if want[select(6, C_Item.GetItemInfoInstant(id))] then all[#all + 1] = id end end
  table.sort(all)
  browse, comm = { all = all, rows = {} }, {}   -- (a new list: the listings looked at before are gone)
  page() fireAll("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED")
end) end
AH.RequestMoreBrowseResults = function() send(function() fireAll("AUCTION_HOUSE_BROWSE_RESULTS_ADDED", page()) end) end
AH.SearchForItemKeys = function(keys) send(function() browse = { rows = {}, full = true } for i, k in ipairs(keys) do browse.rows[i] = row(k.itemID) end fireAll("AUCTION_HOUSE_BROWSE_RESULTS_UPDATED") end) end
AH.SendSearchQuery = function(key) send(function()
  local l = {} for i = 1, 6 do l[i] = { unitPrice = lowest[key.itemID] + i * 11, quantity = 25, numOwnerItems = 0 } end
  comm[key.itemID] = l fireAll("COMMODITY_SEARCH_RESULTS_UPDATED", key.itemID) end) end
AH.GetNumCommoditySearchResults = function(id) return comm[id] and #comm[id] or 0 end
AH.GetCommoditySearchResultInfo = function(id, i) return comm[id] and comm[id][i] end
AH.HasFullCommoditySearchResults = function() return true end
AH.GetItemCommodityStatus = function() return 2 end
AH.GetAvailablePostCount = function(l) return bag[l.slot] and bag[l.slot].stackCount or 0 end
AH.CalculateCommodityDeposit = function(_, _, q) return 24 * q end
AH.QueryOwnedAuctions = function() send(function() fireAll("OWNED_AUCTIONS_UPDATED") end) end
AH.PostCommodity = function(loc) send(function() table.remove(bag, loc.slot) fireAll("AUCTION_HOUSE_AUCTION_CREATED", 1) fireAll("BAG_UPDATE_DELAYED") end) return false end
AH.StartCommoditiesPurchase = function(id, qty) send(function() fireAll("COMMODITY_PRICE_UPDATED", lowest[id] + 11, (lowest[id] + 11) * qty) end) end
AH.ConfirmCommoditiesPurchase = function() send(function() fireAll("COMMODITY_PURCHASE_SUCCEEDED") end, true) end
AH.CancelCommoditiesPurchase = function() end
MS.isCommodity = function() return true end
GetMoney = function() return 1e9 end
local mouse = 500
GetCursorPosition = function() return mouse, 500 end
rawset(AuctionHouseFrame, "IsShown", function() return true end)
rawset(AuctionHouseFrame, "CommoditiesBuyFrame", false) rawset(AuctionHouseFrame, "ItemBuyFrame", false)
if TAB == "buy" then MS.addTable({ make = {}, buy = { { 1110, 30 }, { 1120, 20 }, { 1130, 10 }, { 1140, 50 }, { 1150, 5 } } }) end
local Q, other = TAB == "buy" and BQ or SQ, TAB == "buy" and SQ or BQ
other.shouldShow, Q.shouldShow = function() return false end, function() return true end
fireAll("AUCTION_HOUSE_SHOW") fireAll("BAG_UPDATE_DELAYED") MA.redraw()
MH.confirmed = "1:113"
Q.refresh()
local W = Q.window()
rawset(W, "IsMouseOver", function() return false end)
rawset(W.button, "IsMouseOver", function() return MODE ~= "none" end)
W.info:SetWidth(4000)

local shown, turns, greys, unasked = {}, 0, 0, {}
local clickedAt, clicks, missed, nextAt = -1e9, 0, 0, MODE == "none" and 1e9 or 6.5
local function look(name, v)
  local was = shown[name]
  shown[name] = v
  if was == nil or was == v or T < 1005 then return end   -- (the first prices come in)
  if name == "button" then turns = turns + 1 elseif name == "ready" then greys = greys + 1 end
  if T - clickedAt > 3 then unasked[#unasked + 1] = string.format("%.2f %s: %s -> %s", T - 1000, name, tostring(was), tostring(v)) end
  if tostring(v):find("Checking price", 1, true) then unasked[#unasked + 1] = string.format("%.2f %s", T - 1000, v) end
end
local redraws, real = 0, Q.refresh
Q.refresh = function() redraws = redraws + 1 return real() end
for i = 1, MODE == "slow" and 2600 or 1000 do   -- 50 seconds, or 130
  T = T + 0.05
  local due = answers answers = {}
  for _, x in ipairs(due) do if x.at <= T then x.f() else answers[#answers + 1] = x end end
  if SC.worker.shown ~= false then SC.worker.scripts.OnUpdate(SC.worker, 0.05) end
  if SC.ticker.shown ~= false then SC.ticker.scripts.OnUpdate(SC.ticker, 0.05) end
  if nextAt - i * 0.05 < 1.5 and Q.queue()[1] then mouse = mouse + 1 end   -- (the mouse is on its way to the button)
  if i * 0.05 >= nextAt and Q.queue()[1] then
    clicks, clickedAt, nextAt = clicks + 1, T, i * 0.05 + (MODE == "quick" and 1.7 or 11)
    if T < busy then missed = missed + 1 end   -- (a page was on its way: it says so, and the scan waits for the next click)
    W.button.scripts.OnClick(W.button, "LeftButton")
  end
  if i % 2 == 0 then Q.tick() end
  look("button", W.button.text.text) look("line", W.info.text.text) look("ready", W.button.lookReady)
end
local log = tostring((MarginScannerDB.scanLog or {})[1])
check(TAB .. " " .. MODE .. ": the scan got done", log:find("done: %d+ items") ~= nil, log)
check(TAB .. " " .. MODE .. ": no price, word or button changes on its own", #unasked == 0, table.concat(unasked, " | "):sub(1, 400))
check(TAB .. " " .. MODE .. ": nothing sent into a busy house", lost == 0, lost)
if MODE == "none" then
  check("no turning grey", greys == 0 and turns == 0, greys .. " " .. turns)
  check(TAB .. ": the window is drawn again once a second or so, not for every page", redraws < 130, redraws .. " times in 50 s")   -- (500 before; the pretend game also tells windows that never asked)
else
  local got = TAB == "sell" and 8 - #bag or 5 - #BQ.queue()
  check(TAB .. " " .. MODE .. ": every click that found the house free went through", got >= math.min(TAB == "sell" and 8 or 5, clicks - missed), got .. " of " .. clicks .. ", " .. missed .. " while busy")
end
done()
