-- The home screen: house in the title bar, Shopping list tile, upload code.
dofile((arg[0]:match("^(.*)/") or ".") .. "/setup.lua")
MarginHome.toggle()
local T = MarginHome.tiles()
check("no house: title bar asks to pick one", tostring(MarginToolsHome.chip.label.text):find("Pick your auction house") ~= nil)
MarginScannerDB.gold.house = "1:113"
MarginHome.refresh()
check("house in the title bar", tostring(MarginToolsHome.chip.label.text):find("Gold Market") ~= nil, MarginToolsHome.chip.label.text)
check("empty shopping tile explains", T.shop.lines[1].text == "Nothing on your list.", T.shop.lines[1].text)
MarginShop.add("MARGIN1;house=113;make=2996x3;buy=2589x6")
MarginHome.refresh()
check("tile counts what's left", T.shop.lines[1].text == "1 of 1 material still to buy", T.shop.lines[1].text)

-- upload code: spots since the last code, then nothing new, then all
local d = MarginGold.db()
d.nodes = { "1411,52.1,70.2,2447,1800000000", "2548,10.5,20.0,2770,1800000100" }
d.upCodeAt = nil
MarginHome.uploadCode()
local W = MarginToolsUploadCode
check("code has both spots", W.box.text:find("^MARGINUP1;") and W.box.text:find("1411,52.1,70.2,2447,1800000000/2548", 1, true) ~= nil, W.box.text)
MarginHome.uploadCode()
check("second code: nothing new", tostring(W.text.text):find("No new gathered spots") ~= nil)
MarginHome.uploadCode(true)
check("include all", W.box.text:find("2548,10.5", 1, true) ~= nil)
check("code carries the house", W.box.text:find(";h=1:113;", 1, true) ~= nil, W.box.text)
d.nodes = {}
MarginHome.uploadCode()
check("no spots: code still sets the house", W.box.text:find("h=1:113$") ~= nil and W.box.shown, W.box.text)
done()
