-- Margin Tools in the profession window: pick a recipe, choose how many to make, and add its materials to your
-- shopping list (MarginShop.lua), priced at your auction house. The list is shared by all your characters on the
-- account, so a bank alt can do the buying. Works with the profession window (TradeSkillFrame) and Enchanting's
-- window (CraftFrame). /margin prof on|off.

local MP = {}
MarginProfession = MP

local GOLD = { 0.84, 0.70, 0.42 }
local GOLDC, GREYC, GREENC = "|cffd6b26a", "|cff9d9d9d", "|cff6bd978"
local PANEL_W, PAD, ROW_H, MAX_ROWS = 290, 12, 16, 8

local function say(t) DEFAULT_CHAT_FRAME:AddMessage(GOLDC .. "Margin Tools|r: " .. t) end
local function gdb() return MarginGold and MarginGold.db and MarginGold.db() end
local function on() local d = gdb() return not (d and d.profHelp == false) end
local function coins(c) return MarginGold and MarginGold.coins and MarginGold.coins(math.floor(c + 0.5), true) or tostring(c) end
local function idOf(link) return link and tonumber(link:match("item:(%d+)")) end

-- The two windows and their functions (Classic's names).
local APIS = {
  -- The newer profession window (WoW: Forever uses this one): recipes come from C_TradeSkillUI.
  modern = { frame = "ProfessionsFrame", modern = true, offsetX = 70 },
  trade = { frame = "TradeSkillFrame", sel = "GetTradeSkillSelectionIndex", info = "GetTradeSkillInfo",
    num = "GetTradeSkillNumReagents", reagent = "GetTradeSkillReagentInfo", rlink = "GetTradeSkillReagentItemLink",
    link = "GetTradeSkillItemLink" },
  craft = { frame = "CraftFrame", sel = "GetCraftSelectionIndex", info = "GetCraftInfo",
    num = "GetCraftNumReagents", reagent = "GetCraftReagentInfo", rlink = "GetCraftReagentItemLink",
    link = "GetCraftItemLink" },
}

-- Reagents a vendor sells (from the price file): left off the list unless your auction house has them too.
-- MarginPrices.vendor: "item:copper,..." (or just "item,..." in older files). vendorPrice(id) -> copper, or 0 if
-- the price isn't known, or nil if no vendor sells it.
local vendorSet
local function vendorPrice(id)
  if not vendorSet then
    vendorSet = {}
    for i, c in tostring((MarginPrices and MarginPrices.vendor) or ""):gmatch("(%d+):?(%d*)") do vendorSet[tonumber(i)] = tonumber(c) or 0 end
  end
  return vendorSet[id]
end
local function soldByVendor(id) return vendorPrice(id) ~= nil end
MP.vendorPrice = vendorPrice
local function normal(id) return MarginAuction and MarginAuction.normal and (MarginAuction.normal(id)) end

-- The selected recipe: { name, made = item ID or nil, reagents = { {id, qty, name, have, vendor}, ... } }
-- A recipe of the newer window: the selected one, or recipe rid (for "best you can make").
local function modernRecipe(rid, info)
  if not rid then
    local PF = ProfessionsFrame
    local page = PF and PF.CraftingPage
    local form = type(page) == "table" and page.SchematicForm
    info = type(form) == "table" and type(form.GetRecipeInfo) == "function" and form:GetRecipeInfo()
    rid = type(info) == "table" and info.recipeID
  end
  info = type(info) == "table" and info or {}
  local T = C_TradeSkillUI
  if not (rid and T and T.GetRecipeSchematic) then return nil end
  local ok, sch = pcall(T.GetRecipeSchematic, rid, false)
  if not ok or type(sch) ~= "table" then return nil end
  local made = sch.outputItemID
  if not made and T.GetRecipeOutputItemData then
    local ok2, out = pcall(T.GetRecipeOutputItemData, rid)
    made = ok2 and type(out) == "table" and out.itemID or nil
  end
  local r = { name = info.name or sch.name or "?", made = made, reagents = {}, rid = rid,
    qty = math.max(1, tonumber(sch.quantityMin) or 1) }
  local BASIC = (Enum and Enum.CraftingReagentType and Enum.CraftingReagentType.Basic) or 1
  for _, slot in ipairs(sch.reagentSlotSchematics or {}) do
    local first = slot.reagents and slot.reagents[1]
    local id = first and first.itemID
    if id and (slot.reagentType == BASIC or slot.required) and (slot.quantityRequired or 0) > 0 then
      local name = C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(id)
      if not name and C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
      local have = (C_Item and C_Item.GetItemCount and C_Item.GetItemCount(id)) or (GetItemCount and GetItemCount(id)) or 0
      r.reagents[#r.reagents + 1] = { id = id, qty = slot.quantityRequired, name = name or ("Item " .. id), have = have,
        vendor = soldByVendor(id) and not normal(id) }
    end
  end
  return r
end

local recipe   -- (below)
function recipe(api, i)
  if api.modern then return modernRecipe() end
  local g = function(n) return _G[api[n]] end
  if not (g("sel") and g("info") and g("num") and g("reagent")) then return nil end
  i = i or g("sel")()
  if not i or i == 0 then return nil end
  local name, kind = g("info")(i)
  if not name or kind == "header" then return nil end
  local made = _G.GetTradeSkillNumMade and api.frame == "TradeSkillFrame" and GetTradeSkillNumMade(i) or 1
  local r = { name = name, made = g("link") and idOf(g("link")(i)), reagents = {}, index = i, qty = math.max(1, tonumber(made) or 1) }
  for k = 1, (g("num")(i) or 0) do
    local rname, _, count, have = g("reagent")(i, k)
    local id = g("rlink") and idOf(g("rlink")(i, k))
    if id and count then
      r.reagents[#r.reagents + 1] = { id = id, qty = count, name = rname or ("Item " .. id), have = have or 0,
        vendor = soldByVendor(id) and not normal(id) }
    end
  end
  return r
end

-- Profit per craft at your house: what it makes sells for (normal price, after the 5% auction cut) minus the
-- materials (auction price, or the vendor's for vendor reagents). nil if the item it makes has no price.
local AH_CUT = 0.05
local function profitOf(r)
  local sell = r and r.made and normal(r.made)
  if not sell then return nil end
  local cost, unpriced = 0, false
  for _, g in ipairs(r.reagents) do
    local each = (not g.vendor) and normal(g.id) or vendorPrice(g.id)
    if each and each > 0 then cost = cost + each * g.qty else unpriced = true end
  end
  return math.floor(sell * r.qty * (1 - AH_CUT) - cost), sell, unpriced
end
MP.profitOf = profitOf

-- "Best you can make here": the most profitable recipe you know in the open profession (looked at every 15 s at most).
local bestCache = {}
local function bestHere(which)
  local c = bestCache[which]
  local now = GetTime and GetTime() or 0
  if c and now - c.at < 15 then return c.best end
  local best
  local function consider(r)
    if not r then return end
    local p, _, unpriced = profitOf(r)
    if p and not unpriced and (not best or p > best.profit) then best = { profit = p, name = r.name, rid = r.rid, index = r.index } end
  end
  local api = APIS[which]
  if api.modern then
    local T = C_TradeSkillUI
    if T and T.GetAllRecipeIDs and T.GetRecipeInfo then
      local ok, ids = pcall(T.GetAllRecipeIDs)
      for _, rid in ipairs(ok and ids or {}) do
        local ok2, info = pcall(T.GetRecipeInfo, rid)
        if ok2 and type(info) == "table" and info.learned ~= false then consider(modernRecipe(rid, info)) end
      end
    end
  elseif _G.GetNumTradeSkills and api.frame == "TradeSkillFrame" then
    for i = 1, GetNumTradeSkills() or 0 do consider(recipe(api, i)) end
  end
  bestCache[which] = { at = now, best = best }
  return best
end

-- The recipe the newer window has selected right now (its recipeID), if any.
local function selectedRid()
  local page = ProfessionsFrame and ProfessionsFrame.CraftingPage
  local form = type(page) == "table" and page.SchematicForm
  local info = type(form) == "table" and type(form.GetRecipeInfo) == "function" and form:GetRecipeInfo()
  return type(info) == "table" and info.recipeID or nil
end
MP.selectedRid = selectedRid

local function showRecipe(which, b)
  if not b then return end
  if APIS[which].modern then
    local T = C_TradeSkillUI
    local page = ProfessionsFrame and ProfessionsFrame.CraftingPage
    local list = type(page) == "table" and page.RecipeList
    local info = b.rid and T and T.GetRecipeInfo and select(2, pcall(T.GetRecipeInfo, b.rid))
    -- 1. select it in the recipe list (scrolls to it), 2. the game's own "open recipe"
    if type(list) == "table" and type(list.SelectRecipe) == "function" and type(info) == "table" then
      pcall(list.SelectRecipe, list, info, true)
    end
    if selectedRid() ~= b.rid and b.rid and T and T.OpenRecipe then pcall(T.OpenRecipe, b.rid) end
    -- 3. still not showing: search for it by name, so it's the only one listed
    local function fallback()
      if selectedRid() == b.rid then return end
      local box = type(list) == "table" and list.SearchBox
      if type(box) == "table" and box.SetText and b.name then
        box:SetText(b.name)
        if box.GetScript and box:GetScript("OnTextChanged") then pcall(box:GetScript("OnTextChanged"), box, true) end
      end
    end
    if C_Timer and C_Timer.After then C_Timer.After(0.2, fallback) else fallback() end
  elseif b.index then
    if TradeSkillFrame_SetSelection then pcall(TradeSkillFrame_SetSelection, b.index) end
    if TradeSkillFrame_Update then pcall(TradeSkillFrame_Update) end
  end
end

-- ---------------------------------------------------------------- the panel
local panels = {}
local state = { trade = {}, craft = {}, modern = {} }   -- per window: added (message after Add), sig (what's drawn)

local function build(which)
  local api = APIS[which]
  local host = _G[api.frame]
  if panels[which] or not host then return panels[which] end
  local MA = MarginAuction
  local p = CreateFrame("Frame", "MarginToolsProfession" .. which, host)
  p:SetWidth(PANEL_W)
  p:SetPoint("TOPLEFT", host, "TOPRIGHT", api.offsetX or 6, -12)   -- the newer window has profession tabs on its right edge
  local edge = p:CreateTexture(nil, "BACKGROUND")
  edge:SetAllPoints()
  edge:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 1)
  local bg = p:CreateTexture(nil, "BORDER")
  bg:SetPoint("TOPLEFT", 1, -1)
  bg:SetPoint("BOTTOMRIGHT", -1, 1)
  bg:SetColorTexture(0.06, 0.09, 0.16, 0.97)
  p.title = p:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  if MARGIN_TITLE_FONT then p.title:SetFont(MARGIN_TITLE_FONT, 9, "") end
  p.title:SetPoint("TOPLEFT", PAD, -9)
  p.title:SetTextColor(0.73, 0.60, 0.36)
  p.title:SetText("MARGIN TOOLS \194\183 SHOPPING LIST")
  p.name = p:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  p.name:SetPoint("TOPLEFT", p.title, "BOTTOMLEFT", 0, -6)
  p.name:SetWidth(PANEL_W - 2 * PAD - 84)
  p.name:SetJustifyH("LEFT")
  p.name:SetWordWrap(false)
  p.profit = p:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  p.profit:SetPoint("TOPRIGHT", p, "TOPRIGHT", -PAD, 0)
  p.profit:SetPoint("TOP", p.name, "TOP", 0, 0)
  p.profit:SetJustifyH("RIGHT")
  p.sub = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  p.sub:SetPoint("TOPLEFT", p.name, "BOTTOMLEFT", 0, -3)
  p.sub:SetWidth(PANEL_W - 2 * PAD)
  p.sub:SetJustifyH("LEFT")
  p.best = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  p.best:SetWidth(PANEL_W - 2 * PAD - 44)
  p.best:SetJustifyH("LEFT")
  p.best:SetWordWrap(true)   -- long recipe names wrap to a second line instead of being cut off
  p.show = CreateFrame("Button", nil, p)
  p.show:SetSize(36, 14)
  p.show.text = p.show:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  p.show.text:SetPoint("RIGHT", p.show, "RIGHT", 0, 0)
  p.show.text:SetText("Show")
  p.show.text:SetTextColor(GOLD[1], GOLD[2], GOLD[3])
  p.show:SetPoint("TOPRIGHT", p, "TOPRIGHT", -PAD, 0)
  p.show:SetPoint("TOP", p.best, "TOP", 0, 0)
  p.show:SetScript("OnClick", function() showRecipe(which, state[which].best) end)
  p.rows = {}
  for k = 1, MAX_ROWS do
    local l = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    l:SetPoint("TOPLEFT", p.sub, "BOTTOMLEFT", 0, -6 - (k - 1) * ROW_H)
    l:SetJustifyH("LEFT")
    local v = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    v:SetPoint("TOPRIGHT", p, "TOPRIGHT", -PAD, 0)
    v:SetPoint("TOP", l, "TOP", 0, 0)
    v:SetJustifyH("RIGHT")
    p.rows[k] = { l = l, v = v }
  end
  p.foot = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  p.foot:SetWidth(PANEL_W - 2 * PAD)
  p.foot:SetJustifyH("LEFT")
  p.makeLabel = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  p.makeLabel:SetText("Make")
  p.make = CreateFrame("EditBox", nil, p, "InputBoxTemplate")
  p.make:SetSize(36, 20)
  p.make:SetAutoFocus(false)
  p.make:SetNumeric(true)
  p.make:SetMaxLetters(3)
  p.make:SetText("1")
  p.make:SetPoint("LEFT", p.makeLabel, "RIGHT", 10, 0)
  p.make:SetScript("OnEnterPressed", function(b) b:ClearFocus() end)
  p.make:SetScript("OnEscapePressed", function(b) b:ClearFocus() end)
  p.make:SetScript("OnTextChanged", function() state[which].sig = nil end)
  p.add = MA and MA.goldButton and MA.goldButton(p, "Add to shopping list", function() MP.add(which) end)
  if p.add then
    p.add:SetHeight(20)
    p.add:SetPoint("LEFT", p.make, "RIGHT", 10, 0)
  end
  if MarginGold and MarginGold.scale then p:SetScale(MarginGold.scale()) end
  -- drag the corner to resize (it sizes all Margin Tools windows together, like the others); stays pinned to the window
  if MarginGold and MarginGold.sizeGrip then MarginGold.sizeGrip(p, true) end
  local elapsed = 0
  p:SetScript("OnUpdate", function(_, dt)
    elapsed = elapsed + dt
    if elapsed < 0.25 then return end
    elapsed = 0
    local ok, err = pcall(MP.refresh, which)
    if not ok then MP.lastError = err if MarginErrors then pcall(MarginErrors.note, err) end end
  end)
  panels[which] = p
  return p
end

local function makeCount(p) return math.max(1, math.min(999, tonumber(p.make:GetText()) or 1)) end

function MP.refresh(which)
  local p = panels[which]
  if not p then return end
  if not on() then p:Hide() return end
  local r = recipe(APIS[which])
  if not r or #r.reagents == 0 then p:Hide() return end
  local n = makeCount(p)
  -- Only re-draw when something changed (keeps clicks on Add from being swallowed by a redraw).
  local st = state[which]
  local profit, sell, unpriced = profitOf(r)
  local best = bestHere(which)
  st.best = best
  local sig = { r.name, n, st.added or "", tostring(profit), best and (best.name .. best.profit) or "" }
  for _, g in ipairs(r.reagents) do sig[#sig + 1] = g.id .. ":" .. g.have end
  sig = table.concat(sig, "|")
  if sig == st.sig and p:IsShown() then return end
  st.sig = sig
  p.name:SetText(r.name .. (n > 1 and (GREYC .. "  \195\151" .. n .. "|r") or ""))
  if profit then
    p.profit:SetText((profit >= 0 and GREENC .. "+" or "|cffff6b6b-") .. coins(math.abs(profit)) .. "|r" .. GREYC .. " each|r")
  else
    p.profit:SetText("")
  end
  local marketName = MarginGold and MarginGold.houseLabel and (MarginGold.houseLabel():gsub(" %(.-%)$", ""):match("\194\183 (.+)$")) or nil
  p.sub:SetText(sell and (GREYC .. "Sells for ~" .. coins(sell * r.qty) .. (marketName and (" at " .. marketName) or "") ..
    (r.qty > 1 and (" (" .. r.qty .. " per craft)") or "") .. (unpriced and " \194\183 some materials have no price" or "") .. "|r")
    or (GREYC .. (r.made and "No auction price for what it makes yet." or "Makes no item to sell.") .. "|r"))
  local total, unpriced, shown = 0, false, 0
  for k, g in ipairs(r.reagents) do
    local row = p.rows[k]
    if row then
      shown = k
      local need = g.qty * n
      local each = normal(g.id)
      row.l:SetText((g.vendor and GREYC or "") .. need .. " \195\151 " .. g.name .. (g.vendor and "|r" or ""))
      if g.vendor then
        local vp = vendorPrice(g.id) or 0
        row.v:SetText(GREYC .. (vp > 0 and (coins(vp * need) .. " ") or "") .. "vendor|r")
        total = total + vp * need
      elseif each then
        row.v:SetText(coins(each * need))
        total = total + each * need
      else
        row.v:SetText(GREYC .. "no price|r")
        unpriced = true
      end
      row.l:Show()
      row.v:Show()
    end
  end
  for k = shown + 1, MAX_ROWS do p.rows[k].l:Hide() p.rows[k].v:Hide() end
  local market = MarginAuction and MarginGold and MarginGold.houseLabel and (MarginGold.houseLabel():gsub(" %(.-%)$", ""):match("\194\183 (.+)$")) or nil
  local lines = {}
  if total > 0 then
    lines[1] = "Materials: about " .. GOLDC .. coins(total) .. "|r" .. (market and (GREYC .. " at " .. market .. "|r") or "") ..
      (unpriced and (GREYC .. " + some with no price|r") or "")
  else
    lines[1] = GREYC .. "No auction prices for these materials yet.|r"
  end
  if st.added then lines[2] = GREENC .. st.added .. "|r" end
  p.foot:SetText(table.concat(lines, "\n"))
  p.foot:ClearAllPoints()
  p.foot:SetPoint("TOPLEFT", p.sub, "BOTTOMLEFT", 0, -6 - shown * ROW_H - 4)   -- under the materials list
  local bestH = 0
  p.best:ClearAllPoints()
  p.best:SetPoint("TOPLEFT", p.foot, "BOTTOMLEFT", 0, -8)
  if best and best.name ~= r.name then
    p.best:SetText(GREYC .. "Best you can make here:|r " .. best.name .. " " .. GREENC .. "+" .. coins(best.profit) .. "|r")
    p.best:Show()
    p.show:Show()
    bestH = 8 + p.best:GetStringHeight()
  else
    p.best:Hide()
    p.show:Hide()
  end
  p.makeLabel:ClearAllPoints()
  p.makeLabel:SetPoint("TOPLEFT", p.foot, "BOTTOMLEFT", 0, -12 - bestH)
  p:SetHeight(9 + 10 + 6 + p.name:GetStringHeight() + 3 + p.sub:GetStringHeight() + 6 + shown * ROW_H + 4 +
    p.foot:GetStringHeight() + bestH + 12 + 20 + 12)
  p:Show()
end

-- Add the selected recipe's materials (times "Make") to the shopping list. Vendor-only reagents are left off.
function MP.add(which)
  local p = panels[which]
  local r = p and recipe(APIS[which])
  if not (r and MarginShop and MarginShop.addTable) then return end
  local n = makeCount(p)
  local buy = {}
  for _, g in ipairs(r.reagents) do
    if not g.vendor then buy[#buy + 1] = { g.id, g.qty * n } end
  end
  local st = state[which]
  if #buy == 0 then
    st.added, st.sig = "Everything here comes from a vendor.", nil
    return
  end
  MarginShop.addTable({ make = { { r.made or 0, n, (not r.made) and r.name or nil } }, buy = buy })
  st.added, st.sig = "Added " .. n .. " \195\151 " .. r.name .. " to your shopping list.", nil
  say("added the materials for " .. n .. " \195\151 " .. r.name .. " to your shopping list. Every character on this " ..
    "account sees it, so a bank alt can buy them: Search and Buy are in the Margin Tools panel at the auction house.")
  if MarginHome and MarginHome.refresh then pcall(MarginHome.refresh) end
end

-- ---------------------------------------------------------------- wiring
local ev = CreateFrame("Frame")
for _, e in ipairs({ "ADDON_LOADED", "TRADE_SKILL_SHOW", "CRAFT_SHOW", "TRADE_SKILL_LIST_UPDATE" }) do pcall(ev.RegisterEvent, ev, e) end
ev:SetScript("OnEvent", function(_, event, name)
  if event == "ADDON_LOADED" and name ~= "Blizzard_TradeSkillUI" and name ~= "Blizzard_CraftUI" and name ~= "Blizzard_Professions" then return end
  for which in pairs(APIS) do
    local ok, err = pcall(build, which)
    if not ok then MP.lastError = err if MarginErrors then pcall(MarginErrors.note, err) end end
    if panels[which] then
      state[which].added, state[which].sig = nil, nil
      pcall(MP.refresh, which)
    end
  end
end)

-- /margin prof on|off|debug
function MP.command(rest)
  local d = gdb()
  if not d then return end
  local a = ((rest or ""):match("^(%S*)") or ""):lower()
  if a == "debug" then
    say(string.format("profession window %s (shown %s), Enchanting window %s, modern professions window %s, panels: %s / %s / %s",
      tostring(TradeSkillFrame ~= nil), tostring(TradeSkillFrame and TradeSkillFrame:IsShown()), tostring(CraftFrame ~= nil),
      tostring(ProfessionsFrame ~= nil), tostring(panels.trade ~= nil), tostring(panels.craft ~= nil), tostring(panels.modern ~= nil)))
    local r = modernRecipe()
    say("selected recipe (newer window): " .. tostring(r and r.name) .. ", " .. tostring(r and #r.reagents) .. " materials")
    if MP.lastError then say("last error: " .. tostring(MP.lastError)) end
    return
  end
  if a == "on" then d.profHelp = nil elseif a == "off" then d.profHelp = false end
  say("the shopping list in the profession window is " .. (d.profHelp == false and "OFF" or "ON") .. ". /margin prof on|off")
  for which in pairs(panels) do pcall(MP.refresh, which) end
end
