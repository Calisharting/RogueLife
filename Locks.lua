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

local function FindBagLockbox(skill)
    for bag = 0, ns.LAST_BAG do
        for slot = 1, C_Container.GetContainerNumSlots(bag) do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            if info and info.itemID and C_TooltipInfo and C_TooltipInfo.GetBagItem then
                local locked, required = LockInfo(C_TooltipInfo.GetBagItem(bag, slot))
                if locked and (not skill or not required or required <= skill) then
                    return bag, slot, info.itemID
                end
            end
        end
    end
end

function ns.UpdateLockButton()
    local b = lockButton
    if not b or InCombatLockdown() then return end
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
        b.label:SetText("Trade")
        b.glow:Show()
        b:Show()
        return
    end

    local bag, slot, itemID = FindBagLockbox(skill)
    if bag then
        b.mode = "bag"
        b.itemID = itemID
        b:SetAttribute("macrotext", ("/cast %s\n/use %d %d"):format(PickLockName(), bag, slot))
        b.icon:SetTexture(ns.ItemIcon(itemID))
        b.label:SetText("")
        b.glow:Show()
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
        lockButton:SetPoint("CENTER", UIParent, "CENTER", -180, -160)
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
    if message == ERR_TRADE_COMPLETE and pickedInTrade then
        local locks = ns.db.locks
        locks.jobs = locks.jobs + 1
        locks.tips = locks.tips + (tradeMoney or 0)
        local tip = (tradeMoney or 0) > 0 and (" Tip: " .. GetCoinTextureString(tradeMoney) .. ".") or ""
        ns.Print(("lockbox job done, that's %d so far.%s"):format(locks.jobs, tip))
        pickedInTrade = false
        if ns.RefreshLocks then ns.RefreshLocks() end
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
local win
local function MakeLocksWindow()
    win = CreateFrame("Frame", "RogueLifeLocksFrame", UIParent, "BasicFrameTemplateWithInset")
    win:SetSize(420, 420)
    win:SetPoint("CENTER")
    win:SetMovable(true)
    win:EnableMouse(true)
    win:RegisterForDrag("LeftButton")
    win:SetScript("OnDragStart", win.StartMoving)
    win:SetScript("OnDragStop", win.StopMovingOrSizing)
    win:SetClampedToScreen(true)
    win:Hide()
    tinsert(UISpecialFrames, "RogueLifeLocksFrame") -- close with Escape

    local title = win.TitleText or win:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    if not win.TitleText then title:SetPoint("TOP", 0, -5) end
    title:SetText("Rogue Life: Lockpicking")

    win.skill = win:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    win.skill:SetPoint("TOPLEFT", 16, -36)

    win.stats = win:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    win.stats:SetPoint("TOPLEFT", win.skill, "BOTTOMLEFT", 0, -6)

    local advert = CreateFrame("Button", nil, win, "UIPanelButtonTemplate")
    advert:SetSize(150, 24)
    advert:SetPoint("TOPRIGHT", -14, -34)
    advert:SetText("Advertise in chat")
    advert:SetScript("OnClick", ns.Advertise)
    advert:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine("Advertise your lockpicking")
        local msg = ns.db.locks.advert:gsub("%%skill%%", tostring(ns.LockSkill() or ""))
        GameTooltip:AddLine(msg, 1, 1, 1, true)
        GameTooltip:AddLine(("Sends to channel %d. Change the message in the options."):format(ns.db.locks.channel), 0.6, 0.6, 0.6, true)
        GameTooltip:Show()
    end)
    advert:SetScript("OnLeave", GameTooltip_Hide)

    local header = win:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    header:SetPoint("TOPLEFT", win.stats, "BOTTOMLEFT", 0, -16)
    header:SetText("Where to level it")

    local scroll = CreateFrame("ScrollFrame", nil, win, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 0, -8)
    scroll:SetPoint("BOTTOMRIGHT", -32, 14)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(360, 600)
    scroll:SetScrollChild(content)
    win.route = content:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    win.route:SetPoint("TOPLEFT")
    win.route:SetWidth(355)
    win.route:SetJustifyH("LEFT")
    win.route:SetSpacing(2)
    win.content = content
end

function ns.RefreshLocks()
    if not win or not win:IsShown() then return end
    local skill = ns.LockSkill()
    local cap = ns.LockCap()
    if skill then
        win.skill:SetText(("Lockpicking %d / %d"):format(skill, cap))
    else
        win.skill:SetText(("Lockpicking cap at your level: %d"):format(cap))
    end
    local locks = ns.db.locks
    win.stats:SetText(("Lockboxes opened for others: %d    Tips: %s"):format(locks.jobs,
        locks.tips > 0 and GetCoinTextureString(locks.tips) or "none yet"))

    local lines = {}
    if skill and skill >= cap and skill < 300 then
        table.insert(lines, ("|cffff8800You're at your cap. Level up to raise it by 5 per level.|r\n"))
    end
    local current = {}
    for _, r in ipairs(ns.LockSpots(skill)) do current[r] = true end
    for _, r in ipairs(ns.LockRoute) do
        local colour = current[r] and "|cff33ff33" or ((skill and skill >= r.to) and "|cff777777" or "|cffffffff")
        table.insert(lines, ("%s%d-%d  %s: %s|r\n|cffbbbbbb%s|r\n"):format(colour, r.from, r.to, r.zone, r.spot, r.what))
    end
    table.insert(lines, "|cffbbbbbbTip: Pick Pocket humanoids along the way for extra junkboxes.|r")
    win.route:SetText(table.concat(lines, "\n"))
    win.content:SetHeight(win.route:GetStringHeight() + 10)
end

function RogueLife_ToggleLocks()
    if not win then MakeLocksWindow() end
    if win:IsShown() then win:Hide() else win:Show(); ns.RefreshLocks() end
end

------------------------------------------------------------
-- Set up
------------------------------------------------------------
ns.On("ADDON_READY", function()
    lockButton = ns.MakeActionButton("RogueLifeLockButton", { "CENTER", UIParent, "CENTER", -180, -160 })
    lockButton:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine("Rogue Life: Pick Lock")
        if self.mode == "trade" then
            GameTooltip:AddLine("Click to pick the lockbox in the trade window.", 0.4, 1, 0.4, true)
        elseif self.mode == "bag" then
            GameTooltip:AddLine(("Click to pick %s in your bags."):format(ns.ItemName(self.itemID)), 0.4, 1, 0.4, true)
        end
        GameTooltip:AddLine("Shift-drag to move. Bind a key under Keybindings > AddOns.", 0.6, 0.6, 0.6, true)
        GameTooltip:Show()
    end)
    lockButton:SetScript("OnLeave", GameTooltip_Hide)
    lockButton:Hide()
    lastSpotKey = SpotKey(ns.LockSkill())
end)

-- Key binding labels
BINDING_HEADER_ROGUELIFE = "Rogue Life"
_G["BINDING_NAME_CLICK RogueLifeApplyButton:LeftButton"] = "Apply next poison or stone"
_G["BINDING_NAME_CLICK RogueLifeLockButton:LeftButton"] = "Pick Lock (trade window or bags)"
BINDING_NAME_ROGUELIFE_TOGGLE_LOCKS = "Show lockpicking window"
