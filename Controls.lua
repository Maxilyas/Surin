-- Surin: the controls of the options window (rounded panels, buttons,
-- switches, sliders, choices, colour dots). Drawn here from plain textures,
-- so the window does not depend on any Blizzard template.
--
-- A control never keeps a value of its own: it reads the setting with get()
-- and draws it in its Refresh(). C.NewPage() collects the controls of a page
-- so that the window can refresh them together.
local _, ns = ...

local UI = ns.UI
local L = ns.L

local C = {}
ns.Controls = C

C.COLORS = {
    ground = { 0.071, 0.082, 0.102 },
    header = { 0.098, 0.114, 0.141 },
    well = { 0.043, 0.051, 0.063 },
    card = { 0.118, 0.137, 0.169 },
    control = { 0.165, 0.188, 0.227 },
    hover = { 0.220, 0.247, 0.294 },
    track = { 0.235, 0.263, 0.310 },
    stage = { 0.150, 0.106, 0.078 },
    stageFoot = { 0.110, 0.078, 0.057 },
    stageButton = { 0.235, 0.173, 0.129 },
    text = { 0.925, 0.933, 0.949 },
    soft = { 0.655, 0.686, 0.737 },
    dark = { 0.055, 0.065, 0.080 },
    danger = { 0.420, 0.140, 0.120 },
    warn = { 1.000, 0.720, 0.300 },
}
local COLORS = C.COLORS

-- The theme's accent, and a deeper shade for large areas under white.
function C.Accent()
    local ok, r, g, b = pcall(UI.ThemeAccent)
    if ok and r then return r, g, b end
    return 0.49, 0.83, 0.63
end
function C.DeepAccent()
    local r, g, b = C.Accent()
    return r * 0.60, g * 0.60, b * 0.60
end

---------------------------------------------------------------------------
-- Text. A label made with a key follows the language chosen in the window.
---------------------------------------------------------------------------
local keyed = {}
function C.Label(parent, size, color, key)
    local fs = parent:CreateFontString(nil, "OVERLAY")
    UI.SetFont(fs, size or 12, "")
    pcall(fs.SetShadowColor, fs, 0, 0, 0, 0)
    color = color or COLORS.text
    fs:SetTextColor(color[1], color[2], color[3])
    fs:SetJustifyH("LEFT")
    if key then
        fs:SetText(L[key])
        keyed[#keyed + 1] = { fs, key }
    end
    return fs
end
function C.Retext()
    for _, entry in ipairs(keyed) do entry[1]:SetText(L[entry[2]]) end
end

local function letters(text)
    -- UTF-8: count every byte that starts a character.
    local _, n = tostring(text or ""):gsub("[^\128-\191]", "")
    return n
end
-- Width of a label on one line; estimated when the client gives nothing.
function C.TextWidth(fs, size)
    local width = ns.Num(ns.Method(fs, "GetStringWidth"))
    if width and width > 0 then return width end
    return letters(fs:GetText()) * (size or 12) * 0.5
end
-- Height of a label wrapped to `width`.
function C.TextHeight(fs, size, width)
    local height = ns.Num(ns.Method(fs, "GetStringHeight"))
    if height and height > 0 then return height end
    local lines = math.max(1, math.ceil(letters(fs:GetText()) * (size or 12) * 0.5 / math.max(1, width or 1)))
    return lines * (size or 12) * 1.2
end

---------------------------------------------------------------------------
-- Rounded shapes: four quarters of a disc and three rectangles, side by
-- side (nothing overlaps, so they can be see-through).
---------------------------------------------------------------------------
local function discFor(radius)
    if radius <= 7 then return UI.TEX.round16 end
    if radius <= 13 then return UI.TEX.round32 end
    return UI.TEX.round64
end

local ShapeMixin = {}
function ShapeMixin:SetColor(r, g, b, a)
    for i = 1, #self do self[i]:SetVertexColor(r, g, b, a or 1) end
end
function ShapeMixin:SetShown(shown)
    for i = 1, #self do self[i]:SetShown(shown and true or false) end
end

-- Fills `frame`, `outset` pixels beyond its edges. sub: drawing order
-- (-8 to 7) inside the background layer.
function C.Round(frame, radius, sub, outset)
    local o, r = outset or 0, radius
    local shape = {}
    for k, v in pairs(ShapeMixin) do shape[k] = v end
    local function piece(cut)
        local t = frame:CreateTexture(nil, "BACKGROUND", nil, sub or 0)
        if cut then
            t:SetTexture(discFor(r))
            t:SetTexCoord(cut[1], cut[2], cut[3], cut[4])
            t:SetSize(r, r)
        else
            t:SetTexture(UI.WHITE)
        end
        shape[#shape + 1] = t
        return t
    end
    piece({ 0, 0.5, 0, 0.5 }):SetPoint("TOPLEFT", frame, "TOPLEFT", -o, o)
    piece({ 0.5, 1, 0, 0.5 }):SetPoint("TOPRIGHT", frame, "TOPRIGHT", o, o)
    piece({ 0, 0.5, 0.5, 1 }):SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", -o, -o)
    piece({ 0.5, 1, 0.5, 1 }):SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", o, -o)
    local i = r - o
    local middle, left, right = piece(), piece(), piece()
    middle:SetPoint("TOPLEFT", frame, "TOPLEFT", i, o)
    middle:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -i, -o)
    left:SetPoint("TOPLEFT", frame, "TOPLEFT", -o, -i)
    left:SetPoint("BOTTOMRIGHT", frame, "BOTTOMLEFT", i, i)
    right:SetPoint("TOPLEFT", frame, "TOPRIGHT", -i, -i)
    right:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", o, i)
    return shape
end

function C.Disc(frame, size, layer, sub)
    local t = frame:CreateTexture(nil, layer or "ARTWORK", nil, sub or 0)
    t:SetTexture(discFor(size / 2))
    t:SetSize(size, size)
    return t
end

local function fill(shape, color, a)
    shape:SetColor(color[1], color[2], color[3], a)
end
C.Fill = fill

---------------------------------------------------------------------------
-- Pages
---------------------------------------------------------------------------
local PageMixin = {}
function PageMixin:Add(refresh)
    self[#self + 1] = refresh
end
function PageMixin:Refresh()
    for i = 1, #self do self[i]() end
end
function C.NewPage()
    local page = {}
    for k, v in pairs(PageMixin) do page[k] = v end
    return page
end

---------------------------------------------------------------------------
-- Column: stacks blocks of a page from top to bottom, leaving out the ones
-- that have nothing to show. A block may give its height with a function.
---------------------------------------------------------------------------
local ColumnMixin = {}
function ColumnMixin:Add(frame, gap, height, shown)
    self[#self + 1] = { frame = frame, gap = gap or 10, height = height, shown = shown }
    return frame
end
-- Returns the height used.
function ColumnMixin:Layout()
    local y = 0
    for _, block in ipairs(self) do
        local show = true
        if block.shown then show = block.shown() and true or false end
        block.frame:SetShown(show)
        if show then
            if y > 0 then y = y + block.gap end
            block.frame:ClearAllPoints()
            block.frame:SetPoint("TOPLEFT", self.parent, "TOPLEFT", self.x or 0, -y)
            y = y + (block.height and block.height() or block.frame:GetHeight() or 0)
        end
    end
    return y
end
function C.NewColumn(parent, x)
    local column = { parent = parent, x = x }
    for k, v in pairs(ColumnMixin) do column[k] = v end
    return column
end

---------------------------------------------------------------------------
-- Tooltip helper
---------------------------------------------------------------------------
-- The game's tooltip lets what is under it show through: unreadable over a page
-- full of text. A plain sheet of ours goes between the two.
-- line: our own words at the end. The game writes its tooltip again when a spell
-- it did not know yet arrives, and they are lost: they are put back.
local sheet
local function keepLine(self)
    local count = ns.Num(ns.Call(GameTooltip.NumLines, GameTooltip))
    if not self.line or not count or self.tries >= 3 then return end
    for i = count, 1, -1 do
        local left = _G["GameTooltipTextLeft" .. i]
        local text = left and ns.Method(left, "GetText")
        if ns.IsSecret(text) or text == nil or text == self.line then return end
    end
    self.tries = self.tries + 1
    GameTooltip:AddLine(self.line, 0.6, 1, 0.75, true)
    GameTooltip:Show()
end
function C.BackTip(line)
    if not sheet then
        sheet = CreateFrame("Frame", nil, UIParent)
        sheet:SetFrameStrata("FULLSCREEN_DIALOG")
        local fill = sheet:CreateTexture(nil, "BACKGROUND")
        fill:SetAllPoints()
        fill:SetColorTexture(COLORS.well[1], COLORS.well[2], COLORS.well[3], 1)
        -- The game also hides its tooltip by itself, when what it is about goes.
        sheet:SetScript("OnUpdate", function(self)
            if not GameTooltip:IsShown() then self:Hide() return end
            keepLine(self)
        end)
    end
    sheet.line, sheet.tries = line, 0
    sheet:ClearAllPoints()
    local ok = pcall(sheet.SetPoint, sheet, "TOPLEFT", GameTooltip, "TOPLEFT", 3, -3)
        and pcall(sheet.SetPoint, sheet, "BOTTOMRIGHT", GameTooltip, "BOTTOMRIGHT", -3, 3)
    sheet:SetShown(ok)
end

function C.Tip(frame, title, line)
    if not GameTooltip or not title then return end
    GameTooltip:SetOwner(frame, "ANCHOR_TOP")
    GameTooltip:SetText(title)
    if line then GameTooltip:AddLine(line, COLORS.soft[1], COLORS.soft[2], COLORS.soft[3], true) end
    GameTooltip:Show()
    C.BackTip()
end
function C.HideTip()
    if GameTooltip then GameTooltip:Hide() end
    if sheet then sheet:Hide() end
end

---------------------------------------------------------------------------
-- Button. kind: "main" (accent), "plain", "danger", "stage" (on the brown
-- ground of the preview). button:SetOn(true) lights it like "main".
---------------------------------------------------------------------------
function C.Button(parent, width, height, key, kind, onClick)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(width, height)
    local back = C.Round(b, 6)
    local text = C.Label(b, height >= 30 and 13 or 12, COLORS.text, key)
    text:SetPoint("LEFT", b, "LEFT", 6, 0)
    text:SetPoint("RIGHT", b, "RIGHT", -6, 0)
    text:SetJustifyH("CENTER")
    text:SetWordWrap(false)
    b.text = text
    local on, over = false, false
    local function paint()
        if kind == "main" or on then
            local r, g, bl = C.Accent()
            if over then r, g, bl = math.min(1, r * 1.12), math.min(1, g * 1.12), math.min(1, bl * 1.12) end
            back:SetColor(r, g, bl)
            text:SetTextColor(COLORS.dark[1], COLORS.dark[2], COLORS.dark[3])
        else
            local c = kind == "danger" and COLORS.danger or (kind == "stage" and COLORS.stageButton) or COLORS.control
            local lift = over and 1.3 or 1
            back:SetColor(c[1] * lift, c[2] * lift, c[3] * lift)
            text:SetTextColor(COLORS.text[1], COLORS.text[2], COLORS.text[3])
        end
    end
    function b:SetOn(value)
        on = value and true or false
        paint()
    end
    b.Refresh = paint
    b:SetScript("OnEnter", function(self)
        over = true
        paint()
        if self.tip then C.Tip(self, L[self.tip], self.tipLine and L[self.tipLine]) end
    end)
    b:SetScript("OnLeave", function() over = false paint() C.HideTip() end)
    b:SetScript("OnClick", onClick)
    paint()
    return b
end

-- A button that must be pressed twice. Used where a click loses settings.
function C.ConfirmButton(parent, width, height, key, kind, onConfirm)
    local armedUntil = 0
    local b
    b = C.Button(parent, width, height, key, kind, function()
        local now = GetTime()
        if now < armedUntil then
            armedUntil = 0
            b.text:SetText(L[key])
            onConfirm()
        else
            armedUntil = now + 5
            b.text:SetText(L.CONFIRM)
        end
    end)
    b:SetScript("OnUpdate", function()
        if armedUntil > 0 and GetTime() >= armedUntil then
            armedUntil = 0
            b.text:SetText(L[key])
        end
    end)
    return b
end

-- A few words to click, in the accent colour, as wide as they are.
function C.Link(page, parent, key, onClick)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(10, 16)
    local text = C.Label(b, 11, COLORS.text, key)
    text:SetPoint("RIGHT", b, "RIGHT", 0, 0)
    text:SetJustifyH("RIGHT")
    b.Refresh = function()
        text:SetTextColor(C.Accent())
        b:SetWidth(C.TextWidth(text, 11) + 2)
    end
    b:SetScript("OnEnter", function() text:SetTextColor(1, 1, 1) end)
    b:SetScript("OnLeave", b.Refresh)
    b:SetScript("OnClick", onClick)
    page:Add(b.Refresh)
    return b
end

---------------------------------------------------------------------------
-- Switch, alone or with its text (the whole line is clickable).
---------------------------------------------------------------------------
local function switchLook(parent, width, height)
    local s = CreateFrame("Frame", nil, parent)
    s:SetSize(width, height)
    s.track = C.Round(s, height / 2)
    s.knob = C.Disc(s, height - 6)
    function s:Draw(on)
        self.knob:ClearAllPoints()
        if on then
            self.track:SetColor(C.DeepAccent())
            self.knob:SetPoint("RIGHT", self, "RIGHT", -3, 0)
            self.knob:SetVertexColor(1, 1, 1)
        else
            fill(self.track, COLORS.track)
            self.knob:SetPoint("LEFT", self, "LEFT", 3, 0)
            self.knob:SetVertexColor(0.78, 0.80, 0.84)
        end
    end
    return s
end

function C.Switch(page, parent, get, set)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(44, 24)
    local look = switchLook(b, 44, 24)
    look:SetAllPoints()
    b.Refresh = function() look:Draw(get()) end
    b:SetScript("OnClick", function()
        set(not get())
        b.Refresh()
    end)
    page:Add(b.Refresh)
    return b
end

function C.SwitchLine(page, parent, width, key, get, set)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(width, 22)
    local look = switchLook(b, 34, 18)
    look:SetPoint("LEFT", b, "LEFT", 0, 0)
    local text = C.Label(b, 12, COLORS.text, key)
    text:SetPoint("LEFT", look, "RIGHT", 10, 0)
    text:SetPoint("RIGHT", b, "RIGHT", 0, 0)
    text:SetSpacing(1)
    b.text = text
    b.Refresh = function()
        look:Draw(get())
        b:SetHeight(math.max(22, C.TextHeight(text, 12, width - 44) + 4))
    end
    b:SetScript("OnEnter", function() text:SetTextColor(1, 1, 1) end)
    b:SetScript("OnLeave", function() text:SetTextColor(COLORS.text[1], COLORS.text[2], COLORS.text[3]) end)
    b:SetScript("OnClick", function()
        set(not get())
        b.Refresh()
    end)
    page:Add(b.Refresh)
    return b
end

---------------------------------------------------------------------------
-- Cards: a setting shown by what it changes on screen. A drawing (`art`), a
-- name, and below them what sets it (`control`). In a block, the cards that
-- have something to offer share the width; wide ones lie flat, with their name
-- on two lines if they have to.
--   spec.key or spec.name()   its name
--   spec.tip or spec.tip()    text key of the line in its tooltip
--   spec.art(card)            its drawing: a frame with Draw(on); stretches = true and Resize(width)
--                             when it follows the width
--   spec.offered()            false: not shown
---------------------------------------------------------------------------
local CardMixin = {}
local CARD_ROOM = 50                       -- what goes under the drawing
function CardMixin:Tall() return self.art:GetHeight() + CARD_ROOM end
function CardMixin:Flat() return self.art:GetHeight() + 18 end
-- height: of its line, when it stands.
function CardMixin:Fit(width, flat, height)
    local art, name, control = self.art, self.name, self.control
    self:SetSize(width, height)
    if art.stretches then art:Resize(flat and 120 or math.min(150, width - 24)) end
    art:ClearAllPoints()
    name:ClearAllPoints()
    control:ClearAllPoints()
    if flat then
        art:SetPoint("LEFT", self, "LEFT", 12, 0)
        control:SetPoint("RIGHT", self, "RIGHT", -14, 0)
        name:SetPoint("LEFT", art, "RIGHT", 14, 0)
        name:SetPoint("RIGHT", control, "LEFT", -8, 0)
    else
        art:SetPoint("CENTER", self, "TOP", 0, -8 - (height - CARD_ROOM) / 2)
        control:SetPoint("CENTER", self, "BOTTOM", 0, 13)
        name:SetPoint("BOTTOMLEFT", self, "BOTTOMLEFT", 3, 23)
        name:SetPoint("BOTTOMRIGHT", self, "BOTTOMRIGHT", -3, 23)
    end
    name:SetJustifyH(flat and "LEFT" or "CENTER")
    name:SetWordWrap(flat and true or false)
end
-- Its ground and its name; returns the colour of the ground.
function CardMixin:Ground(on)
    local ground = self.over and COLORS.control or on and COLORS.card or COLORS.well
    fill(self.back, ground)
    local color = on and COLORS.text or COLORS.soft
    self.name:SetTextColor(color[1], color[2], color[3])
    if self.spec.name then self.name:SetText(self.spec.name()) end
    return ground
end
function CardMixin:Hover(on, title, line)
    self.over = on
    self.Refresh()
    if not on then return C.HideTip() end
    local tip = self.spec.tip
    if type(tip) == "function" then tip = tip() end
    line = line or tip and L[tip]
    -- Nothing more to say than what the card already reads: no tooltip.
    if title or line then C.Tip(self, title or self.name:GetText(), line) end
end
function C.Card(parent, spec)
    local b = CreateFrame("Button", nil, parent)
    for k, v in pairs(CardMixin) do b[k] = v end
    b.spec = spec
    b.back = C.Round(b, 7)
    b.name = C.Label(b, 11, COLORS.text, spec.key)
    b.name:SetWordWrap(false)
    b.art = spec.art(b)
    b:SetScript("OnEnter", function() b:Hover(true) end)
    b:SetScript("OnLeave", function() b:Hover(false) end)
    return b
end

-- On or off, by a click anywhere on it.
function C.SwitchCard(parent, spec, get, set)
    local b = C.Card(parent, spec)
    local look = switchLook(b, 26, 14)
    b.control = look
    b.Refresh = function()
        local on = get() and true or false
        b:Ground(on)
        b.art:Draw(on)
        look:Draw(on)
    end
    b:SetScript("OnClick", function()
        set(not get())
        b.Refresh()
    end)
    return b
end

-- A block of cards under its title. make(block): the list of its cards.
-- columns: how many on a line, at most (else all of them).
-- block.Any(): is there a card to show?
local CARD_GAP, CARD_TOP, CARD_WIDE = 8, 26, 200       -- wide enough to lie flat
function C.Cards(page, parent, width, key, make, columns)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(width, CARD_TOP)
    C.Label(f, 14, COLORS.text, key):SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
    f.cards = make(f)
    f.Any = function()
        for _, card in ipairs(f.cards) do if not card.spec.offered or card.spec.offered() then return true end end
        return false
    end
    f.Refresh = function()
        local list = {}
        for _, card in ipairs(f.cards) do
            local offered = not card.spec.offered or (card.spec.offered() and true or false)
            card:SetShown(offered)
            if offered then list[#list + 1] = card end
        end
        if #list == 0 then return end
        local perLine = math.min(columns or #list, #list)
        local each = (width - (perLine - 1) * CARD_GAP) / perLine
        local y, tallest = CARD_TOP, 0
        -- All standing or all lying.
        local flat = #list == 1 or each >= CARD_WIDE
        for _, card in ipairs(list) do if #list > 1 and card.art.stretches then flat = false end end
        for i, card in ipairs(list) do
            local column = (i - 1) % perLine
            if column == 0 then
                if i > 1 then y = y + tallest + CARD_GAP end
                tallest = 0
                for n = i, math.min(#list, i + perLine - 1) do
                    tallest = math.max(tallest, flat and list[n]:Flat() or list[n]:Tall())
                end
            end
            card:Fit(each, flat, tallest)
            card:ClearAllPoints()
            card:SetPoint("TOPLEFT", f, "TOPLEFT", column * (each + CARD_GAP), -y)
            card.Refresh()
        end
        f:SetHeight(y + tallest)
    end
    page:Add(f.Refresh)
    return f
end

---------------------------------------------------------------------------
-- Slider on one line: name, track, value.
---------------------------------------------------------------------------
function C.Slider(page, parent, width, labelWidth, key, minValue, maxValue, step, get, set, format)
    local row = CreateFrame("Frame", nil, parent)
    row:SetSize(width, 22)
    local title = C.Label(row, 12, COLORS.text, key)
    title:SetPoint("LEFT", row, "LEFT", 0, 0)
    title:SetWidth(math.max(1, labelWidth - 8))
    title:SetWordWrap(false)
    local value = C.Label(row, 12, COLORS.text)
    value:SetPoint("RIGHT", row, "RIGHT", 0, 0)
    value:SetWidth(44)
    value:SetJustifyH("RIGHT")

    local s = CreateFrame("Slider", nil, row)
    s:SetOrientation("HORIZONTAL")
    s:SetPoint("LEFT", row, "LEFT", labelWidth, 0)
    s:SetPoint("RIGHT", row, "RIGHT", -52, 0)
    s:SetHeight(20)
    s:SetMinMaxValues(minValue, maxValue)
    s:SetValueStep(step)
    if s.SetObeyStepOnDrag then s:SetObeyStepOnDrag(true) end
    local rail = CreateFrame("Frame", nil, row)
    rail:SetPoint("LEFT", s, "LEFT", 0, 0)
    rail:SetPoint("RIGHT", s, "RIGHT", 0, 0)
    rail:SetHeight(6)
    rail:SetFrameLevel(math.max(0, s:GetFrameLevel() - 1))      -- under the knob
    fill(C.Round(rail, 3), COLORS.track)
    -- The game only moves its own thumb, which it may leave undrawn the first
    -- time a page is opened: the knob is a picture that follows it.
    local thumb = C.Disc(s, 14, "OVERLAY")
    s:SetThumbTexture(thumb)
    thumb:SetAlpha(0)
    local knob = C.Disc(s, 14, "OVERLAY", 2)
    knob:SetPoint("CENTER", thumb, "CENTER", 0, 0)
    -- The part already travelled, from the left end to the knob.
    local done = s:CreateTexture(nil, "ARTWORK")
    done:SetTexture(UI.WHITE)
    done:SetHeight(6)
    done:SetPoint("LEFT", s, "LEFT", 3, 0)
    done:SetPoint("RIGHT", thumb, "CENTER", 0, 0)

    local updating = false
    local function show(v)
        value:SetText(type(format) == "function" and format(v) or string.format(format or "%d", v))
    end
    s:SetScript("OnValueChanged", function(_, v)
        if updating then return end
        v = math.floor(v / step + 0.5) * step
        show(v)
        set(v)
    end)
    row.Refresh = function()
        updating = true
        local v = get()
        s:SetValue(v)
        show(v)
        local r, g, b = C.Accent()
        knob:SetVertexColor(r, g, b)
        done:SetVertexColor(r, g, b, 0.75)
        value:SetTextColor(r, g, b)
        updating = false
    end
    row.slider, row.title = s, title
    page:Add(row.Refresh)
    return row
end

---------------------------------------------------------------------------
-- A choice among a few: buttons side by side in one well.
-- choices: { { value, text key [, plain text] }, ... }
---------------------------------------------------------------------------
function C.Segments(page, parent, width, choices, get, set, height)
    height = height or 28
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(width, height)
    fill(C.Round(f, 7), COLORS.well)
    local each = (width - 6) / #choices
    local parts = {}
    for i, choice in ipairs(choices) do
        local b = CreateFrame("Button", nil, f)
        b:SetSize(each, height - 6)
        b:SetPoint("LEFT", f, "LEFT", 3 + (i - 1) * each, 0)
        local back = C.Round(b, 5)
        local text = C.Label(b, 12, COLORS.soft, choice[2])
        if not choice[2] then text:SetText(choice[3]) end
        text:SetPoint("LEFT", b, "LEFT", 2, 0)
        text:SetPoint("RIGHT", b, "RIGHT", -2, 0)
        text:SetJustifyH("CENTER")
        text:SetWordWrap(false)
        b.value = choice[1]
        b:SetScript("OnEnter", function()
            if get() ~= choice[1] then text:SetTextColor(1, 1, 1) end
        end)
        b:SetScript("OnLeave", function() f.Refresh() end)
        b:SetScript("OnClick", function()
            set(choice[1])
            f.Refresh()
        end)
        parts[i] = { button = b, back = back, text = text, value = choice[1] }
    end
    f.parts = parts
    f.Refresh = function()
        local current = get()
        for _, part in ipairs(parts) do
            local on = part.value == current
            part.back:SetShown(on)
            local color = on and COLORS.dark or COLORS.soft
            if on then part.back:SetColor(C.Accent()) end
            part.text:SetTextColor(color[1], color[2], color[3])
        end
    end
    page:Add(f.Refresh)
    return f
end

---------------------------------------------------------------------------
-- Colour dots, with the name of the chosen one beside the title.
-- choices: { { value, name = function, color = function }, ... }
---------------------------------------------------------------------------
-- ground: what is behind it (the window, unless told).
function C.Swatches(page, parent, width, key, choices, get, set, ground)
    ground = ground or COLORS.ground
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(width, 52)
    local title = C.Label(f, 12, COLORS.text, key)
    title:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
    local name = C.Label(f, 12, COLORS.soft)
    name:SetPoint("LEFT", title, "RIGHT", 8, 0)
    local dots = {}
    for i, choice in ipairs(choices) do
        local b = CreateFrame("Button", nil, f)
        b:SetSize(26, 26)
        b:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 2 + (i - 1) * 36, 1)
        local ring = C.Disc(b, 30, "BACKGROUND", 0)
        ring:SetPoint("CENTER", b, "CENTER", 0, 0)
        ring:SetVertexColor(1, 1, 1)
        local hole = C.Disc(b, 26, "BACKGROUND", 1)
        hole:SetPoint("CENTER", b, "CENTER", 0, 0)
        hole:SetVertexColor(ground[1], ground[2], ground[3])
        local dot = C.Disc(b, 22, "ARTWORK")
        dot:SetPoint("CENTER", b, "CENTER", 0, 0)
        local mark
        if choice.mark then
            mark = C.Label(b, 12, COLORS.dark)
            mark:SetPoint("CENTER", b, "CENTER", 0, 0)
            mark:SetText(choice.mark)
        end
        b:SetScript("OnEnter", function(self) C.Tip(self, choice.name()) end)
        b:SetScript("OnLeave", C.HideTip)
        b:SetScript("OnClick", function()
            set(choice[1])
            f.Refresh()
        end)
        b.value = choice[1]
        dots[i] = { ring = ring, hole = hole, dot = dot, choice = choice }
    end
    f.Refresh = function()
        local current = get()
        for _, d in ipairs(dots) do
            local on = d.choice[1] == current
            d.ring:SetShown(on)
            d.hole:SetShown(on)
            d.dot:SetVertexColor(d.choice.color())
            if on then name:SetText(d.choice.name()) end
        end
    end
    page:Add(f.Refresh)
    return f
end

---------------------------------------------------------------------------
-- "-  4  +"
---------------------------------------------------------------------------
function C.Stepper(page, parent, width, title, get, set, minValue, maxValue, show)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(width, 24)
    local text = C.Label(f, 12, COLORS.text)
    text:SetPoint("LEFT", f, "LEFT", 0, 0)
    local plus = C.Button(f, 28, 24, nil, "plain", function() set(math.min(maxValue, get() + 1)) f.Refresh() end)
    plus.text:SetText("+")
    plus:SetPoint("RIGHT", f, "RIGHT", 0, 0)
    local value = C.Label(f, 12, COLORS.text)
    value:SetWidth(48)
    value:SetPoint("RIGHT", plus, "LEFT", 0, 0)
    value:SetJustifyH("CENTER")
    local minus = C.Button(f, 28, 24, nil, "plain", function() set(math.max(minValue, get() - 1)) f.Refresh() end)
    minus.text:SetText("-")
    minus:SetPoint("RIGHT", value, "LEFT", 0, 0)
    f.minus, f.plus = minus, plus
    f.Refresh = function()
        text:SetText(title())
        value:SetText(show(get()))
    end
    page:Add(f.Refresh)
    return f
end

---------------------------------------------------------------------------
-- Text field with its title and an "Apply" button. Enter applies too.
---------------------------------------------------------------------------
function C.Field(page, parent, width, key, get, set)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(width, 48)
    local title = C.Label(f, 12, COLORS.text, key)
    title:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
    local holder = CreateFrame("Frame", nil, f)
    holder:SetSize(width - 88, 28)
    holder:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 0, 0)
    fill(C.Round(holder, 6), COLORS.well)
    local e = CreateFrame("EditBox", nil, holder)
    e:SetPoint("TOPLEFT", holder, "TOPLEFT", 10, -3)
    e:SetPoint("BOTTOMRIGHT", holder, "BOTTOMRIGHT", -10, 3)
    e:SetAutoFocus(false)
    e:SetMaxLetters(200)
    UI.SetFont(e, 12, "")
    local function commit()
        set(e:GetText() or "")
        e:ClearFocus()
    end
    e:SetScript("OnEnterPressed", commit)
    e:SetScript("OnEscapePressed", function() e:ClearFocus() end)
    local ok = C.Button(f, 80, 28, "APPLY", "plain", commit)
    ok:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 0, 0)
    f.Refresh = function()
        -- Not while the player is typing in it.
        if ns.Bool(ns.Method(e, "HasFocus")) then return end
        e:SetText(get() or "")
        if e.SetCursorPosition then e:SetCursorPosition(0) end
    end
    f.edit = e
    page:Add(f.Refresh)
    return f
end

---------------------------------------------------------------------------
-- Box for a long text. give: function returning a text that is only there
-- to be copied (selected as a whole on a click, never changed); without it,
-- a box to paste into. box:GetText(), box:SetText(text), box:Select().
---------------------------------------------------------------------------
function C.TextBox(page, parent, width, height, give)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(width, height)
    fill(C.Round(f, 6), COLORS.well)
    local area = CreateFrame("ScrollFrame", nil, f)
    area:SetPoint("TOPLEFT", f, "TOPLEFT", 10, -8)
    area:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -10, 8)
    local e = CreateFrame("EditBox", nil, area)
    e:SetMultiLine(true)
    e:SetAutoFocus(false)
    e:SetMaxLetters(0)
    e:SetSize(width - 20, height - 16)
    UI.SetFont(e, 11, "")
    e:SetTextColor(COLORS.soft[1], COLORS.soft[2], COLORS.soft[3])
    area:SetScrollChild(e)
    local function select()
        e:SetFocus()
        e:HighlightText()
    end
    -- The text may be shorter than the box: a click anywhere in it counts.
    f:EnableMouse(true)
    f:SetScript("OnMouseDown", function() if give then select() else e:SetFocus() end end)
    e:SetScript("OnEscapePressed", function() e:ClearFocus() end)
    if give then
        e:SetScript("OnEditFocusGained", function() e:HighlightText() end)
        e:SetScript("OnTextChanged", function(_, byPlayer)
            if byPlayer then
                e:SetText(give())
                e:HighlightText()
            end
        end)
        f.Refresh = function() e:SetText(give()) end
        page:Add(f.Refresh)
    end
    -- Long texts: the wheel, line by line.
    area:EnableMouseWheel(true)
    area:SetScript("OnMouseWheel", function(_, delta)
        local range = ns.Num(ns.Method(area, "GetVerticalScrollRange")) or 0
        local at = ns.Num(ns.Method(area, "GetVerticalScroll")) or 0
        area:SetVerticalScroll(math.max(0, math.min(range, at - delta * 28)))
    end)
    f.edit, f.Select = e, select
    function f:GetText() return e:GetText() or "" end
    function f:SetText(text) e:SetText(text) end
    return f
end

---------------------------------------------------------------------------
-- Scrolling area: mouse wheel, and a thin bar when the content is taller.
-- area.child holds the content; area:SetContentHeight(h) after a layout.
---------------------------------------------------------------------------
function C.Scroll(parent, width, height)
    local area = CreateFrame("ScrollFrame", nil, parent)
    area:SetSize(width, height)
    local child = CreateFrame("Frame", nil, area)
    child:SetSize(width, height)
    area:SetScrollChild(child)
    area.child = child
    local bar = CreateFrame("Slider", nil, parent)
    bar:SetOrientation("VERTICAL")
    bar:SetPoint("TOPLEFT", area, "TOPRIGHT", 8, 0)
    bar:SetSize(6, height)
    bar:SetMinMaxValues(0, 0)
    bar:SetValueStep(1)
    fill(C.Round(bar, 3), COLORS.well)
    local thumb = bar:CreateTexture(nil, "OVERLAY")
    thumb:SetTexture(UI.WHITE)
    thumb:SetVertexColor(COLORS.track[1], COLORS.track[2], COLORS.track[3])
    thumb:SetSize(6, 40)
    bar:SetThumbTexture(thumb)
    local range = 0
    bar:SetScript("OnValueChanged", function(_, v)
        area:SetVerticalScroll(math.max(0, math.min(range, v)))
    end)
    area:EnableMouseWheel(true)
    area:SetScript("OnMouseWheel", function(_, delta)
        bar:SetValue(math.max(0, math.min(range, (bar:GetValue() or 0) - delta * 40)))
    end)
    function area:SetContentHeight(h)
        child:SetHeight(math.max(1, h))
        range = math.max(0, math.ceil(h - height))
        bar:SetMinMaxValues(0, range)
        thumb:SetHeight(math.max(24, height * height / math.max(height, h)))
        bar:SetShown(range > 0)
        if (bar:GetValue() or 0) > range then bar:SetValue(range) end
        if range == 0 then self:SetVerticalScroll(0) end
    end
    function area:ToTop()
        bar:SetValue(0)
        self:SetVerticalScroll(0)
    end
    area.bar = bar
    return area
end
