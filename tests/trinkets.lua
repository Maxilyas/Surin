-- The trinket to change between two fights: which one is offered, the click
-- that puts it on, and what is remembered of the player's own changes.
TESTDIR = arg[1]
local ADDONDIR = arg[2]
dofile(TESTDIR .. "/mock.lua")
local M = MOCK
for _, id in ipairs({ 11294, 31016, 6774, 1769 }) do M.player.known[id] = true end
SurinCharDB = { welcomed = true }

local AOE, STEROID, BADGE, JUSTICE, CARROT, OTHER = 101, 102, 103, 104, 11122, 105
M.items[AOE] = { name = "Storm", spell = 9101, trinket = true, level = 60 }
M.items[STEROID] = { name = "Earthstrike", spell = 9102, trinket = true, level = 66 }
M.items[BADGE] = { name = "Insignia", spell = 9103, trinket = true, level = 40 }
M.items[JUSTICE] = { name = "Justice", trinket = true, level = 58 }
M.items[CARROT] = { name = "Carrot", trinket = true, level = 1 }
M.items[OTHER] = { name = "Dragonling", spell = 9105, trinket = true, level = 70 }
M.items[500] = { name = "Potion", spell = 9500 }
M.player.equipped = { [13] = AOE, [14] = JUSTICE }
M.carried = { 500 }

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
M.fire("PLAYER_LOGIN")
M.advance(1)

local marks = ns.modules.poisons.marks
local function mark(slot) return marks[slot].trinket end
-- "13:Earthstrike 14:Insignia<" ("<" = the usual one, back)
local function offered()
    M.advance(2.1)
    local out = {}
    for _, slot in ipairs({ 13, 14 }) do
        local want = ns.modules.poisons.wanted.trinket[slot]
        assert((want ~= nil) == mark(slot):IsShown())
        if want then out[#out + 1] = slot .. ":" .. M.items[want.offer.item].name .. (want.offer.back and "<" or "") end
    end
    return table.concat(out, " ")
end
local function expect(label, wanted) local got = offered() check(label, got == wanted, '"' .. got .. '"') end
local function use(id, length) M.itemCooldowns[id] = { M.time, length } end
local function click(slot, button) M.click(mark(slot), "OnMouseUp", button or "LeftButton") end
local function bags(...) M.carried = { 500, ... } M.fire("BAG_UPDATE_DELAYED") end
local function start(top, bottom)
    M.player.equipped = { [13] = top, [14] = bottom }
    M.itemCooldowns = {}
    M.fire("PLAYER_EQUIPMENT_CHANGED", 13) M.fire("PLAYER_EQUIPMENT_CHANGED", 14)
    ns.db.trinketMemory = nil
end

-- Used, changed, and changed back ---------------------------------------------------
use(AOE, 600)
expect("no other trinket: nothing to say", "")
bags(STEROID, BADGE)
expect("used: the best one that is ready is offered", "13:Earthstrike")
check("with its picture and what it is", mark(13).icon.__texture == C_Item.GetItemIconByID(STEROID) and mark(13).label.__text == ns.L.TRINKET_MARK)
click(13)
check("a click puts it on, in the same place", M.player.equipped[13] == STEROID and M.player.equipped[14] == JUSTICE)
expect("done; its 30 seconds of waiting are not a reason to change", "")
M.advance(500)
expect("the first one still waits", "")
M.advance(100)
expect("ready again: offered back", "13:Storm<")
click(13)
check("and put back", M.player.equipped[13] == AOE)
expect("all is as it was", "")
M.advance(60)
use(AOE, 600)
expect("and so on", "13:Earthstrike")
click(13) M.advance(40)
use(STEROID, 120)
expect("that one used too: the next one", "13:Insignia")
click(13)
M.advance(600)
expect("the usual one is still remembered, not the last one", "13:Storm<")

-- A choice made by hand is learned, passive trinkets included ----------------------------
start(AOE, OTHER)
bags(JUSTICE, STEROID)
M.advance(2.1)
use(AOE, 600)
M.wear(JUSTICE, 13)
expect("changed by hand for a passive one: no objection", "")
M.advance(610)
expect("offered back when ready", "13:Storm<")
click(13) M.advance(40)
use(AOE, 600)
expect("next time, the player's own choice comes first", "13:Justice")
start(AOE, OTHER)
bags(JUSTICE)
use(AOE, 600)
expect("never a passive one that was not chosen", "")
bags(CARROT)
M.advance(2.1)
M.wear(CARROT, 13)
M.advance(610)
expect("the riding trinket: the usual one comes back", "13:Storm<")
click(13) M.advance(40) use(AOE, 600)
expect("but the riding trinket is never offered", "")
start(AOE, JUSTICE)
bags(STEROID)
M.advance(2.1)
M.wear(STEROID, 13)
M.advance(60)
expect("changed for no reason of waiting: the player's business", "")
start(AOE, STEROID)
bags(BADGE)
use(AOE, 600)
M.player.equipped = { [13] = STEROID, [14] = AOE }
M.fire("PLAYER_EQUIPMENT_CHANGED", 13) M.fire("PLAYER_EQUIPMENT_CHANGED", 14)
expect("the two traded places: nothing learned, the used one can change", "14:Insignia")
check("nothing to put back", next(ns.db.trinketMemory.main) == nil)

-- Two at once ------------------------------------------------------------------------------
start(AOE, OTHER)
bags(STEROID, BADGE)
use(AOE, 600) use(OTHER, 300)
expect("two used: two different ones", "13:Earthstrike 14:Insignia")
check("side by side", mark(13).__points[1][4] == 0 and mark(14).__points[1][4] < -20)
bags(STEROID)
expect("only one to offer: once", "13:Earthstrike")

-- What is not offered -------------------------------------------------------------------------
start(AOE, JUSTICE)
bags(STEROID)
use(AOE, 50)
expect("ready within the minute: not worth it", "")
use(AOE, 600) use(STEROID, 200)
expect("the other one waits too", "")
M.itemCooldowns[STEROID] = nil
M.items[STEROID].minLevel, M.player.level = 60, 40
bags(STEROID)
expect("level too low", "")
M.player.level = 60
M.items[STEROID].minLevel = nil
M.items[STEROID].unbound, M.items[STEROID].bind = true, 2 bags(STEROID)
expect("would become soulbound: left to the player", "")
M.items[STEROID].bind = 0 bags(STEROID)
expect("never binds: fine", "13:Earthstrike")
M.items[STEROID].unbound, M.items[STEROID].bind, M.items[STEROID].loading = nil, nil, true bags(STEROID)
expect("not loaded yet", "")
check("asked for", M.requested == STEROID)
M.items[STEROID].loading = nil
expect("offered once loaded", "13:Earthstrike")
M.player.dead = true
expect("not when dead", "")
M.player.dead = false

-- Right click ------------------------------------------------------------------------------------
bags(STEROID, BADGE)
offered()
M.log = {}
click(13, "RightButton")
expect("right click: never this one again, the next one instead", "13:Insignia")
check("said in the chat", table.concat(M.log, "\n"):find("Earthstrike", 1, true) ~= nil)
check("nothing was put on", M.player.equipped[13] == AOE)
check("the options window knows", ns.trinkets.AnySkipped())
ns.trinkets.ForgetSkipped()
expect("offered again from there", "13:Earthstrike")

-- When, and never in a fight nor under a hidden HUD ------------------------------------------------
ns.db.trinkets = "never"
expect("never", "")
ns.db.trinkets = "instance"
expect("not outside", "")
local outside = IsInInstance
IsInInstance = function() return true, "party" end
expect("in a dungeon", "13:Earthstrike")
IsInInstance = outside
ns.db.trinkets = "always"
offered()
local before = M.equipCalls
M.setCombat(true) M.advance(0.1)
check("hidden as soon as the fight starts", not mark(13):IsShown())
click(13) ns.trinkets.Equip(13, STEROID)
check("a late click does nothing", M.equipCalls == before)
M.setCombat(false)
expect("back after the fight", "13:Earthstrike")
ns.db.locked = false
click(13)
check("nor a click while moving the HUD", M.equipCalls == before)
ns.db.locked = true
ns.db.alphaIdle = 0 ns.Fire("VISIBILITY")
expect("invisible HUD: no invisible button", "")
ns.db.alphaIdle = 0.45 ns.Fire("VISIBILITY")
M.restricted = true
expect("everything hidden by the game: no guess", "")
M.restricted = false
expect("then as before", "13:Earthstrike")

-- The game says no -------------------------------------------------------------------------------------
M.equipFails, M.log = true, {}
click(13)
expect("not put on: the next one", "13:Insignia")
check("and it is said", table.concat(M.log, "\n"):find("Earthstrike", 1, true) ~= nil)
M.advance(120)
expect("tried again later", "13:Earthstrike")
M.equipFails, M.log = "forbidden", {}
click(13)
expect("not allowed to addons: the reminder stays", "13:Earthstrike")
check("explained once", #M.log == 1, #M.log)
local calls = M.equipCalls
click(13)
check("and without trying again", M.equipCalls == calls)
ns.trinkets.forbidden, M.equipFails = false, nil

-- Taken out of the block, like a spell icon ----------------------------------------------------------------
start(AOE, OTHER)
bags(STEROID, BADGE)
use(AOE, 600) use(OTHER, 300)
offered()
local function middle(f) local x, y, w, h = M.rect(f) return x + w / 2, y + h / 2 end
local function drag(f, x, y)
    M.cursor.x, M.cursor.y = x, y
    f.__scripts.OnDragStart(f)
    M.advance(2.5)                                       -- the regular updates leave it alone meanwhile
    assert(f.__moving, "let go while being dragged")
    f.__scripts.OnDragStop(f)
    M.advance(0.2)
end
local function edit(on) ns.db.locked = not on ns.Fire("LOCK", not on) M.advance(0.1) end
local poison = marks[16].poison
edit(true)
check("being moved: the icon can be caught", mark(13):IsShown() and mark(13):IsMouseEnabled() and poison:IsMouseEnabled())
local px, py = middle(poison)
drag(mark(13), 700, 300)
local x, y = middle(mark(13))
check("stays where it was dropped", math.abs(x - 700) <= 1 and math.abs(y - 300) <= 1, x .. " " .. y)
local qx, qy = middle(poison)
check("the others did not move", qx == px and qy == py)
mark(13).__scripts.OnMouseWheel(mark(13), 1) mark(13).__scripts.OnMouseWheel(mark(13), 1) M.advance(0.1)
check("wheel: its own size", mark(13):GetWidth() == 24 and poison:GetWidth() == 20, mark(13):GetWidth())
edit(false)
expect("outside the edit mode: the same offers", "13:Earthstrike 14:Insignia")
x, y = middle(mark(13))
local x2, y2 = middle(mark(14))
check("at that place, the second one beside it", math.abs(x - 700) <= 1 and math.abs(y - 300) <= 1 and y2 == y and x2 - x == 28, x2 - x)
check("still clicked, the weapons' markers let the mouse through", mark(13):IsMouseEnabled() and mark(13).__wheel == false and not poison:IsMouseEnabled())
click(13)
check("and it still works", M.player.equipped[13] == STEROID)
ns.build = nil
check("whatever the build", ns.GetPlace("reminder:trinket") ~= nil and ns.GetPlace("trinket") == nil)
ns.RequestRebuild() M.advance(0.1)
local shared = ns.ExportSettings()
ns.db.reminderPlaces = {}
check("in the text to share", ns.ImportSettings(shared) == true and ns.ReminderPlace("trinket") and ns.ReminderPlace("trinket").size == 24)
ns.RequestRebuild() M.advance(0.1)
edit(true)
drag(marks[17].poison, 300, 500)
x, y = middle(marks[17].poison)
x2 = middle(marks[16].poison)
check("a pair goes together, the one held under the cursor", math.abs(x - 300) <= 1 and x - x2 == 24, x .. " " .. x2)
local l, b, w, h = M.rect(ns.modules.poisons.frame)
drag(marks[17].poison, l + w / 2, b + h / 2)
check("dropped on the others: back with them", ns.ReminderPlace("poison") == nil)
M.click(mark(13), "OnMouseUp", "RightButton") M.advance(0.1)
check("right click: back too, and not a refusal to be offered", ns.ReminderPlace("trinket") == nil and not ns.trinkets.AnySkipped())
-- The order of the block
local function order() return table.concat(ns.ReminderOrder(), " ") end
local function top(f) local _, y = middle(f) return y end
ns.ResetPlaces() ns.RequestRebuild() M.advance(0.1)
px, py = middle(poison)
drag(mark(13), px, py + 14)                              -- let go just above the poisons
check("dropped above the poisons: before them", order() == "trinket poison stone" and top(mark(13)) > top(poison) and top(poison) > top(marks[16].stone), order())
check("in the block, not on its own", ns.ReminderPlace("trinket") == nil and select(1, middle(mark(13))) == select(1, middle(poison)))
px, py = middle(marks[16].stone)
drag(mark(13), px, py + 5)
check("dropped between the two", order() == "poison trinket stone", order())
px, py = middle(marks[16].stone)
drag(mark(13), px, py - 25)
check("dropped under them: last", order() == "poison stone trinket", order())
drag(mark(13), 700, 300)
check("dropped far away: on its own", ns.ReminderPlace("trinket") ~= nil)
ns.PutReminder("trinket", "poison") ns.RequestRebuild() M.advance(0.1)
ns.db.rowLayout.poisons = { mode = "row", x = -300, y = 0 } ns.RequestRebuild() M.advance(0.1)
check("in a row too, from left to right", middle(mark(13)) < middle(poison))
px, py = middle(marks[17].poison)
drag(mark(13), px + 10, py)
check("and it is sorted there as well", order() == "poison trinket stone" and middle(poison) < middle(mark(13)) and middle(mark(13)) < middle(marks[16].stone), order())
ns.PutReminder("trinket", "poison")
shared = ns.ExportSettings()
ns.db.reminderPlaces = {}
ns.ImportSettings(shared)
check("the order is in the text to share", order() == "trinket poison stone", order())
ns.db.rowLayout.poisons = { mode = "stack" } ns.ResetPlaces() ns.RequestRebuild() M.advance(0.1)
edit(true)                                               -- reading a text locks the HUD again
ns.db.modules.poisons = false ns.RequestRebuild() M.advance(0.1)
check("without the poisons and stones, the trinket stays", mark(13):IsShown() and not poison:IsShown())
ns.db.modules.poisons, ns.db.modules.trinket = true, false ns.RequestRebuild() M.advance(0.1)
check("and the other way round", poison:IsShown() and not mark(13):IsShown())
ns.db.modules.trinket = true ns.RequestRebuild()
edit(false)
start(AOE, JUSTICE)
bags(STEROID, BADGE)
use(AOE, 600)
offered()

-- What stays, and /surin diag ----------------------------------------------------------------------------
click(13) M.advance(2.1)
local memory = ns.db.trinketMemory
check("the one to put back is saved", memory.main[13] == AOE)
check("not in the text to share", not (function() local db = ns.ExportSettings() ns.ImportSettings(db) return ns.db.trinketMemory ~= memory end)())
M.log = {}
SlashCmdList["SURIN"]("diag")
local lines = table.concat(M.log, "\n")
check("diag: worn, carried, to put back", lines:find("Trinket 1: Earthstrike (102, on use, ", 1, true) ~= nil
    and lines:find("to put back: Storm", 1, true) ~= nil and lines:find("Trinket 2: Justice (104, passive, ready)", 1, true) ~= nil, lines)
SurinCharDB.trinketMemory = { main = 5, after = "x" }
expect("a damaged memory does no harm", "")

local n = 0
for tag, err in pairs(ns.errors) do n = n + 1 print("  ERROR " .. tag .. ": " .. err) end
for _, msg in ipairs(M.swallowed) do print("  SWALLOWED " .. msg) n = n + 1 end
print((fails + n) == 0 and "trinkets: all checks passed" or ("trinkets: FAILED " .. (fails + n)))
os.exit((fails + n) == 0 and 0 or 1)
