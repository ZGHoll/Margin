-- Undercut, back up in three clicks (12/29/2026): Cancel, "Take them" at the mailbox (your own auctions that came back,
-- nothing else), and they're first on Sell until they're posted.
dofile((arg[0]:match("^(.*)/") or ".") .. "/setup.lua")
fireAll("PLAYER_LOGIN")
local MM, SQ, MA = MarginMail, MarginSellQueue, MarginAuction
MailFrame = CreateFrame("Frame") MailFrame:Show()
rawset(MailFrame, "GetRect", function() return 12, 300, 430, 420 end)
rawset(MailFrame, "GetLeft", function() return 12 end)
rawset(MailFrame, "GetBottom", function() return 300 end)

local MAIL, TOOK, FREE, STUCK, OPENED = {}, {}, 5, {}, {}
GetInboxNumItems = function() return #MAIL end
GetInboxHeaderInfo = function(i) local m = MAIL[i] return nil, nil, m.sender, m.subject or "", m.money or 0, 0, 30, m.items or 0, m.read end
GetInboxInvoiceInfo = function(i) return MAIL[i].invoice end
GetInboxItem = function(i, a) return a == 1 and MAIL[i] and (MAIL[i].items or 0) > 0 and "x" or nil end
GetInboxItemLink = function(i, a) return a == 1 and MAIL[i] and (MAIL[i].items or 0) > 0 and MAIL[i].link or nil end
GetInboxText = function(i) OPENED[#OPENED + 1] = MAIL[i].subject MAIL[i].read = true if MAIL[i].hidden then MAIL[i].items = 1 end end
TakeInboxItem = function(i) TOOK[#TOOK + 1] = MAIL[i].subject if not STUCK[MAIL[i].subject] then table.remove(MAIL, i) FREE = FREE - 1 end end
ATTACHMENTS_MAX_RECEIVE = 12
C_Container = { GetContainerNumFreeSlots = function(bag) return bag == 0 and FREE or 0 end, GetContainerNumSlots = function() return 0 end }
local AHOUSE = "Horde Auction House"
local function link(id) return "|cffffffff|Hitem:" .. id .. "::::::::|h[x]|h|r" end
local function box()
  TOOK, STUCK, OPENED, FREE = {}, {}, {}, 5
  MAIL = {
    { sender = AHOUSE, subject = "Auction successful: Runecloth", money = 1980, read = true },
    { sender = AHOUSE, subject = "Auction cancelled: Black Lotus", items = 1, link = link(13468) },
    { sender = AHOUSE, subject = "Auction won: Felcloth", items = 1, link = link(14256) },
    { sender = AHOUSE, subject = "Outbid on Dreamfoil", money = 500, read = true },
    { sender = "Lina", subject = "for you", items = 1, link = link(2589) },
    { sender = AHOUSE, subject = "Auction expired: Mooncloth", hidden = true, link = link(14342) },
  }
end
box()
fireAll("MAIL_SHOW")
local b = MarginToolsMailBar
local function text(f) return (tostring(f.text):gsub("|T[^|]*|t", ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
local s = MM.summary()
check("two came back, one of them not opened yet; the outbid gold isn't one", s.back == 2 and s.returned == 3, s.back .. "/" .. s.returned)
check("the button is there", b.take.shown and b.takeWord == "Take them", b.takeWord)
b.take.scripts.OnClick(b.take)
check("takes just those two, the last one first", #TOOK == 2 and TOOK[1] == "Auction expired: Mooncloth" and TOOK[2] == "Auction cancelled: Black Lotus", table.concat(TOOK, ", "))
check("opened only the one that needed it", #OPENED == 1, #OPENED)
check("sales, purchases and other people's mail stay", #MAIL == 4)
check("done: the button goes", not MM.taking() and b.take.shown == false and b.hasTake == false)
check("both are marked to go back up", MM.again(13468) and MM.again(14342) and not MM.again(14256) and not MM.again(2589))

-- bags full: stops and says so
box() FREE = 1 MM.takeBack()
check("bags full: takes what fits and says so", #TOOK == 1 and not MM.taking() and text(b.right):find("Your bags are full", 1, true), text(b.right))
-- one the server never answers for: a few tries, then on to the other
box() STUCK["Auction expired: Mooncloth"] = true MM.takeBack()
local tries, other = 0, false
for _, t in ipairs(TOOK) do if t:find("Mooncloth") then tries = tries + 1 else other = t:find("Black Lotus") ~= nil end end
check("one that won't come: a few tries, the other still taken", tries == 4 and other and not MM.taking(), tries)
-- closing the mailbox in the middle stops it
box()
local after, held = C_Timer.After, nil
C_Timer.After = function(_, fn) held = fn end
MM.takeBack()
check("while it goes: dimmed, a second click does nothing", MM.taking() and b.takeWord == "Taking...", b.takeWord)
local n = #TOOK MM.takeBack() check("...", #TOOK == n)
MailFrame:Hide() fireAll("MAIL_CLOSED")
C_Timer.After = after
if held then held() end
check("mailbox closed: it stops", not MM.taking() and #TOOK == n, #TOOK)
MailFrame:Show()

-- first on Sell, marked, until posted
local list = { { id = 1, value = 900 }, { id = 2, value = 800 }, { id = 3, value = 700 }, { id = 4, value = 600 } }
local keep = MA.bagList
MA.bagList = function() local t = {} for i, e in ipairs(list) do t[i] = e end return t end
local function order() local t = {} for _, e in ipairs(SQ.queue()) do t[#t + 1] = e.id .. (e.again and "*" or "") end return table.concat(t, " ") end
check("nothing marked: most gold first, as always", order() == "1 2 3 4", order())
MM.markAgain(4) MM.markAgain(2)
check("what came back goes first, most gold first among them", order() == "2* 4* 1 3", order())
MM.markAgain(2, false)
check("posted: back to normal", order() == "4* 1 2 3", order())
NOW = NOW + 2 * 86400 + 5
check("two days later it's an ordinary item again", order() == "1 2 3 4", order())
MA.bagList = keep

-- another character's aren't yours
MM.markAgain(77)
local un = UnitName UnitName = function() return "Bram" end
check("each character has its own", not MM.again(77))
UnitName = un
check("...", MM.again(77))
-- three of the same that came back: one click takes them all (12/29/2026)
box()
MAIL = {}
for i = 1, 3 do MAIL[i] = { sender = AHOUSE, subject = "Auction expired: Potent Belt", hidden = true, link = link(55) } end
MM.takeBack()
check("three mails that look the same, all taken", #MAIL == 0 and #TOOK == 3 and not MM.taking(), #MAIL)
done()
