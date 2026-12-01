-- Rogue Life main window: one window with tabs for Poisons, Make, Lockpicking, Supplies and Settings.
local _, ns = ...
local S = ns.Style

local W, H = 600, 650
local INNER = W - 24
local win, tabs
local pages, pageRefresh = {}, {}
local current = "poisons"

local function RefreshCurrent()
    if win and win:IsShown() and pageRefresh[current] then pageRefresh[current]() end
end
ns.RefreshOptions = RefreshCurrent
ns.RefreshLocks = RefreshCurrent

local function Changed()
    ns.ResetArea()
    ns.UpdateButtons()
    RefreshCurrent()
end

-- Simple pool so lists can grow and shrink
local function Pool(make)
    local p = { items = {} }
    function p:Get(i) local f = self.items[i]; if not f then f = make(); self.items[i] = f end; f:Show(); return f end
    function p:HideFrom(i) for j = i, #self.items do self.items[j]:Hide() end end
    return p
end

------------------------------------------------------------
-- Form helpers for pages that stack rows (Supplies, Settings)
------------------------------------------------------------
local function Form(parent)
    local f = { parent = parent, y = 0, refresh = {} }
    function f:Section(text)
        self.y = self.y - (self.y == 0 and 2 or 16)
        local t = S.Section(parent, text)
        t:SetPoint("TOPLEFT", 0, self.y)
        self.y = self.y - 20
    end
    function f:Note(text, h)
        local n = S.Text(parent, 11, "regular", S.win.muted)
        n:SetPoint("TOPLEFT", 0, self.y)
        n:SetWidth(INNER - 30)
        n:SetText(text)
        self.y = self.y - (h or 18)
        return n
    end
    function f:Check(label, get, set, indent)
        local c = S.Check(parent, label, get, set, Changed)
        c:SetPoint("TOPLEFT", indent or 0, self.y)
        table.insert(self.refresh, c.refresh)
        self.y = self.y - 24
        return c
    end
    function f:Number(label, get, set, indent)
        local l = S.Text(parent, 12, "regular")
        l:SetPoint("TOPLEFT", (indent or 0) + 2, self.y - 5)
        l:SetText(label)
        local eb = S.EditBox(parent, 56, true, get, set, Changed)
        eb:SetPoint("TOPLEFT", 380, self.y)
        table.insert(self.refresh, eb.refresh)
        self.y = self.y - 28
        return eb
    end
    function f:CheckNumber(label, tbl)
        self:Check(label, function() return tbl.enabled end, function(v) tbl.enabled = v end)
        local eb = S.EditBox(parent, 56, true, function() return tbl.min end, function(n) tbl.min = n end, Changed)
        eb:SetPoint("TOPLEFT", 380, self.y + 26)
        table.insert(self.refresh, eb.refresh)
    end
    function f:Text(label, width, get, set)
        local l = S.Text(parent, 11, "regular", S.win.muted)
        l:SetPoint("TOPLEFT", 0, self.y - 6)
        l:SetText(label)
        local eb = S.EditBox(parent, width, false, get, set, Changed)
        eb:SetPoint("TOPLEFT", 90, self.y)
        table.insert(self.refresh, eb.refresh)
        self.y = self.y - 30
        return eb
    end
    function f:Buttons(defs)
        local prev
        for _, d in ipairs(defs) do
            local b = S.WButton(parent, d.text, d.width or 130, 26, d.onClick, d.primary)
            if prev then b:SetPoint("LEFT", prev, "RIGHT", 8, 0) else b:SetPoint("TOPLEFT", 0, self.y) end
            if d.refresh then table.insert(self.refresh, function() d.refresh(b) end) end
            prev = b
        end
        self.y = self.y - 34
    end
    function f:Refresh() for _, fn in ipairs(self.refresh) do fn() end end
    return f
end

-- A page whose content scrolls
local function ScrollPage(page)
    local scroll, content = S.ScrollArea(page)
    scroll:SetPoint("TOPLEFT")
    scroll:SetPoint("BOTTOMRIGHT", -18, 0)
    content:SetWidth(INNER - 18)
    return content
end

------------------------------------------------------------
-- Poisons: your sets
------------------------------------------------------------
local editing = 1

local function FamilyIcon(fam, best)
    if best and best[fam.key] then return ns.ItemIcon(best[fam.key].itemID) end
    return ns.ItemIcon(fam.ids[#fam.ids])
end

local function SetSummary(set)
    local function hand(h)
        local p = h.poison ~= "none" and ns.Family(h.poison)
        local st = h.stone ~= "none" and ns.Family(h.stone)
        local txt = p and (p.displayName or p.name):gsub(" Poison", "") or "none"
        if st then txt = txt .. " + stone" end
        return txt
    end
    return ("MH %s  |  OH %s"):format(hand(set.mh), hand(set.oh))
end

local function BuildPoisons(page)
    local _, bestForIcons
    local leftW = 200
    local list = CreateFrame("Frame", nil, page)
    list:SetPoint("TOPLEFT")
    list:SetPoint("BOTTOMLEFT", 0, 34)
    list:SetWidth(leftW)
    local cards = Pool(function()
        local c = S.CardRow(list, leftW, 44)
        c.title:SetPoint("RIGHT", c, "RIGHT", -8, 0)
        c.sub:SetPoint("RIGHT", c, "RIGHT", -8, 0)
        c.tag:ClearAllPoints()
        c.tag:SetPoint("TOPRIGHT", -8, -6)
        c:SetScript("OnClick", function(self) editing = self.index; RefreshCurrent() end)
        return c
    end)
    local add = S.WButton(page, "+ New set", leftW, 26, function()
        table.insert(ns.db.sets, { name = "New set", mh = { poison = "instant", stone = "none" }, oh = { poison = "instant", stone = "none" } })
        editing = #ns.db.sets
        Changed()
    end)
    add:SetPoint("BOTTOMLEFT")

    local right = CreateFrame("Frame", nil, page)
    right:SetPoint("TOPLEFT", leftW + 14, 0)
    right:SetPoint("BOTTOMRIGHT")
    local rw = INNER - leftW - 14

    local nameLabel = S.Section(right, "Set name")
    nameLabel:SetPoint("TOPLEFT", 0, -2)
    local nameBox = S.EditBox(right, rw, false,
        function() return ns.db.sets[editing] and ns.db.sets[editing].name or "" end,
        function(t) if ns.db.sets[editing] then ns.db.sets[editing].name = t end end, Changed)
    nameBox:SetPoint("TOPLEFT", 0, -20)

    local use = S.WButton(right, "Use this set", 130, 26, function() ns.SetActive(editing); Changed() end, true)
    use:SetPoint("TOPLEFT", 0, -54)
    local del = S.WButton(right, "Delete", 80, 26, function()
        if #ns.db.sets <= 1 then ns.Print("you need at least one set."); return end
        table.remove(ns.db.sets, editing)
        if ns.db.activeSet >= editing and ns.db.activeSet > 1 then ns.db.activeSet = ns.db.activeSet - 1 end
        editing = math.max(1, editing - 1)
        Changed()
    end)
    del:SetPoint("LEFT", use, "RIGHT", 8, 0)

    local pickers = {}
    local function Picker(label, handKey, kind, families, y)
        local l = S.Section(right, label)
        l:SetPoint("TOPLEFT", 0, y)
        local choices = { { key = "none" } }
        for _, fam in ipairs(families) do table.insert(choices, { key = fam.key, fam = fam }) end
        local row = {}
        for i, c in ipairs(choices) do
            local b = S.IconButton(nil, right, nil, 38)
            b:SetPoint("TOPLEFT", (i - 1) * 44, y - 18)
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
            row[i] = b
        end
        table.insert(pickers, { row = row, handKey = handKey, kind = kind })
    end
    Picker("Main hand poison", "mh", "poison", ns.Poisons, -96)
    Picker("Main hand stone",  "mh", "stone",  ns.Stones,  -166)
    Picker("Off hand poison",  "oh", "poison", ns.Poisons, -236)
    Picker("Off hand stone",   "oh", "stone",  ns.Stones,  -306)

    local tip = S.Text(right, 11, "regular", S.win.muted)
    tip:SetPoint("TOPLEFT", 0, -378)
    tip:SetWidth(rw)
    tip:SetText("Dimmed icons aren't in your bags yet. Left-click a weapon on the bar to apply your set; right-click it to pick anything you're carrying.")

    pageRefresh.poisons = function()
        local counts, best = ns.ScanBags()
        if not ns.db.sets[editing] then editing = 1 end
        for i, set in ipairs(ns.db.sets) do
            local c = cards:Get(i)
            c.index = i
            c:ClearAllPoints()
            c:SetPoint("TOPLEFT", 0, -(i - 1) * 50)
            local mh = set.mh.poison ~= "none" and ns.Family(set.mh.poison)
            c.icon:SetTexture(mh and FamilyIcon(mh, best) or "Interface\\Icons\\Ability_Rogue_DualWeild")
            c.title:SetText(set.name)
            c.sub:SetText(SetSummary(set))
            c.tag:SetText(i == ns.db.activeSet and "In use" or "")
            c.tag:SetTextColor(unpack(S.win.good))
            c:SetSelected(i == editing)
        end
        cards:HideFrom(#ns.db.sets + 1)
        nameBox.refresh()
        local active = editing == ns.db.activeSet
        use.text:SetText(active and "In use" or "Use this set")
        use:SetPrimary(not active)
        local set = ns.db.sets[editing]
        for _, p in ipairs(pickers) do
            local cur = set and set[p.handKey][p.kind]
            for _, b in ipairs(p.row) do
                local c = b.choice
                if c.fam then
                    b.icon:SetTexture(FamilyIcon(c.fam, best))
                    local have = counts[c.fam.key] or 0
                    b.icon:SetDesaturated(have == 0)
                    b.icon:SetVertexColor(have == 0 and 0.6 or 1, have == 0 and 0.6 or 1, have == 0 and 0.6 or 1)
                    b.count:SetText(have > 0 and have or "")
                else
                    b.icon:SetTexture("Interface\\Buttons\\UI-GroupLoot-Pass-Up")
                    b.count:SetText("")
                end
                S.SetBorder(b, c.key == cur and S.accent or S.win.cardBorder)
            end
        end
    end
end

------------------------------------------------------------
-- Make: poison crafting
------------------------------------------------------------
local selectedRecipe
local openPoisons -- secure button that opens the Poisons window

local function PoisonsWindowOpen()
    return (ProfessionsFrame and ProfessionsFrame:IsShown()) or (TradeSkillFrame and TradeSkillFrame:IsShown()) or false
end

local function RecipeRows()
    local counts = ns.ScanBags()
    local rows = {}
    for itemID, rec in pairs(ns.acct.recipes or {}) do
        local fam, rank = ns.ClassifyItem(itemID)
        if fam then
            local canMake = math.huge
            for reagent, qty in pairs(rec.reagents) do
                canMake = math.min(canMake, math.floor(ns.ItemCount(reagent) / qty))
            end
            if canMake == math.huge then canMake = 0 end
            canMake = canMake * rec.makes
            -- How many more of this family your stock level wants (only for poisons in your set)
            local need = 0
            local set = ns.ActiveSet()
            if set and (set.mh.poison == fam.key or set.oh.poison == fam.key) then
                need = math.max(0, ns.db.stock.poison - (counts[fam.key] or 0))
            end
            table.insert(rows, { itemID = itemID, rec = rec, fam = fam, rank = rank or 0, have = ns.ItemCount(itemID),
                canMake = canMake, need = need })
        end
    end
    table.sort(rows, function(a, b)
        if (a.need > 0) ~= (b.need > 0) then return a.need > 0 end
        if a.fam.key ~= b.fam.key then return a.fam.key < b.fam.key end
        return a.rank > b.rank
    end)
    return rows
end

local function MakeRecipe(row, count)
    if not row or count < 1 then return end
    if not (C_TradeSkillUI and C_TradeSkillUI.CraftRecipe) then
        ns.Print("crafting isn't available on this client.")
        return
    end
    if not PoisonsWindowOpen() then
        ns.Print("open your Poisons window first (button below), then press Make again.")
        return
    end
    local crafts = math.max(1, math.ceil(count / row.rec.makes))
    local ok = pcall(C_TradeSkillUI.CraftRecipe, row.rec.recipeID, crafts)
    if not ok then ns.Print("couldn't start crafting. Check you have the reagents.") end
end

local function BuildMake(page)
    local listH = 300
    local scroll, content = S.ScrollArea(page)
    scroll:SetPoint("TOPLEFT")
    scroll:SetPoint("TOPRIGHT", -18, 0)
    scroll:SetHeight(listH)
    content:SetWidth(INNER - 18)
    local empty = S.Text(page, 12, "regular", S.win.muted)
    empty:SetPoint("TOPLEFT", 4, -6)
    empty:SetWidth(INNER - 30)
    empty:SetText("Rogue Life hasn't seen your recipes yet. Open your Poisons window once and they'll appear here.")
    local cards = Pool(function()
        local c = S.CardRow(content, INNER - 18, 44)
        c:SetScript("OnClick", function(self) selectedRecipe = self.row.itemID; RefreshCurrent() end)
        return c
    end)

    -- Detail panel
    local detail = CreateFrame("Frame", nil, page)
    detail:SetPoint("TOPLEFT", 0, -listH - 10)
    detail:SetPoint("BOTTOMRIGHT")
    S.Box(detail, S.win.card, S.win.cardBorder)
    local dTitle = S.Text(detail, 14, "bold")
    dTitle:SetPoint("TOPLEFT", 14, -12)
    local dSub = S.Text(detail, 11, "regular", S.win.muted)
    dSub:SetPoint("TOPLEFT", dTitle, "BOTTOMLEFT", 0, -4)
    local reagentLines = Pool(function()
        local r = CreateFrame("Frame", nil, detail)
        r:SetSize(INNER - 40, 22)
        r.icon = r:CreateTexture(nil, "ARTWORK")
        r.icon:SetSize(18, 18)
        r.icon:SetPoint("LEFT")
        r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        r.name = S.Text(r, 12, "regular")
        r.name:SetPoint("LEFT", r.icon, "RIGHT", 8, 0)
        r.count = S.Text(r, 12, "semi")
        r.count:SetPoint("RIGHT", -150, 0)
        r.count:SetJustifyH("RIGHT")
        return r
    end)
    local makeOne = S.WButton(detail, "Make 1", 90, 26)
    makeOne:SetPoint("BOTTOMRIGHT", -12, 12)
    local makeAll = S.WButton(detail, "Make what I need", 150, 26, nil, true)
    makeAll:SetPoint("RIGHT", makeOne, "LEFT", -8, 0)

    -- "Open Poisons" has to be a secure button (it casts your Poisons skill)
    openPoisons = CreateFrame("Button", "RogueLifeOpenPoisons", UIParent, "SecureActionButtonTemplate")
    openPoisons:SetSize(130, 26)
    openPoisons:RegisterForClicks("AnyUp", "AnyDown")
    openPoisons:SetAttribute("type", "spell")
    openPoisons:SetAttribute("spell", ns.SpellName(2842) or "Poisons")
    S.Box(openPoisons, S.win.card, S.win.cardBorder)
    openPoisons.text = S.Text(openPoisons, 12, "semi")
    openPoisons.text:SetPoint("CENTER")
    openPoisons.text:SetText("Open Poisons")
    openPoisons:SetScript("OnEnter", function(self) self:SetBackdropBorderColor(unpack(S.accent)) end)
    openPoisons:SetScript("OnLeave", function(self) self:SetBackdropBorderColor(unpack(S.win.cardBorder)) end)
    openPoisons:SetFrameStrata("DIALOG")
    openPoisons:Hide()

    pageRefresh.make = function()
        local rows = RecipeRows()
        empty:SetShown(#rows == 0)
        local sel
        for i, row in ipairs(rows) do
            local c = cards:Get(i)
            c.row = row
            c:ClearAllPoints()
            c:SetPoint("TOPLEFT", 0, -(i - 1) * 50)
            c.icon:SetTexture(ns.ItemIcon(row.itemID))
            c.title:SetText(ns.ItemName(row.itemID))
            c.sub:SetText(("You have %d  |  can make %d"):format(row.have, row.canMake))
            if row.need > 0 then
                c.tag:SetText(("Need %d"):format(row.need)); c.tag:SetTextColor(unpack(S.win.warn))
            elseif row.canMake > 0 then
                c.tag:SetText("Ready"); c.tag:SetTextColor(unpack(S.win.good))
            else
                c.tag:SetText("No reagents"); c.tag:SetTextColor(unpack(S.win.muted))
            end
            if not selectedRecipe then selectedRecipe = row.itemID end
            c:SetSelected(row.itemID == selectedRecipe)
            if row.itemID == selectedRecipe then sel = row end
        end
        cards:HideFrom(#rows + 1)
        content:SetHeight(math.max(#rows * 50, 10))

        detail:SetShown(sel ~= nil)
        if openPoisons then
            openPoisons:ClearAllPoints()
            openPoisons:SetPoint("BOTTOMLEFT", detail, "BOTTOMLEFT", 12, 12)
            if not InCombatLockdown() then openPoisons:SetShown(win:IsShown() and current == "make" and not PoisonsWindowOpen()) end
        end
        if not sel then return end
        dTitle:SetText(ns.ItemName(sel.itemID))
        dSub:SetText(("Makes %d each time  |  you have %d"):format(sel.rec.makes, sel.have))
        local i = 0
        for reagent, qty in pairs(sel.rec.reagents) do
            i = i + 1
            local r = reagentLines:Get(i)
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT", 14, -56 - (i - 1) * 24)
            r.icon:SetTexture(ns.ItemIcon(reagent))
            r.name:SetText(ns.ItemName(reagent))
            local have = ns.ItemCount(reagent)
            r.count:SetText(("%d / %d each"):format(have, qty))
            if have < qty then r.count:SetTextColor(1, 0.45, 0.45) else r.count:SetTextColor(unpack(S.win.text)) end
        end
        reagentLines:HideFrom(i + 1)
        local target = sel.need > 0 and math.min(sel.need, sel.canMake) or sel.canMake
        makeAll.text:SetText(sel.need > 0 and ("Make %d I need"):format(target) or ("Make all (%d)"):format(target))
        makeAll:SetScript("OnClick", function() MakeRecipe(sel, target) end)
        makeOne:SetScript("OnClick", function() MakeRecipe(sel, sel.rec.makes) end)
    end
end

------------------------------------------------------------
-- Lockpicking: Train / Requests / My bags
------------------------------------------------------------
local lockTab = "train"
local selectedRoute
local routeFilter, routeSearch = "all", ""

local function SpotStatus(r, skill)
    if not skill then return "", S.win.muted end
    if skill >= r.to then return "Done", S.win.muted end
    if skill >= r.from then return "Suggested", S.win.good end
    return ("From %d"):format(r.from), S.win.muted
end

local function BuildLocks(page)
    local skillLabel = S.Section(page, "Lockpicking")
    skillLabel:SetPoint("TOPLEFT", 0, -4)
    local big = S.Text(page, 24, "bold")
    big:SetPoint("TOPRIGHT", 0, 0)
    big:SetJustifyH("RIGHT")
    local capNote = S.Text(page, 11, "regular", S.win.muted)
    capNote:SetPoint("TOPLEFT", 0, -22)
    local line = S.ProgressLine(page, 3)
    line:SetPoint("TOPLEFT", 0, -44)
    line:SetPoint("TOPRIGHT", 0, -44)

    local sub = CreateFrame("Frame", nil, page)
    sub:SetPoint("TOPLEFT", 0, -56)
    sub:SetSize(INNER, 26)
    local subTabs = S.Tabs(sub, {
        { key = "train", label = "Train" }, { key = "requests", label = "Requests" }, { key = "bags", label = "My bags" },
    }, INNER, function(key) lockTab = key; RefreshCurrent() end)

    -- Train view
    local train = CreateFrame("Frame", nil, page)
    train:SetPoint("TOPLEFT", 0, -92)
    train:SetPoint("BOTTOMRIGHT")
    local search = S.SearchBox(train, INNER - 110, "Search...", function(t) routeSearch = t:lower(); RefreshCurrent() end)
    search:SetPoint("TOPLEFT")
    local filter = S.WButton(train, "All", 100, 26, function()
        routeFilter = routeFilter == "all" and "suggested" or "all"
        RefreshCurrent()
    end)
    filter:SetPoint("TOPRIGHT")
    local scroll, content = S.ScrollArea(train)
    scroll:SetPoint("TOPLEFT", 0, -34)
    scroll:SetPoint("TOPRIGHT", -18, -34)
    scroll:SetHeight(230)
    content:SetWidth(INNER - 18)
    local routeCards = Pool(function()
        local c = S.CardRow(content, INNER - 18, 44)
        c:SetScript("OnClick", function(self) selectedRoute = self.route; RefreshCurrent() end)
        return c
    end)
    local detail = CreateFrame("Frame", nil, train)
    detail:SetPoint("TOPLEFT", 0, -274)
    detail:SetPoint("BOTTOMRIGHT")
    S.Box(detail, S.win.card, S.win.cardBorder)
    local dTitle = S.Text(detail, 14, "bold")
    dTitle:SetPoint("TOPLEFT", 14, -12)
    local dWhat = S.Text(detail, 12, "regular")
    dWhat:SetPoint("TOPLEFT", dTitle, "BOTTOMLEFT", 0, -8)
    dWhat:SetWidth(INNER - 30)
    local dWarn = S.Text(detail, 12, "regular", S.win.warn)
    dWarn:SetPoint("TOPLEFT", dWhat, "BOTTOMLEFT", 0, -4)
    dWarn:SetWidth(INNER - 30)
    local dWhere = S.Text(detail, 11, "regular", S.win.muted)
    dWhere:SetPoint("BOTTOMLEFT", 14, 18)
    local track = S.WButton(detail, "Track", 80, 26, function() if selectedRoute then ns.PinSpot(selectedRoute) end end)
    track:SetPoint("BOTTOMRIGHT", -12, 12)
    track.tooltip = "Puts a pin on your map and tracks it (uses TomTom if you have it)."
    local map = S.WButton(detail, "Map", 80, 26, function()
        local r = selectedRoute
        if not r or not r.map then return end
        if WorldMapFrame then
            if not WorldMapFrame:IsShown() and ToggleWorldMap then ToggleWorldMap() end
            if WorldMapFrame.SetMapID then WorldMapFrame:SetMapID(r.map) end
        end
    end)
    map:SetPoint("RIGHT", track, "LEFT", -8, 0)

    -- Requests view
    local req = CreateFrame("Frame", nil, page)
    req:SetPoint("TOPLEFT", 0, -92)
    req:SetPoint("BOTTOMRIGHT")
    local duty = S.WButton(req, "", 130, 26, function() ns.SetDuty(not ns.db.locks.duty) end)
    duty:SetPoint("TOPLEFT")
    local advertise = S.WButton(req, "Advertise", 110, 26, ns.Advertise)
    advertise:SetPoint("LEFT", duty, "RIGHT", 8, 0)
    local stats = S.Text(req, 11, "regular", S.win.muted)
    stats:SetPoint("TOPRIGHT", 0, -7)
    stats:SetJustifyH("RIGHT")
    local rScroll, rContent = S.ScrollArea(req)
    rScroll:SetPoint("TOPLEFT", 0, -36)
    rScroll:SetPoint("BOTTOMRIGHT", -18, 0)
    rContent:SetWidth(INNER - 18)
    local rHead = {}
    for _, k in ipairs({ "Requests", "Holding for others", "Recent jobs" }) do
        rHead[k] = S.Section(rContent, k)
    end
    local rEmpty = {}
    for _, k in ipairs({ "req", "hold", "hist" }) do
        rEmpty[k] = S.Text(rContent, 11, "regular", S.win.muted)
        rEmpty[k]:SetWidth(INNER - 40)
    end
    local reqCards = Pool(function()
        local c = S.CardRow(rContent, INNER - 18, 44)
        c.invite = S.WButton(c, "Invite", 70, 24, function() ns.Invite(c.name) end, true)
        c.invite:SetPoint("RIGHT", -40, 0)
        c.x = S.WButton(c, "x", 24, 24, function() ns.DismissRequest(c.name) end)
        c.x:SetPoint("RIGHT", -10, 0)
        c.tag:Hide()
        return c
    end)
    local holdCards = Pool(function()
        local c = S.CardRow(rContent, INNER - 18, 44)
        c.done = S.WButton(c, "Returned", 90, 24, function() ns.ClearHolding(c.index) end)
        c.done:SetPoint("RIGHT", -10, 0)
        c.tag:Hide()
        return c
    end)
    local histText = S.Text(rContent, 12, "regular")
    histText:SetWidth(INNER - 40)
    histText:SetSpacing(4)

    -- My bags view
    local bags = CreateFrame("Frame", nil, page)
    bags:SetPoint("TOPLEFT", 0, -92)
    bags:SetPoint("BOTTOMRIGHT")
    local bagNote = S.Text(bags, 11, "regular", S.win.muted)
    bagNote:SetPoint("TOPLEFT")
    bagNote:SetWidth(INNER)
    bagNote:SetText("Locked boxes in your bags. The Pick Lock button next to your weapon bar picks them one at a time, then opens them.")
    local bScroll, bContent = S.ScrollArea(bags)
    bScroll:SetPoint("TOPLEFT", 0, -34)
    bScroll:SetPoint("BOTTOMRIGHT", -18, 0)
    bContent:SetWidth(INNER - 18)
    local bagCards = Pool(function() return S.CardRow(bContent, INNER - 18, 44) end)
    local bagEmpty = S.Text(bContent, 12, "regular", S.win.muted)
    bagEmpty:SetPoint("TOPLEFT", 2, -4)
    bagEmpty:SetText("No locked boxes in your bags.")

    pageRefresh.locks = function()
        local locks = ns.db.locks
        local skill = ns.LockSkill()
        local cap = ns.LockCap()
        big:SetText(skill and ("%d |cff8e8e9c/ %d|r"):format(skill, cap) or ("|cff8e8e9ccap|r %d"):format(cap))
        capNote:SetText(skill and (skill >= cap and skill < 300 and "At your cap. It rises by 5 each level." or ("Max 300. Your level allows %d."):format(cap)) or "Learn Pick Lock from a rogue trainer to start.")
        line:SetMinMaxValues(0, cap > 0 and cap or 1)
        line:SetValue(skill or 0)
        subTabs:Highlight(lockTab)
        train:SetShown(lockTab == "train")
        req:SetShown(lockTab == "requests")
        bags:SetShown(lockTab == "bags")

        if lockTab == "train" then
            filter.text:SetText(routeFilter == "all" and "All" or "Suggested")
            local shown = 0
            local firstSuggested
            for _, r in ipairs(ns.LockRoute) do
                local status, colour = SpotStatus(r, skill)
                local hay = (r.name .. " " .. r.zone):lower()
                local passFilter = routeFilter == "all" or status == "Suggested"
                local passSearch = routeSearch == "" or hay:find(routeSearch, 1, true)
                if passFilter and passSearch then
                    shown = shown + 1
                    local c = routeCards:Get(shown)
                    c.route = r
                    c:ClearAllPoints()
                    c:SetPoint("TOPLEFT", 0, -(shown - 1) * 50)
                    c.icon:SetTexture(136058) -- lockpicking icon
                    c.title:SetText(r.name)
                    c.sub:SetText(("%s  |  %d-%d"):format(r.zone, r.from, r.to))
                    c.tag:SetText(status)
                    c.tag:SetTextColor(colour[1], colour[2], colour[3])
                    if status == "Suggested" and not firstSuggested then firstSuggested = r end
                end
            end
            routeCards:HideFrom(shown + 1)
            content:SetHeight(math.max(shown * 50, 10))
            if not selectedRoute then selectedRoute = firstSuggested or ns.LockRoute[1] end
            for i = 1, shown do routeCards.items[i]:SetSelected(routeCards.items[i].route == selectedRoute) end
            local r = selectedRoute
            dTitle:SetText(r.name)
            dWhat:SetText(r.what)
            dWarn:SetText(r.warn or "")
            dWhere:SetText(r.map and ("%s  |  around %.0f, %.0f"):format(r.zone, r.x, r.y) or r.zone)
            map:SetShown(r.map ~= nil)
            track:SetShown(r.map ~= nil)
            win.footer:SetText(("%d spots  |  /rl locks"):format(#ns.LockRoute))

        elseif lockTab == "requests" then
            duty.text:SetText(locks.duty and "On duty" or "Go on duty")
            duty:SetPrimary(not locks.duty)
            stats:SetText(("Jobs %d   Tips %s"):format(locks.jobs, locks.tips > 0 and GetCoinTextureString(locks.tips) or "none"))
            local y = 0
            local function place(f, h, x) f:ClearAllPoints(); f:SetPoint("TOPLEFT", x or 0, y); y = y - h end
            place(rHead["Requests"], 20)
            local reqs = ns.requests
            rEmpty.req:SetShown(#reqs == 0)
            if #reqs == 0 then
                rEmpty.req:SetText(locks.duty and "Watching chat. Nobody's asked yet." or "Go on duty to watch chat for people asking for a rogue.")
                place(rEmpty.req, 22, 2)
            end
            for i, r in ipairs(reqs) do
                local c = reqCards:Get(i)
                c.name = r.name
                c.icon:SetTexture(132320)
                c.title:SetText(r.name)
                c.sub:SetText(r.text)
                c.invite.text:SetText(r.invited and "Invited" or "Invite")
                c.invite:SetPrimary(not r.invited)
                place(c, 50)
            end
            reqCards:HideFrom(#reqs + 1)
            y = y - 6
            place(rHead["Holding for others"], 20)
            local holding = locks.holding
            rEmpty.hold:SetShown(#holding == 0)
            if #holding == 0 then
                rEmpty.hold:SetText("Nothing. Boxes people trade into your bags show up here until you hand them back.")
                place(rEmpty.hold, 22, 2)
            end
            for i, h in ipairs(holding) do
                local c = holdCards:Get(i)
                c.index = i
                c.icon:SetTexture(ns.ItemIcon(h.itemID))
                c.title:SetText(("%dx %s"):format(h.count, ns.ItemName(h.itemID)))
                c.sub:SetText("For " .. h.name)
                place(c, 50)
            end
            holdCards:HideFrom(#holding + 1)
            y = y - 6
            place(rHead["Recent jobs"], 20)
            local lines = {}
            for i = 1, math.min(#locks.history, 10) do
                local h = locks.history[i]
                table.insert(lines, ("%s  |cff8e8e9c%d box%s|r%s"):format(h.name, h.boxes, h.boxes == 1 and "" or "es",
                    h.tip > 0 and ("  " .. GetCoinTextureString(h.tip)) or ""))
            end
            histText:SetText(#lines > 0 and table.concat(lines, "\n") or "|cff8e8e9cNo jobs yet.|r")
            place(histText, (histText:GetStringHeight() or 16) + 10, 2)
            rContent:SetHeight(-y + 10)
            win.footer:SetText(("%d requests  |  /rl duty"):format(#reqs))

        else
            local boxes = ns.ScanAllLockboxes()
            bagEmpty:SetShown(#boxes == 0)
            for i, b in ipairs(boxes) do
                local c = bagCards:Get(i)
                c:ClearAllPoints()
                c:SetPoint("TOPLEFT", 0, -(i - 1) * 50)
                c.icon:SetTexture(ns.ItemIcon(b.itemID))
                c.title:SetText((b.count > 1 and (b.count .. "x ") or "") .. ns.ItemName(b.itemID))
                c.sub:SetText(b.required and ("Needs %d Lockpicking"):format(b.required) or "Locked")
                c.tag:SetText(b.canPick and "Can pick" or "Too hard")
                local col = b.canPick and S.win.good or S.win.muted
                c.tag:SetTextColor(col[1], col[2], col[3])
            end
            bagCards:HideFrom(#boxes + 1)
            bContent:SetHeight(math.max(#boxes * 50, 10))
            win.footer:SetText(("%d locked boxes"):format(#boxes))
        end
    end
end

------------------------------------------------------------
-- Supplies
------------------------------------------------------------
local function BuildSupplies(page)
    local content = ScrollPage(page)
    local f = Form(content)
    local db = ns.db

    f:Section("In your bags")
    local grid = CreateFrame("Frame", nil, content)
    grid:SetPoint("TOPLEFT", 0, f.y)
    grid:SetSize(INNER - 20, 100)
    local cells = Pool(function()
        local c = CreateFrame("Frame", nil, grid)
        c:SetSize(176, 44)
        S.Box(c, S.win.card, S.win.cardBorder)
        c.icon = S.IconButton(nil, c, nil, 30)
        c.icon:SetPoint("LEFT", 7, 0)
        c.count = S.Text(c, 14, "bold")
        c.count:SetPoint("TOPLEFT", c.icon, "TOPRIGHT", 9, -1)
        c.name = S.Text(c, 10, "regular", S.win.muted)
        c.name:SetPoint("BOTTOMLEFT", c.icon, "BOTTOMRIGHT", 9, 1)
        c.name:SetWidth(120)
        c.name:SetWordWrap(false)
        c.icon:SetScript("OnEnter", function(self)
            local e = c.entry
            if not e then return end
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:AddLine(e.name, unpack(S.accent))
            GameTooltip:AddLine(("You have %d. You want at least %d."):format(e.have, e.want), 1, 1, 1)
            GameTooltip:Show()
        end)
        c.icon:SetScript("OnLeave", GameTooltip_Hide)
        return c
    end)
    local gridEmpty = S.Text(grid, 12, "regular", S.win.muted)
    gridEmpty:SetPoint("TOPLEFT", 2, -2)
    gridEmpty:SetText("Nothing to track yet. Choose poisons on the Poisons tab, or add extra items below.")
    local gridY = f.y
    f.y = f.y - 150 -- room for three rows; adjusted on refresh

    local afterGrid = CreateFrame("Frame", nil, content)
    afterGrid:SetSize(INNER - 20, 10)
    local g = Form(afterGrid)
    g:Section("Keep stocked")
    g:Number("Each poison in the set you're using, at least", function() return db.stock.poison end, function(n) db.stock.poison = n end)
    g:Number("Each stone in the set you're using, at least", function() return db.stock.stone end, function(n) db.stock.stone = n end)
    g:CheckNumber("Blinding Powder (once you know Blind)", db.powders.blinding)
    g:CheckNumber("Flash Powder (once you know Vanish)", db.powders.flash)
    g:Check("Tell me as soon as anything drops below these", function() return db.lowNudge end, function(v) db.lowNudge = v end)
    g:Section("At the vendor")
    g:Check("Show a restock list beside the vendor window", function() return db.vendor.show end, function(v) db.vendor.show = v end)
    g:Check("Include reagents for the poisons I need to make", function() return db.vendor.reagents end, function(v) db.vendor.reagents = v end, 26)
    g:Check("Buy powders automatically when I open a vendor", function() return db.vendor.autoBuyPowders end, function(v) db.vendor.autoBuyPowders = v end)
    g:Section("Extra items to carry")
    g:Note("Drag an item into the box, shift-click it from your bags, or type its name or item ID.")
    local addCount = 1
    local addBox = CreateFrame("EditBox", nil, afterGrid)
    addBox:SetSize(300, 24)
    S.Box(addBox, S.win.card, S.win.cardBorder)
    addBox:SetAutoFocus(false)
    addBox:SetFont(S.FontFile("regular"), 12, "")
    addBox:SetTextInsets(8, 8, 0, 0)
    addBox:SetPoint("TOPLEFT", 0, g.y)
    local addMin = S.EditBox(afterGrid, 56, true, function() return addCount end, function(n) addCount = math.max(n, 1) end)
    addMin:SetPoint("LEFT", addBox, "RIGHT", 8, 0)
    addMin:SetText("1")
    local function AddItem()
        local id = ns.ResolveItem(addBox:GetText())
        if not id then ns.Print("couldn't find that item. Try dragging it into the box."); return end
        db.items[id] = math.max(addCount, 1)
        addBox:SetText(""); addBox:ClearFocus(); addCount = 1; addMin:SetText("1")
        Changed()
    end
    local addBtn = S.WButton(afterGrid, "Add", 70, 24, AddItem, true)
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
    g.y = g.y - 34
    local itemTop = g.y
    local itemRows = Pool(function()
        local r = CreateFrame("Frame", nil, afterGrid)
        r:SetSize(INNER - 20, 30)
        r.icon = S.IconButton(nil, r, nil, 24)
        r.icon:SetPoint("LEFT")
        r.name = S.Text(r, 12, "regular")
        r.name:SetPoint("LEFT", r.icon, "RIGHT", 9, 0)
        r.name:SetWidth(300)
        r.min = S.EditBox(r, 56, true,
            function() return ns.db.items[r.itemID] or 0 end,
            function(n) if r.itemID then ns.db.items[r.itemID] = math.max(n, 1) end end)
        r.min:SetPoint("LEFT", 380, 0)
        r.remove = S.WButton(r, "Remove", 80, 24, function() ns.db.items[r.itemID] = nil; Changed() end)
        r.remove:SetPoint("LEFT", r.min, "RIGHT", 8, 0)
        return r
    end)

    pageRefresh.supplies = function()
        local list = ns.TrackedSupplies()
        gridEmpty:SetShown(#list == 0)
        for i, e in ipairs(list) do
            local c = cells:Get(i)
            c.entry = e
            c:ClearAllPoints()
            c:SetPoint("TOPLEFT", ((i - 1) % 3) * 184, -math.floor((i - 1) / 3) * 50)
            c.icon.icon:SetTexture(e.icon)
            c.icon.icon:SetDesaturated(e.have == 0)
            local short = e.have < e.want
            S.SetBorder(c.icon, short and S.bad or S.win.cardBorder)
            c.count:SetText(("%d |cff8e8e9c/ %d|r"):format(e.have, e.want))
            if short then c.count:SetTextColor(1, 0.45, 0.45) else c.count:SetTextColor(unpack(S.win.text)) end
            c.name:SetText(e.name)
        end
        cells:HideFrom(#list + 1)
        local rows = math.max(1, math.ceil(#list / 3))
        local gridH = rows * 50
        grid:SetHeight(gridH)
        afterGrid:ClearAllPoints()
        afterGrid:SetPoint("TOPLEFT", 0, gridY - gridH - 4)
        g:Refresh()
        local ids = {}
        for id in pairs(ns.db.items) do table.insert(ids, id) end
        table.sort(ids, function(a, b) return ns.ItemName(a) < ns.ItemName(b) end)
        for i, id in ipairs(ids) do
            local r = itemRows:Get(i)
            r.itemID = id
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT", 0, itemTop - (i - 1) * 32)
            r.icon.icon:SetTexture(ns.ItemIcon(id))
            r.name:SetText(ns.ItemName(id))
            r.min.refresh()
        end
        itemRows:HideFrom(#ids + 1)
        content:SetHeight(-gridY + gridH + (-itemTop) + #ids * 32 + 30)
        win.footer:SetText("Stock is per character  |  /rl")
    end
end

------------------------------------------------------------
-- Settings: weapon bar, alerts, places, lockpicking service
------------------------------------------------------------
local function BuildSettings(page)
    local content = ScrollPage(page)
    local f = Form(content)
    local db = ns.db

    f:Section("Weapon bar")
    f:Check("Show the weapon bar", function() return db.bar.show end, function(v) db.bar.show = v end)
    f:Check("Fade it while everything's fine", function() return db.bar.fade end, function(v) db.bar.fade = v end)
    f:Check("Stack it vertically", function() return db.bar.vertical end, function(v) db.bar.vertical = v; ns.LayoutBar() end)
    f:Number("Size (%)", function() return math.floor((db.bar.scale or 1) * 100 + 0.5) end,
        function(n) ns.SetBarScale(math.min(math.max(n, 50), 200) / 100) end)
    f:Buttons({
        { text = "Unlock to move", width = 140, onClick = function() ns.SetUnlocked(not ns.IsUnlocked()); RefreshCurrent() end,
          refresh = function(b) b.text:SetText(ns.IsUnlocked() and "Lock in place" or "Unlock to move") end },
        { text = "Test the look", width = 130, onClick = ns.PreviewLook },
    })

    f:Section("Warnings and alerts")
    f:Check("Warn me when a weapon has no poison or it's running out", function() return db.weapons.warn end, function(v) db.weapons.warn = v end)
    f:Number("Running out means fewer minutes than", function() return db.weapons.minMinutes end, function(n) db.weapons.minMinutes = n end, 26)
    f:Number("or fewer charges than", function() return db.weapons.minCharges end, function(n) db.weapons.minCharges = n end, 26)
    f:Check("Show alerts in the middle of the screen (otherwise chat only)", function() return db.raidWarning end, function(v) db.raidWarning = v end)
    f:Check("Play a sound", function() return db.sound end, function(v) db.sound = v end)
    f:Number("Minutes before repeating the same alert", function() return math.floor(db.cooldown / 60) end, function(n) db.cooldown = n * 60 end)
    f:Check("Show the minimap button", function() return not db.minimap.hide end, function(v) db.minimap.hide = not v; ns.UpdateMinimapButton() end)
    f:Check("Enable reminders for this character", function() return db.enabled end, function(v) db.enabled = v end)

    f:Section("Check my supplies when I enter")
    f:Check("Rested areas (cities and inns)", function() return db.triggers.rested end, function(v) db.triggers.rested = v end)
    f:Check("Sanctuaries", function() return db.triggers.sanctuary end, function(v) db.triggers.sanctuary = v end)
    local count = 0
    for _ in pairs(ns.TownAreas) do count = count + 1 end
    f:Check(("Towns (built-in list of %d)"):format(count), function() return db.triggers.towns end, function(v) db.triggers.towns = v end)
    f:Check("My own places", function() return db.triggers.custom end, function(v) db.triggers.custom = v end)
    local whereNote = f:Note("")
    f:Buttons({
        { text = "Add where I am now", width = 160, onClick = function() ns.AddCurrentSpot(); Changed() end },
        { text = "Check now", width = 110, onClick = function() ns.CheckTown(true) end },
    })
    local placesTop = f.y
    local placeRows = Pool(function()
        local r = CreateFrame("Frame", nil, content)
        r:SetSize(INNER - 20, 28)
        r.name = S.Text(r, 12, "regular")
        r.name:SetPoint("LEFT", 2, 0)
        r.remove = S.WButton(r, "Remove", 80, 24, function() ns.RemoveSpot(r.spot); Changed() end)
        r.remove:SetPoint("LEFT", 380, 0)
        return r
    end)

    -- Lockpicking service settings sit below the places list
    local svc = CreateFrame("Frame", nil, content)
    svc:SetSize(INNER - 20, 10)
    local s = Form(svc)
    s:Section("Lockpicking service")
    s:Check("Invite people who ask, and whisper a greeting (while on duty)", function() return db.locks.autoInvite end, function(v) db.locks.autoInvite = v end)
    s:Check("Whisper thanks when someone tips", function() return db.locks.autoThank end, function(v) db.locks.autoThank = v end)
    s:Check("Leave the group after a job", function() return db.locks.autoLeave end, function(v) db.locks.autoLeave = v end)
    s:Note("%name% is the customer, %skill% your Lockpicking, %need% the skill their box needs.")
    s:Text("Advert", INNER - 110, function() return db.locks.advert end, function(t) db.locks.advert = t end)
    s:Text("Greeting", INNER - 110, function() return db.locks.greet end, function(t) db.locks.greet = t end)
    s:Text("Thanks", INNER - 110, function() return db.locks.thanks end, function(t) db.locks.thanks = t end)
    s:Text("Too high", INNER - 110, function() return db.locks.tooHigh end, function(t) db.locks.tooHigh = t end)
    s:Number("Chat channel number for adverts (2 is usually Trade)", function() return db.locks.channel end, function(n) db.locks.channel = n end)
    s:Number("Seconds between adverts", function() return db.locks.cooldown end, function(n) db.locks.cooldown = math.max(n, 30) end)

    pageRefresh.settings = function()
        f:Refresh()
        whereNote:SetText("You're in: " .. (ns.CurrentLocationName() or "?"))
        local spots = ns.GetCustomSpots()
        for i, spot in ipairs(spots) do
            local r = placeRows:Get(i)
            r.spot = spot
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT", 0, placesTop - (i - 1) * 30)
            r.name:SetText(spot.name)
        end
        placeRows:HideFrom(#spots + 1)
        local svcTop = placesTop - #spots * 30 - 4
        svc:ClearAllPoints()
        svc:SetPoint("TOPLEFT", 0, svcTop)
        s:Refresh()
        content:SetHeight(-svcTop - s.y + 20)
        win.footer:SetText("Settings are per character  |  places are shared")
    end
end

------------------------------------------------------------
-- Window
------------------------------------------------------------
local TITLES = { poisons = "Poisons", make = "Make poisons", locks = "Lockpicking", supplies = "Supplies", settings = "Settings" }

local function Select(key)
    current = key
    for k, p in pairs(pages) do p:SetShown(k == key) end
    win.title:SetText(TITLES[key])
    if openPoisons and not InCombatLockdown() and key ~= "make" then openPoisons:Hide() end
    win.footer:SetText("")
    RefreshCurrent()
end

local function Build()
    win = S.Window("RogueLifeMain", W, H, "ROGUE LIFE", "Poisons")
    local ver = S.Text(win.header, 10, "regular", S.win.muted)
    ver:SetPoint("LEFT", win.label, "RIGHT", 6, 0)
    ver:SetText("v" .. ns.version)

    local tabFrame = CreateFrame("Frame", nil, win)
    tabFrame:SetPoint("TOPLEFT", 12, -72)
    tabFrame:SetSize(INNER, 26)
    tabs = S.Tabs(tabFrame, {
        { key = "poisons", label = "Poisons" }, { key = "make", label = "Make" }, { key = "locks", label = "Lockpicking" },
        { key = "supplies", label = "Supplies" }, { key = "settings", label = "Settings" },
    }, INNER, Select)

    for _, key in ipairs({ "poisons", "make", "locks", "supplies", "settings" }) do
        local p = CreateFrame("Frame", nil, win)
        p:SetPoint("TOPLEFT", 12, -110)
        p:SetPoint("BOTTOMRIGHT", -12, 28)
        p:Hide()
        pages[key] = p
    end
    BuildPoisons(pages.poisons)
    BuildMake(pages.make)
    BuildLocks(pages.locks)
    BuildSupplies(pages.supplies)
    BuildSettings(pages.settings)

    win:SetScript("OnShow", function() tabs:Select(current) end)
    win:SetScript("OnHide", function()
        if openPoisons and not InCombatLockdown() then openPoisons:Hide() end
    end)
end

function ns.OpenOptions(tab)
    if not win then Build() end
    if tab then current = tab end
    if win:IsShown() then tabs:Select(current) else win:Show() end
end

function RogueLife_ToggleLocks()
    if win and win:IsShown() and current == "locks" then win:Hide() else ns.OpenOptions("locks") end
end

-- Keep the window current while it's open
ns.On("BAG_UPDATE_DELAYED", function() if win and win:IsShown() then RefreshCurrent() end end)
ns.On("TRADE_SKILL_SHOW", function() C_Timer.After(0.6, RefreshCurrent) end)
ns.On("TRADE_SKILL_CLOSE", function() C_Timer.After(0.2, RefreshCurrent) end)
ns.On("PLAYER_REGEN_DISABLED", function() if openPoisons then openPoisons:Hide() end end)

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
    text:SetText("Rogue Life has its own window. You can also type /rl or click the minimap button.")
    local open = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
    open:SetSize(200, 24)
    open:SetPoint("TOPLEFT", text, "BOTTOMLEFT", 0, -12)
    open:SetText("Open Rogue Life")
    open:SetScript("OnClick", function()
        if SettingsPanel and SettingsPanel:IsShown() then HideUIPanel(SettingsPanel) end
        ns.OpenOptions()
    end)
    if Settings and Settings.RegisterCanvasLayoutCategory then
        local category = Settings.RegisterCanvasLayoutCategory(panel, "Rogue Life")
        Settings.RegisterAddOnCategory(category)
    elseif InterfaceOptions_AddCategory then
        InterfaceOptions_AddCategory(panel)
    end
end)
