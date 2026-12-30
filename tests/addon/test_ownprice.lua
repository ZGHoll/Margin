-- Your own price on Sell (Zach, 12/29/2026: "We should add a way to set a price to sell an item for", then "In the line"): "Set
-- price" under the button, boxes in the line's place, what you type is what's posted; remembered per item and market until you
-- go back to Margin's; a warning when the market went above it; the vendor warning still there.
dofile((arg[0]:match("^(.*)/") or ".") .. "/setup.lua")
local d = MarginScannerDB.gold
d.house = "1:113"
BAGS = { [0] = { { itemID = 10620, stackCount = 20 }, { itemID = 2589, stackCount = 60 } } }
C_Container = { GetContainerNumSlots = function(b) return #(BAGS[b] or {}) end, GetContainerItemInfo = function(b, sl) return (BAGS[b] or {})[sl] end }
ItemLocation = { CreateFromBagAndSlot = function(_, b, sl) return { bag = b, slot = sl } end }
C_Item.GetItemID = function() return nil end
GT = 1000
local posts = {}
C_AuctionHouse = C_AuctionHouse or {}
local AH = C_AuctionHouse
AH.GetItemCommodityStatus = function() return 2 end
AH.GetAvailablePostCount = function(l) local s = BAGS[l.bag][l.slot] return s and s.stackCount or 0 end
AH.CalculateCommodityDeposit = function(_, _, q) return 15 * q end
AH.IsThrottledMessageSystemReady = function() return true end
AH.MakeItemKey = function(id) return { itemID = id } end
AH.SendSearchQuery = function() end
AH.SearchForItemKeys = nil
AH.PostCommodity = function(_, _, qty, price) posts[#posts + 1] = { qty = qty, price = price } end
SELL:Show()
fireAll("BAG_UPDATE_DELAYED")
MarginAuction.redraw()
local SQ, MA = MarginSellQueue, MarginAuction
local W = SQ.window()
local o, b, info = W.own, W.button, W.info
info:SetWidth(4000)   -- (the mock counts a coin icon as its letters)
local function low(id, c) MarginHouse.setLow(id, c) SQ.refresh() end
local function txt() return info.text.text or "" end
local function click(x) x.scripts.OnClick(x, "LeftButton") end
local function type_(box, t) box:SetText(t) box.scripts.OnTextChanged(box, true) end
local function answered() fireAll("AUCTION_HOUSE_AUCTION_CREATED") end
MarginHouse.setLow(2589, MA.normal(2589))
low(10620, 15037)

check("Margin's price to begin with", SQ.priceFor(10620) == 15000 and b.text.text == "Post 20 for 30g", b.text.text)
check("Set price at the end of the line, no boxes", o.set.shown and o.set.text.text == "Set price" and not o.row.shown)
check("nothing saved", d.ownPrice == nil)

do   -- the line's words end where the button starts, from the first time on
  local at = info.text.point
  check("the words stop before the button", at and at[1] == "RIGHT" and at[2] == o.set, at and at[1])
end
-- typing it
click(o.set)
check("the boxes in the line's place, with the price as it is", o.row.shown and not o.set.shown and info.text.shown == false and o.a.text == "1" and o.b.text == "50", o.a.text .. " " .. o.b.text)
check("opening them sets nothing", d.ownPrice == nil and SQ.priceFor(10620) == 15000)
type_(o.b, "80")
check("the button follows as you type", b.text.text == "Post 20 for 36g", b.text.text)
check("the row too, in gold", W.rows[1].value.text:find(MarginUI.S.gold, 1, true) == 1, W.rows[1].value.text)
type_(o.a, "") type_(o.b, "")
check("nothing in the boxes: Margin's price, and the button says so", b.text.text == "Post 20 for 30g" and MA.ownPrice(10620) == nil, b.text.text)
type_(o.a, "0") type_(o.b, "0")
check("0 isn't a price", b.text.text == "Post 20 for 30g" and MA.ownPrice(10620) == nil, b.text.text)
type_(o.a, "2") type_(o.b, "5")
o.b.scripts.OnEscapePressed(o.b)
check("Esc: as it was, nothing saved", MA.ownPrice(10620) == nil and b.text.text == "Post 20 for 30g" and not o.row.shown and o.set.shown)
click(o.set) type_(o.b, "90") o.b.scripts.OnEnterPressed(o.b)
check("Enter keeps it", MA.ownPrice(10620) == 19000 and not o.row.shown and o.set.text.text == "Change", MA.ownPrice(10620))
check("the line says it's yours", txt():find("Lowest", 1, true) == 1 and txt():find("yours", 1, true) and not txt():find("|cffff9040", 1, true), txt())
click(o.set) type_(o.b, "10") o.b.scripts.OnEscapePressed(o.b)
check("Esc while changing it: your price from before", MA.ownPrice(10620) == 19000, MA.ownPrice(10620))
click(o.set) o.b.scripts.OnEnterPressed(o.b)
check("Enter without typing changes nothing", MA.ownPrice(10620) == 19000)

-- the click on Post is enough: no Enter needed, and the boxes go
click(o.set) type_(o.b, "70")
click(b)
check("posts at what you typed", #posts == 1 and posts[1].price == 17000 and posts[1].qty == 20, posts[1] and posts[1].price)
check("the boxes are gone", not o.row.shown)
answered()
check("remembered for next time", d.ownPrice["1:113"][10620] == 17000)
check("the next item has its own state", W.rows[1].entry.id == 2589 and o.set.text.text == "Set price", o.set.text.text)

-- a row clicked while typing: what you typed stays, the boxes belong to nobody else
MA.bags.posted = {} MA.bagsChanged() SQ.refresh()
click(W.rows[2]) local first = W.rows[1].entry.id
click(o.set) local was = SQ.priceFor(first)
click(W.rows[2])
check("another item up next: the boxes close", not o.row.shown and W.rows[1].entry.id ~= first)
check("...and set nothing on either", SQ.priceFor(first) == was and MA.ownPrice(2589) == nil)

-- another market has its own
d.house = "1:114"
check("another market: not your price there", MA.ownPrice(10620) == nil)
d.house = "1:113"

-- the market moves: said, and a price from another day far under it takes a second click
if W.rows[1].entry.id ~= 10620 then click(W.rows[2]) end
low(10620, 17200)
check("a little under the lowest: just the two prices", not txt():find("|cffff9040", 1, true) and txt():find("yours", 1, true), txt())
low(10620, 18900)
check("more than a tenth under: it says how much", txt():find("^|cffff9040Lowest") and txt():find("less", 1, true), txt())
local n = #posts
click(b)
check("...and one click still posts it", #posts == n + 1 and posts[#posts].price == 17000)
answered()
fireAll("AUCTION_HOUSE_CLOSED") fireAll("AUCTION_HOUSE_SHOW") MA.bags.posted = {} MA.bagsChanged() SELL:Show() MA.redraw()
MA.setOwnPrice(10620, 9000) low(10620, 15000) MarginHouse.setLow(2589, MA.normal(2589)) SQ.refresh()
if W.rows[1].entry.id ~= 10620 then click(W.rows[2]) end
n = #posts
check("far under, from another day: the line warns", txt():find("|cffff9040", 1, true) == 1 and b.text.text == "Post 20 for 18g", txt() .. " / " .. b.text.text)
click(o.set) o.b.scripts.OnEscapePressed(o.b)
click(o.set) type_(o.b, "95") o.b.scripts.OnEscapePressed(o.b)
check("looked at and left with Esc: still an old price", MA.ownPrice(10620) == 9000)
click(b)
check("the first click only warns", #posts == n and b.text.text == "Post anyway", b.text.text)
click(b)
check("the second posts it", #posts == n + 1 and posts[#posts].price == 9000, #posts - n)
answered()
MA.bags.posted = {} MA.bagsChanged() SQ.refresh()
if W.rows[1].entry.id ~= 10620 then click(W.rows[2]) end
click(o.set) type_(o.a, "0") type_(o.b, "80") n = #posts click(b)
check("typed just now: you know, one click", #posts == n + 1 and posts[#posts].price == 8000, posts[#posts].price)
answered()
-- one listing at a crazy price isn't "the market"
MA.bags.posted = {} MA.bagsChanged() low(10620, 9000000)
if W.rows[1].entry.id ~= 10620 then click(W.rows[2]) end
check("a crazy lowest listing: compared with the usual price", txt():find("^|cffff9040Usually") ~= nil, txt())

-- under what a vendor pays: still warned, also after changing it again
local GI = C_Item.GetItemInfo
C_Item.GetItemInfo = function(id) return "x", nil, 1, nil, nil, nil, nil, nil, nil, nil, 5000 end
click(o.set) type_(o.b, "50") n = #posts click(b)
check("under the vendor's price: the first click warns", #posts == n and txt():find("vendor", 1, true) ~= nil and b.text.text == "Post anyway", txt())
click(o.set) type_(o.b, "40") click(b)
check("changed again: it warns again", #posts == n and b.text.text == "Post anyway")
click(b)
check("then it posts", #posts == n + 1 and posts[#posts].price == 4000)
answered()
C_Item.GetItemInfo = GI

-- back to Margin's
MA.bags.posted = {} MA.bagsChanged() low(10620, 15000)
if W.rows[1].entry.id ~= 10620 then click(W.rows[2]) end
click(o.set) click(o.back)
check("Margin's price: yours is forgotten", MA.ownPrice(10620) == nil and b.text.text == "Post 20 for 30g" and o.set.text.text == "Set price", b.text.text)

-- under a silver each: silver and copper; whole silver from a silver up
MA.setOwnPrice(2589, 45) SQ.refresh()
if W.rows[1].entry.id ~= 2589 then click(W.rows[2]) end
local coin rawset(o.b.coin, "SetTexture", function(_, t) coin = t end)
click(o.set)
check("cheap things: silver and copper boxes", o.unit == 1 and o.a.text == "0" and o.b.text == "45" and tostring(coin):find("Copper") ~= nil, o.a.text .. " " .. o.b.text)
type_(o.b, "60") check("60 copper", SQ.priceFor(2589) == 60)
type_(o.a, "2") check("2 silver 60 copper goes up as 2 silver, and says so", SQ.priceFor(2589) == 200 and b.text.text == "Post 60 for 1g 20s", b.text.text)
o.b.scripts.OnEnterPressed(o.b)

-- an item Margin has no price for (any more) stays on the list with yours
local normal = MA.normal
MA.normal = function(id, h) if id == 2589 then return nil end return normal(id, h) end
MA.bagsChanged() SQ.refresh()
local there = false for _, e in ipairs(SQ.queue()) do there = there or e.id == 2589 and e.each == 200 end
check("no Margin price: listed at yours", there)
if W.rows[1].entry.id ~= 2589 then click(W.rows[2]) end
check("...without a comparison", not txt():find("|cffff9040", 1, true), txt())
MA.normal = normal MA.bagsChanged()

-- the card beside a row, the room, the window closing, and what's saved is only numbers
local e = W.rows[1].entry
check("the card says it's your price", SQ.cardInfo(e).rows[1][1] == "Your price, each" and not SQ.cardInfo(e).rows[1][2]:find("~", 1, true), SQ.cardInfo(e).rows[1][1])
info:SetWidth(300) o.set:SetWidth(100) o.set:Show()
local function len(t) local r = CreateFrame("Frame"):CreateFontString() r:SetText(t) return r:GetStringWidth() end
info:SetWidth(len("abcdef") + 106) check("the line leaves room for Set price", SQ.fits(W, "abcdef") == "abcdef" and SQ.fits(W, "abcdefg") == nil)
info:SetWidth(4000)
click(o.set) W:Hide()
check("the window closing closes the boxes", MarginSellQueue.typing() == false)
W:Show() SQ.refresh()
check("typing: lookups stand aside", (function() click(o.set) GT = GT + 60 local r = SQ.idle() o.b.scripts.OnEnterPressed(o.b) return r end)() == false)
d.ownPrice = "broken" check("a broken save is no price, no error", MA.ownPrice(2589) == nil) MA.setOwnPrice(2589, 300) check("...and can be set again", MA.ownPrice(2589) == 300)
d.ownPrice = { ["1:113"] = { [2589] = "x", [10620] = -5 } } check("nonsense numbers are no price", MA.ownPrice(2589) == nil and MA.ownPrice(10620) == nil)
check("never in a settings code", MarginUI.SETTINGS.ownPrice == nil)
-- every click counts (Zach, 12/30/2026: "Set price doesn't seem to always allow a click")
do
  d.ownPrice = nil MA.bags.posted = {} MA.bagsChanged() GT = GT + 100 MarginHouse.setLow(2589, MA.normal(2589)) low(10620, 15000)
  check("Set price lies over the line, which is a button too", o.set:GetFrameLevel() > info:GetFrameLevel() and o.back:GetFrameLevel() > info:GetFrameLevel())
  if W.rows[1].entry.id ~= 10620 then click(W.rows[2]) end
  click(b)
  check("a post is on its way", SQ.state().posting ~= nil and o.set.shown)
  click(o.set)
  check("a click meanwhile: nothing yet", SQ.typing() == false)
  answered()
  check("...and the boxes open for the next item", SQ.typing() and o.row.shown and W.rows[1].entry.id == 2589, W.rows[1].entry and W.rows[1].entry.id)
  o.b.scripts.OnEscapePressed(o.b)
  answered()
  check("once", SQ.typing() == false)
  -- a post that never gets an answer
  MA.bags.posted = {} MA.bagsChanged() low(10620, 15000)
  if W.rows[1].entry.id ~= 10620 then click(W.rows[2]) end
  click(b) click(o.set) GT = GT + 3 SQ.tick()
  check("no answer from the house: they open all the same", SQ.typing() and W.rows[1].entry.id == 10620)
  o.b.scripts.OnEscapePressed(o.b)
  -- a refused one says why first
  MA.bags.posted = {} MA.bagsChanged() GT = GT + 60 low(10620, 15000) SQ.tick()
  click(b) click(o.set) fireAll("AUCTION_HOUSE_POST_ERROR") fireAll("AUCTION_HOUSE_POST_ERROR") SQ.refresh() SQ.tick()
  if SQ.state().note then
    check("refused: the reason, not the boxes", SQ.typing() == false and txt():find("didn't", 1, true) ~= nil and not o.set.shown, txt())
    GT = GT + 5 SQ.tick() check("...still there after 5 seconds", SQ.state().note ~= nil)
    GT = GT + 4 SQ.tick() SQ.refresh()
    check("8 seconds later Set price is back", SQ.state().note == nil and o.set.shown and not txt():find("didn't", 1, true), txt())
    click(o.set) check("...and opens", SQ.typing())
    o.b.scripts.OnEscapePressed(o.b)
  else check("a refused post leaves a note", false, txt()) end
  -- picking another row, or closing, forgets the click
  MA.bags.posted = {} MA.bagsChanged() GT = GT + 60 low(10620, 15000) MarginHouse.setLow(2589, MA.normal(2589)) SQ.tick()
  if W.rows[1].entry.id ~= 10620 then click(W.rows[2]) end
  click(b) click(o.set) click(W.rows[2]) answered() SQ.tick()
  check("another row picked meanwhile: no boxes", SQ.typing() == false)
end
done()
