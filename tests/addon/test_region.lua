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
GetCurrentRegionName = nil
GetCurrentRegion = function() return 3 end
check("no name: the number", MarginUI.region() == "eu")
GetCurrentRegion = function() return 1 end
check("no name, the US number", MarginUI.region() == "us")
GetCurrentRegion = nil
check("neither: the US", MarginUI.region() == "us")
done()
