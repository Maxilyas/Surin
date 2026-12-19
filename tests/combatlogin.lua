TESTDIR = arg[1]
local ADDONDIR = arg[2]
dofile(TESTDIR .. "/mock.lua")
local M = MOCK
for _, id in ipairs({ 11294, 31016, 6774, 1769, 1329549, 11290 }) do M.player.known[id] = true end
local ns = {}
for line in io.lines(ADDONDIR .. "/Surin.toc") do
    line = line:gsub("\r", "")
    if line:match("%.lua$") and not line:match("^#") then assert(loadfile(ADDONDIR .. "/" .. line))("Surin", ns) end
end
M.combat = true                      -- login / reload in the middle of a fight
M.target = { hostile = true, guid = "Creature-A" }
M.fire("PLAYER_LOGIN")
M.fire("PLAYER_ENTERING_WORLD", false, true)
M.advance(1)
print("in combat  -> path:", ns.auraPath, " hud height:", SurinHUD:GetHeight(), " tiles:", #(ns.modules.tiles.shown or {}))
M.player.cp = 3 M.fire("UNIT_POWER_UPDATE", "player", "COMBO_POINTS")
M.cast(6774) M.advance(1)
print("snd model left:", string.format("%.1f", ns.TimerLeft("snd")))
SlashCmdList["SURIN"]("scale 1.3") M.advance(0.3)
print("scale still:", SurinHUD:GetScale())
M.setCombat(false) M.advance(1)
print("after combat -> path:", ns.auraPath, " scale:", SurinHUD:GetScale())
local n = 0
for tag, err in pairs(ns.errors) do n = n + 1 print("ERROR", tag, err) end
for _, msg in ipairs(M.swallowed) do n = n + 1 print("SWALLOWED", msg) end
local good = n == 0 and ns.auraPath == "native" and math.abs(SurinHUD:GetScale() - 1.3) < 0.001
print(good and "combat login: ok" or "combat login: FAILED")
os.exit(good and 0 or 1)
