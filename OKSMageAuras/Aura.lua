-- OKS Mage Auras: the animated alerts.
--
-- Each alert is a layered emblem drawn from our own textures (Media/Textures, made by
-- tools/make_textures.py), tinted per school and animated with the game's animation
-- system: a pop on show, slow counter-rotating rings, a breathing glow, flickering
-- flames or twinkling sparks, side wings, and a faster pulse at full stacks.
local ADDON, ns = ...
local U = ns.U

local A = {}
ns.Aura = A

local MEDIA = "Interface\\AddOns\\" .. ADDON .. "\\Media\\Textures\\"
local ROUND_MASK = "Interface\\CharacterFrame\\TempPortraitAlphaMask"

A.COLORS = {
    arcane     = { 0.72, 0.45, 1.00,  0.93, 0.80, 1.00 },
    arcaneBlue = { 0.35, 0.65, 1.00,  0.78, 0.90, 1.00 },
    fire       = { 1.00, 0.45, 0.08,  1.00, 0.86, 0.32 },
    frost      = { 0.45, 0.82, 1.00,  0.88, 0.97, 1.00 },
    gold       = { 1.00, 0.76, 0.22,  1.00, 0.95, 0.70 },
}

-- outer / inner ring textures, rotation periods (seconds, negative = the other way),
-- particle style, and the inner ring's flicker
A.LOOKS = {
    arcane = { outer = "runes",   inner = "sigil",     rotOuter = 16, rotInner = -24, particle = "twinkle" },
    fire   = { outer = "flames",  inner = "flames2",   rotOuter = 24, rotInner = -18, particle = "embers", flicker = true },
    frost  = { outer = "icering", inner = "snowflake", rotOuter = 30, rotInner = -40, particle = "twinkle", breathe = true },
    gold   = { outer = "ring",    inner = "runes",     rotOuter = 0,  rotInner = 20,  particle = "twinkle", breathe = true },
}

local alerts = {}
A.alerts = alerts

----------------------------------------------------------------------
-- Animation helpers (work with older and newer method names)
----------------------------------------------------------------------
-- Animations made while `rec` is set are remembered with their base timing, so the
-- per-alert animation speed can rescale them later (A.Apply)
local rec
local function Rec(a, dur, delay)
    if rec then rec[#rec + 1] = { a = a, dur = dur, delay = delay } end
    return a
end

local function Scale(ag, from, to, dur, order, smoothing)
    local a = ag:CreateAnimation("Scale")
    if a.SetScaleFrom then
        a:SetScaleFrom(from, from); a:SetScaleTo(to, to)
    elseif a.SetFromScale then
        a:SetFromScale(from, from); a:SetToScale(to, to)
    else
        a:SetScale(to / from, to / from)
    end
    a:SetDuration(dur)
    if order then a:SetOrder(order) end
    if smoothing then a:SetSmoothing(smoothing) end
    return Rec(a, dur)
end

local function Alpha(ag, from, to, dur, order, delay)
    local a = ag:CreateAnimation("Alpha")
    a:SetFromAlpha(from); a:SetToAlpha(to); a:SetDuration(dur)
    if order then a:SetOrder(order) end
    if delay then a:SetStartDelay(delay) end
    return Rec(a, dur, delay)
end

local function Spin(tex, period)
    if not period or period == 0 then return nil end
    local ag = tex:CreateAnimationGroup()
    ag:SetLooping("REPEAT")
    local a = ag:CreateAnimation("Rotation")
    a:SetDegrees(period > 0 and -360 or 360)
    a:SetDuration(math.abs(period))
    Rec(a, math.abs(period))
    return ag
end

local function Tex(parent, layer, sub, file, size, blend)
    local t = parent:CreateTexture(nil, layer, nil, sub or 0)
    t:SetTexture(MEDIA .. file)
    t:SetSize(size, size)
    t:SetPoint("CENTER")
    if blend ~= false then t:SetBlendMode("ADD") end
    return t
end

----------------------------------------------------------------------
-- Building one alert
----------------------------------------------------------------------
-- The stack marks of a proc: dots or bar sections, any direction (see ns.Pip)
-- Seconds left on a proc: the real time when it can be read, else the last seconds
-- the addon counts itself (nil = not known)
function A.TimeLeft(state)
    local t = state.timer
    if t and t.durationObject == nil and t.start and t.dur and not U.IsSecret(t.start) and not U.IsSecret(t.dur) then
        return math.max(0, t.start + t.dur - GetTime())
    end
    return state.warnLeft
end

-- The time strip of any proc: a line under the icon (or under its marks), or an arc
function A.LayoutStrip(f, p)
    local v = ns.Cfg(p.key).timeStrip
    if U.StripArc(f.strip, f.strip.bg, v, f, f.isz, ns.Cfg(p.key)) then
        U.StripLook(f.strip, ns.Cfg(p.key), U.ArcSide(v))
        return
    end
    U.StripPlain(f.strip, f.strip.bg)
    if f.pips then return end   -- with marks, LayoutPips placed it
    local cfg = ns.Cfg(p.key)
    local thick = U.StripThick(v, nil, cfg)
    local side = U.StripSide(cfg)
    f.strip:ClearAllPoints()
    if side then
        -- upright, beside the icon
        f.strip:SetOrientation("VERTICAL")
        f.strip:SetSize(thick, f.isz + 8)
        f.strip:SetPoint("CENTER", f, "CENTER", side * (f.isz / 2 + 7 + thick / 2), 0)
        U.StripLook(f.strip, cfg, nil, nil, true)
        return
    end
    f.strip:SetOrientation("HORIZONTAL")
    f.strip:SetSize(f.isz + 8, thick)
    f.strip:SetPoint("TOP", f, "CENTER", 0, -(f.isz / 2 + 7))
    U.StripLook(f.strip, cfg)
end

function A.LayoutPips(f, p)
    if not f.pips then return end
    local minX, maxX, minY, maxY, vert, arc
    for i, d in ipairs(f.pips) do
        local x, y, w, h, over, vertical, n, step, shape, side, slice = ns.Pip(p, i)
        local ax, ay = 0, -f.pipOff
        if vertical then ax, ay = f.pipOff + 4, 0 end
        if side then ax = side * (f.pipOff + 4) end
        for _, t in ipairs({ d.bg, d.lit }) do
            local lit = t == d.lit
            if t.SetTexCoord then t:SetTexCoord(0, 1, 0, 1) end
            if shape == "arc" then
                t:SetTexture(MEDIA .. (side < 0 and "stackarcL" or "stackarcR"))
                local k = slice
                t:SetTexCoord(0, 1, 1 - k / n, 1 - (k - 1) / n)
            elseif ns.PIP_ART[shape] then t:SetTexture(MEDIA .. ns.PIP_ART[shape])
            elseif shape == "dot" then t:SetTexture(MEDIA .. (lit and "pip" or "pipring")) else t:SetColorTexture(1, 1, 1, 1) end
            if t.SetRotation then t:SetRotation(shape == "diamond" and math.pi / 4 or 0) end
            local g = shape == "dot" and (lit and 1.13 or 1.2) or ((shape == "bar" or shape == "arc" or ns.PIP_ART[shape]) and 1 or 0.85)
            t:SetSize(w * g, h * g)
            t:ClearAllPoints(); t:SetPoint("CENTER", f, "CENTER", ax + x, ay + y)
        end
        d.off = over or nil          -- past the goal: not drawn
        d.dim = shape ~= "dot"
        vert, arc = vertical, shape == "arc"
        if not over then
            local g = shape == "dot" and 1.2 or ((shape == "bar" or shape == "arc" or ns.PIP_ART[shape]) and 1 or 0.85)
            local hw, hh = w * g / 2, h * g / 2
            minX, maxX = math.min(minX or ax + x - hw, ax + x - hw), math.max(maxX or ax + x + hw, ax + x + hw)
            minY, maxY = math.min(minY or ay + y - hh, ay + y - hh), math.max(maxY or ay + y + hh, ay + y + hh)
        end
    end
    -- from the icon outwards: marks, then the time strip, then the label; each placed
    -- past the real edge of the one before, whatever the mark and its size
    local tsv = ns.Cfg(p.key).timeStrip
    local thick = U.StripThick(tsv, ns.Cfg(p.key).pipSize, ns.Cfg(p.key))
    local low = -(f.isz / 2 + 7)
    local lineOn = tsv and not U.StripIsArc(tsv)
    U.StripPlain(f.strip, f.strip.bg)
    f.strip:SetOrientation("HORIZONTAL")
    f.strip:ClearAllPoints()
    local side = U.StripSide(ns.Cfg(p.key))
    if side then
        -- upright, beside the icon (past the marks when they stand on that side)
        local x = side * (f.isz / 2 + 7 + thick / 2)
        if side > 0 and maxX and maxX > f.isz / 2 then x = maxX + 3 + thick / 2
        elseif side < 0 and minX and minX < -f.isz / 2 then x = minX - 3 - thick / 2 end
        f.strip:SetOrientation("VERTICAL")
        f.strip:SetSize(thick, f.isz + 8)
        f.strip:SetPoint("CENTER", f, "CENTER", x, 0)
        low = math.min(minY or 0, 0)
    elseif minY and not vert and not arc then
        f.strip:SetSize(maxX - minX, thick)
        f.strip:SetPoint("TOP", f, "CENTER", (minX + maxX) / 2, minY - 3)
        low = minY - (lineOn and (3 + thick) or 0)
    else
        f.strip:SetSize(f.isz + 8, thick)
        f.strip:SetPoint("TOP", f, "CENTER", 0, -(f.isz / 2 + 7))
        low = math.min(minY or 0, lineOn and -(f.isz / 2 + 7 + thick) or 0)
    end
    U.StripLook(f.strip, ns.Cfg(p.key), nil, nil, side and true or false)
    local base = -f.omaSize / 2 + 14     -- where the label's top sits by default (from the middle)
    f.label:ClearAllPoints()
    f.label:SetPoint("TOP", f, "CENTER", 0, math.min(base, low - 3))
end

local function Build(p)
    local small = p.small
    local size = small and 76 or 150
    local look = A.LOOKS[p.school] or A.LOOKS.arcane

    local f = CreateFrame("Frame", "OKSMageAuras_" .. p.key, UIParent)
    f:SetSize(size, size)
    f:SetFrameStrata(ns.Strata())
    f:SetClampedToScreen(true)
    f:Hide()
    f.proc = p

    -- body: everything that pops and pulses (the outer frame is what the mover drags)
    local b = CreateFrame("Frame", nil, f)
    b:SetAllPoints()
    f.body = b

    f.glow = Tex(b, "BACKGROUND", 0, "glow", size * 1.25)
    if not small then
        f.wingL = Tex(b, "BACKGROUND", 1, "wing", size * 1.1)
        f.wingL:ClearAllPoints(); f.wingL:SetPoint("RIGHT", b, "CENTER", -size * 0.18, 0)
        f.wingR = Tex(b, "BACKGROUND", 1, "wing", size * 1.1)
        f.wingR:ClearAllPoints(); f.wingR:SetPoint("LEFT", b, "CENTER", size * 0.18, 0)
        f.wingR:SetTexCoord(1, 0, 0, 1)
    end
    f.outer = Tex(b, "BORDER", 0, look.outer, size)
    f.inner = Tex(b, "ARTWORK", 0, look.inner, size * (small and 0.8 or 0.78))

    -- the spell icon, round, in the middle
    local isz = size * (small and 0.5 or 0.36)
    f.icon = b:CreateTexture(nil, "OVERLAY", nil, 1)
    f.icon:SetSize(isz, isz)
    f.icon:SetPoint("CENTER")
    f.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    if b.CreateMaskTexture then
        local mask = b:CreateMaskTexture()
        mask:SetTexture(ROUND_MASK, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        mask:SetAllPoints(f.icon)
        f.icon:AddMaskTexture(mask)
    end
    f.iconRing = Tex(b, "OVERLAY", 2, "ring", isz * 1.32)

    -- time left: the game's own Cooldown widget
    local cd = CreateFrame("Cooldown", nil, b, "CooldownFrameTemplate")
    cd:SetAllPoints(f.icon)
    pcall(cd.SetSwipeTexture, cd, ROUND_MASK)
    pcall(cd.SetUseCircularEdge, cd, true)
    cd:SetDrawEdge(false)
    cd:SetSwipeColor(0, 0, 0, 0.55)
    cd:SetHideCountdownNumbers(false)
    -- the game's own countdown numbers: on the icon's middle too
    if cd.GetCountdownFontString then
        local ok, fs = pcall(cd.GetCountdownFontString, cd)
        if ok and fs then U.CenterText(fs, f.icon, 0, p) end
    end
    cd:SetReverse(true)
    if cd.SetDrawBling then cd:SetDrawBling(false) end
    f.cd = cd

    -- texts sit above the cooldown
    -- texts sit on the outer frame, so the pop and the pulse never scale the font
    local top = CreateFrame("Frame", nil, f)
    top:SetAllPoints()
    top:SetFrameLevel(cd:GetFrameLevel() + 2)
    f.count = top:CreateFontString(nil, "OVERLAY")
    f.count:SetFont(STANDARD_TEXT_FONT, small and 16 or 26, "THICKOUTLINE")
    f.count:SetPoint("CENTER", f, "CENTER", isz / 2 - 2, -isz / 2 + 4)
    -- running out: a red countdown on the icon, in place of the timer numbers
    f.warnText = top:CreateFontString(nil, "OVERLAY")
    U.NumFont(f.warnText, small and 18 or 26, p)
    U.CenterText(f.warnText, f.icon, 0, p)
    f.warnText:SetTextColor(1, 0.19, 0.19)
    f.label = top:CreateFontString(nil, "OVERLAY")
    f.label:SetFont(STANDARD_TEXT_FONT, small and 11 or 15, "OUTLINE")
    f.label:SetPoint("TOP", f, "BOTTOM", 0, small and 8 or 14)
    f.label:SetShadowOffset(1, -1)

    -- time strip: under the icon, or under the stack marks
    f.isz, f.omaSize = isz, size
    f.strip = U.NewStrip(top, isz + 8, 2)
    f.strip:SetPoint("TOP", f, "CENTER", 0, -((p.pips and p.maxStacks and not small) and (isz / 2 + 28) or (isz / 2 + 7)))

    -- stack dots under the icon (Heating Up, Fingers of Frost)
    if p.pips and p.maxStacks and not small then
        f.pips = {}
        f.pipOff = isz / 2 + 14
        for i = 1, p.maxStacks do
            local bg = Tex(top, "OVERLAY", 0, "pipring", 18)
            local lit = Tex(top, "OVERLAY", 1, "pip", 17)
            f.pips[i] = { bg = bg, lit = lit }
        end
        A.LayoutPips(f, p)
    end

    -- particles and idle loops: timing follows the animation speed
    f.speedAnims = {}
    rec = f.speedAnims
    f.parts = {}
    if not small then
        local n = look.particle == "embers" and 9 or 8
        for i = 1, n do
            local pt
            if look.particle == "embers" then
                pt = Tex(b, "OVERLAY", 0, "ember", math.random(8, 14))
                local ang = math.random() * math.pi * 2
                local r = size * (0.22 + math.random() * 0.18)
                pt:ClearAllPoints()
                pt:SetPoint("CENTER", b, "CENTER", math.cos(ang) * r, math.sin(ang) * r * 0.6 - size * 0.05)
                local ag = pt:CreateAnimationGroup(); ag:SetLooping("REPEAT")
                local dur = 2.0 + math.random() * 1.2
                local tr = ag:CreateAnimation("Translation")
                tr:SetOffset(math.random(-10, 10), size * (0.35 + math.random() * 0.25))
                tr:SetDuration(dur); tr:SetSmoothing("OUT")
                Rec(tr, dur)
                Alpha(ag, 0, 1, dur * 0.2, 1)
                Alpha(ag, 1, 0, dur * 0.8, 1, dur * 0.2)
                ag.delay = math.random() * dur
                pt.ag = ag
            else
                pt = Tex(b, "OVERLAY", 0, "spark", math.random(14, 24))
                local ang = (i / n) * math.pi * 2 + math.random() * 0.5
                local r = size * (0.36 + math.random() * 0.1)
                pt:ClearAllPoints()
                pt:SetPoint("CENTER", b, "CENTER", math.cos(ang) * r, math.sin(ang) * r)
                local ag = pt:CreateAnimationGroup(); ag:SetLooping("REPEAT")
                local dur = 0.6 + math.random() * 0.8
                Alpha(ag, 0, 1, dur * 0.4, 1)
                Scale(ag, 0.4, 1.1, dur * 0.4, 1)
                Alpha(ag, 1, 0, dur * 0.6, 2)
                Alpha(ag, 0, 0, math.random() * 1.2 + 0.3, 3)
                ag.delay = math.random() * 1.5
                pt.ag = ag
            end
            pt:SetAlpha(0)
            f.parts[i] = pt
        end
    end

    -- idle animations
    f.loops = {}
    local function add(ag) if ag then f.loops[#f.loops + 1] = ag end end
    add(Spin(f.outer, look.rotOuter))
    add(Spin(f.inner, look.rotInner))
    do  -- breathing glow
        local ag = f.glow:CreateAnimationGroup(); ag:SetLooping("BOUNCE")
        local a = Alpha(ag, 0.55, 1, 1.3); a:SetSmoothing("IN_OUT")
        add(ag)
    end
    if f.wingL then
        for _, w in ipairs({ f.wingL, f.wingR }) do
            local ag = w:CreateAnimationGroup(); ag:SetLooping("BOUNCE")
            local a = Alpha(ag, 0.35, 0.9, 0.9); a:SetSmoothing("IN_OUT")
            add(ag)
        end
    end
    if look.flicker then
        local ag = f.inner:CreateAnimationGroup(); ag:SetLooping("BOUNCE")
        local fl = Alpha(ag, 0.8, 1, 0.8); fl:SetSmoothing("IN_OUT")
        add(ag)
        -- (no size wobble: the art never grows)
    end
    if look.breathe then
        local ag = f.inner:CreateAnimationGroup(); ag:SetLooping("BOUNCE")
        local s = Alpha(ag, 0.7, 1, 1.6); s:SetSmoothing("IN_OUT")
        add(ag)
    end

    -- pop on show (fixed timing)
    rec = nil
    f.pop = b:CreateAnimationGroup()
    -- (fades in at its normal size: nothing ever changes size)
    Alpha(f.pop, 0, 1, 0.18, 1)

    -- faster pulse at full stacks (Hot Streak) and for a cooldown coming ready
    f.pulse = f.outer:CreateAnimationGroup(); f.pulse:SetLooping("BOUNCE")
    rec = f.speedAnims
    -- full stacks: the glow brightens and dims (no growing)
    local pa = Alpha(f.pulse, 0.5, 1, 0.8); pa:SetSmoothing("IN_OUT")
    rec = nil

    -- fade on hide
    f.fade = f:CreateAnimationGroup()
    Alpha(f.fade, 1, 0, 0.35)
    f.fade:SetScript("OnFinished", function()
        f:Hide()
        f:SetAlpha(1)
    end)

    -- mover
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self) ns.DragStart(self) end)
    f:SetScript("OnDragStop", function(self) ns.DragStop(self, self.proc.key) end)
    f.box = f:CreateTexture(nil, "BACKGROUND", nil, -8)
    f.box:SetAllPoints()
    f.box:SetColorTexture(0.1, 0.6, 1, 0.18)
    f.box:Hide()
    f.boxText = top:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.boxText:SetPoint("TOP", f, "TOP", 0, -2)
    f.boxText:Hide()

    return f
end

----------------------------------------------------------------------
-- Public
----------------------------------------------------------------------
function A.Get(p)
    local f = alerts[p.key]
    if not f then
        f = Build(p)
        alerts[p.key] = f
    end
    return f
end

-- Colour, icon, size and place, from the settings
local function Tint(f, p, n)
    local c = ns.ColorOf(p, n)
    local k = ns.Bright(p)
    local gk, ik = ns.SizeDim(p)
    local g, r, i = k * gk, k, k * ik
    f.tintN = n
    f.glow:SetVertexColor(c[1] * g, c[2] * g, c[3] * g)
    f.outer:SetVertexColor(c[1] * r, c[2] * r, c[3] * r)
    f.inner:SetVertexColor(c[4] * i, c[5] * i, c[6] * i)
    f.iconRing:SetVertexColor(c[4], c[5], c[6])
    if f.wingL then f.wingL:SetVertexColor(c[1] * g, c[2] * g, c[3] * g); f.wingR:SetVertexColor(c[1] * g, c[2] * g, c[3] * g) end
    for _, pt in ipairs(f.parts) do pt:SetVertexColor(c[4] * r, c[5] * r, c[6] * r) end
    f.label:SetTextColor(c[4], c[5], c[6])
    if f.pips then
        for _, d in ipairs(f.pips) do d.bg:SetVertexColor(c[1], c[2], c[3], d.dim and 0.3 or 0.8) d.lit:SetVertexColor(c[4], c[5], c[6]) end
    end
    if f.strip then f.strip:SetStatusBarColor(c[4], c[5], c[6]) end
end

function A.Apply(p)
    local f = A.Get(p)
    local cfg = ns.Cfg(p.key)
    Tint(f, p, nil)
    if f.wingL then
        local w = ns.Opt(p.key, "wings") and (ns.db.scale or 1) * (cfg.scale or 1) >= 0.75 and f.styleKey ~= "dots"
        f.wingL:SetShown(w and true or false); f.wingR:SetShown(w and true or false)
    end
    f.count:SetTextColor(1, 1, 1)
    -- animation speed (1 = normal, 0.5 = half as fast)
    local k = 1 / U.Clamp(cfg.animSpeed or 1, 0.1, 2)
    if f.speedK ~= k then
        f.speedK = k
        for _, r in ipairs(f.speedAnims) do
            r.a:SetDuration(r.dur * k)
            if r.delay then r.a:SetStartDelay(r.delay * k) end
        end
    end

    local iconId = U.Resolve(p.iconIds) or (p.iconIds and p.iconIds[#p.iconIds])
    f.icon:SetTexture((iconId and U.SpellIcon(iconId)) or ns.FALLBACK_ICON)
    f.name = U.SpellName(p.nameId) or p.key

    f.cd:SetHideCountdownNumbers(not ns.Opt(p.key, "timerNumbers"))
    -- with numbers on, the timer sits on the outer frame so the pulse doesn't scale them
    f.cd:SetParent(ns.Opt(p.key, "timerNumbers") and f or f.body)
    f.cd:SetFrameLevel(f.body:GetFrameLevel() + 1)
    f:SetScale(U.Clamp((ns.db.scale or 1) * (cfg.scale or 1), 0.3, 3))
    f:ClearAllPoints()
    local ps = f:GetScale() or 1   -- offsets count in the frame's own scale; saved places are screen units
    f:SetPoint("CENTER", UIParent, "CENTER", (cfg.x or 0) / ps, (cfg.y or 0) / ps)
    f.boxText:SetText(f.name)
    A.LayoutPips(f, p)
    A.LayoutStrip(f, p)
    Tint(f, p, f.tintN)
    -- the numbers' own nudge (Number X / Y) and size
    U.NumFont(f.warnText, p.small and 18 or 26, p)
    U.CenterText(f.warnText, f.icon, 0, p)
    if f.cd.GetCountdownFontString then
        local ok, fs = pcall(f.cd.GetCountdownFontString, f.cd)
        if ok and fs then U.CenterText(fs, f.icon, 0, p) end
    end
end

local function StartLoops(f)
    for _, ag in ipairs(f.loops) do ag:Play() end
    for _, pt in ipairs(f.parts) do
        local ag = pt.ag
        if ag and not ag:IsPlaying() then
            C_Timer.After(ag.delay or 0, function() if f:IsShown() and f.styleKey ~= "calm" and f.styleKey ~= "dots" then ag:Play() end end)
        end
    end
end

local function StopLoops(f)
    for _, ag in ipairs(f.loops) do ag:Stop() end
    for _, pt in ipairs(f.parts) do if pt.ag then pt.ag:Stop() end pt:SetAlpha(0) end
    f.pulse:Stop()
end

-- How much moves at a stack: "full" (everything), "calm" (the art, standing still),
-- "dots" (only the icon, the dots and the texts)
local function SetStyle(f, p, style)
    style = style or "full"
    if f.styleKey == style then return end
    f.styleKey = style
    local art = style ~= "dots"
    f.outer:SetShown(art); f.inner:SetShown(art); f.glow:SetShown(art)
    if f.wingL then
        local w = art and ns.Opt(p.key, "wings") and (ns.db.scale or 1) * (ns.Cfg(p.key).scale or 1) >= 0.75
        f.wingL:SetShown(w); f.wingR:SetShown(w)
    end
    if style == "full" then
        StartLoops(f)
    else
        StopLoops(f)
        f.outer:SetRotation(0); f.inner:SetRotation(0)
    end
end

-- state = { stacks, count (maybe secret), label, empowered, timer = {start, dur} |
--           {durationObject} | nil }
-- The rings' look (arcane runes, fire flames, frost ice, gold), per stack
local function SetLook(f, p, look)
    if look == "none" then return end
    look = look or p.school
    if f.lookKey == look then return end
    f.lookKey = look
    local L = A.LOOKS[look] or A.LOOKS.arcane
    f.outer:SetTexture(MEDIA .. L.outer)
    f.inner:SetTexture(MEDIA .. L.inner)
end

function A.Show(p, state)
    local f = A.Get(p)
    -- this stack hidden (e.g. show Heating Up only at 3)
    local sn0 = (not U.Has(state.count)) and state.stacks or nil
    local fx = ns.Fx(p, sn0 or 0)
    if fx.hide and not ns.unlocked then
        A.Hide(p)
        return false
    end
    local fresh = not f:IsShown() or f.fade:IsPlaying()
    if f.fade:IsPlaying() then f.fade:Stop() end
    f:SetAlpha(1)
    if fresh then
        f:Show()
        f.pop:Stop(); f.pop:Play()
        f.styleKey = nil   -- SetStyle below starts what this stack's style wants
    end
    -- a stack's own colour
    local sn = (not U.Has(state.count)) and state.stacks or nil
    if f.tintN ~= sn then Tint(f, p, sn) end
    SetLook(f, p, fx.look)
    if fx.look ~= "none" then SetStyle(f, p, fx.style)
    elseif f.styleKey ~= "bare" then f.styleKey = "bare" StopLoops(f) end   -- icon only: nothing moves
    if fx.look == "none" then
        -- no rings: the icon (and dots) alone
        f.outer:Hide(); f.inner:Hide(); f.glow:Hide()
        if f.wingL then f.wingL:Hide(); f.wingR:Hide() end
    elseif fx.style ~= "dots" then
        f.outer:Show(); f.inner:Show(); f.glow:Show()
    end
    local dots = fx.style == "dots"
    f.icon:SetShown(not fx.noIcon and not dots)
    f.iconRing:SetShown(not fx.noIcon and not dots)
    -- no icon: the sweep goes with it; the timer numbers stay unless the texts are off
    local bare = dots or fx.noIcon
    f.cd:SetAlpha((bare and fx.quiet) and 0 or 1)   -- (SetCooldown can show it again, alpha holds)
    if f.cdSwipe ~= not bare then
        f.cdSwipe = not bare
        pcall(f.cd.SetDrawSwipe, f.cd, not bare)
    end
    -- stack dots: from a plain number. In a fight the number can be hidden: the proc
    -- is up, so at least the first mark is lit (never an alert with nothing to see)
    if f.pips then
        local n = (not U.Has(state.count) and state.stacks) or nil
        local litN = n or 1
        for i, d in ipairs(f.pips) do
            d.bg:SetShown(not d.off and not fx.noMarks)
            d.lit:SetShown(i <= litN and not d.off and not fx.noMarks)
        end
        -- colour by time left (a proc's time is only known near its end)
        local tc = ns.TimeColor(p, A.TimeLeft(state))
        if f.pipTc ~= tc then
            f.pipTc = tc
            local c = tc or select(2, pcall(ns.ColorOf, p, f.tintN))
            for _, d in ipairs(f.pips) do
                if tc then d.lit:SetVertexColor(tc[1], tc[2], tc[3]) else d.lit:SetVertexColor(c[4], c[5], c[6]) end
            end
        end
        if n ~= nil then state = setmetatable({ stacks = 1 }, { __index = state }) end
    end
    -- stacks
    if U.IsSecret(state.count) then
        pcall(f.count.SetText, f.count, state.count)
    elseif state.stacks and state.stacks > 1 and fx.noText ~= true then
        f.count:SetText(state.stacks)
    else
        f.count:SetText("")
    end
    -- label (running out: the seconds left, in red)
    if fx.quiet then
        f.label:SetText("")
    elseif ns.Opt(p.key, "labels") then
        f.label:SetText(state.label or "")
    else
        f.label:SetText("")
    end
    -- full stacks or running out: faster pulse
    if (state.empowered or state.warnLeft) and f.styleKey == "full" then
        if not f.pulse:IsPlaying() then f.pulse:Play() end
    elseif f.pulse:IsPlaying() then
        f.pulse:Stop()
    end
    -- timer
    local t = state.timer
    -- colour by time left on the strip
    local stc = ns.TimeColor(p, A.TimeLeft(state))
    if f.stripTc ~= stc then
        f.stripTc = stc
        local c = stc or select(2, pcall(ns.ColorOf, p, f.tintN))
        if stc then f.strip:SetStatusBarColor(stc[1], stc[2], stc[3]) elseif type(c) == "table" then f.strip:SetStatusBarColor(c[4], c[5], c[6]) end
    end
    -- the strip always has a time: the real one when it can be read, else the game's
    -- own timer, else the usual length counted from when the proc was seen
    local e = state.est
    U.StripStacks(f.strip, (p.maxStacks and p.maxStacks > 1) and (sn0 or 1) or nil)
    if ns.Cfg(p.key).timeStrip and (t or e) then
        local ok = false
        if t and t.durationObject ~= nil then ok = U.StripObj(f.strip, t.durationObject)
        elseif t and not (U.IsSecret(t.start) or U.IsSecret(t.dur)) and t.start and t.dur then
            U.StripTime(f.strip, t.start + t.dur, t.dur); ok = true
        end
        if not ok then
            if e then U.StripTime(f.strip, e.start + e.dur, e.dur) else U.StripOff(f.strip) end
        end
    else
        U.StripOff(f.strip)
    end
    if state.warnLeft and not fx.quiet then
        f.warnText:SetText(("%d"):format(math.ceil(state.warnLeft)))
        f.cd:SetHideCountdownNumbers(true)
    else
        f.warnText:SetText("")
        f.cd:SetHideCountdownNumbers(not ns.Opt(p.key, "timerNumbers"))
    end
    if ns.Opt(p.key, "timers") and t then
        if t.durationObject ~= nil and f.cd.SetCooldownFromDurationObject then
            if f.timerKey ~= t.durationObject then
                f.timerKey = t.durationObject
                if not pcall(f.cd.SetCooldownFromDurationObject, f.cd, t.durationObject, true) then f.cd:Clear() end
            end
        elseif t.start and t.dur then
            local k = t.start .. ":" .. t.dur
            if f.timerKey ~= k then
                f.timerKey = k
                f.cd:SetCooldown(t.start, t.dur)
            end
        end
    else
        if f.timerKey ~= nil then f.cd:Clear() end
        f.timerKey = nil
    end
    return fresh
end

function A.Hide(p, instant)
    local f = alerts[p.key]
    if not f or not f:IsShown() then return end
    if instant then
        f.fade:Stop(); StopLoops(f); f:Hide(); f:SetAlpha(1)
        return
    end
    if not f.fade:IsPlaying() then
        f.fade:SetScript("OnFinished", function()
            StopLoops(f); f:Hide(); f:SetAlpha(1)
        end)
        f.fade:Play()
    end
    f.timerKey = nil
end

function A.IsShown(p)
    local f = alerts[p.key]
    return f and f:IsShown() and not f.fade:IsPlaying()
end

-- Mover boxes on/off
function A.SetUnlocked(on)
    for _, f in pairs(alerts) do
        f:EnableMouse(on)
        f.box:SetShown(on)
        f.boxText:SetShown(on)
    end
end

----------------------------------------------------------------------
-- Screen-edge glow (Heating Up at 3 stacks): the left and right edges of the screen
-- burn in the proc's colour and pulse
----------------------------------------------------------------------
local edge
local function BuildEdge()
    local e = CreateFrame("Frame", nil, UIParent)
    e:SetAllPoints(UIParent)
    e:SetFrameStrata("BACKGROUND")
    e:Hide()
    e.l = e:CreateTexture(nil, "ARTWORK")
    e.l:SetTexture(MEDIA .. "edge")
    e.l:SetBlendMode("ADD")
    e.l:SetPoint("TOPLEFT"); e.l:SetPoint("BOTTOMLEFT")
    e.l:SetWidth(220)
    e.r = e:CreateTexture(nil, "ARTWORK")
    e.r:SetTexture(MEDIA .. "edge")
    e.r:SetBlendMode("ADD")
    e.r:SetTexCoord(1, 0, 0, 1)
    e.r:SetPoint("TOPRIGHT"); e.r:SetPoint("BOTTOMRIGHT")
    e.r:SetWidth(220)
    e.ag = e:CreateAnimationGroup()
    e.ag:SetLooping("BOUNCE")
    local a = e.ag:CreateAnimation("Alpha")
    a:SetFromAlpha(0.35); a:SetToAlpha(1); a:SetDuration(0.8); a:SetSmoothing("IN_OUT")
    e.pop = e:CreateAnimationGroup()
    local b = e.pop:CreateAnimation("Alpha")
    b:SetFromAlpha(0); b:SetToAlpha(1); b:SetDuration(0.12)
    return e
end

-- Several alerts can light the edges at once: the newest one's colour shows, and the
-- glow stays while any of them wants it
local owners, order = {}, 0
local function Refresh()
    local best, bestAt
    for key, o in pairs(owners) do
        if not bestAt or o.at > bestAt then best, bestAt = o, o.at end
    end
    if not best then
        if edge and edge:IsShown() then edge.ag:Stop(); edge:Hide() end
        return
    end
    edge = edge or BuildEdge()
    local c = best.c
    edge.l:SetVertexColor(c[1], c[2], c[3]); edge.r:SetVertexColor(c[1], c[2], c[3])
    if not edge:IsShown() then
        edge:Show(); edge.pop:Play(); edge.ag:Play()
    end
end

function A.Edge(p, on, n)
    if on and ns.SoundOnly(p) then on = false end   -- sounds only: no screen glow either
    local o = owners[p.key]
    if on then
        local c0, k = ns.ColorOf(p, n), ns.EdgeBright(p)
        local c = { c0[1] * k, c0[2] * k, c0[3] * k }
        if not o then
            order = order + 1
            owners[p.key] = { at = order, c = c }
        else
            o.c = c
        end
        Refresh()
    elseif o then
        owners[p.key] = nil
        Refresh()
    end
end

function A.EdgeOff()
    wipe(owners)
    Refresh()
end
