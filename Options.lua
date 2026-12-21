-- Surin: options window (/surin). Built on first use, with its own simple
-- controls so it does not depend on any Blizzard template.
local _, ns = ...

local UI = ns.UI
local L = ns.L

local window
local controls = {}          -- refresh functions
local panels, tabs = {}, {}
local spellRows = {}

local function accent()
    local ok, r, g, b = pcall(UI.ThemeAccent)
    if ok and r then return r, g, b end
    return 0.49, 0.83, 0.63
end

local function apply()
    if ns.InCombat() then ns.Print(L.COMBAT_DEFER) end
    ns.RequestRebuild()
end

---------------------------------------------------------------------------
-- Controls
---------------------------------------------------------------------------
local function label(parent, text, size, r, g, b)
    local fs = parent:CreateFontString(nil, "OVERLAY")
    UI.SetFont(fs, size or 11, "")
    fs:SetTextColor(r or 0.9, g or 0.9, b or 0.92)
    fs:SetJustifyH("LEFT")
    fs:SetText(text or "")
    return fs
end

local function box(parent, width, height)
    local f = CreateFrame("Button", nil, parent)
    f:SetSize(width, height)
    local back = f:CreateTexture(nil, "BACKGROUND")
    back:SetAllPoints()
    back:SetColorTexture(0.09, 0.10, 0.13, 1)
    f.back = back
    f.border = UI.Border(f, 0.28, 0.30, 0.36, 1)
    return f
end

-- Two-state or three-state tick box. get() -> true / false / nil (automatic).
-- autoValue() -> what "automatic" currently resolves to (three-state only).
local function check(parent, text, get, set, autoValue)
    local row = CreateFrame("Frame", nil, parent)
    row:SetSize(250, 18)
    local b = box(row, 14, 14)
    b:SetPoint("LEFT", row, "LEFT", 0, 0)
    local mark = b:CreateTexture(nil, "ARTWORK")
    mark:SetPoint("TOPLEFT", 3, -3)
    mark:SetPoint("BOTTOMRIGHT", -3, 3)
    local text1 = label(row, text, 11)
    text1:SetPoint("LEFT", b, "RIGHT", 6, 0)
    text1:SetPoint("RIGHT", row, "RIGHT", 0, 0)
    text1:SetWordWrap(false)
    row.text = text1

    local function refresh()
        local value = get()
        if value == nil and autoValue then
            mark:SetShown(autoValue() and true or false)
            mark:SetColorTexture(0.55, 0.57, 0.62, 1)
        else
            mark:SetShown(value and true or false)
            mark:SetColorTexture(accent())
        end
    end
    b:SetScript("OnClick", function()
        local value = get()
        if autoValue then
            -- automatic -> on -> off -> automatic
            if value == nil then value = true elseif value == true then value = false else value = nil end
        else
            value = not value
        end
        set(value)
        refresh()
    end)
    row.Refresh = refresh
    controls[#controls + 1] = refresh
    return row
end

local function slider(parent, text, minValue, maxValue, step, get, set, format)
    local row = CreateFrame("Frame", nil, parent)
    row:SetSize(250, 32)
    local title = label(row, text, 11)
    title:SetPoint("TOPLEFT", row, "TOPLEFT", 0, 0)
    local value = label(row, "", 11, 1, 0.85, 0.4)
    value:SetPoint("TOPRIGHT", row, "TOPRIGHT", 0, 0)
    value:SetJustifyH("RIGHT")

    local s = CreateFrame("Slider", nil, row)
    s:SetOrientation("HORIZONTAL")
    s:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 0, 2)
    s:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", 0, 2)
    s:SetHeight(12)
    s:SetMinMaxValues(minValue, maxValue)
    s:SetValueStep(step)
    if s.SetObeyStepOnDrag then s:SetObeyStepOnDrag(true) end
    local track = s:CreateTexture(nil, "BACKGROUND")
    track:SetPoint("LEFT", 0, 0)
    track:SetPoint("RIGHT", 0, 0)
    track:SetHeight(4)
    track:SetColorTexture(0.16, 0.17, 0.21, 1)
    local thumb = s:CreateTexture(nil, "OVERLAY")
    thumb:SetSize(8, 12)
    thumb:SetColorTexture(accent())
    s:SetThumbTexture(thumb)

    local updating = false
    local function show(v) value:SetText(string.format(format or "%.2f", v)) end
    s:SetScript("OnValueChanged", function(_, v)
        if updating then return end
        v = math.floor(v / step + 0.5) * step
        show(v)
        set(v)
    end)
    local function refresh()
        updating = true
        local v = get()
        s:SetValue(v)
        show(v)
        thumb:SetColorTexture(accent())
        updating = false
    end
    controls[#controls + 1] = refresh
    return row
end

local function button(parent, text, width, onClick)
    local b = box(parent, width or 110, 20)
    local t = label(b, text, 11)
    t:SetPoint("CENTER")
    t:SetJustifyH("CENTER")
    b.text = t
    b:SetScript("OnClick", onClick)
    b:SetScript("OnEnter", function() b.border:SetColor(accent()) end)
    b:SetScript("OnLeave", function() b.border:SetColor(0.28, 0.30, 0.36, 1) end)
    return b
end

-- A button that cycles through choices: { { value, text }, ... }
local function cycle(parent, text, choices, get, set)
    local row = CreateFrame("Frame", nil, parent)
    row:SetSize(250, 36)
    local title = label(row, text, 11)
    title:SetPoint("TOPLEFT", row, "TOPLEFT", 0, 0)
    local b = button(row, "", 250, nil)
    b:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 0, 0)
    local function list() return type(choices) == "function" and choices() or choices end
    local function refresh()
        local current = get()
        for _, choice in ipairs(list()) do
            if choice[1] == current then b.text:SetText(choice[2]) return end
        end
        b.text:SetText(tostring(current))
    end
    b:SetScript("OnClick", function()
        local options = list()
        local current, index = get(), 0
        for i, choice in ipairs(options) do
            if choice[1] == current then index = i break end
        end
        set(options[index % #options + 1][1])
        refresh()
    end)
    controls[#controls + 1] = refresh
    return row
end

local function edit(parent, text, get, set)
    local row = CreateFrame("Frame", nil, parent)
    row:SetSize(520, 38)
    local title = label(row, text, 11)
    title:SetPoint("TOPLEFT", row, "TOPLEFT", 0, 0)
    local holder = box(row, 430, 20)
    holder:SetPoint("BOTTOMLEFT", row, "BOTTOMLEFT", 0, 0)
    local e = CreateFrame("EditBox", nil, holder)
    e:SetPoint("TOPLEFT", 5, -2)
    e:SetPoint("BOTTOMRIGHT", -5, 2)
    e:SetAutoFocus(false)
    e:SetMaxLetters(200)
    UI.SetFont(e, 11, "")
    local function commit()
        set(e:GetText() or "")
        e:ClearFocus()
    end
    e:SetScript("OnEnterPressed", commit)
    e:SetScript("OnEscapePressed", function() e:ClearFocus() end)
    local ok = button(row, L.APPLY, 80, commit)
    ok:SetPoint("LEFT", holder, "RIGHT", 8, 0)
    controls[#controls + 1] = function()
        e:SetText(get() or "")
        if e.SetCursorPosition then e:SetCursorPosition(0) end
    end
    return row
end

-- Places controls in a column, top to bottom. Returns the next y.
local function column(parent, x, y, list, gap)
    for _, item in ipairs(list) do
        item:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
        y = y - item:GetHeight() - (gap or 8)
    end
    return y
end

---------------------------------------------------------------------------
-- Panels
---------------------------------------------------------------------------
local function buildGeneral(panel)
    local db = function() return ns.db end

    local build = label(panel, "", 12, 1, 0.82, 0.38)
    build:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, 0)
    controls[#controls + 1] = function()
        local b = ns.build
        local text = L.BUILD .. " : " .. (b and b.label or L.BUILD_NONE)
        if b then text = text .. "   (" .. L.FINISHER_AT .. " : " .. tostring(ns.FinisherAt()) .. ")" end
        build:SetText(text)
    end

    local lock = check(panel, L.LOCK, function() return db().locked end, function(v)
        db().locked = v
        ns.Fire("LOCK", v)
    end)
    local test = button(panel, L.TEST, 110, function() ns.Fire("TEST_TOGGLE") end)
    local resetPos = button(panel, L.RESET_POS, 160, function()
        db().x, db().y = ns.defaults.x, ns.defaults.y
        apply()
    end)
    local reset = button(panel, L.RESET, 160, function()
        ns.ResetSettings()
        apply()
        ns.Fire("OPTIONS_REFRESH")
    end)
    local resetLayout = button(panel, L.RESET_LAYOUT, 250, function()
        ns.ResetPlaces()
        apply()
    end)

    local left = {
        lock,
        slider(panel, L.SCALE, 0.5, 2.0, 0.05, function() return db().scale end, function(v) db().scale = v apply() end, "%.2f"),
        slider(panel, L.WIDTH, 160, 400, 2, function() return db().width end, function(v) db().width = v apply() end, "%d"),
        slider(panel, L.ALPHA_COMBAT, 0.2, 1, 0.05, function() return db().alphaCombat end, function(v) db().alphaCombat = v ns.Fire("VISIBILITY") end, "%.2f"),
        slider(panel, L.ALPHA_IDLE, 0, 1, 0.05, function() return db().alphaIdle end, function(v) db().alphaIdle = v ns.Fire("VISIBILITY") end, "%.2f"),
        check(panel, L.HIDE_MOUNTED, function() return db().hideMounted end, function(v) db().hideMounted = v ns.Fire("VISIBILITY") end),
    }
    column(panel, 0, -28, left, 10)

    local themes = function()
        local list = { { "auto", L.THEME_AUTO } }
        for _, key in ipairs(ns.THEME_ORDER) do list[#list + 1] = { key, ns.THEMES[key].label } end
        return list
    end
    local right = {
        cycle(panel, L.VISIBILITY, { { "always", L.VIS_ALWAYS }, { "target", L.VIS_TARGET }, { "combat", L.VIS_COMBAT } },
            function() return db().visibility end, function(v) db().visibility = v ns.Fire("VISIBILITY") end),
        cycle(panel, L.THEME, themes, function() return db().theme end, function(v) db().theme = v apply() ns.Fire("OPTIONS_REFRESH") end),
        cycle(panel, L.AURA_MODE, { { "auto", L.AURA_AUTO }, { "native", L.AURA_NATIVE }, { "model", L.AURA_MODEL } },
            function() return db().auraMode end, function(v) db().auraMode = v apply() end),
        cycle(panel, L.LANGUAGE, { { "auto", L.LANG_AUTO }, { "frFR", "Français" }, { "enUS", "English" } },
            function() return db().language end, function(v)
                db().language = v
                ns.ApplyLanguage()
                ns.Print("/reload")
            end),
    }
    local y = column(panel, 290, -28, right, 10)
    test:SetPoint("TOPLEFT", panel, "TOPLEFT", 290, y - 6)
    resetPos:SetPoint("TOPLEFT", panel, "TOPLEFT", 290, y - 34)
    reset:SetPoint("TOPLEFT", panel, "TOPLEFT", 290, y - 62)
    resetLayout:SetPoint("TOPLEFT", panel, "TOPLEFT", 290, y - 90)
end

local MODULE_ORDER = { "buffs", "tiles", "combo", "energy", "swing", "main", "util", "items", "castbar", "poisons" }
local SIZE_RANGE = {
    buffs = { 14, 40 }, tiles = { 20, 56 }, combo = { 6, 24 }, energy = { 8, 32 }, swing = { 3, 14 },
    main = { 20, 56 }, util = { 16, 48 }, items = { 16, 48 }, castbar = { 8, 24 },
}

local function buildModules(panel)
    local db = function() return ns.db end
    local left, right = {}, {}
    for _, key in ipairs(MODULE_ORDER) do
        left[#left + 1] = check(panel, L["MOD_" .. key], function() return db().modules[key] end, function(v)
            db().modules[key] = v
            apply()
        end)
        local range = SIZE_RANGE[key]
        if range then
            right[#right + 1] = slider(panel, L.SIZE .. " - " .. L["MOD_" .. key], range[1], range[2], 1,
                function() return db().sizes[key] end, function(v) db().sizes[key] = v apply() end, "%d")
        end
    end
    local extras = {
        { "energyText", L.ENERGY_TEXT }, { "energyTicks", L.ENERGY_TICKS }, { "energyCapGlow", L.ENERGY_CAP },
        { "swingOffhand", L.SWING_OH }, { "countdownNumbers", L.COUNTDOWN }, { "showKeybinds", L.KEYBINDS },
    }
    for _, entry in ipairs(extras) do
        left[#left + 1] = check(panel, entry[2], function() return db()[entry[1]] end, function(v)
            db()[entry[1]] = v
            apply()
        end)
    end
    for _, row in ipairs(left) do row:SetSize(280, 18) end
    column(panel, 0, 0, left, 7)
    for _, row in ipairs(right) do row:SetSize(240, 32) end
    column(panel, 300, 0, right, 6)
end

local function spellName(id)
    local name
    if C_Spell and C_Spell.GetSpellName then name = ns.Plain(ns.Call(C_Spell.GetSpellName, id)) end
    return name or ("#" .. tostring(id))
end

-- Rebuilt each time the window opens: the list follows the known spells.
local function fillSpells(panel)
    for _, row in ipairs(spellRows) do row:Hide() end
    local used = 0
    local function nextRow(text, get, set, autoValue)
        used = used + 1
        local row = spellRows[used]
        if not row then
            local holder = { get = get, set = set, auto = autoValue }
            row = check(panel, text, function() return holder.get() end, function(v) holder.set(v) end,
                function() return holder.auto() end)
            row.holder = holder
            row:SetSize(136, 16)
            spellRows[used] = row
        end
        row.holder.get, row.holder.set, row.holder.auto = get, set, autoValue
        row.text:SetText(text)
        row:Show()
        row.Refresh()
        return row
    end
    local function header(text, x, y)
        local key = "header" .. x
        local fs = panel[key]
        if not fs then
            fs = label(panel, text, 11, 1, 0.82, 0.38)
            panel[key] = fs
        end
        fs:SetText(text)
        fs:ClearAllPoints()
        fs:SetPoint("TOPLEFT", panel, "TOPLEFT", x, y)
    end

    local groups = {
        { title = L.ROW_main, row = "main", x = 0 },
        { title = L.ROW_util, row = "util", x = 141 },
        { title = L.ROW_opener, row = "opener", x = 282 },
    }
    local lowest = 0
    for _, group in ipairs(groups) do
        header(group.title, group.x, -22)
        local list = {}
        for key, def in pairs(ns.SPELLS) do
            if def.row == group.row and ns.KnownSpell(key) then list[#list + 1] = def end
        end
        table.sort(list, function(a, b) return a.order < b.order end)
        local y = -40
        for _, def in ipairs(list) do
            local key = def.key
            local row = nextRow(spellName(ns.KnownSpell(key)),
                function() return ns.BuildDB().spells[key] end,
                function(v) ns.BuildDB().spells[key] = v apply() end,
                function()
                    if def.show == "known" then return true end
                    if type(def.show) == "function" then return def.show(ns.talents, ns.build) end
                    return false
                end)
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", panel, "TOPLEFT", group.x, y)
            y = y - 17
        end
        if y < lowest then lowest = y end
    end

    -- Items: trinkets worn, consumables, extra items. Shown unless unticked;
    -- the potion / healthstone / bandage kinds are listed even when none is
    -- carried, the others only while they are there.
    header(L.ROW_items, 423, -22)
    local items, listed = {}, {}
    for key, item in pairs(ns.items) do
        items[#items + 1] = { key = key, order = item.order, itemID = item.itemID, label = item.def and item.def.label }
        listed[key] = true
    end
    for _, def in ipairs(ns.CONSUMABLES) do
        if def.label and not listed[def.key] then
            items[#items + 1] = { key = def.key, order = def.order, label = def.label }
        end
    end
    table.sort(items, function(a, b)
        if a.order ~= b.order then return a.order < b.order end
        return a.key < b.key
    end)
    local iy = -40
    for _, entry in ipairs(items) do
        local key = entry.key
        local text = entry.label and L[entry.label]
        if not text and C_Item and C_Item.GetItemNameByID then
            text = ns.Plain(ns.Call(C_Item.GetItemNameByID, entry.itemID))
        end
        local row = nextRow(text or ("#" .. tostring(entry.itemID)),
            function() return ns.BuildDB().spells[key] end,
            function(v) ns.BuildDB().spells[key] = v apply() end,
            function() return true end)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", panel, "TOPLEFT", 423, iy)
        iy = iy - 17
    end
    if iy < lowest then lowest = iy end

    -- Maintenance tiles under the opener column
    local y = -40 - 17 * 5
    header(L.ROW_tiles, 282.5, y)
    y = y - 18
    for _, key in ipairs(ns.TILE_ORDER) do
        local def = ns.AURAS[key]
        local possible = (not def.talent or (ns.talents[def.talent] or 0) > 0) and (not def.cast or ns.KnownSpell(def.cast))
        if possible then
            local id = def.icon or def.ids[#def.ids]
            if def.cast and ns.KnownSpell(def.cast) and not def.icon then id = ns.KnownSpell(def.cast) end
            local row = nextRow(spellName(id),
                function() return ns.BuildDB().tiles[key] end,
                function(v) ns.BuildDB().tiles[key] = v apply() end,
                function()
                    local rule = ns.build and ns.build.tiles[key]
                    if rule == true then return true end
                    if type(rule) == "string" and ns.TILE_RULES[rule] then return ns.TILE_RULES[rule](ns.talents) end
                    return false
                end)
            row:ClearAllPoints()
            row:SetPoint("TOPLEFT", panel, "TOPLEFT", 282, y)
            y = y - 17
        end
    end
    if y < lowest then lowest = y end
    return lowest
end

local function buildSpells(panel)
    local help = label(panel, L.SPELLS_HELP, 10, 0.65, 0.67, 0.72)
    help:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, 0)
    help:SetWidth(540)
    local buffs = edit(panel, L.CUSTOM_BUFFS, function() return ns.db.customBuffs end, function(v) ns.db.customBuffs = v apply() end)
    local spells = edit(panel, L.CUSTOM_SPELLS, function() return ns.db.customSpells end, function(v) ns.db.customSpells = v apply() end)
    local items = edit(panel, L.CUSTOM_ITEMS, function() return ns.db.customItems end, function(v) ns.db.customItems = v apply() end)
    buffs:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", 0, 84)
    spells:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", 0, 42)
    items:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", 0, 0)
    controls[#controls + 1] = function()
        if panel:IsShown() then fillSpells(panel) end
    end
    panel:SetScript("OnShow", function() fillSpells(panel) end)
end

local function buildAlerts(panel)
    local db = function() return ns.db end
    local list = {}
    for _, key in ipairs({ "finisher", "shank", "expiring", "missing", "interrupt", "riposte", "garroteWindow" }) do
        list[#list + 1] = check(panel, L["GLOW_" .. key], function() return db().glow[key] end, function(v)
            db().glow[key] = v
            apply()
        end)
    end
    for _, key in ipairs({ "interrupt", "finisher" }) do
        list[#list + 1] = check(panel, L["SOUND_" .. key], function() return db().sound[key] end, function(v)
            db().sound[key] = v
        end)
    end
    for _, row in ipairs(list) do row:SetSize(540, 18) end
    local y = column(panel, 0, 0, list, 9)
    local threshold = cycle(panel, L.FINISHER_AT,
        { { 0, L.FINISHER_AUTO }, { 3, "3" }, { 4, "4" }, { 5, "5" } },
        function() return db().finisherAt end, function(v) db().finisherAt = v apply() ns.Fire("OPTIONS_REFRESH") end)
    threshold:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, y - 8)

    local colors = function()
        local list = {}
        for _, key in ipairs(UI.HIGHLIGHT_ORDER) do list[#list + 1] = { key, L["COLOR_" .. key] } end
        return list
    end
    local color = cycle(panel, L.GLOW_COLOR, colors, function() return db().glowColor end, function(v)
        db().glowColor = v
        apply()
    end)
    color:SetPoint("TOPLEFT", panel, "TOPLEFT", 280, y - 8)
    local size = slider(panel, L.GLOW_SIZE, 0.5, 2.5, 0.1, function() return db().glowSize end, function(v)
        db().glowSize = v
        apply()
    end, "%.1f")
    size:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, y - 56)
end

---------------------------------------------------------------------------
-- Layout tab: the HUD's rows drawn as strips of icons. Two clicks move an
-- icon: the icon to move, then the icon it goes in front of (or "+").
---------------------------------------------------------------------------
local arrange = { buttons = {}, headers = {}, modes = {}, steppers = {}, selected = nil, bad = false }
local STRIPS = { "tiles", "main", "util", "opener", "items", "free" }
local STRIP_SIZE, STRIP_GAP = 28, 4

local function fillArrange() end     -- defined below

local ROW_MODES = { "stack", "row", "column" }

-- Button on a spell row's strip: where the row goes (in the HUD, detached
-- row, detached column). Each click moves to the next choice.
local function modeButton(panel, rowName)
    local b = arrange.modes[rowName]
    if b then return b end
    b = button(panel, "", 196, function()
        local layout = ns.RowLayout(rowName)
        local index = 1
        for i, mode in ipairs(ROW_MODES) do
            if mode == layout.mode then index = i break end
        end
        layout.mode = ROW_MODES[index % #ROW_MODES + 1]
        apply()
        fillArrange()
    end)
    b:SetHeight(16)
    arrange.modes[rowName] = b
    return b
end

-- "-  4 per line  +": icons per line (or per column) of a spell row.
local MAX_PER_LINE = 20
local function perLineText(rowName)
    local layout = ns.RowLayout(rowName)
    local n = tonumber(layout.perLine) or 0
    if n <= 0 then return L.PER_LINE_AUTO end
    return string.format(layout.mode == "column" and L.PER_COLUMN or L.PER_LINE, n)
end
local function perLineStepper(panel, rowName)
    local s = arrange.steppers[rowName]
    if s then return s end
    s = CreateFrame("Frame", nil, panel)
    s:SetSize(140, 16)
    local function step(delta)
        local layout = ns.RowLayout(rowName)
        local n = (tonumber(layout.perLine) or 0) + delta
        layout.perLine = math.max(0, math.min(MAX_PER_LINE, n))
        s.text:SetText(perLineText(rowName))
        apply()
    end
    local minus = button(s, "-", 18, function() step(-1) end)
    minus:SetHeight(16)
    minus:SetPoint("LEFT", s, "LEFT", 0, 0)
    local plus = button(s, "+", 18, function() step(1) end)
    plus:SetHeight(16)
    plus:SetPoint("RIGHT", s, "RIGHT", 0, 0)
    local text = label(s, "", 10, 0.85, 0.87, 0.9)
    text:SetPoint("LEFT", minus, "RIGHT", 2, 0)
    text:SetPoint("RIGHT", plus, "LEFT", -2, 0)
    text:SetJustifyH("CENTER")
    s.text = text
    arrange.steppers[rowName] = s
    return s
end

local function arrangeClick(b)
    local Edit = ns.Edit
    local selected = arrange.selected
    arrange.bad = false
    if b.item then
        if not selected or b.rowName == "free" then
            arrange.selected = b.item
        elseif selected.itemID == b.item.itemID then
            arrange.selected = nil
        elseif Edit.MoveTo(selected.itemID, selected.extra, b.rowName, b.item.itemID) then
            arrange.selected = nil
            apply()
        else
            arrange.bad = true
        end
    elseif selected then
        -- "+": at the end of that row
        if Edit.MoveTo(selected.itemID, selected.extra, b.rowName, nil) then
            arrange.selected = nil
            apply()
        else
            arrange.bad = true
        end
    end
    fillArrange()
end

local function arrangeButton(panel, index)
    local b = arrange.buttons[index]
    if b then return b end
    b = CreateFrame("Button", nil, panel)
    b:SetSize(STRIP_SIZE, STRIP_SIZE)
    local back = b:CreateTexture(nil, "BACKGROUND")
    back:SetAllPoints()
    back:SetColorTexture(0.06, 0.07, 0.09, 1)
    local icon = b:CreateTexture(nil, "ARTWORK")
    icon:SetPoint("TOPLEFT", 1, -1)
    icon:SetPoint("BOTTOMRIGHT", -1, 1)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    b.icon = icon
    b.border = UI.Border(b, 0.28, 0.30, 0.36, 1)
    local plus = label(b, "+", 16, 0.6, 1, 0.75)
    plus:SetPoint("CENTER", b, "CENTER", 0, 0)
    plus:SetJustifyH("CENTER")
    b.plus = plus
    b:SetScript("OnClick", arrangeClick)
    b:SetScript("OnEnter", function(self)
        if GameTooltip and self.item and self.item.item then
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            local item, shown = self.item.item, nil
            if item.slot then
                shown = pcall(GameTooltip.SetInventoryItem, GameTooltip, "player", item.slot)
            else
                shown = pcall(GameTooltip.SetItemByID, GameTooltip, item.itemID)
            end
            if shown then GameTooltip:Show() end
        elseif GameTooltip and self.item and self.item.spellID then
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            if pcall(GameTooltip.SetSpellByID, GameTooltip, self.item.spellID) then GameTooltip:Show() end
        end
    end)
    b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    arrange.buttons[index] = b
    return b
end

fillArrange = function()
    local panel = arrange.panel
    local Edit = ns.Edit
    if not panel or not Edit or not ns.modules.main or not ns.modules.main.sets then return end
    for _, b in ipairs(arrange.buttons) do b:Hide() end
    local selected = arrange.selected
    local titles = { tiles = L.ROW_tiles, main = L.ROW_main, util = L.ROW_util, opener = L.ROW_opener,
        items = L.ROW_items, free = L.ROW_free }
    local perLine = math.max(1, math.floor((560 + STRIP_GAP) / (STRIP_SIZE + STRIP_GAP)))
    local used, y = 0, -46
    local stillThere = false
    for _, rowName in ipairs(STRIPS) do
        local items = Edit.RowItems(rowName)
        local header = arrange.headers[rowName]
        if not header then
            header = label(panel, "", 11, 1, 0.82, 0.38)
            arrange.headers[rowName] = header
        end
        if rowName == "free" and #items == 0 then
            header:Hide()
        else
            header:SetText(titles[rowName])
            header:ClearAllPoints()
            header:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, y)
            header:Show()
            if rowName == "main" or rowName == "util" or rowName == "items" then
                local mode = modeButton(panel, rowName)
                mode.text:SetText(L["ROW_MODE_" .. (ns.RowLayout(rowName).mode or "stack")])
                mode:ClearAllPoints()
                mode:SetPoint("TOPRIGHT", panel, "TOPLEFT", 556, y + 2)
                mode:Show()
                local stepper = perLineStepper(panel, rowName)
                stepper.text:SetText(perLineText(rowName))
                stepper:ClearAllPoints()
                stepper:SetPoint("TOPRIGHT", panel, "TOPLEFT", 352, y + 2)
                stepper:Show()
            end
            y = y - 16
            local count = 0
            local function put(b)
                local column, line = count % perLine, math.floor(count / perLine)
                b:ClearAllPoints()
                b:SetPoint("TOPLEFT", panel, "TOPLEFT", column * (STRIP_SIZE + STRIP_GAP), y - line * (STRIP_SIZE + STRIP_GAP))
                b:Show()
                count = count + 1
            end
            for _, item in ipairs(items) do
                used = used + 1
                local b = arrangeButton(panel, used)
                b.item = { itemID = item.itemID, extra = item.extra, spellID = item.spellID, item = item.item }
                b.rowName = rowName
                local texture = item.iconTexture
                    or (item.spellID and C_Spell and C_Spell.GetSpellTexture and ns.Call(C_Spell.GetSpellTexture, item.spellID))
                if not (ns.Present(texture) and pcall(b.icon.SetTexture, b.icon, texture)) then
                    b.icon:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
                end
                b.icon:Show()
                b.plus:Hide()
                local isSelected = selected ~= nil and selected.itemID == item.itemID
                if isSelected then
                    stillThere = true
                    b.border:SetColor(1, 0.82, 0.25, 1)
                    b.icon:SetVertexColor(1, 1, 1)
                else
                    b.border:SetColor(0.28, 0.30, 0.36, 1)
                    b.icon:SetVertexColor(selected and 0.78 or 1, selected and 0.78 or 1, selected and 0.78 or 1)
                end
                put(b)
            end
            if rowName ~= "free" then
                used = used + 1
                local b = arrangeButton(panel, used)
                b.item, b.rowName = nil, rowName
                b.icon:Hide()
                b.plus:Show()
                if selected then
                    b.border:SetColor(0.3, 1, 0.6, 1)
                    b.plus:SetTextColor(0.6, 1, 0.75)
                else
                    b.border:SetColor(0.20, 0.22, 0.27, 1)
                    b.plus:SetTextColor(0.35, 0.38, 0.44)
                end
                put(b)
            end
            local lines = math.max(1, math.ceil(count / perLine))
            y = y - lines * (STRIP_SIZE + STRIP_GAP) - 6
        end
    end
    -- The selected item may have gone (spell hidden, build changed).
    if selected and not stillThere then arrange.selected = nil end
    if arrange.bad then
        arrange.status:SetText(L.ARRANGE_BAD)
        arrange.status:SetTextColor(1, 0.4, 0.35)
    elseif arrange.selected then
        arrange.status:SetText(L.ARRANGE_STEP2)
        arrange.status:SetTextColor(1, 0.82, 0.25)
    else
        arrange.status:SetText(L.ARRANGE_STEP1)
        arrange.status:SetTextColor(0.9, 0.9, 0.92)
    end
end

local function buildArrange(panel)
    arrange.panel = panel
    local intro = label(panel, L.ARRANGE_INTRO, 10, 0.65, 0.67, 0.72)
    intro:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, 0)
    intro:SetWidth(556)
    local status = label(panel, "", 12)
    status:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, -18)
    status:SetWidth(556)
    arrange.status = status

    local mouse = button(panel, L.ARRANGE_MOUSE, 250, function()
        ns.db.locked = false
        ns.Fire("LOCK", false)
        if window then window:Hide() end
    end)
    mouse:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", 0, 0)
    local reset = button(panel, L.RESET_LAYOUT, 250, function()
        arrange.selected = nil
        ns.ResetPlaces()
        apply()
    end)
    reset:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", 262, 0)

    controls[#controls + 1] = function()
        if panel:IsShown() then fillArrange() end
    end
    panel:SetScript("OnShow", fillArrange)
end

---------------------------------------------------------------------------
-- Window
---------------------------------------------------------------------------
local function selectTab(index)
    for i, panel in ipairs(panels) do
        panel:SetShown(i == index)
        local r, g, b = 0.28, 0.30, 0.36
        if i == index then r, g, b = accent() end
        tabs[i].border:SetColor(r, g, b, 1)
    end
end

local function refreshAll()
    if not window or not window:IsShown() then return end
    for i = 1, #controls do
        local ok = pcall(controls[i])
        if not ok then controls[i] = function() end end
    end
end

local function createWindow()
    window = CreateFrame("Frame", "SurinOptions", UIParent)
    window:SetSize(600, 560)
    window:SetPoint("CENTER", UIParent, "CENTER", 0, 60)
    window:SetFrameStrata("DIALOG")
    window:SetMovable(true)
    window:EnableMouse(true)
    window:RegisterForDrag("LeftButton")
    window:SetClampedToScreen(true)
    window:SetScript("OnDragStart", window.StartMoving)
    window:SetScript("OnDragStop", window.StopMovingOrSizing)
    local back = window:CreateTexture(nil, "BACKGROUND")
    back:SetAllPoints()
    back:SetColorTexture(0.045, 0.05, 0.065, 0.97)
    UI.Border(window, 0, 0, 0, 1)
    UI.Shadow(window, 10, 0.7)
    if type(UISpecialFrames) == "table" then table.insert(UISpecialFrames, "SurinOptions") end

    local title = label(window, L.TITLE, 14, 0.49, 0.83, 0.63)
    title:SetPoint("TOPLEFT", window, "TOPLEFT", 16, -14)
    local version = label(window, "v" .. ns.version, 10, 0.5, 0.52, 0.56)
    version:SetPoint("LEFT", title, "RIGHT", 8, -1)
    local close = button(window, "X", 22, function() window:Hide() end)
    close:SetPoint("TOPRIGHT", window, "TOPRIGHT", -10, -10)

    local names = { L.TAB_GENERAL, L.TAB_ARRANGE, L.TAB_SPELLS, L.TAB_MODULES, L.TAB_ALERTS }
    local builders = { buildGeneral, buildArrange, buildSpells, buildModules, buildAlerts }
    for i, name in ipairs(names) do
        local tab = button(window, name, 108, function() selectTab(i) refreshAll() end)
        tab:SetPoint("TOPLEFT", window, "TOPLEFT", 16 + (i - 1) * 114, -42)
        tabs[i] = tab
        local panel = CreateFrame("Frame", nil, window)
        panel:SetPoint("TOPLEFT", window, "TOPLEFT", 20, -78)
        panel:SetPoint("BOTTOMRIGHT", window, "BOTTOMRIGHT", -20, 18)
        panels[i] = panel
        builders[i](panel)
    end
    selectTab(1)
    window:SetScript("OnShow", refreshAll)
    window:Hide()
end

ns.Listen("OPTIONS", function(tabIndex)
    if not window then createWindow() end
    if tabIndex then
        -- Straight to a tab (/surin layout)
        window:Show()
        selectTab(tabIndex)
        refreshAll()
    elseif window:IsShown() then
        window:Hide()
    else
        window:Show()
        refreshAll()
    end
end)
ns.Listen("OPTIONS_REFRESH", refreshAll)
ns.Listen("LAYOUT_DONE", refreshAll)
