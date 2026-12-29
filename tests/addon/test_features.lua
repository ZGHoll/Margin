-- Settings > Features (1.9): every part of Margin can be turned off entirely, and back on.
dofile((arg[0]:match("^(.*)/") or ".") .. "/setup.lua")
local UI = MarginUI
local d = MarginGold.db()
d.house = "1:113"
check("everything on by default", UI.on("gather") and UI.on("ah") and UI.on("dungeons"))
MarginHome.toggle()
local T = MarginHome.tiles()
check("routes section shown", T.routes.shown)

-- Gathering off: its section, menu entry, search results and commands go
MarginSettings.setFeature("gather", false)
check("saved as off", d.features and d.features.gather == false and not UI.on("gather"))
check("routes section gone", not T.routes.shown)
MarginToolsMinimapButton.scripts.OnClick(MarginToolsMinimapButton, "RightButton")
local labels = {}
for _, it in ipairs(MarginToolsMinimapMenu.items) do if it.shown then labels[#labels + 1] = it.text.text end end
check("minimap menu without Routes", not table.concat(labels, ","):find("Routes"), table.concat(labels, ","))
MarginToolsMinimapMenu:Hide()
local hits = MarginHome.search("felwood")
local route = false
for _, h in ipairs(hits) do if h.kind == "Route" then route = true end end
check("search offers no routes", not route)
CHAT = {}
SlashCmdList.MARGINSCANNER("route")
check("/margin route says it's off", tostring(CHAT[#CHAT]):find("Gathering is turned off", 1, true), CHAT[#CHAT])

-- Dungeons off: no run starts in a dungeon
MarginSettings.setFeature("dungeons", false)
IsInInstance = function() return true, "party" end
GetInstanceInfo = function() return "Scholomance", "party", 1, "", 5, 0, false, 289 end
d.run = nil
MarginGold.checkInstance()
check("no run recorded with Dungeons off", d.run == nil)
check("dungeon runs section gone", not T.runs.shown)
MarginSettings.setFeature("dungeons", true)
MarginGold.checkInstance()
check("on again: runs are recorded", d.run ~= nil)
IsInInstance = function() return false, "none" end
d.run = nil

-- Price moves off: the section and the tooltip line go
MarginPrices.moves = { ["1:113"] = "2770:20:40" }
MarginItems.reset()
MarginSettings.setFeature("moves", false)
check("Moving today gone", not T.moves.shown)
IsShiftKeyDown = function() return true end
local function yesterday()
  local got = false
  MarginAuction.tooltipLine({ GetItem = function() return "Copper Ore", "|Hitem:2770::|h" end, AddLine = function() end, Show = function() end,
    AddDoubleLine = function(_, a) got = got or a:find("Yesterday", 1, true) ~= nil end }, true)
  return got
end
check("no yesterday on tooltips", not yesterday())
MarginSettings.setFeature("moves", true)
check("back on: Moving today", T.moves.shown and yesterday())
IsShiftKeyDown = function() return false end

-- Auction house off: the panel stays hidden, tooltip prices stay
MarginSettings.setFeature("ah", false)
check("shopping list and auctions sections gone", not T.shop.shown and not T.auctions.shown)
local tipLines = {}
local tip = { GetItem = function() return "Copper Ore", "|cffffffff|Hitem:2770::|h[Copper Ore]|h|r" end,
  AddDoubleLine = function(_, a) tipLines[#tipLines + 1] = a end, AddLine = function(_, a) tipLines[#tipLines + 1] = a end, Show = function() end }
MarginAuction.tooltipLine(tip, true)
check("tooltip prices stay with the auction house panel off", tostring(tipLines[1]):find("Margin", 1, true), tipLines[1])

-- The ledger keeps following your gold while it's off, so switching it back on books nothing for the time between
MONEY = 1000000
MarginLedger.onMoney()
MarginSettings.setFeature("ledger", false)
MONEY = 6000000   -- five hundred gold earned while it was off
fireAll("PLAYER_MONEY")
MarginSettings.setFeature("ledger", true)
MONEY = 6010000   -- then one gold
fireAll("PLAYER_MONEY")
local tot = MarginLedger.totals(1)
check("ledger: only what came in while it was on", tot.total == 10000, tot.total)

-- Disenchanting off: its key is never left armed
local deb = MarginToolsDEButton
MarginSettings.setFeature("de", false)
check("de off: the key's button does nothing", deb == nil or (rawget(deb, "_attr") or {}).type == nil, deb and (rawget(deb, "_attr") or {}).type)
MarginDEQueue.arm()
check("de off: arming is refused", deb == nil or (rawget(deb, "_attr") or {}).type == nil)
MarginSettings.setFeature("de", true)

-- Auction house off in the middle of a visit: closing the auction house still tidies up
MarginSettings.setFeature("ah", false)
check("closing the auction house with the part off raises nothing", pcall(fireAll, "AUCTION_HOUSE_CLOSED"))
MarginSettings.setFeature("ah", true)

-- Turning a part back on offers a reload (some parts set up at login)
local prompted
local was = UI.reloadPrompt
UI.reloadPrompt = function(title) prompted = title end
MarginSettings.setFeature("ah", true)
UI.reloadPrompt = was
check("on again: Reload now / Later", prompted == "Auction house is on", prompted)
MarginSettings.setFeature("gather", true)

-- Start here's picks set Features: Craft only turns off Gathering (never the auction house), and back
MarginSettings.applyDoing({ craft = true })
check("Craft only: Gathering off, Auction house on", not UI.on("gather") and UI.on("ah") and UI.on("craft") and UI.on("cds"))
MarginSettings.applyDoing({ craft = true, gather = true, trade = true })
check("all picked: they come back", UI.on("gather") and UI.on("ah"))
-- turned off by a pick before 12/19: back at login, once; by hand: stays off
MarginSettings.setFeature("ah", false)
MarginSettings.keepOn()
check("Auction house off by hand: stays off", not UI.on("ah"))
MarginGold.db().doingOff = { ["feat:ah"] = true }
MarginSettings.keepOn()
check("off by an old pick: back on", UI.on("ah") and MarginGold.db().doingOff == nil)
-- a part you turned off yourself isn't turned back on by a pick
MarginSettings.setFeature("note", false)
MarginSettings.applyDoing({ craft = true, gather = true, trade = true })
check("your own choice stays", not UI.on("note"))

-- the Features page in Settings
MarginSettings.open()
local W = MarginToolsSettings
check("Features is the first group", W.tabs[1].text.text == "Features")
local rows = 0
for _, r in ipairs(W.rows) do if r.spec.feature then rows = rows + 1 end end
check("a switch for each part", rows == #UI.FEATURES, rows)
done()
