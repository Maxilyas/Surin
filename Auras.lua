-- Surin: buffs and debuffs.
--
--   tiles  fixed slots for what the build maintains (Slice and Dice, Venom,
--          Rupture, Garrote, Hemorrhage, Death Mark, Expose Armor, poison)
--   buffs  a flow of the active short buffs (left) and of the crowd control
--          on the target (right)
--
-- In combat Forever hides aura data from addons, the player's own buffs
-- included. Two display paths:
--   native  the game's own aura container (Blizzard_AuraContainer) draws the
--           icon, sweep, time and stacks inside buttons we only decorate.
--           Exact: it follows misses, refreshes and target swaps.
--   model   timers estimated from the player's own casts (see State.lua).
--           Used when the native path is unavailable or switched off, and
--           for the preview.
-- A dim placeholder sits under every native button: while the effect is up
-- the opaque button covers it, so "missing" needs no hidden data either.
local _, ns = ...

local UI = ns.UI
local Call, Method = ns.Call, ns.Method
local GetTime = GetTime

local tilesModule = { key = "tiles" }
local flowModule = { key = "buffs" }
ns.modules.tiles = tilesModule
ns.modules.buffs = flowModule

local tiles = {}             -- aura key -> placeholder icon (with model visuals)
local native = {             -- native path state
    tried = false, ok = false,
    slots = {},              -- aura key -> { button, parts }
    boxes = {},              -- name -> container
    groups = {},             -- "buffs" / "cc" -> { box, key, parts = {} }
}
local notes = {}
ns.auraNotes = notes
local mode = "model"

local SAFE_TEMPLATE = "DisableUntrustedLayoutScriptsTemplate"

---------------------------------------------------------------------------
-- Native path
---------------------------------------------------------------------------
local function note(what, err)
    if notes[what] == nil then
        notes[what] = ns.IsSecret(err) and "secret error" or tostring(err)
    end
end

-- Child frames of a native button must not run untrusted layout scripts.
local function childFrame(kind, parent, template)
    local candidates = template and { template .. ", " .. SAFE_TEMPLATE, template } or { SAFE_TEMPLATE }
    for _, name in ipairs(candidates) do
        local ok, frame = pcall(CreateFrame, kind, nil, parent, name)
        if ok and frame then return frame end
    end
    local ok, frame = pcall(CreateFrame, kind, nil, parent)
    if ok and frame then return frame end
    return nil
end

local colorCurve
local function durationColorOptions()
    if colorCurve == false then return nil end
    if not colorCurve then
        colorCurve = false
        local property = Enum and Enum.DurationTextBindingProperty and Enum.DurationTextBindingProperty.RemainingDuration
        if C_CurveUtil and C_CurveUtil.CreateColorCurve and CreateColor and property ~= nil then
            local ok, curve = pcall(C_CurveUtil.CreateColorCurve)
            if ok and curve then
                local built = pcall(function()
                    if Enum.LuaCurveType and Enum.LuaCurveType.Step ~= nil then curve:SetType(Enum.LuaCurveType.Step) end
                    curve:AddPoint(0, CreateColor(1, 0.28, 0.22, 1))
                    curve:AddPoint(3, CreateColor(1, 0.84, 0.30, 1))
                    curve:AddPoint(6, CreateColor(1, 1, 1, 1))
                end)
                if built then colorCurve = { curve = curve, property = property } end
            end
        end
    end
    if not colorCurve then return nil end
    return { textColor = { curve = colorCurve.curve, property = colorCurve.property } }
end

-- Decorates one native aura button. Everything is bound once, here: in
-- combat the button cannot be touched by addon code.
local function styleNative(button, size, tag)
    local parts = {}
    local function try(step, fn, ...)
        local ok, err = pcall(fn, ...)
        if not ok then note(tag .. " " .. step, err) end
        return ok
    end
    try("size", button.SetSize, button, size, size)
    pcall(button.EnableMouse, button, false)

    local back = button:CreateTexture(nil, "BACKGROUND")
    back:SetAllPoints()
    back:SetColorTexture(0.02, 0.02, 0.03, 1)

    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetPoint("TOPLEFT", 1, -1)
    icon:SetPoint("BOTTOMRIGHT", -1, 1)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    try("icon", button.SetIcon, button, icon)

    local r, g, b = UI.ThemeAccent()
    parts.border = UI.Border(button, r, g, b, 1)

    local textParent = button
    local cd = childFrame("Cooldown", button, "CooldownFrameTemplate")
    if cd then
        cd:SetAllPoints(icon)
        Method(cd, "SetReverse", true)
        Method(cd, "SetDrawEdge", false)
        Method(cd, "SetDrawBling", false)
        Method(cd, "SetHideCountdownNumbers", true)
        Method(cd, "SetSwipeColor", 0, 0, 0, 0.72)
        if not try("cooldown", button.SetDurationCooldown, button, cd) then Method(cd, "Hide") end
        local over = childFrame("Frame", button)
        if over then
            over:SetAllPoints()
            Method(over, "SetFrameLevel", (ns.Num(Call(cd.GetFrameLevel, cd)) or 1) + 2)
            textParent = over
        end
    end

    local duration = textParent:CreateFontString(nil, "OVERLAY")
    UI.SetFont(duration, math.max(9, math.floor(size * 0.40)))
    duration:SetPoint("BOTTOM", button, "BOTTOM", 0, 2)
    parts.duration = duration
    local options = durationColorOptions()
    if not (options and pcall(button.SetDurationText, button, duration, options)) then
        if not pcall(button.SetDurationText, button, duration, {}) then
            if not try("text", button.SetDurationText, button, duration) then duration:Hide() end
        end
    end

    local count = textParent:CreateFontString(nil, "OVERLAY")
    UI.SetFont(count, math.max(8, math.floor(size * 0.34)))
    count:SetPoint("TOPRIGHT", button, "TOPRIGHT", -1, -1)
    count:SetTextColor(1, 0.9, 0.5)
    parts.count = count
    if not try("count", button.SetApplicationCount, button, count) then count:Hide() end
    return parts
end

-- The game's aura buttons, and everything created inside them, are closed
-- to addon code while auras are hidden: in combat, and for the whole of a
-- restricted place such as a battleground. Touching them then raises an
-- error, so they are only set up, resized or moved when nothing is
-- restricted; what could not be done is redone when the restriction ends.
local function canTouchNative()
    return ns.Restriction() == nil
end

local function resizeNative(button, parts, size)
    if not canTouchNative() then
        native.stale = true
        return
    end
    pcall(function()
        button:SetSize(size, size)
        if parts then
            if parts.duration then UI.SetFont(parts.duration, math.max(9, math.floor(size * 0.40))) end
            if parts.count then UI.SetFont(parts.count, math.max(8, math.floor(size * 0.34))) end
            if parts.border then parts.border:SetColor(UI.ThemeAccent()) end
        end
    end)
end

local function anchorNative(button, tile)
    if not canTouchNative() then
        native.stale = true
        return
    end
    pcall(function()
        button:ClearAllPoints()
        button:SetPoint("CENTER", tile, "CENTER", 0, 0)
    end)
end

local function newBox(name, unit)
    local ok, box = pcall(CreateFrame, "AuraContainer", nil, ns.root, "CustomAuraContainerTemplate")
    if not ok or not box then
        note("container " .. name, box)
        return nil
    end
    for _, method in ipairs({ "AddAuraSlot", "AddAuraGroup", "SetUnit", "SetEnabled" }) do
        if type(box[method]) ~= "function" then
            note("container " .. name, "missing method " .. method)
            Method(box, "Hide")
            return nil
        end
    end
    Method(box, "SetEnabled", false)
    Method(box, "EnableMouse", false)
    box:SetSize(1, 1)
    box:SetPoint("TOPLEFT", ns.root, "TOPLEFT", 0, 0)
    Method(box, "SetFrameLevel", ns.root:GetFrameLevel() + 20)
    native.boxes[name] = box
    native[name .. "Unit"] = unit
    return box
end

local function idMap(ids, extra)
    local map = {}
    for _, id in ipairs(ids) do map[id] = true end
    if extra then for _, id in ipairs(extra) do map[id] = true end end
    return map
end

local function flowIDs(flow)
    local ids = {}
    for _, def in pairs(ns.AURAS) do
        if def.flow == flow then
            for _, id in ipairs(def.ids) do ids[#ids + 1] = id end
        end
    end
    return ids
end

local function addSlot(box, key, def, size)
    local filter = def.unit == "player" and "HELPFUL|PLAYER" or "HARMFUL|PLAYER"
    local candidate = { includeSpellIDs = idMap(def.ids) }
    if def.unit == "target" then candidate.isFromPlayerOrPlayerPet = true end
    local parts
    local ok, button = pcall(box.AddAuraSlot, box, "surin_" .. key, filter, {
        candidateFilters = candidate,
        sortMethod = AuraContainerSortMethod.ExpirationOnly,
        initializeFrame = function(b)
            local styled, result = pcall(styleNative, b, size, key)
            if styled then parts = result else note(key .. " style", result) end
        end,
    })
    if not ok or not button then
        note("slot " .. key, button)
        return nil
    end
    native.slots[key] = { button = button, parts = parts, box = box, slotKey = "surin_" .. key }
    return native.slots[key]
end

local function addGroup(box, flow, unit, size, name)
    local filter = unit == "player" and "HELPFUL|PLAYER" or "HARMFUL|PLAYER"
    local extra = (flow == "buffs") and ns.ParseIDs(ns.db.customBuffs) or nil
    local candidate = { includeSpellIDs = idMap(flowIDs(flow), extra) }
    if unit ~= "player" then candidate.isFromPlayerOrPlayerPet = true end
    local group = { box = box, key = "surin_" .. (name or flow), parts = {}, size = size }
    local ok, err = pcall(box.AddAuraGroup, box, group.key, filter, {
        maxFrameCount = 8,
        candidateFilters = candidate,
        sortMethod = AuraContainerSortMethod.ExpirationOnly,
        layout = { elementWidth = size, elementHeight = size, elementSpacing = 3 },
        initializeFrame = function(b)
            local styled, result = pcall(styleNative, b, size, flow)
            if styled then group.parts[#group.parts + 1] = { button = b, parts = result } else note(flow .. " style", result) end
        end,
    })
    if not ok then
        note("group " .. flow, err)
        return nil
    end
    native.groups[name or flow] = group
    return group
end

local function enableBox(name)
    local box = native.boxes[name]
    if not box then return end
    Method(box, "SetUnit", native[name .. "Unit"])
    Method(box, "SetEnabled", true)
    Method(box, "UpdateAllAuras")
end

-- Creates the containers once (out of combat). Returns true when usable.
local function ensureNative()
    if native.tried then return native.ok end
    native.tried = true
    if not AuraContainerSortMethod and C_AddOns and C_AddOns.LoadAddOn then
        pcall(C_AddOns.LoadAddOn, "Blizzard_AuraContainer")
    end
    if not AuraContainerSortMethod then
        note("api", "Blizzard_AuraContainer not available")
        return false
    end
    local db = ns.db
    local playerSlots = newBox("playerSlots", "player")
    local targetSlots = newBox("targetSlots", "target")
    local playerFlow = newBox("playerFlow", "player")
    local targetFlow = newBox("targetFlow", "target")

    local slotCount = 0
    for _, key in ipairs(ns.TILE_ORDER) do
        local def = ns.AURAS[key]
        local box = (def.unit == "player") and playerSlots or targetSlots
        if box and addSlot(box, key, def, db.sizes.tiles) then slotCount = slotCount + 1 end
    end
    if playerFlow then addGroup(playerFlow, "buffs", "player", db.sizes.buffs) end
    if targetFlow then addGroup(targetFlow, "cc", "target", db.sizes.buffs) end

    for name in pairs(native.boxes) do enableBox(name) end
    native.ok = slotCount > 0
    return native.ok
end

-- The player's controls on the focus, over the left end of `host`. Returns true
-- when the game draws them.
function ns.FocusControls(host, size, on)
    local group = native.groups.focus
    if on and not group and mode == "native" and native.ok and not native.noFocus then
        if not canTouchNative() then
            native.stale = true
            return false
        end
        local box = newBox("focusFlow", "focus")
        group = box and addGroup(box, "cc", "focus", size, "focus")
        if not group then
            native.noFocus = true
            return false
        end
        enableBox("focusFlow")
    end
    if not group then return false end
    local live = on and mode == "native" or false
    Method(group.box, "SetAuraGroupEnabled", group.key, live)
    if not live then return false end
    if group.size ~= size then
        group.size = size
        Method(group.box, "SetAuraGroupLayout", group.key, { elementWidth = size, elementHeight = size, elementSpacing = 3 })
    end
    for _, entry in ipairs(group.parts) do resizeNative(entry.button, entry.parts, size) end
    Method(group.box, "ClearAllPoints")
    Method(group.box, "SetPoint", "TOPLEFT", host, "TOPLEFT", 2, 0)
    Method(group.box, "UpdateAllAuras")
    return true
end

local function setNativeVisible(visible)
    for _, box in pairs(native.boxes) do
        Method(box, "SetAlpha", visible and 1 or 0)
        Method(box, "SetEnabled", visible)
    end
end

local targetDirty, lastRefresh = false, 0
local function refreshTargetBoxes()
    if mode ~= "native" then return end
    Method(native.boxes.targetSlots, "UpdateAllAuras")
    Method(native.boxes.targetFlow, "UpdateAllAuras")
    Method(native.boxes.focusFlow, "UpdateAllAuras")
    targetDirty = false
    lastRefresh = GetTime()
end

---------------------------------------------------------------------------
-- Tiles (placeholders + model visuals)
---------------------------------------------------------------------------
local function usesModel(key)
    return ns.testing or mode == "model" or native.slots[key] == nil
end

local function formatLeft(text, left)
    if left >= 9.5 then
        text:SetFormattedText("%d", math.floor(left + 0.5))
        text:SetTextColor(1, 1, 1)
    elseif left >= 3 then
        text:SetFormattedText("%d", math.floor(left + 0.5))
        text:SetTextColor(1, 0.84, 0.30)
    else
        text:SetFormattedText("%.1f", left)
        text:SetTextColor(1, 0.28, 0.22)
    end
end

-- A finisher effect about to run out, with a combo point to refresh it: the
-- tile is highlighted while there is still time. The time left comes from
-- the player's own cast (the game hides it), on both display paths.
local EXPIRING = 3
local function aboutToExpire(tile)
    local key, def, state = tile.key, tile.def, ns.state
    if not (def.finisher and ns.TILE_MAINTAIN[key] and ns.db.glow.expiring) then return false end
    if ns.testing or not state.combat then return false end
    if def.unit == "target" and not state.hostile then return false end
    if state.cpReadable and state.cp < 1 then return false end
    local left = ns.TimerLeft(key)
    return left > 0 and left <= EXPIRING
end

local function updateExpiring(tile)
    if not aboutToExpire(tile) then
        tile:SetGlow(false)
        return
    end
    tile:SetGlow(true, 1, 0.52, 0.10)
    if not tile.glowRaised then
        -- Above the game's own button, which covers the tile.
        tile.glowRaised = true
        local level = ns.root:GetFrameLevel() + 30
        tile.highlight.frame:SetFrameLevel(level + 1)
        tile.highlight.ping:SetFrameLevel(level)
    end
end

local function updateTile(tile)
    updateExpiring(tile)
    local key = tile.key
    local left, start, duration = 0, nil, nil
    local model = usesModel(key)
    if model then left, start, duration = ns.TimerLeft(key) end

    -- "Missing" alert. Everything it draws stays inside the tile, so a live
    -- native button (opaque, on top) hides it while the effect is up.
    local state = ns.state
    local alert = false
    if left <= 0 and ns.db.glow.missing and ns.TILE_MAINTAIN[key] and state.combat and not ns.testing then
        alert = (tile.def.unit == "player") or state.hostile
    elseif key == "poison" and ns.WatchPoison() and not model and state.combat and state.hostile and not ns.testing then
        alert = true
    end

    if left > 0 then
        if tile.modelStart ~= start then
            tile.modelStart = start
            tile:SetCooldownNumbers(start, duration)
        end
        tile:SetLook("ready")
        tile:SetBorderColor(UI.ThemeAccent())
        formatLeft(tile.timeText, left)
        tile.timeText:Show()
    else
        if tile.modelStart then
            tile.modelStart = nil
            tile:SetCooldownNumbers(nil)
        end
        tile:SetLook(alert and "alert" or "dim")
        tile:SetBorderColor(0, 0, 0, 1)
        tile.timeText:Hide()
    end

    if alert ~= tile.alertOn then
        tile.alertOn = alert
        if alert then
            tile.alert:Show()
            tile.alertPulse:Play()
        else
            tile.alertPulse:Stop()
            tile.alert:Hide()
        end
    end
end

local function makeTile(key, def)
    local tile = UI.Icon(tilesModule.frame, 32)
    tile.key, tile.def = key, def
    Method(tile.cd, "SetReverse", true)
    Method(tile.cd, "SetHideCountdownNumbers", true)
    tile.label:Hide()

    local text = UI.Text(tile.over, 13)
    text:SetPoint("BOTTOM", tile, "BOTTOM", 0, 2)
    tile.timeText = text

    -- Alert layer: light red wash and a red frame, both inside the tile (the
    -- game's own button covers them while the effect is up).
    local alert = CreateFrame("Frame", nil, tile.over)
    alert:SetAllPoints(tile)
    local wash = alert:CreateTexture(nil, "ARTWORK")
    wash:SetPoint("TOPLEFT", 1, -1)
    wash:SetPoint("BOTTOMRIGHT", -1, 1)
    wash:SetColorTexture(1, 0.10, 0.07, 0.34)
    UI.Border(alert, 1, 0.44, 0.40, 1, "OVERLAY", 0)
    UI.Border(alert, 1, 0.24, 0.18, 1, "OVERLAY", 1)
    alert:Hide()
    tile.alert = alert
    tile.alertPulse = UI.Pulse(alert, 0.45, 1, 0.75)
    tile.alertOn = false
    tiles[key] = tile
    if ns.Edit then ns.Edit.Register(tile, "tile") end
    return tile
end

function tilesModule:Place(width)
    local db = ns.db
    local f = self.frame
    self.enabled = db.modules.tiles
    local baseSize = db.sizes.tiles
    local shown, inRow = {}, {}
    for index, key in ipairs(ns.TILE_ORDER) do
        local def = ns.AURAS[key]
        local tile = tiles[key] or makeTile(key, def)
        local slot = native.slots[key]
        local visible = self.enabled and ns.TileShown(key)
        -- A tile with no cast to model (poison) only exists on the native path.
        if visible and not def.cast and (mode ~= "native" or not slot) then visible = false end

        -- Where the player put it (edit mode): another rank in the row, or free.
        local place = ns.GetPlace("tile:" .. key)
        tile.itemID, tile.place, tile.rowName = "tile:" .. key, place, "tiles"
        tile.isFree = (place and place.row == "free") and true or false
        tile.order = (place and place.order) or index
        local size = (tile.isFree and place.size) or baseSize

        if visible then
            local iconID = def.icon or def.ids[#def.ids]
            if def.cast and ns.KnownSpell(def.cast) then iconID = def.icon or ns.KnownSpell(def.cast) end
            tile:SetSpell(iconID)
            tile:SetIconSize(size)
            UI.SetFont(tile.timeText, math.max(9, math.floor(size * 0.42)))
            tile.look = nil
            tile:Show()
            shown[#shown + 1] = tile
            if not tile.isFree then inRow[#inRow + 1] = tile end
        else
            tile:Hide()
        end
        if slot then
            local live = visible and mode == "native"
            Method(slot.box, "SetAuraSlotEnabled", slot.slotKey, live and true or false)
            if live then
                resizeNative(slot.button, slot.parts, size)
                anchorNative(slot.button, tile)
            end
        end
    end
    table.sort(inRow, function(a, b)
        if a.order ~= b.order then return a.order < b.order end
        return a.key < b.key
    end)
    self.shown, self.inRow = shown, inRow

    for _, tile in ipairs(shown) do
        if tile.isFree then
            tile:ClearAllPoints()
            tile:SetPoint("CENTER", ns.root, "TOP", tile.place.x or 0, tile.place.y or 0)
        end
    end
    local height = 0
    if #inRow > 0 then
        f:SetSize(width, baseSize)
        height = UI.CenterRow(f, inRow, baseSize, 4, width)
        f:SetHeight(height)
    else
        f:SetSize(width, 1)
    end
    for _, tile in ipairs(shown) do updateTile(tile) end
    return height
end

---------------------------------------------------------------------------
-- Flow row (active buffs left, crowd control right)
---------------------------------------------------------------------------
local flowIcons = { buffs = {}, cc = {} }
local flowKeys = { buffs = {}, cc = {} }

local function updateFlowModel()
    local f = flowModule.frame
    if not f or not flowModule.enabled then return end
    local useModel = ns.testing or mode == "model"
    local size = ns.db.sizes.buffs
    for flow, icons in pairs(flowIcons) do
        local used = 0
        if useModel then
            for _, key in ipairs(flowKeys[flow]) do
                local left, start, duration = ns.TimerLeft(key)
                if left > 0 then
                    used = used + 1
                    local icon = icons[used]
                    if not icon then
                        icon = UI.Icon(f, size)
                        Method(icon.cd, "SetReverse", true)
                        Method(icon.cd, "SetHideCountdownNumbers", true)
                        icon.label:ClearAllPoints()
                        icon.label:SetPoint("BOTTOM", icon, "BOTTOM", 0, 1)
                        icons[used] = icon
                    end
                    if icon.auraKey ~= key or icon.modelStart ~= start then
                        icon.auraKey, icon.modelStart = key, start
                        local def = ns.AURAS[key]
                        icon:SetSpell((def.cast and ns.KnownSpell(def.cast)) or def.ids[#def.ids])
                        icon:SetCooldownNumbers(start, duration)
                        icon:SetIconSize(size)
                        icon:SetBorderColor(UI.ThemeAccent())
                    end
                    formatLeft(icon.label, left)
                    icon:ClearAllPoints()
                    if flow == "buffs" then
                        icon:SetPoint("TOPLEFT", f, "TOPLEFT", (used - 1) * (size + 3), 0)
                    else
                        icon:SetPoint("TOPRIGHT", f, "TOPRIGHT", -(used - 1) * (size + 3), 0)
                    end
                    icon:Show()
                end
            end
        end
        for i = used + 1, #icons do
            icons[i]:Hide()
            icons[i].auraKey = nil
        end
    end
end

function flowModule:Place(width)
    local db = ns.db
    local f = self.frame
    self.enabled = db.modules.buffs
    local size = db.sizes.buffs
    f:SetSize(width, size)

    flowKeys.buffs, flowKeys.cc = {}, {}
    for key, def in pairs(ns.AURAS) do
        if def.flow and def.cast and def.dur and (not def.talent or (ns.talents[def.talent] or 0) > 0) then
            flowKeys[def.flow][#flowKeys[def.flow] + 1] = key
        end
    end
    table.sort(flowKeys.buffs)
    table.sort(flowKeys.cc)

    for _, flow in ipairs({ "buffs", "cc" }) do
        local group = native.groups[flow]
        local live = group and self.enabled and mode == "native"
        if group then Method(group.box, "SetAuraGroupEnabled", group.key, live and true or false) end
        if live then
            if group.size ~= size then
                group.size = size
                Method(group.box, "SetAuraGroupLayout", group.key, { elementWidth = size, elementHeight = size, elementSpacing = 3 })
            end
            for _, entry in ipairs(group.parts) do resizeNative(entry.button, entry.parts, size) end
            Method(group.box, "ClearAllPoints")
            if flow == "buffs" then
                Method(group.box, "SetPoint", "TOPLEFT", f, "TOPLEFT", 0, 0)
                local extra = ns.ParseIDs(db.customBuffs)
                if group.customText ~= db.customBuffs then
                    group.customText = db.customBuffs
                    Method(group.box, "SetAuraGroupCandidateFilters", group.key, { includeSpellIDs = idMap(flowIDs("buffs"), extra) })
                end
            else
                Method(group.box, "SetPoint", "TOPLEFT", f, "TOP", 6, 0)
            end
            Method(group.box, "UpdateAllAuras")
        end
    end
    updateFlowModel()
    if not self.enabled then return 0 end
    return size
end

---------------------------------------------------------------------------
-- Self-check of the native path. Out of combat the player's own buffs are
-- readable: if one of the tiles' buffs is up while its native button stays
-- hidden, the game's display is not doing its job on this client, and the
-- automatic mode falls back to the timer model.
---------------------------------------------------------------------------
local mismatches = 0
local function verifyNative()
    if mode ~= "native" or native.broken or ns.InCombat() or ns.db.auraMode ~= "auto" then return end
    if not canTouchNative() then return end
    local get = C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID
    if not get then return end
    for key, slot in pairs(native.slots) do
        local def = ns.AURAS[key]
        local tile = tiles[key]
        if def.unit == "player" and tile and tile:IsShown() then
            local present = false
            for _, id in ipairs(def.ids) do
                if ns.Present(Call(get, id)) then present = true break end
            end
            if present then
                local shown = ns.Bool(Call(slot.button.IsShown, slot.button))
                if shown == false then
                    mismatches = mismatches + 1
                    if mismatches >= 2 then
                        native.broken = true
                        note("self-check", "native buttons stay hidden while the buff is up")
                        ns.Print(ns.L.AURA_FALLBACK)
                        ns.RequestRebuild()
                    end
                else
                    mismatches = 0
                end
                return
            end
        end
    end
end

---------------------------------------------------------------------------
-- Wiring
---------------------------------------------------------------------------
ns.Listen("INIT", function()
    tilesModule.frame = CreateFrame("Frame", nil, ns.root)
    flowModule.frame = CreateFrame("Frame", nil, ns.root)

    ns.OnUnit("UNIT_AURA", "target", function() targetDirty = true end)
    ns.OnUnit("UNIT_AURA", "focus", function() targetDirty = true end)
    ns.Listen("TARGET", refreshTargetBoxes)
    ns.Listen("FOCUS", refreshTargetBoxes)
    ns.Listen("COMBAT", function(inCombat)
        refreshTargetBoxes()
        if mode == "native" then
            Method(native.boxes.playerSlots, "UpdateAllAuras")
            Method(native.boxes.playerFlow, "UpdateAllAuras")
            if not inCombat and C_Timer and C_Timer.After then
                C_Timer.After(1, ns.Guard("auraCheck", verifyNative))
                C_Timer.After(2.5, ns.Guard("auraCheck", verifyNative))
            end
        end
    end)
    local function afterRestriction()
        targetDirty = true
        if (native.waiting or native.stale) and canTouchNative() then ns.RequestRebuild() end
    end
    ns.Listen("RESTRICTION", afterRestriction)
    ns.Every(2, "nativeCatchUp", function()
        if (native.waiting or native.stale) and canTouchNative() then ns.RequestRebuild() end
    end)

    ns.Every(0.1, "auras", function()
        if targetDirty and GetTime() - lastRefresh > 0.2 then refreshTargetBoxes() end
        if tilesModule.enabled and tilesModule.shown then
            for _, tile in ipairs(tilesModule.shown) do updateTile(tile) end
        end
        updateFlowModel()
    end)

    -- Preview: every tile and a few buffs with running timers.
    ns.Listen("TEST", function(on)
        local now = GetTime()
        local durations = { snd = 21, venom = 6, rupture = 16, garrote = 18, hemorrhage = 15, deathMark = 6,
            exposeArmor = 30, bladeFlurry = 15, adrenalineRush = 15, kidneyShot = 5, ghostly = 7 }
        for key, duration in pairs(durations) do
            if on then
                ns.timers[key] = { start = now - duration * 0.25, dur = duration }
            else
                ns.timers[key] = nil
            end
        end
    end)
end)

-- First REBUILD listener of this file: pick the display path, then the
-- layout calls the Place functions above.
ns.Listen("REBUILD", function()
    local want = ns.db.auraMode
    if want == "native" then native.broken = false end
    -- The containers can only be created, and their buttons set up, while
    -- nothing is restricted. Until then the timers are estimated; the
    -- game's display is attached when the restriction ends.
    native.stale = false
    local allowed = native.tried or canTouchNative()
    native.waiting = (want ~= "model") and not native.broken and not allowed
    if want ~= "model" and not native.broken and allowed and ensureNative() then
        mode = "native"
    else
        mode = "model"
    end
    if native.tried then setNativeVisible(mode == "native") end
    if mode == "native" then
        for name in pairs(native.boxes) do enableBox(name) end
    end
    ns.auraPath = mode
end)

ns.Listen("DIAG", function()
    local slots = 0
    for _ in pairs(native.slots) do slots = slots + 1 end
    local groups = 0
    for _ in pairs(native.groups) do groups = groups + 1 end
    ns.Print("Aura path: " .. mode .. "  native slots: " .. slots .. "  groups: " .. groups)
end)
