-- Surin: the target's cast, with the interrupt alert.
-- A hostile target's cast is secret in combat: its name goes straight to a
-- font string and its timing to the bar through a duration object. That a
-- cast is going on at all is readable (something came back or not), which
-- is what lights Kick.
--
-- frame.manual: { start, finish, channel } when the timings are readable.
local _, ns = ...

local UI = ns.UI
local Call, Num, Present, Method = ns.Call, ns.Num, ns.Present, ns.Method
local GetTime = GetTime

local DULL = { 0.55, 0.57, 0.62 }      -- Kick would be useless: grey

local castbar = { key = "castbar" }
ns.modules.castbar = castbar

local function stop()
    local f = castbar.frame
    f.manual = nil
    if f.shownNow then
        f.shownNow = false
        f:SetAlpha(0)
    end
    ns.state.castProtected = nil
    if ns.state.targetCasting then
        ns.state.targetCasting = false
        ns.Fire("TARGET_CAST", false)
    end
end

---------------------------------------------------------------------------
-- One cast on one line: the picture, the red bar, and the same bar in grey
-- over it for a cast that cannot be interrupted. Also used for the focus.
---------------------------------------------------------------------------
function ns.CastLine(parent)
    local f = UI.Bar(parent)

    -- Same bar in grey, on its own dark track, above the first one.
    local dull = CreateFrame("StatusBar", nil, f)
    dull:SetAllPoints(f.bar)
    dull:SetFrameLevel(f.bar:GetFrameLevel() + 1)
    dull:SetStatusBarTexture(UI.TEX.bar)
    dull:SetStatusBarColor(DULL[1], DULL[2], DULL[3])
    local track = dull:CreateTexture(nil, "BACKGROUND")
    track:SetAllPoints()
    track:SetColorTexture(0.05, 0.055, 0.07, 1)
    dull:SetAlpha(0)
    f.dull = dull

    local icon = f.over:CreateTexture(nil, "ARTWORK")
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    f.icon = icon
    local text = UI.Text(f.over, 10)
    text:SetPoint("LEFT", f, "LEFT", 4, 0)
    text:SetPoint("RIGHT", f, "RIGHT", -4, 0)
    text:SetJustifyH("CENTER")
    text:SetWordWrap(false)
    f.text = text
    return f
end

-- Timing of the cast on one status bar: duration object first, readable
-- timestamps second.
local function feed(bar, object, channel, manual)
    if Present(object) and bar.SetTimerDuration then
        local direction = Enum and Enum.StatusBarTimerDirection
        local interpolation = Enum and Enum.StatusBarInterpolation
        if channel and direction and interpolation and direction.RemainingTime ~= nil
            and pcall(bar.SetTimerDuration, bar, object, interpolation.Immediate, direction.RemainingTime) then
            return
        end
        if pcall(bar.SetTimerDuration, bar, object) then return end
    end
    if manual then
        bar:SetMinMaxValues(0, manual.finish - manual.start)
    else
        bar:SetMinMaxValues(0, 1)
        bar:SetValue(1)
    end
end

-- What a unit casts: name (nil when nothing), picture, start and end, whether
-- it is protected (maybe hidden), and whether it is a channel.
local function readCast(unit)
    if ns.demo then
        local cast = ns.demo.casts[unit]
        if not cast then return nil end
        return cast.name, cast.texture, cast.start * 1000, cast.finish * 1000, cast.protected, false
    end
    local name, _, texture, startMs, endMs, _, _, protected = Call(UnitCastingInfo, unit)
    if Present(name) then return name, texture, startMs, endMs, protected, false end
    -- One value less before "cannot be interrupted" for a channel.
    name, _, texture, startMs, endMs, _, protected = Call(UnitChannelInfo, unit)
    if Present(name) then return name, texture, startMs, endMs, protected, true end
    return nil
end

-- useful: false when Kick would do nothing now (grey). Returns false when the
-- unit casts nothing; else true, and whether the game chose the colour.
function ns.PaintCast(f, unit, useful)
    local name, texture, startMs, endMs, protected, channel = readCast(unit)
    f.manual = nil
    if not Present(name) then return false end
    pcall(f.text.SetText, f.text, name)
    if not (Present(texture) and pcall(f.icon.SetTexture, f.icon, texture)) then
        f.icon:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
    end
    local getter = channel and UnitChannelDuration or UnitCastingDuration
    local object = nil
    if getter and not ns.demo then object = Call(getter, unit) end
    local s, e = Num(startMs), Num(endMs)
    if not Present(object) and s and e and e > s then
        f.manual = { start = s / 1000, finish = e / 1000, channel = channel }
    end
    feed(f.bar, object, channel, f.manual)
    feed(f.dull, object, channel, f.manual)
    ns.AdvanceCast(f)                -- at once: never the fill of the previous cast
    if useful ~= false then
        f:SetBarColor(1.0, 0.30, 0.24)
    else
        f:SetBarColor(DULL[1], DULL[2], DULL[3])
    end
    local decided = UI.ShowFromBoolean(f.dull, protected, true, false)
    if not decided then f.dull:SetAlpha(0) end
    return true, decided, protected
end

-- Each frame, when the bar does not run by itself.
function ns.AdvanceCast(f)
    local manual = f.manual
    if not manual then return end
    local now = GetTime()
    local value = manual.channel and (manual.finish - now) or (now - manual.start)
    f.bar:SetValue(math.max(0, value))
    f.dull:SetValue(math.max(0, value))
end

---------------------------------------------------------------------------
-- The target
---------------------------------------------------------------------------
local function refresh()
    local f = castbar.frame
    if not f then return end
    local state = ns.state
    -- Being moved: something to take hold of.
    if castbar.enabled and ns.Edit.IsActive() then
        f.manual = nil
        f.text:SetText(ns.L.PART_castbar)
        f.icon:SetTexture(C_Spell and C_Spell.GetSpellTexture and ns.Plain(Call(C_Spell.GetSpellTexture, 133)) or "Interface\\Icons\\INV_Misc_QuestionMark")
        f.dull:SetAlpha(0)
        f.bar:SetMinMaxValues(0, 1)
        f.bar:SetValue(0.62)
        f:SetBarColor(1.0, 0.30, 0.24)
        f.shownNow = true
        f:SetAlpha(1)
        return
    end
    if not state.hostile then stop() return end
    local name, _, _, _, protected = readCast("target")
    if not Present(name) then stop() return end

    local wasCasting = state.targetCasting
    state.targetCasting = true
    state.castProtected = protected
    if castbar.enabled then
        local _, decided = ns.PaintCast(f, "target", ns.CanInterrupt())
        -- For /surin diag: how the last cast was sorted.
        castbar.last = { hidden = ns.IsSecret(protected), value = ns.Bool(protected), decided = decided }
        if not f.shownNow then
            f.shownNow = true
            f:SetAlpha(1)
        end
    end
    if not wasCasting then
        ns.Fire("TARGET_CAST", true)
        if ns.db.sound.interrupt and ns.CanInterrupt() then
            pcall(PlaySound, (SOUNDKIT and SOUNDKIT.RAID_WARNING) or 8959, "SFX")
        end
    end
end

ns.Listen("INIT", function()
    local f = ns.CastLine(ns.root)
    castbar.frame = f
    f:SetAlpha(0)
    f.shownNow = false

    for _, event in ipairs({
        "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_STOP", "UNIT_SPELLCAST_FAILED", "UNIT_SPELLCAST_INTERRUPTED",
        "UNIT_SPELLCAST_DELAYED", "UNIT_SPELLCAST_CHANNEL_START", "UNIT_SPELLCAST_CHANNEL_STOP",
        "UNIT_SPELLCAST_CHANNEL_UPDATE", "UNIT_SPELLCAST_SUCCEEDED",
        "UNIT_SPELLCAST_INTERRUPTIBLE", "UNIT_SPELLCAST_NOT_INTERRUPTIBLE",      -- it can change during the cast
    }) do
        ns.OnUnit(event, "target", refresh)
    end
    ns.Listen("TARGET", refresh)
    ns.Listen("TARGET_STATE", refresh)
    ns.Every(0.2, "castbar", refresh)
    ns.EachFrame("castbar", function()
        if castbar.frame.shownNow then ns.AdvanceCast(castbar.frame) end
    end)
end)

-- Floats above the HUD, or where it was dropped: takes no room in the stack.
function castbar:Place(width)
    local db = ns.db
    local f = self.frame
    self.enabled = db.modules.castbar
    local height = db.sizes.castbar
    f:ClearAllPoints()
    f:SetSize(width - height - 2, height)
    local x, y = ns.BlockPlace("castbar")
    if x then f:SetPoint("TOPLEFT", ns.root, "TOP", x, y) else f:SetPoint("BOTTOMRIGHT", ns.root, "TOPRIGHT", 0, 5) end
    f.icon:ClearAllPoints()
    f.icon:SetSize(height, height)
    f.icon:SetPoint("RIGHT", f, "LEFT", -2, 0)
    UI.SetFont(f.text, math.max(8, math.floor(height * 0.8)))
    if not self.enabled then
        f:SetAlpha(0)
        f.shownNow = false
    end
    return 0
end
