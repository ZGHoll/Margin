-- Margin Scanner: records item details straight from the game for Margin (https://margintools.app).
-- Type /margin scan, wait for "Scan finished", then /reload (or log out) so WoW writes the file:
--   World of Warcraft\_forever_\WTF\Account\<ACCOUNT>\SavedVariables\MarginScanner.lua
-- Upload that file to the Margin repository's game-data folder.
--
-- For each item it saves one line: vendor price (copper), quality, item level, class, subclass, equip slot, name.
-- It also notes recipe skill levels (from recipe tooltips and trainers) and what your disenchants give.
-- Addons cannot use the internet, so nothing is sent anywhere; WoW just saves this table to disk.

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
  DEFAULT_CHAT_FRAME:AddMessage((MarginUI.S.gold .. "Margin Tools|r: ") .. msg)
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
    say(string.format(("recipe items read: skill levels found for %d of %d%s. %d recipe skill levels saved in total. Type " .. MarginUI.S.gold .. "/reload|r to save them."),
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
    say(string.format(("recorded %d %s recipes from this trainer. Type " .. MarginUI.S.gold .. "/reload|r later to save them."), saved, profession))
  elseif MarginScannerDB.debug then
    say(string.format(("debug: this trainer lists %d entries, none with a profession skill requirement. Type " .. MarginUI.S.gold .. "/margin trainer|r for details."), GetNumTrainerServices() or 0))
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
  for bag = 0, 4 do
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
  for bag = 0, 4 do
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
    say(("Now type " .. MarginUI.S.gold .. "/reload|r (or log out) so WoW writes the file, then upload it to Margin."))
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

-- ---- welcome window: what the addon does, how and why. Shown at login once per version, or with /margin about.
local WELCOME_VERSION = "1.4.3"
local GOLD = "|cffd6b26a"
MarginUI.onTheme(function(S) GOLD = S.gold end)   -- colour theme
local function welcomeText() return table.concat({
  GOLD .. "Farm routes|r",
  "Type /margin route for a herb or ore route through the zone you're in. A gold arrow leads you from one patch of nodes to the next, the route shows on your minimap and world map, and the gold window compares your gold per hour with the route's. No other addons needed. /margin arrow off hides the floating arrow.",
  "",
  GOLD .. "Gold per hour|r",
  "A small window opens the first time you gather, skin or fish, and shows what you're earning per hour at auction prices. Pick your auction house with /margin house. Type /margin gold to show or hide it, or /margin for the home screen with everything in one place. Dungeon loot and quest rewards can count too: /margin gold dungeons on, /margin gold quests on.",
  "",
  GOLD .. "Node positions|r",
  "When you gather a herb or ore node, Margin Tools notes where it was. Nothing leaves your computer unless you upload your file, and it helps Margin build routes for new zones like the Riverglades. /margin nodes off stops it.",
  "",
  GOLD .. "Dungeon runs|r",
  "Each dungeon run is noted (time inside, loot, group size, level and class) so Margin can show real gold per hour for each dungeon once you upload your file. /margin runs lists yours; /margin runs class off leaves out your class.",
  "",
  GOLD .. "What the scanner does|r",
  "Records each item's vendor price, item level and quality, the skill level each recipe needs, and what your disenchants give.",
  "",
  GOLD .. "How it works|r",
  "- After you log in, and again after each game patch, it reads the game's own item data in the background. It takes a few minutes and you can keep playing.",
  "- Opening a profession trainer records that trainer's recipes.",
  "- Disenchanting notes which materials you got.",
  "Nothing is sent anywhere: addons can't use the internet. WoW saves everything to a file when you log out or type /reload.",
  "",
  GOLD .. "Why it helps|r",
  "Blizzard's web data gets some vendor prices wrong for WoW Forever. Upload your file and Margin's crafting and flip lists use real in-game numbers, for you and everyone else.",
  "",
  (MarginUI.S.grey .. "Your file: World of Warcraft\\_forever_\\WTF\\Account\\<account>\\SavedVariables\\MarginScanner.lua|r"),
}, "\n") end   -- built when shown, so it uses your colour theme
MARGIN_TITLE_FONT = "Interface\\AddOns\\MarginScanner\\Fonts\\Cinzel-Margin.ttf"   -- Cinzel (SIL OFL), trimmed; titles only
MARGIN_SITE = MARGIN_SITE or "margintools.app"   -- the site address, in one place (also used by MarginGold.lua)
local UPLOAD_ADDRESS = MARGIN_SITE .. "/upload.html"
local welcomeFrame

local function buildWelcome()
  local f = CreateFrame("Frame", "MarginScannerWelcome", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
  f:SetSize(480, 400)
  f:SetPoint("CENTER", 0, 60)
  f:SetFrameStrata("DIALOG")
  f:SetClampedToScreen(true)
  f:EnableMouse(true)
  f:SetMovable(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", f.StartMoving)
  f:SetScript("OnDragStop", f.StopMovingOrSizing)
  if f.SetBackdrop then
    f:SetBackdrop({ bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark",
      edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Gold-Border", tile = true, tileSize = 32, edgeSize = 32,
      insets = { left = 11, right = 12, top = 12, bottom = 11 } })
  end
  tinsert(UISpecialFrames, "MarginScannerWelcome")  -- Esc closes it

  local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
  title:SetPoint("TOP", 0, -22)
  title:SetText("Margin Tools")
  title:SetFont(MARGIN_TITLE_FONT, 16, "")
  local sub = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  sub:SetPoint("TOP", title, "BOTTOM", 0, -4)
  sub:SetText("for Margin, free gold-making tools for WoW Forever")

  local body = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  body:SetPoint("TOPLEFT", 26, -64)
  body:SetWidth(428)
  body:SetJustifyH("LEFT")
  body:SetJustifyV("TOP")
  if body.SetSpacing then body:SetSpacing(2) end
  body:SetText(welcomeText())

  local label = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  label:SetPoint("TOPLEFT", body, "BOTTOMLEFT", 0, -16)
  label:SetText("Upload it at:")
  local box = CreateFrame("EditBox", nil, f, "InputBoxTemplate")
  box:SetSize(200, 22)
  box:SetPoint("LEFT", label, "RIGHT", 12, 0)
  box:SetAutoFocus(false)
  box:SetText(UPLOAD_ADDRESS)
  box:SetCursorPosition(0)
  box:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)
  box:SetScript("OnTextChanged", function(self, userInput) if userInput then self:SetText(UPLOAD_ADDRESS) self:HighlightText() end end)
  box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  local hint = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  hint:SetPoint("LEFT", box, "RIGHT", 8, 0)
  hint:SetText("click, then Ctrl+C")

  local ok = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
  ok:SetSize(120, 24)
  ok:SetPoint("BOTTOM", 0, 20)
  ok:SetText("Got it")
  ok:SetScript("OnClick", function() f:Hide() end)
  if MarginUI then MarginUI.close(f) end

  local foot = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  foot:SetPoint("BOTTOM", ok, "TOP", 0, 8)
  foot:SetText("Type /margin for commands, or /margin about to see this again.")

  f:SetScript("OnHide", function()
    if MarginScannerDB then MarginScannerDB.welcomed = WELCOME_VERSION end
  end)
  -- Fit the window to the text.
  f:SetHeight(64 + body:GetStringHeight() + 16 + 22 + 90)
  return f
end

local function showWelcome()
  if InCombatLockdown and InCombatLockdown() then
    C_Timer.After(10, showWelcome)  -- never pop up in the middle of a fight
    return
  end
  welcomeFrame = welcomeFrame or buildWelcome()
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
    maybeAutoScan()
    if MarginScannerDB and MarginScannerDB.welcomed ~= WELCOME_VERSION then
      C_Timer.After(5, function() pcall(showWelcome) end)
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

SLASH_MARGINSCANNER1 = "/margin"
SlashCmdList.MARGINSCANNER = function(msg)
  local cmd, rest = (msg or ""):lower():match("^%s*(%S*)%s*(.-)%s*$")
  if cmd == "" then   -- /margin on its own: the home screen (MarginHome.lua)
    if MarginHome then MarginHome.toggle() else say("type /margin help for the commands.") end
    return
  end
  if MarginGold and MarginGold.command(cmd, rest) then return end   -- /margin gold, /margin house (MarginGold.lua)
  if cmd == "scan" then
    startScan(rest ~= "" and rest or nil)
  elseif cmd == "stop" then
    if scanning then finish(" (stopped early)") else say("no scan is running.") end
  elseif cmd == "status" then
    setupDB()
    local when = MarginScannerDB.scanned and date("%Y-%m-%d %H:%M", MarginScannerDB.scanned) or "never"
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
    local ok, err = pcall(showWelcome)
    if not ok then say("could not open the window (" .. tostring(err) .. ").") end
  elseif cmd == "debug" then
    setupDB()
    if rest == "on" or rest == "off" then MarginScannerDB.debug = rest == "on" or nil end
    say("debug messages are " .. (MarginScannerDB.debug and "ON" or "OFF") .. ". (/margin debug on or /margin debug off)")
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
  else
    -- /margin help: the everyday commands, one per line. /margin help all: the rest.
    local C, G = (MarginUI.S.gold), (MarginUI.S.warm)
    local function line(c, what) DEFAULT_CHAT_FRAME:AddMessage("   " .. C .. c .. "|r  " .. G .. what .. "|r") end
    say("commands:")
    line("/margin", "home screen")
    line("/margin gold", "gold per hour window")
    line("/margin route", "farm route for this zone")
    line("/margin house", "choose your auction house")
    line("/margin settings", "all settings in one window")
    line("/margin theme margin|graphite", "color theme (after /reload)")
    line("/margin alts", "item counts on your characters (forget <name>, on|off)")
    line("/margin cd", "profession cooldowns on all your characters (on|off: the ready toast)")
    line("/margin runs", "your dungeon runs")
    line("/margin ledger", "your gold this week, by where it came from")
    line("/margin list", "paste a shopping list from margintools.app")
    line("/margin scan", "scan items to help Margin")
    line("/margin upload", "a code for margintools.app/upload: your spots, house and professions")
    if rest == "all" then
      line("/margin size 70-200", "window size (or drag the bottom-right corner)")
      line("/margin minimap on|off", "minimap button")
      line("/margin de on|off|full", "disenchant value on item tooltips (Shift: full list)")
      line("/margin ah on|off", "auction house helpers: your house, deal tags, pricing help")
      line("/margin prof on|off", "profit and shopping list panel in the profession window")
      line("/margin craftnext on|off", "Ready to craft in the profession window")
      line("/margin undercut on|off", "undercut check on the Auctions tab")
      line("/margin mail on|off", "Collect all at the mailbox")
      line("/margin arrow on|off", "floating route arrow")
      line("/margin sparkle on|off", "gold sparkle on route nodes near you")
      line("/margin nodes on|off", "record where you gather")
      line("/margin gold dungeons|quests|mobs on|off", "what counts")
      line("/margin status · stop · auto on|off", "the item scan")
      line("/margin ledger on|off", "the gold ledger")
      line("/margin about", "welcome window")
      line("/margin errors · errors clear", "Margin Tools errors noted for your next upload")
      line("/margin perf · perf reset", "how much time and memory Margin Tools uses")
      line("/margin clear · recipes · trainer · debug on|off", "troubleshooting")
    else
      DEFAULT_CHAT_FRAME:AddMessage("   " .. G .. "More: |r" .. C .. "/margin help all|r")
    end
  end
end
