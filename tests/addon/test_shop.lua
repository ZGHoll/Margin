-- The shopping list: pasting codes, the Shopping section, Search, Buy and Confirm, clicks that wait their turn.
dofile((arg[0]:match("^(.*)/") or ".") .. "/setup.lua")
MarginScannerDB.gold.house = "1:113"
MS = MarginShop
MarginScannerDB.gold.buyQueue = false   -- the panel's own list (the quick buy window has its own test)

check("rejects text that isn't a code", MS.add("hello") == nil)
check("adds a code", MS.add("MARGIN1;house=113;make=2996x3;buy=2589x6,2592x6") == 2)
check("pasting again adds to the list", MS.add("MARGIN1;house=113;make=2996x1;buy=2589x2") == 1)
local l = MS.list()
check("amounts merge", l.buy[1][1] == 2589 and l.buy[1][2] == 8, l.buy[1][2])
check("crafts merge", l.make[1][2] == 4, l.make[1][2])
check("title names the craft", MS.title() == "Bolt of Linen Cloth \195\151" .. "4", MS.title())

MarginAuction.refresh()
check("Shopping section shows", PANEL.shop.shown)
check("label has the craft", tostring(PANEL.shop.label.text):find("BOLT OF LINEN CLOTH") ~= nil, PANEL.shop.label.text)
check("paste window is there", MarginToolsPasteStrip ~= nil)

-- bags count toward the list
BAG[2589] = 2
check("missing counts bags", MS.missing(2589) == 6, MS.missing(2589))
-- your bank and other characters count too (Margin's counts), and say where
local d0 = MarginGold.db()
local me = (UnitName and UnitName("player") or "?") .. "-" .. (GetRealmName and GetRealmName() or "")
d0.inv = { [me] = { bags = { [2589] = 2 }, bank = { [2589] = 1 } }, ["Zachalt-"] = { bags = { [2589] = 3 }, faction = "Horde" },
  ["Allyalt-"] = { bags = { [2589] = 50 }, faction = "Alliance" },          -- other faction: can't mail it over
  ["Farawayalt-Elsewhere"] = { bags = { [2589] = 40 }, faction = "Horde" } } -- another server: can't either
check("bank and alts lower what's missing", MS.missing(2589) == 2, MS.missing(2589))
check("and say where", tostring(MS.whereText(2589)):find("3 on Zachalt", 1, true) and tostring(MS.whereText(2589)):find("1 in your bank", 1, true), MS.whereText(2589))
check("other faction and other server don't count", not tostring(MS.whereText(2589)):find("Allyalt", 1, true)
  and not tostring(MS.whereText(2589)):find("Farawayalt", 1, true), MS.whereText(2589))
d0.shopAlts = false
check("switch off: bags only", MS.missing(2589) == 6, MS.missing(2589))
d0.shopAlts, d0.inv = nil, nil

-- Search opens the listings and fills in the quantity still needed
local filled
AuctionHouseFrame.CommoditiesBuyFrame = { IsShown = function() return false end, GetItemID = function() return 2589 end,
  BuyDisplay = { SetQuantitySelected = function(_, n) filled = n end } }
MS.busy, MS.queued = nil, nil
MS.click("search", 2589)
check("Search opens the item", OPENED[#OPENED] == 2589, OPENED[#OPENED])
check("Search fills the quantity", filled == 6, filled)

-- a second click while the first search is out waits its turn, then goes
MS.click("search", 2592)
check("second search waits", MS.queued and MS.queued.id == 2592)
fireAll("COMMODITY_SEARCH_RESULTS_UPDATED", 2589)
check("then goes when results arrive", OPENED[#OPENED] == 2592 and MS.queued == nil, OPENED[#OPENED])
fireAll("COMMODITY_SEARCH_RESULTS_UPDATED", 2592)

-- Buy: ask the price, show Confirm, buy, chat
local started, confirmed
C_AuctionHouse.StartCommoditiesPurchase = function(id, n) started = id .. "x" .. n end
C_AuctionHouse.ConfirmCommoditiesPurchase = function(id, n) confirmed = id .. "x" .. n end
C_AuctionHouse.CancelCommoditiesPurchase = function() end
MS.busy, MS.queued = nil, nil
MS.click("buy", 2589)
check("Buy asks for the missing amount", started == "2589x6", started)
fireAll("COMMODITY_PRICE_UPDATED", 30, 180)
MarginAuction.refresh()
check("Confirm shows with the total", PANEL.confirm.shown and tostring(PANEL.shop.body.text):find("Buy 6 Linen Cloth") ~= nil, PANEL.shop.body.text)
PANEL.confirm.scripts.OnClick(PANEL.confirm)
check("Confirm buys", confirmed == "2589x6", confirmed)
fireAll("COMMODITY_PURCHASE_SUCCEEDED")
check("purchase done", MS.pending == nil)
check("chat says what was bought", lastChat():find("bought 6 Linen Cloth") ~= nil, lastChat())
-- WoW mails auction purchases: the bags still hold 2, but the 6 bought count as owned
check("bought items in the mail count", MS.owned(2589) == 8 and MS.missing(2589) == 0, MS.owned(2589))
MarginAuction.refresh()
check("Buy next moves on although the bags haven't changed", tostring(PANEL.shop.body.text):find("Next: Wool Cloth") ~= nil, PANEL.shop.body.text)
-- buttons that stay shown aren't hidden and shown again on every refresh (that swallowed clicks)
local flicker = 0
local h, sh = PANEL.nextBuy.Hide, PANEL.nextBuy.SetShown
PANEL.nextBuy.Hide = function(self) flicker = flicker + 1 return h(self) end
PANEL.nextBuy.SetShown = function(self, v) if not v then flicker = flicker + 1 end return sh(self, v) end
MarginAuction.refresh() MarginAuction.refresh()
check("Buy next doesn't flicker", flicker == 0 and PANEL.nextBuy.shown, flicker)
PANEL.nextBuy.Hide, PANEL.nextBuy.SetShown = h, sh
BAG[2589] = 8   -- collected from the mail: still counted once
MarginAuction.refresh()
check("offers Buy next", PANEL.nextBuy.shown and tostring(PANEL.shop.body.text):find("Next: Wool Cloth") ~= nil, PANEL.shop.body.text)
started = nil
PANEL.nextBuy.scripts.OnClick(PANEL.nextBuy)
fireAll("COMMODITY_SEARCH_RESULTS_UPDATED", 2589)   -- the last purchase's search comes back, so the click goes through
check("Buy next asks for the next material", started == "2592x6", started)
MS.cancel()

-- Its listings already showing (Search was clicked first): Buy asks for the price inside the click, not later
local realAfter = C_Timer.After
C_Timer.After = function() end   -- nothing later runs: only what happens in the click counts
AuctionHouseFrame.CommoditiesBuyFrame.IsShown = function() return true end
AuctionHouseFrame.CommoditiesBuyFrame.GetItemID = function() return 2592 end
started, MS.busy, MS.queued = nil, nil, nil
MS.click("buy", 2592)
check("listings showing: price asked in the click", started == "2592x6", started)
MS.cancel()
AuctionHouseFrame.CommoditiesBuyFrame.IsShown = function() return false end
C_Timer.After = realAfter
-- no price comes back (Forever can drop an ask that didn't come from a click): Buy becomes "Get price", and that
-- click asks again from the click itself
local later2 = {}
C_Timer.After = function(_, f) later2[#later2 + 1] = f end
started, MS.busy, MS.queued = nil, nil, nil
MS.click("buy", 2592)
fireAll("COMMODITY_SEARCH_RESULTS_UPDATED", 2592)   -- listings in: asks from the event...
check("asked once the listings came", started == "2592x6", started)
GT = (GT or 0) + 3
for _, f in ipairs(later2) do f() end                 -- ...but nothing came back
MarginAuction.refresh()
check("says no price came, offers Get price", MS.pending and MS.pending.state == "click"
  and tostring(PANEL.shop.body.text):find("didn't send a price") ~= nil, PANEL.shop.body.text)
started, later2 = nil, {}
MS.busy, MS.queued = 2589, nil                        -- even with the auction house busy, the click goes straight out
MS.click("buy", 2592)
check("Get price asks inside the click", started == "2592x6" and MS.pending.state == "asking", started)
fireAll("COMMODITY_PRICE_UPDATED", 30, 180)
check("and the price arrives", MS.pending and MS.pending.state == "ready")
MS.cancel()
MS.busy = nil
C_Timer.After = realAfter
-- a price far over normal (30c) warns
MS.busy = nil
MS.click("buy", 2592)
fireAll("COMMODITY_PRICE_UPDATED", 500, 3000)
MarginAuction.refresh()
check("over-normal price warns", PANEL.confirm.text.text == "Confirm anyway", PANEL.confirm.text.text)
MS.cancel()

-- paste window: bad paste, good paste
PANEL.shopBox:SetText("junk")
PANEL.shopBox.scripts.OnEnterPressed(PANEL.shopBox)
check("bad paste explains", tostring(MarginToolsPasteStrip.hint.text):find("isn't a list Margin can read") ~= nil)

-- finished list clears when the auction house closes
BAG[2589], BAG[2592] = 99, 99
fireAll("AUCTION_HOUSE_CLOSED")
check("finished list clears on close", MS.list() == nil)
check("no errors", MarginAuction.lastError == nil, MarginAuction.lastError)
-- Triple check (8 Dec)
do
  -- gear and other single listings: not a commodity ("false or nil" used to give nil, "not known yet")
  local old = C_AuctionHouse.GetItemKeyInfo
  C_AuctionHouse.GetItemKeyInfo = function() return { isCommodity = false } end
  check("gear: not a commodity", MS.isCommodity(12345) == false, tostring(MS.isCommodity(12345)))
  C_AuctionHouse.GetItemKeyInfo = function() return nil end
  check("not looked up yet: unknown", MS.isCommodity(12345) == nil)
  C_AuctionHouse.GetItemKeyInfo = old

  -- a bank alt bought 10 (still in its mail): counted once, and once it's in the alt's bags, still once
  MS.clear()
  MS.add("MARGIN1;house=113;buy=2589x20")
  BAG[2589] = 0
  local d = MarginGold.db()
  local me = (UnitName and UnitName("player") or "?") .. "-" .. (GetRealmName and GetRealmName() or "")
  d.inv = { [me] = { bags = {}, bank = {} }, ["Bankalt-"] = { bags = {}, faction = UnitFactionGroup and UnitFactionGroup("player") } }
  MS.list().bought = { [2589] = { ["Bankalt-"] = { base = 0, qty = 10 } } }
  check("bank alt's purchase in the mail: counted", MS.owned(2589) == 10, MS.owned(2589))
  d.inv["Bankalt-"].bags = { [2589] = 10 }   -- collected
  check("collected on the bank alt: still counted once", MS.owned(2589) == 10 and MS.missing(2589) == 10, MS.owned(2589))
  check("its purchase record let go", MS.list().bought[2589] == nil)

  -- bought here: in the mail it counts, collected it counts once, and the record goes
  MS.noteBought(2589, 4)
  check("bought here, in the mail: counted", MS.owned(2589) == 14, MS.owned(2589))
  BAG[2589] = 4
  fireAll("BAG_UPDATE_DELAYED")   -- mail collected
  check("collected here: counted once", MS.owned(2589) == 14, MS.owned(2589))
  check("record let go when the bags show it", MS.list().bought[2589] == nil)
  BAG[2589] = 0   -- mailed on to another character: no ghost count left behind
  check("mailed on: nothing counted twice", MS.owned(2589) == 10, MS.owned(2589))
  d.inv = nil
  MS.clear()

  -- friction: a pasted list adds itself; the same list again asks first
  MS.open()
  local box = _G.MarginToolsShopPaste
  local e = box.edit
  e:SetText("MARGIN1;house=113;buy=2589x5")
  e.scripts.OnTextChanged(e, true)
  check("pasted: added at once, box closes", MS.list() and MS.missing(2589) == 5 and not box.shown, MS.missing(2589))
  MS.open()
  e:SetText("MARGIN1;house=113;buy=2589x5")
  e.scripts.OnTextChanged(e, true)
  check("same list again: asked first, not doubled", MS.missing(2589) == 5 and box.shown and tostring(box.err.text):find("already", 1, true) ~= nil, box.err.text)
  MS.addFromBox()   -- Add pressed: yes, add it again
  check("Add again: doubled on purpose", MS.missing(2589) == 10, MS.missing(2589))
  -- typed by hand, one key at a time: never added half-typed ("x1" on the way to "x10")
  MS.clear()
  MS.open()
  e:SetText("")
  e.scripts.OnTextChanged(e, true)
  local code = "MARGIN1;house=113;buy=2589x10"
  for k = 1, #code do e:SetText(code:sub(1, k)) e.scripts.OnTextChanged(e, true) end
  check("typed by hand: not added half-typed", MS.list() == nil and box.shown)
  MS.addFromBox()   -- Enter / Add
  check("typed by hand: Add adds it", MS.missing(2589) == 10, MS.missing(2589))
  MS.clear()
  MS.open()
  e:SetText("not a list")
  e.scripts.OnTextChanged(e, true)
  check("not a list: waits (no error while typing)", box.shown and (box.err.text == "" or box.err.text == nil))
  MS.clear()
end
-- a list from the site sets your auction house when you haven't picked one (never changes one you picked)
do
  local d = MarginGold.db()
  local was = d.house
  d.house = nil
  MS.clear()
  MS.add("MARGIN1;house=113;buy=2589x5")
  check("no house yet: the list's house is yours", d.house and tostring(d.house):match(":113$") ~= nil, tostring(d.house))
  local picked = d.house
  MS.clear()
  MS.add("MARGIN1;house=999;buy=2589x5")
  check("a house you picked stays", d.house == picked, tostring(d.house))
  d.house = was
  MS.clear()
end
-- 12/21: an Auctionator list, by name
do
  local own = MarginItems.names
  local reads = { { id = 2835, low = "rough stone" }, { id = 2589, low = "linen cloth" }, { id = 9, low = "schematic: goblin land mine" } }
  MarginItems.names = function() return reads end
  local p = MS.parse('WoWCraft Engineering 1-300^"Rough Stone";;;;;;;;;;;;;46^"Linen Cloth";;;;;;;;;;;;;50^"Schematic: Goblin Land Mine";;;;;;;;;;;;;1^"No Such Thing";;;;;;;;;;;;;3')
  check("Auctionator: three items", p and #p.buy == 3, p and #p.buy)
  check("Auctionator: how many", p and p.buy[1][1] == 2835 and p.buy[1][2] == 46 and p.buy[2][2] == 50 and p.buy[3][1] == 9)
  check("Auctionator: an unknown name is told", p and #p.unknown == 1 and p.unknown[1] == "No Such Thing")
  p = MS.parse('A^Linen Cloth^"Rough Stone";;;;;;;;;;;;;2\nB^"linen cloth";;;;;;;;;;;;;4')
  check("Auctionator: two lists, no amount is 1, the same item adds up", p and #p.buy == 2 and p.buy[1][2] == 5, p and p.buy[1][2])
  check("words with no list: not one", MS.parse("hello there") == nil and MS.parse("a^b") == nil and MS.parse("") == nil)
  MS.clear()
  MS.open()
  local box = _G.MarginToolsShopPaste
  box.edit:SetText('X^"Rough Stone";;;;;;;;;;;;;46')
  MS.addFromBox()
  check("Auctionator: pasted in the box, on the list", MS.list() and MS.list().buy[1][1] == 2835 and MS.list().buy[1][2] == 46)
  local r = MarginShare.read('X^"Rough Stone";;;;;;;;;;;;;46')
  check("Auctionator: the search box and Share read it too", r and r.kind == "list" and r.n == 1 and #MarginHome.search('X^"Rough Stone";;;;;;;;;;;;;46') == 1)
  MS.clear()
  MarginItems.names = own
end
done()
