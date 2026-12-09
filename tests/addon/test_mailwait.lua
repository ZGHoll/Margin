-- Auction mail on its way (1.7.17): counted from the game's chat lines, set to what's really there at the mailbox.
dofile((arg[0]:match("^(.*)/") or ".") .. "/setup.lua")
fireAll("PLAYER_LOGIN")
ERR_AUCTION_WON_S = "You won an auction for %s"
ERR_AUCTION_SOLD_S = "A buyer has been found for your auction of %s."
ERR_AUCTION_EXPIRED_S = "Your auction of %s has expired."
local MM = MarginMail
check("nothing waiting at first", (MM.waiting()) == 0)
fireAll("CHAT_MSG_SYSTEM", "You won an auction for Bolt of Mageweave")
fireAll("CHAT_MSG_SYSTEM", "You won an auction for Bolt of Mageweave")
fireAll("CHAT_MSG_SYSTEM", "A buyer has been found for your auction of Runecloth (20).")
fireAll("CHAT_MSG_SYSTEM", "You have learned a new spell.")
local n, w = MM.waiting()
check("two won, one sold", n == 3 and w.won == 2 and w.sold == 1, n)
check("the line reads well", MarginMinimap.mailText(n, w):find("3 auction mails waiting %(2 won, 1 sold%)") ~= nil, MarginMinimap.mailText(n, w))
-- a purchase the game doesn't announce: counted once, after a moment
GT = GT + 10
fireAll("COMMODITY_PURCHASE_SUCCEEDED")
local before = (MM.waiting())
GT = GT + 1
fireAll("COMMODITY_PURCHASE_SUCCEEDED")
fireAll("CHAT_MSG_SYSTEM", "You won an auction for Silk Cloth")
check("announced purchase counts once", (MM.waiting()) - before <= 2, (MM.waiting()) - before)
check("a quiet purchase counts too", before == 4, before)
-- at the mailbox: what's really there
MailFrame = CreateFrame("Frame") MailFrame:Show()
MAIL = { { sender = "Horde Auction House", subject = "Auction won: Bolt of Mageweave", money = 0, items = 1 } }
GetInboxNumItems = function() return #MAIL end
GetInboxHeaderInfo = function(i) local m = MAIL[i] return nil, nil, m.sender, m.subject, m.money, 0, 30, m.items end
GetInboxInvoiceInfo = function() return nil end
fireAll("MAIL_INBOX_UPDATE")
n, w = MM.waiting()
check("mailbox sets the real count", n == 1 and w.won == 1 and w.sold == 0, n)
MAIL = {}
fireAll("MAIL_INBOX_UPDATE")
check("collected: nothing waiting", (MM.waiting()) == 0)
-- gold on the way: a sale of something Margin saw you list, its price after the 5% cut, cleared once it has arrived
MailFrame:Hide()
MarginGold.db().mailWaiting = nil   -- start clean (the sale above was noted too)
MM.noteOwned({ { name = "Lionheart Helm", commodity = false, auctions = { { id = 7, each = 5000000, qty = 1 } } },
  { name = "Runecloth", commodity = true, auctions = { { id = 8, each = 9000, qty = 20 } } } }, {})
fireAll("CHAT_MSG_SYSTEM", "A buyer has been found for your auction of Lionheart Helm.")
local gold, n, unknown, nextIn = MM.onWay()
check("helm: 500g less 5%", gold == 4750000 and n == 1 and unknown == 0, gold)
check("due in about an hour", nextIn and nextIn > 3500 and nextIn <= 3600, nextIn)
fireAll("CHAT_MSG_SYSTEM", "A buyer has been found for your auction of Runecloth.")
gold, n, unknown = MM.onWay()
check("cloth: part of a stack may sell, so no guess", gold == 4750000 and n == 2 and unknown == 1, unknown)
-- the auction house lists the sold cloth with its amount: exact now
MM.noteOwned({}, { { id = 8, item = 14047, name = "Runecloth", qty = 5, buyout = 45000 } })
gold, n, unknown = MM.onWay()
check("sold auction listed: exact amount", unknown == 0 and gold == 4750000 + math.floor(45000 * 0.95), gold)
-- on the home screen
MarginHome.toggle()
local T = MarginHome.tiles()
local seen = false
for i = 1, 4 do if tostring(T.auctions.lines[i].text):find("on the way") then seen = T.auctions.lines[i].text end end
check("home tile: gold on the way", seen and seen:find("next due in") ~= nil, seen)
-- an hour later, at the mailbox: arrived, cleared
NOW = NOW + 3700
fireAll("MAIL_SHOW")
check("arrived: nothing on the way", select(2, MM.onWay()) == 0)
-- 8 Dec: a sale's item is kept by id, so its real name shows even when it wasn't loaded at the time ("Item 12345")
do
  local w = MarginScannerDB and MM.onWay
  MM.noteOwned({}, { { id = 21, item = 99901, name = "Item 99901", qty = 1, buyout = 10000 } })
  local list = select(5, MM.onWay())
  local o
  for _, x in ipairs(list) do if x.auction == 21 then o = x end end
  check("sold auction keeps its item id", o and o.item == 99901, o and o.item)
  local asked
  local oldReq = C_Item.RequestLoadItemDataByID
  C_Item.RequestLoadItemDataByID = function(id) asked = id end
  local id, name = MM.itemOf(o)
  check("name not loaded yet: asked for, nothing made up", id == 99901 and name == nil and asked == 99901, tostring(name))
  NAMES[99901] = "Lionheart Helm"
  id, name = MM.itemOf(o)
  check("loaded: the real name", name == "Lionheart Helm", name)
  check("and the saved name is put right", o.name == "Lionheart Helm", o.name)
  -- an old sale saved before this (name only "Item 12345"): its id is read from the name
  NAMES[12345] = "Thorium Bar"
  local _, old = MM.itemOf({ name = "Item 12345" })
  check("an old \"Item 12345\" shows its real name", old == "Thorium Bar", old)
  -- "a buyer has been found": the listing's item id goes with the sale
  MM.noteOwned({ { id = 4338, name = "Mageweave Cloth", commodity = true, auctions = { { id = 30, each = 100, qty = 20 } } } }, {})
  MM.noteSale("Mageweave Cloth")
  list = select(5, MM.onWay())
  check("sale from chat keeps its item id", list[#list].item == 4338, list[#list].item)
  C_Item.RequestLoadItemDataByID = oldReq
end
-- the hover on the home screen's Your auctions tile: mailbox now, then each sale with its real name
do
  MarginHome.toggle()
  local t = MarginHome.tiles() and MarginHome.tiles().auctions
  if t and MarginHome.refresh then pcall(MarginHome.refresh) end
  local lines = {}
  local add, dbl = GameTooltip.AddLine, GameTooltip.AddDoubleLine
  GameTooltip.AddLine = function(_, x) lines[#lines + 1] = tostring(x) end
  GameTooltip.AddDoubleLine = function(_, a) lines[#lines + 1] = tostring(a) end
  local enter = t and ((rawget(t, "scripts") or {}).OnEnter)
  local ok, err = true, nil
  if enter then ok, err = pcall(enter, t) end
  GameTooltip.AddLine, GameTooltip.AddDoubleLine = add, dbl
  local all = table.concat(lines, "\n")
  check("hover runs", enter ~= nil and ok, err)
  check("hover names items, no bare ids", all:find("Lionheart Helm", 1, true) ~= nil and not all:find("Item 99901", 1, true), all)
end
done()
