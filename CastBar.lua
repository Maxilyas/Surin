-- Surin: the target's cast, with the interrupt alert.
-- A hostile target's cast is secret in combat: its name goes straight to a
-- font string and its timing to the bar through a duration object. That a
-- cast is going on at all is readable (something came back or not), which
-- is what lights Kick.
local _, ns = ...

local UI = ns.UI
local Call, Num, Present, Method = ns.Call, ns.Num, ns.Present, ns.Method
local GetTime = GetTime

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
    if ns.state.targetCasting then
        ns.state.targetCasting = false
        ns.Fire("TARGET_CAST", false)
    end
end

local function refresh()
    local f = castbar.frame
    if not f then return end
    local state = ns.state
    if not state.hostile then stop() return end

    local channel = false
    local name, _, texture, startMs, endMs = UnitCastingInfo("target")
    if not Present(name) then
        name, _, texture, startMs, endMs = UnitChannelInfo("target")
        channel = true
    end
    if not Present(name) then stop() return end

    local wasCasting = state.targetCasting
    state.targetCasting = true
    if castbar.enabled then
        pcall(f.text.SetText, f.text, name)
        if not (Present(texture) and pcall(f.icon.SetTexture, f.icon, texture)) then
            f.icon:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
        end
        -- Timing: duration object first, readable timestamps second.
        manual = nil
        local fed = false
        local getter = channel and UnitChannelDuration or UnitCastingDuration
        if getter and f.bar.SetTimerDuration then
            local object = Call(getter, "target")
            if Present(object) then
                local direction = Enum and Enum.StatusBarTimerDirection
                local interpolation = Enum and Enum.StatusBarInterpolation
                if channel and direction and interpolation and direction.RemainingTime ~= nil then
                    fed = pcall(f.bar.SetTimerDuration, f.bar, object, interpolation.Immediate, direction.RemainingTime)
                end
                if not fed then fed = pcall(f.bar.SetTimerDuration, f.bar, object) end
            end
        end
        if not fed then
            local s, e = Num(startMs), Num(endMs)
            if s and e and e > s then
                manual = { start = s / 1000, finish = e / 1000, channel = channel }
                f.bar:SetMinMaxValues(0, manual.finish - manual.start)
            else
                f.bar:SetMinMaxValues(0, 1)
                f.bar:SetValue(1)
            end
        end
        local kickReady = ns.SpellReady("kick")
        if kickReady then
            f:SetBarColor(1.0, 0.30, 0.24)
        else
            f:SetBarColor(0.55, 0.57, 0.62)
        end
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
