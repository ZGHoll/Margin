-- 8 Dec: the first-run picker ("What do you do for gold?") and Quiet mode.
dofile((arg[0]:match("^(.*)/") or ".") .. "/setup.lua")
fireAll("PLAYER_LOGIN")
local d = MarginGold.db()
local S = MarginSettings
local function spec(label)
  for _, g in ipairs(S.GROUPS) do for _, s in ipairs(g[2]) do if s.label == label then return s end end end
end
local function on(label) local s = spec(label) return s and s.get and s.get(d) end
check("Settings: Quiet mode row", spec("Quiet mode") ~= nil)
check("Settings: What you do row", spec("What you do") ~= nil)
for _, g in pairs(S.DOING) do
  for _, label in ipairs(g.rows) do check("picker row exists: " .. label, spec(label) ~= nil) end
end
-- trade only: the trade windows on, gather and craft off; tiles follow
S.applyDoing({ trade = true })
check("trade: AH panel on", on("Margin panel at the auction house") == true)
check("trade: arrow off", on("Floating route arrow") == false)
check("trade: profit panel off", on("Profit panel in the profession window") == false)
check("trade: tiles shop + auctions only", d.homeTiles.shop and d.homeTiles.auctions and not d.homeTiles.routes and not d.homeTiles.cds)
check("trade: remembered", d.doing and d.doing.trade and not d.doing.gather)
-- the Dungeon tracker has nothing to do with herbs and ore (12/30/2026: it went off with Gather, and a tester never saw it open)
for _, p in ipairs({ { craft = true }, { trade = true }, { craft = true, trade = true }, { gather = true } }) do
  S.applyDoing(p) check("Dungeon tracker stays on, whatever you pick", on("Dungeon tracker") == true and not (d.doingOff or {})["Dungeon tracker"])
end
S.applyDoing({ trade = true })
d.runTracker = false d.doingOff["Dungeon tracker"] = true   -- as an earlier version left it
fireAll("PLAYER_LOGIN")
check("one an earlier pick turned off is back at login", on("Dungeon tracker") == true and d.doingOff["Dungeon tracker"] == nil)
spec("Dungeon tracker").set(d, false) fireAll("PLAYER_LOGIN")
check("one you turned off yourself stays off", on("Dungeon tracker") == false)
spec("Dungeon tracker").set(d, true)
-- nothing picked: everything the picker turned off comes back
S.applyDoing({})
check("none picked: all on", on("Floating route arrow") == true and on("Margin panel at the auction house") == true
  and on("Profit panel in the profession window") == true)
check("none picked: tiles back", d.homeTiles.routes and d.homeTiles.cds and d.homeTiles.shop)
check("none picked: nothing remembered", d.doing == nil and d.doingOff == nil)
-- a switch you turned off yourself stays off when the picker turns its group on
spec("Floating route arrow").set(d, false)
S.applyDoing({ gather = true })
check("your own choice is kept", on("Floating route arrow") == false and on("Gold sparkle on nodes") == true)
spec("Floating route arrow").set(d, true)
S.applyDoing({})
-- 1.8.6: the auction house is on for everyone; a pick without Trade used to turn its windows off
local AH = S.DOING.trade.rows
S.applyDoing({ gather = true })
for _, label in ipairs(AH) do check("gather only, still on: " .. label, on(label) == true) end
check("gather only: crafting still goes", on("Profit panel in the profession window") == false)
check("gather only: no auction tiles", not d.homeTiles.shop and not d.homeTiles.auctions)
for i, label in ipairs(AH) do if i > 1 then spec(label).set(d, false) d.doingOff[label] = true end end   -- as 1.8.5 left it
spec(AH[1]).set(d, false)   -- and one turned off by hand
fireAll("PLAYER_LOGIN")
for i, label in ipairs(AH) do if i > 1 then check("back at login: " .. label, on(label) == true and d.doingOff[label] == nil) end end
check("turned off by hand: stays off", on(AH[1]) == false)
check("crafting's picks are remembered", d.doingOff["Profit panel in the profession window"] == true)
spec(AH[2]).set(d, false)
fireAll("PLAYER_LOGIN")
check("turned off later by hand: stays off", on(AH[2]) == false)
for _, label in ipairs(AH) do spec(label).set(d, true) end
S.applyDoing({})
-- the window
MarginWelcomePicker()
local W = MarginToolsWelcome
check("picker opens", W ~= nil and W:IsShown())
rawget(W.cards.gather, "scripts").OnClick(W.cards.gather)
check("card toggles", W.picks.gather == true)
-- 1.8.0: everyone is asked once at login; closing it counts as asked
check("asked at login (everyone, once)", MarginScannerDB.doingAsked ~= nil or W:IsShown())
W:Hide()
check("closed: not asked again", MarginScannerDB.doingAsked == "1.8.0")
-- Quiet mode
check("quiet: off by default", MarginUI.quiet() == false)
spec("Quiet mode").set(d, true)
check("quiet: on", MarginUI.quiet() == true)
spec("Quiet mode").set(d, false)
check("quiet: off again", d.quiet == nil)
done()
