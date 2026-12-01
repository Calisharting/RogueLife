-- Rogue Life styling: Tukui-like flat panels. If Tukui or ElvUI is loaded, their own templates are used.
local _, ns = ...

local S = {}
ns.Style = S

local WHITE = "Interface\\Buttons\\WHITE8x8"
S.backdrop = { 0.1, 0.1, 0.1, 0.9 }
S.border   = { 0, 0, 0, 1 }
S.accent   = { 1, 0.96, 0.41 }      -- rogue class colour
S.low      = { 1, 0.6, 0 }
S.bad      = { 0.85, 0.15, 0.15 }
S.good     = { 0.3, 0.8, 0.3 }

-- One physical screen pixel in UI units, so borders stay exactly 1px at any UI scale (as Tukui does)
function S.Mult()
    local _, h = GetPhysicalScreenSize()
    local scale = UIParent:GetEffectiveScale()
    if not h or h == 0 or not scale or scale == 0 then return 1 end
    return 768 / h / scale
end

local function Crisp(tex)
    if tex.SetSnapToPixelGrid then tex:SetSnapToPixelGrid(false) end
    if tex.SetTexelSnappingBias then tex:SetTexelSnappingBias(0) end
end

function S.Font(fs, size, flags)
    local font = (ns.uiFont) or STANDARD_TEXT_FONT
    fs:SetFont(font, size or 12, flags or "OUTLINE")
    fs:SetShadowOffset(0, 0)
end

local function IsAddOnLoadedSafe(name)
    if C_AddOns and C_AddOns.IsAddOnLoaded then return C_AddOns.IsAddOnLoaded(name) end
    return IsAddOnLoaded and IsAddOnLoaded(name)
end

local function HasUIPack(frame)
    return type(frame.SetTemplate) == "function" and (IsAddOnLoadedSafe("Tukui") or IsAddOnLoadedSafe("ElvUI"))
end

-- Flat dark panel with a 1px border
function S.Panel(frame, transparent)
    if HasUIPack(frame) then
        local ok = pcall(frame.SetTemplate, frame, transparent and "Transparent" or "Default")
        if ok then frame.rlStyled = "pack"; return frame end
    end
    if not frame.SetBackdrop and BackdropTemplateMixin then Mixin(frame, BackdropTemplateMixin) end
    if frame.SetBackdrop then
        frame:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = S.Mult() })
        frame:SetBackdropColor(unpack(S.backdrop))
        frame:SetBackdropBorderColor(unpack(S.border))
    end
    frame.rlStyled = "own"
    return frame
end

-- Changes the 1px border colour (used for low / missing states)
function S.SetBorder(frame, colour)
    colour = colour or S.border
    if frame.rlBorder then
        for _, t in ipairs(frame.rlBorder) do t:SetColorTexture(colour[1], colour[2], colour[3], colour[4] or 1) end
    elseif frame.SetBackdropBorderColor then
        frame:SetBackdropBorderColor(colour[1], colour[2], colour[3], colour[4] or 1)
    end
end

-- Draws a 1px border with textures (works on secure buttons without the backdrop mixin)
function S.Border(frame)
    local t, px = {}, S.Mult()
    for i = 1, 4 do t[i] = frame:CreateTexture(nil, "OVERLAY"); Crisp(t[i]) end
    t[1]:SetPoint("TOPLEFT"); t[1]:SetPoint("TOPRIGHT"); t[1]:SetHeight(px)
    t[2]:SetPoint("BOTTOMLEFT"); t[2]:SetPoint("BOTTOMRIGHT"); t[2]:SetHeight(px)
    t[3]:SetPoint("TOPLEFT"); t[3]:SetPoint("BOTTOMLEFT"); t[3]:SetWidth(px)
    t[4]:SetPoint("TOPRIGHT"); t[4]:SetPoint("BOTTOMRIGHT"); t[4]:SetWidth(px)
    frame.rlBorder = t
    S.SetBorder(frame, S.border)
end

-- Square icon button: dark backing, cropped icon inset by 1px, hover highlight, text slots
function S.IconButton(name, parent, template, size)
    local b = CreateFrame("Button", name, parent, template)
    b:SetSize(size or 32, size or 32)
    local bg = b:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(unpack(S.backdrop))
    local px = S.Mult()
    b.icon = b:CreateTexture(nil, "ARTWORK")
    Crisp(b.icon)
    b.icon:SetPoint("TOPLEFT", px, -px)
    b.icon:SetPoint("BOTTOMRIGHT", -px, px)
    b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    S.Border(b)
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetPoint("TOPLEFT", px, -px)
    hl:SetPoint("BOTTOMRIGHT", -px, px)
    hl:SetColorTexture(1, 1, 1, 0.15)
    b.count = b:CreateFontString(nil, "OVERLAY")
    S.Font(b.count, 11)
    b.count:SetPoint("BOTTOMRIGHT", -1, 2)
    b.label = b.count -- older code uses .label
    b.timer = b:CreateFontString(nil, "OVERLAY")
    S.Font(b.timer, 11)
    b.timer:SetPoint("TOP", b, "BOTTOM", 0, -2)
    -- Old glow field kept for compatibility; we show state through the border instead
    b.glow = { Show = function() end, Hide = function() end }
    return b
end

-- Extras for the weapon icons: draining sweep, "MISSING" label and a soft red pulse
function S.AddWeaponArt(b)
    local px = S.Mult()
    local cd = CreateFrame("Cooldown", nil, b, "CooldownFrameTemplate")
    cd:SetPoint("TOPLEFT", px, -px)
    cd:SetPoint("BOTTOMRIGHT", -px, px)
    if cd.SetReverse then cd:SetReverse(true) end
    if cd.SetHideCountdownNumbers then cd:SetHideCountdownNumbers(true) end
    if cd.SetDrawEdge then cd:SetDrawEdge(false) end
    if cd.SetDrawBling then cd:SetDrawBling(false) end
    if cd.SetSwipeColor then cd:SetSwipeColor(0, 0, 0, 0.6) end
    b.sweep = cd

    -- Keep text above the sweep
    local overlay = CreateFrame("Frame", nil, b)
    overlay:SetAllPoints()
    overlay:SetFrameLevel(cd:GetFrameLevel() + 2)
    b.count:SetParent(overlay)

    -- Stone timer in the top-left corner
    b.stoneTime = overlay:CreateFontString(nil, "OVERLAY")
    S.Font(b.stoneTime, 9)
    b.stoneTime:SetPoint("TOPLEFT", 2, -2)
    b.stoneTime:Hide()

    b.missing = overlay:CreateFontString(nil, "OVERLAY")
    S.Font(b.missing, 9)
    b.missing:SetPoint("TOP", b, "BOTTOM", 0, -2)
    b.missing:SetText("missing")
    b.missing:SetTextColor(unpack(S.bad))
    b.missing:Hide()

    b.pulseTex = overlay:CreateTexture(nil, "ARTWORK")
    b.pulseTex:SetPoint("TOPLEFT", px, -px)
    b.pulseTex:SetPoint("BOTTOMRIGHT", -px, px)
    b.pulseTex:SetColorTexture(S.bad[1], S.bad[2], S.bad[3], 1)
    b.pulseTex:SetAlpha(0)
    b.pulseTex:Hide()
    local ag = b.pulseTex:CreateAnimationGroup()
    ag:SetLooping("BOUNCE")
    local a = ag:CreateAnimation("Alpha")
    a:SetFromAlpha(0)
    a:SetToAlpha(0.3)
    a:SetDuration(0.9)
    if a.SetSmoothing then a:SetSmoothing("IN_OUT") end
    b.pulse = ag
end

-- Flat status bar
function S.StatusBar(parent, height)
    local holder = CreateFrame("Frame", nil, parent)
    holder:SetHeight(height or 12)
    S.Panel(holder)
    local bar = CreateFrame("StatusBar", nil, holder)
    local px = S.Mult()
    bar:SetPoint("TOPLEFT", px, -px)
    bar:SetPoint("BOTTOMRIGHT", -px, px)
    bar:SetStatusBarTexture(WHITE)
    bar:SetStatusBarColor(unpack(S.accent))
    bar:SetMinMaxValues(0, 1)
    holder.bar = bar
    holder.text = bar:CreateFontString(nil, "OVERLAY")
    S.Font(holder.text, 10)
    holder.text:SetPoint("CENTER")
    return holder
end

-- Flat text button
function S.Button(parent, text, width, height, onClick)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(width or 100, height or 20)
    S.Panel(b)
    b.text = b:CreateFontString(nil, "OVERLAY")
    S.Font(b.text, 11)
    b.text:SetPoint("CENTER")
    b.text:SetText(text)
    b.text:SetTextColor(unpack(S.accent))
    b:SetScript("OnEnter", function(self) S.SetBorder(self, S.accent) end)
    b:SetScript("OnLeave", function(self) S.SetBorder(self, S.border); GameTooltip_Hide() end)
    if onClick then b:SetScript("OnClick", onClick) end
    return b
end

-- Flat square tick box with a label; the whole row is clickable
function S.Check(parent, label, get, set, onChange)
    local row = CreateFrame("Button", nil, parent)
    row:SetSize(300, 18)
    local box = CreateFrame("Frame", nil, row)
    box:SetSize(14, 14)
    box:SetPoint("LEFT")
    S.Panel(box)
    local tick = box:CreateTexture(nil, "OVERLAY")
    local px = S.Mult()
    tick:SetPoint("TOPLEFT", 3 * px, -3 * px)
    tick:SetPoint("BOTTOMRIGHT", -3 * px, 3 * px)
    tick:SetColorTexture(unpack(S.accent))
    local text = row:CreateFontString(nil, "OVERLAY")
    S.Font(text, 11, "")
    text:SetPoint("LEFT", box, "RIGHT", 8, 0)
    text:SetText(label)
    text:SetTextColor(0.9, 0.9, 0.9)
    row:SetWidth(math.max((text:GetStringWidth() or 0) + 30, 40))
    row.refresh = function() tick:SetShown(get() and true or false) end
    row:SetScript("OnClick", function()
        set(not get())
        row.refresh()
        if onChange then onChange() end
    end)
    row:SetScript("OnEnter", function() S.SetBorder(box, S.accent) end)
    row:SetScript("OnLeave", function() S.SetBorder(box, S.border) end)
    row.text = text
    return row
end

-- Flat edit box. numeric = true for numbers only.
function S.EditBox(parent, width, numeric, get, set, onChange)
    local eb = CreateFrame("EditBox", nil, parent)
    eb:SetSize(width, 20)
    S.Panel(eb)
    eb:SetAutoFocus(false)
    eb:SetFontObject(ChatFontNormal)
    S.Font(eb, 11, "")
    eb:SetTextInsets(6, 6, 0, 0)
    eb:SetMaxLetters(numeric and 5 or 255)
    if numeric then eb:SetNumeric(true) end
    local function save(self)
        local v = numeric and tonumber(self:GetText()) or strtrim(self:GetText() or "")
        if v and v ~= "" then set(v) end
        self:SetText(tostring(get()))
        self:SetCursorPosition(0)
        if onChange then onChange() end
    end
    eb:SetScript("OnEnterPressed", function(self) save(self); self:ClearFocus() end)
    eb:SetScript("OnEditFocusLost", save)
    eb:SetScript("OnEscapePressed", function(self) self:SetText(tostring(get())); self:ClearFocus() end)
    eb:SetScript("OnEditFocusGained", function(self) S.SetBorder(self, S.accent) end)
    eb:HookScript("OnEditFocusLost", function(self) S.SetBorder(self, S.border) end)
    eb.refresh = function() if not eb:HasFocus() then eb:SetText(tostring(get())); eb:SetCursorPosition(0) end end
    return eb
end

-- Small grey label
function S.Label(parent, text, size)
    local fs = parent:CreateFontString(nil, "OVERLAY")
    S.Font(fs, size or 11, "")
    fs:SetText(text)
    fs:SetTextColor(0.75, 0.75, 0.75)
    fs:SetJustifyH("LEFT")
    return fs
end

function S.Title(parent, text)
    local fs = parent:CreateFontString(nil, "OVERLAY")
    S.Font(fs, 12)
    fs:SetTextColor(unpack(S.accent))
    fs:SetText(text)
    return fs
end

-- Use the UI pack's font if one is loaded, so text matches the rest of the screen
ns.On("PLAYER_LOGIN", function()
    if IsAddOnLoadedSafe("ElvUI") and ElvUI and ElvUI[1] and ElvUI[1].media then
        ns.uiFont = ElvUI[1].media.normFont
    elseif IsAddOnLoadedSafe("Tukui") and Tukui and Tukui[2] and Tukui[2].Medias then
        ns.uiFont = Tukui[2].Medias.Font
    end
end)
