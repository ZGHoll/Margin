-- Your auction sales from mail (12/09/2026, testing for 1.9): noted when the gold is taken, once per mail, only
-- with "Share with Margin" on, and carried in the upload code as s=time,ruleset,market,item,qty,each/...
dofile((arg[0]:match("^(.*)/") or ".") .. "/setup.lua")
fireAll("PLAYER_LOGIN")
local MM = MarginMail
local d = MarginGold.db()
d.house = "1:113"
local INV = {}
MAIL = {
  { sender = "Horde Auction House", subject = "Auction successful: Crimson Silk Robe", money = 57000, items = 0 },
  { sender = "Blackwater Auction House", subject = "Auction successful: Bolt of Silk Cloth (20)", money = 1700, items = 0 },
  { sender = "Horde Auction House", subject = "Auction expired: Star Belt", money = 0, items = 1 },
  { sender = "Some Player", subject = "Auction successful: not really", money = 100, items = 0 },
}
GetInboxNumItems = function() return #MAIL end
GetInboxHeaderInfo = function(i) local m = MAIL[i] return nil, nil, m.sender, m.subject, m.money, 0, 30, m.items, true end
GetInboxInvoiceInfo = function(i) local v = INV[i] if not v then return nil end return "seller", v[1], nil, v[2], v[2], 0, 0, 0, 0, v[3] end
GetItemInfoInstant = nil   -- (Forever has only C_Item's: every sale went by its name until 12/29/2026)
C_Item.GetItemInfoInstant = function(name) if name == "Crimson Silk Robe" then return 7058 end return nil end

-- with the invoice (item, price, how many), the id known
INV[1] = { "Crimson Silk Robe", 60000, 1 }
local line = MM.saleOf(1)
check("a sale with its invoice", line and line:match("^%d+,1,H,7058,1,60000$") ~= nil, line)
-- no invoice: from the subject, the count in brackets; the name while the id isn't known; Blackwater's market
local l2 = MM.saleOf(2)
check("a sale from its subject", l2 and l2:match("^%d+,1,B,Bolt of Silk Cloth,20,0$") ~= nil, l2)
check("an expired auction isn't a sale", MM.saleOf(3) == nil)
check("mail from a player isn't a sale", MM.saleOf(4) == nil)
-- Classic's invoice: item name and price but no count; the subject's "(20)" gives it
INV[2] = { "Bolt of Silk Cloth", 1800, nil }
local l3 = MM.saleOf(2)
check("invoice without a count: the subject's count", l3 and l3:match(",B,Bolt of Silk Cloth,20,90$") ~= nil, l3)
INV[2] = nil

-- recorded once per mail, however often its gold is taken
d.sales = nil
MM.recordSale(1) MM.recordSale(1) MM.recordSale(2)
check("two sales noted, the first once", type(d.sales) == "table" and #d.sales == 2, d.sales and #d.sales)
-- older than 30 days drop off; odd saved lines aren't sent
d.sales[#d.sales + 1] = "100,1,H,7058,1,1"
d.sales[#d.sales + 1] = tostring(time()) .. ',1,H,a"b,1,1'
local lines = MM.saleLines()
check("only good, recent lines go in the code", lines and #lines == 2, lines and #lines)

-- the upload code carries them, and says so
MarginHome.uploadCode()
local W = MarginToolsUploadCode
check("code has the sales", W.box.text:find(";s=%d+,1,H,7058,1,60000/%d+,1,B,Bolt of Silk Cloth,20,0") ~= nil, W.box.text)
check("the window says what's in it", tostring(W.text.text):find("2 auction sales", 1, true) ~= nil, W.text.text)

-- "Share with Margin" off: nothing noted, nothing sent
d.nodeLog, d.recordClass = false, false
local before = #d.sales
INV[1] = nil
MAIL[1].money = 57001   -- (another mail)
MM.recordSale(1)
check("sharing off: nothing noted", #d.sales == before, #d.sales)
check("sharing off: nothing sent", MM.saleLines() == nil)
MarginHome.uploadCode()
check("sharing off: no s= in the code", not tostring(W.box.text):find(";s=", 1, true), W.box.text)
done()
