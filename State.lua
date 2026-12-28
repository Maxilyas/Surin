-- Surin: live state that the game lets an addon read, plus a record of the
-- player's own casts. Combo points, stealth, target and the spell ids of the
-- player's casts are readable in combat on Forever; energy and auras are not.
-- The cast record feeds a timer model used when the game's own aura display
-- is unavailable, and for the alert rules.
local _, ns = ...

local Call, Num, Bool, IsSecret = ns.Call, ns.Num, ns.Bool, ns.IsSecret
local GetTime = GetTime

local state = {
    cp = 0,              -- combo points on the target (0 when unreadable)
    cpReadable = true,
    cpRaw = nil,         -- raw value, maybe secret (for the fallback bar)
    stealth = false,
    combat = false,
    hasTarget = false,
    hostile = false,
    mounted = false,
    targetCasting = false,
    castProtected = nil, -- the target's cast cannot be interrupted (maybe a secret)
}
ns.state = state

---------------------------------------------------------------------------
-- Combo points
---------------------------------------------------------------------------
local cpHistory = {}     -- { time, value } of the last changes, newest last
local COMBO_POWER = (Enum and Enum.PowerType and Enum.PowerType.ComboPoints) or 4

local function readComboPoints()
    local raw
    if GetComboPoints then
        raw = Call(GetComboPoints, "player", "target")
    end
    if not IsSecret(raw) and raw == nil then
        raw = Call(UnitPower, "player", COMBO_POWER)
    end
    return raw
end

-- While the HUD is being tried (Demo.lua), the state is not the game's.
local function updateComboPoints()
    if ns.demo then return end
    local raw = readComboPoints()
    state.cpRaw = raw
    local value = Num(raw)
    if value == nil then
        if IsSecret(raw) then
            if state.cpReadable then
                state.cpReadable = false
                ns.Fire("COMBO", 0)
            end
            return
        end
        value = 0
    end
    local changed = value ~= state.cp or not state.cpReadable
    state.cpReadable = true
    if changed then
        state.cp = value
        local n = #cpHistory
        cpHistory[n + 1] = { GetTime(), value }
        if n >= 8 then table.remove(cpHistory, 1) end
        ns.Fire("COMBO", value)
    end
end
ns.UpdateComboPoints = updateComboPoints

-- Highest combo point count seen within the last `window` seconds: the
-- points a finisher just spent, whichever of the cast event and the power
-- update arrived first.
function ns.RecentComboPoints(window)
    local best = state.cp
    local since = GetTime() - (window or 0.5)
    for i = #cpHistory, 1, -1 do
        local entry = cpHistory[i]
        if entry[1] < since then
            -- The value held when the window opened still counts.
            if entry[2] > best then best = entry[2] end
            break
        end
        if entry[2] > best then best = entry[2] end
    end
    return best
end

-- Did the count go up within the last `window` seconds?
function ns.GainedComboPoints(window)
    local since = GetTime() - window
    for i = #cpHistory, 1, -1 do
        if cpHistory[i][1] < since then return false end
        if cpHistory[i][2] > (i > 1 and cpHistory[i - 1][2] or 0) then return true end
    end
    return false
end

---------------------------------------------------------------------------
-- Stealth, target, mount
---------------------------------------------------------------------------
local function updateStealth()
    if ns.demo then return end
    local now = Bool(Call(IsStealthed)) == true
    if now ~= state.stealth then
        state.stealth = now
        ns.Fire("STEALTH", now)
    end
end

local function updateTarget()
    if ns.demo then return end
    local exists = Bool(Call(UnitExists, "target")) == true
    local hostile = false
    if exists then
        local dead = Bool(Call(UnitIsDeadOrGhost, "target")) == true
        hostile = (Bool(Call(UnitCanAttack, "player", "target")) == true) and not dead
    end
    if exists ~= state.hasTarget or hostile ~= state.hostile then
        state.hasTarget = exists
        state.hostile = hostile
        ns.Fire("TARGET_STATE", exists, hostile)
    end
end

local function updateMounted()
    if ns.demo then return end
    local mounted = (IsMounted and Bool(Call(IsMounted)) == true) or false
    if mounted ~= state.mounted then
        state.mounted = mounted
        ns.Fire("VISIBILITY")
    end
end

-- Readable GUID of the target, or nil (hidden inside instances).
function ns.TargetGUID()
    local guid = Call(UnitGUID, "target")
    if IsSecret(guid) then return nil end
    return guid
end

---------------------------------------------------------------------------
-- Timer model: timers[key] = { start, dur, guid } from the player's casts.
---------------------------------------------------------------------------
local timers = {}
ns.timers = timers

local function startTimer(key, duration)
    local def = ns.AURAS[key]
    local guid = nil
    if def and def.unit == "target" then guid = ns.TargetGUID() or false end
    timers[key] = { start = GetTime(), dur = duration, guid = guid }
    ns.Fire("TIMER", key)
end

local function clearTimer(key)
    if timers[key] then
        timers[key] = nil
        ns.Fire("TIMER", key)
    end
end
ns.ClearTimer = clearTimer

-- Remaining seconds of a modelled aura on the current target / the player.
-- Returns remaining, start, duration (0 when not running).
function ns.TimerLeft(key)
    local t = timers[key]
    if not t then return 0 end
    local left = t.start + t.dur - GetTime()
    if left <= 0 then
        timers[key] = nil
        return 0
    end
    if t.guid ~= nil then
        -- A target aura: only for the unit it was cast on.
        local guid = ns.TargetGUID()
        if t.guid == false then
            if t.stale then return 0 end       -- unknown unit and the target changed since
        elseif guid ~= t.guid then
            return 0
        end
    end
    return left, t.start, t.dur
end

-- Buffs consumed by the next qualifying cast.
local COLD_BLOOD_SPENDERS = { sinisterStrike = true, backstab = true, ambush = true, eviscerate = true, mutilate = true }

local function onCast(key, spellID)
    local T = ns.talents
    local cpSpent = ns.RecentComboPoints(0.5)
    for auraKey, def in pairs(ns.AURAS) do
        if def.cast == key and def.dur and (not def.talent or (T[def.talent] or 0) > 0) then
            local duration = def.dur
            if type(duration) == "function" then
                duration = duration(def.finisher and math.max(1, cpSpent) or cpSpent, T, spellID)
            end
            startTimer(auraKey, duration)
            if def.finisher and cpSpent >= 2 and C_Timer and C_Timer.After then
                -- A finisher that misses keeps its combo points: if they are
                -- all still there a moment later, the effect was not applied.
                local started = timers[auraKey]
                C_Timer.After(0.4, ns.Guard("finisherCheck", function()
                    if timers[auraKey] == started and state.cpReadable and state.cp >= cpSpent then
                        clearTimer(auraKey)
                    end
                end))
            end
        end
    end
    if COLD_BLOOD_SPENDERS[key] then clearTimer("coldBlood") end
    if key == "garrote" or key == "ambush" then clearTimer("ghostly") end
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
ns.Listen("INIT", function()
    ns.OnUnit("UNIT_SPELLCAST_SUCCEEDED", "player", function(_, _, spellID)
        local id = Num(spellID)
        if not id then return end
        local key = ns.SPELL_BY_ID[id]
        updateComboPoints()
        ns.Fire("CAST_ANY", id)
        if key then
            onCast(key, id)
            ns.Fire("CAST", key, id)
        end
    end)
    ns.OnUnit("UNIT_POWER_UPDATE", "player", updateComboPoints)
    ns.OnUnit("UNIT_POWER_FREQUENT", "player", function()
        updateComboPoints()
        ns.Fire("POWER")
    end)
    ns.OnUnit("UNIT_MAXPOWER", "player", function() ns.Fire("MAXPOWER") end)
    -- A target that dies loses its effects: know it in the same frame.
    ns.OnUnit("UNIT_AURA", "target", updateTarget)
    ns.OnUnit("UNIT_FLAGS", "target", updateTarget)
end)

ns.On("PLAYER_TARGET_CHANGED", function()
    -- Modelled target timers with an unreadable unit cannot follow a swap.
    for _, t in pairs(timers) do
        if t.guid == false then t.stale = true end
    end
    updateTarget()
    updateComboPoints()
    ns.Fire("TARGET")
end)
ns.On("UPDATE_STEALTH", updateStealth)

ns.Listen("COMBAT", function(inCombat)
    state.combat = inCombat
    if not inCombat then
        -- Out of combat nothing of the model is needed: the game shows all.
        for key, t in pairs(timers) do
            if t.guid ~= nil then timers[key] = nil end
        end
    end
    ns.Fire("VISIBILITY")
end)

function ns.ReadState()
    if ns.demo then return end
    state.combat = ns.InCombat() or (Bool(Call(UnitAffectingCombat, "player")) == true)
    updateComboPoints()
    updateStealth()
    updateTarget()
    updateMounted()
end
ns.Listen("REBUILD", ns.ReadState)

ns.Every(0.1, "state", function()
    updateComboPoints()
    updateStealth()
    updateTarget()
end)
ns.Every(0.5, "mounted", updateMounted)
