-- The auction house panel: recognising your house, selling help (Use, Post).
dofile((arg[0]:match("^(.*)/") or ".") .. "/setup.lua")

SELL:Hide()
MarginAuction.refresh()
check("panel shows at the auction house", PANEL.shown)
check("no house yet: offers the one-click checks", PANEL.checks[1].shown and PANEL.checks[2].shown)
check("checks Copper Ore by itself on first open", SEARCHES[1] == 2770, SEARCHES[1])

-- A Copper Ore check: one of its listings is in the price file's fingerprints for 1:113.
fireAll("COMMODITY_SEARCH_RESULTS_UPDATED", 2770)
check("house recognised from listings", MarginHouse.detected == "1:113", MarginHouse.detected)
check("house set for you", MarginScannerDB.gold.house == "1:113", MarginScannerDB.gold.house)
check("remembered for this character", MarginScannerDB.myHouse and MarginScannerDB.myHouse["@Suln|Horde"] == "1:113")
MarginHouse.detected = nil
MarginHouse.check()
check("after a reload it's still known", MarginHouse.detected == "1:113" and MarginHouse.how == "saved")

-- Selling Thorium Ore far under its normal price (152s): warning, Use fills a fair price, Post posts.
SELL:Show()
MarginAuction.refresh()
check("selling section shows", PANEL.sell.shown)
check("warns about a low price", tostring(PANEL.sell.body.text):find("under normal") ~= nil, PANEL.sell.body.text)
check("Use button shown", PANEL.use.shown)
check("Post button shown", PANEL.post.shown and PANEL.post.text.text == "Post 20", PANEL.post.text.text)
PANEL.use.scripts.OnClick(PANEL.use)
check("Use sets the suggested price", SELL_PRICE == 15200, SELL_PRICE)
local posted = false
SELL.PostItem = function() posted = true end
PANEL.post.scripts.OnClick(PANEL.post)
check("Post posts like Blizzard's button", posted)
MarginScannerDB.gold.sellQueue = false   -- the old in-panel section (the quick post window has its own test)
-- Sell your bags: 20 Thorium Ore and 6 Linen Cloth worth posting, a soulbound item left out, 2 Copper Ore too cheap
BAGS = { [0] = { { itemID = 10620, stackCount = 20 }, { itemID = 2589, stackCount = 6 }, { itemID = 2447, stackCount = 1, isBound = true } },
  [1] = { { itemID = 2770, stackCount = 2 } } }
C_Container = { GetContainerNumSlots = function(b) return #(BAGS[b] or {}) end,
  GetContainerItemInfo = function(b, sl) return (BAGS[b] or {})[sl] end }
ItemLocation = { CreateFromBagAndSlot = function(_, b, sl) return { bag = b, slot = sl } end }
local loaded
AuctionHouseFrame.SetPostItem = function(_, loc) loaded = loc end
SELL_PRICE = 0
fireAll("BAG_UPDATE_DELAYED")   -- the game says the bags changed (the panel only rescans them then)
MarginAuction.refresh()
check("bags section shows on the Sell tab", PANEL.bags.shown)
check("counts what's worth posting", tostring(PANEL.bags.label.text):find("2 TO POST") ~= nil and tostring(PANEL.bags.note.text):find("^about") ~= nil, PANEL.bags.label.text)
check("soulbound left out", not tostring(PANEL.bags.body.text):find("2447"))
check("cheap lot marked", tostring(PANEL.bags.body.text):find("skip?", 1, true) ~= nil, PANEL.bags.body.text)
check("most valuable first", MarginAuction.bags.current and MarginAuction.bags.current.id == 10620)
-- the sell box already holds Thorium Ore (the fake sell box always does): the button posts
SELL_PRICE = 15000
MarginAuction.refresh()
check("button posts what's loaded", PANEL.bagGo.text.text:find("^Post 20") ~= nil, PANEL.bagGo.text.text)
posted = false
PANEL.bagGo.scripts.OnClick(PANEL.bagGo)
check("Post posts it", posted)
fireAll("AUCTION_HOUSE_AUCTION_CREATED")
MarginAuction.refresh()
check("then the next item comes up", MarginAuction.bags.current and MarginAuction.bags.current.id == 2589)
check("its button loads it", PANEL.bagGo.text.text == "Next: Linen Cloth", PANEL.bagGo.text.text)
PANEL.bagGo.scripts.OnClick(PANEL.bagGo)
check("Next puts it in the sell box", loaded and loaded.bag == 0 and loaded.slot == 2)
-- Never: Linen Cloth is left out for good (every visit, every character) until "Show them again"
check("Never button shown with Skip", PANEL.bagNever.shown and PANEL.bagSkip.shown)
PANEL.bagNever.scripts.OnClick(PANEL.bagNever)
MarginAuction.refresh()
check("Never hides it from the list", not tostring(PANEL.bags.body.text):find("Linen") and MarginScannerDB.gold.neverSell[2589] == true, PANEL.bags.body.text)
check("the line to bring it back shows", PANEL.bagUnhide.shown and tostring(PANEL.bagUnhide.text.text):find("1 item never sold") ~= nil, PANEL.bagUnhide.text.text)
MarginAuction.bagsChanged()   -- the bag list rebuilt (as after any bag change): still left out
MarginAuction.refresh()
check("still hidden after the bags change", not tostring(PANEL.bags.body.text):find("Linen"))
PANEL.bagUnhide.scripts.OnClick(PANEL.bagUnhide)
MarginAuction.refresh()
check("Show them again brings it back", tostring(PANEL.bags.body.text):find("Linen") ~= nil and not PANEL.bagUnhide.shown, PANEL.bags.body.text)
check("and it's up next again", MarginAuction.bags.current and MarginAuction.bags.current.id == 2589)
PANEL.bagSkip.scripts.OnClick(PANEL.bagSkip)
check("Skip moves past it", MarginAuction.bags.current == nil and tostring(PANEL.bags.body.text):find("everything worth posting") ~= nil, PANEL.bags.body.text)
SELL:Hide()
-- the "usually" line shows on item tooltips anywhere, not only at the auction house
AuctionHouseFrame:Hide()
local lines, tipItem = {}, 10620
local tip = { GetItem = function() return "Item", "|Hitem:" .. tipItem .. "::|h" end,
  AddDoubleLine = function(_, l, r) lines[#lines + 1] = l .. " " .. r end,
  AddLine = function(_, l) lines[#lines + 1] = l end, Show = function() end }
MarginAuction.tooltipLine(tip)
check("tooltip line away from the auction house", lines[1] and lines[1]:find("Margin", 1, true) and lines[1]:find("usually") ~= nil, lines[1])
check("one line", #lines == 1, #lines)
IsShiftKeyDown = function() return true end   -- (the rest is under Shift)
lines, tipItem = {}, 2589
MarginAuction.tooltipLine(tip)
check("thin item says Fair, with Shift", lines[#lines]:find("Fair") ~= nil, lines[#lines])
check("fair price still read right", select(1, MarginAuction.normal(2589)) == 30)
lines, tipItem = {}, 765
MarginAuction.tooltipLine(tip)
check("no normal price says around and Rough", lines[1] and lines[1]:find("about") ~= nil and lines[1]:find("rarely listed") ~= nil, lines[1])
MarginHouse.lowest[2592], MarginHouse.seenAt[2592] = 55, time()
lines, tipItem = {}, 2592
MarginAuction.tooltipLine(tip)
check("cheapest you just saw", lines[2] and lines[2]:find("just saw") ~= nil, lines[2])
MarginHouse.seenAt[2592] = time() - 3600
lines = {}
MarginAuction.tooltipLine(tip)
check("old sighting not shown", not table.concat(lines, "|"):find("just saw"), table.concat(lines, "|"))
IsShiftKeyDown = function() return false end
-- Waylaid crates: the cheapest fill on the crate's tooltip
MarginPrices.crates = { ["1:113"] = { ["Earthly Artisan Herbs"] = { 8839, 10, 42000, "b" }, ["Artisan Bandages"] = { 14530, 20, 90000, "c" } } }
MarginPrices.crateItems = { [8839] = "Blindweed", [14530] = "Heavy Runecloth Bandage" }
local tipName = "Waylaid Crate: Earthly Artisan Herbs"
local ctip = { GetItem = function() return tipName, "|Hitem:1::|h" end,
  AddDoubleLine = function(_, l, r) lines[#lines + 1] = l .. " " .. r end, AddLine = function() end, Show = function() end }
lines = {}
MarginAuction.crateLine(ctip)
check("crate: cheapest fill line", lines[1] and lines[1]:find("fill with", 1, true) and lines[1]:find("10 Blindweed"), lines[1])
tipName, lines = "Waylaid Crate: Artisan Bandages", {}
MarginAuction.crateLine(ctip)
check("crate: crafted fill says craft", lines[1] and lines[1]:find("craft |r20 Heavy Runecloth Bandage", 1, true), lines[1])
tipName, lines = "Linen Cloth", {}
MarginAuction.crateLine(ctip)
check("crate: nothing on other items", #lines == 0)
AuctionHouseFrame:Show()
check("no errors", MarginAuction.lastError == nil, MarginAuction.lastError)
-- the pricing helper uses the latest search's cheapest (not the cheapest all session), and never your own listing
local results
C_AuctionHouse.GetNumCommoditySearchResults = function() return #results end
C_AuctionHouse.GetCommoditySearchResultInfo = function(_, i) return results[i] end
results = { { auctionID = 1, unitPrice = 500 }, { auctionID = 2, unitPrice = 700 } }
fireAll("COMMODITY_SEARCH_RESULTS_UPDATED", 14047)
check("cheapest from the search", MarginHouse.lowest[14047] == 500, MarginHouse.lowest[14047])
results = { { auctionID = 3, unitPrice = 650 }, { auctionID = 4, unitPrice = 900 } }   -- the 5s ones sold
fireAll("COMMODITY_SEARCH_RESULTS_UPDATED", 14047)
check("a later search replaces it (cheap ones sold)", MarginHouse.lowest[14047] == 650, MarginHouse.lowest[14047])
results = { { auctionID = 5, unitPrice = 600, containsOwnerItem = true }, { auctionID = 6, unitPrice = 640 } }
fireAll("COMMODITY_SEARCH_RESULTS_UPDATED", 14047)
check("your own listing isn't the price to beat", MarginHouse.lowest[14047] == 640, MarginHouse.lowest[14047])
-- you matched someone: the game puts both of you on one line. Theirs still counts, or your next stack would go up at the line above
results = { { auctionID = 8, unitPrice = 600, quantity = 30, numOwnerItems = 20, containsOwnerItem = true }, { auctionID = 9, unitPrice = 640, quantity = 5 } }
fireAll("COMMODITY_SEARCH_RESULTS_UPDATED", 14047)
check("a price you share with someone is still the lowest", MarginHouse.lowest[14047] == 600, MarginHouse.lowest[14047])
results = { { auctionID = 8, unitPrice = 600, quantity = 20, numOwnerItems = 20, containsOwnerItem = true }, { auctionID = 9, unitPrice = 640, quantity = 5 } }
fireAll("COMMODITY_SEARCH_RESULTS_UPDATED", 14047)
check("once it's all yours, the next one is", MarginHouse.lowest[14047] == 640, MarginHouse.lowest[14047])
results = { { auctionID = 7, unitPrice = 600, containsOwnerItem = true } }   -- only yours left
fireAll("COMMODITY_SEARCH_RESULTS_UPDATED", 14047)
check("only your own listings: no old cheapest price kept", MarginHouse.lowest[14047] == nil and MarginAuction.seenLow(14047) == nil,
  tostring(MarginHouse.lowest[14047]))
-- x closes the panel for this visit; it's back when the auction house next opens
PANEL.close.scripts.OnClick(PANEL.close)
MarginAuction.refresh()
check("x: panel closed", not PANEL.shown)
fireAll("AUCTION_HOUSE_CLOSED")
fireAll("AUCTION_HOUSE_SHOW")
MarginAuction.refresh()
check("back on the next visit: what you have listed", MarginUndercut.showing() and not PANEL.shown)
MarginScannerDB.gold.buyQueue = false   -- (without the Buy window the panel is where a list is pasted)
-- 1.7.21 slimmer panel: a recognised house is a tag in the title bar; the paste box is one line until clicked
MarginHouse.detected, MarginHouse.how = "1:113", "saved"
MarginAuction.refresh()
check("recognised house: no section, a tag instead", not PANEL.house.shown and tostring(PANEL.houseTag.text):find("|t", 1, true) ~= nil, PANEL.houseTag.text)
local PW = PANEL.pasteWin
check("paste box folded to one line", not PANEL.shopBox.shown)
PW.scripts.OnMouseUp(PW)
MarginAuction.refresh()
check("click: it opens", PANEL.shopBox.shown)
MarginScannerDB.gold.buyQueue = nil
-- 12/27/2026: an item just posted or moved leaves the game's sell box pointing at an empty slot, and the game throws an
-- error when asked what's in it (a player's report, 154 times on 1.7.22). It's simply no item.
SELL:Show()
local oldID, oldThere, asks = C_Item.GetItemID, C_Item.DoesItemExist, 0
C_Item.GetItemID = function() asks = asks + 1 error("bad argument #1 to 'GetItemID' (Usage: local itemID = C_Item.GetItemID(itemLocation))") end
C_Item.DoesItemExist = function() return false end
local ok, there = pcall(MarginAuction.sellItemNow)
check("empty slot in the sell box: no error, no item, not even asked", ok and there == false and asks == 0, there)
check("and the panel still draws", (pcall(MarginAuction.refresh)) and (pcall(MarginAuction.listTab)))
C_Item.DoesItemExist = nil
ok, there = pcall(MarginAuction.sellItemNow)
check("the same if the game throws anyway", ok and there == false and asks == 1, there)
C_Item.GetItemID, C_Item.DoesItemExist = oldID, function() return true end
check("an item in the box is still seen", MarginAuction.sellItemNow() == true)
C_Item.DoesItemExist = oldThere SELL:Hide()
done()
