-- Your big drops (Zach, 12/23/2026), for the Windows app's Looted tab: every epic you loot, and tradeable gear, bags
-- and recipes worth 10g or more at your market. Only what you loot yourself, never anyone else's. Kept two weeks, on
-- your PC: no upload carries it (the site's and the app's trimFile leave gold.drops out).
local ns = select(2, ...)   -- Margin Tools' own table: what the files share, so none of it is global
ns.MarginDrops = {}
local D = ns.MarginDrops

D.BIG, D.KEEP, D.DAYS = 100000, 30, 14   -- copper, rows, days
-- weapons, armour, bags, recipes, quivers, miscellaneous (mounts): not materials (a Nexus Crystal is epic too)
local KINDS = { [1] = true, [2] = true, [4] = true, [9] = true, [11] = true, [15] = true }

local function info(id) local f = (C_Item and C_Item.GetItemInfo) or GetItemInfo if f then return f(id) end end
local function instant(id) local f = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant if f then return f(id) end end
local function on() return ns.MarginGold and ns.MarginGold.db and (ns.MarginUI.on("gold") or ns.MarginUI.on("dungeons")) end

-- One looted item. False while the game hasn't loaded it yet.
function D.add(id, name, at)
  local shown, _, quality, _, _, _, _, _, _, _, _, _, _, bind = info(id)
  if not quality then return false end
  local class = select(6, instant(id))
  if not KINDS[class or -1] or quality < 2 or bind == 4 then return true end   -- (4: quest items)
  local worth
  if bind ~= 1 then
    local v, from = ns.MarginGold.valueOf(id)
    if from == "ah" and v and v > 0 then worth = v end
  end
  if quality < 4 and (worth or 0) < D.BIG then return true end
  local db = ns.MarginGold.db()
  local list, keep = type(db.drops) == "table" and db.drops or {}, {}
  for _, x in ipairs(list) do
    if type(x) == "table" and (x.t or 0) > at - D.DAYS * 86400 then keep[#keep + 1] = x end
  end
  keep[#keep + 1] = { t = at, id = id, n = name or shown, q = quality, b = bind == 2 and 1 or nil, v = worth }
  while #keep > D.KEEP do table.remove(keep, 1) end
  db.drops = keep
  return true
end

function D.looted(msg)
  if type(msg) ~= "string" or not on() then return end
  local id = ns.MarginGold.parseLootMessage(msg, false)
  if not id then return end
  local name, at = msg:match("|h%[(.-)%]|h"), time()
  local tries = 0
  local function try()
    tries = tries + 1
    if not D.add(id, name, at) and tries < 5 and C_Timer then C_Timer.After(1, try) end
  end
  try()
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("CHAT_MSG_LOOT")
ev:SetScript("OnEvent", function(_, _, msg)
  if issecretvalue and issecretvalue(msg) then return end
  D.looted(msg)
end)
