-- Surin: edit mode (/surin unlock, or "Lock the HUD" unticked).
--   handle above the HUD   drag = move the whole HUD, wheel = scale,
--                          right-click = lock
--   a reminder             the same, without the rows (it comes and goes)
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
    local best, bestDistance
    for _, container in ipairs(candidates) do
        local f = container.frame
        if container.enabled and f and f:IsShown() then
            local left, right, top, bottom = f:GetLeft(), f:GetRight(), f:GetTop(), f:GetBottom()
            if left and right and top and bottom
                and cx >= left - 30 and cx <= right + 30 and cy >= bottom - 10 and cy <= top + 10 then
                local distance = math.abs(cy - (top + bottom) / 2)
                if not best or distance < bestDistance then best, bestDistance = container, distance end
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
    return true
end

-- Drop of a dragged frame onto a row: finds the item under the cursor.
local function dropInRow(frame, container, cx, cy)
    local before
    for _, item in ipairs(displayed(container)) do
        if item ~= frame then
            local ix, iy = item:GetCenter()
            local half = (item:GetHeight() or 0) / 2 + 2
            -- Before this item: in columns, in a column left of it, or above
            -- its middle in its column; in rows, on a line above it, or left
            -- of it on its line.
            local isBefore
            if container.vertical then
                isBefore = ix and iy and (cx < ix - half or (cx <= ix + half and cy > iy))
            else
                isBefore = ix and iy and (cy > iy + half or (cy >= iy - half and cx < ix))
            end
            if isBefore then
                before = item.itemID
                break
            end
        end
    end
    local rowName = container.key
    if rowName == "util" and container.activeSet == "opener" then rowName = "opener" end
    Edit.MoveTo(frame.itemID, frame.extra, rowName, before)
end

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

-- A reminder comes and goes: it never joins a row, whose icons would shift
-- each time. Dropped on its block it goes back in, anywhere else it is free.
local function dropReminder(frame, cx, cy)
    local block = ns.modules.poisons.frame
    local left, right, top, bottom = block:GetLeft(), block:GetRight(), block:GetTop(), block:GetBottom()
    if left and right and top and bottom and cx >= left and cx <= right and cy >= bottom and cy <= top then
        ns.SetPlace(frame.itemID, nil)
    else
        dropFree(frame)
    end
end

local function finishDrag(frame, kind)
    if ns.InCombat() then
        ns.RequestRebuild()
        return
    end
    local cx, cy = cursor()
    if kind == "reminder" then
        dropReminder(frame, cx, cy)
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
        dragging = self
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

-- Saves where a dragged row was dropped: its top-left corner, from the
-- HUD's top centre (both in the HUD's own units).
local function saveRowPlace(row)
    local left, top = row.frame:GetLeft(), row.frame:GetTop()
    local rx = root:GetCenter()
    local rtop = root:GetTop()
    if not (left and top and rx and rtop) then return end
    local layout = ns.RowLayout(row.key)
    if layout.mode ~= "row" then layout.mode = "column" end        -- dragged out of the HUD
    layout.x = math.floor(left - rx + 0.5)
    layout.y = math.floor(top - rtop + 0.5)
end

local function rowHandle(row)
    local h = rowHandles[row.key]
    if h then return h end
    h = CreateFrame("Frame", nil, root)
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
        if not GameTooltip then return end
        GameTooltip:SetOwner(h, "ANCHOR_TOP")
        GameTooltip:SetText(L["ROW_" .. row.key])
        GameTooltip:AddLine(L.ROW_HANDLE_TIP, 0.6, 1, 0.75, true)
        GameTooltip:Show()
    end)
    h:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    rowHandles[row.key] = h
    return h
end

-- The reminders stand beside the HUD: their handle is always there.
local function showRowHandles(want)
    for _, key in ipairs(ROW_KEYS) do
        local row = ns.modules[key]
        local show = want and row and row.enabled and (row.detached or key == "poisons") and row.frame and row.frame:IsShown()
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
    local want = (not ns.db.locked) and not ns.InCombat() and not ns.state.combat and not ns.testing
    active = want
    for frame in pairs(Edit.items) do
        frame:EnableMouse(want or frame.clickable or false)
        frame:EnableMouseWheel(want and isFree(frame))
        frame.editEdge:SetShown(want)
    end
    showHandle(want)
    showRowHandles(want)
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
    else
        Edit.Sync()
    end
end)
