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

-- Extras for the weapon icons: draining sweep, clean small text, stone timer and a soft border pulse
function S.AddWeaponArt(b)
    local px = S.Mult()
    -- Faint outer shadow so the icon lifts off the game world
    local shadow = b:CreateTexture(nil, "BACKGROUND", nil, -8)
    shadow:SetPoint("TOPLEFT", -2 * px, 2 * px)
    shadow:SetPoint("BOTTOMRIGHT", 2 * px, -2 * px)
    shadow:SetColorTexture(0, 0, 0, 0.45)

    local cd = CreateFrame("Cooldown", nil, b, "CooldownFrameTemplate")
    cd:SetPoint("TOPLEFT", px, -px)
    cd:SetPoint("BOTTOMRIGHT", -px, px)
    if cd.SetReverse then cd:SetReverse(true) end
    if cd.SetHideCountdownNumbers then cd:SetHideCountdownNumbers(true) end
    if cd.SetDrawEdge then cd:SetDrawEdge(false) end
    if cd.SetDrawBling then cd:SetDrawBling(false) end
    if cd.SetSwipeColor then cd:SetSwipeColor(0, 0, 0, 0.55) end
    b.sweep = cd

    local overlay = CreateFrame("Frame", nil, b)
    overlay:SetAllPoints()
    overlay:SetFrameLevel(cd:GetFrameLevel() + 2)

    -- Clean text in the bundled font with a soft shadow instead of a heavy outline
    local function Clean(fs, size, weight)
        fs:SetFont(S.FontFile and S.FontFile(weight) or STANDARD_TEXT_FONT, size, "")
        fs:SetShadowOffset(1, -1)
        fs:SetShadowColor(0, 0, 0, 1)
    end
    b.count:SetParent(overlay)
    Clean(b.count, 10, "semi")
    b.count:ClearAllPoints()
    b.count:SetPoint("BOTTOMRIGHT", -2, 2)
    Clean(b.timer, 11, "semi")
    b.timer:ClearAllPoints()
    b.timer:SetPoint("TOP", b, "BOTTOM", 0, -3)

    b.stoneTime = overlay:CreateFontString(nil, "OVERLAY")
    Clean(b.stoneTime, 9, "semi")
    b.stoneTime:SetPoint("TOPLEFT", 2, -2)
    b.stoneTime:Hide()

    -- Kept so older calls don't break; nothing is drawn over the icon any more
    b.missing = overlay:CreateFontString(nil, "OVERLAY")
    b.missing:Hide()
    b.pulseTex = overlay:CreateTexture(nil, "ARTWORK")
    b.pulseTex:Hide()

    -- Soft pulse on a red border, drawn just outside the icon
    local pb = CreateFrame("Frame", nil, b)
    pb:SetPoint("TOPLEFT", -px, px)
    pb:SetPoint("BOTTOMRIGHT", px, -px)
    S.Border(pb)
    S.SetBorder(pb, S.bad)
    pb:SetAlpha(0)
    b.pulseBorder = pb
    local ag = pb:CreateAnimationGroup()
    ag:SetLooping("BOUNCE")
    local a = ag:CreateAnimation("Alpha")
    a:SetFromAlpha(0)
    a:SetToAlpha(1)
    a:SetDuration(1.1)
    if a.SetSmoothing then a:SetSmoothing("IN_OUT") end
    b.pulse = ag

    -- "Pop": a quick hop up and back down, then a short rest, repeating
    local hop = b:CreateAnimationGroup()
    hop:SetLooping("REPEAT")
    local up = hop:CreateAnimation("Translation")
    up:SetOffset(0, 6)
    up:SetDuration(0.18)
    up:SetOrder(1)
    if up.SetSmoothing then up:SetSmoothing("OUT") end
    local down = hop:CreateAnimation("Translation")
    down:SetOffset(0, -6)
    down:SetDuration(0.22)
    down:SetOrder(2)
    if down.SetSmoothing then down:SetSmoothing("IN") end
    local rest = hop:CreateAnimation("Alpha")
    rest:SetFromAlpha(1)
    rest:SetToAlpha(1)
    rest:SetDuration(1.6)
    rest:SetOrder(3)
    b.hop = hop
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

-- Tick box with a label in the window style; the whole row is clickable
function S.Check(parent, label, get, set, onChange)
    local row = CreateFrame("Button", nil, parent)
    row:SetSize(300, 20)
    local box = CreateFrame("Frame", nil, row)
    box:SetSize(16, 16)
    box:SetPoint("LEFT")
    S.Box(box, S.win.card, S.win.cardBorder)
    local tick = box:CreateTexture(nil, "OVERLAY")
    tick:SetPoint("TOPLEFT", 3, -3)
    tick:SetPoint("BOTTOMRIGHT", -3, 3)
    tick:SetColorTexture(unpack(S.accent))
    local text = S.Text(row, 12, "regular")
    text:SetPoint("LEFT", box, "RIGHT", 9, 0)
    text:SetText(label)
    row:SetWidth(math.max((text:GetStringWidth() or 0) + 32, 40))
    row.refresh = function() tick:SetShown(get() and true or false) end
    row:SetScript("OnClick", function()
        set(not get())
        row.refresh()
        if onChange then onChange() end
    end)
    row:SetScript("OnEnter", function() box:SetBackdropBorderColor(unpack(S.accent)) end)
    row:SetScript("OnLeave", function() box:SetBackdropBorderColor(unpack(S.win.cardBorder)) end)
    row.text = text
    return row
end

-- Input box in the window style. numeric = true for numbers only.
function S.EditBox(parent, width, numeric, get, set, onChange)
    local eb = CreateFrame("EditBox", nil, parent)
    eb:SetSize(width, 24)
    S.Box(eb, S.win.card, S.win.cardBorder)
    eb:SetAutoFocus(false)
    eb:SetFont(S.FontFile("regular"), 12, "")
    eb:SetTextColor(unpack(S.win.text))
    eb:SetTextInsets(8, 8, 0, 0)
    eb:SetMaxLetters(numeric and 5 or 255)
    if numeric then eb:SetNumeric(true); eb:SetJustifyH("CENTER") end
    local function save(self)
        local v = numeric and tonumber(self:GetText()) or strtrim(self:GetText() or "")
        if v and v ~= "" then set(v) end
        self:SetText(tostring(get()))
        self:SetCursorPosition(0)
        if onChange then onChange() end
    end
    eb:SetScript("OnEnterPressed", function(self) save(self); self:ClearFocus() end)
    eb:SetScript("OnEditFocusLost", function(self) save(self); self:SetBackdropBorderColor(unpack(S.win.cardBorder)) end)
    eb:SetScript("OnEscapePressed", function(self) self:SetText(tostring(get())); self:ClearFocus() end)
    eb:SetScript("OnEditFocusGained", function(self) self:SetBackdropBorderColor(unpack(S.accent)) end)
    eb.refresh = function() if not eb:HasFocus() then eb:SetText(tostring(get())); eb:SetCursorPosition(0) end end
    return eb
end

-- Grey label in the window font
function S.Label(parent, text, size)
    local fs = S.Text(parent, size or 12, "regular", S.win.muted)
    fs:SetText(text)
    return fs
end

-- Small upper-case section heading, like "LOCKPICKING"
function S.Section(parent, text)
    local fs = S.Text(parent, 10, "semi", S.win.muted)
    fs:SetText(text:upper())
    return fs
end

function S.Title(parent, text)
    local fs = S.Text(parent, 12, "semi", S.accent)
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

------------------------------------------------------------
-- Window theme: header, big numbers, filled tabs, card rows, detail panels.
-- Windows always use this look (the weapon bar keeps the Tukui/ElvUI pass-through).
------------------------------------------------------------
local MEDIA = "Interface\\AddOns\\RogueLife\\Media\\"
local CJK = { koKR = true, zhCN = true, zhTW = true }
local function FontFile(weight)
    if CJK[GetLocale and GetLocale() or ""] then return STANDARD_TEXT_FONT end
    if weight == "bold" then return MEDIA .. "Inter-Bold.ttf" end
    if weight == "semi" then return MEDIA .. "Inter-SemiBold.ttf" end
    return MEDIA .. "Inter-Regular.ttf"
end
S.FontFile = FontFile

S.win = {
    bg         = { 0.075, 0.075, 0.09, 0.97 },
    border     = { 0.22, 0.22, 0.26, 1 },
    header     = { 0.13, 0.12, 0.09, 1 },     -- dark, warmed slightly towards rogue yellow
    card       = { 0.12, 0.12, 0.145, 1 },
    cardBorder = { 0.25, 0.25, 0.30, 1 },
    text       = { 0.93, 0.93, 0.93 },
    muted      = { 0.58, 0.58, 0.64 },
    good       = { 0.45, 0.88, 0.72 },       -- "Suggested"
    warn       = { 1, 0.80, 0.40 },
    onAccent   = { 0.08, 0.07, 0.03 },       -- dark text on yellow
}

-- Text in the window font. weight: "regular", "semi" or "bold"
function S.Text(parent, size, weight, colour)
    local fs = parent:CreateFontString(nil, "OVERLAY")
    fs:SetFont(FontFile(weight), size or 12, "")
    fs:SetShadowOffset(1, -1)
    fs:SetShadowColor(0, 0, 0, 0.6)
    local c = colour or S.win.text
    fs:SetTextColor(c[1], c[2], c[3])
    fs:SetJustifyH("LEFT")
    return fs
end

-- Plain box with its own colours (never handed to a UI pack)
function S.Box(frame, bg, border)
    if not frame.SetBackdrop and BackdropTemplateMixin then Mixin(frame, BackdropTemplateMixin) end
    if frame.SetBackdrop then
        frame:SetBackdrop({ bgFile = WHITE, edgeFile = WHITE, edgeSize = S.Mult() })
        frame:SetBackdropColor(unpack(bg or S.win.bg))
        frame:SetBackdropBorderColor(unpack(border or S.win.border))
    end
    return frame
end

-- Button in the window style. primary = filled yellow with dark text.
function S.WButton(parent, text, width, height, onClick, primary)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(width or 90, height or 24)
    S.Box(b, S.win.card, S.win.cardBorder)
    b.text = S.Text(b, 12, "semi")
    b.text:SetPoint("CENTER")
    b.text:SetJustifyH("CENTER")
    b.text:SetText(text)
    function b:SetPrimary(on)
        self.primary = on
        if on then
            self:SetBackdropColor(S.accent[1], S.accent[2], S.accent[3], 0.9)
            self:SetBackdropBorderColor(S.accent[1], S.accent[2], S.accent[3], 1)
            self.text:SetTextColor(unpack(S.win.onAccent))
        else
            self:SetBackdropColor(unpack(S.win.card))
            self:SetBackdropBorderColor(unpack(S.win.cardBorder))
            self.text:SetTextColor(unpack(S.win.text))
        end
    end
    b:SetPrimary(primary)
    b:SetScript("OnEnter", function(self)
        if not self.primary then self:SetBackdropBorderColor(S.accent[1], S.accent[2], S.accent[3], 1) end
        if self.tooltip then
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:AddLine(self.tooltip, 1, 1, 1, true)
            GameTooltip:Show()
        end
    end)
    b:SetScript("OnLeave", function(self)
        if not self.primary then self:SetBackdropBorderColor(unpack(S.win.cardBorder)) end
        GameTooltip_Hide()
    end)
    if onClick then b:SetScript("OnClick", onClick) end
    return b
end

-- Thin progress line
function S.ProgressLine(parent, height)
    local track = CreateFrame("StatusBar", nil, parent)
    track:SetHeight(height or 3)
    local bg = track:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(1, 1, 1, 0.12)
    track:SetStatusBarTexture(WHITE)
    track:SetStatusBarColor(unpack(S.accent))
    track:SetMinMaxValues(0, 1)
    return track
end

-- Window with header (icon, small label, big title, buttons) and footer
function S.Window(name, width, height, label, title, icon)
    local w = CreateFrame("Frame", name, UIParent)
    w:SetSize(width, height)
    w:SetPoint("CENTER")
    w:SetFrameStrata("HIGH")
    w:SetMovable(true)
    w:EnableMouse(true)
    w:SetClampedToScreen(true)
    w:RegisterForDrag("LeftButton")
    w:SetScript("OnDragStart", w.StartMoving)
    w:SetScript("OnDragStop", w.StopMovingOrSizing)
    S.Box(w)
    -- Accent line along the top edge
    local top = w:CreateTexture(nil, "OVERLAY")
    top:SetPoint("TOPLEFT", S.Mult(), -S.Mult())
    top:SetPoint("TOPRIGHT", -S.Mult(), -S.Mult())
    top:SetHeight(2)
    top:SetColorTexture(S.accent[1], S.accent[2], S.accent[3], 0.9)

    local header = CreateFrame("Frame", nil, w)
    header:SetPoint("TOPLEFT", S.Mult(), -3)
    header:SetPoint("TOPRIGHT", -S.Mult(), -3)
    header:SetHeight(58)
    local hbg = header:CreateTexture(nil, "BACKGROUND")
    hbg:SetAllPoints()
    hbg:SetColorTexture(unpack(S.win.header))
    w.header = header

    local ic = CreateFrame("Frame", nil, header)
    ic:SetSize(40, 40)
    ic:SetPoint("LEFT", 10, 0)
    S.Box(ic, { 0, 0, 0, 1 }, S.win.cardBorder)
    local tex = ic:CreateTexture(nil, "ARTWORK")
    tex:SetPoint("TOPLEFT", 1, -1)
    tex:SetPoint("BOTTOMRIGHT", -1, 1)
    tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    tex:SetTexture(icon or "Interface\\Icons\\Ability_Rogue_DualWeild")

    w.label = S.Text(header, 9, "semi", S.win.muted)
    w.label:SetPoint("TOPLEFT", ic, "TOPRIGHT", 10, -3)
    w.label:SetText(label)
    w.title = S.Text(header, 18, "bold")
    w.title:SetPoint("BOTTOMLEFT", ic, "BOTTOMRIGHT", 10, 2)
    w.title:SetText(title)

    local close = S.WButton(header, "x", 24, 24, function() w:Hide() end)
    close:SetPoint("RIGHT", -10, 0)
    w.headerButtons = { close }
    function w:AddHeaderButton(text, width, fn)
        local b = S.WButton(header, text, width, 24, fn)
        b:SetPoint("RIGHT", self.headerButtons[#self.headerButtons], "LEFT", -6, 0)
        table.insert(self.headerButtons, b)
        return b
    end

    w.footer = S.Text(w, 10, "regular", S.win.muted)
    w.footer:SetPoint("BOTTOMLEFT", 12, 8)
    local slashes = S.Text(w, 13, "bold", S.accent)
    slashes:SetPoint("BOTTOMRIGHT", -10, 6)
    slashes:SetText("//")

    tinsert(UISpecialFrames, name)
    w:Hide()
    return w
end

-- Row of tabs; the selected one is filled yellow
function S.Tabs(parent, defs, width, onSelect)
    local tabs = { buttons = {} }
    local gap = 6
    local each = math.floor((width - gap * (#defs - 1)) / #defs)
    for i, d in ipairs(defs) do
        local b = S.WButton(parent, d.label, each, 26, function() tabs:Select(d.key) end)
        b.key = d.key
        if i == 1 then b:SetPoint("TOPLEFT") else b:SetPoint("LEFT", tabs.buttons[i - 1], "RIGHT", gap, 0) end
        tabs.buttons[i] = b
    end
    function tabs:Highlight(key)
        self.current = key
        for _, b in ipairs(self.buttons) do b:SetPrimary(b.key == key) end
    end
    function tabs:Select(key)
        self:Highlight(key)
        if onSelect then onSelect(key) end
    end
    return tabs
end

-- Card row: icon, bold title, grey subtitle, coloured tag on the right; selectable
function S.CardRow(parent, width, height)
    local c = CreateFrame("Button", nil, parent)
    c:SetSize(width, height or 44)
    S.Box(c, S.win.card, S.win.cardBorder)
    local stripe = c:CreateTexture(nil, "OVERLAY")
    stripe:SetPoint("TOPLEFT", S.Mult(), -S.Mult())
    stripe:SetPoint("BOTTOMLEFT", S.Mult(), S.Mult())
    stripe:SetWidth(2)
    stripe:SetColorTexture(unpack(S.accent))
    stripe:Hide()
    local ic = CreateFrame("Frame", nil, c)
    ic:SetSize(28, 28)
    ic:SetPoint("LEFT", 10, 0)
    S.Box(ic, { 0, 0, 0, 1 }, S.win.cardBorder)
    c.icon = ic:CreateTexture(nil, "ARTWORK")
    c.icon:SetPoint("TOPLEFT", 1, -1)
    c.icon:SetPoint("BOTTOMRIGHT", -1, 1)
    c.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    c.title = S.Text(c, 12, "semi")
    c.title:SetPoint("TOPLEFT", ic, "TOPRIGHT", 10, -1)
    c.title:SetPoint("RIGHT", c, "RIGHT", -100, 0)
    c.title:SetWordWrap(false)
    c.sub = S.Text(c, 10, "regular", S.win.muted)
    c.sub:SetPoint("BOTTOMLEFT", ic, "BOTTOMRIGHT", 10, 1)
    c.sub:SetPoint("RIGHT", c, "RIGHT", -100, 0)
    c.sub:SetWordWrap(false)
    c.tag = S.Text(c, 10, "semi", S.win.muted)
    c.tag:SetPoint("BOTTOMRIGHT", -10, 7)
    c.tag:SetJustifyH("RIGHT")
    function c:SetSelected(on)
        self.selected = on
        stripe:SetShown(on)
        if on then
            self:SetBackdropColor(S.accent[1] * 0.22, S.accent[2] * 0.2, S.accent[3] * 0.12, 1)
            self:SetBackdropBorderColor(S.accent[1] * 0.6, S.accent[2] * 0.55, S.accent[3] * 0.3, 1)
        else
            self:SetBackdropColor(unpack(S.win.card))
            self:SetBackdropBorderColor(unpack(S.win.cardBorder))
        end
    end
    c:SetScript("OnEnter", function(self) if not self.selected then self:SetBackdropBorderColor(0.4, 0.4, 0.46, 1) end end)
    c:SetScript("OnLeave", function(self) if not self.selected then self:SetBackdropBorderColor(unpack(S.win.cardBorder)) end end)
    return c
end

-- Search box with placeholder text
function S.SearchBox(parent, width, placeholder, onChange)
    local eb = CreateFrame("EditBox", nil, parent)
    eb:SetSize(width, 26)
    S.Box(eb, S.win.card, S.win.cardBorder)
    eb:SetAutoFocus(false)
    eb:SetFont(FontFile("regular"), 12, "")
    eb:SetTextColor(unpack(S.win.text))
    eb:SetTextInsets(10, 10, 0, 0)
    local ph = S.Text(eb, 12, "regular", S.win.muted)
    ph:SetPoint("LEFT", 10, 0)
    ph:SetText(placeholder or "Search...")
    eb:SetScript("OnTextChanged", function(self)
        ph:SetShown(self:GetText() == "")
        if onChange then onChange(self:GetText()) end
    end)
    eb:SetScript("OnEscapePressed", eb.ClearFocus)
    eb:SetScript("OnEnterPressed", eb.ClearFocus)
    eb:SetScript("OnEditFocusGained", function(self) self:SetBackdropBorderColor(unpack(S.accent)) end)
    eb:SetScript("OnEditFocusLost", function(self) self:SetBackdropBorderColor(unpack(S.win.cardBorder)) end)
    return eb
end

-- Scrolling list area: returns scroll frame and its content
function S.ScrollArea(parent)
    local scroll = CreateFrame("ScrollFrame", nil, parent, "UIPanelScrollFrameTemplate")
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(10, 10)
    scroll:SetScrollChild(content)
    scroll:SetScript("OnSizeChanged", function(_, w) content:SetWidth(w) end)
    -- Thin yellow thumb instead of Blizzard's arrows look
    local bar = scroll.ScrollBar
    if type(bar) == "table" then
        if bar.ScrollUpButton then bar.ScrollUpButton:SetAlpha(0) end
        if bar.ScrollDownButton then bar.ScrollDownButton:SetAlpha(0) end
        local thumb = bar.ThumbTexture or (bar.GetThumbTexture and bar:GetThumbTexture())
        if thumb then thumb:SetColorTexture(S.accent[1], S.accent[2], S.accent[3], 0.8); thumb:SetWidth(3) end
    end
    return scroll, content
end
