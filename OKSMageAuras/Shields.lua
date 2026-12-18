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
        total = true, dur = 60, art = "crystalR", edge = "crystaledgeR", w = 72, h = 152, textBelow = true, font = 17,
        color = { 0.70, 0.95, 1.00 }, defaults = { x = 130, y = -30 },
    },
    {
        key = "shManaShield", nameId = 1463,
        ids = { 1463, 8494, 8495, 10191, 10192, 10193, 412116, 412118, 412120, 412121, 412122, 412123 },
        total = false, dur = 60, art = "shieldarcL", edge = "shieldarcedgeL", w = 60, h = 128, textBelow = true, font = 15,
        color = { 0.78, 0.45, 1.00 }, defaults = { x = -130, y = -30 },
    },
    {
        key = "shFireWard", nameId = 543, ids = { 543, 8457, 8458, 10223, 10225, 412214, 412218, 412230, 412231, 412232 },
        total = true, dur = 30, art = "ward", edge = "wardedge", mark = "flamemark", w = 56, h = 56, font = 15,
        color = { 1.00, 0.48, 0.12 }, defaults = { x = 128, y = -156 },
    },
    {
        key = "shFrostWard", nameId = 6143, ids = { 6143, 8461, 8462, 10177, 28609, 412202, 412205, 412207, 412209, 412210 },
        total = true, dur = 30, art = "ward", edge = "wardedge", mark = "snowmark", w = 56, h = 56, font = 15,
        color = { 0.36, 0.74, 1.00 }, defaults = { x = -128, y = -156 },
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

-- The shield art, the same choice on every shield (cfg.shArt; nil = the shield's own)
Sh.ART = {
    crystalR = { art = "crystalR", edge = "crystaledgeR", w = 72, h = 152, textBelow = true },
    crystalL = { art = "crystalL", edge = "crystaledgeL", w = 72, h = 152, textBelow = true },
    arcR = { art = "shieldarcR", edge = "shieldarcedgeR", w = 60, h = 128, textBelow = true },
    arcL = { art = "shieldarcL", edge = "shieldarcedgeL", w = 60, h = 128, textBelow = true },
    ward = { art = "ward", edge = "wardedge", w = 56, h = 56 },
}
Sh.ART_LIST = { { "crystalR", "Crystal, right" }, { "crystalL", "Crystal, left" }, { "arcR", "Arc, right" }, { "arcL", "Arc, left" }, { "ward", "Round ward" } }
function Sh.ArtKey(d)
    local v = ns.Cfg(d.key).shArt
    if v and Sh.ART[v] then return v end
    for k, a in pairs(Sh.ART) do if a.art == d.art then return k end end
    return "ward"
end
function Sh.ArtOf(d) return Sh.ART[Sh.ArtKey(d)] end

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

-- Layout: the art box is w x h. Everything (art, glow, numbers) sits in a clipping
-- frame whose top follows an invisible "gate" bar fed with the same amount as the
-- shield bar (range -1..1, twice the clip's height): at 0 the clip has no height, so a
-- broken shield vanishes at once even when the amount is a secret the addon can't read.
local PAD_TOP, PAD_BOTTOM = 22, 26

local function Build(d)
    local cfgArt = MEDIA .. d.art
    local f = CreateFrame("Frame", "OKSMageAuras_" .. d.key, UIParent)
    f:SetSize(d.w, d.h)
    f:SetFrameStrata(ns.Strata())
    f:SetClampedToScreen(true)
    f:Hide()
    f.proc = d

    local H = d.h + PAD_TOP + PAD_BOTTOM
    local gate = CreateFrame("StatusBar", nil, f)
    gate:SetOrientation("VERTICAL")
    gate:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
    gate:SetStatusBarColor(1, 1, 1, 0)
    gate:SetSize(2, H * 2)
    gate:SetPoint("TOP", f, "TOP", 0, PAD_TOP)
    gate:SetMinMaxValues(-1, 1)
    gate:SetValue(1)
    f.gate = gate

    local clip = CreateFrame("Frame", nil, f)
    if clip.SetClipsChildren then clip:SetClipsChildren(true) end
    local wide = 120   -- (room for the widest art and its glow)
    clip:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", -wide, -PAD_BOTTOM)
    clip:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", wide, -PAD_BOTTOM)
    local gt = gate:GetStatusBarTexture()
    if gt then clip:SetPoint("TOP", gt, "TOP") else clip:SetPoint("TOP", f, "TOP", 0, PAD_TOP) end
    f.clip = clip

    local c = CreateFrame("Frame", nil, clip)
    c:SetAllPoints(f)
    f.content = c

    f.glow = c:CreateTexture(nil, "BACKGROUND")
    f.glow:SetTexture(MEDIA .. "glow")
    f.glow:SetSize(d.w * 2.4, d.h * 1.5)
    f.glow:SetPoint("CENTER")
    f.glow:SetBlendMode("ADD")
    local ag = f.glow:CreateAnimationGroup(); ag:SetLooping("BOUNCE")
    local a = ag:CreateAnimation("Alpha"); a:SetFromAlpha(0.15); a:SetToAlpha(0.35); a:SetDuration(1.6); a:SetSmoothing("IN_OUT")
    f.breathe = ag

    -- the empty part: the same art, dim
    f.track = c:CreateTexture(nil, "BORDER")
    f.track:SetTexture(cfgArt)
    f.track:SetAllPoints()

    local bar = CreateFrame("StatusBar", nil, c)
    bar:SetAllPoints()
    bar:SetOrientation("VERTICAL")
    bar:SetStatusBarTexture(cfgArt)
    bar:SetMinMaxValues(0, 1)
    bar:SetValue(1)
    f.bar = bar

    local top = CreateFrame("Frame", nil, c)
    top:SetAllPoints()
    top:SetFrameLevel(bar:GetFrameLevel() + 2)
    f.edge = top:CreateTexture(nil, "ARTWORK")
    f.edge:SetTexture(MEDIA .. d.edge)
    f.edge:SetAllPoints()
    f.edge:SetBlendMode("ADD")
    if d.mark then
        f.mark = top:CreateTexture(nil, "ARTWORK", nil, 1)
        f.mark:SetTexture(MEDIA .. d.mark)
        f.mark:SetSize(d.w * 0.42, d.w * 0.42)
        f.mark:SetPoint("CENTER", f, "CENTER", 0, d.h * 0.2)
        f.mark:SetAlpha(0.55)
    end
    f.amount = top:CreateFontString(nil, "OVERLAY")
    f.amount:SetFont(STANDARD_TEXT_FONT, d.font or 15, "OUTLINE")
    if d.textBelow then
        f.amount:SetPoint("TOP", f, "BOTTOM", 0, -5)
    else
        f.amount:SetPoint("CENTER", f, "CENTER", 0, -d.h * 0.08)
    end
    f.time = top:CreateFontString(nil, "OVERLAY")
    f.time:SetFont(STANDARD_TEXT_FONT, (d.font or 15) - 3, "OUTLINE")
    f.time:SetPoint("BOTTOM", f, "TOP", 0, 6)
    f.time:SetTextColor(1, 1, 1)

    -- bar look: a dark backing and a thin line that drains with the time left
    f.plainBg = c:CreateTexture(nil, "BACKGROUND", nil, 1)
    f.plainBg:SetColorTexture(0, 0, 0, 0.55)
    f.plainBg:SetPoint("TOPLEFT", -1, 1); f.plainBg:SetPoint("BOTTOMRIGHT", 1, -1)
    f.plainBg:Hide()
    f.strip = CreateFrame("StatusBar", nil, c)
    f.strip:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
    f.strip:SetMinMaxValues(0, 1); f.strip:SetValue(1)
    f.stripBg = f.strip:CreateTexture(nil, "BACKGROUND")
    f.stripBg:SetAllPoints(); f.stripBg:SetColorTexture(0, 0, 0, 0.5)
    f.strip.bg = f.stripBg
    f.strip:Hide()

    f.pop = f:CreateAnimationGroup()
    local al = f.pop:CreateAnimation("Alpha"); al:SetFromAlpha(0); al:SetToAlpha(1); al:SetDuration(0.2)

    f.warnPulse = f.time:CreateAnimationGroup(); f.warnPulse:SetLooping("BOUNCE")
    local wp = f.warnPulse:CreateAnimation("Alpha"); wp:SetFromAlpha(0.3); wp:SetToAlpha(1); wp:SetDuration(0.3)

    f.fade = f:CreateAnimationGroup()
    local fa = f.fade:CreateAnimation("Alpha"); fa:SetFromAlpha(1); fa:SetToAlpha(0); fa:SetDuration(0.4)
    f.fade:SetScript("OnFinished", function() f:Hide() f:SetAlpha(1) f.breathe:Stop() end)

    -- mover (same as the alerts)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self) ns.DragStart(self) end)
    f:SetScript("OnDragStop", function(self) ns.DragStop(self, d.key) end)
    f.box = f:CreateTexture(nil, "BACKGROUND", nil, -8)
    f.box:SetAllPoints()
    f.box:SetColorTexture(0.1, 0.6, 1, 0.18)
    f.box:Hide()
    return f
end

-- Feed one amount (a number or a secret) to the bar, the gate and the text
local function SetAmount(f, full, amount, secret)
    pcall(f.bar.SetMinMaxValues, f.bar, 0, full)
    SetVal(f.bar, amount)
    pcall(f.gate.SetValue, f.gate, amount)
    if secret then pcall(f.amount.SetText, f.amount, amount)
    else f.amount:SetText(BreakUpLargeNumbers and BreakUpLargeNumbers(math.floor(amount + 0.5)) or tostring(math.floor(amount + 0.5))) end
end

-- plain bar?, upright?, width, height
function Sh.Look(d)
    local cfg = ns.Cfg(d.key)
    local look = cfg.shLook
    if look ~= "bar" and look ~= "barUp" then local a = Sh.ArtOf(d) return false, false, a.w, a.h end
    local len, thick = U.Clamp(cfg.barW or 120, 30, 400), U.Clamp(cfg.barH or 12, 3, 60)
    if look == "barUp" then return true, true, thick, len end
    return true, false, len, thick
end

-- the thin line under a plain bar: the time left
local function Strip(f, left, total)
    if f.stripOn and left and total and total > 0 then
        left = math.max(0, left)
        f.strip:SetMinMaxValues(0, total); f.strip:SetValue(f.strip.fillUp and total - left or left); f.strip:Show()
    elseif f.strip:IsShown() then f.strip:Hide() end
end

function Sh.Get(d)
    frames[d.key] = frames[d.key] or Build(d)
    return frames[d.key]
end

function Sh.Apply(d)
    local f = Sh.Get(d)
    local cfg = ns.Cfg(d.key)
    local c = cfg.color or d.color
    local light = { c[1] + (1 - c[1]) * 0.6, c[2] + (1 - c[2]) * 0.6, c[3] + (1 - c[3]) * 0.6 }
    -- the look: our shield art, or a plain straight bar (lying or upright)
    local plain, upright, w, h = Sh.Look(d)
    local sa = Sh.ArtOf(d)
    local lookKey = plain and "bar" or ("art:" .. Sh.ArtKey(d))
    if f.lookKey ~= lookKey then
        f.lookKey = lookKey
        local art = plain and "Interface\\Buttons\\WHITE8X8" or (MEDIA .. sa.art)
        f.bar:SetStatusBarTexture(art)
        f.track:SetTexture(art)
        f.edge:SetTexture(MEDIA .. sa.edge)
        f.glow:SetSize(sa.w * 2.4, sa.h * 1.5)
        if f.mark then
            f.mark:SetSize(sa.w * 0.42, sa.w * 0.42)
            f.mark:ClearAllPoints(); f.mark:SetPoint("CENTER", f, "CENTER", 0, sa.h * 0.2)
        end
        f.edge:SetShown(not plain)
        f.glow:SetShown(not plain)
        f.plainBg:SetShown(plain)
        if f.mark then f.mark:SetShown(not plain) end
    end
    f:SetSize(w, h)
    f.gate:SetSize(2, (h + PAD_TOP + PAD_BOTTOM) * 2)
    f.bar:SetOrientation((plain and not upright) and "HORIZONTAL" or "VERTICAL")
    f.amount:ClearAllPoints(); f.time:ClearAllPoints()
    if plain and not upright then
        if h >= 12 then f.amount:SetPoint("CENTER", f, "CENTER", 0, 0) else f.amount:SetPoint("TOP", f, "BOTTOM", 0, -6) end
        f.time:SetPoint("LEFT", f, "RIGHT", 5, 0)
    else
        if sa.textBelow or plain then f.amount:SetPoint("TOP", f, "BOTTOM", 0, -5)
        else f.amount:SetPoint("CENTER", f, "CENTER", 0, -sa.h * 0.08) end
        f.time:SetPoint("BOTTOM", f, "TOP", 0, 6)
    end
    local fs = plain and math.max(9, math.min(d.font or 15, (upright and 15 or (h >= 12 and h - 1 or 13)))) or (d.font or 15)
    f.amount:SetFont(STANDARD_TEXT_FONT, fs, "OUTLINE")
    f.time:SetFont(STANDARD_TEXT_FONT, math.max(9, fs - 3), "OUTLINE")
    f.stripOn = cfg.timeStrip and true or false
    f.strip:ClearAllPoints()
    local sside = U.StripSide(cfg)
    if upright or sside then
        f.strip:SetOrientation("VERTICAL"); f.strip:SetSize(U.StripThick(cfg.timeStrip, nil, cfg), h)
        if sside and sside > 0 then f.strip:SetPoint("LEFT", f, "RIGHT", 3, 0) else f.strip:SetPoint("RIGHT", f, "LEFT", -3, 0) end
    else
        f.strip:SetOrientation("HORIZONTAL"); f.strip:SetSize(w, U.StripThick(cfg.timeStrip, nil, cfg)); f.strip:SetPoint("TOP", f, "BOTTOM", 0, (not plain and sa.textBelow) and -24 or -3)
    end
    U.StripLook(f.strip, cfg, nil, nil, upright or sside)
    f.strip:SetStatusBarColor(light[1], light[2], light[3])
    if not f.stripOn then f.strip:Hide() end
    f.glow:SetVertexColor(c[1], c[2], c[3])
    f.track:SetVertexColor(c[1] * 0.6, c[2] * 0.6, c[3] * 0.6, 0.32)
    local t = f.bar:GetStatusBarTexture()
    local ok = t and CreateColor and t.SetGradient and pcall(t.SetGradient, t, "VERTICAL",
        CreateColor(light[1], light[2], light[3], 1), CreateColor(c[1], c[2], c[3], 1))
    if not ok then f.bar:SetStatusBarColor(c[1], c[2], c[3]) end
    f.edge:SetVertexColor(light[1], light[2], light[3], 0.8)
    if f.mark then f.mark:SetVertexColor(light[1], light[2], light[3]) end
    f.amount:SetTextColor(c[1] + (1 - c[1]) * 0.75, c[2] + (1 - c[2]) * 0.75, c[3] + (1 - c[3]) * 0.75)
    f:SetScale(U.Clamp((ns.db.scale or 1) * (cfg.scale or 1), 0.3, 3))
    f:ClearAllPoints()
    local ps = f:GetScale() or 1   -- offsets count in the frame's own scale; saved places are screen units
    f:SetPoint("CENTER", UIParent, "CENTER", (cfg.x or 0) / ps, (cfg.y or 0) / ps)
    f:EnableMouse(ns.unlocked and true or false)
    f.box:SetShown(ns.unlocked and true or false)
end

local function Show(d, f)
    if f.missing then f.missing = nil f:SetAlpha(1) end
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

-- Known and off cooldown (for the "missing" ghost)
local function Castable(d)
    local id = U.Resolve(d.ids)
    if not id then return false end
    if not (C_Spell and C_Spell.GetSpellCooldown) then return true end
    local info = U.Tbl(U.Call(C_Spell.GetSpellCooldown, id))
    if not info then return true end
    local active, gcd = U.Bool(info.isActive), U.Bool(info.isOnGCD)
    if active == nil then
        local st, du = U.Num(info.startTime), U.Num(info.duration)
        if st and du then active = st > 0 and du > 0 gcd = du <= 1.5 end
    end
    if active == nil then return true end
    return not active or gcd
end

-- The ghost: the empty shield, dim, saying it is missing
local function ShowMissing(d, f)
    Show(d, f)
    f:SetAlpha(0.6)
    pcall(f.bar.SetMinMaxValues, f.bar, 0, 1)
    f.bar:SetValue(0)
    f.gate:SetValue(1)
    f.amount:SetText("|cffff5050missing|r")
    f.strip:Hide()
    f.time:SetText("")
    f.missing = true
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
    local newest, newestAt = nil, -1
    for _, d in ipairs(Sh.DEFS) do
        local s = state[d.key]
        if d.total and s and s.active and (s.castAt or 0) > newestAt then newest, newestAt = d.key, s.castAt or 0 end
    end
    for _, d in ipairs(Sh.DEFS) do
        local cfg = ns.Cfg(d.key)
        local f = Sh.Get(d)
        local s = state[d.key] or {}
        state[d.key] = s
        if ns.unlocked or (ns.testUntil and now < ns.testUntil) then
            local show = cfg.enabled
            if ns.testOnly and not ns.unlocked then show = ns.testOnly == d.key end
            if ns.moveOnly then show = ns.moveOnly == d.key end
            if show then
                Show(d, f)
                local frac = 1
                if ns.testStart and not ns.unlocked then frac = math.max(0.15, 1 - (now - ns.testStart) / 7) end
                SetAmount(f, 1000, 1000 * frac, false)
                local wa = ns.WarnAt(d)
                local tl = ns.testStart and math.max(0, 8 - (now - ns.testStart)) or 42
                Strip(f, ns.unlocked and 1 or tl, ns.unlocked and 1 or 8)
                if wa > 0 and tl <= wa and not ns.unlocked then
                    f.time:SetText(("|cffff3030%d|r"):format(math.ceil(tl)))
                    if not s.fakeWarned and ns.testOnly == d.key then s.fakeWarned = true ns.PlaySound(ns.WarnSound(d), true, d) end
                    ns.Aura.Edge(d, cfg.warnGlow and true or false)
                else
                    f.time:SetText(ns.Opt(d.key, "timers") and ("%d"):format(math.ceil(tl)) or "")
                end
            else
                Hide(d, f, true)
            end
        elseif not cfg.enabled then
            s.fakeWarned = nil
            ns.Aura.Edge(d, false)
            Hide(d, f, true)
        else
            s.fakeWarned = nil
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
                s.warned = nil
                ns.Aura.Edge(d, false)
                if cfg.missing and inCombat and not UnitIsDeadOrGhost("player") and Castable(d) then
                    if not s.missingOn then s.missingOn = true ns.PlaySound(cfg.missingSound or "none", nil, d) end
                    ShowMissing(d, f)
                else
                    s.missingOn = nil
                    if f.missing then f.missing = nil Hide(d, f, true) else Hide(d, f) end
                end
            else
                s.missingOn = nil
                -- the game's total absorb: given to the newest of the shields it counts
                if not U.Has(amount) and d.total and newest == d.key then amount = TotalAbsorbs() end
                if U.Has(amount) then
                    local secret = U.IsSecret(amount)
                    if not secret and amount <= 0 and not inCombat then
                        s.active = false
                        Hide(d, f)
                    else
                        -- the arc's top: the shield as it was cast
                        if s.captureUntil and now < s.captureUntil then s.full = amount end
                        if not secret and (not U.Has(s.full) or (not U.IsSecret(s.full) and amount > s.full)) then s.full = amount end
                        if not U.Has(s.full) then s.full = amount end
                        SetAmount(f, s.full, amount, secret)
                        Show(d, f)
                    end
                else
                    -- no amount: drain with the time
                    local total = s.dur or d.dur
                    f.bar:SetMinMaxValues(0, total)
                    SetVal(f.bar, left or total)
                    f.gate:SetValue(1)
                    f.amount:SetText("")
                    Show(d, f)
                end
                Strip(f, left, s.dur or d.dur)
                local tc = ns.TimeColor(d, left)
                if f.tc ~= tc then
                    f.tc = tc
                    if tc then f.strip:SetStatusBarColor(tc[1], tc[2], tc[3]); f.time:SetTextColor(tc[1], tc[2], tc[3])
                    else f.time:SetTextColor(1, 1, 1); Sh.Apply(d) end
                end
                -- running out
                local wa = ns.WarnAt(d)
                local warning = left and wa > 0 and left <= wa
                if warning and not s.warned then s.warned = true ns.PlaySound(ns.WarnSound(d), nil, d) end
                if not warning then s.warned = nil end
                ns.Aura.Edge(d, (warning and cfg.warnGlow) and true or false)
                if f:IsShown() then
                    if warning then
                        f.time:SetText(("|cffff3030%d|r"):format(math.ceil(left)))
                        if not f.warnPulse:IsPlaying() then f.warnPulse:Play() end
                    else
                        f.time:SetText(left and ns.Opt(d.key, "timers") and ("%d"):format(math.ceil(left)) or "")
                        f.warnPulse:Stop()
                    end
                end
            end
        end
    end
end

function Sh.ApplyAll()
    for _, d in ipairs(Sh.DEFS) do Sh.Apply(d) ns.Park(Sh.Get(d), d) end
end

function Sh.HideAll()
    for _, d in ipairs(Sh.DEFS) do
        if frames[d.key] then Hide(d, frames[d.key], true) end
    end
end
