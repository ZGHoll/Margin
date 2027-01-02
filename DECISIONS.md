# Decisions

What was decided and why, so it isn't undone by accident. Newest first within each part. Add to it when Zach makes a
call that a future change could quietly reverse. (Dates are when it was decided: MM/DD/YYYY.)

## Product

- **Gathering, Dungeons and Raid are sections of their own in the addon, and Plan is gone** (01/01/2027, Zach: "Most people attitrbute farming to dungeons and gathering to profs.", "Raid should also be there as well, no?", and on Plan "it feels almost... not worth it?", then "Build it" to the mockup; in the test build, goes out with 2.1 once
  Zach has tried it). Crafting, Gathering (farm routes, in this zone), Dungeons (best gold with a group or alone, your runs), Raid, Prices, Buy & sell, Gold. Plan's job is on the opening screen: under each name the best it has at your auction house, as a number and two words (what it's of was under it for an hour: "Feels like it's cluttered with it"; now the line at the bottom says it while your mouse is on the section), all of it in the middle of the panel (Zach: "a lot of negative space above it"); along the bottom what's ready for you, most gold first (right-click hides one for
  today), or Start here, or "Pick your auction house". A route and a dungeon are never in one list any more; the best ones are still compared on the opening screen. Every section stays at most two clicks deep. Searching "plan" or "farm" still finds the right page. Replaces Plan and Farm in the entry below.
- **Six sections in the addon's window, and it opens on all of them** (01/01/2027, Zach: "Build out the Fan with Bar so i can test it", then "I think we need to condense our menus in the addon. Less to click through, more obvious options?" and "Go ahead and build it" to the mockup; in the test build, goes out with 2.1 once
  Zach has tried it). Plan, Crafting, Farm, Prices, Buy & sell, Gold: each a slanted picture with its pages' names, the same names as a strip on every page, and the window folds into a bar. 11 pages instead of 26, nothing lost: a page that was a tab of its own is a pick at the right of its tab (Herbs, Ore, Dungeons, Alone on Farm;
  Cooldowns on Crafts; Moved most and Watching on Market), so anything is two clicks away at the most. Farm is one list: routes, dungeons and solo farms by gold an hour, only what your level and skills can do. Buy & sell has to buy, to sell and up now side by side; its buttons open the auction house tabs and never buy, post or cancel by themselves. Search finds every page, by its old name too. Replaces the sidebar below ("2.0 is one window").
- **A craft stays in the site's list even when one of its materials can't be bought** (01/01/2027, Zach: "We should probably just continue to show recipes even if an item can't be bought.", after Persuader was missing for a Blacksmith with 300): what binds when picked up (Skin of Shadow, Demonic Rune; `bound` in `data/recipe_fixes.json`) is named
  on the row and left out of the cost, never counted at a vendor price no vendor asks. "Everything" has every recipe, the ones that can't be worked out right now last. **They show everywhere with a footnote** ("also needs 2 Skin of Shadow"; Zach: "ensure the recipes will still show, but we can just add a footnote"): Plan, Craft vs buy, Leveling (after the rest), Recipes to hunt and the addon's crafts.
  Only the one headline craft with no room for the footnote (the bot's picture, the addon's Plan card, the market videos) is always one you can buy everything for.
- **Undermine Reals is an addon of its own, called Real Quick** (01/01/2027, Zach: "Create a fork project for the addon similar to Cultivate", "I like 5 with 4", then "Separate, build it and we can release it with 2.1", and "Real Quick" for the name: at least seven others are called some kind of "Undermine Reals Tracker"): Margin Tools: Real Quick, needs Margin Tools. Its page title keeps "Undermine Reals Planner" for searches, and it opens with `/margin reals`. It opens on the road to your item: pick it and when you
  want it, and it lists the runs that get you there in the least time, each dungeon once a day. The small window has today's runs and folds to a line. Times are your own (from two full clears), then other players' real ones, then Margin's estimate, said as "about"; a dungeon nobody has timed is listed, never
  planned. The game has no list of bosses you've had: a boss counts when it dies and Reals come in, a click sets it right, and Reals nobody can be found for count for the dungeon. What it learns (a boss giving another number) it believes the second time. What a crate is worth is only what yours held, from three on.
  **Minimal or In depth** (01/01/2027, Zach: "We need to have a "Minimal" mode for Real Quick, and then an in depth mode where they can track the item", then "The list" over a thin bar): Minimal is one small window with how many you have and which bosses are left, never an item, a time or a plan; in a
  dungeon only that dungeon. **What you've finished gets a green check**, dungeon and boss, here and in depth, and stays where it was (Zach: "some very deliberate and obvious way to show you've finished one"; at first finished dungeons left the list, and a missing one only made people ask). Asked once, kept for all your characters, switched by the word beside the x. Its rows keep their order all day, so nothing moves under the mouse.
  Coins beside the bosses, for what's still to get, and a band for the whole dungeon sit in Margin's own dungeon tracker (`MarginRun.notes` and `bands`, for any addon). Nothing is uploaded; it has its own saved file. The card after a dungeon says it too: a green check and "All 7 Reals", or how many and who wasn't looted (Zach: "be sure to show that all Reals have been gotten somehow").
  **Its windows are a size bigger than Margin's** (01/01/2027, Zach: "Real Quick window is pretty small on 1440p."): a quarter bigger, the two small ones 15%, on top of the size in Margin's settings, and each can be dragged bigger or smaller by its bottom right corner.
- **How many to craft** (12/29/2026, Zach: "Need to be able to increase craft qty here AND on the shopping list window.", then "Build it" to the mockup; after 2.0.9). A minus, a number to type over and a plus on a craft's page (materials, cost and what you
  make are for all of them; the big number stays for one) and on each craft on the Shopping list, where what's left to buy follows by exactly what that craft takes: the raid page's and other crafts' share stays, and a material you took off, or that a
  pasted list left out, isn't put back. At one, the minus is an x that takes it off (clicking down fast stops at one). A craft somebody asked for keeps its number. A recipe Margin doesn't know has no number to change, rather than a wrong list. **What you've made takes its own materials off the list** ("Fix it"); a craft counts as made
  when it shows up in your bags, so one that comes back unsold counts too, as "To craft" already did.
- **Skinning is a third pick in Gathering** (12/29/2026, Zach: "We need to add skinning.", then "Build it" to the mockup, skins sent in uploads included; goes out with the entry below). Herbs, Ore, Skins, All. Where to skin, best gold per hour
  first, with the beasts, their levels and the skill; the zone's map comes closer, and one beast's skin and own drops are shown apart. The pace (about 90 beasts an hour) is an estimate and says so; **after 20 skins in a ground it goes by your own**.
  Estimates are whole gold. Hunting grounds never show up for someone without Skinning unless they pick Skins. **Skins go in uploads like herb spots**: where, which beast, its level and what it gave, nothing about who; "Share with Margin" and
  `/margin nodes off` stop both. They count only right after your Skinning cast, never in a dungeon. One player
  alone changes nothing: a beast's gives, or a new place, count once two players skinned it (a new beast from 20 skins: Mount Hyjal has no ground until then), at most 60 skins a beast from each.
  **On the website too** (Zach: "On the website as well?", "Yep.", then "Build it"): Skins beside Herbs and Ore, live with the addon version that has skinning, because "Copy the route" needs it. In Plan only for someone who ticked
  Skinning, only beasts up to two levels above theirs. **A drop counts at the auction house's price only as far as a day's sales go**, the rest at what a vendor pays, on the site and in the addon alike: one grey tooth listed at 2g made Mulgore read 9g
  an hour. An item Margin counts no sales of is vendor price only. **A price 8 times what the item usually goes for (on the site: at 3 or more
  other houses) counts as what it usually goes for** (01/01/2027: every Scorpid Stinger on Horde PvP went up for 2g, 40 copper the day before, and a level 5 zone read 82g an hour).
- **Your auctions' own times, what crafts really brought, price moves by kind** (12/29/2026, Zach: "Build all three" to the mockups; goes out after the thirteen ideas below). All three use what you do yourself, never a guess, and stay on
  your PC (no upload, code or share). **Auctions**: how long each has been up beside how long yours usually take; gold words only when it's worth a look (past twice your usual time, or most of the last six came back), undercut first. Canceling
  isn't "came back". Under it "How they do for you, last 30 days" takes the place of "Sold lately", which stays until something has sold. **A craft's page**: today's prices beside what you really paid (your newest purchases, from the gold
  ledger), and the headline goes by what you paid; a material you never bought counts at today's price and says so; a loss is said in red. "Made and sold" counts only what you made, with what its materials cost when you made it. **Price moves**
  opens on All, with herbs, ore, cloth, leather and enchanting materials beside it, one white number each (never red or green), the same on Gathering's picks. Only raw materials count: bars aren't ore, Mooncloth isn't cloth.
- **Farming a dungeon alone** (12/29/2026, Zach: "adjust our dungeon tracker to also track gold farm style clears", "it's not just ZF that can be solo farmed", then "Build them" to the mockups; after 2.0.9). Alone, the tracker
  switches by itself; with anyone else it's the tracker as it was, and "Full clear" switches back, remembered per dungeon. Nobody is told a route: "usual" is what you did on your own last runs there, so any farm fits. Gold per hour always
  has the reset and the walk back in (five minutes of it at most) and never more than five runs an hour, the game's own limit on fresh copies (if someone gets more, the limit isn't mentioned again). Outside it stays: how the run
  went, Reset the dungeon (one click, never by itself), the wait for the next copy, and the session's card 15 minutes after the last run, never in a fight. In Your runs a session is one line. The Solo farms page has only what players
  really made, from 3 runs by 2 players on, each player once, a lucky drop held back, by class too; before that it says there are no runs yet, never an estimate. Group clears and farm runs never mix. **A group that's somewhere else is alone too** (12/30/2026): after a minute with nobody from it inside, the farm view opens; it goes when
  someone comes in. Where the game doesn't say where they are, it stays a group's run. **One you open yourself stays** (12/30/2026, a tester in Quiet mode): `/margin tracker` or Small window keeps it up for the whole session, also in Quiet
  mode or with the tracker off: after dying, a /reload and outside, until the x. It still never opens by itself there.
- **Thirteen ideas from other addons and sites, made ours** (12/29/2026, Zach: "turn this into the absolute best choice", then "Build them in the order you think is best, down the line."; mockups with every button explained first; after 2.0.9).
  What each must keep doing: **Your bags** gives everything you carry one answer (Sell, Disenchant, Vendor, Keep). A vendor click sells whole stacks, so nothing goes there that's soulbound, blue or better, used up or worn as a tool, stocked
  by vendors, priced only roughly, or in a stack your list needs part of; 12 stacks a click, so it can all be bought back. **Back up again**: Cancel, "Take them" at the mailbox (only what came back), and it's first on Sell. **Next up** on Home:
  most gold first, never a pop-up. **Level up**: the cheapest way to 300, five points at a time, only with what's really for sale in those numbers; a step you've bought for stays, whatever prices do; the two buttons put things on the
  shopping list and buy nothing. **Watching**: a price of your own per item, said on the Scan bar and once at login, never a pop-up. **Item page**: what you bought and sold of it, on the chart; it stays on your PC. **A recipe's tooltip** says what it costs to
  make, what you get and after how many crafts it has paid for itself (12/30/2026, an idea from Discord, Zach: "Same length" over a line each or only with Shift); every material and which of your characters could learn it under Shift, with a switch of its own. **Waylaid Crates**: the cheapest way to fill each, "make" only when one of your characters can. **Prices' age, and Reload** only with the Windows app, over 2
  hours old, never in a fight, not twice for the same prices. **Your runs** and the tracker's card have the dungeon's picture. **Market** opens on the list (Zach, 12/29/2026: "default to List prices instead of map"); the map (size: gold traded a day; gold: up, blue: down; never red and green) is a click away and stays once picked. Both go by gold traded a day ("Sort by gold": by how many sell it opened on six kinds of ammo), without what sells under 5 a day.
  **A goal** in Gold is a name and an amount; every character's gold counts once you've played it, and Hide takes the tab away.
- **Gear prices by version, flips from your own scan, your crafts first** (12/29/2026, Zach: "Two lists and Yours on top. Those look best."; after 2.0.9). "Potent Belt of the Tiger" and "of the Bear" are two things
  with two prices: tooltip, Sell, your auctions and the disenchant queue each go by the piece's own version, never by the belt. A version needs the same proof as any item (a day of prices, two listed) or it has no
  price. Flips come from your last scan, "Sells every day" on top and "Sells less often" under it; the price file's own stay while they're still there, and stand alone (with their age) without a scan. Best crafts opens
  with what your own characters can make, by profit and how many sell (sales count up to 10 a day, so a 1-silver bolt that sells by the thousand doesn't lead), then the best of every profession.
- **Rare bosses in the dungeon tracker** (12/29/2026, Zach: "We need to differentiate on our dungeon tracker which bosses are rares", then "yes, build the rare bosses tracker"; after 2.0.9): under the bosses with the game's own silver dragon, grey until you've seen one, then
  "here", checked off when killed. They never count toward "4 of 6" or a clear. A rare is a boss that isn't there on every run, not every silver dragon: VanCleef, Timmy, Zigris, Lord Roccor, Loregrain and Stilgiss always stand there and are ordinary bosses. Scarlet Monastery's three (one spot, Graveyard only) show once
  seen. Most have no entry in the game's boss list. Told by the rare mark, level and mana (see "Who a creature is" below); where several fit, the row shows the name the game gives, and one that could be an ordinary boss (Bannok, Ghok) stays grey. Nothing new is saved or sent.
- **Your ledger on the website is "The climb"** (12/29/2026, Zach: "Take that back, the climb is better", over four rows with a bar a day): one line of how far ahead the auction house has put you, today, 7 days, 30 days or since you started;
  point at any day. In Prices, and only for someone whose Windows app sends it: no tab, no search result, nothing for search engines otherwise. No account ("ideally I'd like to avoid that"): it goes with the app's own connection, at most once an hour while you play. Gold is what came in, blue what went out;
  red and green bars are the addon's. Every stretch ends on the last day played, so numbers, line and items speak of the same days.
- **Today's AH Ledger in Gold** (12/28/2026, Zach: "exactly what you've spent on the AH today and what you've earned from the AH", "Side by side looks best", then "One bar, but stylize it a bit"; after 2.0.9):
  earned against spent in one bar of Margin's arrows, the side that's ahead pushing into the other; sold and bought under it, one line an item, deposits and fees included. The numbers are always the gold that really moved. A sale counts
  when its gold is taken from the mail; until then it's "on its way, not counted yet". Today only, on purpose: week, month and lifetime are for the website ("too cluttered in the addon").
- **Three of the site's ideas in the addon** (12/28/2026, Zach: "Whatever features we add here, we should attempt to also bring into the addon, but still keeping the addon functional and not
  overwhelming", then "Beside the list but make it more obvious something is missing", and for the route card "Similar to how we have the dungeon artwork, yes"; after 2.0.9). **Raid**: your bag
  beside the list, a place for everything ticked: red with "need 3" and grey until you have it all, the bright part is the share you have, full colour with a check when packed. **Dungeons**: "how
  long have you got" (30 min, 1 hour, 2 hours, Any) beside the tabs, remembered; what pays the most *in that time* on top (twice a short one can beat once a long one), then what else fits, then
  what's worth a few minutes more. Only dungeons within two levels of yours, as on the site; Any is the list as it was. **Gathering**: with Herbalism or Mining the list is what your skill can
  farm, and "Next up" is the closest route that pays better than all of those, with the points to go, its zone's map behind it. Without either skill the page is as it was. Not brought over:
  Call tomorrow, pulling the day back, Plan's big pictures.
- **The Windows app keeps the site up to date, if you turn it on** (12/28/2026, Zach: "Why does my own website say I last synced 7 days ago when I have the companion app?", then "Build
  it"; app 0.2.4): the app only ever talked to the upload service, so the site showed what that browser had read itself, old professions included. "Keep margintools.app up to date" in the app's
  Settings puts professions, level, class and auction house (nothing else, no name, no gold) on the Worker under a random number and opens the site with it (`#app=`, out of the address at once).
  A browser can only read; the secret stays in the app. "Copy link" is for another browser or a phone. Off deletes it, and so do 90 days without playing. Off by default. A browser that isn't
  connected says "This browser last synced", so nobody takes it for the app's time. Costs one KV write when something changed, or once an hour.
- **Margin Certified crafters** (12/27/2026, Zach: "Crafters that have consistently crafted items for players and haven't scammed", "Mock it up", then "1 Seal"): the badge is a gold
  seal with a check beside the name. It goes by finished trades that both players' addons saw, never star ratings or comments: the one who got the items is asked once, "Was everything as
  agreed?". Nobody is ever listed as a scammer: a crafter with problems only loses the badge, and nobody else sees why. "Goes by past crafts. It's not a guarantee." is always said with it.
  First part, in the addon only, nothing uploaded: your own record, the question, "made 2 for you" when you ask. The badge comes after (your name shown only if you choose to); starting numbers:
  25 crafts, 10 different players, 3 weeks, 95% finished. Crafts sent by mail aren't seen yet, so no share of finished ones is shown until they are.
- **Cooldowns on other WoW accounts** (12/25/2026, Zach: "IE: mooncloth on a character from a different sub", then "Build it with the ability to rename
  accounts, draw it separately as well instead of bundling"): the Windows app reads every account's saved file on the PC and writes their cooldowns into the
  addon's `Accounts.lua`. From 2.0.5 the zip ships it empty and the app (0.2.0) only rewrites what's in it: the game loads only files that were
  there when it started, so a file the app made later was never read, even after /reload (2.0.4, a tester's two clients). With one account it lists only that one. This account's own
  characters always come from its own data. Other accounts are never counted in with this one: Your crafts lists them under their own line ("Account 2 ·
  saved today, 2:41 PM", Rename), Plan's row gives them their own cells. Numbered as the app numbers them; a name is typed over the line and kept by the account's id, because the numbers can move. Settings >
  Professions "Cooldowns from other accounts" turns it off. As fresh as that account's last save (logout, /reload).
  Accounts are told apart by a made-up id in each one's saved data (`gold.acctId`, copied by app 0.2.1; 12/26/2026): the game gives only a first name and no
  realm ("Suln-"), so the same first name on both accounts hid the other one. `/margin cd check` says which step is missing.
- **Playing with a controller** (12/23/2026, Zach: "Are our buttons pressable with a controller?", "I think a tester does though"): out since 2.0.4, still waits
  for a tester. `MarginController.lua` signs the main window, Sell, Buy, Auctions, Disenchant and Cooldowns up with Forever's own Gamepad mode and ConsolePort:
  D-pad moves, A presses, B closes (at the auction house: the house), X skips a row, lists scroll at their ends, left and right move sliders. Never in a
  fight: all windows are signed off as one starts, or they'd keep the D-pad. It does nothing with a mouse and keyboard. Read from the game's code, not tried.
- **What testers post is collected on Monday mornings** (12/30/2026, Zach: "read and create a list of issues", "Do it once a week. Every Monday morning."; changes "it never reads messages" below for this one thing):
  what the Testers role posts in #general-testing and #mockups, and from 01/04/2027 every post in #ideas and #bug-reports ("I think it's reasonable to have the bot able to read the ideas and bug reports threads"), only by `tools/tester_notes.py`; the commands still never see a message. The list is a private sheet in Zach's Drive, never in this public repository, and nothing goes through GitHub unlocked:
  no names or words in a log. Claude sorts it; Zach's own Status and notes in it are left alone. People were told in all three places (`NOTICE` there): what happens has to stay what that says. When the bot answers a post, it tags who
  started it and nobody else.
- **The bot also has /movers and /dungeon, and posts the week's records** (12/23/2026, Zach: "Have the bot populate the biggest movers as well", "Dungeon as
  well. Weekly leaderboard post on Monday nights would be great too", then "Turn them on"): pictures drawn each hour (`tools/bot_lists.py`), in /best's look. The
  records go in #dungeon-runs on Mondays at 8 PM Pacific, the night before the boards start over; only names people chose to show. No post in a week without runs.
- **The bot's picture is the logo alone, see-through and as big as Discord's circle allows** (12/29/2026, Zach: "Seems very small", then "Go transparent" over a larger one on navy): `design/bot-logo.png`. On light Discord
  the gold is pale; that was known. The server's icon is the same one ("Make the server icon match."). The app's own icon and the site's icons stay on navy.
- **The Margin bot on Discord** (12/23/2026, Zach: "create our own Margin bot for the server", "Let's build out the bot"): called Margin.
  Prices, today's best, release posts and the Users role; it never reads messages (but for the testers' notes, above). Separate from the uploads Worker so neither breaks the other.
- **The bot's /price is a table, without percentages** (12/23/2026, Zach: "Go with the 4, the table, but clean up the image itself"): one flat panel, coins
  lined up, the cheapest framed in gold; above it the name, the cheapest price and where, and one small line only when that's 10% or more off its usual price.
- **The bot's /best is one drawn 2x2 picture** (12/23/2026, Zach: "Best option 5 for sure"): in the look of the addon's home cards, drawn each hour
  for every auction house (`tools/best_pictures.py`), with a button to Margin. No picture for the current prices: the bot answers in words.
- **Bugs go to Margin's Discord** (12/23/2026, Zach: "maybe a Discord would be easier to manage", "Build it"): "Report a bug" on the site, in the app and in the
  addon all lead to margintools.app/discord, not GitHub. The addon's window adds a summary to paste: never a character name or gold.
- **Your big drops in the Windows app** (12/23/2026, Zach: "Just mine/the user", "2 Beside Today"; app 0.1.8 with the next addon): Looted, a tab
  beside Today, there only when there's something: every epic you loot, and BoE gear, bags and recipes worth 10g or more, the last 7 days.
  Never anyone else's drops, never uploaded. It fills when the game saves (/reload, logout, exit), so it can't be live.
- **2.0 is one window** (12/21/2026, Zach's mockups; released 12/22/2026): a sidebar with the site's sections in the
  site's order, then "Yours" (Shopping list, Auctions, Gold), with Settings as a page inside it. It always opens on Home.
- **A route run shows little** (12/21/2026, Zach: "our own UI for the path may also be a little too cluttered", then "Yes" to the mockup): a
  thin line that fades behind you, the next stop, distance and herb; everything else in one Options menu; right-click the arrow skips.
  What it learns from your runs (empty stops, ways round) stays on your PC.
- **Back in 2.0** (12/21/2026, Zach): one Back beside the name, to the page you were on before (its tab and place in the list
  kept), hidden when there's none; opening the window starts fresh. The market and Change moved to the right of the header:
  it's rarely touched. A bracket from the picked section to its page was mocked up and dropped ("not adding anything of worth").
- **2.0's refining round** (12/21/2026, Zach: "All mockups look good"): each character remembers its own auction house. A
  flip always says how many it's for and what they cost in all, because its profit is for all of them; crafts say how many
  sell a day, because that's half of their order. Search is in the header of every page (Plan has its big one). Cooldowns
  and the shopping list's crafts share one tab, "Your crafts". Leaderboards shows the three records side by side. Settings'
  switches are navy with a gold knob, its rows as roomy as each page allows.
- **The companion app updates with one click** (12/23/2026, Zach: "they can just click 'Update'"; from 0.1.8; replaces "only tells you"): when it
  starts and a newer version is out, it asks once, Update or Later; hidden by the clock, its window opens for that once per version, never
  while the game runs. Nothing is downloaded before the click. Only from its own GitHub releases, only if the zip matches `sha256` in
  margintools.app/app.json, and the old version goes back if the new one doesn't start. No `sha256`: only a link. Every build carries the logo (Zach).
  Its own public repository under GPL-3.0 (12/21/2026), so it can be signed for free by SignPath Foundation (Zach: "Whatever is
  free"): their name shows as the publisher, never Zach's.
- **The login chat line speaks only when useful** (12/21/2026, Zach: "Only when useful"; from 2.0): one line, at most two things to act on
  (gold in the mail, a cooldown, old prices, undercuts), each once a day per character. Replaces "today's best" and the old-price lines.
- **The app's page is margintools.app/client** (12/21/2026, Zach: ".app/app" felt weird, "Maybe /client?"). /app forwards there for good:
  app 0.1.7 and shared links open it.
- **Raid is in 2.0** (12/21/2026, Zach approved the mockup): the site's raid lists with what you have taken off, onto the
  shopping list. "None listed" (your market), "none anywhere" (no market) and "can't be traded" are three different things and
  must read that way (Zach).
- **The bank bar** (12/21/2026, Zach picked the slim bar of five mockups: "I don't want to be intrusive"): a slim bar
  under the bank with at most two lines, "Your list needs N items from here" [Take out] and "N items worth selling"
  (a gold or more a stack, not on the list or Never) [Show]; each line only when it has something, no bar otherwise.
  The game moves one item per click (tested at the bank: several at once didn't move), so each Take out moves one
  stack, or the part of one the list needs. No "Put away" for now. Its own switch in Settings > Features (Bank bar).
  Forever's bank is tabs (bags 6 to 14); -1 is the keyring there, not the bank.
- **Settings can be per character; data never is** (12/18/2026): one line at the top of Settings, "Settings for: All
  characters / Only <name>". Everyone starts on All characters. Only the keys in `MarginUI.SETTINGS` (the switches,
  Features, home tiles, what counts for gold per hour) go per character; prices, routes, runs, nodes, the ledger,
  shopping lists, the theme, window size and places, Share with Margin and the leaderboard name stay shared. A
  character's own set starts as a copy of the shared one and is kept when it goes back to All characters. Nothing is
  swapped back at logout (gold.settingsOwner says whose are in place), so a crash can't mix two characters' settings.
- **Share codes** (12/18/2026): Settings > Share. A shopping list is the same `MARGIN1;` code the site makes. Settings
  are `MARGINSET1;` plus the `MarginUI.SETTINGS` keys only, checked on the way in (known keys, right kind, a checksum),
  so a code can't carry or change gold, names, the ledger or anything else. Reading a code shows what it would change;
  nothing changes until the button; "Undo import" stays until logout. A list adds and never removes. Either code can be
  pasted into the home window's search box. The code is shown selected: addons can't copy (Ctrl+C).
- **In the game's own menus** (12/18/2026): Options > AddOns has a Margin Tools page with one button that opens
  Margin's settings (never a second copy of them), and the addon drawer by the minimap has an entry that does exactly
  what the minimap button does (`MarginMinimap.click`).
- **Every part of Margin can be turned off** (12/18/2026, Zach: "like EllesmereUI"): Settings > Features has one
  switch per part (Auction house, Crafting, Cooldowns, Gathering, Gold per hour, Dungeons, Disenchanting, Gold ledger,
  Price moves, Sticky note). Off means gone: windows, home sections, buttons, tooltip lines, minimap menu entries,
  search results and commands, and its event handlers do no work. Saved data stays; turning one back on offers a
  reload. Each part's own page keeps its finer switches. Start here's Gather/Craft/Trade picks set these too, and
  only undo what they turned off themselves.
- **Dungeon leaderboards, for fun** (12/18/2026): fastest clear, gold per hour and gold in one run, per dungeon,
  this week (from Tuesday 16:00 UTC, 8 AM Pacific) and all-time. Full clears only, each player's best once, impossible
  runs left out (under 3 minutes, under 40% of the median clear, over 8x the median value). Runs come from files
  players could edit, so a prize (the weekly competition, parties only) needs
  proof beyond the boards. Names are opt-in ("Show me on the leaderboards" plus a name,
  sent as gold.board in uploads) and go through the name rules; everyone else is "A Margin player". Site: Dungeons >
  Leaderboards opens on All dungeons (each dungeon's record holders), a dungeon picker for its three boards; your own
  rows are marked from this device's runs (kept in the browser, never sent). Addon: an opened dungeon shows this
  week's leaders and your rank. Every upload counts: files, auto sync and, from 1.9.2 (12/20/2026, Zach: "Dungeons need to be brought in with every upload"), upload codes too (r= runs, b= board name).

- **The addon stands on its own** (12/18/2026, after a TikTok comment that it only made sense next to the site): a
  new player never needs margintools.app to use Margin. The home window has Start here (once, until Got it; the
  "What do you do for gold?" question lives in it, and a first login opens the home window instead of a pop-up),
  Moving today, an item search over every priced item with its price card, and the best dungeons and every farm route
  as lists in the window. Empty sections say how they fill. The site is the deeper view, not a requirement.

- **One kind of player isn't the target: all of them** (12/09/2026). A first-time player, a crafter and a serious
  flipper should all get it out of the box. Accuracy, speed and cleanliness win any tie.
- **No nudges or pop-ups where they can be avoided** (12/2026). The "route here" zone nudge was dropped for this.
- **The weekly competition is a popup on the site** (12/19/2026), Zach's own exception to the rule above: on a visit
  until it's closed, then not again for that competition. The addon's notice stays one line with an x. The gold prize is
  for Horde PvP parties for now, always worded as temporary (he can only trade his own side); the leaderboards are open to everyone.
- **Party runs show everyone's full name** (12/20/2026, Zach), also party members without the addon, like Raider.IO: they
  took part in a run someone put up for the boards. The rules say so. Someone who has the addon and left "Show me on
  the leaderboards" off is listed by class only, because that's what the switch says. Solo boards are unchanged.
- **Ask once, never nag** (12/08/2026). The welcome picker ("what do you do for gold") shows once to everyone; it only
  undoes what it turned off itself, and picking nothing changes nothing.
- **The auction house is on for everyone** (12/19/2026): "What you do" never turns its windows off, whatever is picked
  (Trade only picks its home tiles). Off only by hand in Settings. The Dungeon tracker neither (12/30/2026): it went off without Gather, whose card says "Herb and ore routes". What a pick turned off comes back once, at login.
- **Ask before tracking** (12/02/2026). Gold per hour starts with Start / Not now / Never, not on its own.
- **Free, no paywall** (from the start). Margin is a passion project for the community. The addon is GPL-3.0.
- **The ledger never leaves your PC unless you turn that on** (12/04/2026; the switch 12/29/2026). Gold changes per character are kept 30 days. Only "Add my auction house gold to it" in the Windows app, off until you turn it on, sends a part of
  it for Your ledger: the auction house's day totals of the whole account and its top items, never a character or any other gold.
- **Your auction sales go up with upload codes, on by default** (12/10/2026, was "ask first", 12/09). Only item,
  quantity, price and time from collected "Auction successful" mail: no names, no gold totals, nothing from the ledger.
  Covered by Share with Margin (on by default, its hint says so; off stops it). Zach: accurate prices need real sales,
  as other tools use mail data. They only correct the hourly snapshot sales counts (which stay the main source), never
  replace them, and a few reports can't move an item's number on their own.

- **One clock for the party** (12/20/2026): from the first member's zone-in to the last boss, server time, never paused;
  a dungeon copy keeps its first zone-in however long anyone waits outside. One member's upload is enough; when several
  upload, the slowest time counts. A party shows once Blizzard's own data knows all five names with those classes.
  Parties and guilds have the fastest clear only: an uploader knows just their own gold.
- **The competition's line in the addon** (12/20/2026): one line under the search while it runs, gone with its x. On a
  screen without room, Moving today steps aside for it, never a section.

- **Entering the competition** (12/20/2026): a full party of five, at least two on Margin Tools with names on, and their
  two uploads agree. That's the proof; no video is asked for.
- **The realistic look, a starting point** (12/29/2026, Zach: "move away slightly from the 'cartoony-AI' editing", then on the Self-Found video "New style looks pretty good" and "We'll probably keep adjusting depending on the style of video, but that was a good place to start"): a real 3D table with metal coins, firelight, the
  game's art as framed paintings. Coins and bars make a sound at three or four moments, not each time one lands ("seeming to happen a LOT"). How: "The realistic look" in the video tools' `BUILDING.md`.
- **News videos are faceless** (12/22/2026, Zach: "The front facing news videos didn't do well"): voiceover, with art, icons and numbers
  filling the middle of the screen. Same charcoal and gold look, Suln header and end card.
- **News videos are Suln's, features are Margin's** (12/20/2026): news (the Hardcore
  release date too; red is only the Hardcore colour, a Hardcore gold guide isn't news) has the Suln logo and "WoW: Forever
  News" on top; Margin Tools is in the footer and on the arrow end card, with "made by Suln." under it.
- **Which branding a video gets** (12/28/2026, Zach: "anything that is strictly related to gold/hr or maximizing profits and/or utilizing a feature of ours should be Margin branded. Everything else is
  Suln x Margin."): Margin alone for gold per hour, profits and anything that shows a feature; the two joined arrows, Suln's into Margin's, on the header, cover and end card for the rest (game tips, guides,
  secrets, Hardcore, news). The colours stay as they are: navy, news charcoal, Hardcore red. In the builder: `BRAND = 'sxm'` in the video's file.
- **Suln and Margin slot into each other in news videos** (12/23/2026, Zach: "Something to show that the brand is me, and the tool is Margin", then "2 Side by side"):
  the header is two joined arrows, Suln's into Margin's, the size of the cards under them, without "The news" and "The tool"; the end card joins the same two. Replaces
  the Suln header and "made by Suln." above. Features stay Margin's.

## Names and wording

- **European houses are named like the US ones, with EU in front** (12/23/2026, Zach: "just list them as they match with US servers. EU PVP, EU Normal, etc."):
  "Horde · EU PvP" in lists and titles, under the same Alliance, Horde and Blackwater headings, after the US ones. US names stay as they are.
- **No "Market" in the names** (12/23/2026, Zach: "It can be dropped everywhere", "it's just Horde - PVP, Normal, RPPVP, RP"): "Horde · PvP" in lists and titles,
  "Horde PvP" in a sentence. The Market tab and "market price" stay: they mean something else.
- **Markets go by ruleset** (12/21/2026, Zach: "it will make explaining markets much easier"; replaces Gold, Silver, Copper
  and Iron Market): PvP Market, Normal Market, RP Market, RP PvP Market, one of each for Alliance, Horde and Blackwater.
  Forever players pick a ruleset, not a server, so everyone knows theirs. Pickers just say PvP, Normal, RP, RP PvP.
  Checked in game with Horde characters: PvP 113, Normal 114, RP 120; RP PvP (124) is the one left. Alliance
  (110/111/119/123) and Blackwater (116/117/121/125) follow Blizzard's numbering, not checked in game yet.
- **`/margin` only, never `/mt`** (12/03/2026). `/mt` is the game's main tank command. 1.4.1 shipped with it; 1.4.2
  removed it.
- **The addon is Margin Tools** (12/02/2026), file `MarginTools-<version>.zip`, CurseForge slug `margintools`. The site
  is margintools.app (chosen over margin.gold); suln.live forwards to it.
- **Dates as MM/DD/YYYY, worded plainly** (12/08/2026): "Last scanned 12/07/2026 · 13 nodes · 8 runs".
- **Market report headlines** (12/19/2026): a drop is "___ JUST GOT CHEAPER" in gold, never "sliding" (or
  "slipping"); "THE GREAT ___ CRASH" stays for a 30%+ median drop; rises stay "climbing" / "surging". The group
  posted the night before is skipped (`--skip-title` with yesterday's Drive file name).
- **Plain symbols only in the addon** (12/04/2026). Some characters (~, ›) are missing from the game fonts: "ABOUT"
  and ">" were used instead.

## Look

- **Five sizes of text in the addon, and every window its own size** (01/01/2027, Zach: "make sure text size is consistent. It feels much smaller on the Gold panel and some other panels than it does on Buy & Sell", and "Resizing the route runner resizes the entire Margin window. Needs to be unique."; in the test build, goes out
  with the window below). 24 a page's name, 18 its number, 15 a heading, 13 everything you read, 12 what's beside it and the words on buttons; nothing smaller, guarded by `test_looks.lua`. The auction house tabs and Disenchant got a little wider for it; the gold window with the route in it, the week, runs, the paste, upload and profession windows are
  a fifth bigger instead (`COMPACT` in MarginGold.lua: their layouts hold text of 10 and 11). Dragging a window's corner changes only that window; the slider in Settings still makes all of them bigger or smaller, and "Reset positions" gives them all one size again. Buttons stand on the lowest line of their page's heading; on the opening screen the
  names sit a little under the middle (Zach asked for an honest answer: "You do not need to agree.").
- **Hiding the route's window hides its arrow and its lines on both maps too** (01/01/2027, Zach: "Hiding a route doesn't remove the arrow."). The route itself goes on; its page says "Show route" then. No circle behind the arrow ("There's also not supposed to be any circle around the arrow."): it has its own dark edge.
- **The dungeon tracker, tidied, and a band that says you're done with Reals** (01/01/2027, Zach: "I think there's some cleaning up we can do here as well. I'm all done with Reals for the day too, and there's no indication for it.", "I like the gold below, but the line feels odd", then "Fading lines." of six; in the test build). Top to bottom: the time, a band for Reals, the bosses, the loot, the gold,
  with thin lines that fade out to the right between them. The band counts this dungeon's Reals and turns green when you have them all, because the grey coins that stood there said nothing to him: **a coin beside a boss is now always one still to get**. Killed is a green check at the right, no dots in front of names, no box round the loot, and nothing worth nothing in it. "Start over" is at the bottom: beside
  "Time" it looked like a label. The small size has no loot, so both numbers are at its top. "Raw gold looted" and "Items" became "18s 32c in items" beside the total. **Item names have one set width** (Zach, in game: "Maybe we have a max width on item names?"), how many there are stays beside them, and what a vendor pays is a grey price: the word "vendor" took the names' room. Any addon can put its word on that band (`MarginRun.bands`).
- **The logo goes with the theme** (01/01/2027, Zach: "Have the Margin logo match the theme being used.", "So if it's graphite it's the dim version."): gold on navy, a dim grey in Graphite, in every window and on the minimap button (`MarginUI.logo`). The game's own AddOns list keeps the gold one: it can't follow a theme. **"All" in the row of sections has the world map behind it**, from the game's own files, as dim as the sections' pictures (Zach: "it doesn't look good with our icon behind it. Use the world map.").
- **A page's buttons have one spot, and a list's button is on its row** (01/01/2027, Zach: "Could button placement be better?", then "Go with 2, but I think on the line of the item it'll need to stand out a bit more."; in the test build, goes out with the window below). They were in five places, mostly at the bottom on top of the footer's own. Now every page starts the same
  way: its name, its number, one line, and its buttons at the right across from the name (`h.acts`, `HB.acts`). The bottom is only for the auction house, Scan and Sync. On a list the one thing you can do with a row ("Add to list", "Start route") is a button on the row under your mouse, in the solid colour of the main buttons (at the end of it): an exception to "one solid button per window", because Zach wanted it to
  stand out. A click on the row itself opens it. It never gets smaller while your mouse is on it, so a second click lands.
  **In Gathering "Start route" is up top instead, across from the zone's name** (01/01/2027, Zach: "I think option 4 is good for the button in gathering."), where every page has its buttons: it starts the route shown there, and rows your mouse only passes on the way up don't change which one that is. "Add to list" on Crafts stays on the row.
  **Small, at the end of the bar, and fastened to it** (01/01/2027, Zach: "Lots of hitching, the button still feels like it's in an awkward spot. Maybe too big?"): its list leaves it room on every row, so it covers nothing. The bar follows the mouse itself and settles on a row as you slow down; gliding from row to row, starting over at each, looked like hitching, and the button came a quarter second late. The button doesn't take the mouse: its
  row does the work when the click is inside it, or the rows under it wouldn't know you've moved on. What's big at the top still waits until you rest on a row. Two other sizes and places were drawn (Drive, "Addon sections").
- **The addon's window without boxes, and the ten changes with it** (01/01/2027, Zach: "Let's make the addon look and feel a bit better", "Mock up all ten", then "Build all ten" to the live demo; in the test build, goes out with 2.1 once Zach has tried it). No panels,
  frames or lines: the page's own picture melts in behind all of it, with a small gap under the sections (Zach), and everything stands on the page's edges. **One highlight a list**, navy with a gold point, that glides to the row you're on. Plan is the website's "one answer": the best thing fills the page, two rows of arrows under
  it ("Pays most", "Ready for you"), resting the mouse on one swaps it in, a click opens it; the cards, tiles and number panels are gone. An item's price runs across its page, side to side. Market has ten days on every row. Sell, Buy, Auctions, Disenchant and Cooldowns use the same rows: no grey, no gold frame, no NEXT tag (the bar
  says it), red name = undercut. The dungeon's picture is behind the tracker, dark enough to read on. An empty page says what to do and has one thing to start with. Rarity colours are the website's softer ones, in one place (`MarginUI.QUALITY`/`RARITY`). **On the opening screen the panel under the mouse grows** (Zach, in game: "Enlarge the hovered panel?"): up to 90 wider, its picture a little closer, the others dimmer and narrower, but only as far as their own words leave it, so no name is ever cut. **It's one even movement however fast the mouse crosses them** (Zach: "Needs to be perfectly smooth no matter what."): a frame of it only moves things, nothing is worked out, measured or cut on the way, and a redraw nobody clicked for (every 10 seconds, a name or price that came in, windows built ahead after a login) waits until the mouse stands still for 0.4 s. The row of sections on every page does the same (Zach: "Is it possible to do that here too?"). **Movement only ever catches up**: what you click is there at once, everything lands right
  when you click on, and "Animations and sounds" off means none of it. Replaces, for the addon: the panels of "Flat windows too", the cards of "Pictures on Today's best", "Plan's bottom row" and the gold frame on Sell.
- **Plan is one answer** (01/01/2027, Zach: "Something about this layout feels off", then "I like One answer a lot" of four to switch between): what pays most fills the page, its name and its
  number big on its painting, and the rest is one row of joined arrows under it. Drops with their prices are a click away on purpose. "Since your last visit" is there only for what you watch or called:
  Prices opens with the rest of it. Every page now has even sides and uses more of a wide screen (it stopped short on the right, and the picture ran on). Replaces "Plan points into a big picture".
- **Every address has a link card of its own** (12/29/2026, Zach: "all url pages on the site (Ledger, DE, etc) need embed cards", then "Put them live" to the set): the new look, one arrow with the page's name pointing at its own picture, no prices or dates in it. A pasted item shows its icon beside the words.
  A new page needs one: `tools/share_cards.py`, guarded by `tests/data/test_share_cards.py`. The testers' page has the plain one, saying nothing about itself.
- **Item names wear their rarity everywhere on the site, with a tooltip** (12/28/2026, Zach: "Tooltips need to work and item rarity colors need to be populated throughout"): names and
  icons, in rows too, where a click still does what the row does. Rarity comes from the in-game scan, then the game's own files (`data/item_quality.json`, `tools/item_quality.py`: run it
  after a big patch), then Blizzard's web data, which knows nothing added by a live update (the raid gear). An item nobody knows stays in plain text; it's never called common.
- **The site fills a big monitor** (12/28/2026, Zach at 4K: "looks... not great"): from 2100 px wide the whole page grows with the window, so 4K shows what a normal
  monitor shows, bigger, instead of a small column with half the screen empty. Up to a 1920 monitor nothing changes. How: `NEWLOOK.md`.
- **The website's new look** (12/28/2026, Zach: "start building it ... memorable, functional. Reasons to come back.", then "push it live"): made to not look like every other AI-made site. Brand navy and
  gold exactly as they were, Barlow instead of Inter on the site, calm ("It feels cartoony" ended the first tries). It never reads as an ad for the addon ("it can't feel like that"): one quiet header button and its own
  page. Pictures melt into the page, never a picture and then flat navy. A picked row is a bar with an arrow that fades in from the list, lit from above, gold only at the very tip ("1 Fades"). Everything that
  moves can be interrupted, and only position and opacity move ("no choppiness at all"). Each page has one idea of its own: Plan points into a big picture, Prices opens on your last visit and the day can be pulled
  back, Call tomorrow (kept on the device), Dungeons asks how long you've got, Gathering has the skill slider and draws the route, Raid is a bag you pack, Crafting is bars. Never the word "dearer". How it's put
  together and the rules for motion: `NEWLOOK.md`. Replaces, for the site: the header tabs as joined arrows, "Sells every day" on top of Crafting, Raid's bar and lines, and Crafting's three best crafts.
- **The site's auction house picker: US or Europe first, then every house at once** (12/23/2026, Zach: "easier to have a 2-option region selection, and then AH selection",
  "Instead of scrolling through all of them"): a panel under the header's box, Alliance, Horde and Blackwater a row each, one click picks. The same on phones. A first
  visit gets one line on every page ("Showing Horde · PvP, US. Is that yours?"), never the whole picker in the way. "Busy" and "quiet" are gone.
- **Crafting is a line a recipe, with "Sells every day" on top** (12/23/2026, Zach: "a redraft of ... the crafting page", then "Yep" to the mockup with what sells):
  one bar (profession, skill, order, search, Filters), and the three best profits that sell at least one a day, because the list's own top often sits for days. That
  strip hides when nothing sells daily or it would only repeat the list. The three big cards and the labels under names are gone: an orange number says fewer than 3
  listed, and opening the recipe says it in words. Phones: profit always in view, the search and the order inside Filters.
- **The site opens on one finished screen** (12/23/2026, Zach: "Look deeper into speed and performance on all ends"): the header and tabs show at once, the space under
  them stays empty until the first screen is done (never over 5 seconds). Before, a slower connection showed Crafting's picker, Plan's picker and half a Plan
  first, and the page jumped each time. The price files are asked for at the top of the page (`theme.js`), not when `app.js` runs, so `app.js` stays the last thing
  on the page. Crafting still draws its 50 rows at once: fewer first would be quicker, but columns would shift when the rest came (Alchemy, on a phone).
- **Dip** (12/23/2026, Zach: "Maybe "feel" to how buttons are pressed", then "1 Dip", picked from three on a page with real presses): a held button, tab or pick sinks a pixel and
  darkens, arrow and word together (`UI.dips`, on every arrow by itself). Buy and Post didn't react at all before. A thin gold line on those two fills while
  the auction house answers: it shows your click landed, it doesn't make it faster. "Animations and sounds" now plays its soft click from the start, as the
  switch says (it showed on while the sound was off); off means no sound, no line and nothing moving, only the darkening.
- **The site's raid page is slim** (12/23/2026, Zach: "How can we condense the raid page? The stacking feels jarring", then "Build it"): one bar on top (spec, raid
  length, cost, without flasks) and one line an item, its effect beside the name in grey. Phones: two short lines an item, and "Ranks" or "More" opens the full
  effect, the other ranks and Remove. The price of one shows on hover, or when opened. Farmed items say "can't be traded".
- **The site's pills are arrows too** (12/23/2026, Zach: "Should we style on the rest of the pills on the site as arrows as well?", "Just push when done"): the leaderboard
  switches, raid classes, gathering picks, market box, "Price settings", Sync and the floating shopping list button; side by side they join. Labels stay
  rounded, fields stay boxes, the small tabs under a section stay underlines. Replaces "chips stay boxes" in "Connected arrows on the site".
- **Plan's bottom row: cooldowns beside the shopping list** (12/23/2026, Zach picked "1" of three mockups): each cooldown with the icon of what it makes, one per
  kind ("2 ready" for two characters), hover for every character. With only one of the two, the zone's farm route sits beside it (if Routes is a home tile),
  else it has the whole width. Its own switch in Settings > Look, on by default: the old home screen's tile picks for these two don't count.
- **Arrows everywhere in the addon** (12/23/2026, Zach: "Inconsistent buttons. Needs the arrows"): tabs, picks (chips) and the small gold word
  buttons (Rules, Skip, Never, Clear) are arrows too, and side by side they join. The one you're on is the brighter one with white words. Only labels stay
  rounded (NEXT). Upload code and Scan now in the footer are gold and push into Sync: Zach's own exception to "one gold button per window".
  Replaces "tabs and chips stay rounded" below, for the addon.
- **Flat windows too, from 2.0 and the companion app** (12/21/2026, Zach picked "1 Flat" of three recoloured screenshots: "Too
  soft? Maybe flatten it a bit to match the buttons"): one solid navy, no glow, nothing of the game showing through, and
  panels a clear step lighter in the buttons' navy. Graphite the same in grey. Text that didn't fit gives up its least useful
  part (or a size) instead of ending in "...". Replaces the windows' light in the Lit entries below; 1.9.8 still has it.
- **Buttons side by side always slot into each other** (12/21/2026, Zach: "Keep the same styling we have on the website where the
  arrows push into each other for any buttons that are side by side", "The addon AND the videos"): the one behind has a notch
  the point in front sits in, 3 px apart. Addon (from 2.0): `MarginUI.after` / `MarginUI.before`, never anchored by hand; videos:
  `bt(..., true)` in feat.py. Windows in videos are navy, the game's own Tailoring window too.
- **Every moment in a video sounds different, and the music keeps its crackle, quietly** (12/23/2026, Zach: "Chimes all feel the same. Repetitive", "we can keep the crackle ... It just seemed
  much louder than normal"): coins, reels, a stamp, typing, paper; a chime once a video. Navy videos keep the lo-fi of the posts that did well with its crackle 4 dB lower; news music has none.
- **Videos have small sounds on their moments again** (12/23/2026, Zach: "A swoosh, a blip sound, and some chimes. Where are they in these edits?", "Not distracting but enough
  to hear"): a swoosh as scenes change, a blip on a click or a row, a chime on the number that matters, in the music's key. Made by us (`next/sfx.py`), dropped by accident on 12/19.
- **The videos' end card has the arrow buttons too** (12/21/2026, Zach: "match the outro card with the new button style,
  instead of the pills"): flat gold margintools.app, quiet CurseForge, button words in Inter. The arrow still flies in and hits,
  and the buttons slide in from the left with it, no bounce (Zach: "Keep the slide"). Quiet sounds with it: a soft
  thunk as the arrow lands, a whoosh per button, well under the voice (Zach approved the videos with them).
- **Pictures on Today's best** (12/21/2026, Zach: "Build the pictures and icons into the home cards"): in the home window now,
  not only 2.0. The four picks are soft cards: Dungeon has its loading screen, Route the middle of its zone's map (zones have
  no loading screen), Craft and Flip the item's icon as tall as the card. All four fade in from the right the same way (Zach
  picked it over small corner icons), dimmed to 70% so words read over snow. All from the game's own files.
  No picture in the game: a plain card. The price file carries the two item ids; older files find the icon by name.
- **Connected arrows on the site** (12/21/2026, Zach's idea "->>->>->", then "2"): the site has the flat arrow buttons too, and
  buttons side by side plus the six section tabs join, each point into the next one's back. The site's point is sharper
  (14 px; its buttons are taller). On phones the tabs stay one joined row, icon over name (two rows of three under 350 px),
  and the big buttons stack. Chips and the small tabs under a section stay boxes and underlines: they pick, not go. The
  keyboard's place is an underline, because the shape cuts outlines off. Replaces 1.9's outlined site buttons. Guarded by
  `tests/browser/test_arrows.py`.
- **Flat buttons, addon and app** (12/21/2026, Zach: "What if we flatten the buttons a little bit?", then "Flat"): one solid
  navy, no fade, no lit line; brighter with gold words under the mouse. The main button is one solid gold. The picked tab or chip
  is a brighter box with white words, no gold top edge. Still arrows, the same height (slimmer was offered; 20 px is
  small enough to click). The windows keep their light. Replaces the button parts of the two entries below.
- **The Lit look, addon** (12/21/2026, Zach picked "1 Lit" of four whole-window mockups; Drive "8 Mockups and tests/Buttons
  and looks"): light falls from the top on everything. Windows: a soft glow under a top edge that catches the light.
  Buttons: a lit navy panel, light text, **no outline** (replaces 1.9's light gold edge and gold text); gold words and a
  gold top edge only under the mouse. Picked tab or chip: brighter, gold top edge, white text; tabs you're not on are just
  grey words. The one main button per window: the logo's own gold, light to deep. Graphite the same in grey. Colours in
  `MarginUI.paint` only, windows in `MarginUI.lit`, images from `tools/lit_textures.py`; guarded by `test_looks.lua`.
- **Disenchant's Rules buttons are arrows too, joined** (12/22/2026, Zach: "they need the arrow styling"; from 2.0): Qualities and Better
  sold. The other picks (tabs, chips) stay rounded.
- **Calmer, and buttons are arrows, addon and app** (12/21/2026, Zach: "Something is off about the lit", then "Calmer +
  arrow into both"): the first Lit was glossy next to flat windows (too blue, a steep fade, a shadow, words low). Now a navy
  near the panels, a gentle fade, no shadow. Every button has a point at its right, like the logo's arrow
  (`MarginUI.pill(b, solid, true)`, its own Tip texture; app: `clip-path`). Tabs, chips and the NEXT tag stay rounded: they
  pick or label, they don't set something going.
- **Look is its own Settings page** (12/18/2026): theme, window size (one slider, every Margin window, 70% to 200%),
  Window positions (Reset: every window back where it started, also `/margin reset windows`), animations, home tiles.
- **Settings: groups down a sidebar** (12/18/2026), each setting's explanation under it; no settings search. The
  minimap button's right-click is a menu of Margin's windows (Home, Gold per hour, Routes, Shopping list, Disenchant,
  Sync with the site, Settings); the two "Minimap right-click" settings were removed. Shift+right-click: sticky note.
- **Price moves use white text with a sign** (12/18/2026), never red or green (green is only for profit), and a plain
  hyphen for minus (the game fonts may lack the minus sign).
- **Dungeon loading screens, option B** (12/18/2026): numbers show at once over a dimmed picture; opening a dungeon
  shows its loading screen in full, fading back as its drops come up (an answer to a click, so it isn't a load effect).
  The addon uses the game's own files (a missing file is never drawn). The site uses the same loading screens,
  taken from the game's files and cropped to the painting (no logo or frame), in site/art; credited to Blizzard under
  its fansite terms; light theme: no pictures. Zach approved the finished look 12/18/2026.
  Farm routes too (12/18/2026): in the addon each route row shows its zone's own map art (from the game files: nothing
  added to the download); on the site, the same maps, fully explored, with the zones players can map (art/dungeons.json "zones";
  tests/site/test_art.js says when a dungeon or zone has none). Today's
  best's DUNGEON column opens the best dungeons list.

- **Plan opens on today's best craft** (12/17/2026): for visitors Plan doesn't know yet (no professions set), the
  first screen is the best craft at their market (profit per craft after the house's own cut, 15% at Blackwater;
  materials, sells for, listed now) with the best flips beside it, and "Is that yours?" as one line above it. People
  with professions set get their ranked list, as before. The flip total is the same number as Plan's Flips line.
- **One signature moment, once** (12/17/2026): on the first visit the logo's arrow flies into that profit while it
  counts up. Once per device, never with reduced motion, gone if you scroll. Nothing else on the site animates on load.
- **Item pages lead with the price** (12/17/2026): big, against its normal price, then cheapest market, listed (here
  and in all), sold a day. Coins, commas, MM/DD/YYYY in the reader's own time, a search box (to `/?find=`), and a
  hover/tap label on the chart. The price is the market price (cheapest 20%), worded as such, never "lowest listing".
- **Dungeon and zone pictures behind the rows** (12/18/2026, live 12/19): the dungeon's loading screen or the zone's map,
  dim behind its row; in full for a moment when the row opens. Dark themes only. Credited to Blizzard under the table.
- **Gathering on phones: one type at a time** (12/17/2026): chips pick the type, rows on two lines. A search or a
  type picked in Show lists as before; desktop is unchanged.

- **1.9 look, "Option C", addon and site alike** (12/17/2026, replaces "solid gold pills everywhere" and "Cinzel on
  buttons and chips"; the addon looked "almost childish"): open sections with hairline dividers instead of boxed tiles;
  section and table labels in small Inter capitals in one cool grey; Cinzel only on the logo, window and page titles.
  Buttons: a lighter navy with a light gold edge and light gold text (a gold tint over navy read olive/bronze). The
  picked tab or chip: lighter navy, full light gold edge, white text. One solid button per window or page, only for
  the action that spends, posts or matters most there (Buy, Buy next, Post, Confirm, Craft all now, the big one-click
  button; on the site, e.g. Add to shopping list), in the logo's light gold with dark text. The site header's Upload
  is an ordinary button. Big numbers white; green only for profit; money as the game's coin icons. Colours come from
  `design/tokens.json` (`tools/tokens.py`, `tests/data/test_tokens.py`); the site's 1.9 rules are in `site/c.css`.
- **Gathering opens on Routes** on the site (12/19/2026), with Materials as the tab beside it.
- **Navy and gold, never Blizzard style; Graphite stays grey; one look in every window** (12/08/2026). Guarded by
  `tests/addon/test_looks.lua`.
- **No gold trim on windows** (12/08/2026): a theme-coloured edge instead (a 1 px gold line rounded away at some sizes).
- **Slightly rounded corners** (12/05/2026): 6 px windows and tiles, 4 px chips and switches. Buttons in the addon turn
  the same corner as the windows from 1.9 (12/19/2026; they were a rounder 10 px pill).
- **Windows open in front of the home window** (12/19/2026), every time, and one hiding under it comes up on a click
  instead of closing. Guarded by `tests/addon/test_layers.lua`.
- **Theme change asks Reload now / Later** in a small window (12/05/2026), not a chat line.
- **Motion, quick and never in the way** (12/09/2026): rows slide up when the next item goes (120 ms), totals
  count up and bars ease, all behind Animations and sounds. The click is already done; only the drawing catches up.
- **Mockup first** for any visual change.

## Auction house

- **Tooltips are one line, the rest under Shift** (12/28/2026, Zach: "We need to clean up our tooltips I think, and remove clutter", then "1 One line" of three; from 2.0.9): "Margin  14s 55c · 11% under usual". Shift
  adds the usual price, yesterday's, the cheapest just seen, when and where it was checked, why a price is only Fair, and who has it. Over 3 hours old the line says how old. Today's price comes first because the
  usual one alone looked wrong beside other addons ("2 Addons show the same price, we show one different"). It's in the price file for every item with a usual one (`now`, and `time` for its age). Gear says what it
  disenchants for. The prices stay Blizzard's own: nothing is read from other addons.
- **A price move is news only past the item's own swing** (12/18/2026): Moving today and the tooltip's move line show
  an item (Solid or Fair price, 2+ listed) when today's price is further from yesterday's than 2.5x its usual (median)
  day-to-day change over the last 10 days, at least 5%; 10% with under 5 days to judge by. Over +400% or under -95%
  is one odd listing, not a move. The item search's card has a 10-day line, listed and sold a day for the 500 busiest
  items per market; other items show their usual price.

- **One click per purchase or post; nothing buys or posts without a click** (12/08/2026). An earlier "ask ahead"
  idea was removed because, with one-click confirm, it could buy with no click at all.
- **Nothing flickers while a scan runs** (12/29/2026, Zach: "keep buying and selling seamless even while a scan is moving"; goes out with the scan, after 2.0.9): what Margin asks the house by itself never
  changes a price or greys Buy, Post or Cancel; only your own click does, until the house has dealt with it. A price stays until a newer one is in. A click that lands on one of those moments can't be kept (see below),
  so the line says "The auction house was busy for a moment. Click again." and the scan waits for you. Items on Sell or Buy without a price yet are looked up before the scan's next page. It also waits 2 seconds after the mouse last moved over the window.
- **Quick clicking on Buy** (12/21/2026, Zach: "Prices still update too slow to spam click"; reworked 12/23/2026 from his `/margin ah timer` run): the whole list
  is priced when the house opens. A click while the house is busy does nothing: the button is grey, and the first click that finds it free buys. Keeping an
  early click and sending it on the house's "ready" never worked in game (0 of 3 answered, from a click 4 of 4) and cost 2 to 3 seconds each time. For
  2 seconds after a purchase nothing of Margin's goes out, and your own auctions are only asked for on the Auctions tab, 3 seconds after your last click on Buy,
  Post or Cancel (the game says "auction canceled" after every purchase, and asking then kept the house busy). Timed after it: 1.7 to 1.9 s a purchase, one
  click each (6 of 6). Selling runs at the house's own pace, about a second a post; prices are
  looked up ahead there only while you're not about to click (3 seconds without one, the mouse off the button, no key set for it).
- **Hovering a Buy or Sell row shows Margin's own card** (12/23/2026, Zach: "Add tooltips to hovered items in the buy and sell list", then "Use Margin's own card"):
  beside the window, never over the button. The game's own text for the item, then at most four lines that help you buy or sell it. Not the game's tooltip,
  which gets long with other addons' lines. The main window's rows still have none (`HB.ITEM_TIPS`: "not worth it yet").
- **A craft request shows everything before you say yes** (12/27/2026, a tester's list, Zach: "Mock it up", "Build with option 1"; from 2.0.9): every item, never "and 3 more", and what the
  buyer brings. The buyer can tick material by material ("Some of each"; what they have enough of is ticked for them). The Shopping list has each craft with its own materials under it, whose
  it is, and green / white / grey for you have it / to buy / they bring it ("You have" is only there without crafts). Only what they don't bring is bought. The Buy tab stays one list,
  with "for 2 crafts" under each name: the tester asked for groups by craft, but the same herb is often for several. An addon from before 2.0.9 reads it as "pays for yours".
- **Who you picked stays lit when asking for crafts** (12/22/2026, Zach: "keep their name highlighted", "Arrow style, like normal"; from 2.0.2):
  the crafter you click to whisper, as an arrow, until the window opens again. Ask still goes to everyone who can make it, and the window says so.
- **Craft requests** (12/22/2026, Zach: "Treat it like a profession cooldown, except slightly larger. Maybe have it play a little blip?"; from 2.0): an
  alert on screen until dismissed, only for something your characters can make, never in combat or a dungeon. Player to player in the game, guild and
  party only, never uploaded. One switch in Settings > Professions turns it all off, so nobody sees what you can make either; the sound has its own. The sound is Margin's own
  ("Workbench", Zach's pick of six; `tools/craft_sound.py`), never one from another game.
- **The Raid page is yours to change** (12/22/2026, Zach; from 2.0): what you leave out stays in the same panel, grey, to tick again; your own
  items are kept per spec until Reset; how it works is said beside the spec's name. A list goes to a friend as a code, seen before it's used.
- **Vendor items on the Shopping list** (12/22/2026, Zach approved the mockup; from 2.0): what vendors always stock sits in its own part,
  "From a vendor", with the vendor's price, unless the auction house is usually cheaper. At a vendor a slim bar buys everything on the
  list it sells with one click (the one place a click buys several things: fixed prices, total on the bar). "Offer to buy at vendors"
  off: no bar, and the auction house's Buy takes them. Sold or not comes from `data/vendor_stock.json` and what you see at vendors,
  never from a purchase price alone (Silverleaf has one).
- **Schematics, patterns and gear are bought from the Buy button too** (12/21/2026, Zach: "won't purchase. They stall on Show
  listings"; from 2.0): the cheapest listing, at the exact price on the button, one click each. A second click only when there's no
  usual price to compare with, or it's over 25% above it. Clear sits beside Paste a list (the tabs ran into it in the title bar).
- **One-click buy confirms only at the price the listings showed** (12/08/2026): up to 2% over the estimate (or 5%
  over normal with no estimate), and only with the gold for it. Dearer waits for Confirm.
- **The vendor warning is yours to answer** (12/08/2026). Margin never answers the game's "are you sure?" for you: a
  player's posts went up below vendor price when it did. The cut is 5%, 15% at Blackwater.
- **The Auctions tab lists everything you have up** (12/23/2026, Zach: "We need to show ALL auctions in the auctions tab, not just undercuts", then
  "1 One line each"): the same window as Sell and Buy, one line an item, your price for one at the right. Undercut ones first, in red, then the rest by price,
  dimmer. The first is on Cancel; click any row to put that one there, even one nobody undercut. Keep or a right-click leaves one up. One auction a click;
  Cancel is grey while the house is busy, like Buy, never gold. If someone has bid, canceling costs gold: it says so and takes a second click. Prices are
  only looked up once you pick the tab ("Check prices" otherwise): asking by itself would hold up your own searches. The old panel is still there for what
  the list hasn't got: a house to set, the price helper for the game's sell box, and bags, list and paste box with the quick windows off.
- **Cancel sits at the top of Auctions and never moves** (12/21/2026, Zach: "to match the other windows"): under the
  heading, above the list, as in Sell and Buy; Keep at its right edge. A name too long for the button reads "Cancel this auction". No "new price" in the
  rows: it didn't fit, and Sell sets the price when you repost.
- **Your own price on Sell** (12/29/2026, Zach: "We should add a way to set a price to sell an item for", then "In the line" over a box that's always there; after 2.0.9): "Set price" at the end of the line under Post turns the line
  into boxes, and Post always says and posts exactly what's in them. Kept per item and market, for one of it, until "Margin's price"; gold wherever it's yours. When Margin would ask at least a tenth more, the line says by how much. A price
  from another day more than a fifth under the market takes a second click, like the vendor warning (which stays): a forgotten price must not sell things cheap. Whole silver, copper only for things under a silver.
- **Sell matches the lowest price, it never undercuts** (12/28/2026, Zach: "Match the Margin sell button to keep it accurate.", after the video about not undercutting):
  the auction house sells the newest of equal prices first (the game's own tip on its sell window says so), so a copper less gains nothing and pulls everyone's price
  down. Was 1 silver under. The price in Blizzard's own sell box ("Use") follows the same rule. A lowest listing under 80% or over 150% of the usual price still isn't followed.
- **One browse search per visit for Sell** (12/08/2026), not one search per item (21 items took about 8 seconds).
- **Sell and Buy keep one height** (12/08/2026) so the button never moves as rows go.
- **Market flips use the cheapest-20% market price as "normal"**, not the median listing (12/02/2026); deals start
  25% below it (12/03/2026, was 40%). Doubtful flips (thin markets, 75%+ below, crates) are skipped.
- **Inflated listings are taken out** (12/12/2026): gold sellers launder gold by listing an everyday item (often a
  green) far above its worth. An item with 3 or fewer listed at 8x or more the middle price in the other markets
  (3+ markets have it), or a grey/white/green at 50x its vendor price where few markets have it, and at least 1g, is
  taken out before anything prices it; that market has no price for it until a normal listing appears (not the other
  markets' price, which you couldn't sell at there). They aren't counted as sales. **More than 3 listed, or under 1g** (12/19/2026; however many are listed since
  01/01/2027, Zach: "Ignore them"; it was 10 at most) come out too, but only at 30x or more the middle price, with 5+ other markets to compare, from 10 silver on: all 4 Runecloth at the Blackwater RP Market were 7-10g (5s elsewhere), so Blackrock
  Depths read 3,162g a clear, and 16 Scorpid Stingers went up for 2g on Horde PvP, 40 copper the day before. The hourly log lists each one.
- **Sales counts leave out expiries and relisted gear** (12/10/2026, after a day side by side): a listing gone with
  under 2 hours left ran out; gear sells cheapest first within each version, and a piece reposted at about its price
  or less is a relist (a pricier new piece is a restock). The old count read gear 20-80x high (Sageblade "64 a day"
  with 7 listed). It may run a little low; mail sales from upload codes are the check. Stacks too (12/10/2026): a
  whole stack gone the same hour a stack of the same size went up at about its price or less is a relist (Rune Thread
  read ~5,000 a day with 20 up). A part of a stack bought is always a sale.
- **Cancel-and-relists aren't sales** (12/06/2026): buyers take the cheapest first, so a pricier listing that vanished
  while a cheaper one sat was cancelled.

## Routes and dungeons

- **Players' "Deadmines" stays its own row** (12/25/2026, Zach: "Stay separate yes"): high-level players' runs (level 57, about 21 minutes) come in under the
  game's name "Deadmines" and are listed apart from The Deadmines, so they never change the levelling times. It shows The Deadmines' picture.
- **Several wings in one visit** (12/22/2026, Zach: "a full LBRS/UBRS Live/Undead without leaving the dungeon"; from 2.0): once a wing is
  cleared, "Start Upper" (Undead...) begins the next as its own full run, party clock too. Without the button, its clock runs from the
  last wing's final boss. It never starts after you began clearing that wing (three fights in its area). "Start over" before any fight is just a fresh clock; partway it asks
  first, and that run never counts for best times, the boards or a dungeon's real time. Replaces "from the first zone-in" for later wings.
- **Dungeons keeps your picks** (12/22/2026, Zach: "This resets every time"): the site opens it as you left it. The first time it's the
  usual group (a 5-man, 10 for Upper Spire); Plan's "Solo" no longer changes it. Your level comes with a sync (2.0's line, `lv=`; before
  that, the newest run of your class) into Dungeons and Plan, and only a changed level replaces what you typed.
- **Farm routes: short, dense, easy to repeat** (12/21/2026, Zach; from 2.0): Short is the default (herbs up to 15 minutes, ore up to
  20 because veins come back slower), Full the choice. Focus picks herbs or veins (none ticked = all), also mid-run. A route never
  runs far over mountains or water: the stops that would force it are left out ("completely ignored ... because it's unreasonable").
  Areas to avoid are a click or a drawn shape, kept per zone.
- **Board calls** (12/20/2026, Zach): gold per hour stops at the last boss (the clock is the clear time; the value is
  what was looted by 5 minutes after it, so the final boss's own loot counts). A dungeon's "best" in the Runs tab is
  its fastest clear. Two uploads from the party that agree are enough proof for the competition, even if one person
  could upload from two internet addresses.
- **A full clear ends at the final boss** (12/20/2026, Zach: "Yes", "at least to begin populating the boards"):
  dungeons without wings clear when their final boss dies (Emperor Dagran Thaurissan, Princess Theradras...;
  Ragefire Chasm: all four), as the wings already did. The game's own boss list counts every optional boss and rare,
  so after weeks of runs not one had cleared. A dungeon not on the list (Forever's own, so far) still needs every boss.
  Runs played before can't be re-timed: a run keeps which bosses died, not when.
- **A dungeon's gold and time come from the same clears** (12/30/2026, Zach: "Something about Strat live pulling 92 an hour seems off."): the time was players' own, the gold the whole drop table: all 303 mobs dead, at vanilla's chances, in the 32
  minutes it takes people who skip a third of them. With 3 full clears by 2 players in groups, both are what they brought home (each player once, a lucky drop held back, as on Solo farms; clears done alone don't count). The rest stay estimates: the table's
  gold in the time all its mobs take, brought down by how far it's off in the five real dungeons nearest their level. Strat Live went from 92g to about 32g an hour each, Lower Spire from 91g to about 18g.
- **Real dungeon times come from full clears only** (12/20/2026, audit): the "real" time that replaces a dungeon's
  estimate is the median clear of 3+ full clears by 2+ players. Zone-ins and partial runs (two 1-minute visits)
  no longer count, which would have made Ragefire Chasm read 5 minutes and top every gold per hour list. Each player
  counts once, with their own median (12/26/2026): one warrior farming Zul'Farrak alone, over and over, had made it read
  10 minutes for a group of five. And only clears that killed at least a third of the dungeon's bosses set its time
  (12/26/2026): the gold per run is all of its drops, so a 15 minute rush to Blackrock Depths' Emperor, for 1 gold, read 269g
  an hour. The leaderboards keep such runs: they're about the clock. One run sent from several addresses is one run.
- **Leaderboard checks hold for every board, every hour** (12/20/2026, audit): a start in the future is left out,
  the same run from two internet addresses counts once, the medians are each player's own (one uploader can't set
  them), and all-time rows that fail the checks later are taken out. Names follow the same allow, block and hide
  lists as the contributors list.
- **A skinned beast's own drops count as Skinning** (12/12/2026): coins, cloth, greys and greens from a corpse you
  then skin (matched by the corpse's id, within 5 minutes) move into Skinning, with "(X from the beasts' drops)" on
  the line. Beasts you don't skin stay out (or under Mobs when it's on). Not in dungeons: the run counts everything.

- **Where node spots come from** (12/22/2026, Zach: "as accurate as possible *before* uploads"): VMaNGOS, then what's known of
  Forever itself: ForeverCore's files made from server captures (`tools/forever_captures.py`) and EG Link's player records
  (`tools/eg_link_nodes.py`) and Everloot's (`tools/everloot_nodes.py`), then every spot players upload that nothing else has (up to 60 a player per zone and
  profession, no names). Only sources whose license allows it: nothing copied from Wowhead, nothing without a license
  (GatherMate2_Data, GatherLite, Questie's Forever objects), and none of ForeverCore's hand-placed or Wowhead files.
- **A herb node counts as 4 herbs** (12/22/2026, Zach: "Raise it if it's the accurate data"; was 1.5): Blizzard doubled normal herbs on
  12/17/2026, and recorded picks went from 2.0 to 4.0. Black Lotus and the starter zones' own herbs stay 1. The hotfix's 1-3% bonus
  Black Lotus from high-level herbs isn't counted. If a hotfix changes it again: `routes/nodes.json`.
- **No TomTom needed** (12/03/2026): Margin draws its own arrow and map route. Node positions are recorded by default.
- **Routes are areas, not points** (12/03/2026): stops are patches of spawn points (70 yards); a route catches up
  forward when you gather off it, never backward.
- **Dungeon wings count as their own dungeons** (12/08/2026): Dire Maul East/West/North, BRS Lower/Upper, Strat
  Live/Undead. Gold per hour never mixes two wings or two resets.
- **Soulbound and grey drops are valued at vendor price** (12/02/2026).
- **Cultivate is its own addon** (12/07/2026), Margin Tools: Cultivate, which needs Margin Tools.

## Releases and data

- **Europe's prices are their own run, beside the US one** (12/23/2026, Zach: "Europe", then "Build it"): the same houses under the same numbers, so the two
  never share a file, a cache or a link: `tools/europe.py` makes `site/eu/` in a copy of the repo, picked houses are saved as "eu:1", links say `&g=eu`. The US
  files only gain the list of EU houses. When Europe's run fails or is slow, its last hour's prices stay and the US ones go out on time. First visits on European
  time start in Europe from 12/26/2026 (`EU_FROM` in `theme.js`: before that it has no best craft, flips or sales); a US house someone said is theirs stays.
- **Europe in the addon goes by the game's own region** (12/26/2026, Zach: "Let's finish Europe in the addon"): no question asked, no switch. A European client reads
  `PricesEU.lua` over the US file, and everything it sends says so ("eu:" before a house, 100 added to a sale's ruleset), because both sides have the same house numbers and can have
  the same character names. Older addons call every house a US one, so a US house in a sync never takes someone out of Europe on the site.
- **margintools.app's DNS at Namecheap** (12/23/2026, Zach's OK): GitHub's four A and four AAAA records, `www` as a CNAME to zgholl.github.io, two TXT, and
  email forwarding. Never a "URL Redirect Record": it adds Namecheap's own address, which doesn't answer https, so about one IPv4 visit in five stalled
  20 seconds and https://www.margintools.app never loaded. GitHub sends www to the main address by itself.
- **Margin's parts aren't globals any more** (12/31/2026, Zach: "Clean them up", for r/wowaddons' rules; from 2.1). They're in the table the game gives each addon; `MarginTools` is the one way in for other addons and
  the key bindings. The price, route and cooldown files keep setting plain globals, because the Windows app and the hourly run write them for every version: Margin moves them in as it loads. Margin Tools: Cultivate is its
  own download, so the names it reads are kept for whoever has it installed.
- **Wago Addons too, never at CurseForge's expense** (12/18/2026): every release (code and daily prices) uploads the
  same zip, name and notes to Wago (`addon/wago.py`, game type `forever`) as its own step after CurseForge. A Wago
  failure is a warning and a Discord alert, never a failed run: a failed run would let the next automatic start upload
  to CurseForge a second time. WoWInterface waits until it's clear it lists WoW: Forever.
- **Daily price-only releases go out by themselves; code releases wait for Zach** (12/2026).
- **One price release a day, whatever starts it** (12/04/2026); a backup run at 23:41 UTC releases only if the day's
  run didn't. GitHub's schedule once ran 13 hours late.
- **The Windows app looks for new prices every 10 minutes** (12/23/2026, Zach: "Build it"; from 0.1.9, was 30): it reads a tiny file with the price file's
  fingerprint (`addon-prices.txt`) and downloads the 2 MB of prices only when the addon has other ones. The file's tag (ETag) alone won't do: GitHub's two
  servers tag the same file differently, so the app had it again every half hour.
- **What the game itself says wins over Blizzard's web data for recipes** (12/31/2026, Zach: "Are some of our recipes wrong?", then "Double check one more time with whatever databases you can pull from."). Zach's 112 matched; of all 2,436, 30 Tailoring ones had an
  essence they stopped needing on 12/14 (listed with an amount of 0, read as 1), nine Engineering bombs come out as 2 to 4 but counted as 1, 100 skill levels were off (vanilla's: Forever's trainers teach most of those 25 points
  earlier), and 264 were for items Blizzard's servers say don't exist. `tools/recipe_check.py` writes `data/recipe_fixes.json`; a fix does nothing once our own data changes. In this order: **live trainers** (Efficient Games' open data, CC BY)
  beat a recipe item (the Gilded Slippers' pattern says 140, trainers teach them at 150), and that beats vanilla's number with its "?". An item missing from the game's table is no proof (Demon Forged Breastplate is): only a "no such item"
  from the servers is, and a recipe left out is back by itself if one is for sale.
- **Prices never wait for recipes** (12/23/2026): recipes, vendor prices and item info are downloaded 8 at a time, one profession an hour, and the last ones are
  kept when Blizzard doesn't answer. One by one they held up about four hourly updates a day by 2 to 15 minutes.
- **Prices sync about 3 minutes after Blizzard's hourly update** (12/02/2026).
- **Big batched patches suit 1.8.x / 1.9.x; much bigger changes for 1.9 and 2.0** (12/09/2026).
- **Upload codes carry every saved spot** (12/04/2026): the hourly update uses each player's latest upload, so codes
  with only new spots dropped older ones.

- **Sync automatically from the saved file** (12/17/2026): in Chrome, Edge and Opera (Zach, 12/19; desktop
  Opera 91+) the site keeps a handle to the
  MarginScanner.lua chosen once on Upload and reads it on every visit and tab return; a newer save syncs you on that
  device at once and the trimmed file is sent at most once an hour (KV writes: 3 an upload, 1,000 a day). If the
  browser wants a click, the header shows one small Sync button, nothing else. Addons can't copy to the clipboard
  (CopyToClipboard is Blizzard-only on Forever, tested 12/17) or open links, and a code in the address bar would sit in
  browser history, so the file is the way. Firefox and Safari keep codes. The addon's Sync button reloads the UI (only
  from a click, never in combat).
- **Only what Margin reads leaves the PC** (12/17/2026; since 12/20/2026 a full party run also carries the five
  character names, only with "Show me on the leaderboards" on): every file upload (auto or by hand) is trimmed in the browser to
  items, skills, scanned, build, version, disenchant, errors, usage and gold's nodes, legs, runs, sales and ahSeen. The
  ledger, character names, mail and settings were in whole-file uploads before; they no longer are.

## What WoW: Forever can't do (don't try again)

- **Blizzard's API doesn't say which auction houses belong to which ruleset** (checked 12/18/2026 with
  `tools/diag_houses.py`, the "Auction house check" workflow). It lists four rulesets (1 PvP, 2 Normal, 3 Roleplay,
  15 Roleplay PvP) and no servers at all. Every ruleset number (even 5, which isn't listed) returns the same 15 house
  ids with the same listings, so house ids are global and the ruleset number in an address changes nothing ("113
  under Normal is a different house from 113 under PvP", 11/30, was wrong). The 15 are five sets of Alliance, Horde,
  Blackwater: 110/113/116, 111/114/117, 119/120/121, 123/124/125 with listings, 112/115/118 empty. No auction id is
  ever in two houses, commodities included: twelve separate markets. Four rulesets and four live sets suggests one set
  per ruleset, and the game confirmed it on 12/21/2026 (see "Markets go by ruleset").

- **A right-click from the controller.** The game's mode has no button for it and an addon may not send mouse presses, so X runs the row's own skip instead.
  Shift+right-click (never, remove) and dragging on the map still need a mouse.
- **Addons can't copy to the clipboard or open links.** CopyToClipboard exists but is Blizzard-only (tested 12/17/2026:
  "ForceTaint_Strong has been blocked"). Players press Ctrl+C; the site reads the saved file instead (auto sync).
- **Who a creature is, inside a dungeon** (12/29/2026, in game): its id (GUID), name, type and class are secret there, so nothing can go by creature number: which rare it is, which copy of a dungeon you're in, a wing by who you see. Not hidden:
  the rare mark, level, kind of power, whether it's dead. A secret name can be shown, never read, compared or saved. Bosses killed still come by name.
- **A price ask from a timer can go unanswered.** Ask from a click (or right after the house's "ready" event), with a
  2.5-second fallback to "Get price".
- **No server names for addons.** Houses are recognised by listing fingerprints instead.
- **Characters have a first and last name**, not classic WoW's single name. Anything that shows, matches or stores
  character names (alts, mail senders, the ledger) must handle both.
- **Soft-targeted nodes have no name**, only a game object id in their GUID.
- **Auction mail shows its gold only once opened**, and comes from "Horde/Alliance Auction House" with the invoice
  empty until then. The mailbox bar counts unopened sales and says "so far" until Open All opens them (Margin's own
  Collect all was removed 12/10/2026).
- **The game's clock wraps**: a cooldown started before the wrap read as about 51 days.
- **Chat and combat-log values can be secret** (Midnight era): guard with `issecretvalue`.
- **Item names load late**: keep ids, look names up when shown.
