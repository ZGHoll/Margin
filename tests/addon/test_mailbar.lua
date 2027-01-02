-- The mailbox bar (12/10/2026): no button of its own (the game's Open All opens the mail), sold and gold on the left,
-- bought and returned on the right, as wide as the mailbox you see (Open All sits in its middle).
dofile((arg[0]:match("^(.*)/") or ".") .. "/setup.lua")
fireAll("PLAYER_LOGIN")
local MM = MarginMail

MailFrame = CreateFrame("Frame") MailFrame:Show()
-- the window's frame is 430 wide, but its art (Open All in the middle) is 405: the bar takes the art's width
rawset(MailFrame, "GetRect", function() return 12, 300, 430, 420 end)
rawset(MailFrame, "GetLeft", function() return 12 end)
rawset(MailFrame, "GetBottom", function() return 300 end)
rawset(MailFrame, "GetWidth", function() return 430 end)
OpenAllMail = CreateFrame("Button") OpenAllMail:Show()
rawset(OpenAllMail, "GetCenter", function() return 214.5, 330 end)

local MAIL
local function mails(list) MAIL = list end
GetInboxNumItems = function() return #MAIL end
GetInboxHeaderInfo = function(i) local m = MAIL[i] return nil, nil, m.sender, m.subject or "", m.money, 0, 30, m.items, m.read end
GetInboxInvoiceInfo = function(i) return MAIL[i].invoice end

mails({
  { sender = "Horde Auction House", subject = "Auction successful: Runecloth (4)", money = 1980, items = 0, read = true },
  { sender = "Horde Auction House", subject = "Auction successful: Star Belt", money = 3000, items = 0, read = true },
  { sender = "Horde Auction House", subject = "Auction won: Felcloth", money = 0, items = 1 },
  { sender = "Horde Auction House", subject = "Auction expired: Robe", money = 0, items = 1 },
  { sender = "Suln", subject = "hi", money = 500, items = 0 },
})
fireAll("MAIL_SHOW")
local b = MarginToolsMailBar
check("bar shows", b and b.shown)
local wide = 90
for _, t in ipairs({ b.text, b.right }) do rawset(t, "GetStringWidth", function() return wide end) end
MM.refresh()
check("no button of its own", rawget(b, "go") == nil)
check("left: sold and gold", tostring(b.text.text):find("2 sold", 1, true) and tostring(b.text.text):find("+", 1, true) and tostring(b.text.text):find("49", 1, true)
  and not tostring(b.text.text):find("so far", 1, true), b.text.text)
check("right: bought, then returned", tostring(b.right.text):find("1 bought", 1, true) and tostring(b.right.text):find("1 came back", 1, true)
  and tostring(b.right.text):find("bought") < tostring(b.right.text):find("came back"), b.right.text)
wide = 150 MM.refresh()
check("too little room beside the button: what came back stays", not tostring(b.right.text):find("bought", 1, true) and tostring(b.right.text):find("1 came back", 1, true) ~= nil, b.right.text)
wide = 90
check("as wide as the mailbox's art, not its wider frame", math.abs((b:GetWidth() or 0) - 405) < 1, b:GetWidth())

-- Forever: an unread sale shows no gold yet; it still counts, and the gold reads "so far"
mails({
  { sender = "Horde Auction House", subject = "Auction successful: Runecloth (4)", money = 1980, items = 0, read = true },
  { sender = "Horde Auction House", subject = "Auction successful: Star Belt", money = 0, items = 0 },
})
MM.refresh()
local s = MM.summary()
check("unread sale counted", s.sold == 2 and s.unopened == 1 and s.total == 2, s.sold .. "/" .. s.unopened)
check("gold says so far", tostring(b.text.text):find("so far", 1, true) ~= nil, b.text.text)
-- a read sale with nothing left was already collected: not counted
mails({ { sender = "Horde Auction House", subject = "Auction successful: Star Belt", money = 0, items = 0, read = true } })
check("an emptied sale isn't counted", MM.summary().total == 0)
-- only returns: nothing on the left, returns on the right
mails({ { sender = "Horde Auction House", subject = "Auction expired: Robe", money = 0, items = 1 } })
MM.refresh()
check("only returns: left empty, right says it", tostring(b.text.text) == "" and tostring(b.right.text):find("1 came back", 1, true), tostring(b.text.text) .. "|" .. tostring(b.right.text))
-- no Open All on screen: the bar still shows, following the window's own edges
OpenAllMail:Hide()
MM.refresh()
check("without Open All: still shown", b.shown)
done()
