-- Rogue Life settings window: Tukui-style, with tabs. /rl or the minimap button opens it.
local _, ns = ...
local S = ns.Style

local win, category
local tabs, pages = {}, {}
local refreshers = {}
local function OnRefresh(fn) table.insert(refreshers, fn) end

function ns.RefreshOptions()
    if not win or not win:IsShown() then return end
    for _, fn in ipairs(refreshers) do fn() end
end

local function Changed()
    ns.ResetArea()
    ns.UpdateButtons()
    ns.RefreshOptions()
end

------------------------------------------------------------
-- Layout helpers: each page stacks rows from the top
------------------------------------------------------------
local function Page(name)
    local p = CreateFrame("Frame", nil, win)
    p:SetPoint("TOPLEFT", 12, -64)
    p:SetPoint("BOTTOMRIGHT", -12, 12)
    p:Hide()
    p.y = 0
    pages[name] = p
    return p
end

local function Heading(p, text)
    p.y = p.y - (p.y == 0 and 0 or 10)
    local t = S.Title(p, text)
    t:SetPoint("TOPLEFT", 0, p.y)
    p.y = p.y - 20
    return t
end

local function Note(p, text, height)
    local n = S.Label(p, text, 10)
    n:SetPoint("TOPLEFT", 0, p.y)
    n:SetWidth(520)
    n:SetTextColor(0.55, 0.55, 0.55)
    p.y = p.y - (height or 16)
    return n
end

local function CheckRow(p, label, get, set, indent)
    local c = S.Check(p, label, get, set, Changed)
    c:SetPoint("TOPLEFT", indent or 0, p.y)
    OnRefresh(c.refresh)
    p.y = p.y - 22
    return c
end

local function NumberRow(p, label, get, set, indent)
    local l = S.Label(p, label)
    l:SetPoint("TOPLEFT", (indent or 0) + 2, p.y - 3)
    local eb = S.EditBox(p, 50, true, get, set, Changed)
    eb:SetPoint("TOPLEFT", 330, p.y)
    OnRefresh(eb.refresh)
    p.y = p.y - 24
    return eb
end

local function CheckNumberRow(p, label, tbl)
    local c = CheckRow(p, label, function() return tbl.enabled end, function(v) tbl.enabled = v end)
    local eb = S.EditBox(p, 50, true, function() return tbl.min end, function(n) tbl.min = n end, Changed)
    eb:SetPoint("TOPLEFT", 330, p.y + 24)
    OnRefresh(eb.refresh)
    return c
end

-- Simple reusable list of rows
local function List(p, rowHeight, makeRow, getEntries, emptyText)
    local list = CreateFrame("Frame", nil, p)
    list:SetPoint("TOPLEFT", 0, p.y)
    list:SetSize(520, rowHeight)
    local empty = S.Label(list, emptyText or "", 10)
    empty:SetPoint("TOPLEFT", 2, -2)
    empty:SetTextColor(0.5, 0.5, 0.5)
    local rows = {}
    list.Refresh = function()
        local entries = getEntries()
        for i, e in ipairs(entries) do
            local row = rows[i]
            if not row then
                row = makeRow(list)
                row:SetPoint("TOPLEFT", 0, -(i - 1) * rowHeight)
                rows[i] = row
            end
            row:Set(e, i)
            row:Show()
        end
        for i = #entries + 1, #rows do rows[i]:Hide() end
        empty:SetShown(#entries == 0)
        list:SetHeight(math.max(#entries, 1) * rowHeight)
    end
    OnRefresh(list.Refresh)
    return list
end

------------------------------------------------------------
-- Poisons page: sets on the left, visual picker on the right
------------------------------------------------------------
local editing = 1

local function FamilyIcon(fam)
    local _, best = ns.ScanBags()
    if best[fam.key] then return ns.ItemIcon(best[fam.key].itemID) end
    return ns.ItemIcon(fam.ids[#fam.ids])
end

local function BuildPoisonsPage()
    local p = Page("poisons")

    -- Left: the list of sets
    local left = CreateFrame("Frame", nil, p)
    left:SetPoint("TOPLEFT")
    left:SetPoint("BOTTOMLEFT")
    left:SetWidth(150)
    S.Panel(left, true)
    local setButtons = {}
    local function RefreshSetList()
        for i, set in ipairs(ns.db.sets) do
            local b = setButtons[i]
            if not b then
                b = S.Button(left, "", 138, 22)
                b:SetPoint("TOPLEFT", 6, -6 - (i - 1) * 26)
                b.text:ClearAllPoints()
                b.text:SetPoint("LEFT", 8, 0)
                b:SetScript("OnClick", function(self) editing = self.index; ns.RefreshOptions() end)
                setButtons[i] = b
            end
            b.index = i
            b.text:SetText(set.name .. (i == ns.db.activeSet and "  |cff66cc66(in use)|r" or ""))
            b.text:SetTextColor(i == editing and S.accent[1] or 0.8, i == editing and S.accent[2] or 0.8, i == editing and S.accent[3] or 0.8)
            S.SetBorder(b, i == editing and S.accent or S.border)
            b:SetScript("OnLeave", function(self) S.SetBorder(self, self.index == editing and S.accent or S.border) end)
            b:Show()
        end
        for i = #ns.db.sets + 1, #setButtons do setButtons[i]:Hide() end
    end
    OnRefresh(RefreshSetList)

    local add = S.Button(left, "+ New set", 138, 22, function()
        table.insert(ns.db.sets, { name = "New set", mh = { poison = "instant", stone = "none" }, oh = { poison = "instant", stone = "none" } })
        editing = #ns.db.sets
        Changed()
    end)
    add:SetPoint("BOTTOMLEFT", 6, 6)

    -- Right: edit the selected set
    local right = CreateFrame("Frame", nil, p)
    right:SetPoint("TOPLEFT", left, "TOPRIGHT", 14, 0)
    right:SetPoint("BOTTOMRIGHT")

    local nameLabel = S.Label(right, "Set name")
    nameLabel:SetPoint("TOPLEFT", 0, -2)
    local nameBox = S.EditBox(right, 170, false,
        function() return ns.db.sets[editing] and ns.db.sets[editing].name or "" end,
        function(t) if ns.db.sets[editing] then ns.db.sets[editing].name = t end end, Changed)
    nameBox:SetPoint("TOPLEFT", 0, -18)
    OnRefresh(nameBox.refresh)

    local use = S.Button(right, "Use this set", 100, 20, function() ns.SetActive(editing); Changed() end)
    use:SetPoint("LEFT", nameBox, "RIGHT", 8, 0)
    OnRefresh(function()
        local active = editing == ns.db.activeSet
        use.text:SetText(active and "In use" or "Use this set")
        use.text:SetTextColor(active and 0.4 or S.accent[1], active and 0.8 or S.accent[2], active and 0.4 or S.accent[3])
    end)
    local del = S.Button(right, "Delete", 60, 20, function()
        if #ns.db.sets <= 1 then ns.Print("you need at least one set."); return end
        table.remove(ns.db.sets, editing)
        if ns.db.activeSet >= editing and ns.db.activeSet > 1 then ns.db.activeSet = ns.db.activeSet - 1 end
        editing = math.max(1, editing - 1)
        Changed()
    end)
    del:SetPoint("LEFT", use, "RIGHT", 6, 0)

    -- A row of icon choices for one hand and one kind (poison or stone)
    local function Picker(label, handKey, kind, families, yOff)
        local l = S.Title(right, label)
        l:SetPoint("TOPLEFT", 0, yOff)
        local choices = { { key = "none" } }
        for _, fam in ipairs(families) do table.insert(choices, { key = fam.key, fam = fam }) end
        local buttons = {}
        for i, c in ipairs(choices) do
            local b = S.IconButton(nil, right, nil, 30)
            b:SetPoint("TOPLEFT", (i - 1) * 36, yOff - 18)
            b.choice = c
            b:SetScript("OnClick", function()
                local set = ns.db.sets[editing]
                if set then set[handKey][kind] = c.key; Changed() end
            end)
            b:SetScript("OnEnter", function(self)
                GameTooltip:SetOwner(self, "ANCHOR_TOP")
                if c.fam then
                    GameTooltip:AddLine(c.fam.displayName or c.fam.name, unpack(S.accent))
                    local counts = ns.ScanBags()
                    local have = counts[c.fam.key] or 0
                    GameTooltip:AddLine(have > 0 and ("You have " .. have) or "None in your bags", 1, 1, 1)
                else
                    GameTooltip:AddLine(kind == "poison" and "No poison" or "No stone", unpack(S.accent))
                end
                GameTooltip:Show()
            end)
            b:SetScript("OnLeave", GameTooltip_Hide)
            buttons[i] = b
        end
        OnRefresh(function()
            local set = ns.db.sets[editing]
            local current = set and set[handKey][kind]
            local counts = ns.ScanBags()
            for _, b in ipairs(buttons) do
                local c = b.choice
                if c.fam then
                    b.icon:SetTexture(FamilyIcon(c.fam))
                    b.icon:SetDesaturated((counts[c.fam.key] or 0) == 0)
                    b.count:SetText(counts[c.fam.key] or "")
                else
                    b.icon:SetTexture("Interface\\Buttons\\UI-GroupLoot-Pass-Up")
                    b.count:SetText("")
                end
                S.SetBorder(b, c.key == current and S.accent or S.border)
                b:SetAlpha(c.key == current and 1 or 0.7)
            end
        end)
    end

    Picker("Main hand poison", "mh", "poison", ns.Poisons, -52)
    Picker("Main hand stone",  "mh", "stone",  ns.Stones,  -110)
    Picker("Off hand poison",  "oh", "poison", ns.Poisons, -168)
    Picker("Off hand stone",   "oh", "stone",  ns.Stones,  -226)

    local tip = S.Label(right, "Greyed-out icons aren't in your bags yet. Left-click a weapon on the bar to apply your set; right-click it to pick anything you're carrying.", 10)
    tip:SetPoint("TOPLEFT", 0, -290)
    tip:SetWidth(340)
    tip:SetTextColor(0.55, 0.55, 0.55)
end

------------------------------------------------------------
-- Supplies page
------------------------------------------------------------
local function BuildSuppliesPage()
    local p = Page("supplies")
    local db = ns.db

    -- Overview of what you're carrying
    Heading(p, "In your bags")
    local grid = CreateFrame("Frame", nil, p)
    grid:SetPoint("TOPLEFT", 0, p.y)
    grid:SetSize(520, 64)
    local cells = {}
    local CELL_W, ICON = 104, 26
    local function Cell(i)
        local c = cells[i]
        if c then return c end
        c = CreateFrame("Frame", nil, grid)
        c:SetSize(CELL_W - 4, ICON)
        c.icon = S.IconButton(nil, c, nil, ICON)
        c.icon:SetPoint("LEFT")
        c.count = S.Label(c, "", 12)
        c.count:SetPoint("TOPLEFT", c.icon, "TOPRIGHT", 6, -1)
        c.name = S.Label(c, "", 9)
        c.name:SetPoint("BOTTOMLEFT", c.icon, "BOTTOMRIGHT", 6, 1)
        c.name:SetWidth(CELL_W - ICON - 10)
        c.name:SetWordWrap(false)
        c.name:SetTextColor(0.55, 0.55, 0.55)
        c.icon:SetScript("OnEnter", function(self)
            local e = c.entry
            if not e then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine(e.name, unpack(S.accent))
            GameTooltip:AddLine(("You have %d. You want at least %d."):format(e.have, e.want), 1, 1, 1)
            if e.have < e.want then GameTooltip:AddLine("Pick some up next time you're at a vendor.", 1, 0.6, 0) end
            GameTooltip:Show()
        end)
        c.icon:SetScript("OnLeave", GameTooltip_Hide)
        cells[i] = c
        return c
    end
    local empty = S.Label(grid, "Nothing to track yet. Choose poisons on the Poisons tab, or add extra items below.", 10)
    empty:SetPoint("TOPLEFT", 2, -2)
    empty:SetTextColor(0.5, 0.5, 0.5)
    OnRefresh(function()
        local list = ns.TrackedSupplies()
        for i, e in ipairs(list) do
            local c = Cell(i)
            c.entry = e
            c.icon.icon:SetTexture(e.icon)
            c.icon.icon:SetDesaturated(e.have == 0)
            local short = e.have < e.want
            S.SetBorder(c.icon, short and S.bad or S.border)
            c.count:SetText(("%d|cff777777/%d|r"):format(e.have, e.want))
            c.count:SetTextColor(short and 1 or 0.9, short and 0.4 or 0.9, short and 0.4 or 0.9)
            c.name:SetText(e.name)
            c:ClearAllPoints()
            c:SetPoint("TOPLEFT", ((i - 1) % 5) * CELL_W, -math.floor((i - 1) / 5) * (ICON + 6))
            c:Show()
        end
        for i = #list + 1, #cells do cells[i]:Hide() end
        empty:SetShown(#list == 0)
    end)
    p.y = p.y - 70

    Heading(p, "Keep stocked")
    NumberRow(p, "Each poison in the set you're using, at least", function() return db.stock.poison end, function(n) db.stock.poison = n end)
    NumberRow(p, "Each stone in the set you're using, at least", function() return db.stock.stone end, function(n) db.stock.stone = n end)
    CheckNumberRow(p, "Blinding Powder (once you know Blind)", db.powders.blinding)
    CheckNumberRow(p, "Flash Powder (once you know Vanish)", db.powders.flash)
    CheckRow(p, "Tell me as soon as anything drops below these", function() return db.lowNudge end, function(v) db.lowNudge = v end)

    Heading(p, "At the vendor")
    CheckRow(p, "Show a restock list beside the vendor window", function() return db.vendor.show end, function(v) db.vendor.show = v end)
    CheckRow(p, "Include reagents for the poisons you need to make", function() return db.vendor.reagents end, function(v) db.vendor.reagents = v end, 22)
    CheckRow(p, "Buy powders automatically when I open a vendor", function() return db.vendor.autoBuyPowders end, function(v) db.vendor.autoBuyPowders = v end)
    Note(p, "Open your Poisons window once so Rogue Life can learn your recipes. It then offers a Craft button there too.")

    Heading(p, "Extra items to carry")
    Note(p, "Drag an item into the box, shift-click it from your bags, or type its name or item ID.")
    local addBox = CreateFrame("EditBox", nil, p)
    addBox:SetSize(220, 20)
    S.Panel(addBox)
    addBox:SetAutoFocus(false)
    addBox:SetFontObject(ChatFontNormal)
    addBox:SetTextInsets(6, 6, 0, 0)
    addBox:SetPoint("TOPLEFT", 0, p.y)
    local addCount = 1
    local addMin = S.EditBox(p, 50, true, function() return addCount end, function(n) addCount = math.max(n, 1) end)
    addMin:SetPoint("LEFT", addBox, "RIGHT", 8, 0)
    addMin:SetText("1")
    local function AddItem()
        local id = ns.ResolveItem(addBox:GetText())
        if not id then ns.Print("couldn't find that item. Try dragging it into the box."); return end
        db.items[id] = math.max(addCount, 1)
        addBox:SetText(""); addBox:ClearFocus(); addCount = 1; addMin:SetText("1")
        Changed()
    end
    local addBtn = S.Button(p, "Add", 60, 20, AddItem)
    addBtn:SetPoint("LEFT", addMin, "RIGHT", 8, 0)
    local function TakeCursorItem(self)
        local kind, itemID, link = GetCursorInfo()
        if kind == "item" then self:SetText(link or tostring(itemID)); ClearCursor() end
    end
    addBox:SetScript("OnReceiveDrag", TakeCursorItem)
    addBox:HookScript("OnMouseDown", TakeCursorItem)
    addBox:SetScript("OnEnterPressed", AddItem)
    addBox:SetScript("OnEscapePressed", addBox.ClearFocus)
    local function InsertLink(link) if link and addBox:HasFocus() then addBox:SetText(link) end end
    if ChatEdit_InsertLink then hooksecurefunc("ChatEdit_InsertLink", InsertLink) end
    if ChatFrameUtil and ChatFrameUtil.InsertLink then hooksecurefunc(ChatFrameUtil, "InsertLink", InsertLink) end
    p.y = p.y - 28

    List(p, 26, function(parent)
        local row = CreateFrame("Frame", nil, parent)
        row:SetSize(520, 24)
        row.icon = S.IconButton(nil, row, nil, 22)
        row.icon:SetPoint("LEFT")
        row.name = S.Label(row, "")
        row.name:SetPoint("LEFT", row.icon, "RIGHT", 8, 0)
        row.name:SetWidth(220)
        row.min = S.EditBox(row, 50, true,
            function() return ns.db.items[row.itemID] or 0 end,
            function(n) if row.itemID then ns.db.items[row.itemID] = math.max(n, 1) end end)
        row.min:SetPoint("LEFT", 330, 0)
        row.remove = S.Button(row, "Remove", 70, 20, function() ns.db.items[row.itemID] = nil; Changed() end)
        row.remove:SetPoint("LEFT", row.min, "RIGHT", 8, 0)
        row.icon:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:SetItemByID(row.itemID); GameTooltip:Show()
        end)
        row.icon:SetScript("OnLeave", GameTooltip_Hide)
        function row:Set(itemID)
            self.itemID = itemID
            self.icon.icon:SetTexture(ns.ItemIcon(itemID))
            self.name:SetText(ns.ItemName(itemID))
            self.min.refresh()
        end
        return row
    end, function()
        local ids = {}
        for id in pairs(ns.db.items) do table.insert(ids, id) end
        table.sort(ids, function(a, b) return ns.ItemName(a) < ns.ItemName(b) end)
        return ids
    end, "No extra items yet.")
end

------------------------------------------------------------
-- Weapon bar page (plus general alert settings)
------------------------------------------------------------
local function BuildBarPage()
    local p = Page("bar")
    local db = ns.db
    Heading(p, "Weapon bar")
    CheckRow(p, "Show the weapon bar", function() return db.bar.show end, function(v) db.bar.show = v end)
    CheckRow(p, "Fade it while everything's fine", function() return db.bar.fade end, function(v) db.bar.fade = v end)
    CheckRow(p, "Stack it vertically", function() return db.bar.vertical end, function(v) db.bar.vertical = v; ns.LayoutBar() end)
    NumberRow(p, "Size (%)", function() return math.floor((db.bar.scale or 1) * 100 + 0.5) end,
        function(n) ns.SetBarScale(math.min(math.max(n, 50), 200) / 100) end)
    local unlock = S.Button(p, "Unlock to move", 120, 20, function() ns.SetUnlocked(not ns.IsUnlocked()); ns.RefreshOptions() end)
    unlock:SetPoint("TOPLEFT", 0, p.y)
    OnRefresh(function() unlock.text:SetText(ns.IsUnlocked() and "Lock in place" or "Unlock to move") end)
    local test = S.Button(p, "Test the look", 110, 20, ns.PreviewLook)
    test:SetPoint("LEFT", unlock, "RIGHT", 8, 0)
    p.y = p.y - 30

    Heading(p, "Warnings")
    CheckRow(p, "Warn me when a weapon has no poison or it's running out", function() return db.weapons.warn end, function(v) db.weapons.warn = v end)
    NumberRow(p, "Running out means fewer minutes than", function() return db.weapons.minMinutes end, function(n) db.weapons.minMinutes = n end, 22)
    NumberRow(p, "or fewer charges than", function() return db.weapons.minCharges end, function(n) db.weapons.minCharges = n end, 22)
    CheckRow(p, "Show alerts in the middle of the screen (otherwise chat only)", function() return db.raidWarning end, function(v) db.raidWarning = v end)
    CheckRow(p, "Play a sound", function() return db.sound end, function(v) db.sound = v end)
    NumberRow(p, "Minutes before repeating the same alert", function() return math.floor(db.cooldown / 60) end, function(n) db.cooldown = n * 60 end)
    CheckRow(p, "Show the minimap button", function() return not db.minimap.hide end,
        function(v) db.minimap.hide = not v; ns.UpdateMinimapButton() end)
    CheckRow(p, "Enable reminders for this character", function() return db.enabled end, function(v) db.enabled = v end)
end

------------------------------------------------------------
-- Lockpicking page
------------------------------------------------------------
local function BuildLocksPage()
    local p = Page("locks")
    local db = ns.db
    Heading(p, "Advert")
    Note(p, "%skill% becomes your Lockpicking skill.")
    local adv = S.EditBox(p, 520, false, function() return db.locks.advert end, function(t) db.locks.advert = t end)
    adv:SetPoint("TOPLEFT", 0, p.y)
    OnRefresh(adv.refresh)
    p.y = p.y - 30
    NumberRow(p, "Chat channel number (2 is usually Trade)", function() return db.locks.channel end, function(n) db.locks.channel = n end)
    NumberRow(p, "Seconds between adverts", function() return db.locks.cooldown end, function(n) db.locks.cooldown = math.max(n, 30) end)

    Heading(p, "When you're on duty")
    CheckRow(p, "On duty: watch chat for people asking for a rogue", function() return db.locks.duty end, function(v) db.locks.duty = v end)
    CheckRow(p, "Invite them and whisper a greeting straight away", function() return db.locks.autoInvite end, function(v) db.locks.autoInvite = v end, 22)
    CheckRow(p, "Whisper thanks when someone tips", function() return db.locks.autoThank end, function(v) db.locks.autoThank = v end)
    CheckRow(p, "Leave the group after a job", function() return db.locks.autoLeave end, function(v) db.locks.autoLeave = v end)
    Note(p, "%name% is the customer, %skill% your skill, %need% the skill their box needs.")
    local function MessageRow(label, key)
        local l = S.Label(p, label, 10)
        l:SetPoint("TOPLEFT", 0, p.y - 4)
        local eb = S.EditBox(p, 440, false, function() return db.locks[key] end, function(t) db.locks[key] = t end)
        eb:SetPoint("TOPLEFT", 80, p.y)
        OnRefresh(eb.refresh)
        p.y = p.y - 24
    end
    MessageRow("Greeting", "greet")
    MessageRow("Thanks", "thanks")
    MessageRow("Too high", "tooHigh")

    Heading(p, "Your service")
    local stats = S.Label(p, "")
    stats:SetPoint("TOPLEFT", 0, p.y)
    OnRefresh(function()
        local skill = ns.LockSkill()
        stats:SetText(("Lockpicking %s    Jobs %d    Tips %s"):format(skill and tostring(skill) or "?", db.locks.jobs,
            db.locks.tips > 0 and GetCoinTextureString(db.locks.tips) or "none yet"))
    end)
    p.y = p.y - 24
    local open = S.Button(p, "Open lockpicking window", 170, 20, RogueLife_ToggleLocks)
    open:SetPoint("TOPLEFT", 0, p.y)
    local advertise = S.Button(p, "Advertise now", 110, 20, ns.Advertise)
    advertise:SetPoint("LEFT", open, "RIGHT", 8, 0)
end

------------------------------------------------------------
-- Places page
------------------------------------------------------------
local function BuildPlacesPage()
    local p = Page("places")
    local db = ns.db
    Heading(p, "Check my supplies when I enter")
    CheckRow(p, "Rested areas (cities and inns)", function() return db.triggers.rested end, function(v) db.triggers.rested = v end)
    CheckRow(p, "Sanctuaries", function() return db.triggers.sanctuary end, function(v) db.triggers.sanctuary = v end)
    local count = 0
    for _ in pairs(ns.TownAreas) do count = count + 1 end
    CheckRow(p, ("Towns (built-in list of %d)"):format(count), function() return db.triggers.towns end, function(v) db.triggers.towns = v end)
    CheckRow(p, "My own places (below)", function() return db.triggers.custom end, function(v) db.triggers.custom = v end)
    local check = S.Button(p, "Check now", 90, 20, function() ns.CheckTown(true) end)
    check:SetPoint("TOPLEFT", 0, p.y - 4)
    p.y = p.y - 34

    Heading(p, "My own places")
    Note(p, "Stand somewhere and click the button. Shared by all your characters, in any game language.")
    local here = S.Button(p, "Add where I am now", 140, 20, function() ns.AddCurrentSpot(); Changed() end)
    here:SetPoint("TOPLEFT", 0, p.y)
    local where = S.Label(p, "", 10)
    where:SetPoint("LEFT", here, "RIGHT", 10, 0)
    OnRefresh(function() where:SetText("You're in: " .. (ns.CurrentLocationName() or "?")) end)
    p.y = p.y - 28
    List(p, 24, function(parent)
        local row = CreateFrame("Frame", nil, parent)
        row:SetSize(520, 22)
        row.name = S.Label(row, "")
        row.name:SetPoint("LEFT", 2, 0)
        row.remove = S.Button(row, "Remove", 70, 20, function() ns.RemoveSpot(row.spot); Changed() end)
        row.remove:SetPoint("LEFT", 330, 0)
        function row:Set(spot) self.spot = spot; self.name:SetText(spot.name) end
        return row
    end, ns.GetCustomSpots, "None added yet.")
end

------------------------------------------------------------
-- Window and tabs
------------------------------------------------------------
local TAB_ORDER = {
    { key = "poisons",  label = "Poisons" },
    { key = "supplies", label = "Supplies" },
    { key = "bar",      label = "Weapon bar" },
    { key = "locks",    label = "Lockpicking" },
    { key = "places",   label = "Places" },
}
local currentTab = "poisons"

local function ShowTab(key)
    currentTab = key
    for k, page in pairs(pages) do page:SetShown(k == key) end
    for _, t in ipairs(tabs) do
        local on = t.key == key
        t.text:SetTextColor(on and S.accent[1] or 0.7, on and S.accent[2] or 0.7, on and S.accent[3] or 0.7)
        S.SetBorder(t, on and S.accent or S.border)
    end
    ns.RefreshOptions()
end

local function BuildWindow()
    win = CreateFrame("Frame", "RogueLifeConfig", UIParent)
    S.Panel(win, true)
    win:SetSize(560, 590)
    win:SetPoint("CENTER")
    win:SetFrameStrata("HIGH")
    win:SetMovable(true)
    win:EnableMouse(true)
    win:SetClampedToScreen(true)
    win:RegisterForDrag("LeftButton")
    win:SetScript("OnDragStart", win.StartMoving)
    win:SetScript("OnDragStop", win.StopMovingOrSizing)
    win:Hide()
    tinsert(UISpecialFrames, "RogueLifeConfig")

    local title = S.Title(win, "Rogue Life")
    title:SetPoint("TOPLEFT", 12, -10)
    local ver = S.Label(win, "v" .. ns.version, 10)
    ver:SetPoint("LEFT", title, "RIGHT", 6, 0)
    ver:SetTextColor(0.5, 0.5, 0.5)
    local close = S.Button(win, "x", 18, 18, function() win:Hide() end)
    close:SetPoint("TOPRIGHT", -8, -8)

    for i, t in ipairs(TAB_ORDER) do
        local b = S.Button(win, t.label, 100, 22, function() ShowTab(t.key) end)
        b:SetPoint("TOPLEFT", 12 + (i - 1) * 106, -32)
        b.key = t.key
        b:SetScript("OnLeave", function(self) S.SetBorder(self, self.key == currentTab and S.accent or S.border) end)
        tabs[i] = b
    end

    BuildPoisonsPage()
    BuildSuppliesPage()
    BuildBarPage()
    BuildLocksPage()
    BuildPlacesPage()

    win:SetScript("OnShow", function() ShowTab(currentTab) end)
end

function ns.OpenOptions(tab)
    if not win then BuildWindow() end
    if tab then currentTab = tab end
    win:Show()
    ShowTab(currentTab)
end

------------------------------------------------------------
-- Entry in Blizzard's AddOns settings: a button that opens the window
------------------------------------------------------------
ns.On("ADDON_READY", function()
    local panel = CreateFrame("Frame")
    panel.name = "Rogue Life"
    local title = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -16)
    title:SetText("Rogue Life")
    local text = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    text:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -8)
    text:SetText("Rogue Life has its own settings window. You can also type /rl or click the minimap button.")
    local open = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    open:SetSize(200, 24)
    open:SetPoint("TOPLEFT", text, "BOTTOMLEFT", 0, -12)
    open:SetText("Open Rogue Life settings")
    open:SetScript("OnClick", function()
        if SettingsPanel and SettingsPanel:IsShown() then HideUIPanel(SettingsPanel) end
        ns.OpenOptions()
    end)
    if Settings and Settings.RegisterCanvasLayoutCategory then
        category = Settings.RegisterCanvasLayoutCategory(panel, "Rogue Life")
        Settings.RegisterAddOnCategory(category)
    elseif InterfaceOptions_AddCategory then
        InterfaceOptions_AddCategory(panel)
    end
end)
