-- "Try the real HUD": every part moves, the reminders are only there at rest, and
-- the game is back afterwards.
TESTDIR = arg[1]
local ADDONDIR = arg[2]
local mode = arg[3] or "native"
dofile(TESTDIR .. "/mock.lua")
local M = MOCK
local function know(ids) for _, id in ipairs(ids) do M.player.known[id] = true end end
know({ 11294, 25300, 31016, 6774, 11275, 11290, 1833, 8643, 1769, 11286, 11305, 5277, 1857, 1787, 2094, 25302, 11198, 11269, 11297, 1725, 1329549, 438040, 13877, 14177, 14278, 16511, 1325758 })
M.player.talents = { [1329328] = 1, [13877] = 1, [14165] = 3, [14177] = 1, [1329284] = 5, [14278] = 1 }
if mode == "model" then M.noAuraContainer = true AuraContainerSortMethod = nil end

local ns = {}
for line in io.lines(ADDONDIR .. "/Surin.toc") do
    line = line:gsub("\r", "")
    if line:match("%.lua$") and not line:match("^#") then assert(loadfile(ADDONDIR .. "/" .. line))("Surin", ns) end
end
local fails = 0
local function check(label, cond, detail)
    print((cond and "  ok   " or "  FAIL ") .. label .. ((not cond and detail ~= nil) and ("  -> " .. tostring(detail)) or ""))
    if not cond then fails = fails + 1 end
end
local function icon(rowName, key)
    local row = ns.modules[rowName]
    for _, i in ipairs(row.sets[row.activeSet]) do if i.key == key then return i end end
end
local function tile(key)
    for _, t in ipairs(ns.modules.tiles.shown) do if t.key == key then return t end end
end

SurinCharDB = { welcomed = true }
M.bags = { [8928] = 3, [20844] = 3 }
M.items = { [8928] = { name = "Instant Poison VI", spell = 11340 }, [20844] = { name = "Deadly Poison V", spell = 25351 } }
M.fire("PLAYER_LOGIN")
M.advance(1)
ns.db.modules.pvp = true
ns.RequestRebuild() M.advance(0.3)
local pvp, reminders, castbar = ns.modules.pvp, ns.modules.poisons, ns.modules.castbar
M.setCombat(true) M.advance(0.3) M.cast(6774) M.setCombat(false) M.advance(0.3)
ns.timers.snd = { start = GetTime(), dur = 60 }

-- From the options: the window makes room, then comes back.
SlashCmdList["SURIN"]("") M.advance(0.1)
local function press(test) for _, f in ipairs(M.frames) do if f.__kind == "Button" and test(f) then M.click(f) M.advance(0.1) return true end end end
press(function(f) return rawget(f, "value") == "more" end)
check("started by its button", press(function(f) return rawget(f, "text") and f.text.__text == ns.L.TEST end) and ns.demo ~= nil)
check("the window makes room", not SurinOptions:IsShown())
local function words(key)
    for _, f in ipairs(M.frames) do
        if f.__kind == "FontString" and f.__text == ns.L[key] then
            local p = f
            while p and p ~= UIParent do if not p.__shown then p = nil break end p = p.__parent end
            if p then return true end
        end
    end
    return false
end
check("a banner says so at once", words("DEMO_title") and words("DEMO_stealth"))
check("it starts by something", ns.demo.phase == "stealth" and ns.modules.util.activeSet == "opener")

local seen = { energy = {}, points = {}, names = {}, phases = {}, times = {} }
local function count(t) local n = 0 for _ in pairs(t) do n = n + 1 end return n end
local kick, protected, focusCast, cooling, mark, openers, wrong = false, false, false, 0, false, false, nil
local function anyReminder() for _, byKind in pairs(reminders.marks) do for _, m in pairs(byKind) do if m:IsShown() then return true end end end return false end
local backwards, before = 0, {}
local function follow(unit, f, casting)
    local share = casting and f.bar.__value / (f.bar.__max or 1) or nil
    if share and before[unit] and share < before[unit] - 0.001 then backwards = backwards + 1 end
    before[unit] = share
end
for _ = 1, 260 do
    for _ = 1, 6 do                              -- as many pictures as the game draws
        M.advance(1 / 60, 1 / 60)
        local casts = ns.demo and ns.demo.casts or {}
        follow("target", castbar.frame, casts.target ~= nil and castbar.frame.__alpha == 1)
        follow("focus", pvp.lines[1], casts.focus ~= nil)
    end
    if not ns.demo then break end
    local phase = ns.demo.phase
    seen.phases[phase] = true
    if anyReminder() ~= (phase == "rest") then wrong = phase end
    if phase == "stealth" and ns.modules.util.activeSet == "opener" then openers = true end
    if phase == "fight" then
        seen.energy[ns.modules.energy.frame.text.__text or "?"] = true
        seen.points[ns.state.cp] = true
        if castbar.frame.__alpha == 1 then
            seen.names[castbar.frame.text.__text] = true
            if castbar.frame.dull.__alpha == 1 then protected = true end
        end
        local one = icon("util", "kick")
        if one and one.interruptOn then kick = true end
        if one and one.cdState == "cooling" then cooling = cooling + 1 end
        local gouge = icon("util", "gouge")
        if gouge and gouge.shorterText and gouge.shorterText:IsShown() then mark = gouge.shorterText.__text end
        if pvp.lines[1].text.__text ~= ns.L.PVP_FOCUS_NAME then focusCast = true end
        for _, line in ipairs(pvp.lines) do if line:IsShown() and (line.time.__text or "") ~= "" then seen.times[line.time.__text] = true end end
    end
end
check("stealthed, in a fight, then after it", seen.phases.rest and seen.phases.stealth and seen.phases.fight)
check("the reminders at rest only", wrong == nil, wrong)
check("the openers while stealthed", openers)
check("the energy goes up and down", count(seen.energy) > 30, count(seen.energy))
check("the points build up to five and are spent", seen.points[0] and seen.points[5] and count(seen.points) == 6, count(seen.points))
check("the target casts, and Kick lights up", count(seen.names) >= 1 and kick)
check("Kick is then on cooldown", cooling > 20, cooling)
check("a cast that cannot be interrupted: grey", protected)
check("the focus casts", focusCast)
check("no bar goes back while it fills", backwards == 0, backwards)
check("the time of the controls runs", count(seen.times) > 30, count(seen.times))
check("the next Gouge would be shorter", mark == "1/2", mark)

check("over by itself", ns.demo == nil and not words("DEMO_title"))
M.advance(0.3)
check("the game is back", ns.state.combat == false and ns.state.hostile == false and ns.state.stealth == false and ns.state.cp == 0)
check("its timers too", ns.timers.snd ~= nil and ns.timers.snd.dur == 60 and ns.timers.rupture == nil)
check("no cooldown left on the icons", icon("util", "kick").cdState == "ready", icon("util", "kick").cdState)
check("no cast nor line left", castbar.frame.__alpha == 0 and not pvp.lines[1]:IsShown())
check("the window is back", SurinOptions:IsShown())
SlashCmdList["SURIN"]("")

-- A real fight comes first
SlashCmdList["SURIN"]("test") M.advance(8)
check("started again by its command", ns.demo ~= nil)
M.setCombat(true) M.advance(0.3)
check("a real fight stops it", ns.demo == nil and ns.state.combat == true)
SlashCmdList["SURIN"]("test") M.advance(0.3)
check("and it does not start in a fight", ns.demo == nil)
M.setCombat(false) M.advance(0.3)
SlashCmdList["SURIN"]("test") M.advance(3) SlashCmdList["SURIN"]("test") M.advance(0.3)
check("the command stops it", ns.demo == nil)

SlashCmdList["SURIN"]("") M.advance(0.1)
press(function(f) return rawget(f, "text") and f.text.__text == ns.L.TEST and f:IsShown() end)
M.advance(2)
check("started from the window again", ns.demo ~= nil and not SurinOptions:IsShown())
press(function(f) return rawget(f, "text") and f.text.__text == ns.L.DEMO_stop end)
check("the button of the banner stops it, the window is back", ns.demo == nil and SurinOptions:IsShown())

for tag, err in pairs(ns.errors) do fails = fails + 1 print("  ERROR " .. tag .. ": " .. err) end
for _, msg in ipairs(M.swallowed) do fails = fails + 1 print("  SWALLOWED " .. msg) end
print(fails == 0 and "demo: all checks passed" or "demo: FAILED " .. fails)
os.exit(fails == 0 and 0 or 1)
