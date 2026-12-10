-- Margin Tools: auction mail (1.6.0). A slim bar under the mailbox: how much your sales brought in and what's
-- waiting (bought items, expired or cancelled auctions). Since 12/10/2026 it has no button: the game's Open All opens
-- the mail, and the gold ledger counts sales however the gold is taken. (MM.collect, below, is the earlier Collect
-- all: auction mail only, one at a time, stopping when bags are full; nothing calls it from the bar any more.)
-- Settings > Auction house, or /margin mail on|off.
MarginMail = MarginMail or {}
local MM = MarginMail

local GOLD = MarginUI.C.gold
local GOLDC, GREYC, GREENC = "|cffd6b26a", "|cff9ba2b8", "|cff6bd978"
MarginUI.onTheme(function(S) GOLDC = S.gold GREYC = S.grey end)   -- colour theme
local STEP = 0.35   -- seconds between mails (the server needs a moment for each)

local function gdb() return MarginGold and MarginGold.db and MarginGold.db() end
function MM.on() local d = gdb() return not (d and d.mailCollect == false) end
local function say(t) DEFAULT_CHAT_FRAME:AddMessage(GOLDC .. "Margin Tools|r: " .. t) end
local function coins(c) return MarginGold and MarginGold.coins and MarginGold.coins(c, true) or tostring(c) end

-- Is mail i from the auction house? Returns its kind: "sold", "bought", "returned" (expired, cancelled, outbid), or nil.
local AH_SENDERS
local function ahSender(sender)
  if not AH_SENDERS then
    AH_SENDERS = { ["Auction House"] = true }
    for _, k in ipairs({ "AUCTION_HOUSE_MAIL_SENDER", "BUTTON_LAG_AUCTIONHOUSE", "AUCTION_HOUSE" }) do
      local v = _G[k]
      if type(v) == "string" and v ~= "" then AH_SENDERS[v] = true end
    end
  end
  if not sender then return false end
  if AH_SENDERS[sender] then return true end
  -- Forever's houses send as "Horde Auction House", "Alliance Auction House", "Blackwater Auction House"
  return sender:find("Auction House", 1, true) ~= nil
end
function MM.kind(i)
  local _, _, sender, _, money, cod, _, items = GetInboxHeaderInfo(i)
  if (cod or 0) > 0 then return nil end   -- never pay cash on delivery for you
  local invoice = GetInboxInvoiceInfo and GetInboxInvoiceInfo(i)
  if invoice == "seller" then return "sold", money or 0, items or 0 end
  if invoice == "buyer" then return "bought", money or 0, items or 0 end
  if ahSender(sender) then
    -- no invoice yet (Forever only fills it in once the mail's been looked at): go by the subject.
    -- "Auction successful: X" = a sale, "Auction won: X" = bought; outbid refunds, expired and cancelled = back.
    local subj = select(4, GetInboxHeaderInfo(i)) or ""
    if subj:find("^Auction successful") or subj:find("^Auction sold") then return "sold", money or 0, items or 0 end
    if subj:find("^Auction won") then return "bought", money or 0, items or 0 end
    if subj == "" and (money or 0) > 0 and (items or 0) == 0 then return "sold", money, 0 end   -- no subject to go by
    return "returned", money or 0, items or 0
  end
  return nil
end

-- What's waiting: { sold = n, gold = copper, bought = n, returned = n, total = n, unopened = sales not opened yet }
function MM.summary()
  local s = { sold = 0, gold = 0, bought = 0, returned = 0, total = 0, unopened = 0 }
  for i = 1, (GetInboxNumItems and GetInboxNumItems() or 0) do
    local kind, money, items = MM.kind(i)
    -- Forever: a sale's gold only shows once its mail is opened. An unread sale with no gold yet still counts as
    -- sold, and the gold reads "so far" until it's opened. (A read one with nothing left was already collected.)
    if kind == "sold" and (money or 0) == 0 and (items or 0) == 0 and not select(9, GetInboxHeaderInfo(i)) then
      s.sold, s.total, s.unopened = s.sold + 1, s.total + 1, s.unopened + 1
    elseif kind and ((money or 0) > 0 or (items or 0) > 0) then
      s[kind] = s[kind] + 1
      s.total = s.total + 1
      if kind == "sold" then s.gold = s.gold + (money or 0) end
    end
  end
  return s
end

local function freeSlots()
  local n = 0
  local get = (C_Container and C_Container.GetContainerNumFreeSlots) or GetContainerNumFreeSlots
  if not get then return 99 end
  -- ordinary bags only: a herb or mining bag can't take what auction mail brings
  for bag = 0, 4 do
    local free, family = get(bag)
    if (family or 0) == 0 then n = n + (free or 0) end
  end
  return n
end

-- Collect all, the way the game's own Open All works: from the bottom of the list up (so taking one doesn't move the
-- ones still to come), one mail every GAP seconds, without waiting for the server to confirm each. When a pass is
-- done it waits a moment and looks again. Mail that looks alike (three "Auction won: Bolt of Mageweave") is counted
-- together: as long as a pass takes at least one of them it keeps going; after TRIES passes in a row that take none,
-- they're left alone (a unique item you already carry, or bags full). What was collected is worked out at the end by comparing the inbox before and
-- after, so a slow server can never make a mail count twice.
local run = nil
local GAP = 0.15     -- between mails (the game's Open All uses the same)
local SETTLE = 0.6   -- after a pass, before looking again
local TRIES = 4         -- passes without progress on a kind of mail before giving up on it
local TAKE_WAIT = 2.5   -- after taking from a mail, wait up to this long for the server to answer before moving on
local OPEN_LOOK = 0.25  -- after opening a mail, how often to look for its gold or items
local OPEN_WAIT = 3     -- and for how long, before treating it as really empty
local function clock() return GetTime and GetTime() or 0 end
local pass   -- (below)
function MM.collecting() return run ~= nil end
local function sigOf(i)
  local _, _, sender, subject, money, _, _, items = GetInboxHeaderInfo(i)
  return tostring(sender) .. "|" .. tostring(subject) .. "|" .. tostring(money or 0) .. "|" .. tostring(items or 0)
end
-- Auction mail still holding gold or items: sig -> { n = how many, kind, money }
local function snapshot()
  local t = {}
  for i = 1, (GetInboxNumItems() or 0) do
    local kind, money, items = MM.kind(i)
    if kind and ((money or 0) > 0 or (items or 0) > 0) then
      local sg = sigOf(i)
      local e = t[sg] or { n = 0, kind = kind, money = money or 0 }
      e.n = e.n + 1
      t[sg] = e
    end
  end
  return t
end
local function tally(r)
  local now = snapshot()
  local mails, gold = 0, 0
  for sg, e in pairs(r.before) do
    local gone = e.n - ((now[sg] and now[sg].n) or 0)
    if gone > 0 then
      mails = mails + gone
      if e.kind == "sold" then gold = gold + gone * e.money end
    end
  end
  return mails, gold
end
MM.tally = function() return run and tally(run) end
local function finish(reason)
  if not run then return end
  MM.note("finished after " .. run.passes .. " passes" .. (reason or ""))
  local r = run
  run = nil
  local mails, gold = tally(r)
  if mails > 0 then
    say("collected " .. mails .. (mails == 1 and " auction mail" or " auction mails") ..
      (gold > 0 and (", " .. GREENC .. "+" .. coins(gold) .. "|r from sales") or "") .. "." .. (reason or ""))
  elseif reason then
    say(reason:gsub("^ ", ""))
  end
  MM.refresh()
end
local function later(secs, fn)
  if C_Timer and C_Timer.After then C_Timer.After(secs, fn) else fn() end
end
-- An item from mail: the first attachment slot that holds something (TakeInboxItem, as the game's own Open All does;
-- Forever has no AutoLootMailItem), or AutoLootMailItem where only that exists.
local function takeItem(i)
  if TakeInboxItem then
    for a = 1, (ATTACHMENTS_MAX_RECEIVE or 16) do
      local name, _, _, count = nil, nil, nil, nil
      if GetInboxItem then name, _, _, count = GetInboxItem(i, a) end
      local link = GetInboxItemLink and GetInboxItemLink(i, a)
      if name or link or (count and count > 0) then TakeInboxItem(i, a) return true end
    end
  end
  if AutoLootMailItem then AutoLootMailItem(i) return true end
  return false
end
-- One pass: take each auction mail from index i down to 1, one per GAP.
local function walk(me, i)
  if not (run and run.id == me) then return end
  if not (MailFrame and MailFrame:IsShown()) then finish() return end
  while i >= 1 do
    local kind, money, items = MM.kind(i)
    -- Forever shows an auction mail's gold (and its sale details) only once the mail has been opened: an unopened
    -- one reads as empty. Open it (as clicking it would), give the server a moment, then look at it again.
    -- The server can take a second or two to send what's inside, so keep looking for up to OPEN_WAIT before
    -- treating it as really empty (8 Dec: the last two mails, a sale and an expired item, were left behind).
    if kind and (money or 0) == 0 and (items or 0) == 0 and GetInboxText then
      local wasRead = select(9, GetInboxHeaderInfo(i))
      local key = (select(3, GetInboxHeaderInfo(i)) or "") .. "|" .. (select(4, GetInboxHeaderInfo(i)) or "") .. "#" .. i
      local t = run.opened[key]
      if not t and not wasRead then
        run.opened[key] = clock()
        pcall(GetInboxText, i)
        MM.note("opened mail " .. i)
        later(OPEN_LOOK, function() walk(me, i) end)
        return
      elseif t and clock() - t < OPEN_WAIT then
        later(OPEN_LOOK, function() walk(me, i) end)
        return
      end
    end
    if kind and ((money or 0) > 0 or (items or 0) > 0) then
      local sg = sigOf(i)
      local tries = run.tries[sg] or 0
      if tries < TRIES and not run.skip[sg] then
        run.tried[sg] = true
        if (money or 0) == 0 and (items or 0) > 0 and freeSlots() == 0 then
          run.skip[sg], run.full = true, true
        else
          run.taken = run.taken + 1
          local took = (money or 0) > 0 and "gold" or "item"
          local subject = tostring(select(4, GetInboxHeaderInfo(i)))
          local n0, t0 = GetInboxNumItems() or 0, clock()   -- before the take: it can answer at once
          if took == "gold" and TakeInboxMoney then TakeInboxMoney(i) else takeItem(i) end
          MM.note(took .. " from mail " .. i .. " (" .. subject .. ")")
          MM.refresh()
          -- Wait for the server: move on once this mail has changed (its gold or item gone, or the mail itself), or
          -- after TAKE_WAIT. Going on sooner, Forever ignores the next take while it's still busy with this one,
          -- which left the last mails behind (8 Dec).
          local function settled()
            if not (run and run.id == me) then return end
            local n = GetInboxNumItems() or 0
            if n ~= n0 or i > n or sigOf(i) ~= sg or clock() - t0 >= TAKE_WAIT then
              if clock() - t0 >= TAKE_WAIT then MM.note("no answer for mail " .. i .. " after " .. TAKE_WAIT .. "s") end
              later(GAP, function() walk(me, i - 1) end)
            else
              later(0.1, settled)
            end
          end
          later(0.1, settled)
          return
        end
      end
    end
    i = i - 1
  end
  -- pass done: give the server a moment, then look again
  later(SETTLE, function() if run and run.id == me then pass() end end)
end
pass = function()
  if not run then return end
  if not (MailFrame and MailFrame:IsShown()) then finish() return end
  run.passes = run.passes + 1
  -- a pass that took some of a kind of mail starts that kind's tries over; one that took none counts as a try
  local now = snapshot()
  for sg in pairs(run.tried) do
    local was = run.seen[sg] or 0
    local left = now[sg] and now[sg].n or 0
    if left < was then run.tries[sg] = 0 else run.tries[sg] = (run.tries[sg] or 0) + 1 end
  end
  run.tried = {}
  run.seen = {}
  for sg, e in pairs(now) do run.seen[sg] = e.n end
  -- mail that arrived since the start counts too (the inbox shows more as older mail is taken)
  for sg, e in pairs(snapshot()) do
    local b = run.before[sg]
    if not b then run.before[sg] = e elseif e.n > b.n then b.n = e.n end
  end
  local left = false
  for sg in pairs(snapshot()) do
    if not run.skip[sg] and (run.tries[sg] or 0) < TRIES then left = true break end
  end
  -- unopened auction mail still to look inside (it reads as empty until opened, above)
  if not left and GetInboxText then
    for i = 1, (GetInboxNumItems() or 0) do
      local kind, money, items = MM.kind(i)
      if kind and (money or 0) == 0 and (items or 0) == 0 and not select(9, GetInboxHeaderInfo(i))
          and not run.opened[(select(3, GetInboxHeaderInfo(i)) or "") .. "|" .. (select(4, GetInboxHeaderInfo(i)) or "") .. "#" .. i] then
        left = true break
      end
    end
  end
  if not left or run.passes > 40 then
    local stuck = false
    for sg in pairs(snapshot()) do if not run.skip[sg] then stuck = true end end
    finish(run.full and " Some items stayed in the mail: your bags are full." or
      ((stuck or next(run.skip)) and " Some mail couldn't be taken (a unique item you already carry?)." or nil))
    return
  end
  run.id = run.id + 1
  MM.note("pass " .. run.passes .. ": " .. (GetInboxNumItems() or 0) .. " mails")
  walk(run.id, GetInboxNumItems() or 0)
end
-- What the last Collect all did, for /margin mail debug (a short list, kept until the next one).
MM.log = {}
function MM.note(line)
  if #MM.log < 60 then MM.log[#MM.log + 1] = string.format("%.1f %s", clock(), line) end
end
function MM.collect()
  if run then return end
  if MarginUI and MarginUI.used then MarginUI.used("mail") end
  MM.log = {}
  run = { before = snapshot(), tries = {}, skip = {}, tried = {}, seen = {}, opened = {}, taken = 0, passes = 0, id = 0 }
  pass()
end

-- ---------------------------------------------------------------- the bar
local bar
-- Under the mailbox, just below its Inbox and Send Mail tabs (which hang below the window). Worked out each time
-- the bar shows, since the tabs' height can differ between game versions and UI addons.
-- The window you actually see. On Forever, MailFrame can be shown but have no place on screen (the inbox is drawn
-- by another frame), so look for one that has a size: the inbox, or whatever holds Open All or the tabs.
local function mailWindow()
  local function placed(f)
    if not (f and f.GetRect and f.IsShown and f:IsShown()) then return nil end
    local l, btm, w, h = f:GetRect()
    if l and w and w > 100 and h and h > 100 then return f end
  end
  local open = _G.OpenAllMail
  local tab = _G.MailFrameTab1
  return placed(_G.MailFrame) or placed(_G.InboxFrame) or placed(open and open.GetParent and open:GetParent())
    or placed(tab and tab.GetParent and tab:GetParent()) or placed(_G.MailFrameInset)
end
MM.mailWindow = mailWindow
local function placeBar(b)
  local win = mailWindow()
  b:ClearAllPoints()
  if not win then   -- nothing with a place on screen to follow: top middle of the screen
    b:SetWidth(360)
    b:SetPoint("TOP", UIParent, "TOP", 0, -120)
    return
  end
  local tab, gap = _G.MailFrameTab1, 34
  if tab and tab.GetBottom and tab:GetBottom() and win:GetBottom() then
    gap = math.max(0, win:GetBottom() - tab:GetBottom()) + 4
  end
  b:SetPoint("TOPLEFT", win, "BOTTOMLEFT", 0, -gap)
  -- As wide as the mailbox you see. The window's frame can be wider than its art (the bar ran past the right edge),
  -- but Open All sits in the middle of the art: twice the distance from the left edge to its middle is the width.
  local open, left = _G.OpenAllMail, win:GetLeft()
  local mid = open and open.IsShown and open:IsShown() and open.GetCenter and open:GetCenter()
  local w = mid and left and (mid - left) * 2
  if w and w > 200 and w <= (win:GetWidth() or 0) + 1 then
    b:SetWidth(w)
  else
    b:SetPoint("TOPRIGHT", win, "BOTTOMRIGHT", 0, -gap)
  end
end
local function build()
  if bar or not MailFrame then return bar end
  -- Parented to the screen, not the mailbox: Forever's mailbox cuts off anything drawn outside its own edges, which
  -- hid the bar below it. It still follows the mailbox (anchored to it) and closes with it.
  local b = CreateFrame("Frame", "MarginToolsMailBar", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
  b:SetHeight(58)
  b:SetFrameStrata("HIGH")
  b:SetClampedToScreen(true)
  if MailFrame.HookScript then MailFrame:HookScript("OnHide", function() b:Hide() end) end
  -- Placed under the mailbox, just below its Inbox and Send Mail tabs (see placeBar).
  if b.SetBackdrop then
    b:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
    b:SetBackdropColor(MarginUI.rgb("navy", 0.97))
    b:SetBackdropBorderColor(MarginUI.rgb("line", 1))
  end
  if MarginUI then MarginUI.round(b, 6) end
  b.title = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  if MARGIN_TITLE_FONT then b.title:SetFont(MARGIN_TITLE_FONT, 9, "") end
  b.band = MarginUI.titleBand(b, b.title, 10)
  -- (12/10/2026) No button of its own: the game's Open All opens the mail, and the gold is counted whichever way
  -- it's taken. The bar is the numbers: sold and gold on the left, bought and returned on the right.
  local function line(justify)
    local fs = b:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    if MARGIN_TEXT_FONT then fs:SetFont(MARGIN_TEXT_FONT, 13, "") end
    fs:SetJustifyH(justify)
    fs:SetWordWrap(false)
    return fs
  end
  b.text = line("LEFT")
  b.text:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 12, 12)
  b.right = line("RIGHT")
  b.right:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -12, 12)
  b.right:SetPoint("LEFT", b.text, "RIGHT", 12, 0)
  bar = b
  return b
end

function MM.refresh()
  if not (MailFrame and MailFrame:IsShown()) then return end
  local b = build()
  if not b then return end
  local s = MM.summary()
  if MarginUndercut and MarginUndercut.saveMail then pcall(MarginUndercut.saveMail, s.gold, s.sold) end   -- for the home screen
  if not MM.on() then b:Hide() return end
  if s.total == 0 and not run then b:Hide() return end
  local set = function(fs, t) if MarginUI then MarginUI.setText(fs, t) else fs:SetText(t) end end
  set(b.title, "MAILBOX \194\183 " .. s.total .. (s.total == 1 and " AUCTION MAIL" or " AUCTION MAILS"))
  local left
  if s.sold > 0 then
    left = s.sold .. " sold"
    if s.gold > 0 then left = left .. " " .. GREENC .. "+" .. coins(s.gold) .. (s.unopened > 0 and " so far" or "") .. "|r" end
  end
  local right = {}
  if s.bought > 0 then right[#right + 1] = GREYC .. s.bought .. " bought|r" end
  if s.returned > 0 then right[#right + 1] = s.returned .. " returned" end
  if run then left, right = GREYC .. "Collecting... " .. run.taken .. " taken|r", {} end
  set(b.text, left or (#right == 0 and (GREYC .. "All collected.|r") or ""))
  set(b.right, table.concat(right, GREYC .. " \194\183 |r"))
  placeBar(b)   -- every time: the mailbox can move, and its window only has a place once it's drawn
  if C_Timer and C_Timer.After then C_Timer.After(0.2, function() if b:IsShown() then placeBar(b) end end) end
  b:Show()
end

local ev = CreateFrame("Frame")
for _, e in ipairs({ "MAIL_SHOW", "MAIL_INBOX_UPDATE", "MAIL_CLOSED" }) do pcall(ev.RegisterEvent, ev, e) end
ev:SetScript("OnEvent", function(_, event)
  if event == "MAIL_CLOSED" then if run then finish() end if bar then bar:Hide() end return end
  if MarginUI then MarginUI.timed("mailbox bar", MM.refresh) else MM.refresh() end
end)

function MM.command(rest)
  local d = gdb()
  if not d then return end
  local a = ((rest or ""):match("^(%S*)") or ""):lower()
  if a == "debug" then   -- what Margin sees at the mailbox (open it first)
    local mf = _G.MailFrame
    say(string.format("mail frame: %s, shown %s · mails %s · bar %s",
      mf and (mf.GetName and mf:GetName() or "?") or "none", tostring(mf and mf:IsShown()),
      tostring(GetInboxNumItems and GetInboxNumItems()), bar and (bar:IsShown() and "shown" or "hidden") or "not built"))
    for i = 1, math.min(3, GetInboxNumItems and GetInboxNumItems() or 0) do
      local _, _, sender, subject, money, cod, _, items = GetInboxHeaderInfo(i)
      local inv = GetInboxInvoiceInfo and GetInboxInvoiceInfo(i)
      say(string.format("mail %d: from %q · money %s · items %s · cod %s · invoice %s · kind %s", i, tostring(sender),
        tostring(money), tostring(items), tostring(cod), tostring(inv), tostring((MM.kind(i)))))
    end
    if bar then
      local l, btm, w, h = bar:GetRect()
      local win = mailWindow()
      say("following: " .. (win and (win.GetName and win:GetName() or "a frame without a name") or "nothing (top of screen)"))
      say(string.format("bar at %s,%s size %sx%s · alpha %.2f · visible %s · mailbox clips %s", tostring(l and math.floor(l)), tostring(btm and math.floor(btm)),
        tostring(w and math.floor(w)), tostring(h and math.floor(h)), bar:GetEffectiveAlpha() or 1, tostring(bar:IsVisible()),
        tostring(mf and mf.DoesClipChildren and mf:DoesClipChildren())))
    end
    local s = MM.summary()
    say(string.format("auction mail: %d (%d sold, %d bought, %d back) · setting %s", s.total, s.sold, s.bought, s.returned, MM.on() and "on" or "off"))
    for i = math.max(1, #MM.log - 11), #MM.log do say("last Collect all: " .. MM.log[i]) end
    return
  end
  if a == "on" then d.mailCollect = nil elseif a == "off" then d.mailCollect = false end
  say("Auction mail summary at the mailbox is " .. (d.mailCollect == false and "OFF" or "ON") .. ". /margin mail on|off")
  MM.refresh()
end

-- ---------------------------------------------------------------- auction mail on its way (1.7.17)
-- Forever's own "new mail" icon can vanish a moment after an auction mail arrives, so Margin keeps its own count:
-- every "You won an auction for ...", sale, expired auction and outbid adds one; opening the mailbox sets it to the
-- auction mail actually there. Per character (each has its own mailbox). Shown on the home screen and the
-- minimap button.
local function me() return (UnitName and UnitName("player") or "?") .. "-" .. (GetRealmName and GetRealmName() or "") end
local function waitDb()
  local d = gdb()
  if not d then return nil end
  d.mailWaiting = type(d.mailWaiting) == "table" and d.mailWaiting or {}
  local w = d.mailWaiting[me()]
  if type(w) ~= "table" then w = { won = 0, sold = 0, back = 0 } d.mailWaiting[me()] = w end
  return w
end
local function pattern(fmt)
  if type(fmt) ~= "string" or fmt == "" then return nil end
  return "^" .. fmt:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1"):gsub("%%%%s", ".+"):gsub("%%%%d", "%%d+") .. "$"
end
local PATTERNS
local function patterns()
  if PATTERNS then return PATTERNS end
  PATTERNS = {}
  for _, p in ipairs({ { "ERR_AUCTION_WON_S", "won" }, { "ERR_AUCTION_SOLD_S", "sold" }, { "ERR_AUCTION_EXPIRED_S", "back" },
      { "ERR_AUCTION_OUTBID_S", "back" }, { "ERR_AUCTION_REMOVED_S", "back" } }) do
    local pat = pattern(_G[p[1]])
    if pat then PATTERNS[#PATTERNS + 1] = { pat, p[2] } end
  end
  return PATTERNS
end
function MM.waiting()
  local w = waitDb()
  if not w then return 0, nil end
  return (w.won or 0) + (w.sold or 0) + (w.back or 0), w
end
function MM.noteMail(kind)
  local w = waitDb()
  if not w then return end
  w[kind] = (w[kind] or 0) + 1
  w.at = time()
  if MarginMinimap and MarginMinimap.mailBadge then pcall(MarginMinimap.mailBadge) end
  if MarginHome and MarginHome.refresh then pcall(MarginHome.refresh) end
end
-- At the mailbox: what's really there.
function MM.syncWaiting()
  local w = waitDb()
  if not w then return end
  local s = MM.summary()
  w.won, w.sold, w.back, w.at = s.bought, s.sold, s.returned, time()
  if MarginMinimap and MarginMinimap.mailBadge then pcall(MarginMinimap.mailBadge) end
end
local lastWon = -100
local wev = CreateFrame("Frame")
for _, e in ipairs({ "CHAT_MSG_SYSTEM", "COMMODITY_PURCHASE_SUCCEEDED", "AUCTION_HOUSE_PURCHASE_COMPLETED", "MAIL_INBOX_UPDATE", "MAIL_CLOSED" }) do
  pcall(wev.RegisterEvent, wev, e)
end
wev:SetScript("OnEvent", function(_, event, msg)
  if event == "CHAT_MSG_SYSTEM" then
    if type(msg) ~= "string" or (issecretvalue and issecretvalue(msg)) then return end   -- a hidden (secret) message: leave it
    for _, p in ipairs(patterns()) do
      if msg:find(p[1]) then
        if p[2] == "won" then lastWon = GetTime() end
        MM.noteMail(p[2])
        return
      end
    end
  elseif event == "COMMODITY_PURCHASE_SUCCEEDED" or event == "AUCTION_HOUSE_PURCHASE_COMPLETED" then
    -- a purchase the game may not announce in chat: counted unless "You won an auction" comes with it
    local at = GetTime()
    local function check() if lastWon < at - 0.5 then lastWon = GetTime() MM.noteMail("won") end end
    if C_Timer and C_Timer.After then C_Timer.After(2, check) else check() end
  elseif MailFrame and MailFrame:IsShown() then
    MM.syncWaiting()
  end
end)

-- ---------------------------------------------------------------- gold on the way (1.7.17)
-- Sale gold reaches the mailbox about an hour after something sells. Margin remembers your listings (each time it
-- sees your Auctions tab), and when "A buyer has been found for your auction of X" comes in it notes that listing's
-- price, after the auction house cut, as gold on the way. Sold auctions the auction house still lists give the
-- exact amount. Opening the mailbox clears what has arrived. Per character.
local DELAY = 3600   -- seconds from a sale to its mail
local CUT = 0.05
local function wayDb()
  local w = waitDb()
  if not w then return nil end
  w.onway = type(w.onway) == "table" and w.onway or {}
  w.listed = type(w.listed) == "table" and w.listed or {}   -- name -> { { each, qty, commodity, auction }, ... }
  return w
end
-- From the Auctions tab (MarginUndercut.readOwned): what you have listed, and sold auctions waiting to be mailed.
function MM.noteOwned(order, soldList)
  local w = wayDb()
  if not w then return end
  local listed = {}
  for _, e in ipairs(order or {}) do
    local t = {}
    for _, a in ipairs(e.auctions or {}) do t[#t + 1] = { each = a.each, qty = a.qty, commodity = e.commodity, auction = a.id, item = e.id } end
    if e.name then listed[e.name] = t end
  end
  w.listed = listed
  for _, sd in ipairs(soldList or {}) do
    local gold = sd.buyout and math.floor(sd.buyout * (1 - CUT)) or nil
    local found
    for _, o in ipairs(w.onway) do
      if (o.auction and o.auction == sd.id) or (not o.exact and o.name == sd.name and not o.auction) then found = o break end
    end
    if found then
      if gold then found.gold, found.exact = gold, true end
      found.auction, found.item = sd.id, found.item or sd.item
    else
      -- the item id goes with it: its name is looked up when shown (it may not be loaded yet now: "Item 12345")
      w.onway[#w.onway + 1] = { name = sd.name, item = sd.item, qty = sd.qty, gold = gold, exact = gold ~= nil, auction = sd.id, due = time() + DELAY }
    end
  end
end
-- "A buyer has been found for your auction of X": the first matching listing's price (gear: the whole listing;
-- cloth, ore and the like may sell only part of a stack, so their amount isn't guessed).
function MM.noteSale(name)
  local w = wayDb()
  if not w or not name then return end
  local list = w.listed[name]
  local l = list and table.remove(list, 1)
  local gold
  if l and not l.commodity then gold = math.floor((l.each or 0) * (l.qty or 1) * (1 - CUT)) end
  w.onway[#w.onway + 1] = { name = name, item = l and l.item or nil, qty = l and l.qty or nil, gold = gold, due = time() + DELAY, auction = l and l.auction or nil }
end
-- The mailbox opened: what was due has arrived (it's in "waiting in the mail" now).
function MM.clearArrived()
  local w = wayDb()
  if not w then return end
  local keep = {}
  for _, o in ipairs(w.onway) do if (o.due or 0) > time() + 60 then keep[#keep + 1] = o end end
  w.onway = keep
end
-- A sale's item for showing: its id (saved with it, or read from an old "Item 12345" name), its name as the game
-- knows it now, its quality and icon. The name may still be loading: then it's asked for, and nil comes back.
function MM.itemOf(o)
  local id = tonumber(o and o.item) or tonumber(tostring(o and o.name or ""):match("^Item (%d+)$"))
  if not id then return nil, o and o.name end
  local name = C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(id)
  if not name and GetItemInfo then name = GetItemInfo(id) end
  if not name and C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
  local q = C_Item and C_Item.GetItemQualityByID and C_Item.GetItemQualityByID(id)
  local icon = C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(id)
  if name and o.name ~= name then o.name = name end   -- (an old "Item 12345" is put right for good)
  return id, name, q, icon
end
-- Total known gold, how many sales, how many with no amount, seconds to the next one due (or nil), and the list.
function MM.onWay()
  local w = wayDb()
  if not w or #w.onway == 0 then return 0, 0, 0, nil, {} end
  local gold, unknown, nextDue = 0, 0, nil
  for _, o in ipairs(w.onway) do
    if o.gold then gold = gold + o.gold else unknown = unknown + 1 end
    if not nextDue or (o.due or 0) < nextDue then nextDue = o.due end
  end
  return gold, #w.onway, unknown, nextDue and (nextDue - time()) or nil, w.onway
end
local SOLD_PAT
local sev = CreateFrame("Frame")
pcall(sev.RegisterEvent, sev, "CHAT_MSG_SYSTEM")
pcall(sev.RegisterEvent, sev, "MAIL_SHOW")
sev:SetScript("OnEvent", function(_, event, msg)
  if event == "MAIL_SHOW" then MM.clearArrived() return end
  if event ~= "CHAT_MSG_SYSTEM" or type(msg) ~= "string" or (issecretvalue and issecretvalue(msg)) then return end
  if not SOLD_PAT then
    local f = _G.ERR_AUCTION_SOLD_S
    SOLD_PAT = type(f) == "string" and ("^" .. f:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1"):gsub("%%%%s", "(.+)") .. "$") or nil
  end
  if not SOLD_PAT then return end
  local name = msg:match(SOLD_PAT)
  if name then MM.noteSale(name) end
end)

-- ---------------------------------------------------------------- your auction sales, for better sales counts
-- (12/09/2026, testing for 1.9) The hourly scans can't tell a sale from a cancel-and-relist, so gear read as selling
-- many times what it does. Real sales come from your "Auction successful" mail: when you take its gold, Margin notes
-- the time, which market (from the sender), the item, how many and the price each. With "Share with Margin" on they
-- go in your upload code (s=) to correct the counts; no names, no gold totals, nothing from the ledger. Last 30 days.
local SALE_KEEP, SALE_MAX = 30 * 86400, 600
local saleSeen = {}   -- one note per mail, however many times its gold is taken
local function shareOn() local d = gdb() return d and d.nodeLog ~= false and d.recordClass ~= false end
local function marketOf(sender)
  sender = tostring(sender or "")
  if sender:find("Horde", 1, true) then return "H" end
  if sender:find("Alliance", 1, true) then return "A" end
  if sender:find("Blackwater", 1, true) then return "B" end
  return "?"
end
-- The sale in mail i, as "time,ruleset,market,item,qty,each" (item: its id, or its name while the id isn't known).
function MM.saleOf(i)
  if not GetInboxHeaderInfo or MM.kind(i) ~= "sold" then return nil end
  local _, _, sender, subject, money, _, daysLeft = GetInboxHeaderInfo(i)
  if (issecretvalue and (issecretvalue(subject) or issecretvalue(sender))) then return nil end
  local itype, itemName, bid, buyout, count
  if GetInboxInvoiceInfo then
    local t = { GetInboxInvoiceInfo(i) }
    itype, itemName, bid, buyout, count = t[1], t[2], t[4], t[5], t[10]
  end
  subject = tostring(subject or "")
  local name = (itype == "seller" and itemName) or subject:match("^Auction successful:%s*(.+)$") or subject:match("^Auction sold:%s*(.+)$")
  if type(name) ~= "string" or name == "" then return nil end
  local qty = tonumber(count)
  local n, c = name:match("^(.-)%s*%((%d+)%)$")
  if n then name = n end
  -- Classic's invoice has no count: the subject's "(20)" says how many
  if not qty or qty < 1 then qty = tonumber(c) or tonumber(subject:match("%((%d+)%)%s*$")) end
  qty = math.max(1, math.min(9999, math.floor(qty or 1)))
  local total = tonumber(bid) or tonumber(buyout) or 0
  local each = math.max(0, math.floor(total / qty))
  local id = GetItemInfoInstant and tonumber((GetItemInfoInstant(name)))
  local item = id and tostring(id) or name:gsub("[^%w '%-:]", ""):sub(1, 60)
  if item == "" then return nil end
  local d = gdb()
  local ruleset = d and tostring(d.house or ""):match("^(%d+):") or "0"
  local key = tostring(sender) .. "|" .. subject .. "|" .. tostring(money) .. "|" .. tostring(daysLeft)
  return string.format("%d,%s,%s,%s,%d,%d", time(), ruleset, marketOf(sender), item, qty, each), key
end
function MM.recordSale(i)
  if not shareOn() then return end
  local line, key = MM.saleOf(i)
  if not line then return end
  local now = time()
  if saleSeen[key] and now - saleSeen[key] < 300 then return end
  saleSeen[key] = now
  local d = gdb()
  if not d then return end
  local list = type(d.sales) == "table" and d.sales or {}
  local keep = {}
  for _, s in ipairs(list) do
    local t = tonumber(tostring(s):match("^(%d+),"))
    if t and now - t < SALE_KEEP then keep[#keep + 1] = s end
  end
  keep[#keep + 1] = line
  while #keep > SALE_MAX do table.remove(keep, 1) end
  d.sales = keep
end
-- Your recorded sales for the upload code (nil when sharing is off), newest last.
function MM.saleLines()
  if not shareOn() then return nil end
  local d = gdb()
  local list = d and type(d.sales) == "table" and d.sales or nil
  if not list or #list == 0 then return nil end
  local now, out = time(), {}
  for _, s in ipairs(list) do
    local t = tonumber(tostring(s):match("^(%d+),"))
    if t and now - t < SALE_KEEP and tostring(s):match("^%d+,%d+,[HAB?],[%w '%-:]+,%d+,%d+$") then out[#out + 1] = s end
  end
  return #out > 0 and out or nil
end
if hooksecurefunc then pcall(hooksecurefunc, "TakeInboxMoney", function(i) pcall(MM.recordSale, i) end) end
