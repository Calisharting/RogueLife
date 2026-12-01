-- Rogue Life options panel (Esc > Options > AddOns > Rogue Life, or /rl)
local _, ns = ...

local panel, content, category
local refreshers = {}
local function OnRefresh(fn) table.insert(refreshers, fn) end

function ns.RefreshOptions()
    if not panel then return end
    for _, fn in ipairs(refreshers) do fn() end
end

function ns.OpenOptions()
    if Settings and Settings.OpenToCategory and category then
        Settings.OpenToCategory(category.GetID and category:GetID() or category.ID)
    elseif InterfaceOptionsFrame_OpenToCategory and panel then
        InterfaceOptionsFrame_OpenToCategory(panel)
        InterfaceOptionsFrame_OpenToCategory(panel)
    end
end

------------------------------------------------------------
-- Widget helpers
------------------------------------------------------------
local y = 0
local LEFT = 16

local function Header(text)
    y = y - 14
    local fs = content:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    fs:SetPoint("TOPLEFT", LEFT, y)
    fs:SetText(text)
    y = y - 26
    return fs
end

local function Label(parent, text, template)
    local fs = parent:CreateFontString(nil, "ARTWORK", template or "GameFontHighlight")
    fs:SetText(text)
    return fs
end

local function Checkbox(parent, label, get, set)
    local cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    cb:SetSize(26, 26)
    if cb.Text then cb.Text:SetText("") end
    if cb.text then cb.text:SetText("") end
    local fs = cb:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    fs:SetPoint("LEFT", cb, "RIGHT", 4, 0)
    fs:SetText(label)
    cb:SetScript("OnClick", function(self)
        set(self:GetChecked() and true or false)
        ns.ResetArea()
        ns.UpdateButtons()
        ns.RefreshOptions()
    end)
    cb.refresh = function() cb:SetChecked(get() and true or false) end
    OnRefresh(cb.refresh)
    return cb
end

-- Checkbox placed on its own line in the main column
local function CheckLine(label, get, set, indent)
    local cb = Checkbox(content, label, get, set)
    cb:SetPoint("TOPLEFT", LEFT + (indent or 0), y)
    y = y - 26
    return cb
end

local function NumberBox(parent, width, get, set)
    local eb = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
    eb:SetSize(width or 50, 20)
    eb:SetAutoFocus(false)
    eb:SetNumeric(true)
    eb:SetMaxLetters(5)
    local function save(self)
        local n = tonumber(self:GetText())
        if n then set(n); ns.UpdateButtons() end
        self:SetText(tostring(get()))
    end
    eb:SetScript("OnEnterPressed", function(self) save(self); self:ClearFocus() end)
    eb:SetScript("OnEditFocusLost", save)
    eb:SetScript("OnEscapePressed", function(self) self:SetText(tostring(get())); self:ClearFocus() end)
    eb.refresh = function() if not eb:HasFocus() then eb:SetText(tostring(get())) end end
    OnRefresh(eb.refresh)
    return eb
end

local function TextBox(parent, width, get, set)
    local eb = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
    eb:SetSize(width, 20)
    eb:SetAutoFocus(false)
    eb:SetMaxLetters(255)
    local function save(self)
        local t = strtrim(self:GetText() or "")
        if t ~= "" then set(t) end
        self:SetText(get())
        self:SetCursorPosition(0)
    end
    eb:SetScript("OnEnterPressed", function(self) save(self); self:ClearFocus() end)
    eb:SetScript("OnEditFocusLost", save)
    eb:SetScript("OnEscapePressed", function(self) self:SetText(get()); self:ClearFocus() end)
    eb.refresh = function() if not eb:HasFocus() then eb:SetText(get()); eb:SetCursorPosition(0) end end
    OnRefresh(eb.refresh)
    return eb
end

local function Button(parent, text, width, onClick)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(width or 100, 22)
    b:SetText(text)
    if onClick then b:SetScript("OnClick", onClick) end
    return b
end

-- A label with a number box in a fixed column
local function NumberLine(text, get, set, x)
    local fs = Label(content, text)
    fs:SetPoint("TOPLEFT", (x or LEFT) + 4, y - 3)
    local eb = NumberBox(content, 50, get, set)
    eb:SetPoint("TOPLEFT", 350, y)
    y = y - 26
    return eb
end

-- A tick box with a number in the same fixed column
local function CheckNumberLine(label, tbl)
    local cb = CheckLine(label, function() return tbl.enabled end, function(v) tbl.enabled = v end)
    local eb = NumberBox(content, 50, function() return tbl.min end, function(n) tbl.min = n end)
    eb:SetPoint("LEFT", cb, "LEFT", 334, 0)
    return cb
end

-- Button that cycles through a list of choices (left click forward, right click back)
local function CycleButton(parent, width, choices, get, set)
    local b = Button(parent, "", width)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    local function index()
        local cur = get()
        for i, c in ipairs(choices) do if c.key == cur then return i end end
        return 1
    end
    b.refresh = function() b:SetText(choices[index()].label) end
    b:SetScript("OnClick", function(_, mouse)
        local i = index() + (mouse == "RightButton" and -1 or 1)
        if i > #choices then i = 1 elseif i < 1 then i = #choices end
        set(choices[i].key)
        b.refresh()
        ns.UpdateButtons()
    end)
    return b
end

------------------------------------------------------------
-- Dynamic lists
------------------------------------------------------------
local function MakeList(anchor, rowHeight, makeRow, getEntries, emptyText)
    local list = CreateFrame("Frame", nil, content)
    list:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -6)
    list:SetSize(540, rowHeight)
    local empty = list:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    empty:SetPoint("TOPLEFT", 4, -4)
    empty:SetText(emptyText or "")
    local rows = {}
    list.Refresh = function()
        local entries = getEntries()
        for i, entry in ipairs(entries) do
            local row = rows[i]
            if not row then
                row = makeRow(list)
                row:SetPoint("TOPLEFT", 0, -(i - 1) * rowHeight)
                rows[i] = row
            end
            row:Set(entry, i)
            row:Show()
        end
        for i = #entries + 1, #rows do rows[i]:Hide() end
        empty:SetShown(#entries == 0)
        list:SetHeight(math.max(#entries, 1) * rowHeight)
    end
    OnRefresh(list.Refresh)
    return list
end

-- Header + note anchored under another frame
local function AnchoredHeader(anchor, text, note, gap)
    local h = content:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    h:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -(gap or 22))
    h:SetText(text)
    if not note then return h, h end
    local n = content:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    n:SetPoint("TOPLEFT", h, "BOTTOMLEFT", 0, -8)
    n:SetWidth(520)
    n:SetJustifyH("LEFT")
    n:SetText(note)
    return h, n
end

------------------------------------------------------------
-- Poison set rows
------------------------------------------------------------
local POISON_CHOICES, STONE_CHOICES = {}, {}
local function BuildChoices()
    wipe(POISON_CHOICES)
    wipe(STONE_CHOICES)
    table.insert(POISON_CHOICES, { key = "none", label = "No poison" })
    for _, p in ipairs(ns.Poisons) do table.insert(POISON_CHOICES, { key = p.key, label = p.displayName or p.name }) end
    table.insert(STONE_CHOICES, { key = "none", label = "No stone" })
    for _, s in ipairs(ns.Stones) do table.insert(STONE_CHOICES, { key = s.key, label = s.displayName or s.name }) end
end

local SET_ROW_HEIGHT = 56
local function MakeSetRow(parent)
    local row = CreateFrame("Frame", nil, parent)
    row:SetSize(540, SET_ROW_HEIGHT)

    row.active = CreateFrame("CheckButton", nil, row, "UIRadioButtonTemplate")
    row.active:SetPoint("TOPLEFT", 4, -4)
    row.active:SetScript("OnClick", function() ns.SetActive(row.index) end)

    row.name = TextBox(row, 150,
        function() return row.set and row.set.name or "" end,
        function(t) if row.set then row.set.name = t end end)
    row.name:SetPoint("LEFT", row.active, "RIGHT", 10, 0)

    row.delete = Button(row, "Delete", 70, function()
        if #ns.db.sets <= 1 then ns.Print("you need at least one set."); return end
        table.remove(ns.db.sets, row.index)
        if ns.db.activeSet >= row.index and ns.db.activeSet > 1 then ns.db.activeSet = ns.db.activeSet - 1 end
        ns.UpdateButtons()
        ns.RefreshOptions()
    end)
    row.delete:SetPoint("LEFT", row.name, "RIGHT", 12, 0)

    local function hand(key, label, x)
        local fs = Label(row, label, "GameFontHighlightSmall")
        fs:SetPoint("TOPLEFT", x, -32)
        local p = CycleButton(row, 120, POISON_CHOICES,
            function() return row.set and row.set[key].poison end,
            function(v) row.set[key].poison = v end)
        p:SetPoint("LEFT", fs, "RIGHT", 4, 0)
        local s = CycleButton(row, 110, STONE_CHOICES,
            function() return row.set and row.set[key].stone end,
            function(v) row.set[key].stone = v end)
        s:SetPoint("LEFT", p, "RIGHT", 2, 0)
        return p, s
    end
    row.mhP, row.mhS = hand("mh", "MH", 30)
    row.ohP, row.ohS = hand("oh", "OH", 290)

    function row:Set(set, index)
        self.set, self.index = set, index
        self.active:SetChecked(index == ns.db.activeSet)
        self.name.refresh()
        self.mhP.refresh(); self.mhS.refresh(); self.ohP.refresh(); self.ohS.refresh()
    end
    return row
end

------------------------------------------------------------
-- Item and spot rows
------------------------------------------------------------
local ROW_HEIGHT = 24
local function MakeItemRow(parent)
    local row = CreateFrame("Frame", nil, parent)
    row:SetSize(540, ROW_HEIGHT)
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(20, 20)
    row.icon:SetPoint("LEFT", 4, 0)
    row.name = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    row.name:SetPoint("LEFT", row.icon, "RIGHT", 6, 0)
    row.name:SetWidth(220)
    row.name:SetJustifyH("LEFT")
    row.min = NumberBox(row, 50,
        function() return ns.db.items[row.itemID] or 0 end,
        function(n) if row.itemID then ns.db.items[row.itemID] = math.max(n, 1) end end)
    row.min:SetPoint("LEFT", 334, 0)
    row.remove = Button(row, "Remove", 80, function()
        ns.db.items[row.itemID] = nil
        ns.RefreshOptions()
    end)
    row.remove:SetPoint("LEFT", 400, 0)
    row:EnableMouse(true)
    row:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetItemByID(self.itemID)
        GameTooltip:Show()
    end)
    row:SetScript("OnLeave", GameTooltip_Hide)
    function row:Set(itemID)
        self.itemID = itemID
        self.icon:SetTexture(ns.ItemIcon(itemID))
        self.name:SetText(ns.ItemName(itemID))
        self.min.refresh()
        if Item and Item.CreateFromItemID then
            local item = Item:CreateFromItemID(itemID)
            item:ContinueOnItemLoad(function()
                if self.itemID == itemID then self.name:SetText(item:GetItemLink() or item:GetItemName()) end
            end)
        end
    end
    return row
end

local function MakeSpotRow(parent)
    local row = CreateFrame("Frame", nil, parent)
    row:SetSize(540, ROW_HEIGHT)
    row.name = row:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    row.name:SetPoint("LEFT", 4, 0)
    row.name:SetWidth(300)
    row.name:SetJustifyH("LEFT")
    row.remove = Button(row, "Remove", 80, function()
        ns.RemoveSpot(row.spot)
        ns.RefreshOptions()
    end)
    row.remove:SetPoint("LEFT", 400, 0)
    function row:Set(spot)
        self.spot = spot
        self.name:SetText(spot.name)
    end
    return row
end

local function SortedItems()
    local ids = {}
    for id in pairs(ns.db.items) do table.insert(ids, id) end
    table.sort(ids, function(a, b) return ns.ItemName(a) < ns.ItemName(b) end)
    return ids
end

------------------------------------------------------------
-- Build
------------------------------------------------------------
local function Build()
    local db = ns.db
    BuildChoices()

    panel = CreateFrame("Frame")
    panel.name = "Rogue Life"
    panel:Hide()
    local scroll = CreateFrame("ScrollFrame", nil, panel, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 0, -4)
    scroll:SetPoint("BOTTOMRIGHT", -28, 4)
    content = CreateFrame("Frame", nil, scroll)
    content:SetSize(580, 1600)
    scroll:SetScrollChild(content)
    scroll:SetScript("OnSizeChanged", function(_, w) content:SetWidth(w) end)

    -- Title
    y = -12
    local title = content:CreateFontString(nil, "ARTWORK", "GameFontNormalHuge")
    title:SetPoint("TOPLEFT", LEFT, y)
    title:SetText("Rogue Life")
    local ver = content:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    ver:SetPoint("LEFT", title, "RIGHT", 8, -4)
    ver:SetText("v" .. ns.version)
    y = y - 36
    CheckLine("Enable reminders for this character", function() return db.enabled end, function(v) db.enabled = v end)

    -- Where
    Header("Check my supplies when I enter")
    CheckLine("Rested areas (cities and inns)", function() return db.triggers.rested end, function(v) db.triggers.rested = v end)
    CheckLine("Sanctuaries", function() return db.triggers.sanctuary end, function(v) db.triggers.sanctuary = v end)
    local townCount = 0
    for _ in pairs(ns.TownAreas) do townCount = townCount + 1 end
    CheckLine(("Towns (built-in list of %d)"):format(townCount), function() return db.triggers.towns end, function(v) db.triggers.towns = v end)
    CheckLine("My own safe areas (listed at the bottom)", function() return db.triggers.custom end, function(v) db.triggers.custom = v end)

    -- Restock
    Header("Keep stocked")
    NumberLine("Each poison in my active set, at least", function() return db.stock.poison end, function(n) db.stock.poison = n end)
    NumberLine("Each stone in my active set, at least", function() return db.stock.stone end, function(n) db.stock.stone = n end)
    CheckNumberLine("Blinding Powder (once you know Blind)", db.powders.blinding)
    CheckNumberLine("Flash Powder (once you know Vanish)", db.powders.flash)

    -- Weapons
    Header("Weapons")
    CheckLine("Warn me when a weapon has no poison or it's running out", function() return db.weapons.warn end, function(v) db.weapons.warn = v end)
    NumberLine("Running out means fewer minutes than", function() return db.weapons.minMinutes end, function(n) db.weapons.minMinutes = n end, LEFT + 26)
    NumberLine("or fewer charges than", function() return db.weapons.minCharges end, function(n) db.weapons.minCharges = n end, LEFT + 26)
    CheckLine("Show the weapon bar", function() return db.bar.show end, function(v) db.bar.show = v end)
    CheckLine("Stack it vertically", function() return db.bar.vertical end, function(v) db.bar.vertical = v; ns.LayoutBar() end, 26)
    CheckLine("Fade the weapon bar while everything's fine", function() return db.bar.fade end, function(v) db.bar.fade = v end, 26)
    NumberLine("Weapon bar size (%)", function() return math.floor((db.bar.scale or 1) * 100 + 0.5) end,
        function(n) ns.SetBarScale(math.min(math.max(n, 50), 200) / 100) end, LEFT + 26)
    local unlockBtn = Button(content, "Unlock to move", 130, function()
        ns.SetUnlocked(not ns.IsUnlocked())
        ns.RefreshOptions()
    end)
    unlockBtn:SetPoint("TOPLEFT", LEFT + 30, y - 2)
    OnRefresh(function() unlockBtn:SetText(ns.IsUnlocked() and "Lock in place" or "Unlock to move") end)
    local previewBtn = Button(content, "Test the look", 120, ns.PreviewLook)
    previewBtn:SetPoint("LEFT", unlockBtn, "RIGHT", 8, 0)
    y = y - 30

    -- Alerts
    Header("Alerts")
    CheckLine("Show alerts in the middle of the screen (otherwise chat only)", function() return db.raidWarning end, function(v) db.raidWarning = v end)
    CheckLine("Play a sound", function() return db.sound end, function(v) db.sound = v end)
    CheckLine("Show the minimap button", function() return not db.minimap.hide end,
        function(v) db.minimap.hide = not v; ns.UpdateMinimapButton() end)
    NumberLine("Minutes before repeating the same alert", function() return math.floor(db.cooldown / 60) end, function(n) db.cooldown = n * 60 end)
    local test = Button(content, "Check now", 110, function() ns.CheckTown(true) end)
    test:SetPoint("TOPLEFT", LEFT + 4, y - 2)
    y = y - 30

    -- Lockpicking service
    Header("Lockpicking service")
    local advLabel = Label(content, "Advert (%skill% becomes your Lockpicking skill)", "GameFontHighlightSmall")
    advLabel:SetPoint("TOPLEFT", LEFT + 4, y)
    y = y - 16
    local adv = TextBox(content, 500, function() return db.locks.advert end, function(t) db.locks.advert = t end)
    adv:SetPoint("TOPLEFT", LEFT + 8, y)
    y = y - 28
    NumberLine("Chat channel number (2 is usually Trade)", function() return db.locks.channel end, function(n) db.locks.channel = n end)
    NumberLine("Seconds between adverts", function() return db.locks.cooldown end, function(n) db.locks.cooldown = math.max(n, 30) end)
    local openLocks = Button(content, "Open lockpicking window", 190, RogueLife_ToggleLocks)
    openLocks:SetPoint("TOPLEFT", LEFT + 4, y - 2)
    y = y - 30

    -- Poison sets
    Header("Poison sets")
    local setNote = Label(content, "Pick the active set with the round button. Click a poison or stone to change it, right-click to go back.", "GameFontHighlightSmall")
    setNote:SetPoint("TOPLEFT", LEFT, y)
    setNote:SetWidth(520)
    setNote:SetJustifyH("LEFT")
    y = y - 26
    local setsAnchor = CreateFrame("Frame", nil, content)
    setsAnchor:SetSize(1, 1)
    setsAnchor:SetPoint("TOPLEFT", LEFT, y)
    local setList = MakeList(setsAnchor, SET_ROW_HEIGHT, MakeSetRow, function() return ns.db.sets end)
    local addSet = Button(content, "Add a set", 110, function()
        table.insert(ns.db.sets, { name = "New set", mh = { poison = "instant", stone = "none" }, oh = { poison = "instant", stone = "none" } })
        ns.RefreshOptions()
    end)
    addSet:SetPoint("TOPLEFT", setList, "BOTTOMLEFT", 4, -6)

    -- Extra items
    local _, itemNote = AnchoredHeader(addSet, "Extra items to carry",
        "Drag an item into the box, shift-click it from your bags, or type its name or item ID.")
    local addBox = CreateFrame("EditBox", nil, content, "InputBoxTemplate")
    addBox:SetSize(230, 20)
    addBox:SetAutoFocus(false)
    addBox:SetPoint("TOPLEFT", itemNote, "BOTTOMLEFT", 6, -8)
    local addMin = CreateFrame("EditBox", nil, content, "InputBoxTemplate")
    addMin:SetSize(50, 20)
    addMin:SetAutoFocus(false)
    addMin:SetNumeric(true)
    addMin:SetMaxLetters(5)
    addMin:SetText("1")
    addMin:SetPoint("LEFT", addBox, "RIGHT", 16, 0)
    local addBtn = Button(content, "Add", 80)
    addBtn:SetPoint("LEFT", addMin, "RIGHT", 12, 0)
    local function TakeCursorItem(self)
        local kind, itemID, link = GetCursorInfo()
        if kind == "item" then self:SetText(link or tostring(itemID)); ClearCursor() end
    end
    addBox:SetScript("OnReceiveDrag", TakeCursorItem)
    addBox:HookScript("OnMouseDown", TakeCursorItem)
    addBox:SetScript("OnEscapePressed", addBox.ClearFocus)
    local function InsertLink(link) if link and addBox:HasFocus() then addBox:SetText(link) end end
    if ChatEdit_InsertLink then hooksecurefunc("ChatEdit_InsertLink", InsertLink) end
    if ChatFrameUtil and ChatFrameUtil.InsertLink then hooksecurefunc(ChatFrameUtil, "InsertLink", InsertLink) end
    local function AddItem()
        local id = ns.ResolveItem(addBox:GetText())
        if not id then ns.Print("couldn't find that item. Try dragging it into the box."); return end
        db.items[id] = math.max(tonumber(addMin:GetText()) or 1, 1)
        addBox:SetText(""); addBox:ClearFocus(); addMin:SetText("1")
        ns.RefreshOptions()
    end
    addBtn:SetScript("OnClick", AddItem)
    addBox:SetScript("OnEnterPressed", AddItem)
    addMin:SetScript("OnEnterPressed", AddItem)
    local itemAnchor = CreateFrame("Frame", nil, content)
    itemAnchor:SetSize(1, 1)
    itemAnchor:SetPoint("TOPLEFT", addBox, "BOTTOMLEFT", -6, -4)
    local itemList = MakeList(itemAnchor, ROW_HEIGHT, MakeItemRow, SortedItems, "No extra items yet.")

    -- Own safe areas
    local _, spotNote = AnchoredHeader(itemList, "My own safe areas",
        "Stand somewhere you want your supplies checked and click the button. Shared by all your characters, in any game language.")
    local here = Button(content, "Add where I am now", 160, function()
        ns.AddCurrentSpot()
        ns.RefreshOptions()
    end)
    here:SetPoint("TOPLEFT", spotNote, "BOTTOMLEFT", 0, -8)
    local whereNow = content:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
    whereNow:SetPoint("LEFT", here, "RIGHT", 10, 0)
    OnRefresh(function() whereNow:SetText("You're in: " .. (ns.CurrentLocationName() or "?")) end)
    local spotList = MakeList(here, ROW_HEIGHT, MakeSpotRow, ns.GetCustomSpots, "None added yet.")

    OnRefresh(function()
        C_Timer.After(0, function()
            local top, bottom = content:GetTop(), spotList:GetBottom()
            if top and bottom then content:SetHeight(top - bottom + 30) end
        end)
    end)
    panel:SetScript("OnShow", function()
        BuildChoices()
        ns.RefreshOptions()
    end)

    if Settings and Settings.RegisterCanvasLayoutCategory then
        category = Settings.RegisterCanvasLayoutCategory(panel, "Rogue Life")
        Settings.RegisterAddOnCategory(category)
    elseif InterfaceOptions_AddCategory then
        InterfaceOptions_AddCategory(panel)
    end
end

ns.On("ADDON_READY", Build)
