-- One auction house window (8 Dec): the Margin panel (Auctions), Sell your bags and Buy your list are tabs of one
-- window at the panel's spot. It opens on the tab that fits, a tab you pick stays for the visit, and only one part
-- shows at a time.
dofile((arg[0]:match("^(.*)/") or ".") .. "/setup.lua")
MarginScannerDB.gold.house = "1:113"
BAGS = { [0] = { { itemID = 10620, stackCount = 20 }, { itemID = 2589, stackCount = 6 } } }
C_Container = { GetContainerNumSlots = function(b) return #(BAGS[b] or {}) end,
  GetContainerItemInfo = function(b, sl) return (BAGS[b] or {})[sl] end }
ItemLocation = { CreateFromBagAndSlot = function(_, b, sl) return { bag = b, slot = sl } end }
C_Item.GetItemID = function() return nil end
GT = 1000
local AH = C_AuctionHouse
AH.GetItemCommodityStatus = function() return 2 end
AH.GetAvailablePostCount = function(loc) local s = BAGS[loc.bag][loc.slot] return s and s.stackCount or 0 end
AH.CalculateCommodityDeposit = function(_, _, q) return 15 * q end
AH.IsThrottledMessageSystemReady = function() return true end
AH.MakeItemKey = function(id) return { itemID = id } end
AH.SendSearchQuery = function() end
MarginShop.add("MARGIN1;house=113;make=2996x3;buy=2589x30,2592x6")

local MA, SQ, BQ = MarginAuction, MarginSellQueue, MarginBuyQueue
fireAll("AUCTION_HOUSE_SHOW")
fireAll("BAG_UPDATE_DELAYED")
MA.redraw()
local S, B = SQ.window(), BQ.window()
check("opens on Sell (bags have things worth posting)", MA.tab() == "sell" and S and S.shown)
check("only one part shows: Buy and the panel are hidden", not (B and B.shown) and not PANEL.shown)
check("titled MARGIN with the tabs", S.title.text == "MARGIN" and rawget(S, "ahTabs") and S.ahTabs.sell and S.ahTabs.buy and S.ahTabs.auctions)
check("tab labels carry the counts", tostring(S.ahTabs.sell.label.text):find("^Sell %d") ~= nil and tostring(S.ahTabs.buy.label.text):find("^Buy %d") ~= nil,
  tostring(S.ahTabs.sell.label.text) .. " / " .. tostring(S.ahTabs.buy.label.text))
local p = rawget(S, "point")
check("Sell sits at the panel's spot", p and p[1] == "TOPLEFT" and p[2] == PANEL and p[3] == "TOPLEFT", p and p[1])

-- pick Buy: the buy window shows in the same spot, the others hide
S.ahTabs.buy.scripts.OnClick(S.ahTabs.buy)
B = BQ.window()
check("Buy tab: the buy window shows", MA.tab() == "buy" and B and B.shown and not S.shown and not PANEL.shown)
local pb = rawget(B, "point")
check("Buy sits at the panel's spot too", pb and pb[2] == PANEL, pb and tostring(pb[2]))

-- pick Auctions: what you have listed, with the same tabs at the same spot
B.ahTabs.auctions.scripts.OnClick(B.ahTabs.auctions)
local L = MarginUndercut.window()
check("Auctions tab: your auctions show", MA.tab() == "auctions" and L and L.shown and not S.shown and not B.shown and not PANEL.shown)
check("titled MARGIN too, with the tabs", L.title.text == "MARGIN" and L.ahTabs.sell.shown and L.ahTabs.buy.shown)
local pl = rawget(L, "point")
check("Auctions sits at the panel's spot too", pl and pl[2] == PANEL, pl and tostring(pl[2]))
check("the same height as Sell and Buy", SQ.tabHeight(L) == SQ.tabHeight(S))
check("the panel is titled MARGIN too", PANEL.title.text == "MARGIN" or PANEL.title.text == "MARGIN TOOLS")

-- the pick lasts the visit; a new visit opens on the tab that fits again
MA.redraw()
check("the pick stays", MA.tab() == "auctions")
fireAll("AUCTION_HOUSE_CLOSED")
fireAll("AUCTION_HOUSE_SHOW")
MA.redraw()
check("a new visit: back on Sell", MA.tab() == "sell")

-- the x closes the whole window for this visit
S.close.scripts.OnClick(S.close)
check("x: everything hidden for the visit", not S.shown and not (B and B.shown) and not PANEL.shown and not L.shown)
fireAll("AUCTION_HOUSE_CLOSED")
fireAll("AUCTION_HOUSE_SHOW")
MA.redraw()
check("next visit: back again", S.shown)

-- nothing to sell and no list: just the panel, no tabs
BAGS = { [0] = {} }
MarginShop.clear()
GT = GT + 11   -- (Undo lasts 10 s)
fireAll("BAG_UPDATE_DELAYED")
MA.redraw()
check("nothing to sell or buy: the panel", MA.tab() == "auctions" and PANEL.shown and not S.shown)
-- 8 Dec: the Buy tab stays, to paste a list from the website
check("Buy tab stays to paste a list", PANEL.ahTabs.buy.shown and PANEL.ahTabs.auctions.shown and not PANEL.ahTabs.sell.shown)
PANEL.ahTabs.buy.scripts.OnClick(PANEL.ahTabs.buy)
local BW = MarginBuyQueue.window()
check("empty Buy tab: Paste a shopping list", BW and BW.shown and BW.button.text.text == "Paste a shopping list", BW and BW.button.text.text)
BW.button.scripts.OnClick(BW.button)
check("its button opens the paste box", _G.MarginToolsShopPaste and _G.MarginToolsShopPaste.shown)
done()
