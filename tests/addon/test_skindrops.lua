-- 12/12/2026: a beast you loot and then skin: its own drops (items and coins) count as Skinning, not Mobs, and the
-- Skinning line says how much came from them. Beasts you don't skin aren't moved; nothing counts twice.
dofile((arg[0]:match("^(.*)/") or ".") .. "/setup.lua")
fireAll("PLAYER_LOGIN")
local MT = MarginGold
local db = MT.db()
db.autoshow = false
db.current = nil
db.sources = { gather = true, skin = true, fish = true, mobs = false }
local clock = 5000
GetTime = function() return clock end
INST = false
local function loot(guid, items, coins, msgs)
  SOURCE, LOOT = guid, items
  fireAll("LOOT_OPENED")
  if coins and coins > 0 then MONEY = MONEY + coins fireAll("PLAYER_MONEY") end
  for _, m in ipairs(msgs or {}) do fireAll("CHAT_MSG_LOOT", m) end
  fireAll("LOOT_CLOSED")
  clock = clock + 5
end
local function skin(guid, leather)
  fireAll("UNIT_SPELLCAST_SUCCEEDED", "player", "cast", 8613)
  loot(guid, { 2318 }, 0, { "You receive loot: |cffffffff|Hitem:2318::::::::60:::::|h[Light Leather]|h|rx" .. leather .. "." })
end
local foot = "You receive loot: |cff9d9d9d|Hitem:3300::::::::60:::::|h[Rabbit's Foot]|h|rx2."
local V = MT.valueOf

-- Mobs off: the wolf's coins and greys are kept aside, then join Skinning when it's skinned
loot("Creature-0-1-2-3-100-AAA", { 3300 }, 125, { foot })
check("Mobs off: nothing counted yet", db.current == nil)
check("the corpse is remembered", MT.heldCorpses()["Creature-0-1-2-3-100-AAA"] ~= nil)
skin("Creature-0-1-2-3-100-AAA", 3)
local s = db.current
check("a skinning session started", s ~= nil)
local drops = V(3300) * 2 + 125
check("Skinning = leather + the wolf's drops", s.by.skin == V(2318) * 3 + drops, s.by.skin)
check("drops noted", s.drops == drops, s.drops)
check("its greys are in the items as Skinning", s.items[3300] == 2 and s.itemSrc[3300] == "skin", s.items[3300])
check("its coins aren't also looted gold", (s.money or 0) == 0, s.money)
check("nothing under Mobs", (s.by.mobs or 0) == 0)
check("the corpse is let go once skinned", MT.heldCorpses()["Creature-0-1-2-3-100-AAA"] == nil)

-- a beast you don't skin: stays out (Mobs is off)
loot("Creature-0-1-2-3-101-BBB", { 3300 }, 80, { foot })
check("not skinned: not counted", s.by.skin == V(2318) * 3 + drops and s.items[3300] == 2)
-- skinning a different corpse doesn't pull another one's drops
skin("Creature-0-1-2-3-102-CCC", 1)
check("another corpse: only its leather", s.by.skin == V(2318) * 4 + drops and s.drops == drops, s.by.skin)

-- Mobs on: counted under Mobs when looted, moved to Skinning when skinned (not counted twice)
db.sources.mobs = true
local mobs0, money0, foot0 = s.by.mobs or 0, s.money or 0, s.items[3300]
loot("Creature-0-1-2-3-103-DDD", { 3300 }, 200, { foot })
check("Mobs on: counted under Mobs first", (s.by.mobs or 0) == mobs0 + V(3300) * 2 and s.money == money0 + 200, s.by.mobs)
local skin0 = s.by.skin
skin("Creature-0-1-2-3-103-DDD", 2)
check("then moved: Mobs back to before, looted gold back to before", (s.by.mobs or 0) == mobs0 and s.money == money0, s.by.mobs)
check("Skinning got leather + those drops", s.by.skin == skin0 + V(2318) * 2 + V(3300) * 2 + 200, s.by.skin)
check("the greys not doubled", s.items[3300] == foot0 + 2, s.items[3300])
-- a beast skinned more than 5 minutes after it was looted: too long, not moved
db.sources.mobs = false
loot("Creature-0-1-2-3-104-EEE", { 3300 }, 50, { foot })
clock = clock + 301
local d0 = s.drops
s.lastAt = time()
skin("Creature-0-1-2-3-104-EEE", 1)
check("over 5 minutes: not moved", s.drops == d0, s.drops)
-- dungeons: nothing changes (the run tracker counts there)
local iii = IsInInstance
IsInInstance = function() return true, "party" end
local held0 = 0 for _ in pairs(MT.heldCorpses()) do held0 = held0 + 1 end
loot("Creature-0-1-2-3-105-FFF", { 3300 }, 50, { foot })
check("in a dungeon: not kept aside", MT.heldCorpses()["Creature-0-1-2-3-105-FFF"] == nil)
IsInInstance = iii
-- at most 40 corpses remembered
for i = 1, 60 do loot("Creature-0-1-2-3-2" .. i .. "-X", { 3300 }, 1, {}) end
local n = 0 for _ in pairs(MT.heldCorpses()) do n = n + 1 end
check("no more than 40 kept", n <= 40, n)
-- Skinning turned off: the drops aren't moved anywhere, and the corpse is let go
db.sources.skin = false
loot("Creature-0-1-2-3-300-S", { 3300 }, 70, { foot })
local sk0, dr0 = s.by.skin, s.drops
skin("Creature-0-1-2-3-300-S", 1)
check("Skinning off: nothing moved", s.by.skin == sk0 and s.drops == dr0)
check("Skinning off: corpse let go", MT.heldCorpses()["Creature-0-1-2-3-300-S"] == nil)
db.sources.skin = true
-- a corpse opened twice (an item left behind the first time): both lots move once it's skinned
loot("Creature-0-1-2-3-301-R", { 3300 }, 30, { foot })
loot("Creature-0-1-2-3-301-R", { 3300 }, 0, { "You receive loot: |cff9d9d9d|Hitem:3300::::::::60:::::|h[Rabbit's Foot]|h|r." })
local dr1 = s.drops
skin("Creature-0-1-2-3-301-R", 1)
check("opened twice: everything it dropped moves", s.drops == dr1 + V(3300) * 3 + 30, s.drops - dr1)
-- paused: nothing moves (and nothing counts), as with any loot while paused
loot("Creature-0-1-2-3-302-P", { 3300 }, 30, { foot })
s.paused = true
local dr2, items2 = s.drops, s.items[3300]
skin("Creature-0-1-2-3-302-P", 1)
check("paused: nothing moved", s.drops == dr2 and s.items[3300] == items2)
s.paused = false
-- the line in the window
MT.show()
local d = MarginToolsGold.detail
local txt = tostring(rawget(d.sources, "text") or d.sources.text)
check("Skinning line says how much came from the drops", txt:find("from the beasts' drops", 1, true) ~= nil, txt)
done()
