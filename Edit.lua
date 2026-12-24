-- Surin: edit mode (/surin unlock, or "Lock the HUD" unticked).
--   handle above the HUD   drag = move the whole HUD, wheel = scale,
--                          right-click = lock
--   a reminder             the same, without the rows (it comes and goes)
--   the target's cast, PvP drag = move, wheel = size, right-click = back above
--                          the HUD
--   any spell icon or tile drag onto a row = put it there, at that rank;
--                          drop anywhere else = free position;
--                          right-click = back to its automatic place;
--                          wheel on a free item = its size
-- Places are saved per build (Talents.GetPlace / SetPlace). Everything here
-- happens out of combat only: edit mode switches itself off when a fight
-- starts and comes back afterwards.
local _, ns = ...

local UI = ns.UI
local root = ns.root
local L = ns.L

local Edit = { items = {} }
ns.Edit = Edit

local active = false
local dragging
local handle, bounds

local function isFree(frame)
    return frame.place ~= nil and frame.place.row == "free"
end

-- Cursor position in the HUD's own units.
local function cursor()
    local x, y = GetCursorPosition()
    local scale = root:GetEffectiveScale()
    if not scale or scale <= 0 then scale = 1 end
    return x / scale, y / scale
end

---------------------------------------------------------------------------
-- Drop targets
---------------------------------------------------------------------------
local function containerAt(kind, cx, cy)
    local candidates
    if kind == "tile" then
        candidates = { ns.modules.tiles }
    else
        candidates = { ns.modules.main, ns.modules.util, ns.modules.items }
    end
    -- The one under the cursor, else the nearest. Rows may stand side by side,
    -- and one of several lines is as good as another anywhere on it.
    local best, bestDistance
    for _, container in ipairs(candidates) do
        local f = container.frame
        if container.enabled and f and f:IsShown() then
            local left, right, top, bottom = f:GetLeft(), f:GetRight(), f:GetTop(), f:GetBottom()
            if left and right and top and bottom then
                local dx, dy = math.max(left - cx, 0, cx - right), math.max(bottom - cy, 0, cy - top)
                local distance = dx + dy
                if dx <= 30 and dy <= 10 and (not best or distance < bestDistance) then best, bestDistance = container, distance end
            end
        end
    end
    return best
end

local function displayed(container)
    if container.inRow then return container.inRow end
    return (container.sets and container.sets[container.activeSet]) or {}
end

-- The items of a row as shown now, in order. rowName: "tiles", "main",
-- "util", "opener", "items" or "free".
function Edit.RowItems(rowName)
    local modules = ns.modules
    local out = {}
    local function add(list)
        for _, item in ipairs(list or {}) do out[#out + 1] = item end
    end
    if rowName == "tiles" then
        add(modules.tiles.inRow)
    elseif rowName == "main" then
        add(modules.main.sets and modules.main.sets.normal)
    elseif rowName == "util" then
        add(modules.util.sets and modules.util.sets.normal)
    elseif rowName == "items" then
        add(modules.items.sets and modules.items.sets.normal)
    elseif rowName == "opener" then
        add(modules.util.sets and modules.util.sets.opener)
    elseif rowName == "free" then
        add(modules.free and modules.free.sets and modules.free.sets.normal)
        for _, tile in ipairs(modules.tiles.shown or {}) do
            if tile.isFree then out[#out + 1] = tile end
        end
    end
    return out
end

-- Writes the rank of every item of a row.
local function writeOrder(list, rowName)
    for i, item in ipairs(list) do
        local place = ns.GetPlace(item.itemID) or {}
        place.order = i
        if rowName == "tiles" then
            place.row = nil
        elseif not item.extra then
            place.row = rowName
        end
        place.x, place.y, place.size = nil, nil, nil
        ns.SetPlace(item.itemID, place)
    end
end

-- Two items of a row change places; the others do not move.
function Edit.Swap(itemID, otherID, rowName)
    local list, at, with = {}, nil, nil
    for i, item in ipairs(Edit.RowItems(rowName)) do
        list[i] = { itemID = item.itemID, extra = item.extra }
        if item.itemID == itemID then at = i elseif item.itemID == otherID then with = i end
    end
    if not (at and with) then return false end
    list[at], list[with] = list[with], list[at]
    writeOrder(list, rowName)
    return true
end

-- Puts an item into a row, in front of `beforeItemID` (nil = at the end),
-- then writes the new rank of every item of that row. Returns false when
-- the item cannot go there (a tile in a spell row, a spell in the tiles, or
-- an opener copy outside the openers).
function Edit.MoveTo(itemID, isExtra, rowName, beforeItemID)
    if rowName == "free" then return false end
    local isTile = string.sub(itemID, 1, 5) == "tile:"
    if isTile ~= (rowName == "tiles") then return false end
    if isExtra and rowName ~= "opener" then return false end

    local list = {}
    for _, item in ipairs(Edit.RowItems(rowName)) do
        if item.itemID ~= itemID then list[#list + 1] = { itemID = item.itemID, extra = item.extra } end
    end
    local index = #list + 1
    if beforeItemID then
        for i, item in ipairs(list) do
            if item.itemID == beforeItemID then index = i break end
        end
    end
    table.insert(list, index, { itemID = itemID, extra = isExtra })
    writeOrder(list, rowName)
    return true
end

-- What letting go at cx, cy does in a row: the nearest icon, then "swap" when
-- the cursor is well inside an icon of the same row (each takes the place of
-- the other: nothing else moves, whatever the lines or columns), else
-- "before" or "after" it, along the line or down the column.
local INSIDE = 0.6            -- how much of the icon, in its middle, means "swap"
local function dropTarget(frame, container, cx, cy)
    local nearest, nearestGap, own
    for _, item in ipairs(displayed(container)) do
        if item == frame then
            own = true
        else
            local ix, iy = item:GetCenter()
            local half = (item:GetHeight() or 0) / 2
            if ix and iy then
                local gap = math.max(math.abs(cx - ix) - half, 0) + math.max(math.abs(cy - iy) - half, 0)
                if not nearest or gap < nearestGap then nearest, nearestGap = item, gap end
            end
        end
    end
    if not nearest then return nil end
    local ix, iy = nearest:GetCenter()
    local along = container.vertical and iy - cy or container.toLeft and ix - cx or cx - ix
    if own and nearestGap == 0 and math.abs(along) <= (nearest:GetHeight() or 0) / 2 * INSIDE then return nearest, "swap" end
    return nearest, along > 0 and "after" or "before"
end

local function dropInRow(frame, container, cx, cy)
    local target, how = dropTarget(frame, container, cx, cy)
    local rowName = container.key
    if rowName == "util" and container.activeSet == "opener" then rowName = "opener" end
    if how == "swap" then
        Edit.Swap(frame.itemID, target.itemID, rowName)
        return
    end
    -- In front of the target, or of the one that follows it.
    local before, passed = nil, false
    for _, item in ipairs(displayed(container)) do
        if item ~= frame then
            if passed or (item == target and how == "before") then before = item.itemID break end
            if item == target then passed = true end
        end
    end
    Edit.MoveTo(frame.itemID, frame.extra, rowName, before)
end

-- While an icon is held: a gold frame around the one it would change places
-- with, or a gold bar where it would go in.
local hint
local function hideHint() if hint then hint:Hide() end end
local function showHint(frame, kind)
    local cx, cy = cursor()
    local container = kind ~= "reminder" and containerAt(kind, cx, cy) or nil
    local target, how
    if container then target, how = dropTarget(frame, container, cx, cy) end
    if not target then hideHint() return end
    if not hint then
        hint = CreateFrame("Frame", nil, root)
        hint:SetFrameStrata("DIALOG")
        hint.bar = hint:CreateTexture(nil, "OVERLAY")
        hint.bar:SetAllPoints()
        hint.bar:SetColorTexture(1, 0.82, 0.25, 0.95)
        hint.frame = UI.Border(hint, 1, 0.82, 0.25, 1, "OVERLAY", -2)
        hint.inner = UI.Border(hint, 1, 0.82, 0.25, 1, "OVERLAY", -1)
        Edit.hint = hint
    end
    local size, swap = target:GetHeight() or 20, how == "swap"
    hint.how, hint.target = how, target
    hint.bar:SetShown(not swap)
    hint.frame:SetShown(swap)
    hint.inner:SetShown(swap)
    hint:ClearAllPoints()
    if swap then
        hint:SetAllPoints(target)
    elseif container.vertical then
        hint:SetSize(size, 3)
        hint:SetPoint("CENTER", target, how == "before" and "TOP" or "BOTTOM", 0, how == "before" and 1.5 or -1.5)
    else
        local left = (how == "before") ~= (container.toLeft or false)
        hint:SetSize(3, size)
        hint:SetPoint("CENTER", target, left and "LEFT" or "RIGHT", left and -1.5 or 1.5, 0)
    end
    hint:Show()
end
local dragKind
ns.EachFrame("dropHint", function()
    if dragging and active then showHint(dragging, dragKind) else hideHint() end
end)

local function dropFree(frame)
    local fx, fy = frame:GetCenter()
    local rx = root:GetCenter()
    local top = root:GetTop()
    if not (fx and fy and rx and top) then return end
    local place = ns.GetPlace(frame.itemID) or {}
    place.row = "free"
    -- Two reminders of a kind go together: the place is the first one's.
    place.x = math.floor(fx - rx - (frame.placeShift or 0) + 0.5)
    place.y = math.floor(fy - top + 0.5)
    ns.SetPlace(frame.itemID, place)
end

local function finishDrag(frame, kind)
    if ns.InCombat() then
        ns.RequestRebuild()
        return
    end
    local cx, cy = cursor()
    if kind == "reminder" then
        -- It comes and goes, so it never joins a row of spells, whose icons
        -- would shift each time: with the other reminders, or on its own.
        if not ns.modules.poisons:Drop(frame.kind, cx, cy) then dropFree(frame) end
        ns.RequestRebuild()
        ns.Fire("OPTIONS_REFRESH")
        return
    end
    local container = containerAt(kind, cx, cy)
    if frame.extra then
        -- A copy shown with the openers only moves within the openers.
        if container and container.key == "util" and container.activeSet == "opener" then
            dropInRow(frame, container, cx, cy)
        end
    elseif container then
        dropInRow(frame, container, cx, cy)
    else
        dropFree(frame)
    end
    ns.RequestRebuild()
end

---------------------------------------------------------------------------
-- Draggable items
---------------------------------------------------------------------------
function Edit.Register(frame, kind)
    if Edit.items[frame] then return end
    Edit.items[frame] = kind
    frame:SetMovable(true)
    frame:RegisterForDrag("LeftButton")
    frame:EnableMouse(false)
    -- Outline drawn just outside the icon while editing.
    local edge = UI.Border(frame.over or frame, 0.3, 1, 0.6, 0.95, "OVERLAY", -2)
    edge:SetShown(false)
    frame.editEdge = edge

    frame:SetScript("OnDragStart", function(self)
        if not active or ns.InCombat() then return end
        dragging, dragKind = self, kind
        self:SetFrameStrata("DIALOG")
        self:StartMoving()
    end)
    frame:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        self:SetFrameStrata(root:GetFrameStrata() or "MEDIUM")
        if dragging ~= self then return end
        dragging = nil
        finishDrag(self, kind)
    end)
    frame:SetScript("OnMouseUp", function(self, button)
        if not active or button ~= "RightButton" or ns.InCombat() then return end
        ns.SetPlace(self.itemID, nil)
        ns.RequestRebuild()
    end)
    frame:SetScript("OnMouseWheel", function(self, delta)
        if not active or not isFree(self) or ns.InCombat() then return end
        local place = ns.GetPlace(self.itemID)
        if not place then return end
        local size = place.size or self:GetWidth() or 32
        place.size = math.max(14, math.min(72, math.floor(size + 0.5) + (delta > 0 and 2 or -2)))
        ns.RequestRebuild()
    end)
    frame:SetScript("OnEnter", function(self)
        if not active then return end
        self.editEdge:SetColor(1, 0.85, 0.3, 1)
        if GameTooltip and self.editTitle then
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText(L[self.editTitle])
            GameTooltip:AddLine(L.EDIT_TIP_REMINDER, 0.6, 1, 0.75, true)
            GameTooltip:Show()
        end
        if GameTooltip and self.spellID then
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            local shown
            if self.item and self.item.slot then
                shown = pcall(GameTooltip.SetInventoryItem, GameTooltip, "player", self.item.slot)
            elseif self.item then
                shown = pcall(GameTooltip.SetItemByID, GameTooltip, self.item.itemID)
            else
                shown = pcall(GameTooltip.SetSpellByID, GameTooltip, self.spellID)
            end
            if not shown then GameTooltip:SetText("Surin") end
            GameTooltip:AddLine(L.EDIT_TIP, 0.6, 1, 0.75, true)
            GameTooltip:Show()
        end
    end)
    frame:SetScript("OnLeave", function(self)
        self.editEdge:SetColor(0.3, 1, 0.6, 0.95)
        if GameTooltip then GameTooltip:Hide() end
    end)
end

---------------------------------------------------------------------------
-- Handles of the detached icon rows: drag = move the row, right-click =
-- row / column, wheel = icon size, shift + wheel = icons per line.
---------------------------------------------------------------------------
local ROW_KEYS = { "main", "util", "items", "poisons" }
local ROW_SIZES = { main = { 20, 56 }, util = { 16, 48 }, items = { 16, 48 }, poisons = { 16, 40 } }
local rowHandles = {}

-- Saves where a dragged row was dropped: its top corner on the side that
-- stays, from the HUD's top centre (both in the HUD's own units).
local function saveRowPlace(row)
    local left, top = row.frame:GetLeft(), row.frame:GetTop()
    local rx = root:GetCenter()
    local rtop = root:GetTop()
    if not (left and top and rx and rtop) then return end
    local layout = ns.RowLayout(row.key)
    if layout.mode ~= "row" then layout.mode = "column" end        -- dragged out of the HUD
    if ns.GrowsLeft(row.key) then left = row.frame:GetRight() or left end
    layout.x = math.floor(left - rx + 0.5)
    layout.y = math.floor(top - rtop + 0.5)
end

local function newHandle()
    local h = CreateFrame("Frame", nil, root)
    h:SetHeight(12)
    h:SetFrameStrata("DIALOG")
    h:EnableMouse(true)
    h:EnableMouseWheel(true)
    h:RegisterForDrag("LeftButton")
    local back = h:CreateTexture(nil, "BACKGROUND")
    back:SetAllPoints()
    back:SetColorTexture(0.10, 0.36, 0.22, 0.92)
    UI.Border(h, 0.3, 1, 0.6, 0.95)
    local label = UI.Text(h, 9)
    label:SetPoint("CENTER", h, "CENTER", 0, 0)
    label:SetTextColor(0.75, 1, 0.85)
    h.label = label
    return h
end

local function rowHandle(row)
    local h = rowHandles[row.key]
    if h then return h end
    h = newHandle()
    row.frame:SetMovable(true)
    if row.frame.SetDontSavePosition then row.frame:SetDontSavePosition(true) end

    h:SetScript("OnDragStart", function()
        if not active or ns.InCombat() then return end
        h.moving = true
        row.frame:StartMoving()
    end)
    h:SetScript("OnDragStop", function()
        if not h.moving then return end
        h.moving = false
        row.frame:StopMovingOrSizing()
        if not ns.InCombat() then saveRowPlace(row) end
        ns.RequestRebuild()
    end)
    h:SetScript("OnMouseUp", function(_, button)
        if not active or button ~= "RightButton" or ns.InCombat() then return end
        local layout = ns.RowLayout(row.key)
        layout.mode = (layout.mode == "column") and "row" or "column"
        ns.RequestRebuild()
        ns.Fire("OPTIONS_REFRESH")
    end)
    h:SetScript("OnMouseWheel", function(_, delta)
        if not active or ns.InCombat() then return end
        if IsShiftKeyDown and IsShiftKeyDown() then
            -- Shift + wheel: icons per line / column (0 = automatic).
            local layout = ns.RowLayout(row.key)
            local n = (tonumber(layout.perLine) or 0) + (delta > 0 and 1 or -1)
            layout.perLine = math.max(0, math.min(20, n))
            ns.RequestRebuild()
            ns.Fire("OPTIONS_REFRESH")
            return
        end
        local sizes, range = ns.db.sizes, ROW_SIZES[row.key]
        local size = (sizes[row.key] or range[1]) + (delta > 0 and 2 or -2)
        sizes[row.key] = math.max(range[1], math.min(range[2], size))
        ns.RequestRebuild()
        ns.Fire("OPTIONS_REFRESH")
    end)
    h:SetScript("OnEnter", function()
        Edit.Spotlight(row.frame)
        if not GameTooltip then return end
        GameTooltip:SetOwner(h, "ANCHOR_TOP")
        GameTooltip:SetText(L["ROW_" .. row.key])
        GameTooltip:AddLine(L.ROW_HANDLE_TIP, 0.6, 1, 0.75, true)
        GameTooltip:Show()
    end)
    h:SetScript("OnLeave", function()
        Edit.Spotlight(nil)
        if GameTooltip then GameTooltip:Hide() end
    end)
    rowHandles[row.key] = h
    return h
end

-- The reminders stand beside the HUD: their handle is always there.
local function showRowHandles(want)
    for _, key in ipairs(ROW_KEYS) do
        local row = ns.modules[key]
        local show = want and row and row.enabled and (row.detached or key == "poisons") and row.inBlock ~= 0 and row.frame and row.frame:IsShown()
        if show then
            local h = rowHandle(row)
            h:ClearAllPoints()
            h:SetPoint("BOTTOMLEFT", row.frame, "TOPLEFT", 0, 3)
            h.label:SetText(L["ROW_" .. key])
            local textWidth = ns.Num(ns.Method(h.label, "GetStringWidth")) or 62
            h:SetWidth(math.max(textWidth + 8, row.frame:GetWidth() or 0))
            h:Show()
        elseif rowHandles[key] then
            if rowHandles[key].moving then
                rowHandles[key].moving = false
                row.frame:StopMovingOrSizing()
            end
            rowHandles[key]:Hide()
        end
    end
end
Edit.RowHandles = rowHandles

---------------------------------------------------------------------------
-- The target's cast and the PvP block: taken hold of anywhere, or by their handle
-- once they stand on their own, where something else may cover them.
---------------------------------------------------------------------------
local BLOCK_SIZES = { castbar = { 8, 24 }, pvp = { 10, 24 } }
local blocks = {}
ns.Listen("INIT", function()
    for key, range in pairs(BLOCK_SIZES) do
        local f = ns.modules[key].frame
        blocks[key] = f
        f:SetMovable(true)
        if f.SetDontSavePosition then f:SetDontSavePosition(true) end
        f:RegisterForDrag("LeftButton")
        f:EnableMouse(false)
        local edge = UI.Border(f.over or f, 0.3, 1, 0.6, 0.95, "OVERLAY", -2)
        edge:SetShown(false)
        f.editEdge = edge
        local h = newHandle()
        h:Hide()
        rowHandles[key] = h
        for _, grip in ipairs({ f, h }) do
            grip:SetScript("OnDragStart", function()
                if not active or ns.InCombat() then return end
                f.moving = true
                f:StartMoving()
            end)
            grip:SetScript("OnDragStop", function()
                if not f.moving then return end
                f.moving = false
                f:StopMovingOrSizing()
                if not ns.InCombat() then ns.PutBlock(key, true, true) end
                ns.RequestRebuild()
                ns.Fire("OPTIONS_REFRESH")
            end)
            grip:SetScript("OnMouseUp", function(_, button)
                if not active or button ~= "RightButton" or ns.InCombat() then return end
                ns.PutBlock(key, false)
                ns.RequestRebuild()
                ns.Fire("OPTIONS_REFRESH")
            end)
            grip:SetScript("OnMouseWheel", function(_, delta)
                if not active or ns.InCombat() then return end
                local sizes = ns.db.sizes
                sizes[key] = math.max(range[1], math.min(range[2], sizes[key] + (delta > 0 and 1 or -1)))
                ns.RequestRebuild()
                ns.Fire("OPTIONS_REFRESH")
            end)
            grip:SetScript("OnEnter", function()
                if not active then return end
                edge:SetColor(1, 0.85, 0.3, 1)
                if grip == h then Edit.Spotlight(f) end
                if not GameTooltip then return end
                GameTooltip:SetOwner(grip, "ANCHOR_TOP")
                GameTooltip:SetText(L["PART_" .. key])
                GameTooltip:AddLine(L.BLOCK_TIP, 0.6, 1, 0.75, true)
                GameTooltip:Show()
            end)
            grip:SetScript("OnLeave", function()
                edge:SetColor(0.3, 1, 0.6, 0.95)
                Edit.Spotlight(nil)
                if GameTooltip then GameTooltip:Hide() end
            end)
        end
    end
end)
local function showBlocks(want)
    for key, f in pairs(blocks) do
        local on = want and ns.modules[key].enabled and true or false
        if f.moving and not on then
            f.moving = false
            f:StopMovingOrSizing()
        end
        f:EnableMouse(on)
        f:EnableMouseWheel(on)
        f.editEdge:SetShown(on)
        local h = rowHandles[key]
        h:SetShown(on and ns.BlockPlace(key) ~= nil)
        if h:IsShown() then
            h.label:SetText(L["CHIP_" .. key])
            h:SetWidth((ns.Num(ns.Method(h.label, "GetStringWidth")) or 62) + 16)
            h:ClearAllPoints()
            h:SetPoint("BOTTOMLEFT", f, "TOPLEFT", 0, 3)
        end
    end
end

-- What stands at the same place as the block whose handle is under the mouse
-- fades, to see that one.
local function box(f)
    local left, right, top, bottom = f:GetLeft(), f:GetRight(), f:GetTop(), f:GetBottom()
    if left and right and top and bottom then return { left, right, top, bottom } end
    return nil
end
local function meet(a, b) return a and b and a[1] < b[2] and b[1] < a[2] and a[4] < b[3] and b[4] < a[3] end
local STACKABLE = { "main", "util", "items", "poisons", "pvp" }
function Edit.Spotlight(frame)
    local mine = frame and box(frame)
    for _, key in ipairs(STACKABLE) do
        local f = ns.modules[key].frame
        if f then f:SetAlpha(f ~= frame and mine and meet(mine, box(f)) and 0.2 or 1) end
    end
end

-- No handle over another one: they go up until there is room.
local STEP = 15
local HANDLE_ORDER = { "main", "util", "items", "poisons", "castbar", "pvp" }
local function spreadHandles()
    local taken = { box(handle) }
    for _, key in ipairs(HANDLE_ORDER) do
        local h = rowHandles[key]
        if h and h:IsShown() then
            local owner, up = ns.modules[key].frame, 3
            for _ = 1, #HANDLE_ORDER do
                local mine, free = box(h), true
                for _, other in ipairs(taken) do if meet(mine, other) then free = false end end
                if free then break end
                up = up + STEP
                h:ClearAllPoints()
                h:SetPoint("BOTTOMLEFT", owner, "TOPLEFT", 0, up)
            end
            taken[#taken + 1] = box(h)
        end
    end
end

---------------------------------------------------------------------------
-- Handle and outline of the HUD
---------------------------------------------------------------------------
local function createHandle()
    handle = CreateFrame("Frame", nil, root)
    handle:SetPoint("BOTTOMLEFT", root, "TOPLEFT", -8, 24)
    handle:SetPoint("BOTTOMRIGHT", root, "TOPRIGHT", 8, 24)
    handle:SetHeight(16)
    handle:SetFrameStrata("DIALOG")
    handle:EnableMouse(true)
    handle:EnableMouseWheel(true)
    handle:RegisterForDrag("LeftButton")
    local back = handle:CreateTexture(nil, "BACKGROUND")
    back:SetAllPoints()
    back:SetColorTexture(0.10, 0.36, 0.22, 0.92)
    UI.Border(handle, 0.3, 1, 0.6, 0.95)
    local label = UI.Text(handle, 10)
    label:SetPoint("CENTER", handle, "CENTER", 0, 0)
    label:SetTextColor(0.75, 1, 0.85)
    handle.label = label

    handle:SetScript("OnDragStart", function()
        if ns.InCombat() then return end
        root:StartMoving()
    end)
    handle:SetScript("OnDragStop", function()
        root:StopMovingOrSizing()
        ns.SavePosition()
        if not ns.InCombat() then ns.ApplyPosition() end
        ns.Fire("OPTIONS_REFRESH")
    end)
    handle:SetScript("OnMouseWheel", function(_, delta)
        if ns.InCombat() then return end
        local db = ns.db
        db.scale = math.max(0.5, math.min(2.5, db.scale + (delta > 0 and 0.05 or -0.05)))
        ns.ApplyPosition()
        ns.Fire("OPTIONS_REFRESH")
    end)
    handle:SetScript("OnMouseUp", function(_, button)
        if button == "RightButton" then
            ns.db.locked = true
            ns.Fire("LOCK", true)
        end
    end)

    -- "Done": leaves edit mode.
    local done = CreateFrame("Button", nil, handle)
    done:SetSize(64, 16)
    done:SetPoint("LEFT", handle, "RIGHT", 4, 0)
    local doneBack = done:CreateTexture(nil, "BACKGROUND")
    doneBack:SetAllPoints()
    doneBack:SetColorTexture(0.16, 0.5, 0.3, 0.95)
    UI.Border(done, 0.3, 1, 0.6, 0.95)
    local doneText = UI.Text(done, 10)
    doneText:SetPoint("CENTER", done, "CENTER", 0, 0)
    handle.doneText = doneText
    done:SetScript("OnClick", function()
        ns.db.locked = true
        ns.Fire("LOCK", true)
    end)

    -- Tinted outline of the HUD, with the how-to underneath. No mouse.
    bounds = CreateFrame("Frame", nil, root)
    bounds:SetPoint("TOPLEFT", root, "TOPLEFT", -8, 8)
    bounds:SetPoint("BOTTOMRIGHT", root, "BOTTOMRIGHT", 8, -8)
    bounds:SetFrameLevel(math.max(0, root:GetFrameLevel() - 1))
    local tint = bounds:CreateTexture(nil, "BACKGROUND")
    tint:SetAllPoints()
    tint:SetColorTexture(0.2, 0.9, 0.5, 0.08)
    UI.Border(bounds, 0.3, 1, 0.6, 0.45)
    local hint = UI.Text(bounds, 9)
    hint:SetPoint("TOP", bounds, "BOTTOM", 0, -6)
    hint:SetWidth(320)
    hint:SetJustifyH("CENTER")
    hint:SetTextColor(0.75, 1, 0.85)
    bounds.hint = hint
end

local function showHandle(show)
    if not handle then
        if not show then return end
        createHandle()
    end
    -- Above what stands over the HUD.
    local up = math.max(24, ns.modules.pvp:Over() + 8)
    handle:ClearAllPoints()
    handle:SetPoint("BOTTOMLEFT", root, "TOPLEFT", -8, up)
    handle:SetPoint("BOTTOMRIGHT", root, "TOPRIGHT", 8, up)
    handle.label:SetText(L.EDIT_HANDLE)
    handle.doneText:SetText(L.EDIT_DONE)
    bounds.hint:SetText(L.EDIT_HINT)
    handle:SetShown(show)
    bounds:SetShown(show)
end

---------------------------------------------------------------------------
-- On / off
---------------------------------------------------------------------------
function Edit.Sync()
    local want = (not ns.db.locked) and not ns.InCombat() and not ns.state.combat and not ns.demo
    active = want
    for frame in pairs(Edit.items) do
        frame:EnableMouse(want or frame.clickable or false)
        frame:EnableMouseWheel(want and isFree(frame))
        frame.editEdge:SetShown(want)
    end
    showHandle(want)
    showRowHandles(want)
    showBlocks(want)
    if want then spreadHandles() else Edit.Spotlight(nil) end
end

function Edit.IsActive()
    return active
end
function Edit.IsDragging()
    return dragging ~= nil
end

ns.Listen("LOCK", function(locked)
    if not locked and ns.InCombat() then ns.Print(L.COMBAT_DEFER) end
    Edit.Sync()
end)
ns.Listen("LAYOUT_DONE", Edit.Sync)
ns.Listen("TEST", Edit.Sync)
ns.Listen("COMBAT", function(inCombat)
    if inCombat then
        -- This runs before the combat lockdown starts: put things back now.
        root:StopMovingOrSizing()
        if dragging then
            dragging:StopMovingOrSizing()
            dragging:SetFrameStrata(root:GetFrameStrata() or "MEDIUM")
            dragging = nil
            ns.RequestRebuild()
        end
        active = false
        for frame in pairs(Edit.items) do
            frame:EnableMouse(false)
            frame:EnableMouseWheel(false)
            frame.editEdge:SetShown(false)
        end
        showHandle(false)
        showRowHandles(false)
        showBlocks(false)
        Edit.Spotlight(nil)
    else
        Edit.Sync()
    end
end)
