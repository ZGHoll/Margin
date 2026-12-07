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
done()
