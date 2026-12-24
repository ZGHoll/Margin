-- Dip (12/23/2026): a held button sinks a pixel and darkens, its arrow and its word together, and always goes back to
-- exactly where it was: joined or not, redrawn while held, with animations off, or hidden by its own click.
dofile((arg[0]:match("^(.*)/") or ".") .. "/setup.lua")
local UI = MarginUI
-- regions that remember where each of their corners is
local function region(o)
  local at, last = {}, nil
  rawset(o, "at", at)
  rawset(o, "SetPoint", function(_, p, a, b, c, d)
    local x, y
    if type(a) == "number" then x, y = a, b else x, y = c, d end
    at[p] = { x or 0, y or 0 }
    last = { p, nil, p, x or 0, y or 0 }
  end)
  rawset(o, "GetPoint", function() if last then return table.unpack(last, 1, 5) end end)
  rawset(o, "GetVertexColor", function(s) local k = rawget(s, "color") if k then return k[1], k[2], k[3], k[4] end return 1, 1, 1, 1 end)
  return o
end
local function button()
  local b = CreateFrame("Button")
  b.made = {}
  local tex, fs = b.CreateTexture, b.CreateFontString
  rawset(b, "CreateTexture", function(s, ...) local o = region(tex(s, ...)) b.made[#b.made + 1] = o return o end)
  rawset(b, "CreateFontString", function(s, ...) return region(fs(s, ...)) end)
  b:Show()
  return b
end
local function mouse(b, what) local h = rawget(b, "hooks") if h and h[what] then h[what](b, "LeftButton") end end
local function spots(b)   -- every piece's corners as text
  local out = {}
  for i, t in ipairs(b.made) do
    local k = {}
    for p, v in pairs(t.at) do k[#k + 1] = p .. v[1] .. "," .. v[2] end
    table.sort(k)
    out[i] = table.concat(k, " ")
  end
  return out
end
local function low(b)   -- are all its pieces a pixel lower?
  for _, t in ipairs(b.made) do for _, v in pairs(t.at) do if v[2] ~= -1 then return false end end end
  return true
end
local function dark(b)   -- the shade over it: 0 when there's none
  local a = 0
  for _, t in ipairs(b.made) do
    local k = rawget(t, "color")
    if k and k[1] == 0 and k[2] == 0 and k[3] == 0 then a = math.max(a, k[4] or 1) end
  end
  return a
end
local function arrow(label)
  local b = button()
  b.text = b:CreateFontString()
  b.text:SetPoint("CENTER", 0, 0)
  UI.solidButton(b, b.text)
  b.text:SetText(label)
  return b
end

local one, two = arrow("Paste a list"), arrow("Clear")
UI.after(two, one)
for name, b in pairs({ ["a button"] = one, ["a joined button"] = two }) do
  local before, word = spots(b), table.concat(b.text.at.CENTER, ",")
  mouse(b, "OnMouseDown")
  check(name .. ": held, every piece sinks a pixel", low(b) and UI.isHeld(b), table.concat(spots(b), " | "))
  check(name .. ": its word with it", b.text.at.CENTER[2] == -1 and b.text.at.CENTER[1] == tonumber(word:match("^[^,]+")), b.text.at.CENTER[2])
  check(name .. ": and darkens", math.abs(dark(b) - 0.26) < 0.001, dark(b))
  local made = #b.made
  mouse(b, "OnMouseUp")
  local after = spots(b)
  local same = true
  for i, s in ipairs(before) do same = same and s == after[i] end
  check(name .. ": let go, all back where it was", same and not UI.isHeld(b) and table.concat(b.text.at.CENTER, ",") == word, table.concat(after, " | "))
  check(name .. ": and as bright", dark(b) == 0, dark(b))
  mouse(b, "OnMouseDown") mouse(b, "OnMouseUp") mouse(b, "OnMouseDown") mouse(b, "OnMouseUp")
  check(name .. ": nothing new is made for the next press", #b.made == made, #b.made - made)
end
check("a joined button keeps its notch while held", #two.made > #one.made and two.text.at.CENTER[1] == 1, two.text.at.CENTER[1])

-- redrawn while it's held: the button in front of it goes, so it loses its notch
mouse(two, "OnMouseDown")
one:Hide()
check("losing its notch while held: still down", low(two) and two.text.at.CENTER[1] == -2, table.concat(spots(two), " | "))
mouse(two, "OnMouseUp")
local up = true
for _, t in ipairs(two.made) do for _, v in pairs(t.at) do up = up and v[2] == 0 end end
check("then back up, square", up and two.text.at.CENTER[2] == 0, table.concat(spots(two), " | "))
mouse(two, "OnMouseDown")
two:Hide()
check("hidden by its own click: back up", not UI.isHeld(two) and two.text.at.CENTER[2] == 0)
two:Show()

-- a word at the left (Settings' pages), Back, and animations off
local side = button()
UI.pill(side, false, true)
side.text = side:CreateFontString() side.text:SetPoint("LEFT", 10, 0)
UI.press(side, side.text)
mouse(side, "OnMouseDown")
check("a word at the left sinks too", side.text.at.LEFT[1] == 10 and side.text.at.LEFT[2] == -1, side.text.at.LEFT[2])
mouse(side, "OnMouseUp")
check("and goes back", side.text.at.LEFT[1] == 10 and side.text.at.LEFT[2] == 0, side.text.at.LEFT[2])
local back = button()
back.text = back:CreateFontString()
UI.backButton(back, back.text)
UI.press(back, back.text)
local r = rawget(back.made[1], "color")[1]
mouse(back, "OnMouseDown")
check("Back dips as well", low(back) and back.text.at.CENTER[2] == -1 and rawget(back.made[1], "color")[1] < r, back.text.at.CENTER[2])
mouse(back, "OnMouseUp")
check("Back: as it was", back.text.at.CENTER[2] == 0 and math.abs(rawget(back.made[1], "color")[1] - r) < 0.001, rawget(back.made[1], "color")[1])
MarginGold.db().fade = false
mouse(one, "OnMouseDown")
check("animations off: it darkens, nothing moves", dark(one) > 0.2 and one.text.at.CENTER[2] == 0)
mouse(one, "OnMouseUp")
MarginGold.db().fade = nil

-- the buttons that spend and post have it (until 12/23/2026 they didn't react at all)
for name, w in pairs({ Buy = MarginBuyQueue.make(), Post = MarginSellQueue.make() }) do
  local b = w.button
  mouse(b, "OnMouseDown")
  check(name .. " dips", UI.isHeld(b))
  mouse(b, "OnMouseUp")
  check(name .. " comes back up", not UI.isHeld(b))
end
done()
