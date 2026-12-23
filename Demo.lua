-- Surin: "Try the real HUD" (/surin test). A fight that does not exist, played
-- on the real HUD: a moment at rest, stealth, then a fight. While it runs,
-- ns.demo stands for the game: the other files read the energy, the cooldowns
-- and the casts there, and everything else reacts with its usual code.
--   ns.demo.phase     "rest" | "stealth" | "fight"
--   ns.demo.energy    out of ns.demo.most
--   ns.demo.used      [ability or item] = when: its cooldown runs from there
--   ns.demo.casts     [unit] = { name, texture, start, finish, protected }
--   ns.demo.controls  { key, start, dur }: running on someone else
--   ns.demo.parried   Riposte may be used
--   ns.demo.shorter   [ability] = how many times it has already been used on the target
local _, ns = ...

local UI, L = ns.UI, ns.L
local GetTime = GetTime

local PHASES = { { "rest", 4 }, { "stealth", 2.5 }, { "fight", 18 } }
local REGEN = 28                 -- energy per second: more than the real one, for something to happen
local BEAT = 1.2                 -- seconds between two abilities
local FIREBALL, SHADOW_BOLT = 133, 686

local clock, phaseIndex, nextBeat, nextMain, nextOff, saved, caption

local function known(key) return ns.KnownSpell(key) ~= nil end
local function firstKnown(...)
    for _, key in ipairs({ ... }) do if known(key) and not ns.demo.used[key] then return key end end
    return nil
end

local function points(count)
    ns.state.cp, ns.state.cpReadable = math.max(0, math.min(5, count)), true
    ns.Fire("COMBO", ns.state.cp)
end
local function timer(key, duration, from)
    ns.timers[key] = { start = from or GetTime(), dur = duration }
    ns.Fire("TIMER", key)
end

-- An ability: its cooldown, what it leaves, its energy and its points.
local function use(key, cost, gives)
    local demo, id = ns.demo, ns.KnownSpell(key)
    if not id then return end
    demo.used[key] = GetTime()
    demo.energy = math.max(0, demo.energy - (cost or 0))
    for auraKey, def in pairs(ns.AURAS) do
        if def.cast == key and def.dur and (not def.talent or (ns.talents[def.talent] or 0) > 0) then
            local duration = def.dur
            if type(duration) == "function" then duration = duration(math.max(1, ns.state.cp), ns.talents, id) end
            timer(auraKey, duration)
        end
    end
    if gives then points(gives == "spend" and 0 or ns.state.cp + gives) end
end

local function cast(unit, id, seconds, protected)
    local spell, now = C_Spell, GetTime()
    ns.demo.casts[unit] = { start = now, finish = now + seconds, protected = protected or false,
        name = spell and spell.GetSpellName and ns.Plain(ns.Call(spell.GetSpellName, id)) or L.PART_castbar,
        texture = spell and spell.GetSpellTexture and ns.Plain(ns.Call(spell.GetSpellTexture, id)) or nil }
end

-- What happens once, so many seconds after the beginning of the fight.
local EVENTS = {
    { 0.0, function()
        local now = GetTime()
        ns.demo.controls = { { key = "sap", start = now - 9, dur = 45 }, { key = "blind", start = now, dur = 10 } }
        timer("poison", 12)
    end },
    { 2.0, function() local key = firstKnown("bladeFlurry", "adrenalineRush", "coldBlood", "premeditation") if key then use(key) end end },
    { 3.0, function() cast("target", FIREBALL, 3) end },
    { 4.6, function()                                   -- Kick stops it
        if not known("kick") then return end
        use("kick", 25)
        ns.demo.casts.target = nil
        timer("kickSilence", 2)
    end },
    { 5.5, function() cast("focus", SHADOW_BOLT, 3) end },
    { 7.0, function()
        if not known("gouge") then return end
        use("gouge", 45, 1)
        ns.demo.shorter.gouge = 1
    end },
    { 8.0, function() ns.demo.parried = true end },
    { 8.5, function() local key = firstKnown("evasion", "sprint") if key then use(key) end end },
    { 9.5, function() ns.demo.controls[#ns.demo.controls + 1] = { key = "gouge", start = GetTime(), dur = 5.5 } end },
    { 10.5, function()
        for _, key in ipairs({ "trinket13", "healingPotion", "thistleTea", "bandage" }) do
            if ns.items[key] then ns.demo.used[key] = GetTime() return end
        end
    end },
    { 11.5, function() cast("target", SHADOW_BOLT, 3, true) end },          -- cannot be interrupted: grey
    { 13.5, function() cast("focus", FIREBALL, 3) end },
}

-- The next blow: a finisher with enough points, Slice and Dice first; else an
-- ability that is ready; else the usual builder. Nothing without the energy.
local function strike()
    local demo, energy = ns.demo, ns.modules.energy
    local builder, finisher = energy.builderCost or 45, energy.finisherCost or 35
    local cp = ns.state.cp
    local wantsDice = known("sliceAndDice") and ns.TimerLeft("snd") <= 0
    if cp >= ns.FinisherAt() or cp >= 2 and wantsDice then
        if demo.energy < finisher then return end
        local key = wantsDice and "sliceAndDice" or ns.TileShown("rupture") and known("rupture") and ns.TimerLeft("rupture") <= 0 and "rupture"
            or firstKnown("deathMark") or "eviscerate"
        use(key, finisher, "spend")
        return
    end
    if demo.energy < builder then return end
    local special = demo.usual and (demo.parried and firstKnown("riposte") or firstKnown("shank", "ghostlyStrike", "hemorrhage"))
    if special == "riposte" then demo.parried = false end
    demo.usual = not special
    if special then use(special, 40, 1) else use(ns.builderKey or "sinisterStrike", builder, 1) end
end

local function enter(phase)
    local state = ns.state
    ns.demo.phase, ns.demo.since = phase, GetTime()
    state.mounted = false
    state.stealth, state.combat, state.hostile = phase == "stealth", phase == "fight", phase ~= "rest"
    state.hasTarget = state.hostile
    if phase == "fight" then
        nextBeat, nextMain, nextOff = 0.6, 0.2, 0.7
        ns.demo.events = 1
        use(firstKnown("garrote", "cheapShot") or "sinisterStrike", 50, 1)
    end
    caption:SetText(L["DEMO_" .. phase])
    ns.Fire("STEALTH", state.stealth)
    ns.Fire("TARGET_STATE", state.hasTarget, state.hostile)
    ns.Fire("VISIBILITY")
end

local function stop()
    if not ns.demo then return end
    ns.demo = nil
    for key in pairs(ns.timers) do ns.timers[key] = nil end
    for key, one in pairs(saved) do ns.timers[key] = one end
    caption:Hide()
    ns.ReadState()
    ns.Fire("COMBO", ns.state.cp)
    ns.Fire("STEALTH", ns.state.stealth)
    ns.Fire("TARGET_STATE", ns.state.hasTarget, ns.state.hostile)
    ns.Fire("TEST", false)
    ns.Fire("VISIBILITY")
end

local function start()
    local most = ns.Num(ns.Call(UnitPowerMax, "player", 3)) or 100
    saved = {}
    for key, one in pairs(ns.timers) do saved[key] = one ns.timers[key] = nil end
    if not caption then
        caption = UI.Text(ns.root, 11)
        caption:SetPoint("TOP", ns.root, "BOTTOM", 0, -8)
        caption:SetTextColor(0.75, 1, 0.85)
    end
    caption:Show()
    ns.demo = { energy = most > 0 and most or 100, most = most > 0 and most or 100, used = {}, casts = {}, controls = {}, shorter = {} }
    phaseIndex, clock = 1, 0
    points(0)
    ns.Fire("TEST", true)
    enter("rest")
end

ns.Listen("TEST_TOGGLE", function()
    if ns.demo then
        stop()
    elseif ns.InCombat() then
        ns.Print(L.COMBAT_DEFER)
    else
        start()
    end
end)
-- A real fight comes first.
ns.Listen("COMBAT", function(inCombat)
    if not inCombat or not ns.demo then return end
    stop()
    ns.state.combat = true
    ns.Fire("VISIBILITY")
end)

ns.EachFrame("demo", function(elapsed)
    local demo = ns.demo
    if not demo then return end
    clock = clock + elapsed
    if clock >= PHASES[phaseIndex][2] then
        phaseIndex, clock = phaseIndex + 1, 0
        if not PHASES[phaseIndex] then return stop() end
        enter(PHASES[phaseIndex][1])
    end
    demo.energy = math.min(demo.most, demo.energy + REGEN * elapsed)
    if demo.phase ~= "fight" then return end
    while EVENTS[demo.events] and clock >= EVENTS[demo.events][1] do
        demo.events = demo.events + 1
        EVENTS[demo.events - 1][2]()
    end
    for unit, one in pairs(demo.casts) do if GetTime() >= one.finish then demo.casts[unit] = nil end end
    if clock >= nextBeat then
        nextBeat = clock + BEAT
        strike()
    end
    if clock >= nextMain then nextMain = clock + 2.1 ns.Fire("TEST_SWING", "main", 2.1) end
    if clock >= nextOff then nextOff = clock + 1.5 ns.Fire("TEST_SWING", "off", 1.5) end
end)
