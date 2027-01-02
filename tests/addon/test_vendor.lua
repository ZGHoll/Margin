-- Vendor items on the shopping list (2.0, 12/22/2026): what a vendor sells, the bar at the vendor, one click buys it all
-- once, and the auction house's Buy button passing over them.
dofile((arg[0]:match("^(.*)/") or ".") .. "/setup.lua")
local ADDON = arg[0]:match("^(.*)/") .. "/../../addon/MarginScanner/"
dofile(ADDON .. "MarginHub.lua")
dofile(ADDON .. "MarginHubFan.lua")
dofile(ADDON .. "MarginHubPages.lua") dofile(ADDON .. "MarginHubPlan.lua") dofile(ADDON .. "MarginHubTrade.lua") dofile(ADDON .. "MarginHubWhere.lua") dofile(ADDON .. "MarginHubGoal.lua") dofile(ADDON .. "MarginHubMoney.lua")
dofile(ADDON .. "MarginHubRaid.lua")
dofile(ADDON .. "MarginRaidList.lua")
dofile(ADDON .. "MarginRequests.lua")
local V, S = MarginVendor, MarginShop
local d = MarginGold.db()
d.startDone, d.house = true, "1:113"
local FLUX, WATER, WORM, LINEN, THREAD = 2880, 159, 6530, 2589, 2320
MarginPrices.stock = "159:5,2320:10,2880:100,6530:100"
local AH = { [LINEN] = 55, [THREAD] = 4 }
MarginAuction.normal = function(id) return AH[id] end
local bags = {}
S.have = function(id) return bags[id] or 0 end
S.name = function(id) return "I" .. id end
local T = 100
GetTime = function() return T end
local timers = {}
C_Timer.After = function(s, f) if s >= 1 then timers[#timers + 1] = f else f() end end
local gold = 100000
GetMoney = function() return gold end
-- the vendor: flux singly, water five at a time (25c), a limited pattern, a thing for another currency, and food
local SHOP = { { FLUX, 100, 1, -1 }, { WATER, 25, 5, -1 }, { 7000, 5000, 1, 1 }, { 7001, 10, 1, -1, true }, { 7002, 20, 1, -1 } }
GetMerchantNumItems = function() return #SHOP end
GetMerchantItemID = function(i) return SHOP[i][1] end
GetMerchantItemMaxStack = function() return 20 end
C_MerchantFrame = { GetItemInfo = function(i) local x = SHOP[i] return { price = x[2], stackCount = x[3], numAvailable = x[4], hasExtendedCost = x[5] or false } end }
C_Item.GetItemInfoInstant = function(id) return id, "", "", "", 1, id == 7002 and 0 or 9 end
local calls = {}
BuyMerchantItem = function(i, n) calls[#calls + 1] = SHOP[i][1] .. ":" .. tostring(n) end

check("stocked: the vendor's price", V.from(FLUX) == 100 and V.from(LINEN) == nil)
check("usually cheaper at the auction house: not a vendor item", V.from(THREAD) == nil)

S.addTable({ make = {}, buy = { { FLUX, 45 }, { WATER, 6 }, { LINEN, 10 }, { 7000, 3 }, { 7001, 1 }, { WORM, 2 } } })
local q = MarginBuyQueue.queue()
local ids = {} for _, x in ipairs(q) do ids[#ids + 1] = x.id end
check("auction house Buy: passes over what a vendor sells", table.concat(ids, ",") == "2589,7000,7001" and MarginBuyQueue.atVendor == 3, table.concat(ids, ","))

fireAll("MERCHANT_SHOW")
local B = MarginToolsVendorBar
local list, total = V.offers()
check("at the vendor: what it has of the list", #list == 3 and list[1].n == 45 and list[2].n == 10 and list[3].n == 1, #list)
check("water comes five at a time: two bundles; the limited one: only what's left", total == 4500 + 50 + 5000, total)
check("the bar says so", B:IsShown() and tostring(B.text.text):find("3 items here", 1, true) ~= nil and B.btn.shown, B.text.text)
check("nothing is bought without a click", #calls == 0)
B.btn.scripts.OnClick(B.btn)
check("one click: stacks of 20, water a bundle at a time", table.concat(calls, " ") == "2880:20 2880:20 2880:5 159:nil 159:nil 7000:1", table.concat(calls, " "))
check("waiting for it: no button", not B.btn.shown and tostring(B.text.text):find("Buying", 1, true) ~= nil, B.text.text)
V.buy()
check("a double-click buys nothing more", #calls == 6, #calls)
bags[FLUX] = 45
fireAll("BAG_UPDATE_DELAYED")
V.buy()
check("part of it in the bags: still waiting", #calls == 6 and not B.btn.shown)
bags[WATER], bags[7000] = 10, 1
SHOP[3][4] = 0
fireAll("BAG_UPDATE_DELAYED")
check("all there: it says what it cost", tostring(B.text.text):find("Bought 56 items", 1, true) ~= nil and not B.btn.shown, B.text.text)
fireAll("MERCHANT_CLOSED")
check("vendor closed: gone", not B:IsShown())

-- not enough gold; and nothing arriving
bags = {}
gold = 100
fireAll("MERCHANT_SHOW")
check("too little gold: says so, no button", B:IsShown() and not B.btn.shown and tostring(B.text.text):find("more than you have", 1, true) ~= nil, B.text.text)
V.buy()
check("and buys nothing", #calls == 6)
gold = 100000
V.refresh()
V.buy()
local n = #calls
T = T + 7
for _, f in ipairs(timers) do f() end
check("nothing came (bags full): the button is back after a few seconds", B.btn.shown and #calls == n)
fireAll("MERCHANT_CLOSED")
V.buy()
check("no vendor: nothing bought", #calls == n)

-- learned at the vendor
check("what vendors always have is remembered; limited, other currencies and gear aren't", d.vendorSeen and d.vendorSeen[7002] == 20 and not d.vendorSeen[7000] and not d.vendorSeen[7001] and not d.vendorSeen[FLUX])

-- the page and the switch
local HB = MarginHub
HB.open("list")
local p = HB.pages.list.frame
check("page: opens without errors", HB.lastError == nil, HB.lastError)
check("page: vendor items in their own part", p.shop.shown and p.buy.label:GetText() == "At the auction house" and #p.V.data == 3 and #p.B.data == 3, p.shop.shown and #p.V.data)
p.offer.scripts.OnClick(p.offer)
check("unticked: no bar, and the auction house buys them", d.vendorBuy == false and #MarginBuyQueue.queue() == 6 and not p.offer.on)
fireAll("MERCHANT_SHOW")
check("no bar at the vendor", not B:IsShown())
p.offer.scripts.OnClick(p.offer)
check("ticked again: back", d.vendorBuy == nil and B:IsShown())
fireAll("MERCHANT_CLOSED")
S.clear()
S.addTable({ make = {}, buy = { { LINEN, 10 } } })
HB.refresh()
check("page: nothing from a vendor: as before", p.buy.label:GetText() == "To buy" and not p.shop.shown and #p.B.data == 1)
-- only vendor items left at the auction house
S.clear()
S.addTable({ make = {}, buy = { { FLUX, 5 } } })
check("auction house: nothing to buy there, not 'all bought'", #MarginBuyQueue.queue() == 0 and MarginBuyQueue.atVendor == 1)
-- an older price file without the stock list
MarginPrices.stock = nil
check("no stock list: nothing is sent to a vendor", V.from(FLUX) == nil)
-- 12/27/2026: Settings > Features, Auction house off: nothing is remembered at vendors either
S.clear() fireAll("MERCHANT_CLOSED")
d.vendorSeen = nil
MarginUI.setFeature("ah", false)
fireAll("MERCHANT_SHOW") fireAll("MERCHANT_UPDATE") fireAll("BAG_UPDATE_DELAYED")
check("feature off: nothing learned, no bar", d.vendorSeen == nil and not B:IsShown())
MarginUI.setFeature("ah", true)
check("turned on with the vendor open: learned then", d.vendorSeen and d.vendorSeen[7002] == 20)
fireAll("MERCHANT_CLOSED")
d.vendorSeen, d.vendorBuy = nil, false
fireAll("MERCHANT_SHOW")
check("only the bar off: still learned, for the Shopping list's prices", d.vendorSeen and d.vendorSeen[7002] == 20 and not B:IsShown())
d.vendorBuy = nil fireAll("MERCHANT_CLOSED")
done()
