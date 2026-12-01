-- Rogue Life weapons: what's on each blade, warnings, and the one-click apply button
local _, ns = ...

local HANDS = {
    { slot = 16, key = "mh", label = "Main hand" },
    { slot = 17, key = "oh", label = "Off hand" },
}
local WEAPON_CLASS = (Enum and Enum.ItemClass and Enum.ItemClass.Weapon) or 2
local GetInstant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant

------------------------------------------------------------
-- Reading the weapons
------------------------------------------------------------
-- Poisons found on the player as auras (in case Forever shows them as buffs, not weapon enchants)
local function AuraPoisons()
    local found = {}
    if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
        for i = 1, 40 do
            local aura = C_UnitAuras.GetAuraDataByIndex("player", i, "HELPFUL")
            if not aura then break end
            local ok, fam = pcall(ns.TextHasPoison, aura.name) -- names can be hidden in combat on Midnight clients
            if ok and fam then found[fam.key] = aura end
        end
    end
    return found
end

function ns.ScanHand(slot)
    local itemID = GetInventoryItemID("player", slot)
    if not itemID then return nil end
    local _, _, _, _, _, classID = GetInstant(itemID)
    if classID ~= WEAPON_CLASS then return nil end -- shield or off-hand item

    local hasMH, mhExp, mhCharges, _, hasOH, ohExp, ohCharges = GetWeaponEnchantInfo()
    local has, expires, charges
    if slot == 16 then has, expires, charges = hasMH, mhExp, mhCharges else has, expires, charges = hasOH, ohExp, ohCharges end

    local res = { itemID = itemID, hasEnchant = has and true or false }
    if has then
        res.minutes = expires and expires / 60000
        res.charges = charges
    end

    -- The weapon tooltip shows temporary enchants in green, e.g. "Instant Poison VI (29 min)"
    local data = C_TooltipInfo and C_TooltipInfo.GetInventoryItem and C_TooltipInfo.GetInventoryItem("player", slot)
    if data and data.lines then
        for _, line in ipairs(data.lines) do
            local text = line.leftText
            local fam = ns.TextHasPoison(text)
            if fam then res.poison = fam end
            local stone = ns.TextHasStone(text)
            if stone then res.stone = stone end
        end
    end
    if has and not res.poison and not res.stone then res.unknownEnchant = true end
    return res
end

-- What the active set still needs, per hand. Returns a list of {hand, kind, fam, reason, low}
function ns.WeaponNeeds()
    local db = ns.db
    local set = ns.ActiveSet()
    local needs = {}
    if not set or not ns.HasPoisonSkill() then return needs end
    local auras = AuraPoisons()

    for _, hand in ipairs(HANDS) do
        local scan = ns.ScanHand(hand.slot)
        local want = set[hand.key]
        if scan and want then
            local fam = want.poison ~= "none" and ns.Family(want.poison)
            if fam then
                local present = scan.poison or auras[fam.key]
                if not present then
                    table.insert(needs, { hand = hand, kind = "poison", fam = fam, reason = "no poison" })
                elseif scan.poison and scan.minutes and scan.minutes < db.weapons.minMinutes then
                    table.insert(needs, { hand = hand, kind = "poison", fam = fam, low = true,
                        reason = ("%s, %d min left"):format(scan.poison.displayName, math.floor(scan.minutes)) })
                elseif scan.poison and scan.charges and scan.charges > 0 and scan.charges < db.weapons.minCharges then
                    table.insert(needs, { hand = hand, kind = "poison", fam = fam, low = true,
                        reason = ("%s, %d charges left"):format(scan.poison.displayName, scan.charges) })
                end
            end
            local stoneFam = want.stone ~= "none" and ns.Family(want.stone)
            if stoneFam and not scan.stone and not scan.unknownEnchant then
                table.insert(needs, { hand = hand, kind = "stone", fam = stoneFam, reason = "no " .. stoneFam.displayName:lower() })
            end
        end
    end
    return needs
end

function ns.WeaponProblems()
    if not ns.db.weapons.warn then return {} end
    local out = {}
    for _, need in ipairs(ns.WeaponNeeds()) do
        table.insert(out, need.hand.label .. ": " .. need.reason)
    end
    return out
end

function ns.WeaponStatusLines()
    local lines = {}
    for _, hand in ipairs(HANDS) do
        local scan = ns.ScanHand(hand.slot)
        if not scan then
            table.insert(lines, hand.label .. ": no weapon")
        else
            local parts = {}
            if scan.poison then table.insert(parts, scan.poison.displayName) end
            if scan.stone then table.insert(parts, scan.stone.displayName) end
            if scan.unknownEnchant then table.insert(parts, "something applied") end
            local extra = ""
            if scan.minutes then extra = (" (%d min"):format(math.floor(scan.minutes)) .. ((scan.charges and scan.charges > 0) and (", %d charges)"):format(scan.charges) or ")") end
            table.insert(lines, hand.label .. ": " .. (#parts > 0 and table.concat(parts, " + ") or "nothing") .. extra)
        end
    end
    return lines
end

-- Prints exactly what the game reports, so problems on Forever can be diagnosed
function ns.DebugWeapons()
    ns.Print("weapon debug:")
    print("  GetWeaponEnchantInfo:", GetWeaponEnchantInfo())
    for _, hand in ipairs(HANDS) do
        local data = C_TooltipInfo and C_TooltipInfo.GetInventoryItem and C_TooltipInfo.GetInventoryItem("player", hand.slot)
        print("  " .. hand.label .. " tooltip:")
        if data and data.lines then
            for _, line in ipairs(data.lines) do
                if line.leftText then print("    " .. line.leftText) end
            end
        end
    end
    local auras = {}
    if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
        for i = 1, 40 do
            local aura = C_UnitAuras.GetAuraDataByIndex("player", i, "HELPFUL")
            if not aura then break end
            table.insert(auras, tostring(aura.name) .. " (" .. tostring(aura.spellId) .. ")")
        end
    end
    print("  Buffs: " .. (#auras > 0 and table.concat(auras, ", ") or "none"))
    print("  Poisons skill: " .. tostring(ns.GetSkill(ns.SKILL_POISONS, "Poisons")))
end

------------------------------------------------------------
-- Apply button (secure, so it works with a click or key binding)
------------------------------------------------------------
local applyButton
local pendingUpdate = false

function ns.NextApplyAction()
    local _, best = ns.ScanBags()
    for _, need in ipairs(ns.WeaponNeeds()) do
        local item = best[need.fam.key]
        if item then
            return { slot = need.hand.slot, itemID = item.itemID, need = need }
        end
    end
end

local function UpdateApplyButton()
    local b = applyButton
    if not b then return end
    local action = ns.NextApplyAction()
    b.action = action
    if action then
        b:SetAttribute("macrotext", ("/use item:%d\n/use %d"):format(action.itemID, action.slot))
        b.icon:SetTexture(ns.ItemIcon(action.itemID))
        b.icon:SetDesaturated(false)
        b.label:SetText(action.slot == 16 and "MH" or "OH")
        b.glow:Show()
    else
        b:SetAttribute("macrotext", "")
        b.icon:SetTexture("Interface\\Icons\\Ability_Rogue_DualWeild")
        b.icon:SetDesaturated(true)
        b.label:SetText("")
        b.glow:Hide()
    end
    if ns.db.button.show then b:Show() else b:Hide() end
end

function ns.UpdateButtons()
    if InCombatLockdown() then pendingUpdate = true; return end
    UpdateApplyButton()
    if ns.UpdateLockButton then ns.UpdateLockButton() end
end

-- Shared look for the two action buttons
function ns.MakeActionButton(name, defaultPoint)
    local b = CreateFrame("Button", name, UIParent, "SecureActionButtonTemplate")
    b:SetSize(40, 40)
    b:RegisterForClicks("AnyUp", "AnyDown")
    b:SetAttribute("type", "macro")
    b:SetAttribute("macrotext", "")
    b:SetMovable(true)
    b:SetClampedToScreen(true)
    b:RegisterForDrag("LeftButton")
    b:SetScript("OnDragStart", function(self)
        if IsShiftKeyDown() and not InCombatLockdown() then self:StartMoving() end
    end)
    b:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, rel, x, y = self:GetPoint()
        ns.db.button[name] = { point, rel, x, y }
    end)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetAllPoints()
    b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    b.border = b:CreateTexture(nil, "OVERLAY")
    b.border:SetTexture("Interface\\Buttons\\UI-Quickslot2")
    b.border:SetPoint("CENTER")
    b.border:SetSize(66, 66)
    b.glow = b:CreateTexture(nil, "OVERLAY")
    b.glow:SetTexture("Interface\\Buttons\\CheckButtonHilight")
    b.glow:SetBlendMode("ADD")
    b.glow:SetAllPoints()
    b.glow:Hide()
    b.label = b:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
    b.label:SetPoint("BOTTOMRIGHT", -2, 2)
    b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")

    local saved = ns.db.button[name]
    b:ClearAllPoints()
    if saved then
        b:SetPoint(saved[1], UIParent, saved[2], saved[3], saved[4])
    else
        b:SetPoint(unpack(defaultPoint))
    end
    return b
end

ns.On("ADDON_READY", function()
    applyButton = ns.MakeActionButton("RogueLifeApplyButton", { "CENTER", UIParent, "CENTER", -230, -160 })
    applyButton:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine("Rogue Life: apply poisons")
        local set = ns.ActiveSet()
        if set then GameTooltip:AddLine("Set: " .. set.name, 1, 1, 1) end
        if self.action then
            GameTooltip:AddLine(("Click to apply %s to your %s."):format(ns.ItemName(self.action.itemID),
                self.action.slot == 16 and "main hand" or "off hand"), 0.4, 1, 0.4, true)
        else
            GameTooltip:AddLine("Nothing to apply right now.", 0.7, 0.7, 0.7)
        end
        for _, line in ipairs(ns.WeaponStatusLines()) do GameTooltip:AddLine(line, 1, 1, 1) end
        GameTooltip:AddLine("Shift-drag to move. Bind a key under Keybindings > AddOns.", 0.6, 0.6, 0.6, true)
        GameTooltip:Show()
    end)
    applyButton:SetScript("OnLeave", GameTooltip_Hide)
    ns.UpdateButtons()
end)

------------------------------------------------------------
-- Refreshing a poison asks "replace X with Y?". Confirm it when it's the same kind of poison.
------------------------------------------------------------
ns.On("REPLACE_ENCHANT", function(existing, replacement)
    local a, b = ns.TextHasPoison(existing), ns.TextHasPoison(replacement)
    if a and b and a == b and ReplaceEnchant then
        local ok = pcall(ReplaceEnchant)
        if ok and StaticPopup_Hide then StaticPopup_Hide("REPLACE_ENCHANT") end
    end
end)

------------------------------------------------------------
-- Keep things up to date
------------------------------------------------------------
local throttle = false
local function QueueUpdate()
    if throttle then return end
    throttle = true
    C_Timer.After(0.5, function()
        throttle = false
        ns.UpdateButtons()
    end)
end

ns.On("BAG_UPDATE_DELAYED", QueueUpdate)
ns.On("UNIT_INVENTORY_CHANGED", function(unit) if unit == "player" then QueueUpdate() end end)
ns.On("PLAYER_EQUIPMENT_CHANGED", QueueUpdate)
ns.On("PLAYER_REGEN_ENABLED", function()
    if pendingUpdate then pendingUpdate = false end
    ns.UpdateButtons()
end)

-- Out of combat, warn when a weapon loses its poison or it's about to run out
local lastWarned = ""
C_Timer.NewTicker(15, function()
    if not ns.db or not ns.db.enabled or not ns.db.weapons.warn then return end
    if InCombatLockdown() or UnitIsDeadOrGhost("player") or UnitOnTaxi("player") then return end
    QueueUpdate() -- enchant timers tick down without an event
    local problems = ns.WeaponProblems()
    local key = table.concat(problems, "|")
    if #problems > 0 and key ~= lastWarned then
        ns.Alert("weapons", table.concat(problems, ". "))
    end
    lastWarned = key
end)
