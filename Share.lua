-- Surin: the settings as a text to copy, for another character or another
-- player.
--
-- "Surin1:<check>:<base64>". Inside, one "path=value" per setting that
-- differs from the defaults; values start with their type: b1, b0, n12.5,
-- stext. A pasted text comes from anybody: it is only ever read as data,
-- and every value is checked against what the setting accepts. What is
-- unknown is left out.
--
-- Not included: the language, the lock, and what is only a memory of this
-- character.
local _, ns = ...

local UI = ns.UI

local HEADER, VERSION = "Surin", 1
local MAX_TEXT = 60000
local MAX_SCREEN = 5000           -- farthest place, in screen units

---------------------------------------------------------------------------
-- What each setting accepts
---------------------------------------------------------------------------
local LEFT_OUT = { language = true, locked = true }

local RANGES = {
    x = { -MAX_SCREEN, MAX_SCREEN }, y = { -MAX_SCREEN, MAX_SCREEN },
    scale = { 0.5, 2.5 }, width = { 160, 400 }, alphaCombat = { 0.2, 1 }, alphaIdle = { 0, 1 },
    capThreshold = { 0.5, 1 }, glowSize = { 0.5, 2.5 }, finisherAt = { 0, 5 },
}
local SIZE = { 3, 72 }
local PLACE = { order = { 0, 1000 }, x = { -MAX_SCREEN, MAX_SCREEN }, y = { -MAX_SCREEN, MAX_SCREEN }, size = { 14, 72 } }
local LAYOUT = { x = { -MAX_SCREEN, MAX_SCREEN }, y = { -MAX_SCREEN, MAX_SCREEN }, perLine = { 0, 20 } }
local ROWS = { main = true, util = true, opener = true, items = true, free = true }

local function set(list)
    local out = {}
    for _, value in ipairs(list) do out[value] = true end
    return out
end
local CHOICES = {
    visibility = set({ "always", "target", "combat" }),
    auraMode = set({ "auto", "native", "model" }),
    stones = set({ "always", "instance", "never" }),
    trinkets = set({ "always", "instance" }),
    theme = set(ns.THEME_ORDER),
    glowColor = set(UI.HIGHLIGHT_ORDER),
}
CHOICES.theme.auto = true
local MODES = set({ "stack", "row", "column" })
local GROWTH = set({ "right", "left" })
local REMINDERS = set({ "poison", "stone", "trinket" })
local BUILDS = {}
for _, build in ipairs(ns.BUILDS) do BUILDS[build.key] = true end

local function number(value, range)
    if type(value) ~= "number" or value ~= value then return nil end
    return math.max(range[1], math.min(range[2], value))
end

-- Lists of spell or item numbers.
local function numbersOnly(text)
    return (text:sub(1, 200):gsub("[^%d,%s]", ""))
end

---------------------------------------------------------------------------
-- Writing
---------------------------------------------------------------------------
local function encode(value)
    if type(value) == "boolean" then return value and "b1" or "b0" end
    if type(value) == "number" then
        return "n" .. (("%.3f"):format(value):gsub("0+$", ""):gsub("%.$", ""))
    end
    return "s" .. tostring(value)
end

local function collect(db)
    local lines = {}
    local function put(path, value)
        lines[#lines + 1] = path .. "=" .. encode(value)
    end
    for key, default in pairs(ns.defaults) do
        local value = db[key]
        if LEFT_OUT[key] or key == "rowLayout" or key == "builds" then
            -- further down, or not at all
        elseif type(default) == "table" then
            for sub, subDefault in pairs(default) do
                local own = type(value) == "table" and value[sub]
                if type(own) == type(subDefault) and own ~= subDefault then put(key .. "/" .. sub, own) end
            end
        elseif type(value) == type(default) and value ~= default then
            if type(value) == "string" and not CHOICES[key] then value = numbersOnly(value) end
            put(key, value)
        end
    end
    for row in pairs(ns.defaults.rowLayout) do
        local layout = type(db.rowLayout) == "table" and db.rowLayout[row]
        if type(layout) == "table" then
            if MODES[layout.mode] and layout.mode ~= "stack" then put("rowLayout/" .. row .. "/mode", layout.mode) end
            if GROWTH[layout.grow] then put("rowLayout/" .. row .. "/grow", layout.grow) end
            for field in pairs(LAYOUT) do
                if type(layout[field]) == "number" and not (field == "perLine" and layout[field] == 0) then
                    put("rowLayout/" .. row .. "/" .. field, layout[field])
                end
            end
        end
    end
    for kind, place in pairs(type(db.reminderPlaces) == "table" and db.reminderPlaces or {}) do
        if REMINDERS[kind] and type(place) == "table" then
            for _, field in ipairs(place.row == "free" and { "order", "x", "y", "size" } or { "order" }) do
                if type(place[field]) == "number" then put("reminderPlaces/" .. kind .. "/" .. field, place[field]) end
            end
        end
    end
    for name, build in pairs(type(db.builds) == "table" and db.builds or {}) do
        if BUILDS[name] and type(build) == "table" then
            for _, kind in ipairs({ "spells", "tiles" }) do
                for key, value in pairs(type(build[kind]) == "table" and build[kind] or {}) do
                    if type(value) == "boolean" then put("builds/" .. name .. "/" .. kind .. "/" .. key, value) end
                end
            end
            for item, place in pairs(type(build.place) == "table" and build.place or {}) do
                if type(place) == "table" then
                    local path = "builds/" .. name .. "/place/" .. item .. "/"
                    if ROWS[place.row] then put(path .. "row", place.row) end
                    for field in pairs(PLACE) do
                        if type(place[field]) == "number" then put(path .. field, place[field]) end
                    end
                end
            end
        end
    end
    table.sort(lines)
    return table.concat(lines, ";")
end

local DIGITS = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
local function toBase64(text)
    local out = {}
    for i = 1, #text, 3 do
        local a, b, c = text:byte(i, i + 2)
        local n = a * 65536 + (b or 0) * 256 + (c or 0)
        for k = 3, 0, -1 do
            local digit = math.floor(n / 64 ^ k) % 64 + 1
            out[#out + 1] = DIGITS:sub(digit, digit)
        end
        if not c then out[#out] = "=" end
        if not b then out[#out - 1] = "=" end
    end
    return table.concat(out)
end
local VALUE = {}
for i = 1, 64 do VALUE[DIGITS:byte(i)] = i - 1 end
local function fromBase64(text)
    if #text % 4 ~= 0 then return nil end
    local out = {}
    for i = 1, #text, 4 do
        local n, missing = 0, 0
        for k = 0, 3 do
            local byte = text:byte(i + k)
            local digit = VALUE[byte]
            if not digit then
                if byte ~= 61 or i + 3 < #text or k < 2 then return nil end      -- "=" only at the end
                digit, missing = 0, missing + 1
            elseif missing > 0 then
                return nil
            end
            n = n * 64 + digit
        end
        local chunk = string.char(math.floor(n / 65536) % 256, math.floor(n / 256) % 256, n % 256)
        out[#out + 1] = chunk:sub(1, 3 - missing)
    end
    return table.concat(out)
end

-- Catches a text cut short or mistyped.
local function checksum(text)
    local sum = 7
    for i = 1, #text do sum = (sum * 31 + text:byte(i)) % 16777213 end
    return ("%06x"):format(sum)
end

function ns.ExportSettings()
    local body = collect(ns.db)
    return HEADER .. VERSION .. ":" .. checksum(body) .. ":" .. toBase64(body)
end

---------------------------------------------------------------------------
-- Reading
---------------------------------------------------------------------------
local function decode(value)
    local kind, rest = value:sub(1, 1), value:sub(2)
    if kind == "b" then
        if rest == "1" then return true elseif rest == "0" then return false end
    elseif kind == "n" then
        if rest:match("^%-?%d+%.?%d*$") then return tonumber(rest) end
    elseif kind == "s" then
        return rest
    end
    return nil
end

local function applyBuild(db, name, rest, value)
    if not BUILDS[name] then return end
    local kind, key, field = rest:match("^(%a+)/([%w:]+)/?(%a*)$")
    if not kind then return end
    local build = db.builds[name] or { spells = {}, tiles = {}, place = {} }
    if (kind == "spells" or kind == "tiles") and field == "" then
        if type(value) ~= "boolean" then return end
        build[kind][key] = value
    elseif kind == "place" then
        local place = build.place[key] or {}
        if field == "row" then
            if not ROWS[value] then return end
            place.row = value
        elseif PLACE[field] then
            place[field] = number(value, PLACE[field])
            if place[field] == nil then return end
        else
            return
        end
        build.place[key] = place
    else
        return
    end
    db.builds[name] = build
end

local function applyValue(db, path, value)
    local group, rest = path:match("^(%a+)/(.+)$")
    if not group then
        local default = ns.defaults[path]
        if LEFT_OUT[path] or default == nil or type(value) ~= type(default) then return end
        if type(value) == "number" then
            if RANGES[path] then db[path] = number(value, RANGES[path]) end
        elseif type(value) == "boolean" then
            db[path] = value
        elseif CHOICES[path] then
            if CHOICES[path][value] then db[path] = value end
        elseif type(value) == "string" then
            db[path] = numbersOnly(value)
        end
    elseif group == "builds" then
        local name, more = rest:match("^(%w+)/(.+)$")
        if name then applyBuild(db, name, more, value) end
    elseif group == "reminderPlaces" then
        local kind, field = rest:match("^(%a+)/(%a+)$")
        if kind and REMINDERS[kind] and PLACE[field] then
            local place = db.reminderPlaces[kind] or {}
            place[field] = number(value, PLACE[field])
            db.reminderPlaces[kind] = place
        end
    elseif group == "rowLayout" then
        local row, field = rest:match("^(%a+)/(%a+)$")
        local layout = row and ns.defaults.rowLayout[row] and db.rowLayout[row]
        if not layout then return end
        if field == "mode" then
            if MODES[value] then layout.mode = value end
        elseif field == "grow" then
            if GROWTH[value] then layout.grow = value end
        elseif LAYOUT[field] then
            layout[field] = number(value, LAYOUT[field])
        end
    else
        local defaults = ns.defaults[group]
        local default = type(defaults) == "table" and defaults[rest]
        if default == nil or type(value) ~= type(default) then return end
        if type(value) == "boolean" then
            db[group][rest] = value
        elseif group == "sizes" then
            db.sizes[rest] = number(value, SIZE)
        end
    end
end

-- A place without its two coordinates would leave an icon nowhere.
local function tidy(db)
    for _, build in pairs(db.builds) do
        for item, place in pairs(build.place) do
            if place.row == "free" and not (place.x and place.y) then build.place[item] = nil end
        end
    end
    for _, place in pairs(db.reminderPlaces) do
        if place.x and place.y then place.row = "free" else place.x, place.y, place.size = nil, nil, nil end
    end
    for _, layout in pairs(db.rowLayout) do
        if not (layout.x and layout.y) then layout.x, layout.y = nil, nil end
    end
end

-- Replaces the settings by those of a text. Returns true, or false and the
-- key of the message that says why. The settings replaced stay in
-- db.previous, as a text, to be able to go back.
function ns.ImportSettings(text)
    text = tostring(text or ""):gsub("%s+", "")
    if #text > MAX_TEXT then return false, "SHARE_BAD" end
    local version, check, data = text:match("^" .. HEADER .. "(%d+):(%x+):([%w+/=]*)$")
    if not version then return false, "SHARE_BAD" end
    if tonumber(version) > VERSION then return false, "SHARE_NEWER" end
    local body = fromBase64(data)
    if not body or checksum(body) ~= check:lower() then return false, "SHARE_CUT" end

    local fresh = {}
    ns.MergeDefaults(fresh, ns.defaults)
    for line in body:gmatch("[^;]+") do
        local path, raw = line:match("^([%w/:]+)=(.*)$")
        local value = raw and decode(raw)
        if value ~= nil then applyValue(fresh, path, value) end
    end
    tidy(fresh)

    local db = ns.db
    local previous, language, moved, memory = ns.ExportSettings(), db.language, db.trinketsMoved, db.trinketMemory
    local coatings = db.coatingMemory
    for key in pairs(db) do db[key] = nil end
    for key, value in pairs(fresh) do db[key] = value end
    db.language, db.trinketsMoved, db.welcomed, db.previous = language, moved, true, previous
    db.trinketMemory, db.coatingMemory = memory, coatings
    return true
end
