-- Rogue Life supplies: what you're carrying against your minimums (shown in the settings window),
-- and a nudge in chat as soon as anything drops below your minimum.
local _, ns = ...

------------------------------------------------------------
-- What to track: the active set's poisons and stones, powders you use, and extra items
------------------------------------------------------------
function ns.TrackedSupplies()
    local db = ns.db
    local counts, best = ns.ScanBags()
    local out = {}
    local set = ns.ActiveSet()
    if set and ns.HasPoisonSkill() then
        local seen = {}
        for _, kind in ipairs({ "poison", "stone" }) do
            for _, hand in ipairs({ set.mh, set.oh }) do
                local key = hand[kind]
                if key and key ~= "none" and not seen[key] then
                    seen[key] = true
                    local fam = ns.Family(key)
                    if fam then
                        table.insert(out, {
                            key = "fam:" .. key,
                            name = fam.displayName or fam.name,
                            icon = best[key] and ns.ItemIcon(best[key].itemID) or ns.ItemIcon(fam.ids[#fam.ids]),
                            have = counts[key] or 0,
                            want = kind == "poison" and db.stock.poison or db.stock.stone,
                        })
                    end
                end
            end
        end
    end
    for _, p in ipairs(ns.Powders) do
        local cfg = db.powders[p.key]
        if cfg.enabled and ns.KnowsSpell(p.spell, p.spellName) then
            table.insert(out, { key = "item:" .. p.id, name = ns.ItemName(p.id), icon = ns.ItemIcon(p.id),
                have = ns.ItemCount(p.id), want = cfg.min })
        end
    end
    local extra = {}
    for id in pairs(db.items) do table.insert(extra, id) end
    table.sort(extra)
    for _, id in ipairs(extra) do
        table.insert(out, { key = "item:" .. id, name = ns.ItemName(id), icon = ns.ItemIcon(id),
            have = ns.ItemCount(id), want = db.items[id] })
    end
    return out
end

-- Stock is shown in the settings window (Supplies tab); these keep older calls working
function ns.LayoutSupplies() end
function ns.UpdateSupplies()
    if ns.RefreshOptions then ns.RefreshOptions() end
end

------------------------------------------------------------
-- Running-low nudges: tell you once when something drops below your minimum
------------------------------------------------------------
local wasShort = nil
local function CheckLow()
    if not ns.db or not ns.db.enabled then return end
    local now = {}
    local newly = {}
    for _, e in ipairs(ns.TrackedSupplies()) do
        if e.have < e.want then
            now[e.key] = true
            if wasShort and not wasShort[e.key] then
                table.insert(newly, ("%s (%d/%d)"):format(e.name, e.have, e.want))
            end
        end
    end
    -- The first scan after login only records the state; you get the town reminder for that
    if wasShort and #newly > 0 and ns.db.lowNudge ~= false then
        ns.Print("running low: " .. table.concat(newly, ", ") .. ". Pick some up next time you're in town.")
    end
    wasShort = now
end

local pending = false
local function Queue()
    if pending then return end
    pending = true
    C_Timer.After(1, function()
        pending = false
        ns.UpdateSupplies()
        CheckLow()
    end)
end

ns.On("ADDON_READY", function()
    if ns.db.lowNudge == nil then ns.db.lowNudge = true end
end)
ns.On("PLAYER_ENTERING_WORLD", Queue)
ns.On("BAG_UPDATE_DELAYED", Queue)
ns.On("LEARNED_SPELL_IN_TAB", Queue)
ns.On("SPELLS_CHANGED", Queue)
