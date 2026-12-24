-- Surin: core. Namespace, secret-value helpers, saved settings, events,
-- ticker, message bus and slash commands.
--
-- WoW Forever (client 1.60.x, interface 16001) runs the modern engine: in
-- combat most combat values (health, energy, auras, cooldown numbers) reach
-- addons as "secret values". A secret can be stored and handed to widgets
-- (StatusBar:SetValue, FontString:SetFormattedText, Cooldown from a duration
-- object...) but any comparison, arithmetic or concatenation raises an error.
-- Rule followed everywhere: a value coming from the game is never compared
-- or computed with before ns.IsSecret() has cleared it.
local ADDON, ns = ...

ns.name = ADDON
ns.version = "dev"           -- replaced below by the version written in the .toc
ns.modules = {}

---------------------------------------------------------------------------
-- Secret-safe helpers
---------------------------------------------------------------------------
local issecretvalue = issecretvalue
local type, pcall, select, tostring = type, pcall, select, tostring

function ns.IsSecret(v)
    if issecretvalue then
        return issecretvalue(v) == true
    end
    return false
end
local IsSecret = ns.IsSecret

-- The value when readable, nil when secret.
function ns.Plain(v)
    if IsSecret(v) then return nil end
    return v
end

-- A readable number, else nil.
function ns.Num(v)
    if IsSecret(v) then return nil end
    if type(v) == "number" then return v end
    return nil
end

-- true / false for a readable flag (nil counts as false); nil when secret.
function ns.Bool(v)
    if IsSecret(v) then return nil end
    return v and true or false
end

-- "Something is there": a secret counts as present, without testing it.
function ns.Present(v)
    if IsSecret(v) then return true end
    return v ~= nil
end

-- pcall that returns the results, or nothing on error.
local function finish(ok, ...)
    if ok then return ... end
    return nil
end
function ns.Call(fn, ...)
    if type(fn) ~= "function" then return nil end
    return finish(pcall(fn, ...))
end
local Call = ns.Call

-- obj:method(...) only when the method exists; errors swallowed.
function ns.Method(obj, name, ...)
    if not obj then return nil end
    local fn = obj[name]
    if type(fn) ~= "function" then return nil end
    return finish(pcall(fn, obj, ...))
end

-- The version is written once, in the .toc, by the release packager (from
-- the git tag). A working copy still holds the placeholder: shown as "dev".
do
    local get = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
    local version = get and ns.Plain(ns.Call(get, ADDON, "Version"))
    if type(version) == "string" and version ~= "" and not version:find("@", 1, true) then
        ns.version = version
    end
end

---------------------------------------------------------------------------
-- Chat output and guarded execution
---------------------------------------------------------------------------
local PREFIX = "|cff7dd3a0Surin|r: "
function ns.Print(msg)
    local frame = DEFAULT_CHAT_FRAME
    if frame and frame.AddMessage then
        frame:AddMessage(PREFIX .. tostring(msg))
    elseif print then
        print(PREFIX .. tostring(msg))
    end
end

ns.errors = {}
local errorCount = {}
local MAX_ERRORS = 5

-- Wraps fn: an error is recorded, reported once, and after MAX_ERRORS the
-- function is switched off so one broken module never takes the HUD down.
function ns.Guard(tag, fn)
    return function(...)
        local n = errorCount[tag] or 0
        if n >= MAX_ERRORS then return end
        local ok, err = pcall(fn, ...)
        if not ok then
            n = n + 1
            errorCount[tag] = n
            local text = IsSecret(err) and "(secret error)" or tostring(err)
            ns.errors[tag] = text
            if n == 1 then
                ns.Print("|cffff6060" .. tag .. "|r: " .. text)
            elseif n == MAX_ERRORS then
                ns.Print("|cffff6060" .. tag .. "|r disabled after repeated errors. /surin diag")
            end
        end
    end
end

---------------------------------------------------------------------------
-- Message bus (addon-internal)
---------------------------------------------------------------------------
local listeners = {}
function ns.Listen(msg, fn)
    local list = listeners[msg]
    if not list then list = {} listeners[msg] = list end
    list[#list + 1] = ns.Guard("msg:" .. msg .. "#" .. (#list + 1), fn)
end
function ns.Fire(msg, ...)
    local list = listeners[msg]
    if not list then return end
    for i = 1, #list do list[i](...) end
end

---------------------------------------------------------------------------
-- Game events
---------------------------------------------------------------------------
local eventFrame = CreateFrame("Frame")
local handlers = {}
ns.eventFrame = eventFrame

function ns.On(event, fn)
    local list = handlers[event]
    if not list then
        list = {}
        handlers[event] = list
        -- An event unknown to this client raises: keep going without it.
        if not pcall(eventFrame.RegisterEvent, eventFrame, event) then
            ns.missingEvents = ns.missingEvents or {}
            ns.missingEvents[event] = true
        end
    end
    list[#list + 1] = ns.Guard("event:" .. event .. "#" .. (#list + 1), fn)
end

eventFrame:SetScript("OnEvent", function(_, event, ...)
    local list = handlers[event]
    if not list then return end
    for i = 1, #list do list[i](...) end
end)

-- Unit-filtered events (their own frame each: RegisterUnitEvent replaces
-- earlier registrations of the same event on a frame).
function ns.OnUnit(event, unit, fn, unit2)
    local frame = CreateFrame("Frame")
    local ok
    if unit2 then
        ok = pcall(frame.RegisterUnitEvent, frame, event, unit, unit2)
    else
        ok = pcall(frame.RegisterUnitEvent, frame, event, unit)
    end
    if not ok then
        ns.missingEvents = ns.missingEvents or {}
        ns.missingEvents[event] = true
        return nil
    end
    local guarded = ns.Guard("unit:" .. event .. ":" .. unit, fn)
    frame:SetScript("OnEvent", function(_, _, ...) guarded(...) end)
    return frame
end

---------------------------------------------------------------------------
-- Ticker: one OnUpdate for the whole addon
---------------------------------------------------------------------------
local tickers = {}
function ns.Every(interval, tag, fn)
    tickers[#tickers + 1] = { interval = interval, left = 0, fn = ns.Guard("tick:" .. tag, fn) }
end
local frameFns = {}
function ns.EachFrame(tag, fn)
    frameFns[#frameFns + 1] = ns.Guard("frame:" .. tag, fn)
end

local updateFrame = CreateFrame("Frame")
updateFrame:SetScript("OnUpdate", function(_, elapsed)
    if not ns.ready then return end
    for i = 1, #frameFns do frameFns[i](elapsed) end
    for i = 1, #tickers do
        local t = tickers[i]
        t.left = t.left - elapsed
        if t.left <= 0 then
            t.left = t.interval
            t.fn()
        end
    end
end)

---------------------------------------------------------------------------
-- Saved settings
---------------------------------------------------------------------------
ns.defaults = {
    locked = true,
    x = 0, y = -118,            -- offset of the HUD's top centre from the screen centre
    scale = 1.0,
    width = 228,
    alphaCombat = 1.0,
    alphaIdle = 0.45,           -- out of combat with no hostile target
    visibility = "always",      -- "always" | "target" | "combat"
    hideMounted = true,
    theme = "auto",             -- "auto" | theme key (see Data.THEMES)
    language = "auto",          -- "auto" | "enUS" | "frFR"
    auraMode = "auto",          -- "auto" | "native" | "model"
    modules = {
        buffs = true,           -- active buffs + crowd control row
        tiles = true,           -- maintenance tiles (Slice and Dice, Rupture...)
        combo = true,
        energy = true,
        swing = true,
        main = true,            -- rotation / burst icons
        util = true,            -- utility icons
        items = true,           -- trinkets, potions, bandages, healthstones
        castbar = true,         -- target cast + interrupt alert
        poisons = true,         -- reminders between fights: poison and stone
        trinket = true,         -- the same: trinket to change
        pvp = false,            -- focus, controls running on others, shorter controls
    },
    stones = "always",          -- stones in those reminders: "always" | "instance" | "never"
    trinkets = "always",        -- trinket to change: "always" | "instance"
    -- Where the player put each reminder ("poison", "stone", "trinket"),
    -- whatever the build: { order = rank in their block } or, on its own,
    -- { row = "free", x, y, size } (as for the spells).
    reminderPlaces = {},
    sizes = {
        buffs = 22, tiles = 34, combo = 11, energy = 17, swing = 5, main = 34, util = 25, items = 25, castbar = 12, poisons = 20, pvp = 16,
    },
    -- Where the icon rows go: "stack" (inside the HUD, the default), or
    -- detached as a "row" or a "column" whose top-left corner sits at x, y
    -- from the HUD's top centre (nil until first moved: beside the HUD).
    -- perLine: icons per line, or per column (0 = automatic).
    rowLayout = { main = { mode = "stack" }, util = { mode = "stack" }, items = { mode = "stack" }, poisons = { mode = "stack" },
        castbar = { mode = "stack" }, pvp = { mode = "stack" } },
    pvpFocus = true,            -- in that part: the focus and its cast
    pvpTimers = true,           -- controls running on someone else than the target
    pvpMarks = true,            -- "1/2", "1/4", "0" on the controls that would be shorter
    poisonCharges = false,      -- the poison reminder also looks at the charges left
    energyText = true,
    energyTicks = true,
    energyCapGlow = true,
    capThreshold = 0.9,
    swingOffhand = true,
    countdownNumbers = true,
    showKeybinds = true,
    glow = {
        finisher = true, shank = true, missing = true, expiring = true, interrupt = true, riposte = true, garroteWindow = true,
        interruptNear = false,  -- Kick: only when the target is within its reach
        forgotten = false,      -- big cooldowns left unused in a fight
        tea = false,            -- Thistle Tea when the energy is almost empty
        coldBlood = false,      -- Cold Blood with enough points to finish
        feint = false,          -- in a group, Feint when about to pull the target
        garroteSoon = false,    -- Ghostly Strike when Garrote is about to end
        mutilatePoison = false, -- no lasting poison on the target or the weapons, with Mutilate
    },
    glowColor = "gold",         -- highlight colour: see Widgets.HIGHLIGHTS, or "theme"
    glowSize = 1.0,             -- halo size multiplier
    finisherAt = 0,             -- 0 = automatic (from the detected build)
    sound = { interrupt = false, finisher = false },
    -- Per-build overrides: builds[buildKey].spells[key] / .tiles[key] = true / false
    builds = {},
    customBuffs = "",           -- extra spell ids (self buffs) for the buff row
    customSpells = "",          -- extra spell ids (cooldowns) for the utility row
    customItems = "",           -- extra item ids for the items row (shown while carried or worn)
}

local function mergeDefaults(dst, src)
    for k, v in pairs(src) do
        if type(v) == "table" then
            if type(dst[k]) ~= "table" then dst[k] = {} end
            mergeDefaults(dst[k], v)
        elseif dst[k] == nil then
            dst[k] = v
        end
    end
end

ns.MergeDefaults = mergeDefaults

function ns.LoadSettings()
    -- A character that never ran Surin sees the welcome page once.
    local fresh = type(SurinCharDB) ~= "table" or next(SurinCharDB) == nil
    if type(SurinCharDB) ~= "table" then SurinCharDB = {} end
    if type(SurinDB) ~= "table" then SurinDB = {} end
    mergeDefaults(SurinCharDB, ns.defaults)
    ns.db = SurinCharDB
    if not fresh and ns.db.welcomed == nil then ns.db.welcomed = true end
    -- 1.5.0: trinkets left the rotation row for the items row. Reordering
    -- the rotation row in 1.4.0 had pinned them there: unpin them once.
    if not ns.db.trinketsMoved then
        for _, build in pairs(ns.db.builds) do
            local places = type(build) == "table" and build.place
            if type(places) == "table" then
                for _, slot in ipairs(ns.TRINKET_SLOTS) do
                    local place = places[slot.key]
                    if type(place) == "table" and place.row == "main" then places[slot.key] = nil end
                end
            end
        end
        ns.db.trinketsMoved = true
    end
end

function ns.ResetSettings()
    local keep = SurinCharDB
    for k in pairs(keep) do keep[k] = nil end
    mergeDefaults(keep, ns.defaults)
    keep.trinketsMoved = true
    keep.welcomed = true
    ns.db = keep
end

---------------------------------------------------------------------------
-- When may the HUD be laid out? Its frames host the game's protected aura
-- buttons: moving or resizing them is refused in combat, and in any other
-- state where the client refuses protected calls. Layout work is done when
-- allowed, and queued otherwise.
---------------------------------------------------------------------------
function ns.InCombat()
    return InCombatLockdown and InCombatLockdown() and true or false
end

local RESTRICTIONS = { "Combat", "Encounter", "ChallengeMode", "PvPMatch" }

-- Name of an active restriction (fight, boss encounter, PvP match...) during
-- which the client hides combat data from addons, or nil. A battleground
-- keeps "PvPMatch" active for the whole match, in and out of combat.
function ns.Restriction()
    local RA = C_RestrictedActions
    local types = Enum and Enum.AddOnRestrictionType
    if RA and RA.IsAddOnRestrictionActive and types then
        for _, name in ipairs(RESTRICTIONS) do
            local kind = types[name]
            if kind ~= nil and ns.Bool(ns.Call(RA.IsAddOnRestrictionActive, kind)) == true then
                return name
            end
        end
    end
    if ns.InCombat() then return "Combat" end
    return nil
end

-- frame: the one to ask about, instead of the HUD.
function ns.CanLayout(frame)
    if ns.InCombat() then return false end
    local RA = C_RestrictedActions
    frame = frame or ns.root
    if RA and RA.CheckAllowProtectedFunctions and frame then
        local allowed = ns.Call(RA.CheckAllowProtectedFunctions, frame, true)
        if not ns.IsSecret(allowed) and allowed == false then return false end
    end
    return true
end

local pendingRebuild = false
local builtOnce = false
function ns.RequestRebuild()
    if not ns.ready then
        pendingRebuild = true
        return
    end
    local blocked = not ns.CanLayout()
    if blocked and builtOnce then
        pendingRebuild = true
        return
    end
    -- The very first build may run while blocked (login or /reload in the
    -- middle of a fight): nothing protected exists yet. It is done again
    -- later, to attach the game's aura display.
    pendingRebuild = blocked
    builtOnce = true
    ns.Fire("REBUILD")
end

local function retryRebuild()
    if pendingRebuild and ns.ready and ns.CanLayout() then
        pendingRebuild = false
        ns.Fire("REBUILD")
    end
end
function ns.RebuildPending()
    return pendingRebuild
end

---------------------------------------------------------------------------
-- Startup
---------------------------------------------------------------------------
local function isRogue()
    local _, class = UnitClass("player")
    return ns.Plain(class) == "ROGUE"
end

local started = false
local function start()
    if started then return end
    started = true
    ns.LoadSettings()
    if not isRogue() then
        ns.notRogue = true
        return
    end
    ns.Fire("INIT")          -- modules create their frames
    ns.ready = true
    ns.RequestRebuild()
end

ns.On("PLAYER_LOGIN", start)
ns.On("PLAYER_ENTERING_WORLD", function()
    start()
    if ns.ready then ns.RequestRebuild() end
end)
ns.On("PLAYER_REGEN_ENABLED", function()
    ns.Fire("COMBAT", false)
    retryRebuild()
end)
ns.On("PLAYER_REGEN_DISABLED", function()
    ns.Fire("COMBAT", true)
end)
ns.On("ADDON_RESTRICTION_STATE_CHANGED", function()
    ns.Fire("RESTRICTION")
    retryRebuild()
end)
ns.Every(2, "pendingRebuild", retryRebuild)

---------------------------------------------------------------------------
-- Slash commands
---------------------------------------------------------------------------
local function diag()
    ns.Print("v" .. ns.version .. "  interface " .. tostring(select(4, GetBuildInfo())))
    if ns.notRogue then ns.Print("Not a rogue: HUD inactive.") return end
    local b = ns.build
    if b then ns.Print("Build: " .. tostring(b.label) .. "  finisher at " .. tostring(ns.FinisherAt and ns.FinisherAt())) end
    ns.Print("Secrets API: " .. tostring(issecretvalue ~= nil) .. "  auras: " .. tostring(ns.auraPath or "?"))
    local inInstance, instanceType = ns.Call(IsInInstance)
    ns.Print("Restriction: " .. tostring(ns.Restriction() or "none") .. "  combat lockdown: " .. tostring(ns.InCombat())
        .. "  layout allowed: " .. tostring(ns.CanLayout()) .. "  rebuild waiting: " .. tostring(ns.RebuildPending())
        .. "  instance: " .. tostring(ns.Plain(instanceType) or ns.Plain(inInstance)))
    ns.Print("Talents read exactly: " .. tostring(ns.talentsExact))
    if ns.auraNotes then
        for k, v in pairs(ns.auraNotes) do ns.Print("  aura " .. k .. ": " .. tostring(v)) end
    end
    if ns.missingEvents then
        local list = {}
        for e in pairs(ns.missingEvents) do list[#list + 1] = e end
        ns.Print("Unknown events: " .. table.concat(list, ", "))
    end
    local any = false
    for tag, err in pairs(ns.errors) do
        any = true
        ns.Print("|cffff6060" .. tag .. "|r x" .. tostring(errorCount[tag]) .. ": " .. err)
    end
    if not any then ns.Print("No errors recorded.") end
    ns.Fire("DIAG")
end

SLASH_SURIN1 = "/surin"
SLASH_SURIN2 = "/srn"
SlashCmdList["SURIN"] = function(msg)
    msg = (msg or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
    local cmd, arg = msg:match("^(%S+)%s*(.*)$")
    cmd = cmd or ""
    if ns.notRogue then ns.Print("This character is not a rogue.") return end
    if cmd == "" or cmd == "options" or cmd == "config" then
        ns.Fire("OPTIONS")
    elseif cmd == "layout" or cmd == "ordre" or cmd == "order" then
        ns.Fire("OPTIONS", "layout")
    elseif cmd == "share" or cmd == "copy" or cmd == "partage" then
        ns.Fire("OPTIONS", "share")
    elseif cmd == "lock" then
        ns.db.locked = true
        ns.Fire("LOCK", true)
    elseif cmd == "unlock" or cmd == "move" then
        ns.db.locked = false
        ns.Fire("LOCK", false)
    elseif cmd == "test" then
        ns.Fire("TEST_TOGGLE")
    elseif cmd == "reset" then
        ns.ResetSettings()
        ns.RequestRebuild()
        ns.Print("Settings reset.")
    elseif cmd == "scale" and tonumber(arg) then
        ns.db.scale = math.max(0.5, math.min(2.5, tonumber(arg)))
        ns.RequestRebuild()
    elseif cmd == "auras" and (arg == "auto" or arg == "native" or arg == "model") then
        ns.db.auraMode = arg
        ns.RequestRebuild()
        ns.Print("Aura display: " .. arg)
    elseif cmd == "keys" then
        ns.Fire("KEYS_DIAG")
    elseif cmd == "diag" then
        diag()
    else
        ns.Print("/surin  |  layout  |  share  |  lock  |  unlock  |  test  |  scale <0.5-2.5>  |  auras auto/native/model  |  keys  |  reset  |  diag")
    end
end
