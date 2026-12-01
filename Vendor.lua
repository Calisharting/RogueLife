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
-- Restock panel beside the vendor window
------------------------------------------------------------
local shop
local function BuildShop()
    local S = ns.Style
    shop = CreateFrame("Frame", "RogueLifeShop", UIParent)
    S.Panel(shop, true)
    shop:SetSize(230, 60)
    shop:SetFrameStrata("HIGH")
    shop:Hide()
    shop.title = S.Title(shop, "Rogue Life restock")
    shop.title:SetPoint("TOPLEFT", 8, -8)
    shop.lines = S.Label(shop, "", 10)
    shop.lines:SetPoint("TOPLEFT", 8, -26)
    shop.lines:SetWidth(214)
    shop.lines:SetSpacing(2)
    shop.buy = S.Button(shop, "Buy", 214, 20, function()
        local list = ns.ShoppingList()
        ns.BuyList(list)
        C_Timer.After(0.6, ns.RefreshShop)
    end)
    shop.buy:SetPoint("BOTTOM", 0, 8)
end

function ns.RefreshShop()
    if not shop then return end
    local merchant = MerchantFrame and MerchantFrame:IsShown()
    if not merchant or not ns.db.vendor.show then shop:Hide(); return end
    local list, total = ns.ShoppingList()
    if #list == 0 then shop:Hide(); return end
    local lines = {}
    for _, e in ipairs(list) do
        table.insert(lines, ("%dx %s  |cffaaaaaa%s|r"):format(e.need, e.name or ns.ItemName(e.itemID), GetCoinTextureString(e.cost)))
    end
    shop.lines:SetText(table.concat(lines, "\n"))
    shop.buy.text:SetText("Buy all  " .. GetCoinTextureString(total))
    shop:SetHeight(26 + (shop.lines:GetStringHeight() or (#lines * 14)) + 36)
    shop:ClearAllPoints()
    shop:SetPoint("TOPLEFT", MerchantFrame, "TOPRIGHT", 6, 0)
    shop:Show()
end

ns.On("ADDON_READY", function()
    ns.acct.recipes = ns.acct.recipes or {}
    ns.db.vendor = ns.db.vendor or { show = true, autoBuyPowders = false, reagents = true }
    BuildShop()
end)

ns.On("MERCHANT_SHOW", function()
    C_Timer.After(0.3, function()
        if ns.db.vendor.autoBuyPowders then
            local list = ns.ShoppingList()
            local powders = {}
            for _, e in ipairs(list) do
                for _, p in ipairs(ns.Powders) do if p.id == e.itemID then table.insert(powders, e) end end
            end
            if #powders > 0 then ns.BuyList(powders); ns.Print("topped up your powders.") end
        end
        ns.RefreshShop()
    end)
end)
ns.On("MERCHANT_UPDATE", function() if shop and shop:IsShown() then ns.RefreshShop() end end)
ns.On("BAG_UPDATE_DELAYED", function() if shop and shop:IsShown() then ns.RefreshShop() end end)
ns.On("MERCHANT_CLOSED", function() if shop then shop:Hide() end end)

------------------------------------------------------------
-- Craft to stock, while your Poisons window is open
------------------------------------------------------------
local craft
local function BuildCraft()
    local S = ns.Style
    craft = CreateFrame("Frame", "RogueLifeCraft", UIParent)
    S.Panel(craft, true)
    craft:SetSize(230, 70)
    craft:SetFrameStrata("HIGH")
    craft:Hide()
    local title = S.Title(craft, "Rogue Life crafting")
    title:SetPoint("TOPLEFT", 8, -8)
    craft.text = S.Label(craft, "", 10)
    craft.text:SetPoint("TOPLEFT", 8, -26)
    craft.text:SetWidth(214)
    craft.button = S.Button(craft, "Craft", 214, 20, function()
        local job = ns.PoisonsToMake()[1]
        if not job then return end
        local ok = pcall(C_TradeSkillUI.CraftRecipe, job.rec.recipeID, job.crafts)
        if not ok then ns.Print("couldn't start crafting. Make sure your Poisons window is open.") end
    end)
    craft.button:SetPoint("BOTTOM", 0, 8)
end

function ns.RefreshCraft()
    if not craft then BuildCraft() end
    local jobs = ns.PoisonsToMake()
    if #jobs == 0 then craft:Hide(); return end
    local job = jobs[1]
    craft.text:SetText(("You need %d more %s for your set."):format(job.short, ns.ItemName(job.itemID)))
    craft.button.text:SetText(("Craft %d x %s"):format(job.crafts, ns.ItemName(job.itemID)))
    local anchor = (ProfessionsFrame and ProfessionsFrame:IsShown() and ProfessionsFrame)
        or (TradeSkillFrame and TradeSkillFrame:IsShown() and TradeSkillFrame)
    craft:ClearAllPoints()
    if anchor then craft:SetPoint("TOPLEFT", anchor, "TOPRIGHT", 6, 0) else craft:SetPoint("CENTER", 300, 0) end
    craft:Show()
end

local function OnTradeSkill()
    local n = LearnRecipes()
    if n > 0 then ns.RefreshCraft() end
end
ns.On("TRADE_SKILL_SHOW", function() C_Timer.After(0.5, OnTradeSkill) end)
ns.On("TRADE_SKILL_LIST_UPDATE", OnTradeSkill)
ns.On("TRADE_SKILL_CLOSE", function() if craft then craft:Hide() end end)
ns.On("BAG_UPDATE_DELAYED", function() if craft and craft:IsShown() then ns.RefreshCraft() end end)
