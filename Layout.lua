-- Surin: stacks the modules, applies scale / position / visibility, and
-- provides the preview. Last REBUILD listener: every module
-- has refreshed its content when this runs. Layout work happens out of
-- combat only (see Core.RequestRebuild).
local _, ns = ...

local UI = ns.UI
local root = ns.root
local GetTime = GetTime

local STACK = { "buffs", "tiles", "combo", "energy", "swing", "main", "util", "items" }
local GAP = { buffs = 4, tiles = 5, combo = 3, energy = 3, swing = 6, main = 4, util = 4, items = 0 }
ns.STACK, ns.STACK_GAP = STACK, GAP      -- also read by the drawing in the options window

---------------------------------------------------------------------------
-- Stack
---------------------------------------------------------------------------
-- The root is only re-anchored when its place or scale really changes: a
-- frame left without anchor (a refused move) is not drawn at all.
local applied = {}
local function applyPosition(force)
    local db = ns.db
    if not force and applied.x == db.x and applied.y == db.y and applied.scale == db.scale then return end
    root:SetScale(db.scale)
    root:ClearAllPoints()
    root:SetPoint("TOP", UIParent, "CENTER", db.x / db.scale, db.y / db.scale)
    applied.x, applied.y, applied.scale = db.x, db.y, db.scale
end

-- Each module lays itself out behind its own guard: an error in one row is
-- reported and the other rows are still placed.
local heights, placers, offsets = {}, {}, {}
local function place(key, module, ...)
    local placer = placers[key]
    if not placer then
        placer = ns.Guard("place:" .. key, function(m, ...) heights[key] = m:Place(...) or 0 end)
        placers[key] = placer
    end
    placer(module, ...)
    return heights[key] or 0
end

local function rebuild()
    local db = ns.db
    local width = db.width
    applyPosition()
    local y = 0
    for _, key in ipairs(STACK) do
        local module = ns.modules[key]
        if module and module.frame and module.Place then
            local height = place(key, module, width, y)
            if module.detached then
                -- A detached row anchors itself; re-anchored here if it comes back.
                offsets[key] = nil
            else
                if offsets[key] ~= y then
                    module.frame:ClearAllPoints()
                    module.frame:SetPoint("TOP", root, "TOP", 0, -y)
                    offsets[key] = y
                end
                if height > 0 then
                    y = y + height + GAP[key]
                end
            end
        end
    end
    root:SetSize(width, math.max(20, y))
    local castbar, poisons, free = ns.modules.castbar, ns.modules.poisons, ns.modules.free
    if castbar and castbar.Place then place("castbar", castbar, width) end
    if free and free.Place then place("free", free, width) end
    if ns.modules.pvp then place("pvp", ns.modules.pvp, width) end
    if poisons and poisons.Place then
        local energy = ns.modules.energy
        place("poisons", poisons, width, energy and energy.enabled and energy.frame or root)
    end
    ns.Fire("VISIBILITY")
    ns.Fire("LAYOUT_DONE")
end

---------------------------------------------------------------------------
-- Visibility: alpha only, eased
---------------------------------------------------------------------------
local targetAlpha, currentAlpha = 1, 1

local function computeAlpha()
    local db, state = ns.db, ns.state
    if ns.testing or not db.locked then return 1 end
    local engaged = state.combat or state.hostile
    if db.hideMounted and state.mounted and not state.combat then return 0 end
    if db.visibility == "combat" and not state.combat then return 0 end
    if db.visibility == "target" and not (engaged or state.stealth) then return 0 end
    if engaged or state.stealth then return db.alphaCombat end
    return db.alphaIdle
end
ns.HudAlpha = computeAlpha

local function refreshVisibility()
    targetAlpha = computeAlpha()
end

ns.Listen("VISIBILITY", refreshVisibility)
ns.Listen("TARGET_STATE", refreshVisibility)
ns.Listen("STEALTH", refreshVisibility)

ns.EachFrame("fade", function(elapsed)
    if currentAlpha == targetAlpha then return end
    local step = elapsed * 5
    if currentAlpha < targetAlpha then
        currentAlpha = math.min(targetAlpha, currentAlpha + step)
    else
        currentAlpha = math.max(targetAlpha, currentAlpha - step)
    end
    root:SetAlpha(currentAlpha)
end)

---------------------------------------------------------------------------
-- Position of the whole HUD (the handle that drags it lives in Edit.lua)
---------------------------------------------------------------------------
local function savePosition()
    local scale = root:GetScale()
    local cx, cy = UIParent:GetCenter()
    local left, top, width = root:GetLeft(), root:GetTop(), root:GetWidth()
    if not (cx and cy and left and top and width) then return end
    -- Stored in UIParent units, from its centre to the HUD's top centre
    -- (the root's own coordinates are in its scaled units).
    ns.db.x = (left + width / 2) * scale - cx
    ns.db.y = top * scale - cy
end
ns.SavePosition = savePosition
ns.ApplyPosition = function() applyPosition(true) end

root:SetMovable(true)
root:SetClampedToScreen(true)
if root.SetDontSavePosition then root:SetDontSavePosition(true) end

ns.Listen("LOCK", function()
    refreshVisibility()
    ns.Fire("OPTIONS_REFRESH")
end)

---------------------------------------------------------------------------
-- Preview (/surin test): fake timers, swings and combo points for a while
---------------------------------------------------------------------------
local testEnds, testStep, testClock = 0, 0, 0

local function stopTest()
    if not ns.testing then return end
    ns.testing = false
    ns.Fire("TEST", false)
    ns.UpdateComboPoints()
    ns.state.cpReadable = true
    ns.Fire("COMBO", ns.state.cp)
    refreshVisibility()
end

-- Toggle from the slash command or the options button.
ns.Listen("TEST_TOGGLE", function()
    if ns.testing then
        stopTest()
    elseif ns.InCombat() then
        ns.Print(ns.L.COMBAT_DEFER)
    else
        ns.testing = true
        testEnds, testStep, testClock = GetTime() + 20, 0, 0
        ns.Fire("TEST", true)
        refreshVisibility()
    end
end)

ns.EachFrame("test", function(elapsed)
    if not ns.testing then return end
    if GetTime() > testEnds or ns.InCombat() then
        stopTest()
        return
    end
    testClock = testClock - elapsed
    if testClock <= 0 then
        testClock = 0.7
        testStep = testStep + 1
        ns.Fire("TEST_TICK", testStep % 6)
        ns.Fire("TEST_SWING", "main", 2.1)
        if testStep % 2 == 0 then ns.Fire("TEST_SWING", "off", 1.4) end
    end
end)

---------------------------------------------------------------------------
-- Self-repair: if the root ever ends up without an anchor, or hidden, put
-- it back as soon as moving it is allowed.
---------------------------------------------------------------------------
ns.Every(1, "anchor", function()
    if not ns.ready or not ns.CanLayout() then return end
    if ns.Num(ns.Call(root.GetNumPoints, root)) == 0 then applyPosition(true) end
    if ns.Bool(ns.Call(root.IsShown, root)) == false then root:Show() end
end)

---------------------------------------------------------------------------
-- /surin diag: where the HUD is and what it holds
---------------------------------------------------------------------------
ns.Listen("DIAG", function()
    local state = ns.state
    local x, y = ns.Call(root.GetCenter, root)
    ns.Print(string.format("HUD: shown=%s visible=%s alpha=%.2f (target %.2f) scale=%.2f size=%dx%d anchors=%s centre=%s,%s",
        tostring(ns.Call(root.IsShown, root)), tostring(ns.Call(root.IsVisible, root)), currentAlpha, targetAlpha,
        ns.Num(ns.Call(root.GetScale, root)) or 0, ns.Num(ns.Call(root.GetWidth, root)) or 0, ns.Num(ns.Call(root.GetHeight, root)) or 0,
        tostring(ns.Num(ns.Call(root.GetNumPoints, root))), tostring(ns.Num(x) and math.floor(x) or "?"), tostring(ns.Num(y) and math.floor(y) or "?")))
    ns.Print(string.format("Visibility: mode=%s locked=%s combat=%s hostile=%s stealth=%s mounted=%s hideMounted=%s",
        tostring(ns.db.visibility), tostring(ns.db.locked), tostring(state.combat), tostring(state.hostile),
        tostring(state.stealth), tostring(state.mounted), tostring(ns.db.hideMounted)))
    local function count(key)
        local row = ns.modules[key]
        local set = row and row.sets and row.sets[row.activeSet]
        return set and #set or 0
    end
    ns.Print(string.format("Content: tiles=%d main=%d util=%d items=%d free=%d",
        #(ns.modules.tiles and ns.modules.tiles.shown or {}), count("main"), count("util"), count("items"), count("free")))
    local function placeText(key)
        local layout = ns.RowLayout(key)
        if layout.mode == "stack" then return "stack" end
        return string.format("%s at %s,%s", tostring(layout.mode), tostring(layout.x or "auto"), tostring(layout.y or "auto"))
    end
    local function perLine(key)
        local n = tonumber(ns.RowLayout(key).perLine) or 0
        return n > 0 and (" (" .. n .. " per line)") or ""
    end
    ns.Print("Opacity scale for hidden yes/no: " .. tostring(UI.opaqueAlpha or "not used yet"))
    local cast = ns.modules.castbar and ns.modules.castbar.last
    if cast then
        ns.Print("Last target cast: cannot be interrupted=" .. (cast.hidden and "hidden" or tostring(cast.value))
            .. "  sorted by the game=" .. tostring(cast.decided and true or false))
    else
        ns.Print("Last target cast: none yet")
    end
    ns.Print("Weapons: dagger=" .. tostring(ns.daggers and true or false) .. "  poison leaves a debuff=" .. tostring(ns.poisonLasts))
    ns.Print("Rows: main=" .. placeText("main") .. perLine("main") .. "  util=" .. placeText("util") .. perLine("util")
        .. "  items=" .. placeText("items") .. perLine("items") .. "  reminders=" .. placeText("poisons") .. perLine("poisons"))
end)

---------------------------------------------------------------------------
ns.Listen("REBUILD", rebuild)

local greeted = false
ns.Listen("LAYOUT_DONE", function()
    if not greeted then
        greeted = true
        ns.Print("v" .. ns.version .. " " .. ns.L.LOADED)
        -- The game draws the countdown numbers only when its own option is on.
        if ns.db.countdownNumbers and C_CVar and C_CVar.GetCVar then
            local value = ns.Plain(ns.Call(C_CVar.GetCVar, "countdownForCooldowns"))
            if value == "0" then ns.Print(ns.L.CVAR_HINT) end
        end
    end
end)
