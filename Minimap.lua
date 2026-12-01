-- Rogue Life minimap button (no libraries needed). Drag it around the minimap edge.
local _, ns = ...

local button

local function Atan2(y, x)
    if math.atan2 then return math.atan2(y, x) end
    return math.atan(y, x)
end

local function Position()
    if not button then return end
    local angle = math.rad(ns.db.minimap.angle or 200)
    local radius = (Minimap:GetWidth() / 2) + 10
    button:ClearAllPoints()
    button:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * radius, math.sin(angle) * radius)
end

local function UpdateAngleFromCursor()
    local mx, my = Minimap:GetCenter()
    local px, py = GetCursorPosition()
    local scale = Minimap:GetEffectiveScale()
    ns.db.minimap.angle = math.deg(Atan2(py / scale - my, px / scale - mx)) % 360
    Position()
end

local function NextSet()
    local n = ns.db.activeSet + 1
    if n > #ns.db.sets then n = 1 end
    ns.SetActive(n)
end

function ns.UpdateMinimapButton()
    if not button then return end
    if ns.db.minimap.hide then button:Hide() else button:Show(); Position() end
end

local function Create()
    button = CreateFrame("Button", "RogueLifeMinimapButton", Minimap)
    button:SetSize(31, 31)
    button:SetFrameStrata("MEDIUM")
    button:SetFrameLevel(8)
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    button:RegisterForDrag("LeftButton")
    button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

    local bg = button:CreateTexture(nil, "BACKGROUND")
    bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
    bg:SetSize(20, 20)
    bg:SetPoint("TOPLEFT", 7, -5)

    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetTexture("Interface\\Icons\\Ability_Rogue_DualWeild")
    icon:SetSize(17, 17)
    icon:SetPoint("TOPLEFT", 7, -6)
    icon:SetTexCoord(0.05, 0.95, 0.05, 0.95)

    local border = button:CreateTexture(nil, "OVERLAY")
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    border:SetSize(53, 53)
    border:SetPoint("TOPLEFT")

    button:SetScript("OnClick", function(_, mouse)
        if IsShiftKeyDown() then
            NextSet()
        elseif mouse == "RightButton" then
            RogueLife_ToggleLocks()
        else
            ns.OpenOptions()
        end
    end)
    button:SetScript("OnDragStart", function(self)
        self:SetScript("OnUpdate", UpdateAngleFromCursor)
    end)
    button:SetScript("OnDragStop", function(self)
        self:SetScript("OnUpdate", nil)
    end)

    button:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:AddLine("Rogue Life")
        local set = ns.ActiveSet()
        if set then GameTooltip:AddLine("Poison set: " .. set.name, 1, 1, 1) end
        for _, line in ipairs(ns.WeaponStatusLines()) do GameTooltip:AddLine(line, 1, 1, 1) end
        local skill = ns.LockSkill()
        if skill then GameTooltip:AddLine(("Lockpicking: %d / %d"):format(skill, ns.LockCap()), 1, 1, 1) end
        local short = ns.GetShortages()
        if #short > 0 then GameTooltip:AddLine("Short of: " .. table.concat(short, ", "), 1, 0.5, 0.3, true) end
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("Left-click: options", 0.6, 0.6, 0.6)
        GameTooltip:AddLine("Right-click: lockpicking", 0.6, 0.6, 0.6)
        GameTooltip:AddLine("Shift-click: next poison set", 0.6, 0.6, 0.6)
        GameTooltip:AddLine("Drag to move around the minimap", 0.6, 0.6, 0.6)
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", GameTooltip_Hide)

    ns.UpdateMinimapButton()
end

ns.On("ADDON_READY", function()
    if type(ns.db.minimap) ~= "table" then ns.db.minimap = { hide = false, angle = 200 } end
    Create()
end)
