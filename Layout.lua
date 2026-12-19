-- Surin: stacks the modules, applies scale / position / visibility, and
-- provides the preview. Last REBUILD listener: every module
-- has refreshed its content when this runs. Layout work happens out of
-- combat only (see Core.RequestRebuild).
local _, ns = ...

local UI = ns.UI
local root = ns.root
local GetTime = GetTime

local STACK = { "buffs", "tiles", "combo", "energy", "swing", "main", "util" }
local GAP = { buffs = 4, tiles = 5, combo = 3, energy = 3, swing = 6, main = 4, util = 0 }

---------------------------------------------------------------------------
-- Stack
---------------------------------------------------------------------------
local function applyPosition()
    local db = ns.db
    root:SetScale(db.scale)
    root:ClearAllPoints()
    root:SetPoint("TOP", UIParent, "CENTER", db.x / db.scale, db.y / db.scale)
end

local function rebuild()
    local db = ns.db
    local width = db.width
    applyPosition()
    local y = 0
    for _, key in ipairs(STACK) do
        local module = ns.modules[key]
        if module and module.frame and module.Place then
            local height = module:Place(width) or 0
            module.frame:ClearAllPoints()
            module.frame:SetPoint("TOP", root, "TOP", 0, -y)
            if height > 0 then
                y = y + height + GAP[key]
            end
        end
    end
    root:SetSize(width, math.max(20, y))
    local castbar, poisons, free = ns.modules.castbar, ns.modules.poisons, ns.modules.free
    if castbar and castbar.Place then castbar:Place(width) end
    if free and free.Place then free:Place(width) end
    if poisons and poisons.Place then
        local energy = ns.modules.energy
        poisons:Place(width, energy and energy.enabled and energy.frame or root)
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
ns.ApplyPosition = applyPosition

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
