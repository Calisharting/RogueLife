-- Rogue Life lockpicking service: spot requests in chat, invite and greet, thank tippers,
-- remember boxes you're holding for people, and keep a job history.
local _, ns = ...

local REQUEST_TTL = 600   -- requests drop off after 10 minutes
local HISTORY_MAX = 50

ns.requests = {}
local replied = {}        -- name -> time we last auto-replied "too high"
local thanked = {}        -- name -> time we last thanked

local function Short(name)
    if not name then return nil end
    if Ambiguate then return Ambiguate(name, "short") end
    return (name:gsub("%-.*$", ""))
end

local function Fill(text, name, need)
    local skill = ns.LockSkill()
    return (text:gsub("%%name%%", name or ""):gsub("%%skill%%", skill and tostring(skill) or "")
        :gsub("%%need%%", need and tostring(need) or ""))
end

local function Whisper(name, text)
    local send = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
    pcall(send, text, "WHISPER", nil, name)
end

------------------------------------------------------------
-- Spotting requests
------------------------------------------------------------
local IGNORE = { "wts", "selling", "lfw", "lf work", "lockpicking service", "rogue here", "can open" }

function ns.IsLockRequest(text)
    local t = text:lower()
    for _, w in ipairs(IGNORE) do if t:find(w, 1, true) then return false end end
    for _, w in ipairs(ns.RequestWords) do
        if t:find(w, 1, true) then return true end
    end
    return false
end

-- "need 250", "275 skill", "lockpicking 225" -> 250
local function NeededSkill(text)
    for n in text:gmatch("(%d%d%d?)") do
        local v = tonumber(n)
        if v and v >= 1 and v <= 300 then return v end
    end
end

local function PruneRequests()
    local now = GetTime()
    for i = #ns.requests, 1, -1 do
        if now - ns.requests[i].time > REQUEST_TTL then table.remove(ns.requests, i) end
    end
end

function ns.Invite(name)
    local invite = (C_PartyInfo and C_PartyInfo.InviteUnit) or InviteUnit
    if invite then pcall(invite, name) end
    Whisper(name, Fill(ns.db.locks.greet, name))
    for _, r in ipairs(ns.requests) do if r.name == name then r.invited = true end end
    if ns.RefreshLocks then ns.RefreshLocks() end
end

function ns.DismissRequest(name)
    for i = #ns.requests, 1, -1 do
        if ns.requests[i].name == name then table.remove(ns.requests, i) end
    end
    if ns.RefreshLocks then ns.RefreshLocks() end
end

local function OnChat(kind, text, sender)
    local locks = ns.db and ns.db.locks
    if not locks or not locks.duty or not text or not sender then return end
    local name = Short(sender)
    if name == UnitName("player") then return end
    if not ns.IsLockRequest(text) then return end

    local skill = ns.LockSkill()
    local need = NeededSkill(text)
    if need and skill and need > skill then
        -- Only answer whispers; never reply in public channels
        if kind == "WHISPER" and (not replied[name] or GetTime() - replied[name] > 600) then
            replied[name] = GetTime()
            Whisper(name, Fill(locks.tooHigh, name, need))
        end
        return
    end

    PruneRequests()
    local existing
    for _, r in ipairs(ns.requests) do if r.name == name then existing = r end end
    if existing then
        existing.text, existing.time = text, GetTime()
    else
        table.insert(ns.requests, { name = name, text = text, time = GetTime(), kind = kind, need = need })
        ns.Print(("|cfffff569%s|r wants a lockbox opened: \"%s\""):format(name, text))
        if ns.db.sound then PlaySound(SOUNDKIT.TELL_MESSAGE or 3081, "Master") end
        if locks.autoInvite then ns.Invite(name) end
    end
    if ns.RefreshLocks then ns.RefreshLocks() end
end

for _, e in ipairs({ "CHAT_MSG_CHANNEL", "CHAT_MSG_SAY", "CHAT_MSG_YELL", "CHAT_MSG_WHISPER", "CHAT_MSG_GUILD" }) do
    local kind = e:gsub("CHAT_MSG_", "")
    ns.On(e, function(text, sender) OnChat(kind, text, sender) end)
end

function ns.SetDuty(on)
    ns.db.locks.duty = on
    if on then ns.db.onboard.dutyTried = true end
    ns.Print(on and "on duty: watching chat for lockbox requests." or "off duty.")
    if ns.RefreshLocks then ns.RefreshLocks() end
    if ns.RefreshOptions then ns.RefreshOptions() end
end

------------------------------------------------------------
-- Trades: boxes handed to you, boxes handed back, tips, thanks
------------------------------------------------------------
local customer
local incoming, outgoing = {}, {}

local function ItemIDFromLink(link) return link and tonumber(link:match("item:(%d+)")) end

ns.On("TRADE_SHOW", function()
    customer = Short(UnitName("NPC"))
    wipe(incoming); wipe(outgoing)
    if not customer then return end
    local held = ns.HoldingFor(customer)
    if #held > 0 then
        local parts = {}
        for _, h in ipairs(held) do table.insert(parts, ("%dx %s"):format(h.count, ns.ItemName(h.itemID))) end
        ns.Print(("you're holding %s for %s. Put them in the trade to hand them back."):format(table.concat(parts, ", "), customer))
    end
end)

-- Snapshot what's in the trade once both sides accept
ns.On("TRADE_ACCEPT_UPDATE", function()
    wipe(incoming); wipe(outgoing)
    for slot = 1, 6 do
        local data = C_TooltipInfo and C_TooltipInfo.GetTradeTargetItem and C_TooltipInfo.GetTradeTargetItem(slot)
        local locked = ns.LockInfo and ns.LockInfo(data)
        if locked then
            local id = ItemIDFromLink(GetTradeTargetItemLink and GetTradeTargetItemLink(slot))
            local _, _, count = GetTradeTargetItemInfo(slot)
            if id then table.insert(incoming, { itemID = id, count = count or 1 }) end
        end
        local out = ItemIDFromLink(GetTradePlayerItemLink and GetTradePlayerItemLink(slot))
        if out then
            local _, _, count = GetTradePlayerItemInfo(slot)
            table.insert(outgoing, { itemID = out, count = count or 1 })
        end
    end
end)

function ns.HoldingFor(name)
    local out = {}
    for _, h in ipairs(ns.db.locks.holding) do if h.name == name then table.insert(out, h) end end
    return out
end

function ns.ClearHolding(index)
    table.remove(ns.db.locks.holding, index)
    if ns.RefreshLocks then ns.RefreshLocks() end
end

-- Called by Locks.lua when a trade completes
function ns.ServiceTradeComplete(pickedInTrade, money)
    local locks = ns.db.locks
    local name = customer
    local boxes = pickedInTrade and 1 or 0

    -- Boxes they gave you to open later
    for _, item in ipairs(incoming) do
        table.insert(locks.holding, { name = name or "?", itemID = item.itemID, count = item.count, time = time() })
        ns.Print(("holding %dx %s for %s."):format(item.count, ns.ItemName(item.itemID), name or "?"))
    end
    -- Boxes you handed back
    for _, item in ipairs(outgoing) do
        for i = #locks.holding, 1, -1 do
            local h = locks.holding[i]
            if h.name == name and h.itemID == item.itemID then
                boxes = boxes + item.count
                h.count = h.count - item.count
                if h.count <= 0 then table.remove(locks.holding, i) end
                break
            end
        end
    end

    if boxes > 0 then
        locks.jobs = locks.jobs + boxes
        locks.tips = locks.tips + (money or 0)
        table.insert(locks.history, 1, { name = name or "?", boxes = boxes, tip = money or 0, time = time() })
        while #locks.history > HISTORY_MAX do table.remove(locks.history) end
        local tip = (money or 0) > 0 and (" Tip: " .. GetCoinTextureString(money) .. ".") or ""
        ns.Print(("job done for %s, %d total.%s"):format(name or "?", locks.jobs, tip))

        if (money or 0) > 0 and locks.autoThank and name and (not thanked[name] or GetTime() - thanked[name] > 300) then
            thanked[name] = GetTime()
            Whisper(name, Fill(locks.thanks, name))
        end
        if name then ns.DismissRequest(name) end
        if locks.autoLeave and IsInGroup and IsInGroup() and GetNumGroupMembers and GetNumGroupMembers() <= 2 then
            local leave = (C_PartyInfo and C_PartyInfo.LeaveParty) or LeaveParty
            if leave then C_Timer.After(1, function() pcall(leave) end) end
        end
    end
    wipe(incoming); wipe(outgoing)
    if ns.RefreshLocks then ns.RefreshLocks() end
end

-- Keep the request list tidy
C_Timer.NewTicker(30, function()
    if ns.disabled then return end
    if #ns.requests > 0 then PruneRequests(); if ns.RefreshLocks then ns.RefreshLocks() end end
end)
