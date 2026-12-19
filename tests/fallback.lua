TESTDIR = arg[1]
local ADDONDIR = arg[2]
dofile(TESTDIR .. "/mock.lua")
local M = MOCK
for _, id in ipairs({ 11294, 31016, 6774, 1769, 1329549 }) do M.player.known[id] = true end
local ns = {}
for line in io.lines(ADDONDIR .. "/Surin.toc") do
    line = line:gsub("\r", "")
    if line:match("%.lua$") and not line:match("^#") then assert(loadfile(ADDONDIR .. "/" .. line))("Surin", ns) end
end
M.fire("PLAYER_LOGIN")
M.advance(1)
local fails = 0
local function expect(label, got, want)
    print(label, got)
    if got ~= want then fails = fails + 1 print("  FAIL: expected " .. tostring(want)) end
end
expect("start path:", ns.auraPath, "native")
-- Healthy client: the native button is shown while the buff is up -> stays native.
M.player.buffs = { [6774] = true }
M.setCombat(true) M.advance(1) M.setCombat(false) M.advance(4)
expect("buff up, button shown -> path:", ns.auraPath, "native")
-- Broken client: buff up but every native button stays hidden -> falls back.
for _, f in ipairs(M.frames) do if f.__kind == "AuraButton" then f:Hide() end end
M.setCombat(true) M.advance(1) M.setCombat(false) M.advance(4)
expect("buff up, button hidden -> path:", ns.auraPath, "model")
local n = 0
for tag, err in pairs(ns.errors) do n = n + 1 print("ERROR", tag, err) end
SlashCmdList["SURIN"]("auras native") M.advance(0.5)
expect("forced native -> path:", ns.auraPath, "native")
local good = fails == 0 and n == 0
print(good and "fallback: ok" or "fallback: FAILED")
os.exit(good and 0 or 1)
