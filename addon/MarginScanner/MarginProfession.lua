-- Margin Tools in the profession window: pick a recipe, choose how many to make, and add its materials to your
-- shopping list (MarginShop.lua), priced at your auction house. The list is shared by all your characters on the
-- account, so a bank alt can do the buying. Works with the profession window (TradeSkillFrame) and Enchanting's
-- window (CraftFrame). /margin prof on|off.

local ns = select(2, ...)   -- Margin Tools' own table: what the files share, so none of it is global
local MP = {}
ns.MarginProfession = MP

local GOLD = ns.MarginUI.C.gold
local GOLDC, GREYC, GREENC = "|cffd6b26a", "|cff9ba2b8", "|cff6bd978"
ns.MarginUI.onTheme(function(S) GOLDC = S.gold GREYC = S.grey end)   -- colour theme
local PANEL_W, PAD, ROW_H, MAX_ROWS = 290, 12, 16, 8

local function say(t) DEFAULT_CHAT_FRAME:AddMessage(GOLDC .. "Margin Tools|r: " .. t) end
local function gdb() return ns.MarginGold and ns.MarginGold.db and ns.MarginGold.db() end
local function on() local d = gdb() return not (d and d.profHelp == false) and (not ns.MarginUI.on or ns.MarginUI.on("craft")) end
local function coins(c) return ns.MarginGold and ns.MarginGold.coins and ns.MarginGold.coins(math.floor(c + 0.5), true) or tostring(c) end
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
    for i, c in tostring((ns.MarginPrices and ns.MarginPrices.vendor) or ""):gmatch("(%d+):?(%d*)") do vendorSet[tonumber(i)] = tonumber(c) or 0 end
  end
  return vendorSet[id]
end
local function soldByVendor(id) return vendorPrice(id) ~= nil end
MP.vendorPrice = vendorPrice
local function normal(id) return ns.MarginAuction and ns.MarginAuction.normal and (ns.MarginAuction.normal(id)) end
-- Any auction house price for it at your house (its normal price, or just the latest one). A reagent counts as
-- "from a vendor" (left off the shopping list) only when no auction house price is known at all: some reagents
-- the game lists with a vendor price are really bought at the auction house on Forever (Red Dye, for one).
local function onAH(id)
  if normal(id) then return true end
  local d = gdb()
  local P = ns.MarginPrices and ns.MarginPrices.prices
  local p = d and d.house and P and P[d.house] and P[d.house][id]
  if p and p > 0 then return true end
  return ns.MarginAuction and ns.MarginAuction.seenLow and ns.MarginAuction.seenLow(id) ~= nil or false
end
-- Its auction house price each: the normal price, else the latest one at your house.
local function ahEach(id)
  local n = normal(id)
  if n then return n end
  local d = gdb()
  local P = ns.MarginPrices and ns.MarginPrices.prices
  local p = d and d.house and P and P[d.house] and P[d.house][id]
  return (p and p > 0) and p or nil
end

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
        vendor = soldByVendor(id) and not onAH(id) }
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
        vendor = soldByVendor(id) and not onAH(id) }
    end
  end
  return r
end

-- Profit per craft at your house: what it makes sells for (normal price, after the 5% auction cut) minus the
-- materials (auction price, or the vendor's for vendor reagents). The cut is 15% at a Blackwater house. nil if the item it makes has no price.
local AH_CUT = 0.05
local function profitOf(r)
  local sell = r and r.made and normal(r.made)
  if not sell then return nil end
  local cost, unpriced = 0, false
  for _, g in ipairs(r.reagents) do
    local each = (not g.vendor) and ahEach(g.id) or vendorPrice(g.id)
    if each and each > 0 then cost = cost + each * g.qty else unpriced = true end
  end
  local d = gdb()
  local cut = (d and d.house and ns.MarginGold and ns.MarginGold.cutFor) and ns.MarginGold.cutFor(d.house) or AH_CUT   -- 15% at Blackwater
  return math.floor(sell * r.qty * (1 - cut) - cost), sell, unpriced
end
MP.profitOf = profitOf

-- "Best you can make here": the most profitable recipe you know in the open profession (looked at every 15 s at most).
local bestCache = {}
-- "Best you can make here": worked out when the window opens and when your recipes or auction house change, never
-- on a timer, and in small steps (40 recipes a frame) so the window never stutters. Until it's done the panel keeps
-- the last answer.
local BEST_STEP = 40
local bestJob = {}
local function bestKey()
  local d = gdb()
  return tostring(d and d.house or "")
end
local function bestIds(which)
  local api = APIS[which]
  if api.modern then
    local T = C_TradeSkillUI
    if T and T.GetAllRecipeIDs and T.GetRecipeInfo then
      local ok, ids = pcall(T.GetAllRecipeIDs)
      return ok and type(ids) == "table" and ids or {}
    end
    return {}
  elseif _G.GetNumTradeSkills and api.frame == "TradeSkillFrame" then
    local ids = {}
    for i = 1, GetNumTradeSkills() or 0 do ids[i] = i end
    return ids
  end
  return {}
end
local function bestStep(which, job)
  if bestJob[which] ~= job then return end   -- replaced by a newer one
  local api, n = APIS[which], 0
  while job.i <= #job.ids and n < BEST_STEP do
    local id = job.ids[job.i]
    job.i, n = job.i + 1, n + 1
    local r
    if api.modern then
      local ok2, info = pcall(C_TradeSkillUI.GetRecipeInfo, id)
      if ok2 and type(info) == "table" and info.learned ~= false then r = modernRecipe(id, info) end
    else
      r = recipe(api, id)
    end
    if r then
      if r.made then job.byMade[r.made] = r end   -- for "Ready to craft"
      local p, _, unpriced = profitOf(r)
      if p and not unpriced and (not job.best or p > job.best.profit) then job.best = { profit = p, name = r.name, rid = r.rid, index = r.index } end
    end
  end
  if job.i <= #job.ids then
    if C_Timer and C_Timer.After then
      C_Timer.After(0, function()
        if ns.MarginUI then ns.MarginUI.timed("profession best craft", bestStep, which, job) else bestStep(which, job) end
      end)
    end
    return
  end
  bestJob[which] = nil
  local prof, level = MP.profName(which)
  if prof ~= job.prof then MP.findBest(which) return end   -- another profession was opened meanwhile: read that one
  if ns.MarginRequests and MP.isMine() then pcall(ns.MarginRequests.learn, prof, job.byMade, level) end   -- (what others can ask you for)
  bestCache[which] = { key = job.key, best = job.best, byMade = job.byMade }
  if MP.redraw then MP.redraw(which) end
end
-- The open profession is yours, not a link someone posted, a guild's or an NPC's.
function MP.isMine()
  local T = C_TradeSkillUI
  for _, f in ipairs({ "IsTradeSkillLinked", "IsTradeSkillGuild", "IsTradeSkillGuildMember", "IsNPCCrafting" }) do
    if T and type(T[f]) == "function" then
      local ok, v = pcall(T[f])
      if ok and v == true then return false end
    end
  end
  return true
end
function MP.profName(which)
  local T = C_TradeSkillUI
  if APIS[which].modern and T and type(T.GetBaseProfessionInfo) == "function" then
    local ok, i = pcall(T.GetBaseProfessionInfo)
    if ok and type(i) == "table" and type(i.professionName) == "string" and i.professionName ~= "" then return i.professionName, tonumber(i.skillLevel) end
  end
  return which
end
function MP.findBest(which)
  local job = { ids = bestIds(which), i = 1, key = bestKey(), byMade = {}, prof = (MP.profName(which)) }
  bestJob[which] = job
  if ns.MarginUI then ns.MarginUI.timed("profession best craft", bestStep, which, job) else bestStep(which, job) end
end
local function bestHere(which)
  local c = bestCache[which]
  if (not c or c.stale or c.key ~= bestKey()) and not bestJob[which] then MP.findBest(which) c = bestCache[which] end
  return c and c.best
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
local readyBoxes = {}   -- (the Ready to craft box per window; the panel's x hides it too)
local state = { trade = {}, craft = {}, modern = {} }   -- per window: added (message after Add), sig (what's drawn)

local function onTop(f, host) if ns.MarginUI and ns.MarginUI.above then ns.MarginUI.above(f, host) end end

local function build(which)
  local api = APIS[which]
  local host = _G[api.frame]
  if panels[which] or not host then return panels[which] end
  local MA = ns.MarginAuction
  local p = CreateFrame("Frame", "MarginToolsProfession" .. which, host)
  p:SetWidth(PANEL_W)
  onTop(p, host)
  p:SetPoint("TOPLEFT", host, "TOPRIGHT", api.offsetX or 6, -12)   -- the newer window has profession tabs on its right edge
  if ns.MarginUI and ns.MarginUI.movable then ns.MarginUI.movable(p, "profession") end   -- drag it anywhere; it remembers
  local edge = p:CreateTexture(nil, "BACKGROUND")
  edge:SetAllPoints()
  edge:SetColorTexture(ns.MarginUI.rgb("line", 1))
  local bg = p:CreateTexture(nil, "BORDER")
  bg:SetPoint("TOPLEFT", 1, -1)
  bg:SetPoint("BOTTOMRIGHT", -1, 1)
  bg:SetColorTexture(ns.MarginUI.rgb("navy", 1))
  if ns.MarginUI and ns.MarginUI.roundTexture(edge, 6, ns.MarginUI.rgb("line", 1)) then ns.MarginUI.roundTexture(bg, 6, ns.MarginUI.rgb("navy", 1)) end
  p.title = p:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  if ns.MARGIN_TITLE_FONT then p.title:SetFont(ns.MARGIN_TITLE_FONT, 9, "") end
  p.title:SetText("MARGIN TOOLS " .. GREYC .. "\194\183 SHOPPING LIST|r")
  p.band = ns.MarginUI.titleBand(p, p.title, PAD)
  -- x: hidden until the profession window opens again (like the auction house panel); Clear sits left of it
  p.close = ns.MarginUI.close(p, function() MP.closed[which] = true p:Hide() if readyBoxes[which] then readyBoxes[which]:Hide() end end)
  -- Clear: empty the shopping list (only while there's one)
  p.clear = CreateFrame("Button", nil, p)
  p.clear:SetSize(34, 14)
  if p.close then p.clear:SetPoint("RIGHT", p.close, "LEFT", -6, 0) else p.clear:SetPoint("RIGHT", p.band or p, "RIGHT", -PAD + 2, 0) end
  if not p.band then p.clear:ClearAllPoints() p.clear:SetPoint("TOPRIGHT", -PAD, -6) end
  p.clear:SetFrameLevel(p:GetFrameLevel() + 5)
  p.clear.text = p.clear:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  ns.MarginUI.buttonFont(p.clear.text, 10)   -- (every title-bar link: the button font at 10)
  p.clear.text:SetPoint("RIGHT")
  p.clear.text:SetText("Clear")
  p.clear.text:SetTextColor(ns.MarginUI.rgb("gold"))
  p.clear:SetScript("OnClick", function()
    local MS = ns.MarginShop
    if MS and MS.canUndo and MS.canUndo() then MS.undoClear() MP.refresh(which) return end   -- (Undo, 10 s after Clear)
    if MS then if MS.cancel then pcall(MS.cancel) end MS.clear() end
    state[which].added, state[which].sig = nil, nil
    MP.refresh(which)
    if MP.refreshReady then pcall(MP.refreshReady, which) end
  end)
  if ns.MarginUI then ns.MarginUI.pad(p.clear, 4) ns.MarginUI.press(p.clear, p.clear.text) end
  p.name = p:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  p.name:SetPoint("TOPLEFT", p.title, "BOTTOMLEFT", 0, -10)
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
  p.best:SetWidth(PANEL_W - 2 * PAD - 64)   -- (room for the Show pill)
  p.best:SetJustifyH("LEFT")
  p.best:SetWordWrap(true)   -- long recipe names wrap to a second line instead of being cut off
  -- Show: the same gold pill as Ready to craft's (8 Dec: one kind of button)
  p.show = MA and MA.goldButton and MA.goldButton(p, "Show", function() showRecipe(which, state[which].best) end) or CreateFrame("Button", nil, p)
  p.show:SetHeight(20)
  p.show:SetPoint("TOPRIGHT", p, "TOPRIGHT", -PAD, 0)
  p.show:SetPoint("TOP", p.best, "TOP", 0, 3)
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
  if ns.MarginGold and ns.MarginGold.scale then p:SetScale(ns.MarginGold.scale()) end
  -- drag the corner to resize (it sizes all Margin Tools windows together, like the others); stays pinned to the window
  if ns.MarginGold and ns.MarginGold.sizeGrip then ns.MarginGold.sizeGrip(p, true) end
  -- Redraws come from events (recipe list, bags) and from picking another recipe; this only looks, 4 times a
  -- second, whether the selected recipe changed (one cheap call) and redraws at once when it did.
  -- The watcher is its own frame on the profession window, not the panel: the panel hides when there's no recipe
  -- to show yet (as the window opens, before the game has the recipe), and a hidden frame's OnUpdate doesn't run,
  -- so the panel used to wait for the next game event to appear. While it's hidden, it also looks again twice a
  -- second, so it appears as soon as the recipe is there. Runs only while the profession window is open.
  local elapsed, lastSel, retry = 0, nil, 0
  local watch = CreateFrame("Frame", nil, host)
  watch:SetScript("OnUpdate", function(_, dt)
    elapsed = elapsed + dt
    if elapsed < 0.25 then return end
    elapsed = 0
    local sel = MP.selectionKey(which)
    if sel ~= lastSel then lastSel = sel retry = 0 MP.redraw(which) return end
    if not p:IsShown() and on() and not MP.closed[which] then
      retry = retry + 1
      if retry % 2 == 0 then MP.redraw(which) end
    end
  end)
  p.watch = watch
  if host.HookScript then host:HookScript("OnShow", function() MP.closed[which] = nil end) end   -- opened again: back
  p.make:HookScript("OnTextChanged", function() MP.redraw(which) end)
  panels[which] = p
  return p
end

local function makeCount(p) return math.max(1, math.min(999, tonumber(p.make:GetText()) or 1)) end

-- ---------------------------------------------------------------- ready to craft (1.6.0)
-- What your shopping list was for (MarginShop.crafts), when this profession knows the recipe and your bags hold the
-- materials: "Long Silken Cloak x3 · +45s each", with Show. Under the panel, only when something is ready.
-- Settings > Professions, or /margin craftnext on|off.
local function readyOn() local d = gdb() return not (d and d.craftNext == false) end
local function readyBox(which)
  if readyBoxes[which] then return readyBoxes[which] end
  local host = _G[APIS[which].frame]
  if not host then return nil end
  local b = CreateFrame("Frame", nil, host, BackdropTemplateMixin and "BackdropTemplate" or nil)
  onTop(b, host)
  b:SetWidth(PANEL_W)
  b:SetHeight(50)
  if b.SetBackdrop then
    b:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
    b:SetBackdropColor(ns.MarginUI.rgb("navy", 1))
    b:SetBackdropBorderColor(ns.MarginUI.rgb("line", 1))
  end
  if ns.MarginUI then ns.MarginUI.round(b, 6) end
  b.title = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  if ns.MARGIN_TITLE_FONT then b.title:SetFont(ns.MARGIN_TITLE_FONT, 9, "") end
  b.band = ns.MarginUI.titleBand(b, b.title, PAD)
  b.name = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  b.name:SetPoint("TOPLEFT", b.title, "BOTTOMLEFT", 0, -10)
  b.name:SetPoint("RIGHT", b, "RIGHT", -PAD, 0)
  b.name:SetJustifyH("LEFT")
  b.name:SetWordWrap(false)
  b.sub = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  b.sub:SetPoint("TOPLEFT", b.name, "BOTTOMLEFT", 0, -2)
  b.sub:SetPoint("RIGHT", b, "RIGHT", -PAD, 0)
  b.sub:SetJustifyH("LEFT")
  b.sub:SetWordWrap(false)
  local G = ns.MarginAuction and ns.MarginAuction.goldButton
  -- Craft all now (8 Dec): makes as many as your materials allow, from this click, and opens the timer
  b.craft = G and G(b, "Craft all now", function() MP.craftAll(which, b.recipe) end, nil, true) or CreateFrame("Button", nil, b)
  b.craft:SetHeight(20)
  b.craft:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -PAD, 8)
  b.show = G and G(b, "Show", function()
    if not b.recipe then return end
    showRecipe(which, b.recipe)
    -- and how many you can make goes in the game's count box, so Create All / Create is one click (8 Dec)
    local n = b.recipe.can
    local function fill()
      if not n or n < 1 then return end
      local page = ProfessionsFrame and ProfessionsFrame.CraftingPage
      local box = type(page) == "table" and page.CreateMultipleInputBox
      if type(box) == "table" and type(box.SetValue) == "function" then pcall(box.SetValue, box, n) return end
      local tb = _G.TradeSkillInputBox
      if type(tb) == "table" and tb.SetNumber then pcall(tb.SetNumber, tb, n) end
    end
    if C_Timer and C_Timer.After then C_Timer.After(0.3, fill) else fill() end
  end, true) or CreateFrame("Button", nil, b)
  b.show:SetHeight(20)
  ns.MarginUI.before(b.show, b.craft)   -- beside Craft all now, on the bottom row
  b.done = CreateFrame("Button", nil, b)
  b.done:SetSize(34, 14)
  b.done:SetPoint("RIGHT", b.band or b, "RIGHT", -PAD + 2, 0)   -- in the title bar, like Clear
  b.done.text = b.done:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  ns.MarginUI.buttonFont(b.done.text, 10)
  b.done.text:SetPoint("RIGHT")
  b.done.text:SetText("Done")
  b.done.text:SetTextColor(ns.MarginUI.rgb("gold"))
  b.done:SetScript("OnClick", function() if b.craftId and ns.MarginShop then ns.MarginShop.dropCraft(b.craftId) MP.refreshReady(which) end end)
  if ns.MarginUI then ns.MarginUI.pad(b.done, 4) ns.MarginUI.press(b.done, b.done.text) end
  b:Hide()
  readyBoxes[which] = b
  return b
end

-- Craft all now: as many as your bags allow (what the box says), from your click. The newer window crafts by recipe;
-- the classic one by its place in the list, which moves when headers fold, so it's found again by name first (a
-- wrong place would craft another recipe). Then the timer opens.
function MP.craftAll(which, rec)
  if not (rec and rec.can and rec.can > 0) then return false end
  if InCombatLockdown and InCombatLockdown() then say("crafting has to wait until the fight is over.") return false end
  local api = APIS[which]
  local ok = false
  if api.modern then
    local T = C_TradeSkillUI
    if rec.rid and T and T.CraftRecipe then ok = pcall(T.CraftRecipe, rec.rid, rec.can) end
  elseif api.frame == "TradeSkillFrame" and _G.DoTradeSkill and _G.GetTradeSkillInfo then
    local idx = rec.index
    if not (idx and GetTradeSkillInfo(idx) == rec.name) then
      idx = nil
      for i = 1, (GetNumTradeSkills and GetNumTradeSkills() or 0) do
        local n, kind = GetTradeSkillInfo(i)
        if n == rec.name and kind ~= "header" then idx = i break end
      end
    end
    if not idx then say("couldn't find " .. tostring(rec.name) .. " in the list. Clear the search or open its section, then try again.") return false end
    ok = pcall(DoTradeSkill, idx, rec.can)
  end
  if ok and ns.MarginCraftTime and ns.MarginCraftTime.open then ns.MarginCraftTime.open(rec.can, rec.name) end
  return ok
end

-- How many crafts your bags hold the materials for.
local function craftable(r)
  local can = math.huge
  for _, g in ipairs(r.reagents or {}) do
    local have = ns.MarginShop and ns.MarginShop.have and ns.MarginShop.have(g.id) or 0
    can = math.min(can, math.floor(have / math.max(g.qty or 1, 1)))
  end
  return can == math.huge and 0 or can
end

function MP.refreshReady(which)
  local b = readyBox(which)
  if not b then return end
  local host = _G[APIS[which].frame]
  if not (readyOn() and on() and not MP.closed[which] and host and host:IsShown() and ns.MarginShop and ns.MarginShop.crafts) then b:Hide() return end
  local cache = bestCache[which]
  local byMade = cache and cache.byMade or {}
  local first, more = nil, 0
  for _, c in ipairs(ns.MarginShop.crafts()) do
    local r = byMade[c.id]
    if r then
      local left = ns.MarginShop.craftsLeft(c, r.qty)
      if left <= 0 then
        ns.MarginShop.dropCraft(c.id)   -- crafted: done
      else
        local can = math.min(left, craftable(r))
        if can > 0 then
          if not first then first = { c = c, r = r, can = can } else more = more + 1 end
        end
      end
    end
  end
  if not first then b:Hide() return end
  local set = function(fs, t) if ns.MarginUI then ns.MarginUI.setText(fs, t) else fs:SetText(t) end end
  set(b.title, "READY TO CRAFT" .. (more > 0 and (GREYC .. " \194\183 +" .. more .. " MORE|r") or ""))
  set(b.name, first.r.name .. " \195\151" .. first.can)
  local profit = profitOf(first.r)
  set(b.sub, GREYC .. "You have the materials" .. (profit and ((profit >= 0 and (" \194\183 " .. GREENC .. "+") or " \194\183 |cffff6b6b-") .. coins(math.abs(profit)) .. "|r" .. GREYC .. " each") or "") .. "|r")
  b.recipe = { rid = first.r.rid, name = first.r.name, index = first.r.index, can = first.can }
  b.craftId = first.c.id
  local p = panels[which]
  -- Same window size as the profession panel, and as wide as it, right under it.
  if ns.MarginGold and ns.MarginGold.scale then b:SetScale(ns.MarginGold.scale()) end
  b:ClearAllPoints()
  if p and p:IsShown() then
    b:SetPoint("TOPLEFT", p, "BOTTOMLEFT", 0, -6)
    b:SetPoint("TOPRIGHT", p, "BOTTOMRIGHT", 0, -6)
  else
    b:SetWidth(PANEL_W)
    b:SetPoint("TOPLEFT", host, "TOPRIGHT", APIS[which].offsetX or 6, -12)
  end
  b:SetHeight(7 + math.max(b.title:GetStringHeight(), 10) + 10 + b.name:GetStringHeight() + 2 + b.sub:GetStringHeight() + 8 + 20 + 8)
  if b.craft then b.craft:SetShown(APIS[which].modern or APIS[which].frame == "TradeSkillFrame") end
  b:Show()
end

MP.closed = {}   -- which -> true: its x was clicked; back when the profession window opens again
-- With the panel off nothing else reads your recipes: read once for craft requests.
function MP.learnOpen()
  if on() then return end
  for which, api in pairs(APIS) do
    local host = _G[api.frame]
    if host and host:IsShown() and not bestJob[which] then MP.findBest(which) end
  end
end
function MP.refreshAll() for which in pairs(panels) do MP.refresh(which) end end
function MP.refresh(which)
  local p = panels[which]
  if not p then return end
  if not on() or MP.closed[which] then p:Hide() return end
  local r = recipe(APIS[which])
  if not r or #r.reagents == 0 then p:Hide() return end
  local n = makeCount(p)
  -- Only re-draw when something changed (keeps clicks on Add from being swallowed by a redraw).
  local st = state[which]
  if p.clear then
    local MS = ns.MarginShop
    local undo = MS and MS.canUndo and MS.canUndo()
    p.clear:SetShown((MS and MS.list and MS.list() or undo) and true or false)
    ns.MarginUI.setText(p.clear.text, undo and "Undo" or "Clear")
  end
  local profit, sell, unpriced = profitOf(r)
  local best = bestHere(which)
  st.best = best
  -- the message after Add belongs to that recipe: another recipe doesn't show it (8 Dec)
  local added = (st.added and st.addedFor == r.name) and st.added or nil
  local q = r.made and C_Item and C_Item.GetItemQualityByID and C_Item.GetItemQualityByID(r.made)
  local qhex = q and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q] and ITEM_QUALITY_COLORS[q].hex
  local sig = { r.name, n, added or "", tostring(profit), best and (best.name .. best.profit) or "", tostring(qhex) }
  for _, g in ipairs(r.reagents) do sig[#sig + 1] = g.id .. ":" .. g.have .. ":" .. g.name end   -- (a name that loads late redraws)
  sig = table.concat(sig, "|")
  if sig == st.sig and p:IsShown() then return end
  st.sig = sig
  p.name:SetText((qhex or ns.MarginUI.S.text) .. r.name .. "|r" .. (n > 1 and (GREYC .. "  \195\151" .. n .. "|r") or ""))
  if profit then
    p.profit:SetText((profit >= 0 and GREENC .. "+" or "|cffff6b6b-") .. coins(math.abs(profit)) .. "|r" .. GREYC .. " each|r")
  else
    p.profit:SetText("")
  end
  local marketName = ns.MarginGold and ns.MarginGold.db().house and ns.MarginGold.houseShort() or nil
  p.sub:SetText(sell and (GREYC .. "Sells for ~" .. coins(sell * r.qty) .. (marketName and (" at " .. marketName) or "") ..
    (r.qty > 1 and (" (" .. r.qty .. " per craft)") or "") .. (unpriced and " \194\183 some materials have no price" or "") .. "|r")
    or (GREYC .. (r.made and "No auction price for what it makes yet." or "Makes no item to sell.") .. "|r"))
  local total, unpriced, shown = 0, false, 0
  for k, g in ipairs(r.reagents) do
    local row = p.rows[k]
    if row then
      shown = k
      local need = g.qty * n
      local each = ahEach(g.id)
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
  -- more materials than rows: counted in the total all the same (the list shows the first 8)
  for k = MAX_ROWS + 1, #r.reagents do
    local g = r.reagents[k]
    local need = g.qty * n
    local each = (not g.vendor) and ahEach(g.id) or nil
    if g.vendor then total = total + (vendorPrice(g.id) or 0) * need
    elseif each then total = total + each * need else unpriced = true end
  end
  local extra = #r.reagents > MAX_ROWS and (#r.reagents - MAX_ROWS) or 0
  local market = ns.MarginAuction and ns.MarginGold and ns.MarginGold.db().house and ns.MarginGold.houseShort() or nil
  local lines = {}
  if total > 0 then
    lines[1] = "Materials: about " .. GOLDC .. coins(total) .. "|r" .. (market and (GREYC .. " at " .. market .. "|r") or "") ..
      (unpriced and (GREYC .. " + some with no price|r") or "") .. (extra > 0 and (GREYC .. " \194\183 " .. extra .. " more not listed|r") or "")
  else
    lines[1] = GREYC .. "No auction prices for these materials yet.|r"
  end
  if added then lines[2] = GREENC .. added .. "|r" end
  p.foot:SetText(table.concat(lines, "\n"))
  p.foot:ClearAllPoints()
  p.foot:SetPoint("TOPLEFT", p.sub, "BOTTOMLEFT", 0, -6 - shown * ROW_H - 4)   -- under the materials list
  local bestH = 0
  p.best:ClearAllPoints()
  p.best:SetPoint("TOPLEFT", p.foot, "BOTTOMLEFT", 0, -8)
  if best and best.name == r.name then
    -- The selected recipe is the best: say so in the same spot, so the panel keeps its size.
    p.best:SetText(GREENC .. "This is the best you can make here.|r")
    p.best:Show()
    p.show:Hide()
    bestH = 8 + p.best:GetStringHeight()
  elseif best then
    p.best:SetText(GREYC .. "Best you can make here:|r " .. best.name .. " " .. GREENC .. "+" .. coins(best.profit) .. "|r")
    p.best:Show()
    p.show:Show()
    bestH = 8 + math.max(p.best:GetStringHeight(), 17)   -- (the pill is taller than one line)
  else
    p.best:Hide()
    p.show:Hide()
  end
  p.makeLabel:ClearAllPoints()
  p.makeLabel:SetPoint("TOPLEFT", p.foot, "BOTTOMLEFT", 0, -12 - bestH)
  p:SetHeight(7 + 10 + 10 + p.name:GetStringHeight() + 3 + p.sub:GetStringHeight() + 6 + shown * ROW_H + 4 +
    p.foot:GetStringHeight() + bestH + 12 + 20 + 12)
  p:Show()
end

-- Add the selected recipe's materials (times "Make") to the shopping list. Vendor-only reagents are left off.
function MP.add(which)
  local p = panels[which]
  local r = p and recipe(APIS[which])
  if not (r and ns.MarginShop and ns.MarginShop.addTable) then return end
  local n = makeCount(p)
  local buy, one = {}, {}
  for _, g in ipairs(r.reagents) do
    if not g.vendor then buy[#buy + 1], one[#one + 1] = { g.id, g.qty * n }, { g.id, g.qty } end
  end
  local st = state[which]
  if #buy == 0 then
    st.added, st.addedFor, st.sig = "Everything here comes from a vendor.", r.name, nil
    MP.redraw(which)
    return
  end
  ns.MarginShop.addTable({ make = { { r.made or 0, n, (not r.made) and r.name or nil, r = not r.made and { many = 1, mats = one } or nil } }, buy = buy })
  -- already have it all (bags, bank, alts)? Then there's nothing to buy, and it says so (12/20)
  local toBuy = 0
  for _, e in ipairs(buy) do toBuy = toBuy + ((ns.MarginShop.missing and ns.MarginShop.missing(e[1])) or e[2]) end
  if toBuy == 0 then
    st.added, st.addedFor, st.sig = "You already have the materials for " .. n .. " \195\151 " .. r.name .. ".", r.name, nil
    say("you already have the materials for " .. n .. " \195\151 " .. r.name .. " (bags, bank or alts), so there's " ..
      "nothing to buy. It's on your shopping list in case you use them first.")
  else
    st.added, st.addedFor, st.sig = "Added " .. n .. " \195\151 " .. r.name .. " to your shopping list.", r.name, nil
    say("added the materials for " .. n .. " \195\151 " .. r.name .. " to your shopping list. Every character on this " ..
      "account sees it, so a bank alt can buy them: Search and Buy are in the Margin Tools panel at the auction house.")
  end
  if ns.MarginHome and ns.MarginHome.refresh then pcall(ns.MarginHome.refresh) end
  MP.redraw(which)   -- the "Added" line shows now, under the button you clicked (it waited for the next redraw)
end

-- What's selected right now, cheaply (no recipe details): the panel redraws only when this changes.
function MP.selectionKey(which)
  local api = APIS[which]
  if api.modern then return selectedRid() end
  local f = api.sel and _G[api.sel]
  return f and f() or nil
end
-- One redraw, timed for /margin perf, errors noted quietly.
function MP.redraw(which)
  local ok, err = pcall(function()
    if ns.MarginUI then ns.MarginUI.timed("profession panel", MP.refresh, which) else MP.refresh(which) end
    MP.refreshReady(which)
  end)
  if not ok then MP.lastError = err if ns.MarginErrors then pcall(ns.MarginErrors.note, err) end end
end

-- ---------------------------------------------------------------- wiring
local ev = CreateFrame("Frame")
for _, e in ipairs({ "ADDON_LOADED", "TRADE_SKILL_SHOW", "CRAFT_SHOW", "TRADE_SKILL_LIST_UPDATE", "BAG_UPDATE_DELAYED",
    "GET_ITEM_INFO_RECEIVED" }) do pcall(ev.RegisterEvent, ev, e) end
local nameWait = false
ev:SetScript("OnEvent", function(_, event, name)
  if ns.MarginUI.on and not ns.MarginUI.on("craft") then return end   -- Settings > Features (1.9)
  if event == "GET_ITEM_INFO_RECEIVED" then   -- an item's name came in: redraw once (many can arrive together)
    if nameWait then return end
    nameWait = true
    local function go()
      nameWait = false
      for which, p in pairs(panels) do if p:IsShown() then MP.redraw(which) end end
    end
    if C_Timer and C_Timer.After then C_Timer.After(0.2, go) else go() end
    return
  end
  if event == "BAG_UPDATE_DELAYED" then   -- "have" counts changed
    for which, p in pairs(panels) do if p:IsShown() then MP.redraw(which) end end
    return
  end
  if event == "TRADE_SKILL_LIST_UPDATE" or event == "TRADE_SKILL_SHOW" or event == "CRAFT_SHOW" then
    -- Recipes may have changed: find the best again, but keep showing the last answer until it's done
    -- (clearing it made the panel shrink and grow back).
    for which in pairs(APIS) do if bestCache[which] then bestCache[which].stale = true end end
  end
  if event == "ADDON_LOADED" and name ~= "Blizzard_TradeSkillUI" and name ~= "Blizzard_CraftUI" and name ~= "Blizzard_Professions" then return end
  for which in pairs(APIS) do
    local ok, err = pcall(build, which)
    if not ok then MP.lastError = err if ns.MarginErrors then pcall(ns.MarginErrors.note, err) end end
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
    -- where things are (8 Dec: the panel drew under the window and wouldn't drag)
    local function at(f)
      if not f then return "none" end
      local n = function(v) return v and math.floor(v + 0.5) or "?" end
      local pt, rel, rp, x, y = f:GetPoint()
      return string.format("%s shown=%s L=%s R=%s T=%s %s/%s mov=%s mouse=%s pt=%s>%s:%s %s,%s", tostring(f.GetName and f:GetName()),
        tostring(f:IsShown()), n(f:GetLeft()), n(f:GetRight()), n(f:GetTop()), tostring(f:GetFrameStrata()),
        tostring(f:GetFrameLevel()), tostring(f.IsMovable and f:IsMovable()), tostring(f.IsMouseEnabled and f:IsMouseEnabled()),
        tostring(pt), tostring(rel and rel.GetName and rel:GetName() or rel), tostring(rp), n(x), n(y))
    end
    for which, pn in pairs(panels) do
      say(which .. " window: " .. at(_G[APIS[which].frame]))
      say(which .. " panel: " .. at(pn))
    end
    local pos = d.pos and d.pos.profession
    say("saved spot: " .. (type(pos) == "table" and table.concat({ tostring(pos[1]), tostring(pos[2]), tostring(pos[3]), tostring(pos[4]) }, " ") or "none"))
    return
  end
  if a == "on" then d.profHelp = nil elseif a == "off" then d.profHelp = false end
  say("the shopping list in the profession window is " .. (d.profHelp == false and "OFF" or "ON") .. ". /margin prof on|off")
  for which in pairs(panels) do pcall(MP.refresh, which) end
end
