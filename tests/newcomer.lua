-- First steps of a level 1 rogue: the welcome page has to show what each
-- model gives, although almost no spell is known yet.
TESTDIR = arg[1]
local ADDONDIR = arg[2]
dofile(TESTDIR .. "/mock.lua")
local M = MOCK
for _, id in ipairs({ 1752, 2098, 1784 }) do M.player.known[id] = true end
M.player.level, M.noTraits = 1, true
M.player.equipped = { [13] = false, [14] = false }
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
local function visible(f)
    while f and f ~= UIParent do if not f.__shown then return false end f = f.__parent end
    return true
end
local function inside(f, frame) while f do if f == frame then return true end f = f.__parent end return false end
local function card(key)
    for _, f in ipairs(M.frames) do if rawget(f, "model") == key then return f end end
end
local function icons(frame)                  -- samples drawn in a card
    local n = 0
    for _, f in ipairs(M.frames) do
        local item = f.__kind == "Button" and rawget(f, "item")
        if item and item.itemID:match("^sample:") and inside(f, frame) and visible(f) then n = n + 1 end
    end
    return n
end
local function says(text)
    for _, f in ipairs(M.frames) do if f.__kind == "FontString" and f.__text == text and visible(f) then return true end end
    return false
end
M.fire("PLAYER_LOGIN")
M.advance(6)
check("the welcome page opens", SurinOptions ~= nil and SurinOptions:IsShown() and card("essential") ~= nil)
local a, b, c = icons(card("essential")), icons(card("balanced")), icons(card("full"))
check("each model shows more than the one before", a >= 3 and b > a and c > b, a .. " " .. b .. " " .. c)
check("no empty box with a name", not says(ns.L.PART_buffs) and not says(ns.L.PART_main))
check("the page says that these are examples", says(ns.L.WELCOME_SAMPLES))
M.advance(1)
check("nothing invented on the HUD itself", #ns.Edit.RowItems("main") == 0 and #ns.Edit.RowItems("util") == 0)

-- Later, with real spells: no examples any more
for _, id in ipairs({ 5171, 1766, 1776, 5277, 2983, 408, 1833, 13877, 14177, 1856, 1329283 }) do M.player.known[id] = true end
M.bags[118] = 2
M.items[118] = { name = "Minor Healing Potion", spell = 439 }
M.fire("SPELLS_CHANGED") M.fire("BAG_UPDATE_DELAYED") M.advance(2)
ns.Fire("OPTIONS", "welcome") M.advance(0.2)
check("with spells learnt: the real ones", icons(card("full")) == 0 and says(ns.L.WELCOME_TEXT), icons(card("full")))

-- /surin diag tells how the last cast was sorted
local function diag()
    M.log = {}
    SlashCmdList["SURIN"]("diag")
    for _, line in ipairs(M.log) do if line:find("Last target cast", 1, true) then return line end end
end
check("diag: no cast yet", (diag() or ""):find("none yet", 1, true) ~= nil)
M.setCombat(true)
M.target = { hostile = true, guid = "Creature-0-1", cast = "protected" }
M.fire("PLAYER_TARGET_CHANGED") M.fire("UNIT_SPELLCAST_START", "target") M.advance(0.2)
M.target.cast = nil
M.fire("UNIT_SPELLCAST_STOP", "target") M.setCombat(false) M.advance(0.3)
local line = diag() or ""
check("diag: hidden by the game, and sorted by it", line:find("hidden", 1, true) and line:find("sorted by the game=true", 1, true), line)

local n = 0
for tag, err in pairs(ns.errors) do n = n + 1 print("  ERROR " .. tag .. ": " .. err) end
for _, msg in ipairs(M.swallowed) do print("  SWALLOWED " .. msg) n = n + 1 end
print((fails + n) == 0 and "newcomer: all checks passed" or ("newcomer: FAILED " .. (fails + n)))
os.exit((fails + n) == 0 and 0 or 1)
