-- Rogue Life lockpicking: skill guide, lockbox service (advertise + trade pick), junkbox opener
local _, ns = ...

local TRADE_SLOT = TRADE_ENCHANT_SLOT or 7 -- the "Will not be traded" slot
local LOCKED_TEXT = LOCKED or "Locked"

------------------------------------------------------------
-- Skill and route
------------------------------------------------------------
function ns.LockSkill()
    return ns.GetSkill(ns.SKILL_LOCKPICKING, "Lockpicking")
end

function ns.LockCap()
    return math.min(UnitLevel("player") * 5, 300)
end

-- Route entries that still give points at this skill, best first
function ns.LockSpots(skill)
    local spots = {}
    for _, r in ipairs(ns.LockRoute) do
        if not skill or (skill >= r.from and skill < r.to) then table.insert(spots, r) end
    end
    return spots
end

-- "Requires Lockpicking (175)" in the player's language, built from the game's own format string
local REQUIRES_PATTERN
local function RequiredSkill(text)
    if not REQUIRES_PATTERN then
        local fmt = ITEM_MIN_SKILL or "Requires %s (%d)"
        fmt = fmt:gsub("([%(%)%.%-%+%[%]])", "%%%1"):gsub("%%s", ".+"):gsub("%%d", "(%%d+)")
        REQUIRES_PATTERN = "^" .. fmt .. "$"
    end
    return tonumber(text:match(REQUIRES_PATTERN))
end

-- Reads a tooltip's lines: is it locked, and what skill does it need?
local function LockInfo(data)
    if not data or not data.lines then return false end
    local locked, required = false, nil
    for _, line in ipairs(data.lines) do
        local text = line.leftText
        if text then
            if text == LOCKED_TEXT then locked = true end
            required = required or RequiredSkill(text)
        end
    end
    return locked, required
end

ns.LockInfo = LockInfo

------------------------------------------------------------
-- Pick Lock button: trade window first, then lockboxes in your own bags
------------------------------------------------------------
local lockButton
local tradeLocked, tradeRequired = false, nil
local pickedInTrade = false
local tradeMoney = 0

local function PickLockName()
    return ns.SpellName(ns.SPELL_PICK_LOCK) or "Pick Lock"
end

-- Lockboxes you can pick now, and boxes you've already picked that are waiting to be opened
local function ScanBagLockboxes(skill)
    local pick, open = {}, {}
    local known = ns.acct.lockboxes
    for bag = 0, ns.LAST_BAG do
        for slot = 1, C_Container.GetContainerNumSlots(bag) do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            if info and info.itemID and C_TooltipInfo and C_TooltipInfo.GetBagItem then
                local locked, required = LockInfo(C_TooltipInfo.GetBagItem(bag, slot))
                if locked then
                    known[info.itemID] = true
                    if not skill or not required or required <= skill then
                        table.insert(pick, { bag = bag, slot = slot, itemID = info.itemID })
                    end
                elseif known[info.itemID] then
                    table.insert(open, { bag = bag, slot = slot, itemID = info.itemID })
                end
            end
        end
    end
    return pick, open
end

local lockPreview = false

-- In unlock mode the Pick Lock button shows and can be dragged on its own
function ns.SetLockButtonUnlocked(unlocked)
    if not lockButton then return end
    lockButton.unlocked = unlocked
    if unlocked then
        lockButton:Show()
        lockButton.icon:SetTexture(136058)
        ns.Style.SetBorder(lockButton, ns.Style.accent)
    else
        ns.UpdateLockButton()
    end
end

function ns.PreviewLockButton(on)
    if not lockButton then return end
    lockPreview = on
    if on then
        lockButton:Show()
        lockButton.icon:SetTexture(ns.ItemIcon(16885))
        lockButton.label:SetText(3)
        ns.Style.SetBorder(lockButton, ns.Style.accent)
    else
        ns.UpdateLockButton()
    end
end

function ns.UpdateLockButton()
    local b = lockButton
    if not b or InCombatLockdown() or lockPreview then return end
    if b.unlocked then return end
    local skill = ns.LockSkill()
    b.mode = nil
    if not ns.KnowsSpell(ns.SPELL_PICK_LOCK, "Pick Lock") then
        b:Hide()
        return
    end

    if tradeLocked and TradeFrame and TradeFrame:IsShown() then
        b.mode = "trade"
        b:SetAttribute("macrotext", ("/cast %s\n/click TradeRecipientItem%dItemButton"):format(PickLockName(), TRADE_SLOT))
        b.icon:SetTexture(GetTradeTargetItemInfo and select(2, GetTradeTargetItemInfo(TRADE_SLOT)) or 136058)
        b.label:SetText("")
        ns.Style.SetBorder(b, ns.Style.accent)
        b:Show()
        return
    end

    local pick, open = ScanBagLockboxes(skill)
    if #open > 0 then
        -- Picked boxes first: one click opens them
        local box = open[1]
        b.mode, b.itemID, b.pending = "open", box.itemID, #open
        b:SetAttribute("macrotext", ("/use %d %d"):format(box.bag, box.slot))
        b.icon:SetTexture(ns.ItemIcon(box.itemID))
        b.label:SetText(#open)
        ns.Style.SetBorder(b, ns.Style.good)
        b:Show()
    elseif #pick > 0 then
        local box = pick[1]
        b.mode, b.itemID, b.pending = "bag", box.itemID, #pick
        b:SetAttribute("macrotext", ("/cast %s\n/use %d %d"):format(PickLockName(), box.bag, box.slot))
        b.icon:SetTexture(ns.ItemIcon(box.itemID))
        b.label:SetText(#pick)
        ns.Style.SetBorder(b, ns.Style.accent)
        b:Show()
    else
        b:SetAttribute("macrotext", "")
        b:Hide()
    end
end

------------------------------------------------------------
-- Trade window
------------------------------------------------------------
local function CheckTradeSlot()
    local wasLocked = tradeLocked
    tradeLocked, tradeRequired = false, nil
    if C_TooltipInfo and C_TooltipInfo.GetTradeTargetItem then
        tradeLocked, tradeRequired = LockInfo(C_TooltipInfo.GetTradeTargetItem(TRADE_SLOT))
    end
    if tradeLocked and not wasLocked then
        local skill = ns.LockSkill()
        if tradeRequired and skill and tradeRequired > skill then
            ns.Print(("that lockbox needs %d Lockpicking and you have %d."):format(tradeRequired, skill))
        else
            ns.Print("lockbox in the trade window. Click the Pick Lock button (or your key) to open it.")
            if ns.db.sound then PlaySound(SOUNDKIT.READY_CHECK or 8960, "Master") end
        end
        if lockButton and not InCombatLockdown() then
            lockButton:ClearAllPoints()
            lockButton:SetPoint("TOPLEFT", TradeFrame, "TOPRIGHT", 8, -60)
        end
    end
    ns.UpdateLockButton()
end

local function RestoreLockButtonPosition()
    if not lockButton or InCombatLockdown() then return end
    local saved = ns.db.button["RogueLifeLockButton"]
    lockButton:ClearAllPoints()
    if saved then
        lockButton:SetPoint(saved[1], UIParent, saved[2], saved[3], saved[4])
    else
        lockButton:SetPoint("LEFT", RogueLifeBar, "RIGHT", 6, 7)
    end
end

ns.On("TRADE_SHOW", function()
    pickedInTrade, tradeMoney = false, 0
    CheckTradeSlot()
end)
ns.On("TRADE_TARGET_ITEM_CHANGED", function(slot)
    if slot == TRADE_SLOT then CheckTradeSlot() end
end)
ns.On("TRADE_MONEY_CHANGED", function()
    tradeMoney = GetTargetTradeMoney and GetTargetTradeMoney() or 0
end)
ns.On("TRADE_ACCEPT_UPDATE", function()
    tradeMoney = GetTargetTradeMoney and GetTargetTradeMoney() or tradeMoney
end)
ns.On("UNIT_SPELLCAST_SUCCEEDED", function(unit, _, spellID)
    if unit == "player" and TradeFrame and TradeFrame:IsShown()
        and (spellID == ns.SPELL_PICK_LOCK or ns.SpellName(spellID) == PickLockName()) then
        pickedInTrade = true
    end
end)
ns.On("UI_INFO_MESSAGE", function(_, message)
    if message == ERR_TRADE_COMPLETE then
        ns.ServiceTradeComplete(pickedInTrade, tradeMoney or 0)
        pickedInTrade = false
    end
end)
ns.On("TRADE_CLOSED", function()
    tradeLocked = false
    RestoreLockButtonPosition()
    C_Timer.After(0.2, ns.UpdateLockButton)
end)

------------------------------------------------------------
-- Skill-up messages: tell you when to move on
------------------------------------------------------------
local lastSpotKey
local function SpotKey(skill)
    local spots = ns.LockSpots(skill)
    return spots[1] and (spots[1].zone .. spots[1].spot) or "none", spots[1]
end

ns.On("CHAT_MSG_SKILL", function()
    local skill = ns.LockSkill()
    if not skill then return end
    local key, spot = SpotKey(skill)
    if lastSpotKey and key ~= lastSpotKey and spot then
        ns.Print(("Lockpicking %d: time to move on. Next stop: %s, %s."):format(skill, spot.zone, spot.spot))
    end
    lastSpotKey = key
    if skill >= ns.LockCap() and skill < 300 then
        ns.Print(("Lockpicking is at your cap (%d). It goes up by 5 each level."):format(skill))
    end
    if ns.RefreshLocks then ns.RefreshLocks() end
end)

------------------------------------------------------------
-- Map pins
------------------------------------------------------------
function ns.PinSpot(r)
    if not r or not r.map then return end
    local title = r.zone .. ": " .. r.spot
    if TomTom and TomTom.AddWaypoint then
        TomTom:AddWaypoint(r.map, r.x / 100, r.y / 100, { title = title, persistent = false })
        ns.Print("TomTom arrow set for " .. title .. ".")
        return
    end
    if C_Map and C_Map.SetUserWaypoint and UiMapPoint then
        if C_Map.CanSetUserWaypointOnMap and not C_Map.CanSetUserWaypointOnMap(r.map) then
            ns.Print("can't place a pin on that map.")
            return
        end
        C_Map.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(r.map, r.x / 100, r.y / 100))
        if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then C_SuperTrack.SetSuperTrackedUserWaypoint(true) end
        ns.Print(("map pin set: %s (about %.0f, %.0f)."):format(title, r.x, r.y))
    else
        ns.Print(("head to %s, around %.0f, %.0f."):format(title, r.x, r.y))
    end
end

function ns.PinBestSpot()
    local spots = ns.LockSpots(ns.LockSkill())
    if spots[1] then ns.PinSpot(spots[1]) else ns.Print("no lockpicking spot for your skill.") end
end

------------------------------------------------------------
-- Advertising
------------------------------------------------------------
local lastAdvert = 0
function ns.Advertise()
    local locks = ns.db.locks
    local wait = locks.cooldown - (GetTime() - lastAdvert)
    if lastAdvert > 0 and wait > 0 then
        ns.Print(("wait %d more seconds before advertising again."):format(math.ceil(wait)))
        return
    end
    local skill = ns.LockSkill()
    local msg = locks.advert:gsub("%%skill%%", skill and tostring(skill) or "")
    local send = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
    local _, channelName = GetChannelName(locks.channel)
    if not channelName then
        ns.Print(("you're not in chat channel %d. Change it in the options."):format(locks.channel))
        return
    end
    send(msg, "CHANNEL", nil, locks.channel)
    lastAdvert = GetTime()
end

------------------------------------------------------------
-- Lockpicking window
------------------------------------------------------------
-- The lockpicking screen lives in the main window (MainWindow.lua)
function ns.ScanAllLockboxes()
    local out = {}
    local skill = ns.LockSkill()
    for bag = 0, ns.LAST_BAG do
        for slot = 1, C_Container.GetContainerNumSlots(bag) do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            if info and info.itemID and C_TooltipInfo and C_TooltipInfo.GetBagItem then
                local locked, required = LockInfo(C_TooltipInfo.GetBagItem(bag, slot))
                if locked then
                    table.insert(out, { itemID = info.itemID, count = info.stackCount or 1, required = required,
                        canPick = (not skill or not required or required <= skill) })
                end
            end
        end
    end
    return out
end

------------------------------------------------------------
-- Set up
------------------------------------------------------------
ns.On("ADDON_READY", function()
    ns.acct.lockboxes = ns.acct.lockboxes or {}
    lockButton = ns.MakeActionButton("RogueLifeLockButton", { "LEFT", RogueLifeBar, "RIGHT", 6, 7 })
    lockButton:SetScript("OnDragStart", function(self)
        if (self.unlocked or IsShiftKeyDown()) and not InCombatLockdown() then self:StartMoving() end
    end)
    lockButton:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine("Pick Lock", unpack(ns.Style.accent))
        if self.mode == "trade" then
            GameTooltip:AddLine("Click to pick the lockbox in the trade window.", 0.4, 1, 0.4, true)
        elseif self.mode == "bag" then
            GameTooltip:AddLine(("Click to pick %s (%d to pick)."):format(ns.ItemName(self.itemID), self.pending or 1), 0.4, 1, 0.4, true)
        elseif self.mode == "open" then
            GameTooltip:AddLine(("Click to open %s (%d picked and ready)."):format(ns.ItemName(self.itemID), self.pending or 1), 0.4, 1, 0.4, true)
        end
        if self.unlocked then GameTooltip:AddLine("Drag to move.", 1, 1, 1) end
        GameTooltip:AddLine("Bind a key under Keybindings > AddOns.", 0.6, 0.6, 0.6, true)
        GameTooltip:Show()
    end)
    lockButton:SetScript("OnLeave", GameTooltip_Hide)
    lockButton:Hide()
    lastSpotKey = SpotKey(ns.LockSkill())
end)

ns.On("ADDON_READY", function()
    ns.db.locks.history = ns.db.locks.history or {}
    ns.db.locks.holding = ns.db.locks.holding or {}
end)

-- Key binding labels
BINDING_HEADER_ROGUELIFE = "Rogue Life"
_G["BINDING_NAME_CLICK RogueLifeApplyButton:LeftButton"] = "Apply next poison or stone"
_G["BINDING_NAME_CLICK RogueLifeLockButton:LeftButton"] = "Pick Lock (trade window or bags)"
BINDING_NAME_ROGUELIFE_TOGGLE_LOCKS = "Show lockpicking window"
