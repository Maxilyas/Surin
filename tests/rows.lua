-- The items row (on-use trinkets, consumables), icons per line, and rows
-- detached from the HUD (row or column).
TESTDIR = arg[1]
local ADDONDIR = arg[2]
dofile(TESTDIR .. "/mock.lua")
local M = MOCK
for _, id in ipairs({ 11294, 31016, 6774, 11275, 11290, 1833, 8643, 1769, 11286, 11305, 5277, 1857, 1787, 2094, 25302,
    11198, 11269, 11297, 1725, 1329549, 438040, 13877, 13750 }) do M.player.known[id] = true end
M.player.talents = { [13877] = 1, [13750] = 1 }      -- Combat - Sinister Strike
-- Trinkets: an on-use one in the top slot, a passive one in the bottom slot.
M.items[50001] = { name = "Earthstrike", spell = 60001 }
M.items[50002] = { name = "Hand of Justice" }
M.player.equipped = { [13] = 50001, [14] = 50002 }
-- Consumables: two healing potions (Major is the best), a bandage, a Free
-- Action Potion; no healthstone.
M.items[13446] = { name = "Major Healing Potion", spell = 17534 }
M.items[3928] = { name = "Superior Healing Potion", spell = 11387 }
M.items[14530] = { name = "Heavy Runecloth Bandage", spell = 18610 }
M.items[5634] = { name = "Free Action Potion", spell = 6615 }
M.items[9421] = { name = "Major Healthstone", spell = 11732 }
M.items[8529] = { name = "Noggenfogger Elixir", spell = 16589 }
M.bags = { [13446] = 2, [3928] = 5, [14530] = 12, [5634] = 1 }
-- The on-use trinket sits on the bottom-left bar (slot 64), bound to T; the
-- potion is used by a macro (slot 65), bound to Y.
M.actions[64] = { "item", 50001 }
M.actions[65] = { "macro", 3 }
M.macroItems[3] = 13446
M.bindings = { MULTIACTIONBAR1BUTTON4 = "T", MULTIACTIONBAR1BUTTON5 = "Y" }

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
local function keys(rowName)
    local row, out = ns.modules[rowName], {}
    for _, i in ipairs(row.sets[row.activeSet] or {}) do out[#out + 1] = i.key end
    return table.concat(out, " ")
end
local function icon(rowName, key)
    local row = ns.modules[rowName]
    for _, i in ipairs(row.sets[row.activeSet] or {}) do if i.key == key then return i end end
end
local function rebuild()
    ns.RequestRebuild()
    M.advance(0.2)
end
local function near(a, b) return a and b and math.abs(a - b) < 0.6 end

-- Settings saved by 1.4.0: the rotation row had been reordered, trinket included.
SurinCharDB = { builds = { combatSwords = { place = { trinket13 = { row = "main", order = 3 } } } } }
M.fire("PLAYER_LOGIN")
M.advance(1)
print("main: " .. keys("main") .. " | util: " .. keys("util"))

-- 1. Trinkets --------------------------------------------------------------------
local t = icon("items", "trinket13")
check("on-use trinket shown in the items row, not in the rotation", t ~= nil and not keys("main"):find("trinket"), keys("main"))
check("passive trinket not shown", icon("items", "trinket14") == nil)
check("items row: trinket, best potion, bandage, other potions carried",
    keys("items") == "trinket13 healingPotion bandage freeAction", keys("items"))
check("trinket shows the item's picture", t and t.icon.__texture == 140001, t and t.icon.__texture)
check("trinket key label from the bar (item action)", t and t.keyText.__text == "T", t and t.keyText.__text)
check("trinket ready", t and t.cdState == "ready" and t.look == "ready", t and t.cdState)

-- Used out of combat: the game shows the cooldown, its length is learned.
M.itemCooldowns[50001] = { M.time, 120 }
M.cast(60001)
M.fire("BAG_UPDATE_COOLDOWN")
M.advance(0.2)
check("trinket cooling after use", t.cdState == "cooling" and t.look == "cooling", t.cdState)
check("sweep from the item cooldown", type(t.cd.__cd) == "table" and t.cd.__cd[2] == 120, t.cd.__cd and t.cd.__cd[2])
check("cooldown length learned (account-wide)", SurinDB.itemCooldowns and SurinDB.itemCooldowns[50001] == 120)
M.advance(121)
check("trinket ready again", t.cdState == "ready", t.cdState)

-- Used in combat: the game hides the cooldown, the record takes over.
M.setCombat(true)
M.target = { hostile = true, guid = "Creature-0-1" }
M.fire("PLAYER_TARGET_CHANGED")
M.advance(0.5)
M.itemCooldowns[50001] = { M.time, 120 }
M.cast(60001)
M.fire("BAG_UPDATE_COOLDOWN")
M.advance(0.2)
check("in combat: cooling from our own record", t.cdState == "cooling" and t.look == "cooling", t.cdState)
check("in combat: sweep from plain numbers", type(t.cd.__cd) == "table" and near(t.cd.__cd[2], 120), t.cd.__cd and t.cd.__cd[2])
M.advance(60)
check("in combat: still cooling after 60 s", t.cdState == "cooling", t.cdState)
M.advance(61)
check("in combat: ready after 121 s", t.cdState == "ready", t.cdState)
M.target = nil
M.fire("PLAYER_TARGET_CHANGED")
M.setCombat(false)
M.advance(0.5)

-- Unticked in the Spells tab: never shown.
ns.BuildDB().spells.trinket13 = false
rebuild()
check("unticked trinket hidden", icon("items", "trinket13") == nil, keys("items"))
ns.BuildDB().spells.trinket13 = nil
rebuild()
check("trinket back when set to automatic", icon("items", "trinket13") ~= nil)

-- Swapping trinkets: the on-use one goes to the bottom slot.
M.player.equipped = { [13] = 50002, [14] = 50001 }
M.fire("PLAYER_EQUIPMENT_CHANGED", 13)
M.fire("PLAYER_EQUIPMENT_CHANGED", 14)
M.advance(1)
check("after a swap: bottom slot shown, top slot gone", icon("items", "trinket14") ~= nil and icon("items", "trinket13") == nil, keys("items"))
M.player.equipped = { [13] = 50001, [14] = 50002 }
M.fire("PLAYER_EQUIPMENT_CHANGED", 13)
M.advance(1)

-- 1b. Consumables --------------------------------------------------------------
local potion, bandage, fap = icon("items", "healingPotion"), icon("items", "bandage"), icon("items", "freeAction")
check("best healing potion chosen, with its count", potion.item.itemID == 13446 and potion.label.__text == "2", potion.label.__text)
check("bandage count", bandage.label.__text == "12", bandage.label.__text)
check("no count on a trinket", (icon("items", "trinket13").label.__text or "") == "")
check("potion key read through its macro", potion.keyText.__text == "Y", potion.keyText.__text)
check("no healthstone carried: no icon", icon("items", "healthstone") == nil)

-- Drunk out of combat: every potion shares the cooldown, and it is learned.
M.itemCooldowns[13446], M.itemCooldowns[5634] = { M.time, 120 }, { M.time, 120 }
M.bags[13446] = 1
M.cast(17534)
M.fire("BAG_UPDATE_DELAYED")
M.advance(1)
check("potion cooling, one left", potion.cdState == "cooling" and potion.label.__text == "1", potion.label.__text)
check("the other potion cools too, the bandage does not", fap.cdState == "cooling" and bandage.cdState == "ready")
M.advance(121)
check("potions ready again", potion.cdState == "ready" and fap.cdState == "ready")

-- Drunk in a fight: cooldowns and counts are hidden there.
M.setCombat(true)
M.advance(0.3)
M.itemCooldowns[13446], M.itemCooldowns[5634] = { M.time, 120 }, { M.time, 120 }
M.bags[13446] = 0
M.cast(17534)
M.fire("BAG_UPDATE_DELAYED")
M.advance(1)
check("in combat: both potions cool from our record", potion.cdState == "cooling" and fap.cdState == "cooling", fap.cdState)
check("in combat: hidden count still written", potion.label.__text == "0", potion.label.__text)
check("in combat: the row keeps its icons", keys("items") == "trinket13 healingPotion bandage freeAction", keys("items"))
M.setCombat(false)
M.advance(1)
potion = icon("items", "healingPotion")
check("after the fight: next best potion takes over", potion and potion.item.itemID == 3928 and potion.label.__text == "5",
    potion and potion.item.itemID)
M.advance(121)

-- A potion whose cooldown only starts later is not shown as ready.
M.itemCooldowns[3928] = "held"
M.fire("BAG_UPDATE_COOLDOWN")
M.advance(0.2)
check("potion held: not ready", potion.cdState == "cooling" and potion.look == "cooling", potion.cdState)
M.itemCooldowns[3928] = nil
M.advance(0.2)

-- A warlock hands out a healthstone; an extra item is listed by its id.
M.bags[9421], M.bags[8529] = 1, 3
ns.db.customItems = "8529, 99999"
M.fire("BAG_UPDATE_DELAYED")
M.advance(1)
check("healthstone and extra item appear", keys("items") == "trinket13 healingPotion healthstone bandage freeAction item8529", keys("items"))
ns.db.customItems, M.bags[8529] = "", nil
ns.BuildDB().spells.freeAction = false
rebuild()
check("unticked consumable hidden", icon("items", "freeAction") == nil, keys("items"))
ns.BuildDB().spells.freeAction = nil
rebuild()

-- 1c. Icons per line -------------------------------------------------------------
local function lines(rowName)          -- icons on each line, top to bottom
    local row, order, count = ns.modules[rowName], {}, {}
    for _, i in ipairs(row.sets[row.activeSet]) do
        local _, y = i:GetCenter()
        y = math.floor(y + 0.5)
        if not count[y] then count[y] = 0 order[#order + 1] = y end
        count[y] = count[y] + 1
    end
    local out = {}
    for _, y in ipairs(order) do out[#out + 1] = count[y] end
    return table.concat(out, "+")
end
local function columns(rowName)        -- icons in each column, left to right
    local row, order, count = ns.modules[rowName], {}, {}
    for _, i in ipairs(row.sets[row.activeSet]) do
        local x = math.floor(i:GetCenter() + 0.5)
        if not count[x] then count[x] = 0 order[#order + 1] = x end
        count[x] = count[x] + 1
    end
    local out = {}
    for _, x in ipairs(order) do out[#out + 1] = count[x] end
    return table.concat(out, "+")
end
check("8 utility icons on one line by default", lines("util") == "8", lines("util"))
local oneLine = SurinHUD:GetHeight()
ns.RowLayout("util").perLine = 3
rebuild()
check("3 per line in the HUD: 3+3+2", lines("util") == "3+3+2", lines("util"))
check("the HUD makes room for the extra lines", SurinHUD:GetHeight() > oneLine)
check("the items row moves down, no overlap", ns.modules.items.frame:GetTop() <= ns.modules.util.frame:GetBottom() + 0.01)
ns.RowLayout("util").mode = "row"
rebuild()
check("3 per line, detached row", lines("util") == "3+3+2", lines("util"))
check("detached frame as big as the grid", ns.modules.util.frame:GetWidth() == 3 * 25 + 2 * 3 and ns.modules.util.frame:GetHeight() == 3 * 25 + 2 * 3)
ns.RowLayout("util").mode = "column"
rebuild()
check("3 per column: three columns", columns("util") == "3+3+2", columns("util"))
-- Dropping an icon in the second column.
ns.db.locked = false
ns.Fire("LOCK", false)
M.advance(0.2)
do
    local set = ns.modules.util.sets.normal
    local moved, target = set[8], set[5]
    local tx, ty = target:GetCenter()
    M.cursor.x, M.cursor.y = tx, ty + 5
    moved.__scripts.OnDragStart(moved)
    moved.__scripts.OnDragStop(moved)
    M.advance(0.2)
    check("icon dropped inside the second column", ns.modules.util.sets.normal[5].key == moved.key, keys("util"))
    local h = ns.Edit.RowHandles.util
    M.shift = true
    h.__scripts.OnMouseWheel(h, 1)
    M.shift = false
    M.advance(0.2)
    check("shift + wheel on the handle: 4 per column", ns.RowLayout("util").perLine == 4 and columns("util") == "4+4", columns("util"))
end
-- All three rows detached: none lands on another.
ns.RowLayout("util").perLine = 0
ns.RowLayout("main").mode, ns.RowLayout("items").mode = "column", "row"
rebuild()
do
    local function apart(a, b)
        a, b = ns.modules[a].frame, ns.modules[b].frame
        return a:GetRight() <= b:GetLeft() or b:GetRight() <= a:GetLeft() or a:GetTop() <= b:GetBottom() or b:GetTop() <= a:GetBottom()
    end
    check("detached rows start apart from each other", apart("util", "main") and apart("util", "items") and apart("main", "items"))
    check("items row starts under the HUD", ns.modules.items.frame:GetTop() < SurinHUD:GetBottom() + 0.01)
end
ns.RowLayout("main").mode, ns.RowLayout("util").mode, ns.RowLayout("items").mode = "stack", "stack", "stack"
ns.ResetPlaces()
ns.db.locked = true
ns.Fire("LOCK", true)
rebuild()

-- 2. Rows: default stays inside the HUD ----------------------------------------
local util, main = ns.modules.util, ns.modules.main
local root = SurinHUD
check("utility row in the HUD by default", not util.detached and ns.db.rowLayout.util.mode == "stack")
local stackedHeight = root:GetHeight()
local utilPoint = util.frame.__points[1]
check("utility row anchored in the stack", utilPoint and utilPoint[1] == "TOP" and utilPoint[2] == root, utilPoint and utilPoint[1])

-- Detached column (what the Layout tab's button sets).
ns.RowLayout("util").mode = "column"
rebuild()
check("utility row detached as a column", util.detached and util.vertical)
check("the HUD no longer keeps room for it", root:GetHeight() < stackedHeight, root:GetHeight() .. " vs " .. stackedHeight)
local p = util.frame.__points[1]
check("column beside the HUD, level with its top", p and p[1] == "TOPLEFT" and p[2] == root and p[3] == "TOP"
    and p[4] == math.floor(ns.db.width / 2 + 16 + 0.5) and p[5] == 0, p and (tostring(p[4]) .. "," .. tostring(p[5])))
local set = util.sets[util.activeSet]
local x1, y1 = set[1]:GetCenter()
local x2, y2 = set[2]:GetCenter()
check("icons stacked top to bottom", near(x1, x2) and y2 < y1, string.format("%s,%s / %s,%s", x1, y1, x2, y2))
check("column frame fits its icons", util.frame:GetWidth() == ns.db.sizes.util
    and near(util.frame:GetHeight(), #set * ns.db.sizes.util + (#set - 1) * util.gap), util.frame:GetHeight())
check("rotation row still in the HUD", not main.detached)

-- Edit mode: the column gets a handle.
ns.db.locked = false
ns.Fire("LOCK", false)
M.advance(0.2)
local handle = ns.Edit.RowHandles.util
check("handle shown on the detached row", handle ~= nil and handle:IsShown())
check("no handle on the row inside the HUD", ns.Edit.RowHandles.main == nil or not ns.Edit.RowHandles.main:IsShown())

-- Drag the handle: the column follows and its place is saved.
local rx = root:GetCenter()
local rtop = root:GetTop()
M.cursor.x, M.cursor.y = rx + 200, rtop + 150
handle.__scripts.OnDragStart(handle)
handle.__scripts.OnDragStop(handle)
M.advance(0.2)
local layout = ns.RowLayout("util")
local expectX = math.floor(200 - util.frame:GetWidth() / 2 + 0.5)
local expectY = math.floor(150 + util.frame:GetHeight() / 2 + 0.5)
check("dragged place saved", layout.x == expectX and layout.y == expectY,
    tostring(layout.x) .. "," .. tostring(layout.y) .. " want " .. expectX .. "," .. expectY)
p = util.frame.__points[1]
check("column re-anchored to the HUD at that place", p and p[2] == root and p[4] == expectX and p[5] == expectY)
check("left edge where it was dropped", near(util.frame:GetLeft(), rx + expectX), util.frame:GetLeft())

-- Drop an icon on the column, above its first icon: it becomes the first.
local last = set[#set]
local fx, fy = set[1]:GetCenter()
M.cursor.x, M.cursor.y = fx, fy + 6
last.__scripts.OnDragStart(last)
last.__scripts.OnDragStop(last)
M.advance(0.2)
set = util.sets[util.activeSet]
check("icon dropped at the top of the column", set[1].key == last.key, keys("util"))

-- Wheel on the handle: icon size.
local before = ns.db.sizes.util
handle.__scripts.OnMouseWheel(handle, 1)
M.advance(0.2)
check("wheel on the handle grows the icons", ns.db.sizes.util == before + 2, ns.db.sizes.util)
handle.__scripts.OnMouseWheel(handle, -1)
M.advance(0.2)
check("and shrinks them back", ns.db.sizes.util == before, ns.db.sizes.util)

-- Right-click on the handle: the column becomes a row, same place.
handle.__scripts.OnMouseUp(handle, "RightButton")
M.advance(0.2)
set = util.sets[util.activeSet]
x1, y1 = set[1]:GetCenter()
x2, y2 = set[2]:GetCenter()
check("right-click: detached row", util.detached and not util.vertical and layout.mode == "row")
check("row icons side by side", near(y1, y2) and x2 > x1, string.format("%s,%s / %s,%s", x1, y1, x2, y2))
p = util.frame.__points[1]
check("row keeps the saved place", p and p[4] == expectX and p[5] == expectY)

-- Stealth in combat: the openers replace the utility icons in the detached row.
ns.db.locked = true
ns.Fire("LOCK", true)
M.setCombat(true)
M.advance(0.2)
check("handle hidden in combat", not handle:IsShown())
M.player.stealth = true
M.fire("UPDATE_STEALTH")
M.advance(0.3)
check("openers shown in the detached row while stealthed", util.activeSet == "opener", util.activeSet)
M.player.stealth = false
M.fire("UPDATE_STEALTH")
M.setCombat(false)
M.advance(0.5)

-- Both rows detached, then back inside the HUD.
ns.RowLayout("main").mode = "column"
rebuild()
p = main.frame.__points[1]
check("rotation column on the left of the HUD by default", main.detached and p and p[4] < 0, p and p[4])
ns.RowLayout("util").mode = "stack"
ns.RowLayout("main").mode = "stack"
rebuild()
check("back inside the HUD, same height as before", not util.detached and not main.detached and near(root:GetHeight(), stackedHeight),
    root:GetHeight() .. " vs " .. stackedHeight)
p = util.frame.__points[1]
check("utility row anchored in the stack again", p and p[1] == "TOP" and p[2] == root)

-- Letting go on an icon: seen in game, with four icons per column, the last of
-- the second column dropped on the last of the first one went to the top of
-- the second. The two now change places, and nothing else moves.
ns.ResetPlaces()
ns.db.rowLayout.util = { mode = "column", perLine = 4, x = -300, y = 300 }
ns.db.rowLayout.main = { mode = "column", perLine = 0, x = -200, y = 300 }
rebuild()
ns.db.locked = false
ns.Fire("LOCK", false)
M.advance(0.2)
do
    local function order(name) local out = {} for _, i in ipairs(ns.modules[name].sets.normal) do out[#out + 1] = i.key end return out end
    local function grab(f, x, y)
        M.cursor.x, M.cursor.y = x, y
        f.__scripts.OnDragStart(f)
        M.advance(0.1)
        return ns.Edit.hint and ns.Edit.hint:IsShown() and ns.Edit.hint.how or nil, ns.Edit.hint and ns.Edit.hint.target
    end
    local function letGo(f) f.__scripts.OnDragStop(f) M.advance(0.2) end
    local set = ns.modules.util.sets.normal
    local start = order("util")
    local last, fourth = set[#set], set[4]
    local x, y = fourth:GetCenter()
    local how, target = grab(last, x + 4, y - 5)
    check("on an icon: the marker says swap", how == "swap" and target == fourth, how)
    letGo(last)
    local now = order("util")
    local want = {}
    for i, key in ipairs(start) do want[i] = key end
    want[4], want[#want] = want[#want], want[4]
    check("the two change places, the others stay", table.concat(now, " ") == table.concat(want, " "), table.concat(now, " "))
    check("no marker left", not ns.Edit.hint:IsShown())
    -- Between two icons of a column: inserted there
    set = ns.modules.util.sets.normal
    local a, b, moved = set[1], set[2], set[6]
    local ax, ay = a:GetCenter()
    local _, by = b:GetCenter()
    how = grab(moved, ax, (ay + by) / 2)
    check("between two icons: the marker says insert", how == "before" or how == "after", how)
    letGo(moved)
    now = order("util")
    check("inserted between them", now[1] == want[1] and now[2] == want[6] and now[3] == want[2], table.concat(now, " "))
    -- Under the last icon of the last column: at the end
    set = ns.modules.util.sets.normal
    x, y = set[#set]:GetCenter()
    local first = set[1].key
    grab(set[1], x, y - 18) letGo(set[1])
    now = order("util")
    check("under the last one: at the end", now[#now] == first, table.concat(now, " "))
    -- Two columns side by side: the one under the cursor, whatever the height
    local other = ns.modules.main.sets.normal
    x, y = other[1]:GetCenter()
    local key = ns.modules.util.sets.normal[3].key
    how = grab(ns.modules.util.sets.normal[3], x, y + 3)
    check("another row: inserted, never swapped", how == "before", how)
    letGo(ns.modules.util.sets.normal[3])
    check("in the row under the cursor", order("main")[1] == key, table.concat(order("main"), " "))
end
ns.db.locked = true
ns.Fire("LOCK", true)
ns.ResetPlaces()
ns.db.rowLayout.util, ns.db.rowLayout.main = { mode = "stack" }, { mode = "stack" }
rebuild()

-- Racial abilities: found in their own tab of the spellbook, each in its row
M.player.racials = { [20572] = true, [1259718] = true, [20600] = true }
M.fire("SPELLS_CHANGED")
M.advance(1)
check("one to attack with the rotation", icon("main", "bloodFury") ~= nil, keys("main"))
check("one to get free with the utilities", icon("util", "willToSurvive") ~= nil, keys("util"))
check("Perception only if ticked", ns.known.perception ~= nil and icon("util", "perception") == nil)
ns.db.customSpells = "20572"
rebuild()
check("added by hand before: not twice", icon("util", "custom20572") == nil and icon("main", "bloodFury") ~= nil)
ns.db.customSpells = ""

-- Which way a row standing on its own goes on. Nothing chosen: exactly as it
-- has always been, last line centred included.
do
    local layout = ns.RowLayout("util")
    layout.mode, layout.x, layout.y, layout.perLine, layout.grow = "row", 150, -40, 3, nil
    ns.db.builds = {}
    rebuild()
    local row = ns.modules.util
    local function set() return row.sets.normal end
    local function edges() local l = row.frame:GetLeft() return l, l + row.frame:GetWidth() end
    local total, half = #set(), row.size / 2
    if total % 3 == 0 then layout.perLine = 4 rebuild() end
    local inLast = total % layout.perLine
    check("the test has a last line that is not full", inLast ~= 0, total)
    local function lastLine() return set()[total - inLast + 1]:GetCenter() end
    local l, r = edges()
    check("nothing chosen: first icon on the left, last line centred",
        near(select(1, set()[1]:GetCenter()), l + half) and near((lastLine() + select(1, set()[total]:GetCenter())) / 2, (l + r) / 2))
    ns.SetGrowth("util", "right") rebuild()
    check("to the right: the last line starts on the left", near(select(1, edges()), l) and near(lastLine(), l + half))
    ns.SetGrowth("util", "left") rebuild()
    local l2, r2 = edges()
    check("to the left: the row does not move, it starts on the right", near(l2, l) and near(r2, r)
        and near(select(1, set()[1]:GetCenter()), r - half) and near(lastLine(), r - half) and select(1, set()[2]:GetCenter()) < select(1, set()[1]:GetCenter()))
    -- One line, then one icon more: the right edge stays
    layout.perLine = 0
    ns.db.customSpells = "" rebuild()
    local _, before = edges()
    local width = row.frame:GetWidth()
    ns.db.customSpells = "5019" rebuild()
    local _, after = edges()
    check("one icon more: it is added on the left, the rest stays", near(before, after) and row.frame:GetWidth() > width, before .. " " .. after)
    ns.db.customSpells = "" rebuild()
    -- The mouse reads the row the same way
    ns.db.locked = false ns.Fire("LOCK", false) M.advance(0.2)
    local moved, first = set()[3], set()[1]
    local x, y = first:GetCenter()
    M.cursor.x, M.cursor.y = x + half + 4, y
    moved.__scripts.OnDragStart(moved) M.advance(0.1)
    local how, mark = ns.Edit.hint.how, ns.Edit.hint.__points[1][3]
    moved.__scripts.OnDragStop(moved) M.advance(0.2)
    check("dropped right of the first one: before it", how == "before" and mark == "RIGHT" and set()[1].key == moved.key, how .. " " .. tostring(mark) .. " " .. keys("util"))
    local handle = ns.Edit.RowHandles.util
    handle.__scripts.OnDragStart(handle)
    M.cursor.x, M.cursor.y = 500, 400
    handle.__scripts.OnDragStop(handle) M.advance(0.2)
    local _, dropped = edges()
    check("the whole row dropped elsewhere stays there", near(dropped, 500 + row.frame:GetWidth() / 2), dropped)
    ns.db.locked = true ns.Fire("LOCK", true)
    -- Columns
    layout.mode, layout.perLine = "column", 2 rebuild()
    check("columns towards the left", select(1, set()[3]:GetCenter()) < select(1, set()[1]:GetCenter()) and near(select(1, set()[2]:GetCenter()), select(1, set()[1]:GetCenter())))
    local text = ns.ExportSettings()
    layout.grow = nil
    ns.ImportSettings(text) rebuild()
    check("kept in the settings to share", ns.RowLayout("util").grow == "left")
    ns.SetGrowth("util", nil)
    ns.ResetPlaces()
    ns.db.rowLayout.util = { mode = "stack" }
    rebuild()
end

local n = 0
for tag, err in pairs(ns.errors) do n = n + 1 print("  ERROR " .. tag .. ": " .. err) end
for _, msg in ipairs(M.swallowed) do print("  SWALLOWED " .. msg) n = n + 1 end
print("rows: " .. ((fails + n) == 0 and "all checks passed" or ("FAILED " .. (fails + n))))
os.exit((fails + n) == 0 and 0 or 1)
