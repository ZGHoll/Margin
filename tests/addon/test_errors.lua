-- Quiet error reports: only Margin's own errors are noted, cleaned, counted, capped, and go in the upload code.
dofile((arg[0]:match("^(.*)/") or ".") .. "/setup.lua")
local E = MarginErrors
E.clear()
E.note([[Interface/AddOns/MarginScanner/MarginAuction.lua:412: attempt to index a nil value (field "sell")]])
E.note([[Interface/AddOns/MarginScanner/MarginAuction.lua:412: attempt to index a nil value (field "sell")]])
local list = E.list()
check("one entry, counted twice", #list == 1 and list[1].n == 2, #list)
check("path trimmed and quotes removed", list[1].msg == "MarginAuction.lua:412: attempt to index a nil value (field sell )", list[1].msg)
check("other addons' errors aren't ours", not E.ours("Interface/AddOns/OtherAddon/x.lua:1: boom") and E.ours("MarginScanner/MarginHome.lua:3: x"))
for i = 1, 25 do E.note("MarginShop.lua:" .. i .. ": oops") end
check("keeps the last 20", #E.list() == 20, #E.list())
local code, n = E.code()
check("code has all 20", n == 20 and not code:find("[;/=]"), n)
-- in the upload code window
MarginScannerDB.gold.house = "1:113"
MarginHome.uploadCode()
local W = MarginToolsUploadCode
check("upload code carries e=", W.box.text:find(";e=1%*0%*") ~= nil, W.box.text)
check("window says errors included", tostring(W.text.text):find("Includes 20 Margin errors") ~= nil, W.text.text)
-- old ones (over a week) are left out
E.clear()
MarginScannerDB.errors = { "3|1.4.9|" .. (time() - 8 * 86400) .. "|MarginRoute.lua:9: old" }
check("old errors not in the code", select(2, E.code()) == 0)
SlashCmdList.MARGINSCANNER("errors")
done()
