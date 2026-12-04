-------------------------------------------------------------------------------
-- Sigil - Summon Hawk (hunters, player frame): a timer for each hawk out,
-- two at most.
--
-- Each hawk takes one of the game's totem slots (the game's totem bar shows
-- them under the portrait). PLAYER_TOTEM_UPDATE fires when one comes or
-- goes. In combat everything a slot says is secret: the timers run from the
-- slot's duration object, and the game itself moves the bar, the cooldown
-- swipe and the time text.
--
-- Two places, one per hawk. A hawk keeps its place until it leaves; a new
-- one takes the first free place.
-------------------------------------------------------------------------------

local _, ns = ...
local L = ns.L
local S = ns.S

local PLACES = 2            -- hawks out at once
local ICON = 132158         -- the hawk's icon
local SAMPLE = { 0.65, 0.3 }   -- test mode: how full each sample bar is
local SAMPLE_LEFT = { 12, 5 }  -- and its time left

local function IsHunter()
    local _, class = UnitClass("player")
    return class == "HUNTER"
end

local function NumSlots()
    return MAX_TOTEMS or 4
end

-- The hawk in this totem slot: its duration object, and whether the slot is
-- taken and its time zero (nil: no hawk). A killed hawk leaves its slot taken
-- with no time. Out of combat the slot reads in full; in combat "taken" and
-- "zero" are secret, so they come back as they are and the game uses them to
-- show or hide the place (an empty slot has no duration object at all).
local function HawkIn(slot)
    local have, _, _, duration = GetTotemInfo(slot)
    if not S(have) then
        if not have then return nil end
        if not S(duration) and (type(duration) ~= "number" or duration <= 0) then return nil end
    end
    local ok, dur = pcall(GetTotemDuration, slot)
    if not ok or not dur then return nil end
    local zok, zero = pcall(dur.IsZero, dur)
    if not zok then zero = nil end
    if not S(zero) and zero then return nil end
    return dur, have, zero
end

-------------------------------------------------------------------------------
-- Drawing
-------------------------------------------------------------------------------
local function BuildPlace(h)
    local e = CreateFrame("Frame", nil, h)
    -- everything drawn, in one frame: a hawk with no time fades it out
    e.body = CreateFrame("Frame", nil, e)
    e.body:SetAllPoints()
    -- the bar in its box
    e.box = CreateFrame("Frame", nil, e.body, "BackdropTemplate")
    e.bar = CreateFrame("StatusBar", nil, e.box)
    e.bar.bg = e.bar:CreateTexture(nil, "BACKGROUND")
    e.bar.bg:SetAllPoints()
    -- the icon in its box, with the cooldown swipe
    e.iconBox = CreateFrame("Frame", nil, e.body, "BackdropTemplate")
    e.icon = e.iconBox:CreateTexture(nil, "ARTWORK")
    e.icon:SetTexture(ICON)
    e.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    e.cd = CreateFrame("Cooldown", nil, e.iconBox, "CooldownFrameTemplate")
    e.cd:SetAllPoints(e.icon)
    e.cd:SetDrawEdge(false)
    e.cd:SetHideCountdownNumbers(true)
    -- the time text, above the bar and the icon
    e.over = CreateFrame("Frame", nil, e.body)
    e.over:SetAllPoints()
    e.time = e.over:CreateFontString(nil, "OVERLAY")
    if C_DurationUtil and C_DurationUtil.CreateDurationTextBinding then
        local ok, b = pcall(C_DurationUtil.CreateDurationTextBinding)
        if ok and b and pcall(b.SetFontString, b, e.time) then e.binding = b end
    end
    return e
end

-- Stops a place's timers (SetValue takes the bar back from the game's timer)
local function Stop(e)
    e.slot, e.have, e.zero = nil, nil, nil
    e.bar:SetMinMaxValues(0, 1)
    e.bar:SetValue(0)
    e.cd:Clear()
    if e.binding then e.binding:Disable() end
    e.time:SetText("")
end

-- Starts a place's timers from the slot's duration object
local function Run(h, e, slot, dur, have, zero)
    local c = h.cfg
    if e.slot ~= slot then e.since = GetTime() end
    e.slot, e.have, e.zero = slot, have, zero
    if h.showBar then
        local dir = c.fillUp and Enum.StatusBarTimerDirection.ElapsedTime or Enum.StatusBarTimerDirection.RemainingTime
        if not pcall(e.bar.SetTimerDuration, e.bar, dur, Enum.StatusBarInterpolation.Immediate, dir) then
            e.bar:SetMinMaxValues(0, 1)
            e.bar:SetValue(1)
        end
    end
    if h.showIcon and c.swipe then pcall(e.cd.SetCooldownFromDurationObject, e.cd, dur) end
    if e.binding then
        if c.text and pcall(e.binding.SetDuration, e.binding, dur) then
            e.binding:Enable()
        else
            e.binding:Disable()
        end
    end
end

-- Test mode: sample timers (plain values, set here)
local function Sample(h, e, i)
    local c = h.cfg
    e.slot, e.have, e.zero = nil, nil, nil
    if e.binding then e.binding:Disable() end
    e.bar:SetMinMaxValues(0, 1)
    e.bar:SetValue(c.fillUp and 1 - SAMPLE[i] or SAMPLE[i])
    e.cd:Clear()
    if h.showIcon and c.swipe then e.cd:SetCooldown(GetTime() - 18 * (1 - SAMPLE[i]), 18) end
    e.time:SetText(c.text and ns.FormatTime(h.timeRules, SAMPLE_LEFT[i]) or "")
end

-- Shows each place: a hawk, an empty place (if asked) or nothing. In combat
-- a killed hawk is known only to the game: the secret "taken" and "zero"
-- set the alpha, so its place looks empty (or hides) until the slot clears.
local function Show(h)
    local c = h.cfg
    local off = c.showEmpty and c.emptyAlpha or 0
    for _, e in ipairs(h.places) do
        local busy = e.slot ~= nil or ns.testMode
        e:SetShown(busy or c.showEmpty)
        if not busy then
            e:SetAlpha(c.emptyAlpha)
        elseif not (S(e.have) and pcall(e.SetAlphaFromBoolean, e, e.have, 1, off)) then
            e:SetAlpha(1)
        end
        if not (busy and S(e.zero) and pcall(e.body.SetAlphaFromBoolean, e.body, e.zero, off, 1)) then
            e.body:SetAlpha(1)
        end
    end
end

-- The place showing this slot's hawk (nil: none)
local function Holder(h, slot)
    for _, e in ipairs(h.places) do
        if e.slot == slot then return e end
    end
end

-- A hawk in its place, or the first free one (its timer set again: a slot
-- can hold a new hawk without being emptied first). No free place: a killed
-- hawk still holds one (known only to the game in combat), and the oldest
-- place gives way.
local function Place(h, slot, dur, have, zero)
    local e = Holder(h, slot)
    if not e then
        local oldest
        for _, p in ipairs(h.places) do
            if not p.slot then e = p break end
            if not oldest or p.since < oldest.since then oldest = p end
        end
        e = e or oldest
    end
    if e then Run(h, e, slot, dur, have, zero) end
end

-- Hawks still without a place (one came while both places were taken)
local function FillFree(h)
    for s = 1, NumSlots() do
        if not Holder(h, s) then
            local dur, have, zero = HawkIn(s)
            if dur then Place(h, s, dur, have, zero) end
        end
    end
end

-- slot: the one that changed (the event says it); nil: every slot (load,
-- end of combat, new settings, leaving test mode). Places are freed before
-- they are filled, so a hawk never waits for a place that is leaving.
local found, foundHave, foundZero = {}, {}, {}
local function Refresh(f, slot)
    local h = f.hawks
    if not (h and f.hawksOn) or ns.testMode then return end
    if type(slot) == "number" and not S(slot) then
        local dur, have, zero = HawkIn(slot)
        if dur then
            Place(h, slot, dur, have, zero)
        else
            local e = Holder(h, slot)
            if e then
                Stop(e)
                FillFree(h)
            end
        end
    else
        for s = 1, NumSlots() do
            local dur, have, zero = HawkIn(s)
            found[s], foundHave[s], foundZero[s] = dur or false, have, zero
        end
        for _, e in ipairs(h.places) do
            if e.slot and not found[e.slot] then Stop(e) end
        end
        for s = 1, NumSlots() do
            if found[s] then Place(h, s, found[s], foundHave[s], foundZero[s]) end
            found[s], foundHave[s], foundZero[s] = false, nil, nil
        end
    end
    Show(h)
end

-- One place: the bar with the icon on a side, or the icon alone
local function LayoutPlace(h, e, w, ht)
    local c, st = h.cfg, h.cfg.style
    e:SetSize(w, ht)
    e.box:SetShown(h.showBar)
    e.iconBox:SetShown(h.showIcon)
    local holder = e.iconBox
    if h.showBar then
        local side = c.shows == "bars" and c.barIcon or "none"
        local iw = side ~= "none" and ht or 0
        e.iconBox:ClearAllPoints()
        e.box:ClearAllPoints()
        if side == "RIGHT" then
            e.box:SetPoint("TOPLEFT")
            e.box:SetPoint("BOTTOMRIGHT", -iw, 0)
            e.iconBox:SetPoint("TOPRIGHT")
        else
            e.box:SetPoint("TOPLEFT", iw, 0)
            e.box:SetPoint("BOTTOMRIGHT")
            e.iconBox:SetPoint("TOPLEFT")
        end
        e.iconBox:SetSize(ht, ht)
        ns.StyleBox(e.box, st, e.bar)
        ns.StyleBar(e.bar, st)
        local col = c.colors[e.index] or c.colors[1]
        ns.PaintBar(e.bar, st, col.r, col.g, col.b)
        holder = e.box
    else
        e.iconBox:ClearAllPoints()
        e.iconBox:SetAllPoints()
    end
    if h.showIcon then ns.StyleBox(e.iconBox, st, e.icon) end
    e.cd:SetShown(c.swipe and true or false)

    -- the time text, on the bar or on the icon
    local tp = c.textPos[c.shows] or c.textPos.bars
    local size = h.showBar and ns.AutoSize("short", ht) or ns.AutoSize("icon", ht)
    ns.StyleText(e.time, c.textStyle, size)
    e.time:ClearAllPoints()
    e.time:SetPoint(tp.point, holder, tp.relPoint, tp.x, tp.y)
    e.time:SetShown(c.text and true or false)
    e.over:SetFrameLevel(math.max(e.box:GetFrameLevel(), e.cd:GetFrameLevel()) + 2)
    if e.binding then
        if h.formatter then pcall(e.binding.SetFormatter, e.binding, h.formatter) end
    end
end

-- The game's word on the totem slots: one slot that changed, or all of them
-- after a load and at the end of combat (a killed hawk's slot reads plainly
-- again). Listened to only while the timers are on.
local watcher = CreateFrame("Frame")
watcher:SetScript("OnEvent", function(_, event, slot)
    local f = ns.frames and ns.frames.player
    if f then Refresh(f, event == "PLAYER_TOTEM_UPDATE" and slot or nil) end
end)

local function Listen(on)
    if on then
        watcher:RegisterEvent("PLAYER_TOTEM_UPDATE")
        watcher:RegisterEvent("PLAYER_ENTERING_WORLD")
        watcher:RegisterEvent("PLAYER_REGEN_ENABLED")
    else
        watcher:UnregisterAllEvents()
    end
end

-- The two places, the second one beside the first in the grow direction
local STEP = { DOWN = { 0, -1 }, UP = { 0, 1 }, RIGHT = { 1, 0 }, LEFT = { -1, 0 } }

function ns.LayoutHawks(f)
    if f.unit ~= "player" then return end
    local c = f.cfg.hawks
    f.hawksOn = (c and c.enabled and IsHunter()) and true or false
    Listen(f.hawksOn)
    if not f.hawksOn then
        if f.hawks then
            for _, e in ipairs(f.hawks.places) do Stop(e) end
            f.hawks:Hide()
        end
        return
    end
    local h = f.hawks
    if not h then
        h = CreateFrame("Frame", nil, f)
        h.places = {}
        for i = 1, PLACES do
            h.places[i] = BuildPlace(h)
            h.places[i].index = i
        end
        f.hawks = h
    end
    h.cfg = c
    h.showBar = c.shows == "bars"
    h.showIcon = c.shows == "icons" or c.barIcon ~= "none"
    h.timeRules = ns.TimeRules(c.timeFmt)
    h.formatter = ns.NativeTimeFormatter(c.timeFmt)

    local w, ht
    if h.showBar then
        w, ht = c.width and c.width > 0 and c.width or ns.FrameWidth(f), c.height
    else
        w, ht = c.iconSize, c.iconSize
    end
    local step = STEP[c.grow] or STEP.DOWN
    local gap = c.gap or 0
    local sx, sy = step[1] * (w + gap), step[2] * (ht + gap)
    -- the piece covers both places, wherever the second one goes
    h:SetSize(w + math.abs(sx) * (PLACES - 1), ht + math.abs(sy) * (PLACES - 1))
    local ox, oy = sx < 0 and -sx * (PLACES - 1) or 0, sy > 0 and -sy * (PLACES - 1) or 0
    for i, e in ipairs(h.places) do
        LayoutPlace(h, e, w, ht)
        e:ClearAllPoints()
        e:SetPoint("TOPLEFT", h, "TOPLEFT", ox + sx * (i - 1), oy + sy * (i - 1))
    end
    ns.PlacePiece(f, "hawks", L["Summon Hawk"], h, c)
    h:Show()
    -- new settings: the samples or the hawks out drawn again
    local wasTest = h.test
    h.test = nil
    if ns.testMode then
        ns.UpdateHawks(f)
    else
        if wasTest then
            for _, e in ipairs(h.places) do Stop(e) end
        end
        Refresh(f)
    end
end

-- Test mode shows both places with sample timers; leaving it reads the
-- hawks out again. Otherwise nothing: the hawks follow the game's events.
function ns.UpdateHawks(f)
    local h = f.hawks
    if f.unit ~= "player" or not h or not f.hawksOn then return end
    if ns.testMode then
        if h.test then return end
        h.test = true
        for i, e in ipairs(h.places) do Sample(h, e, i) end
        Show(h)
    elseif h.test then
        h.test = nil
        for _, e in ipairs(h.places) do Stop(e) end
        Refresh(f)
    end
end

-- Whether the game's totem bar (the hawk icons under the portrait) is hidden
function ns.HawksHideBlizzard(f)
    local c = f.cfg.hawks
    return c and c.enabled and c.hideBlizzard and IsHunter() or false
end
