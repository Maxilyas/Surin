-- On-use trinkets, and spell rows detached from the HUD (row or column).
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
-- The on-use trinket sits on the bottom-left bar (slot 64), bound to T.
M.actions[64] = { "item", 50001 }
M.bindings = { MULTIACTIONBAR1BUTTON4 = "T" }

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

M.fire("PLAYER_LOGIN")
M.advance(1)
print("main: " .. keys("main") .. " | util: " .. keys("util"))

-- 1. Trinkets --------------------------------------------------------------------
local t = icon("main", "trinket13")
check("on-use trinket shown in the rotation row", t ~= nil, keys("main"))
check("passive trinket not shown", icon("main", "trinket14") == nil)
check("trinket comes after Vanish", keys("main"):find("vanish trinket13", 1, true) ~= nil, keys("main"))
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
check("unticked trinket hidden", icon("main", "trinket13") == nil, keys("main"))
ns.BuildDB().spells.trinket13 = nil
rebuild()
check("trinket back when set to automatic", icon("main", "trinket13") ~= nil)

-- Swapping trinkets: the on-use one goes to the bottom slot.
M.player.equipped = { [13] = 50002, [14] = 50001 }
M.fire("PLAYER_EQUIPMENT_CHANGED", 13)
M.fire("PLAYER_EQUIPMENT_CHANGED", 14)
M.advance(1)
check("after a swap: bottom slot shown, top slot gone", icon("main", "trinket14") ~= nil and icon("main", "trinket13") == nil, keys("main"))
M.player.equipped = { [13] = 50001, [14] = 50002 }
M.fire("PLAYER_EQUIPMENT_CHANGED", 13)
M.advance(1)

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

local n = 0
for tag, err in pairs(ns.errors) do n = n + 1 print("  ERROR " .. tag .. ": " .. err) end
for _, msg in ipairs(M.swallowed) do print("  SWALLOWED " .. msg) n = n + 1 end
print("rows: " .. ((fails + n) == 0 and "all checks passed" or ("FAILED " .. (fails + n))))
os.exit((fails + n) == 0 and 0 or 1)
