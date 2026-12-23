-- 1.6.0: undercut check (Auctions tab), the mailbox bar (its Collect all was removed 12/10/2026), Ready to craft in the profession window.
dofile((arg[0]:match("^(.*)/") or ".") .. "/setup.lua")
MarginScannerDB.gold.house = "1:113"
local MU, MM, MS = MarginUndercut, MarginMail, MarginShop

-- ---- undercut check
AUCTIONS = CreateFrame("Frame")
AuctionHouseFrame.AuctionsFrame = AUCTIONS
AUCTIONS:Show()
SELL:Hide()
local owned = {
  { auctionID = 11, itemKey = { itemID = 2770 }, status = 0, quantity = 20, buyoutAmount = 1200 },   -- Copper Ore at 12s each
  { auctionID = 12, itemKey = { itemID = 2589 }, status = 0, quantity = 10, buyoutAmount = 40 },     -- Linen at 40c each
  { auctionID = 13, itemKey = { itemID = 2592 }, status = 1, quantity = 5, buyoutAmount = 90 },      -- sold
}
C_AuctionHouse.GetNumOwnedAuctions = function() return #owned end
C_AuctionHouse.GetOwnedAuctionInfo = function(i) return owned[i] end
C_AuctionHouse.QueryOwnedAuctions = function() end
local cancelled = {}
C_AuctionHouse.CancelAuction = function(id) cancelled[#cancelled + 1] = id end
MarginShop.isCommodity = function() return true end
LISTINGS[2770] = { { unitPrice = 900, quantity = 50, numOwnerItems = 0 } }          -- someone at 9s: undercut
LISTINGS[2589] = { { unitPrice = 40, quantity = 10, numOwnerItems = 1 } }           -- yours is cheapest
fireAll("OWNED_AUCTIONS_UPDATED")
check("reads your auctions (sold ones apart)", #MU.state.order == 2 and MU.state.sold == 1, #MU.state.order)
check("looks items up one at a time", SEARCHES[#SEARCHES] == 2770, SEARCHES[#SEARCHES])
fireAll("COMMODITY_SEARCH_RESULTS_UPDATED", 2770)
check("then the next", SEARCHES[#SEARCHES] == 2589, SEARCHES[#SEARCHES])
fireAll("COMMODITY_SEARCH_RESULTS_UPDATED", 2589)
local u = MU.undercuts()
check("the Auctions tab is orange while one is undercut", #u > 0 and select(2, MarginAuction.tabInfo("auctions")):find("ff9040", 1, true) ~= nil)
check("finds the undercut", #u == 1 and u[1].id == 2770 and u[1].cheapest == 900 and u[1].newPrice == 899, #u)
MarginAuction.refresh()
check("panel shows it", PANEL.under.shown and tostring(PANEL.under.label.text):find("1 OF 2 UNDERCUT") ~= nil, PANEL.under.label.text)
check("Cancel button names it", tostring(PANEL.underGo.text.text):find("Cancel") ~= nil and PANEL.underGo.shown, PANEL.underGo.text.text)
-- Cancel and Keep: a fixed row under the heading, above the list, inside the panel (Zach, 12/21/2026)
local go, keep = PANEL.underGo, PANEL.underSkip
local moved = 0
for _, b in ipairs({ go, keep }) do
  local real = b.SetPoint
  b.SetPoint = function(...) moved = moved + 1 return real(...) end
end
local kp = rawget(keep, "point")
check("Keep sits inside the right edge", kp[1] == "TOPRIGHT" and kp[2] == PANEL.under and kp[4] == -12 and kp[5] == -28)
local gp = rawget(go, "point")
check("Cancel's point sits in Keep's notch", gp[1] == "RIGHT" and gp[2] == keep and gp[3] == "LEFT" and gp[4] == 5)
local bp = rawget(PANEL.under.body, "point")
check("the list is below the buttons", bp[2] == PANEL.under.label and bp[5] == -42, bp[5])
go.scripts.OnSizeChanged(go, 180)
check("a long name is cut to the button", rawget(go.text, "_w") == 164, rawget(go.text, "_w"))
MU.state.order[1].name = "Greater Eternal Essence of the Longest Name"
MarginAuction.redraw()
check("another item: the label changes, the buttons don't move", tostring(go.text:GetText()):find("Longest") and moved == 0, moved)
check("each row fits: no new price", not tostring(PANEL.under.body.text):find("new price", 1, true))
PANEL.underGo.scripts.OnClick(PANEL.underGo)
check("Cancel cancels that auction", cancelled[1] == 11, cancelled[1])
check("then nothing left undercut", #MU.undercuts() == 0)
check("checked but none undercut: the Auctions tab is plain", select(2, MU.counts()) > 0 and select(2, MarginAuction.tabInfo("auctions")) == "Auctions", select(2, MarginAuction.tabInfo("auctions")))
MarginScannerDB.gold.undercut = false
MarginAuction.refresh()
check("switch off hides it", not PANEL.under.shown)
MarginScannerDB.gold.undercut = nil
AUCTIONS:Hide()

-- ---- mailbox
MailFrame = CreateFrame("Frame") MailFrame:Show()
local MAIL = {
  { sender = "Auction House", money = 8420, items = 0, invoice = "seller" },
  { sender = "Auction House", money = 0, items = 1, invoice = "buyer" },
  { sender = "Auction House", money = 0, items = 1 },                    -- expired
  { sender = "Steffanie", money = 500, items = 0 },                      -- personal: left alone
}
GetInboxNumItems = function() return #MAIL end
GetInboxHeaderInfo = function(i) local m = MAIL[i] return nil, nil, m.sender, "", m.money, 0, 30, m.items end
GetInboxInvoiceInfo = function(i) return MAIL[i].invoice end
TakeInboxMoney = function(i) MAIL[i].money = 0 if MAIL[i].items == 0 then table.remove(MAIL, i) end end
AutoLootMailItem = function(i) table.remove(MAIL, i) end
C_Container = C_Container or {}
C_Container.GetContainerNumFreeSlots = function() return 10 end
local s = MM.summary()
check("mail summary", s.total == 3 and s.sold == 1 and s.gold == 8420 and s.bought == 1 and s.returned == 1, s.total)
fireAll("MAIL_SHOW")
check("bar shows", MarginToolsMailBar and MarginToolsMailBar.shown)

-- ---- ready to craft
MS.clear()
MS.addTable({ make = { { 4326, 3 } }, buy = { { 4305, 12 } } })
check("crafts queued from the list", #MS.crafts() == 1 and MS.crafts()[1].n == 3)
MS.clear(true)
check("kept when the bought list clears itself", #MS.crafts() == 1)
ProfessionsFrame = CreateFrame("Frame"); ProfessionsFrame:Show()
ProfessionsFrame.CraftingPage = { SchematicForm = { GetRecipeInfo = function() return { recipeID = 3862, name = "Long Silken Cloak" } end } }
Enum = Enum or {}; Enum.CraftingReagentType = { Basic = 1 }
local BAG = { [4305] = 12, [4326] = 0 }
MS.have = function(id) return BAG[id] or 0 end
C_TradeSkillUI = {
  GetAllRecipeIDs = function() return { 3862 } end,
  GetRecipeInfo = function(rid) return { recipeID = rid, name = "Long Silken Cloak", learned = true } end,
  GetRecipeSchematic = function() return { outputItemID = 4326, quantityMin = 1, reagentSlotSchematics = {
    { reagentType = 1, quantityRequired = 4, reagents = { { itemID = 4305 } } } } } end }
fireAll("ADDON_LOADED", "Blizzard_Professions")
fireAll("TRADE_SKILL_LIST_UPDATE")
MarginProfession.redraw("modern")
local box
for _, f in ipairs(FRAMES) do if rawget(f, "craftId") then box = f end end
check("Ready to craft shows", box and box.shown and tostring(box.name.text):find("Long Silken Cloak") ~= nil, box and box.name.text)
check("as many as the materials allow", box and tostring(box.name.text):find("3") ~= nil, box and box.name.text)
-- 8 Dec: Show also puts how many you can make in the game's count box (one click on Create All / Create)
local setTo
ProfessionsFrame.CraftingPage.CreateMultipleInputBox = { SetValue = function(_, n) setTo = n end }
ProfessionsFrame.CraftingPage.RecipeList = { SelectRecipe = function() end }
if box then box.show.scripts.OnClick(box.show) end
check("Show fills the craft count", setTo == 3, setTo)
-- 8 Dec: Craft all now crafts as many as the box says, from the click, and opens the timer
do
  local crafted
  C_TradeSkillUI.CraftRecipe = function(rid, n) crafted = rid .. "x" .. n end
  UnitCastingInfo = function() return nil end
  box.craft.scripts.OnClick(box.craft)
  check("Craft all now: crafts all 3", crafted == "3862x3", crafted)
  check("and the timer opens", MarginToolsCraftTime and MarginToolsCraftTime.shown, MarginToolsCraftTime and tostring(MarginToolsCraftTime.shown))
  -- one craft: the timer opens all the same (normally only for two or more), and in Quiet mode too (you asked)
  MarginGold.db().quiet = true
  if MarginToolsCraftTime then MarginToolsCraftTime:Hide() end
  MarginProfession.craftAll("modern", { rid = 3862, name = "Long Silken Cloak", can = 1 })
  check("one craft: timer opens anyway", MarginToolsCraftTime and MarginToolsCraftTime.shown)
  MarginGold.db().quiet = nil
end
BAG[4326] = 3   -- crafted all three
MarginProfession.redraw("modern")
check("clears once crafted", #MS.crafts() == 0 and not box.shown)
MS.clear()
check("Clear list drops the crafts too", #MS.crafts() == 0)
-- nothing listed (all sold): the panel's redraws mustn't ask the game for your auctions again and again
local asked = 0
C_AuctionHouse.QueryOwnedAuctions = function() asked = asked + 1 end
do   -- 12/23/2026: the game says "auction canceled" after every purchase; your auctions are only asked for on their tab
  local up = AUCTIONS:IsShown()
  AUCTIONS:Hide() MarginUndercut.state.checkedAt = GetTime() asked = 0
  fireAll("AUCTION_CANCELED", 0)
  check("away from the Auctions tab: not asked for", asked == 0, asked)
  check("but as soon as you're there", MarginUndercut.state.checkedAt == 0)
  AUCTIONS:Show()
  MarginHouse.clicked = nil
  fireAll("AUCTION_CANCELED", 7)
  check("on the Auctions tab: asked right away", asked >= 1, asked)
  -- while you're clicking (posts, purchases, cancels) nothing of it goes out; it catches up 3 seconds after the last one
  local gt, t, MU, sent = GetTime, GetTime() + 500, MarginUndercut, 0
  local search = C_AuctionHouse.SendSearchQuery
  GetTime = function() return t end
  C_AuctionHouse.SendSearchQuery = function() sent = sent + 1 end
  asked, MarginHouse.clicked = 0, t
  for _ = 1, 3 do fireAll("AUCTION_CANCELED", 7) t = t + 0.9 MarginHouse.clicked = t MU.check() end
  check("clicking away: your auctions aren't asked for", asked == 0, asked)
  t = t + 2.9 MU.check()
  check("not yet at 2.9 seconds", asked == 0, asked)
  t = t + 0.2 MU.check() MU.check()
  check("asked once when you've stopped", asked == 1, asked)
  local q, ch = MU.state.queue, MU.state.checking
  MU.state.queue, MU.state.checking = { { id = 2589, key = { itemID = 2589 } } }, nil
  MarginHouse.clicked = t MU.step()
  check("clicking: no price lookup for your auctions either", sent == 0 and #MU.state.queue == 1, sent)
  t = t + 3.1 MU.check()
  check("the lookup goes on once you've stopped", sent == 1 and #MU.state.queue == 0, sent)
  MU.state.queue, MU.state.checking = q, ch
  C_AuctionHouse.SendSearchQuery, GetTime, MarginHouse.clicked = search, gt, nil
  if not up then AUCTIONS:Hide() end
  asked = 0
end
MarginUndercut.state.checkedAt = 0
MarginUndercut.state.order = {}
for _ = 1, 30 do MarginUndercut.check() end
check("owned auctions asked once, not on every redraw", asked == 1, asked)
MarginUndercut.check(true)
check("a cancel still asks again at once", asked == 2, asked)
-- Forever: the houses send as "Horde Auction House" and the invoice isn't filled in until a mail is looked at
MAIL = {
  { sender = "Horde Auction House", money = 1980, items = 0 },     -- Auction successful: Runecloth (4)
  { sender = "Horde Auction House", money = 0, items = 1 },        -- expired or bought
  { sender = "Suln", money = 0, items = 1 },                       -- personal mail: left alone
}
local fs = MarginMail.summary()
check("Forever house mail counts: 1 sold, 1 back", fs.sold == 1 and fs.gold == 1980 and fs.returned == 1 and fs.total == 2,
  fs.sold .. "/" .. fs.gold .. "/" .. fs.returned .. "/" .. fs.total)
-- Forever subjects: outbid refunds and expired auctions are back, not sales
MAIL = {
  { sender = "Horde Auction House", subject = "Auction successful: Runecloth (4)", money = 1980, items = 0 },
  { sender = "Horde Auction House", subject = "Outbid on Black Lotus", money = 5000, items = 0 },
  { sender = "Horde Auction House", subject = "Auction won: Mooncloth", money = 0, items = 1 },
}
GetInboxHeaderInfo = function(i) local m = MAIL[i] return nil, nil, m.sender, m.subject or "", m.money, 0, 30, m.items end
GetInboxInvoiceInfo = function() return nil end
local fs2 = MarginMail.summary()
check("outbid refund isn't a sale; won is bought", fs2.sold == 1 and fs2.gold == 1980 and fs2.returned == 1 and fs2.bought == 1,
  fs2.sold .. "/" .. fs2.gold .. "/" .. fs2.returned .. "/" .. fs2.bought)

done()
