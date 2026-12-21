-- The profession window panel: the newer window (WoW: Forever) and the classic one.
dofile((arg[0]:match("^(.*)/") or ".") .. "/setup.lua")
MarginScannerDB.gold.house = "1:113"
-- normal prices at Gold Market: the cloak sells for 1g 20s; silk 15s a bolt, mana potion 4s; thread from a vendor 4s 50c
MarginPrices.normal["1:113"] = MarginPrices.normal["1:113"] .. ",4326:12000,4305:1500,3827:400,7048:20000"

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
check("recipe name", tostring(P.name.text):find("Long Silken Cloak", 1, true) ~= nil, P.name.text)
check("first material", P.rows[1].l.text == "4 \195\151 Bolt of Silk Cloth", P.rows[1].l.text)
check("vendor reagent marked", tostring(P.rows[3].v.text):find("vendor") ~= nil, P.rows[3].v.text)
check("vendor reagent priced", tostring(P.rows[3].v.text):find("4") ~= nil, P.rows[3].v.text)
-- 12000 * 0.95 = 11400 sell, minus 4*1500 + 400 + 450 = 6850 materials: +4550 (45s 50c)
local profit = MarginProfession.profitOf({ made = 4326, qty = 1, reagents = {
  { id = 4305, qty = 4 }, { id = 3827, qty = 1 }, { id = 4291, qty = 1, vendor = true } } })
check("profit per craft", profit == 4550, profit)
check("profit shown", tostring(P.profit.text):find("45") ~= nil and tostring(P.profit.text):find("+", 1, true) ~= nil, P.profit.text)
check("sells-for line", tostring(P.sub.text):find("Sells for") ~= nil, P.sub.text)
-- best you can make: two known recipes, the second pays more
C_TradeSkillUI.GetAllRecipeIDs = function() return { 3862, 3863 } end
C_TradeSkillUI.GetRecipeInfo = function(rid) return { recipeID = rid, name = rid == 3862 and "Long Silken Cloak" or "Azure Silk Hood", learned = true } end
local origSch = C_TradeSkillUI.GetRecipeSchematic
C_TradeSkillUI.GetRecipeSchematic = function(rid)
  if rid == 3863 then return { outputItemID = 7048, reagentSlotSchematics = { { reagentType = 1, quantityRequired = 2, reagents = { { itemID = 4305 } } } } } end
  return origSch(rid)
end
fireAll("TRADE_SKILL_LIST_UPDATE")   -- the game says the recipe list changed: Margin finds the best again
local opened
C_TradeSkillUI.OpenRecipe = function(rid) opened = rid end
MarginProfession.refresh("modern")
check("best you can make here", P.best.shown and tostring(P.best.text):find("Azure Silk Hood") ~= nil, P.best.text)
-- Show: the recipe list's SelectRecipe first; if the window still shows the old one, search for it by name
local selected
ProfessionsFrame.CraftingPage.RecipeList = { SelectRecipe = function(_, info) selected = info.recipeID end,
  SearchBox = { text = "", SetText = function(self, t) self.text = t end, GetScript = function() return nil end } }
P.show.scripts.OnClick(P.show)
check("Show selects it in the recipe list", selected == 3863, selected)
check("then searches for it if the window didn't switch", ProfessionsFrame.CraftingPage.RecipeList.SearchBox.text == "Azure Silk Hood",
  ProfessionsFrame.CraftingPage.RecipeList.SearchBox.text)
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
check("classic: says it was added", lastChat():find("added the materials", 1, true) ~= nil, lastChat())
-- 12/20: you already have the Runecloth (94 in the bags): it says so, not "added"
do
  local own = MarginShop.have
  MarginShop.have = function(id) return id == 14047 and 94 or 0 end
  C.add.scripts.OnClick(C.add)
  check("have it all: says so in chat", lastChat():find("already have the materials", 1, true) ~= nil, lastChat())
  MarginShop.have = own
end
-- a reagent the game lists with a vendor price but that's bought at the auction house (Red Dye): on the list
MarginPrices.prices = MarginPrices.prices or {}
MarginPrices.prices["1:113"] = MarginPrices.prices["1:113"] or {}
MarginGold.db().house = "1:113"
local realVendor = MarginPrices.vendor
MarginPrices.vendor = (MarginPrices.vendor or "") .. ",14341:50"
MarginPrices.prices["1:113"][14341] = 900
MarginShop.clear()
C.add.scripts.OnClick(C.add)
l = MarginShop.list()
local hasThread = false
for _, e in ipairs(l and l.buy or {}) do if e[1] == 14341 then hasThread = true end end
check("vendor-priced reagent with an auction price: on the list", hasThread)
MarginPrices.prices["1:113"][14341] = nil
MarginPrices.vendor = realVendor
MarginShop.clear()
-- opening the window before the game has the recipe: the panel appears as soon as it's there, with no new event
GetTradeSkillInfo = function() return nil end
MarginProfession.refresh("trade")
check("no recipe yet: panel hidden", not C.shown)
GetTradeSkillInfo = function() return "Runecloth Bag", "optimal" end   -- the recipe arrives, no event
for _ = 1, 4 do C.watch.scripts.OnUpdate(C.watch, 0.3) end
check("then it shows by itself", C.shown)
check("no errors", MarginProfession.lastError == nil, MarginProfession.lastError)
-- 8 Dec: Clear in the title bar empties the shopping list
do
  local pn = MarginToolsProfessiontrade or MarginToolsProfessionmodern
  if not MarginShop.list() then MarginShop.add("MARGIN1;house=113;buy=2589x3") end
  MarginProfession.refresh(pn == MarginToolsProfessiontrade and "trade" or "modern")
  check("Clear shows with a list", rawget(pn, "clear") and pn.clear.shown ~= false)
  rawget(pn.clear, "scripts").OnClick(pn.clear)
  check("Clear empties the list", MarginShop.list() == nil)
  -- 12/16: for 10 s it reads Undo, which brings the list back
  check("Undo in Clear's place", pn.clear.shown ~= false and pn.clear.text.text == "Undo", pn.clear.text.text)
  rawget(pn.clear, "scripts").OnClick(pn.clear)
  check("Undo brings the list back, the link says Clear", MarginShop.list() ~= nil and pn.clear.text.text == "Clear", pn.clear.text.text)
  rawget(pn.clear, "scripts").OnClick(pn.clear)
  MarginShop.undo = nil
end
-- Triple check (8 Dec)
do
  -- a material whose name loads late: "Item 14047" until the game has it, then the real name, by itself
  GetTradeSkillReagentInfo = function(_, k) return ({ nil, "Rune Thread" })[k], nil, ({ 5, 1 })[k], ({ 2, 0 })[k] end
  MarginProfession.refresh("trade")
  check("name not in yet: its number", tostring(C.rows[1].l.text):find("Item 14047", 1, true) ~= nil, C.rows[1].l.text)
  GetTradeSkillReagentInfo = function(_, k) return ({ "Runecloth", "Rune Thread" })[k], nil, ({ 5, 1 })[k], ({ 2, 0 })[k] end
  fireAll("GET_ITEM_INFO_RECEIVED", 14047)
  check("name came in: redrawn with it", tostring(C.rows[1].l.text):find("Runecloth", 1, true) ~= nil, C.rows[1].l.text)

  -- "Added ... to your shopping list" belongs to that recipe, not the next one you click
  C.add.scripts.OnClick(C.add)
  check("added: says so", tostring(C.foot.text):find("Added", 1, true) ~= nil, C.foot.text)
  GetTradeSkillInfo = function() return "Runecloth Belt", "optimal" end
  MarginProfession.refresh("trade")
  check("another recipe: no 'Added' message", not tostring(C.foot.text):find("Added", 1, true), C.foot.text)
  GetTradeSkillInfo = function() return "Runecloth Bag", "optimal" end
  MarginShop.clear()

  -- more than 8 materials: every one is in the total, and it says how many aren't listed
  local ids = { 14047, 14341, 4305, 3827, 2589, 2592, 4306, 4338, 14256, 7078 }
  GetTradeSkillNumReagents = function() return #ids end
  GetTradeSkillReagentInfo = function(_, k) return "R" .. k, nil, 1, 0 end
  GetTradeSkillReagentItemLink = function(_, k) return "|Hitem:" .. ids[k] .. "::|h" end
  MarginProfession.refresh("trade")
  check("10 materials: 2 more not listed", tostring(C.foot.text):find("2 more not listed", 1, true) ~= nil, C.foot.text)
  GetTradeSkillNumReagents = function() return 2 end
  GetTradeSkillReagentInfo = function(_, k) return ({ "Runecloth", "Rune Thread" })[k], nil, ({ 5, 1 })[k], ({ 2, 0 })[k] end
  GetTradeSkillReagentItemLink = function(_, k) return "|Hitem:" .. ({ 14047, 14341 })[k] .. "::|h" end
  MarginProfession.refresh("trade")
end
-- Craft all now, classic window: the recipe is found by name (its place moves when headers fold)
do
  local made
  DoTradeSkill = function(i, n) made = i .. "x" .. n end
  GetNumTradeSkills = function() return 5 end
  local names = { "Cloth", "Bolt of Linen Cloth", "Tailoring", "Runecloth Bag", "Runecloth Belt" }
  GetTradeSkillInfo = function(i) return names[i], (i == 1 or i == 3) and "header" or "optimal" end
  check("craft by name when the place moved", MarginProfession.craftAll("trade", { index = 2, name = "Runecloth Bag", can = 4 }) and made == "4x4", made)
  made = nil
  check("not in the list: nothing crafted", MarginProfession.craftAll("trade", { index = 2, name = "Mooncloth Robe", can = 2 }) == false and made == nil)
  check("says why", lastChat():find("couldn't find Mooncloth Robe", 1, true) ~= nil, lastChat())
  GetTradeSkillInfo = function() return "Runecloth Bag", "optimal" end
end
-- One look (8 Dec): the recipe name in its quality colour, Show a gold pill, the x hides it until the window reopens
do
  local oldQ = C_Item.GetItemQualityByID
  C_Item.GetItemQualityByID = function() return 2 end
  ITEM_QUALITY_COLORS = ITEM_QUALITY_COLORS or {}
  ITEM_QUALITY_COLORS[2] = { hex = "|cff1eff00" }
  MarginProfession.refresh("trade")
  check("recipe name in its quality colour", tostring(C.name.text):find("|cff1eff00Runecloth Bag", 1, true) ~= nil, C.name.text)
  check("title: grey after the dot", tostring(C.title.text):find(MarginUI.S.grey, 1, true) ~= nil, C.title.text)
  C_Item.GetItemQualityByID = oldQ
  local xb = rawget(C, "close")
  check("an x in the title bar", xb ~= nil)
  rawget(xb, "scripts").OnClick(xb)
  check("x: hidden", not C.shown)
  MarginProfession.refresh("trade")
  for _ = 1, 4 do C.watch.scripts.OnUpdate(C.watch, 0.3) end
  check("stays hidden while the window is open", not C.shown)
  local h = rawget(TradeSkillFrame, "hooks")
  if h and h.OnShow then h.OnShow(TradeSkillFrame) end   -- the window opened again
  MarginProfession.refresh("trade")
  check("back when the window opens again", C.shown)
  check("no errors", MarginProfession.lastError == nil, MarginProfession.lastError)
end
done()
