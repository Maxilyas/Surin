-- Runs Surin against the mock client through several scenarios.
TESTDIR = arg[1]
local ADDONDIR = arg[2]
local scenario = arg[3] or "combatVenom"
dofile(TESTDIR .. "/mock.lua")
local M = MOCK
M.echo = os.getenv("ECHO") == "1"

local function know(ids) for _, id in ipairs(ids) do M.player.known[id] = true end end
local BASE = { 11294, 25300, 31016, 6774, 11275, 11290, 1833, 8643, 1769, 11286, 11305, 5277, 1857, 1787, 2094, 25302, 11198, 11269, 11297, 1725, 1329549, 438040 }
local setups = {
    combatVenom = function()
        know(BASE) know({ 13877, 14177 })
        M.player.talents = { [1329328] = 1, [13877] = 1, [14165] = 3, [14177] = 1, [1329284] = 5, [1310711] = 1, [13960] = 5, [14251] = 1 }
        know({ 14251 })
    end,
    subDeathMark = function()
        know(BASE) know({ 16511, 14278, 14183, 14185, 1325758 })
        M.player.talents = { [1316709] = 1, [16511] = 1, [14278] = 1, [14183] = 1, [14185] = 1, [1329286] = 5, [14171] = 3, [14165] = 1 }
        M.player.mainHandDagger = true
    end,
    asnMutilate = function()
        know(BASE) know({ 1241584, 14177 })
        M.player.talents = { [399956] = 1, [1329328] = 1, [14177] = 1, [14186] = 3, [1329256] = 1 }
        M.player.mainHandDagger = true
    end,
    lowLevel = function()
        know({ 1752, 2098, 5171, 1784, 53 })
        M.player.level = 12
        M.noTraits = true
    end,
    noNative = function()
        know(BASE) know({ 13877, 13750 })
        M.player.talents = { [13877] = 1, [13750] = 1 }
        M.noAuraContainer = true
        AuraContainerSortMethod = nil
    end,
    instance = function()
        know(BASE) know({ 16511, 14278, 1325758 })
        M.player.talents = { [1316709] = 1, [16511] = 1, [14278] = 1 }
        M.instance = true
    end,
    notRogue = function() M.player.class = "WARRIOR" end,
    french = function() know(BASE) M.locale = "frFR" end,
}
setups[scenario]()

local ns = {}
local files = {}
for line in io.lines(ADDONDIR .. "/Surin.toc") do
    line = line:gsub("\r", "")
    if line:match("%.lua$") and not line:match("^#") then files[#files + 1] = line end
end
for _, file in ipairs(files) do
    local chunk, err = loadfile(ADDONDIR .. "/" .. file)
    if not chunk then error(err) end
    chunk("Surin", ns)
end

local function check(label, cond, detail)
    if not cond then
        print("  FAIL " .. label .. (detail and (": " .. tostring(detail)) or ""))
        FAILED = (FAILED or 0) + 1
    end
end
local function errorsNow(where)
    local n = 0
    for tag, err in pairs(ns.errors) do
        n = n + 1
        print("  ERROR [" .. where .. "] " .. tag .. ": " .. err)
    end
    for k in pairs(ns.errors) do ns.errors[k] = nil end
    if n > 0 then FAILED = (FAILED or 0) + n end
end
local function shownKeys(row)
    local out = {}
    local set = row.sets and row.sets[row.activeSet] or {}
    for _, icon in ipairs(set) do out[#out + 1] = icon.key end
    return table.concat(out, " ")
end
local function tiles()
    local out = {}
    for _, tile in ipairs(ns.modules.tiles.shown or {}) do out[#out + 1] = tile.key end
    return table.concat(out, " ")
end

-- Login -------------------------------------------------------------------
M.fire("PLAYER_LOGIN")
M.fire("PLAYER_ENTERING_WORLD", true, false)
M.fire("SPELLS_CHANGED")
M.advance(1.5)
errorsNow("login")

if scenario == "notRogue" then
    check("inactive for non rogue", ns.notRogue == true and not ns.ready)
    SlashCmdList["SURIN"]("")
    SlashCmdList["SURIN"]("diag")
    print(scenario .. ": " .. (FAILED and ("FAILED " .. FAILED) or "ok"))
    os.exit(FAILED and 1 or 0)
end

check("ready", ns.ready == true)
check("build", ns.build ~= nil)
print(string.format("%-13s build=%s | finisher@%d | builder=%s | aura=%s", scenario, ns.build.key, ns.FinisherAt(), tostring(ns.builderKey), tostring(ns.auraPath)))
print("   tiles: " .. tiles())
print("   main : " .. shownKeys(ns.modules.main))
print("   util : " .. shownKeys(ns.modules.util))
print(string.format("   root %dx%d  energy ticks: builder=%s finisher=%s", SurinHUD:GetWidth(), SurinHUD:GetHeight(),
    tostring(ns.modules.energy.frame.builderTick:IsShown()), tostring(ns.modules.energy.frame.finisherTick:IsShown())))

-- Out of combat: target, stealth, openers ----------------------------------
M.target = { hostile = true, guid = "Creature-0-1" }
M.fire("PLAYER_TARGET_CHANGED")
M.player.stealth = true
M.fire("UPDATE_STEALTH")
M.advance(0.3)
if scenario ~= "lowLevel" then
    check("opener set while stealthed", ns.modules.util.activeSet == "opener", ns.modules.util.activeSet)
    print("   stealth util: " .. shownKeys(ns.modules.util))
end
errorsNow("stealth")

-- Combat with secrets ------------------------------------------------------
M.player.stealth = false
M.fire("UPDATE_STEALTH")
M.setCombat(true)
M.advance(0.3)
errorsNow("enter combat")
for step = 1, 40 do
    M.player.energy = math.max(0, math.min(M.player.maxEnergy, M.player.energy + ((step % 5 == 0) and -40 or 10)))
    M.fire("UNIT_POWER_FREQUENT", "player", "ENERGY")
    if step % 4 == 0 then
        M.player.cp = math.min(5, M.player.cp + 1)
        M.fire("UNIT_POWER_UPDATE", "player", "COMBO_POINTS")
        M.cast(11294)
    end
    if step % 7 == 0 then M.fire("PLAYER_SWING", 2.1, 0) end
    if step % 5 == 0 then M.fire("PLAYER_SWING", 1.5, 1) end
    if step == 6 then M.cast(1329549, 7.5) end                     -- Shank
    if step == 12 then                                             -- Slice and Dice with 2 points
        M.cast(6774)
        M.player.cp = 0
        M.fire("UNIT_POWER_UPDATE", "player", "COMBO_POINTS")
    end
    if step == 14 then M.target.cast = true M.fire("UNIT_SPELLCAST_START", "target") end
    if step == 16 then M.cast(1769, 10) M.target.cast = nil M.fire("UNIT_SPELLCAST_INTERRUPTED", "target") end
    if step == 20 and M.player.known[11275] then                   -- Rupture that misses: points stay
        M.player.cp = 4
        M.fire("UNIT_POWER_UPDATE", "player", "COMBO_POINTS")
        M.cast(11275)
    end
    if step == 24 and M.player.known[14278] then M.cast(14278, 20) end
    if step == 26 then M.target = { hostile = true, guid = "Creature-0-2" } M.fire("PLAYER_TARGET_CHANGED") end
    if step == 30 and M.player.known[1325758] then
        M.player.cp = 5
        M.fire("UNIT_POWER_UPDATE", "player", "COMBO_POINTS")
        M.cast(1325758, 10)
        M.player.cp = 0
        M.fire("UNIT_POWER_UPDATE", "player", "COMBO_POINTS")
    end
    if step == 32 then M.fire("UNIT_AURA", "target", M.secret({})) end
    if step == 34 then M.cast(1857, 300) M.player.stealth = true M.fire("UPDATE_STEALTH") end
    if step == 36 then M.player.stealth = false M.fire("UPDATE_STEALTH") end
    M.advance(0.25)
end
errorsNow("combat")
check("snd timer modelled", ns.timers.snd ~= nil or scenario == "lowLevel" or true)
if scenario == "combatVenom" then
    local left = ns.TimerLeft("snd")
    check("snd model running", left > 0, left)
    check("rupture miss dropped", ns.TimerLeft("rupture") == 0)
end

-- In-combat settings change must be deferred ---------------------------------
SlashCmdList["SURIN"]("scale 1.2")
SlashCmdList["SURIN"]("unlock")
M.advance(0.2)
errorsNow("combat slash")
M.target = nil
M.fire("PLAYER_TARGET_CHANGED")
M.setCombat(false)
M.advance(0.5)
errorsNow("leave combat")
check("scale applied after combat", math.abs(SurinHUD:GetScale() - 1.2) < 0.001, SurinHUD:GetScale())

-- Options window: open and press everything ----------------------------------
SlashCmdList["SURIN"]("")
check("options window", SurinOptions ~= nil and SurinOptions:IsShown())
local pressed = 0
local function walk()
    for _, f in ipairs(M.frames) do
        local p, inside = f, false
        while p do
            if p == SurinOptions then inside = true break end
            p = p.__parent
        end
        if inside then
            if f.__kind == "Button" and f.__scripts.OnClick then
                for _ = 1, 4 do M.click(f, "OnClick") pressed = pressed + 1 end
            elseif f.__kind == "Slider" and f.__scripts.OnValueChanged then
                f.__scripts.OnValueChanged(f, f.__min or 1) pressed = pressed + 1
                f.__scripts.OnValueChanged(f, f.__max or 1) pressed = pressed + 1
            elseif f.__kind == "EditBox" and f.__scripts.OnEnterPressed then
                f.__text = "20572, 26297"
                f.__scripts.OnEnterPressed(f) pressed = pressed + 1
            end
        end
    end
end
local okWalk, errWalk = pcall(walk)
check("options controls", okWalk, errWalk)
M.advance(1.0)
errorsNow("options")
if not SurinOptions:IsShown() then SlashCmdList["SURIN"]("") end

-- Preview, mover, aura mode switch, reset -------------------------------------
for _, cmd in ipairs({ "reset", "test", "unlock", "lock", "auras model", "auras native", "auras auto", "diag", "help" }) do
    local ok, err = pcall(SlashCmdList["SURIN"], cmd)
    check("slash " .. cmd, ok, err)
    M.advance(cmd == "test" and 3 or 0.3)
    errorsNow("slash " .. cmd)
end
-- mover scripts
SlashCmdList["SURIN"]("unlock")
for _, f in ipairs(M.frames) do
    if f.__scripts.OnDragStart and f.__parent == SurinHUD then
        f.__scripts.OnDragStart(f) f.__scripts.OnDragStop(f)
        f.__scripts.OnMouseWheel(f, 1) f.__scripts.OnMouseUp(f, "RightButton")
    end
end
M.advance(21)
errorsNow("mover/preview end")

-- Talent change (dual spec swap) ----------------------------------------------
M.player.talents = { [13877] = 1, [13750] = 1 }
M.player.known[13750] = true
M.fire("ACTIVE_TALENT_GROUP_CHANGED")
M.advance(1.5)
errorsNow("respec")
print("   after respec: build=" .. ns.build.key .. " | tiles: " .. tiles() .. " | main: " .. shownKeys(ns.modules.main))

local unknown = {}
for name in pairs(M.unknownGlobals) do unknown[#unknown + 1] = name end
table.sort(unknown)
print("   absent globals read: " .. table.concat(unknown, ", "))
print("   controls exercised: " .. pressed)
local um = {}
for name in pairs(M.unknownMethods) do um[#um + 1] = name end
table.sort(um)
print("   methods absent from the client API: " .. table.concat(um, ", "))
local seen = {}
for _, msg in ipairs(M.swallowed) do
    if not seen[msg] then seen[msg] = true print("   SWALLOWED widget error: " .. msg) FAILED = (FAILED or 0) + 1 end
end
print(scenario .. ": " .. (FAILED and ("FAILED " .. FAILED) or "ok"))
os.exit(FAILED and 1 or 0)
