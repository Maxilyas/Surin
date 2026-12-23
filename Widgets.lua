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
    halo = MEDIA .. "halo",
    round16 = MEDIA .. "round16",
    round32 = MEDIA .. "round32",
    round64 = MEDIA .. "round64",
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
-- It only makes sense while the bar is moving: at either end it looks like a
-- stain on the edge. It sits in a frame of its own (spark.mount), under the
-- border and the text, so that the energy bar can hide it with an opacity
-- given by the game.
function UI.Spark(holder, height)
    local fill = holder.bar:GetStatusBarTexture()
    local mount = CreateFrame("Frame", nil, holder)
    mount:SetAllPoints()
    mount:SetFrameLevel(holder.bar:GetFrameLevel() + 1)
    local spark = mount:CreateTexture(nil, "OVERLAY", nil, 4)
    spark.mount = mount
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
-- Highlight: one look for everything that asks for attention (icons, tiles,
-- energy bar).
--   a soft glow with rounded corners around the frame, in solid colour
--     (additive light disappears on a bright background)
--   a thin border in a lighter shade of the same colour
-- Nothing is drawn over the picture itself. Icons breathe slowly, after one
-- short wave when the highlight comes on; what depends on a value the game
-- hides stays steady (see Resource.setCapAlpha).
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

-- The glow is Media/halo.tga cut in eight: four corners, and four sides
-- stretched from the lines through its middle. INNER: how much of it lies
-- over the framed edge, as a share of the spread (see gen_halo.py).
local HALO_INNER = 0.25
local MID_A, MID_B = 31.5 / 64, 32.5 / 64
local HALO_CUT = {
    { 0, 0.5, 0, 0.5 }, { 0.5, 1, 0, 0.5 }, { 0, 0.5, 0.5, 1 }, { 0.5, 1, 0.5, 1 },      -- corners
    { MID_A, MID_B, 0, 0.5 }, { MID_A, MID_B, 0.5, 1 },                                  -- top, bottom
    { 0, 0.5, MID_A, MID_B }, { 0.5, 1, MID_A, MID_B },                                  -- left, right
}

local function makeGlow(parent)
    local glow = {}
    for i, cut in ipairs(HALO_CUT) do
        local t = parent:CreateTexture(nil, "OVERLAY", nil, 2)
        t:SetTexture(UI.TEX.halo)
        t:SetTexCoord(cut[1], cut[2], cut[3], cut[4])
        glow[i] = t
    end
    return glow
end

local function layGlow(glow, host, spread)
    local inner = spread * HALO_INNER
    local corner = spread + inner
    for i = 1, 8 do glow[i]:ClearAllPoints() end
    for i = 1, 4 do glow[i]:SetSize(corner, corner) end
    glow[1]:SetPoint("TOPLEFT", host, "TOPLEFT", -spread, spread)
    glow[2]:SetPoint("TOPRIGHT", host, "TOPRIGHT", spread, spread)
    glow[3]:SetPoint("BOTTOMLEFT", host, "BOTTOMLEFT", -spread, -spread)
    glow[4]:SetPoint("BOTTOMRIGHT", host, "BOTTOMRIGHT", spread, -spread)
    glow[5]:SetPoint("TOPLEFT", host, "TOPLEFT", inner, spread)
    glow[5]:SetPoint("BOTTOMRIGHT", host, "TOPRIGHT", -inner, -inner)
    glow[6]:SetPoint("TOPLEFT", host, "BOTTOMLEFT", inner, inner)
    glow[6]:SetPoint("BOTTOMRIGHT", host, "BOTTOMRIGHT", -inner, -spread)
    glow[7]:SetPoint("TOPLEFT", host, "TOPLEFT", -spread, -inner)
    glow[7]:SetPoint("BOTTOMRIGHT", host, "BOTTOMLEFT", inner, inner)
    glow[8]:SetPoint("TOPLEFT", host, "TOPRIGHT", -inner, -inner)
    glow[8]:SetPoint("BOTTOMRIGHT", host, "BOTTOMRIGHT", spread, inner)
end

-- Four edge textures as a frame of `thickness` just inside `host`. They
-- meet without overlapping, so no corner stands out when they are faded.
local function layEdges(edges, host, thickness)
    local top, bottom, left, right = edges[1], edges[2], edges[3], edges[4]
    for i = 1, 4 do edges[i]:ClearAllPoints() end
    top:SetPoint("TOPLEFT", host, "TOPLEFT", 0, 0)
    top:SetPoint("TOPRIGHT", host, "TOPRIGHT", 0, 0)
    top:SetHeight(thickness)
    bottom:SetPoint("BOTTOMLEFT", host, "BOTTOMLEFT", 0, 0)
    bottom:SetPoint("BOTTOMRIGHT", host, "BOTTOMRIGHT", 0, 0)
    bottom:SetHeight(thickness)
    left:SetPoint("TOPLEFT", host, "TOPLEFT", 0, -thickness)
    left:SetPoint("BOTTOMLEFT", host, "BOTTOMLEFT", 0, thickness)
    left:SetWidth(thickness)
    right:SetPoint("TOPRIGHT", host, "TOPRIGHT", 0, -thickness)
    right:SetPoint("BOTTOMRIGHT", host, "BOTTOMRIGHT", 0, thickness)
    right:SetWidth(thickness)
end

-- Glow and border around `host`, drawn in `frame`. halo.parts: all its
-- textures. halo:Layout(spread, thickness), halo:Paint(r, g, b).
local HaloMixin = {}
function HaloMixin:Layout(spread, thickness)
    if self.spread == spread and self.thickness == thickness then return end
    self.spread, self.thickness = spread, thickness
    layGlow(self.glow, self.host, spread)
    layEdges(self.edges, self.host, thickness)
end
function HaloMixin:Paint(r, g, b)
    for i = 1, 8 do self.glow[i]:SetVertexColor(r, g, b) end
    for i = 1, 4 do self.edges[i]:SetColorTexture(r * 0.70 + 0.30, g * 0.70 + 0.30, b * 0.70 + 0.30, 0.95) end
end
function UI.Halo(frame, host)
    local halo = { host = host, glow = makeGlow(frame), edges = {}, parts = {} }
    for k, v in pairs(HaloMixin) do halo[k] = v end
    for i = 1, 4 do halo.edges[i] = frame:CreateTexture(nil, "OVERLAY", nil, 5) end
    for _, t in ipairs(halo.glow) do halo.parts[#halo.parts + 1] = t end
    for _, t in ipairs(halo.edges) do halo.parts[#halo.parts + 1] = t end
    return halo
end

-- Spread and border of a halo around an icon of this size.
function UI.HaloSize(size)
    local scale = (ns.db and ns.db.glowSize) or 1
    return math.max(4, math.floor(size * 0.36 * scale + 0.5)), math.max(2, math.floor(size * 0.055 + 0.5))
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
    self.size = size
    local spread, thickness = UI.HaloSize(size)
    self.halo:Layout(spread, thickness)
    layGlow(self.wave, self.ping, spread)
end

function HighlightMixin:Paint(r, g, b)
    if self.r == r and self.g == g and self.b == b then return end
    self.r, self.g, self.b = r, g, b
    self.halo:Paint(r, g, b)
    for i = 1, 8 do self.wave[i]:SetVertexColor(r, g, b) end
end

function HighlightMixin:Start()
    self.frame:Show()
    self.pulse:Play()
    if self.pingAnim then
        self.ping:Show()
        self.pingAnim:Stop()
        self.pingAnim:Play()
    end
end

function HighlightMixin:Stop()
    self.pulse:Stop()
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
    h.halo = UI.Halo(frame, host)
    h.pulse = UI.Pulse(frame, 0.50, 1, 0.75)

    -- One wave of the same glow when it comes on, then nothing more moves
    -- but the slow breathing.
    local ping = CreateFrame("Frame", nil, parent)
    ping:SetAllPoints(host)
    ping:SetFrameLevel(parent:GetFrameLevel() + 1)
    ping:SetAlpha(0)
    ping:Hide()
    h.ping = ping
    h.wave = makeGlow(ping)
    local group = ping:CreateAnimationGroup()
    local grow = group:CreateAnimation("Scale")
    local fade = group:CreateAnimation("Alpha")
    if pcall(function()
        grow:SetScaleFrom(1, 1)
        grow:SetScaleTo(1.45, 1.45)
        grow:SetOrigin("CENTER", 0, 0)
        grow:SetDuration(0.45)
        fade:SetFromAlpha(0.85)
        fade:SetToAlpha(0)
        fade:SetDuration(0.45)
        group:SetScript("OnFinished", function() ping:Hide() end)
    end) then
        h.pingAnim = group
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
-- right). grow "right" / "left": every line starts at that corner instead of
-- being centred, and goes that way. Returns the width and height used.
function UI.Grid(row, items, size, gap, perLine, vertical, grow)
    local count = #items
    if count == 0 then return 0, 0 end
    perLine = math.max(1, math.min(perLine or count, count))
    local lines = math.ceil(count / perLine)
    local step = size + gap
    local toLeft = grow == "left"
    local corner, side = toLeft and "TOPRIGHT" or "TOPLEFT", toLeft and -1 or 1
    if vertical then
        for i = 1, count do
            local column, rank = math.floor((i - 1) / perLine), (i - 1) % perLine
            local item = items[i]
            item:ClearAllPoints()
            item:SetPoint(corner, row, corner, side * column * step, -rank * step)
        end
        return lines * size + (lines - 1) * gap, perLine * size + (perLine - 1) * gap
    end
    local width = perLine * size + (perLine - 1) * gap
    for i = 1, count do
        local line, rank = math.floor((i - 1) / perLine), (i - 1) % perLine
        local inLine = math.min(perLine, count - line * perLine)
        local offset = grow and 0 or (width - (inLine * size + (inLine - 1) * gap)) / 2
        local item = items[i]
        item:ClearAllPoints()
        item:SetPoint(corner, row, corner, side * (offset + rank * step), -line * step)
    end
    return width, lines * size + (lines - 1) * gap
end

function UI.ThemeAccent()
    local theme = ns.Theme()
    return theme.accent[1], theme.accent[2], theme.accent[3]
end
