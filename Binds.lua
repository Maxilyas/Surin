-- Surin: the key bound to each tracked spell, for the small label in the
-- corner of its icon.
--
-- A key only counts if it reaches the spell right now. The main bar's keys
-- (ACTIONBUTTON1-12) act on whichever page the bar currently shows: page 1
-- normally, the stealth page while stealthed. A spell that sits on a page
-- that is not on screen (the stealth bar while unstealthed, page 2...) is
-- NOT reachable by those keys and must not borrow their label.
--   1. Preferred: read the game's own action buttons. Each one knows the
--      slot it holds at this moment and its binding command.
--   2. Fallback (buttons not found): slot numbers translated to commands,
--      keeping only the main bar page that is active.
local _, ns = ...

local Call, Num, Plain, IsSecret = ns.Call, ns.Num, ns.Plain, ns.IsSecret

ns.bindText = {}             -- icon key ("shank", "custom12345", "trinket13") -> short label
local report = {}            -- spell key -> list of { slot, command, text, state } (for /surin keys)

local MAX_SLOT = 180

local BARS = {
    { prefix = "ActionButton", command = "ACTIONBUTTON", main = true },
    { prefix = "MultiBarBottomLeftButton", command = "MULTIACTIONBAR1BUTTON" },
    { prefix = "MultiBarBottomRightButton", command = "MULTIACTIONBAR2BUTTON" },
    { prefix = "MultiBarRightButton", command = "MULTIACTIONBAR3BUTTON" },
    { prefix = "MultiBarLeftButton", command = "MULTIACTIONBAR4BUTTON" },
    { prefix = "MultiBar5Button", command = "MULTIACTIONBAR5BUTTON" },
    { prefix = "MultiBar6Button", command = "MULTIACTIONBAR6BUTTON" },
    { prefix = "MultiBar7Button", command = "MULTIACTIONBAR7BUTTON" },
}

-- Bar addons bind their own buttons: tried when the default command has no key.
local ADDON_COMMANDS = {
    "CLICK BT4Button%d:Keybind", "CLICK BT4Button%d:LeftButton", "CLICK DominosActionButton%d:HOTKEY",
}

local KEY_NAMES = {
    MOUSEWHEELUP = "MwU", MOUSEWHEELDOWN = "MwD", MIDDLEMOUSE = "M3", BUTTON1 = "M1", BUTTON2 = "M2",
    BUTTON3 = "M3", BUTTON4 = "M4", BUTTON5 = "M5", SPACE = "Spc", BACKSPACE = "Bks", ESCAPE = "Esc",
    DELETE = "Del", INSERT = "Ins", HOME = "Hm", END = "End", PAGEUP = "PgU", PAGEDOWN = "PgD",
    TAB = "Tab", CAPSLOCK = "Cap", ENTER = "Ent", UP = "Up", DOWN = "Dn", LEFT = "Lt", RIGHT = "Rt",
    NUMPADPLUS = "N+", NUMPADMINUS = "N-", NUMPADMULTIPLY = "N*", NUMPADDIVIDE = "N/", NUMPADDECIMAL = "N.",
    NUMLOCK = "NL", PRINTSCREEN = "Prt", PAUSE = "Pau",
}

-- "SHIFT-MOUSEWHEELUP" -> "s-MwU", "CTRL-E" -> "c-E", "NUMPAD4" -> "N4"
local function shortKey(key)
    local rest = string.upper(key)
    local mods = ""
    while true do
        local modifier, tail = rest:match("^(%u+)%-(.+)$")
        if modifier == "SHIFT" then mods = mods .. "s"
        elseif modifier == "CTRL" then mods = mods .. "c"
        elseif modifier == "ALT" then mods = mods .. "a"
        elseif modifier == "META" then mods = mods .. "m"
        else break end
        rest = tail
    end
    local name = KEY_NAMES[rest]
    if not name then
        local digit = rest:match("^NUMPAD(%d)$")
        local mouse = rest:match("^BUTTON(%d+)$")
        if digit then name = "N" .. digit
        elseif mouse then name = "M" .. mouse
        else name = rest end
    end
    if mods ~= "" then return mods .. "-" .. name end
    return name
end
ns.ShortKey = shortKey

local function index(t, k) return t[k] end
local function field(t, k)
    local ok, v = pcall(index, t, k)
    if ok then return v end
    return nil
end

---------------------------------------------------------------------------
-- Which slots can a key reach right now?
---------------------------------------------------------------------------
-- From the game's own buttons: slot -> { command, main }. nil when the
-- buttons cannot be read (bar addon, different names).
local function liveSlots()
    local live, mainFound = {}, false
    for _, bar in ipairs(BARS) do
        for i = 1, 12 do
            local button = _G[bar.prefix .. i]
            if type(button) == "table" then
                local slot = Num(field(button, "action"))
                if slot and slot >= 1 and slot <= MAX_SLOT then
                    local command = Plain(field(button, "commandName"))
                    if type(command) ~= "string" or command == "" then command = bar.command .. i end
                    if not live[slot] then live[slot] = { command = command, main = bar.main } end
                    if bar.main then mainFound = true end
                end
            end
        end
    end
    if not mainFound then return nil end
    return live
end

-- Page the main bar shows: 1 normally, 7 while stealthed (bonus bar 1).
local function activeMainPage()
    local AB = C_ActionBar
    local offset = AB and AB.GetBonusBarOffset and Num(Call(AB.GetBonusBarOffset))
    if offset == nil and GetBonusBarOffset then offset = Num(Call(GetBonusBarOffset)) end
    if offset and offset > 0 then return 6 + offset end
    local page = AB and AB.GetActionBarPage and Num(Call(AB.GetActionBarPage))
    if page == nil and GetActionBarPage then page = Num(Call(GetActionBarPage)) end
    return page or 1
end

-- Fallback translation of a slot number. Returns command, isMain, or nil
-- when the slot is on a main-bar page that is not on screen.
local function staticCommand(slot, mainPage)
    local i = (slot - 1) % 12 + 1
    local page = math.floor((slot - 1) / 12) + 1
    if page == 3 then return "MULTIACTIONBAR3BUTTON" .. i, false end      -- right bar
    if page == 4 then return "MULTIACTIONBAR4BUTTON" .. i, false end      -- right bar 2
    if page == 5 then return "MULTIACTIONBAR2BUTTON" .. i, false end      -- bottom right
    if page == 6 then return "MULTIACTIONBAR1BUTTON" .. i, false end      -- bottom left
    if page == 13 then return "MULTIACTIONBAR5BUTTON" .. i, false end
    if page == 14 then return "MULTIACTIONBAR6BUTTON" .. i, false end
    if page == 15 then return "MULTIACTIONBAR7BUTTON" .. i, false end
    if page == mainPage then return "ACTIONBUTTON" .. i, true end
    return nil
end

local function boundKey(command, slot)
    if not GetBindingKey then return nil end
    local key = Plain(Call(GetBindingKey, command))
    if type(key) == "string" and key ~= "" then return key end
    for _, pattern in ipairs(ADDON_COMMANDS) do
        key = Plain(Call(GetBindingKey, string.format(pattern, slot)))
        if type(key) == "string" and key ~= "" then return key end
    end
    return nil
end

---------------------------------------------------------------------------
-- What does a slot hold?
---------------------------------------------------------------------------
local sawSecret = false

-- Item id of a macro's /use line (item link, or a slot such as /use 13).
local function macroItem(index)
    if not GetMacroItem then return nil end
    local _, link = Call(GetMacroItem, index)
    link = Plain(link)
    if type(link) ~= "string" then return nil end
    return tonumber(link:match("item:(%d+)"))
end

-- What an action slot holds, through a macro too: spellID, itemID (either
-- may be nil). Both nil when empty.
local function slotContent(slot)
    local AB = C_ActionBar
    if AB and AB.HasAction and Plain(Call(AB.HasAction, slot)) == false then return nil end
    if GetActionInfo then
        local kind, id, subType = Call(GetActionInfo, slot)
        if IsSecret(kind) or IsSecret(id) then sawSecret = true return nil end
        kind, id, subType = Plain(kind), Num(id), Plain(subType)
        if kind == "spell" and id then return id end
        if kind == "item" and id then return nil, id end
        if kind == "macro" and id then
            if subType == "spell" then return id end
            if subType == "item" then return nil, id end
            if GetMacroSpell then
                local spellID = Num(Call(GetMacroSpell, id))
                if spellID then return spellID end
            end
            local itemID = macroItem(id)
            if itemID then return nil, itemID end
        end
        if kind ~= nil then return nil end
    end
    if AB and AB.GetSpell then return Num(Call(AB.GetSpell, slot)) end
    return nil
end

-- Key of the icon a slot's content belongs to, or nil.
local function contentKey(spellID, itemID)
    if spellID then return ns.SPELL_BY_ID[spellID] or ns.trinketBySpell[spellID] or ("custom" .. spellID) end
    if itemID then
        for key, trinket in pairs(ns.trinkets) do
            if trinket.itemID == itemID then return key end
        end
    end
    return nil
end

---------------------------------------------------------------------------
-- Scan
---------------------------------------------------------------------------
local function scan()
    sawSecret = false
    local live = liveSlots()
    local mainPage = activeMainPage()
    local best, seen = {}, {}
    for slot = 1, MAX_SLOT do
        local key = contentKey(slotContent(slot))
        if key then
            local command, isMain
            if live then
                local entry = live[slot]
                if entry then command, isMain = entry.command, entry.main end
            else
                command, isMain = staticCommand(slot, mainPage)
            end
            local entry = { slot = slot, command = command }
            seen[key] = seen[key] or {}
            table.insert(seen[key], entry)
            if not command then
                entry.state = "hidden"           -- on a page no key reaches right now
            else
                local bound = boundKey(command, slot)
                if not bound then
                    entry.state = "unbound"
                else
                    entry.text = shortKey(bound)
                    entry.state = "bound"
                    -- Base page of the main bar first, then the side bars
                    -- (their keys never change), then a swapped-in page.
                    local rank = 2
                    if isMain then rank = (slot <= 12) and 1 or 3 end
                    entry.rank = rank
                    local current = best[key]
                    if not current or rank < current.rank then best[key] = entry end
                end
            end
        end
    end
    -- If the game hid the bars' content (restricted moment), keep what we had.
    if sawSecret then return end
    local out = ns.bindText
    for key in pairs(out) do out[key] = nil end
    for key, entry in pairs(best) do
        out[key] = entry.text
        entry.chosen = true
    end
    report = seen
    ns.bindSource = live and "buttons" or "slots"
end

function ns.KeybindFor(key)
    return ns.bindText[key]
end

local queued = false
local function refresh()
    queued = false
    scan()
    ns.Fire("BINDS")
end
local guardedRefresh = ns.Guard("binds", refresh)
local function queue()
    if queued or not ns.ready then return end
    queued = true
    if C_Timer and C_Timer.After then
        C_Timer.After(0.3, guardedRefresh)
    else
        guardedRefresh()
    end
end

for _, event in ipairs({
    "UPDATE_BINDINGS", "ACTIONBAR_SLOT_CHANGED", "UPDATE_MACROS", "ACTIONBAR_PAGE_CHANGED",
    "UPDATE_BONUS_ACTIONBAR", "UPDATE_SHAPESHIFT_FORM",
}) do
    ns.On(event, queue)
end
ns.Listen("STEALTH", queue)      -- the main bar swaps to the stealth page
-- Runs before the icon rows are laid out (REBUILD listeners go in load order).
ns.Listen("REBUILD", ns.Guard("binds", scan))

---------------------------------------------------------------------------
-- /surin keys: where each tracked spell sits and which key was kept
---------------------------------------------------------------------------
ns.Listen("KEYS_DIAG", function()
    scan()
    ns.Fire("BINDS")
    ns.Print("Keys read from: " .. tostring(ns.bindSource) .. "  (main bar page " .. tostring(activeMainPage()) .. ")")
    local keys = {}
    for key in pairs(report) do
        if ns.SPELLS[key] == nil or ns.KnownSpell(key) then keys[#keys + 1] = key end
    end
    table.sort(keys)
    for _, key in ipairs(keys) do
        local parts = {}
        for _, entry in ipairs(report[key]) do
            local text
            if entry.state == "bound" then
                text = entry.text .. (entry.chosen and " |cff7dd3a0(shown)|r" or "")
            elseif entry.state == "unbound" then
                text = "no key"
            else
                text = "page not on screen"
            end
            parts[#parts + 1] = "slot " .. entry.slot .. " = " .. text
        end
        local id = ns.KnownSpell(key) or tonumber((key:gsub("^custom", "")))
        local name = id and C_Spell and C_Spell.GetSpellName and Plain(Call(C_Spell.GetSpellName, id)) or key
        local trinket = ns.trinkets[key]
        if trinket and C_Item and C_Item.GetItemNameByID then
            name = Plain(Call(C_Item.GetItemNameByID, trinket.itemID)) or key
        end
        ns.Print("  " .. tostring(name) .. ": " .. table.concat(parts, "; "))
    end
end)
