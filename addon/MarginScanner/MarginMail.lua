-- Margin Tools: auction mail (1.6.0). A slim bar under the mailbox: how much your sales brought in and what's
-- waiting (bought items, expired or cancelled auctions). Since 12/10/2026 it has no button: the game's Open All opens
-- the mail, and the gold ledger counts sales however the gold is taken. (The earlier Collect all was removed.)
-- Settings > Auction house, or /margin mail on|off.
local ns = select(2, ...)   -- Margin Tools' own table: what the files share, so none of it is global
ns.MarginMail = ns.MarginMail or {}
-- Forever has only C_Item.GetItemInfo (the old global is gone); older clients and the tests the global.
local function GetItemInfo(id) local f = (C_Item and C_Item.GetItemInfo) or _G.GetItemInfo if f then return f(id) end end
local MM = ns.MarginMail

local GOLDC, GREYC, GREENC = "|cffd6b26a", "|cff9ba2b8", "|cff6bd978"
ns.MarginUI.onTheme(function(S) GOLDC = S.gold GREYC = S.grey end)   -- colour theme

local function gdb() return ns.MarginGold and ns.MarginGold.db and ns.MarginGold.db() end
function MM.on() local d = gdb() return not (d and d.mailCollect == false) end
local function say(t) DEFAULT_CHAT_FRAME:AddMessage(GOLDC .. "Margin Tools|r: " .. t) end
local function coins(c) return ns.MarginGold and ns.MarginGold.coins and ns.MarginGold.coins(c, true) or tostring(c) end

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

-- An auction of yours that came back: canceled, or nobody bought it (not the gold of one you were outbid on). Its item, like
-- a sale's gold, can stay hidden until the mail's been opened: 0 items then, known by its subject.
-- How an auction of yours that came back ended, by its mail's subject: "expired", "canceled", or nil.
function MM.ended(i)
  local subj = select(4, GetInboxHeaderInfo(i))
  if type(subj) ~= "string" or issecretvalue and issecretvalue(subj) then return nil end
  for how, x in pairs({ expired = { "^Auction expired", _G.AUCTION_EXPIRED_MAIL_SUBJECT }, canceled = { "^Auction cancell?ed", _G.AUCTION_REMOVED_MAIL_SUBJECT } }) do
    local before = type(x[2]) == "string" and x[2]:match("^(.-)%%s") or ""
    if subj:find(x[1]) or before ~= "" and subj:sub(1, #before) == before then return how end
  end
end
-- The item in an auction mail's subject, and how many: "Auction expired: Runecloth (20)".
function MM.nameOf(subject)
  local name = tostring(subject or ""):match("^[^:]+:%s*(.+)$")
  if not name then return nil end
  local n, c = name:match("^(.-)%s*%((%d+)%)$")
  return n or name, tonumber(c) or 1
end
local BACK
local function backMail(i)
  local kind, money, items = MM.kind(i)
  if kind ~= "returned" then return false end
  if (items or 0) > 0 then return true, items end
  if (money or 0) > 0 or select(9, GetInboxHeaderInfo(i)) then return false end
  if not BACK then
    BACK = { "^Auction expired", "^Auction cancell?ed" }
    for _, k in ipairs({ "AUCTION_EXPIRED_MAIL_SUBJECT", "AUCTION_REMOVED_MAIL_SUBJECT" }) do
      local v = _G[k]
      if type(v) == "string" and v:find("%%s") then BACK[#BACK + 1] = "^" .. v:gsub("([%(%)%.%+%-%*%?%[%]%^%$])", "%%%1"):gsub("%%s", ".+") .. "$" end
    end
  end
  local subj = select(4, GetInboxHeaderInfo(i)) or ""
  for _, p in ipairs(BACK) do if subj:find(p) then return true, 0 end end
  return false
end

-- What's waiting: { sold = n, gold = copper, bought = n, returned = n, back = of those, your own auctions', total = n,
-- unopened = sales not opened yet }
function MM.summary()
  local s = { sold = 0, gold = 0, bought = 0, returned = 0, back = 0, total = 0, unopened = 0 }
  for i = 1, (GetInboxNumItems and GetInboxNumItems() or 0) do
    local kind, money, items = MM.kind(i)
    -- Forever: a sale's gold only shows once its mail is opened. An unread sale with no gold yet still counts as
    -- sold, and the gold reads "so far" until it's opened. (A read one with nothing left was already collected.)
    if kind == "sold" and (money or 0) == 0 and (items or 0) == 0 and not select(9, GetInboxHeaderInfo(i)) then
      s.sold, s.total, s.unopened = s.sold + 1, s.total + 1, s.unopened + 1
    elseif kind == "returned" and backMail(i) then s.returned, s.back, s.total = s.returned + 1, s.back + 1, s.total + 1
    elseif kind and ((money or 0) > 0 or (items or 0) > 0) then
      s[kind] = s[kind] + 1
      s.total = s.total + 1
      if kind == "sold" then s.gold = s.gold + (money or 0) end
    end
  end
  return s
end

-- ---------------------------------------------------------------- back up again (Zach, 12/29/2026: undercut, back up in three clicks)
-- What you cancel, and what didn't sell, comes back by mail. Until it's posted again it's first on Sell: per character,
-- item (or version of it, "of the Bear") -> when.
local function who() return (UnitName and UnitName("player") or "?") .. "-" .. (GetRealmName and GetRealmName() or "") end
local KEEP_AGAIN = 2 * 86400
local function againDb()
  local d = gdb()
  if not d then return nil end
  d.again = type(d.again) == "table" and d.again or {}
  local t = d.again[who()]
  if type(t) ~= "table" then t = {} d.again[who()] = t end
  return t
end
-- The whole list, or nil when nothing is waiting to go back up.
function MM.waitingAgain()
  local t = againDb()
  return t and next(t) ~= nil and t or nil
end
function MM.again(id)
  local t = againDb()
  local at = t and tonumber(t[id])
  if at and time() - at > KEEP_AGAIN then t[id] = nil return false end
  return at ~= nil
end
function MM.markAgain(id, on)
  local t = id and againDb()
  if t then t[id] = on ~= false and time() or nil end
end

-- "Take them": those mails' items, one mail after another, nothing else in the mailbox. The server answers each before the
-- next is asked for: going on sooner, Forever ignored the next one (12/08/2026).
local GAP, LOOK, TRIES = 0.15, 0.1, 4   -- between mails; how often to look for the answer (25 looks); tries on one that won't come
local run, note = nil, nil
function MM.taking() return run ~= nil end
local function later(secs, fn) if C_Timer and C_Timer.After then C_Timer.After(secs, fn) else fn() end end
local function sigOf(i)
  local _, _, sender, subject, money, _, _, items = GetInboxHeaderInfo(i)
  return tostring(sender) .. "|" .. tostring(subject) .. "|" .. tostring(money or 0) .. "|" .. tostring(items or 0)
end
local function freeSlots()
  local n = 0
  local free = C_Container and C_Container.GetContainerNumFreeSlots
  if not free then return 1 end
  for _, bag in ipairs(ns.MarginUI.carriedBags()) do n = n + (free(bag) or 0) end
  return n
end
local function done(why)
  run, note = nil, why
  MM.refresh()
end
local step
local function takeOne(me, i, sg)
  local n = GetInboxNumItems() or 0
  me.tries[sg] = (me.tries[sg] or 0) + 1
  local taken = false
  for a = 1, (ATTACHMENTS_MAX_RECEIVE or 16) do
    local link = GetInboxItemLink and GetInboxItemLink(i, a)
    if link or GetInboxItem and GetInboxItem(i, a) then
      if link then MM.markAgain((ns.MarginVersions.of(link))) end
      if TakeInboxItem then TakeInboxItem(i, a) taken = true break end
    end
  end
  if not taken and AutoLootMailItem then AutoLootMailItem(i) end
  local looks = 0
  local function settled()
    if run ~= me then return end
    looks = looks + 1
    local now = GetInboxNumItems() or 0
    if now ~= n or i > now or sigOf(i) ~= sg then me.tries[sg], me.looks = 0, {} me.got = me.got + 1 later(GAP, function() step(me) end)
    elseif looks >= 25 then later(GAP, function() step(me) end)
    else later(LOOK, settled) end
  end
  later(LOOK, settled)
end
step = function(me)
  if run ~= me then return end
  if not (MailFrame and MailFrame:IsShown()) then done() return end
  for i = GetInboxNumItems() or 0, 1, -1 do
    local back, items = backMail(i)
    local sg = back and sigOf(i)
    if back and (me.tries[sg] or 0) < TRIES then
      if items == 0 then   -- opened first, as a click would, then looked at again
        me.looks[sg] = (me.looks[sg] or 0) + 1
        if me.looks[sg] == 1 and GetInboxText then pcall(GetInboxText, i) end
        if me.looks[sg] > 12 then me.tries[sg] = TRIES else later(0.25, function() step(me) end) return end
      elseif freeSlots() == 0 then done("Your bags are full.") return
      else takeOne(me, i, sg) MM.refresh() return end
    end
  end
  done()
end
function MM.takeBack()
  if run or not (MailFrame and MailFrame:IsShown()) then return end
  run, note = { tries = {}, looks = {}, got = 0 }, nil
  local me = run
  MM.refresh()
  step(me)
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
    b:SetBackdropColor(ns.MarginUI.rgb("navy", 1))
    b:SetBackdropBorderColor(ns.MarginUI.rgb("line", 1))
  end
  if ns.MarginUI then ns.MarginUI.round(b, 6) end
  b.title = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  if ns.MARGIN_TITLE_FONT then b.title:SetFont(ns.MARGIN_TITLE_FONT, 9, "") end
  b.band = ns.MarginUI.titleBand(b, b.title, 10)
  b.take = ns.MarginAuction.goldButton(b, "Take them", function() MM.takeBack() end, false, true)
  b.take:SetHeight(20)
  b.take:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -10, 9)
  b.take:Hide()
  -- (12/10/2026) No button for the rest: the game's Open All opens the mail, and the gold is counted whichever way
  -- it's taken. The bar is the numbers: sold and gold on the left, bought and returned on the right.
  local function line(justify)
    local fs = b:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    if ns.MARGIN_TEXT_FONT then fs:SetFont(ns.MARGIN_TEXT_FONT, 13, "") end
    fs:SetJustifyH(justify)
    fs:SetWordWrap(false)
    return fs
  end
  b.text = line("LEFT")
  b.text:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 12, 12)
  b.right = line("RIGHT")
  b.right:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -12, 12)
  bar = b
  return b
end

function MM.refresh()
  if not (MailFrame and MailFrame:IsShown()) then return end
  local b = build()
  if not b then return end
  local s = MM.summary()
  if ns.MarginUndercut and ns.MarginUndercut.saveMail then pcall(ns.MarginUndercut.saveMail, s.gold, s.sold) end   -- for the home screen
  if not MM.on() then b:Hide() return end
  if s.total == 0 then b:Hide() return end
  local set = function(fs, t) if ns.MarginUI then ns.MarginUI.setText(fs, t) else fs:SetText(t) end end
  set(b.title, "MAILBOX \194\183 " .. s.total .. (s.total == 1 and " AUCTION MAIL" or " AUCTION MAILS"))
  local left
  if s.sold > 0 then
    left = s.sold .. " sold"
    if s.gold > 0 then left = left .. " " .. GREENC .. "+" .. coins(s.gold) .. (s.unopened > 0 and " so far" or "") .. "|r" end
  end
  local right = {}
  if s.bought > 0 then right[#right + 1] = GREYC .. s.bought .. " bought|r" end
  if s.returned > s.back then right[#right + 1] = (s.returned - s.back) .. " returned" end
  if note then right[#right + 1] = "|cffff9040" .. note .. "|r"
  elseif s.back > 0 then right[#right + 1] = s.back .. " came back" end
  set(b.text, left or (#right == 0 and (GREYC .. "All collected.|r") or ""))
  set(b.right, table.concat(right, GREYC .. " \194\183 |r"))
  if s.back > 0 ~= (rawget(b, "hasTake") == true) then
    b.hasTake = s.back > 0
    b.take:SetShown(b.hasTake)
    b.right:ClearAllPoints()
    if b.hasTake then b.right:SetPoint("RIGHT", b.take, "LEFT", -10, 0) else b.right:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -12, 12) end
  end
  local word = run and "Taking..." or s.back == 1 and "Take it" or "Take them"
  if rawget(b, "takeWord") ~= word then b.takeWord = word b.take:SetLabel(word) b.take:SetAlpha(run and 0.5 or 1) end
  placeBar(b)   -- every time: the mailbox can move, and its window only has a place once it's drawn
  if C_Timer and C_Timer.After then C_Timer.After(0.2, function() if b:IsShown() then placeBar(b) end end) end
  b:Show()
end

local ev = CreateFrame("Frame")
for _, e in ipairs({ "MAIL_SHOW", "MAIL_INBOX_UPDATE", "MAIL_CLOSED" }) do pcall(ev.RegisterEvent, ev, e) end
ev:SetScript("OnEvent", function(_, event)
  if event == "MAIL_CLOSED" then run, note = nil, nil if bar then bar:Hide() end return end   -- (always: the bar never outlives the mailbox)
  if ns.MarginUI.on and not ns.MarginUI.on("ah") then if bar then bar:Hide() end return end   -- Settings > Features (1.9)
  if ns.MarginUI then ns.MarginUI.timed("mailbox bar", MM.refresh) else MM.refresh() end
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
  if ns.MarginMinimap and ns.MarginMinimap.mailBadge then pcall(ns.MarginMinimap.mailBadge) end
  if ns.MarginHome and ns.MarginHome.refresh then pcall(ns.MarginHome.refresh) end
end
-- At the mailbox: what's really there.
function MM.syncWaiting()
  local w = waitDb()
  if not w then return end
  local s = MM.summary()
  w.won, w.sold, w.back, w.at = s.bought, s.sold, s.returned, time()
  if ns.MarginMinimap and ns.MarginMinimap.mailBadge then pcall(ns.MarginMinimap.mailBadge) end
end
local lastWon = -100
local wev = CreateFrame("Frame")
for _, e in ipairs({ "CHAT_MSG_SYSTEM", "COMMODITY_PURCHASE_SUCCEEDED", "AUCTION_HOUSE_PURCHASE_COMPLETED", "MAIL_INBOX_UPDATE", "MAIL_CLOSED" }) do
  pcall(wev.RegisterEvent, wev, e)
end
wev:SetScript("OnEvent", function(_, event, msg)
  if ns.MarginUI.on and not ns.MarginUI.on("ah") then return end   -- Settings > Features (1.9)
  if event == "CHAT_MSG_SYSTEM" then
    if type(msg) ~= "string" or (issecretvalue and issecretvalue(msg)) then return end   -- a hidden (secret) message: leave it
    for _, p in ipairs(patterns()) do
      if msg:find(p[1]) then
        if p[2] == "won" then
          lastWon = GetTime()
          if ns.MarginBuyQueue and ns.MarginBuyQueue.wonSingle then pcall(ns.MarginBuyQueue.wonSingle) end
        end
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
  -- (the house's cut where you are: this runs at the auction house, so 15% at Blackwater, 5% at the others)
  local cut = (ns.MarginAuction and ns.MarginAuction.cut and ns.MarginAuction.cut()) or CUT
  for _, e in ipairs(order or {}) do
    local t = {}
    for _, a in ipairs(e.auctions or {}) do t[#t + 1] = { each = a.each, qty = a.qty, commodity = e.commodity, auction = a.id, item = ns.MarginVersions.base(e.id), cut = cut } end
    if e.name then listed[e.name] = t end
  end
  w.listed = listed
  -- Each sale the house lists goes with one line of ours, never two with the same line: several sales of one item
  -- can carry the same auction id. Best match first: the same sale, then its id, then a sale of that item we only
  -- heard about in chat (which listing sold is a guess then).
  local taken, match = {}, {}
  local function pass(fits)
    for i, sd in ipairs(soldList or {}) do
      if not match[i] then
        for _, o in ipairs(w.onway) do
          if not taken[o] and fits(o, sd) then taken[o], match[i] = true, o break end
        end
      end
    end
  end
  pass(function(o, sd) return o.auction and o.auction == sd.id and o.qty == sd.qty end)
  pass(function(o, sd) return o.auction and o.auction == sd.id end)
  pass(function(o, sd) return not o.exact and (o.name == sd.name or (o.item and o.item == sd.item)) end)
  for i, sd in ipairs(soldList or {}) do
    local gold = sd.buyout and math.floor(sd.buyout * (1 - cut)) or nil
    local found = match[i]
    if found then
      if gold then found.gold, found.exact = gold, true end
      found.auction, found.item, found.qty = sd.id, found.item or sd.item, sd.qty
    else
      -- the item id goes with it: its name is looked up when shown (it may not be loaded yet now: "Item 12345")
      w.onway[#w.onway + 1] = { name = sd.name, item = sd.item, qty = sd.qty, gold = gold, exact = gold ~= nil, auction = sd.id,
        due = time() + ((type(sd.left) == "number" and sd.left > 0 and sd.left <= DELAY) and sd.left or DELAY) }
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
  if l and not l.commodity then gold = math.floor((l.each or 0) * (l.qty or 1) * (1 - (l.cut or CUT))) end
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
  if ns.MarginUI.on and not ns.MarginUI.on("ah") then return end   -- Settings > Features (1.9)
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
  -- (Forever has no GetItemInfoInstant of its own any more: until 12/29/2026 every sale was saved by its name, and nothing
  -- could look it up)
  local id = ns.MarginItems and ns.MarginItems.idOf and ns.MarginItems.idOf(name)
  local item = id and tostring(id) or name:gsub("[^%w '%-:]", ""):sub(1, 60)
  if item == "" then return nil end
  local d = gdb()
  local ruleset = d and tostring(d.house or ""):match("^(%d+):") or "0"
  -- Europe's sales can't be told from the US ones by their numbers: 100 more says so (101 is EU PvP), 12/26/2026
  if ns.MarginUI.region() == "eu" then ruleset = tostring(100 + tonumber(ruleset)) end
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
