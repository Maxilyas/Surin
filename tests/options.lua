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
local function pressPart(key)
    if key == "pvp" then return press(find(function(f) return rawget(f, "opens") == key end), "button " .. key) end
    press(part(key), "part " .. key)
end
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
UIParent:Hide()                              -- the cinematic of a new character
M.advance(20)
check("nothing opens during the cinematic", SurinOptions == nil)
UIParent:Show()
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
for key in pairs(ns.defaults.modules) do all = all and (key == "pvp" or ns.db.modules[key]) end
check("complete: everything is on", all)
check("but not the PvP block, a choice apart", ns.db.modules.pvp == false)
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
for _, key in ipairs({ "castbar", "buffs", "tiles", "combo", "energy", "swing", "main", "util", "items", "poisons", "trinket", "pvp" }) do
    pressPart(key)
    check("part " .. key .. " opens its settings", byText ~= nil and part(key).mark:IsShown() and (function()
        for _, f in ipairs(M.frames) do
            if f.__kind == "FontString" and f.__text == ns.L["DESC_" .. key] and visible(f) then return true end
        end
    end)())
end
-- The trinket to change: a part of its own, wherever it is, even with no trinket at all
local function spot(key) return M.rect(part(key)) end
local function choose(mode) press(find(function(f) return rawget(f, "mode") == mode end), mode) end
local function below(a, b) local _, ay = spot(a) local _, by = spot(b) return ay < by end
pressPart("poisons")
check("poison and stone: the trinket is not part of it", part("poisons").mark:IsShown() and not part("trinket").mark:IsShown())
pressPart("trinket")
check("the trinket: framed alone", part("trinket").mark:IsShown() and not part("poisons").mark:IsShown())
check("under the poisons to begin with", below("trinket", "poisons"))
choose("first")
check("before the poison, in one click", below("poisons", "trinket") and ns.ReminderOrder()[1] == "trinket")
choose("free")
local tx = spot("trinket")
check("on its own, on the other side", tx > spot("energy") and ns.ReminderPlace("trinket") ~= nil)
pressPart("poisons") pressPart("trinket")
check("and clicked there too", part("trinket").mark:IsShown() and part("trinket"):IsMouseEnabled() ~= nil and part("trinket").__w > 10)
choose("last")
check("back under the stone", below("trinket", "poisons") and ns.ReminderPlace("trinket") == nil)
ns.ResetPlaces() ns.RequestRebuild() M.advance(0.1)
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
local function perLine(sign)                 -- the zoom has a "+" and a "-" too, with a tooltip
    press(find(function(f) return textOf(f) == sign and rawget(f, "tip") == nil and rawget(f, "Refresh") ~= nil end), sign)
end
perLine("+") perLine("+") perLine("+") perLine("-")
check("icons per column", ns.RowLayout("util").perLine == 2)
press(find(function(f) return rawget(f, "mode") == "stack" end), "stack card")
check("row back in the HUD", not ns.modules.util.detached)
ns.RowLayout("util").perLine = 0

-- Icons taken out, icons added ---------------------------------------------------------
local spells = function() return ns.BuildDB().spells end
local function add(rowName, itemID)          -- "+", the icon, "Done"
    M.advance(0.3)                           -- not a double click
    press(find(function(f) return rawget(f, "adds") == rowName end), "+ of " .. rowName)
    press(find(function(f) return rawget(f, "action") and f.entry and f.entry.itemID == itemID end), itemID .. " behind the +")
    press(find(function(f) return rawget(f, "closes") end), "done")
    M.advance(0.3)
end
local before = keys("util")
check("only what is on the HUD", cell("util", "distract") == nil and count("util") == 8, count("util"))
press(cell("util", "feint"), "feint")
check("icon taken out with one click", spells().feint == false and not onHud("util", "feint") and drawn("util", "feint") == nil)
check("and gone from the page", cell("util", "feint") == nil)
add("util", "feint")
check("added again: automatic, at its place", spells().feint == nil and keys("util") == before, keys("util"))
add("util", "distract")
check("an icon that is off by default can be added", spells().distract == true and onHud("util", "distract"))
pressText("ICONS_AUTO")
check("back to the automatic choice", spells().distract == nil and not onHud("util", "distract") and byText(ns.L.ICONS_AUTO) == nil)
check("the openers are listed with the utilities", cell("opener", "garrote") ~= nil)
pressPart("tiles")
press(cell("tiles", "tile:garrote"), "garrote tile")
check("effect taken out", ns.BuildDB().tiles.garrote == false and not onHud("tiles", "garrote"))
add("tiles", "tile:garrote")
check("and added again", ns.BuildDB().tiles.garrote == nil and onHud("tiles", "garrote"))

-- Thistle Tea: listed even when none is carried
pressPart("items")
check("Thistle Tea is listed without carrying any", cell("items", "thistleTea") ~= nil and not onHud("items", "thistleTea"))
press(cell("items", "thistleTea"), "thistle tea")
check("and can be taken out in advance", spells().thistleTea == false)
M.bags[7676] = 3
M.fire("BAG_UPDATE_DELAYED") M.advance(1)
check("Thistle Tea taken out stays out", not onHud("items", "thistleTea"))
add("items", "thistleTea")
check("added again, it is on the HUD", onHud("items", "thistleTea"), keys("items"))
check("with a cooldown of its own", ns.items.thistleTea.group == "thistleTea")

-- An extra spell can be taken out without losing its number
ns.db.customSpells = "5019"
ns.RequestRebuild() M.advance(0.1)
pressPart("util")
check("extra spell on the HUD", onHud("util", "custom5019"))
press(cell("util", "custom5019"), "extra spell")
check("extra spell taken out", not onHud("util", "custom5019") and ns.db.customSpells == "5019")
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

-- Moving with the mouse closes the window, "Done" brings it back
pressPart("util")
pressText("MOVE_MOUSE")
check("the window leaves room to move the HUD", not SurinOptions:IsShown() and ns.db.locked == false)
local done
for _, f in ipairs(M.frames) do
    if f.__kind == "Button" and textOf(f) == ns.L.EDIT_DONE and visible(f) then done = f end
end
press(done, "done")
check("Done brings the window back, on the same part", SurinOptions:IsShown() and ns.db.locked and part("util").mark:IsShown())
pressText("MOVE_MOUSE")
SlashCmdList["SURIN"]("lock") M.advance(0.1)
check("so does /surin lock", SurinOptions:IsShown())
SlashCmdList["SURIN"]("")
SlashCmdList["SURIN"]("unlock") SlashCmdList["SURIN"]("lock") M.advance(0.1)
check("unlocked without the window: it stays closed", not SurinOptions:IsShown())
SlashCmdList["SURIN"]("") M.advance(0.1)

-- Zoom of the preview
local function zoomButton(tip) return find(function(f) return rawget(f, "tip") == tip end) end
local function middle(key)                   -- of a part, from the middle of the drawing
    local p, frame = part(key), part(key).__parent
    local at, anchor = p.__points[1], frame.__points[1]
    return (at[4] + p.__w / 2 + anchor[4]) * frame.__scale, (at[5] - p.__h / 2 + anchor[5]) * frame.__scale
end
pressPart("swing")
local whole = part("swing").__parent.__scale
check("at first everything is drawn: no way further", zoomButton("ZOOM_OUT") == nil)
press(zoomButton("ZOOM_IN"), "closer") press(zoomButton("ZOOM_IN"), "closer")
check("two steps closer", math.abs(part("swing").__parent.__scale / whole - 2) < 0.001, part("swing").__parent.__scale / whole)
local mx, my = middle("swing")
check("on the chosen part", math.abs(mx) < 60 and math.abs(my) < 1, mx .. " " .. my)
pressPart("tiles")
mx, my = middle("tiles")
check("the zoom follows the part chosen next", math.abs(mx) < 60 and math.abs(my) < 120, mx .. " " .. my)
press(zoomButton("ZOOM_IN"), "closer") press(zoomButton("ZOOM_IN"), "closer")
check("not closer than three times", zoomButton("ZOOM_IN") == nil)
for _ = 1, 6 do local f = zoomButton("ZOOM_OUT") if f then press(f, "further") end end
check("and back to the whole HUD", part("tiles").__parent.__scale == whole and zoomButton("ZOOM_OUT") == nil)

-- The wheel zooms where the cursor is: what is under it does not move
local drawing = part("energy").__parent.__parent.__parent
local function wheel(delta) drawing.__scripts.OnMouseWheel(drawing, delta) M.advance(0.1) end
local cx, cy = drawing:GetCenter()
for _, key in ipairs({ "combo", "util", "castbar", "items" }) do
    local bx, by = middle(key)
    M.cursor.x, M.cursor.y = cx + bx, cy + by
    local off = 0
    for _, delta in ipairs({ 1, 1, 1, -1, 1 }) do
        wheel(delta)
        local ax, ay = middle(key)
        off = math.max(off, math.abs(ax - bx), math.abs(ay - by))
    end
    check("wheel on " .. key .. ": it stays under the cursor", off < 0.01, off)
    local before = part(key).__parent.__points[1][5]
    pressPart(key)
    check("choosing " .. key .. " does not move the view", part(key).__parent.__points[1][5] == before)
    for _ = 1, 6 do wheel(-1) end
    local ax, ay = middle(key)
    check("wheel back: the whole HUD again", part(key).__parent.__scale == whole and math.abs(ax - bx) < 0.01 and math.abs(ay - by) < 0.01)
end
M.cursor.x, M.cursor.y = 0, 0

-- Rows placed far from the HUD: seen in game, two of them were drawn on top
-- of each other and the HUD was pushed aside.
local function spot(p)                       -- place and size in the drawing
    local at = p.__points[1]
    return { x = at[4], y = at[5], w = p.__w, h = p.__h }
end
local function cover(a, b)
    return a.x < b.x + b.w and b.x < a.x + a.w and a.y > b.y - b.h and b.y > a.y - a.h
end
local function note()
    for _, f in ipairs(M.frames) do
        if f.__kind == "FontString" and f.__text == ns.L.PREVIEW_SHORT then return f.__shown end
    end
end
local function separate(util, items)
    ns.db.rowLayout.util = { mode = "row", perLine = 2, x = util[1], y = util[2] }
    ns.db.rowLayout.items = { mode = "row", x = items[1], y = items[2] }
    ns.RequestRebuild() M.advance(0.1)
    return spot(part("util")), spot(part("items")), spot(part("energy")), part("util").__parent.__scale
end
local u, i, hud, scale = separate({ -240, 350 }, { -208, 50 })
check("far rows do not cover each other", not cover(u, i) and not cover(u, hud) and not cover(i, hud))
check("they keep their side: utilities up on the left, items below them", u.x < hud.x and u.y - u.h >= i.y and i.x < hud.x and i.y > hud.y)
check("the HUD stays readable", scale >= 1, scale)

-- The focus and the reminders at the same place, as a player did: never drawn together.
do
    local before = ns.db.rowLayout
    ns.db.rowLayout = { pvp = { mode = "column", x = -128, y = 427 }, poisons = { mode = "row", x = -85, y = 427 }, castbar = { mode = "stack" } }
    ns.db.modules.pvp = true
    local function state(value) press(find(function(f) return rawget(f, "value") == value end), value) M.advance(0.1) end
    local function there(key)
        local p = part(key)
        if key ~= "poisons" then return p ~= nil end
        for _, one in ipairs(p and p.icons or {}) do if visible(one) then return true end end
        return false
    end
    pressPart("energy") ns.RequestRebuild() M.advance(0.1)
    state("combat")
    check("in combat: the focus, not the reminders", there("pvp") and not there("poisons"))
    state("rest")
    check("at rest: the reminders, not the focus", there("poisons") and not there("pvp"))
    pressPart("pvp")
    check("its page open: the focus all the same", there("pvp") and not there("poisons"))
    pressPart("energy")
    ns.db.rowLayout.poisons.x = 300 ns.RequestRebuild() M.advance(0.1)
    check("away from each other: both", there("poisons") and there("pvp"))
    -- The list under the drawing: every part, whatever covers it
    ns.db.rowLayout.poisons.x = -85 ns.RequestRebuild() M.advance(0.1)
    state("combat")
    local function chip(key) return find(function(f) return rawget(f, "opens") == key end) end
    press(chip("poisons"), "chip poisons")
    check("the list opens the covered one, at rest", there("poisons") and not there("pvp") and visible(byText(ns.L.DESC_poisons) or part("poisons")))
    press(chip("energy"), "chip energy")
    check("then the drawing is back in the fight", there("pvp") and not there("poisons"))
    -- The target's cast, moved from its page
    pressPart("castbar")
    choose("column")
    local x, y = ns.BlockPlace("castbar")
    check("on its own: it starts from where it is", x ~= nil and math.abs(x + ns.db.width / 2 - 14) <= 1 and math.abs(y - 17) <= 1, tostring(x) .. " " .. tostring(y))
    choose("stack")
    check("and back above the HUD", ns.BlockPlace("castbar") == nil)
    ns.db.rowLayout, ns.db.modules.pvp = before, false
    ns.RequestRebuild() state("combat")
end
check("the HUD stays in the middle of the drawing", math.abs((middle("energy"))) < 0.01, (middle("energy")))
check("the window says that distances are shortened", note() == true)
check("one above the other, they share the same edge", u.x == i.x, u.x .. " " .. i.x)
pressPart("energy")
local function halo(itemID) local icon = drawn("main", itemID) or drawn("util", itemID) return icon.haloFrame ~= nil and icon.haloFrame:IsShown() end
check("energy chosen: its alert, not the others", part("energy").capFrame:IsShown() and not halo("shank") and not halo("kick"))
pressPart("main")
check("rotation chosen: Shank, not the energy", halo("shank") and not part("energy").capFrame:IsShown())
pressPart("castbar")
check("target's cast chosen: Kick", halo("kick") and not halo("shank"))
press(find(function(f) return rawget(f, "value") == "look" end), "appearance")
check("Appearance shows all of them", halo("kick") and halo("shank") and part("energy").capFrame:IsShown())
press(find(function(f) return rawget(f, "value") == "hud" end), "my HUD")
u, i, hud = separate({ 124, 0 }, { 124, -130 })
check("near rows are drawn exactly in place", u.x == 124 and u.y == 0 and i.x == 124 and i.y == -130 and not note())
math.randomseed(7)
local covered, smallest = 0, 9
for _ = 1, 400 do
    local a, b = { math.random(-700, 650), math.random(-350, 450) }, { math.random(-700, 650), math.random(-350, 450) }
    local du, di, _, s = separate(a, b)
    local real = cover({ x = a[1], y = a[2], w = du.w, h = du.h }, { x = b[1], y = b[2], w = di.w, h = di.h })
    if cover(du, di) and not real then covered = covered + 1 end
    for _, key in ipairs({ "energy", "tiles", "main" }) do
        local own = spot(part(key))
        if cover(du, own) and not cover({ x = a[1], y = a[2], w = du.w, h = du.h }, own) then covered = covered + 1 end
        if cover(di, own) and not cover({ x = b[1], y = b[2], w = di.w, h = di.h }, own) then covered = covered + 1 end
    end
    smallest = math.min(smallest, s)
end
check("400 layouts: nothing covered that is apart on screen", covered == 0, covered)
check("400 layouts: never drawn too small", smallest >= 0.6, smallest)
ns.db.rowLayout.util, ns.db.rowLayout.items = { mode = "stack" }, { mode = "stack" }
ns.RequestRebuild() M.advance(0.1)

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

-- Alerts are only offered for spells the player has
pressPart("main")
local function offers(key)
    for _, f in ipairs(M.frames) do if f.__kind == "FontString" and f.__text == ns.L[key] and visible(f) then return true end end
    return false
end
check("no Riposte alert without Riposte, nor one for cooldowns never learnt", offers("CARD_shank") and not offers("CARD_riposte") and not offers("CARD_forgotten"))
for _, id in ipairs({ 14251, 13877, 14177, 399956 }) do M.player.known[id] = true end
M.fire("SPELLS_CHANGED") M.advance(1)
check("both once the spells are known", offers("CARD_riposte") and offers("CARD_forgotten"))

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
            if f.__kind == "Button" and f.__scripts.OnClick and not rawget(f, "mark") and not rawget(f, "opens") and rawget(f, "value") ~= "hud"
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
                f.__text = "5019"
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
        for _, key in ipairs({ "castbar", "buffs", "tiles", "combo", "energy", "swing", "main", "util", "items", "poisons", "trinket", "pvp" }) do
            pressPart(key)
            touchAll()
        end
    else
        touchAll()
    end
end
local missing = {}
local OUTSIDE = { x = true, y = true, capThreshold = true, }      -- mouse edit mode; never had a control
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
