-- What is missing on the weapons: a poison and a stone are told apart, and
-- hold together on the same weapon.
TESTDIR = arg[1]
local ADDONDIR = arg[2]
dofile(TESTDIR .. "/mock.lua")
local M = MOCK
for _, id in ipairs({ 11294, 31016, 6774, 1769 }) do M.player.known[id] = true end
SurinCharDB = { welcomed = true }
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
            if want then out[#out + 1] = kind .. ":" .. (hand == 16 and "main" or "off") .. (want[2] and "!" or "") end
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

local n = 0
for tag, err in pairs(ns.errors) do n = n + 1 print("  ERROR " .. tag .. ": " .. err) end
for _, msg in ipairs(M.swallowed) do print("  SWALLOWED " .. msg) n = n + 1 end
print((fails + n) == 0 and "weapons: all checks passed" or ("weapons: FAILED " .. (fails + n)))
os.exit((fails + n) == 0 and 0 or 1)
