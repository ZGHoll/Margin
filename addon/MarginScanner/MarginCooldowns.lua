-- Margin Tools: profession cooldowns (1.7.0). Mooncloth, transmutes, the Salt Shaker, and any other crafting
-- cooldown the profession window shows (so cooldowns Forever adds are found too). Margin asks the game, never guesses
-- a duration, and saves when each one comes back as a clock time, per character, in your account's saved data, so
-- your main sees your alts' cooldowns and gets a toast when one is ready ("Mooncloth ready on Zachalt").
-- Home screen tile, Settings > Professions > Cooldown alerts, /margin cd.
local ns = select(2, ...)   -- Margin Tools' own table: what the files share, so none of it is global
ns.takeIn("MarginAccounts")
ns.MarginCooldowns = ns.MarginCooldowns or {}
local CD = ns.MarginCooldowns
local GOLDC, GREYC, GREENC = ns.MarginUI.S.gold, ns.MarginUI.S.grey, "|cff6bd978"
ns.MarginUI.onTheme(function(S) GOLDC = S.gold GREYC = S.grey end)   -- colour theme
local CHECK_EVERY = 30   -- seconds between checks for a cooldown coming back

local function gdb() return ns.MarginGold and ns.MarginGold.db and ns.MarginGold.db() end
local function say(msg) DEFAULT_CHAT_FRAME:AddMessage(GOLDC .. "Margin Tools|r: " .. msg) end
local function who() return (UnitName and UnitName("player") or "?") .. "-" .. (GetRealmName and GetRealmName() or "") end
local function shortName(key) return (key:match("^(.-)%-") or key) end
function CD.alertsOn() local d = gdb() return not (d and d.cdAlerts == false) and (not ns.MarginUI.on or ns.MarginUI.on("cds")) end

-- Known cooldowns. On Forever every transmute has its own cooldown (12/11/2026: they were counted as one, so
-- "Transmute" read as on cooldown while another transmute was ready): each is its own row, named by the game.
local SPELLS = {
  { key = "mooncloth", name = "Mooncloth", ids = { 18560 } },
}
local TRANSMUTES = { 17187, 11479, 11480, 17564, 17563, 17560, 17561, 17566, 17565, 17559, 17562, 25146 }
for _, id in ipairs(TRANSMUTES) do SPELLS[#SPELLS + 1] = { transmute = true, ids = { id } } end
-- What each one makes, for its picture (Zach, 12/23/2026: "Mooncloth icon for mooncloth, etc.").
local MAKES = { [17187] = 12360, [11479] = 3577, [11480] = 6037, [17564] = 12808, [17563] = 7080, [17560] = 7076, [17561] = 7080, [17566] = 12803,
  [17565] = 7076, [17559] = 7078, [17562] = 7082, [25146] = 7068 }
local MAKES_KEY = { mooncloth = 14342, saltshaker = 15846 }
-- The Salt Shaker's cooldown sits on the character (the spell it casts), not on the item: hand the shaker to
-- another character and they can use it. The item's own reading can still say "cooling down" while the game lets
-- you use it (a player's report, 12/11/2026), so the character's spell cooldown decides when the game gives one.
local ITEMS = {
  { key = "saltshaker", name = "Salt Shaker", id = 15846, spell = 19566 },
}

-- ---------------------------------------------------------------- reading the game
-- Seconds left from the game's start + duration. After a while the game's clock wraps for long cooldowns: a
-- cooldown started before the wrap reports a start later than now (2^32 ms ahead), which read as "51 days".
local WRAP = 4294967.296
local function leftFrom(start, duration)
  local now = GetTime()
  if start > now then start = start - WRAP end
  local left = start + duration - now
  if left > duration then left = duration end   -- never more than the cooldown itself
  return math.max(0, left)
end
local function spellLeft(id)
  local start, duration, answered
  if C_Spell and C_Spell.GetSpellCooldown then
    local info = C_Spell.GetSpellCooldown(id)
    if type(info) == "table" then start, duration = info.startTime, info.duration end
  end
  answered = start ~= nil and duration ~= nil
  if not answered or duration <= 1.5 then return 0, answered end   -- 1.5 s or less: the global cooldown
  return leftFrom(start, duration), true
end
local function knows(id)
  local book = C_SpellBook
  if not book then return false end
  local mine = Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player
  for _, f in ipairs({ book.IsSpellKnown or false, book.IsSpellInSpellBook or false }) do
    if f then local ok, r = pcall(f, id, mine, false) if ok and r then return true end end
  end
  return false
end
local function itemLeft(id)
  local f = (C_Container and C_Container.GetItemCooldown) or GetItemCooldown
  if not f then return 0 end
  local start, duration = f(id)
  if not (start and duration) or duration <= 1.5 then return 0 end
  return leftFrom(start, duration)
end
local function hasItem(id)
  local n = (C_Item and C_Item.GetItemCount and C_Item.GetItemCount(id, true)) or (GetItemCount and GetItemCount(id, true)) or 0
  return n > 0
end

local function mine()
  local d = gdb()
  if not d then return nil end
  d.cds = type(d.cds) == "table" and d.cds or {}
  local key = who()
  d.cds[key] = type(d.cds[key]) == "table" and d.cds[key] or {}
  return d.cds[key]
end
local function note(e, key, name, left, icon)
  if left > WRAP then left = left - WRAP end   -- the profession window's figure can carry the same clock wrap
  if left > 14 * 86400 then return end          -- still impossible: skip rather than save a wrong time
  local readyAt = time() + math.floor(left + 0.5)
  local old = e[key]
  -- keep the time steady (a second either way is the same cooldown, not a new one)
  if old and math.abs((old.readyAt or 0) - readyAt) <= 2 then readyAt = old.readyAt end
  -- ready now and already ready before: the same "ready", not a new one (otherwise every scan, up to once a
  -- second, saved "ready at now" and the toast and chat line came back each time)
  if left <= 0 and old and old.readyAt and old.readyAt <= time() then readyAt = old.readyAt end
  e[key] = { name = name, readyAt = readyAt, icon = icon or old and old.icon or nil }
end

-- This character's known cooldowns: spells and items any time, plus whatever the open profession window lists.
function CD.scan()
  local e = mine()
  if not e then return end
  for _, s in ipairs(SPELLS) do
    local known, left = false, 0
    for _, id in ipairs(s.ids) do
      if knows(id) then known = true left = math.max(left, (spellLeft(id))) end
    end
    -- Forever doesn't always report profession recipes as known spells by id: look the recipe up by name too
    -- (the game only answers a name lookup for spells this character knows), then read its cooldown by that id.
    if not known and GetSpellInfo then
      for _, id in ipairs(s.ids) do
        local okN, nm = pcall(GetSpellInfo, id)
        if okN and nm then
          local okK, _, _, _, _, _, _, kid = pcall(GetSpellInfo, nm)
          if okK and kid then known = true left = math.max(left, (spellLeft(kid))) end
        end
      end
    end
    if known then
      local key, name = s.key, s.name
      if s.transmute then
        local okN, nm = pcall(GetSpellInfo or function() end, s.ids[1])
        name = okN and nm or ("Transmute " .. s.ids[1])
        key = "r:" .. name   -- the same row the profession window gives it
      end
      -- a transmute shows once you've used it (an alchemist knows a dozen: a dozen "Ready" rows is clutter)
      if not s.transmute or left > 0 or e[key] then note(e, key, name, left) end
    end
  end
  e.transmute = nil   -- the old single "Transmute" row (before 12/11/2026)
  for _, it in ipairs(ITEMS) do
    if hasItem(it.id) then
      local left = itemLeft(it.id)
      if it.spell then
        local sl, answered = spellLeft(it.spell)
        if answered then left = sl end
      end
      note(e, it.key, it.name, left)
    end
  end
end
local function groupOf(name)
  if name == "Mooncloth" then return "mooncloth", "Mooncloth" end
  return "r:" .. name, name
end
function CD.scanProfession()
  local e = mine()
  if not e then return end
  local T = C_TradeSkillUI
  if T and T.GetAllRecipeIDs and T.GetRecipeCooldown then
    local ok, ids = pcall(T.GetAllRecipeIDs)
    for _, rid in ipairs(ok and type(ids) == "table" and ids or {}) do
      local okC, left = pcall(T.GetRecipeCooldown, rid)
      local okI, info = pcall(T.GetRecipeInfo, rid)
      if okI and type(info) == "table" and info.learned ~= false and info.name and okC and type(left) == "number" then
        local key, name = groupOf(info.name)
        if left > 0 or e[key] then note(e, key, name, left, type(info.icon) == "number" and info.icon or nil) end
      end
    end
  elseif GetNumTradeSkills and GetTradeSkillCooldown and GetTradeSkillInfo then
    for i = 1, GetNumTradeSkills() or 0 do
      local name, kind = GetTradeSkillInfo(i)
      if name and kind ~= "header" then
        local left = GetTradeSkillCooldown(i)
        if left and left > 0 then
          local key, label = groupOf(name)
          note(e, key, label, left)
        end
      end
    end
  end
end

-- ---------------------------------------------------------------- other WoW accounts on this PC (12/25/2026)
-- The game keeps addon data per WoW account, so a second sub's characters never reach this file. The Margin Tools app
-- reads every account's saved file on the PC and writes their cooldowns into the addon's Accounts.lua
-- (MarginAccounts = { at, list = { { n, saved, cds = { [charKey] = { [key] = { name, readyAt, icon } } } } } }),
-- read at login and /reload. A character this account has itself is always taken from here, never from that file,
-- so only the other accounts' characters come from it. They're as fresh as that account's last save (logout, /reload).
-- Accounts are numbered as the app numbers them (1, 2... in the folders' order); each can be given a name, kept under
-- its id: a new account's folder can come before it, and every number after that one moves up (12/26/2026).
function CD.othersOn()
  local d = gdb()
  return not (d and d.cdOther == false) and (not ns.MarginUI.on or ns.MarginUI.on("cds"))
end
local function nameKey(n)   -- its id; its number while an older addon or app gives none
  for _, a in ipairs(CD.allAccounts()) do if a.n == n then return a.id or n end end
  return n
end
-- The name it was given, or nil.
function CD.givenName(n)
  local d = gdb()
  local v = d and type(d.accountNames) == "table" and d.accountNames[nameKey(n)]
  return type(v) == "string" and v ~= "" and v or nil
end
function CD.accountName(n) return CD.givenName(n) or ("Account " .. tostring(n)) end
-- Names given by number (up to 2.0.6) go to the account's id, once it has one.
function CD.moveNames()
  local d = gdb()
  local names = d and type(d.accountNames) == "table" and d.accountNames
  if not names then return end
  for _, a in ipairs(CD.allAccounts()) do
    if a.id and names[a.n] then
      names[a.id] = names[a.id] or names[a.n]
      names[a.n] = nil
    end
  end
end
function CD.setAccountName(n, name)
  local d = gdb()
  n = tonumber(n)
  if not (d and n) then return end
  d.accountNames = type(d.accountNames) == "table" and d.accountNames or {}
  name = tostring(name or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|", ""):gsub("^%s+", ""):gsub("%s+$", "")
  local letters = {}   -- 24 at most, as the box takes; whole ones (an accented letter is two bytes or more)
  for l in name:gmatch("[^\128-\191][\128-\191]*") do if #letters < 24 then letters[#letters + 1] = l end end
  name = table.concat(letters)
  d.accountNames[nameKey(n)] = name ~= "" and name or nil
  if not next(d.accountNames) then d.accountNames = nil end
end
-- This account's own made-up id, kept in its saved data and copied by the app (0.2.1): how its own entry is told from
-- another account's. By name alone it can't be: the game gives addons only a first name and no realm, so a "Suln" on
-- each account looked like one character, and the other account's stayed hidden (12/26/2026). Never uploaded.
function CD.ownId()
  local d = gdb()
  if not d then return nil end
  if type(d.acctId) ~= "string" or not d.acctId:match("^[a-z0-9]+$") then
    d.acctId = string.format("%x%06x%06x", time(), math.random(0, 0xffffff), math.random(0, 0xffffff))
  end
  return d.acctId
end
-- Is this character of entry a another account's? With no id yet, or the same one (a copied WTF folder), names decide.
local function others(a, charKey, own)
  local id = CD.ownId()
  if a.id and id and a.id ~= id then return true end
  return own[charKey] == nil
end
-- What the app wrote, checked: { { n, saved, cds } } in the app's order. Anything malformed is left out.
function CD.allAccounts()
  local A = ns.MarginAccounts
  local out = {}
  if type(A) ~= "table" or type(A.list) ~= "table" then return out end
  for _, a in ipairs(A.list) do
    local n = type(a) == "table" and tonumber(a.n)
    if n and n >= 1 and n <= 16 and type(a.cds) == "table" then
      out[#out + 1] = { n = math.floor(n), saved = tonumber(a.saved), cds = a.cds, id = type(a.id) == "string" and a.id or nil }
    end
  end
  return out
end
-- The other accounts: those with a character this account doesn't have. { { n, saved, name, chars = { "Thornwick", ... } } }
function CD.accounts()
  local d = gdb()
  local own = d and type(d.cds) == "table" and d.cds or {}
  local out = {}
  for _, a in ipairs(CD.allAccounts()) do
    local chars = {}
    for charKey, e in pairs(a.cds) do
      if type(charKey) == "string" and type(e) == "table" and others(a, charKey, own) then chars[#chars + 1] = shortName(charKey) end
    end
    if #chars > 0 then
      table.sort(chars)
      out[#out + 1] = { n = a.n, saved = a.saved, name = CD.accountName(a.n), chars = chars }
    end
  end
  return out
end
-- /margin cd check: the first step that's missing between the other account and this window, in one line.
function CD.whyNone()
  local A = ns.MarginAccounts
  if not CD.othersOn() then return "Cooldowns from other accounts is off. Settings > Professions." end
  if type(A) ~= "table" then return "the game didn't load Accounts.lua. Update Margin Tools, then close the game fully and start it again." end
  if type(A.list) ~= "table" or #A.list == 0 then
    return "the Margin Tools app hasn't written anything yet. Open the app (0.2.1 or newer) on this PC, check it has this WoW folder, then /reload."
  end
  local ver = type(A.app) == "string" and " (app " .. A.app .. ")" or " (an older app: update it to 0.2.1)"
  local list = CD.accounts()
  if #list == 0 and #A.list < 2 then return "the app finds only one WoW account with Margin Tools in this WoW folder" .. ver .. ". Log in on the other one with Margin Tools on, then log out." end
  if #list == 0 then
    return "the app reads " .. #A.list .. " accounts" .. ver .. ", but no cooldowns from the other one. On its crafter, open the profession, then /reload there, wait 10 seconds and /reload here."
  end
  local t = {}
  for _, a in ipairs(list) do t[#t + 1] = a.name .. ": " .. table.concat(a.chars, ", ") .. ", saved " .. CD.savedText(a.saved) end
  return "working" .. ver .. ". " .. table.concat(t, " / ")
end
-- "today, 2:41 PM", "yesterday, 9:05 AM", "12/23/2026" for when an account last saved.
function CD.savedText(t)
  if not t then return "" end
  local now = time()
  local day, today = date("%Y-%m-%d", t), date("%Y-%m-%d", now)
  local clock = date("%I:%M %p", t):gsub("^0", "")
  if day == today then return "today, " .. clock end
  if day == date("%Y-%m-%d", now - 86400) then return "yesterday, " .. clock end
  return (ns.MarginUI and ns.MarginUI.dateText and ns.MarginUI.dateText(t)) or date("%m/%d/%Y", t)
end

-- ---------------------------------------------------------------- reading what's saved
-- Every character's cooldowns, ready ones first, then soonest. { name, char, readyAt, ready, me }
-- A character on another account also has acct (its number), acctName and plain (the name without the account),
-- and char reads "Thornwick (Alt sub)".
function CD.list()
  local d = gdb()
  local out, now, me = {}, time(), who()
  if CD.othersOn() then
    local own = d and type(d.cds) == "table" and d.cds or {}
    for _, a in ipairs(CD.allAccounts()) do
      local acctName = CD.accountName(a.n)
      for charKey, e in pairs(a.cds) do
        if type(charKey) == "string" and type(e) == "table" and others(a, charKey, own) then
          local plain = shortName(charKey)
          for key, c in pairs(e) do
            local at = type(c) == "table" and tonumber(c.readyAt)
            if type(key) == "string" and at and at - now <= 14 * 86400 then
              out[#out + 1] = { key = key, name = type(c.name) == "string" and c.name or key, charKey = charKey,
                char = plain .. " (" .. acctName .. ")", plain = plain, acct = a.n, acctName = acctName, saved = a.saved,
                readyAt = at, ready = at <= now, me = false, icon = c.icon }
            end
          end
        end
      end
    end
  end
  for charKey, e in pairs(d and type(d.cds) == "table" and d.cds or {}) do
    for key, c in pairs(e) do
      if type(c) == "table" and c.readyAt and c.readyAt - now > 14 * 86400 then
        e[key] = nil   -- saved from the clock wrap above ("51 days"): wrong, dropped until the next scan
      elseif type(c) == "table" and c.readyAt then
        out[#out + 1] = { key = key, name = c.name or key, charKey = charKey, char = shortName(charKey),
                          readyAt = c.readyAt, ready = c.readyAt <= now, me = charKey == me, icon = c.icon }
      end
    end
  end
  table.sort(out, function(a, b)
    if a.ready ~= b.ready then return a.ready end
    if a.readyAt ~= b.readyAt then return a.readyAt < b.readyAt end
    return a.char < b.char
  end)
  return out
end
function CD.left(secs)
  secs = math.max(0, secs or 0)
  local d, h, m = math.floor(secs / 86400), math.floor(secs % 86400 / 3600), math.floor(secs % 3600 / 60)
  if d > 0 then return d .. "d " .. h .. "h" end
  if h > 0 then return h .. "h " .. m .. "m" end
  return math.max(m, 1) .. "m"
end

-- ---- its picture: what it makes; else what the profession window showed; else a stand-in
local ICONS = { mooncloth = "Interface\\Icons\\INV_Fabric_Moonrag_01" }
function CD.item(c)
  if MAKES_KEY[c.key] then return MAKES_KEY[c.key] end
  for spell, item in pairs(MAKES) do   -- (saved by the name the game gives the spell)
    local ok, name = pcall(GetSpellInfo or function() end, spell)
    if ok and name and name == c.name then return item end
  end
end
function CD.icon(c)
  local id = CD.item(c)
  return id and ns.MarginItems and ns.MarginItems.iconFor and ns.MarginItems.iconFor(id) or c.icon or ICONS[c.key]
    or (tostring(c.key):find("^r:Transmute") and "Interface\\Icons\\Trade_Alchemy")
    or (tostring(c.key):find("^r:") and "Interface\\Icons\\Trade_Engineering") or "Interface\\Icons\\INV_Misc_PocketWatch_01"
end
-- "Transmute: Arcanite" is "Arcanite" where there's little room.
function CD.short(c) return tostring(c.key):find("^r:") and c.name:match("^[^:]+:%s*(.+)$") or c.name end

-- ---------------------------------------------------------------- the toast
local toast
-- (a craft request's alert is this one too, a little larger: MarginRequests.lua)
local function buildToast(name, w, title)
  local f = CreateFrame("Frame", name, UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
  f:SetSize(w, 58)
  f.base, f.y = 1, -140
  f:SetPoint("TOP", UIParent, "TOP", 0, -140)
  f:SetFrameStrata("HIGH")
  if f.SetBackdrop then
    f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
    f:SetBackdropColor(ns.MarginUI.rgb("navy", 1))
    f:SetBackdropBorderColor(ns.MarginUI.rgb("line", 1))
  end
  ns.MarginUI.round(f, 6)
  f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  if ns.MARGIN_TITLE_FONT then f.title:SetFont(ns.MARGIN_TITLE_FONT, 10, "") end
  f.title:SetText(title)
  f.band = ns.MarginUI.titleBand(f, f.title, 12)
  f.text = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  f.text:SetPoint("TOPLEFT", f.title, "BOTTOMLEFT", 0, -10)
  f.text:SetPoint("RIGHT", f, "RIGHT", -28, 0)
  f.text:SetJustifyH("LEFT")
  f.close = ns.MarginUI.close(f)
  -- It stays up until you dismiss it (the X, or a click anywhere on it), then fades out over half a second.
  f.st = {}   -- leaving: seconds since dismissed (nil while it is up)
  local function dismiss() if f:IsShown() and not f.st.leaving then f.st.leaving = 0 end end
  f.close:SetScript("OnClick", dismiss)
  f:SetScript("OnMouseUp", dismiss)
  f.dismiss = dismiss
  if ns.MarginUI.escapable then ns.MarginUI.escapable(f) end   -- Esc dismisses it too
  -- The pop: over 0.4 s it slides down 14 px, fades in and grows from 95% to full size, all on one ease that
  -- slows to a stop (no overshoot, so it settles without a jolt).
  local IN, OUT, DROP = 0.4, 0.5, 14
  f:SetScript("OnUpdate", function(self, dt)
    local st = self.st
    if st.leaving then
      st.leaving = st.leaving + dt
      local x = 1 - st.leaving / OUT
      if x <= 0 then st.leaving = nil self:Hide() return end
      self:SetAlpha(x * x * (3 - 2 * x))                 -- eases out too, no sudden start or end
      return
    end
    if (self.age or 0) >= IN then return end             -- settled: holds still until dismissed
    self.age = (self.age or 0) + dt
    local p = math.min(1, self.age / IN)
    local ease = 1 - (1 - p) ^ 4                         -- fast at first, then glides in to rest
    self:SetAlpha(ease)
    self:SetScale(self.base * (0.95 + 0.05 * ease))
    self:SetPoint("TOP", UIParent, "TOP", 0, self.y + DROP * (1 - ease))
  end)
  f:EnableMouse(true)
  f:Hide()
  return f
end
CD.buildToast = buildToast
-- Shows one, h high; under any other that's up.
local alerts = {}
function CD.showToast(f, h)
  alerts[f] = true
  f:SetHeight(h)
  f.base = (ns.MarginGold and ns.MarginGold.scale and ns.MarginGold.scale()) or 1
  f.y = -140
  for o in pairs(alerts) do if o ~= f and o:IsShown() then f.y = math.min(f.y, o.y - o:GetHeight() - 8) end end
  f.age = 0
  f.st.leaving = nil
  f:SetAlpha(0)
  f:Show()
end
function CD.toast(lines)
  if not lines or #lines == 0 then return end
  toast = toast or buildToast("MarginToolsCooldownToast", 260, "COOLDOWN READY")
  toast.title:SetText(#lines > 1 and "COOLDOWNS READY" or "COOLDOWN READY")
  local shown = {}
  for i = 1, math.min(#lines, 4) do shown[i] = lines[i] end
  if #lines > 4 then shown[5] = GREYC .. "+" .. (#lines - 4) .. " more on the home screen|r" end
  toast.text:SetText(table.concat(shown, "\n"))
  CD.showToast(toast, 35 + math.max(#shown * 14, toast.text:GetStringHeight() or 0))   -- (as much room under the icon as over it: Zach, 12/30/2026)
end

-- Cooldowns that came back since Margin last said so: one toast and one chat line each time, never twice.
function CD.check()
  local d = gdb()
  if not d then return end
  d.cdSaid = type(d.cdSaid) == "table" and d.cdSaid or {}
  local lines, plain, found = {}, {}, {}
  for _, c in ipairs(CD.list()) do
    local id = (c.acct and "a" .. c.acct .. "|" or "") .. c.charKey .. "|" .. c.key   -- (two accounts can each have a "Suln")
    if c.ready and d.cdSaid[id] ~= c.readyAt then
      d.cdSaid[id] = c.readyAt
      lines[#lines + 1] = "|T" .. CD.icon(c) .. ":14:14:0:0:64:64:5:59:5:59|t " .. c.name .. GREYC .. " on |r" .. c.char
      plain[#plain + 1] = c.name .. GREYC .. " on |r" .. c.char
      found[#found + 1] = c
    end
  end
  if #lines == 0 or not CD.alertsOn() then return end
  CD.toast(lines)
  if ns.MarginHome and ns.MarginHome.loginPending and ns.MarginHome.loginPending() then   -- just logged in: part of that one line
    CD.held = CD.held or {}
    for _, c in ipairs(found) do CD.held[#CD.held + 1] = c end
    return
  end
  say((#lines == 1 and "cooldown ready: " or "cooldowns ready: ") .. table.concat(plain, ", ") .. ".")
end

-- ---------------------------------------------------------------- the window (1.7.21)
-- The quick-window list (MarginSellQueue.ui): one row per cooldown on every character, ready ones first in
-- green, then the soonest. /margin cd opens it (the home screen and the minimap button too).
local win
function CD.refreshWindow()
  local UIx = ns.MarginSellQueue and ns.MarginSellQueue.ui
  if not (win and UIx) then return end
  local list, now, chars = CD.list(), time(), {}
  local rows = {}
  for _, c in ipairs(list) do
    chars[c.char] = true
    rows[#rows + 1] = { label = c.name .. GREYC .. " \194\183 " .. c.char .. "|r", icon = CD.icon(c),
      color = { 0.92, 0.91, 0.87 }, tint = c.ready and { 0.37, 0.82, 0.41, 0.14 } or { 1, 1, 1, 0.05 },
      edge = c.ready and { 0.37, 0.82, 0.41 } or false,
      value = c.ready and (GREENC .. "Ready|r") or CD.left(c.readyAt - now) }
  end
  -- the list reads top down: the window draws its first entry at the bottom, so hand it over reversed
  local rev = {}
  for i = #rows, 1, -1 do rev[#rev + 1] = rows[i] end
  win.maxRows = math.max(1, #rev)
  UIx.drawRows(win, rev, function() return 1 end, function(x) return x.value end)
  local n = 0
  for _ in pairs(chars) do n = n + 1 end
  UIx.setT(win.left, n > 0 and (n .. (n == 1 and " character" or " characters")) or "none yet")
end
function CD.toggle()
  local UIx = ns.MarginSellQueue and ns.MarginSellQueue.ui
  if not UIx then return end
  win = win or UIx.build({ name = "MarginToolsCooldowns", title = "COOLDOWNS", key = "cooldowns", movable = true,
    close = true, noButton = true, noProgress = true, noResize = true, strata = "MEDIUM",
    rowClick = function() end, rowEnter = function() end, tick = function() end, refresh = function() CD.refreshWindow() end })
  if ns.MarginUI and ns.MarginUI.overHome then
    ns.MarginUI.overHome(win, "MEDIUM")
    if ns.MarginUI.surface(win) then return end
  end
  if win:IsShown() then win:Hide() return end
  if ns.MarginUI and ns.MarginUI.used then ns.MarginUI.used("cd") end
  UIx.place(win)
  pcall(CD.scan)
  CD.refreshWindow()
  win:Show()
  local acc = 0
  win:SetScript("OnUpdate", function(_, dt)   -- the times count down while it's open
    acc = acc + dt
    if acc < 20 then return end
    acc = 0
    CD.refreshWindow()
  end)
end
CD.window = function() return win end

function CD.command(rest)
  local d = gdb()
  if not d then return end
  local a = ((rest or ""):match("^(%S*)") or ""):lower()
  if a == "" then CD.toggle() return end
  if a == "off" then d.cdAlerts = false say("cooldown alerts are OFF. /margin cd on") return end
  if a == "on" then d.cdAlerts = nil say("cooldown alerts are ON.") return end
  if a == "debug" then   -- what the game says right now, for a report when a time looks wrong
    for _, it in ipairs(ITEMS) do
      local f = (C_Container and C_Container.GetItemCooldown) or GetItemCooldown
      local s1, d1 = 0, 0
      if f then s1, d1 = f(it.id) end
      local sl, answered = 0, false
      if it.spell then sl, answered = spellLeft(it.spell) end
      say(it.name .. ": have " .. tostring(hasItem(it.id)) .. ", item " .. tostring(s1) .. "/" .. tostring(d1) ..
        " (" .. CD.left(itemLeft(it.id)) .. "), spell " .. (answered and CD.left(sl) or "no answer") .. ", now " ..
        string.format("%.0f", GetTime()))
    end
    for _, c in ipairs(CD.list()) do
      if c.me then say(c.key .. ": " .. (c.ready and "ready" or ("in " .. CD.left(c.readyAt - time())))) end
    end
    return
  end
  if a == "check" then CD.ownId() say("other accounts: " .. CD.whyNone()) return end
  if a == "test" then CD.toast({ "Mooncloth ready on " .. ((UnitName and UnitName("player")) or "you") .. GREYC .. " (test)|r" }) return end
  CD.scan()
  local list = CD.list()
  if #list == 0 then say("no profession cooldowns seen yet. Log in on each crafter once.") return end
  for _, c in ipairs(list) do
    say(c.name .. " (" .. c.char .. "): " .. (c.ready and (GREENC .. "ready|r") or ("in " .. CD.left(c.readyAt - time()))))
  end
  say("/margin cd: the window · /margin cd on|off: the ready toast and chat line · /margin cd test: show the toast · /margin cd check: why another WoW account isn't showing")
end

-- ---------------------------------------------------------------- wiring
local ev = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_LOGIN", "TRADE_SKILL_SHOW", "TRADE_SKILL_UPDATE", "TRADE_SKILL_LIST_UPDATE", "SPELL_UPDATE_COOLDOWN", "BAG_UPDATE_COOLDOWN" }) do
  pcall(ev.RegisterEvent, ev, e)
end
local pending = false
local function soon()
  if pending then return end
  pending = true
  local run = function()
    pending = false
    pcall(CD.scan)
    pcall(CD.check)
    if ns.MarginHome and ns.MarginHome.refresh then pcall(ns.MarginHome.refresh) end
    if ns.MarginHub and ns.MarginHub.refresh then pcall(ns.MarginHub.refresh) end
  end
  if C_Timer and C_Timer.After then C_Timer.After(1, run) else run() end
end
ev:SetScript("OnEvent", function(_, event)
  if ns.MarginUI.on and not ns.MarginUI.on("cds") then return end   -- Settings > Features (1.9)
  if event == "TRADE_SKILL_SHOW" or event == "TRADE_SKILL_UPDATE" or event == "TRADE_SKILL_LIST_UPDATE" then pcall(CD.scanProfession) end
  if event == "PLAYER_LOGIN" then
    pcall(CD.ownId)   -- there for the next save, whatever else happens
    pcall(CD.moveNames)
    -- a few seconds in, so the toast isn't lost in the login rush
    if C_Timer and C_Timer.After then C_Timer.After(6, function() pcall(CD.scan) pcall(CD.check) end) else pcall(CD.scan) pcall(CD.check) end
    if C_Timer and C_Timer.NewTicker then C_Timer.NewTicker(CHECK_EVERY, function() pcall(CD.check) end) end
    return
  end
  soon()
end)
