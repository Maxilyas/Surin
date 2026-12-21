-- Options window: welcome page, preview, every setting within reach, icons
-- shown or hidden, icons sorted in two clicks.
TESTDIR = arg[1]
local ADDONDIR = arg[2]
dofile(TESTDIR .. "/mock.lua")
local M = MOCK
for _, id in ipairs({ 11294, 25300, 31016, 6774, 11275, 11290, 1833, 8643, 1769, 11286, 11305, 5277, 1857, 1787, 2094, 25302,
    11198, 11269, 11297, 1725, 1329549, 438040, 16511, 14278, 14183, 14185, 1325758 }) do M.player.known[id] = true end
M.player.talents = { [1316709] = 1, [16511] = 1, [14278] = 1, [14183] = 1, [14185] = 1 }
M.player.equipped = { [13] = false, [14] = false }
M.items = { [13446] = { name = "Major Healing Potion", spell = 9002 }, [7676] = { name = "Thistle Tea", spell = 9512 } }
M.bags = { [13446] = 5 }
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

-- Finding things in the window ---------------------------------------------------
local function visible(f)
    while f and f ~= UIParent do
        if not f.__shown then return false end
        f = f.__parent
    end
    return true
end
local function inside(f, frame)
    while f do
        if f == frame then return true end
        f = f.__parent
    end
    return false
end
local function textOf(frame)
    for _, f in ipairs(M.frames) do
        if f.__parent == frame and f.__kind == "FontString" and f.__text and f.__text ~= "" and f.__shown then return f.__text end
    end
end
local function find(test)
    for _, f in ipairs(M.frames) do
        if f.__kind == "Button" and inside(f, SurinOptions) and visible(f) and test(f) then return f end
    end
end
local function press(f, label)
    if not f then check("found: " .. label, false) return end
    M.click(f)
    M.advance(0.1)
end
local function byText(text) return find(function(f) return textOf(f) == text end) end
local function pressText(key) press(byText(ns.L[key]), key) end
local function part(key) return find(function(f) return rawget(f, "key") == key and rawget(f, "mark") ~= nil end) end
local function pressPart(key) press(part(key), "part " .. key) end
local function cell(rowName, itemID)
    return find(function(f)
        if rawget(f, "rowName") ~= rowName then return false end
        local entry = rawget(f, "entry")
        if itemID == "+" then return entry == nil end
        return entry ~= nil and entry.itemID == itemID
    end)
end
local function count(rowName)
    local n = 0
    for _, f in ipairs(M.frames) do
        if f.__kind == "Button" and rawget(f, "rowName") == rowName and rawget(f, "entry") and visible(f) then n = n + 1 end
    end
    return n
end
local function drawn(partKey, itemID)       -- an icon of the preview
    local p = part(partKey)
    for _, icon in ipairs(p and p.icons or {}) do
        if icon.__shown and icon.item and icon.item.itemID == itemID then return icon end
    end
end
local function keys(rowName)
    local out = {}
    for _, i in ipairs(ns.Edit.RowItems(rowName)) do out[#out + 1] = i.key end
    return table.concat(out, " ")
end
local function onHud(rowName, key) return (" " .. keys(rowName) .. " "):find(" " .. key .. " ", 1, true) ~= nil end

-- Welcome page ---------------------------------------------------------------------
M.fire("PLAYER_LOGIN")
M.advance(1)
check("nothing opens right at login", SurinOptions == nil)
M.advance(5)
check("welcome page opens by itself for a new character", SurinOptions ~= nil and SurinOptions:IsShown()
    and byText(ns.L.MODEL_essential) ~= nil)
ns.db.scale = 1.25
press(find(function(f) return rawget(f, "model") == "essential" end), "essential model")
local on = {}
for key, value in pairs(ns.db.modules) do if value then on[#on + 1] = key end end
table.sort(on)
check("essential: only energy, points and effects", table.concat(on, " ") == "combo energy tiles", table.concat(on, " "))
check("a model leaves the other settings alone", ns.db.scale == 1.25)
check("the HUD follows the model", not ns.modules.main.frame:IsShown() and ns.modules.energy.frame:IsShown())
press(find(function(f) return rawget(f, "model") == "balanced" end), "balanced model")
check("balanced: the rotation is back, not the utilities", ns.db.modules.main and not ns.db.modules.util)
press(find(function(f) return rawget(f, "model") == "full" end), "full model")
local all = true
for key in pairs(ns.defaults.modules) do all = all and ns.db.modules[key] end
check("complete: everything is on", all)
pressText("WELCOME_GO")
check("closed by its button", not SurinOptions:IsShown())
M.advance(10)
check("the welcome page does not come back", not SurinOptions:IsShown())
SlashCmdList["SURIN"]("")
M.advance(0.1)
check("/surin then opens the settings", SurinOptions:IsShown() and part("main") ~= nil)
SlashCmdList["SURIN"]("")
check("/surin again closes them", not SurinOptions:IsShown())
SlashCmdList["SURIN"]("")
M.advance(0.1)

-- Preview ----------------------------------------------------------------------------
for _, key in ipairs({ "castbar", "buffs", "tiles", "combo", "energy", "swing", "main", "util", "items", "poisons" }) do
    pressPart(key)
    check("part " .. key .. " opens its settings", byText ~= nil and part(key).mark:IsShown() and (function()
        for _, f in ipairs(M.frames) do
            if f.__kind == "FontString" and f.__text == ns.L["DESC_" .. key] and visible(f) then return true end
        end
    end)())
end
check("the preview holds the icons of the HUD", drawn("main", "shank") ~= nil and drawn("util", "kick") ~= nil
    and drawn("tiles", "tile:snd") ~= nil and drawn("items", "healingPotion") ~= nil)
check("openers are not drawn out of stealth", drawn("util", "garrote") == nil)
press(find(function(f) return rawget(f, "value") == "stealth" end), "stealth state")
check("openers are drawn while stealthed", drawn("util", "garrote") ~= nil and drawn("util", "kick") == nil)
press(find(function(f) return rawget(f, "value") == "combat" end), "combat state")

-- A part switched off stays in the preview, faded, and leaves the HUD
pressPart("util")
local function switch()
    return find(function(f) return f.__w == 44 and f.__h == 24 end)
end
press(switch(), "switch")
check("part switched off", ns.db.modules.util == false and not ns.modules.util.frame:IsShown())
check("still in the preview, faded", part("util") ~= nil and part("util").__alpha < 0.5 and drawn("util", "kick") ~= nil)
press(switch(), "switch")
check("part switched back on", ns.db.modules.util == true and ns.modules.util.frame:IsShown() and part("util").__alpha == 1)

-- Place, icons per line
press(find(function(f) return rawget(f, "mode") == "column" end), "column card")
check("row placed as a column", ns.RowLayout("util").mode == "column" and ns.modules.util.detached)
press(byText("+"), "plus") press(byText("+"), "plus") press(byText("+"), "plus") press(byText("-"), "minus")
check("icons per column", ns.RowLayout("util").perLine == 2 and byText("+") ~= nil)
press(find(function(f) return rawget(f, "mode") == "stack" end), "stack card")
check("row back in the HUD", not ns.modules.util.detached)
ns.RowLayout("util").perLine = 0

-- Icons shown or hidden ----------------------------------------------------------------
local spells = function() return ns.BuildDB().spells end
press(cell("util", "feint"), "feint")
check("icon hidden with one click", spells().feint == false and not onHud("util", "feint") and drawn("util", "feint") == nil)
check("a hidden icon stays in the list", cell("util", "feint") ~= nil)
press(cell("util", "feint"), "feint")
check("a second click goes back to automatic", spells().feint == nil and onHud("util", "feint"))
press(cell("util", "distract"), "distract")
check("an icon hidden by default can be shown", spells().distract == true and onHud("util", "distract"))
pressText("ICONS_AUTO")
check("back to the automatic choice", spells().distract == nil and not onHud("util", "distract") and byText(ns.L.ICONS_AUTO) == nil)
check("the openers are listed with the utilities", cell("opener", "garrote") ~= nil)
pressPart("tiles")
press(cell("tiles", "tile:garrote"), "garrote tile")
check("effect hidden", ns.BuildDB().tiles.garrote == false and not onHud("tiles", "garrote"))
press(cell("tiles", "tile:garrote"), "garrote tile")

-- Thistle Tea: listed even when none is carried
pressPart("items")
check("Thistle Tea is listed without carrying any", cell("items", "thistleTea") ~= nil and not onHud("items", "thistleTea"))
press(cell("items", "thistleTea"), "thistle tea")
check("and can be hidden in advance", spells().thistleTea == false)
M.bags[7676] = 3
M.fire("BAG_UPDATE_DELAYED") M.advance(1)
check("hidden Thistle Tea stays hidden", not onHud("items", "thistleTea"))
press(cell("items", "thistleTea"), "thistle tea")
check("shown again, it is on the HUD", onHud("items", "thistleTea"), keys("items"))
check("with a cooldown of its own", ns.items.thistleTea.group == "thistleTea")

-- An extra spell can be hidden without losing its number
ns.db.customSpells = "20572"
ns.RequestRebuild() M.advance(0.1)
pressPart("util")
check("extra spell on the HUD", onHud("util", "custom20572"))
press(cell("util", "custom20572"), "extra spell")
check("extra spell hidden", not onHud("util", "custom20572") and ns.db.customSpells == "20572")
ns.db.customSpells = ""
ns.BuildDB().spells = {}
ns.RequestRebuild() M.advance(0.1)

-- Sorting: two clicks --------------------------------------------------------------------
SlashCmdList["SURIN"]("")
SlashCmdList["SURIN"]("layout")
M.advance(0.1)
check("/surin layout opens the sorting", byText(ns.L.ICONS_ORDER) ~= nil and count("util") == 8 and cell("util", "+") ~= nil, count("util"))
pressPart("main")
check("only the icons of the row, plus the end", count("main") == 6 and cell("main", "+") ~= nil, count("main"))

-- Kick, from the utilities to the front of Ghostly Strike, through the preview
press(drawn("util", "kick"), "kick in the preview")
press(cell("main", "ghostlyStrike"), "ghostly strike")
check("kick placed before ghostly strike", keys("main"):match("^shank kick ghostlyStrike") ~= nil, keys("main"))
check("the list follows", count("main") == 7)
press(cell("main", "vanish"), "vanish") press(cell("main", "shank"), "shank")
check("vanish first", keys("main"):match("^vanish shank kick") ~= nil, keys("main"))
press(cell("main", "preparation"), "preparation")
pressPart("util")
press(cell("util", "+"), "end of the utilities")
check("preparation at the end of utility", keys("util"):match("preparation$") ~= nil, keys("util"))
pressPart("main")
local wanted = { "deathMark", "shank", "ghostlyStrike", "kick", "premeditation", "vanish" }
for i = #wanted, 1, -1 do
    press(cell("main", wanted[i]), wanted[i])
    press(cell("main", wanted[i + 1] or "+"), wanted[i + 1] or "+")
end
check("an exact order can be built", keys("main") == table.concat(wanted, " "), keys("main"))
pressPart("tiles")
press(cell("tiles", "tile:deathMark"), "death mark") press(cell("tiles", "tile:snd"), "slice and dice")
check("death mark tile first", keys("tiles"):match("^deathMark snd") ~= nil, keys("tiles"))
press(cell("tiles", "tile:rupture"), "rupture") press(drawn("main", "shank"), "shank in the preview")
check("tile refused in a spell row", not onHud("main", "rupture") and onHud("tiles", "rupture"))
press(cell("tiles", "tile:rupture"), "rupture")
local before = keys("tiles")
press(cell("tiles", "tile:snd"), "snd") press(cell("tiles", "tile:snd"), "snd")
check("the same icon twice changes nothing", keys("tiles") == before)

-- A free icon: its own part, back into a row with two clicks, or all at once
ns.SetPlace("blind", { row = "free", x = 200, y = -40 })
ns.RequestRebuild() M.advance(0.1)
check("free icon drawn on its own", drawn("free", "blind") ~= nil and not onHud("util", "blind"))
press(drawn("free", "blind"), "blind") press(drawn("util", "kidneyShot"), "kidney shot")
check("free icon put back in front of kidney shot", keys("util"):find("blind kidneyShot") ~= nil and part("free") == nil, keys("util"))
ns.SetPlace("blind", { row = "free", x = 200, y = -40 })
ns.RequestRebuild() M.advance(0.1)
press(find(function(f) return rawget(f, "value") == "look" end), "appearance")
press(find(function(f) return rawget(f, "value") == "hud" end), "my HUD")
press(drawn("free", "blind"), "blind")
pressText("FREE_RESET")
check("all free icons back at once", onHud("util", "blind") and part("free") == nil and part("main").mark:IsShown())
check("places saved per build", SurinCharDB.builds.subDeathMark.place.kick.row == "main")

-- Tools: two clicks for what loses settings
press(find(function(f) return rawget(f, "value") == "more" end), "advanced")
pressText("RESET_LAYOUT")
check("one click does not reset", keys("main") == table.concat(wanted, " ") and byText(ns.L.CONFIRM) ~= nil)
M.advance(6)
check("the question goes away by itself", byText(ns.L.CONFIRM) == nil)
pressText("RESET_LAYOUT") pressText("CONFIRM")
check("two clicks give the default order back", keys("main"):match("^shank ghostlyStrike deathMark") ~= nil
    and keys("util"):match("^kick gouge") ~= nil, keys("main"))

-- Language: at once, without reloading
press(find(function(f) return rawget(f, "value") == "frFR" end), "French")
check("texts follow the language at once", byText("Choisir un modèle") ~= nil and byText("Choose a model") == nil)
press(find(function(f) return rawget(f, "value") == "auto" and textOf(f) == "Automatique" end), "automatic language")
ns.db.language = "auto" ns.ApplyLanguage() ns.Controls.Retext()

-- In combat: kept for the end of the fight, and said in the window
press(find(function(f) return rawget(f, "value") == "hud" end), "my HUD")
pressPart("swing")
M.setCombat(true) M.advance(0.2)
press(switch(), "switch in combat")
local said = false
for _, f in ipairs(M.frames) do
    if f.__kind == "FontString" and f.__text == ns.L.COMBAT_DEFER and visible(f) then said = true end
end
check("in combat: noted, not applied", ns.db.modules.swing == false and ns.modules.swing.frame:IsShown() and said)
M.setCombat(false) M.advance(0.3)
check("applied after the fight", not ns.modules.swing.frame:IsShown())

-- No setting lost: press everything, and see which settings can change ---------------------
local changed = {}
local function copy(t) local o = {} for k, v in pairs(t) do o[k] = type(v) == "table" and copy(v) or v end return o end
local function compare(path, a, b, reference)
    for k, v in pairs(reference) do
        if type(v) == "table" then compare(path .. k .. ".", type(a[k]) == "table" and a[k] or {}, type(b[k]) == "table" and b[k] or {}, v)
        elseif a[k] ~= b[k] then changed[path .. k] = true end
    end
end
local function touchAll()
    for index = 1, #M.frames do
        local f = M.frames[index]
        if inside(f, SurinOptions) and visible(f) then
            local before = copy(ns.db)
            if f.__kind == "Button" and f.__scripts.OnClick and not rawget(f, "mark") and rawget(f, "value") ~= "hud"
                and rawget(f, "value") ~= "look" and rawget(f, "value") ~= "more" then
                local text = textOf(f)
                if text ~= "X" and text ~= ns.L.MODELS_OPEN and text ~= ns.L.RESET and text ~= ns.L.RESET_POS then
                    for _ = 1, 2 do M.click(f) compare("", before, ns.db, ns.defaults) before = copy(ns.db) end
                end
            elseif f.__kind == "Slider" and f.__scripts.OnValueChanged then
                f.__scripts.OnValueChanged(f, f.__min)
                compare("", before, ns.db, ns.defaults)
                f.__scripts.OnValueChanged(f, f.__max)
            elseif f.__kind == "EditBox" then
                f.__text = "20572"
                f.__scripts.OnEnterPressed(f)
            end
            compare("", before, ns.db, ns.defaults)
            if not SurinOptions:IsShown() then SlashCmdList["SURIN"]("") end
        end
    end
    M.advance(0.1)
end
for _, page in ipairs({ "hud", "look", "more" }) do
    press(find(function(f) return rawget(f, "value") == page end), page)
    if page == "hud" then
        for _, key in ipairs({ "castbar", "buffs", "tiles", "combo", "energy", "swing", "main", "util", "items", "poisons" }) do
            pressPart(key)
            touchAll()
        end
    else
        touchAll()
    end
end
local missing = {}
local OUTSIDE = { x = true, y = true, capThreshold = true }      -- mouse edit mode; never had a control
local function every(path, t)
    for k, v in pairs(t) do
        if type(v) == "table" then every(path .. k .. ".", v)
        elseif not changed[path .. k] and not OUTSIDE[path .. k] then missing[#missing + 1] = path .. k end
    end
end
every("", ns.defaults)
table.sort(missing)
check("every setting can be changed in the window", #missing == 0, table.concat(missing, ", "))

-- Everything reset, with two clicks
press(find(function(f) return rawget(f, "value") == "more" end), "advanced")
pressText("RESET") pressText("CONFIRM")
check("everything reset", ns.db.scale == 1 and ns.db.modules.util == true and ns.db.customSpells == "" and next(ns.db.builds) ~= nil)
M.advance(8)
check("no welcome page after a reset", byText(ns.L.MODEL_essential) == nil)

-- A character that already used Surin never sees the welcome page by itself
SurinCharDB = { scale = 1.4 }
ns.LoadSettings()
check("known character: no welcome page", ns.db.welcomed == true and ns.db.scale == 1.4)

-- Both languages have the same texts
local language, texts = nil, { enUS = {}, frFR = {} }
for line in io.lines(ADDONDIR .. "/Locale.lua") do
    language = line:match("^local (%w+) = {") or language
    if texts[language] then for key in (" " .. line):gmatch("[%s,](%w+) = \"") do texts[language][key] = true end end
end
local odd = {}
for key in pairs(texts.enUS) do if not texts.frFR[key] then odd[#odd + 1] = key end end
for key in pairs(texts.frFR) do if not texts.enUS[key] then odd[#odd + 1] = key end end
check("same texts in both languages", #odd == 0 and next(texts.enUS) ~= nil, table.concat(odd, ", "))

local n = 0
for tag, err in pairs(ns.errors) do n = n + 1 print("  ERROR " .. tag .. ": " .. err) end
for _, msg in ipairs(M.swallowed) do print("  SWALLOWED " .. msg) n = n + 1 end
local um = {}
for name in pairs(M.unknownMethods) do um[#um + 1] = name end
if #um > 0 then print("  methods absent from the client API: " .. table.concat(um, ", ")) n = n + 1 end
print((fails + n) == 0 and "options: all checks passed" or ("options: FAILED " .. (fails + n)))
os.exit((fails + n) == 0 and 0 or 1)
