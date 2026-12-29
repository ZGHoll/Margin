-- Gear with a random name ("Potent Belt of the Tiger", 12/29/2026): each version has its own price, matched by the bonus id
-- in its link; Sell, Disenchant and Auctions compare it with its own kind only; ordinary items stay as they were.
dofile((arg[0]:match("^(.*)/") or ".") .. "/setup.lua")
fireAll("PLAYER_LOGIN")
local MV, MA, MH, SQ, MU, DE = MarginVersions, MarginAuction, MarginHouse, MarginSellQueue, MarginUndercut, MarginDEQueue
local d = MarginGold.db()
d.house = "1:113"
-- as addon/prices_lua.py writes it: 15210 of the Monkey (12721) 15s, of the Bear (12722) 10g 50s and 6g now, of the Tiger
-- (12739) 8g and none now; 99 and 152 of the Bear
MarginPrices.versionIds = "12721,12722,12739"
MarginPrices.versions = { ["1:113"] = "99:01mimq;152:01oioi;15210:00aBak01rbo_02q7.." }
MarginPrices.time = NOW - 600
local function link(id, bonus, name) return "|cff1eff00|Hitem:" .. id .. "::::::::60:1487::1:1:" .. bonus .. ":1:28:5248:::::|h[" .. (name or "Belt") .. "]|h|r" end
local BEAR, TIGER, MONKEY = 12722015210, 12739015210, 12721015210
local near = function(a, b) return a and math.abs(a / b - 1) < 0.005 end

-- ---- which one it is
check("a link: its version, and the item", select(1, MV.of(link(15210, 12722))) == BEAR and select(2, MV.of(link(15210, 12722))) == 15210)
check("a link without extras", MV.of("item:14220::::::::38:1487:::1:12722") == 12722014220)
check("a bonus Margin has no prices of: the plain item", MV.of(link(15210, 9999)) == 15210)
check("two of them: known by the one that's a version", MV.of("item:15210::::::::60:1487::1:2:9999:12722:1:28:5248") == BEAR)
check("two versions at once: the plain item", MV.of("item:15210::::::::60:1487::1:2:12721:12722") == 15210)
check("what comes after the bonuses isn't one", MV.of("item:15210::::::::60:1487::1:1:9999:1:12722") == 15210)
check("ordinary items keep their number", MV.of("item:2770") == 2770 and MV.of("|Hitem:2770::::::::60:::::|h[x]|h") == 2770 and MV.of(nil) == nil and MV.of("spell:5") == nil)
check("an old enchanted piece too", MV.of("item:2770:1900:::::::60") == 2770)
check("back to the item", MV.base(BEAR) == 15210 and MV.base(2770) == 2770 and MV.is(BEAR) and not MV.is(2770) and not MV.is(nil))

-- ---- its price
check("usual, and now", near(MA.normal(BEAR), 105000) and near(MA.now(BEAR), 60000), tostring(MA.normal(BEAR)) .. " " .. tostring(MA.now(BEAR)))
check("none listed now", near(MA.normal(TIGER), 80000) and MA.now(TIGER) == nil)
check("the first item in the list, and one whose number ends the same", near(MA.normal(12722000099), 30000) and near(MA.normal(12722000152), 50000) and MA.normal(12722000210) == nil, MA.normal(12722000099))
check("the plain item has none: every version sells for something else", MA.normal(15210) == nil)
check("a house without any", MA.normal(BEAR, "1:999") == nil and MA.now(BEAR, "1:999") == nil)
check("what one brings: today's price when that's lower, after the cut", near(MV.gets(BEAR, "1:113"), 57000) and near(MV.gets(TIGER, "1:113"), 76000), MV.gets(BEAR, "1:113"))
do   -- an older price file: nothing changes
  local v, i = MarginPrices.versions, MarginPrices.versionIds
  MarginPrices.versions, MarginPrices.versionIds = nil, nil
  check("an older price file: the plain item, no price", MV.of(link(15210, 12722)) == 15210 and MA.normal(BEAR) == nil and MA.now(BEAR) == nil)
  MarginPrices.versions, MarginPrices.versionIds = v, i
end

-- ---- the tooltip
local function lines(l, shift)
  local out = {}
  IsShiftKeyDown = function() return shift end
  MA.tooltipLine({ GetItem = function() return "x", l end, Show = function() end,
    AddDoubleLine = function(_, a, b) out[#out + 1] = (a .. " / " .. b):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", "") end,
    AddLine = function(_, a) out[#out + 1] = a:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "") end }, true)
  IsShiftKeyDown = nil
  return out
end
local t = lines(link(15210, 12722))
check("tooltip: today's price first, then how far under usual", #t == 1 and t[1]:find("43%% under usual"), t[1])
t = lines(link(15210, 12722), true)
check("tooltip: Shift: usually, and that few are listed", #t >= 3 and t[2]:find("^Usually"), table.concat(t, " | "))
t = lines(link(15210, 12739))
check("tooltip: none listed now", #t == 1 and t[1]:find("usually", 1, true) and t[1]:find("none listed now", 1, true), t[1])
check("tooltip: nothing for one without a price", #lines(link(15211, 12722)) == 0)

-- ---- Sell
local function piece(id, bonus, name, bound) return { itemID = id, stackCount = 1, isBound = bound, hyperlink = link(id, bonus, name) } end
BAGS = { [0] = { piece(15210, 12722, "Belt of the Bear"), piece(15210, 12739, "Belt of the Tiger"), piece(15210, 12721, "Belt of the Monkey"), piece(15210, 9999, "Belt"),
  piece(15210, 12722, "Belt of the Bear", true) }, [1] = { { itemID = 10620, stackCount = 20, hyperlink = "|Hitem:10620::|h[Thorium Ore]|h" } } }
C_Container = { GetContainerNumSlots = function(b) return #(BAGS[b] or {}) end, GetContainerItemInfo = function(b, s) return (BAGS[b] or {})[s] end }
ItemLocation = { CreateFromBagAndSlot = function(_, b, s) return { bag = b, slot = s } end }
local VENDOR = { [15210] = 2000 }
local info = C_Item.GetItemInfo
C_Item.GetItemInfo = function(id) id = tonumber(id) or tonumber(tostring(id):match("item:(%d+)")) return NAMES[id] or "Belt", nil, 2, 50, 45, nil, nil, 1, nil, 1, VENDOR[id] or 0 end
C_Item.GetItemID = function(loc) local e = (BAGS[loc.bag] or {})[loc.slot] return e and e.itemID end
C_Item.GetItemLink = function(loc) local e = (BAGS[loc.bag] or {})[loc.slot] return e and e.hyperlink end
C_Item.DoesItemExist = nil
local knows, value = DE.knowsDE, MarginDisenchant.value
DE.knowsDE = function() return false end
MA.bagsChanged()
local function sells() local o = {} for _, e in ipairs(MA.bagList()) do o[#o + 1] = e.id end return table.concat(o, " ") end
check("Sell: each version on its own, by its own price; one a vendor pays more for stays out", sells() == "10620 " .. BEAR .. " " .. TIGER or sells() == BEAR .. " " .. TIGER .. " 10620", sells())
do
  local n = 0 for _, e in ipairs(MA.bagList()) do if e.id == BEAR then n = e.count end end
  check("Sell: a bound one isn't counted with it", n == 1, n)
end
d.neverSell = { [15210] = true } MA.bagsChanged()
check("Sell: Never is for the item, all its versions", sells() == "10620", sells())
d.neverSell = nil
-- an enchanter: only what brings clearly more than its materials
DE.knowsDE = function() return true end
local DEV = 30000
MarginDisenchant.value = function(l) return l and l:find("item:15210", 1, true) and DEV or nil end
MA.bagsChanged() check("Sell, for an enchanter: worth more sold", sells():find(tostring(BEAR), 1, true) and sells():find(tostring(TIGER), 1, true), sells())
DEV = 40000   -- 5g 70s sold isn't clearly more than 4g; 7g 60s is
MA.bagsChanged() check("Sell, for an enchanter: not clearly more: left for disenchanting", not sells():find(tostring(BEAR), 1, true) and sells():find(tostring(TIGER), 1, true), sells())
MA.setOwnPrice(BEAR, 90000) check("Sell: your own price puts it there anyway", sells():find(tostring(BEAR), 1, true), sells())
MA.setOwnPrice(BEAR, nil)
-- the disenchant queue goes by the same rule
do
  local queue, sold = DE.scan()
  local names, kept = {}, {}
  for _, e in ipairs(queue) do names[#names + 1] = e.link:match("%[(.-)%]") end
  for _, e in ipairs(sold) do kept[#kept + 1] = e.link:match("%[(.-)%]") end
  table.sort(names)
  check("Disenchant: the Tiger is better sold, the Bear isn't by enough", table.concat(kept, ",") == "Belt of the Tiger" and near(sold[1].sell, 76000), table.concat(kept, ",") .. " / " .. table.concat(names, ","))
  check("Disenchant: the rest is in the queue, a bound one too", #names == 4, table.concat(names, ","))
end
DE.knowsDE, MarginDisenchant.value = function() return false end, value
MA.bagsChanged()

-- ---- at the auction house: asked with the game's own key for the piece, and only its own kind counts
local asked, posts, results = {}, {}, {}
C_AuctionHouse = C_AuctionHouse or {}
local AH = C_AuctionHouse
AH.IsThrottledMessageSystemReady = function() return true end
AH.GetItemCommodityStatus = function() return 1 end
AH.MakeItemKey = function(id) return { itemID = id } end
AH.GetItemKeyFromItem = function(loc) return { itemID = BAGS[loc.bag][loc.slot].itemID, itemLevel = 45, itemSuffix = 7 } end
AH.SendSearchQuery = function(key) asked[#asked + 1] = key end
local browsed
AH.SearchForItemKeys = function(keys) browsed = {} for _, k in ipairs(keys) do browsed[#browsed + 1] = k.itemID end end
AH.HasFullBrowseResults = function() return true end
AH.GetBrowseResults = function() return {} end
AH.GetNumItemSearchResults = function() return #results end
AH.GetItemSearchResultInfo = function(_, i) return results[i] end
local full = true
AH.HasFullItemSearchResults = function() return full end
AH.PostItem = function(loc, dur, qty, bid, price) posts[#posts + 1] = { loc = loc, price = price } end
SELL:Show() AuctionHouseFrame:Show()
fireAll("AUCTION_HOUSE_SHOW")
GT = GT + 100
BAGS[1] = {} fireAll("BAG_UPDATE_DELAYED") MA.bagsChanged() MA.redraw()
local e = SQ.queue()[1]
check("the Bear is up first, by its own name", e and e.id == BEAR and #SQ.queue() == 2, e and e.id)
SQ.tick() GT = GT + 4 SQ.tick()
check("the one search for the whole list leaves it out", browsed == nil or not table.concat(browsed, " "):find("15210"), browsed and table.concat(browsed, " "))
check("asked for with the game's own key", asked[1] and asked[1].itemID == 15210 and asked[1].itemSuffix == 7, asked[1] and asked[1].itemSuffix)
local function row(bonus, price, mine) return { itemKey = { itemID = 15210 }, auctionID = 5, quantity = 1, buyoutAmount = price, itemLink = bonus and link(15210, bonus) or nil, containsOwnerItem = mine or false, totalNumberOfOwners = 1 } end
results = { row(12721, 1200), row(12739, 70000), row(12722, 95000), row(12722, 99000) }
fireAll("ITEM_SEARCH_RESULTS_UPDATED", { itemID = 15210 })
check("a cheap Monkey isn't the Bear's lowest", MH.lowest[BEAR] == 95000 and MH.lowest[TIGER] == 70000 and MH.lowest[MONKEY] == 1200, tostring(MH.lowest[BEAR]))
check("...which is what it's posted at", SQ.priceFor(BEAR) == 95000, SQ.priceFor(BEAR))
do
  MH.setLow(BEAR, 60000) check("one well under the usual price: matched, that's the competition", SQ.priceFor(BEAR) == 60000, SQ.priceFor(BEAR))
  MH.setLow(BEAR, 40000) check("...not under half of it", SQ.priceFor(BEAR) > 100000, SQ.priceFor(BEAR))
  MH.setLow(BEAR, 95000)
end
do   -- a bag full of it: a scan waits for the next three, not for all
  local w, s, bags = SQ.shouldShow, SQ.idle, BAGS
  SQ.shouldShow, SQ.idle = function() return true end, function() return true end
  check("a scan waits for the next few", SQ.needsPrice() == false)   -- (both were just looked up)
  MH.seenAt[TIGER] = nil
  local t = SQ.queue()[2].id == TIGER
  check("...one not looked up yet, near the top", t and SQ.needsPrice() == true)
  MH.setLow(TIGER, 70000)
  SQ.shouldShow, SQ.idle = w, s
end
SQ.refresh()
local W = SQ.window()
check("the button says so", W.button.text.text == "Post for 9g 50s", W.button.text.text)
GT = GT + 5
SQ.post()
check("posted: the piece from its own slot, at its own price", #posts == 1 and posts[1].price == 95000 and posts[1].loc.bag == 0 and posts[1].loc.slot == 1, posts[1] and posts[1].price)
-- none of its kind listed: known, and only when the list is all there and every link was given
MH.seenAt[TIGER], MH.lowest[TIGER] = nil, nil
results = { row(12721, 1200) } full = false MH.asked = TIGER
fireAll("ITEM_SEARCH_RESULTS_UPDATED", { itemID = 15210 })
check("part of the list: not told yet", MH.seenAt[TIGER] == nil)
full = true
fireAll("ITEM_SEARCH_RESULTS_UPDATED", { itemID = 15210 })
check("all of it and no Tiger: none listed", MH.seenAt[TIGER] ~= nil and MH.lowest[TIGER] == nil)
MH.seenAt[TIGER] = nil MH.asked = TIGER results = { row(nil, 1200) }
fireAll("ITEM_SEARCH_RESULTS_UPDATED", { itemID = 15210 })
check("a listing the game gives no link of: can't tell", MH.seenAt[TIGER] == nil)
MH.asked = nil
-- a bag moved: another version in that slot isn't posted at this one's price
MA.bags.posted, MA.bags.skipped = {}, {}
MH.setLow(TIGER, 70000)
BAGS = { [0] = { piece(15210, 12739, "Belt of the Tiger") } } MA.bagsChanged() fireAll("BAG_UPDATE_DELAYED")
SQ.refresh()
BAGS[0][1] = piece(15210, 12721, "Belt of the Monkey")
local n = #posts
GT = GT + 5 SQ.post()
check("another version in the slot by now: not posted", #posts == n, #posts)

-- ---- Auctions: yours against its own kind
AH.GetNumOwnedAuctions = function() return 2 end
local mine = { { auctionID = 1, status = 0, quantity = 1, buyoutAmount = 95000, itemKey = { itemID = 15210 }, itemLink = link(15210, 12722, "Belt of the Bear") },
  { auctionID = 2, status = 0, quantity = 1, buyoutAmount = 80000, itemKey = { itemID = 15210 }, itemLink = link(15210, 12739, "Belt of the Tiger") } }
AH.GetOwnedAuctionInfo = function(i) return mine[i] end
AH.GetItemKeyInfo = function() return { isCommodity = false } end
MU.readOwned()
results = { row(12721, 1200), row(12739, 70000), row(12739, 80000, true), row(12722, 95000, true) }
MU.onItem({ itemID = 15210 })
local under = MU.undercuts()
check("Auctions: a cheaper Monkey undercuts nobody, a cheaper Tiger the Tiger", #under == 1 and under[1].id == TIGER and under[1].cheapest == 70000 and under[1].name == "Belt of the Tiger", under[1] and under[1].name)
MU.saveSnapshot()
check("saved by the item, as before", MU.snapshot().list[1][1] == 15210 and MU.snapshot().list[2][1] == 15210, MU.snapshot().list[1][1])

-- ---- found by a second pair of eyes (12/29/2026)
do   -- the small update asks by item: a version's number means nothing to it, and "didn't come back" isn't "none listed"
  local SC, asked, was = MarginScan, {}, { AH.MakeItemKey, AH.SearchForItemKeys }
  AH.MakeItemKey = function(id) asked[#asked + 1] = id return { itemID = id } end
  AH.SearchForItemKeys = function() end
  MH.setLow(BEAR, 70000)
  GT, NOW = GT + 1000, NOW + 1000
  local bags = BAGS
  BAGS = { [0] = { { itemID = 15210, stackCount = 1, hyperlink = link(15210, 12722, "Belt of the Bear") }, { itemID = 10620, stackCount = 20, hyperlink = "|Hitem:10620::|h[Thorium Ore]|h" } } }
  MA.bagsChanged()
  pcall(SC.update)
  local big = false
  for _, id in ipairs(asked) do big = big or MV.is(id) end
  check("the small update asks for ordinary items, never for a version's number", #asked > 0 and not big, #asked)
  AH.MakeItemKey, AH.SearchForItemKeys, BAGS = was[1], was[2], bags
  MA.bagsChanged()
end
do
  local IT, asked, icon, name = MarginItems, {}, C_Item.GetItemIconByID, C_Item.GetItemNameByID
  MV.of(link(15210, 12722, "Belt of the Bear"))
  C_Item.GetItemIconByID = function(id) asked[#asked + 1] = id return 777 end
  C_Item.GetItemNameByID = function(id) asked[#asked + 1] = id return "Belt" end
  check("its picture is the item's, its name its own", IT.iconFor(BEAR) == 777 and asked[1] == 15210 and IT.colored(BEAR):find("Belt of the Bear", 1, true) ~= nil, IT.colored(BEAR))
  C_Item.GetItemIconByID, C_Item.GetItemNameByID = icon, name
end
do   -- a house of its own for each price seen
  local conf, visit = MH.confirmed, MH.visitAt
  MH.confirmed = "1:113" MH.setLow(TIGER, 50000)
  check("seen here", MH.sawIn(TIGER, "1:113") and not MH.sawIn(TIGER, "1:116"))
  MH.confirmed = "1:116"
  check("...not at the next house", not MH.sawIn(TIGER, "1:116") and not MH.sawIn(TIGER, "1:113"))
  MH.confirmed = "1:113"
  check("...and again when you're back", MH.sawIn(TIGER, "1:113"))
  MH.confirmed, MH.visitAt = conf, visit
end
do
  local words = MA.priceWords(TIGER) or ""
  check("you've just seen one: never \"none listed now\"", not words:find("none listed", 1, true), words)
end
do   -- Disenchant leaves greens alone (its Rules): then they belong on Sell, whatever they'd disenchant into
  local info2, value, q2, d2 = C_Item.GetItemInfo, MarginDisenchant.value, d.deQual, DE.knowsDE
  DE.knowsDE = function() return true end
  MarginDisenchant.value = function() return 900000 end
  MA.bagsChanged()
  local function has() for _, e in ipairs(MA.bagList()) do if e.id == BEAR then return true end end return false end
  BAGS[0] = { { itemID = 15210, stackCount = 1, hyperlink = link(15210, 12722, "Belt of the Bear") } }
  MA.bagsChanged()
  local before = has()
  d.deQual = { [3] = true }
  MA.bagsChanged()
  check("greens unticked in Disenchant: on Sell instead of in neither list", has() and not before, tostring(before))
  C_Item.GetItemInfo, MarginDisenchant.value, d.deQual, DE.knowsDE = info2, value, q2, d2
end
C_Item.GetItemInfo, DE.knowsDE = info, knows
done()
