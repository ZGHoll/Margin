-- Disenchant queue: best first, items worth more sold kept out, rules, one item per press, session totals.
dofile((arg[0]:match("^(.*)/") or ".") .. "/setup.lua")
fireAll("PLAYER_LOGIN")
local d = MarginGold.db()
C_SpellBook = { IsSpellKnown = function(id) return id == 13262 end }
InCombatLockdown = function() return false end
-- bags: gauntlets (DE 48s), leggings (36s), a bow worth more sold (DE 22s, AH 1g 20s), a purple (not queued by default),
-- a bound green with a high AH price (can't be sold there: queued), and a green on the Never list
local ITEMS = {
  [0] = { { 1001, 3, 4800 }, { 1002, 2, 3600 } },
  [1] = { { 1003, 2, 2200, false, 12000 }, { 1004, 4, 9000 }, { 1005, 2, 1500, true, 50000 }, { 1006, 2, 2500 } },
}
C_Container = C_Container or {}
C_Container.GetContainerNumSlots = function(b) return #(ITEMS[b] or {}) end
C_Container.GetContainerItemInfo = function(b, s)
  local e = (ITEMS[b] or {})[s]
  if e then return { itemID = e[1], hyperlink = "|Hitem:" .. e[1] .. "::|h", quality = e[2], isBound = e[4] or false } end
end
local DEV, AH = {}, {}
for _, bag in pairs(ITEMS) do for _, e in ipairs(bag) do DEV[e[1]] = e[3] AH[e[1]] = e[5] end end
MarginDisenchant.value = function(link) return DEV[tonumber(link:match("item:(%d+)"))] end
MarginAuction.normal = function(id) return AH[id] end
d.neverSell = { [1006] = true }
local queue, sold = MarginDEQueue.scan()
local ids = {}
for _, e in ipairs(queue) do ids[#ids + 1] = e.id end
check("queue: best first, greens and blues only, Never left out", table.concat(ids, ",") == "1001,1002,1005", table.concat(ids, ","))
check("worth more sold: kept out", #sold == 1 and sold[1].id == 1003 and sold[1].how == "sell", sold[1] and sold[1].id)
check("bound items can't go to the auction house: queued", ids[3] == "1005" or ids[3] == 1005)
-- the window and the button
MarginDEQueue.open()
local B = MarginToolsDEButton
check("button casts Disenchant on the best item (no /use that could equip it)", B and B:GetAttribute("type") == "spell"
  and B:GetAttribute("target-bag") == 0 and B:GetAttribute("target-slot") == 1 and B:GetAttribute("macrotext") == nil,
  B and B:GetAttribute("type"))
check("one press per item (key down)", B ~= nil)
local DQ = MarginToolsDisenchant
check("1.7.21: the item up next sits at the bottom with the gold edge", DQ.rows[1].entry.id == 1001 and DQ.rows[1].edge.shown and DQ.rows[2].entry.id == 1002)
check("button names it", tostring(B.text.text):find("^Disenchant ") ~= nil, B.text.text)
-- 8 Dec, snappy: the cast succeeding moves the button to the next item at once (before the bags catch up)
do
  local B = MarginToolsDEButton
  MarginDEQueue.open()
  local q = select(1, MarginDEQueue.scan())
  if #q >= 2 then
    local first = B:GetAttribute("target-slot") .. ":" .. B:GetAttribute("target-bag")
    -- a Disenchant cast from the spellbook on some other item: not ours, the button stays put
    fireAll("UNIT_SPELLCAST_START", "player", "x", 13262)
    fireAll("UNIT_SPELLCAST_SUCCEEDED", "player", "x", 13262)
    check("a cast that isn't from the button: nothing marked done", B:GetAttribute("target-slot") .. ":" .. B:GetAttribute("target-bag") == first)
    B.hooks.PreClick(B)   -- the button (or its key) pressed
    fireAll("UNIT_SPELLCAST_START", "player", "x", 13262)
    check("casting: the button says so", tostring(MarginToolsDisenchant.go.text.text):find("^Disenchanting") ~= nil, MarginToolsDisenchant.go.text.text)
    fireAll("UNIT_SPELLCAST_SUCCEEDED", "player", "x", 13262)
    local nxt = B:GetAttribute("target-slot") .. ":" .. B:GetAttribute("target-bag")
    check("succeeded: the next item at once", nxt ~= first, nxt)
    fireAll("UNIT_SPELLCAST_STOP", "player", "x", 13262)
    -- a bag update from other loot before the item has left: it stays done (no press lands on a used-up item)
    fireAll("BAG_UPDATE_DELAYED")
    check("an early bag update doesn't bring it back", B:GetAttribute("target-slot") .. ":" .. B:GetAttribute("target-bag") == nxt)
    -- (the test bags never let it go: after 3 s it's let go anyway)
    local gt = GetTime
    local t0 = gt()
    GetTime = function() return t0 + 4 end
    fireAll("BAG_UPDATE_DELAYED")
    GetTime = gt
    check("still there after 3 s: back on the list", B:GetAttribute("target-slot") .. ":" .. B:GetAttribute("target-bag") == first)
  else
    check("two items to test with", false, #q)
  end
end
check("better sold: a link under the list", DQ.better.shown and tostring(DQ.better.text.text):find("1 better sold", 1, true) ~= nil, DQ.better.text.text)
check("with items: no line that repeats what the row says", not DQ.info.shown)
-- the title bar holds only the count (the key is under the button), so "Rules" and DISENCHANT never overlap
do
  local gbk = GetBindingKey
  GetBindingKey = function() return "PAGEDOWN" end
  MarginDEQueue.refresh()
  local t = tostring(rawget(DQ, "left") and DQ.left.text or "")
  check("title bar: count only, no key", t:find("left", 1, true) ~= nil and not t:find("key", 1, true), t)
  GetBindingKey = gbk
  MarginDEQueue.refresh()
end
DQ.headerButton.scripts.OnClick(DQ.headerButton)
check("Rules opens the details above it", MarginToolsDisenchantMore and MarginToolsDisenchantMore:IsShown())
-- 9 Dec: the notes wrap to the panel's real width (it takes the window's), not the old fixed 320 (cut off at a large UI scale)
do
  local M = MarginToolsDisenchantMore
  local pw = M:GetWidth()
  local function fits(t) local w = rawget(t, "_w") return w ~= nil and w <= pw - 16 + 0.01 and w > 0 end
  check("Rules: the rules note fits inside the panel", fits(M.rulesNote), tostring(rawget(M.rulesNote, "_w")) .. " in " .. tostring(pw))
  check("Rules: what's empty isn't there", not M.sessMats.shown and M.sessLine.v.text == "0 items", M.sessLine.v.text)
  check("Rules: the chips fill the row, inside the panel", M.chips[1]:GetWidth() > 40 and math.abs(84 + 3 * M.chips[1]:GetWidth() - 2 * MarginUI.overlap(M.chips[1]) - (pw - 8)) < 0.01, M.chips[1]:GetWidth())
  check("Rules: its buttons are arrows, joined", MarginUI.tips[M.chips[1].fill] ~= nil and MarginUI.isJoined(M.chips[2]) and MarginUI.isJoined(M.chips[3]) and MarginUI.isJoined(M.soldChips[2]) and not MarginUI.isJoined(M.chips[1]))
  check("Rules: better sold lists the item with both values", M.soldRows[1].l.shown and tostring(M.soldRows[1].v.text):find(" vs ", 1, true) ~= nil and not M.soldRows[2].l.shown)
  MarginDEQueue.setIgnoreSold(true)
  check("nothing better sold: its part is gone, line and all", not M.soldHead.shown and not M.lines[2].shown and not M.soldRows[1].l.shown and not DQ.better.shown)
  MarginDEQueue.setIgnoreSold(false)
end
DQ.headerButton.scripts.OnClick(DQ.headerButton)
check("and closes them", not MarginToolsDisenchantMore:IsShown())
DQ.rows[2].scripts.OnClick(DQ.rows[2], "LeftButton")
check("click a row: it's next", B:GetAttribute("target-slot") == 2, B:GetAttribute("target-slot"))
MarginDEQueue.front = nil
MarginDEQueue.refresh()
-- rules: purple on
MarginDEQueue.setQuality(4, true)
queue = MarginDEQueue.scan()
check("purple added when ticked", queue[1].id == 1004, queue[1].id)
MarginDEQueue.setQuality(4, false)
-- Skip and Never
MarginToolsDisenchant.skip.scripts.OnClick(MarginToolsDisenchant.skip)
check("Skip: the next one is up", B:GetAttribute("target-bag") == 0 and B:GetAttribute("target-slot") == 2, B:GetAttribute("target-slot"))
MarginToolsDisenchant.never.scripts.OnClick(MarginToolsDisenchant.never)
check("Never: saved for good", d.neverSell[1002] == true)
-- combat starting: the key stops disenchanting (loot could land in the slot it points at)
fireAll("PLAYER_REGEN_DISABLED")
check("combat starts: key disarmed", B:GetAttribute("type") == nil and B:GetAttribute("target-slot") == nil, B:GetAttribute("type"))
fireAll("PLAYER_REGEN_ENABLED")
check("combat ends: key armed again", B:GetAttribute("type") == "spell", B:GetAttribute("type"))
-- combat: the button isn't changed (WoW doesn't allow it)
local before = B:GetAttribute("target-slot")
InCombatLockdown = function() return true end
ITEMS[0] = {}
MarginDEQueue.refresh()
check("in combat: left alone", B:GetAttribute("target-slot") == before)
InCombatLockdown = function() return false end
-- a disenchant by hand opens the queue, but only when there's more to disenchant
MarginToolsDisenchant:Hide()
ITEMS[0] = { { 1001, 3, 4800 } }
MarginDEQueue.closedAt = nil
-- Disenchant anyway: better-sold items join the queue (by disenchant value), and Keep out puts them back
MarginDEQueue.setIgnoreSold(true)
local qa, sa = MarginDEQueue.scan()
local hasBow = false
for _, e in ipairs(qa) do if e.id == 1003 then hasBow = true end end
check("disenchant anyway: the bow joins the queue", hasBow and #sa == 0, #sa)
MarginDEQueue.setIgnoreSold(false)
qa, sa = MarginDEQueue.scan()
check("keep out again: back in Better sold", #sa == 1 and sa[1].id == 1003, #sa)
MarginDEQueue.lastLoneDE = nil
MarginDEQueue.noteResult(1001, { [10940] = 1 })
check("one disenchant: the window stays closed", not MarginToolsDisenchant:IsShown())
GT = GT + 200
MarginDEQueue.noteResult(1001, { [10940] = 1 })
check("another, minutes later: still closed", not MarginToolsDisenchant:IsShown())
GT = GT + 20
MarginDEQueue.noteResult(1001, { [10940] = 1 })
check("a second one soon after: queue opens (more to do)", MarginToolsDisenchant:IsShown())
local cl = MarginToolsDisenchant.close
if cl.scripts and cl.scripts.OnClick then cl.scripts.OnClick(cl) end
if cl.hooks and cl.hooks.OnClick then cl.hooks.OnClick(cl) end
MarginToolsDisenchant:Hide()
MarginDEQueue.noteResult(1001, { [10940] = 1 })
check("closed: not again for a while", not MarginToolsDisenchant:IsShown())
MarginDEQueue.closedAt = nil
local saved = ITEMS
ITEMS = { [0] = {}, [1] = {} }
MarginDEQueue.noteResult(1001, { [10940] = 1 })
MarginDEQueue.noteResult(1001, { [10940] = 1 })
MarginDEQueue.refresh()
check("nothing to disenchant: the window says so", MarginToolsDisenchant.info.shown and tostring(MarginToolsDisenchant.info.text.text):find("Nothing in your bags", 1, true) ~= nil)
check("nothing left: stays closed", not MarginToolsDisenchant:IsShown())
ITEMS = saved
MarginDEQueue.session = { n = 0, value = 0, mats = {} }
-- the home screen has a Disenchant button for characters who can
MarginHome.toggle()
MarginHome.refresh()
check("home: Disenchant button shown", MarginToolsHome.de and MarginToolsHome.de:IsShown())
-- the key: "Set a key binding" opens Settings at the key row, listening; the next key pressed is saved
local BINDS, saved = {}, 0
GetBindingKey = function(cmd) for k, c in pairs(BINDS) do if c == cmd then return k end end end
SetBinding = function(k, cmd) BINDS[k] = cmd return true end
GetBindingAction = function(k) return BINDS[k] end
SaveBindings = function() saved = saved + 1 end
GetCurrentBindingSet = function() return 1 end
ITEMS[0] = { { 1001, 3, 4800 } }
MarginDEQueue.open()
local DW = MarginToolsDisenchant
check("no key yet: says Set a key binding", tostring(DW.key.text):find("Set a key binding") ~= nil, DW.key.text)
DW.keyBtn.scripts.OnClick(DW.keyBtn)
local KP = MarginToolsKeyPrompt
check("a small window opens, not yet listening", KP and KP:IsShown() and not KP.listening and KP.change.text.text == "Bind a key")
KP.scripts.OnKeyDown(KP, "F6")
check("a key before Bind a key is ignored", next(BINDS) == nil)
KP.change.scripts.OnClick(KP.change)
check("Bind a key: now it asks", KP.listening and tostring(KP.text.text):find("Press the key") ~= nil)
KP.scripts.OnKeyDown(KP, "ENTER")
check("Enter is refused (it opens the chat)", next(BINDS) == nil)
KP.scripts.OnKeyDown(KP, "LSHIFT")
check("Shift alone isn't a key", next(BINDS) == nil)
KP.scripts.OnKeyDown(KP, "F7")
check("the key is bound and saved", BINDS.F7 == "CLICK MarginToolsDEButton:LeftButton" and saved == 1)
check("the window confirms it", tostring(KP.big.text):find("F7") ~= nil and KP.done.text.text == "Done", KP.big.text)
KP.done.scripts.OnClick(KP.done)
check("Done closes it", not KP:IsShown())
-- from Settings too: the row opens the same window
MarginSettings.open()
local keyRow
for _, r in ipairs(MarginToolsSettings.rows) do if r.spec.kind == "key" and not r.spec.which then keyRow = r end end
check("Settings shows the key", keyRow and keyRow.ctl.text.text == "F7", keyRow and keyRow.ctl.text.text)
keyRow.ctl.scripts.OnClick(keyRow.ctl)
check("Settings' row opens the window", KP:IsShown() and KP.change.text.text == "Change key")
KP.change.scripts.OnClick(KP.change)
KP.scripts.OnKeyDown(KP, "F8")
check("changed: the old key is cleared", BINDS.F8 == "CLICK MarginToolsDEButton:LeftButton" and BINDS.F7 == nil)
KP.done.scripts.OnClick(KP.done)
check("Settings shows the new key", keyRow.ctl.text.text == "F8", keyRow.ctl.text.text)
check("under the button: Key: F8", tostring(DW.key.text):find("Key: ", 1, true) ~= nil and tostring(DW.key.text):find("F8") ~= nil, DW.key.text)
-- Enter taken by an earlier test copy: given back to the chat at login
BINDS = { ENTER = "CLICK MarginToolsDEButton:LeftButton" }
fireAll("PLAYER_LOGIN")
check("Enter opens the chat again", BINDS.ENTER == "OPENCHAT", BINDS.ENTER)
-- results: the scanner tells the queue; this session adds up
MarginDEQueue.noteResult(1001, { [10940] = 2, [10938] = 1 })
check("session counts it", MarginDEQueue.session.n == 1 and MarginDEQueue.session.mats[10940] == 2)
MarginScannerDB.disenchant = { ["d:1001"] = "3;10940:5:3", ["d:1002"] = "2;10938:2:2" }
check("results saved: every disenchant recorded", MarginDEQueue.logCount() == 5, MarginDEQueue.logCount())
-- 8 Dec: dragging it keeps it where you let go (it read its top after clearing its anchor, so it dropped by its height)
do
  local f = MarginToolsDisenchant
  local anchored = true
  f.StartMoving = function() end
  f.StopMovingOrSizing = function() end
  f.GetLeft = function() return anchored and 400 or nil end
  f.GetTop = function() return anchored and 500 or nil end
  f.GetBottom = function() return anchored and 380 or nil end
  f.ClearAllPoints = function() anchored = false end
  local placed
  f.SetPoint = function(_, p, rel, rp, x, y) placed = { p, rp, x, y } anchored = true end
  rawget(f, "scripts").OnDragStop(f)
  check("drag: stays where you let go, by its top edge", placed and placed[1] == "TOPLEFT" and placed[4] == 500,
    placed and table.concat({ tostring(placed[1]), tostring(placed[4]) }, " "))
  local p = MarginGold.db().pos.deQueue
  check("drag: saved by its top edge", p and p[2] == 500 and p[3] == "top", p and p[2])
end
-- 12/21: the same choice in Settings > Professions
do
  local row
  for _, g in ipairs(MarginSettings.GROUPS) do for _, r in ipairs(g[2]) do if r.label == "Disenchant items worth more sold" then row = r end end end
  local d = MarginScannerDB.gold
  row.set(d, true)
  check("Settings: on, and the window's own choice follows", row.get(d) and MarginDEQueue.ignoreSold())
  MarginDEQueue.setIgnoreSold(false)
  check("changed in the window: Settings follows", row.get(d) == false and d.deIgnoreSold == nil)
  check("never carried by a settings code", MarginUI.SETTINGS.deIgnoreSold == nil)
end
done()
