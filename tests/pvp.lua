-- The PvP block (focus, controls running on others, controls that get shorter)
-- and the alerts of Subtlety and Mutilate.
TESTDIR = arg[1]
local ADDONDIR = arg[2]
local mode = arg[3] or "native"
dofile(TESTDIR .. "/mock.lua")
local M = MOCK
local function know(ids) for _, id in ipairs(ids) do M.player.known[id] = true end end
know({ 11294, 25300, 31016, 6774, 11275, 11290, 1833, 8643, 1769, 11286, 11305, 5277, 1857, 1787, 2094, 25302, 11198, 11269, 11297, 1725, 1329549, 438040, 13877, 14177, 14278, 16511, 1325758 })
know({ 399956 })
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

M.fire("PLAYER_LOGIN")
M.advance(1)
local pvp = ns.modules.pvp
local FOE = { hostile = true, player = true, guid = "Player-A", name = "Anna" }
local OTHER = { hostile = true, player = true, guid = "Player-B", name = "Bruno" }
local HEALER = { hostile = true, player = true, guid = "Player-C", name = "Carla" }
local function target(unit) M.target = unit M.player.cp = 0 M.fire("PLAYER_TARGET_CHANGED") M.advance(0.2) end
local function focus(unit) M.focus = unit M.fire("PLAYER_FOCUS_CHANGED") M.advance(0.2) end
local function points(n) M.player.cp = n M.fire("UNIT_POWER_UPDATE", "player", "COMBO_POINTS") end
-- An ability on someone (the name the game sends with it), and the points it gives.
local function use(id, name, gives)
    M.fire("UNIT_SPELLCAST_SENT", "player", name or (M.target and M.target.name) or "", "guid", id)
    M.cast(id)
    if gives then points(M.player.cp + gives) end
    M.advance(0.7)
end
local function shownLines()
    M.advance(0.15)
    local out = {}
    for _, line in ipairs(pvp.lines) do
        if line:IsShown() then
            local text = line.text.__text
            out[#out + 1] = (issecretvalue(text) and "?" or tostring(text)) .. ":" .. tostring(line.time.__text)
        end
    end
    return table.concat(out, " ")
end
local function mark(key)
    M.advance(0.15)
    local one = icon("util", key)
    local text = one and one.shorterText
    return text ~= nil and text:IsShown() and text.__text or nil
end
local GOUGE, SAP, BLIND, KIDNEY, CHEAP = 11286, 11297, 2094, 8643, 1833

target(FOE)
M.setCombat(true) M.advance(1)
check("off by default", ns.defaults.modules.pvp == false and not pvp.frame:IsShown())
use(GOUGE, nil, 1)
check("nothing on the icons then", mark("gouge") == nil)
target(OTHER) target(FOE)
check("and no line", shownLines() == "")
M.setCombat(false) M.advance(40)

ns.db.modules.pvp = true
ns.RequestRebuild() M.advance(0.3)
check("over the target's cast, as wide as the HUD", pvp.frame:IsShown() and pvp.frame.__w == ns.db.width)
M.setCombat(true) M.advance(1)

-- Controls on someone else than the target
target(OTHER)
use(BLIND)
check("on the target: the game draws it, no line", shownLines() == "")
target(FOE)
check("another target: a line with the name and the time", shownLines():match("^Bruno:[89]") ~= nil, shownLines())
target(OTHER)
check("back on it: gone", shownLines() == "")
target(FOE)
M.advance(9)
check("over once its time is up", shownLines() == "", shownLines())
target(OTHER)
check("Blind never gets shorter", mark("blind") == nil)

-- Shorter and shorter
target(HEALER)
use(GOUGE, nil, 1)
check("a first Gouge: the next one lasts half", mark("gouge") == "1/2", mark("gouge"))
M.advance(6)
use(GOUGE, nil, 1)
check("then a quarter", mark("gouge") == "1/4", mark("gouge"))
M.advance(6)
use(GOUGE, nil, 1)
check("then nothing", mark("gouge") == "0", mark("gouge"))
check("the stuns are not concerned", mark("kidneyShot") == nil)
M.cooldowns[GOUGE] = { M.time, 5 } M.fire("SPELL_UPDATE_COOLDOWN")
check("not over the seconds before it is ready", mark("gouge") == nil and icon("util", "gouge").cdState == "cooling", mark("gouge"))
ns.db.countdownNumbers = false
check("unless they are not written", mark("gouge") == "0")
ns.db.countdownNumbers = true
M.cooldowns[GOUGE] = nil M.fire("SPELL_UPDATE_COOLDOWN")
target(FOE)
check("nor another player", mark("gouge") == nil)
target(HEALER)
check("still there when back on that one", mark("gouge") == "0", mark("gouge"))
M.advance(16)
check("pale when it may be over", icon("util", "gouge").shorterText.__alpha < 1)
M.advance(5)
check("gone after 20 seconds", mark("gouge") == nil)

-- A half Gouge runs for half its time
target(FOE)
M.advance(30)
use(GOUGE, nil, 1) M.advance(6)
use(GOUGE, nil, 1)
target(OTHER)
local left = tonumber(shownLines():match("Anna:([%d.]+)"))
check("the second line counts half the time", left ~= nil and left < 2.4, shownLines())
M.advance(30)

-- What misses
target(FOE)
use(GOUGE)                                   -- no point gained: dodged
check("a dodged Gouge counts for nothing", mark("gouge") == nil, mark("gouge"))
points(5)
M.fire("UNIT_SPELLCAST_SENT", "player", "Anna", "guid", KIDNEY) M.cast(KIDNEY) M.advance(0.7)
check("a Kidney Shot that keeps the points: missed", mark("kidneyShot") == nil, mark("kidneyShot"))
M.fire("UNIT_SPELLCAST_SENT", "player", "Anna", "guid", KIDNEY) M.cast(KIDNEY) points(0) M.advance(0.7)
check("one that spends them: the next one is shorter", mark("kidneyShot") == "1/2", mark("kidneyShot"))
check("Gouge does not share with it", mark("gouge") == nil)

FOE.dead = true M.advance(0.3) FOE.dead = nil
check("dead and back: full length again", mark("kidneyShot") == nil, mark("kidneyShot"))

-- The game refuses to tell about the focus: no error
do
    local info = UnitCastingInfo
    UnitCastingInfo = function(unit) if unit == "focus" then error("restricted") end return info(unit) end
    focus(HEALER)
    check("a cast that cannot be read: the name stays", shownLines():match("Carla:") ~= nil, shownLines())
    UnitCastingInfo = info
    focus(nil)
end

-- A blow wakes up
M.advance(30) points(0)
use(GOUGE, nil, 1)
use(11294, nil, 1)
target(OTHER)
check("hit after a Gouge: no line left", shownLines() == "", shownLines())

-- Sap on a monster: a line, but it does not get shorter
M.advance(30)
M.setCombat(false)
target({ hostile = true, guid = "Creature-S", name = "Guard" })
use(SAP)
target({ hostile = true, guid = "Creature-T", name = "Dog" })
check("a sapped monster too", shownLines():match("^Guard:4") ~= nil, shownLines())
M.setCombat(true) M.advance(1)
check("kept when the fight starts", shownLines():match("^Guard:4") ~= nil, shownLines())
target({ hostile = true, guid = "Creature-S", name = "Guard", dead = true })
target(FOE)
check("dead: gone", shownLines() == "", shownLines())
check("a rank 1 Sap lasts 25 seconds", ns.AURAS.sap.dur(0, {}, 6770) == 25 and ns.AURAS.sap.dur(0, {}, 11297) == 45)

-- Two Saps at once, with the talent that allows it
do
    local function sapped(guid, name) target({ hostile = true, guid = guid, name = name }) use(SAP) end
    M.setCombat(false) M.advance(60)
    sapped("Creature-1", "First") sapped("Creature-2", "Second")
    target({ hostile = true, guid = "Creature-3", name = "Third" })
    check("one Sap at a time: the first one is over", shownLines():match("First") == nil and shownLines():match("Second:4") ~= nil, shownLines())
    M.advance(60)
    ns.talents.quickGetaway = 1
    sapped("Creature-1", "First") sapped("Creature-2", "Second")
    target({ hostile = true, guid = "Creature-3", name = "Third" })
    check("Quick Getaway: both run", shownLines():match("First:4") ~= nil and shownLines():match("Second:4") ~= nil, shownLines())
    use(SAP)
    target(FOE)
    check("a third one: the oldest is over", shownLines():match("First") == nil and shownLines():match("Second:4") ~= nil and shownLines():match("Third:4") ~= nil, shownLines())
    M.advance(60)
    M.setCombat(true) M.advance(1)
end

-- The focus
focus(HEALER)
check("the focus: its name", shownLines() == "Carla:", shownLines())
HEALER.cast = true
M.fire("UNIT_SPELLCAST_START", "focus")
check("its cast", shownLines() == "?:", shownLines())
HEALER.cast = "protected" M.advance(0.3)
M.advance(0.1)
check("grey when it cannot be interrupted", M.visibleAlpha(pvp.lines[1].dull) > 0)
HEALER.cast = nil
M.fire("UNIT_SPELLCAST_STOP", "focus")
check("its name again", shownLines() == "Carla:", shownLines())
do                                               -- a cast whose times can be read, followed picture by picture
    local info, duration, from = UnitCastingInfo, UnitCastingDuration, M.time
    UnitCastingInfo = function(unit)
        if unit ~= "focus" or M.time > from + 2 then return nil end
        return "Heal", "Heal", 1, from * 1000, (from + 2) * 1000, false, "guid", false, 1
    end
    UnitCastingDuration = function() return nil end
    M.fire("UNIT_SPELLCAST_START", "focus")
    local before, back, most = 0, 0, 0
    for _ = 1, 110 do
        M.advance(1 / 60, 1 / 60)
        local share = pvp.lines[1].bar.__value / pvp.lines[1].bar.__max
        if share < before - 0.001 then back = back + 1 end
        before, most = share, math.max(most, share)
    end
    check("its bar fills without ever going back", back == 0 and most > 0.8, back .. " " .. most)
    UnitCastingInfo, UnitCastingDuration = info, duration
    M.advance(1) M.fire("UNIT_SPELLCAST_STOP", "focus") M.advance(0.2)
end
check("with its portrait", pvp.lines[1].icon.__portrait == "focus" and pvp.lines[1].icon.__alpha ~= 0)
use(BLIND, "Carla")
check("Blind sent on the focus by a macro goes to the focus", pvp.running[#pvp.running].victim == "Player-C")
if mode == "native" then
    check("drawn by the game on its line, not twice", shownLines() == "Carla:", shownLines())
else
    check("without the game's display: a line", shownLines():match("^Carla: Carla:%d") ~= nil, shownLines())
end
HEALER.hostile = false M.advance(0.3)
check("a friend as focus: no line for it", not shownLines():match("^Carla: "), shownLines())
HEALER.hostile = true
focus(nil)
check("no focus: no line for it", shownLines():match("^Carla:%d") ~= nil, shownLines())
M.advance(30)

-- Where the game hides who is who (battlegrounds)
M.instance, M.hideNames = true, true
target(OTHER)
use(GOUGE, "", 1)
check("identity hidden: counted while the target stays", mark("gouge") == "1/2", mark("gouge"))
target(FOE)
check("forgotten with another target, but the line goes on, name hidden", mark("gouge") == nil and shownLines():match("^%?:%d") ~= nil, shownLines())
M.instance, M.hideNames = false, false
M.fire("PLAYER_ENTERING_WORLD") M.advance(0.3)
check("another zone: nothing left", shownLines() == "" and next(pvp.shorter) == nil)

-- Its parts, and its place
M.setCombat(false) M.advance(1)
target(nil)
ns.db.locked = false ns.Fire("LOCK", false) M.advance(0.3)
local four = shownLines()
check("being moved: examples in the four lines", select(2, four:gsub(":", "")) == 4, four)
local block, bar = pvp.frame, ns.modules.castbar.frame
check("framed, to be taken hold of", block.editEdge[1]:IsShown())
check("the target's cast too, with something in it", bar.editEdge[1]:IsShown() and bar.__alpha == 1 and bar.text.__text == ns.L.PART_castbar)
local function run(f, script, ...) f.__scripts[script](f, ...) M.advance(0.3) end
run(block, "OnMouseWheel", 1)
check("the wheel changes its size", ns.db.sizes.pvp == 17)
run(block, "OnDragStart") run(block, "OnDragStop")
check("dropped: it has a place of its own", pvp.detached and type(ns.db.rowLayout.pvp.x) == "number")
run(block, "OnMouseUp", "RightButton")
check("a right click puts it back", not pvp.detached and ns.db.rowLayout.pvp.mode == "stack")
local _, low = M.rect(block)
run(bar, "OnDragStart") run(bar, "OnDragStop")
check("the cast: a place of its own", ns.BlockPlace("castbar") ~= nil)
ns.db.rowLayout.castbar.x, ns.db.rowLayout.castbar.y = 200, 150
ns.RequestRebuild() M.advance(0.3)
local bx, by, bw, bh = M.rect(bar)
local rx, ry, rw, rh = M.rect(ns.root)
check("it stands there", math.abs(bx - (rx + rw / 2) - 200) < 1 and math.abs(by + bh - (ry + rh) - 150) < 1)
local _, lower = M.rect(block)
check("the PvP block comes down in its place", lower < low)
run(bar, "OnMouseUp", "RightButton")
check("back above the HUD", ns.BlockPlace("castbar") == nil and select(2, M.rect(block)) == low)

-- The reminders at the same place: a handle each, none over the other
do
    local before = ns.db.rowLayout
    ns.db.rowLayout = { castbar = { mode = "column", x = -100, y = 427 }, pvp = { mode = "column", x = -128, y = 427 }, poisons = { mode = "row", x = -85, y = 427 } }
    ns.RequestRebuild() M.advance(0.3)
    local handles, boxes = ns.Edit.RowHandles, {}
    for _, key in ipairs({ "poisons", "castbar", "pvp" }) do
        check("a handle for " .. key, handles[key] and handles[key]:IsShown())
        local x, y, w, h = M.rect(handles[key])
        boxes[#boxes + 1] = { x, y, x + w, y + h }
    end
    local over = false
    for i, a in ipairs(boxes) do for j, b in ipairs(boxes) do
        if i < j and a[1] < b[3] and b[1] < a[3] and a[2] < b[4] and b[2] < a[4] then over = true end
    end end
    check("none over another", not over)
    local others = ns.modules.poisons.frame
    run(handles.pvp, "OnEnter")
    check("over one: what covers its block fades", others.__alpha < 0.5 and block.__alpha == 1, others.__alpha)
    run(handles.pvp, "OnLeave")
    check("then comes back", others.__alpha == 1)
    run(handles.pvp, "OnMouseWheel", 1)
    check("the wheel on a handle too", ns.db.sizes.pvp == 18)
    run(handles.pvp, "OnMouseUp", "RightButton")
    check("a right click on it: back above the HUD, no handle any more", ns.BlockPlace("pvp") == nil and not handles.pvp:IsShown())
    ns.db.rowLayout = before
    ns.RequestRebuild() M.advance(0.3)
end
ns.db.modules.castbar = false ns.RequestRebuild() M.advance(0.3)
check("switched off: nothing to take hold of", not bar.editEdge[1]:IsShown() and bar.__alpha == 0)
ns.db.modules.castbar = true ns.RequestRebuild() M.advance(0.3)
ns.db.locked = true ns.Fire("LOCK", true) M.advance(0.3)
check("locked: no example left", shownLines() == "" and bar.__alpha == 0 and not bar.editEdge[1]:IsShown())

-- Subtlety: Ghostly Strike when Garrote is about to end
target({ hostile = true, guid = "Creature-U" })
M.setCombat(true) M.advance(0.5)
local ghost = icon("main", "ghostlyStrike")
check("Ghostly Strike: not lit by default", not ghost.glowOn)
ns.db.glow.garroteSoon = true M.advance(0.2)
check("lit when Garrote is missing", ghost.glowOn == true)
M.cast(11290) M.advance(0.3)
check("not while it runs", not ghost.glowOn)
local length = select(3, ns.TimerLeft("garrote"))
M.advance(length - 5)
check("nor 5 seconds before the end", not ghost.glowOn, ns.TimerLeft("garrote"))
M.advance(1.5)
check("lit in the last 4 seconds", ghost.glowOn == true, ns.TimerLeft("garrote"))
M.cast(14278, 20) M.advance(0.3)
check("not once it is used", not ghost.glowOn)

-- Mutilate: a lasting poison
if mode == "native" then
    M.setCombat(false) M.advance(0.5)
    M.bags = { [8928] = 3, [20844] = 3 }
    M.items = { [8928] = { name = "Instant Poison VI", spell = 11340 }, [20844] = { name = "Deadly Poison V", spell = 25351 } }
    local instant = { { 3, 625, 20 * 60000, 100 } }
    M.player.coatings = { [0] = instant, [1] = instant }
    local function reminded() M.fire("WEAPON_ENCHANT_CHANGED") M.advance(2.1) return ns.modules.poisons.wanted.poison end
    check("two Instant: nothing said by default", next(reminded()) == nil)
    ns.poisonLasts = false
    ns.BuildDB().tiles.poison = nil
    ns.RequestRebuild() M.advance(0.3)
    ns.db.glow.mutilatePoison = true
    ns.RequestRebuild() M.advance(0.3)
    local want = reminded()
    check("asked for: Deadly offered on the off hand", want[17] ~= nil and want[17].item == 20844 and want[16] == nil)
    check("and Instant is not in its list", want[17] and #want[17].choices == 1)
    M.player.coatings = { [0] = instant, [1] = { { 3, 2630, 20 * 60000, 100 } } }
    check("Deadly on it: nothing more", next(reminded()) == nil)
    ns.BuildDB().tiles.poison = true
    ns.RequestRebuild() M.advance(0.3)
    target({ hostile = true, guid = "Creature-V" })
    M.setCombat(true) M.advance(0.5)
    check("in a fight, the poison tile calls when it is missing", tile("poison") ~= nil and tile("poison").alertOn == true)
    ns.db.glow.mutilatePoison = false M.advance(0.3)
    check("not without the option", tile("poison").alertOn == false)
end

for tag, err in pairs(ns.errors) do fails = fails + 1 print("  ERROR " .. tag .. ": " .. err) end
for _, msg in ipairs(M.swallowed) do fails = fails + 1 print("  SWALLOWED " .. msg) end
print(fails == 0 and "pvp: all checks passed" or "pvp: FAILED " .. fails)
os.exit(fails == 0 and 0 or 1)
