-- Europe (12/23/2026): the same auction houses under the same numbers, other prices. The addon knows which side it's on,
-- and says so in what it sends; everything else reads one price table.
dofile("tests/addon/setup.lua")
local at = "EU"
GetCurrentRegionName = function() return at end
check("a European client", MarginUI.region() == "eu")
check("its house carries the mark", MarginUI.houseMark("1:113") == "eu:1:113")
check("no house, no mark", MarginUI.houseMark("avg") == nil and MarginUI.houseMark(nil) == nil)
MarginScannerDB = MarginScannerDB or {}
MarginScannerDB.gold = MarginScannerDB.gold or {}
MarginScannerDB.gold.house = "1:113"
local line = MarginHome.syncLine and MarginHome.syncLine() or ""
check("the line the site reads", line:find("h=eu:1:113", 1, true) ~= nil, line)
at = "US"
check("a US client: as before", MarginUI.region() == "us" and MarginUI.houseMark("1:113") == "1:113")
line = MarginHome.syncLine and MarginHome.syncLine() or ""
check("its line too", line:find("h=1:113", 1, true) ~= nil and not line:find("eu:", 1, true), line)
for _, other in ipairs({ "KR", "TW", "CN", "PTR" }) do at = other check(other .. ": the US prices, as before", MarginUI.region() == "us") end
-- what else says which side it's from: a sale, a list from the site, a run
local function sale()
  GetInboxHeaderInfo = function() return nil, nil, "Horde Auction House", "Auction successful: Copper Ore (20)", 1900, 0, 29 end
  return (MarginMail.saleOf(1))
end
local kind = MarginMail.kind
MarginMail.kind = function() return "sold" end
at = "EU"
local s = sale()
check("a European sale is a hundred up", s and s:match("^%d+,(%d+),") == "101", s)
at = "US"
s = sale()
check("a US one as before", s and s:match("^%d+,(%d+),") == "1", s)
MarginMail.kind = kind
local function houseIn(code) return (MarginShop.parse(code) or {}).house end
check("a US list in the US", houseIn("MARGIN1;house=113;buy=2589x5") == 113)
check("a European list in the US: its house isn't yours", houseIn("MARGIN1;house=eu:113;buy=2589x5") == nil)
at = "EU"
check("a European list in Europe", houseIn("MARGIN1;house=eu:113;buy=2589x5") == 113)
check("a US list in Europe: its house isn't yours", houseIn("MARGIN1;house=113;buy=2589x5") == nil)
check("the materials come in either way", #MarginShop.parse("MARGIN1;house=113;buy=2589x5").buy == 1)
GetCurrentRegionName = nil
GetCurrentRegion = function() return 3 end
check("no name: the number", MarginUI.region() == "eu")
GetCurrentRegion = function() return 1 end
check("no name, the US number", MarginUI.region() == "us")
GetCurrentRegion = nil
check("neither: the US", MarginUI.region() == "us")
done()
