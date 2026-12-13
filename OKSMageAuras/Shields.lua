-- OKS Mage Auras: shield arcs. One glowing arc per shield (Ice Barrier, Mana Shield,
-- Fire Ward, Frost Ward) that drains as the shield absorbs damage, with the amount
-- left and the time left.
--
-- Where the amount comes from:
--   * out of combat: the shield's own buff (its points[1]), a plain number;
--   * in combat: the game's total absorb (UnitGetTotalAbsorbs), which Forever may hand
--     back as a secret. A secret can't be read or compared by an addon, but StatusBar
--     values and FontString texts accept it as it is, so the arc and number still show
--     the real amount. The game gives one total for Ice Barrier and both Wards (Mana
--     Shield is not in it), so it is used only while one of those three is up.
--   * otherwise (Mana Shield in combat): the arc drains with the time left.
-- The time left is counted from your own cast (readable in combat) and corrected by the
-- buff out of combat.
local ADDON, ns = ...
local U, A = ns.U, ns.Aura

local Sh = {}
ns.Shields = Sh

local MEDIA = "Interface\\AddOns\\" .. ADDON .. "\\Media\\Textures\\"
local GetTime = GetTime

Sh.DEFS = {
    {
        key = "shIceBarrier", nameId = 11426, ids = { 11426, 13031, 13032, 13033, 1213278 },
        total = true, dur = 60, art = "icearc", side = "R", color = { 0.55, 0.85, 1.0 },
        defaults = { x = 120, y = -10 },
    },
    {
        key = "shManaShield", nameId = 1463,
        ids = { 1463, 8494, 8495, 10191, 10192, 10193, 412116, 412118, 412120, 412121, 412122, 412123 },
        total = false, dur = 60, art = "arc", side = "L", color = { 0.62, 0.45, 1.0 },
        defaults = { x = -120, y = -10 },
    },
    {
        key = "shFireWard", nameId = 543, ids = { 543, 8457, 8458, 10223, 10225, 412214, 412218, 412230, 412231, 412232 },
        total = true, dur = 30, art = "arc", side = "R", color = { 1.0, 0.5, 0.12 },
        defaults = { x = 175, y = -10 },
    },
    {
        key = "shFrostWard", nameId = 6143, ids = { 6143, 8461, 8462, 10177, 28609, 412202, 412205, 412207, 412209, 412210 },
        total = true, dur = 30, art = "icearc", side = "L", color = { 0.4, 0.75, 1.0 },
        defaults = { x = -175, y = -10 },
    },
}
Sh.BY = {}
for _, d in ipairs(Sh.DEFS) do
    Sh.BY[d.key] = d
    d.idSet = {}
    for _, id in ipairs(d.ids) do d.idSet[id] = true end
    d.kind = "shield"
    -- shields share the settings table with the alerts (ns.Cfg)
    ns.PROC_BY[d.key] = d
end

local frames, state = {}, {}

local function SetVal(bar, v)
    local smooth = Enum and Enum.StatusBarInterpolation and Enum.StatusBarInterpolation.ExponentialEaseOut
    if not (smooth and pcall(bar.SetValue, bar, v, smooth)) then pcall(bar.SetValue, bar, v) end
end

local function Short(v)
    if v >= 10000 then return ("%.0fk"):format(v / 1000) end
    if v >= 1000 then return ("%.1fk"):format(v / 1000) end
    return tostring(math.floor(v + 0.5))
end

local function Build(d)
    local f = CreateFrame("Frame", "OKSMageAuras_" .. d.key, UIParent)
    f:SetSize(110, 110)
    f:SetFrameStrata("MEDIUM")
    f:SetClampedToScreen(true)
    f:Hide()
    f.proc = d
    local art = MEDIA .. d.art .. d.side

    f.glow = f:CreateTexture(nil, "BACKGROUND")
    f.glow:SetTexture(art)
    f.glow:SetAllPoints()
    f.glow:SetBlendMode("ADD")
    local ag = f.glow:CreateAnimationGroup(); ag:SetLooping("BOUNCE")
    local a = ag:CreateAnimation("Alpha"); a:SetFromAlpha(0.12); a:SetToAlpha(0.35); a:SetDuration(1.4); a:SetSmoothing("IN_OUT")
    f.breathe = ag

    local bar = CreateFrame("StatusBar", nil, f)
    bar:SetAllPoints()
    bar:SetOrientation("VERTICAL")
    bar:SetStatusBarTexture(art)
    bar:SetMinMaxValues(0, 1)
    bar:SetValue(1)
    local t = bar:GetStatusBarTexture()
    if t then t:SetBlendMode("ADD") end
    f.bar = bar

    local top = CreateFrame("Frame", nil, f)
    top:SetAllPoints()
    top:SetFrameLevel(bar:GetFrameLevel() + 2)
    local outer = d.side == "R" and "RIGHT" or "LEFT"
    f.icon = top:CreateTexture(nil, "OVERLAY")
    f.icon:SetSize(20, 20)
    f.icon:SetPoint("BOTTOM", f, "BOTTOM", d.side == "R" and 18 or -18, -14)
    f.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    f.amount = top:CreateFontString(nil, "OVERLAY")
    f.amount:SetFont(STANDARD_TEXT_FONT, 14, "OUTLINE")
    f.amount:SetPoint("TOP", f.icon, "BOTTOM", 0, -1)
    f.time = top:CreateFontString(nil, "OVERLAY")
    f.time:SetFont(STANDARD_TEXT_FONT, 11, "OUTLINE")
    f.time:SetPoint("BOTTOM", f, "TOP", d.side == "R" and 18 or -18, 2)
    f.time:SetTextColor(0.85, 0.85, 0.85)

    f.pop = f:CreateAnimationGroup()
    local s = f.pop:CreateAnimation("Scale")
    if s.SetScaleFrom then s:SetScaleFrom(0.6, 1.3); s:SetScaleTo(1, 1) else s:SetScale(1, 1) end
    s:SetDuration(0.25); s:SetSmoothing("OUT")
    local al = f.pop:CreateAnimation("Alpha"); al:SetFromAlpha(0); al:SetToAlpha(1); al:SetDuration(0.2)

    f.fade = f:CreateAnimationGroup()
    local fa = f.fade:CreateAnimation("Alpha"); fa:SetFromAlpha(1); fa:SetToAlpha(0); fa:SetDuration(0.4)
    f.fade:SetScript("OnFinished", function() f:Hide() f:SetAlpha(1) f.breathe:Stop() end)

    -- mover (same as the alerts)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self) if ns.unlocked then self:StartMoving() end end)
    f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() ns.SavePosition(d.key, self) end)
    f.box = f:CreateTexture(nil, "BACKGROUND", nil, -8)
    f.box:SetAllPoints()
    f.box:SetColorTexture(0.1, 0.6, 1, 0.18)
    f.box:Hide()
    return f
end

function Sh.Get(d)
    frames[d.key] = frames[d.key] or Build(d)
    return frames[d.key]
end

function Sh.Apply(d)
    local f = Sh.Get(d)
    local cfg = ns.Cfg(d.key)
    local c = d.color
    f.glow:SetVertexColor(c[1], c[2], c[3])
    f.bar:SetStatusBarColor(c[1], c[2], c[3])
    f.amount:SetTextColor(math.min(1, c[1] + 0.3), math.min(1, c[2] + 0.3), math.min(1, c[3] + 0.3))
    f.icon:SetTexture(U.SpellIcon(U.Resolve(d.ids) or d.nameId) or ns.FALLBACK_ICON)
    f:SetScale(U.Clamp((ns.db.scale or 1) * (cfg.scale or 1), 0.3, 3))
    f:ClearAllPoints()
    f:SetPoint("CENTER", UIParent, "CENTER", cfg.x or 0, cfg.y or 0)
    f:EnableMouse(ns.unlocked and true or false)
    f.box:SetShown(ns.unlocked and true or false)
end

local function Show(d, f)
    if not f:IsShown() or f.fade:IsPlaying() then
        f.fade:Stop()
        f:SetAlpha(1)
        f:Show()
        f.pop:Play()
        f.breathe:Play()
    end
end

local function Hide(d, f, instant)
    if not f:IsShown() then return end
    if instant then f.fade:Stop() f:Hide() f.breathe:Stop() return end
    if not f.fade:IsPlaying() then f.fade:Play() end
end

-- The shield's buff: active, amount (plain), expiration, duration
local function ReadAura(d)
    if not (C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID) then return nil end
    local hidden = false
    for i = #d.ids, 1, -1 do
        local ok, a = pcall(C_UnitAuras.GetPlayerAuraBySpellID, d.ids[i])
        if not ok or U.IsSecret(a) then
            hidden = true
        elseif type(a) == "table" then
            local amount
            local pts = U.Tbl(a.points)
            if pts then amount = U.Num(pts[1]) end
            return true, amount, U.Num(a.expirationTime), U.Num(a.duration)
        end
    end
    if hidden then return nil end
    return false
end

local function TotalAbsorbs()
    if not UnitGetTotalAbsorbs then return nil end
    local ok, v = pcall(UnitGetTotalAbsorbs, "player")
    if not ok then return nil end
    return v   -- a number or a secret
end

function Sh.OnCast(spellID)
    for _, d in ipairs(Sh.DEFS) do
        if d.idSet[spellID] then
            local s = state[d.key] or {}
            state[d.key] = s
            s.active, s.castAt, s.full, s.exp = true, GetTime(), nil, nil
            s.captureUntil = GetTime() + 0.5
        end
    end
end

function Sh.Tick(now, inCombat)
    if not ns.db then return end
    -- how many shields that the total counts are up (only one: the total is that one's)
    local totalUp = 0
    for _, d in ipairs(Sh.DEFS) do
        local s = state[d.key]
        if d.total and s and s.active then totalUp = totalUp + 1 end
    end
    for _, d in ipairs(Sh.DEFS) do
        local cfg = ns.Cfg(d.key)
        local f = Sh.Get(d)
        local s = state[d.key] or {}
        state[d.key] = s
        if ns.unlocked or (ns.testUntil and now < ns.testUntil) then
            local show = cfg.enabled
            if ns.testOnly and not ns.unlocked then show = ns.testOnly == d.key end
            if show then
                Show(d, f)
                f.bar:SetMinMaxValues(0, 1000); SetVal(f.bar, 650)
                f.amount:SetText("650"); f.time:SetText("42s")
            else
                Hide(d, f, true)
            end
        elseif not cfg.enabled then
            Hide(d, f, true)
        else
            local on, amount, exp, dur = ReadAura(d)
            if on == true then
                s.active = true
                if exp and exp > 0 then s.exp = exp end
                if dur and dur > 0 then s.dur = dur end
            elseif on == false and not inCombat then
                s.active = false
            end
            -- time left from the cast (or the buff)
            local left
            if s.active then
                local endAt = s.exp or (s.castAt and s.castAt + (s.dur or d.dur))
                if endAt then
                    left = endAt - now
                    if left <= 0 then s.active, left = false, nil end
                end
            end
            if not s.active then
                Hide(d, f)
            else
                if amount == nil and d.total and totalUp == 1 then amount = TotalAbsorbs() end
                if amount ~= nil then
                    local secret = U.IsSecret(amount)
                    if not secret and amount <= 0 and not inCombat then
                        s.active = false
                        Hide(d, f)
                    else
                        -- the arc's top: the shield as it was cast
                        if s.captureUntil and now < s.captureUntil then s.full = amount end
                        if not secret and (s.full == nil or (not U.IsSecret(s.full) and amount > s.full)) then s.full = amount end
                        if s.full == nil then s.full = amount end
                        pcall(f.bar.SetMinMaxValues, f.bar, 0, s.full)
                        SetVal(f.bar, amount)
                        if secret then pcall(f.amount.SetText, f.amount, amount) else f.amount:SetText(Short(amount)) end
                        Show(d, f)
                    end
                else
                    -- no amount: drain with the time
                    local total = s.dur or d.dur
                    f.bar:SetMinMaxValues(0, total)
                    SetVal(f.bar, left or total)
                    f.amount:SetText("")
                    Show(d, f)
                end
                if f:IsShown() then
                    f.time:SetText(left and ns.db.timers and ("%ds"):format(math.ceil(left)) or "")
                end
            end
        end
    end
end

function Sh.ApplyAll()
    for _, d in ipairs(Sh.DEFS) do Sh.Apply(d) end
end

function Sh.HideAll()
    for _, d in ipairs(Sh.DEFS) do
        if frames[d.key] then Hide(d, frames[d.key], true) end
    end
end
