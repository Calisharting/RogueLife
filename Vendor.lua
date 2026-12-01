-- Rogue Life vendor help: buy what you're short of, including poison reagents, and craft poisons up to stock.
local _, ns = ...

------------------------------------------------------------
-- Poison recipes, read from your Poisons window and remembered
------------------------------------------------------------
-- ns.acct.recipes[outputItemID] = { recipeID = n, makes = n, reagents = { [itemID] = qty } }
local function LearnRecipes()
    local T = C_TradeSkillUI
    if not (T and T.GetAllRecipeIDs and T.GetRecipeSchematic) then return 0 end
    local ok, ids = pcall(T.GetAllRecipeIDs)
    if not ok or type(ids) ~= "table" then return 0 end
    local learned = 0
    for _, recipeID in ipairs(ids) do
        local okInfo, info = pcall(T.GetRecipeInfo, recipeID)
        local okSchem, schem = pcall(T.GetRecipeSchematic, recipeID, false)
        if okInfo and info and info.learned and okSchem and schem and schem.outputItemID then
            local fam = ns.ClassifyItem(schem.outputItemID)
            if fam then
                local reagents = {}
                for _, slot in ipairs(schem.reagentSlotSchematics or {}) do
                    local r = slot.reagents and slot.reagents[1]
                    if r and r.itemID then reagents[r.itemID] = slot.quantityRequired or 1 end
                end
                ns.acct.recipes[schem.outputItemID] = {
                    recipeID = recipeID,
                    makes = math.max(schem.quantityMin or 1, 1),
                    reagents = reagents,
                }
                learned = learned + 1
            end
        end
    end
    return learned
end

-- Best known recipe for a poison family (highest rank)
local function BestRecipe(famKey)
    local best, bestRank
    for itemID, rec in pairs(ns.acct.recipes) do
        local fam, rank = ns.ClassifyItem(itemID)
        if fam and fam.key == famKey and (not bestRank or (rank or 0) > bestRank) then
            best, bestRank = { itemID = itemID, rec = rec }, rank or 0
        end
    end
    return best
end

-- How many of each poison you need to make to reach your stock level
function ns.PoisonsToMake()
    local set = ns.ActiveSet()
    if not set then return {} end
    local counts = ns.ScanBags()
    local out, seen = {}, {}
    for _, hand in ipairs({ set.mh, set.oh }) do
        local key = hand.poison
        if key and key ~= "none" and not seen[key] then
            seen[key] = true
            local short = ns.db.stock.poison - (counts[key] or 0)
            local recipe = BestRecipe(key)
            if short > 0 and recipe then
                table.insert(out, { key = key, short = short, itemID = recipe.itemID, rec = recipe.rec,
                    crafts = math.ceil(short / recipe.rec.makes) })
            end
        end
    end
    return out
end

------------------------------------------------------------
-- What to buy here
------------------------------------------------------------
local function MerchantItem(i)
    if C_MerchantFrame and C_MerchantFrame.GetItemInfo then
        local info = C_MerchantFrame.GetItemInfo(i)
        if info then return info.name, info.price, info.stackCount or 1, info.numAvailable, info.isPurchasable ~= false end
    end
    local name, _, price, quantity, numAvailable, isPurchasable = GetMerchantItemInfo(i)
    return name, price, quantity or 1, numAvailable, isPurchasable ~= false
end

-- Everything you want in your bags: itemID -> count wanted
local function Wanted()
    local db = ns.db
    local want = {}
    local function add(id, n) if id and n > 0 then want[id] = math.max(want[id] or 0, n) end end
    for _, p in ipairs(ns.Powders) do
        local cfg = db.powders[p.key]
        if cfg.enabled and ns.KnowsSpell(p.spell, p.spellName) then add(p.id, cfg.min) end
    end
    for id, n in pairs(db.items) do add(id, n) end
    -- Reagents for the poisons you still need to make
    if db.vendor.reagents then
        local extra = {}
        for _, job in ipairs(ns.PoisonsToMake()) do
            for reagent, qty in pairs(job.rec.reagents) do
                extra[reagent] = (extra[reagent] or 0) + qty * job.crafts
            end
        end
        for id, n in pairs(extra) do want[id] = (want[id] or 0) + n end
    end
    return want
end

-- itemIDs that belong to a stocked poison/stone family can also be bought directly if sold
local function FamilyWant(itemID)
    local fam = ns.ClassifyItem(itemID)
    if not fam then return 0 end
    local set = ns.ActiveSet()
    if not set then return 0 end
    for _, hand in ipairs({ set.mh, set.oh }) do
        if hand.poison == fam.key then return ns.db.stock.poison end
        if hand.stone == fam.key then return ns.db.stock.stone end
    end
    return 0
end

function ns.ShoppingList()
    local list, total = {}, 0
    if not GetMerchantNumItems then return list, total end
    local want = Wanted()
    local counts = ns.ScanBags()
    for i = 1, GetMerchantNumItems() do
        local link = GetMerchantItemLink(i)
        local id = link and tonumber(link:match("item:(%d+)"))
        if id then
            local target = want[id] or 0
            local have = ns.ItemCount(id)
            local famTarget = FamilyWant(id)
            if famTarget > 0 then
                local fam = ns.ClassifyItem(id)
                target, have = famTarget, counts[fam.key] or 0
            end
            local need = target - have
            if need > 0 then
                local name, price, stack, available, purchasable = MerchantItem(i)
                if purchasable and price then
                    if available and available >= 0 then need = math.min(need, available) end
                    -- Items sold in bundles (e.g. vials in fives) are bought a bundle at a time
                    local bundles = math.ceil(need / stack)
                    local cost = bundles * price
                    table.insert(list, { index = i, itemID = id, name = name, need = bundles * stack,
                        stack = stack, bundles = bundles, cost = cost })
                    total = total + cost
                end
            end
        end
    end
    return list, total
end

function ns.BuyList(list)
    for _, entry in ipairs(list) do
        if (entry.stack or 1) > 1 then
            for _ = 1, entry.bundles do BuyMerchantItem(entry.index) end
        else
            local maxStack = (GetMerchantItemMaxStack and GetMerchantItemMaxStack(entry.index)) or entry.need
            local left = entry.need
            while left > 0 do
                local n = math.min(left, math.max(maxStack, 1))
                BuyMerchantItem(entry.index, n)
                left = left - n
            end
        end
    end
end

------------------------------------------------------------
-- Top up panel. Works with Blizzard's vendor window and with replacements such as TSM:
-- it follows the vendor events rather than Blizzard's frame, attaches beside Blizzard's
-- window when that's visible, and otherwise floats where you last put it.
------------------------------------------------------------
local shop
local merchantOpen = false
local shopLines = {}

-- Is Blizzard's own vendor window really on screen (not hidden or shrunk by another add-on)?
local function BlizzardMerchantVisible()
    local mf = MerchantFrame
    if not (mf and mf:IsShown() and mf:IsVisible()) then return false end
    local alpha = mf.GetEffectiveAlpha and mf:GetEffectiveAlpha()
    if alpha and alpha < 0.1 then return false end
    local scale = mf.GetEffectiveScale and mf:GetEffectiveScale()
    if scale and scale < 0.2 then return false end
    local left, top = mf:GetLeft(), mf:GetTop()
    if not left or not top then return false end
    if left > (UIParent:GetRight() or 99999) or top < 0 then return false end
    return true
end

local function PlaceShop()
    shop:ClearAllPoints()
    if BlizzardMerchantVisible() then
        shop:SetPoint("TOPLEFT", MerchantFrame, "TOPRIGHT", 6, 0)
        shop.floating = false
    else
        local p = ns.db.vendor.point
        if p then shop:SetPoint(p[1], UIParent, p[2], p[3], p[4]) else shop:SetPoint("LEFT", UIParent, "LEFT", 460, 80) end
        shop.floating = true
    end
end

local function BuildShop()
    local S = ns.Style
    shop = CreateFrame("Frame", "RogueLifeShop", UIParent)
    shop:SetSize(270, 100)
    shop:SetFrameStrata("HIGH")
    shop:SetClampedToScreen(true)
    shop:SetMovable(true)
    shop:EnableMouse(true)
    shop:RegisterForDrag("LeftButton")
    shop:SetScript("OnDragStart", function(self)
        if self.floating or IsShiftKeyDown() then self:StartMoving() end
    end)
    shop:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, rel, x, y = self:GetPoint()
        ns.db.vendor.point = { point, rel, x, y }
        self.floating = true
    end)
    S.Box(shop)
    local top = shop:CreateTexture(nil, "OVERLAY")
    top:SetPoint("TOPLEFT", 1, -1)
    top:SetPoint("TOPRIGHT", -1, -1)
    top:SetHeight(2)
    top:SetColorTexture(S.accent[1], S.accent[2], S.accent[3], 0.9)
    shop.label = S.Section(shop, "Rogue Life")
    shop.label:SetPoint("TOPLEFT", 12, -12)
    shop.title = S.Text(shop, 15, "bold")
    shop.title:SetPoint("TOPLEFT", 12, -26)
    shop.title:SetText("Top up")
    shop.note = S.Text(shop, 10, "regular", S.win.muted)
    shop.note:SetWidth(246)
    shop.buy = S.WButton(shop, "Top up", 246, 28, function() ns.TopUp() end, true)
    shop.buy:SetPoint("BOTTOM", 0, 12)
    shop:SetScript("OnEnter", function(self)
        if not self.floating then return end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine("Drag to move this panel.", 1, 1, 1)
        GameTooltip:Show()
    end)
    shop:SetScript("OnLeave", GameTooltip_Hide)
    shop:Hide()
end

local function ShopLine(i)
    local S = ns.Style
    local l = shopLines[i]
    if l then return l end
    l = CreateFrame("Frame", nil, shop)
    l:SetSize(246, 22)
    l.icon = l:CreateTexture(nil, "ARTWORK")
    l.icon:SetSize(18, 18)
    l.icon:SetPoint("LEFT")
    l.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    l.name = S.Text(l, 12, "regular")
    l.name:SetPoint("LEFT", l.icon, "RIGHT", 8, 0)
    l.name:SetWidth(150)
    l.name:SetWordWrap(false)
    l.cost = S.Text(l, 11, "regular", S.win.muted)
    l.cost:SetPoint("RIGHT")
    l.cost:SetJustifyH("RIGHT")
    shopLines[i] = l
    return l
end

function ns.RefreshShop()
    if not shop then return end
    if not merchantOpen or not ns.db.vendor.show then shop:Hide(); return end
    local list, total = ns.ShoppingList()
    if #list == 0 then shop:Hide(); return end
    for i, e in ipairs(list) do
        local l = ShopLine(i)
        l:ClearAllPoints()
        l:SetPoint("TOPLEFT", 12, -50 - (i - 1) * 24)
        l.icon:SetTexture(ns.ItemIcon(e.itemID))
        l.name:SetText(("%dx %s"):format(e.need, e.name or ns.ItemName(e.itemID)))
        l.cost:SetText(GetCoinTextureString(e.cost))
        l:Show()
    end
    for i = #list + 1, #shopLines do shopLines[i]:Hide() end
    local y = -50 - #list * 24 - 4
    local note = ""
    if ns.db.vendor.reagents and next(ns.acct.recipes or {}) == nil then
        note = "Open your Poisons window once so Rogue Life knows which reagents your poisons need."
    end
    shop.note:SetText(note)
    shop.note:ClearAllPoints()
    shop.note:SetPoint("TOPLEFT", 12, y)
    local noteH = note ~= "" and ((shop.note:GetStringHeight() or 24) + 6) or 0
    shop.buy.text:SetText("Top up  " .. GetCoinTextureString(total))
    shop:SetHeight(-y + noteH + 48)
    PlaceShop()
    shop:Show()
end

-- Buys everything on the list (also /rl topup)
function ns.TopUp()
    if not merchantOpen then ns.Print("talk to a vendor first."); return end
    local list, total = ns.ShoppingList()
    if #list == 0 then ns.Print("nothing to top up here."); return end
    if GetMoney and GetMoney() < total then
        ns.Print("you can't afford all of it, so buying what you can in order.")
    end
    ns.BuyList(list)
    ns.Print(("topped up %d item%s for %s."):format(#list, #list == 1 and "" or "s", GetCoinTextureString(total)))
    C_Timer.After(0.8, ns.RefreshShop)
end

ns.On("ADDON_READY", function()
    ns.acct.recipes = ns.acct.recipes or {}
    ns.db.vendor = ns.db.vendor or { show = true, autoBuyPowders = false, reagents = true }
    BuildShop()
end)

ns.On("MERCHANT_SHOW", function()
    merchantOpen = true
    -- Give replacement vendor windows (TSM etc.) a moment to take over before placing the panel
    C_Timer.After(0.4, function()
        if not merchantOpen then return end
        if ns.db.vendor.autoBuyPowders then
            local list = ns.ShoppingList()
            if #list > 0 then ns.BuyList(list); ns.Print("topped up automatically.") end
        end
        ns.RefreshShop()
    end)
end)
ns.On("MERCHANT_UPDATE", function() if shop and shop:IsShown() then ns.RefreshShop() end end)
ns.On("BAG_UPDATE_DELAYED", function() if shop and merchantOpen then ns.RefreshShop() end end)
ns.On("MERCHANT_CLOSED", function()
    merchantOpen = false
    if shop then shop:Hide() end
end)

------------------------------------------------------------
-- Make panel: docked beside your Poisons window (Forever only allows crafting while it's open)
------------------------------------------------------------
local function ProfessionWindow()
    return (ProfessionsFrame and ProfessionsFrame:IsShown() and ProfessionsFrame)
        or (TradeSkillFrame and TradeSkillFrame:IsShown() and TradeSkillFrame)
end

-- One row per poison you can make: the best rank you know of each kind
function ns.MakeRows()
    local counts = ns.ScanBags()
    local set = ns.ActiveSet()
    local bestByFamily = {}
    for itemID, rec in pairs(ns.acct.recipes or {}) do
        local fam, rank = ns.ClassifyItem(itemID)
        if fam then
            local b = bestByFamily[fam.key]
            if not b or (rank or 0) > b.rank then bestByFamily[fam.key] = { itemID = itemID, rec = rec, fam = fam, rank = rank or 0 } end
        end
    end
    local rows = {}
    for key, row in pairs(bestByFamily) do
        local canMake = math.huge
        for reagent, qty in pairs(row.rec.reagents) do
            canMake = math.min(canMake, math.floor(ns.ItemCount(reagent) / qty))
        end
        if canMake == math.huge then canMake = 0 end
        row.canMake = canMake * row.rec.makes
        row.have = counts[key] or 0
        row.inSet = set and (set.mh.poison == key or set.oh.poison == key) or false
        row.need = row.inSet and math.max(0, ns.db.stock.poison - row.have) or 0
        table.insert(rows, row)
    end
    table.sort(rows, function(a, b)
        if a.inSet ~= b.inSet then return a.inSet end
        return a.fam.key < b.fam.key
    end)
    return rows
end

function ns.MakePoison(row, count)
    if not row or count < 1 then return end
    if not ProfessionWindow() then ns.Print("open your Poisons window first."); return end
    local crafts = math.max(1, math.ceil(count / row.rec.makes))
    local ok = pcall(C_TradeSkillUI.CraftRecipe, row.rec.recipeID, crafts)
    if not ok then ns.Print("couldn't start crafting. Check you have the reagents.") end
end

local panel
local rowPool = {}
local ROW_H = 58

local function BuildPanel()
    local S = ns.Style
    panel = CreateFrame("Frame", "RogueLifeMakePanel", UIParent)
    panel:SetSize(300, 100)
    panel:SetFrameStrata("HIGH")
    S.Box(panel)
    local top = panel:CreateTexture(nil, "OVERLAY")
    top:SetPoint("TOPLEFT", 1, -1)
    top:SetPoint("TOPRIGHT", -1, -1)
    top:SetHeight(2)
    top:SetColorTexture(S.accent[1], S.accent[2], S.accent[3], 0.9)
    panel.label = S.Section(panel, "Rogue Life")
    panel.label:SetPoint("TOPLEFT", 12, -12)
    panel.title = S.Text(panel, 15, "bold")
    panel.title:SetPoint("TOPLEFT", 12, -26)
    panel.title:SetText("Make poisons")
    panel.note = S.Text(panel, 10, "regular", S.win.muted)
    panel.note:SetPoint("TOPLEFT", 12, -46)
    panel.note:SetWidth(276)
    panel:Hide()
end

local function GetRow(i)
    local S = ns.Style
    local r = rowPool[i]
    if r then return r end
    r = S.CardRow(panel, 276, ROW_H - 6)
    r.title:SetPoint("RIGHT", r, "RIGHT", -10, 0)
    r.sub:ClearAllPoints()
    r.sub:SetPoint("TOPLEFT", r.title, "BOTTOMLEFT", 0, -3)
    r.tag:Hide()
    r.one = S.WButton(r, "Make 1", 64, 20)
    r.one:SetPoint("BOTTOMRIGHT", -8, 6)
    r.all = S.WButton(r, "", 104, 20, nil, true)
    r.all:SetPoint("RIGHT", r.one, "LEFT", -6, 0)
    r:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(ns.ItemName(self.row.itemID), unpack(S.accent))
        for reagent, qty in pairs(self.row.rec.reagents) do
            local have = ns.ItemCount(reagent)
            local c = have >= qty and "|cffffffff" or "|cffff7070"
            GameTooltip:AddLine(("%s%s: %d (needs %d each)|r"):format(c, ns.ItemName(reagent), have, qty))
        end
        GameTooltip:Show()
    end)
    r:SetScript("OnLeave", GameTooltip_Hide)
    rowPool[i] = r
    return r
end

function ns.RefreshCraft()
    if not panel then BuildPanel() end
    local anchor = ProfessionWindow()
    local rows = ns.MakeRows()
    if not anchor or #rows == 0 then panel:Hide(); return end
    local S = ns.Style
    for i, row in ipairs(rows) do
        local r = GetRow(i)
        r.row = row
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", 12, -64 - (i - 1) * ROW_H)
        r.icon:SetTexture(ns.ItemIcon(row.itemID))
        r.title:SetText(ns.ItemName(row.itemID))
        local status = row.inSet and (row.need > 0 and ("|cffffcc66need %d|r"):format(row.need) or "|cff73e0b8stocked|r") or "not in your set"
        r.sub:SetText(("Have %d  |  can make %d  |  %s"):format(row.have, row.canMake, status))
        local target = row.need > 0 and math.min(row.need, row.canMake) or row.canMake
        r.all.text:SetText(row.need > 0 and ("Make %d"):format(target) or ("Make all %d"):format(target))
        r.all:SetPrimary(row.need > 0 and target > 0)
        r.all:SetScript("OnClick", function() ns.MakePoison(row, target) end)
        r.one:SetScript("OnClick", function() ns.MakePoison(row, row.rec.makes) end)
        r:SetSelected(row.inSet and row.need > 0)
        r:Show()
    end
    for i = #rows + 1, #rowPool do rowPool[i]:Hide() end
    local set = ns.ActiveSet()
    panel.note:SetText(("Stock level %d for the poisons in %s."):format(ns.db.stock.poison, set and set.name or "your set"))
    panel:SetHeight(64 + #rows * ROW_H + 8)
    panel:ClearAllPoints()
    panel:SetPoint("TOPLEFT", anchor, "TOPRIGHT", 6, 0)
    panel:Show()
end

local function OnTradeSkill()
    LearnRecipes()
    ns.RefreshCraft()
end
ns.On("TRADE_SKILL_SHOW", function() C_Timer.After(0.5, OnTradeSkill) end)
ns.On("TRADE_SKILL_LIST_UPDATE", OnTradeSkill)
ns.On("TRADE_SKILL_CLOSE", function() if panel then panel:Hide() end end)
ns.On("BAG_UPDATE_DELAYED", function() if panel and panel:IsShown() then ns.RefreshCraft() end end)
