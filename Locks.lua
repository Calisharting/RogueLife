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
local win
local ROW = 20

local function Ago(t)
    local mins = math.floor((GetTime() - t) / 60)
    return mins < 1 and "now" or (mins .. "m ago")
end

-- A pool of simple rows inside a section
local function RowPool(parent, make)
    local pool = { rows = {} }
    function pool:Get(i)
        local r = self.rows[i]
        if not r then r = make(parent); self.rows[i] = r end
        r:Show()
        return r
    end
    function pool:HideFrom(i) for j = i, #self.rows do self.rows[j]:Hide() end end
    return pool
end

local function MakeLocksWindow()
    local S = ns.Style
    win = CreateFrame("Frame", "RogueLifeLocksFrame", UIParent)
    S.Panel(win, true)
    win:SetSize(420, 540)
    win:SetPoint("CENTER")
    win:SetFrameStrata("HIGH")
    win:SetMovable(true)
    win:EnableMouse(true)
    win:RegisterForDrag("LeftButton")
    win:SetScript("OnDragStart", win.StartMoving)
    win:SetScript("OnDragStop", win.StopMovingOrSizing)
    win:SetClampedToScreen(true)
    win:Hide()
    tinsert(UISpecialFrames, "RogueLifeLocksFrame")

    local title = S.Title(win, "Lockpicking")
    title:SetPoint("TOPLEFT", 10, -9)
    local close = S.Button(win, "x", 18, 18, function() win:Hide() end)
    close:SetPoint("TOPRIGHT", -6, -6)

    win.skillBar = S.StatusBar(win, 16)
    win.skillBar:SetPoint("TOPLEFT", 10, -30)
    win.skillBar:SetPoint("TOPRIGHT", -10, -30)

    win.stats = S.Label(win, "", 11)
    win.stats:SetPoint("TOPLEFT", win.skillBar, "BOTTOMLEFT", 0, -8)

    win.duty = S.Button(win, "", 90, 20, function() ns.SetDuty(not ns.db.locks.duty) end)
    win.duty:SetPoint("TOPRIGHT", win.skillBar, "BOTTOMRIGHT", 0, -4)
    win.duty:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine("On duty", unpack(S.accent))
        GameTooltip:AddLine("Watches chat for people asking for a rogue, lists them below and (if you allow it) invites and greets them.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    local advert = S.Button(win, "Advertise", 80, 20, ns.Advertise)
    advert:SetPoint("RIGHT", win.duty, "LEFT", -6, 0)

    -- Scrolling body
    local scroll = CreateFrame("ScrollFrame", nil, win, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 10, -82)
    scroll:SetPoint("BOTTOMRIGHT", -28, 10)
    local body = CreateFrame("Frame", nil, scroll)
    body:SetSize(380, 800)
    scroll:SetScrollChild(body)
    win.body = body

    win.reqTitle = S.Title(body, "Requests")
    win.reqEmpty = S.Label(body, "", 10)
    win.reqPool = RowPool(body, function(parent)
        local r = CreateFrame("Frame", nil, parent)
        r:SetSize(380, ROW)
        r.text = S.Label(r, "", 10)
        r.text:SetPoint("LEFT", 2, 0)
        r.text:SetWidth(250)
        r.text:SetWordWrap(false)
        r.invite = S.Button(r, "Invite", 56, 18, function() ns.Invite(r.name) end)
        r.invite:SetPoint("RIGHT", -24, 0)
        r.dismiss = S.Button(r, "x", 18, 18, function() ns.DismissRequest(r.name) end)
        r.dismiss:SetPoint("RIGHT")
        return r
    end)

    win.holdTitle = S.Title(body, "Holding for others")
    win.holdEmpty = S.Label(body, "", 10)
    win.holdPool = RowPool(body, function(parent)
        local r = CreateFrame("Frame", nil, parent)
        r:SetSize(380, ROW)
        r.text = S.Label(r, "", 10)
        r.text:SetPoint("LEFT", 2, 0)
        r.done = S.Button(r, "Returned", 70, 18, function() ns.ClearHolding(r.index) end)
        r.done:SetPoint("RIGHT")
        return r
    end)

    win.routeTitle = S.Title(body, "Where to level it")
    win.routePool = RowPool(body, function(parent)
        local r = CreateFrame("Frame", nil, parent)
        r:SetSize(380, 34)
        r.head = S.Label(r, "", 11)
        r.head:SetPoint("TOPLEFT", 2, -2)
        r.head:SetWidth(330)
        r.head:SetWordWrap(false)
        r.what = S.Label(r, "", 10)
        r.what:SetPoint("TOPLEFT", r.head, "BOTTOMLEFT", 0, -2)
        r.what:SetWidth(330)
        r.what:SetWordWrap(false)
        r.what:SetTextColor(0.55, 0.55, 0.55)
        r.pin = S.Button(r, "Pin", 36, 18, function() ns.PinSpot(r.route) end)
        r.pin:SetPoint("TOPRIGHT", 0, -2)
        r.pin:HookScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine("Put a pin on your map", unpack(S.accent))
            GameTooltip:AddLine(r.route.what, 1, 1, 1, true)
            GameTooltip:AddLine("Uses TomTom if you have it. The spot is approximate.", 0.6, 0.6, 0.6, true)
            GameTooltip:Show()
        end)
        return r
    end)

    win.histTitle = S.Title(body, "Recent jobs")
    win.histText = S.Label(body, "", 10)
    win.histText:SetWidth(370)
    win.histText:SetSpacing(2)
end

function ns.RefreshLocks()
    if not win or not win:IsShown() then return end
    local S = ns.Style
    local locks = ns.db.locks
    local skill = ns.LockSkill()
    local cap = ns.LockCap()
    win.skillBar.bar:SetMinMaxValues(0, 300)
    win.skillBar.bar:SetValue(skill or 0)
    win.skillBar.text:SetText(skill and ("%d / 300   (cap %d at your level)"):format(skill, cap) or ("Cap at your level: %d"):format(cap))
    win.stats:SetText(("Jobs %d    Tips %s"):format(locks.jobs, locks.tips > 0 and GetCoinTextureString(locks.tips) or "none yet"))
    win.duty.text:SetText(locks.duty and "On duty" or "Off duty")
    win.duty.text:SetTextColor(locks.duty and 0.4 or 0.7, locks.duty and 0.9 or 0.7, locks.duty and 0.4 or 0.7)

    local body = win.body
    local y = 0
    local function Place(frame, h, x)
        frame:ClearAllPoints()
        frame:SetPoint("TOPLEFT", body, "TOPLEFT", x or 0, y)
        y = y - h
    end

    -- Requests
    Place(win.reqTitle, 20)
    local reqs = ns.requests
    if #reqs == 0 then
        win.reqEmpty:Show()
        win.reqEmpty:SetText(locks.duty and "Watching chat. Nobody's asked yet." or "Go on duty to watch chat for requests.")
        win.reqEmpty:SetTextColor(0.5, 0.5, 0.5)
        Place(win.reqEmpty, 18, 2)
    else
        win.reqEmpty:Hide()
    end
    for i, r in ipairs(reqs) do
        local row = win.reqPool:Get(i)
        row.name = r.name
        row.text:SetText(("|cfffff569%s|r %s  |cff777777%s|r"):format(r.name, r.text, Ago(r.time)))
        row.invite.text:SetText(r.invited and "Invited" or "Invite")
        Place(row, ROW + 2)
    end
    win.reqPool:HideFrom(#reqs + 1)

    -- Holding
    y = y - 8
    Place(win.holdTitle, 20)
    local holding = locks.holding
    if #holding == 0 then
        win.holdEmpty:Show()
        win.holdEmpty:SetText("Nothing. Boxes people trade into your bags show up here until you hand them back.")
        win.holdEmpty:SetTextColor(0.5, 0.5, 0.5)
        win.holdEmpty:SetWidth(370)
        Place(win.holdEmpty, 28, 2)
    else
        win.holdEmpty:Hide()
    end
    for i, h in ipairs(holding) do
        local row = win.holdPool:Get(i)
        row.index = i
        row.text:SetText(("%dx %s for |cfffff569%s|r"):format(h.count, ns.ItemName(h.itemID), h.name))
        Place(row, ROW + 2)
    end
    win.holdPool:HideFrom(#holding + 1)

    -- Route
    y = y - 8
    Place(win.routeTitle, 20)
    local current = {}
    for _, r in ipairs(ns.LockSpots(skill)) do current[r] = true end
    for i, r in ipairs(ns.LockRoute) do
        local row = win.routePool:Get(i)
        row.route = r
        local colour = current[r] and "|cfffff569" or ((skill and skill >= r.to) and "|cff555555" or "|cffcccccc")
        row.head:SetText(("%s%d-%d  %s, %s|r"):format(colour, r.from, r.to, r.zone, r.spot))
        row.what:SetText(r.what)
        Place(row, 36)
    end

    -- History
    y = y - 8
    Place(win.histTitle, 20)
    local lines = {}
    for i = 1, math.min(#locks.history, 8) do
        local h = locks.history[i]
        table.insert(lines, ("%s  %d box%s%s"):format(h.name, h.boxes, h.boxes == 1 and "" or "es",
            h.tip > 0 and ("  " .. GetCoinTextureString(h.tip)) or ""))
    end
    win.histText:SetText(#lines > 0 and table.concat(lines, "\n") or "No jobs yet.")
    Place(win.histText, (win.histText:GetStringHeight() or 14) + 10, 2)

    body:SetHeight(-y + 10)
end

function RogueLife_ToggleLocks()
    if not win then MakeLocksWindow() end
    if win:IsShown() then win:Hide() else win:Show(); ns.RefreshLocks() end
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
_G["BINDING_NAME_CLICK RogueLifeApplyButton:LeftButton"] = "Apply queue: next poison or stone"
_G["BINDING_NAME_CLICK RogueLifeLockButton:LeftButton"] = "Pick Lock (trade window or bags)"
BINDING_NAME_ROGUELIFE_TOGGLE_LOCKS = "Show lockpicking window"
