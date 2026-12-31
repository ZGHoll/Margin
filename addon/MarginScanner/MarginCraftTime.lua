-- Margin Tools: Time to finish (1.7.13). The game's cast bar shows only the craft in progress; when you make
-- several at once this bar adds up the rest: time left on this one, plus the crafts still to go at the recipe's
-- cast time. It shows when you start more than one, counts down every few tenths of a second, and hides a few
-- seconds after the last one (or when you stop). Drag it anywhere; right-click puts it back in its usual spot.
-- Settings > Professions > Time to finish turns it off.
local ns = select(2, ...)   -- Margin Tools' own table: what the files share, so none of it is global
ns.MarginCraftTime = ns.MarginCraftTime or {}
local MC = ns.MarginCraftTime

local function gdb() return ns.MarginGold and ns.MarginGold.db and ns.MarginGold.db() end
function MC.on() local d = gdb() return not (d and d.craftTimer == false) end

local W, H = 240, 74
local finish   -- (below)
local job = nil      -- { total, done, name, spell, dur, castEnd, started }
local win = nil

-- "45s", "3m 05s", "1h 02m"
function MC.fmt(s)
  s = math.max(0, math.floor((s or 0) + 0.5))
  if s < 60 then return s .. "s" end
  if s < 3600 then return string.format("%dm %02ds", math.floor(s / 60), s % 60) end
  return string.format("%dh %02dm", math.floor(s / 3600), math.floor(s % 3600 / 60))
end

-- Seconds until every craft is done (nil when nothing's being made): what's left of this one, plus the crafts
-- still to go at this recipe's cast time.
function MC.left()
  if not (job and job.dur) then return nil end
  local now = GetTime()
  local cur = job.castEnd and math.max(0, job.castEnd - now) or 0
  local after = math.max(0, job.total - job.done - 1)
  return cur + after * job.dur, cur
end
function MC.job() return job end

local function fs(parent, size, template)
  local s = parent:CreateFontString(nil, "OVERLAY", template or "GameFontHighlightSmall")
  if size then local font, _, flags = s:GetFont() if font then s:SetFont(font, size, flags) end end
  return s
end

-- Its usual spot: centred, above where the game's cast bar sits. Fixed on the screen, not tied to the cast bar
-- (UI addons and Edit Mode move or hide that, which threw the bar to a corner).
local function anchorHome(f)
  f:ClearAllPoints()
  f:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, 260)
end

local function build()
  local f = CreateFrame("Frame", "MarginToolsCraftTime", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
  f:SetSize(W, H)
  f:SetFrameStrata("HIGH")   -- above action bars and cooldown trackers
  f:SetToplevel(true)
  anchorHome(f)
  ns.MarginUI.movable(f, "craftTime")
  if f.SetBackdrop then
    f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
    f:SetBackdropColor(ns.MarginUI.rgb("navy", 1))
    f:SetBackdropBorderColor(ns.MarginUI.rgb("line", 1))
  end
  ns.MarginUI.round(f, 6)
  f.title = fs(f, 10, "GameFontNormal")
  f.title:SetText("TIME TO FINISH")
  ns.MarginUI.titleBand(f, f.title)
  f.close = ns.MarginUI.close(f, function() if job then job.hidden = true end f:Hide() end)
  f.close:ClearAllPoints()
  f.close:SetPoint("TOPRIGHT", -4, -3)
  -- right-click: back above the cast bar
  f:SetScript("OnMouseUp", function(self, button)
    if button ~= "RightButton" then return end
    local d = gdb()
    if d and type(d.pos) == "table" then d.pos.craftTime = nil end
    anchorHome(self)
  end)
  f.name = fs(f, 11)
  f.name:SetPoint("TOPLEFT", 10, -30)
  f.name:SetPoint("RIGHT", f, "RIGHT", -70, 0)
  f.name:SetJustifyH("LEFT")
  f.name:SetWordWrap(false)
  f.count = fs(f, 11)
  f.count:SetPoint("TOPRIGHT", -10, -30)
  f.count:SetJustifyH("RIGHT")
  f.count:SetTextColor(ns.MarginUI.rgb("gold"))
  f.bar = f:CreateTexture(nil, "ARTWORK")
  f.bar:SetPoint("TOPLEFT", 10, -46)
  f.bar:SetPoint("TOPRIGHT", -10, -46)
  f.bar:SetHeight(6)
  f.bar:SetColorTexture(ns.MarginUI.rgb("bar", 1))
  f.fill = f:CreateTexture(nil, "OVERLAY")
  f.fill:SetPoint("TOPLEFT", f.bar, "TOPLEFT")
  f.fill:SetHeight(6)
  f.fill:SetColorTexture(ns.MarginUI.rgb("goldFill", 1))
  f.now = fs(f, 10)
  f.now:SetPoint("BOTTOMLEFT", 10, 8)
  f.now:SetTextColor(ns.MarginUI.rgb("grey"))
  f.total = fs(f, 13, "GameFontHighlight")
  f.total:SetPoint("BOTTOMRIGHT", -10, 6)
  f.total:SetJustifyH("RIGHT")
  local acc = 0
  f:SetScript("OnUpdate", function(_, dt)
    acc = acc + dt
    if acc < 0.2 then return end
    acc = 0
    MC.refresh()
  end)
  f:Hide()
  return f
end

function MC.refresh()
  if not win then return end
  if not job then return end
  -- the batch stopped without an event we caught (window closed, moved, out of materials): nothing has been
  -- casting for a couple of seconds
  if not job.finished then
    local now = GetTime()
    if UnitCastingInfo and UnitCastingInfo("player") then job.seen = now
    elseif now - math.max(job.seen or 0, job.started or 0) > 2.5 then finish(true) return end
  end
  local total, cur = MC.left()
  ns.MarginUI.setText(win.name, job.name or "Crafting")
  ns.MarginUI.setText(win.count, math.min(job.total, job.done + (job.finished and 0 or 1)) .. " of " .. job.total)
  local frac
  if job.finished then frac = 1
  elseif job.dur and job.dur > 0 then frac = (job.done + (1 - (cur or 0) / job.dur)) / job.total
  else frac = job.done / job.total end
  frac = math.max(0, math.min(1, frac))
  local w = (W - 20) * frac
  -- eased between its updates (5 a second), so it fills smoothly instead of in steps (9 Dec)
  local function draw(v) if v < 1 then win.fill:Hide() else win.fill:SetWidth(v) win.fill:Show() end end
  local was = rawget(win, "fillShown")
  win.fillShown = w
  if ns.MarginUI.tween and was and w > was and not job.finished then ns.MarginUI.tween(win.fill, was, w, 0.2, draw)
  else if ns.MarginUI.tween then ns.MarginUI.tween(win.fill, w, w, 0, draw) end draw(w) end
  if job.finished then
    ns.MarginUI.setText(win.now, job.stopped and "Stopped" or "All done")
    ns.MarginUI.setText(win.total, job.stopped and (job.done .. " made") or "Done")
  elseif total then
    ns.MarginUI.setText(win.now, "This one: " .. MC.fmt(cur))
    ns.MarginUI.setText(win.total, MC.fmt(total) .. " left")
  else
    ns.MarginUI.setText(win.now, "Starting...")
    ns.MarginUI.setText(win.total, "")
  end
end

local function show()
  if not (MC.on() and job and (job.total > 1 or job.force) and not job.hidden) then return end
  if ns.MarginUI.quiet and ns.MarginUI.quiet() and not job.force then return end   -- Quiet mode (unless you asked: Craft all now)
  win = win or build()
  MC.refresh()
  win:Show()
end
finish = function(stopped)
  if not job then return end
  job.finished, job.stopped = true, stopped or nil
  MC.refresh()
  local mine = job
  local function gone()
    if job == mine then job = nil if win then win:Hide() end end
  end
  if C_Timer and C_Timer.After then C_Timer.After(3, gone) else gone() end
end

-- A batch was started (count crafts of a recipe). Called from the game's craft functions below.
function MC.started(count, name)
  count = tonumber(count) or 1
  if count < 1 then return end
  job = { total = count, done = 0, name = name, started = GetTime() }
  show()
end
-- Started from Margin's own Craft all now: the timer opens even for one craft and in Quiet mode (you asked for it).
function MC.open(count, name)
  -- (the game's craft function normally started it just now; if it didn't, start it here)
  if not job or job.finished or GetTime() - (job.started or 0) > 1 then MC.started(count, name) end
  if not job then return end
  job.force = true
  show()
end

local function recipeName(id)
  local T = C_TradeSkillUI
  if T and T.GetRecipeInfo then
    local ok, info = pcall(T.GetRecipeInfo, id)
    if ok and type(info) == "table" and info.name then return info.name end
  end
end
local function hookCrafts()
  if MC.hooked or not hooksecurefunc then return end
  local T = C_TradeSkillUI
  if T and T.CraftRecipe then
    MC.hooked = true
    hooksecurefunc(T, "CraftRecipe", function(id, count) MC.started(count, recipeName(id)) end)
  end
  if _G.DoTradeSkill then
    MC.hooked = true
    hooksecurefunc("DoTradeSkill", function(index, count)
      local name = _G.GetTradeSkillInfo and GetTradeSkillInfo(index)
      MC.started(count, name)
    end)
  end
end
hookCrafts()

-- The cast itself: its length and end time come from the game's cast bar info.
function MC.castStart(spell)
  if not job or job.finished then return end
  if job.spell and spell and spell ~= job.spell then return end
  if not UnitCastingInfo then return end
  local name, _, _, startMS, endMS = UnitCastingInfo("player")
  if not (startMS and endMS) then return end
  job.spell = job.spell or spell
  job.dur = (endMS - startMS) / 1000
  job.castEnd = endMS / 1000
  if not job.name then job.name = name end
  show()
end
function MC.castDone(spell)
  if not job or job.finished or not job.spell or (spell and spell ~= job.spell) then return end
  job.done = job.done + 1
  job.castEnd, job.seen = nil, GetTime()
  if job.done >= job.total then finish() else MC.refresh() end
end
function MC.castStopped(spell)
  if not job or job.finished or not job.spell or (spell and spell ~= job.spell) then return end
  finish(true)
end

local ev = CreateFrame("Frame")
for _, e in ipairs({ "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_SUCCEEDED", "UNIT_SPELLCAST_INTERRUPTED", "UNIT_SPELLCAST_FAILED" }) do
  if ev.RegisterUnitEvent then pcall(ev.RegisterUnitEvent, ev, e, "player") else pcall(ev.RegisterEvent, ev, e) end
end
pcall(ev.RegisterEvent, ev, "ADDON_LOADED")
pcall(ev.RegisterEvent, ev, "PLAYER_LOGIN")
ev:SetScript("OnEvent", function(_, event, unit, _, spell)
  if ns.MarginUI.on and not ns.MarginUI.on("craft") then return end   -- Settings > Features (1.9)
  if event == "ADDON_LOADED" or event == "PLAYER_LOGIN" then hookCrafts() return end
  if unit ~= "player" then return end
  if event == "UNIT_SPELLCAST_START" then MC.castStart(spell)
  elseif event == "UNIT_SPELLCAST_SUCCEEDED" then MC.castDone(spell)
  elseif event == "UNIT_SPELLCAST_INTERRUPTED" then MC.castStopped(spell)
  -- a failed cast also fires when you press something mid-craft ("Another action is in progress"): only a stop
  -- when nothing is casting any more
  elseif not (UnitCastingInfo and UnitCastingInfo("player")) then MC.castStopped(spell) end
end)
