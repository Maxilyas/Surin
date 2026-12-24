-- What is missing on the weapons: a poison and a stone are told apart, and
-- hold together on the same weapon.
TESTDIR = arg[1]
local ADDONDIR = arg[2]
dofile(TESTDIR .. "/mock.lua")
local M = MOCK
for _, id in ipairs({ 11294, 31016, 6774, 1769 }) do M.player.known[id] = true end
SurinCharDB = { welcomed = true }
function M.impl:SetColorTexture(r, g, b) self.__rgb = ("%.2f %.2f %.2f"):format(r, g, b) end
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
local MIN = 60000
-- "poison:main poison:off stone:main!" ("!" = about to run out)
local function missing()
    M.fire("WEAPON_ENCHANT_CHANGED") M.advance(2.1)
    local out = {}
    for _, kind in ipairs({ "poison", "stone" }) do
        for _, hand in ipairs({ 16, 17 }) do
            local want = ns.modules.poisons.wanted[kind][hand]
            assert((want ~= nil) == marks[hand][kind]:IsShown())
            if want then out[#out + 1] = kind .. ":" .. (hand == 16 and "main" or "off") .. (want.low and "!" or "") end
        end
    end
    return table.concat(out, " ")
end
local function expect(label, wanted) local got = missing() check(label, got == wanted, '"' .. got .. '"') end
local TEMPORARY, IMBUE, PERMANENT = 2, 3, 1
local INSTANT6, DEADLY5, DENSE, CRUSADER = 625, 2630, 1643, 1900

M.weaponTypes = { [12345] = 7, [23456] = 15 }          -- a sword and a dagger
M.player.coatings = {}
expect("bare weapons, no stone carried: only the poisons", "poison:main poison:off")
local RED, WHITE, ORANGE = "1.00 0.20 0.18", "1.00 1.00 1.00", "1.00 0.75 0.20"
local function edge(mark) return mark.border[1].__rgb end
check("red edges from the start", edge(marks[16].poison) == RED and edge(marks[17].poison) == RED, edge(marks[17].poison))
M.bags[12404] = 6
expect("Dense Sharpening Stones in the bags: the stones too", "poison:main poison:off stone:main stone:off")
check("with the picture of that stone", marks[16].stone.icon.__texture == C_Item.GetItemIconByID(12404))
M.player.coatings = { [0] = { { TEMPORARY, DENSE, 25 * MIN } }, [1] = { { TEMPORARY, DENSE, 25 * MIN } } }
expect("a stone does not pass for a poison", "poison:main poison:off")
M.player.coatings = { [0] = { { TEMPORARY, INSTANT6, 25 * MIN, 115 } }, [1] = { { TEMPORARY, DEADLY5, 25 * MIN, 100 } } }
expect("nor a poison for a stone", "stone:main stone:off")
M.player.coatings = { [0] = { { TEMPORARY, DENSE, 25 * MIN }, { IMBUE, INSTANT6, 20 * MIN, 115 } }, [1] = { { IMBUE, DEADLY5, 20 * MIN }, { TEMPORARY, DENSE, 25 * MIN } } }
expect("both on both weapons, in any order: nothing to say", "")
M.player.coatings = { [0] = { { PERMANENT, CRUSADER, 0 } }, [1] = { { PERMANENT, CRUSADER, 0 } } }
expect("a permanent enchantment counts for nothing", "poison:main poison:off stone:main stone:off")
M.player.coatings = { [0] = { { TEMPORARY, DENSE, 25 * MIN }, { IMBUE, 99999, 20 * MIN } }, [1] = { { TEMPORARY, DENSE, 2 * MIN }, { IMBUE, 625, 3 * MIN } } }
expect("a poison never seen before is one; the rest is about to run out", "poison:off! stone:off!")
M.player.coatings = { [0] = { { TEMPORARY, 88888, 20 * MIN } }, [1] = { { TEMPORARY, 88888, 20 * MIN } } }
expect("nor a stone never seen before: it is no poison", "poison:main poison:off")
M.player.coatings = { [0] = { { 9, 88888, 20 * MIN } }, [1] = { { 9, 88888, 20 * MIN } } }
expect("a kind that nobody knows: no false alarm", "")
-- What the game answered on the author's rogue
M.player.coatings = { [0] = { { 2, 1643, 29 * MIN, 0 }, { 3, 625, 29 * MIN, 250 } }, [1] = { { 2, 1643, 29 * MIN, 0 } } }
expect("as seen in game: only the poison of the off hand is missing", "poison:off")

-- The stone has to fit the weapon
M.player.coatings = {}
M.weaponTypes = { [12345] = 4, [23456] = 13 }           -- a mace and a fist weapon
expect("sharpening stones do not go on blunt weapons", "poison:main poison:off")
M.bags[12643] = 2
expect("weightstones do", "poison:main poison:off stone:main stone:off")
check("with their own picture", marks[16].stone.icon.__texture == C_Item.GetItemIconByID(12643))
M.weaponTypes = { [12345] = 4, [23456] = 15 }
missing()
check("one of each when the weapons differ", marks[16].stone.icon.__texture == C_Item.GetItemIconByID(12643)
    and marks[17].stone.icon.__texture == C_Item.GetItemIconByID(12404))
M.bags = { [18262] = 1 }
missing()
check("Elemental Sharpening Stone fits everything", marks[16].stone.icon.__texture == C_Item.GetItemIconByID(18262) and marks[17].stone:IsShown())
M.weaponTypes = { [12345] = 7, [23456] = false }
expect("something else than a weapon in the off hand is left alone", "poison:main stone:main")

-- When to remind of the stones
M.weaponTypes = { [12345] = 7, [23456] = 15 }
M.player.coatings = { [0] = { { TEMPORARY, INSTANT6, 25 * MIN } }, [1] = { { TEMPORARY, INSTANT6, 25 * MIN } } }
ns.db.stones = "never"
expect("stones: never", "")
ns.db.stones = "instance"
expect("stones: not outside", "")
local outside = IsInInstance
IsInInstance = function() return true, "party" end
expect("stones: in a dungeon", "stone:main stone:off")
IsInInstance = function() return true, "pvp" end
expect("stones: not in a battleground", "")
IsInInstance = outside
ns.db.stones = "always"

-- Place: the line of the stones comes up when no poison is missing
missing()
local alone = marks[16].stone.__points[1][5]
M.player.coatings = {}
missing()
check("poisons on the first line, stones under them", alone == 0 and marks[16].poison.__points[1][5] == 0 and marks[16].stone.__points[1][5] < -20)

-- Never in a fight, and nothing hidden is read
M.setCombat(true) M.advance(2.5)
check("nothing in combat", not marks[16].poison:IsShown() and not marks[16].stone:IsShown())
M.setCombat(false) M.advance(2.5)
check("back afterwards", marks[16].poison:IsShown() and marks[16].stone:IsShown())
M.restricted = true
expect("hidden for a whole match: no guess", "")
M.restricted = false

-- A click puts it on: the game's own buttons, over the markers ------------------------
local reminders = ns.modules.poisons
local function button(hand, kind) return reminders.buttons[hand][kind] end
local USED
M.onUse = function(item, slot)
    USED = item .. " on " .. slot
    local hand, enchant, kind = slot - 16, nil, TEMPORARY
    for _, stone in ipairs(ns.STONES) do if stone.item == item then enchant = stone.enchant end end
    for _, poison in ipairs(ns.POISONS) do
        for _, id in ipairs(poison.items) do if id == item then enchant, kind = poison.enchants[#poison.enchants], IMBUE end end
    end
    local list = M.player.coatings[hand] or {}
    for i = #list, 1, -1 do if list[i][1] == kind then table.remove(list, i) end end
    list[#list + 1] = { kind, enchant, 30 * MIN, 100 }
    M.player.coatings[hand] = list
end
local function put(hand, kind, which) USED = nil return M.secureClick(button(hand, kind), which) and USED end
M.weaponTypes = { [12345] = 7, [23456] = 15 }
M.player.coatings = {}
ns.db.coatingMemory = nil
M.bags = { [12404] = 5 }
missing()
check("no poison carried: the reminder without a button", marks[16].poison:IsShown() and not (button(16, "poison") and button(16, "poison"):IsShown()))
M.bags = { [12404] = 5, [18262] = 1, [8928] = 3, [20844] = 4 }
missing()
local function over(b, m)
    local bx, by, bw, bh = M.rect(b)
    local mx, my, mw, mh = M.rect(m)
    return bx <= mx and by <= my and bx + bw >= mx + mw and by + bh >= my + mh and bw < mw + 6
end
check("a button over each marker", over(button(16, "poison"), marks[16].poison) and over(button(17, "poison"), marks[17].poison)
    and over(button(16, "stone"), marks[16].stone) and over(button(17, "stone"), marks[17].stone))
check("nothing learnt yet: Instant on the main hand, Deadly on the other", marks[16].poison.item == 8928 and marks[17].poison.item == 20844)
check("a right click uses nothing", put(16, "poison", "RightButton") == nil)
check("it chooses the next poison, for that hand only", marks[16].poison.item == 20844 and marks[17].poison.item == 20844)
check("the picture and the button follow", marks[16].poison.icon.__texture == C_Item.GetItemIconByID(20844)
    and button(16, "poison").__attributes.item == "item:20844")
put(16, "poison", "RightButton")
check("and round again", marks[16].poison.item == 8928 and marks[17].poison.item == 20844)
put(17, "stone", "RightButton")
check("the same for a stone", marks[17].stone.item == 12404 and marks[16].stone.item == 18262)
put(17, "stone", "RightButton")
M.player.coatings = { [0] = { { IMBUE, INSTANT6, 2 * MIN }, { TEMPORARY, DENSE, 25 * MIN } }, [1] = { { IMBUE, INSTANT6, 25 * MIN }, { TEMPORARY, DENSE, 25 * MIN } } }
expect("about to run out", "poison:main!")
put(16, "poison", "RightButton")
missing()
check("another one chosen while the old one is still there: kept", marks[16].poison.item == 20844, marks[16].poison.item)
check("and put on", put(16, "poison") == "20844 on 16", USED)
ns.db.coatingMemory = nil
M.player.coatings = {}
missing()
check("the first poison carried, on the main hand", put(16, "poison") == "8928 on 16", USED)
expect("then it is no longer missing", "poison:off stone:main stone:off")
check("a stone on the off hand", put(17, "stone") == "18262 on 17", USED)
M.player.coatings = { [0] = { { IMBUE, DEADLY5, 25 * MIN }, { TEMPORARY, DENSE, 25 * MIN } }, [1] = { { IMBUE, 627, 25 * MIN }, { TEMPORARY, DENSE, 25 * MIN } } }
expect("the player puts others on", "")
M.player.coatings = {}
missing()
check("the usual ones are offered again, best rank carried", put(16, "poison") == "20844 on 16" and put(17, "poison") == "20844 on 17"
    and put(16, "stone") == "12404 on 16", USED)
M.player.coatings = { [0] = { { IMBUE, INSTANT6, 25 * MIN } }, [1] = { { IMBUE, DEADLY5, 25 * MIN } } }
missing()
M.player.coatings = {}
missing()
check("each hand its own", put(16, "poison") == "8928 on 16" and put(17, "poison") == "20844 on 17", USED)
M.bags[20844] = nil
M.player.coatings = {}
missing()
check("none left of the usual one: another", put(17, "poison") == "8928 on 17", USED)
M.items[8928] = { name = "Instant VI", minLevel = 60 }
M.player.level, M.bags[8927], M.player.coatings = 58, 2, {}
missing()
M.player.level, M.bags[20844], M.player.coatings = 60, 1, { [0] = { { IMBUE, INSTANT6, 25 * MIN } } }
missing()
M.player.coatings = {}
missing()
put(16, "poison", "RightButton")
check("another one chosen", marks[16].poison.item == 20844)
M.player.coatings = { [0] = { { IMBUE, INSTANT6, 25 * MIN } } }
missing()
M.player.coatings = {}
missing()
check("then the old one put on by hand: that one again", marks[16].poison.item == 8928, marks[16].poison.item)
M.player.level, M.bags[20844] = 58, nil
missing()
check("only one poison: nothing to choose", marks[16].poison.next == nil and put(16, "poison", "RightButton") == nil and marks[16].poison.item == 8927)
check("the best rank for the level", put(16, "poison") == "8927 on 16", USED)
M.player.level, M.player.coatings = 60, {}

-- The mouse over a marker: everything carried, to choose from -------------------------------
M.items[8928] = nil
M.bags = { [8928] = 3, [8927] = 9, [20844] = 4, [3776] = 1, [12404] = 5, [18262] = 1, [12643] = 4 }
M.player.level, M.player.coatings, ns.db.coatingMemory = 60, {}, nil
missing()
check("nothing until the mouse comes", reminders.list == nil or not reminders.list:IsShown())
M.point(button(16, "poison"))
local list = reminders.list
local function shownChoices()
    local out = {}
    for _, b in ipairs(list.buttons) do if b.__shown then out[#out + 1] = b.item end end
    return table.concat(out, " ")
end
check("every poison carried, once each, best rank", list:IsShown() and shownChoices() == "8928 20844 3776", list and shownChoices())
local function clear(f)          -- hides neither the HUD nor another marker
    local ax, ay, aw, ah = M.rect(f)
    local function hit(g) local bx, by, bw, bh = M.rect(g) return ax < bx + bw and bx < ax + aw and ay < by + bh and by < ay + ah end
    if hit(ns.root) then return false end
    for _, kinds in pairs(marks) do for _, mark in pairs(kinds) do if mark:IsShown() and hit(mark) then return false end end end
    return ax >= 0 and ay >= 0
end
check("beside everything else", clear(list))
M.advance(0.5)
check("stays while the mouse is there", list:IsShown())
check("white edge under the mouse, and nowhere else", edge(marks[16].poison) == WHITE and edge(marks[17].poison) == RED and edge(marks[16].stone) == RED)
M.point(list.buttons[2])
M.advance(0.5)
check("and while it is on the list", list:IsShown())
M.point(nil)
M.advance(0.1)
check("does not close at once", list:IsShown())
M.advance(0.4)
check("closes when the mouse has gone", not list:IsShown())
M.point(button(17, "poison"))
M.point(list.buttons[2])
USED = nil
M.secureClick(list.buttons[2])
check("a click puts that one on that weapon", USED == "20844 on 17", USED)
check("and closes the list", not list:IsShown())
M.point(nil)
M.player.coatings = {}
missing()
check("it is the usual one of that weapon from now on", marks[17].poison.item == 20844 and marks[16].poison.item == 8928)
M.point(button(16, "poison"))
USED = nil
M.secureClick(list.buttons[3], "RightButton")
check("right click: chosen without being put on", USED == nil and marks[16].poison.item == 3776 and list:IsShown())
M.point(button(16, "stone"))
check("the stones that fit this weapon", list.mark == marks[16].stone and shownChoices() == "18262 12404", shownChoices())
check("beside the poisons too", clear(list))
M.setCombat(true) M.advance(1)
check("gone in a fight", not M.secureClick(list.buttons[1]))
M.point(nil)
M.setCombat(false) M.advance(1)
check("and closed after it", not list:IsShown())
missing()
M.point(button(17, "stone"))
M.bags[18262] = nil
M.fire("BAG_UPDATE_DELAYED")
check("one left: nothing to list", not list:IsShown() or shownChoices() == "", shownChoices())
M.point(nil)
M.bags[18262] = 1
missing()
M.point(button(17, "stone"))
ns.db.locked = false ns.Fire("LOCK", false) M.advance(0.1)
check("closed while the HUD is being moved", not list:IsShown())
ns.db.locked = true ns.Fire("LOCK", true) M.point(nil) M.advance(1)
ns.db.rowLayout.poisons = { mode = "column", x = -505, y = 300, perLine = 6 } ns.RequestRebuild() M.advance(0.1)
missing()
M.point(button(16, "stone"))
check("a column in the corner of the screen: still beside, still on screen", list:IsShown() and clear(list), list.side)
M.point(nil) M.advance(1)
ns.db.rowLayout.poisons = { mode = "stack" } ns.RequestRebuild() M.advance(0.1)
ns.db.coatingMemory = nil
M.bags = { [12404] = 5, [18262] = 1, [8928] = 3 }
missing()

-- In a fight the game locks these buttons: they are never touched, nor clickable.
missing()
local places = #M.blocked
M.setCombat(true) M.advance(3)
check("gone in a fight", not put(16, "poison") and USED == nil)
ns.RequestRebuild() M.advance(1)
M.setCombat(false)
check("nothing was tried that the game refuses", #M.blocked == places and places == 0, table.concat(M.blocked, " "))
missing()
check("back after it", put(16, "poison") == "8928 on 16")
M.player.coatings = {}
missing()
M.protectedBlocked = true
M.player.coatings = { [0] = { { IMBUE, INSTANT6, 25 * MIN } } }
missing()
check("nor in a match where the game says no", #M.blocked == 0, table.concat(M.blocked, " "))
M.protectedBlocked = false
missing()
check("done as soon as it is allowed", not button(16, "poison"):IsShown() and button(17, "poison"):IsShown())
ns.db.alphaIdle = 0 ns.Fire("VISIBILITY")
check("no invisible button under a hidden HUD", not button(17, "poison"):IsShown())
ns.db.alphaIdle = 0.45 ns.Fire("VISIBILITY")

-- Moved with the mouse ---------------------------------------------------------------------
M.player.coatings = {}
ns.db.locked = false ns.Fire("LOCK", false) M.advance(0.1)
local handle = ns.Edit.RowHandles.poisons
local count = 0
for _, kinds in pairs(marks) do for _, mark in pairs(kinds) do if mark:IsShown() then count = count + 1 end end end
check("moving the HUD: a handle, and everything that could be there", handle and handle:IsShown() and count == 5, count)
check("no click meanwhile", not button(16, "poison"):IsShown())
local function left(f) return (M.rect(f)) end
local before = { M.rect(reminders.frame) }
M.click(handle, "OnDragStart")
M.cursor.x, M.cursor.y = 100 + before[3] / 2, 568 - before[4] / 2          -- its middle: top-left corner at 100, 568
M.click(handle, "OnDragStop")
M.advance(0.2)
local x, y, w, h = M.rect(reminders.frame)
check("dropped there, same shape", x == 100 and y + h == 568 and w == before[3] and h == before[4], table.concat({ x, y + h, w, h }, " "))
check("main hand on the left", left(marks[16].poison) < left(marks[17].poison))
ns.db.locked = true ns.Fire("LOCK", true) ns.RequestRebuild() M.advance(0.1)
missing()
check("the buttons follow", over(button(16, "poison"), marks[16].poison) and left(marks[16].poison) == 100)
ns.db.rowLayout.poisons.mode = "row" ns.RequestRebuild() M.advance(0.1)
local _, rowY = M.rect(marks[16].poison)
local _, rowY2 = M.rect(marks[17].stone)
check("as a line", rowY == rowY2 and left(marks[17].stone) > left(marks[16].stone))
ns.db.rowLayout.poisons.mode, ns.db.rowLayout.poisons.perLine = "column", 4 ns.RequestRebuild() M.advance(0.1)
check("one above the other", left(marks[17].stone) == left(marks[16].poison))
ns.db.sizes.poisons = 30 ns.RequestRebuild() M.advance(0.1)
check("larger", marks[16].poison:GetWidth() == 30 and over(button(17, "stone"), marks[17].stone))
local text = ns.ExportSettings()
ns.ImportSettings(text)
check("place and size are in the text to share", ns.db.rowLayout.poisons.mode == "column" and ns.db.rowLayout.poisons.perLine == 4 and ns.db.sizes.poisons == 30)
check("not what the player puts on the weapons", type(ns.db.coatingMemory) == "table" and not text:find("coating"))
ns.db.rowLayout.poisons, ns.db.sizes.poisons = { mode = "stack" }, 20 ns.RequestRebuild() M.advance(0.1)
check("back in the HUD: main hand next to the bar", left(marks[16].poison) > left(marks[17].poison))

-- An older function that only sees one of them
M.player.coatings = nil
M.player.poisons = { true, false }
expect("old function: silent on a weapon that has something", "poison:off stone:off")

-- Part switched off, diagnostic
M.player.coatings = {}
ns.db.modules.poisons = false ns.RequestRebuild() M.advance(0.1)
expect("part switched off", "")
ns.db.modules.poisons = true ns.RequestRebuild() M.advance(0.1)
M.player.coatings = { [0] = { { TEMPORARY, DENSE, 25 * MIN }, { IMBUE, INSTANT6, 20 * MIN, 115 } } }
M.log = {}
SlashCmdList["SURIN"]("diag")
local lines = table.concat(M.log, "\n")
check("diag: what the game says of each weapon", lines:find("stone(type 2, id 1643, 25 min, 0 charges) + poison(type 3, id 625, 20 min, 115 charges)", 1, true) ~= nil
    and lines:find("Off hand: weapon type 15, nothing on it", 1, true) ~= nil, lines)

check("diag: the buttons", lines:find("Reminders: stack  click: poison ", 1, true) ~= nil and lines:find("in combat=true", 1, true) ~= nil, lines)
SurinCharDB.coatingMemory = "x"
expect("a damaged memory does no harm", missing())

local n = 0
for tag, err in pairs(ns.errors) do n = n + 1 print("  ERROR " .. tag .. ": " .. err) end
for _, msg in ipairs(M.swallowed) do print("  SWALLOWED " .. msg) n = n + 1 end
print((fails + n) == 0 and "weapons: all checks passed" or ("weapons: FAILED " .. (fails + n)))
os.exit((fails + n) == 0 and 0 or 1)
