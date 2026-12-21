-- Surin: the HUD's root frame and the shared look (fonts, borders, bars,
-- icons, glows). Every visual element of the addon is built from here.
local ADDON, ns = ...

local UI = {}
ns.UI = UI

local MEDIA = "Interface\\AddOns\\" .. ADDON .. "\\Media\\"
UI.WHITE = "Interface\\Buttons\\WHITE8x8"
UI.TEX = {
    bar = MEDIA .. "bar",
    glow = MEDIA .. "glow",
    pip = MEDIA .. "pip",
    pipGlow = MEDIA .. "pipglow",
    spark = MEDIA .. "spark",
    shadow = MEDIA .. "shadow",
}

UI.COLORS = {
    back = { 0.035, 0.04, 0.055, 0.82 },
    line = { 0, 0, 0, 1 },
    edge = { 1, 1, 1, 0.10 },
    text = { 1, 1, 1 },
    dim = { 0.55, 0.57, 0.62 },
    danger = { 1.0, 0.25, 0.22 },
    warn = { 1.0, 0.62, 0.15 },
    noPower = { 0.35, 0.50, 1.0 },
    range = { 1.0, 0.22, 0.20 },
}

---------------------------------------------------------------------------
-- Root: always shown, visibility by alpha only (the game's aura buttons it
-- hosts are protected: no Show / Hide / move of their parents in combat).
---------------------------------------------------------------------------
local root = CreateFrame("Frame", "SurinHUD", UIParent)
root:SetSize(228, 160)
root:SetPoint("TOP", UIParent, "CENTER", 0, -118)
root:SetFrameStrata("MEDIUM")
root:SetFrameLevel(10)
ns.root = root

---------------------------------------------------------------------------
-- Fonts
---------------------------------------------------------------------------
local function fontFile()
    if UI.fontFile then return UI.fontFile end
    local file
    if NumberFontNormal and NumberFontNormal.GetFont then
        file = ns.Plain(ns.Call(NumberFontNormal.GetFont, NumberFontNormal))
    end
    if type(file) ~= "string" or file == "" then
        file = STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF"
    end
    UI.fontFile = file
    return file
end

function UI.SetFont(fontString, size, flags)
    if not pcall(fontString.SetFont, fontString, fontFile(), size, flags or "OUTLINE") then
        pcall(fontString.SetFontObject, fontString, "GameFontHighlightSmall")
    end
    pcall(fontString.SetShadowColor, fontString, 0, 0, 0, 0.9)
    pcall(fontString.SetShadowOffset, fontString, 1, -1)
end

function UI.Text(parent, size, layer, flags)
    local fs = parent:CreateFontString(nil, layer or "OVERLAY")
    UI.SetFont(fs, size, flags)
    fs:SetTextColor(1, 1, 1)
    return fs
end

-- A font object for the countdown numbers drawn by Cooldown frames.
local cooldownFonts = {}
function UI.CooldownFont(size)
    size = math.floor(size + 0.5)
    local name = "SurinCooldownFont" .. size
    if not cooldownFonts[size] then
        local ok, font = pcall(CreateFont, name)
        if ok and font then
            pcall(font.SetFont, font, fontFile(), size, "OUTLINE")
            pcall(font.SetTextColor, font, 1, 0.95, 0.75)
            cooldownFonts[size] = true
        else
            cooldownFonts[size] = false
        end
    end
    return cooldownFonts[size] and name or nil
end

---------------------------------------------------------------------------
-- Borders and panels
---------------------------------------------------------------------------
-- 1 px frame around `frame`. Returns the four edge textures as a table with
-- a SetColor method.
function UI.Border(frame, r, g, b, a, layer, inset)
    inset = inset or 0
    local edges = {}
    for i = 1, 4 do
        local t = frame:CreateTexture(nil, layer or "OVERLAY", nil, 6)
        t:SetColorTexture(r or 0, g or 0, b or 0, a or 1)
        edges[i] = t
    end
    edges[1]:SetPoint("TOPLEFT", frame, "TOPLEFT", inset, -inset)
    edges[1]:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -inset, -inset)
    edges[1]:SetHeight(1)
    edges[2]:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", inset, inset)
    edges[2]:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -inset, inset)
    edges[2]:SetHeight(1)
    edges[3]:SetPoint("TOPLEFT", frame, "TOPLEFT", inset, -inset)
    edges[3]:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", inset, inset)
    edges[3]:SetWidth(1)
    edges[4]:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -inset, -inset)
    edges[4]:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -inset, inset)
    edges[4]:SetWidth(1)
    function edges:SetColor(cr, cg, cb, ca)
        for i = 1, 4 do self[i]:SetColorTexture(cr, cg, cb, ca or 1) end
    end
    function edges:SetShown(shown)
        for i = 1, 4 do self[i]:SetShown(shown) end
    end
    return edges
end

-- Soft drop shadow behind a frame.
function UI.Shadow(frame, spread, alpha)
    spread = spread or 5
    local t = frame:CreateTexture(nil, "BACKGROUND", nil, -8)
    t:SetTexture(UI.TEX.shadow)
    t:SetPoint("TOPLEFT", frame, "TOPLEFT", -spread, spread)
    t:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", spread, -spread)
    t:SetVertexColor(0, 0, 0, alpha or 0.55)
    return t
end

---------------------------------------------------------------------------
-- Pulse: a looping alpha animation on a region
---------------------------------------------------------------------------
function UI.Pulse(region, from, to, duration)
    local group = region:CreateAnimationGroup()
    group:SetLooping("BOUNCE")
    local anim = group:CreateAnimation("Alpha")
    anim:SetFromAlpha(from or 0.25)
    anim:SetToAlpha(to or 1)
    anim:SetDuration(duration or 0.45)
    if anim.SetSmoothing then anim:SetSmoothing("IN_OUT") end
    return group
end

---------------------------------------------------------------------------
-- Status bar with a dark track, border and gloss
---------------------------------------------------------------------------
function UI.Bar(parent)
    local holder = CreateFrame("Frame", nil, parent)
    local c = UI.COLORS
    UI.Shadow(holder, 4, 0.5)

    local back = holder:CreateTexture(nil, "BACKGROUND")
    back:SetAllPoints()
    back:SetColorTexture(c.back[1], c.back[2], c.back[3], c.back[4])
    holder.back = back

    local bar = CreateFrame("StatusBar", nil, holder)
    bar:SetPoint("TOPLEFT", holder, "TOPLEFT", 1, -1)
    bar:SetPoint("BOTTOMRIGHT", holder, "BOTTOMRIGHT", -1, 1)
    bar:SetStatusBarTexture(UI.TEX.bar)
    bar:SetMinMaxValues(0, 1)
    bar:SetValue(0)
    holder.bar = bar

    -- Frame above the fill for marks, text and the border.
    local over = CreateFrame("Frame", nil, holder)
    over:SetAllPoints()
    over:SetFrameLevel(bar:GetFrameLevel() + 2)
    holder.over = over
    holder.border = UI.Border(over, 0, 0, 0, 1)
    local top = over:CreateTexture(nil, "OVERLAY", nil, 5)
    top:SetColorTexture(1, 1, 1, 0.10)
    top:SetPoint("TOPLEFT", holder, "TOPLEFT", 1, -1)
    top:SetPoint("TOPRIGHT", holder, "TOPRIGHT", -1, -1)
    top:SetHeight(1)

    function holder:SetBarColor(r, g, b, a)
        self.bar:SetStatusBarColor(r, g, b, a or 1)
    end
    return holder
end

-- A bright vertical spark that follows the edge of a status bar's fill.
function UI.Spark(holder, height)
    local fill = holder.bar:GetStatusBarTexture()
    local spark = holder.over:CreateTexture(nil, "OVERLAY", nil, 4)
    spark:SetTexture(UI.TEX.spark)
    spark:SetBlendMode("ADD")
    spark:SetSize(12, height or 24)
    if fill then
        spark:SetPoint("CENTER", fill, "RIGHT", 0, 0)
    else
        spark:Hide()
    end
    return spark
end

---------------------------------------------------------------------------
-- Highlight: made to be seen on any ground, bright sand included.
--   a thick bright border with a white core and a black outline
--   a halo in solid colour fading outwards (plain blending: additive light
--     disappears on a bright background)
--   a ring that grows and fades, for motion
--   a white shine pulsing over the icon
---------------------------------------------------------------------------
UI.HIGHLIGHTS = {
    gold = { 1.00, 0.78, 0.05 }, white = { 1, 1, 1 }, red = { 1.00, 0.16, 0.12 },
    green = { 0.20, 1.00, 0.30 }, cyan = { 0.15, 0.90, 1.00 }, pink = { 1.00, 0.25, 0.80 },
}
UI.HIGHLIGHT_ORDER = { "gold", "white", "red", "green", "cyan", "pink", "theme" }

function UI.HighlightColor()
    local key = ns.db and ns.db.glowColor or "gold"
    if key == "theme" then return UI.ThemeAccent() end
    local c = UI.HIGHLIGHTS[key] or UI.HIGHLIGHTS.gold
    return c[1], c[2], c[3]
end

local function solid(parent, sublevel)
    local t = parent:CreateTexture(nil, "OVERLAY", nil, sublevel or 3)
    t:SetColorTexture(1, 1, 1, 1)
    return t
end

-- Colours a strip from full colour on its inner side to nothing outside.
local function paintStrip(strip, r, g, b)
    local inner, outer = 0.95, 0
    if strip.SetGradient and CreateColor then
        local low, high = CreateColor(r, g, b, strip.lowIsInner and inner or outer), CreateColor(r, g, b, strip.lowIsInner and outer or inner)
        if pcall(strip.SetGradient, strip, strip.orientation, low, high) then return end
    end
    strip:SetVertexColor(r, g, b, 0.5)
end

local function frameEdges(parent, sublevel)
    local edges = {}
    for i = 1, 4 do edges[i] = solid(parent, sublevel) end
    return edges
end

-- Lays four edge textures as a frame of `thickness`, `inset` px inside
-- `host` (negative = outside).
local function layEdges(edges, host, thickness, inset)
    local top, bottom, left, right = edges[1], edges[2], edges[3], edges[4]
    for i = 1, 4 do edges[i]:ClearAllPoints() end
    top:SetPoint("TOPLEFT", host, "TOPLEFT", inset, -inset)
    top:SetPoint("TOPRIGHT", host, "TOPRIGHT", -inset, -inset)
    top:SetHeight(thickness)
    bottom:SetPoint("BOTTOMLEFT", host, "BOTTOMLEFT", inset, inset)
    bottom:SetPoint("BOTTOMRIGHT", host, "BOTTOMRIGHT", -inset, inset)
    bottom:SetHeight(thickness)
    left:SetPoint("TOPLEFT", host, "TOPLEFT", inset, -inset)
    left:SetPoint("BOTTOMLEFT", host, "BOTTOMLEFT", inset, inset)
    left:SetWidth(thickness)
    right:SetPoint("TOPRIGHT", host, "TOPRIGHT", -inset, -inset)
    right:SetPoint("BOTTOMRIGHT", host, "BOTTOMRIGHT", -inset, inset)
    right:SetWidth(thickness)
end

-- A hollow halo around `host`, drawn in `frame`: a bright border of
-- `thickness` and strips of solid colour fading out over `spread`. Returns
-- its textures, so the caller can drive their opacity.
function UI.Halo(frame, host, r, g, b, spread, thickness)
    local parts = {}
    local edges = frameEdges(frame, 5)
    layEdges(edges, host, thickness, 0)
    for i = 1, 4 do
        edges[i]:SetColorTexture(r * 0.4 + 0.6, g * 0.4 + 0.6, b * 0.4 + 0.6, 1)
        parts[#parts + 1] = edges[i]
    end
    for i = 1, 4 do
        local strip = solid(frame, 2)
        strip.orientation = (i <= 2) and "VERTICAL" or "HORIZONTAL"
        strip.lowIsInner = (i == 1) or (i == 4)
        if i == 1 then
            strip:SetPoint("BOTTOMLEFT", host, "TOPLEFT", -spread, 0)
            strip:SetPoint("BOTTOMRIGHT", host, "TOPRIGHT", spread, 0)
            strip:SetHeight(spread)
        elseif i == 2 then
            strip:SetPoint("TOPLEFT", host, "BOTTOMLEFT", -spread, 0)
            strip:SetPoint("TOPRIGHT", host, "BOTTOMRIGHT", spread, 0)
            strip:SetHeight(spread)
        elseif i == 3 then
            strip:SetPoint("TOPRIGHT", host, "TOPLEFT", 0, 0)
            strip:SetPoint("BOTTOMRIGHT", host, "BOTTOMLEFT", 0, 0)
            strip:SetWidth(spread)
        else
            strip:SetPoint("TOPLEFT", host, "TOPRIGHT", 0, 0)
            strip:SetPoint("BOTTOMLEFT", host, "BOTTOMRIGHT", 0, 0)
            strip:SetWidth(spread)
        end
        paintStrip(strip, r, g, b)
        parts[#parts + 1] = strip
    end
    return parts
end

-- Shows a frame or not according to a yes/no the game may hide: hidden, the
-- game itself picks the opacity. Returns false when that is not possible.
-- Nothing may be animated above such a frame (see Resource.setCapAlpha).
local opaque
function UI.ShowFromBoolean(frame, value, whenTrue, whenFalse)
    if not ns.IsSecret(value) then
        local show = whenFalse
        if value then show = whenTrue end
        frame:SetAlpha(show and 1 or 0)
        return true
    end
    if not frame.SetAlphaFromBoolean then return false end
    if not opaque then
        -- Is full opacity 1 or 255 here? Measured once on a plain value.
        opaque = 1
        local probe = CreateFrame("Frame")
        pcall(probe.SetAlphaFromBoolean, probe, true, 1, 0)
        local alpha = ns.Num(ns.Call(probe.GetAlpha, probe))
        if alpha and alpha > 0 and alpha < 0.5 then opaque = 255 end
        probe:Hide()
        UI.opaqueAlpha = opaque
    end
    return (pcall(frame.SetAlphaFromBoolean, frame, value, whenTrue and opaque or 0, whenFalse and opaque or 0))
end

local HighlightMixin = {}

function HighlightMixin:Layout(size)
    local host = self.host
    local scale = (ns.db and ns.db.glowSize) or 1
    local thickness = math.max(2, math.floor(size * 0.09 + 0.5))
    local spread = math.max(4, math.floor(size * 0.30 * scale + 0.5))
    self.size = size
    layEdges(self.outline, host, 1, -1)
    layEdges(self.border, host, thickness, 0)
    layEdges(self.core, host, 1, thickness)
    layEdges(self.ring, self.ping, 2, 0)
    local s = self.strips
    for i = 1, 4 do s[i]:ClearAllPoints() end
    s[1]:SetPoint("BOTTOMLEFT", host, "TOPLEFT", -spread, 1)        -- above
    s[1]:SetPoint("BOTTOMRIGHT", host, "TOPRIGHT", spread, 1)
    s[1]:SetHeight(spread)
    s[2]:SetPoint("TOPLEFT", host, "BOTTOMLEFT", -spread, -1)       -- below
    s[2]:SetPoint("TOPRIGHT", host, "BOTTOMRIGHT", spread, -1)
    s[2]:SetHeight(spread)
    s[3]:SetPoint("TOPRIGHT", host, "TOPLEFT", -1, 1)               -- left
    s[3]:SetPoint("BOTTOMRIGHT", host, "BOTTOMLEFT", -1, -1)
    s[3]:SetWidth(spread - 1)
    s[4]:SetPoint("TOPLEFT", host, "TOPRIGHT", 1, 1)                -- right
    s[4]:SetPoint("BOTTOMLEFT", host, "BOTTOMRIGHT", 1, -1)
    s[4]:SetWidth(spread - 1)
end

function HighlightMixin:Paint(r, g, b)
    if self.r == r and self.g == g and self.b == b then return end
    self.r, self.g, self.b = r, g, b
    for i = 1, 4 do
        paintStrip(self.strips[i], r, g, b)
        self.border[i]:SetColorTexture(r, g, b, 1)
        self.ring[i]:SetColorTexture(r * 0.5 + 0.5, g * 0.5 + 0.5, b * 0.5 + 0.5, 1)
    end
end

function HighlightMixin:Start()
    self.frame:Show()
    self.ping:Show()
    self.pulse:Play()
    self.shinePulse:Play()
    if self.pingAnim then self.pingAnim:Play() end
end

function HighlightMixin:Stop()
    self.pulse:Stop()
    self.shinePulse:Stop()
    if self.pingAnim then self.pingAnim:Stop() end
    self.ping:Hide()
    self.frame:Hide()
end

-- host: an icon (anything with an `over` frame, or a plain frame).
function UI.Highlight(host)
    local h = {}
    for k, v in pairs(HighlightMixin) do h[k] = v end
    h.host = host
    local parent = host.over or host

    local frame = CreateFrame("Frame", nil, parent)
    frame:SetAllPoints(host)
    frame:SetFrameLevel(parent:GetFrameLevel() + 2)
    frame:Hide()
    h.frame = frame

    h.strips = {}
    for i = 1, 4 do
        local strip = solid(frame, 2)
        strip.orientation = (i <= 2) and "VERTICAL" or "HORIZONTAL"
        -- gradient "low" end = bottom / left: is that the side touching the icon?
        strip.lowIsInner = (i == 1) or (i == 4)
        h.strips[i] = strip
    end
    h.outline = frameEdges(frame, 4)
    for i = 1, 4 do h.outline[i]:SetColorTexture(0, 0, 0, 0.9) end
    h.border = frameEdges(frame, 5)
    h.core = frameEdges(frame, 6)
    for i = 1, 4 do h.core[i]:SetColorTexture(1, 1, 1, 0.95) end

    local shine = frame:CreateTexture(nil, "OVERLAY", nil, 1)
    shine:SetAllPoints(host)
    shine:SetColorTexture(1, 1, 1, 1)
    shine:SetBlendMode("ADD")
    shine:SetAlpha(0)
    h.shinePulse = UI.Pulse(shine, 0, 0.30, 0.30)
    h.pulse = UI.Pulse(frame, 0.55, 1, 0.30)

    -- The ring that grows and fades.
    local ping = CreateFrame("Frame", nil, parent)
    ping:SetAllPoints(host)
    ping:SetFrameLevel(parent:GetFrameLevel() + 3)
    ping:Hide()
    h.ping = ping
    h.ring = frameEdges(ping, 6)
    local group = ping:CreateAnimationGroup()
    group:SetLooping("REPEAT")
    local grow = group:CreateAnimation("Scale")
    local fade = group:CreateAnimation("Alpha")
    local okScale = pcall(function()
        grow:SetScaleFrom(1, 1)
        grow:SetScaleTo(1.75, 1.75)
        grow:SetOrigin("CENTER", 0, 0)
        grow:SetDuration(0.6)
        grow:SetEndDelay(0.25)
    end)
    fade:SetFromAlpha(1)
    fade:SetToAlpha(0)
    fade:SetDuration(0.6)
    ns.Method(fade, "SetEndDelay", 0.25)
    if okScale then
        h.pingAnim = group
    else
        for i = 1, 4 do h.ring[i]:Hide() end
    end

    h:Layout(ns.Num(host:GetWidth()) or 32)
    return h
end

---------------------------------------------------------------------------
-- Icon: spell texture, cooldown sweep, state tint, border and glow
---------------------------------------------------------------------------
local IconMixin = {}

function IconMixin:SetIconSize(size)
    self:SetSize(size, size)
    self.iconSize = size
    if self.highlight then self.highlight:Layout(size) end
    local font = UI.CooldownFont(math.max(9, size * 0.42))
    if font then ns.Method(self.cd, "SetCountdownFont", font) end
    UI.SetFont(self.label, math.max(8, size * 0.30))
    UI.SetFont(self.keyText, math.max(7, math.floor(size * 0.27 + 0.5)))
end

function IconMixin:SetKeyText(text)
    self.keyText:SetText(text or "")
end

function IconMixin:SetSpell(spellID)
    self.spellID = spellID
    local texture
    if C_Spell and C_Spell.GetSpellTexture then
        texture = ns.Call(C_Spell.GetSpellTexture, spellID)
    elseif GetSpellTexture then
        texture = ns.Call(GetSpellTexture, spellID)
    end
    if ns.Present(texture) then
        pcall(self.icon.SetTexture, self.icon, texture)
    else
        self.icon:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
    end
end

-- look: "ready" | "cooling" | "nopower" | "unusable" | "range" | "alert" | "dim"
function IconMixin:SetLook(look)
    if self.look == look then return end
    self.look = look
    local icon, c = self.icon, UI.COLORS
    if look == "ready" then
        icon:SetDesaturated(false)
        icon:SetVertexColor(1, 1, 1)
        self:SetAlpha(1)
    elseif look == "cooling" then
        icon:SetDesaturated(true)
        icon:SetVertexColor(0.62, 0.64, 0.68)
        self:SetAlpha(0.95)
    elseif look == "nopower" then
        icon:SetDesaturated(false)
        icon:SetVertexColor(c.noPower[1], c.noPower[2], c.noPower[3])
        self:SetAlpha(1)
    elseif look == "range" then
        icon:SetDesaturated(false)
        icon:SetVertexColor(c.range[1], c.range[2], c.range[3])
        self:SetAlpha(1)
    elseif look == "unusable" then
        icon:SetDesaturated(true)
        icon:SetVertexColor(0.45, 0.45, 0.48)
        self:SetAlpha(0.9)
    elseif look == "alert" then
        icon:SetDesaturated(true)
        icon:SetVertexColor(1.0, 0.35, 0.30)
        self:SetAlpha(1)
    else -- dim
        icon:SetDesaturated(true)
        icon:SetVertexColor(0.5, 0.5, 0.55)
        self:SetAlpha(0.55)
    end
end

function IconMixin:SetBorderColor(r, g, b, a)
    self.border:SetColor(r, g, b, a or 1)
end

-- Attention highlight. Without a colour, the player's highlight colour.
function IconMixin:SetGlow(on, r, g, b)
    on = on and true or false
    if on then
        if not r then r, g, b = UI.HighlightColor() end
        local h = self.highlight
        if not h then
            h = UI.Highlight(self)
            self.highlight = h
        end
        local scale = (ns.db and ns.db.glowSize) or 1
        if h.size ~= (self.iconSize or 32) or h.scale ~= scale then
            h.scale = scale
            h:Layout(self.iconSize or 32)
        end
        h:Paint(r, g, b)
    end
    if self.glowOn == on then return end
    self.glowOn = on
    if on then
        self.highlight:Start()
    elseif self.highlight then
        self.highlight:Stop()
    end
end

-- Cooldown sweep from plain numbers (our own, or readable out of combat).
function IconMixin:SetCooldownNumbers(start, duration)
    if start and duration and duration > 0 then
        pcall(self.cd.SetCooldown, self.cd, start, duration)
    else
        ns.Method(self.cd, "Clear")
    end
end

function UI.Icon(parent, size)
    local f = CreateFrame("Frame", nil, parent)
    for k, v in pairs(IconMixin) do f[k] = v end

    local back = f:CreateTexture(nil, "BACKGROUND")
    back:SetAllPoints()
    back:SetColorTexture(0, 0, 0, 0.9)

    local icon = f:CreateTexture(nil, "ARTWORK")
    icon:SetPoint("TOPLEFT", 1, -1)
    icon:SetPoint("BOTTOMRIGHT", -1, 1)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    f.icon = icon

    local cd = CreateFrame("Cooldown", nil, f, "CooldownFrameTemplate")
    cd:SetAllPoints(icon)
    ns.Method(cd, "SetDrawEdge", false)
    ns.Method(cd, "SetDrawBling", false)
    ns.Method(cd, "SetSwipeColor", 0, 0, 0, 0.78)
    ns.Method(cd, "SetHideCountdownNumbers", false)
    f.cd = cd

    -- Above the sweep: border, highlight line, label.
    local over = CreateFrame("Frame", nil, f)
    over:SetAllPoints()
    over:SetFrameLevel(cd:GetFrameLevel() + 2)
    f.over = over
    f.border = UI.Border(over, 0, 0, 0, 1)
    local top = over:CreateTexture(nil, "OVERLAY", nil, 5)
    top:SetColorTexture(1, 1, 1, 0.14)
    top:SetPoint("TOPLEFT", 1, -1)
    top:SetPoint("TOPRIGHT", -1, -1)
    top:SetHeight(1)

    local label = UI.Text(over, 9)
    label:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -1, 2)
    f.label = label

    -- Key bound to the spell, top right.
    local keyText = UI.Text(over, 8)
    keyText:SetPoint("TOPRIGHT", f, "TOPRIGHT", -1, -2)
    keyText:SetJustifyH("RIGHT")
    keyText:SetTextColor(0.92, 0.92, 0.86)
    f.keyText = keyText

    f:SetIconSize(size or 32)
    f:SetLook("ready")
    return f
end

---------------------------------------------------------------------------
-- Layout helper: centre a list of frames on one or more lines.
-- Returns the total height used.
---------------------------------------------------------------------------
function UI.CenterRow(row, items, size, gap, width)
    local count = #items
    if count == 0 then return 0 end
    local perLine = math.max(1, math.floor((width + gap) / (size + gap)))
    local lines = math.ceil(count / perLine)
    local index = 1
    for line = 1, lines do
        local n = math.min(perLine, count - index + 1)
        local lineWidth = n * size + (n - 1) * gap
        local x = -lineWidth / 2
        local y = -(line - 1) * (size + gap)
        for _ = 1, n do
            local item = items[index]
            item:ClearAllPoints()
            item:SetPoint("TOPLEFT", row, "TOP", x, y)
            x = x + size + gap
            index = index + 1
        end
    end
    return lines * size + (lines - 1) * gap
end

-- Layout helper: a grid of frames from the row's top-left corner.
-- perLine icons per line (left to right, lines top to bottom, each line
-- centred), or with `vertical` per column (top to bottom, columns left to
-- right). Returns the width and height used.
function UI.Grid(row, items, size, gap, perLine, vertical)
    local count = #items
    if count == 0 then return 0, 0 end
    perLine = math.max(1, math.min(perLine or count, count))
    local lines = math.ceil(count / perLine)
    local step = size + gap
    if vertical then
        for i = 1, count do
            local column, rank = math.floor((i - 1) / perLine), (i - 1) % perLine
            local item = items[i]
            item:ClearAllPoints()
            item:SetPoint("TOPLEFT", row, "TOPLEFT", column * step, -rank * step)
        end
        return lines * size + (lines - 1) * gap, perLine * size + (perLine - 1) * gap
    end
    local width = perLine * size + (perLine - 1) * gap
    for i = 1, count do
        local line, rank = math.floor((i - 1) / perLine), (i - 1) % perLine
        local inLine = math.min(perLine, count - line * perLine)
        local offset = (width - (inLine * size + (inLine - 1) * gap)) / 2
        local item = items[i]
        item:ClearAllPoints()
        item:SetPoint("TOPLEFT", row, "TOPLEFT", offset + rank * step, -line * step)
    end
    return width, lines * size + (lines - 1) * gap
end

function UI.ThemeAccent()
    local theme = ns.Theme()
    return theme.accent[1], theme.accent[2], theme.accent[3]
end
