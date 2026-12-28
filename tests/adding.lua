-- A row in the settings: an "x" takes an icon out, "+" adds any ability, from
-- what is off, another row or the spellbook.
TESTDIR = arg[1]
local ADDONDIR = arg[2]
local mode = arg[3] or "native"
dofile(TESTDIR .. "/mock.lua")
local M = MOCK
local function know(ids) for _, id in ipairs(ids) do M.player.known[id] = true end end
know({ 11294, 25300, 31016, 6774, 11275, 11290, 1833, 8643, 1769, 11286, 11305, 5277, 1857, 1787, 2094, 25302, 11198, 11269, 11297, 1725, 1329549, 438040, 13877, 14177, 14278, 16511, 1325758 })
M.player.talents = { [1329328] = 1, [13877] = 1, [14165] = 3, [14177] = 1, [1329284] = 5, [14278] = 1 }
if mode == "model" then M.noAuraContainer = true AuraContainerSortMethod = nil end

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
local function icon(rowName, key)
    local row = ns.modules[rowName]
    for _, i in ipairs(row.sets[row.activeSet]) do if i.key == key then return i end end
end
local function tile(key)
    for _, t in ipairs(ns.modules.tiles.shown) do if t.key == key then return t end end
end

SurinCharDB = { welcomed = true }
M.book = { { 921, "Pick Pocket" }, { 1860, "Safe Fall", true }, { 6603, "Auto Attack" }, { 2094, "Blind" }, { 2549, "Cooking" }, { 2550, "Cooking" } }
M.items[5512] = { name = "Minor Healthstone", spell = 6262 }
M.bags[5512] = 1
M.fire("PLAYER_LOGIN")
M.advance(1)
SlashCmdList["SURIN"]("") M.advance(0.1)
local function visible(f) while f and f ~= UIParent do if not f.__shown then return false end f = f.__parent end return true end
local function find(test) for _, f in ipairs(M.frames) do if f.__kind == "Button" and visible(f) and test(f) then return f end end end
local function press(f) if f then M.click(f) M.advance(0.3) end return f ~= nil end
local function open(key) return press(find(function(f) return rawget(f, "opens") == key end)) end
local function plus(row) return find(function(f) return rawget(f, "adds") == row end) end
local function offered(id) return find(function(f) return rawget(f, "action") and f.entry and f.entry.itemID == id end) end
local function keys(rowName)
    local out = {}
    for _, i in ipairs(ns.Edit.RowItems(rowName)) do out[#out + 1] = i.itemID end
    return table.concat(out, " ")
end
local function text(s) for _, f in ipairs(M.frames) do if f.__kind == "FontString" and f.__text == s and visible(f) then return true end end return false end

for _, key in ipairs({ "main", "util", "items" }) do
    open(key)
    check("a + for " .. key, plus(key) ~= nil)
end
open("util")
check("one for the openers too", plus("opener") ~= nil)
open("tiles")
local effects = keys("tiles")
do
    for key in pairs(ns.AURAS) do ns.BuildDB().tiles[key] = true end
    ns.RequestRebuild() M.advance(0.3) open("energy") open("tiles")
    check("effects: no + while they are all there", plus("tiles") == nil)
    ns.BuildDB().tiles.rupture = false
    ns.RequestRebuild() M.advance(0.3) open("energy") open("tiles")
    press(plus("tiles"))
    check("one is off: the + offers it", offered("tile:rupture") ~= nil)
    local only = true
    for _, f in ipairs(M.frames) do
        if rawget(f, "action") and visible(f) and f.entry.itemID:sub(1, 5) ~= "tile:" then only = false end
    end
    check("the effects: only those that are off", only and offered("custom921") == nil and not text(ns.L.ADD_BOOK))
    press(offered("tile:rupture"))
    check("added: at its place among the effects", keys("tiles"):find("tile:rupture ") ~= nil, keys("tiles"))
    ns.BuildDB().tiles = {}
    ns.RequestRebuild() M.advance(0.3)
    check("back to the effects of the build", keys("tiles") == effects, keys("tiles"))
end
open("energy")
check("none for a bar", find(function(f) return rawget(f, "adds") end) == nil)

open("main")
local before = keys("main")
press(plus("main"))
check("it opens the choice", text(ns.L.ADD_TITLE:format(ns.L.PART_main)) and offered("blind") ~= nil and offered("garrote") ~= nil)
check("nothing of its own row", offered("shank") == nil)
check("the spellbook: what Surin does not know, its last rank, without what is passive", offered("custom921") ~= nil and offered("custom2550") ~= nil
    and offered("custom2549") == nil
    and offered("custom1860") == nil and offered("custom6603") == nil and offered("custom2094") == nil)
press(offered("blind"))
check("Blind joins the end of the rotation", keys("main") == before .. " blind", keys("main"))
check("and leaves the utilities", not keys("util"):find("blind"), keys("util"))
check("still choosing, without it", offered("blind") == nil and offered("gouge") ~= nil)
check("a hidden one was not on the HUD", not keys("util"):find("distract"))
check("it is offered first, as not on the HUD", text(ns.L.ADD_OFF) and offered("distract") ~= nil)
press(offered("distract"))
check("brought here, it shows", keys("main") == before .. " blind distract", keys("main"))
press(offered("custom921"))
check("an ability of the spellbook", keys("main") == before .. " blind distract custom921" and ns.db.customSpells == "921", keys("main") .. " / " .. ns.db.customSpells)
check("offered no more", offered("custom921") == nil and offered("custom2550") ~= nil)
press(find(function(f) return rawget(f, "closes") end))
check("Done: back to the rotation", plus("main") ~= nil and text(ns.L.DESC_main))

-- The "x": out of the HUD, back behind every "+"
local function inRow(id) return find(function(f) return rawget(f, "rowName") and not rawget(f, "action") and f.entry and f.entry.itemID == id end) end
local distract = inRow("distract")
M.click(distract, "OnEnter")
check("an x under the mouse", distract.cross:IsShown())
M.click(distract)
M.click(distract)
M.advance(0.3)
check("a double click takes out only one", keys("main") == before .. " blind custom921", keys("main"))
check("the x follows what is under the mouse", inRow("custom921").cross:IsShown() and inRow("custom921") == distract)
M.click(distract, "OnLeave")
check("and leaves with it", not distract.cross:IsShown())
check("no place kept in a row that is not its own", ns.GetPlace("distract") == nil)
press(plus("main"))
check("it waits behind the +", offered("distract") ~= nil)
press(offered("distract"))
check("and comes back, at the end", keys("main") == before .. " blind custom921 distract", keys("main"))
open("main")
local first = before:match("^%S+")
press(inRow(first)) press(plus("main")) press(offered(first))
check("one of this row takes its place again", keys("main") == before .. " blind custom921 distract", keys("main"))
open("main") press(inRow("custom921"))
check("an ability of the spellbook taken out", not keys("main"):find("custom921"), keys("main"))
press(plus("main"))
check("it waits there too, once", offered("custom921") ~= nil)
press(offered("custom921"))

-- The other way, and among the openers
open("util") press(plus("util")) press(offered("blind"))
check("Blind sent back", keys("main") == before .. " distract custom921" and keys("util"):find("blind$") ~= nil, keys("util"))
open("util")
check("a click on the part closes the choice", plus("util") ~= nil)
press(plus("opener")) press(offered("vanish"))
check("Vanish among the openers", keys("opener"):find("vanish$") ~= nil and not keys("main"):find("vanish"), keys("opener"))
open("main") press(plus("main")) press(offered("healthstone"))
check("a consumable in the rotation", keys("main"):find("healthstone") ~= nil and not keys("items"):find("healthstone"), keys("main"))
open("items")
check("another part closes it too", plus("items") ~= nil and offered("blind") == nil)
press(plus("items")) press(offered("kick"))
check("Kick with the trinkets", keys("items"):find("kick$") ~= nil, keys("items"))
SlashCmdList["SURIN"]("") SlashCmdList["SURIN"]("") M.advance(0.1)
check("closed and opened again: the settings", plus("items") ~= nil)

-- Kept: the text of the settings carries it all
local shared = ns.ExportSettings()
ns.ResetSettings() ns.RequestRebuild() M.advance(0.3)
check("after a reset, as at first", keys("main") == before, keys("main"))
ns.ImportSettings(shared) ns.RequestRebuild() M.advance(0.3)
check("back with the text", keys("main"):find("custom921") ~= nil and keys("items"):find("kick$") ~= nil, keys("main"))

-- The game writes the tooltip of a spell again once it knows it: our words come back
do
    local words, was = {}, GameTooltip
    GameTooltip = setmetatable({ shown = false,
        SetOwner = function() words = {} end, SetSpellByID = function() words = { "Kick" } end,
        AddLine = function(_, text) words[#words + 1] = text end, NumLines = function() return #words end,
        Show = function(self) self.shown = true end, Hide = function(self) self.shown = false end, IsShown = function(self) return self.shown end,
    }, { __index = function() return function() end end })
    for i = 1, 6 do _G["GameTooltipTextLeft" .. i] = { GetText = function() return words[i] end } end
    open("util")
    local cell = inRow("gouge")
    M.click(cell, "OnEnter")
    check("our words at the end of the tooltip", words[#words] == ns.L.TIP_HIDE)
    M.advance(0.2)
    check("once", #words == 2, #words)
    words = { "Gouge", "30 Energy", "Spell ID" }
    M.advance(0.2)
    check("lost, they come back", #words == 4 and words[4] == ns.L.TIP_HIDE, table.concat(words, " | "))
    M.click(cell, "OnLeave")
    check("and the tooltip goes", not GameTooltip:IsShown())
    GameTooltip = was
end

-- A client without that spellbook
M.book = nil
C_SpellBook.GetNumSpellBookSkillLines = nil
open("main") press(plus("main"))
check("no spellbook to read: the other rows all the same", offered("gouge") ~= nil and not text(ns.L.ADD_BOOK))

for tag, err in pairs(ns.errors) do fails = fails + 1 print("  ERROR " .. tag .. ": " .. err) end
for _, msg in ipairs(M.swallowed) do fails = fails + 1 print("  SWALLOWED " .. msg) end
print(fails == 0 and "adding: all checks passed" or "adding: FAILED " .. fails)
os.exit(fails == 0 and 0 or 1)
