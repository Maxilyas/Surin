-- Surin: the target's cast, with the interrupt alert.
-- A hostile target's cast is secret in combat: its name goes straight to a
-- font string and its timing to the bar through a duration object. That a
-- cast is going on at all is readable (something came back or not), which
-- is what lights Kick.
local _, ns = ...

local UI = ns.UI
local Call, Num, Present, Method = ns.Call, ns.Num, ns.Present, ns.Method
local GetTime = GetTime

local DULL = { 0.55, 0.57, 0.62 }      -- Kick would be useless: grey

local castbar = { key = "castbar" }
ns.modules.castbar = castbar

local manual = nil       -- { start, finish } when timings are readable

local function stop()
    local f = castbar.frame
    manual = nil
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

-- Timing of the cast on one status bar: duration object first, readable
-- timestamps second.
local function feed(bar, object, channel)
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

local function refresh()
    local f = castbar.frame
    if not f then return end
    local state = ns.state
    if not state.hostile then stop() return end

    local channel = false
    local name, _, texture, startMs, endMs, _, _, protected = UnitCastingInfo("target")
    if not Present(name) then
        -- One value less before "cannot be interrupted" for a channel.
        name, _, texture, startMs, endMs, _, protected = UnitChannelInfo("target")
        channel = true
    end
    if not Present(name) then stop() return end

    local wasCasting = state.targetCasting
    state.targetCasting = true
    state.castProtected = protected
    if castbar.enabled then
        pcall(f.text.SetText, f.text, name)
        if not (Present(texture) and pcall(f.icon.SetTexture, f.icon, texture)) then
            f.icon:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
        end
        local getter = channel and UnitChannelDuration or UnitCastingDuration
        local object = getter and Call(getter, "target")
        local s, e = Num(startMs), Num(endMs)
        manual = nil
        if not Present(object) and s and e and e > s then
            manual = { start = s / 1000, finish = e / 1000, channel = channel }
        end
        feed(f.bar, object, channel)
        feed(f.dull, object, channel)
        if ns.SpellReady("kick") then
            f:SetBarColor(1.0, 0.30, 0.24)
        else
            f:SetBarColor(DULL[1], DULL[2], DULL[3])
        end
        -- Grey bar over the red one for a cast that cannot be interrupted.
        local decided = UI.ShowFromBoolean(f.dull, protected, true, false)
        if not decided then f.dull:SetAlpha(0) end
        -- For /surin diag: how the last cast was sorted.
        castbar.last = { hidden = ns.IsSecret(protected), value = ns.Bool(protected), decided = decided }
        if not f.shownNow then
            f.shownNow = true
            f:SetAlpha(1)
        end
    end
    if not wasCasting then
        ns.Fire("TARGET_CAST", true)
        if ns.db.sound.interrupt and ns.SpellReady("kick") then
            pcall(PlaySound, (SOUNDKIT and SOUNDKIT.RAID_WARNING) or 8959, "SFX")
        end
    end
end

ns.Listen("INIT", function()
    local f = UI.Bar(ns.root)
    castbar.frame = f
    f:SetAlpha(0)
    f.shownNow = false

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
        if manual and castbar.frame.shownNow then
            local now = GetTime()
            local value = manual.channel and (manual.finish - now) or (now - manual.start)
            castbar.frame.bar:SetValue(math.max(0, value))
            castbar.frame.dull:SetValue(math.max(0, value))
        end
    end)
end)

-- Floats above the HUD: takes no room in the stack.
function castbar:Place(width)
    local db = ns.db
    local f = self.frame
    self.enabled = db.modules.castbar
    local height = db.sizes.castbar
    f:ClearAllPoints()
    f:SetSize(width - height - 2, height)
    f:SetPoint("BOTTOMRIGHT", ns.root, "TOPRIGHT", 0, 5)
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
