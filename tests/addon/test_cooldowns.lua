-- Profession cooldowns: read from the game, saved per character as a clock time, shown for every character,
-- one toast and chat line when one comes back (yours or an alt's), and the home screen tile.
dofile((arg[0]:match("^(.*)/") or ".") .. "/setup.lua")
local CD = MarginCooldowns
local d = MarginGold.db()
-- this character knows Mooncloth, used 1 hour into a 4-day cooldown
KNOWN = { [18560] = true }
C_SpellBook = { IsSpellKnown = function(id) return KNOWN[id] == true end }
local CDS = { [18560] = { GT - 3600, 4 * 86400 } }
C_Spell = { GetSpellCooldown = function(id) local c = CDS[id] or { 0, 0 } return { startTime = c[1], duration = c[2] } end }
CD.scan()
local me = d.cds["Suln-"]
check("Mooncloth saved with a clock time", me and me.mooncloth and me.mooncloth.readyAt == NOW + 4 * 86400 - 3600, me and me.mooncloth and me.mooncloth.readyAt)
check("unknown spells not listed", me.transmute == nil)
-- an alt's transmute, saved earlier, came back 5 minutes ago
d.cds["Zachalt-"] = { transmute = { name = "Transmute", readyAt = NOW - 300 } }
local list = CD.list()
check("ready ones first", list[1].name == "Transmute" and list[1].ready and list[1].char == "Zachalt", list[1].name)
check("then the rest, with time left", list[2].name == "Mooncloth" and not list[2].ready)
check("time left reads well", CD.left(4 * 86400 - 3600) == "3d 23h", CD.left(4 * 86400 - 3600))
CHAT = {}
CD.check()
check("toast shown for the alt's cooldown", MarginToolsCooldownToast and MarginToolsCooldownToast.shown and
  tostring(MarginToolsCooldownToast.text.text):find("Transmute") ~= nil, MarginToolsCooldownToast and MarginToolsCooldownToast.text.text)
check("chat line too", lastChat():find("Transmute") and lastChat():find("Zachalt"), lastChat())
CHAT = {}
MarginToolsCooldownToast:Hide()
CD.check()
check("said once, not again", #CHAT == 0 and not MarginToolsCooldownToast.shown, #CHAT)
-- Mooncloth comes back mid-session
NOW = NOW + 4 * 86400
CD.check()
check("mid-session: toast when it comes back", tostring(MarginToolsCooldownToast.text.text):find("Mooncloth") ~= nil, MarginToolsCooldownToast.text.text)
-- it stays until dismissed, however long it's been up
local TT = MarginToolsCooldownToast
for _ = 1, 60 do TT.scripts.OnUpdate(TT, 1) end
check("toast stays up until dismissed", TT.shown)
TT.close.scripts.OnClick(TT.close)
for _ = 1, 10 do TT.scripts.OnUpdate(TT, 0.1) end
check("the X dismisses it (fades out)", not TT.shown)
-- pictures: what each one makes (Zach, 12/23/2026)
check("Mooncloth and the Salt Shaker have their own", CD.item({ key = "mooncloth", name = "Mooncloth" }) == 14342 and CD.item({ key = "saltshaker", name = "Salt Shaker" }) == 15846)
do
  local was = GetSpellInfo
  GetSpellInfo = function(id) if id == 17187 then return "Transmute: Arcanite" end end
  check("a transmute has what it makes", CD.item({ key = "r:Transmute: Arcanite", name = "Transmute: Arcanite" }) == 12360)
  check("and goes by it", CD.short({ key = "r:Transmute: Arcanite", name = "Transmute: Arcanite" }) == "Arcanite" and CD.short({ key = "mooncloth", name = "Mooncloth" }) == "Mooncloth")
  GetSpellInfo = was
  check("one Margin doesn't know: the profession window's picture, else a stand-in", CD.icon({ key = "r:X", name = "X", icon = 77 }) == 77 and CD.icon({ key = "r:X", name = "X" }):find("Engineering") ~= nil)
end
check("the toast shows it", tostring(MarginToolsCooldownToast.text.text):find("|T", 1, true) ~= nil and not lastChat():find("|T", 1, true), MarginToolsCooldownToast.text.text)
-- alerts off: no toast
d.cds["Zachalt-"].transmute.readyAt = NOW - 10
MarginToolsCooldownToast:Hide()
MarginGold.command("cd", "off")
CD.check()
check("alerts off: no toast", not MarginToolsCooldownToast.shown)
MarginGold.command("cd", "on")
-- the profession window lists a cooldown Margin didn't know about (classic API)
GetNumTradeSkills = function() return 1 end
GetTradeSkillInfo = function() return "Gnomish Battle Goggles", "optimal" end
GetTradeSkillCooldown = function() return 7200 end
CD.scanProfession()
check("other crafting cooldowns found in the profession window", d.cds["Suln-"]["r:Gnomish Battle Goggles"] ~= nil)
-- home screen: the tile and the Help Margin bar
MarginHome.toggle()
MarginHome.refresh()
local T = MarginHome.tiles()
check("cooldowns tile lists them", tostring(T.cds.lines[1].text):find("Mooncloth") ~= nil or tostring(T.cds.lines[1].text):find("Transmute") ~= nil, T.cds.lines[1].text)
check("ready shown on the right", tostring(T.cds.right[1].text):find("Ready") ~= nil, T.cds.right[1].text)
check("characters counted", T.cds.note.text == "2 characters", T.cds.note.text)
check("Help Margin is a bar with the scan date", tostring(T.help.text.text):find("scan") ~= nil, T.help.text.text)
-- /margin cd test shows the toast without touching saved cooldowns
MarginToolsCooldownToast:Hide()
CHAT = {}
CD.command("test")
check("cd test shows the toast", MarginToolsCooldownToast.shown and tostring(MarginToolsCooldownToast.text.text):find("(test)", 1, true) ~= nil, MarginToolsCooldownToast.text.text)

-- the game's clock wrap: a cooldown started before it reports a start 2^32 ms ahead ("51 days" before the fix)
d.cds["Suln-"] = {}
CDS[18560] = { GT - 3600 + 4294967.296, 4 * 86400 }
CD.scan()
check("clock wrap: real time left, not 51 days", d.cds["Suln-"].mooncloth and d.cds["Suln-"].mooncloth.readyAt == NOW + 4 * 86400 - 3600, d.cds["Suln-"].mooncloth and d.cds["Suln-"].mooncloth.readyAt)
-- a wrong time saved by an older version is dropped
d.cds["Zachalt-"] = { mooncloth = { name = "Mooncloth", readyAt = NOW + 51 * 86400 } }
local bad = false
for _, c in ipairs(CD.list()) do if c.charKey == "Zachalt-" and c.key == "mooncloth" then bad = true end end
check("51-day time from before is dropped", not bad and d.cds["Zachalt-"].mooncloth == nil)

-- a ready cooldown scanned again and again: one toast and one chat line, not one per scan
d.cds = {} d.cdSaid = {}
CDS[18560] = { 0, 0 }   -- ready
CD.scan() CD.check()
CHAT = {}
for _ = 1, 3 do NOW = NOW + 5 CD.scan() CD.check() end
local said = 0
for _, l in ipairs(CHAT) do if tostring(l):find("ready") then said = said + 1 end end
check("ready cooldown: no repeat lines on later scans", said == 0, said)
-- 1.7.21: /margin cd opens a window: one row per cooldown, ready ones first in green
CD.command("")
local CW = CD.window()
check("/margin cd opens the cooldowns window", CW and CW.shown)
local top
for i = 20, 1, -1 do local e = rawget(CW.rows[i], "entry") if type(e) == "table" then top = e break end end
check("ready first, at the top", top and tostring(top.value):find("Ready", 1, true) ~= nil, top and top.value)
CD.command("")
check("again closes it", not CW.shown)
-- the window: Esc closes it, and it has no resize grip (it's always as long as the list)
do
  local w = MarginCooldowns.window and MarginCooldowns.window()
  if not w then MarginCooldowns.toggle() w = MarginCooldowns.window() end
  check("cooldowns window: no resize grip", w and rawget(w, "grip") and not w.grip.shown)
end
-- Forever: every transmute has its own cooldown, so each is its own row (12/11/2026)
do
  d.cds = {} d.cdSaid = {}
  SPELLS[17187] = "Transmute: Arcanite" SPELLS[11479] = "Transmute: Iron to Gold"
  KNOWN[17187] = true KNOWN[11479] = true
  CDS[17187] = { GT - 3600, 2 * 86400 }   -- Arcanite used an hour ago
  CDS[11479] = nil                         -- Iron to Gold ready
  d.cds["Suln-"] = { transmute = { name = "Transmute", readyAt = NOW + 86400 } }   -- the old single row
  CD.scan()
  local me = d.cds["Suln-"]
  check("transmutes: one row each, once used", me["r:Transmute: Arcanite"] and me["r:Transmute: Arcanite"].readyAt > NOW, me)
  check("transmutes: one never used isn't listed (no wall of Ready rows)", me["r:Transmute: Iron to Gold"] == nil)
  me["r:Transmute: Iron to Gold"] = { name = "Transmute: Iron to Gold", readyAt = NOW + 600 }   -- used before
  CD.scan()
  check("transmutes: a used one that's back reads ready", me["r:Transmute: Iron to Gold"].readyAt <= NOW)
  check("transmutes: the old single row goes", me.transmute == nil)
  KNOWN[17187] = nil KNOWN[11479] = nil
end
-- Salt Shaker: the cooldown is the character's; when the game's spell answer says ready, it's ready (a player saw
-- Margin say "cooling down" while the game let them use it, 12/11/2026)
do
  d.cds = {} d.cdSaid = {}
  local gic, gcnt = GetItemCooldown, GetItemCount
  BAG = BAG or {} BAG[15846] = 1
  GetItemCooldown = function(id) if id == 15846 then return GT - 3600, 3 * 86400, 1 end return 0, 0, 1 end
  CDS[19566] = nil   -- the character's Salt Shaker spell: ready
  CD.scan()
  local s1 = d.cds["Suln-"].saltshaker
  check("Salt Shaker: the character's ready answer wins over the item's", s1 and s1.readyAt <= NOW, s1 and (s1.readyAt - NOW))
  CDS[19566] = { GT - 600, 3 * 86400 }   -- used 10 minutes ago
  CD.scan()
  s1 = d.cds["Suln-"].saltshaker
  check("Salt Shaker: on cooldown when the character's is", s1 and s1.readyAt == NOW + 3 * 86400 - 600, s1 and (s1.readyAt - NOW))
  CHAT = {}
  CD.command("debug")
  check("/margin cd debug says what the game reads", lastChat() ~= nil and tostring(CHAT[1]):find("Salt Shaker") ~= nil, CHAT[1])
  GetItemCooldown = gic BAG[15846] = nil
end
-- the window ends as far under the icon as the icon is under the line (Zach, 12/30/2026)
local high, show = nil, MarginCooldowns.showToast
MarginCooldowns.showToast = function(f, h) high = h return show(f, h) end
MarginCooldowns.toast({ "one" })
check("one cooldown: room under it", high == 51, high)
MarginCooldowns.toast({ "one", "two", "three" })
check("three: the same", high == 83, high)
done()
