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
-- Weapon bar: one crisp icon per hand. Left-click applies, right-click opens the bag menu.
------------------------------------------------------------
local S = ns.Style
local bar, applyButton, flyout
local handButtons = {}
local pendingUpdate = false
local SIZE, GAP = 32, 6

local function FamilyIcon(fam, best)
    if best and best[fam.key] then return ns.ItemIcon(best[fam.key].itemID) end
    return ns.ItemIcon(fam.ids[#fam.ids])
end

function ns.NextApplyAction()
    local _, best = ns.ScanBags()
    for _, need in ipairs(ns.WeaponNeeds()) do
        local item = best[need.fam.key]
        if item then return { slot = need.hand.slot, itemID = item.itemID, need = need } end
    end
end

-- Works out what a hand's button should show and do
local function HandPlan(hand, best, needs)
    local scan = ns.ScanHand(hand.slot)
    if not scan then return nil end
    local set = ns.ActiveSet()
    local want = set and set[hand.key] or {}
    local plan = { scan = scan, state = "ok" }
    for _, need in ipairs(needs) do
        if need.hand.slot == hand.slot then
            plan.state = need.low and "low" or "missing"
            plan.need = need
            if best[need.fam.key] then plan.itemID = best[need.fam.key].itemID end
            break
        end
    end
    -- Nothing needed: clicking refreshes the set's poison
    if not plan.itemID and want.poison and want.poison ~= "none" and best[want.poison] then
        plan.itemID = best[want.poison].itemID
    end
    local fam = scan.poison or (plan.need and plan.need.fam) or (want.poison and ns.Family(want.poison))
    plan.icon = (fam and FamilyIcon(fam, best)) or GetInventoryItemTexture("player", hand.slot)
    return plan
end

local function FormatTime(minutes)
    if not minutes then return "" end
    if minutes >= 1 then return ("%dm"):format(math.floor(minutes)) end
    return ("%ds"):format(math.floor(minutes * 60))
end

local function UpdateTimers()
    local allFine = true
    for _, b in ipairs(handButtons) do
        if b:IsShown() and b.plan then
            local ok, hasMH, mhExp, mhCh, _, hasOH, ohExp, ohCh = pcall(GetWeaponEnchantInfo)
            local has, exp, ch
            if ok then
                if b.hand.slot == 16 then has, exp, ch = hasMH, mhExp, mhCh else has, exp, ch = hasOH, ohExp, ohCh end
            end
            local minutes = has and exp and exp / 60000 or nil
            b.timer:SetText(b.plan.scan.poison and FormatTime(minutes) or "")
            b.count:SetText((has and ch and ch > 0) and ch or "")
            local state = b.plan.state
            if state == "ok" and b.plan.scan.poison and minutes and minutes < ns.db.weapons.minMinutes then state = "low" end
            if state == "missing" then
                S.SetBorder(b, S.bad); b.icon:SetDesaturated(true); b.timer:SetTextColor(unpack(S.bad))
            elseif state == "low" then
                S.SetBorder(b, S.low); b.icon:SetDesaturated(false); b.timer:SetTextColor(unpack(S.low))
            else
                S.SetBorder(b, S.border); b.icon:SetDesaturated(false); b.timer:SetTextColor(1, 1, 1)
            end
            if state ~= "ok" then allFine = false end
        end
    end
    if bar then
        bar:SetAlpha((ns.db.bar.fade and allFine) and ns.db.bar.fadeAlpha or 1)
    end
end

local function UpdateBar()
    if not bar then return end
    local _, best = ns.ScanBags()
    local needs = ns.WeaponNeeds()
    local shown = 0
    for _, b in ipairs(handButtons) do
        local plan = ns.HasPoisonSkill() and HandPlan(b.hand, best, needs)
        b.plan = plan or nil
        if plan then
            b.icon:SetTexture(plan.icon)
            b:SetAttribute("macrotext1", plan.itemID and ("/use item:%d\n/use %d"):format(plan.itemID, b.hand.slot) or "")
            b:Show()
            shown = shown + 1
        else
            b:SetAttribute("macrotext1", "")
            b:Hide()
        end
    end
    if ns.db.bar.show and shown > 0 then bar:Show() else bar:Hide() end
    -- Hidden button kept for the "apply next" key binding
    local action = ns.NextApplyAction()
    applyButton:SetAttribute("macrotext", action and ("/use item:%d\n/use %d"):format(action.itemID, action.slot) or "")
    UpdateTimers()
end

function ns.UpdateButtons()
    if InCombatLockdown() then pendingUpdate = true; return end
    UpdateBar()
    if ns.UpdateLockButton then ns.UpdateLockButton() end
end

------------------------------------------------------------
-- Bag menu (flyout) of every poison and stone you're carrying
------------------------------------------------------------
local flyoutButtons = {}
local function HideFlyout()
    if flyout and not InCombatLockdown() then flyout:Hide() end
end

local function ShowFlyout(owner)
    if InCombatLockdown() then return end
    if flyout:IsShown() and flyout.owner == owner then flyout:Hide(); return end
    local _, best = ns.ScanBags()
    local entries = {}
    for _, list in ipairs({ ns.Poisons, ns.Stones }) do
        for _, fam in ipairs(list) do
            if best[fam.key] then table.insert(entries, best[fam.key].itemID) end
        end
    end
    if #entries == 0 then ns.Print("no poisons or stones in your bags."); return end
    for i, itemID in ipairs(entries) do
        local fb = flyoutButtons[i]
        if not fb then
            fb = S.IconButton("RogueLifeFlyout" .. i, flyout, "SecureActionButtonTemplate", SIZE - 4)
            fb:RegisterForClicks("AnyUp", "AnyDown")
            fb:SetAttribute("type1", "macro")
            fb:HookScript("OnClick", function() C_Timer.After(0, HideFlyout) end)
            fb:SetScript("OnEnter", function(self)
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:SetItemByID(self.itemID)
                GameTooltip:Show()
            end)
            fb:SetScript("OnLeave", GameTooltip_Hide)
            flyoutButtons[i] = fb
        end
        fb.itemID = itemID
        fb.icon:SetTexture(ns.ItemIcon(itemID))
        fb.count:SetText(ns.ItemCount(itemID))
        fb:SetAttribute("macrotext1", ("/use item:%d\n/use %d"):format(itemID, owner.hand.slot))
        fb:ClearAllPoints()
        fb:SetPoint("BOTTOM", flyout, "BOTTOM", 0, 4 + (i - 1) * (SIZE))
        fb:Show()
    end
    for i = #entries + 1, #flyoutButtons do flyoutButtons[i]:Hide() end
    flyout:SetSize(SIZE + 4, #entries * SIZE + 4)
    flyout:ClearAllPoints()
    flyout:SetPoint("BOTTOM", owner, "TOP", 0, 4)
    flyout.owner = owner
    flyout:Show()
end

------------------------------------------------------------
-- Slow weapon in main hand?
------------------------------------------------------------
function ns.SlowWeaponAdvice()
    local mh, oh = GetInventoryItemID("player", 16), GetInventoryItemID("player", 17)
    if not mh or not oh then return nil end
    local _, _, _, mhLoc, _, mhClass, mhSub = GetInstant(mh)
    local _, _, _, ohLoc, _, ohClass, ohSub = GetInstant(oh)
    if mhLoc ~= "INVTYPE_WEAPON" or ohLoc ~= "INVTYPE_WEAPON" or mhSub ~= ohSub then return nil end
    local mhSpeed, ohSpeed = UnitAttackSpeed("player")
    if mhSpeed and ohSpeed and ohSpeed > mhSpeed + 0.05 then
        return ("Your slower weapon is in your off hand (%.1f vs %.1f). Type /rl swap to swap them."):format(ohSpeed, mhSpeed)
    end
end

function ns.SwapWeapons()
    if InCombatLockdown() then ns.Print("can't swap weapons in combat."); return end
    PickupInventoryItem(16)
    PickupInventoryItem(17)
    ClearCursor()
end

local lastAdvice
ns.On("PLAYER_EQUIPMENT_CHANGED", function(slot)
    if slot ~= 16 and slot ~= 17 then return end
    C_Timer.After(0.5, function()
        local advice = ns.SlowWeaponAdvice()
        if advice and advice ~= lastAdvice then ns.Print(advice) end
        lastAdvice = advice
    end)
end)

------------------------------------------------------------
-- Build the bar
------------------------------------------------------------
local function SaveBarPosition()
    local point, _, rel, x, y = bar:GetPoint()
    ns.db.bar.point = { point, rel, x, y }
end

-- Used by the Pick Lock button in Locks.lua
function ns.MakeActionButton(name, defaultPoint)
    local b = S.IconButton(name, UIParent, "SecureActionButtonTemplate", SIZE)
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
    local saved = ns.db.button[name]
    b:ClearAllPoints()
    if saved then b:SetPoint(saved[1], UIParent, saved[2], saved[3], saved[4]) else b:SetPoint(unpack(defaultPoint)) end
    return b
end

ns.On("ADDON_READY", function()
    ns.db.bar = ns.db.bar or {}
    local cfg = ns.db.bar
    if cfg.show == nil then cfg.show = true end
    if cfg.fade == nil then cfg.fade = true end
    cfg.fadeAlpha = cfg.fadeAlpha or 0.5
    cfg.scale = cfg.scale or 1

    bar = CreateFrame("Frame", "RogueLifeBar", UIParent)
    bar:SetSize(SIZE * 2 + GAP, SIZE + 14)
    bar:SetMovable(true)
    bar:SetClampedToScreen(true)
    bar:SetScale(cfg.scale)
    if cfg.point then
        bar:SetPoint(cfg.point[1], UIParent, cfg.point[2], cfg.point[3], cfg.point[4])
    else
        bar:SetPoint("CENTER", UIParent, "CENTER", 0, -200)
    end

    for i, hand in ipairs(HANDS) do
        local b = S.IconButton(i == 1 and "RogueLifeMHButton" or "RogueLifeOHButton", bar, "SecureActionButtonTemplate", SIZE)
        b.hand = hand
        b:RegisterForClicks("AnyUp", "AnyDown")
        b:SetAttribute("type1", "macro")
        b:SetPoint("TOPLEFT", (i - 1) * (SIZE + GAP), 0)
        b:RegisterForDrag("LeftButton")
        b:SetScript("OnDragStart", function()
            if IsShiftKeyDown() and not InCombatLockdown() then bar:StartMoving() end
        end)
        b:SetScript("OnDragStop", function() bar:StopMovingOrSizing(); SaveBarPosition() end)
        b:HookScript("OnClick", function(self, mouse, down)
            if mouse == "RightButton" and not down then ShowFlyout(self) end
        end)
        b:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:AddLine(hand.label, unpack(S.accent))
            local set = ns.ActiveSet()
            if set then GameTooltip:AddLine("Set: " .. set.name, 1, 1, 1) end
            for _, line in ipairs(ns.WeaponStatusLines()) do
                if line:find(hand.label, 1, true) == 1 then GameTooltip:AddLine(line, 0.8, 0.8, 0.8) end
            end
            if self.plan and self.plan.need then
                GameTooltip:AddLine(self.plan.need.reason, unpack(self.plan.state == "low" and S.low or S.bad))
            end
            if self.plan and self.plan.itemID then
                GameTooltip:AddLine("Left-click: apply " .. ns.ItemName(self.plan.itemID), 0.6, 0.6, 0.6)
            end
            GameTooltip:AddLine("Right-click: choose from your bags", 0.6, 0.6, 0.6)
            GameTooltip:AddLine("Shift-drag: move", 0.6, 0.6, 0.6)
            if hand.slot == 16 then
                local advice = ns.SlowWeaponAdvice()
                if advice then GameTooltip:AddLine(advice, unpack(S.low)) end
            end
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave", GameTooltip_Hide)
        handButtons[i] = b
    end

    flyout = CreateFrame("Frame", "RogueLifeFlyout", UIParent)
    S.Panel(flyout, true)
    flyout:SetFrameStrata("DIALOG")
    flyout:Hide()

    applyButton = CreateFrame("Button", "RogueLifeApplyButton", UIParent, "SecureActionButtonTemplate")
    applyButton:RegisterForClicks("AnyUp", "AnyDown")
    applyButton:SetAttribute("type", "macro")
    applyButton:SetAttribute("macrotext", "")
    applyButton:Hide()

    local elapsed = 0
    bar:SetScript("OnUpdate", function(_, dt)
        elapsed = elapsed + dt
        if elapsed >= 0.5 then elapsed = 0; UpdateTimers() end
    end)
    ns.UpdateButtons()
end)

function ns.SetBarScale(scale)
    ns.db.bar.scale = scale
    if bar and not InCombatLockdown() then bar:SetScale(scale) end
end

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
ns.On("PLAYER_REGEN_DISABLED", function()
    if flyout then flyout:Hide() end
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
