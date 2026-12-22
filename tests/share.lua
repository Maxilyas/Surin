-- The settings as a text: everything comes back the same, and a text that
-- was damaged, or written on purpose to break something, does no harm.
TESTDIR = arg[1]
local ADDONDIR = arg[2]
dofile(TESTDIR .. "/mock.lua")
local M = MOCK
for _, id in ipairs({ 11294, 25300, 31016, 6774, 11275, 11290, 1833, 8643, 1769, 11286, 11305, 5277, 1857, 1787, 2094, 25302,
    11198, 11269, 11297, 1725, 1329549, 438040, 13877, 14177, 14251 }) do M.player.known[id] = true end
M.player.talents = { [1329328] = 1, [13877] = 1, [14177] = 1, [14251] = 1 }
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

-- What the settings are, as one comparable line
local MEMORY = { previous = true, language = true, trinketsMoved = true, trinketMemory = true, welcomed = true, locked = true }
local function flat(t, path, out)
    out = out or {}
    for k, v in pairs(t) do
        if path or not MEMORY[k] then
            if k == "perLine" and v == 0 then                 -- 0 and nothing both mean automatic
            elseif type(v) == "table" then flat(v, (path or "") .. k .. "/", out)
            else out[#out + 1] = (path or "") .. k .. "=" .. (type(v) == "number" and ("%.3f"):format(v) or tostring(v)) end
        end
    end
    return out
end
local function picture() local out = flat(ns.db) table.sort(out) return table.concat(out, "\n") end
local fresh = picture()

-- Default settings: a short text that gives the defaults back ---------------------
local empty = ns.ExportSettings()
check("a text made to be pasted anywhere", empty:match("^Surin1:%x+:[%w+/=]*$") ~= nil, empty)
check("defaults come back", ns.ImportSettings(empty) == true and picture() == fresh)

-- Every setting changed, then read back ---------------------------------------------
local db = ns.db
local function change(t, defaults, path)
    for k, v in pairs(defaults) do
        if path == nil and (k == "builds" or k == "rowLayout" or MEMORY[k]) then
            -- below, or not shared
        elseif type(v) == "table" then change(t[k], v, k)
        elseif type(v) == "boolean" then t[k] = not v end
    end
end
change(db, ns.defaults)
db.x, db.y, db.scale, db.width, db.alphaCombat, db.alphaIdle = -12.5, 203.25, 1.35, 300, 0.8, 0.15
db.stones, db.trinkets = "never", "instance"
db.visibility, db.theme, db.auraMode, db.glowColor, db.glowSize, db.finisherAt = "target", "blood", "model", "cyan", 1.7, 4
db.capThreshold = 0.8
db.modules.util = true
for key, size in pairs(db.sizes) do db.sizes[key] = size + 3 end
db.customBuffs, db.customSpells, db.customItems = "20572, 26297", "20549", "8529,5634"
db.rowLayout.util = { mode = "column", x = -239, y = 331, perLine = 2 }
db.rowLayout.items = { mode = "row", x = -207, y = 41.5, perLine = 0 }
db.builds = {
    combatVenom = { spells = { feint = false, distract = true, thistleTea = false }, tiles = { garrote = false },
        place = { kick = { row = "main", order = 3 }, blind = { row = "free", x = 200, y = -40, size = 40 },
            ["tile:snd"] = { order = 2 }, ["opener:sprint"] = { order = 1 }, custom20549 = { row = "util", order = 9 } } },
    subDeathMark = { spells = { vanish = false }, tiles = {}, place = {} },
}
db.language = "frFR"
local wanted, text = picture(), ns.ExportSettings()
print("       text of " .. #text .. " letters")
ns.ResetSettings()
check("reset in between", picture() == fresh)
check("everything comes back", ns.ImportSettings(text) == true and picture() == wanted)
if picture() ~= wanted then
    local a, b = {}, {}
    for line in (wanted .. "\n"):gmatch("(.-)\n") do a[line] = true end
    for line in (picture() .. "\n"):gmatch("(.-)\n") do b[line] = true end
    for line in pairs(a) do if not b[line] then print("       lost  " .. line) end end
    for line in pairs(b) do if not a[line] then print("       extra " .. line) end end
end
check("not the language nor the lock of the other character", ns.db.language == "auto" and ns.db.locked == true)
check("the same table is kept (the game saves that one)", ns.db == SurinCharDB)
check("the same settings give the same text", ns.ExportSettings() == text)
check("spaces and line breaks picked up by a copy do not matter",
    ns.ImportSettings("  " .. text:sub(1, 40) .. "\n" .. text:sub(41) .. " \r\n") == true and picture() == wanted)
ns.RequestRebuild() M.advance(0.3)
check("the HUD takes them", ns.modules.util.detached == true and ns.modules.util.vertical == true)

-- Back to the settings of before
ns.ResetSettings()
ns.db.scale = 0.9
local mine = picture()
ns.ImportSettings(text)
check("the settings of before are remembered", type(ns.db.previous) == "string")
check("and come back", ns.ImportSettings(ns.db.previous) == true and picture() == mine)

-- Damaged texts: refused, nothing changes ---------------------------------------------
local function refused(label, bad, key)
    local before = picture()
    local ok, why = ns.ImportSettings(bad)
    check(label, ok == false and why == key and picture() == before, tostring(ok) .. " " .. tostring(why))
end
refused("nothing", "", "SHARE_BAD")
refused("no text at all", nil, "SHARE_BAD")
refused("something else", "Hello, here is my HUD", "SHARE_BAD")
refused("another addon's text", "!WA:2!nR1xVTTrq0FiPOO", "SHARE_BAD")
refused("cut short", text:sub(1, #text - 8), "SHARE_CUT")
refused("one letter changed", (text:gsub("^(Surin1:%x+:.....).", function(s) return s .. (text:sub(#s + 1, #s + 1) == "A" and "B" or "A") end)), "SHARE_CUT")
refused("from a newer version", (text:gsub("^Surin1", "Surin2")), "SHARE_NEWER")
refused("endless", "Surin1:000000:" .. ("A"):rep(70000), "SHARE_BAD")
math.randomseed(5)
local crashed = 0
for _ = 1, 400 do
    local bytes = {}
    for i = 1, math.random(0, 80) do bytes[i] = string.char(math.random(1, 255)) end
    if not pcall(ns.ImportSettings, "Surin1:" .. table.concat(bytes)) then crashed = crashed + 1 end
end
check("400 random texts: never an error", crashed == 0, crashed)

-- Well-formed texts with bad contents: made here with the addon's own rules ------------
local DIGITS = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
local function craft(body)
    local bits, out, sum = {}, {}, 7
    for i = 1, #body do sum = (sum * 31 + body:byte(i)) % 16777213 end
    for i = 1, #body do for k = 7, 0, -1 do bits[#bits + 1] = math.floor(body:byte(i) / 2 ^ k) % 2 end end
    while #bits % 6 ~= 0 do bits[#bits + 1] = 0 end
    for i = 1, #bits, 6 do
        local n = 0
        for k = 0, 5 do n = n * 2 + bits[i + k] end
        out[#out + 1] = DIGITS:sub(n + 1, n + 1)
    end
    while #out % 4 ~= 0 do out[#out + 1] = "=" end
    return ("Surin1:%06x:"):format(sum) .. table.concat(out)
end
local function import(body) ns.ResetSettings() return ns.ImportSettings(craft(body)) end
check("a text made by hand is read", import("scale=n1.5") == true and ns.db.scale == 1.5)
import("scale=n99;width=n-5;sizes/main=n100000;glowSize=n0;x=n999999;finisherAt=n77")
check("numbers are kept within reason", ns.db.scale == 2.5 and ns.db.width == 160 and ns.db.sizes.main == 72
    and ns.db.glowSize == 0.5 and ns.db.x == 5000 and ns.db.finisherAt == 5)
import("scale=b1;modules/main=n3;theme=n1;visibility=sever;theme=snope;glowColor=s|cffff0000;auraMode=s")
check("wrong kinds and unknown choices are ignored", picture() == fresh)
import("language=sfrFR;locked=b0;previous=sboo;welcomed=b0;trinketsMoved=b0;nothing=b1;modules/hack=b1;builds=b1;sizes=n3")
check("what is not a setting is ignored", picture() == fresh and ns.db.language == "auto" and ns.db.locked == true and ns.db.nothing == nil
    and ns.db.modules.hack == nil and type(ns.db.builds) == "table" and type(ns.db.sizes) == "table")
import("customSpells=s20572|Hspell:1|h, os.exit() 99;customBuffs=s" .. ("1"):rep(900))
check("lists of numbers hold only numbers", ns.db.customSpells:match("^[%d,%s]*$") ~= nil and #ns.db.customBuffs <= 200, ns.db.customSpells)
import("builds/nobuild/spells/kick=b0;builds/combatVenom/evil/kick=b0;builds/combatVenom/place/kick/row=smoon;builds/combatVenom/place/kick/fn=n1;"
    .. "builds/combatVenom/place/blind/row=sfree;rowLayout/util/x=n10;rowLayout/moon/mode=srow;rowLayout/util/mode=sdiagonal")
check("places that lead nowhere are ignored", ns.db.builds.nobuild == nil and ns.db.rowLayout.moon == nil and ns.db.rowLayout.util.mode == "stack"
    and ns.db.rowLayout.util.x == nil and (ns.db.builds.combatVenom == nil or next(ns.db.builds.combatVenom.place) == nil))
ns.RequestRebuild() M.advance(1)
check("the HUD still stands", ns.modules.main.frame:IsShown() and #ns.Edit.RowItems("util") > 5)

-- The page of the window --------------------------------------------------------------------
ns.ResetSettings() ns.db.welcomed = true
SlashCmdList["SURIN"]("share")
M.advance(0.1)
local function visible(f)
    while f and f ~= UIParent do if not f.__shown then return false end f = f.__parent end
    return true
end
local function textOf(frame)
    for _, f in ipairs(M.frames) do if f.__parent == frame and f.__kind == "FontString" and f.__text and f.__text ~= "" then return f.__text end end
end
local function press(key)
    for _, f in ipairs(M.frames) do
        if f.__kind == "Button" and visible(f) and textOf(f) == ns.L[key] then M.click(f) M.advance(0.1) return true end
    end
    check("button " .. key, false)
end
local function says(key)
    for _, f in ipairs(M.frames) do if f.__kind == "FontString" and f.__text == ns.L[key] and visible(f) then return true end end
    return false
end
local boxes = {}
for _, f in ipairs(M.frames) do
    if f.__kind == "EditBox" and visible(f) then boxes[#boxes + 1] = f end
end
check("/surin share opens the page with its two boxes", #boxes == 2)
local give, take = boxes[1], boxes[2]
check("my settings are there to copy", give:GetText() == ns.ExportSettings())
give.__text = "typed by mistake"
give.__scripts.OnTextChanged(give, true)
check("they cannot be changed by mistake", give:GetText() == ns.ExportSettings())
take:SetText("rubbish")
press("SHARE_USE")
check("one click asks first", not says("SHARE_BAD"))
press("CONFIRM")
check("a wrong text is explained", says("SHARE_BAD") and ns.db.scale == 1)
take:SetText(text)
press("SHARE_USE") press("CONFIRM")
check("a good one is used, and the HUD follows", says("SHARE_DONE") and ns.db.scale == 1.35 and take:GetText() == ""
    and ns.modules.util.detached == true)
check("my box follows too", give:GetText() == text)
press("SHARE_UNDO")
check("one click to go back", says("SHARE_BACK") and ns.db.scale == 1 and ns.modules.util.detached == false)
press("SHARE_CLOSE")
check("back to the advanced page", says("TOOLS"))

local n = 0
for tag, err in pairs(ns.errors) do n = n + 1 print("  ERROR " .. tag .. ": " .. err) end
for _, msg in ipairs(M.swallowed) do print("  SWALLOWED " .. msg) n = n + 1 end
local um = {}
for name in pairs(M.unknownMethods) do um[#um + 1] = name end
if #um > 0 then print("  methods absent from the client API: " .. table.concat(um, ", ")) n = n + 1 end
print((fails + n) == 0 and "share: all checks passed" or ("share: FAILED " .. (fails + n)))
os.exit((fails + n) == 0 and 0 or 1)
