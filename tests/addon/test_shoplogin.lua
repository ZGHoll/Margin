-- Bags reported before the game has let you in can still read 0: potions you already carry must not count as just made
-- (a second reader's find before 2.0.9, 12/29/2026).
IsLoggedIn = function() return false end
dofile((arg[0]:match("^(.*)/") or ".") .. "/setup.lua")
local MS, d = MarginShop, MarginScannerDB.gold
check("until login nothing is counted", MS.loading == true)
local have = 5
C_Item.GetItemCount = function() return have end
MarginRequests = MarginRequests or {}
MarginRequests.matsOf = function() return { many = 1, mats = {} } end
MS.loading = nil
MS.addCrafts({ { 13444, 5 } })
MS.loading, have = true, 0
MS.settle()
have = 5
MS.loading = nil
MS.settle()
check("the craft is still there", #MS.crafts() == 1 and MS.craftsLeft(MS.crafts()[1]) == 5, #MS.crafts())
have = 10 MS.settle()
check("made: gone", #MS.crafts() == 0, #MS.crafts())
done()
