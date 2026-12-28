-- Surin: options window (/surin), built on first use.
--   My HUD       a drawing of the HUD on the left (Preview.lua); clicking a
--                part opens everything about it on the right: shown or not,
--                size, place, icons and their order, alerts
--   Appearance   size, opacity and colours of the whole HUD
--   Advanced     what few players need: ids to track, tools, resets
--   Share        all the settings as a text to copy, or to paste
--   Welcome      three ready-made models; opens by itself once, the first
--                time a character runs Surin
-- Controls come from Controls.lua. Changes show in the HUD at once, or at
-- the end of the fight.
local _, ns = ...

local UI = ns.UI
local L = ns.L
local C = ns.Controls
local COLORS = C.COLORS
local Preview = ns.Preview

local WIDTH, HEIGHT = 960, 720           -- every page of "My HUD" fits without scrolling (tests/pages.lua)
local HEAD = 50
local STAGE = 372                       -- width of the preview side
local SIDE = WIDTH - STAGE - 28 - 34    -- width of the settings side
local SIDE_HEIGHT = HEIGHT - HEAD - 36
local EDGE = 3                          -- room for outlines at the edges of the scrolling area

local window
local pages = {}                        -- page name -> { frame, page = controls }
local preview, stage

-- What the window is showing. Not saved.
local shown = {
    page = "hud",                       -- "hud" | "look" | "more" | "share" | "welcome"
    part = "main",                      -- part of the HUD whose settings are open
    state = "combat",                   -- state drawn in the preview
    back = nil,                         -- the one chosen by the player, while a part asks for another
    order = false,                      -- sorting icons instead of choosing them
    picked = nil,                       -- { itemID, extra }: the icon being moved
    bad = false,                        -- the last place clicked was refused
    adding = nil,                       -- row for which an ability is being chosen ("+")
    magnify = 1,                        -- zoom of the preview
    moving = false,                     -- closed by "Move with the mouse": back once done
    trying = false,                     -- closed by "Try the real HUD": back at the end
}
local MAX_MAGNIFY = 3

---------------------------------------------------------------------------
-- Refresh: once per frame at most, whatever the number of changes.
---------------------------------------------------------------------------
local dirty = false
local refreshNow

local function touch()
    dirty = true
end

local function apply()
    ns.RequestRebuild()
    touch()
end

local function setter(tbl, key)
    return function(v)
        tbl()[key] = v
        apply()
    end
end
local function getter(tbl, key)
    return function() return tbl()[key] end
end
local function db() return ns.db end
local function modules() return ns.db.modules end
local function sizes() return ns.db.sizes end
local function glow() return ns.db.glow end
local function sound() return ns.db.sound end

local function heading(parent, key)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(SIDE, 18)
    local text = C.Label(f, 14, COLORS.text, key)
    text:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 0, 0)
    return f
end

-- A line of small grey text that wraps.
local function note(parent, width, key)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(width, 16)
    local text = C.Label(f, 11, COLORS.soft, key)
    text:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
    text:SetWidth(width)
    text:SetSpacing(2)
    f.text = text
    f.Fit = function() return C.TextHeight(text, 11, width) + 2 end
    return f
end

---------------------------------------------------------------------------
-- The icons of a row: which ones exist, which ones are shown
---------------------------------------------------------------------------
local ICON_PARTS = { tiles = true, main = true, util = true, items = true, free = true }

local function autoShown(def)
    if def.show == "known" then return true end
    if type(def.show) == "function" then return def.show(ns.talents, ns.build) and true or false end
    return false
end
local function autoTile(key)
    local rule = ns.build and ns.build.tiles[key]
    if rule == true then return true end
    if type(rule) == "string" and ns.TILE_RULES[rule] then return ns.TILE_RULES[rule](ns.talents) and true or false end
    return false
end

-- Everything that can be shown in a row ("tiles", "main", "util", "opener",
-- "items"). entry.store[entry.key]: the player's choice (nil = automatic);
-- entry.auto: what automatic gives; entry.row: the row it is in without a choice.
local function candidates(rowName)
    local list = {}
    local build = ns.BuildDB()
    local function add(entry)
        local place = ns.GetPlace(entry.itemID)
        entry.order = (place and place.order) or entry.order
        local choice = entry.store[entry.key]
        if choice == nil then entry.shown = entry.auto else entry.shown = choice and true or false end
        list[#list + 1] = entry
    end
    -- Where it is now; an icon placed freely stays listed in its own row.
    local function home(itemID, default)
        local place = ns.GetPlace(itemID)
        local row = place and place.row
        if row == nil or row == "free" then return default end
        return row
    end

    if rowName == "tiles" then
        for index, key in ipairs(ns.TILE_ORDER) do
            local def = ns.AURAS[key]
            local possible = (not def.talent or (ns.talents[def.talent] or 0) > 0) and (not def.cast or ns.KnownSpell(def.cast))
            if possible then
                local spellID = Preview.TileSpell(key)
                add({ itemID = "tile:" .. key, key = key, store = build.tiles, auto = autoTile(key), order = index, row = "tiles",
                    spellID = spellID, name = Preview.SpellName(spellID) })
            end
        end
    else
        for key, def in pairs(ns.SPELLS) do
            local id = ns.KnownSpell(key)
            if id and home(key, def.row) == rowName then
                add({ itemID = key, key = key, store = build.spells, auto = autoShown(def), order = def.order, row = def.row,
                    spellID = id, name = Preview.SpellName(id) })
            end
        end
        local function addItem(key, itemID, spellID, order, def, item)
            if home(key, "items") ~= rowName then return end
            local name = def and def.label and L[def.label]
            if not name and C_Item and C_Item.GetItemNameByID then name = ns.Plain(ns.Call(C_Item.GetItemNameByID, itemID)) end
            local texture = C_Item and C_Item.GetItemIconByID and ns.Plain(ns.Call(C_Item.GetItemIconByID, itemID))
            add({ itemID = key, key = key, store = build.spells, auto = not (def and def.show == "off"), order = order, spellID = spellID,
                row = "items", name = name, texture = texture, item = item, missing = item == nil })
        end
        for key, item in pairs(ns.items) do
            addItem(key, item.itemID, item.spellID, item.order, item.def, item)
        end
        -- The kinds with a name of their own are listed even when none is carried.
        for _, def in ipairs(ns.CONSUMABLES) do
            if def.label and not ns.items[def.key] then addItem(def.key, def.ids[1], nil, def.order, def, nil) end
        end
        for index, id in ipairs(ns.ParseIDs(ns.db.customSpells)) do
            local itemID = "custom" .. id
            if ns.SPELL_BY_ID[id] == nil and home(itemID, "util") == rowName then
                add({ itemID = itemID, key = itemID, store = build.spells, auto = true, order = 100 + index, row = "util",
                    spellID = id, name = Preview.SpellName(id) })
            end
        end
    end
    table.sort(list, function(a, b)
        if a.order ~= b.order then return a.order < b.order end
        return a.itemID < b.itemID
    end)
    return list
end

local function choose(entry, want)
    if want == entry.auto then
        entry.store[entry.key] = nil           -- same as automatic: stay automatic
    else
        entry.store[entry.key] = want
    end
end

-- Off the HUD: it waits behind the "+". One that came from another row, or was
-- dropped outside the rows, belongs to its first row again.
local function takeOut(entry)
    local place = ns.GetPlace(entry.itemID)
    if place and place.row and place.row ~= entry.row then ns.SetPlace(entry.itemID, nil) end
    choose(entry, false)
    apply()
end

---------------------------------------------------------------------------
-- Sorting: the icon to move, then the icon it goes in front of (or "+").
---------------------------------------------------------------------------
local function pick(rowName, item)
    local picked = shown.picked
    shown.bad = false
    if item and (not picked or rowName == "free") then
        shown.picked = { itemID = item.itemID, extra = item.extra }
    elseif item and picked.itemID == item.itemID then
        shown.picked = nil
    elseif picked then
        if ns.Edit.MoveTo(picked.itemID, picked.extra, rowName, item and item.itemID or nil) then
            shown.picked = nil
            apply()
        else
            shown.bad = true
        end
    end
    touch()
end

-- The row to bring an ability into, or nil: back to the settings of the part.
local function setAdding(rowName)
    shown.adding = rowName
    if pages.hud then pages.hud.scroll:ToTop() end
    touch()
end

local function setOrder(on)
    shown.order = on and true or false
    shown.picked, shown.bad = nil, false
    touch()
end

local function magnify(delta)
    if shown.page ~= "hud" then return end
    shown.magnify = math.max(1, math.min(MAX_MAGNIFY, shown.magnify + (delta > 0 and 0.5 or -0.5)))
    touch()
end

-- The state in which a part is there: the drawing goes to it while its settings
-- are open, then back to the one the player had chosen.
local SEEN_IN = { poisons = "rest", trinket = "rest", castbar = "combat", pvp = "combat" }
local function showState(key)
    if shown.back then shown.state, shown.back = shown.back, nil end
    local state = SEEN_IN[key]
    if state and state ~= shown.state then shown.state, shown.back = state, shown.state end
end
local function selectPart(key)
    if key == shown.part and shown.page == "hud" then
        if shown.adding then setAdding(nil) end
        return
    end
    showState(key)
    shown.adding = nil
    shown.part = key
    shown.page = "hud"
    if not ICON_PARTS[key] then setOrder(false) end
    if key == "free" then shown.order = true end
    if pages.hud then pages.hud.scroll:ToTop() end
    touch()
end

---------------------------------------------------------------------------
-- Block: the icons of a part
---------------------------------------------------------------------------
local COLUMNS = 8
local CELL, CELL_ICON, CELL_HEIGHT = SIDE / COLUMNS, 34, 64

-- A click takes the icon away and the next one slides under the mouse: the
-- second click of a double click must not take that one too.
local DOUBLE = 0.25
local lastClick = -1
local function cellClick(self)
    if shown.order and not self.action then return pick(self.rowName, self.entry) end
    local now = GetTime()
    if not self.entry or now - lastClick < DOUBLE then return end
    lastClick = now
    local act = self.action or takeOut
    act(self.entry)
end

-- The "x" of the icon under the mouse.
local function newCross(frame)
    local cross = CreateFrame("Frame", nil, frame)
    cross:SetSize(16, 16)
    cross:SetPoint("CENTER", frame, "TOPRIGHT", -2, -2)
    cross:SetFrameLevel(frame:GetFrameLevel() + 3)
    local rim, disc = C.Round(cross, 8, 0), C.Round(cross, 7, 1, -1.5)
    C.Fill(rim, COLORS.ground)
    disc:SetColor(0.80, 0.24, 0.20)
    -- Two strokes: a letter would sit higher or lower with each font.
    for _, way in ipairs({ 1, -1 }) do
        local stroke = cross:CreateLine(nil, "OVERLAY")
        stroke:SetThickness(1.8)
        stroke:SetColorTexture(1, 1, 1, 1)
        stroke:SetStartPoint("CENTER", cross, -2.8, 2.8 * way)
        stroke:SetEndPoint("CENTER", cross, 2.8, -2.8 * way)
    end
    cross:Hide()
    return cross
end

local function cellEnter(self)
    self.over = true
    local entry = self.entry
    if not entry then return end
    local line = shown.order and L.TIP_ORDER or L.TIP_HIDE
    if self.action then line = L.TIP_ADD end
    if entry.missing and not shown.order then line = L.TIP_NONE_CARRIED .. " " .. line end
    if self.action then
        self.ring:SetColor(C.Accent())
        self.ring:SetShown(true)
    end
    self.cross:SetShown(not self.action and not shown.order)
    Preview.ItemTip(self, entry, line)
end

local function cellLeave(self)
    self.over = false
    if self.action then self.ring:SetShown(false) end
    self.cross:Hide()
    C.HideTip()
end

-- The page was painted again: the cell under the mouse may hold another icon, or
-- nothing any more.
local function followMouse(cells, used)
    for i, cell in ipairs(cells) do
        if cell.over then
            cellLeave(cell)
            if i <= used and cell:IsShown() then cellEnter(cell) end
        end
    end
end

local function newCell(parent, width, size)
    width, size = width or CELL, size or CELL_ICON
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(width, CELL_HEIGHT)
    local frame = CreateFrame("Frame", nil, b)
    frame:SetSize(size, size)
    frame:SetPoint("TOP", b, "TOP", 0, -2)
    b.back = frame:CreateTexture(nil, "BACKGROUND")
    b.back:SetAllPoints()
    b.back:SetColorTexture(COLORS.card[1], COLORS.card[2], COLORS.card[3], 1)
    b.icon = frame:CreateTexture(nil, "ARTWORK")
    b.icon:SetPoint("TOPLEFT", frame, "TOPLEFT", 1, -1)
    b.icon:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -1, 1)
    b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    b.border = UI.Border(frame, 0, 0, 0, 1)
    b.ring = UI.Border(frame, 1, 1, 1, 1, "OVERLAY", -1)
    b.plus = C.Label(frame, 20, COLORS.soft)
    b.plus:SetPoint("CENTER", frame, "CENTER", 0, 1)
    b.plus:SetText("+")
    b.name = C.Label(b, 10, COLORS.text)
    b.name:SetPoint("TOP", frame, "BOTTOM", 0, -4)
    b.name:SetWidth(width < CELL and width or width - 4)
    b.name:SetJustifyH("CENTER")
    ns.Method(b.name, "SetMaxLines", width < CELL and 3 or 2)
    b.cross = newCross(frame)
    b:SetScript("OnClick", cellClick)
    b:SetScript("OnEnter", cellEnter)
    b:SetScript("OnLeave", cellLeave)
    return b
end

-- The "+" at the end of the icons of a row: opens the choice of an ability to
-- add there. The size of an icon, in the colour of the theme.
local function newAdder(parent)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(CELL, CELL_HEIGHT)
    local frame = CreateFrame("Frame", nil, b)
    frame:SetSize(CELL_ICON, CELL_ICON)
    frame:SetPoint("TOP", b, "TOP", 0, -2)
    local ring, back = C.Round(frame, 8, -2), C.Round(frame, 7, -1, -1.5)
    local bars = {}
    for i, size in ipairs({ { 14, 2.5 }, { 2.5, 14 } }) do
        bars[i] = frame:CreateTexture(nil, "ARTWORK")
        bars[i]:SetTexture(UI.WHITE)
        bars[i]:SetSize(size[1], size[2])
        bars[i]:SetPoint("CENTER", frame, "CENTER", 0, 0)
    end
    local name = C.Label(b, 10, COLORS.text, "ICONS_ADD")
    name:SetPoint("TOP", frame, "BOTTOM", 0, -4)
    name:SetWidth(CELL - 4)
    name:SetJustifyH("CENTER")
    b.name = name
    local over = false
    b.Refresh = function()
        local r, g, bl = C.Accent()
        local soft = over and 1 or 0.72
        ring:SetColor(r * soft, g * soft, bl * soft)
        if over then back:SetColor(r, g, bl) else C.Fill(back, COLORS.well) end
        for _, bar in ipairs(bars) do
            if over then bar:SetVertexColor(COLORS.dark[1], COLORS.dark[2], COLORS.dark[3]) else bar:SetVertexColor(r, g, bl) end
        end
        name:SetTextColor(r, g, bl)
    end
    b:SetScript("OnEnter", function(self) over = true b.Refresh() C.Tip(self, L.ICONS_ADD, L.TIP_ADD_OPEN) end)
    b:SetScript("OnLeave", function() over = false b.Refresh() C.HideTip() end)
    b:SetScript("OnClick", function(self) C.HideTip() setAdding(self.adds) end)
    return b
end

-- plain: something to choose from.
local function paintCell(cell, rowName, entry, plain)
    cell.rowName, cell.entry = rowName, entry
    local r, g, b = C.Accent()
    if not entry then
        -- "+": the end of the row
        local lit = shown.picked ~= nil
        cell.icon:Hide()
        cell.plus:Show()
        cell.plus:SetTextColor(lit and r or COLORS.track[1], lit and g or COLORS.track[2], lit and b or COLORS.track[3])
        cell.ring:SetShown(lit)
        cell.ring:SetColor(r, g, b, 1)
        cell.name:SetText("")
        cell:Show()
        return
    end
    cell.plus:Hide()
    local texture = Preview.ItemTexture(entry)
    if not (texture and pcall(cell.icon.SetTexture, cell.icon, texture)) then
        cell.icon:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
    end
    cell.icon:Show()
    cell.name:SetText(entry.name or ("#" .. tostring(entry.spellID or entry.itemID)))
    local lit, shade = not plain, 1
    if shown.order and not plain then
        lit = shown.picked ~= nil and shown.picked.itemID == entry.itemID
        shade = (shown.picked and not lit) and 0.7 or 1
        cell.ring:SetColor(1, 0.82, 0.25, 1)
    else
        cell.ring:SetColor(r * 0.8, g * 0.8, b * 0.8, 1)
    end
    cell.ring:SetShown(lit)
    cell.icon:SetVertexColor(shade, shade, shade)
    cell:Show()
end

local GROUPS = { tiles = { "tiles" }, main = { "main" }, util = { "util", "opener" }, items = { "items" }, free = { "free" } }

local function iconBlock(page, parent, partKey)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(SIDE, 60)
    local title = C.Label(f, 14, COLORS.text, "ICONS")
    title:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -6)
    if partKey ~= "free" then
        local mode = C.Segments(page, f, 190, { { false, "ICONS_CHOOSE" }, { true, "ICONS_ORDER" } },
            function() return shown.order end, setOrder)
        mode:SetPoint("TOPRIGHT", f, "TOPRIGHT", 0, 0)
        f.mode = mode
    end
    local help = C.Label(f, 11, COLORS.soft)
    help:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -34)
    local auto = C.Link(page, f, "ICONS_AUTO", function()
        for _, rowName in ipairs(GROUPS[partKey]) do
            for _, entry in ipairs(candidates(rowName)) do entry.store[entry.key] = nil end
        end
        apply()
    end)
    auto:SetPoint("TOPRIGHT", f, "TOPRIGHT", 0, -32)
    local cells, titles, adders = {}, {}, {}
    f.Refresh = function()
        local color = COLORS.soft
        local text = L.ICONS_HELP
        if shown.order then
            text = shown.bad and L.ORDER_BAD or (shown.picked and L.ORDER_STEP2 or L.ORDER_STEP1)
            color = (shown.bad or shown.picked) and COLORS.warn or COLORS.text
        end
        help:SetText(text)
        help:SetWidth(shown.order and SIDE or SIDE - auto:GetWidth() - 12)
        help:SetTextColor(color[1], color[2], color[3])
        for _, cell in ipairs(cells) do cell:Hide() end
        local used, y, chosen = 0, -34 - math.max(16, C.TextHeight(help, 11, SIDE) + 4), false
        local groups = GROUPS[partKey]
        for g, rowName in ipairs(groups) do
            local list, hidden = {}, 0
            if shown.order then
                for _, item in ipairs(ns.Edit.RowItems(rowName)) do
                    list[#list + 1] = { itemID = item.itemID, extra = item.extra, spellID = item.spellID, item = item.item,
                        texture = item.iconTexture, name = item.item and C_Item and C_Item.GetItemNameByID
                            and ns.Plain(ns.Call(C_Item.GetItemNameByID, item.item.itemID)) or Preview.SpellName(item.spellID) }
                end
            else
                for _, entry in ipairs(candidates(rowName)) do
                    if entry.store[entry.key] ~= nil then chosen = true end
                    if entry.shown then list[#list + 1] = entry else hidden = hidden + 1 end
                end
            end
            if g > 1 then
                titles[g] = titles[g] or C.Label(f, 11, COLORS.soft)
                titles[g]:SetText(L["GROUP_" .. rowName])
                titles[g]:ClearAllPoints()
                titles[g]:SetPoint("TOPLEFT", f, "TOPLEFT", 0, y - 2)
                titles[g]:Show()
                y = y - 20
            end
            local count, tallest = #list, 0
            if shown.order and rowName ~= "free" then count = count + 1 end      -- "+"
            for i = 1, count do
                used = used + 1
                local cell = cells[used] or newCell(f)
                cells[used] = cell
                local column, line = (i - 1) % COLUMNS, math.floor((i - 1) / COLUMNS)
                cell:ClearAllPoints()
                cell:SetPoint("TOPLEFT", f, "TOPLEFT", column * CELL, y - line * CELL_HEIGHT)
                paintCell(cell, rowName, list[i])
                -- The last line is only as high as its names.
                if i == 1 or column == 0 then tallest = 0 end
                tallest = math.max(tallest, C.TextHeight(cell.name, 10, CELL - 4))
            end
            -- Effects never come from another row: a "+" only when one is off.
            if not shown.order and rowName ~= "free" and (rowName ~= "tiles" or hidden > 0) then
                adders[g] = adders[g] or newAdder(f)
                local column, line = count % COLUMNS, math.floor(count / COLUMNS)
                adders[g]:ClearAllPoints()
                adders[g]:SetPoint("TOPLEFT", f, "TOPLEFT", column * CELL, y - line * CELL_HEIGHT)
                adders[g].adds = rowName
                adders[g].Refresh()
                adders[g]:Show()
                if column == 0 then tallest = 12 end
                count = count + 1
            elseif adders[g] then
                adders[g]:Hide()
            end
            y = y - math.ceil(count / COLUMNS) * CELL_HEIGHT
            if count > 0 then y = y + math.max(0, CELL_HEIGHT - CELL_ICON - 12 - tallest) end
        end
        if used == 0 and partKey == "free" then help:SetText(L.ICONS_NONE) end
        followMouse(cells, used)
        auto:SetShown(chosen)
        f:SetHeight(-y)
    end
    page:Add(f.Refresh)
    return f
end

---------------------------------------------------------------------------
-- The page behind "+": what is not on the HUD (this row's own first), what is in
-- the other rows, then the rest of the spellbook. A click adds it: one that
-- belongs to this row takes its place again, any other goes to the end.
---------------------------------------------------------------------------
local SOURCES = { "main", "util", "opener", "items" }
local WIDE = 9                               -- icons on a line: nothing to scroll
local WIDE_CELL, WIDE_ICON = SIDE / WIDE, 30
local function rowTitle(rowName) return rowName == "opener" and L.GROUP_opener or L["PART_" .. rowName] end

local function bring(entry)
    if entry.fresh then
        local list = ns.ParseIDs(ns.db.customSpells)
        list[#list + 1] = entry.spellID
        ns.db.customSpells = table.concat(list, ", ")
        ns.BuildDB().spells[entry.itemID] = nil
    else
        choose(entry, true)
    end
    if entry.at ~= shown.adding then ns.Edit.MoveTo(entry.itemID, false, shown.adding, nil) end
    apply()
end

local function buildAdding(parent)
    local page = C.NewPage()
    local frame = CreateFrame("Frame", nil, parent)
    frame:SetPoint("TOPLEFT", parent, "TOPLEFT", EDGE, -EDGE)
    frame:SetSize(SIDE, 10)
    local column = C.NewColumn(frame, 0)
    local head = CreateFrame("Frame", nil, frame)
    head:SetSize(SIDE, 40)
    local title = C.Label(head, 18, COLORS.text)
    title:SetPoint("TOPLEFT", head, "TOPLEFT", 0, 0)
    local about = C.Label(head, 12, COLORS.soft)
    about:SetPoint("TOPLEFT", head, "TOPLEFT", 0, -24)
    about:SetWidth(SIDE - 120)
    local done = C.Button(head, 100, 28, "ADD_DONE", "main", function() setAdding(nil) end)
    done:SetPoint("TOPRIGHT", head, "TOPRIGHT", 0, 0)
    done.closes = true
    column:Add(head, 0, function() return 24 + C.TextHeight(about, 12, SIDE - 120) + 2 end)

    local body = CreateFrame("Frame", nil, frame)
    body:SetSize(SIDE, 10)
    local cells, titles = {}, {}
    page:Add(function()
        done.Refresh()
        title:SetText(string.format(L.ADD_TITLE, rowTitle(shown.adding or "main")))
        about:SetText(shown.adding == "tiles" and L.ADD_HELP_TILES or L.ADD_HELP)
        for _, cell in ipairs(cells) do cell:Hide() end
        for _, one in ipairs(titles) do one:Hide() end
        local used, headings, y = 0, 0, 0
        local function group(name, list)
            if #list == 0 then return end
            headings = headings + 1
            local text = titles[headings] or C.Label(body, 14, COLORS.text)
            titles[headings] = text
            text:SetText(name)
            text:ClearAllPoints()
            text:SetPoint("TOPLEFT", body, "TOPLEFT", 0, y)
            text:Show()
            y = y - 21
            local tallest = 0
            for i, entry in ipairs(list) do
                -- Each line is only as high as its names.
                if i > 1 and (i - 1) % WIDE == 0 then y, tallest = y - WIDE_ICON - tallest - 12, 0 end
                used = used + 1
                local cell = cells[used] or newCell(body, WIDE_CELL, WIDE_ICON)
                cells[used] = cell
                cell.action = bring
                cell:ClearAllPoints()
                cell:SetPoint("TOPLEFT", body, "TOPLEFT", (i - 1) % WIDE * WIDE_CELL, y)
                paintCell(cell, nil, entry, true)
                tallest = math.max(tallest, C.TextHeight(cell.name, 10, WIDE_CELL))
            end
            y = y - WIDE_ICON - tallest - 17
        end
        local rows, off, elsewhere = { shown.adding }, {}, {}
        if shown.adding ~= "tiles" then
            for _, rowName in ipairs(SOURCES) do if rowName ~= shown.adding then rows[#rows + 1] = rowName end end
        end
        for _, rowName in ipairs(rows) do
            local there = {}
            for _, entry in ipairs(candidates(rowName)) do
                entry.at = rowName
                local list = entry.shown and there or off
                list[#list + 1] = entry
            end
            if rowName ~= shown.adding then elsewhere[#elsewhere + 1] = { rowTitle(rowName), there } end
        end
        group(L.ADD_OFF, off)
        for _, one in ipairs(elsewhere) do group(one[1], one[2]) end
        local added, rest = {}, {}
        for _, id in ipairs(ns.ParseIDs(ns.db.customSpells)) do added[id] = true end
        for _, spell in ipairs(shown.adding ~= "tiles" and ns.OtherSpells() or {}) do
            if not added[spell.id] then
                rest[#rest + 1] = { fresh = true, itemID = "custom" .. spell.id, spellID = spell.id, name = spell.name, texture = spell.texture }
            end
        end
        group(L.ADD_BOOK, rest)
        followMouse(cells, used)
        body:SetHeight(math.max(1, -y))
    end)
    column:Add(body, 12)
    return { frame = frame, page = page, column = column }
end

---------------------------------------------------------------------------
-- Block: where a part goes, small drawings. choices: { value, text key,
-- pieces = { { x, y, width, height [, true: the part itself] }, ... } in a box of
-- 68 x 40 }; a piece with a file is that picture, dull unless lit. tip: text key of how to move it, for all but the first choice.
---------------------------------------------------------------------------
local function pictures(page, parent, key, choices, get, set, tip)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(SIDE, 88)
    C.Label(f, 14, COLORS.text, key):SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
    local cards, gap = {}, 8
    local width = (SIDE - (#choices - 1) * gap) / #choices
    for i, choice in ipairs(choices) do
        local b = CreateFrame("Button", nil, f)
        b:SetSize(width, 64)
        b:SetPoint("TOPLEFT", f, "TOPLEFT", (i - 1) * (width + gap), -24)
        local ring = C.Round(b, 8, -2, 2)
        local back = C.Round(b, 6, -1)
        local box = CreateFrame("Frame", nil, b)
        box:SetSize(68, 40)
        box:SetPoint("TOP", b, "TOP", 0, -5)
        local own = {}
        for _, at in ipairs(choice.pieces) do
            local t = box:CreateTexture(nil, "ARTWORK")
            t:SetTexture(at.file or UI.WHITE)
            t:SetSize(at[3], at[4])
            t:SetPoint("TOPLEFT", box, "TOPLEFT", at[1], -at[2])
            if at.file then
                if at.coords then t:SetTexCoord(at.coords[1], at.coords[2], at.coords[3], at.coords[4]) end
                ns.Method(t, "SetDesaturated", not at.lit)
                t:SetAlpha(at.lit and 1 or 0.25)
            else
                t:SetVertexColor(COLORS.track[1] * 1.4, COLORS.track[2] * 1.4, COLORS.track[3] * 1.4)
            end
            if at[5] then own[#own + 1] = t end
        end
        local text = C.Label(b, 12, COLORS.text, choice[2])
        text:SetPoint("BOTTOM", b, "BOTTOM", 0, 5)
        text:SetWidth(width - 6)
        text:SetJustifyH("CENTER")
        text:SetWordWrap(false)
        local function paint(over)
            local on = get() == choice[1]
            local r, g, bl = C.Accent()
            ring:SetShown(on)
            ring:SetColor(r, g, bl)
            C.Fill(back, over and not on and COLORS.control or COLORS.card)
            for _, t in ipairs(own) do t:SetVertexColor(r, g, bl) end
        end
        b:SetScript("OnEnter", function()
            paint(true)
            if tip and i > 1 then C.Tip(b, L[choice[2]], L[tip]) end
        end)
        b:SetScript("OnLeave", function() paint(false) C.HideTip() end)
        b:SetScript("OnClick", function() set(choice[1]) apply() end)
        b.mode = choice[1]
        cards[i] = paint
    end
    page:Add(function()
        for _, paint in ipairs(cards) do paint(false) end
    end)
    return f
end

local SIZE_RANGE = {
    buffs = { 14, 40 }, tiles = { 20, 56 }, combo = { 6, 24 }, energy = { 8, 32 }, swing = { 3, 14 },
    main = { 20, 56 }, util = { 16, 48 }, items = { 16, 48 }, castbar = { 8, 24 }, poisons = { 16, 40 },
    pvp = { 10, 24 },
}
local MAX_PER_LINE = 20

-- A row of icons is under the bars, the reminders on their left; the target's
-- cast and the PvP block are above, and have only one other place: their own.
local BARS = { { 17, 8, 34, 7 }, { 17, 17, 34, 7 } }
local UNDER = { stack = { 17, 26, 34, 7 }, row = { 5, 30, 34, 6 }, column = { 59, 4, 6, 30 } }
local LEFT_OF = { stack = { 8, 8, 6, 16 }, row = { 17, 30, 34, 6 }, column = { 1, 2, 6, 32 } }
local PLACE_SHAPES = { main = UNDER, util = UNDER, items = UNDER, poisons = LEFT_OF }
local LOW = { { 17, 17, 34, 7 }, { 17, 26, 34, 7 } }
local BLOCK_PLACES = {
    { "stack", "PLACE_above", pieces = { LOW[1], LOW[2], { 17, 8, 34, 7, true } } },
    { "column", "PLACE_alone", pieces = { LOW[1], LOW[2], { 38, 1, 30, 7, true } } },
}
local function placeBlock(page, parent, rowName)
    local choices = {}
    for i, mode in ipairs({ "stack", "row", "column" }) do
        local at = PLACE_SHAPES[rowName][mode]
        choices[i] = { mode, "PLACE_" .. mode, pieces = { BARS[1], BARS[2], { at[1], at[2], at[3], at[4], true } } }
    end
    return pictures(page, parent, "PLACE", choices, function() return ns.RowLayout(rowName).mode end,
        function(mode) ns.RowLayout(rowName).mode = mode end, rowName == "poisons" and "REMINDERS_MOVE" or "PLACE_HELP")
end
local function blockPlace(page, parent, key)
    return pictures(page, parent, "PLACE", BLOCK_PLACES, function() return ns.RowLayout(key).mode == "stack" and "stack" or "column" end,
        function(mode) ns.PutBlock(key, mode ~= "stack") end, "PLACE_HELP")
end

-- The size of a part and, for the rows, how many icons on a line. The reminders
-- only have lines of their own once apart.
local PER_LINE = 230
local function sizeLine(page, parent, key)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(SIDE, 24)
    local range = SIZE_RANGE[key]
    local size = C.Slider(page, f, SIDE, 60, "SIZE", range[1], range[2], 1, getter(sizes, key), setter(sizes, key), "%d")
    size:SetPoint("LEFT", f, "LEFT", 0, 0)
    if not PLACE_SHAPES[key] then return f end
    local per = C.Stepper(page, f, PER_LINE,
        function() return ns.RowLayout(key).mode == "column" and L.PER_COLUMN or L.PER_LINE end,
        function() return tonumber(ns.RowLayout(key).perLine) or 0 end,
        function(v) ns.RowLayout(key).perLine = v apply() end, 0, MAX_PER_LINE,
        function(v) return v > 0 and tostring(v) or L.AUTO end)
    per:SetPoint("RIGHT", f, "RIGHT", 0, 0)
    page:Add(function()
        local lines = PLACE_SHAPES[key] == UNDER or ns.RowLayout(key).mode ~= "stack"
        per:SetShown(lines)
        size:SetWidth(lines and SIDE - PER_LINE - 28 or SIDE)
    end)
    return f
end
-- On which side icons are added, once apart.
local function growLine(page, parent, key)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(SIDE, 28)
    C.Label(f, 12, COLORS.text, "GROW"):SetPoint("LEFT", f, "LEFT", 0, 0)
    C.Segments(page, f, 340, { { "auto", "AUTO" }, { "right", "GROW_right" }, { "left", "GROW_left" } },
        function() return ns.RowLayout(key).grow or "auto" end,
        function(side) ns.SetGrowth(key, side) apply() end):SetPoint("RIGHT", f, "RIGHT", 0, 0)
    return f
end

-- The trinket among the other reminders, or away from them.
local TRINKET_PLACES = {
    { "first", "TRINKET_first", pieces = { { 26, 8, 34, 7 }, { 26, 17, 34, 7 }, { 13, 14, 8, 8 }, { 13, 25, 8, 8 }, { 13, 3, 8, 8, true } } },
    { "last", "TRINKET_last", pieces = { { 26, 8, 34, 7 }, { 26, 17, 34, 7 }, { 13, 3, 8, 8 }, { 13, 14, 8, 8 }, { 13, 25, 8, 8, true } } },
    { "free", "TRINKET_free", pieces = { { 20, 8, 34, 7 }, { 20, 17, 34, 7 }, { 7, 3, 8, 8 }, { 7, 14, 8, 8 }, { 58, 28, 9, 9, true } } },
}

---------------------------------------------------------------------------
-- Page "My HUD": the settings of each part, built when first opened
---------------------------------------------------------------------------
local WEAPON_REMINDERS = { "poison", "stone" }

---------------------------------------------------------------------------
-- The drawings of the cards: what the setting changes on the HUD, as the HUD
-- draws it, and dull once it is off.
---------------------------------------------------------------------------
local ART = 34
local RED, ORANGE = { 1, 0.24, 0.18 }, { 1, 0.52, 0.10 }
local GOLD, WHITE = { 1, 0.82, 0.25, 0.95 }, { 1, 1, 1, 0.65 }           -- the marks of the energy bar

-- One of these spells, known if possible, for a picture.
local function spellOf(...)
    for _, key in ipairs({ ... }) do if ns.KnownSpell(key) then return ns.KnownSpell(key) end end
    local ids = ns.SPELLS[(...)].ids
    return ids[#ids]
end
local function spell(...)
    local keys = { ... }
    return function() return spellOf(unpack(keys)) end
end
local function knows(...)
    local keys = { ... }
    return function()
        for _, key in ipairs(keys) do if ns.KnownSpell(key) then return true end end
        return false
    end
end

-- An icon. paint(icon): how the setting makes it look; without it, plain.
local function iconArt(spell, paint)
    return function(card)
        local icon = UI.Icon(card, ART)
        ns.Method(icon.cd, "Hide")
        function icon:Draw(on)
            local id = spell()
            if id then self:SetSpell(id) end
            local r, g, b = UI.ThemeAccent()
            if on then self:SetBorderColor(r * 0.55, g * 0.55, b * 0.55, 1) else self:SetBorderColor(0, 0, 0, 1) end
            ns.Method(self.icon, "SetDesaturated", not on)
            local shade = on and 1 or 0.5
            self.icon:SetVertexColor(shade, shade, shade)
            self:SetAlpha(on and 1 or 0.6)
            if self.light then self.light:Hide() end
            self.label:SetText("")
            if paint and on then paint(self) end
        end
        return icon
    end
end
-- Lit up. color(): the red of an alert, or the player's highlight colour.
local function lighten(icon, r, g, b)
    if not icon.light then
        icon.light = CreateFrame("Frame", nil, icon.over)
        icon.light:SetAllPoints(icon)
        icon.light:SetFrameLevel(icon.over:GetFrameLevel() + 2)
        icon.halo = UI.Halo(icon.light, icon)
        icon.halo:Layout(10, 2)
    end
    icon.halo:Paint(r, g, b)
    icon.light:Show()
end
local function litArt(spell, color)
    return iconArt(spell, function(icon) lighten(icon, color()) end)
end
local function red() return RED[1], RED[2], RED[3] end
local function orange() return ORANGE[1], ORANGE[2], ORANGE[3] end
-- Words over the icon. at: its corner, or the middle.
local function wordArt(id, words, at, color)
    return iconArt(id, function(icon)
        icon.label:ClearAllPoints()
        icon.label:SetPoint(at or "CENTER", icon, at or "CENTER", at and 2 or 0, at and 2 or 0)
        UI.SetFont(icon.label, at and 12 or 15)
        icon.label:SetTextColor(color[1], color[2], color[3])
        icon.label:SetText(words)
    end)
end
-- As a marker beside the HUD: a red edge.
local function markArt(id)
    return iconArt(id, function(icon)
        icon:SetBorderColor(1, 0.2, 0.18, 1)
        icon.icon:SetVertexColor(1, 0.72, 0.70)
    end)
end
-- A picture of the game's own. extra: a second one on top, once on.
local function pictureArt(file, coords, extra)
    return function(card)
        local f = CreateFrame("Frame", nil, card)
        f:SetSize(ART, ART)
        local function layer(name, sub)
            local t = f:CreateTexture(nil, "ARTWORK", nil, sub)
            t:SetTexture(name)
            t:SetPoint("CENTER", f, "CENTER", 0, 0)
            t:SetSize(30, 30)
            if coords then t:SetTexCoord(coords[1], coords[2], coords[3], coords[4]) end
            return t
        end
        local base, top = layer(file, 0), extra and layer(extra, 1)
        function f:Draw(on)
            ns.Method(base, "SetDesaturated", not on)
            base:SetAlpha(on and 1 or 0.6)
            if top then top:SetShown(on and true or false) end
        end
        return f
    end
end

-- A small bar. look: { height, share, color, marks = { { at (0 to 1, or a function),
-- color } }, text(), corner, edge }.
local function barArt(look)
    return function(card)
        local f = CreateFrame("Frame", nil, card)
        f:SetSize(100, look.height)
        f.stretches = true
        local back = f:CreateTexture(nil, "BACKGROUND")
        back:SetAllPoints()
        back:SetColorTexture(0.02, 0.025, 0.035, 1)
        local fill = f:CreateTexture(nil, "ARTWORK")
        fill:SetTexture(UI.TEX.bar)
        fill:SetPoint("TOPLEFT", f, "TOPLEFT", 1, -1)
        fill:SetShown(look.share > 0)
        local marks = {}
        for i, mark in ipairs(look.marks or {}) do
            marks[i] = f:CreateTexture(nil, "OVERLAY", nil, 3)
            marks[i]:SetColorTexture(mark.color[1], mark.color[2], mark.color[3], mark.color[4])
        end
        local text = look.text and UI.Text(f, 11)
        if text then text:SetPoint(look.corner or "CENTER", f, look.corner or "CENTER", look.corner == "LEFT" and 6 or look.corner == "RIGHT" and -5 or 0, 0) end
        local edge = look.edge and CreateFrame("Frame", nil, f)
        if edge then
            edge:SetAllPoints()
            local halo = UI.Halo(edge, f)
            halo:Layout(6, 1)
            halo:Paint(look.edge[1], look.edge[2], look.edge[3])
        end
        local inner = 98
        local function lay()
            local high = look.height - 2
            fill:SetSize(math.max(1, inner * look.share), high)
            for i, mark in ipairs(look.marks or {}) do
                local at = type(mark.at) == "function" and mark.at() or mark.at
                marks[i]:ClearAllPoints()
                marks[i]:SetPoint("TOPLEFT", f, "TOPLEFT", 1 + inner * at, -1)
                marks[i]:SetSize(2, high)
            end
        end
        function f:Resize(width) self:SetWidth(width) inner = width - 2 lay() end
        function f:Draw(on)
            local c = look.color
            if on then fill:SetVertexColor(c[1], c[2], c[3]) else fill:SetVertexColor(0.30, 0.34, 0.42) end
            lay()
            for _, mark in ipairs(marks) do mark:SetShown(on and true or false) end
            if edge then edge:SetShown(on and true or false) end
            if text then
                text:SetText(look.text())
                text:SetAlpha(on and 1 or look.keep and 0.45 or 0)
            end
        end
        return f
    end
end
-- Five points, the last one red, with their glow.
local function pointsArt(card)
    local f = CreateFrame("Frame", nil, card)
    f:SetSize(100, 14)
    f.stretches = true
    local pips = {}
    for i = 1, 5 do
        local glow, fill = f:CreateTexture(nil, "BACKGROUND"), f:CreateTexture(nil, "ARTWORK")
        glow:SetTexture(UI.TEX.pipGlow)
        fill:SetTexture(UI.TEX.pip)
        pips[i] = { glow = glow, fill = fill }
    end
    function f:Resize(width)
        self:SetWidth(width)
        local each = (width - 12) / 5
        for i, pip in ipairs(pips) do
            for name, pad in pairs({ fill = 0, glow = 9 }) do
                pip[name]:ClearAllPoints()
                pip[name]:SetPoint("TOPLEFT", f, "TOPLEFT", (i - 1) * (each + 3) - pad, pad)
                pip[name]:SetSize(each + 2 * pad, 14 + 2 * pad)
            end
        end
    end
    function f:Draw(on)
        for i, pip in ipairs(pips) do
            local r, g, b = 1, i == 5 and 0.25 or 0.80, i == 5 and 0.22 or 0.28
            if not on then r, g, b = 0.30, 0.34, 0.42 end
            pip.fill:SetVertexColor(r, g, b)
            pip.glow:SetVertexColor(r, g, b, 0.7)
            pip.glow:SetShown(on and true or false)
        end
    end
    return f
end
local function energyArt(look)
    look.height, look.share, look.color = 14, look.share or 0.62, { 0.98, 0.86, 0.22 }
    return barArt(look)
end
-- The two hands, one towards the other.
local function handsArt(card)
    local f = CreateFrame("Frame", nil, card)
    f:SetSize(100, 8)
    f.stretches = true
    local parts = {}
    for i = 1, 2 do
        local back, fill = f:CreateTexture(nil, "BACKGROUND"), f:CreateTexture(nil, "ARTWORK")
        back:SetColorTexture(0.02, 0.025, 0.035, 1)
        fill:SetTexture(UI.TEX.bar)
        parts[i] = { back = back, fill = fill }
    end
    local both = true
    local function lay()
        local width = f:GetWidth()
        local each = both and (width - 3) / 2 or width
        for i, part in ipairs(parts) do
            local corner, x = i == 1 and "TOPLEFT" or "TOPRIGHT", 0
            for name, share in pairs({ back = 1, fill = i == 1 and 0.6 or 0.4 }) do
                part[name]:ClearAllPoints()
                part[name]:SetPoint(corner, f, corner, x, 0)
                part[name]:SetSize(math.max(1, each * share), 8)
                part[name]:SetShown(i == 1 or both)
            end
        end
    end
    function f:Resize(width) self:SetWidth(width) lay() end
    function f:Draw(on)
        both = on and true or false
        lay()
        parts[1].fill:SetVertexColor(0.92, 0.94, 1)
        parts[2].fill:SetVertexColor(UI.ThemeAccent())
    end
    return f
end
-- The picture of an item: a poison, a potion.
local function itemArt(texture, paint)
    local make = iconArt(function() return nil end, paint)
    return function(card)
        local icon = make(card)
        local draw = icon.Draw
        function icon:Draw(on)
            draw(self, on)
            local picture = texture()
            if not (picture and pcall(self.icon.SetTexture, self.icon, picture)) then self.icon:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark") end
        end
        return icon
    end
end
local function itemIcon(id)
    return function() return C_Item and C_Item.GetItemIconByID and ns.Plain(ns.Call(C_Item.GetItemIconByID, id)) end
end

---------------------------------------------------------------------------
-- The cards of each part: { title = text key, columns = most on a line,
-- { spec (see C.Card), table, setting }, ... }
---------------------------------------------------------------------------
local KICK = { { key = "CARD_interrupt", tip = "GLOW_interrupt", art = litArt(spell("kick"), red), offered = knows("kick") }, glow, "interrupt" }
local NEAR = { { key = "CARD_near", tip = "KICK_near", offered = knows("kick"), art = iconArt(spell("kick"), function(icon)
    icon.icon:SetVertexColor(UI.COLORS.range[1], UI.COLORS.range[2], UI.COLORS.range[3])
end) }, glow, "interruptNear" }
local MUTILATE = { { key = "CARD_mutilate", tip = "GLOW_mutilatePoison", offered = knows("mutilate"), art = markArt(spell("mutilate")) }, glow, "mutilatePoison" }
local SPEAKER = pictureArt("Interface\\Common\\VoiceChat-Speaker", nil, "Interface\\Common\\VoiceChat-On")
local PART_CARDS = {
    castbar = { title = "ALERTS", KICK, NEAR, { { key = "CARD_sound", tip = "SOUND_interrupt", art = SPEAKER }, sound, "interrupt" } },
    tiles = { title = "ALERTS",
        { { key = "CARD_expiring", tip = "GLOW_expiring", art = litArt(spell("sliceAndDice"), orange) }, glow, "expiring" },
        { { key = "CARD_missing", tip = "GLOW_missing", art = markArt(spell("rupture")) }, glow, "missing" }, MUTILATE },
    combo = { title = "ALERTS", { { key = "CARD_finisher", tip = "GLOW_finisher", art = pointsArt }, glow, "finisher" },
        { { key = "CARD_sound", tip = "SOUND_finisher", art = SPEAKER }, sound, "finisher" } },
    energy = { title = "ENERGY_SHOWS",
        { { key = "CARD_cap", tip = "ENERGY_CAP", art = energyArt({ share = 0.95, edge = RED }) }, db, "energyCapGlow" },
        { { key = "CARD_number", tip = "ENERGY_TEXT", art = energyArt({ text = function() return "62" end }) }, db, "energyText" },
        { { key = "CARD_cost", tip = "ENERGY_TICKS", art = energyArt({ share = 0.8, marks = { { at = 0.35, color = GOLD }, { at = 0.45, color = WHITE } } }) }, db, "energyTicks" } },
    swing = { title = "DETAILS", { { key = "SWING_OH", art = handsArt }, db, "swingOffhand" } },
    main = { title = "ALERTS",
        { { key = "CARD_shank", tip = "GLOW_shank", offered = knows("shank"), art = litArt(spell("shank"), UI.HighlightColor) }, glow, "shank" },
        { { key = "CARD_riposte", tip = "GLOW_riposte", offered = knows("riposte"), art = litArt(spell("riposte"), UI.HighlightColor) }, glow, "riposte" },
        { { key = "CARD_garroteSoon", tip = "GLOW_garroteSoon", offered = knows("ghostlyStrike"), art = litArt(spell("ghostlyStrike"), UI.HighlightColor) }, glow, "garroteSoon" },
        { { key = "CARD_coldBlood", tip = "GLOW_coldBlood", offered = knows("coldBlood"), art = litArt(spell("coldBlood"), UI.HighlightColor) }, glow, "coldBlood" },
        { { key = "CARD_forgotten", tip = "GLOW_forgotten", offered = knows("bladeFlurry", "adrenalineRush", "coldBlood"),
            art = litArt(spell("bladeFlurry", "adrenalineRush", "coldBlood"), UI.ThemeAccent) }, glow, "forgotten" } },
    util = { title = "ALERTS", KICK, NEAR,
        { { key = "CARD_feint", tip = "GLOW_feint", offered = knows("feint"), art = litArt(spell("feint"), red) }, glow, "feint" },
        { { key = "CARD_window", tip = "GLOW_garroteWindow", offered = knows("ghostlyStrike"), art = litArt(spell("garrote", "ambush"), UI.HighlightColor) }, glow, "garroteWindow" } },
    items = { title = "ALERTS", { { key = "GLOW_tea", art = itemArt(itemIcon(7676), function(icon) lighten(icon, UI.HighlightColor()) end) }, glow, "tea" } },
    poisons = { title = "ALERTS",
        { { key = "CARD_charges", tip = "POISON_charges", art = itemArt(function() return ns.PoisonPicture() end, function(icon)
            icon:SetBorderColor(1, 0.75, 0.2, 1)
            icon.label:SetText("12")
            UI.SetFont(icon.label, 12)
        end) }, db, "poisonCharges" }, MUTILATE },
    pvp = { title = "PVP_SHOWS",
        { { key = "CARD_focus", tip = "PVP_focus", art = barArt({ height = 14, share = 0.6, color = { 0.92, 0.22, 0.18 }, text = function() return L.PVP_FOCUS_NAME end }) }, db, "pvpFocus" },
        { { key = "CARD_timers", tip = "PVP_timers", art = wordArt(spell("sap"), "36", nil, { 1, 1, 1 }) }, db, "pvpTimers" },
        { { key = "CARD_marks", tip = "PVP_marks", art = wordArt(spell("gouge"), "1/2", "BOTTOMLEFT", { 1, 0.84, 0.30 }) }, db, "pvpMarks" } },
}
local function partCards(page, parent, key)
    local part = PART_CARDS[key]
    return C.Cards(page, parent, SIDE, part.title, function(block)
        local list = {}
        for i, one in ipairs(part) do
            list[i] = C.SwitchCard(block, one[1], getter(one[2], one[3]), setter(one[2], one[3]))
        end
        return list
    end, part.columns)
end

local BLOCK = 16                        -- room above each block of a page
local function buildPart(parent, key)
    local page = C.NewPage()
    local frame = CreateFrame("Frame", nil, parent)
    frame:SetPoint("TOPLEFT", parent, "TOPLEFT", EDGE, -EDGE)
    frame:SetSize(SIDE, 10)
    local column = C.NewColumn(frame, 0)

    -- Name, what it is for, shown or not
    local head = CreateFrame("Frame", nil, frame)
    head:SetSize(SIDE, 40)
    local title = C.Label(head, 18, COLORS.text, "PART_" .. key)
    title:SetPoint("TOPLEFT", head, "TOPLEFT", 0, 0)
    local about = C.Label(head, 12, COLORS.soft, "DESC_" .. key)
    about:SetPoint("TOPLEFT", head, "TOPLEFT", 0, -24)
    about:SetWidth(SIDE - 60)
    about:SetSpacing(2)
    if key ~= "free" then
        local switch = C.Switch(page, head, getter(modules, key), setter(modules, key))
        switch:SetPoint("TOPRIGHT", head, "TOPRIGHT", 0, 0)
    end
    column:Add(head, 0, function() return 24 + C.TextHeight(about, 12, SIDE - 60) + 2 end)

    -- First what is set first: the size and the place.
    if SIZE_RANGE[key] then column:Add(sizeLine(page, frame, key), BLOCK) end
    if PLACE_SHAPES[key] then
        column:Add(placeBlock(page, frame, key), BLOCK)
        column:Add(growLine(page, frame, key), 6, nil, function() return ns.RowLayout(key).mode ~= "stack" end)
    elseif key == "castbar" or key == "pvp" then
        column:Add(blockPlace(page, frame, key), BLOCK)
    end

    if key == "combo" then
        local finish = CreateFrame("Frame", nil, frame)
        finish:SetSize(SIDE, 50)
        C.Label(finish, 14, COLORS.text, "FINISHER_AT"):SetPoint("TOPLEFT", finish, "TOPLEFT", 0, 0)
        local now = C.Label(finish, 12, COLORS.soft)
        now:SetPoint("TOPRIGHT", finish, "TOPRIGHT", 0, -2)
        page:Add(function() now:SetText(string.format(L.FINISHER_NOW, ns.FinisherAt())) end)
        local choice = C.Segments(page, finish, SIDE, { { 0, "AUTO" }, { 3, nil, "3" }, { 4, nil, "4" }, { 5, nil, "5" } },
            getter(db, "finisherAt"), setter(db, "finisherAt"))
        choice:SetPoint("TOPLEFT", finish, "TOPLEFT", 0, -22)
        column:Add(finish, BLOCK)
    end

    if key == "poisons" then
        column:Add(C.Button(frame, 260, 28, "REMINDERS_GATHER", "plain", function()
            for _, kind in ipairs(WEAPON_REMINDERS) do ns.SetPlace("reminder:" .. kind, nil) end
            apply()
        end), 10, nil, function()
            for _, kind in ipairs(WEAPON_REMINDERS) do if ns.ReminderPlace(kind) then return true end end
            return false
        end)
        column:Add(heading(frame, "STONES"), BLOCK)
        local when = { { "always", "WHEN_always" }, { "instance", "WHEN_instance" }, { "never", "WHEN_never" } }
        column:Add(C.Segments(page, frame, SIDE, when, getter(db, "stones"), setter(db, "stones")), 8)
        local help = note(frame, SIDE, "STONES_HELP")
        column:Add(help, 8, help.Fit)
    end

    if key == "trinket" then
        column:Add(pictures(page, frame, "PLACE", TRINKET_PLACES,
            function()
                if ns.ReminderPlace("trinket") then return "free" end
                return ns.ReminderOrder()[1] == "trinket" and "first" or "last"
            end,
            function(where)
                if where == "free" then
                    ns.TakeReminderOut("trinket")
                else
                    local order = ns.ReminderOrder()
                    local front = order[1] == "trinket" and order[2] or order[1]
                    ns.PutReminder("trinket", where == "first" and front or nil)
                end
            end, "TRINKET_MOVE"), BLOCK)
        column:Add(C.Slider(page, frame, SIDE, 60, "SIZE", 16, 56, 1,
            function()
                local place = ns.ReminderPlace("trinket")
                return place and place.size or ns.db.sizes.poisons
            end,
            function(v)
                local place = ns.ReminderPlace("trinket")
                if place then place.size = v apply() end
            end, "%d"), 14, nil, function() return ns.ReminderPlace("trinket") ~= nil end)
        column:Add(heading(frame, "WHEN"), BLOCK)
        column:Add(C.Segments(page, frame, SIDE, { { "always", "WHEN_always" }, { "instance", "WHEN_instance" } },
            getter(db, "trinkets"), setter(db, "trinkets")), 8)
        column:Add(C.Button(frame, 260, 28, "TRINKETS_FORGET", "plain", function()
            ns.trinkets.ForgetSkipped()
            apply()
        end), 10, nil, ns.trinkets.AnySkipped)
    end

    if ICON_PARTS[key] then column:Add(iconBlock(page, frame, key), BLOCK) end
    if PART_CARDS[key] then
        local cards = partCards(page, frame, key)
        column:Add(cards, BLOCK, nil, cards.Any)
    end
    if key == "pvp" then
        local help = note(frame, SIDE, "PVP_HELP")
        column:Add(help, 14, help.Fit)
    end

    if key == "free" then
        column:Add(C.Button(frame, 220, 28, "FREE_RESET", "plain", function()
            for _, item in ipairs(ns.Edit.RowItems("free")) do ns.SetPlace(item.itemID, nil) end
            shown.picked = nil
            apply()
        end), 10)
    end
    return { frame = frame, page = page, column = column }
end

local function buildHud(frame)
    local scroll = C.Scroll(frame, SIDE + 2 * EDGE, SIDE_HEIGHT)
    scroll:SetPoint("TOPLEFT", frame, "TOPLEFT", STAGE + 28 - EDGE, -18 + EDGE)
    local built = {}
    local page = C.NewPage()
    page:Add(function()
        local name = shown.adding and "+" or shown.part
        local current = built[name]
        if not current then
            current = name == "+" and buildAdding(scroll.child) or buildPart(scroll.child, name)
            built[name] = current
            touch()             -- text heights are only sure once drawn
        end
        for _, part in pairs(built) do part.frame:SetShown(part == current) end
        current.page:Refresh()
        scroll:SetContentHeight(current.column:Layout() + 2 * EDGE)
    end)
    return page, scroll
end

---------------------------------------------------------------------------
-- Page "Appearance"
---------------------------------------------------------------------------
local function percent(v) return string.format("%d %%", math.floor(v * 100 + 0.5)) end

local function themeChoices()
    local list = { { "auto", mark = "A", name = function() return L.THEME_AUTO end, color = function()
        local theme = ns.THEMES[ns.build and ns.build.theme or "classic"] or ns.THEMES.classic
        return theme.accent[1], theme.accent[2], theme.accent[3]
    end } }
    for _, key in ipairs(ns.THEME_ORDER) do
        local theme = ns.THEMES[key]
        list[#list + 1] = { key, name = function() return theme.label end,
            color = function() return theme.accent[1], theme.accent[2], theme.accent[3] end }
    end
    return list
end
local function highlightChoices()
    local list = {}
    for _, key in ipairs(UI.HIGHLIGHT_ORDER) do
        list[#list + 1] = { key, mark = key == "theme" and "T" or nil, name = function() return L["COLOR_" .. key] end,
            color = function()
                if key == "theme" then return UI.ThemeAccent() end
                local c = UI.HIGHLIGHTS[key]
                return c[1], c[2], c[3]
            end }
    end
    return list
end

-- A little HUD in the player's colours: points, energy, a few icons.
local function smallHud(parent)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(76, 38)
    local pips, icons = {}, {}
    for i = 1, 5 do
        pips[i] = f:CreateTexture(nil, "ARTWORK")
        pips[i]:SetTexture(UI.TEX.pip)
        pips[i]:SetSize(14, 6)
        pips[i]:SetPoint("TOPLEFT", f, "TOPLEFT", (i - 1) * 15.5, 0)
    end
    local back, fill = f:CreateTexture(nil, "BACKGROUND"), f:CreateTexture(nil, "ARTWORK")
    back:SetColorTexture(0.02, 0.025, 0.035, 1)
    back:SetSize(76, 9)
    back:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -8)
    fill:SetTexture(UI.TEX.bar)
    fill:SetSize(54, 7)
    fill:SetPoint("TOPLEFT", f, "TOPLEFT", 1, -9)
    for i, key in ipairs({ "sinisterStrike", "eviscerate", "kick", "sprint" }) do
        icons[i] = f:CreateTexture(nil, "ARTWORK")
        icons[i]:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        icons[i]:SetSize(17.5, 17.5)
        icons[i]:SetPoint("TOPLEFT", f, "TOPLEFT", (i - 1) * 19.5, -20)
        icons[i].spell = spell(key)
    end
    function f:Draw(alpha)
        local r, g, b = UI.ThemeAccent()
        local energy = ns.Theme().energy
        for i, pip in ipairs(pips) do
            if i <= 3 then pip:SetVertexColor(r, g, b) else pip:SetVertexColor(0.16, 0.17, 0.20) end
        end
        fill:SetVertexColor(energy[1], energy[2], energy[3])
        for _, icon in ipairs(icons) do icon:SetTexture(Preview.SpellTexture(icon.spell()) or "Interface\\Icons\\INV_Misc_QuestionMark") end
        self:SetAlpha(alpha or 1)
    end
    return f
end

-- A wide card: a drawing on the brown of the game's world, and beside it what
-- changes it.
local ART_WIDE = 92
local function wideCard(page, parent, width, height, art, draw)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(width, height)
    C.Fill(C.Round(f, 7), COLORS.card)
    local ground = CreateFrame("Frame", nil, f)
    ground:SetSize(ART_WIDE, height - 16)
    ground:SetPoint("LEFT", f, "LEFT", 8, 0)
    C.Fill(C.Round(ground, 5), COLORS.stage)
    local picture = art(ground)
    picture:SetPoint("CENTER", ground, "CENTER", 0, 0)
    f.x, f.room = ART_WIDE + 22, width - ART_WIDE - 22 - 12
    page:Add(function() draw(picture) end)
    return f
end

-- The moments: resting, with an enemy as target, in a fight.
local function moments(target, rest)
    local states, skull = "Interface\\CharacterFrame\\UI-StateIcon", "Interface\\TargetingFrame\\UI-RaidTargetingIcon_8"
    return { { 17, 1, 34, 5, true }, { 17, 8, 34, 5, true },
        { 1, 16, 24, 24, file = states, coords = { 0, 0.5, 0, 0.42 }, lit = rest },
        { 26, 20, 16, 16, file = skull, lit = target },
        { 43, 16, 24, 24, file = states, coords = { 0.5, 1, 0, 0.49 }, lit = true } }
end
local WHEN = {
    { "always", "VIS_ALWAYS", pieces = moments(true, true) },
    { "target", "VIS_TARGET", pieces = moments(true, false) },
    { "combat", "VIS_COMBAT", pieces = moments(false, false) },
}

local function buildLook(frame)
    local scroll = C.Scroll(frame, SIDE + 2 * EDGE, SIDE_HEIGHT)
    scroll:SetPoint("TOPLEFT", frame, "TOPLEFT", STAGE + 28 - EDGE, -18 + EDGE)
    local body = scroll.child
    local page = C.NewPage()
    local column = C.NewColumn(body, EDGE)
    -- The preview follows the opacity being set.
    local function opacity(key, state)
        return function(v)
            ns.db[key] = v
            shown.state, shown.back = state, nil
            ns.Fire("VISIBILITY")
            touch()
        end
    end
    local function visibility(key)
        return function(v)
            ns.db[key] = v
            ns.Fire("VISIBILITY")
            touch()
        end
    end
    -- The highlights only show in a fight.
    local function light(key)
        return function(v)
            shown.state, shown.back = "combat", nil
            setter(db, key)(v)
        end
    end

    -- Size and width, side by side
    local both = CreateFrame("Frame", nil, body)
    both:SetSize(SIDE, 24)
    local HALF = (SIDE - 28) / 2
    C.Slider(page, both, HALF, 60, "SIZE", 0.5, 2.0, 0.05, getter(db, "scale"), setter(db, "scale"), percent):SetPoint("LEFT", both, "LEFT", 0, 0)
    C.Slider(page, both, HALF, 60, "WIDTH", 160, 400, 2, getter(db, "width"), setter(db, "width"), "%d"):SetPoint("RIGHT", both, "RIGHT", 0, 0)
    column:Add(both, 0)

    -- The two colours, each on what it paints
    column:Add(heading(body, "SEC_COLORS"), 14)
    local theme = wideCard(page, body, SIDE, 70, smallHud, function(hud) hud:Draw(1) end)
    C.Swatches(page, theme, theme.room, "THEME", themeChoices(), getter(db, "theme"), setter(db, "theme"), COLORS.card)
        :SetPoint("LEFT", theme, "LEFT", theme.x, 0)
    column:Add(theme, 8)
    local glowing = wideCard(page, body, SIDE, 96, function(parent)
        local icon = UI.Icon(parent, 38)
        ns.Method(icon.cd, "Hide")
        local halo = CreateFrame("Frame", nil, icon.over)
        halo:SetAllPoints(icon)
        icon.halo = UI.Halo(halo, icon)
        return icon
    end, function(icon)
        icon:SetSpell(spellOf("shank", "eviscerate"))
        icon.halo:Layout(UI.HaloSize(38))
        icon.halo:Paint(UI.HighlightColor())
    end)
    C.Swatches(page, glowing, glowing.room, "GLOW_COLOR", highlightChoices(), getter(db, "glowColor"), light("glowColor"), COLORS.card)
        :SetPoint("TOPLEFT", glowing, "TOPLEFT", glowing.x, -9)
    C.Slider(page, glowing, glowing.room, 110, "GLOW_SIZE", 0.5, 2.5, 0.1, getter(db, "glowSize"), light("glowSize"), percent)
        :SetPoint("BOTTOMLEFT", glowing, "BOTTOMLEFT", glowing.x, 7)
    column:Add(glowing, 8)

    -- Its opacity, in a fight and at rest
    column:Add(heading(body, "SEC_VISIBLE"), 14)
    local pair = CreateFrame("Frame", nil, body)
    pair:SetSize(SIDE, 62)
    for i, one in ipairs({ { "ALPHA_COMBAT", "alphaCombat", 0.2, "combat" }, { "ALPHA_IDLE", "alphaIdle", 0, "rest" } }) do
        local card = wideCard(page, pair, (SIDE - 8) / 2, 62, smallHud, function(hud) hud:Draw(ns.db[one[2]]) end)
        card:SetPoint(i == 1 and "LEFT" or "RIGHT", pair, i == 1 and "LEFT" or "RIGHT", 0, 0)
        C.Label(card, 12, COLORS.text, one[1]):SetPoint("TOPLEFT", card, "TOPLEFT", card.x, -11)
        C.Slider(page, card, card.room, 0, nil, one[3], 1, 0.05, getter(db, one[2]), opacity(one[2], one[4]), percent)
            :SetPoint("BOTTOMLEFT", card, "BOTTOMLEFT", card.x, 8)
    end
    column:Add(pair, 8)

    column:Add(pictures(page, body, "VISIBILITY", WHEN, getter(db, "visibility"), visibility("visibility")), 14)

    column:Add(C.Cards(page, body, SIDE, "DETAILS", function(block)
        local function card(spec, key, set) return C.SwitchCard(block, spec, getter(db, key), set) end
        return {
            card({ key = "CARD_mounted", tip = "HIDE_MOUNTED", art = itemArt(function() return "Interface\\Icons\\Ability_Mount_RidingHorse" end) },
                "hideMounted", visibility("hideMounted")),
            card({ key = "CARD_countdown", tip = "COUNTDOWN", art = iconArt(spell("evasion"), function(icon)
                icon.icon:SetVertexColor(0.45, 0.45, 0.48)
                icon.label:ClearAllPoints()
                icon.label:SetPoint("CENTER", icon, "CENTER", 0, 0)
                UI.SetFont(icon.label, 15)
                icon.label:SetText("12")
            end) }, "countdownNumbers", setter(db, "countdownNumbers")),
            card({ key = "CARD_keys", tip = "KEYBINDS", art = iconArt(spell("kick"), function(icon)
                icon.label:ClearAllPoints()
                icon.label:SetPoint("TOPRIGHT", icon, "TOPRIGHT", -2, -2)
                UI.SetFont(icon.label, 12)
                icon.label:SetText("F")
            end) }, "showKeybinds", setter(db, "showKeybinds")),
        }
    end), 14)
    page:Add(function() scroll:SetContentHeight(column:Layout()) end)
    return page, scroll
end

---------------------------------------------------------------------------
-- Page "Advanced"
---------------------------------------------------------------------------
local function openWelcome()
    shown.page = "welcome"
    touch()
end
local function openShare()
    shown.page = "share"
    touch()
end

local function buildMore(frame)
    local page = C.NewPage()
    local LEFT, RIGHT = 420, 300
    local intro = C.Label(frame, 12, COLORS.soft, "MORE_INTRO")
    intro:SetPoint("TOPLEFT", frame, "TOPLEFT", 28, -20)

    local left = CreateFrame("Frame", nil, frame)
    left:SetSize(LEFT, 400)
    left:SetPoint("TOPLEFT", frame, "TOPLEFT", 28, -52)
    local a = C.NewColumn(left, 0)
    a:Add(heading(left, "CUSTOM_TITLE"), 0)
    local help = note(left, LEFT, "CUSTOM_HELP")
    a:Add(help, 6, help.Fit)
    for _, entry in ipairs({ { "CUSTOM_SPELLS", "customSpells" }, { "CUSTOM_BUFFS", "customBuffs" }, { "CUSTOM_ITEMS", "customItems" } }) do
        a:Add(C.Field(page, left, LEFT, entry[1], getter(db, entry[2]), setter(db, entry[2])), 14)
    end
    a:Add(heading(left, "AURA_MODE"), 24)
    a:Add(C.Segments(page, left, LEFT, { { "auto", "AURA_AUTO" }, { "native", "AURA_NATIVE" }, { "model", "AURA_MODEL" } },
        getter(db, "auraMode"), setter(db, "auraMode")), 8)
    local auraHelp = note(left, LEFT, "AURA_HELP")
    a:Add(auraHelp, 8, auraHelp.Fit)

    local right = CreateFrame("Frame", nil, frame)
    right:SetSize(RIGHT, 400)
    right:SetPoint("TOPLEFT", frame, "TOPLEFT", WIDTH - RIGHT - 28, -52)
    local b = C.NewColumn(right, 0)
    b:Add(heading(right, "LANGUAGE"), 0)
    b:Add(C.Segments(page, right, RIGHT, { { "auto", "LANG_AUTO" }, { "frFR", nil, "Français" }, { "enUS", nil, "English" } },
        getter(db, "language"), function(v)
            ns.db.language = v
            ns.ApplyLanguage()
            C.Retext()
            apply()
        end), 8)
    b:Add(heading(right, "TOOLS"), 24)
    b:Add(C.Button(right, RIGHT, 30, "MODELS_OPEN", "plain", openWelcome), 8)
    b:Add(C.Button(right, RIGHT, 30, "SHARE_OPEN", "plain", openShare), 6)
    b:Add(C.Button(right, RIGHT, 30, "TEST", "plain", function()
        -- Out of the way while the HUD is tried, then back.
        ns.Fire("TEST_TOGGLE")
        shown.trying = ns.demo ~= nil
        if ns.demo then window:Hide() end
    end), 6)
    b:Add(C.Button(right, RIGHT, 30, "REPORT", "plain", function() SlashCmdList["SURIN"]("diag") end), 6)
    b:Add(C.ConfirmButton(right, RIGHT, 30, "RESET_POS", "plain", function()
        ns.db.x, ns.db.y = ns.defaults.x, ns.defaults.y
        apply()
    end), 18)
    b:Add(C.ConfirmButton(right, RIGHT, 30, "RESET_LAYOUT", "plain", function()
        shown.picked = nil
        ns.ResetPlaces()
        apply()
    end), 6)
    b:Add(C.ConfirmButton(right, RIGHT, 30, "RESET", "danger", function()
        local before = ns.ExportSettings()
        ns.ResetSettings()
        ns.db.previous = before
        ns.ApplyLanguage()
        C.Retext()
        apply()
    end), 6)
    page:Add(function()
        a:Layout()
        b:Layout()
    end)
    return page
end

---------------------------------------------------------------------------
-- Page "Share": the settings as a text (Share.lua)
---------------------------------------------------------------------------
local function buildShare(frame)
    local page = C.NewPage()
    local HALF = (WIDTH - 56 - 32) / 2
    local message, bad = nil, false
    -- Everything follows new settings: texts, drawing, HUD.
    local function took()
        ns.ApplyLanguage()
        C.Retext()
        setOrder(false)
        apply()
    end
    local title = C.Label(frame, 18, COLORS.text, "SHARE_TITLE")
    title:SetPoint("TOPLEFT", frame, "TOPLEFT", 28, -20)
    local about = note(frame, WIDTH - 56, "SHARE_ABOUT")
    about:SetPoint("TOPLEFT", frame, "TOPLEFT", 28, -48)

    local give = CreateFrame("Frame", nil, frame)
    give:SetSize(HALF, 360)
    give:SetPoint("TOPLEFT", frame, "TOPLEFT", 28, -100)
    local a = C.NewColumn(give, 0)
    a:Add(heading(give, "SHARE_GIVE"), 0)
    -- Same height for both explanations: the two boxes stay side by side.
    local giveHelp, takeHelp
    local function helpHeight() return math.max(giveHelp.Fit(), takeHelp.Fit()) end
    giveHelp = note(give, HALF, "SHARE_GIVE_HELP")
    a:Add(giveHelp, 6, helpHeight)
    local mine = C.TextBox(page, give, HALF, 200, ns.ExportSettings)
    a:Add(mine, 10)
    local pickAll = C.Button(give, 200, 30, "SHARE_SELECT", "main", function() mine.Select() end)
    a:Add(pickAll, 10)
    page:Add(pickAll.Refresh)

    local take = CreateFrame("Frame", nil, frame)
    take:SetSize(HALF, 360)
    take:SetPoint("TOPLEFT", frame, "TOPLEFT", 28 + HALF + 32, -100)
    local b = C.NewColumn(take, 0)
    b:Add(heading(take, "SHARE_TAKE"), 0)
    takeHelp = note(take, HALF, "SHARE_TAKE_HELP")
    b:Add(takeHelp, 6, helpHeight)
    local theirs = C.TextBox(page, take, HALF, 200)
    b:Add(theirs, 10)
    local use = C.ConfirmButton(take, 200, 30, "SHARE_USE", "main", function()
        local ok, why = ns.ImportSettings(theirs:GetText())
        message, bad = ok and "SHARE_DONE" or why, not ok
        if ok then
            theirs:SetText("")
            took()
        end
        touch()
    end)
    b:Add(use, 10)
    page:Add(use.Refresh)
    local status = note(take, HALF)
    b:Add(status, 12, status.Fit, function() return message ~= nil end)
    b:Add(C.Button(take, 260, 30, "SHARE_UNDO", "plain", function()
        local ok, why = ns.ImportSettings(ns.db.previous)
        message, bad = ok and "SHARE_BACK" or why, not ok
        if ok then took() end
        touch()
    end), 12, nil, function() return type(ns.db.previous) == "string" end)

    local back = C.Button(frame, 160, 34, "SHARE_CLOSE", "plain", function()
        shown.page = "more"
        message = nil
        touch()
    end)
    back:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 28, 24)
    page:Add(function()
        if message then
            local color = bad and COLORS.warn or COLORS.text
            status.text:SetText(L[message])
            status.text:SetTextColor(color[1], color[2], color[3])
        end
        a:Layout()
        b:Layout()
    end)
    return page
end

---------------------------------------------------------------------------
-- Welcome page: three models. A model only says which parts are on. The PvP
-- block is a choice apart: they leave it as it is.
---------------------------------------------------------------------------
local MODELS = {
    { key = "essential", on = { tiles = true, combo = true, energy = true } },
    { key = "balanced", on = { tiles = true, combo = true, energy = true, main = true, castbar = true, poisons = true,
        trinket = true } },
    { key = "full", on = { buffs = true, tiles = true, combo = true, energy = true, swing = true, main = true, util = true,
        items = true, castbar = true, poisons = true, trinket = true } },
}

local function currentModel()
    for _, model in ipairs(MODELS) do
        local same = true
        for key in pairs(ns.defaults.modules) do
            if key ~= "pvp" and (model.on[key] or false) ~= (ns.db.modules[key] and true or false) then same = false break end
        end
        if same then return model.key end
    end
    return nil
end

local function buildWelcome(frame)
    local page = C.NewPage()
    local title = C.Label(frame, 24, COLORS.text, "WELCOME_TITLE")
    title:SetPoint("TOPLEFT", frame, "TOPLEFT", 30, -24)
    local intro = C.Label(frame, 13, COLORS.soft)
    intro:SetPoint("TOPLEFT", frame, "TOPLEFT", 30, -56)

    local gap = 16
    local cardWidth = (WIDTH - 60 - 2 * gap) / 3
    local stageHeight = 240
    local combat = false
    local drawings = {}
    for i, model in ipairs(MODELS) do
        local b = CreateFrame("Button", nil, frame)
        b:SetSize(cardWidth, stageHeight + 84)
        b:SetPoint("TOPLEFT", frame, "TOPLEFT", 30 + (i - 1) * (cardWidth + gap), -90)
        local ring = C.Round(b, 12, -3, 3)
        local back = C.Round(b, 9, -2)
        local ground = CreateFrame("Frame", nil, b)
        ground:SetSize(cardWidth, stageHeight)
        ground:SetPoint("TOPLEFT", b, "TOPLEFT", 0, 0)
        C.Fill(C.Round(ground, 9, -1), COLORS.stage)
        local flat = ground:CreateTexture(nil, "BACKGROUND", nil, 0)       -- square bottom corners
        flat:SetTexture(UI.WHITE)
        flat:SetVertexColor(COLORS.stage[1], COLORS.stage[2], COLORS.stage[3])
        flat:SetPoint("TOPLEFT", ground, "BOTTOMLEFT", 0, 12)
        flat:SetPoint("BOTTOMRIGHT", ground, "BOTTOMRIGHT", 0, 0)
        local drawing = Preview.New(ground, cardWidth - 8, stageHeight - 8, { zoom = 1 })
        drawing.frame:SetPoint("CENTER", ground, "CENTER", 0, 0)
        drawings[i] = drawing
        local name = C.Label(b, 16, COLORS.text, "MODEL_" .. model.key)
        name:SetPoint("TOPLEFT", ground, "BOTTOMLEFT", 16, -12)
        local text = C.Label(b, 12, COLORS.soft, "MODELTEXT_" .. model.key)
        text:SetPoint("TOPLEFT", ground, "BOTTOMLEFT", 16, -34)
        text:SetWidth(cardWidth - 32)
        text:SetSpacing(2)
        local over = false
        local function paint()
            ring:SetShown(currentModel() == model.key)
            ring:SetColor(C.Accent())
            C.Fill(back, over and COLORS.control or COLORS.card)
        end
        b:SetScript("OnEnter", function() over = true paint() end)
        b:SetScript("OnLeave", function() over = false paint() end)
        b:SetScript("OnClick", function()
            for key in pairs(ns.defaults.modules) do
                if key ~= "pvp" then ns.db.modules[key] = model.on[key] or false end
            end
            apply()
        end)
        b.model = model.key
        page:Add(function()
            paint()
            drawing:Draw({ modules = model.on, state = combat and "combat" or "rest", calm = not combat })
        end)
    end

    page:Add(function()
        local sampled = false
        for _, drawing in ipairs(drawings) do sampled = sampled or drawing.sampled end
        intro:SetText(sampled and L.WELCOME_SAMPLES or L.WELCOME_TEXT)
    end)

    -- The few settings worth choosing at once
    local quick = CreateFrame("Frame", nil, frame)
    quick:SetSize(WIDTH - 60, 72)
    quick:SetPoint("TOPLEFT", frame, "TOPLEFT", 30, -90 - stageHeight - 84 - 16)
    C.Fill(C.Round(quick, 9), COLORS.card)
    local each = (WIDTH - 60 - 40 - 32) / 2
    local size = C.Slider(page, quick, each, 110, "SCALE", 0.5, 2.0, 0.05, getter(db, "scale"), setter(db, "scale"), percent)
    size:SetPoint("TOPLEFT", quick, "TOPLEFT", 20, -12)
    local idle = C.Slider(page, quick, each, 110, "ALPHA_QUICK", 0, 1, 0.05, getter(db, "alphaIdle"), function(v)
        ns.db.alphaIdle = v
        ns.Fire("VISIBILITY")
        touch()
    end, percent)
    idle:SetPoint("TOPLEFT", quick, "TOPLEFT", 20, -38)
    local color = C.Swatches(page, quick, each, "THEME", themeChoices(), getter(db, "theme"), setter(db, "theme"))
    color:SetPoint("TOPRIGHT", quick, "TOPRIGHT", -20, -10)

    local go = C.Button(frame, 150, 38, "WELCOME_GO", "main", function() window:Hide() end)
    go:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 30, 24)
    page:Add(go.Refresh)
    local see
    see = C.Button(frame, 190, 38, nil, "plain", function()
        combat = not combat
        touch()
    end)
    see:SetPoint("LEFT", go, "RIGHT", 10, 0)
    page:Add(function() see.text:SetText(combat and L.WELCOME_REST or L.WELCOME_COMBAT) end)
    local detail = C.Button(frame, 250, 38, "WELCOME_DETAIL", "plain", function()
        shown.page = "hud"
        touch()
    end)
    detail:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -30, 24)
    return page
end

---------------------------------------------------------------------------
-- The preview side, shared by "My HUD" and "Appearance"
---------------------------------------------------------------------------
-- Every part has its button under the drawing: it can be opened when it is off,
-- or when another one stands at the same place.
local PARTS = { "castbar", "buffs", "tiles", "combo", "energy", "swing", "main", "util", "items", "poisons", "trinket", "pvp", "free" }
local CHIP_COLUMNS, CHIP_HEIGHT, CHIP_GAP = 3, 20, 4
local LIST_HEIGHT = math.ceil(#PARTS / CHIP_COLUMNS) * (CHIP_HEIGHT + CHIP_GAP)
local function partList(page, parent, bottom)
    local width = (STAGE - 32 - (CHIP_COLUMNS - 1) * CHIP_GAP) / CHIP_COLUMNS
    local chips = {}
    for i, key in ipairs(PARTS) do
        local b = C.Button(parent, width, CHIP_HEIGHT, "CHIP_" .. key, "stage", function() selectPart(key) end)
        b.opens, b.tip, b.tipLine = key, "PART_" .. key, "DESC_" .. key
        b.text:SetPoint("LEFT", b, "LEFT", 16, 0)
        b.dot = C.Disc(b, 6, "OVERLAY")
        b.dot:SetPoint("LEFT", b, "LEFT", 7, 0)
        chips[i] = b
    end
    page:Add(function()
        local list = {}
        for _, b in ipairs(chips) do
            local there = b.opens ~= "free" or #ns.Edit.RowItems("free") > 0
            b:SetShown(there)
            if there then list[#list + 1] = b end
        end
        local lines = math.ceil(#list / CHIP_COLUMNS)
        for i, b in ipairs(list) do
            local column, line = (i - 1) % CHIP_COLUMNS, math.floor((i - 1) / CHIP_COLUMNS)
            b:ClearAllPoints()
            b:SetPoint("BOTTOMLEFT", parent, "BOTTOMLEFT", 16 + column * (width + CHIP_GAP), bottom + (lines - 1 - line) * (CHIP_HEIGHT + CHIP_GAP))
            local chosen, on = shown.page == "hud" and shown.part == b.opens, b.opens == "free" or ns.db.modules[b.opens]
            b:SetOn(chosen)
            local color = chosen and COLORS.dark or on and { C.Accent() } or COLORS.track
            b.dot:SetVertexColor(color[1], color[2], color[3])
            if not on and not chosen then b.text:SetTextColor(COLORS.soft[1], COLORS.soft[2], COLORS.soft[3]) end
        end
    end)
end

local function buildStage(parent)
    local FOOT = 88
    stage = CreateFrame("Frame", nil, parent)
    stage:SetSize(STAGE, HEIGHT - HEAD)
    stage:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, -HEAD)
    local ground = stage:CreateTexture(nil, "BACKGROUND", nil, -4)
    ground:SetTexture(UI.WHITE)
    ground:SetVertexColor(COLORS.stage[1], COLORS.stage[2], COLORS.stage[3])
    ground:SetPoint("TOPLEFT", stage, "TOPLEFT", 0, 0)
    ground:SetPoint("BOTTOMRIGHT", stage, "BOTTOMRIGHT", 0, FOOT)

    local foot = CreateFrame("Frame", nil, stage)
    foot:SetSize(STAGE, FOOT)
    foot:SetPoint("BOTTOMLEFT", stage, "BOTTOMLEFT", 0, 0)
    C.Fill(C.Round(foot, 10), COLORS.stageFoot)
    for _, cover in ipairs({ { "TOPLEFT", "BOTTOMRIGHT", 0, 12 }, { "TOPRIGHT", "BOTTOMLEFT", 12, 0 } }) do
        -- Only the corner at the edge of the window is round.
        local t = foot:CreateTexture(nil, "BACKGROUND", nil, 1)
        t:SetTexture(UI.WHITE)
        t:SetVertexColor(COLORS.stageFoot[1], COLORS.stageFoot[2], COLORS.stageFoot[3])
        t:SetPoint(cover[1], foot, cover[1], 0, 0)
        if cover[3] > 0 then t:SetSize(cover[3], FOOT) else t:SetSize(STAGE, FOOT - cover[4]) end
    end

    local hint = C.Label(stage, 12, { 0.90, 0.83, 0.77 })
    hint:SetPoint("TOP", stage, "TOP", 0, -14)
    hint:SetWidth(STAGE - 116)
    hint:SetJustifyH("CENTER")
    local hovered

    preview = Preview.New(stage, STAGE - 12, HEIGHT - HEAD - FOOT - 38 - 20 - LIST_HEIGHT, {
        onPart = selectPart,
        onWheel = magnify,
        onHover = function(key)
            hovered = key
            hint:SetText(key and L["PART_" .. key] or L.HUD_HINT)
        end,
        onIcon = function(key, item)
            if not shown.order then
                selectPart(key)
                return
            end
            local rowName = key
            if key == "util" and shown.state == "stealth" and #ns.Edit.RowItems("opener") > 0 then rowName = "opener" end
            pick(rowName, item)
        end,
    })
    preview.frame:SetPoint("TOP", stage, "TOP", 0, -38)
    local short = C.Label(stage, 10, { 0.66, 0.58, 0.52 }, "PREVIEW_SHORT")
    short:SetPoint("BOTTOM", stage, "BOTTOM", 0, FOOT + LIST_HEIGHT + 8)
    short:SetWidth(STAGE - 16)
    short:SetJustifyH("CENTER")
    short:SetWordWrap(false)

    -- Zoom on the chosen part; the mouse wheel zooms where the cursor is.
    local closer = C.Button(stage, 24, 24, nil, "stage", function() preview:Center() magnify(1) end)
    closer.text:SetText("+")
    closer:SetPoint("TOPRIGHT", stage, "TOPRIGHT", -10, -9)
    closer.tip = "ZOOM_IN"
    closer.tipLine = "ZOOM_TIP"
    local further = C.Button(stage, 24, 24, nil, "stage", function() magnify(-1) end)
    further.text:SetText("-")
    further:SetPoint("RIGHT", closer, "LEFT", -4, 0)
    further.tip = "ZOOM_OUT"
    further.tipLine = "ZOOM_TIP"

    local page = C.NewPage()
    partList(page, stage, FOOT + 8)
    local states = C.Segments(page, foot, STAGE - 32, { { "rest", "STATE_rest" }, { "combat", "STATE_combat" }, { "stealth", "STATE_stealth" } },
        function() return shown.state end, function(v) shown.state, shown.back = v, nil touch() end)
    states:SetPoint("TOP", foot, "TOP", 0, -12)
    local move
    move = C.Button(foot, STAGE - 32, 30, nil, "stage", function()
        if ns.db.locked then
            ns.db.locked = false
            shown.moving = true
            window:Hide()
        else
            ns.db.locked = true
        end
        ns.Fire("LOCK", ns.db.locked)
    end)
    move:SetPoint("TOP", states, "BOTTOM", 0, -8)
    page:Add(function()
        move.text:SetText(ns.db.locked and L.MOVE_MOUSE or L.MOVE_LOCK)
        move:SetOn(not ns.db.locked)
        hint:SetText(hovered and L["PART_" .. hovered] or L.HUD_HINT)
        local hud = shown.page == "hud"
        closer:SetShown(hud and shown.magnify < MAX_MAGNIFY)
        further:SetShown(hud and shown.magnify > 1)
        -- Under "Appearance": the real opacity, and the real size as far as
        -- it fits.
        local opacity, zoom = 1, nil
        if not hud then
            opacity = shown.state == "rest" and ns.db.alphaIdle or ns.db.alphaCombat
            zoom = ns.db.scale
        end
        preview:Draw({ state = shown.state, all = hud, selected = hud and shown.part or nil, arrange = hud and shown.order,
            picked = shown.picked and shown.picked.itemID, opacity = opacity, zoom = zoom,
            magnify = hud and shown.magnify or 1 })
        short:SetShown(preview.shortened)
    end)
    stage.page = page
end

---------------------------------------------------------------------------
-- Window
---------------------------------------------------------------------------
local BUILDERS = { hud = buildHud, look = buildLook, more = buildMore, share = buildShare, welcome = buildWelcome }

local function openPage(name)
    local entry = pages[name]
    if not entry then
        local frame = CreateFrame("Frame", nil, window)
        frame:SetPoint("TOPLEFT", window, "TOPLEFT", 0, name == "welcome" and 0 or -HEAD)
        frame:SetPoint("BOTTOMRIGHT", window, "BOTTOMRIGHT", 0, 0)
        entry = { frame = frame }
        entry.page, entry.scroll = BUILDERS[name](frame)
        pages[name] = entry
        touch()                 -- text heights are only sure once drawn
    end
    for key, other in pairs(pages) do other.frame:SetShown(key == name) end
    return entry
end

refreshNow = function()
    dirty = false
    if not window or not window:IsShown() then return end
    -- The free icons may all have gone back to their rows.
    if shown.part == "free" and #ns.Edit.RowItems("free") == 0 then
        shown.part, shown.order, shown.picked = "main", false, nil
    end
    local entry = openPage(shown.page)
    local welcome = shown.page == "welcome"
    window.head:SetShown(not welcome)
    stage:SetShown(shown.page == "hud" or shown.page == "look")
    if not welcome then window.headPage:Refresh() end
    if stage:IsShown() then stage.page:Refresh() end
    entry.page:Refresh()
end

local function createWindow()
    window = CreateFrame("Frame", "SurinOptions", UIParent)
    window:SetSize(WIDTH, HEIGHT)
    window:SetPoint("CENTER", UIParent, "CENTER", 0, 30)
    window:SetFrameStrata("DIALOG")
    window:SetMovable(true)
    window:EnableMouse(true)
    window:RegisterForDrag("LeftButton")
    window:SetClampedToScreen(true)
    window:SetScript("OnDragStart", window.StartMoving)
    window:SetScript("OnDragStop", window.StopMovingOrSizing)
    C.Fill(C.Round(window, 10, -7), COLORS.ground)
    UI.Shadow(window, 12, 0.8)
    if type(UISpecialFrames) == "table" then table.insert(UISpecialFrames, "SurinOptions") end

    local head = CreateFrame("Frame", nil, window)
    head:SetSize(WIDTH, HEAD)
    head:SetPoint("TOPLEFT", window, "TOPLEFT", 0, 0)
    C.Fill(C.Round(head, 10), COLORS.header)
    local flat = head:CreateTexture(nil, "BACKGROUND", nil, 1)
    flat:SetTexture(UI.WHITE)
    flat:SetVertexColor(COLORS.header[1], COLORS.header[2], COLORS.header[3])
    flat:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, 12)
    flat:SetPoint("BOTTOMRIGHT", head, "BOTTOMRIGHT", 0, 0)
    window.head = head
    local page = C.NewPage()
    window.headPage = page
    local title = C.Label(head, 20, COLORS.text)
    title:SetPoint("LEFT", head, "LEFT", 18, 0)
    title:SetText("Surin")
    local tabs = C.Segments(page, head, 330, { { "hud", "TAB_HUD" }, { "look", "TAB_LOOK" }, { "more", "TAB_MORE" } },
        function() return shown.page == "share" and "more" or shown.page end, function(name)
            shown.page = name
            shown.adding = nil
            if name == "hud" then showState(shown.part) else setOrder(false) end
            touch()
        end, 32)
    tabs:SetPoint("LEFT", head, "LEFT", 86, 0)
    window.tabs = tabs
    -- Detected build and version; in combat, why nothing changes yet.
    local info = C.Label(head, 11, COLORS.soft)
    info:SetPoint("RIGHT", head, "RIGHT", -52, 0)
    info:SetWidth(330)
    info:SetJustifyH("RIGHT")
    page:Add(function()
        if ns.InCombat() or ns.RebuildPending() then
            info:SetText(L.COMBAT_DEFER)
            info:SetTextColor(COLORS.warn[1], COLORS.warn[2], COLORS.warn[3])
        else
            info:SetText(L.BUILD .. " : " .. (ns.build and ns.build.label or L.BUILD_NONE) .. "    v" .. ns.version)
            info:SetTextColor(COLORS.soft[1], COLORS.soft[2], COLORS.soft[3])
        end
    end)

    buildStage(window)
    local close = C.Button(window, 26, 26, nil, "plain", function() window:Hide() end)
    close.text:SetText("X")
    close:SetPoint("TOPRIGHT", window, "TOPRIGHT", -14, -12)
    close:SetFrameLevel(window:GetFrameLevel() + 20)

    window:SetScript("OnShow", touch)
    window:SetScript("OnHide", C.HideTip)
    window:SetScript("OnUpdate", function() if dirty then refreshNow() end end)
    window:Hide()
end

-- what: nil = open or close, "layout" = sort the icons, "welcome", "share".
local function open(what)
    if not window then createWindow() end
    shown.moving, shown.trying, shown.adding = false, false, nil
    if what == "layout" then
        shown.page, shown.order, shown.picked = "hud", true, nil
        if not ICON_PARTS[shown.part] or shown.part == "free" then shown.part = "main" end
    elseif what == "welcome" or what == "share" then
        shown.page = what
    elseif window:IsShown() then
        -- /surin while the welcome page is up: on to the settings.
        if shown.page ~= "welcome" then
            window:Hide()
            return
        end
        shown.page = "hud"
    elseif shown.page == "welcome" then
        shown.page = "hud"
    end
    -- Never higher than the screen.
    local room = ns.Num(ns.Call(UIParent.GetHeight, UIParent))
    if room and room > 0 then window:SetScale(math.min(1, (room - 20) / HEIGHT)) end
    window:Show()
    refreshNow()
end

ns.Listen("OPTIONS", open)
local function follow()
    if window and window:IsShown() then touch() end
end
ns.Listen("OPTIONS_REFRESH", follow)
ns.Listen("LAYOUT_DONE", follow)
ns.Listen("COMBAT", follow)
ns.Listen("TEST", function(on)
    if on or not shown.trying then return end
    shown.trying = false
    if window and not window:IsShown() and not ns.InCombat() then
        window:Show()
        refreshNow()
    end
end)
-- "Move with the mouse" closes the window: it comes back once the player is
-- done, where it was.
ns.Listen("LOCK", function(locked)
    if locked and shown.moving and window and not window:IsShown() then
        window:Show()
        refreshNow()
    end
    if locked then shown.moving = false end
end)

-- First time on this character: the welcome page, a few seconds after the
-- HUD, when the player is not fighting.
local waited = 0
ns.Every(1, "welcome", function()
    if ns.db.welcomed then return end
    -- A new character starts with a cinematic: the game hides its interface.
    if ns.Bool(ns.Call(UIParent.IsVisible, UIParent)) == false then
        waited = 0
        return
    end
    waited = waited + 1
    if waited < 4 or not ns.CanLayout() or ns.state.combat then return end
    ns.db.welcomed = true
    if not (window and window:IsShown()) then open("welcome") end
end)
