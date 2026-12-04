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
SELL:Hide()
check("no errors", MarginAuction.lastError == nil, MarginAuction.lastError)
done()
