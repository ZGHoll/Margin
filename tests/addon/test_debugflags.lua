-- Debug flags don't outlive a session, and the large map dump can be removed (after 1.7.9).
dofile((arg[0]:match("^(.*)/") or ".") .. "/setup.lua")
SlashCmdList.MARGINSCANNER("debug on")
check("debug turned on", MarginScannerDB.debug == true, MarginScannerDB.debug)
fireAll("PLAYER_LOGIN")
check("a new session starts with debug off", MarginScannerDB.debug == nil, MarginScannerDB.debug)
MarginScannerDB.mapdump = { grids = { [1414] = { rows = { "x" } } } }
SlashCmdList.MARGINSCANNER("mapdump clear")
check("/margin mapdump clear removes the grids", MarginScannerDB.mapdump == nil)
done()
