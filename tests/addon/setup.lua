-- Shared set-up for the Margin Tools tests: loads the addon with a small fake price file and a fake auction house.
-- Run a test with:  lua tests/addon/test_shop.lua   (from the repo root; python3 tests/run.py addon runs them all)
ROOT = (arg and arg[0] or ""):match("^(.*)/tests/addon/") or "."
local ADDON = ROOT .. "/addon/MarginScanner/"
dofile(ROOT .. "/tests/addon/wow.lua")

-- ---- tiny test helpers
FAILS, PASSES = 0, 0
function check(name, ok, detail)
  if ok then PASSES = PASSES + 1 else FAILS = FAILS + 1 print("FAIL: " .. name .. (detail ~= nil and ("  (" .. tostring(detail) .. ")") or "")) end
end
function done()
  print(string.format("%s: %d passed, %d failed", (arg and arg[0] or "test"):match("([^/]+)$"), PASSES, FAILS))
  os.exit(FAILS == 0 and 0 or 1)
end
function fireAll(ev, ...)
  for _, f in ipairs(FRAMES) do
    local sc = rawget(f, "scripts")
    if sc and sc.OnEvent then pcall(sc.OnEvent, f, ev, ...) end
  end
end
DEFAULT_CHAT_FRAME = { AddMessage = function(_, m) CHAT[#CHAT + 1] = m end }   -- quiet
function lastChat() return CHAT[#CHAT] or "" end

-- ---- game state the addon reads
NOW = 1800000000; GT = 1000
time = function(t) if t then return os.time(t) end return NOW end
GetTime = function() return GT end
date = os.date
C_Timer = { After = function(_, f) f() end }
InCombatLockdown = function() return false end
GetCursorPosition = function() return 100, 100 end
IsInInstance = function() return false, "none" end
GetInstanceInfo = function() return "x", "none", 0, "", 0, 0, false, 0 end
UnitClass = function() return "Mage", "MAGE" end
UnitLevel = function() return 52 end
UnitName = function() return "Suln" end
GetNumGroupMembers = function() return 0 end
GetRealmName = function() return "" end
UnitFactionGroup = function() return "Horde" end
GetZoneText = function() return "Durotar" end
PX, PY, PMAP, FACE = 0.52, 0.70, 1411, 0
C_Map = { GetBestMapForUnit = function() return PMAP end, GetPlayerMapPosition = function() return { x = PX, y = PY } end,
  GetWorldPosFromMapPos = function(m, v) return 1, { x = v.x * 1000, y = v.y * 1000 } end }
GetPlayerFacing = function() return FACE end
GetCVar = function() return "0" end
hooksecurefunc = function() end
SKILLS = { "Herbalism" }
GetNumSkillLines = function() return #SKILLS end
GetSkillLineInfo = function(i) return SKILLS[i] end
SlashCmdList = {}
UISpecialFrames = {}
BAG = {}
NAMES = { [2589] = "Linen Cloth", [2592] = "Wool Cloth", [2770] = "Copper Ore", [2996] = "Bolt of Linen Cloth",
  [14047] = "Runecloth", [14046] = "Runecloth Bag", [14341] = "Rune Thread", [10620] = "Thorium Ore",
  [4305] = "Bolt of Silk Cloth", [3827] = "Mana Potion", [4291] = "Silken Thread", [4326] = "Long Silken Cloak" }
C_Item = { GetItemID = function() return 10620 end, GetItemCount = function(id) return BAG[id] or 0 end,
  GetItemNameByID = function(id) return NAMES[id] end }
MarginPrices = { date = "2026-12-03", houses = { { key = "1:113", name = "Horde \194\183 PvP", ruleset = "busy" } },
  prices = { ["1:113"] = { [2447] = 1500, [765] = 900 } },
  normal = { ["1:113"] = "10620:15200,2447:1600,2589:30f,2592:60,2770:20" },
  ids = { ["1:113"] = "349250960,349250961", ["1:114"] = "349111111" },
  smelting = {}, realms = {}, vendor = "4291:450,14341:5000", best = {} }

-- ---- load the addon (same order as the .toc)
dofile(ADDON .. "MarginUI.lua")
dofile(ADDON .. "Routes.lua")
dofile(ADDON .. "Skins.lua")
dofile(ADDON .. "MarginSkins.lua")
dofile(ADDON .. "MarginLoop.lua")
dofile(ADDON .. "MarginScanner.lua")
dofile(ADDON .. "MarginErrors.lua")
dofile(ADDON .. "MarginController.lua")
dofile(ADDON .. "MarginGold.lua")
EV_GOLD = FRAMES[#FRAMES]
Minimap = CreateFrame("Frame"); Minimap.GetZoom = function() return 0 end; Minimap.GetWidth = function() return 140 end
WorldMapFrame = CreateFrame("Frame"); WorldMapFrame.GetCanvas = function() return CreateFrame("Frame") end; WorldMapFrame.GetMapID = function() return 1 end
dofile(ADDON .. "MarginRoute.lua")
dofile(ADDON .. "MarginHouse.lua")
dofile(ADDON .. "MarginScan.lua")
dofile(ADDON .. "MarginScanShare.lua")
dofile(ADDON .. "MarginAuction.lua")
dofile(ADDON .. "MarginSellQueue.lua")
dofile(ADDON .. "MarginBuyQueue.lua")
dofile(ADDON .. "MarginShop.lua")
dofile(ADDON .. "MarginUndercut.lua")
dofile(ADDON .. "MarginMail.lua")
dofile(ADDON .. "MarginProfession.lua")
dofile(ADDON .. "MarginSparkle.lua")
dofile(ADDON .. "MarginLedger.lua")
dofile(ADDON .. "MarginTrades.lua")
dofile(ADDON .. "MarginRun.lua")
dofile(ADDON .. "MarginFarm.lua")
dofile(ADDON .. "MarginParty.lua")
dofile(ADDON .. "MarginBags.lua")
dofile(ADDON .. "MarginBank.lua")
dofile(ADDON .. "MarginDrops.lua")
dofile(ADDON .. "MarginVendor.lua")
dofile(ADDON .. "MarginCooldowns.lua")
dofile(ADDON .. "MarginItems.lua")
dofile(ADDON .. "MarginShare.lua")
dofile(ADDON .. "MarginHome.lua")
dofile(ADDON .. "MarginSettings.lua")
GameTooltip = CreateFrame("Frame")
dofile(ADDON .. "MarginMinimap.lua")
dofile(ADDON .. "MarginDisenchant.lua")
dofile(ADDON .. "MarginDEQueue.lua")
dofile(ADDON .. "MarginCraftTime.lua")
dofile(ADDON .. "MarginNote.lua")
EV_GOLD.scripts.OnEvent(EV_GOLD, "PLAYER_LOGIN")

-- ---- a fake auction house (modern AH: AuctionHouseFrame + C_AuctionHouse)
LISTINGS = { [2770] = { { auctionID = 349250961, unitPrice = 900, quantity = 20 }, { auctionID = 5, unitPrice = 15000, quantity = 3 } } }
SEARCHES = {}
C_AuctionHouse = {
  GetNumCommoditySearchResults = function(id) return #(LISTINGS[id] or {}) end,
  GetCommoditySearchResultInfo = function(id, i) return (LISTINGS[id] or {})[i] end,
  HasFullCommoditySearchResults = function() return true end,
  GetBrowseResults = function() return {} end,
  MakeItemKey = function(id) return { itemID = id } end,
  GetItemKeyInfo = function() return { isCommodity = true } end,
  SendSearchQuery = function(key) SEARCHES[#SEARCHES + 1] = key.itemID end,
}
AuctionHouseFrame = CreateFrame("Frame"); AuctionHouseFrame:Show()
OPENED = {}
AuctionHouseFrame.SelectBrowseResult = function(_, r) OPENED[#OPENED + 1] = r.itemKey.itemID end
SELL = CreateFrame("Frame")
SELL_PRICE = 3000
SELL.GetItem = function() return "loc" end
SELL.GetQuantity = function() return 20 end
SELL.PriceInput = { GetAmount = function() return SELL_PRICE end, SetAmount = function(_, c) SELL_PRICE = c end }
AuctionHouseFrame.CommoditiesSellFrame = SELL
MarginScannerDB.gold.house = nil
fireAll("ADDON_LOADED", "Blizzard_AuctionHouseUI")
PANEL = MarginToolsAuctionStrip
