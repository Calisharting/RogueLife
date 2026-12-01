-- Rogue Life core: settings, item and skill helpers, safe areas, restock reminders, slash commands
local ADDON_NAME, ns = ...

local GetMetadata = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
ns.version = (GetMetadata and GetMetadata(ADDON_NAME, "Version")) or "?"
if ns.version:find("@", 1, true) then ns.version = "dev" end

------------------------------------------------------------
-- Settings
------------------------------------------------------------
local CHAR_DEFAULTS = {
    enabled     = true,
    raidWarning = true,
    sound       = true,
    cooldown    = 300,
    triggers    = { rested = true, sanctuary = true, towns = true, custom = true },
    stock       = { poison = 10, stone = 5 },
    powders     = { blinding = { enabled = true, min = 10 }, flash = { enabled = true, min = 5 } },
    weapons     = { warn = true, minMinutes = 5, minCharges = 15, announce = true },
    button      = { show = true, scale = 1 },
    minimap     = { hide = false, angle = 200 },
    activeSet   = 1,
    locks = {
        advert   = "Rogue here, happy to open your lockboxes! Lockpicking %skill%. Trade me the box, tips welcome.",
        channel  = 2,
        cooldown = 60,
        jobs     = 0,
        tips     = 0,          -- copper
        duty       = false,    -- watch chat for requests
        autoInvite = true,     -- invite and greet when a request is spotted (only while on duty)
        autoThank  = true,     -- whisper thanks after a tip
        autoLeave  = false,    -- leave the group after the job
        greet   = "Hi %name%, I can open that for you. Trade me and put the box in the bottom slot (Will not be traded).",
        thanks  = "Thanks %name%, enjoy the loot!",
        tooHigh = "Sorry %name%, that box needs %need% Lockpicking and I'm at %skill%.",
        history = {},
        holding = {},
    },
    vendor = { show = true, autoBuyPowders = false, reagents = true },
    onboard = { dismissed = false, setChosen = false, barPlaced = false, dutyTried = false },
}

-- Seeded once, never merged back in (so deleted sets and items stay deleted)
local CHAR_SEEDS = {
    items = {},
    sets = {
        { name = "Levelling", mh = { poison = "instant", stone = "none" }, oh = { poison = "instant", stone = "none" } },
        { name = "Dungeons",  mh = { poison = "instant", stone = "none" }, oh = { poison = "deadly",  stone = "none" } },
        { name = "PvP",       mh = { poison = "instant", stone = "none" }, oh = { poison = "crippling", stone = "none" } },
    },
}

local ACCOUNT_DEFAULTS = { areas = {}, locations = {}, lockboxes = {} }

local function ApplyDefaults(dst, src)
    for k, v in pairs(src) do
        if type(v) == "table" then
            if type(dst[k]) ~= "table" then dst[k] = {} end
            ApplyDefaults(dst[k], v)
        elseif dst[k] == nil then
            dst[k] = v
        end
    end
end

local function CopyTable(t)
    local c = {}
    for k, v in pairs(t) do c[k] = type(v) == "table" and CopyTable(v) or v end
    return c
end

local function InitDB()
    RogueLifeDB = RogueLifeDB or {}
    RogueLifeCharDB = RogueLifeCharDB or {}
    ApplyDefaults(RogueLifeDB, ACCOUNT_DEFAULTS)
    ApplyDefaults(RogueLifeCharDB, CHAR_DEFAULTS)
    for k, v in pairs(CHAR_SEEDS) do
        if type(RogueLifeCharDB[k]) ~= "table" then RogueLifeCharDB[k] = CopyTable(v) end
    end
    ns.db, ns.acct = RogueLifeCharDB, RogueLifeDB
    if not ns.db.sets[ns.db.activeSet] then ns.db.activeSet = 1 end
end

------------------------------------------------------------
-- Small helpers
------------------------------------------------------------
local PREFIX = "|cfffff569Rogue Life:|r "
function ns.Print(msg) print(PREFIX .. msg) end

ns.LAST_BAG = NUM_BAG_SLOTS or 4

local GetItemNameFn = (C_Item and C_Item.GetItemNameByID) or function(id) return (GetItemInfo(id)) end
local GetItemCountFn = (C_Item and C_Item.GetItemCount) or GetItemCount

function ns.SpellName(id)
    if C_Spell and C_Spell.GetSpellName then return C_Spell.GetSpellName(id) end
    if GetSpellInfo then return (GetSpellInfo(id)) end
end

function ns.ItemName(id)
    local name = GetItemNameFn(id)
    if not name and C_Item and C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(id) end
    return name or ("item " .. id)
end

function ns.ItemCount(id) return GetItemCountFn(id) or 0 end

function ns.ItemIcon(id)
    return (C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(id)) or 134400
end

function ns.KnowsSpell(id, englishName)
    if IsPlayerSpell and IsPlayerSpell(id) then return true end
    if IsSpellKnown and IsSpellKnown(id) then return true end
    -- Forever may use different spell IDs, so also look the name up in the spellbook
    local name = ns.SpellName(id) or englishName
    if name and C_Spell and C_Spell.GetSpellInfo then
        local ok, info = pcall(C_Spell.GetSpellInfo, name)
        if ok and info then return true end
    elseif name and GetSpellInfo and GetSpellInfo(name) then
        return true
    end
    return false
end

-- Skill level for a skill line (Lockpicking, Poisons), trying modern then classic APIs
function ns.GetSkill(skillLineID, englishName)
    if GetProfessions and GetProfessionInfo then
        for _, idx in pairs({ GetProfessions() }) do
            if idx then
                local name, _, rank, maxRank, _, _, line = GetProfessionInfo(idx)
                if line == skillLineID or name == englishName then return rank, maxRank end
            end
        end
    end
    if GetNumSkillLines and GetSkillLineInfo then
        for i = 1, GetNumSkillLines() do
            local name, isHeader, _, rank, _, _, maxRank = GetSkillLineInfo(i)
            if not isHeader and name == englishName then return rank, maxRank end
        end
    end
    return nil
end

function ns.HasPoisonSkill()
    local rank = ns.GetSkill(ns.SKILL_POISONS, "Poisons")
    if rank then return rank > 0 end
    return UnitLevel("player") >= 20 -- couldn't read the skill; poisons unlock from 20
end

------------------------------------------------------------
-- Matching items to poison and stone families
------------------------------------------------------------
local idToFamily = {}
local familyByKey = {}

local function IndexFamilies()
    for _, list in ipairs({ ns.Poisons, ns.Stones }) do
        for _, fam in ipairs(list) do
            familyByKey[fam.key] = fam
            fam.names = { fam.name:lower() }
            for rank, id in ipairs(fam.ids) do idToFamily[id] = { fam = fam, rank = rank } end
        end
    end
    -- Poison rank 1 has no numeral, so its name in the player's language is the family name
    for _, fam in ipairs(ns.Poisons) do
        local localName = GetItemNameFn(fam.ids[1])
        if localName and localName:lower() ~= fam.names[1] then
            table.insert(fam.names, localName:lower())
        end
        fam.displayName = localName or fam.name
    end
    for _, fam in ipairs(ns.Stones) do fam.displayName = fam.name end
end

function ns.Family(key) return familyByKey[key] end

local function NameMatches(fam, name)
    name = name:lower()
    for _, n in ipairs(fam.names) do
        if name:find(n, 1, true) then return true end
    end
end

-- Returns the family and a rough rank for an item, or nil
function ns.ClassifyItem(itemID, itemName)
    local known = idToFamily[itemID]
    if known then return known.fam, known.rank end
    itemName = itemName or GetItemNameFn(itemID)
    if not itemName then return nil end
    for key, fam in pairs(familyByKey) do
        if NameMatches(fam, itemName) then
            local _, _, _, ilvl = (C_Item and C_Item.GetItemInfo or GetItemInfo)(itemID)
            return fam, (ilvl or 0) / 10
        end
    end
end

-- Does a line of text (tooltip, aura name) mention this poison family?
function ns.TextHasPoison(text)
    if not text then return nil end
    for _, fam in ipairs(ns.Poisons) do
        if NameMatches(fam, text) then return fam end
    end
end

function ns.TextHasStone(text)
    if not text then return nil end
    for _, fam in ipairs(ns.Stones) do
        if text:find(fam.enchantText, 1, true) then return fam end
    end
end

-- Counts and best item per family in your bags
function ns.ScanBags()
    local counts, best = {}, {}
    for bag = 0, ns.LAST_BAG do
        for slot = 1, C_Container.GetContainerNumSlots(bag) do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            if info and info.itemID then
                local fam, rank = ns.ClassifyItem(info.itemID, info.itemName)
                if fam then
                    counts[fam.key] = (counts[fam.key] or 0) + (info.stackCount or 1)
                    local usable = not (C_Item and C_Item.IsUsableItem) or C_Item.IsUsableItem(info.itemID)
                    if usable and (not best[fam.key] or rank > best[fam.key].rank) then
                        best[fam.key] = { itemID = info.itemID, rank = rank }
                    end
                end
            end
        end
    end
    return counts, best
end

------------------------------------------------------------
-- Safe areas (same approach as Remind Me: area IDs, so every language works)
------------------------------------------------------------
local function AreaName(id)
    local name = C_Map and C_Map.GetAreaInfo and C_Map.GetAreaInfo(id)
    if name then name = strtrim(name) end
    if name == "" then name = nil end
    return name
end

local townNames, customNames = {}, {}
function ns.RebuildSafeNames()
    wipe(townNames)
    wipe(customNames)
    for id, english in pairs(ns.TownAreas) do townNames[AreaName(id) or english] = true end
    for id in pairs(ns.acct.areas) do
        local name = AreaName(id)
        if name then customNames[name] = true end
    end
    for name in pairs(ns.acct.locations) do customNames[name] = true end
end

function ns.CurrentLocationName()
    local sub = GetSubZoneText()
    if sub and sub ~= "" then return sub end
    return GetZoneText()
end

function ns.AddCurrentSpot()
    local name = ns.CurrentLocationName()
    if not name or name == "" then return end
    local found = false
    if C_Map and C_Map.GetAreaInfo then
        for id = 1, 30000 do
            if AreaName(id) == name then ns.acct.areas[id] = true; found = true end
        end
    end
    if not found then ns.acct.locations[name] = true end
    ns.RebuildSafeNames()
    ns.ResetArea()
    return name
end

function ns.GetCustomSpots()
    local spots, order = {}, {}
    local function entry(name)
        if not spots[name] then spots[name] = { name = name, ids = {} }; table.insert(order, name) end
        return spots[name]
    end
    for id in pairs(ns.acct.areas) do table.insert(entry(AreaName(id) or ("area " .. id)).ids, id) end
    for name in pairs(ns.acct.locations) do entry(name) end
    table.sort(order)
    local list = {}
    for _, name in ipairs(order) do table.insert(list, spots[name]) end
    return list
end

function ns.RemoveSpot(spot)
    for _, id in ipairs(spot.ids) do ns.acct.areas[id] = nil end
    ns.acct.locations[spot.name] = nil
    ns.RebuildSafeNames()
    ns.ResetArea()
end

local function ZonePvPType()
    if C_PvP and C_PvP.GetZonePVPInfo then return (C_PvP.GetZonePVPInfo()) end
    if GetZonePVPInfo then return (GetZonePVPInfo()) end
end

function ns.IsSafe()
    local t = ns.db.triggers
    if t.rested and IsResting() then return true end
    if t.sanctuary and ZonePvPType() == "sanctuary" then return true end
    local sub, zone = GetSubZoneText(), GetZoneText()
    if t.towns and townNames[sub] then return true end
    if t.custom and (customNames[sub] or customNames[zone]) then return true end
    return false
end

------------------------------------------------------------
-- Active poison set
------------------------------------------------------------
function ns.ActiveSet() return ns.db.sets[ns.db.activeSet] end

function ns.SetActive(index)
    if ns.db.sets[index] then
        ns.db.activeSet = index
        ns.db.onboard.setChosen = true
        ns.Print("using poison set: " .. ns.db.sets[index].name)
        if ns.UpdateButtons then ns.UpdateButtons() end
        if ns.RefreshOptions then ns.RefreshOptions() end
    end
end

------------------------------------------------------------
-- Restock check
------------------------------------------------------------
function ns.GetShortages()
    local db = ns.db
    local counts = ns.ScanBags()
    local short = {}
    local set = ns.ActiveSet()

    if set and ns.HasPoisonSkill() then
        local seen = {}
        for _, hand in ipairs({ set.mh, set.oh }) do
            for _, kind in ipairs({ "poison", "stone" }) do
                local key = hand[kind]
                if key and key ~= "none" and not seen[key] then
                    seen[key] = true
                    local fam = familyByKey[key]
                    local want = kind == "poison" and db.stock.poison or db.stock.stone
                    local have = counts[key] or 0
                    if fam and have < want then
                        table.insert(short, ("%s (%d/%d)"):format(fam.displayName, have, want))
                    end
                end
            end
        end
    end

    for _, p in ipairs(ns.Powders) do
        local cfg = db.powders[p.key]
        if cfg.enabled and ns.KnowsSpell(p.spell, p.spellName) then
            local have = ns.ItemCount(p.id)
            if have < cfg.min then
                table.insert(short, ("%s (%d/%d)"):format(ns.ItemName(p.id), have, cfg.min))
            end
        end
    end

    for id, want in pairs(db.items) do
        local have = ns.ItemCount(id)
        if have < want then table.insert(short, ("%s (%d/%d)"):format(ns.ItemName(id), have, want)) end
    end
    return short
end

------------------------------------------------------------
-- Alerts
------------------------------------------------------------
local lastAlert = {}
function ns.Alert(kind, msg, force)
    local db = ns.db
    if not force and lastAlert[kind] and (GetTime() - lastAlert[kind]) < db.cooldown then return end
    lastAlert[kind] = GetTime()
    if db.raidWarning then RaidNotice_AddMessage(RaidWarningFrame, msg, ChatTypeInfo["RAID_WARNING"]) end
    ns.Print(msg)
    if db.sound then PlaySound(SOUNDKIT.RAID_WARNING, "Master") end
end

function ns.CheckTown(force)
    if not ns.db.enabled and not force then return end
    local short = ns.GetShortages()
    local weapons = ns.WeaponProblems and ns.WeaponProblems() or {}
    if #short > 0 then
        ns.Alert("restock", "Restock: " .. table.concat(short, ", "), force)
    end
    if #weapons > 0 then
        ns.Alert("weapons", table.concat(weapons, ". "), force)
    end
    if force and #short == 0 and #weapons == 0 then
        ns.Print("All good: stocked up and your weapons are ready.")
    end
end

------------------------------------------------------------
-- Events (other files hook in with ns.On)
------------------------------------------------------------
local handlers = {}
local frame = CreateFrame("Frame")
function ns.On(event, fn)
    if not handlers[event] then
        handlers[event] = {}
        if event ~= "ADDON_READY" then frame:RegisterEvent(event) end
    end
    table.insert(handlers[event], fn)
end
local function Fire(event, ...)
    for _, fn in ipairs(handlers[event] or {}) do fn(...) end
end

local wasSafe = false
local pendingTown = false

local function OnAreaChanged()
    local safe = ns.IsSafe()
    if safe and not wasSafe then
        C_Timer.After(2, function()
            if not ns.IsSafe() then return end
            if InCombatLockdown() then pendingTown = true else ns.CheckTown(false) end
        end)
    end
    wasSafe = safe
end

function ns.ResetArea() wasSafe = ns.IsSafe() end

-- Rogue Life only runs on rogues. On any other class it switches itself off completely.
local function IsRogue()
    local _, class = UnitClass("player")
    return class == "ROGUE", class ~= nil
end

local function Start()
    InitDB()
    IndexFamilies()
    ns.RebuildSafeNames()
    Fire("ADDON_READY")
end

local function Disable()
    ns.disabled = true
    frame:UnregisterAllEvents()
    frame:SetScript("OnEvent", nil)
end

frame:RegisterEvent("ADDON_LOADED")
frame:SetScript("OnEvent", function(_, event, ...)
    if event == "ADDON_LOADED" then
        if ... ~= ADDON_NAME then return end
        local rogue, known = IsRogue()
        if known then
            if rogue then Start() else Disable() end
        else
            -- Class not available yet: decide at login
            frame:RegisterEvent("PLAYER_LOGIN")
            ns.waitingForClass = true
        end
        return
    end
    if event == "PLAYER_LOGIN" and ns.waitingForClass then
        ns.waitingForClass = false
        if IsRogue() then Start() else Disable(); return end
    end
    if ns.disabled or not ns.db then return end
    Fire(event, ...)
end)

ns.On("PLAYER_ENTERING_WORLD", function(isInitialLogin, isReload)
    IndexFamilies() -- item names may only be available now
    ns.RebuildSafeNames()
    if isInitialLogin or isReload then wasSafe = ns.IsSafe() else OnAreaChanged() end
end)
for _, e in ipairs({ "PLAYER_UPDATE_RESTING", "ZONE_CHANGED", "ZONE_CHANGED_INDOORS", "ZONE_CHANGED_NEW_AREA" }) do
    ns.On(e, OnAreaChanged)
end
ns.On("PLAYER_REGEN_ENABLED", function()
    if pendingTown then
        pendingTown = false
        if ns.IsSafe() then ns.CheckTown(false) end
    end
end)

------------------------------------------------------------
-- Slash commands
------------------------------------------------------------
function RogueLife_OnAddonCompartmentClick()
    if ns.disabled then ns.Print("Rogue Life is only for rogues, so it's switched off on this character."); return end
    if ns.OpenOptions then ns.OpenOptions() end
end

local function ShowHelp()
    ns.Print("commands:")
    print("  /rl                   open the options")
    print("  /rl locks             lockpicking guide and service window")
    print("  /rl set <name or n>   switch poison set")
    print("  /rl status            what you're carrying and what's on your weapons")
    print("  /rl test              run the town check now")
    print("  /rl add <item> <n>    track an extra item")
    print("  /rl here              count where I'm standing as a safe area")
    print("  /rl setup             getting started steps")
    print("  /rl topup             buy everything you're short of at this vendor")
    print("  /rl duty              go on or off duty for lockpicking requests")
    print("  /rl pin               pin the best lockpicking spot on your map")
    print("  /rl unlock / lock      move and resize the bar (scroll to resize)")
    print("  /rl preview           show every state of the weapon bar")
    print("  /rl vertical          stack the bar vertically (/rl horizontal to undo)")
    print("  /rl swap              swap main hand and off hand weapons")
    print("  /rl minimap           show or hide the minimap button")
    print("  /rl debug             show what the game reports about your weapons")
    print("  Key bindings: Esc > Options > Keybindings > AddOns > Rogue Life")
end

SLASH_ROGUELIFE1 = "/rl"
SLASH_ROGUELIFE2 = "/roguelife"
SlashCmdList["ROGUELIFE"] = function(input)
    if ns.disabled or not ns.db then
        ns.Print("Rogue Life is only for rogues, so it's switched off on this character.")
        return
    end
    input = strtrim(input or "")
    local cmd, rest = input:match("^(%S*)%s*(.-)$")
    cmd = cmd:lower()
    local db = ns.db

    if cmd == "" or cmd == "options" or cmd == "config" then
        ns.OpenOptions()
    elseif cmd == "locks" or cmd == "lockpicking" or cmd == "lp" then
        RogueLife_ToggleLocks()
    elseif cmd == "set" then
        local n = tonumber(rest)
        if not n then
            for i, s in ipairs(db.sets) do
                if s.name:lower() == rest:lower() then n = i end
            end
        end
        if n and db.sets[n] then
            ns.SetActive(n)
        else
            ns.Print("your sets:")
            for i, s in ipairs(db.sets) do print(("  %d. %s%s"):format(i, s.name, i == db.activeSet and " (active)" or "")) end
        end
    elseif cmd == "status" then
        local short = ns.GetShortages()
        ns.Print(#short > 0 and ("short of " .. table.concat(short, ", ")) or "fully stocked.")
        for _, line in ipairs(ns.WeaponStatusLines()) do print("  " .. line) end
    elseif cmd == "test" then
        ns.CheckTown(true)
    elseif cmd == "add" then
        local itemText, count = rest:match("^(.-)%s+(%d+)$")
        if not itemText or itemText == "" then itemText, count = rest, nil end
        local id = ns.ResolveItem(itemText)
        if id then
            db.items[id] = tonumber(count) or 1
            ns.Print(("will remind you to carry %d x %s."):format(db.items[id], ns.ItemName(id)))
            if ns.RefreshOptions then ns.RefreshOptions() end
        else
            ns.Print("couldn't find that item. Try shift-clicking it from your bags.")
        end
    elseif cmd == "here" then
        local name = ns.AddCurrentSpot()
        if name then ns.Print(name .. " now counts as a safe area.") end
        if ns.RefreshOptions then ns.RefreshOptions() end
    elseif cmd == "minimap" then
        ns.db.minimap.hide = not ns.db.minimap.hide
        ns.UpdateMinimapButton()
        ns.Print("minimap button " .. (ns.db.minimap.hide and "hidden. Type /rl minimap to bring it back." or "shown."))
        if ns.RefreshOptions then ns.RefreshOptions() end
    elseif cmd == "debug" then
        ns.DebugWeapons()
    elseif cmd == "setup" or cmd == "start" then
        ns.OpenOptions("start")
    elseif cmd == "topup" or cmd == "buy" then
        ns.TopUp()
    elseif cmd == "duty" then
        ns.SetDuty(not ns.db.locks.duty)
    elseif cmd == "pin" then
        ns.PinBestSpot()
    elseif cmd == "unlock" or cmd == "move" then
        ns.SetUnlocked(true)
    elseif cmd == "lock" then
        ns.SetUnlocked(false)
    elseif cmd == "preview" then
        ns.PreviewLook()
    elseif cmd == "vertical" or cmd == "horizontal" then
        ns.db.bar.vertical = (cmd == "vertical")
        ns.LayoutBar()
        if ns.RefreshOptions then ns.RefreshOptions() end
    elseif cmd == "swap" then
        ns.SwapWeapons()
    else
        ShowHelp()
    end
end

-- Turns a link, item ID or item name into an item ID
function ns.ResolveItem(text)
    text = strtrim(text or "")
    if text == "" then return nil end
    local id = text:match("item:(%d+)") or text:match("^(%d+)$")
    if id then return tonumber(id) end
    local wanted = text:lower()
    for bag = 0, ns.LAST_BAG do
        for slot = 1, C_Container.GetContainerNumSlots(bag) do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            if info and info.itemID then
                local name = info.itemName or GetItemNameFn(info.itemID)
                if name and name:lower() == wanted then return info.itemID end
            end
        end
    end
    local GetInstant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    return (GetInstant(text))
end
