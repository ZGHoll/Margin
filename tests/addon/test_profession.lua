-- The profession window panel: the newer window (WoW: Forever) and the classic one.
dofile((arg[0]:match("^(.*)/") or ".") .. "/setup.lua")
MarginScannerDB.gold.house = "1:113"

-- newer window (ProfessionsFrame + C_TradeSkillUI)
ProfessionsFrame = CreateFrame("Frame"); ProfessionsFrame:Show()
ProfessionsFrame.CraftingPage = { SchematicForm = { GetRecipeInfo = function() return { recipeID = 3862, name = "Long Silken Cloak" } end } }
Enum = Enum or {}; Enum.CraftingReagentType = { Basic = 1 }
C_TradeSkillUI = { GetRecipeSchematic = function() return { outputItemID = 4326, reagentSlotSchematics = {
  { reagentType = 1, quantityRequired = 4, reagents = { { itemID = 4305 } } },
  { reagentType = 1, quantityRequired = 1, reagents = { { itemID = 3827 } } },
  { reagentType = 1, quantityRequired = 1, reagents = { { itemID = 4291 } } } } } end }
fireAll("ADDON_LOADED", "Blizzard_Professions")
local P = MarginToolsProfessionmodern
check("panel built for the newer window", P ~= nil)
MarginProfession.refresh("modern")
check("panel shows", P.shown)
check("recipe name", P.name.text == "Long Silken Cloak", P.name.text)
check("first material", P.rows[1].l.text == "4 \195\151 Bolt of Silk Cloth", P.rows[1].l.text)
check("vendor reagent marked", tostring(P.rows[3].v.text):find("vendor") ~= nil, P.rows[3].v.text)
P.make:SetText("2"); P.make.scripts.OnTextChanged(P.make)
MarginProfession.refresh("modern")
check("Make 2 doubles amounts", P.rows[1].l.text == "8 \195\151 Bolt of Silk Cloth", P.rows[1].l.text)
P.add.scripts.OnClick(P.add)
local l = MarginShop.list()
check("added to the shopping list", l and #l.buy == 2, l and #l.buy)
check("vendor reagent left off", l and l.buy[1][1] == 4305 and l.buy[2][1] == 3827)
check("craft recorded", l and l.make[1][1] == 4326 and l.make[1][2] == 2)
MarginShop.clear()

-- classic window (TradeSkillFrame + GetTradeSkill*)
TradeSkillFrame = CreateFrame("Frame"); TradeSkillFrame:Show()
GetTradeSkillSelectionIndex = function() return 3 end
GetTradeSkillInfo = function() return "Runecloth Bag", "optimal" end
GetTradeSkillNumReagents = function() return 2 end
GetTradeSkillReagentInfo = function(_, k) return ({ "Runecloth", "Rune Thread" })[k], nil, ({ 5, 1 })[k], ({ 2, 0 })[k] end
GetTradeSkillReagentItemLink = function(_, k) return "|Hitem:" .. ({ 14047, 14341 })[k] .. "::|h" end
GetTradeSkillItemLink = function() return "|Hitem:14046::|h" end
fireAll("ADDON_LOADED", "Blizzard_TradeSkillUI")
local C = MarginToolsProfessiontrade
MarginProfession.refresh("trade")
check("classic panel shows", C and C.shown)
C.add.scripts.OnClick(C.add)
l = MarginShop.list()
check("classic: added without the vendor thread", l and #l.buy == 1 and l.buy[1][1] == 14047)
check("no errors", MarginProfession.lastError == nil, MarginProfession.lastError)
done()
