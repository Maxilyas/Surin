-- Draws the options window without the game: runs the addon on the mock
-- client, then writes every visible piece (place, colour, picture, text) as
-- JSON. render_options.py turns it into an image.
-- Usage: lua5.1 tests/tools/render_options.lua tests . <scene> > scene.json
-- The scene "film" is "Try the real HUD" from beginning to end, a line of JSON for
-- each twentieth of a second (publication/source/film.py makes an animation of it).
TESTDIR = arg[1]
local ADDONDIR, scene = arg[2], arg[3] or "hud"
dofile(TESTDIR .. "/mock.lua")
local M = MOCK
UIParent.__w, UIParent.__h = 1366, 768
M.locale = os.getenv("SURIN_LOCALE") or "frFR"
local film = scene:find("^film") ~= nil

-- Records what the mock leaves out ------------------------------------------
local impl = M.impl
local function letters(text) local _, n = tostring(text or ""):gsub("[^\128-\191]", "") return n end
local function widthOf(fs, text) return letters(text) * (fs.__size or 12) * 0.44 end
local newTexture, newString, setLevel = impl.CreateTexture, impl.CreateFontString, impl.SetFrameLevel
function impl:CreateTexture(_, layer, _, sub) local t = newTexture(self) t.__layer, t.__sub = layer, sub return t end
function impl:CreateFontString(_, layer) local t = newString(self) t.__layer = layer return t end
function impl:SetFrameLevel(l) setLevel(self, l) self.__levelSet = true end
function impl:GetFrameLevel()
    if self.__levelSet or not self.__parent then return self.__level end
    return self.__parent:GetFrameLevel() + 1
end
function impl:SetColorTexture(r, g, b, a) self.__color, self.__texture, self.__gradient = { r, g, b, a or 1 }, nil, nil end
function impl:SetVertexColor(r, g, b, a) self.__vertex = { r, g, b, a or 1 } end
function impl:SetTextColor(r, g, b, a) self.__textColor = { r, g, b, a or 1 } end
function impl:SetTexCoord(a, b, c, d) self.__coord = { a, b, c, d } end
function impl:SetDesaturated(on) self.__gray = on and true or false end
function impl:SetIgnoreParentAlpha(on) self.__ownAlpha = on end
function impl:SetBlendMode(m) self.__blend = m end
function impl:SetFont(_, size, flags) self.__size, self.__outline = size, flags ~= nil and flags ~= "" return true end
function impl:SetJustifyH(j) self.__justify = j end
function impl:SetWordWrap(on) self.__wrap = on and true or false end
function impl:SetScrollChild(child) self.__scrollChild = child child.__points = { { "TOPLEFT", self, "TOPLEFT", 0, 0 } } end
function impl:GetStringWidth() return widthOf(self, self.__text) end
function impl:GetStringHeight()
    local lines, width = 1, self.__w or 0
    if width > 0 and self.__wrap ~= false then
        local x = 0
        for word in tostring(self.__text or ""):gmatch("%S+") do
            local w = widthOf(self, word .. " ")
            if x > 0 and x + w > width + 3 then lines, x = lines + 1, 0 end
            x = x + w
        end
    end
    return lines * (self.__size or 12) * 1.22
end

function impl:SetReverse(on) self.__reverse = on end
function impl:SetHideCountdownNumbers(on) self.__noNumbers = on end

local function know(ids) for _, id in ipairs(ids) do M.player.known[id] = true end end
know({ 11294, 25300, 31016, 6774, 11275, 11290, 1833, 8643, 1769, 11286, 11305, 5277, 1857, 1787, 2094, 25302, 11198,
    11269, 11297, 1725, 1329549, 438040, 13877, 14177, 14251 })
M.player.talents = { [1329328] = 1, [13877] = 1, [14165] = 3, [14177] = 1, [1329284] = 5, [1310711] = 1, [13960] = 5, [14251] = 1 }
M.player.equipped = { [13] = 19024, [14] = false }
M.items = { [19024] = { name = "Bijou", spell = 9001 }, [13446] = { name = "Potion", spell = 9002 },
    [14530] = { name = "Bandage", spell = 9003 } }
M.bags = { [13446] = 5, [14530] = 12 }
M.items[18820] = { name = "Talisman", spell = 9004, trinket = true }
M.carried = { 18820 }
if scene == "welcome-new" then               -- a rogue who starts out
    M.player.known, M.player.talents, M.noTraits, M.player.level = {}, {}, true, 1
    M.bags, M.carried, M.player.equipped = {}, {}, { [13] = false, [14] = false }
    know({ 1752, 2098, 1784 })
end
local NAMES = { [6774] = "Débiter", [1329328] = "Venin", [11275] = "Rupture", [11290] = "Garrot", [1769] = "Coup de pied",
    [11286] = "Suriner", [8643] = "Aiguillon perfide", [2094] = "Cécité", [5277] = "Évasion", [11305] = "Sprint", [25302] = "Feinte",
    [438040] = "Rediriger", [1725] = "Distraction", [1787] = "Camouflage", [1329549] = "Shank", [14251] = "Riposte",
    [14177] = "Sang froid", [13877] = "Déluge de lames", [1857] = "Disparition", [11294] = "Attaque pernicieuse",
    [25300] = "Attaque sournoise", [31016] = "Éviscération", [11198] = "Exposer l'armure", [11269] = "Embuscade", [1833] = "Coup bas",
    [11297] = "Assommer", [133] = "Boule de feu", [25349] = "Poison mortel" }
local plainName = C_Spell.GetSpellName
if M.locale == "enUS" then
    NAMES = { [6774] = "Slice and Dice", [1329328] = "Venom", [11275] = "Rupture", [11290] = "Garrote", [1769] = "Kick", [11286] = "Gouge",
        [8643] = "Kidney Shot", [2094] = "Blind", [5277] = "Evasion", [11305] = "Sprint", [25302] = "Feint", [438040] = "Redirect", [1725] = "Distract",
        [1787] = "Stealth", [1329549] = "Shank", [14251] = "Riposte", [14177] = "Cold Blood", [13877] = "Blade Flurry", [1857] = "Vanish",
        [11294] = "Sinister Strike", [25300] = "Backstab", [31016] = "Eviscerate", [11198] = "Expose Armor", [11269] = "Ambush", [1833] = "Cheap Shot",
        [11297] = "Sap", [133] = "Fireball", [686] = "Shadow Bolt", [25349] = "Deadly Poison" }
    M.items[19024].name = "Trinket"
    M.tocVersion = io.open(ADDONDIR .. "/VERSION"):read("*l")
end
C_Spell.GetSpellName = function(id) return NAMES[id] or plainName(id) end
C_Spell.GetSpellTexture = function(id) return "spell:" .. id end
C_Item.GetItemIconByID = function(id) return "item:" .. id end
GetInventoryItemTexture = function() return "item:16" end
SetPortraitTexture = function(texture) texture:SetTexture("icon:portrait") end
if film then                      -- keys on the icons, and poisons to remind of
    for slot, id in pairs({ [1] = 1329549, [2] = 14251, [3] = 14177, [4] = 13877, [5] = 1857, [6] = 1769, [7] = 11286, [8] = 8643, [9] = 2094 }) do
        M.actions[slot] = { "spell", id }
        M.bindings["ACTIONBUTTON" .. slot] = ({ "E", "R", "C", "T", "G", "F", "1", "2", "3" })[slot]
    end
    M.bags[8928], M.bags[20844], M.bags[12404] = 3, 3, 4
    M.items[8928], M.items[20844], M.items[12404] = { name = "Instant Poison VI", spell = 1 }, { name = "Deadly Poison V", spell = 2 }, { name = "Dense Sharpening Stone", spell = 3 }
end

if not scene:find("welcome") then SurinCharDB = { welcomed = true, language = "auto" } end
local ns = {}
for line in io.lines(ADDONDIR .. "/Surin.toc") do
    line = line:gsub("\r", "")
    if line:match("%.lua$") and not line:match("^#") then assert(loadfile(ADDONDIR .. "/" .. line))("Surin", ns) end
end
M.fire("PLAYER_LOGIN")
M.advance(1)

-- The scenes ------------------------------------------------------------------
local function find(test)
    for _, f in ipairs(M.frames) do if f.__kind == "Button" and f.__shown and test(f) then return f end end
end
local function clickPart(key) M.click(find(function(f) return rawget(f, "key") == key and rawget(f, "mark") end)) M.advance(0.1) end
local function clickValue(value) M.click(find(function(f) return rawget(f, "value") == value end)) M.advance(0.1) end
local function clickIcon(id)
    M.click(find(function(f) return rawget(f, "entry") and rawget(f, "entry").itemID == id end)) M.advance(0.1)
end
if scene:find("welcome") then
    M.advance(6)
    if scene == "welcome-combat" then
        M.click(find(function(f) return rawget(f, "text") and f.text.__text == ns.L.WELCOME_COMBAT end))
    end
else
    SlashCmdList["SURIN"]("")
    M.advance(0.1)
    if scene == "util" then
        ns.db.rowLayout.util = { mode = "column", perLine = 4 }
        ns.RequestRebuild()
        clickPart("util") clickValue("rest")
        clickIcon("feint")
    elseif scene == "order" then
        clickPart("main") clickValue(true) clickIcon("coldBlood")
    elseif scene == "items" then clickPart("items")
    elseif scene == "tiles" then clickPart("tiles")
    elseif scene == "reminders-apart" then
        ns.db.reminderPlaces.trinket = { row = "free", x = 150, y = -150, size = 30 }
        ns.RequestRebuild() clickPart("trinket") clickValue("rest")
    elseif scene == "list" then
        SurinOptions:Hide()
        M.player.coatings, M.player.level = {}, 60
        M.bags[8928], M.bags[20844], M.bags[3776], M.bags[10922], M.bags[12404], M.bags[18262] = 12, 8, 3, 5, 6, 2
        M.fire("BAG_UPDATE_DELAYED") M.advance(2.5)
        M.point(ns.modules.poisons.buttons[16][os.getenv("SURIN_KIND") or "poison"])
        M.advance(0.1)
    elseif scene == "trinket-first" then
        ns.PutReminder("trinket", "poison")
        ns.RequestRebuild() clickPart("trinket") clickValue("rest")
    elseif scene == "reminders-row" then
        ns.db.rowLayout.poisons = { mode = "row", x = -210, y = 90 }
        ns.db.sizes.poisons = 28
        ns.RequestRebuild() clickPart("poisons") clickValue("rest")
    elseif scene == "weapons" then ns.trinkets.Skip(18820) clickPart("poisons") clickValue("rest")
    elseif scene == "combo" then clickPart("combo")
    elseif scene:find("^page") then          -- for publication/source: every alert there is, on
        for key in pairs(ns.db.glow) do ns.db.glow[key] = key ~= "interruptNear" and key ~= "coldBlood" end
        ns.db.modules.pvp = scene ~= "page-main" and scene ~= "page-items"
        M.bags[19013], M.bags[7676], M.bags[250943] = 1, 5, 3
        M.items[19013], M.items[7676], M.items[250943] = { name = "Major Healthstone", spell = 1 }, { name = "Thistle Tea", spell = 2 }, { name = "Frenzy Potion", spell = 3 }
        M.fire("BAG_UPDATE_DELAYED") ns.RequestRebuild() M.advance(1)
        M.book = { { 921, "Pick Pocket" }, { 1804, "Pick Lock" }, { 2836, "Detect Traps" }, { 1842, "Disarm Trap" }, { 1860, "Safe Fall", true },
            { 2764, "Throw" }, { 3018, "Shoot" }, { 10846, "First Aid" }, { 2550, "Cooking" } }
        if scene == "page-add" then
            clickPart("main")
            for _, f in ipairs(M.frames) do if rawget(f, "adds") == "main" and f.__shown then M.click(f) M.advance(0.1) break end end
        elseif scene == "page-over" then       -- the mouse over an icon: its "x"
            clickPart("util")
            for _, f in ipairs(M.frames) do
                if rawget(f, "rowName") == "util" and f.entry and f.entry.itemID == "feint" and f.__shown then M.click(f, "OnEnter") break end
            end
        elseif scene == "page-look" then clickValue("look") else
            for _, f in ipairs(M.frames) do if rawget(f, "opens") == scene:match("%-(%a+)$") then M.click(f) M.advance(0.1) end end
        end
    elseif scene == "swing" or scene == "trinket" or scene == "castbar" or scene == "poisons" or scene == "buffs" then clickPart(scene) clickValue(scene == "castbar" and "combat" or "rest")
    elseif scene:find("^real") then      -- a player's real screen: focus and reminders at the same place, over the HUD
        ns.db.modules.pvp = true
        ns.db.rowLayout.pvp = { mode = "column", x = -128, y = 427 }
        ns.db.rowLayout.poisons = { mode = "row", x = -85, y = 427 }
        ns.db.rowLayout.util = { mode = "row", perLine = 2, x = -240, y = 335 }
        ns.db.rowLayout.items = { mode = "row", x = -209, y = 43 }
        ns.SetPlace("reminder:trinket", { row = "free", x = -138, y = 350, size = 36 })
        ns.RequestRebuild() M.advance(0.1)
        clickPart(scene == "real-util" and "util" or "main")
        if scene == "real-rest" then clickValue("rest") end
    elseif scene == "pvp" or scene == "pvp-off" then
        ns.db.modules.pvp = scene == "pvp"
        ns.RequestRebuild() M.advance(0.1)
        for _, f in ipairs(M.frames) do if rawget(f, "opens") == "pvp" then M.click(f) end end
    elseif scene == "energy" then clickPart("energy") clickValue("rest")
    elseif scene == "stealth" then clickPart("util") clickValue("stealth")
    elseif scene == "look" then clickValue("look")
    elseif scene == "more" then clickValue("more")
    elseif scene == "share" then
        ns.db.scale, ns.db.previous = 1.2, "Surin1"
        ns.db.rowLayout.util = { mode = "row", perLine = 2, x = -239, y = 331 }
        ns.db.glow.forgotten = true
        SlashCmdList["SURIN"]("share")
        for _, f in ipairs(M.frames) do
            if f.__kind == "EditBox" and f.__shown and f.__parent.__kind == "ScrollFrame" and f:GetText() == "" then f:SetText("Surin1:0a1b2c:c2NhbGU9bjEuMg") end
        end
    elseif scene == "forgotten" then ns.db.glow.forgotten = true clickPart("util") clickPart("main")
    elseif scene == "far" then           -- a player's real screen: utilities up on the left, items over the portrait
        ns.db.rowLayout.util = { mode = "row", perLine = 2, x = -240, y = 350 }
        ns.db.rowLayout.items = { mode = "row", x = -208, y = 50 }
        ns.RequestRebuild()
        clickPart("util")
    elseif scene == "far-buffs" then     -- the same screen, another part chosen
        ns.db.rowLayout.util = { mode = "row", perLine = 2, x = -240, y = 350 }
        ns.db.rowLayout.items = { mode = "row", x = -208, y = 50 }
        ns.RequestRebuild()
        clickPart("buffs")
    elseif scene == "zoom" then
        ns.db.rowLayout.util = { mode = "row", perLine = 2, x = -240, y = 350 }
        ns.db.rowLayout.items = { mode = "row", x = -208, y = 50 }
        ns.RequestRebuild()
        clickPart("swing")
        for _ = 1, 3 do M.click(find(function(f) return rawget(f, "tip") == "ZOOM_IN" end)) M.advance(0.1) end
    elseif scene == "off" then           -- few parts, another colour, rows and icons out of the HUD
        ns.db.theme = "subtlety"
        for _, key in ipairs({ "buffs", "swing", "castbar" }) do ns.db.modules[key] = false end
        ns.db.rowLayout.main = { mode = "column", perLine = 3, x = -330, y = 0 }
        ns.db.rowLayout.items = { mode = "row" }
        ns.SetPlace("vanish", { row = "free", x = 220, y = -30 })
        ns.RequestRebuild()
        clickPart("swing")
    end
end
M.advance(0.2)

-- Geometry with scales: rectangles in UIParent units.
local function scaleOf(f)
    local s = 1
    while f and f ~= UIParent do s = s * (f.__scale or 1) f = f.__parent end
    return s
end
local function corner(point, w, h)
    local x, y = w / 2, h / 2
    if point:find("LEFT") then x = 0 elseif point:find("RIGHT") then x = w end
    if point:find("TOP") then y = h elseif point:find("BOTTOM") then y = 0 end
    return x, y
end
local function rect(f, depth)
    depth = depth or 0
    if f == nil or f == UIParent or depth > 60 then return 0, 0, UIParent.__w, UIParent.__h end
    local s, pts = scaleOf(f), f.__points
    local w, h = f.__w * s, f.__h * s
    if #pts == 0 then local l, b = rect(f.__parent, depth + 1) return l, b, w, h end
    if pts[1][1] == "ALL" then return rect(f.__parent, depth + 1) end
    local left, right, top, bottom, cx, cy
    for _, p in ipairs(pts) do
        local point, a, b, c, d = p[1], p[2], p[3], p[4], p[5]
        local rel, relPoint, x, y = f.__parent, point, a or 0, b or 0
        if type(a) == "table" then
            rel = a
            if type(b) == "string" then relPoint, x, y = b, c or 0, d or 0 else x, y = b or 0, c or 0 end
        elseif type(a) == "string" then relPoint, x, y = a, b or 0, c or 0 end
        local rl, rb, rw, rh = rect(rel, depth + 1)
        local ax, ay = corner(relPoint, rw, rh)
        ax, ay = rl + ax + x * s, rb + ay + y * s
        if point:find("LEFT") then left = ax elseif point:find("RIGHT") then right = ax else cx = ax end
        if point:find("TOP") then top = ay elseif point:find("BOTTOM") then bottom = ay else cy = ay end
    end
    if f.__kind == "FontString" and f.__w == 0 then w = widthOf(f, f.__text) * s end
    if f.__kind == "FontString" and f.__h == 0 then h = f:GetStringHeight() * s end
    if left and right then w = right - left elseif right then left = right - w elseif not left then left = cx - w / 2 end
    if top and bottom then h = top - bottom elseif top then bottom = top - h elseif not bottom then bottom = cy - h / 2 end
    return left, bottom, w, h
end
M.rect = rect

-- Slider knobs follow their value -----------------------------------------------
for _, f in ipairs(M.frames) do
    if f.__kind == "Slider" and f.__thumb then
        local span = (f.__max or 1) - (f.__min or 0)
        local share = span > 0 and ((f.__value or 0) - (f.__min or 0)) / span or 0
        local _, _, w, h = M.rect(f)
        local t = f.__thumb
        if h > w then t.__points = { { "TOP", f, "TOP", 0, -share * (h - t.__h) } }
        else t.__points = { { "CENTER", f, "LEFT", t.__w / 2 + share * (w - t.__w), 0 } } end
    end
end

-- Pieces, from the back to the front ---------------------------------------------
local LAYER = { BACKGROUND = 1, BORDER = 2, ARTWORK = 3, OVERLAY = 4, HIGHLIGHT = 5 }
if scene == "pvp-hud" then                    -- a fight: a focus who casts, a sapped enemy, a target already gouged
    SurinOptions:Hide()
    ns.db.modules.pvp = true
    ns.RequestRebuild() M.advance(0.3)
    local function on(unit) M.target = unit M.fire("PLAYER_TARGET_CHANGED") M.advance(0.2) end
    local function use(id) M.cast(id) M.player.cp = M.player.cp + 1 M.fire("UNIT_POWER_UPDATE", "player", "COMBO_POINTS") M.advance(0.7) end
    M.focus = { hostile = true, player = true, guid = "Player-3", name = "Carla" }
    M.fire("PLAYER_FOCUS_CHANGED")
    M.setCombat(true) M.advance(0.5)
    on({ hostile = true, player = true, guid = "Player-1", name = "Anna" }) use(11297)
    on({ hostile = true, player = true, guid = "Player-2", name = "Bruno" }) use(2094)
    on({ hostile = true, player = true, guid = "Player-4", name = "Denis" }) use(11286) use(1833)
    M.advance(2)
    M.combat = false                         -- only for this tool to read the game's own icons
end
local banner
if scene == "banner" then
    SurinOptions:Hide()
    SlashCmdList["SURIN"]("test")
    M.advance(9)
    for _, f in ipairs(M.frames) do if f.__kind == "FontString" and f.__text == ns.L.DEMO_title then banner = f.__parent end end
elseif scene == "handles" then               -- moving with the mouse, three blocks at the same place
    SurinOptions:Hide()
    ns.db.modules.pvp = true
    ns.db.rowLayout.pvp = { mode = "column", x = -128, y = 180 }
    ns.db.rowLayout.poisons = { mode = "row", x = -85, y = 180 }
    ns.db.rowLayout.castbar = { mode = "column", x = -100, y = 90 }
    ns.db.locked = false
    ns.Fire("LOCK", false)
    ns.RequestRebuild() M.advance(0.5)
end
if scene:find("^demo") then                   -- a moment of "Try the real HUD": demo-9 is 9 seconds after its start
    SurinOptions:Hide()
    ns.db.modules.pvp = true
    ns.RequestRebuild() M.advance(0.3)
    SlashCmdList["SURIN"]("test")
    M.advance(tonumber(scene:match("%d+")))
end
local function snapshot()
local children = {}
for index, f in ipairs(M.frames) do
    f.__index = index
    local p = f.__parent
    if p then children[p] = children[p] or {} table.insert(children[p], f) end
end
local pieces = {}
local function json(v)
    if type(v) == "string" then return '"' .. v:gsub('[\\"]', "\\%0"):gsub("\n", "\\n") .. '"' end
    if type(v) == "table" then local o = {} for i = 1, #v do o[i] = json(v[i]) end return "[" .. table.concat(o, ",") .. "]" end
    return tostring(v)
end
local function visit(f, level, alpha, clip)
    if not f.__shown or film and f.__kind == "AuraContainer" then return end        -- the game's own icons are not simulated
    if f.__kind == "Cooldown" and f.__cd and film then          -- its dark sweep, and the seconds left
        local l, b, w, h = M.rect(f)
        local left, share = f.__cd[1] + f.__cd[2] - M.time, (M.time - f.__cd[1]) / f.__cd[2]
        if left > 0 then
            local head = string.format('{"x":%.2f,"y":%.2f,"w":%.2f,"h":%.2f,"scale":1,"alpha":%.3f,', l, b, w, h, alpha)
            pieces[#pieces + 1] = { level = level, layer = 1, sub = 0, index = f.__index,
                out = head .. string.format('"sweep":%.4f,"reverse":%s,"color":[0,0,0,1],"texture":"","text":null}', share, tostring(f.__reverse and true or false)) }
            if not f.__noNumbers then
                local text = left >= 60 and math.floor(left / 60 + 0.5) .. "m" or tostring(math.ceil(left))
                pieces[#pieces + 1] = { level = level, layer = 2, sub = 0, index = f.__index,
                    out = head .. string.format('"color":[1,0.93,0.72,1],"texture":"","coord":[0,1,0,1],"gray":false,"text":%s,"size":%.1f,"outline":true,"justify":"CENTER","wrap":false,"clip":null,"fixed":true}', json(text), h * 0.42) }
            end
        end
    end
    alpha = (f.__ownAlpha and 1 or alpha) * (type(f.__alpha) == "number" and f.__alpha or 1)
    local isRegion = f.__kind == "Texture" or f.__kind == "FontString"
    if f.__kind == "EditBox" and (f.__text or "") ~= "" then      -- its text, letter by letter over the width
        local l, b, w, h = M.rect(f)
        local perLine = math.max(1, math.floor(w / ((f.__size or 12) * 0.5)))
        local out = {}
        for i = 1, #f.__text, perLine do out[#out + 1] = f.__text:sub(i, i + perLine - 1) end
        local height = #out * (f.__size or 12) * 1.22
        pieces[#pieces + 1] = { level = level + 1, layer = 4, sub = 0, index = f.__index,
            out = string.format('{"x":%.2f,"y":%.2f,"w":%.2f,"h":%.2f,"scale":1,"alpha":%.3f,"color":%s,"texture":"","coord":[0,1,0,1],"gray":false,"text":%s,"size":%s,"outline":false,"justify":"LEFT","wrap":true,"clip":%s,"fixed":true}',
                l, b + h - height, w, height, alpha, json(f.__textColor or { 1, 1, 1, 1 }), json(table.concat(out, " ")), tostring(f.__size or 12), clip and json(clip) or "null") }
    end
    if f.__kind == "StatusBar" and type(f.__value) == "number" and type(f.__max) == "number" and f.__max > 0 then      -- its fill
        local l, b, w, h = M.rect(f)
        local share = math.max(0, math.min(1, f.__value / f.__max))
        if share > 0 then
            pieces[#pieces + 1] = { level = level, layer = 3, sub = -8, index = f.__index,
                out = string.format('{"x":%.2f,"y":%.2f,"w":%.2f,"h":%.2f,"scale":1,"alpha":%.3f,"color":%s,"texture":%s,"coord":[0,1,0,1],"gray":false,"text":null,"size":12,"outline":false,"justify":"CENTER","wrap":false,"clip":null,"fixed":true}',
                    l, b, w * share, h, alpha, json(f.__barcolor or { 1, 1, 1, 1 }), json(tostring(f.__bartex or ""))) }
        end
    end
    if f.__kind == "Line" then                   -- both ends from the middle of a frame
        local l, b, w, h = M.rect(f.__to[2])
        local x, y, s = l + w / 2, b + h / 2, scaleOf(f.__parent)
        pieces[#pieces + 1] = { level = level, layer = 4, sub = 0, index = f.__index,
            out = string.format('{"line":[%.2f,%.2f,%.2f,%.2f,%.2f],"alpha":%.3f,"color":%s,"clip":null}', x + f.__from[3] * s, y + f.__from[4] * s,
                x + f.__to[3] * s, y + f.__to[4] * s, f.__thick * s, alpha, json(f.__color)) }
        return
    end
    if isRegion then
        local l, b, w, h = M.rect(f)
        local s = scaleOf(f)
        local color = f.__kind == "FontString" and (f.__textColor or { 1, 1, 1, 1 }) or f.__color or f.__vertex or { 1, 1, 1, 1 }
        pieces[#pieces + 1] = { level = level, layer = LAYER[f.__layer or "ARTWORK"] or 3, sub = f.__sub or 0, index = f.__index,
            out = string.format('{"x":%.2f,"y":%.2f,"w":%.2f,"h":%.2f,"scale":%.4f,"alpha":%.3f,"color":%s,"texture":%s,"coord":%s,"gray":%s,"text":%s,"size":%s,"outline":%s,"justify":%s,"wrap":%s,"clip":%s,"fixed":%s}',
                l, b, w, h, s, alpha, json(color), f.__color and '"flat"' or json(tostring(f.__texture or "")), json(f.__coord or { 0, 1, 0, 1 }),
                tostring(f.__gray or false), f.__kind == "FontString" and json(f.__text or "") or "null", tostring(f.__size or 12),
                tostring(f.__outline or false), json(f.__justify or "CENTER"), tostring(f.__wrap ~= false and not (f.__kind == "FontString" and f.__w == 0 and #f.__points < 2)), clip and json(clip) or "null",
                tostring(f.__w > 0 or #f.__points >= 2)) }
        return
    end
    if f.__kind == "ScrollFrame" then local l, b, w, h = M.rect(f) clip = { l, b, w, h } end
    local own = f.__levelSet and f.__level or level
    for _, child in ipairs(children[f] or {}) do
        local region = child.__kind == "Texture" or child.__kind == "FontString"
        visit(child, region and own or (child.__levelSet and child.__level or own + 1), alpha, clip)
    end
end
if scene == "list" then                      -- the HUD itself, the mouse over a reminder
    -- Placed by screen coordinates on the mock's screen, narrower than this one.
    local point = ns.modules.poisons.list.__points[1]
    point[4] = point[4] + (UIParent.__w - 1024) / 2
    visit(ns.root, 1, 1, nil)
    visit(ns.modules.poisons.holder, 60, 1, nil)
elseif banner then
    visit(banner, 1, 1, nil)
elseif scene == "pvp-hud" or scene == "handles" or film or scene:find("^demo") then
    visit(ns.root, 1, 1, nil)
else
    visit(SurinOptions, 1, 1, nil)
end
table.sort(pieces, function(a, b)
    if a.level ~= b.level then return a.level < b.level end
    if a.layer ~= b.layer then return a.layer < b.layer end
    if a.sub ~= b.sub then return a.sub < b.sub end
    return a.index < b.index
end)
local l, b, w, h = M.rect(SurinOptions)
if banner then l, b, w, h = M.rect(banner) l, b, w, h = l - 20, b - 20, w + 40, h + 40 end
if scene == "handles" then l, b, w, h = M.rect(ns.root) l, b, w, h = l - 60, b - 50, w + 140, h + 330 end
if scene == "pvp-hud" or scene:find("^demo") then l, b, w, h = M.rect(ns.root) l, b, w, h = l - 40, b - 20, w + 80, h + 130 end
if scene == "list" then l, b, w, h = M.rect(ns.root) l, b, w, h = l - 140, b - 40, w + 180, h + 160 end
if film then l, b, w, h = M.rect(ns.root) l, b, w, h = l - 58, b - 8, w + 116, h + 104 end
local feed = film and "" or "\n"
io.write(string.format('{"window":[%.2f,%.2f,%.2f,%.2f],"phase":%s,"pieces":[' .. feed, l, b, w, h, json(ns.demo and ns.demo.phase or "")))
for i, p in ipairs(pieces) do io.write(p.out, i < #pieces and "," .. feed or feed) end
io.write("]}\n")
end
if film then
    SurinOptions:Hide()
    ns.db.modules.pvp = true
    ns.RequestRebuild() M.advance(0.3)
    SlashCmdList["SURIN"]("test")
    if scene == "film-pvp" then              -- one picture: the focus casts, two controls run, the next ones would be shorter
        M.advance(9.6)
        ns.demo.used.gouge, ns.demo.shorter = nil, { gouge = 1, kidneyShot = 2 }
        M.advance(0.2)
        snapshot()
        ns.demo = nil
    end
    while ns.demo do
        snapshot()
        M.advance(0.05)
    end
else
    snapshot()
end
for tag, err in pairs(ns.errors) do io.stderr:write("ERROR " .. tag .. ": " .. err .. "\n") end
for _, msg in ipairs(M.swallowed) do io.stderr:write("SWALLOWED " .. msg .. "\n") end
