-- The reported case: Premeditation on ctrl-4 (side bar) and also on the
-- stealth page at index 7; slot 7 of the normal page holds Expose Armor.
TESTDIR = arg[1]
local ADDONDIR = arg[2]
local withButtons = arg[3] == "buttons"
dofile(TESTDIR .. "/mock.lua")
local M = MOCK
for _, id in ipairs({ 11294, 31016, 6774, 11290, 1833, 1769, 11198, 1329549, 1857, 16511, 14183, 1325758, 14278 }) do M.player.known[id] = true end
M.player.talents = { [1316709] = 1, [16511] = 1, [14278] = 1, [14183] = 1 }
M.actions[7] = { "spell", 11198 }      -- Expose Armor, key 7
M.actions[64] = { "spell", 14183 }     -- Premeditation, bottom-left bar button 4 = ctrl-4
M.actions[79] = { "spell", 14183 }     -- Premeditation again on the stealth page, index 7
M.actions[73] = { "spell", 11290 }     -- Garrote on the stealth page, index 1
M.actions[1] = { "spell", 16511 }      -- Hemorrhage, key 1
M.actions[19] = { "spell", 1769 }      -- Kick only on page 2 of the main bar (never shown)
M.bindings = { ACTIONBUTTON1 = "1", ACTIONBUTTON7 = "7", MULTIACTIONBAR1BUTTON4 = "CTRL-4" }
if withButtons then M.makeBars() end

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
print("source: " .. tostring(ns.bindSource))
check("premeditation shows c-4, not 7", ns.KeybindFor("premeditation") == "c-4", ns.KeybindFor("premeditation"))
check("expose armor is the one on 7", ns.KeybindFor("exposeArmor") == "7", ns.KeybindFor("exposeArmor"))
check("hemorrhage on 1", ns.KeybindFor("hemorrhage") == "1", ns.KeybindFor("hemorrhage"))
check("garrote (stealth page only) has no key while unstealthed", ns.KeybindFor("garrote") == nil, ns.KeybindFor("garrote"))
check("kick on an unseen page has no key", ns.KeybindFor("kick") == nil, ns.KeybindFor("kick"))
-- stealth: the main bar swaps to the stealth page
M.player.stealth = true
M.pageMainBar()
M.fire("UPDATE_STEALTH") M.fire("UPDATE_BONUS_ACTIONBAR")
M.advance(0.6)
check("stealthed: garrote now on 1", ns.KeybindFor("garrote") == "1", ns.KeybindFor("garrote"))
check("stealthed: premeditation keeps its stable c-4", ns.KeybindFor("premeditation") == "c-4", ns.KeybindFor("premeditation"))
check("stealthed: expose armor no longer reachable by 7", ns.KeybindFor("exposeArmor") == nil, ns.KeybindFor("exposeArmor"))
check("stealthed: hemorrhage no longer on 1", ns.KeybindFor("hemorrhage") == nil, ns.KeybindFor("hemorrhage"))
M.player.stealth = false
M.pageMainBar()
M.fire("UPDATE_STEALTH") M.fire("UPDATE_BONUS_ACTIONBAR")
M.advance(0.6)
check("back out: premeditation c-4, hemorrhage 1, garrote none", ns.KeybindFor("premeditation") == "c-4" and ns.KeybindFor("hemorrhage") == "1" and ns.KeybindFor("garrote") == nil)
M.echo = true
SlashCmdList["SURIN"]("keys")
local n = 0
for tag, err in pairs(ns.errors) do n = n + 1 print("  ERROR " .. tag .. ": " .. err) end
for _, msg in ipairs(M.swallowed) do print("  SWALLOWED " .. msg) n = n + 1 end
print(((fails + n) == 0) and "keys: all checks passed" or ("keys: FAILED " .. (fails + n)))
os.exit((fails + n) == 0 and 0 or 1)
