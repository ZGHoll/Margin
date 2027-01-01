-- Margin Tools: Undermine Reals. What gives Tarnished Undermine Reals, and what Pix Xizzix takes them for.
-- How many each boss gives: kills recorded in EG Link's open data (github.com/JIVESCORP/eg-link-output-wowf, CC BY 4.0), 1.60.1.71037 to
-- 1.60.1.71619. The numbers in front are the game's own for each boss fight (its DungeonEncounter table), so this works in every language.
-- What it gets wrong it learns: a boss that gives another number, or one missing here (MarginReals.lua, R.learn).

local R = select(2, ...)

R.CURRENCY = 3469
R.MOST = 165          -- the most you can hold, if the game doesn't say
R.SELLER = { name = "Pix Xizzix", zone = "Booty Bay", npc = 227853 }
R.CRATE = { id = 293714, cost = 5, name = "Damaged Undermine Supply Crate" }

-- key: the name Margin Tools has the dungeon under (its prices, times, pictures). map: the game's number for the place. low: from which
-- level it makes sense. bosses: { the game's numbers for the fight, its name, Reals (1 if not said), also = other spellings }.
R.DUNGEONS = {
  { key = "Scholomance", map = 289, low = 55, bosses = {
    { { 2805 }, "Kirtonos the Herald", also = { "Kirtonos" } }, { { 2804 }, "Jandice Barov" }, { { 2811 }, "Rattlegore" }, { { 2809 }, "Marduk Blackpool" },
    { { 2813 }, "Vectus" }, { { 2810 }, "Ras Frostwhisper", also = { "Ras Frostwhisperer" } }, { { 2803 }, "Instructor Malicia" },
    { { 2802 }, "Doctor Krastinov", also = { "Doctor Theolen Krastinov" } }, { { 2808 }, "Lorekeeper Polkelt" }, { { 2812 }, "The Ravenian" }, { { 2807 }, "Lord Alexei Barov" },
    { { 2806 }, "Lady Illucia Barov" }, { { 2801 }, "Darkmaster Gandling" } } },
  { key = "Stratholme: Live", short = "Strat: Live", map = 329, low = 55, bosses = {
    { { 472 }, "The Unforgiven" }, { { 474 }, "Timmy the Cruel" }, { { 476 }, "Malor the Zealous" }, { { 2798 }, "Postmaster Malown" },
    { { 2797 }, "Ezra Grimm" }, { { 475 }, "Cannon Master Willey" }, { { 477 }, "Archivist Galford" }, { { 478 }, "Balnazzar", also = { "Grand Crusader Dathrohan" } } } },
  { key = "Stratholme: Undead", short = "Strat: Undead", map = 329, low = 55, bosses = {
    { { 479 }, "Baroness Anastari" }, { { 480 }, "Nerub'enkan" }, { { 481 }, "Maleki the Pallid" }, { { 482 }, "Magistrate Barthilas" },
    { { 483 }, "Ramstein the Gorger" }, { { 484 }, "Baron Rivendare", 2 } } },
  { key = "Blackrock Spire: Lower", short = "BRS: Lower", map = 229, low = 52, bosses = {
    { { 267 }, "Highlord Omokk" }, { { 268 }, "Shadow Hunter Vosh'gajin", short = "Hunter Vosh'gajin" }, { { 269 }, "War Master Voone" }, { { 270 }, "Mother Smolderweb" },
    { { 271 }, "Urok Doomhowl" }, { { 274 }, "Halycon" }, { { 273 }, "Gizrul the Slavener" }, { { 275 }, "Overlord Wyrmthalak", 3 } } },
  { key = "Blackrock Spire: Upper", short = "BRS: Upper", map = 229, low = 55, size = 10, bosses = {
    { { 3062 }, "Pyroguard Emberseer" }, { { 3063 }, "Warchief Rend Blackhand" }, { { 3068 }, "The Beast" }, { { 3069 }, "General Drakkisath", 3 } } },
  { key = "Sunken Temple", map = 109, low = 48, bosses = {
    { { 3582, 2814, 2952 }, "Atal'alarion" }, { { 3588, 486, 2955 }, "Dreamscythe" }, { { 3586, 490, 2958 }, "Morphaz" },
    { { 3589, 488, 2957 }, "Jammal'an the Prophet" }, { { 3583, 492, 2956 }, "Avatar of Hakkar" }, { { 3584, 493, 2959 }, "Shade of Eranikus" } } },
  { key = "Blackrock Depths", map = 230, low = 50, bosses = {
    { { 234 }, "Fineous Darkvire" }, { { 232 }, "Lord Incendius" }, { { 235 }, "Bael'Gar" }, { { 236 }, "General Angerforge" },
    { { 237 }, "Golem Lord Argelmach" }, { { 238 }, "Hurley Blackbreath" }, { { 239 }, "Phalanx" }, { { 242 }, "Ambassador Flamelash" },
    { { 244 }, "Magmus" }, { { 2790 }, "Emperor Dagran Thaurissan", 2, short = "Emperor Thaurissan" } } },
  { key = "Dire Maul: East", map = 429, low = 54, bosses = {
    { { 2792 }, "Pusillin" }, { { 343 }, "Zevrim Thornhoof" }, { { 344 }, "Hydrospawn" }, { { 345 }, "Lethtendris" }, { { 346 }, "Alzzin the Wildshaper" } } },
  { key = "Dire Maul: West", map = 429, low = 54, bosses = {
    { { 350 }, "Tendris Warpwood" }, { { 347 }, "Illyanna Ravenoak" }, { { 348 }, "Magister Kalendris" }, { { 349 }, "Immol'thar" }, { { 361 }, "Prince Tortheldrin" } } },
  { key = "Dire Maul: North", map = 429, low = 54, bosses = { { { 368 }, "King Gordok", 3 } } },
  { key = "The Shaper's Terrace", short = "Shaper's Terrace", map = 3001, low = 55, bosses = {
    { { 3498 }, "Titanosaur" }, { { 3499 }, "Ravasaur Hunters" }, { { 3500 }, "Thunderhoof" }, { { 3501 }, "Venomridge" }, { { 3507 }, "Direhorn Matriarch" },
    { { 3503 }, "Cinder" }, { { 3505 }, "Bolt" }, { { 3597 }, "Snowtalon" }, { { 3600 }, "Vitrix" }, { { 3502 }, "Nanaya" } } },
  { key = "Blackmaw Hold", map = 2974, low = 55, bosses = {
    { { 3315 }, "Withermaw" }, { { 3316 }, "Impaan the Imprisoner" }, { { 3327 }, "Elder Shaman Bloodmane" }, { { 3322 }, "Bonesnout the Unbroken" },
    { { 3334 }, "Varrox Bleakhoof" }, { { 3323 }, "Blackmaw Behemoth" }, { { 3336 }, "Unbound Spirit" } } },
}

-- What he sells: { item, Reals, kind, quality, name until the game has it }. Which class sees it: fits below (as the game's own item table says).
R.ITEMS = {
  { 272393, 100, "Belt", 4, "Magician's Cord", "PRIEST MAGE WARLOCK" }, { 272394, 100, "Belt", 4, "Penitent's Cinch", "PRIEST" },
  { 272395, 100, "Belt", 4, "Assassin's Waistguard", "ROGUE" }, { 272396, 100, "Belt", 4, "Shifter's Belt", "DRUID" },
  { 272398, 100, "Belt", 4, "Caretaker's Cord", "DRUID" }, { 272401, 100, "Belt", 4, "Elunite Cord", "DRUID" },
  { 272397, 100, "Belt", 4, "Ranger's Belt", "HUNTER" }, { 272399, 100, "Belt", 4, "Stormseeker's Girdle", "SHAMAN" },
  { 272402, 100, "Belt", 4, "Prophet's Waistcord", "SHAMAN" }, { 272410, 100, "Belt", 4, "Windseeker's Belt", "SHAMAN" },
  { 272403, 100, "Belt", 4, "Valiant's Waistguard", "WARRIOR" }, { 272404, 100, "Belt", 4, "Vindicator's Belt", "PALADIN" },
  { 272405, 100, "Belt", 4, "Redeemer's Waistcord", "PALADIN" },
  { 272406, 75, "Ring", 3, "Channeler's Ring" }, { 272407, 75, "Ring", 3, "Blessed Band of Light" }, { 272408, 75, "Ring", 3, "Cutthroat's Signet" },
  { 272409, 75, "Ring", 3, "Ring of Awareness" },
  { 272411, 75, "Cloak", 3, "Arcanoweave Cloak" }, { 272413, 75, "Cloak", 3, "Drape of Recovery" }, { 272414, 75, "Cloak", 3, "Howler's Furs" },
  { 272415, 75, "Cloak", 3, "Stalwart Cloak" },
  { 272437, 125, "Trinket", 3, "Adaptive Combat Assistant" }, { 272438, 125, "Trinket", 3, "Weakness Analyzer" }, { 272439, 125, "Trinket", 3, "Serenity Field" },
  { 272440, 125, "Trinket", 3, "Defender's Grip Stabilizer" },
  { 272427, 50, "Idol", 3, "Howling Idol", "DRUID" }, { 272428, 50, "Idol", 3, "Enraged Idol", "DRUID" }, { 272429, 50, "Idol", 3, "Idol of Synthesis", "DRUID" },
  { 272430, 50, "Idol", 3, "Swarming Idol", "DRUID" }, { 272431, 50, "Totem", 3, "Tidal Totem", "SHAMAN" }, { 272432, 50, "Totem", 3, "Totem of the Maelstrom", "SHAMAN" },
  { 272433, 50, "Totem", 3, "Burning Totem", "SHAMAN" }, { 272434, 50, "Libram", 3, "Sentinel's Libram", "PALADIN" }, { 272435, 50, "Libram", 3, "Libram of Law", "PALADIN" },
  { 272436, 50, "Libram", 3, "Libram of Economy", "PALADIN" },
}
