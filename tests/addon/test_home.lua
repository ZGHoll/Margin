-- The home screen: house in the title bar, Shopping list tile, upload code.
dofile((arg[0]:match("^(.*)/") or ".") .. "/setup.lua")
MarginHome.toggle()
-- (the mock: real widths, as the game gives them; it only tracks SetWidth and counts icon codes as letters)
MarginToolsHome:SetWidth(560) MarginToolsHome.cog:SetWidth(70)
MarginHome.layoutHeader(MarginToolsHome)
local T = MarginHome.tiles()
check("no house: title bar asks to pick one", tostring(MarginToolsHome.chip.label.text):find("Pick your auction house") ~= nil)
MarginScannerDB.gold.house = "1:113"
MarginHome.refresh()
check("house in the title bar", tostring(MarginToolsHome.chip.label.text):find("Gold Market") ~= nil, MarginToolsHome.chip.label.text)
check("empty shopping tile explains", T.shop.lines[1].text == "Nothing on your list.", T.shop.lines[1].text)
MarginShop.add("MARGIN1;house=113;make=2996x3;buy=2589x6")
MarginHome.refresh()
check("tile counts what's left", T.shop.lines[1].text == "1 of 1 material still to buy", T.shop.lines[1].text)

-- upload code: spots since the last code (this character: Tailoring 175, Herbalism isn't a craft)
SKILLS = { "Professions", "Tailoring", "Herbalism" }
GetNumSkillLines = function() return 3 end
GetSkillLineInfo = function(i) return SKILLS[i], i == 1, nil, ({ 0, 175, 120 })[i] end
-- spots since the last code, then nothing new, then all
local d = MarginGold.db()
d.nodes = { "1411,52.1,70.2,2447,1800000000", "2548,10.5,20.0,2770,1800000100" }
d.upCodeAt = nil
MarginHome.uploadCode()
local W = MarginToolsUploadCode
check("code has both spots", W.box.text:find("^MARGINUP1;") and W.box.text:find("1411,52.1,70.2,2447,1800000000/2548", 1, true) ~= nil, W.box.text)
d.legs = { ["1423-h,52.1,70.2,55.0,71.3"] = "2,0", ["bad key"] = "1,1" }
MarginHome.uploadCode()
check("code carries route legs", W.box.text:find(";l=1423-h,52.1,70.2,55.0,71.3,2,0", 1, true) ~= nil and not W.box.text:find("bad key", 1, true), W.box.text)
d.legs = nil
MarginHome.uploadCode()
MarginHome.uploadCode()
check("every code carries all saved spots (the update uses each player's latest upload)",
  W.box.text:find("1411,52.1,70.2,2447,1800000000/2548", 1, true) ~= nil, W.box.text)
check("code carries the house", W.box.text:find(";h=1:113;", 1, true) ~= nil, W.box.text)
check("code carries your class with your professions", W.box.text:find(";k=MAGE", 1, true) ~= nil, W.box.text)
check("code carries crafting professions only", W.box.text:find(";p=Tailoring:175;", 1, true) ~= nil and not W.box.text:find("Herbalism"), W.box.text)
-- Ctrl+X cuts the code to the clipboard: the box stays empty and says it was copied
local full = W.box.text
_G.IsControlKeyDown = function() return true end
W.box.hooks.OnKeyDown(W.box, "X")
W.box.text = ""
W.box.scripts.OnTextChanged(W.box, true)
check("Ctrl+X: the box is left empty", W.box.text == "", W.box.text)
check("Ctrl+X: says it was copied", tostring(W.text.text):find("Copied.", 1, true) ~= nil, W.text.text)
_G.IsControlKeyDown = nil
W.box.text = "z"
W.box.scripts.OnTextChanged(W.box, true)
check("typing anything else puts the code back", W.box.text == full, W.box.text)
MarginHome.uploadCode()
check("reopening fills the box again", W.box.text == full, W.box.text)
d.nodes = {}
MarginHome.uploadCode()
check("no spots: code still sets the house", W.box.text:find(";h=1:113", 1, true) ~= nil and not W.box.text:find(";n=", 1, true) and W.box.shown, W.box.text)
-- dungeon runs go in the code too (r=), so pasted codes count for the leaderboards like a file (12/20/2026)
d.runs = { { i = "Ragefire Chasm", id = 389, start = 1800000000, secs = 900.4, clear = 840, size = 5, lvl = 16, money = 1234,
  loots = 12, value = 50000, cv = 40000, cls = "PRIEST", house = "1:113", b = { "Taragaman the Hungerer", "Bazzalan" },
  items = { [2589] = 12, [774] = 1 }, pt = { "Zach Holl;PRIEST;h", "bad" } },
  { i = "Dire Maul", w = "Dire Maul: East", secs = 1500, house = "avg" }, { i = "no secs" }, "junk" }
d.board = "Su,ln/x"
MarginHome.uploadCode()
local rc = W.box.text:match(";r=([^;]*)")
check("code carries the runs", rc ~= nil, W.box.text)
check("a run's fields, rounded, text escaped", rc and rc:find("^Ragefire Chasm,,389,1800000000,900,840,5,16,1234,12,50000,40000,,,PRIEST,1:113,"
  .. "Taragaman the Hungerer%+Bazzalan,2589:12%+774:1,Zach Holl%*PRIEST%*h/") ~= nil, rc)
check("a wing, and missing numbers left empty", rc and rc:find("/Dire Maul,Dire Maul: East,,,1500,,,,,,,,,,,avg,,,$") ~= nil, rc)
check("leaderboard name, escaped", W.box.text:find(";b=Su%2Cln%2Fx", 1, true) ~= nil, W.box.text)
check("the code says it has runs", tostring(W.text.text):find("2 dungeon runs", 1, true) ~= nil, W.text.text)
d.recordClass = false
MarginHome.uploadCode()
rc = W.box.text:match(";r=([^;]*)")
check("Share with Margin off: no class in the runs", rc and not rc:find("PRIEST,", 1, true) and rc:find(",40000,,,,1:113,", 1, true) ~= nil, rc)
d.recordClass = nil
d.board = nil
MarginHome.uploadCode()
check("no name without Show me on", not W.box.text:find(";b=", 1, true), W.box.text)
d.nodes, d.house = {}, nil
MarginHome.uploadCode()
check("runs alone still make a code", W.box.shown and W.box.text:find(";r=", 1, true) ~= nil, W.box.text)
d.runs, d.house = {}, "1:113"
-- Your auctions tile (replaces the settings list; settings are behind the title bar's Settings button)
check("settings button in the title bar", MarginToolsHome.cog ~= nil)
MarginToolsHome.cog.scripts.OnClick(MarginToolsHome.cog)
local SW = _G.MarginToolsSettings
check("settings button opens the settings window", SW and SW.shown, SW and SW.shown)
MarginToolsHome.cog.scripts.OnClick(MarginToolsHome.cog)
check("a quick second click keeps it open (8 Dec)", SW and SW.shown)
do local gt = GetTime GetTime = function() return gt() + 5 end end
MarginToolsHome.cog.scripts.OnClick(MarginToolsHome.cog)
check("clicking it again closes it", SW and not SW.shown)
check("no visits yet: tile explains", tostring(T.auctions.lines[1].text):find("Nothing seen yet") ~= nil, T.auctions.lines[1].text)
local who = (UnitName and UnitName("player") or "?") .. "-" .. (GetRealmName and GetRealmName() or "")
d.myAuctions = { [who] = { listed = 12, under = 3, checked = 5, items = 5, sold = 0, at = time() - 600, mail = 26700, mailAt = time() - 60 } }
MarginHome.refresh()
check("gold waiting in the mail", tostring(T.auctions.lines[1].text):find("waiting in the mail") ~= nil, T.auctions.lines[1].text)
check("listed and undercut", tostring(T.auctions.lines[2].text):find("12 listed") and tostring(T.auctions.lines[2].text):find("3 undercut") ~= nil, T.auctions.lines[2].text)
check("when it was seen", tostring(T.auctions.lines[3].text):find("10 mins ago") ~= nil, T.auctions.lines[3].text)
-- 9 Dec: when each was last seen, one per line so neither is cut off
do
  local function plain(x) return (tostring(x or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
  check("seen: auction house on its own line", plain(T.auctions.lines[3].text) == "Auction House: 10 mins ago", plain(T.auctions.lines[3].text))
  check("seen: mailbox on the next line", plain(T.auctions.lines[4].text) == "Mailbox: 1 min ago", plain(T.auctions.lines[4].text))
  check("seen: each line short enough for the card", #plain(T.auctions.lines[3].text) <= 32 and #plain(T.auctions.lines[4].text) <= 32)
  -- hours and days, singular and plural
  local keepAt, keepMail = d.myAuctions[who].at, d.myAuctions[who].mailAt
  d.myAuctions[who].at, d.myAuctions[who].mailAt = time() - 2 * 3600, time() - 3 * 86400
  MarginHome.refresh()
  check("seen: hours", plain(T.auctions.lines[3].text) == "Auction House: 2 hrs ago", plain(T.auctions.lines[3].text))
  check("seen: days", plain(T.auctions.lines[4].text) == "Mailbox: 3 days ago", plain(T.auctions.lines[4].text))
  d.myAuctions[who].at, d.myAuctions[who].mailAt = time() - 3600, time() - 10
  MarginHome.refresh()
  check("seen: one hour, just now", plain(T.auctions.lines[3].text) == "Auction House: 1 hr ago" and plain(T.auctions.lines[4].text) == "Mailbox: just now",
    plain(T.auctions.lines[3].text) .. " / " .. plain(T.auctions.lines[4].text))
  -- room for only one more line (gold on the way + sales + listed): the auction house one, nothing cut
  d.myAuctions[who].at, d.myAuctions[who].mailAt = keepAt, keepMail
  local n = 0
  MarginHome.refresh()
  for k = 1, 6 do if T.auctions.lines[k] and T.auctions.lines[k].shown ~= false and tostring(T.auctions.lines[k].text or "") ~= "" then n = k end end
  check("seen: never more than 4 lines", n <= 4, n)
  -- never seen anywhere: no empty line
  d.myAuctions[who].at, d.myAuctions[who].mailAt = nil, nil
  MarginHome.refresh()
  local empty = false
  for k = 1, 4 do local x = plain(T.auctions.lines[k] and T.auctions.lines[k].text) if x:find("^Auction House: $") or x:find("^Mailbox: $") or x == "Seen at the " then empty = true end end
  check("seen: nothing seen, no empty line", not empty)
  d.myAuctions[who].at, d.myAuctions[who].mailAt = keepAt, keepMail
  MarginHome.refresh()
end
d.myAuctions[who].under, d.myAuctions[who].mail = 0, 0
MarginHome.refresh()
check("all checked, none undercut", tostring(T.auctions.lines[2].text):find("none undercut") ~= nil, T.auctions.lines[2].text)
-- the search box: windows, settings, routes and your items
local hits = MarginHome.search("gold ledger")
check("search: Gold ledger window first", hits[1] and hits[1].name == "Gold ledger" and hits[1].kind == "Window", hits[1] and hits[1].name)
hits = MarginHome.search("cooldown alerts")
check("search finds settings", hits[1] and hits[1].kind == "Setting", hits[1] and hits[1].name)
d.inv = { ["Me-Horde"] = { bags = { [2770] = 12 } } }
MarginHome.find("copper ore")
hits = MarginHome.search("copper ore")
check("search finds your items", hits[1] and hits[1].kind == "Item" and hits[1].name == "Copper Ore", hits[1] and hits[1].name)
check("/margin find opens home with the text", MarginToolsHome and MarginToolsHome:IsShown())
CHAT = {}
local ahf = AuctionHouseFrame
AuctionHouseFrame = nil   -- away from the auction house: picking an item opens its price in the window (1.9)
hits[1].go()
AuctionHouseFrame = ahf
check("picking an item opens its price card", MarginItems.shown() == "item")
MarginItems.close()
check("nothing for nonsense", #MarginHome.search("zzqqxx") == 0)
-- which tiles
check("six tiles by default", MarginHome.tileOn("gold") and MarginHome.tileOn("cds"))
check("the ledger is no tile of its own (it's the Gold tile's This week line)", not MarginHome.tileOn("ledger"))
MarginHome.setTile("runs", false)
check("turn one off", not MarginHome.tileOn("runs"))
local T = MarginHome.tiles()
check("hidden tile hides", not T.runs.shown and T.gold.shown)

-- a mistyped command suggests the right one; a word that isn't a command searches for it
CHAT = {}
local found
local realFind = MarginHome.find
MarginHome.find = function(t) found = t end
SlashCmdList.MARGINSCANNER("fnd runecloth")
check("typo: did you mean", (CHAT[#CHAT] or ""):find("did you mean") and (CHAT[#CHAT] or ""):find("/margin find runecloth") ~= nil, CHAT[#CHAT])
check("typo: no help list", #CHAT == 1, #CHAT)
SlashCmdList.MARGINSCANNER("setings")
check("typo: settings", (CHAT[#CHAT] or ""):find("/margin settings") ~= nil, CHAT[#CHAT])
SlashCmdList.MARGINSCANNER("runecloth bag")
check("not a command: searched for", found == "runecloth bag", found)
CHAT = {}
SlashCmdList.MARGINSCANNER("help")
check("help still lists commands", #CHAT > 5, #CHAT)
check("help is short: six everyday commands, then More", #CHAT <= 8, #CHAT)
CHAT = {}
SlashCmdList.MARGINSCANNER("help all")
check("help all lists the rest", #CHAT > 25, #CHAT)
MarginHome.find = realFind

-- Esc: Settings sits above the home screen, so it closes first even if the home screen was shown again after it
for _, w in ipairs({ unpack(MarginUI.escStack()) }) do w:Hide() end   -- start with no Margin windows open
MarginHome.toggle()
MarginSettings.open()
local inStack = {}
for _, w in ipairs(MarginUI.escStack()) do inStack[w] = true end
check("Settings is on Esc's list once open (its own OnShow mustn't wipe the hook)", inStack[MarginToolsSettings] and inStack[MarginToolsHome])
MarginToolsHome:Hide() MarginToolsHome:Show()   -- the home screen comes back after Settings opened
MarginToolsEscape:Hide()
check("Esc closes Settings first (on top)", not MarginToolsSettings:IsShown() and MarginToolsHome:IsShown())
MarginToolsEscape:Show() MarginToolsEscape:Hide()
check("next Esc closes the home screen", not MarginToolsHome:IsShown())
-- a typo in the search still finds it, marked "Did you mean"
local r = MarginHome.search("ledgr")
check("typo: close match found", r[1] and r[1].name:lower():find("ledger") and r[1].kind == "Did you mean", r[1] and r[1].name)
check("exact search unchanged", (MarginHome.search("ledger")[1] or {}).kind ~= "Did you mean")
-- the file carries who you are too (1.7.22): uploading MarginScanner.lua syncs you on margintools.app
fireAll("PLAYER_LOGOUT")
check("saved for the site: house, professions, class", MarginScannerDB.sync == "h=1:113;p=Tailoring:175;k=MAGE", MarginScannerDB.sync)
-- professions as Forever gives them (12/21/2026): by number, and an empty list around loading screens and at logout
do
  local oldN, oldP, oldI, oldG = GetNumSkillLines, GetProfessions, GetProfessionInfo, UnitGUID
  local rank, me = 176, "Player-1-A"
  UnitGUID = function() return me end
  GetNumSkillLines = function() return 0 end
  GetProfessions = function() return 5, nil, nil, 9 end
  GetProfessionInfo = function(i) if i == 5 then return "Schneiderei", 1, rank, 300, 0, 0, 197 end return "Fishing", 1, 40, 75, 0, 0, 356 end
  fireAll("SKILL_LINES_CHANGED")
  check("a level-up is saved, in any language", MarginScannerDB.sync == "h=1:113;p=Tailoring:176;k=MAGE", MarginScannerDB.sync)
  GetProfessions = function() end
  fireAll("PLAYER_LOGOUT")
  check("an empty list at logout keeps the levels", MarginScannerDB.sync == "h=1:113;p=Tailoring:176;k=MAGE", MarginScannerDB.sync)
  -- a new session before the game lists them: the file's own line, for the same character only
  local line = MarginHome.syncLine
  MarginHome.syncLine = function() return "h=1:113;k=MAGE" end
  MarginHome.saveSync()
  check("a new session keeps the same character's levels", MarginScannerDB.sync == "h=1:113;p=Tailoring:176;k=MAGE", MarginScannerDB.sync)
  MarginHome.syncLine = function() return "k=MAGE" end
  MarginHome.saveSync()
  check("without a house too", MarginScannerDB.sync == "p=Tailoring:176;k=MAGE", MarginScannerDB.sync)
  me = "Player-1-B"
  MarginHome.saveSync()
  check("another character doesn't take them", MarginScannerDB.sync == "k=MAGE", MarginScannerDB.sync)
  MarginHome.syncLine = line
  GetNumSkillLines, GetProfessions, GetProfessionInfo, UnitGUID = oldN, oldP, oldI, oldG
end
-- "Today's best in chat at login": off for a new install, kept on for a player who had it (1.7.23)
do
  local fresh = {}
  local oldDB = MarginScannerDB
  MarginScannerDB = { gold = fresh }
  MarginHome.bestChatDefault(fresh)
  check("new install: today's best line off", fresh.bestChat == false)
  local had = { house = "1:113" }
  MarginHome.bestChatDefault(had)
  check("existing player: kept on", had.bestChat == true)
  local chose = { house = "1:113", bestChat = false }
  MarginHome.bestChatDefault(chose)
  check("a player who turned it off: still off", chose.bestChat == false)
  MarginScannerDB = oldDB
end
-- the Cooldowns tile has Show all (the cooldowns window), so the list is reachable from home
do
  local opened = false
  local old = MarginCooldowns and MarginCooldowns.toggle
  if MarginCooldowns then MarginCooldowns.toggle = function() opened = true end end
  local tiles = MarginHome.tiles() or {}
  local cds = tiles.cds
  check("cooldowns tile has Show all", cds and rawget(cds, "open") ~= nil)
  if cds and rawget(cds, "open") then cds.open.scripts.OnClick(cds.open) end
  check("Show all opens the cooldowns window", opened)
  if MarginCooldowns then MarginCooldowns.toggle = old end
end
-- a player who had the ledger tile on gets Cooldowns in its place, and nothing draws over the Gold tile
do
  local d = MarginScannerDB.gold
  d.homeTiles = { gold = true, routes = true, runs = true, shop = true, auctions = true, ledger = true }
  check("old ledger pick: Cooldowns takes its place", MarginHome.tileOn("cds") and not MarginHome.tileOn("ledger"))
  check("no ledger tile is built", MarginHome.tiles().ledger == nil)
end
-- what you use, counted for the week (counts only), in the upload code when "Share with Margin" is on
do
  local d = MarginScannerDB.gold
  d.useTally = nil
  MarginUI.used("ah") MarginUI.used("ah") MarginUI.used("gold")
  check("usage line: counts per feature", MarginUI.usageLine() == "ah:2,gold:1", MarginUI.usageLine())
  d.nodeLog = false
  check("sharing off: nothing", MarginUI.usageLine() == nil)
  d.nodeLog = nil
  d.useTally.week = "2000-01"
  check("a new week starts over", MarginUI.usageLine() == nil)
  MarginUI.used("de")
  check("then counts again", MarginUI.usageLine() == "de:1", MarginUI.usageLine())
  fireAll("PLAYER_LOGOUT")
  check("saved in the file for a file upload", MarginScannerDB.usage == "de:1", MarginScannerDB.usage)
end

-- Sync (12/17/2026): one click reloads the UI (WoW writes MarginScanner.lua then, and the site reads it), never in combat
do
  local T2 = MarginHome.tiles()
  local h = T2.help
  check("help bar: Sync, Upload code, Scan now", rawget(h, "sync") and h.sync.label.text == "Sync" and h.code.label.text == "Upload code" and h.scan.label.text == "Scan now")
  local reloads, said = 0, {}
  local oldReload, oldCombat, oldAdd = ReloadUI, InCombatLockdown, DEFAULT_CHAT_FRAME.AddMessage
  ReloadUI = function() reloads = reloads + 1 end
  DEFAULT_CHAT_FRAME.AddMessage = function(_, m) said[#said + 1] = m end
  InCombatLockdown = function() return true end
  h.sync.scripts.OnClick(h.sync)
  check("Sync in combat: no reload", reloads == 0)
  check("Sync in combat: says to click again after", said[#said] and said[#said]:find("out of combat") ~= nil, said[#said])
  InCombatLockdown = function() return false end
  MarginScannerDB.sync = nil
  MarginScannerDB.gold.house = "1:113"
  h.sync.scripts.OnClick(h.sync)
  check("Sync out of combat: reloads once", reloads == 1)
  check("Sync saves who you are first", tostring(MarginScannerDB.sync):find("h=1:113") ~= nil, MarginScannerDB.sync)
  local hits = MarginHome.search("sync")
  local found = false
  for _, x in ipairs(hits or {}) do if tostring(x.name):find("Sync with margintools.app") then found = true end end
  check("Sync is in the home search", found)
  ReloadUI, InCombatLockdown, DEFAULT_CHAT_FRAME.AddMessage = oldReload, oldCombat, oldAdd
end
done()
