-- 1.6.0: undercut check (Auctions tab), Collect all at the mailbox, Ready to craft in the profession window.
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
check("finds the undercut", #u == 1 and u[1].id == 2770 and u[1].cheapest == 900 and u[1].newPrice == 899, #u)
MarginAuction.refresh()
check("panel shows it", PANEL.under.shown and tostring(PANEL.under.label.text):find("1 OF 2 UNDERCUT") ~= nil, PANEL.under.label.text)
check("Cancel button names it", tostring(PANEL.underGo.text.text):find("Cancel") ~= nil and PANEL.underGo.shown, PANEL.underGo.text.text)
PANEL.underGo.scripts.OnClick(PANEL.underGo)
check("Cancel cancels that auction", cancelled[1] == 11, cancelled[1])
check("then nothing left undercut", #MU.undercuts() == 0)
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
MM.collect()
check("collects auction mail only", #MAIL == 1 and MAIL[1].sender == "Steffanie", #MAIL)
check("says how much", tostring(CHAT[#CHAT]):find("collected 3 auction mails") ~= nil, CHAT[#CHAT])
MAIL = { { sender = "Auction House", money = 0, items = 1 } }
C_Container.GetContainerNumFreeSlots = function() return 0 end
MM.collect()
check("stops when bags are full", #MAIL == 1 and tostring(CHAT[#CHAT]):find("bags are full") ~= nil, CHAT[#CHAT])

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
BAG[4326] = 3   -- crafted all three
MarginProfession.redraw("modern")
check("clears once crafted", #MS.crafts() == 0 and not box.shown)
MS.clear()
check("Clear list drops the crafts too", #MS.crafts() == 0)
-- nothing listed (all sold): the panel's redraws mustn't ask the game for your auctions again and again
local asked = 0
C_AuctionHouse.QueryOwnedAuctions = function() asked = asked + 1 end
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

-- a slow server: the mail only goes once the game says so; its gold is counted once
local realAfter = C_Timer.After
local later = {}
C_Timer.After = function(_, f) later[#later + 1] = f end
MAIL = { { sender = "Horde Auction House", subject = "Auction successful: Runecloth (4)", money = 1980, items = 0 } }
local taken = 0
TakeInboxMoney = function() taken = taken + 1 end   -- the server hasn't answered yet
CHAT = {}
MarginMail.collect()
GT = GT + 1 fireAll("MAIL_INBOX_UPDATE")             -- an update that isn't the answer yet
check("doesn't take the same mail again while waiting", taken == 1, taken)
table.remove(MAIL, 1)                               -- the server answers
GT = GT + 1 fireAll("MAIL_INBOX_UPDATE")
local line = tostring(CHAT[#CHAT])
check("gold counted once", line:find("collected 1 auction mail") ~= nil and line:find("19") ~= nil, line)

-- the update event comes late (Forever): a quick look a tenth of a second later moves on without it
MAIL = { { sender = "Horde Auction House", subject = "Auction successful: Runecloth (4)", money = 1980, items = 0 },
  { sender = "Horde Auction House", subject = "Auction successful: Silk Cloth (2)", money = 500, items = 0 } }
local quick = {}
C_Timer.After = function(d, fn) if d <= 0.2 then quick[#quick + 1] = fn end end   -- only short waits run
taken = 0
TakeInboxMoney = function(i) taken = taken + 1 table.remove(MAIL, i) end   -- comes out, but no event
MarginMail.collect()
check("first mail taken", taken == 1, taken)
GT = GT + 0.1
local f = table.remove(quick, 1)
while f do f() f = table.remove(quick, 1) end
C_Timer.After = function(_, fn) later[#later + 1] = fn end
check("no event needed: both taken quickly", taken == 2 and #MAIL == 0 and not MarginMail.collecting(), taken)
-- a mail that won't come out (a unique item you already carry): two tries, then left alone
MAIL = { { sender = "Horde Auction House", subject = "Auction won: Unique Thing", money = 0, items = 1 } }
local loots = 0
C_Container.GetContainerNumFreeSlots = function() return 10, 0 end
AutoLootMailItem = function() loots = loots + 1 end   -- refused every time
later = {}
MarginMail.collect()
for _ = 1, 6 do GT = GT + 3 local f = table.remove(later, 1) if f then f() end end
check("stuck mail: tried twice, then skipped", loots == 2, loots)
check("and the run ends", not MarginMail.collecting())
C_Timer.After = realAfter
done()
