-- Key labels, drag and drop of icons / tiles, energy cost marks.
TESTDIR = arg[1]
local ADDONDIR = arg[2]
dofile(TESTDIR .. "/mock.lua")
local M = MOCK
for _, id in ipairs({ 11294, 25300, 31016, 6774, 11275, 11290, 1833, 8643, 1769, 11286, 11305, 5277, 1857, 1787, 2094, 25302,
    11198, 11269, 11297, 1725, 1329549, 438040, 16511, 14278, 14183, 14185, 1325758 }) do M.player.known[id] = true end
-- Sub Death Mark with Efficient Strikes 2/2
M.player.talents = { [1316709] = 1, [16511] = 1, [14278] = 1, [14183] = 1, [14185] = 1, [13732] = 2 }
M.poised = true
-- Action bars and bindings
M.actions[1] = { "spell", 16511 }            -- Hemorrhage on the main bar
M.actions[61] = { "spell", 1329283 }         -- Shank rank 1 on bottom-left bar (another rank than the known one)
M.actions[62] = { "macro", 7 } M.macros[7] = 1769   -- Kick through a macro
M.actions[3] = { "spell", 1857 }             -- Vanish on the main bar
M.actions[30] = { "spell", 5277 }            -- Evasion, slot without a key
M.actions[49] = { "spell", 11286 }           -- Gouge
M.actions[50] = { "spell", 2094 }            -- Blind
M.bindings = { ACTIONBUTTON1 = "1", ACTIONBUTTON3 = "3", MULTIACTIONBAR1BUTTON1 = "SHIFT-1", MULTIACTIONBAR1BUTTON2 = "CTRL-E",
    MULTIACTIONBAR2BUTTON1 = "BUTTON4", MULTIACTIONBAR2BUTTON2 = "ALT-CTRL-MOUSEWHEELUP" }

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
local function tileKeys()
    local out = {}
    for _, t in ipairs(ns.modules.tiles.inRow or {}) do out[#out + 1] = t.key end
    return table.concat(out, " ")
end
local function tile(key)
    for _, t in ipairs(ns.modules.tiles.shown) do if t.key == key then return t end end
end
local function drag(frame, x, y)
    M.cursor.x, M.cursor.y = x, y
    frame.__scripts.OnDragStart(frame)
    frame.__scripts.OnDragStop(frame)
    M.advance(0.2)
end

M.fire("PLAYER_LOGIN")
M.advance(1)
print("main: " .. keys("main") .. " | util: " .. keys("util") .. " | tiles: " .. tileKeys())

-- 1. Key labels ---------------------------------------------------------------
check("hemorrhage bound to 1 (not shown: no icon)", ns.KeybindFor("hemorrhage") == "1", ns.KeybindFor("hemorrhage"))
check("shank label s-1 (other rank on the bar)", icon("main", "shank").keyText.__text == "s-1", icon("main", "shank").keyText.__text)
check("kick label c-E (macro)", icon("util", "kick").keyText.__text == "c-E", icon("util", "kick").keyText.__text)
check("vanish label 3", icon("main", "vanish").keyText.__text == "3", icon("main", "vanish").keyText.__text)
check("gouge label M4", icon("util", "gouge").keyText.__text == "M4", icon("util", "gouge").keyText.__text)
check("blind label ac-MwU", icon("util", "blind").keyText.__text == "ac-MwU", icon("util", "blind").keyText.__text)
check("evasion: no key, empty label", (icon("util", "evasion").keyText.__text or "") == "")
M.bindings.MULTIACTIONBAR1BUTTON1 = "F"
M.fire("UPDATE_BINDINGS")
M.advance(0.5)
check("label follows a rebind", icon("main", "shank").keyText.__text == "F", icon("main", "shank").keyText.__text)
ns.db.showKeybinds = false
ns.RequestRebuild()
check("labels can be switched off", (icon("main", "shank").keyText.__text or "") == "")
ns.db.showKeybinds = true
ns.RequestRebuild()

-- 2. Energy cost marks ----------------------------------------------------------
local e = ns.modules.energy
check("builder mark = Hemorrhage 30 despite Poised (game says 20)", e.builderCost == 30, e.builderCost)
check("finisher mark = Death Mark 25 despite Poised (game says 15)", e.finisherCost == 25, e.finisherCost)
M.costs = { [16511] = 32 }           -- the game reports more than the table once Poised is gone
M.player.energy = 60
M.advance(1.2)
check("a higher real cost read from the game wins", e.builderCost == 32, e.builderCost)
M.costs = nil
M.player.energy = 100
ns.RequestRebuild()
check("back to 30 after a new layout", e.builderCost == 30, e.builderCost)

-- 3. Edit mode --------------------------------------------------------------------
local shank, kick = icon("main", "shank"), icon("util", "kick")
check("icons ignore the mouse when locked", not shank.__mouse and not kick.__mouse)
SlashCmdList["SURIN"]("unlock")
M.advance(0.2)
check("icons take the mouse when unlocked", shank.__mouse == true and kick.__mouse == true and tile("snd").__mouse == true)

-- Kick from the utility row to the main row, between Shank and Ghostly Strike
local gs = icon("main", "ghostlyStrike")
local sx, sy = shank:GetCenter()
local gx = gs:GetCenter()
drag(kick, (sx + gx) / 2, sy)
check("kick moved to the main row, second", keys("main"):match("^shank kick ghostlyStrike") ~= nil, keys("main"))
check("kick left the utility row", not keys("util"):find("kick"), keys("util"))
check("kick keeps its key label there", icon("main", "kick").keyText.__text == "c-E")

-- Vanish to the first place of the main row
local vanish = icon("main", "vanish")
sx, sy = icon("main", "shank"):GetCenter()
drag(vanish, sx - 30, sy)
check("vanish first in the main row", keys("main"):match("^vanish shank kick") ~= nil, keys("main"))

-- Gouge dropped far from every row: free position
local gouge = icon("util", "gouge")
local rx = SurinHUD:GetCenter()
local top = SurinHUD:GetTop()
drag(gouge, rx + 220, top - 60)
local freeGouge = icon("free", "gouge")
check("gouge is now a free icon", freeGouge ~= nil and not keys("util"):find("gouge"), keys("free"))
local place = ns.GetPlace("gouge")
check("free position stored relative to the HUD", place and place.row == "free" and place.x == 220 and place.y == -60, place and (tostring(place.x) .. "," .. tostring(place.y)))
local fx, fy = freeGouge:GetCenter()
check("free icon drawn where it was dropped", math.abs(fx - (rx + 220)) < 1 and math.abs(fy - (top - 60)) < 1, fx .. "," .. fy)
check("free icon takes the wheel", freeGouge.__wheel == true)
local before = freeGouge:GetWidth()
freeGouge.__scripts.OnMouseWheel(freeGouge, 1) M.advance(0.1)
check("wheel resizes a free icon", icon("free", "gouge"):GetWidth() == before + 2, icon("free", "gouge"):GetWidth())
-- settings survive a rebuild and a relog (same saved table)
ns.RequestRebuild()
check("places survive a rebuild", keys("main"):match("^vanish shank kick") ~= nil and icon("free", "gouge") ~= nil)
-- right-click: back to automatic
freeGouge = icon("free", "gouge")
freeGouge.__scripts.OnMouseUp(freeGouge, "RightButton") M.advance(0.1)
check("right-click sends gouge back to the utility row", keys("util"):find("gouge") ~= nil and icon("free", "gouge") == nil, keys("util"))

-- Tiles: Death Mark first, Garrote free
local dm, snd = tile("deathMark"), tile("snd")
local tx, ty = snd:GetCenter()
drag(dm, tx - 30, ty)
check("death mark tile first", tileKeys():match("^deathMark snd") ~= nil, tileKeys())
local gar = tile("garrote")
drag(gar, rx - 240, top - 20)
check("garrote tile free", tile("garrote").isFree == true and not tileKeys():find("garrote"), tileKeys())
local slotFollows = true
check("a spell icon cannot land in the tiles row", (function()
    local v = icon("main", "vanish")
    local x, y = tile("snd"):GetCenter()
    drag(v, x, y)
    return icon("free", "vanish") ~= nil or icon("main", "vanish") ~= nil
end)())

-- Openers (stealth): reorder; a copy cannot leave the openers
M.player.stealth = true M.fire("UPDATE_STEALTH") M.advance(0.3)
check("opener set shown", ns.modules.util.activeSet == "opener", keys("util"))
local sap, garrote = icon("util", "sap"), icon("util", "garrote")
local ox, oy = garrote:GetCenter()
drag(sap, ox - 40, oy)
check("sap first among the openers", keys("util"):match("^sap") ~= nil, keys("util"))
local premed = icon("util", "premeditation")
check("premeditation copy is there", premed ~= nil and premed.extra == true)
local beforeKeys = keys("util")
drag(premed, rx + 300, top - 200)
check("a copy dropped outside snaps back", keys("util") == beforeKeys and (ns.GetPlace("opener:premeditation") or {}).row == nil and (ns.GetPlace("opener:premeditation") or {}).x == nil, keys("util"))
M.player.stealth = false M.fire("UPDATE_STEALTH") M.advance(0.3)

-- Combat ends edit mode, and brings it back afterwards
M.setCombat(true) M.advance(0.3)
check("edit mode off in combat", not icon("main", "shank").__mouse and not ns.Edit.IsActive())
M.setCombat(false) M.advance(0.3)
check("edit mode back after combat", icon("main", "shank").__mouse == true and ns.Edit.IsActive())

-- Reset of the places, then lock
ns.ResetPlaces() ns.RequestRebuild()
check("reset restores the default rows", keys("main"):match("^shank ghostlyStrike") ~= nil and keys("util"):match("^kick gouge") ~= nil and tileKeys():match("^snd") ~= nil, keys("main") .. " | " .. keys("util") .. " | " .. tileKeys())
SlashCmdList["SURIN"]("lock") M.advance(0.2)
check("locked again: no mouse", not icon("main", "shank").__mouse)

-- Places are per build
local n = 0
for tag, err in pairs(ns.errors) do n = n + 1 print("  ERROR " .. tag .. ": " .. err) end
for _, msg in ipairs(M.swallowed) do print("  SWALLOWED " .. msg) n = n + 1 end
local um = {}
for name in pairs(M.unknownMethods) do um[#um + 1] = name end
if #um > 0 then print("  methods absent from the client API: " .. table.concat(um, ", ")) end
print((fails + n) == 0 and "edit: all checks passed" or ("edit: FAILED " .. (fails + n)))
os.exit((fails + n) == 0 and 0 or 1)
