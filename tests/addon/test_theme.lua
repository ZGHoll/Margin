-- Graphite theme: with it chosen, no window Margin builds uses the navy and gold of the Margin theme.
dofile((arg[0]:match("^(.*)/") or ".") .. "/setup.lua")
local UI = MarginUI
check("Margin is the default theme", UI.themeName() == "margin" and UI.S.gold == "|cffd6b26a")
-- your saved choice is applied when your settings load
MarginScannerDB.gold.theme = "graphite"
fireAll("ADDON_LOADED", "MarginScanner")
check("saved Graphite applied", UI.themeName() == "graphite", UI.themeName())
check("shared colour tables changed in place", UI.C.gold[1] == UI.THEMES.graphite.gold[1] and UI.C.navy[1] == UI.THEMES.graphite.navy[1], UI.C.gold[1])
check("text colour codes too", UI.S.gold == UI.THEMES.graphite.S.gold and UI.S.gold ~= "|cffd6b26a", UI.S.gold)

local MARGIN = UI.THEMES.margin
local function isMargin(r, g, b)
  for _, key in ipairs({ "gold", "goldHi", "goldDim", "goldFill", "navy", "navy2", "navy3", "line", "grey", "btn", "btn2", "bar", "gradTop", "gradBottom" }) do
    local c = MARGIN[key]
    if r and math.abs(r - c[1]) < 0.002 and math.abs(g - c[2]) < 0.002 and math.abs(b - c[3]) < 0.002 then return key end
  end
end
COLOR_LOG = {}
CHAT = {}
-- open every window and panel
pcall(MarginHome.toggle)
pcall(MarginHome.refresh)
pcall(MarginSettings.open)
pcall(MarginShop.open)
pcall(MarginHome.uploadCode)
pcall(MarginGold.command, "show", "")
pcall(MarginGold.command, "runs", "")
pcall(SlashCmdList.MARGINSCANNER, "about")
pcall(SlashCmdList.MARGINSCANNER, "help")
-- auction house panel (and its undercut section), profession panel, mailbox bar, a farm route, the ledger
pcall(fireAll, "AUCTION_HOUSE_SHOW")
pcall(MarginAuction.redraw)
ProfessionsFrame = CreateFrame("Frame"); ProfessionsFrame:Show()
ProfessionsFrame.CraftingPage = { SchematicForm = { GetRecipeInfo = function() return { recipeID = 3862, name = "Long Silken Cloak" } end } }
Enum = Enum or {}; Enum.CraftingReagentType = { Basic = 1 }
C_TradeSkillUI = { GetRecipeSchematic = function() return { outputItemID = 4326, reagentSlotSchematics = {
  { reagentType = 1, quantityRequired = 4, reagents = { { itemID = 4305 } } } } } end }
pcall(fireAll, "ADDON_LOADED", "Blizzard_Professions")
pcall(MarginProfession.refresh, "modern")
MailFrame = MailFrame or CreateFrame("Frame"); MailFrame:Show()
GetInboxNumItems = function() return 1 end
GetInboxHeaderInfo = function() return nil, nil, "Horde Auction House", "Auction successful: Copper Ore", 5000, 0, 1, 0 end
GetInboxInvoiceInfo = function() return "seller", "Copper Ore" end
pcall(fireAll, "MAIL_SHOW")
local r = MarginRoutes and MarginRoutes[1]
if r then pcall(MarginRoute.start, r, true) end
pcall(MarginGold.command, "ledger", "")
pcall(MarginCooldowns.toast, { "Mooncloth on Suln" })
local bad = {}
for _, c in ipairs(COLOR_LOG) do
  local key = isMargin(c[2], c[3], c[4])
  if key then bad[#bad + 1] = c[1] .. ":" .. key end
end
print("colour calls checked: " .. #COLOR_LOG) check("no navy or gold colours drawn in Graphite", #bad == 0, table.concat(bad, ", "))
local stale = {}
for _, o in ipairs(ALLOBJS) do
  local t = rawget(o, "text")
  if type(t) == "string" and (t:find("cffd6b26a") or t:find("cff9ba2b8") or t:find("cfff3dc9a")) then stale[#stale + 1] = t:sub(1, 50) end
end
for _, m in ipairs(CHAT) do if m:find("cffd6b26a") then stale[#stale + 1] = m:sub(1, 50) end end
check("no Margin-gold text in Graphite", #stale == 0, table.concat(stale, " | "))
-- choosing a theme: saved, takes a /reload
MarginGold.command("theme", "margin")
check("/margin theme margin saves the default", MarginScannerDB.gold.theme == nil)
MarginGold.command("theme", "graphite")
check("/margin theme graphite saves it", MarginScannerDB.gold.theme == "graphite")
MarginGold.command("theme", "margin")
check("a theme change asks to reload in a window", MarginToolsReloadPrompt and MarginToolsReloadPrompt.shown and
  tostring(MarginToolsReloadPrompt.title.text):find("MARGIN THEME") ~= nil, MarginToolsReloadPrompt and MarginToolsReloadPrompt.title.text)
done()
