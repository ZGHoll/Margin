-- Margin Scanner: records item details straight from the game for Margin (https://margintools.app).
-- Type /margin scan, wait for "Scan finished", then /reload (or log out) so WoW writes the file:
--   World of Warcraft\_forever_\WTF\Account\<ACCOUNT>\SavedVariables\MarginScanner.lua
-- Upload that file to the Margin repository's game-data folder.
--
-- For each item it saves one line: vendor price (copper), quality, item level, class, subclass, equip slot, name.
-- It also notes recipe skill levels (from recipe tooltips and trainers) and what your disenchants give.
-- Addons cannot use the internet, so nothing is sent anywhere; WoW just saves this table to disk.

local ns = select(2, ...)   -- Margin Tools' own table: what the files share, so none of it is global
local MAX_ID_DEFAULT = 60000   -- highest item ID to check (can be changed: /margin scan 80000)
local IDS_PER_STEP = 250        -- item IDs checked every step (cheap: a local lookup)
local MAX_WAITING = 150         -- at most this many item requests waiting on the server at once
local STEP_SECONDS = 0.1
local GIVE_UP_SECONDS = 20      -- after the last ID, wait this long for slow answers, then finish

local GetInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
local GetInstant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant

local frame = CreateFrame("Frame")
local scanning = false
local nextId, maxId = 1, MAX_ID_DEFAULT
local waiting, waitingCount = {}, 0
local newCount, lastProgress, lastAnswerAt, skipped = 0, 0, 0, 0
local quiet = false   -- automatic scans after a patch only report when they finish

local function say(msg)
  DEFAULT_CHAT_FRAME:AddMessage((ns.MarginUI.S.gold .. "Margin Tools|r: ") .. msg)
end

local function setupDB()
  if type(MarginScannerDB) ~= "table" then MarginScannerDB = {} end
  if type(MarginScannerDB.items) ~= "table" then MarginScannerDB.items = {} end
  -- Profession skill needed for recipes: ["i:<crafted item id>"] or ["n:<recipe name>"] = "Profession,skill,source,name"
  if type(MarginScannerDB.skills) ~= "table" then MarginScannerDB.skills = {} end
  -- What disenchanting gave: ["d:<item id>"] = "times disenchanted;material:total:times seen,..."
  if type(MarginScannerDB.disenchant) ~= "table" then MarginScannerDB.disenchant = {} end
  MarginScannerDB.version = 1
  if MarginScannerDB.auto == nil then MarginScannerDB.auto = true end
end

local function currentBuild()
  local version, build = GetBuildInfo()
  return tostring(version) .. " (" .. tostring(build) .. ")"
end

local function countItems()
  local n = 0
  for _ in pairs(MarginScannerDB.items) do n = n + 1 end
  return n
end

-- ---- recipe skill requirements
local PROFESSIONS = { Tailoring = true, Blacksmithing = true, Alchemy = true, Enchanting = true, Engineering = true,
  Leatherworking = true, Cooking = true, ["First Aid"] = true, Mining = true, Fishing = true, Jewelcrafting = true }
local RECIPE_CLASS = 9   -- item class "Recipe" (patterns, plans, formulas...)
local tip = CreateFrame("GameTooltip", "MarginScannerTooltip", nil, "GameTooltipTemplate")
tip:SetOwner(WorldFrame, "ANCHOR_NONE")

local function saveSkill(key, profession, rank, source, name)
  if not key or not PROFESSIONS[profession] or not rank or rank < 1 then return false end
  local old = MarginScannerDB.skills[key]
  -- A trainer's number beats a recipe item's; otherwise keep the first one seen.
  if old and source ~= "trainer" then return false end
  MarginScannerDB.skills[key] = string.format("%s,%d,%s,%s", profession, rank, source, name or "")
  return true
end

-- Recipe items say "Requires Tailoring (150)" in their tooltip. Reading them in the middle of the item scan
-- did not work (the tooltips were still loading), so recipe items are queued during the scan and read
-- afterwards in a slower pass, a few at a time, retrying the ones that are still loading.
local recipeQueue, recipeRunning = {}, false
local recipeStats = { found = 0, none = 0, pending = 0, total = 0 }

local function clean(text)
  return text and text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "") or nil
end

-- The tooltip's lines for an item: from C_TooltipInfo when the game has it, otherwise from the hidden tooltip.
local function tooltipLines(id)
  local lines = {}
  if C_TooltipInfo and C_TooltipInfo.GetItemByID then
    local data = C_TooltipInfo.GetItemByID(id)
    if data and data.lines then
      for _, line in ipairs(data.lines) do
        if TooltipUtil and TooltipUtil.SurfaceArgs then pcall(TooltipUtil.SurfaceArgs, line) end
        lines[#lines + 1] = clean(line.leftText)
      end
      if #lines > 0 then return lines end
    end
  end
  tip:ClearLines()
  tip:SetOwner(WorldFrame, "ANCHOR_NONE")
  tip:SetItemByID(id)
  for i = 1, tip:NumLines() do
    local line = _G["MarginScannerTooltipTextLeft" .. i]
    lines[#lines + 1] = clean(line and line:GetText())
  end
  return lines
end

-- "found" (saved), "none" (loaded, but no profession line) or "pending" (still loading).
local function readRecipe(id, itemName)
  local lines, loading = tooltipLines(id), false
  for i = 2, #lines do
    local text = lines[i]
    if text then
      if text:find("Retrieving item information", 1, true) then loading = true end
      local profession, rank = text:match("^Requires (.+) %((%d+)%)$")
      if profession and PROFESSIONS[profession] then
        -- "Pattern: Brown Linen Robe" -> "Brown Linen Robe" (the site matches on the recipe name)
        local recipe = (itemName or ""):gsub("^[^:]+:%s*", "")
        saveSkill("n:" .. recipe:lower(), profession, tonumber(rank), "item", recipe)
        return "found"
      end
    end
  end
  if #lines < 3 or loading then return "pending" end
  return "none"
end

local function queueRecipe(id, name)
  recipeQueue[#recipeQueue + 1] = { id, name, 0 }
end

local RECIPES_PER_STEP, RECIPE_TRIES = 8, 5
local function recipeStep()
  local done = 0
  while #recipeQueue > 0 and done < RECIPES_PER_STEP do
    local entry = table.remove(recipeQueue, 1)
    done = done + 1
    local ok, result = pcall(readRecipe, entry[1], entry[2])
    if ok and result == "found" then
      recipeStats.found = recipeStats.found + 1
    elseif ok and result == "pending" and entry[3] < RECIPE_TRIES then
      entry[3] = entry[3] + 1
      recipeQueue[#recipeQueue + 1] = entry   -- try again at the end of the line, by then it has usually loaded
    elseif ok and result == "pending" then
      recipeStats.pending = recipeStats.pending + 1
    else
      recipeStats.none = recipeStats.none + 1
    end
  end
  if #recipeQueue > 0 then
    C_Timer.After(0.25, recipeStep)
  else
    recipeRunning = false
    local skills = 0
    for _ in pairs(MarginScannerDB.skills) do skills = skills + 1 end
    say(string.format(("recipe items read: skill levels found for %d of %d%s. %d recipe skill levels saved in total. Type " .. ns.MarginUI.S.gold .. "/reload|r to save them."),
      recipeStats.found, recipeStats.total,
      recipeStats.pending > 0 and string.format(" (%d still loading; run /margin recipes again to retry them)", recipeStats.pending) or "",
      skills))
  end
end

local function startRecipePass(fromSaved)
  if recipeRunning then return end
  if fromSaved then
    -- /margin recipes: every recipe item already in the saved scan
    wipe(recipeQueue)
    for id, row in pairs(MarginScannerDB.items) do
      local _, _, _, classID, _, _, name = strsplit(",", row, 7)
      if tonumber(classID) == RECIPE_CLASS then queueRecipe(tonumber(id), name) end
    end
  end
  if #recipeQueue == 0 then return end
  recipeStats = { found = 0, none = 0, pending = 0, total = #recipeQueue }
  recipeRunning = true
  say(string.format("reading the skill level from %d recipe items. This takes a minute or two.", #recipeQueue))
  C_Timer.After(1, recipeStep)
end

-- Trainers list every recipe with the skill needed. Record them whenever a trainer window opens.
local function recordTrainer()
  if not GetNumTrainerServices or not GetTrainerServiceSkillReq then return end
  setupDB()
  -- Show available, unavailable and already learned recipes while reading, then put the filters back.
  local filters, types = {}, { "available", "unavailable", "used" }
  -- Some game versions want true/false here, older ones 1/0: try true/false first.
  local function setFilter(t, on)
    if not pcall(SetTrainerServiceTypeFilter, t, on) then pcall(SetTrainerServiceTypeFilter, t, on and 1 or 0) end
  end
  if GetTrainerServiceTypeFilter and SetTrainerServiceTypeFilter then
    for _, t in ipairs(types) do
      filters[t] = GetTrainerServiceTypeFilter(t)
      setFilter(t, true)
    end
  end
  local saved, profession = 0, nil
  for i = 1, GetNumTrainerServices() do
    local name, _, category = GetTrainerServiceInfo(i)
    if name and category ~= "header" then  -- (Forever returns an icon number here, so headers are skipped by the skill check below)
      local skill, rank = GetTrainerServiceSkillReq(i)
      if skill and PROFESSIONS[skill] then
        profession = skill
        local link = GetTrainerServiceItemLink and GetTrainerServiceItemLink(i)
        local itemId = link and tonumber(link:match("item:(%d+)"))
        local key = itemId and ("i:" .. itemId) or ("n:" .. name:lower())
        if saveSkill(key, skill, tonumber(rank), "trainer", name) then saved = saved + 1 end
        if itemId then saveSkill("n:" .. name:lower(), skill, tonumber(rank), "trainer", name) end
      end
    end
  end
  if GetTrainerServiceTypeFilter and SetTrainerServiceTypeFilter then
    for _, t in ipairs(types) do
      local was = filters[t]
      setFilter(t, was == 1 or was == true)
    end
  end
  if profession then
    say(string.format(("recorded %d %s recipes from this trainer. Type " .. ns.MarginUI.S.gold .. "/reload|r later to save them."), saved, profession))
  elseif MarginScannerDB.debug then
    say(string.format(("debug: this trainer lists %d entries, none with a profession skill requirement. Type " .. ns.MarginUI.S.gold .. "/margin trainer|r for details."), GetNumTrainerServices() or 0))
  end
end

-- ---- disenchant results
-- While Disenchant is being cast, the item being destroyed is locked in your bags. Note which one,
-- then record the materials when the loot window opens. Works with auto loot too.
local DISENCHANT_ID = 13262
-- Newer game versions moved GetSpellInfo to C_Spell.GetSpellInfo (which returns a table).
local function spellName(id)
  if not id then return nil end
  if C_Spell and C_Spell.GetSpellInfo then
    local info = C_Spell.GetSpellInfo(id)
    if type(info) == "table" then return info.name end
  end
  if GetSpellInfo then return (GetSpellInfo(id)) end
end
local deSpellName = spellName(DISENCHANT_ID) or "Disenchant"
local GetSlots = (C_Container and C_Container.GetContainerNumSlots) or GetContainerNumSlots
local deCasting, deWaiting, deWaitingAt = nil, nil, 0
local deToldThisSession = false

local function isDisenchant(spellID)
  if spellID == DISENCHANT_ID then return true end
  local name = spellName(spellID)
  return name ~= nil and (name == deSpellName or name == "Disenchant")
end

local function debugOn() return MarginScannerDB and MarginScannerDB.debug end

local function slotItem(bag, slot)
  if C_Container and C_Container.GetContainerItemInfo then
    local info = C_Container.GetContainerItemInfo(bag, slot)
    if info then return info.isLocked, info.itemID end
    return nil
  end
  if GetContainerItemInfo then
    local _, _, locked, _, _, _, _, _, _, itemID = GetContainerItemInfo(bag, slot)
    return locked, itemID
  end
end

local function lockedItem()
  if not GetSlots then return nil end
  for _, bag in ipairs(ns.MarginUI.carriedBags()) do
    for slot = 1, (GetSlots(bag) or 0) do
      local locked, id = slotItem(bag, slot)
      if locked and id then return id end
    end
  end
end

-- Fallback when no locked item is found: compare bag contents before and after the cast.
local function bagCounts()
  local counts = {}
  if not GetSlots then return counts end
  for _, bag in ipairs(ns.MarginUI.carriedBags()) do
    for slot = 1, (GetSlots(bag) or 0) do
      local _, id = slotItem(bag, slot)
      if id then counts[id] = (counts[id] or 0) + 1 end
    end
  end
  return counts
end
local deBagsBefore = nil

local function saveDisenchant(itemId, mats)
  setupDB()
  local key = "d:" .. itemId
  local times, totals, seen = 0, {}, {}
  local old = MarginScannerDB.disenchant[key]
  if type(old) == "string" then
    local t, rest = old:match("^(%d+);(.*)$")
    times = tonumber(t) or 0
    for mat, total, hits in (rest or ""):gmatch("(%d+):(%d+):(%d+)") do
      totals[mat], seen[mat] = tonumber(total), tonumber(hits)
    end
  end
  times = times + 1
  for mat, qty in pairs(mats) do
    mat = tostring(mat)
    totals[mat] = (totals[mat] or 0) + qty
    seen[mat] = (seen[mat] or 0) + 1
  end
  local parts = {}
  for mat, total in pairs(totals) do parts[#parts + 1] = mat .. ":" .. total .. ":" .. seen[mat] end
  table.sort(parts)
  MarginScannerDB.disenchant[key] = times .. ";" .. table.concat(parts, ",")
  if ns.MarginDEQueue and ns.MarginDEQueue.noteResult then pcall(ns.MarginDEQueue.noteResult, itemId, mats) end
  if not deToldThisSession then
    deToldThisSession = true
    say("recording what your disenchants give, to help Margin's Disenchant tool. Thanks!")
  end
end

-- Bag contents now and at the previous bag change, to spot the item a disenchant used up.
local bagsNow, bagsBefore = nil, nil
local function noteBags()
  bagsBefore = bagsNow
  bagsNow = bagCounts()
end

local ENCHANTING_CLASS, ENCHANTING_SUBCLASS = 7, 12   -- Trade Goods > Enchanting (dusts, essences, shards)
local lootHandled = false

-- Reads the loot window. A disenchant is recognised either from the Disenchant cast (when the game reports it)
-- or from the loot itself: it comes from an item and is only enchanting materials.
local function readDisenchantLoot()
  if lootHandled then return end
  local count = GetNumLootItems and GetNumLootItems() or 0
  if count == 0 then return end
  local mats, any, allEnchanting = {}, false, true
  for i = 1, count do
    local link = GetLootSlotLink and GetLootSlotLink(i)
    local matId = link and tonumber(link:match("item:(%d+)"))
    local _, _, qty = GetLootSlotInfo(i)
    if matId then
      mats[matId] = (mats[matId] or 0) + (tonumber(qty) or 1)
      any = true
      local _, _, _, _, _, classID, subclassID = GetInstant(matId)
      if classID ~= ENCHANTING_CLASS or subclassID ~= ENCHANTING_SUBCLASS then allEnchanting = false end
    else
      allEnchanting = false   -- money or something without an item link
    end
  end
  local guid = GetLootSourceInfo and GetLootSourceInfo(1)
  local fromItem = type(guid) == "string" and guid:match("^Item%-") ~= nil
  local fromSpell = deWaiting and GetTime() - deWaitingAt <= 10
  if debugOn() then
    say(string.format("debug: loot with %d items, source %s, all enchanting materials: %s, Disenchant cast seen: %s",
      count, tostring(guid), tostring(allEnchanting), tostring(fromSpell and true or false)))
  end
  if not any or not (fromSpell or (allEnchanting and (fromItem or guid == nil))) then return end
  lootHandled = true
  -- Which item was disenchanted: from the cast, from the loot source, or from what left the bags.
  local itemId = (fromSpell and deWaiting ~= true) and deWaiting or nil
  if not itemId and fromItem and C_Item and C_Item.GetItemIDByGUID then itemId = C_Item.GetItemIDByGUID(guid) end
  if not itemId then
    local before = deBagsBefore or bagsBefore or bagsNow
    local after = bagCounts()
    for id, n in pairs(before or {}) do
      if (after[id] or 0) < n and not mats[id] then itemId = id break end
    end
  end
  deWaiting, deBagsBefore = nil, nil
  if debugOn() then say("debug: disenchanted item " .. tostring(itemId)) end
  if itemId then saveDisenchant(itemId, mats) end
end

-- Saves one item if the game already knows it. Returns true when saved.
local function record(id)
  local name, _, quality, itemLevel, _, _, _, _, equipLoc, _, sellPrice, classID, subclassID = GetInfo(id)
  if not name then return false end
  local isNew = MarginScannerDB.items[id] == nil
  MarginScannerDB.items[id] = string.format("%d,%d,%d,%d,%d,%s,%s",
    sellPrice or 0, quality or 0, itemLevel or 0, classID or -1, subclassID or -1, equipLoc or "", name)
  if isNew then newCount = newCount + 1 end
  if classID == RECIPE_CLASS and scanning then queueRecipe(id, name) end
  return true
end

local function finish(reason)
  scanning = false
  local missed = waitingCount + skipped
  wipe(waiting)
  waitingCount = 0
  MarginScannerDB.scanned = time()
  MarginScannerDB.build = currentBuild()
  MarginScannerDB.realm = GetRealmName and GetRealmName() or ""
  quiet = false
  say(string.format("Scan finished%s. %d items saved (%d new). %s", reason or "", countItems(), newCount,
    missed > 0 and (missed .. " items did not answer; run /margin scan again later to try them.") or ""))
  if #recipeQueue > 0 then
    startRecipePass(false)   -- it says when to /reload once the recipe items are read
  else
    say(("Now type " .. ns.MarginUI.S.gold .. "/reload|r (or log out) so WoW writes the file, then upload it to Margin."))
  end
end

local function step()
  if not scanning then return end
  local now = GetTime()
  if nextId > maxId then
    if waitingCount == 0 then
      finish("")
    elseif now - lastAnswerAt > GIVE_UP_SECONDS then
      finish(" (stopped waiting for slow items)")
    else
      C_Timer.After(0.5, step)
    end
    return
  end
  -- If the server stops answering, drop the stuck requests instead of waiting forever.
  if waitingCount >= MAX_WAITING and now - lastAnswerAt > GIVE_UP_SECONDS then
    skipped = skipped + waitingCount
    wipe(waiting)
    waitingCount = 0
    lastAnswerAt = now
  end
  local checked = 0
  while nextId <= maxId and checked < IDS_PER_STEP and waitingCount < MAX_WAITING do
    local id = nextId
    nextId = nextId + 1
    checked = checked + 1
    -- GetItemInfoInstant only reads the game's own files, so it is free and tells us whether the item exists.
    if GetInstant(id) and not record(id) then
      -- The full details are not cached yet: the game asks the server and fires GET_ITEM_INFO_RECEIVED.
      waiting[id] = true
      waitingCount = waitingCount + 1
    end
  end
  if not quiet and nextId - lastProgress >= 10000 then
    lastProgress = nextId - (nextId % 10000)
    say(string.format("checked IDs up to %d of %d, %d items saved so far...", math.min(nextId - 1, maxId), maxId, countItems()))
  end
  C_Timer.After(STEP_SECONDS, step)
end

-- Some game versions only send TRAINER_UPDATE, and reading changes the filters (which sends it again),
-- so read once per trainer visit: half a second after the first event, then not again for 5 seconds.
local trainerQueued, trainerReadAt = false, 0
local function readTrainerNow()
  trainerReadAt = GetTime()
  local ok, err = pcall(recordTrainer)
  if not ok then say("could not read this trainer (" .. tostring(err) .. "). Please send Suln a screenshot.") end
end
local function readTrainerSoon()
  if trainerQueued or GetTime() - trainerReadAt < 5 then return end
  trainerQueued = true
  C_Timer.After(0.5, function()
    trainerQueued = false
    if (GetNumTrainerServices and GetNumTrainerServices() or 0) > 0 then readTrainerNow() end
  end)
end

-- ---- welcome window (1.7.0): in Margin's style and your colour theme. New players get "Get started" and what Margin
-- does; after an update, players who've seen it before get a short "New in" list instead. Once per version, or
-- /margin about for the full one.
local WELCOME_VERSION = "1.7.0"
local PICKER_VERSION = "1.8.0"   -- the "What do you do for gold?" picker: shown once to everyone at this version
local NEW_IN = {
  "Themes: Graphite (black and gray) in Settings > General",
  "Profession cooldowns on all your characters, with a ready toast",
  "Item counts on your characters, bags and bank, on tooltips",
  "Help Margin is a slim bar under the home screen's tiles",
}
local STEPS = {
  "Open any auction house once: Margin recognizes which one is yours.",
  "Click the Margin button on your minimap, or type /margin, for the home screen.",
  "Upload now and then to keep Margin accurate for everyone.",
}
local CARDS = {
  { "INV_Misc_Coin_01", "Prices everywhere", "Normal price on every tooltip" },
  { "INV_Misc_Bag_08", "Auction house", "Shopping lists, undercuts, selling your bags" },
  { "Trade_BlackSmithing", "Crafting", "Profit per craft and the best one to make" },
  { "INV_Misc_Map_01", "Farm routes", "Herb and ore loops, gold per hour" },
  { "INV_Misc_PocketWatch_01", "Cooldowns and alts", "Ready alerts and item counts on your alts" },
  { "INV_Misc_Key_10", "Dungeon runs", "Real gold per hour per dungeon" },
}
ns.MARGIN_TITLE_FONT = "Interface\\AddOns\\MarginScanner\\Fonts\\Cinzel-Margin.ttf"   -- Cinzel (SIL OFL), trimmed: titles, buttons, chips
ns.MARGIN_TEXT_FONT = "Interface\\AddOns\\MarginScanner\\Fonts\\Inter-Margin.ttf"     -- Inter (SIL OFL), trimmed: menus and labels
ns.MARGIN_SITE = ns.MARGIN_SITE or "margintools.app"   -- the site address, in one place (also used by MarginGold.lua)
local welcomeFrame
local WW, WPAD = 440, 16

local function buildWelcome()
  local UI = ns.MarginUI
  local f = CreateFrame("Frame", "MarginScannerWelcome", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
  f:SetSize(WW, 400)
  f:SetPoint("CENTER", 0, 60)
  f:SetFrameStrata("FULLSCREEN_DIALOG")   -- above the home screen and Settings (it opens from Settings too)
  f:SetClampedToScreen(true)
  f:EnableMouse(true)
  f:SetMovable(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", f.StartMoving)
  f:SetScript("OnDragStop", f.StopMovingOrSizing)
  if f.SetBackdrop then
    f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
    f:SetBackdropColor(UI.rgb("navy", 1))
    f:SetBackdropBorderColor(UI.rgb("line", 1))
  end
  UI.round(f, 6)
  if ns.MarginGold and ns.MarginGold.scale then f:SetScale(ns.MarginGold.scale()) end
  if ns.MarginUI and ns.MarginUI.escapable then ns.MarginUI.escapable(f) else tinsert(UISpecialFrames, "MarginScannerWelcome") end  -- Esc closes it
  UI.fade(f)
  f.close = UI.close(f)
  f.close:SetPoint("TOPRIGHT", -8, -8)

  local function text(parent, size, color, template)
    local fs = parent:CreateFontString(nil, "OVERLAY", template or "GameFontHighlight")
    local font, _, flags = fs:GetFont()
    fs:SetFont(font, size, flags)
    if color then fs:SetTextColor(UI.rgb(color)) end
    return fs
  end
  local function head(label, y)
    local h = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    h:SetFont(ns.MARGIN_TITLE_FONT, 11, "")
    h:SetTextColor(UI.rgb("gold"))
    h:SetPoint("TOPLEFT", WPAD, y)
    h:SetText(label)
    return h
  end
  local function rule(y)
    local l = f:CreateTexture(nil, "ARTWORK")
    l:SetColorTexture(UI.rgb("line", 0.9))
    l:SetPoint("TOPLEFT", WPAD, y)
    l:SetPoint("TOPRIGHT", -WPAD, y)
    l:SetHeight(1)
    return l
  end

  f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
  f.title:SetFont(ns.MARGIN_TITLE_FONT, 18, "")
  f.title:SetTextColor(UI.rgb("gold"))
  f.title:SetPoint("TOP", 0, -16)
  f.title:SetText("MARGIN TOOLS")
  f.sub = text(f, 11, "grey", "GameFontHighlightSmall")
  f.sub:SetPoint("TOP", f.title, "BOTTOM", 0, -4)
  f.sub:SetText("Free gold-making tools for WoW Forever \194\183 " .. ns.MARGIN_SITE)

  -- full: Get started + What it does
  f.full = {}
  local y = -58
  f.full[#f.full + 1] = rule(y)
  y = y - 12
  f.full[#f.full + 1] = head("GET STARTED", y)
  y = y - 20
  for i, step in ipairs(STEPS) do
    local dot = f:CreateTexture(nil, "ARTWORK")
    dot:SetSize(16, 16)
    dot:SetPoint("TOPLEFT", WPAD, y + 1)
    if not UI.roundTexture(dot, 4, UI.rgb("gold", 1)) then dot:SetColorTexture(UI.rgb("gold", 1)) end
    local num = text(f, 10, "onGold", "GameFontNormalSmall")
    num:SetPoint("CENTER", dot, "CENTER", 0, 0)
    num:SetText(tostring(i))
    local line = text(f, 12)
    line:SetPoint("TOPLEFT", WPAD + 24, y)
    line:SetWidth(WW - 2 * WPAD - 24)
    line:SetJustifyH("LEFT")
    line:SetText(step)
    f.full[#f.full + 1], f.full[#f.full + 2], f.full[#f.full + 3] = dot, num, line
    y = y - math.max(16, line:GetStringHeight()) - 6
  end
  y = y - 6
  f.full[#f.full + 1] = rule(y)
  y = y - 12
  f.full[#f.full + 1] = head("WHAT IT DOES", y)
  y = y - 20
  local CW, CH, GAP = (WW - 2 * WPAD - 8) / 2, 52, 8   -- room for a two-line description
  for i, c in ipairs(CARDS) do
    local col, row = (i - 1) % 2, math.floor((i - 1) / 2)
    local card = CreateFrame("Frame", nil, f, BackdropTemplateMixin and "BackdropTemplate" or nil)
    card:SetSize(CW, CH)
    card:SetPoint("TOPLEFT", WPAD + col * (CW + GAP), y - row * (CH + 6))
    if card.SetBackdrop then
      card:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
      card:SetBackdropColor(1, 1, 1, 0.02)
      card:SetBackdropBorderColor(UI.rgb("line", 1))
    end
    UI.round(card, 6)
    local icon = card:CreateTexture(nil, "ARTWORK")
    icon:SetSize(26, 26)
    icon:SetPoint("LEFT", 8, 0)
    icon:SetTexture("Interface\\Icons\\" .. c[1])
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    local t1 = text(card, 12, "goldHi")
    t1:SetPoint("TOPLEFT", card, "TOPLEFT", 42, -8)
    t1:SetText(c[2])
    local t2 = text(card, 10, "grey", "GameFontHighlightSmall")
    t2:SetPoint("TOPLEFT", t1, "BOTTOMLEFT", 0, -3)
    t2:SetWidth(CW - 50)
    t2:SetJustifyH("LEFT")
    t2:SetWordWrap(true)   -- up to two lines, never cut off
    if t2.SetMaxLines then t2:SetMaxLines(2) end
    t2:SetText(c[3])
    f.full[#f.full + 1] = card
  end
  f.fullH = -(y - 3 * (CH + 6)) + 8

  -- after an update: New in this version
  f.news = {}
  local ny = -58
  f.news[#f.news + 1] = rule(ny)
  ny = ny - 12
  f.news[#f.news + 1] = head("NEW IN " .. WELCOME_VERSION, ny)
  ny = ny - 20
  for _, item in ipairs(NEW_IN) do
    local line = text(f, 12)
    line:SetPoint("TOPLEFT", WPAD, ny)
    line:SetWidth(WW - 2 * WPAD)
    line:SetJustifyH("LEFT")
    line:SetText(ns.MarginUI.S.gold .. "\194\183|r " .. item)
    f.news[#f.news + 1] = line
    ny = ny - math.max(14, line:GetStringHeight()) - 6   -- a line that wraps pushes the next one down
  end
  f.newsH = -ny + 6

  f.foot = text(f, 10, "grey", "GameFontHighlightSmall")
  f.foot:SetText("Nothing leaves your PC unless you upload it \194\183 /margin about shows this again")
  local G = ns.MarginAuction and ns.MarginAuction.goldButton
  f.open = G and G(f, "Open Margin", function()
    f:Hide()
    if ns.MarginHome and ns.MarginHome.toggle and not (MarginToolsHome and MarginToolsHome:IsShown()) then ns.MarginHome.toggle() end
  end) or CreateFrame("Button", nil, f)
  f.ok = G and G(f, "Got it", function() f:Hide() end, true) or CreateFrame("Button", nil, f)
  f.open:SetWidth(120)
  f.ok:SetWidth(90)

  f:HookScript("OnHide", function()
    if MarginScannerDB then MarginScannerDB.welcomed = WELCOME_VERSION end
  end)
  function f:ShowMode(full)
    for _, r in ipairs(self.full) do if full then r:Show() else r:Hide() end end
    for _, r in ipairs(self.news) do if full then r:Hide() else r:Show() end end
    local h = full and self.fullH or self.newsH
    self.foot:ClearAllPoints()
    self.foot:SetPoint("TOP", self, "TOP", 0, -h - 6)
    self.open:ClearAllPoints()
    self.open:SetPoint("TOPLEFT", self, "TOP", -102, -h - 26)   -- (the pair is centred)
    self.ok:ClearAllPoints()
    ns.MarginUI.after(self.ok, self.open)
    self:SetHeight(h + 26 + 22 + 16)
  end
  return f
end

-- ---- the welcome picker (8 Dec): "What do you do for gold?" Gather, Craft, Trade (pick any). Everyone sees it once
-- (1.8.0, PICKER_VERSION); Settings > General > What you do opens it again. Unpicked groups' windows and home tiles go
-- off (never the auction house: on for everyone since 1.8.6); picked ones get back only what the picker turned off (MarginSettings.applyDoing). Nothing picked: no change.
local picker
local PW, PH = 380, 360
local DOING = {
  { "gather", "Trade_Herbalism", "Gather", "Herb and ore routes" },
  { "craft", "Trade_BlackSmithing", "Craft", "What's worth crafting" },
  { "trade", "INV_Misc_Coin_02", "Trade", "Quick buying and selling" },
}
local function buildPicker()
  local UI = ns.MarginUI
  local f = CreateFrame("Frame", "MarginToolsWelcome", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
  f:SetSize(PW, PH)
  f:SetPoint("CENTER", 0, 60)
  f:SetFrameStrata("FULLSCREEN_DIALOG")   -- in front of the home window and Settings
  f:SetToplevel(true)
  f:SetClampedToScreen(true)
  f:EnableMouse(true)
  f:SetMovable(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", f.StartMoving)
  f:SetScript("OnDragStop", f.StopMovingOrSizing)
  if f.SetBackdrop then
    f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
    f:SetBackdropColor(UI.rgb("navy", 1))
    f:SetBackdropBorderColor(UI.rgb("line", 1))
  end
  UI.round(f, 6)
  if ns.MarginGold and ns.MarginGold.scale then f:SetScale(ns.MarginGold.scale()) end
  if UI.escapable then UI.escapable(f) end
  UI.fade(f)
  -- a soft glow from the top, so it reads as a welcome, not a settings panel
  local glow = f:CreateTexture(nil, "BACKGROUND", nil, 1)
  glow:SetPoint("TOPLEFT", 1, -1)
  glow:SetPoint("TOPRIGHT", -1, -1)
  glow:SetHeight(150)
  glow:SetColorTexture(1, 1, 1, 1)
  local br, bg_, bb = UI.rgb("band")
  if glow.SetGradient and CreateColor then
    glow:SetGradient("VERTICAL", CreateColor(br, bg_, bb, 0), CreateColor(br * 1.4, bg_ * 1.4, bb * 1.4, 0.9))
  else
    glow:SetColorTexture(br, bg_, bb, 0.5)
  end
  f.close = UI.close(f)
  f.close:SetPoint("TOPRIGHT", -8, -8)
  local function text(size, color, font)
    local fs = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    fs:SetFont(font or ns.MARGIN_TEXT_FONT or (fs:GetFont()), size, "")
    if color then fs:SetTextColor(UI.rgb(color)) end
    fs:SetJustifyH("CENTER")
    return fs
  end
  local logo = f:CreateTexture(nil, "ARTWORK")
  logo:SetTexture("Interface\\AddOns\\MarginScanner\\Media\\Logo")
  logo:SetSize(46, 46)
  logo:SetPoint("TOP", 0, -20)
  local kick = text(11, "gold", ns.MARGIN_TITLE_FONT)
  kick:SetPoint("TOP", logo, "BOTTOM", 0, -8)
  kick:SetText("MARGIN TOOLS")
  f.head = text(22, "goldHi", ns.MARGIN_TITLE_FONT)
  f.head:SetPoint("TOP", kick, "BOTTOM", 0, -6)
  f.sub = text(11, "grey")
  f.sub:SetPoint("TOP", f.head, "BOTTOM", 0, -8)
  f.sub:SetWidth(PW - 60)
  f.sub:SetText("Margin is your gold-making toolkit for WoW: Forever. Prices on every item, the best way to spend your time, and less clicking at the auction house.")
  local q = text(12)
  q:SetPoint("TOP", f.sub, "BOTTOM", 0, -14)
  q:SetText("What do you do for gold?")
  -- the three cards
  f.picks, f.cards = {}, {}
  local CW, CH, GAP = 108, 96, 8
  local x0 = -(CW * 3 + GAP * 2) / 2
  for i, c in ipairs(DOING) do
    local card = CreateFrame("Button", nil, f)
    card:SetSize(CW, CH)
    card:SetPoint("TOPLEFT", q, "BOTTOM", x0 + (i - 1) * (CW + GAP), -10)
    card.fill, card.edge = card:CreateTexture(nil, "BACKGROUND"), card:CreateTexture(nil, "BORDER")
    card.fill:SetAllPoints() card.edge:SetAllPoints()
    -- picked: a 2 px gold outline (a second ring inside the first), not a gold fill (that's the button's look)
    card.edge2 = card:CreateTexture(nil, "BORDER")
    card.edge2:SetPoint("TOPLEFT", 1, -1)
    card.edge2:SetPoint("BOTTOMRIGHT", -1, 1)
    if not (UI.roundTexture(card.fill, 6) and UI.roundTexture(card.edge, 6, nil, nil, nil, nil, true)
        and UI.roundTexture(card.edge2, 6, nil, nil, nil, nil, true)) then
      card.fill:SetColorTexture(1, 1, 1, 0.03) card.edge:Hide() card.edge2:Hide()
    end
    card.icon = card:CreateTexture(nil, "ARTWORK")
    card.icon:SetSize(28, 28)
    card.icon:SetPoint("TOP", 0, -12)
    card.icon:SetTexture("Interface\\Icons\\" .. c[2])
    card.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    card.title = card:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    card.title:SetFont(ns.MARGIN_TEXT_FONT or (card.title:GetFont()), 12, "")
    card.title:SetPoint("TOP", card.icon, "BOTTOM", 0, -6)
    card.title:SetText(c[3])
    card.desc = card:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    card.desc:SetFont(ns.MARGIN_TEXT_FONT or (card.desc:GetFont()), 10, "")
    card.desc:SetPoint("TOP", card.title, "BOTTOM", 0, -3)
    card.desc:SetWidth(CW - 12)
    card.desc:SetJustifyH("CENTER")
    card.desc:SetText(c[4])
    card.tick = card:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    card.tick:SetPoint("TOPRIGHT", -6, -5)
    card.tick:SetText("|TInterface\\RaidFrame\\ReadyCheck-Ready:12:12:0:0|t")
    function card:look()
      local on = f.picks[c[1]] and true or false
      if self.edge:IsShown() then
        self.fill:SetVertexColor(UI.rgb("navy3", on and 0.95 or 0.6))
        self.edge:SetVertexColor(UI.rgb("gold", on and 1 or 0.35))
        self.edge2:SetVertexColor(UI.rgb("gold", 1))
        self.edge2:SetShown(on)
      end
      self.title:SetTextColor(UI.rgb("goldHi"))
      if on then self.desc:SetTextColor(0.86, 0.86, 0.9) else self.desc:SetTextColor(UI.rgb("grey")) end
      self.tick:SetShown(on)
    end
    card:SetScript("OnClick", function(self) f.picks[c[1]] = not f.picks[c[1]] or nil self:look() end)
    f.cards[c[1]] = card
  end
  local G = ns.MarginAuction and ns.MarginAuction.goldButton
  f.go = G and G(f, "Get started", function()
    if ns.MarginSettings and ns.MarginSettings.applyDoing then pcall(ns.MarginSettings.applyDoing, f.picks) end
    f:Hide()
    if ns.MarginHome and ns.MarginHome.toggle and not (MarginToolsHome and MarginToolsHome:IsShown()) then ns.MarginHome.toggle() end
  end) or CreateFrame("Button", nil, f)
  f.go:SetHeight(26)
  f.go:SetWidth(200)
  f.go:SetPoint("TOP", f.cards.craft, "BOTTOM", 0, -18)   -- under the cards (the window is sized to fit: fitPicker)
  f.small = text(10, "grey")
  f.small:SetPoint("TOP", f.go, "BOTTOM", 0, -8)
  f.small:SetWidth(PW - 40)
  f.small:SetText("Pick as many as you like. You can change this in Settings.")
  f:HookScript("OnHide", function()   -- asked: closing it (x or Esc) changes nothing, and it isn't asked again
    if MarginScannerDB then MarginScannerDB.welcomed, MarginScannerDB.doingAsked = WELCOME_VERSION, PICKER_VERSION end
  end)
  return f
end
function ns.MarginWelcomePicker()
  picker = picker or buildPicker()
  -- your name in the headline when the title font has its letters (plain A-Z; Forever names have a first and a last
  -- name: the first is enough)
  local name = UnitName and UnitName("player")
  name = type(name) == "string" and name:match("^(%a+)") or nil
  if name and #name > 14 then name = nil end
  picker.head:SetText(name and ("Welcome, " .. name) or "Welcome")
  -- start from what you picked before (Settings > What you do)
  local d = MarginScannerDB and MarginScannerDB.gold
  picker.picks = {}
  for k, v in pairs(d and type(d.doing) == "table" and d.doing or {}) do picker.picks[k] = v and true or nil end
  for _, card in pairs(picker.cards) do card:look() end
  -- as tall as what's in it (the pitch wraps to two or three lines)
  local function h(fs) return (fs and fs.GetStringHeight and tonumber((fs:GetStringHeight()))) or 12 end
  picker:SetHeight(20 + 46 + 8 + 12 + 6 + h(picker.head) + 8 + h(picker.sub) + 14 + 14 + 10 + 96 + 18 + 26 + 8 + h(picker.small) + 18)
  picker:Show()
  picker:Raise()
end

-- full: the whole welcome (first time, /margin about); otherwise "New in" for players who've seen an older one.
local function showWelcome(full)
  if InCombatLockdown and InCombatLockdown() then
    C_Timer.After(10, function() showWelcome(full) end)  -- never pop up in the middle of a fight
    return
  end
  welcomeFrame = welcomeFrame or buildWelcome()
  if full == nil then full = not (MarginScannerDB and MarginScannerDB.welcomed) end
  welcomeFrame:ShowMode(full)
  welcomeFrame:Show()
end

local startScan, maybeAutoScan  -- defined below; the event handler needs to see them

frame:RegisterEvent("ADDON_LOADED")
frame:RegisterEvent("PLAYER_LOGIN")
frame:RegisterEvent("GET_ITEM_INFO_RECEIVED")
frame:RegisterEvent("TRAINER_SHOW")
frame:RegisterEvent("TRAINER_UPDATE")
-- your own casts only (the game's "player" version of these events: no calls for everyone else's spells)
for _, e in ipairs({ "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_SUCCEEDED", "UNIT_SPELLCAST_FAILED", "UNIT_SPELLCAST_INTERRUPTED" }) do
  if frame.RegisterUnitEvent then frame:RegisterUnitEvent(e, "player") else frame:RegisterEvent(e) end
end
frame:RegisterEvent("LOOT_OPENED")
frame:RegisterEvent("LOOT_READY")
frame:RegisterEvent("LOOT_CLOSED")
frame:RegisterEvent("BAG_UPDATE_DELAYED")
frame:SetScript("OnEvent", function(_, event, arg1, arg2, arg3)
  if event == "ADDON_LOADED" and arg1 == "MarginScanner" then
    setupDB()
  elseif event == "PLAYER_LOGIN" then
    -- Debug messages last one session: a forgotten "/margin debug on" doesn't keep printing (or stay saved).
    if MarginScannerDB then MarginScannerDB.debug = nil end
    maybeAutoScan()
    -- 1.8.0: everyone (new and existing) is asked once "What do you do for gold?"; after that, what's new as before.
    -- 1.9 (12/18/2026): the question is in the home window's Start here now, so a first login opens the home window
    -- once (one window, not a pop-up and then a window). Players who answered the 1.8 picker aren't asked again.
    if MarginScannerDB and MarginScannerDB.doingAsked ~= PICKER_VERSION then
      local function ask()   -- never in a fight: it waits until you're out
        if InCombatLockdown and InCombatLockdown() then C_Timer.After(10, ask) return end
        MarginScannerDB.doingAsked, MarginScannerDB.welcomed = PICKER_VERSION, WELCOME_VERSION
        if ns.MarginHome and ns.MarginHome.toggle and not (MarginToolsHome and MarginToolsHome:IsShown()) then pcall(ns.MarginHome.toggle) end
      end
      C_Timer.After(5, ask)
    elseif MarginScannerDB and MarginScannerDB.welcomed ~= WELCOME_VERSION then
      C_Timer.After(5, function()
        if InCombatLockdown and InCombatLockdown() then return end
        pcall(showWelcome)
      end)
    end
    pcall(noteBags)
  elseif event == "TRAINER_SHOW" or event == "TRAINER_UPDATE" then
    if MarginScannerDB and MarginScannerDB.debug then say("debug: " .. event) end
    readTrainerSoon()
  elseif event == "UNIT_SPELLCAST_START" then
    if arg1 == "player" and debugOn() then say("debug: casting spell " .. tostring(arg3) .. " (" .. tostring(spellName(arg3)) .. ")") end
    if arg1 == "player" and isDisenchant(arg3) then
      deCasting = lockedItem()
      deBagsBefore = bagCounts()
      if debugOn() then say("debug: Disenchant started, locked item " .. tostring(deCasting)) end
    end
  elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
    if arg1 == "player" and isDisenchant(arg3) then
      deWaiting, deWaitingAt = deCasting or lockedItem() or true, GetTime()
      deCasting = nil
      if debugOn() then say("debug: Disenchant finished, item " .. tostring(deWaiting)) end
    end
  elseif event == "UNIT_SPELLCAST_FAILED" or event == "UNIT_SPELLCAST_INTERRUPTED" then
    if arg1 == "player" and isDisenchant(arg3) then deCasting = nil end
  elseif event == "LOOT_READY" or event == "LOOT_OPENED" then
    -- Fast-loot addons empty the window right away, so read it on the first loot event.
    local ok, err = pcall(readDisenchantLoot)
    if not ok then say("could not read the disenchant loot (" .. tostring(err) .. ").") end
  elseif event == "LOOT_CLOSED" then
    lootHandled = false
  elseif event == "BAG_UPDATE_DELAYED" then
    pcall(noteBags)
  elseif event == "GET_ITEM_INFO_RECEIVED" and waiting[arg1] then
    waiting[arg1] = nil
    waitingCount = waitingCount - 1
    lastAnswerAt = GetTime()
    if arg2 ~= false then record(arg1) end
  end
end)

-- After a game patch (or on the very first login) scan once by itself, a little after logging in.
maybeAutoScan = function()
  setupDB()
  if not MarginScannerDB.auto or scanning then return end
  if MarginScannerDB.scanned and MarginScannerDB.build == currentBuild() then return end
  local firstTime = not MarginScannerDB.scanned
  C_Timer.After(20, function()
    if scanning then return end
    say(firstTime and "no scan saved yet, so scanning items now in the background."
      or "the game was patched since your last scan, so scanning items again in the background.")
    startScan(nil, true)
  end)
end

startScan = function(limit, auto)
  if scanning then say("a scan is already running. /margin stop to stop it.") return end
  setupDB()
  quiet = auto and true or false
  maxId = tonumber(limit) or MAX_ID_DEFAULT
  nextId, lastProgress, newCount, skipped = 1, 0, 0, 0
  if not recipeRunning then wipe(recipeQueue) end
  wipe(waiting)
  waitingCount = 0
  lastAnswerAt = GetTime()
  scanning = true
  if not quiet then say(string.format("scanning item IDs 1 to %d. This takes a few minutes; you can keep playing.", maxId)) end
  step()
end

-- A mistyped command (/margin fnd rune) gets "Did you mean /margin find?" instead of the whole help list;
-- anything else that isn't a command is searched for (/margin runecloth = /margin find runecloth).
local KNOWN = { "find", "gold", "route", "arrow", "minimap", "ah", "ledger", "undercut", "mail", "settings", "cd",
  "alts", "dock", "theme", "sparkle", "prof", "upload", "list", "de", "house", "runs", "tracker", "nodes", "scan", "stop",
  "status", "auto", "recipes", "about", "trainer", "tip", "errors", "bug", "size", "craftnext", "art", "help" }
local function editDistance(a, b)
  local prev = {}
  for j = 0, #b do prev[j] = j end
  for i = 1, #a do
    local cur = { [0] = i }
    for j = 1, #b do
      local cost = (a:sub(i, i) == b:sub(j, j)) and 0 or 1
      cur[j] = math.min(prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + cost)
    end
    prev = cur
  end
  return prev[#b]
end
local function MS_closest(cmd)
  local best, bestD
  local names = {}
  for _, k in ipairs(KNOWN) do names[#names + 1] = k end
  for k in pairs(ns.MarginCommands or {}) do names[#names + 1] = k end
  for _, k in ipairs(names) do
    local d = editDistance(cmd, k)
    if not bestD or d < bestD then best, bestD = k, d end
  end
  if #cmd >= 3 and bestD and bestD <= (#cmd >= 5 and 2 or 1) then return best end
end
local function MS_unknown(cmd, rest)
  local near = MS_closest(cmd)
  local C = ns.MarginUI and ns.MarginUI.S and ns.MarginUI.S.gold or "|cffe8c872"
  if near then
    say("did you mean " .. C .. "/margin " .. near .. (rest ~= "" and (" " .. rest) or "") .. "|r? (/margin help lists them all)")
    return true
  end
  if ns.MarginHome and ns.MarginHome.find then
    ns.MarginHome.find(cmd .. (rest ~= "" and (" " .. rest) or ""))
    return true
  end
  return false
end

-- Extensions add their own /margin commands: MarginCommands.cultivate = { run = function(rest) end,
-- help = { "/margin cultivate", "what it does" } }. Part of the extension contract.
ns.MarginCommands = ns.MarginCommands or {}

SLASH_MARGINSCANNER1 = "/margin"
SlashCmdList.MARGINSCANNER = function(msg)
  local cmd, rest = (msg or ""):lower():match("^%s*(%S*)%s*(.-)%s*$")
  if cmd == "" then   -- /margin on its own: the home screen (MarginHome.lua)
    if ns.MarginHome then ns.MarginHome.toggle() else say("type /margin help for the commands.") end
    return
  end
  if ns.MarginGold and ns.MarginGold.command(cmd, rest) then return end   -- /margin gold, /margin house (MarginGold.lua)
  local ext = ns.MarginCommands[cmd]
  if ext and ext.run then   -- extensions get the rest as typed (a note keeps its capitals)
    ext.run((msg or ""):match("^%s*%S+%s*(.-)%s*$") or rest)
    return
  end
  if cmd == "scan" then
    startScan(rest ~= "" and rest or nil)
  elseif cmd == "stop" then
    if scanning then finish(" (stopped early)") else say("no scan is running.") end
  elseif cmd == "status" then
    setupDB()
    local when = MarginScannerDB.scanned and ns.MarginUI.dateText(MarginScannerDB.scanned, true) or "never"
    local skills = 0
    for _ in pairs(MarginScannerDB.skills) do skills = skills + 1 end
    local des = 0
    for _ in pairs(MarginScannerDB.disenchant) do des = des + 1 end
    say(string.format("%d items, %d recipe skill levels and %d disenchanted item types saved. Last finished scan: %s (game %s). Automatic scan after patches: %s.%s", countItems(), skills, des, when,
      MarginScannerDB.build or "?", MarginScannerDB.auto and "on" or "off",
      scanning and string.format(" Scanning now: ID %d of %d, %d waiting.", nextId, maxId, waitingCount) or ""))
  elseif cmd == "auto" then
    setupDB()
    if rest == "on" or rest == "off" then MarginScannerDB.auto = rest == "on" end
    say("automatic scan after game patches is " .. (MarginScannerDB.auto and "ON" or "OFF") .. ". (/margin auto on or /margin auto off)")
  elseif cmd == "recipes" then
    setupDB()
    if scanning then say("wait for the item scan to finish first.") return end
    if recipeRunning then say("already reading recipe items.") return end
    startRecipePass(true)
    if not recipeRunning then say("no recipe items saved yet. Type /margin scan first.") end
  elseif cmd == "about" then
    local ok, err = pcall(showWelcome, true)
    if not ok then say("could not open the window (" .. tostring(err) .. ").") end
  elseif cmd == "debug" then
    setupDB()
    if rest == "on" or rest == "off" then MarginScannerDB.debug = rest == "on" or nil end
    say("debug messages are " .. (MarginScannerDB.debug and "ON until you log out" or "OFF") .. ". (/margin debug on or /margin debug off)")
  elseif cmd == "trainer" then
    -- Prints what the open trainer window reports, to see why recipes are not recorded.
    if not GetNumTrainerServices then say("this game version has no trainer functions.") return end
    local n = GetNumTrainerServices() or 0
    say(string.format("trainer: %d entries. Skill req function: %s, item link function: %s.", n,
      GetTrainerServiceSkillReq and "yes" or "NO", GetTrainerServiceItemLink and "yes" or "NO"))
    if GetTrainerServiceTypeFilter then
      say(string.format("filters: available=%s unavailable=%s used=%s", tostring(GetTrainerServiceTypeFilter("available")),
        tostring(GetTrainerServiceTypeFilter("unavailable")), tostring(GetTrainerServiceTypeFilter("used"))))
    end
    local shown = 0
    for i = 1, n do
      local name, sub, category = GetTrainerServiceInfo(i)
      if category ~= "header" and shown < 6 then
        shown = shown + 1
        local ok, a, b, c = pcall(GetTrainerServiceSkillReq, i)
        local link = GetTrainerServiceItemLink and GetTrainerServiceItemLink(i)
        say(string.format("%d. %s [%s] req: %s %s %s | item link: %s", i, tostring(name), tostring(category),
          ok and tostring(a) or ("error " .. tostring(a)), tostring(b), tostring(c), link and "yes" or "none"))
      end
    end
    if n == 0 then say("open a trainer's window first, then type /margin trainer.") else readTrainerNow() end
  elseif cmd == "tip" then
    -- Prints an item's tooltip lines: /margin tip 2598
    local id = tonumber(rest)
    if not id then say("type /margin tip <item id>, for example /margin tip 2598") return end
    tip:ClearLines()
    tip:SetOwner(WorldFrame, "ANCHOR_NONE")
    tip:SetItemByID(id)
    say(string.format("item %d tooltip has %d lines:", id, tip:NumLines()))
    for i = 1, math.min(tip:NumLines(), 12) do
      local line = _G["MarginScannerTooltipTextLeft" .. i]
      say(i .. ": " .. tostring(line and line:GetText()))
    end
  elseif cmd == "clear" then
    if scanning then say("stop the scan first (/margin stop).") return end
    local gold = MarginScannerDB and MarginScannerDB.gold   -- gold sessions are kept
    MarginScannerDB = nil
    setupDB()
    MarginScannerDB.gold = gold
    say("saved items cleared.")
  elseif cmd ~= "help" and cmd ~= "?" and MS_unknown(cmd, rest) then
    return
  else
    -- /margin help: the everyday commands, one per line. /margin help all: the rest.
    local C, G = (ns.MarginUI.S.gold), (ns.MarginUI.S.warm)
    local function line(c, what) DEFAULT_CHAT_FRAME:AddMessage("   " .. C .. c .. "|r  " .. G .. what .. "|r") end
    -- Six everyday ones (8 Dec streamline): everything else is on the home screen and in Settings, and listed by
    -- /margin help all.
    say("commands:")
    line("/margin", "home screen: everything starts here")
    line("/margin find <name>", "search windows, settings, routes and your items")
    line("/margin gold", "the GOLD window: this session and this week")
    line("/margin route", "farm route for this zone")
    line("/margin upload", "a code for margintools.app/upload: your spots, house and professions")
    line("/margin settings", "all settings in one window")
    if rest == "all" then
      line("/margin house", "choose your auction house")
      line("/margin list", "paste a shopping list from margintools.app")
      line("/margin cd", "profession cooldowns on all your characters (on|off: the ready toast)")
      line("/margin ledger", "the GOLD window on This week: where your gold came from")
      line("/margin runs", "your dungeon runs")
      line("/margin tracker on|off", "the dungeon tracker (opens when you enter a dungeon)")
      line("/margin alts", "item counts on your characters (forget <name>, on|off)")
      line("/margin scan", "scan items to help Margin")
      line("/margin dock", "moved auction house and profession panels back in place")
      line("/margin reset windows", "every Margin window back where it started")
      line("/margin theme margin|graphite", "color theme (after /reload)")
      for _, e in pairs(ns.MarginCommands) do if e.help then line(e.help[1], e.help[2]) end end
      line("/margin size 70-200", "window size (or drag the bottom-right corner)")
      line("/margin minimap on|off", "minimap button")
      line("/margin de", "the disenchant queue: one click or key press per item")
      line("/margin de on|off|full", "disenchant value on item tooltips (Shift: full list)")
      line("/margin ah on|off", "auction house helpers: your house, deal tags, pricing help")
      line("/margin prof on|off", "profit and shopping list panel in the profession window")
      line("/margin craftnext on|off", "Ready to craft in the profession window")
      line("/margin undercut on|off", "undercut check on the Auctions tab")
      line("/margin mail on|off", "Auction mail summary at the mailbox")
      line("/margin arrow on|off", "floating route arrow")
      line("/margin sparkle on|off", "gold sparkle on route nodes near you")
      line("/margin nodes on|off", "record where you gather")
      line("/margin gold dungeons|quests|mobs on|off", "what counts")
      line("/margin gold code", "the session code of your last gold session")
      line("/margin status · stop · auto on|off", "the item scan")
      line("/margin ledger on|off", "the gold ledger")
      line("/margin about", "welcome window")
      line("/margin bug", "report a bug on Margin's Discord")
      line("/margin errors · errors clear", "Margin Tools errors noted for your next upload")
      line("/margin perf · perf reset", "how much time and memory Margin Tools uses")
      line("/margin clear · recipes · trainer · debug on|off", "troubleshooting")
    else
      DEFAULT_CHAT_FRAME:AddMessage("   " .. G .. "More: |r" .. C .. "/margin help all|r")
    end
  end
end
