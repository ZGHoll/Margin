-- The 12/20/2026 audit's fixes: dungeon runs saved and split right, nothing counted twice, and the buy estimate
-- following what you still need. (Each part starts from a fresh setup.)
local here = (arg[0]:match("^(.*)/") or ".")
dofile(here .. "/setup.lua")
fireAll("PLAYER_LOGIN")
local d = MarginGold.db()

-- a full clear with only party coin and a won roll (no corpse of your own looted) is still saved
GetInstanceInfo = function() return "Stratholme", "party", 1, "", 5, 0, false, 329 end
IsInInstance = function() return true, "party" end
fireAll("ZONE_CHANGED_NEW_AREA")
for _, b in ipairs({ "The Unforgiven", "Timmy the Cruel", "Malor the Zealous", "Cannon Master Willey", "Archivist Galford", "Balnazzar" }) do
  NOW = NOW + 300
  fireAll("CHAT_MSG_MONEY", "Your share of the loot is 1 Gold.")
  fireAll("BOSS_KILL", 1, b)
end
fireAll("CHAT_MSG_LOOT", "You receive loot: |cffa335ee|Hitem:13505::::::::60:::::|h[Runeblade]|h|r.")
check("clear with no loot window of your own", d.run and d.run.clear and (d.run.loots or 0) == 0, d.run and d.run.clear)
local before = #d.runs
IsInInstance = function() return false, "none" end
fireAll("ZONE_CHANGED_NEW_AREA") NOW = NOW + 700 fireAll("ZONE_CHANGED_NEW_AREA")
check("that clear is saved", #d.runs == before + 1 and d.runs[#d.runs].clear, #d.runs)

-- a disenchant (a loot window from an item) inside a dungeon isn't counted on top of the item
IsInInstance = function() return true, "party" end
d.run = { i = "Stratholme", id = 329, start = time(), secs = 0, inAt = time(), items = {}, money = 0, loots = 0 }
GetNumLootItems = function() return 1 end
GetLootSlotLink = function() return "|Hitem:4326::|h" end
GetLootSourceInfo = function() return "Creature-0-1-329-7-10440-1" end
GetMoney = function() return 0 end
fireAll("LOOT_OPENED")
fireAll("CHAT_MSG_LOOT", "You receive loot: |cff1eff00|Hitem:4326::::::::60:::::|h[Long Silken Cloak]|h|r.")
fireAll("LOOT_CLOSED")
GT = GT + 30
GetLootSlotLink = function() return "|Hitem:10940::|h" end
GetLootSourceInfo = function() return "Item-0-0-0-0" end
fireAll("LOOT_OPENED")
fireAll("CHAT_MSG_LOOT", "You receive loot: |cffffffff|Hitem:10940::::::::60:::::|h[Strange Dust]|h|rx2.")
fireAll("LOOT_CLOSED")
check("the green counts", d.run.items[4326] == 1, d.run.items[4326])
check("its dust doesn't count again", d.run.items[10940] == nil, d.run.items[10940])
GetNumLootItems = function() return 0 end
GetLootSourceInfo = function() return nil end
-- a roll won after the loot window closed still counts (12/11/2026)
GT = GT + 30
fireAll("CHAT_MSG_LOOT", "You receive loot: |cffa335ee|Hitem:13505::::::::60:::::|h[Runeblade]|h|r.")
check("a roll won later still counts", d.run.items[13505] == 1, d.run.items[13505])

-- an alt going in within 10 minutes starts its own run
d.run = nil
GetInstanceInfo = function() return "Scholomance", "party", 1, "", 5, 0, false, 289 end
local who = "Main"
MarginUI.who = function() return who end
fireAll("ZONE_CHANGED_NEW_AREA")
local main = d.run
IsInInstance = function() return false, "none" end
fireAll("ZONE_CHANGED_NEW_AREA")
NOW = NOW + 120
who = "Alt"
IsInInstance = function() return true, "party" end
fireAll("ZONE_CHANGED_NEW_AREA")
check("an alt starts its own run", d.run and d.run ~= main and d.run.who == "Alt", d.run and d.run.who)

-- on to the next wing: what was looted after the last boss, and the time since, go with the new wing
d.run = nil
who = "Main"
GetInstanceInfo = function() return "Dire Maul", "party", 1, "", 5, 0, false, 429 end
fireAll("ZONE_CHANGED_NEW_AREA")
local east = d.run
east.loots = 5
for _, b in ipairs({ "Zevrim Thornhoof", "Hydrospawn", "Lethtendris", "Alzzin the Wildshaper" }) do NOW = NOW + 300 fireAll("BOSS_KILL", 1, b) end
local lastBoss = NOW
fireAll("PLAYER_REGEN_DISABLED")   -- (on to West's trash: loot is East's up to this fight)
for _ = 1, 5 do NOW = NOW + 300 fireAll("CHAT_MSG_LOOT", "You receive loot: |cff1eff00|Hitem:4326::::::::60:::::|h[Long Silken Cloak]|h|r.") end
NOW = NOW + 60
fireAll("BOSS_KILL", 2, "Tendris Warpwood")
local saved = d.runs[#d.runs]
check("East is saved", saved == east and saved.clear == 1200, saved and saved.clear)
check("East keeps none of West's trash loot", saved.items[4326] == nil, saved.items[4326])
check("East's time ends at its last boss", saved.secs == 1200, saved.secs)
check("West has its trash loot", d.run and d.run.items[4326] == 5, d.run and d.run.items[4326])
check("West's clock starts at East's last boss", d.run and d.run.inAt == lastBoss, d.run and (NOW - d.run.inAt))

-- the clear's value: loot up to 5 minutes after the last boss counts on the boards, farming after it doesn't
do
  local r = { i = "Scholomance", id = 289, start = time(), secs = 0, inAt = time(), items = {}, money = 0, loots = 1, b = {} }
  d.run = r
  r.clear, r.clearAt, r.cv = 1500, time(), 0
  r.money = 50000 MarginRun.changed()
  check("the last boss's loot counts", r.cv == 50000, r.cv)
  NOW = NOW + 400
  r.money = 90000 MarginRun.changed()
  check("farming on after 5 minutes doesn't", r.cv == 50000, r.cv)
  d.run = nil
end
-- dungeon gear: a tradeable drop is worth its normal price at your market (after the cut), as on the site;
-- a soulbound one stays at vendor price; a thin market (fair) counts half
do
  MOCK_ITEMS[90001] = { "Tradeable Blade", 3, 5000, 2, 7, 2 }
  MOCK_ITEMS[90002] = { "Soulbound Blade", 3, 5000, 2, 7, 1 }
  MOCK_ITEMS[90003] = { "Thin Blade", 3, 5000, 2, 7, 2 }
  local keepH = d.house
  local hk = MarginPrices.houses[1].key
  d.house = hk
  MarginPrices.normal = MarginPrices.normal or {}
  local keepN = MarginPrices.normal[hk]
  MarginPrices.normal[hk] = "90001:200000,90002:200000,90003:200000f"
  local cut = MarginGold.cutFor(hk)
  check("tradeable gear at its market price", MarginGold.valueOf(90001) == math.floor(200000 * (1 - cut)), MarginGold.valueOf(90001))
  check("soulbound gear at vendor", MarginGold.valueOf(90002) == 5000, MarginGold.valueOf(90002))
  check("a thin market counts half", MarginGold.valueOf(90003) == math.floor(200000 * (1 - cut) * 0.5), MarginGold.valueOf(90003))
  MarginPrices.normal[hk] = keepN
  d.house = keepH
end
-- a sold stack: the house gives the whole sale's amount, commodities too (12/22/2026: 63 Runecloth read 150g instead of 2g 39s)
C_AuctionHouse.GetNumOwnedAuctions = function() return 1 end
C_AuctionHouse.GetOwnedAuctionInfo = function() return { auctionID = 77, itemKey = { itemID = 14047 }, status = 1, quantity = 20, buyoutAmount = 1000 } end
C_AuctionHouse.GetItemKeyInfo = function() return { isCommodity = true } end
local got
local keep = MarginMail.noteOwned
MarginMail.noteOwned = function(order, sold) got = sold end
MarginUndercut.readOwned()
MarginMail.noteOwned = keep
check("a sold stack is what the house says, not times 20 again", got and got[1] and got[1].buyout == 1000, got and got[1] and got[1].buyout)
-- Zach's own list (12/22/2026): 15 sales, 24g 51s 44c before the cut; four Lobster Stew sales with one id
do
  local L = { { 1, 3, 600 }, { 2, 1, 11700 }, { 3, 2, 59400 }, { 4, 1, 300 }, { 4, 1, 300 }, { 5, 4, 9600 }, { 6, 6, 110400 }, { 7, 11, 7700 }, { 7, 3, 2100 },
    { 7, 6, 4200 }, { 7, 9, 6300 }, { 8, 2, 5400 }, { 9, 6, 144 }, { 10, 63, 25200 }, { 11, 2, 1800 } }
  C_AuctionHouse.GetNumOwnedAuctions = function() return #L end
  C_AuctionHouse.GetOwnedAuctionInfo = function(i) local l = L[i] return { auctionID = 900 + l[1], itemKey = { itemID = 70000 + l[1] }, status = 1, quantity = l[2], buyoutAmount = l[3], timeLeftSeconds = 3400 } end
  local w = MarginMail.onWay and select(5, MarginMail.onWay()) or {}
  for i = #w, 1, -1 do table.remove(w, i) end
  MarginMail.noteSale("Item 70007")   -- heard in chat first: no amount yet
  for _ = 1, 3 do MarginUndercut.readOwned() end
  local gold, n, unknown, due = MarginMail.onWay()
  local want, cut = 0, (MarginAuction and MarginAuction.cut and MarginAuction.cut()) or 0.05
  for _, l in ipairs(L) do want = want + math.floor(l[3] * (1 - cut)) end
  check("gold on the way: every sale once, however often it's read", n == 15 and unknown == 0, tostring(n) .. ", " .. tostring(unknown) .. " unknown")
  check("gold on the way: the right total", gold == want and gold < 240000, tostring(gold) .. " want " .. want)
  check("due when the house says", due and due <= 3400, due)
end

done()
