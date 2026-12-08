-- Profession cooldowns: read from the game, saved per character as a clock time, shown for every character,
-- one toast and chat line when one comes back (yours or an alt's), and the home screen tile.
dofile((arg[0]:match("^(.*)/") or ".") .. "/setup.lua")
local CD = MarginCooldowns
local d = MarginGold.db()
-- this character knows Mooncloth, used 1 hour into a 4-day cooldown
KNOWN = { [18560] = true }
IsPlayerSpell = function(id) return KNOWN[id] == true end
local CDS = { [18560] = { GT - 3600, 4 * 86400 } }
GetSpellCooldown = function(id) local c = CDS[id] if c then return c[1], c[2], 1 end return 0, 0, 1 end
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
done()
