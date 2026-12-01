-- Rogue Life supplies: a small strip under the weapon bar showing what you're carrying,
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

------------------------------------------------------------
-- The strip
------------------------------------------------------------
local strip
local icons = {}
local ICON = 20

local function GetIcon(i)
    local S = ns.Style
    local b = icons[i]
    if not b then
        b = S.IconButton(nil, strip, nil, ICON)
        b.count:ClearAllPoints()
        b.count:SetPoint("BOTTOMRIGHT", 0, 1)
        S.Font(b.count, 9)
        b:SetScript("OnEnter", function(self)
            local e = self.entry
            if not e then return end
            GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
            GameTooltip:AddLine(e.name, unpack(S.accent))
            GameTooltip:AddLine(("You have %d. You want at least %d."):format(e.have, e.want), 1, 1, 1)
            if e.have < e.want then GameTooltip:AddLine("Pick some up next time you're at a vendor.", 1, 0.6, 0) end
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", GameTooltip_Hide)
        icons[i] = b
    end
    return b
end

function ns.LayoutSupplies()
    if not strip then return end
    local bar = RogueLifeBar
    strip:ClearAllPoints()
    if ns.db.bar.vertical then
        strip:SetPoint("TOPLEFT", bar, "TOPRIGHT", 6, 0)
    else
        strip:SetPoint("TOPLEFT", bar, "BOTTOMLEFT", 0, -4)
    end
end

function ns.UpdateSupplies()
    if not strip then return end
    if not ns.db.bar.supplies then strip:Hide(); return end
    local S = ns.Style
    local list = ns.TrackedSupplies()
    local vertical = ns.db.bar.vertical
    for i, e in ipairs(list) do
        local b = GetIcon(i)
        b.entry = e
        b.icon:SetTexture(e.icon)
        b.count:SetText(e.have)
        local short = e.have < e.want
        b.count:SetTextColor(short and 1 or 1, short and 0.35 or 1, short and 0.35 or 1)
        S.SetBorder(b, short and S.bad or S.border)
        b.icon:SetDesaturated(e.have == 0)
        b:ClearAllPoints()
        if vertical then
            b:SetPoint("TOPLEFT", 0, -(i - 1) * (ICON + 3))
        else
            b:SetPoint("TOPLEFT", (i - 1) * (ICON + 3), 0)
        end
        b:Show()
    end
    for i = #list + 1, #icons do icons[i]:Hide() end
    strip:SetShown(#list > 0)
    if vertical then strip:SetSize(ICON, math.max(#list, 1) * (ICON + 3)) else strip:SetSize(math.max(#list, 1) * (ICON + 3), ICON) end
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
    strip = CreateFrame("Frame", "RogueLifeSupplies", RogueLifeBar)
    strip:SetSize(ICON, ICON)
    ns.LayoutSupplies()
    ns.UpdateSupplies()
end)
ns.On("PLAYER_ENTERING_WORLD", Queue)
ns.On("BAG_UPDATE_DELAYED", Queue)
ns.On("LEARNED_SPELL_IN_TAB", Queue)
ns.On("SPELLS_CHANGED", Queue)
