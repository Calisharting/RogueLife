-- Rogue Life: static data (poisons, stones, powders, towns, lockpicking route)
local _, ns = ...

-- Poison families. Items are matched by ID or by name, so new ranks added in Forever still count.
-- IDs are the Classic ones; names are English fallbacks (the rank 1 name is looked up in the
-- player's own language at login).
ns.Poisons = {
    { key = "instant",     name = "Instant Poison",      ids = { 6947, 6949, 6950, 8926, 8927, 8928 } },
    { key = "deadly",      name = "Deadly Poison",       ids = { 2892, 2893, 8984, 8985, 20844 } },
    { key = "crippling",   name = "Crippling Poison",    ids = { 3775, 3776 } },
    { key = "mindnumbing", name = "Mind-numbing Poison", ids = { 5237, 6951, 9186 } },
    { key = "wound",       name = "Wound Poison",        ids = { 10918, 10920, 10921, 10922 } },
}

ns.Stones = {
    { key = "sharpening",  name = "Sharpening Stone", enchantText = "Sharpened",
      ids = { 2862, 2863, 2871, 7964, 12404, 18262 } },
    { key = "weightstone", name = "Weightstone",      enchantText = "Weighted",
      ids = { 3239, 3240, 3241, 7965, 12643 } },
}

ns.Powders = {
    { key = "blinding", name = "Blinding Powder", id = 5530, spell = 2094, spellName = "Blind" },
    { key = "flash",    name = "Flash Powder",    id = 5140, spell = 1856, spellName = "Vanish" },
}

ns.SPELL_PICK_LOCK = 1804
ns.SKILL_LOCKPICKING = 633
ns.SKILL_POISONS = 40

-- Lockpicking levelling route for WoW Forever.
-- Sources: wow-professions.com and warcrafttavern.com Forever lockpicking guides (Nov 2026).
-- map = uiMapID, x/y = approximate map coordinates for the map pin (from the guides' maps; may be a little off).
-- Sources: wow-professions.com and warcrafttavern.com Forever lockpicking guides (Nov 2026).
ns.LockRoute = {
    { from = 1,   to = 100, name = "Ratchet pirate ship", zone = "The Barrens", map = 1413, x = 63.4, y = 49.8,
      what = "Buccaneer's Strongboxes inside the ship. They respawn quickly, so two rogues can share.",
      warn = "The Jewel of the Southsea at the bottom spawns a dangerous mob at low level." },
    { from = 1,   to = 100, name = "Alther's Mill", zone = "Redridge Mountains", map = 1433, x = 27.5, y = 22.5,
      what = "Practice Lockboxes north of Lake Everstill. Popular with Alliance rogues." },
    { from = 80,  to = 110, name = "Lake Everstill", zone = "Redridge Mountains", map = 1433, x = 40.0, y = 58.0,
      what = "Waterlogged Footlockers on the lake bed.",
      warn = "You'll be underwater, so keep an eye on your breath bar." },
    { from = 100, to = 150, name = "Zoram Strand", zone = "Ashenvale", map = 1440, x = 14.0, y = 22.0,
      what = "Waterlogged Footlockers along the shore. The ones in the water open from 110." },
    { from = 110, to = 150, name = "Windshear Mine", zone = "Stonetalon Mountains", map = 1442, x = 65.0, y = 42.0,
      what = "Battered Footlockers. Handy for Horde." },
    { from = 110, to = 150, name = "Durnholde Keep", zone = "Hillsbrad Foothills", map = 1424, x = 78.5, y = 40.0,
      what = "Battered Footlockers on the upper and lower levels." },
    { from = 110, to = 150, name = "Menethil murloc camps", zone = "Wetlands", map = 1437, x = 18.0, y = 32.0,
      what = "Battered Footlockers in the murloc camps north-east of Menethil Harbor. Handy for Alliance." },
    { from = 150, to = 225, name = "Angor Fortress", zone = "Badlands", map = 1418, x = 41.5, y = 27.5,
      what = "Battered Footlockers upstairs. Dented Footlockers downstairs from 175, giving points to about 215.",
      warn = "Often busy with other rogues." },
    { from = 150, to = 200, name = "Sar'theris Strand", zone = "Desolace", map = 1443, x = 30.0, y = 77.0,
      what = "Waterlogged Footlockers underwater.",
      warn = "Bring something for water breathing." },
    { from = 175, to = 200, name = "Temple of Atal'Hakkar", zone = "Swamp of Sorrows", map = 1435, x = 69.0, y = 53.0,
      what = "Mossy Footlockers around the sunken temple. Open from 175." },
    { from = 225, to = 300, name = "The Slag Pit", zone = "Searing Gorge", map = 1427, x = 41.0, y = 54.0,
      what = "Dented Footlockers in the cave in the middle. Lower ones need 200, upper ones need 225 and give points to 300." },
    { from = 225, to = 300, name = "Lost Rigger Cove", zone = "Tanaris", map = 1446, x = 72.0, y = 46.5,
      what = "Dented Footlockers, if the Slag Pit is busy." },
    { from = 225, to = 250, name = "Bay of Storms", zone = "Azshara", map = 1447, x = 53.0, y = 42.0,
      what = "Mossy Footlockers. A harder alternative." },
    { from = 250, to = 265, name = "Shadowforge Lock", zone = "Blackrock Depths",
      what = "The lock inside Blackrock Depths gives points up to 265.",
      warn = "Dungeon: reset the instance to pick it again." },
    { from = 265, to = 300, name = "Tyr's Hand", zone = "Eastern Plaguelands", map = 1423, x = 84.0, y = 79.0,
      what = "Scarlet Footlockers.",
      warn = "Elite mobs, so take care." },
}
for _, r in ipairs(ns.LockRoute) do r.spot = r.name end

-- Words that suggest someone wants a lockbox opened (lower case, matched anywhere in the message)
ns.RequestWords = {
    "lockpick", "lock pick", "lockbox", "lock box", "junkbox", "junk box", "pick a lock", "pick my",
    "open my box", "open a box", "need a rogue", "need rogue", "lf rogue", "any rogue", "rogue to open",
    "schlossknacker", "schließkassette", -- German
}

-- Towns that count as safe areas, by area ID so they work in every language
-- (checked against the Classic 1.15.7 AreaTable).
ns.TownAreas = {
    [87] = "Goldshire", [69] = "Lakeshire", [108] = "Sentinel Hill", [42] = "Darkshire",
    [35] = "Booty Bay", [117] = "Grom'gol Base Camp", [99] = "Rebel Camp", [131] = "Kharanos",
    [144] = "Thelsamar", [150] = "Menethil Harbor", [271] = "Southshore", [272] = "Tarren Mill",
    [321] = "Hammerfall", [320] = "Refuge Pointe", [159] = "Brill", [228] = "The Sepulcher",
    [348] = "Aerie Peak", [3317] = "Revantusk Village", [75] = "Stonard", [1438] = "Nethergarde Keep",
    [2418] = "Morgan's Vigil", [251] = "Flame Crest", [1446] = "Thorium Point", [340] = "Kargath",
    [3197] = "Chillwind Camp", [2268] = "Light's Hope Chapel",
    [362] = "Razor Hill", [367] = "Sen'jin Village", [380] = "The Crossroads", [378] = "Camp Taurajo",
    [222] = "Bloodhoof Village", [392] = "Ratchet", [415] = "Astranaar", [442] = "Auberdine",
    [186] = "Dolanaar", [702] = "Rut'theran Village", [431] = "Splintertree Post", [2897] = "Zoram'gar Outpost",
    [460] = "Sun Rock Retreat", [467] = "Stonetalon Peak", [608] = "Nijel's Point", [2408] = "Shadowprey Village",
    [513] = "Theramore Isle", [496] = "Brackenwall Village", [484] = "Freewind Post", [489] = "Thalanaar",
    [1116] = "Feathermoon Stronghold", [1099] = "Camp Mojache", [976] = "Gadgetzan", [541] = "Marshal's Refuge",
    [2255] = "Everlook", [1998] = "Talonbranch Glade", [1997] = "Bloodvenom Post", [3425] = "Cenarion Hold",
    [1237] = "Valormok", [2361] = "Nighthaven",
}
