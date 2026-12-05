-- Welcome window (1.7.0): full for new players and /margin about, "New in" for players who saw an older one.
dofile((arg[0]:match("^(.*)/") or ".") .. "/setup.lua")
MarginScannerDB.welcomed = nil
SlashCmdList.MARGINSCANNER("about")
local W = MarginScannerWelcome
check("welcome window built", W ~= nil)
check("shown", W and W.shown)
check("full: get started shown", W.full[2].shown == true and W.news[2].shown == false)
W:Hide() W.scripts.OnHide(W)   -- the stand-in frames do not run OnHide by themselves
check("closing remembers this version", MarginScannerDB.welcomed == "1.7.0", MarginScannerDB.welcomed)
-- a player who saw 1.4.3 gets the short "New in" list
MarginScannerDB.welcomed = "1.4.3"
W:ShowMode(false)
check("news mode: new items shown, steps hidden", W.news[3].shown == true and W.full[3].shown == false)
check("news title names the version", tostring(W.news[2].text):find("1.7.0") ~= nil, W.news[2].text)
done()
