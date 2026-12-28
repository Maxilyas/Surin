-- Surin: for PvP (and sapped packs). Off by default. A block over the
-- target's cast, or wherever it was dropped, from the bottom up:
--   the focus    its name and its cast, with the player's own controls on it,
--                drawn by the game (exact)
--   controls     Sap, Blind, Gouge, stuns still running on someone else than
--                the target, with the time left
-- and on the icons of these abilities: "1/2", "1/4" or "0" when the next one
-- on this player would be shorter, or do nothing.
--
-- The game hides who has what on them, and what it knows about controls that
-- get shorter (C_SpellDiminish): both are counted from the player's own casts.
-- A control broken early, or put by someone else, is not seen. Where even the
-- identity of the target is hidden (battlegrounds), it is followed only until
-- the target changes.
local _, ns = ...

local UI, L = ns.UI, ns.L
local Call, Num, Plain, Bool, Present = ns.Call, ns.Num, ns.Plain, ns.Bool, ns.Present
local GetTime = GetTime

local pvp = { key = "pvp" }
ns.modules.pvp = pvp

local LINES, GAP = 4, 2          -- the focus and three controls
local ABOVE = 4                  -- between the target's cast and the block

---------------------------------------------------------------------------
-- What each control is. group: those that shorten each other (client tables
-- 1.60.1, SpellCategories.DiminishType: Gouge and Sap together, each stun on
-- its own, Blind never gets shorter). points: gives combo points when it
-- lands. fragile: ends with the next hit. most(): how many victims at a time.
---------------------------------------------------------------------------
local CONTROLS = {
    sap = { group = "daze", fragile = true, most = function() return (ns.talents.quickGetaway or 0) > 0 and 2 or 1 end },
    gouge = { group = "daze", fragile = true, points = true, hits = true },
    blind = { fragile = true },
    cheapShot = { group = "stun", points = true },
    kidneyShot = { group = "kidney", finisher = true },
}
ns.CONTROLS = CONTROLS
local SHARE = { 1, 0.5, 0.25 }           -- first, second, third; then nothing
local MARKS = { { "1/2", 1, 0.84, 0.30 }, { "1/4", 1, 0.52, 0.16 }, { "0", 1, 0.24, 0.18 } }
-- Full length again somewhere between 15 and 20 seconds after the end.
local MAYBE, SURE = 15, 20

local running = {}                       -- { key, spellID, victim, name, start, dur }
local shorter = {}                       -- [victim][group] = { count, ends }
pvp.running, pvp.shorter = running, shorter

---------------------------------------------------------------------------
-- Who
---------------------------------------------------------------------------
local turns = { target = 0, focus = 0 }  -- how many times each has changed

-- Something that names a unit: its id when the game gives it, else "whoever is
-- the target until it changes".
local function identity(unit)
    if Bool(Call(UnitExists, unit)) ~= true then return nil end
    local guid = Plain(Call(UnitGUID, unit))
    if guid then return guid end
    return turns[unit] and unit .. turns[unit] or nil
end

-- A macro may send Blind on the focus without targeting it: the game says the
-- name when it sends the spell.
local sent = {}
local function victimUnit(spellID)
    local wanted = sent.spell == spellID and GetTime() - sent.at < 2 and sent.name or nil
    if wanted then
        for _, unit in ipairs({ "target", "focus", "mouseover" }) do
            local name, realm = Call(UnitName, unit)
            name, realm = Plain(name), Plain(realm)
            if name and (wanted == name or realm and wanted == name .. "-" .. realm) then return unit end
        end
    end
    if ns.state.hostile then return "target" end
    if Bool(Call(UnitExists, "focus")) == true then return "focus" end
    return nil
end

---------------------------------------------------------------------------
-- Counting
---------------------------------------------------------------------------
local function drop(test)
    for i = #running, 1, -1 do
        if test(running[i]) then table.remove(running, i) end
    end
end

-- count of this group on this victim, 0 when it is over; and its entry.
local function countOf(victim, group)
    local all = victim and group and shorter[victim]
    local one = all and all[group]
    if not one then return 0 end
    if GetTime() >= one.ends + SURE then
        all[group] = nil
        return 0
    end
    return one.count, one
end

local function onControl(key, spellID)
    local def, timer, now = CONTROLS[key], ns.timers[key], GetTime()
    local unit = victimUnit(spellID)
    local victim = unit and identity(unit)
    if not (victim and timer) then return end
    local length, undo = timer.dur, nil
    if def.group and Bool(Call(UnitIsPlayer, unit)) == true then
        local count, before = countOf(victim, def.group)
        if count >= #SHARE then return end           -- does nothing any more
        length = length * SHARE[count + 1]
        local all = shorter[victim] or {}
        shorter[victim] = all
        all[def.group] = { count = count + 1, ends = now + length }
        undo = function() all[def.group] = before end
    end
    -- The oldest ones end when there may not be more; the list is in order.
    local others = 0
    for _, one in ipairs(running) do if one.key == key and one.victim ~= victim then others = others + 1 end end
    local tooMany = def.most and math.max(0, others + 1 - def.most()) or 0
    for i = #running, 1, -1 do
        local one = running[i]
        if one.victim == victim and (one.key == key or def.hits and CONTROLS[one.key].fragile) then table.remove(running, i) end
    end
    for i = 1, #running do
        if tooMany == 0 then break end
        if running[i].key == key then running[i].over, tooMany = true, tooMany - 1 end
    end
    drop(function(one) return one.over end)
    local entry = { key = key, spellID = spellID, victim = victim, name = Call(UnitName, unit), start = now, dur = length }
    running[#running + 1] = entry

    -- Dodged, parried, immune: the game does not say it, but the combo points
    -- do, those a stun spends or those the others give.
    if not (def.points or def.finisher) or unit ~= "target" or not (C_Timer and C_Timer.After) then return end
    local turn, spent = turns.target, ns.RecentComboPoints(0.5)
    C_Timer.After(0.5, ns.Guard("controlCheck", function()
        local state = ns.state
        if turns.target ~= turn or not state.cpReadable then return end
        local missed
        if def.finisher then
            missed = spent >= 2 and state.cp >= spent
        else
            missed = state.cp < 5 and not ns.GainedComboPoints(1)
        end
        if not missed then return end
        drop(function(one) return one == entry end)
        if undo then undo() end
        pvp:Refresh()
    end))
end

-- A blow wakes the victim up.
local function onBlow(spellID)
    local unit = victimUnit(spellID)
    local victim = unit and identity(unit)
    if not victim then return end
    drop(function(one)
        if one.victim ~= victim or not CONTROLS[one.key].fragile then return false end
        local _, count = countOf(victim, CONTROLS[one.key].group)
        if count then count.ends = math.min(count.ends, GetTime()) end
        return true
    end)
end

-- For the icons: text, colour, and true when it may already be over; nil when
-- the next one lasts its full time.
function ns.ShorterNext(key)
    local def = CONTROLS[key]
    if not (def and def.group and pvp.enabled and ns.db.pvpMarks) or not ns.state.hostile then return nil end
    local count, one
    if ns.demo then
        count, one = ns.demo.shorter[key] or 0, { ends = GetTime() }
    else
        count, one = countOf(identity("target"), def.group)
    end
    if count == 0 then return nil end
    local mark = MARKS[math.min(count, #MARKS)]
    return mark[1], mark[2], mark[3], mark[4], GetTime() >= one.ends + MAYBE
end

---------------------------------------------------------------------------
-- Lines
---------------------------------------------------------------------------
local lines = {}

local function newLine(parent)
    local f = ns.CastLine(parent)
    local time = UI.Text(f.over, 10)
    time:SetPoint("RIGHT", f, "RIGHT", -4, 0)
    f.time = time
    f:Hide()
    return f
end

local function paintControl(f, texture, name, left, dur)
    f.dull:SetAlpha(0)
    f.icon:SetAlpha(1)
    f.portrait = nil
    if not (Present(texture) and pcall(f.icon.SetTexture, f.icon, texture)) then
        f.icon:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
    end
    -- The name may be hidden: the text takes it as it is.
    if not (Present(name) and pcall(f.text.SetText, f.text, name)) then f.text:SetText("") end
    f.bar:SetMinMaxValues(0, dur)
    f.bar:SetValue(left)
    if left <= 3 then f:SetBarColor(1, 0.45, 0.16) else f:SetBarColor(UI.ThemeAccent()) end
    if left < 9.5 then f.time:SetFormattedText("%.1f", left) else f.time:SetFormattedText("%d", math.floor(left + 0.5)) end
    f:Show()
end

local function focusLive()
    if not ns.db.pvpFocus or Bool(Call(UnitExists, "focus")) ~= true then return false end
    return Bool(Call(UnitCanAttack, "player", "focus")) == true and Bool(Call(UnitIsDeadOrGhost, "focus")) ~= true
end

-- name, face: whose, "focus" itself except in the trial of the HUD. The bar is
-- never emptied while it fills: it would blink.
local function paintFocus(f, name, face)
    f.time:SetText("")
    f.icon:SetAlpha(1)
    if not ns.PaintCast(f, "focus") then
        f.dull:SetAlpha(0)
        f.bar:SetMinMaxValues(0, 1)
        f.bar:SetValue(0)
        if not (Present(name) and pcall(f.text.SetText, f.text, name)) then f.text:SetText(L.PVP_FOCUS_NAME) end
        -- Drawn again now and then: a face may come late.
        local now = GetTime()
        if f.portrait ~= turns.focus or now - f.portraitAt > 2 then
            f.portrait, f.portraitAt = turns.focus, now
            f.faceless = not (SetPortraitTexture and pcall(SetPortraitTexture, f.icon, face, true))
        end
        if f.faceless then f.icon:SetAlpha(0) end
    else
        f.portrait = nil
    end
    f:Show()
end

local function texture(spellID)
    return C_Spell and C_Spell.GetSpellTexture and Call(C_Spell.GetSpellTexture, spellID) or nil
end

-- While it is being moved: what could be there.
local EXAMPLES = { { "sap", 0.8, 36 }, { "blind", 0.6, 6 }, { "gouge", 0.3, 2.4 } }
local function paintExamples()
    local used = 0
    if ns.db.pvpFocus then
        used = 1
        paintControl(lines[1], texture(133), L.PVP_FOCUS_NAME, 0, 1)
        lines[1].time:SetText("")
    end
    for _, one in ipairs(ns.db.pvpTimers and EXAMPLES or {}) do
        used = used + 1
        local ids = ns.SPELLS[one[1]].ids
        paintControl(lines[used], texture(ids[#ids]), L.PVP_EXAMPLE, one[3], one[3] / one[2])
    end
    return used
end

-- A fight that does not exist (Demo.lua): the focus casts, the time runs.
local function paintDemo(demo)
    if demo.phase ~= "fight" then return 0 end
    local used, now = 0, GetTime()
    if ns.db.pvpFocus then
        used = 1
        paintFocus(lines[1], L.PVP_FOCUS_NAME, "player")
    end
    for _, one in ipairs(ns.db.pvpTimers and demo.controls or {}) do
        local left, ids = one.start + one.dur - now, ns.SPELLS[one.key].ids
        if left > 0 and used < LINES then
            used = used + 1
            paintControl(lines[used], texture(ids[#ids]), L.PVP_EXAMPLE, left, one.dur)
        end
    end
    return used
end

function pvp:Refresh()
    local f = self.frame
    if not (f and self.enabled) then return end
    local used = 0
    if ns.demo then
        used = paintDemo(ns.demo)
        self.focused = ns.demo.casts.focus ~= nil and ns.db.pvpFocus
    elseif not ns.db.locked and not ns.InCombat() and not ns.state.combat then
        used = paintExamples()
        self.focused = false
    else
        local now, target = GetTime(), identity("target")
        local dead = target and Bool(Call(UnitIsDeadOrGhost, "target")) == true
        drop(function(one) return now >= one.start + one.dur or (dead and one.victim == target) end)
        if dead then shorter[target] = nil end
        self.focused = focusLive()
        if self.focused then
            used = 1
            paintFocus(lines[1], Call(UnitName, "focus"), "focus")
        end
        if ns.db.pvpTimers then
            -- Those the game already draws are left out: on the target, beside
            -- the player's own effects, and on the focus, on its line.
            local seenTarget = ns.db.modules.buffs and target or nil
            local seenFocus = self.focused and self.exact and identity("focus") or nil
            local list = {}
            for _, one in ipairs(running) do
                if one.victim ~= seenTarget and one.victim ~= seenFocus then list[#list + 1] = one end
            end
            table.sort(list, function(a, b) return a.start + a.dur < b.start + b.dur end)
            for _, one in ipairs(list) do
                if used < LINES then
                    used = used + 1
                    paintControl(lines[used], texture(one.spellID), one.name, one.start + one.dur - now, one.dur)
                end
            end
        end
    end
    for i = used + 1, LINES do lines[i]:Hide() end
end

---------------------------------------------------------------------------
-- Place
---------------------------------------------------------------------------
-- How far above the HUD the block starts, and ends.
local function base()
    local db = ns.db
    return db.modules.castbar and not ns.BlockPlace("castbar") and 5 + db.sizes.castbar + ABOVE or 5
end
function pvp:Height()
    return LINES * (ns.db.sizes.pvp + GAP) - GAP
end
-- Room taken right above the HUD (0: none): the handle of the HUD goes higher.
function pvp:Over()
    if not self.enabled or self.detached then return 0 end
    return base() + self:Height()
end

function pvp:Place(width)
    local db, f = ns.db, self.frame
    local size, x, y = db.sizes.pvp, ns.BlockPlace("pvp")
    self.enabled = db.modules.pvp and true or false
    self.detached = x ~= nil
    f:SetSize(width, self:Height())
    f:ClearAllPoints()
    if self.detached then
        f:SetPoint("TOPLEFT", ns.root, "TOP", x, y)
    else
        f:SetPoint("BOTTOM", ns.root, "TOP", 0, base())
    end
    for i, line in ipairs(lines) do
        line:SetSize(width - size - 2, size)
        line:ClearAllPoints()
        line:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 0, (i - 1) * (size + GAP))
        line.icon:ClearAllPoints()
        line.icon:SetSize(size, size)
        line.icon:SetPoint("RIGHT", line, "LEFT", -2, 0)
        local font = math.max(8, math.floor(size * 0.68))
        UI.SetFont(line.text, font)
        UI.SetFont(line.time, font)
        if not self.enabled then line:Hide() end
    end
    f:SetShown(self.enabled)
    -- The controls on the focus, over its line, in a size that lets the time be read.
    self.exact = ns.FocusControls(lines[1], size, self.enabled and db.pvpFocus)
    self:Refresh()
    return 0
end

---------------------------------------------------------------------------
-- Wiring
---------------------------------------------------------------------------
ns.Listen("INIT", function()
    local f = CreateFrame("Frame", nil, ns.root)
    pvp.frame = f
    for i = 1, LINES do lines[i] = newLine(f) end
    pvp.lines = lines

    ns.OnUnit("UNIT_SPELLCAST_SENT", "player", function(_, name, _, spellID)
        sent.name, sent.spell, sent.at = Plain(name), Num(spellID), GetTime()
        if sent.name == "" then sent.name = nil end
    end)
    ns.Listen("CAST", function(key, spellID)
        local def, spell = CONTROLS[key], ns.SPELLS[key]
        if def then
            onControl(key, spellID)
        elseif spell and spell.range then
            onBlow(spellID)
        else
            return
        end
        pvp:Refresh()
    end)
    ns.Listen("TARGET", function()
        turns.target = turns.target + 1
        pvp:Refresh()
    end)
    ns.Listen("FOCUS", function()
        turns.focus = turns.focus + 1
        pvp:Refresh()
    end)
    for _, event in ipairs({ "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_STOP", "UNIT_SPELLCAST_INTERRUPTED",
        "UNIT_SPELLCAST_CHANNEL_START", "UNIT_SPELLCAST_CHANNEL_STOP" }) do
        ns.OnUnit(event, "focus", function() pvp:Refresh() end)
    end
    ns.Listen("LOCK", function() pvp:Refresh() end)
    ns.Listen("TEST", function() pvp:Refresh() end)
    ns.Listen("COMBAT", function() pvp:Refresh() end)
    ns.Every(0.1, "pvp", function() pvp:Refresh() end)
    ns.EachFrame("pvpCast", function()
        if pvp.enabled and pvp.focused then ns.AdvanceCast(lines[1]) end
    end)
end)
ns.On("PLAYER_FOCUS_CHANGED", function() ns.Fire("FOCUS") end)
-- Another zone: nobody of the previous one is left.
ns.On("PLAYER_ENTERING_WORLD", function()
    drop(function() return true end)
    for victim in pairs(shorter) do shorter[victim] = nil end
end)
