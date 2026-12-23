-- OKS Auras: stack trackers (Scorch, Winter's Chill, Arcane Blast) and Fire Blast.
--
-- A stack display is a small emblem with the spell icon, a row of dots (one per stack),
-- the time left, a big glow and sound at full stacks, and a red countdown and sound
-- when they are about to run out.
--
-- Where the numbers come from on Forever:
--   * Scorch / Winter's Chill on the target are hidden from addons in combat. The game's
--     own aura container (Blizzard_AuraContainer) can still draw them: we give it our
--     art and it shows each dot from its stack count, the time and the countdown. That
--     is the real state. For the sounds (5th stack, running out) Scorch is also counted
--     from your own casts (every Scorch hit adds a stack in Forever), corrected by the
--     real debuff whenever it is readable.
--   * Arcane Blast (a debuff on you) is always hidden: it is read from Arcane Blast's
--     mana cost (+100% per stack, compared with another spell so Arcane Power cancels
--     out) and your own casts, 18 sec from the first cast.
--   * Fire Blast: whether it is on cooldown is readable in combat; when it ends comes
--     from the cooldown (out of combat) or your cast plus its learned length.
local ADDON, ns = ...
local U, A = ns.U, ns.Aura

local St = {}
ns.Stacks = St

local MEDIA = "Interface\\AddOns\\" .. ADDON .. "\\Media\\Textures\\"
local ROUND_MASK = "Interface\\CharacterFrame\\TempPortraitAlphaMask"
local GetTime = GetTime
local floor, max, min = math.floor, math.max, math.min

local RED = { 1, 0.18, 0.12 }
local PIP, GAP = 15, 4

----------------------------------------------------------------------
-- Small art helpers
----------------------------------------------------------------------
local function Tex(parent, layer, sub, file, w, h, blend)
    local t = parent:CreateTexture(nil, layer, nil, sub or 0)
    t:SetTexture(MEDIA .. file)
    t:SetSize(w, h or w)
    if blend ~= false then t:SetBlendMode("ADD") end
    return t
end

local rec   -- see Aura.lua: loops made while set follow the animation speed
local function Loop(region, kind, a, b, dur)
    local ag = region:CreateAnimationGroup()
    ag:SetLooping(kind == "spin" and "REPEAT" or "BOUNCE")
    local an
    if kind == "spin" then
        an = ag:CreateAnimation("Rotation"); an:SetDegrees(a); an:SetDuration(dur)
    elseif kind == "alpha" then
        an = ag:CreateAnimation("Alpha"); an:SetFromAlpha(a); an:SetToAlpha(b); an:SetDuration(dur)
        an:SetSmoothing("IN_OUT")
    else
        an = ag:CreateAnimation("Scale")
        if an.SetScaleFrom then an:SetScaleFrom(a, a); an:SetScaleTo(b, b) else an:SetScale(b / a, b / a) end
        an:SetDuration(dur); an:SetSmoothing("IN_OUT")
    end
    if rec then rec[#rec + 1] = { a = an, dur = dur } end
    return ag
end

local function Burst(parent, size)
    local t = Tex(parent, "OVERLAY", 3, "burst", size)
    t:SetPoint("CENTER")
    t:SetAlpha(0)
    local ag = t:CreateAnimationGroup()
    local a1 = ag:CreateAnimation("Alpha"); a1:SetFromAlpha(0); a1:SetToAlpha(1); a1:SetDuration(0.08)
    local a2 = ag:CreateAnimation("Alpha"); a2:SetFromAlpha(1); a2:SetToAlpha(0); a2:SetDuration(0.4); a2:SetStartDelay(0.12)
    ag:SetScript("OnFinished", function() t:SetAlpha(0) end)
    t.ag = ag
    return t
end

local function Colors(p, n) return ns.ColorOf(p, n) end

-- x offset of dot i of n, centred
local function PipX(i, n) return (i - (n + 1) / 2) * (PIP + GAP) end

----------------------------------------------------------------------
-- The emblem art. Used twice: for our own frame, and (split in parts) inside the
-- slots of the game's aura container.
----------------------------------------------------------------------
-- Where the row of stack marks is anchored on the frame
local function PipAnchor(p, vertical, side, w)
    if side then
        -- an arc: beside the icon, or just the arc(s) around the middle
        if ns.Fx(p, 0).style == "dots" then return "CENTER", side * (w / 2 + 3), 0 end
        return "CENTER", side * (30 + w / 2), 10
    end
    if not vertical then return "BOTTOM", 0, 12 end
    if ns.Fx(p, 0).style == "dots" then return "CENTER", 0, 0 end
    return "CENTER", 38, 10   -- a column beside the icon
end

local function Shape(t, shape, lit, i, n, side, design)
    if shape == "arc" then
        t:SetTexture(U.StripTex(design, side))
        if i then t:SetTexCoord(0, 1, 1 - i / n, 1 - (i - 1) / n) else t:SetTexCoord(0, 1, 0, 1) end
        if t.SetRotation then t:SetRotation(0) end
        return
    end
    if t.SetTexCoord then t:SetTexCoord(0, 1, 0, 1) end
    if ns.PIP_ART[shape] then
        t:SetTexture(MEDIA .. ns.PIP_ART[shape])
    elseif shape == "dot" then
        t:SetTexture(MEDIA .. (lit and "pip" or "pipring"))
    elseif shape == "bar" and U.STRIP_BAR[design] then
        -- a bar's sections take the same design as the time bar
        t:SetTexture(U.StripTex(design))
    else
        t:SetColorTexture(1, 1, 1, 1)
    end
    if t.SetRotation then t:SetRotation(shape == "diamond" and math.pi / 4 or 0) end
end

-- the empty marks and the time strip
local function LayoutBase(c, p)
    local n, step, vert, shape, w0, h0, sd, dn
    -- the real edges of the row of marks (from its anchor), so the strip and the texts
    -- are placed past them whatever the mark, Size and "Bigger each"
    local minX, maxX, minY, maxY
    for i, s in ipairs(c.slots) do
        local x, y, w, h, over, vertical, cnt, st, sh, side, slice, down = ns.Pip(p, i)
        n, step, vert, shape, w0, h0, sd, dn = cnt, st, vertical, sh, w, h, side, down
        local pt, ax, ay = PipAnchor(p, vertical, side, w)
        Shape(s, sh, false, slice, cnt, side, ns.Cfg(p.key).stripTex)
        local grow = sh == "dot" and 1.4 or ((sh == "bar" or sh == "arc" or ns.PIP_ART[sh]) and 1 or 0.85)
        s:SetSize(w * grow, h * grow)
        s:ClearAllPoints(); s:SetPoint("CENTER", c, pt, ax + x, ay + y)
        s:SetShown(not over)
        if not over then
            local hw, hh = w * grow / 2, h * grow / 2
            minX, maxX = math.min(minX or x - hw, x - hw), math.max(maxX or x + hw, x + hw)
            minY, maxY = math.min(minY or y - hh, y - hh), math.max(maxY or y + hh, y + hh)
        end
    end
    minX, maxX, minY, maxY = minX or 0, maxX or 0, minY or 0, maxY or 0
    c.lowY, c.timeSpot = nil, nil
    c.slotAlpha = shape == "dot" and 0.7 or ((ns.PIP_ART[shape] or shape == "arc") and 0.22 or 0.3)
    local tsv = ns.Cfg(p.key).timeStrip
    -- (arc marks with the time arc on the same side: one arc only, the time is the thin
    -- line inside it)
    -- (arcs on both sides would cover arc marks: there the time is the thin line too)
    local sameSide = shape == "arc" and (tsv == "arcBoth" or (tsv == "arcL") == (sd < 0))
    local lkSide, lkRev, lkVert
    if c.strip and U.StripIsArc(tsv) and c.icon and not sameSide then
        -- the strip as an arc of its own beside the icon
        U.StripArc(c.strip, c.stripBg, tsv, c.icon, 40, ns.Cfg(p.key))
        c.stripArc = true
        lkSide = U.ArcSide(tsv)
        if ns.Fx(p, 0).style == "dots" then
            local pt, ax, ay = PipAnchor(p, vert, sd, w0)
            if vert then c.timeSpot = { "RIGHT", ax + minX - 4, ay + (minY + maxY) / 2 }
            else c.timeSpot = { "BOTTOM", ax + (minX + maxX) / 2, ay + maxY + 3 } end
        end
        local pt, _, ay = PipAnchor(p, vert, sd, w0)
        if pt == "BOTTOM" and not vert then c.lowY = ay + minY end
    elseif c.strip and shape == "arc" then
        -- the time left: a thin line of the same arc just inside it, draining (one arc only)
        local pt, ax, ay = PipAnchor(p, vert, sd, w0)
        c.strip:SetStatusBarTexture(MEDIA .. (sd < 0 and "stackarcL" or "stackarcR"))
        c.stripBg:SetTexture(MEDIA .. (sd < 0 and "stackarcL" or "stackarcR"))
        c.stripBg:SetVertexColor(1, 1, 1, 0.18)
        c.strip:SetOrientation("VERTICAL")
        if c.strip.SetReverseFill then c.strip:SetReverseFill(dn and true or false) end
        c.strip:ClearAllPoints()
        c.strip:SetSize(w0 * 0.45, n * step * 0.84); c.strip:SetPoint("CENTER", c, pt, ax - sd * w0 * 0.30, ay)
        c.stripArc = true
        lkSide, lkRev = sd, dn and true or false
    elseif c.strip then
        if c.stripArc then
            c.stripArc = nil
            c.strip:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
            c.stripBg:SetColorTexture(0, 0, 0, 0.5)
            if c.strip.SetReverseFill then c.strip:SetReverseFill(false) end
        end
        local pt, ax, ay = PipAnchor(p, vert)
        local thick = U.StripThick(tsv, ns.Cfg(p.key).pipSize, ns.Cfg(p.key))
        local on = tsv
        local side = U.StripSide(ns.Cfg(p.key))
        local dots = ns.Fx(p, 0).style == "dots"
        c.strip:SetOrientation((vert or side) and "VERTICAL" or "HORIZONTAL")
        lkVert = (vert or side) and true or false
        c.strip:ClearAllPoints()
        if side and (dots or (vert and side > 0)) then
            -- upright, beside the marks (no icon, or the marks stand on that side)
            c.strip:SetSize(thick, dots and math.max(maxY - minY, 24) or (maxY - minY))
            c.strip:SetPoint("CENTER", c, pt, side > 0 and (ax + maxX + 3 + thick / 2) or (ax + minX - 3 - thick / 2), ay + (minY + maxY) / 2)
        elseif side then
            -- upright, beside the icon
            c.strip:SetSize(thick, 44)
            c.strip:SetPoint("CENTER", c, "CENTER", side * (26 + thick / 2), 10)
        elseif vert then
            -- beside the column, on the side away from the icon
            c.strip:SetSize(thick, maxY - minY)
            c.strip:SetPoint("CENTER", c, pt, ax + maxX + 3 + thick / 2, ay + (minY + maxY) / 2)
        else
            -- under the row, as long as the row
            c.strip:SetSize(maxX - minX, thick)
            c.strip:SetPoint("CENTER", c, pt, ax + (minX + maxX) / 2, ay + minY - 3 - thick / 2)
        end
        -- how far below the frame's bottom edge the marks (and the strip) reach
        if pt == "BOTTOM" then c.lowY = ay + minY - ((on and not vert and not side) and (3 + thick) or 0) end
        -- no icon at all ("Stacks only"): the time goes next to the marks, not over them
        if ns.Fx(p, 0).style == "dots" then
            if vert then c.timeSpot = { "RIGHT", ax + minX - 4, ay + (minY + maxY) / 2 }
            else c.timeSpot = { "BOTTOM", ax + (minX + maxX) / 2, ay + maxY + 3 } end
        end
    end
    -- design, section lines and direction: the same on every alert
    if c.strip then U.StripLook(c.strip, ns.Cfg(p.key), lkSide, lkRev, lkVert) end
end

-- Texts that must stay clear of the marks and the strip: the time (and the red
-- countdown) with no icon, and the full-stacks text under the alert
local function PlaceTime(c, fs)
    if not (c and fs and c.timeSpot) then return end
    fs:ClearAllPoints()
    fs:SetPoint(c.timeSpot[1], c, "CENTER", c.timeSpot[2], c.timeSpot[3])
end
local function PlaceMaxText(mc, lowY)
    if not (mc and mc.maxText) then return end
    mc.maxText:ClearAllPoints()
    mc.maxText:SetPoint("TOP", mc, "BOTTOM", 0, math.min(-2, (lowY or 0) - 3))
end

-- one lit mark; past the goal it is a red mark over the row, with "+N"
local function LayoutLit(c, p, i)
    local x, y, w, h, over, vertical, n, step, shape, side, slice = ns.Pip(p, i)
    local pt, ax, ay = PipAnchor(p, vertical, side, w)
    Shape(c.lit, shape, true, (not over) and slice or nil, n, side, ns.Cfg(p.key).stripTex)
    c.over = over or nil
    local lw, lh = w, h
    if shape == "dot" then lw, lh = w * 1.27, h * 1.27 elseif shape ~= "bar" and shape ~= "arc" and not ns.PIP_ART[shape] then lw, lh = w * 0.85, h * 0.85 end
    c.lit:ClearAllPoints()
    if over and shape == "arc" then
        -- the whole arc turns red
        lh = n * step
        c.lit:SetPoint("CENTER", c, pt, ax, ay)
    elseif over and shape == "bar" then
        -- the whole bar turns red
        if vertical then lh = n * step - 3 else lw = n * step - 3 end
        c.lit:SetPoint("CENTER", c, pt, ax, ay)
    else
        if over then lw, lh = lw * 1.25, lh * 1.25 end
        c.lit:SetPoint("CENTER", c, pt, ax + x, ay + y)
    end
    c.lit:SetSize(lw, lh)
    if shape == "arc" then c.litGlow:SetSize(lw * 1.3, lh * 1.3) c.litGlow:SetAlpha(0.2)
    elseif shape == "bar" then c.litGlow:SetSize(lw * 1.25, lh * 1.25) c.litGlow:SetAlpha(0.3)
    else c.litGlow:SetSize(w * 2.2, h * 2.2) c.litGlow:SetAlpha(0.6) end
    if c.overText then
        c.overText:SetText(over and ("+" .. (i - n)) or "")
        c.overText:ClearAllPoints()
        if vertical then c.overText:SetPoint("BOTTOM", c, pt, ax, ay + n * step / 2 + (shape == "arc" and 0 or 2))
        else c.overText:SetPoint("LEFT", c, pt, ax + n * step / 2 + 2, ay) end
    end
end

local function BaseArt(c, p, w)
    local look = A.LOOKS[p.school] or A.LOOKS.arcane
    c.glow = Tex(c, "BACKGROUND", 0, "glow", 96)
    c.glow:SetPoint("CENTER", c, "CENTER", 0, 10)
    c.ring = Tex(c, "BORDER", 0, look.outer, 74)
    c.ring:SetPoint("CENTER", c, "CENTER", 0, 10)
    c.icon = c:CreateTexture(nil, "ARTWORK", nil, 1)
    c.icon:SetSize(36, 36)
    c.icon:SetPoint("CENTER", c, "CENTER", 0, 10)
    c.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    if c.CreateMaskTexture then
        local m = c:CreateMaskTexture()
        m:SetTexture(ROUND_MASK, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        m:SetAllPoints(c.icon)
        c.icon:AddMaskTexture(m)
    end
    c.iconRing = Tex(c, "ARTWORK", 2, "ring", 48)
    c.iconRing:SetPoint("CENTER", c.icon, "CENTER")
    c.slots = {}
    for i = 1, p.maxStacks do
        c.slots[i] = Tex(c, "ARTWORK", 0, "pipring", PIP + 6)
    end
    -- time strip: a thin line along the marks that drains with the time left
    c.strip = CreateFrame("StatusBar", nil, c)
    c.strip:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
    c.strip:SetMinMaxValues(0, 1); c.strip:SetValue(1)
    c.stripBg = c.strip:CreateTexture(nil, "BACKGROUND")
    c.stripBg:SetAllPoints(); c.stripBg:SetColorTexture(0, 0, 0, 0.5)
    c.strip.bg = c.stripBg
    c.strip:Hide()
    LayoutBase(c, p)
    c.loops = { Loop(c.ring, "spin", -360, nil, 14), Loop(c.glow, "alpha", 0.5, 0.95, 1.3) }
    c.cd = CreateFrame("Cooldown", nil, c, "CooldownFrameTemplate")
    c.cd:SetAllPoints(c.icon)
    pcall(c.cd.SetSwipeTexture, c.cd, ROUND_MASK)
    pcall(c.cd.SetUseCircularEdge, c.cd, true)
    c.cd:SetDrawEdge(false)
    c.cd:SetSwipeColor(0, 0, 0, 0.5)
    c.cd:SetReverse(true)
    c.cd:SetHideCountdownNumbers(true)
    if c.cd.SetDrawBling then c.cd:SetDrawBling(false) end
    local top = CreateFrame("Frame", nil, c)
    top:SetAllPoints()
    top:SetFrameLevel(c.cd:GetFrameLevel() + 2)
    c.top = top
    c.time = top:CreateFontString(nil, "OVERLAY")
    U.NumFont(c.time, 15, p)
    U.CenterText(c.time, c.icon, 0, p)
    c.label = top:CreateFontString(nil, "OVERLAY")
    c.label:SetFont(STANDARD_TEXT_FONT, 12, "OUTLINE")
    c.label:SetPoint("BOTTOM", c.icon, "TOP", 0, 12)
end

local function LitArt(c, p, i)
    c.lit = Tex(c, "OVERLAY", 0, "pip", PIP + 4)
    c.litGlow = Tex(c, "OVERLAY", -1, "glow", PIP * 2.2)
    c.litGlow:SetPoint("CENTER", c.lit, "CENTER")
    c.overText = c:CreateFontString(nil, "OVERLAY")
    c.overText:SetFont(STANDARD_TEXT_FONT, 12, "OUTLINE")
    c.overText:SetTextColor(1, 0.25, 0.25)
    LayoutLit(c, p, i)
end

local function MaxArt(c, p)
    c.maxGlow = Tex(c, "BACKGROUND", 1, "glow", 150)
    c.maxGlow:SetPoint("CENTER", c, "CENTER", 0, 10)
    c.maxRing = Tex(c, "BORDER", 1, (A.LOOKS[p.school] or A.LOOKS.arcane).inner, 92)
    c.maxRing:SetPoint("CENTER", c, "CENTER", 0, 10)
    c.maxText = c:CreateFontString(nil, "OVERLAY")
    c.maxText:SetFont(STANDARD_TEXT_FONT, 14, "THICKOUTLINE")
    c.maxText:SetPoint("TOP", c, "BOTTOM", 0, -2)
    c.maxText:SetText(p.maxLabel or "")
    c.maxLoops = { Loop(c.maxGlow, "alpha", 0.35, 1, 0.6), Loop(c.maxRing, "spin", 360, nil, 10) }
end

local function WarnArt(c, p, icon)
    c.warnRing = Tex(c, "OVERLAY", 4, "ring", 70)
    c.warnRing:SetPoint("CENTER", c, "CENTER", 0, 10)
    c.warnRing:SetVertexColor(RED[1], RED[2], RED[3])
    c.warnText = c:CreateFontString(nil, "OVERLAY")
    U.NumFont(c.warnText, 22, p)
    U.CenterText(c.warnText, icon or c, icon and 0 or 10, p)   -- on the icon, in place of the time
    c.warnText:SetTextColor(RED[1], RED[2], RED[3])
    c.warnLoops = { Loop(c.warnRing, "alpha", 0.15, 1, 0.4) }
end

local function Tint(c, p, n)
    local col = Colors(p, n)
    local k = ns.Bright(p)
    local gk, ik = ns.SizeDim(p)
    local g, r, i = k * gk, k, k * ik
    c.tintN = n
    if c.glow then c.glow:SetVertexColor(col[1] * g, col[2] * g, col[3] * g) end
    if c.ring then c.ring:SetVertexColor(col[1] * r, col[2] * r, col[3] * r) end
    if c.iconRing then c.iconRing:SetVertexColor(col[4], col[5], col[6]) end
    if c.slots then for _, s in ipairs(c.slots) do s:SetVertexColor(col[1], col[2], col[3], c.slotAlpha or 0.7) end end
    if c.strip then
        if c.tc then c.strip:SetStatusBarColor(c.tc[1], c.tc[2], c.tc[3]) else c.strip:SetStatusBarColor(col[4], col[5], col[6]) end
    end
    if c.label then c.label:SetTextColor(col[4], col[5], col[6]) end
    if c.lit and c.over then c.lit:SetVertexColor(1, 0.15, 0.15); c.litGlow:SetVertexColor(1 * g, 0.1 * g, 0.1 * g)
    elseif c.lit and c.tc then c.lit:SetVertexColor(c.tc[1], c.tc[2], c.tc[3]); c.litGlow:SetVertexColor(c.tc[1] * g, c.tc[2] * g, c.tc[3] * g)
    elseif c.lit then c.lit:SetVertexColor(col[4], col[5], col[6]); c.litGlow:SetVertexColor(col[1] * g, col[2] * g, col[3] * g) end
    if c.maxGlow then
        c.maxGlow:SetVertexColor(col[1] * g, col[2] * g, col[3] * g); c.maxRing:SetVertexColor(col[4] * i, col[5] * i, col[6] * i)
        c.maxText:SetTextColor(col[4], col[5], col[6])
    end
    if c.icon then
        local id = U.Resolve(p.iconIds) or (p.iconIds and p.iconIds[#p.iconIds])
        c.icon:SetTexture((id and U.SpellIcon(id)) or ns.FALLBACK_ICON)
    end
end

local function PlayAll(list) if list then for _, ag in ipairs(list) do if not ag:IsPlaying() then ag:Play() end end end end
local function StopAll(list) if list then for _, ag in ipairs(list) do ag:Stop() end end end

----------------------------------------------------------------------
-- Our own frame (shows the numbers we know: Arcane Blast, a readable Scorch, test mode)
----------------------------------------------------------------------
local frames = {}
St.frames = frames

local function Build(p)
    local anims = {}
    rec = anims
    local f = St.BuildFrame(p)
    rec = nil
    f.speedAnims = anims
    return f
end

function St.BuildFrame(p)
    local w = max(110, p.maxStacks * (PIP + GAP) + 30)
    local f = CreateFrame("Frame", "OKSAuras_" .. p.key, UIParent)
    f:SetSize(w, 96)
    f:SetFrameStrata(ns.Strata())
    f:SetClampedToScreen(true)
    f:Hide()
    f.proc = p
    BaseArt(f, p, w)
    f.strip:SetScript("OnUpdate", function(self)
        if self.exp then
            local left = math.max(0, self.exp - GetTime())
            self:SetValue(self.fillUp and (self.dur or 0) - left or left)
        end
    end)
    f.lits = {}
    for i = 1, p.maxStacks do
        local l = CreateFrame("Frame", nil, f)
        l:SetAllPoints()
        LitArt(l, p, i)
        l:Hide()
        f.lits[i] = l
    end
    local m = CreateFrame("Frame", nil, f)
    m:SetAllPoints()
    MaxArt(m, p)
    m:Hide()
    f.max = m
    local wn = CreateFrame("Frame", nil, f)
    wn:SetAllPoints()
    wn:SetFrameLevel(f.top:GetFrameLevel() + 1)
    WarnArt(wn, p, f.icon)
    wn:Hide()
    f.warn = wn
    f.burst = Burst(f, 120)
    f.burst:ClearAllPoints(); f.burst:SetPoint("CENTER", f, "CENTER", 0, 10)

    f.pop = f:CreateAnimationGroup()
    local a = f.pop:CreateAnimation("Alpha"); a:SetFromAlpha(0); a:SetToAlpha(1); a:SetDuration(0.15)
    f.fade = f:CreateAnimationGroup()
    local fa = f.fade:CreateAnimation("Alpha"); fa:SetFromAlpha(1); fa:SetToAlpha(0); fa:SetDuration(0.35)
    f.fade:SetScript("OnFinished", function()
        f:Hide(); f:SetAlpha(1); StopAll(f.loops); StopAll(f.max.maxLoops); StopAll(f.warn.warnLoops)
    end)

    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self) ns.DragStart(self) end)
    f:SetScript("OnDragStop", function(self) ns.DragStop(self, p.key) end)
    f.box = f:CreateTexture(nil, "BACKGROUND", nil, -8)
    f.box:SetAllPoints()
    f.box:SetColorTexture(0.1, 0.6, 1, 0.18)
    f.box:Hide()
    f.boxText = f.top:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.boxText:SetPoint("TOP", f, "TOP", 0, -2)
    f.boxText:Hide()
    return f
end

function St.Get(p)
    frames[p.key] = frames[p.key] or Build(p)
    return frames[p.key]
end

local function ShowFrame(f)
    if not f:IsShown() or f.fade:IsPlaying() then
        f.fade:Stop(); f:SetAlpha(1); f:Show()
        f.pop:Stop(); f.pop:Play()
        PlayAll(f.loops)
        return true
    end
end

local function HideFrame(f, instant)
    if not f:IsShown() then return end
    if instant then
        f.fade:Stop(); f:Hide(); f:SetAlpha(1)
        StopAll(f.loops); StopAll(f.max.maxLoops); StopAll(f.warn.warnLoops)
    elseif not f.fade:IsPlaying() then
        f.fade:Play()
    end
    f.timerKey = nil
end

-- state: stacks, exp, dur, label
local function Render(p, f, st, now)
    local n = st.stacks or 0
    local fx = ns.Fx(p, n)
    if fx.hide and not ns.unlocked and not st.missing then
        HideFrame(f)
        return
    end
    local L = A.LOOKS[(fx.look ~= "none" and fx.look) or p.school] or A.LOOKS.arcane
    if f.lookKey ~= L then f.lookKey = L f.ring:SetTexture(MEDIA .. L.outer) end
    f.icon:SetShown(not fx.noIcon and fx.style ~= "dots")
    f.iconRing:SetShown(not fx.noIcon and fx.style ~= "dots")
    local fresh = ShowFrame(f)
    local style = fx.style or "full"
    if fresh or f.styleKey ~= style then
        f.styleKey = style
        f.ring:SetShown(style ~= "dots"); f.glow:SetShown(style ~= "dots")
        f.styleLook = nil
        if style == "full" then PlayAll(f.loops) else StopAll(f.loops) f.ring:SetRotation(0) end
    end
    if f.styleLook ~= fx.look then
        f.styleLook = fx.look
        f.ring:SetShown(style ~= "dots" and fx.look ~= "none")
        f.glow:SetShown(style ~= "dots" and fx.look ~= "none")   -- None: no glow either
    end
    local tn = n > 0 and n or nil
    if f.tintN ~= tn then Tint(f, p, tn) end
    f:SetAlpha(st.missing and 0.55 or 1)
    f.icon:SetDesaturated(st.missing and true or false)
    local noMarks = fx.noMarks and true or false
    for i = 1, p.maxStacks do f.lits[i]:SetShown(i <= n and not noMarks) end
    if f.noMarks ~= noMarks then
        f.noMarks = noMarks
        if noMarks then for _, s in ipairs(f.slots) do s:Hide() end else LayoutBase(f, p) end
    end
    local full = n >= p.maxStacks
    if full and style ~= "dots" and fx.look ~= "none" then
        if not f.max:IsShown() then f.max:Show() end
        if style == "full" then PlayAll(f.max.maxLoops) else StopAll(f.max.maxLoops) end
    elseif f.max:IsShown() then
        f.max:Hide(); StopAll(f.max.maxLoops)
    end
    local left = st.exp and (st.exp - now) or nil
    if left and left < 0 then left = 0 end
    f.time:SetText((left and ns.Opt(p.key, "timers") and fx.noText ~= true) and ("%d"):format(math.ceil(left)) or "")
    -- colour by time left: every mark and the time strip switch together
    local tc, band = ns.TimeColor(p, left)
    if f.band ~= band or f.bandCol ~= tc then
        f.band, f.bandCol, f.tc = band, tc, tc
        for i, l in ipairs(f.lits) do l.tc = tc Tint(l, p, i) end
        Tint(f, p, f.tintN)
        if tc then f.time:SetTextColor(tc[1], tc[2], tc[3]) else f.time:SetTextColor(1, 1, 1) end
    end
    if ns.Opt(p.key, "timers") and st.exp and st.dur then
        local k = st.exp .. ":" .. st.dur
        if f.timerKey ~= k then f.timerKey = k f.cd:SetCooldown(st.exp - st.dur, st.dur) end
    elseif f.timerKey then
        f.cd:Clear(); f.timerKey = nil
    end
    -- the time strip drains with the time left
    if ns.Cfg(p.key).timeStrip and st.exp and st.dur and st.dur > 0 then
        f.strip.exp, f.strip.dur = st.exp, st.dur
        U.StripStacks(f.strip, n)
        f.strip:SetMinMaxValues(0, st.dur)
        f.strip:SetValue(f.strip.fillUp and st.dur - (left or 0) or (left or 0))
        if not f.strip:IsShown() then f.strip:Show() end
    elseif f.strip:IsShown() then
        f.strip:Hide()
    end
    local wa = ns.WarnAt(p)
    local warn = left and wa > 0 and left <= wa and left > 0 and ns.Opt(p.key, "bigCountdown")
    if warn then
        f.warn.warnText:SetText(fx.noText == true and "" or ("%d"):format(math.ceil(left)))
        f.time:SetText("")   -- the red countdown takes the time's place
        if not f.warn:IsShown() then f.warn:Show() end
        if ns.Static(p) then StopAll(f.warn.warnLoops) else PlayAll(f.warn.warnLoops) end
    elseif f.warn:IsShown() then
        f.warn:Hide(); StopAll(f.warn.warnLoops)
    end
    local dots = style == "dots"
    f.cd:SetAlpha(dots and 0 or 1)
    f.warn.warnRing:SetShown(not dots and fx.look ~= "none")
    f.max.maxRing:SetShown(fx.look ~= "none")
    f.label:SetText((not fx.quiet and ns.Opt(p.key, "labels")) and (st.label or p.label) or "")
end

function St.Apply(p)
    local f = St.Get(p)
    local cfg = ns.Cfg(p.key)
    Tint(f, p, nil)
    local k = 1 / U.Clamp(cfg.animSpeed or 1, 0.1, 2)
    if f.speedK ~= k then
        f.speedK = k
        for _, r in ipairs(f.speedAnims or {}) do r.a:SetDuration(r.dur * k) end
    end
    LayoutBase(f, p)
    if f.strip and not cfg.timeStrip then f.strip:Hide() end
    for i, l in ipairs(f.lits) do LayoutLit(l, p, i) Tint(l, p, i) end
    Tint(f, p, f.tintN)
    Tint(f.max, p, p.maxStacks)
    local bk = ns.Bright(p)
    local gk = ns.SizeDim(p)
    f.burst:SetVertexColor(Colors(p)[4] * bk * gk, Colors(p)[5] * bk * gk, Colors(p)[6] * bk * gk)
    f:SetScale(U.Clamp((ns.db.scale or 1) * (cfg.scale or 1), 0.3, 3))
    f:ClearAllPoints()
    local ps = f:GetScale() or 1   -- offsets count in the frame's own scale; saved places are screen units
    f:SetPoint("CENTER", UIParent, "CENTER", (cfg.x or 0) / ps, (cfg.y or 0) / ps)
    U.NumFont(f.time, 15, p); U.CenterText(f.time, f.icon, 0, p)
    U.NumFont(f.warn.warnText, 22, p); U.CenterText(f.warn.warnText, f.icon, 0, p)
    PlaceTime(f, f.time)
    if f.timeSpot then f.warn.warnText:ClearAllPoints() f.warn.warnText:SetPoint(f.timeSpot[1], f, "CENTER", f.timeSpot[2], f.timeSpot[3]) end
    PlaceMaxText(f.max, f.lowY)
    f:EnableMouse(ns.unlocked and true or false)
    f.box:SetShown(ns.unlocked and true or false)
    f.boxText:SetShown(ns.unlocked and true or false)
    f.boxText:SetText(U.SpellName(p.nameId) or p.key)
    St.ApplyGame(p)
end

----------------------------------------------------------------------
-- The game's aura container (target debuffs in combat)
----------------------------------------------------------------------
local container
local game = {}      -- proc key -> { slots = { key = button }, contents = { frame } }
St.game = game
function St.Container() return container or nil end
local pendingApply = false

local function ContainerOK()
    if container ~= nil then return container or nil end
    container = false
    if C_AddOns and C_AddOns.LoadAddOn then pcall(C_AddOns.LoadAddOn, "Blizzard_AuraContainer") end
    local ok, c = pcall(CreateFrame, "AuraContainer", nil, UIParent, "CustomAuraContainerTemplate")
    if not ok or type(c) ~= "table" or type(c.AddAuraSlot) ~= "function" then
        U.Debug("aura container not available: %s", tostring(c))
        return nil
    end
    pcall(c.SetAllPoints, c, UIParent)
    pcall(c.SetUnit, c, "target")
    pcall(c.SetEnabled, c, true)
    container = c
    if c.SetFrameStrata then pcall(c.SetFrameStrata, c, ns.Strata()) end
    return c
end

-- A colour curve for duration texts: `near` colour/alpha at and under `at` seconds,
-- `far` above
local function Curve(at, near, far)
    if not (C_CurveUtil and C_CurveUtil.CreateColorCurve and CreateColor) then return nil end
    local ok, curve = pcall(C_CurveUtil.CreateColorCurve)
    if not ok or not curve then return nil end
    pcall(curve.SetType, curve, Enum.LuaCurveType and Enum.LuaCurveType.Step)
    pcall(curve.AddPoint, curve, 0, CreateColor(near[1], near[2], near[3], near[4] or 1))
    pcall(curve.AddPoint, curve, at, CreateColor(near[1], near[2], near[3], near[4] or 1))
    pcall(curve.AddPoint, curve, at + 0.05, CreateColor(far[1], far[2], far[3], far[4] or 1))
    return curve
end

-- Whole seconds, rounded up, with no "s" after them (the game's default adds one)
local secFmt
local function SecondsFmt()
    if secFmt ~= nil then return secFmt or nil end
    secFmt = false
    local R = Enum and Enum.NumericRuleFormatRounding
    if not (C_StringUtil and C_StringUtil.CreateNumericRuleFormatter and R) then return nil end
    local ok, f = pcall(C_StringUtil.CreateNumericRuleFormatter)
    if ok and f and pcall(f.SetBreakpoints, f, { { threshold = 0, format = "%d", step = 1, rounding = R.Up } }) then secFmt = f end
    return secFmt or nil
end

-- Formatters that show or hide the number by time left (no colour curve needed):
-- "red" shows whole seconds at w or less, "white" shows them above w. Cached.
local fmtCache = {}
local function RuleFmt(kind, w)
    local key = kind .. ":" .. tostring(w)
    if fmtCache[key] ~= nil then return fmtCache[key] or nil end
    fmtCache[key] = false
    local R = Enum and Enum.NumericRuleFormatRounding
    if not (C_StringUtil and C_StringUtil.CreateNumericRuleFormatter and R) then return nil end
    local ok, f = pcall(C_StringUtil.CreateNumericRuleFormatter)
    if not (ok and f) then return nil end
    local num = { threshold = 0, format = "%d", step = 1, rounding = R.Up }
    local bps = kind == "red" and { num, { threshold = w + 0.05, format = "" } }
        or { { threshold = 0, format = "" }, { threshold = w + 0.05, format = "%d", step = 1, rounding = R.Up } }
    if pcall(f.SetBreakpoints, f, bps) then fmtCache[key] = f end
    return fmtCache[key] or nil
end

-- what the game refused, for /oma scorch
ns.gameTextLog = ns.gameTextLog or {}
local function TryText(p, what, btn, fs, opts)
    local ok, err = pcall(btn.SetDurationText, btn, fs, opts)
    ns.gameTextLog[#ns.gameTextLog + 1] = ("%s %s: %s"):format(p.key, what, ok and "ok" or tostring(err))
    return ok
end

-- noColor / noFormat: the fallbacks when the game refuses one part
local function DurationOptions(curve, noColor, noFormat)
    local o = {}
    if not noFormat then o.textFormatter = SecondsFmt() end
    local prop = Enum.DurationTextBindingProperty and Enum.DurationTextBindingProperty.RemainingDuration
    if curve and prop and not noColor then o.textColor = { curve = curve, property = prop } end
    return next(o) and o or nil
end

-- One slot: the game shows `content` while the debuff is up with at least `minApps`
-- stacks (`maxApps` sets the bar's top; for us only the show/hide matters)
local function AddSlot(p, g, name, minApps, maxApps, build)
    local key = "OKSMA_" .. p.key .. "_" .. name
    local ids = {}
    for _, id in ipairs(p.buffs) do ids[id] = true end
    local ok, btn = pcall(container.AddAuraSlot, container, key, "HARMFUL|PLAYER", {
        templateNames = { "OKSAurasSlotTemplate" },
        candidateFilters = { includeSpellIDs = ids },
    })
    if not ok or type(btn) ~= "table" or not btn.bar then
        U.Debug("slot %s failed: %s", key, tostring(btn))
        return nil
    end
    local content = CreateFrame("Frame", nil, btn.bar)
    content:SetSize(St.Get(p):GetSize())
    content:SetPoint("CENTER", St.Get(p), "CENTER")
    build(content, btn)
    local okBar = pcall(btn.SetApplicationBar, btn, btn.bar, { minApplications = minApps, maxApplications = maxApps })
    if not okBar then btn.bar:Show() end
    g.slots[name] = btn
    g.contents[#g.contents + 1] = content
    return btn, content
end

local function BuildGame(p)
    local c = ContainerOK()
    if not c then return nil end
    local g = { slots = {}, contents = {} }
    -- stacks set to hidden at the start: the game shows nothing until the first shown one
    local first = 0
    for n = 1, p.maxStacks do
        if ns.Fx(p, n).hide then first = n + 1 else break end
    end
    first = math.min(first, p.maxStacks)
    -- base: emblem, empty dots, real time left (red near the end), sweeping ring
    AddSlot(p, g, "base", first, p.maxStacks, function(content, btn)
        BaseArt(content, p)
        U.CenterText(content.time, content.icon, 0, p, true)
        PlaceTime(content, content.time)
        g.lowY, g.timeSpot = content.lowY, content.timeSpot
        local own = ns.Fx(p, 0)
        if own.look == "none" then content.ring:Hide(); content.glow:Hide()
        elseif own.look then content.ring:SetTexture(MEDIA .. (A.LOOKS[own.look] or A.LOOKS.arcane).outer) end
        if own.style == "dots" then
            -- dots only: no emblem, just the empty dots and the time
            content.ring:Hide(); content.glow:Hide(); content.icon:Hide(); content.iconRing:Hide()
            content.cd:SetAlpha(0)
        elseif own.style == "calm" then
            -- stands still
        else
            PlayAll(content.loops)
        end
        if own.noIcon and own.style ~= "dots" then content.icon:Hide(); content.iconRing:Hide(); content.cd:SetAlpha(0) end
        if own.quiet then content.label:Hide() end
        -- "Time left" unticked (or texts off): no time number and no sweep, like the
        -- alerts we draw ourselves. The number is not even handed to the game.
        local showTime = ns.Opt(p.key, "timers") and own.noText ~= true
        if not showTime then content.time:SetText("") content.time:Hide() end
        if own.noMarks then for _, s in ipairs(content.slots) do s:Hide() end end
        if ns.Opt(p.key, "timers") then pcall(btn.SetDurationCooldown, btn, content.cd) else content.cd:SetAlpha(0) end
        ns.gameTextLog[#ns.gameTextLog + 1] = p.key .. " time number: " .. (showTime and "on" or "off (Time left unticked)")
        -- near the end the big red countdown takes over the same spot: this one hides
        -- itself by its formatter (no colour curve, so it can never fall back to "15s")
        local w = ns.WarnAt(p)
        local big = w > 0 and ns.Opt(p.key, "bigCountdown")
        local white = big and RuleFmt("white", w) or SecondsFmt()
        -- the time strip, driven by the game (set its direction before binding)
        if ns.Cfg(p.key).timeStrip and btn.SetDurationBar then
            local o = {}
            if Enum.StatusBarInterpolation then o.interpolation = Enum.StatusBarInterpolation.Immediate end
            local TD = Enum.StatusBarTimerDirection
            if TD then o.direction = (ns.Cfg(p.key).stripFill and TD.ElapsedTime) or TD.RemainingTime end
            local ok = pcall(btn.SetDurationBar, btn, content.strip, o) or pcall(btn.SetDurationBar, btn, content.strip)
            ns.gameTextLog[#ns.gameTextLog + 1] = p.key .. " time strip: " .. (ok and "ok" or "refused")
            content.strip:SetShown(ok and true or false)
        end
        if not showTime then content.label:SetText(p.label) return end
        g.baseBtn, g.baseTime = btn, content.time
        local done = white and TryText(p, "time", btn, content.time, { textFormatter = white })
        if done and not big and w > 0 then
            -- no big countdown: the time itself turns red near the end, if the game takes it
            local curve = Curve(w, { RED[1], RED[2], RED[3], 1 }, { 1, 1, 1, 1 })
            if curve then TryText(p, "time+red", btn, content.time, DurationOptions(curve)) end
        end
        if not done then done = TryText(p, "time plain fmt", btn, content.time, DurationOptions(nil, true)) end
        if not done then TryText(p, "time bare", btn, content.time) end
        content.label:SetText(p.label)
    end)
    -- one lit dot per stack
    for i = 1, p.maxStacks do
        if not ns.Fx(p, 0).noMarks then
            AddSlot(p, g, "pip" .. i, math.max(i, first), math.max(i, first), function(content) content.fxN = i LitArt(content, p, i) end)
        end
    end
    -- full stacks: big glow, spinning inner ring, text, pulsing
    if ns.Fx(p, 0).style ~= "dots" and ns.Fx(p, 0).look ~= "none" then AddSlot(p, g, "max", p.maxStacks, p.maxStacks, function(content)
        content.fxN = p.maxStacks
        MaxArt(content, p)
        PlaceMaxText(content, g.lowY)
        local own = ns.Fx(p, 0)
        if own.look == "none" then content.maxRing:Hide()
        elseif own.look then content.maxRing:SetTexture(MEDIA .. (A.LOOKS[own.look] or A.LOOKS.arcane).inner) end
        if own.style ~= "calm" then PlayAll(content.maxLoops) end
    end) end
    -- running out: a big red countdown that is invisible until the last `warn` sec
    if ns.WarnAt(p) > 0 and ns.Opt(p.key, "bigCountdown") and ns.Fx(p, 0).noText ~= true then
        local wb = AddSlot(p, g, "warn", first, p.maxStacks, function(content, btn)
            -- above the base slot's icon, swipe and time (another slot's frame)
            local holder = CreateFrame("Frame", nil, content)
            holder:SetAllPoints()
            holder:SetFrameLevel(content:GetFrameLevel() + 20)
            content.warnText = holder:CreateFontString(nil, "OVERLAY")
            U.NumFont(content.warnText, 22, p)
            U.CenterText(content.warnText, content.icon or content, not content.icon and 10 or 0, p, true)
            if g.timeSpot then content.warnText:ClearAllPoints() content.warnText:SetPoint(g.timeSpot[1], content, "CENTER", g.timeSpot[2], g.timeSpot[3]) end
            content.warnText:SetTextColor(RED[1], RED[2], RED[3])
            local red = RuleFmt("red", ns.WarnAt(p))
            if not (red and TryText(p, "red countdown", btn, content.warnText, { textFormatter = red })) then
                content.warnText:Hide()
                g.noRed = true
            end
            -- a blink, not a size pulse, so the numbers stay crisp
            local ag = content:CreateAnimationGroup(); ag:SetLooping("BOUNCE")
            local s = ag:CreateAnimation("Alpha")
            s:SetFromAlpha(0.55); s:SetToAlpha(1); s:SetDuration(0.4)
            if not ns.Static(p) then ag:Play() end
        end)
        -- no red countdown after all: the white time must show to the end
        if (not wb or g.noRed) and g.baseBtn then
            TryText(p, "time (no red)", g.baseBtn, g.baseTime, { textFormatter = SecondsFmt() })
        end
    end
    return g
end

local function TalentOK(p)
    return ns.Specced(p)
end

-- an alert was deleted: the game stops drawing its target stacks (out of a fight; in
-- one it can't be changed, and a /reload clears it)
function St.GameOff(p)
    local g = game[p.key]
    if not g or not container or U.InCombat() then return end
    for name in pairs(g.slots or {}) do pcall(container.SetAuraSlotEnabled, container, "OKSMA_" .. p.key .. "_" .. name, false) end
end

function St.ApplyGame(p)
    if p.unit ~= "target" then return end
    if U.InCombat() then pendingApply = true return end
    local cfg = ns.Cfg(p.key)
    local want = cfg.enabled and TalentOK(p) and not ns.unlocked and ns.Opt(p.key, "gameDraw") and not cfg.soundOnly
    local g = game[p.key]
    if want and not g then
        local anims = {}
        rec = anims
        g = BuildGame(p)
        rec = nil
        if g then g.speedAnims = anims end
        game[p.key] = g or false
    end
    if not g then return end
    local f = St.Get(p)
    local scale = f:GetScale()
    local k = 1 / U.Clamp(cfg.animSpeed or 1, 0.1, 2)
    for _, r in ipairs(g.speedAnims or {}) do r.a:SetDuration(r.dur * k) end
    for _, content in ipairs(g.contents) do
        pcall(content.SetScale, content, scale)
        Tint(content, p, content.fxN)
    end
    for name in pairs(g.slots) do pcall(container.SetAuraSlotEnabled, container, "OKSMA_" .. p.key .. "_" .. name, want and true or false) end
    g.on = want
end

-- Colour by time left on the marks the game draws: the time itself is hidden there in
-- a fight, so it is counted from your own casts (Scorch). Only our own textures are
-- touched, with plain numbers; a refusal changes nothing.
local function GameBand(p, tc, band)
    local g = game[p.key]
    if not g or (g.band == band and g.bandCol == tc) or (g.bandFails or 0) >= 3 then return end
    local allOk = true
    for _, content in ipairs(g.contents) do
        if content.lit or content.strip then
            local ok = pcall(function()
                local col = Colors(p, content.fxN)
                local c1, c2, c3 = col[4], col[5], col[6]
                local g1, g2, g3 = col[1], col[2], col[3]
                local gk = ns.Bright(p) * (ns.SizeDim(p))
                g1, g2, g3 = g1 * gk, g2 * gk, g3 * gk
                if tc then c1, c2, c3, g1, g2, g3 = tc[1], tc[2], tc[3], tc[1] * gk, tc[2] * gk, tc[3] * gk end
                if content.lit and not content.over then
                    content.lit:SetVertexColor(c1, c2, c3)
                    if content.litGlow then content.litGlow:SetVertexColor(g1, g2, g3) end
                end
                if content.strip then content.strip:SetStatusBarColor(c1, c2, c3) end
            end)
            if ok then content.tc = tc else allOk = false end
        end
    end
    -- /oma scorch shows the first outcome; a refused change is tried again (3 times at most)
    local fight = InCombatLockdown and InCombatLockdown()
    if tc and fight and not g.bandLogged then
        g.bandLogged = true
        ns.gameTextLog[#ns.gameTextLog + 1] = p.key .. " colour by time, in a fight: " .. (allOk and "ok" or "refused")
    end
    if allOk then g.band, g.bandCol, g.bandFails = band, tc, nil
    else g.bandFails = (g.bandFails or 0) + 1 end
end

St.game = game   -- built once per session (a change needs a /reload); the tests clear it
function St.GameContents(p) local g = game[p.key] return g and g.contents or {} end
function St.UsesGame(p)
    local g = game[p.key]
    return g and g.on or false
end

----------------------------------------------------------------------
-- Reading the stacks
----------------------------------------------------------------------
local est = {}   -- proc key -> { [targetKey] = { stacks, exp, dur } }
St.est = est
local cur = {}   -- proc key -> last shown state (stacks, exp, src) for sounds and effects

-- The debuff on the target with plain values (out of combat, or when not hidden)
local function ReadTarget(p)
    if not (C_UnitAuras and C_UnitAuras.GetAuraDataByIndex) then return nil end
    if not (UnitExists and UnitExists("target")) then return false end
    local hidden = false
    for i = 1, 40 do
        local ok, a = pcall(C_UnitAuras.GetAuraDataByIndex, "target", i, "HARMFUL|PLAYER")
        if not ok then return nil end
        if a == nil then break end
        if U.IsSecret(a) then hidden = true break end
        local id = a.spellId
        if U.IsSecret(id) then hidden = true break end
        if p.buffSet[id] then
            local n = U.Num(a.applications)
            local exp, dur = U.Num(a.expirationTime), U.Num(a.duration)
            if n == nil then return nil end
            return true, max(n, 1), exp, dur
        end
    end
    if hidden then return nil end
    return false
end

local function TargetKey()
    local g = UnitGUID and UnitGUID("target")
    if g == nil then return nil end
    if U.IsSecret(g) then return "current" end
    return g
end

-- Your own Scorch casts: +1 stack, 30 sec (Forever: always applies on hit)
function St.OnCast(spellID)
    local now = GetTime()
    for _, p in ipairs(ns.PROCS) do
        if p.kind == "stacks" and p.spells then
            for _, id in ipairs(p.spells) do
                if id == spellID then
                    if p.unit == "target" and p.refresh then
                        local k = TargetKey()
                        if k then
                            est[p.key] = est[p.key] or {}
                            local e = est[p.key][k]
                            if not e or (e.exp and now > e.exp) then e = { stacks = 0 } est[p.key][k] = e end
                            e.stacks = min(p.maxStacks, e.stacks + 1)
                            e.exp, e.dur = now + p.duration, p.duration
                        end
                    elseif p.unit == "player" then
                        St.ArcaneCast(p, now)
                    end
                end
            end
        end
    end
end

function St.OnTargetChanged()
    for key, list in pairs(est) do list.current = nil end
    -- forget finished entries
    local now = GetTime()
    for _, list in pairs(est) do
        for k, e in pairs(list) do if e.exp and now > e.exp + 1 then list[k] = nil end end
    end
    if container then pcall(container.UpdateAllAuras, container) end
end

local function TargetState(p, now, inCombat)
    local on, n, exp, dur = ReadTarget(p)
    local k = TargetKey()
    local list = est[p.key]
    if on == true then
        -- the real thing: correct our count with it
        if k then
            est[p.key] = list or {}
            est[p.key][k] = { stacks = n, exp = exp, dur = dur }
        end
        return { stacks = n, exp = exp, dur = dur, src = "aura" }
    elseif on == false and not inCombat then
        -- (in combat "not found" may only mean hidden, so it doesn't clear our count)
        if list and k then list[k] = nil end
        return nil
    end
    -- hidden: our count
    local e = list and k and list[k]
    if e and e.exp and now < e.exp then
        return { stacks = e.stacks, exp = e.exp, dur = e.dur, src = "count" }
    end
    return nil
end

----------------------------------------------------------------------
-- Arcane Blast: mana cost and casts
----------------------------------------------------------------------
local ab = { count = 0, base = {}, last = nil }
St.ab = ab

local function Learn(id, v)
    if v and v > 0 and (not ab.base[id] or v < ab.base[id]) then ab.base[id] = v end
end

-- Stacks from the cost, or nil when it can't tell (cost hidden, or 0 with Clearcasting)
function St.ArcaneFromCost(p)
    local id = U.Resolve(p.spells)
    if not id then return nil end
    local c = U.ManaCost(id)
    if not c or c <= 0 then return nil end
    Learn(id, c)
    local rel = c / ab.base[id]
    local g = 1
    for _, list in ipairs(p.costRefs) do
        local r = U.Resolve(list)
        local rc = r and U.ManaCost(r)
        if rc and rc > 0 then
            Learn(r, rc)
            g = rc / ab.base[r]
            break
        end
    end
    local a = rel / g - 1
    local b = rel - g
    local n = (math.abs(a - floor(a + 0.5)) <= math.abs(b - floor(b + 0.5))) and a or b
    n = floor(n + 0.5)
    return U.Clamp(n, 0, p.maxStacks)
end

function St.ArcaneCast(p, now)
    if ab.count == 0 or not ab.exp or now > ab.exp then
        ab.count, ab.first, ab.exp = 0, now, now + p.duration
    end
    ab.count = min(p.maxStacks, ab.count + 1)
    ab.castAt = now
end

local function ArcaneState(p, now, inCombat)
    -- the debuff itself, if the client ever lets us see it
    if C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID then
        local ok, a = pcall(C_UnitAuras.GetPlayerAuraBySpellID, p.buffs[1])
        if ok and type(a) == "table" and not U.IsSecret(a) then
            local n, exp, dur = U.Num(a.applications), U.Num(a.expirationTime), U.Num(a.duration)
            if n then
                ab.count, ab.exp = max(n, 1), exp
                return { stacks = max(n, 1), exp = exp, dur = dur or p.duration, src = "aura" }
            end
        elseif ok and a == nil and not inCombat then
            -- none: this is the base cost
            local id = U.Resolve(p.spells)
            local c = id and U.ManaCost(id)
            if c and c > 0 then ab.base[id] = c end
            ab.count, ab.exp = 0, nil
        end
    end
    if ab.exp and now > ab.exp + 0.3 then ab.count, ab.exp = 0, nil end
    local fromCost
    local n = St.ArcaneFromCost(p)
    fromCost = n ~= nil
    local justCast = ab.castAt and now - ab.castAt < 0.4
    if n ~= nil then
        if n == 0 then
            if justCast and ab.count > 0 then n = ab.count else ab.count, ab.exp = 0, nil return nil end
        else
            if not ab.exp and ab.castAt and ab.castAt + p.duration > now then
                -- still up after the 18 sec we expected: count from the last cast
                ab.exp = ab.castAt + p.duration
            end
            if n > ab.count or not justCast then ab.count = n end
            n = ab.count
        end
    else
        n = ab.count
        if n == 0 then return nil end
    end
    return { stacks = n, exp = ab.exp, dur = p.duration, src = fromCost and "cost" or "count" }
end

----------------------------------------------------------------------
-- Evaluating one stack display (called from Core's Tick)
----------------------------------------------------------------------
function St.Eval(p, now, inCombat)
    local f = St.Get(p)
    local c = cur[p.key] or {}
    cur[p.key] = c
    if not TalentOK(p) then
        HideFrame(f, true)
        A.Edge(p, false)
        return
    end
    local st
    if p.unit == "player" then st = ArcaneState(p, now, inCombat) else st = TargetState(p, now, inCombat) end
    local gameDraws = St.UsesGame(p)
    local cfg = ns.Cfg(p.key)
    -- missing: in combat, a target you can attack and none of your stacks on it
    if not st and cfg.missing and p.unit == "target" and inCombat and UnitExists and UnitExists("target")
        and UnitCanAttack and UnitCanAttack("player", "target") and not (UnitIsDead and UnitIsDead("target")) then
        if not c.missing then c.missing = true ns.PlaySound(cfg.missingSound or "none", nil, p) end
        Render(p, f, { stacks = 0, missing = true, label = (U.SpellName(p.nameId) or p.label) .. " missing" }, now)
        A.Edge(p, false)
        c.stacks, c.warned = 0, nil
        c.src = nil
        return
    end
    c.missing = nil
    if st then
        local n = st.stacks or 0
        -- sounds: a stack's own sound when reached (full stacks by default), once when running out
        local fx = ns.Fx(p, n)
        if n > (c.stacks or 0) then
            if cfg.goal and n > cfg.goal then ns.PlaySound(cfg.goalSound or "alarm", nil, p)
            elseif fx.sound and fx.sound ~= "none" then ns.PlaySound(fx.sound, nil, p) end
            if n >= p.maxStacks and not gameDraws and fx.style ~= "dots" and fx.look ~= "none" then if not ns.Static(p) then f.burst.ag:Stop() f.burst.ag:Play() end end
        end
        local left = st.exp and st.exp - now
        local wa = ns.WarnAt(p)
        local warning = left and wa > 0 and left <= wa and left > 0
        if warning then
            if not c.warned then
                c.warned = true
                ns.PlaySound(ns.WarnSound(p), nil, p)
            end
        else
            c.warned = nil
        end
        A.Edge(p, (fx.glow or (warning and cfg.warnGlow)) and true or false, n)
        c.stacks = n
        if gameDraws then
            HideFrame(f)
            GameBand(p, ns.TimeColor(p, left))
        else
            Render(p, f, st, now)
        end
    else
        c.stacks, c.warned = 0, nil
        A.Edge(p, false)
        HideFrame(f)
        GameBand(p, nil, nil)
    end
    c.src = st and st.src or nil
end

-- Test mode: the dots fill one by one, then the last seconds count down. Alone
-- (solo) it also plays the full-stack and running-out sounds.
local fake = {}
function St.ResetFake()
    wipe(fake)
    if St.EndAllActive then St.EndAllActive() end
end

function St.ShowFake(p, solo)
    local f = St.Get(p)
    local now = GetTime()
    local wa = ns.WarnAt(p)
    local warnFor = wa > 0 and wa or 3
    if ns.unlocked or not ns.testStart then
        Render(p, f, { stacks = p.maxStacks, exp = now + warnFor, dur = p.duration, label = p.label }, now)
        return
    end
    local z = fake[p.key] or {}
    fake[p.key] = z
    local t = now - ns.testStart
    local step = 0.7
    local n, exp
    if ns.testStacks then
        -- one stack on its own (the stack preview)
        n = min(p.maxStacks, ns.testStacks)
        exp = ns.testStart + 30
    else
        n = min(p.maxStacks, 1 + floor(t / step))
        exp = ns.testStart + step * p.maxStacks + warnFor + 0.5
    end
    local fx = ns.Fx(p, n)
    if n > (z.n or 0) then
        if solo and fx.sound and fx.sound ~= "none" then ns.PlaySound(fx.sound, true, p) end
        if n >= p.maxStacks and fx.style ~= "dots" and fx.look ~= "none" then if not ns.Static(p) then f.burst.ag:Stop() f.burst.ag:Play() end end
    end
    z.n = n
    local warning = wa > 0 and exp - now <= wa
    if solo and warning and not z.warned then z.warned = true ns.PlaySound(ns.WarnSound(p), true, p) end
    if now > exp then
        HideFrame(f)
        A.Edge(p, false)
        return
    end
    A.Edge(p, (fx.glow or (warning and ns.Cfg(p.key).warnGlow)) and true or false, n)
    Render(p, f, { stacks = n, exp = exp, dur = exp - ns.testStart, label = p.label }, now)
end

function St.Hide(p, instant)
    local f = frames[p.key]
    if f then HideFrame(f, instant) end
    if cur[p.key] then cur[p.key].stacks = 0 end
end

function St.SetUnlocked(on)
    for _, p in ipairs(ns.PROCS) do
        if p.kind == "stacks" or p.kind == "spellcd" then
            local f = (p.kind == "stacks") and St.Get(p) or St.GetCd(p)
            f:EnableMouse(on)
            f.box:SetShown(on)
            f.boxText:SetShown(on)
            if p.kind == "stacks" then St.ApplyGame(p) end
        end
    end
end

-- Out of combat again: apply what had to wait
function St.OnRegenEnabled()
    if pendingApply then
        pendingApply = false
        for _, p in ipairs(ns.PROCS) do if p.kind == "stacks" then St.ApplyGame(p) end end
    end
end

function St.Source(p)
    return cur[p.key] and cur[p.key].src
end

----------------------------------------------------------------------
-- Fire Blast: cooldown ring, a tick 1 sec before ready, a burst when ready
----------------------------------------------------------------------
local cds, cdState = {}, {}
St.cdState = cdState

local function BuildCd(p)
    local f = CreateFrame("Frame", "OKSAuras_" .. p.key, UIParent)
    f:SetSize(80, 80)
    f:SetFrameStrata(ns.Strata())
    f:SetClampedToScreen(true)
    f:Hide()
    f.proc = p
    local look = A.LOOKS[p.school] or A.LOOKS.arcane
    f.glow = Tex(f, "BACKGROUND", 0, "glow", 110)
    f.glow:SetPoint("CENTER")
    f.ring = Tex(f, "BORDER", 0, look.outer, 84)
    f.ring:SetPoint("CENTER")
    f.inner = Tex(f, "BORDER", 1, look.inner, 66)
    f.inner:SetPoint("CENTER")
    f.icon = f:CreateTexture(nil, "ARTWORK", nil, 1)
    f.icon:SetSize(40, 40)
    f.icon:SetPoint("CENTER")
    f.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    if f.CreateMaskTexture then
        local m = f:CreateMaskTexture()
        m:SetTexture(ROUND_MASK, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        m:SetAllPoints(f.icon)
        f.icon:AddMaskTexture(m)
    end
    f.iconRing = Tex(f, "ARTWORK", 2, "ring", 54)
    f.iconRing:SetPoint("CENTER")
    f.strip = U.NewStrip(f, 44, 2)
    f.strip:SetPoint("TOP", f.icon, "BOTTOM", 0, -5)
    f.cd = CreateFrame("Cooldown", nil, f, "CooldownFrameTemplate")
    f.cd:SetAllPoints(f.icon)
    pcall(f.cd.SetSwipeTexture, f.cd, ROUND_MASK)
    pcall(f.cd.SetUseCircularEdge, f.cd, true)
    f.cd:SetDrawEdge(false)
    f.cd:SetSwipeColor(0, 0, 0, 0.65)
    f.cd:SetHideCountdownNumbers(true)
    if f.cd.SetDrawBling then f.cd:SetDrawBling(false) end
    local top = CreateFrame("Frame", nil, f)
    top:SetAllPoints()
    top:SetFrameLevel(f.cd:GetFrameLevel() + 2)
    f.top = top
    f.time = top:CreateFontString(nil, "OVERLAY")
    U.NumFont(f.time, 16, p)
    U.CenterText(f.time, f.icon, 0, p)
    f.label = top:CreateFontString(nil, "OVERLAY")
    f.label:SetFont(STANDARD_TEXT_FONT, 12, "OUTLINE")
    f.label:SetPoint("TOP", f, "BOTTOM", 0, 6)
    f.burst = Burst(top, 150)
    f.readyLoops = { Loop(f.ring, "spin", -360, nil, 14), Loop(f.inner, "spin", 360, nil, 11), Loop(f.glow, "alpha", 0.45, 1, 0.8) }
    f.soon = Loop(f.iconRing, "alpha", 0.3, 1, 0.3)

    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self) ns.DragStart(self) end)
    f:SetScript("OnDragStop", function(self) ns.DragStop(self, p.key) end)
    f.box = f:CreateTexture(nil, "BACKGROUND", nil, -8)
    f.box:SetAllPoints()
    f.box:SetColorTexture(0.1, 0.6, 1, 0.18)
    f.box:Hide()
    f.boxText = top:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.boxText:SetPoint("TOP", f, "TOP", 0, -2)
    f.boxText:Hide()
    return f
end

function St.GetCd(p)
    if not cds[p.key] then
        local anims = {}
        rec = anims
        cds[p.key] = BuildCd(p)
        rec = nil
        cds[p.key].speedAnims = anims
    end
    return cds[p.key]
end

function St.ApplyCd(p)
    local f = St.GetCd(p)
    local cfg = ns.Cfg(p.key)
    local col = Colors(p)
    local bk = ns.Bright(p)
    local gk, ik = ns.SizeDim(p)
    local g, r, i = bk * gk, bk, bk * ik
    f.glow:SetVertexColor(col[1] * g, col[2] * g, col[3] * g)
    f.ring:SetVertexColor(col[1] * r, col[2] * r, col[3] * r)
    f.inner:SetVertexColor(col[4] * i, col[5] * i, col[6] * i)
    f.iconRing:SetVertexColor(col[4], col[5], col[6])
    -- the time strip: a line under the icon, or an arc beside it
    if not U.StripArc(f.strip, f.strip.bg, cfg.timeStrip, f.icon, 40, cfg) then
        U.StripPlain(f.strip, f.strip.bg)
        f.strip:SetOrientation("HORIZONTAL")
        f.strip:ClearAllPoints()
        local thick, side = U.StripThick(cfg.timeStrip, nil, cfg), U.StripSide(cfg)
        if side then
            -- upright, beside the icon
            f.strip:SetOrientation("VERTICAL")
            f.strip:SetSize(thick, 44)
            f.strip:SetPoint("CENTER", f.icon, "CENTER", side * (25 + thick / 2), 0)
        else
            f.strip:SetSize(44, thick)
            f.strip:SetPoint("TOP", f.icon, "BOTTOM", 0, -5)
        end
    end
    local arcNow = U.StripIsArc(cfg.timeStrip)
    U.StripLook(f.strip, cfg, arcNow and U.ArcSide(cfg.timeStrip) or nil, nil, (not arcNow) and U.StripSide(cfg) and true or false)
    f.burst:SetVertexColor(col[4] * g, col[5] * g, col[6] * g)
    f.label:SetTextColor(col[4], col[5], col[6])
    local k = 1 / U.Clamp(cfg.animSpeed or 1, 0.1, 2)
    if f.speedK ~= k then
        f.speedK = k
        for _, r in ipairs(f.speedAnims or {}) do r.a:SetDuration(r.dur * k) end
    end
    local id = U.Resolve(p.iconIds) or p.iconIds[#p.iconIds]
    f.icon:SetTexture(U.SpellIcon(id) or ns.FALLBACK_ICON)
    f:SetScale(U.Clamp((ns.db.scale or 1) * (cfg.scale or 1), 0.3, 3))
    f:ClearAllPoints()
    local ps = f:GetScale() or 1   -- offsets count in the frame's own scale; saved places are screen units
    f:SetPoint("CENTER", UIParent, "CENTER", (cfg.x or 0) / ps, (cfg.y or 0) / ps)
    f.timeSize = nil; U.NumFont(f.time, 16, p); U.CenterText(f.time, f.icon, 0, p)
    -- Rings: another school's art, or None (the icon alone)
    local lk = cfg.look and cfg.look ~= "none" and A.LOOKS[cfg.look] or A.LOOKS[p.school] or A.LOOKS.arcane
    if f.lookKey ~= lk then f.lookKey = lk f.ring:SetTexture(MEDIA .. lk.outer) f.inner:SetTexture(MEDIA .. lk.inner) end
    if cfg.look == "none" then f.glow:Hide(); f.inner:Hide(); f.ring:Hide() StopAll(f.readyLoops) end
    f:EnableMouse(ns.unlocked and true or false)
    f.box:SetShown(ns.unlocked and true or false)
    f.boxText:SetShown(ns.unlocked and true or false)
    f.boxText:SetText(U.SpellName(p.nameId) or p.key)
end

-- The cooldown's length: learned from the game out of combat, else 8 sec minus
-- Improved Fire Blast
local function CdLength(p)
    local learned = ns.db.cdLength and ns.db.cdLength[p.key]
    if learned then return learned end
    local len = p.baseCd
    if p.cdTalent and U.AnyKnown(p.cdTalent) then len = len - (p.cdTalentCut or 0) end
    return len
end

function St.OnCdCast(spellID)
    local now = GetTime()
    for _, p in ipairs(ns.PROCS) do
        if p.kind == "spellcd" then
            for _, id in ipairs(p.spell) do
                if id == spellID then
                    local s = cdState[p.key] or {}
                    cdState[p.key] = s
                    s.castAt, s.ticked, s.endAt = now, false, now + CdLength(p)
                end
            end
        end
    end
end

-- per-alert cooldown settings
local function Flag(p, name, def)
    local v = ns.Cfg(p.key)[name]
    if v == nil then v = p[name] end
    if v == nil then v = def end
    return v
end
function St.TickAt(p) return Flag(p, "tickAt", 1) end
-- the countdown number's colour once it is about to be ready (green unless picked)
local GREEN = { 0.25, 1, 0.3 }
function St.SoonColor(p) return ns.Cfg(p.key).soonColor or GREEN end
-- the number on a cooldown alert: white while it counts, bigger and green once it is
-- about to be ready (shown then even with "Seconds left" off, unless the big countdown is off)
local function CdNumber(f, p, left, soon)
    local show = left and left > 0 and (ns.Opt(p.key, "timers") or (soon and ns.Opt(p.key, "bigCountdown")))
    f.time:SetText(show and ("%d"):format(math.ceil(left)) or "")
    local size = soon and 22 or 16
    if f.timeSize ~= size then f.timeSize = size U.NumFont(f.time, size, p) U.CenterText(f.time, f.icon, 0, p) end
    local tc = ns.TimeColor(p, left)
    if tc then f.time:SetTextColor(tc[1], tc[2], tc[3])
    elseif soon then local c = St.SoonColor(p) f.time:SetTextColor(c[1], c[2], c[3]) else f.time:SetTextColor(1, 1, 1) end
end
St.Flag = Flag

local function ShowCd(f, ready)
    if not f:IsShown() then f:Show() end
    local noIcon = ns.Cfg(f.proc.key).icon == false   -- Display: Icon unticked
    if f.noIcon ~= noIcon then
        f.noIcon = noIcon
        f.icon:SetShown(not noIcon); f.iconRing:SetShown(not noIcon); f.cd:SetAlpha(noIcon and 0 or 1)
    end
    if ready then
        f.icon:SetDesaturated(false)
        f.icon:SetVertexColor(1, 1, 1)
        f:SetAlpha(1)
        local bare = ns.Cfg(f.proc.key).look == "none"   -- Rings: None = the icon alone
        if ns.Static(f.proc) or bare then StopAll(f.readyLoops) else PlayAll(f.readyLoops) end
        f.glow:SetShown(not bare); f.inner:SetShown(not bare); f.ring:SetShown(not bare)
    else
        f.icon:SetDesaturated(true)
        f.icon:SetVertexColor(0.75, 0.75, 0.75)
        f:SetAlpha(0.85)
        StopAll(f.readyLoops)
        f.glow:Hide(); f.inner:Hide()
        f.ring:SetShown(ns.Cfg(f.proc.key).look ~= "none")
    end
end

-- While active: is the buff up, how long is left (nil = unknown), its stacks
local function ActiveNow(p, s, now, inCombat)
    if not p.act or ns.Cfg(p.key).activeShow == false then return false end
    local D = ns.Detect
    local on, stacks, exp = D.Aura(p.act)
    if on == true then
        local left = exp and exp > 0 and exp - now or nil
        return true, left, (p.activeStacks and stacks) or nil
    elseif on == false and not inCombat then
        return false   -- in combat a hidden buff may read as "not there"
    end
    -- Combustion: its cooldown only starts when the buff ends, so while it is up the
    -- spell is "on hold" (isEnabled false). Readable in combat when not secret.
    if p.cdHold then
        local id = U.Resolve(p.spell)
        local info = id and C_Spell and C_Spell.GetSpellCooldown and U.Tbl(U.Call(C_Spell.GetSpellCooldown, id))
        local en = info and U.Bool(info.isEnabled)
        if en == false then
            D.Manager(p.act, now)   -- finds the icon, so its stack text can be read
            local n
            if p.activeStacks then n = D.ManagerCount(p.act) end
            return true, nil, n
        elseif en == true then
            local dur = U.Num(info.duration)
            if U.Bool(info.isActive) and dur and dur > 1.5 then return false, nil, nil, true end   -- ended for sure
        end
    end
    -- unreadable (in combat): the Cooldown Manager icon, if it tracks the buff
    local m = D.Manager(p.act, now)
    if m == true then
        local left = p.activeFor and s.castAt and s.castAt + p.activeFor - now
        local n
        if p.activeStacks then n = D.ManagerCount(p.act) end
        return true, (left and left > 0) and left or nil, n
    elseif m == false and not (p.activeFor and s.castAt and now < s.castAt + p.activeFor) then
        return false
    end
    -- last resort: a fixed length from your cast (Arcane Power)
    if p.activeFor and s.castAt and now < s.castAt + p.activeFor then
        return true, s.castAt + p.activeFor - now
    end
    if m == false then return false end
    return nil   -- nothing could tell (e.g. the Cooldown Manager icon between rescans)
end

-- back from the active look to the normal cooldown look
local function EndActive(f, p, s)
    if s then s.active = nil end
    if not f then return end
    f.cd:SetAlpha(1)
    if f.activeEdge then f.activeEdge = nil A.Edge(p, false) end
    if f.wasActive then f.wasActive = nil St.ApplyCd(p) end
end
St.EndActive = EndActive
function St.EndAllActive()
    for key, f in pairs(cds) do if f.wasActive then EndActive(f, ns.PROC_BY[key], cdState[key]) end end
end

local function ShowActive(f, p, s, left, stacks, fresh)
    f.wasActive = true
    local cfg = ns.Cfg(p.key)
    if not f:IsShown() then f:Show() end
    f:SetAlpha(1)
    f.icon:SetDesaturated(false); f.icon:SetVertexColor(1, 1, 1)
    f.cd:SetAlpha(0)
    local look = cfg.activeLook
    local bare = look == "none"
    local lk = (look and look ~= "none" and A.LOOKS[look]) or A.LOOKS[p.school] or A.LOOKS.arcane
    if f.lookKey ~= lk then f.lookKey = lk f.ring:SetTexture(MEDIA .. lk.outer) f.inner:SetTexture(MEDIA .. lk.inner) end
    local c = cfg.activeColor or ns.ColorOf(p)
    local bk = ns.Bright(p)
    local gk, ik = ns.SizeDim(p)
    f.glow:SetVertexColor(c[1] * bk * gk, c[2] * bk * gk, c[3] * bk * gk)
    f.ring:SetVertexColor(c[1] * bk, c[2] * bk, c[3] * bk)
    f.inner:SetVertexColor((c[4] or c[1]) * bk * ik, (c[5] or c[2]) * bk * ik, (c[6] or c[3]) * bk * ik)
    f.glow:SetShown(not bare); f.ring:SetShown(not bare); f.inner:SetShown(not bare)
    if bare or ns.Static(p) or cfg.activeStyle == "calm" then StopAll(f.readyLoops) else PlayAll(f.readyLoops) end
    -- Combustion: its stacks; Arcane Power: the time left
    if U.Has(stacks) then
        f.time:SetTextColor(1, 1, 1)
        pcall(f.time.SetText, f.time, stacks)
    elseif left and ns.Opt(p.key, "timers") then
        CdNumber(f, p, left, false)
    else
        f.time:SetText("")
    end
    f.label:SetText(ns.Opt(p.key, "labels") and "ACTIVE" or "")
    if fresh then
        ns.PlaySound(cfg.activeSound or p.activeSound or "none", nil, p)
        if not bare and not ns.Static(p) then f.burst.ag:Stop(); f.burst.ag:Play() end
    end
    local eg = cfg.activeGlow and true or false
    if f.activeEdge ~= eg then f.activeEdge = eg A.Edge(p, eg) end
end

function St.EvalCd(p, now, inCombat)
    local f = St.GetCd(p)
    local s = cdState[p.key] or {}
    cdState[p.key] = s
    local id = U.Resolve(p.spell)
    if not id or not ns.Specced(p) then
        if s.active or f.wasActive then EndActive(f, p, s) end
        f:Hide()
        return
    end
    -- while active: its own look wins over the cooldown
    local act, aLeft, aStacks, sure = ActiveNow(p, s, now, inCombat)
    if ns.debugActive and p.act then
        local function v(x) if U.IsSecret(x) then return "secret" end return tostring(x) end
        local id = U.Resolve(p.spell)
        local info = id and C_Spell and C_Spell.GetSpellCooldown and U.Tbl(U.Call(C_Spell.GetSpellCooldown, id))
        local au = ns.Detect.Aura(p.act)
        local mg = ns.Detect.Manager(p.act, now)
        local dur = info and U.Num(info.duration)
        local line = ("%s: active %s%s | aura %s | manager %s | isEnabled %s | isActive %s | cd %s"):format(p.key, tostring(act),
            sure and " (cooldown started)" or "", v(au), v(mg), v(info and info.isEnabled), v(info and info.isActive),
            dur and ("%.0f"):format(dur) or v(info and info.duration))
        if s.dbg ~= line then s.dbg = line U.Print(line) end
    end
    if sure then s.lastOn = nil end
    if act then
        s.lastOn, s.lastLeft, s.lastStacks = now, aLeft and (now + aLeft) or nil, aStacks
    elseif s.active and s.lastOn then
        -- readings drop out for a moment in fights: hold the active look instead of
        -- flickering. "Not there": 1 sec. Unknown: until a reading says otherwise
        -- (at most its fixed length, or 25 sec for Combustion).
        local hold = act == false and 1 or (p.activeFor or 25)
        if now - s.lastOn < hold then
            act, aLeft, aStacks = true, s.lastLeft and (s.lastLeft - now) or nil, s.lastStacks
            if aLeft and aLeft <= 0 then act = false end
        end
    end
    if act then
        ShowActive(f, p, s, aLeft, aStacks, not s.active)
        s.active = true
        return
    elseif s.active then
        s.lastOn = nil
        EndActive(f, p, s)
        ns.PlaySound(ns.Cfg(p.key).activeEndSound or "none", nil, p)
    end
    local info = C_Spell and C_Spell.GetSpellCooldown and U.Tbl(U.Call(C_Spell.GetSpellCooldown, id))
    local active, gcd, start, dur
    if info then
        active, gcd = U.Bool(info.isActive), U.Bool(info.isOnGCD)
        start, dur = U.Num(info.startTime), U.Num(info.duration)
        if active == nil and start and dur then active = start > 0 and dur > 0; gcd = dur <= 1.5 end
    end
    if active == nil then f:Hide() return end
    local onCd = active and not gcd
    if onCd and start and dur and dur > 1.5 then
        s.endAt = start + dur
        if not inCombat then
            ns.db.cdLength = ns.db.cdLength or {}
            -- only a whole cooldown teaches the length (not one already running at login)
            if s.castAt and math.abs(start - s.castAt) < 0.5 then ns.db.cdLength[p.key] = dur end
        end
    end
    -- the ring: the game's duration object where it exists, else our numbers
    if onCd then
        local shown = false
        if C_Spell.GetSpellCooldownDuration and f.cd.SetCooldownFromDurationObject then
            local ok, obj = pcall(C_Spell.GetSpellCooldownDuration, id)
            if ok and obj ~= nil and s.durKey ~= s.endAt then
                if pcall(f.cd.SetCooldownFromDurationObject, f.cd, obj, true) then s.durKey = s.endAt; shown = true end
            elseif s.durKey == s.endAt then
                shown = true
            end
        end
        if not shown and s.endAt and s.cdKey ~= s.endAt then
            local len = (start and dur and dur > 1.5) and dur or CdLength(p)
            f.cd:SetCooldown(s.endAt - len, len)
            s.cdKey = s.endAt
        end
        local left = s.endAt and s.endAt - now
        -- the time strip drains until it is ready
        if ns.Cfg(p.key).timeStrip and s.endAt then
            U.StripTime(f.strip, s.endAt, (start and dur and dur > 1.5) and dur or CdLength(p))
            local col = Colors(p)
            local tc = ns.TimeColor(p, left)
            if tc then f.strip:SetStatusBarColor(tc[1], tc[2], tc[3]) else f.strip:SetStatusBarColor(col[4], col[5], col[6]) end
        else U.StripOff(f.strip) end
        -- one second left: tick and a quick pulse
        local tickAt = St.TickAt(p)
        local soon = left and tickAt > 0 and left <= tickAt and left > 0
        CdNumber(f, p, left, soon)
        if soon and not s.ticked then
            s.ticked = true
            ns.PlaySound(ns.Cfg(p.key).tickSound or p.tickSound or "tick", nil, p)
            if not ns.Static(p) then f.soon:Play() end
        end
        f.label:SetText("")
        local visible = Flag(p, "showOnCd", true) or soon
        if visible and (inCombat or ns.Opt(p.key, "cdOutOfCombat")) then ShowCd(f, false) else f:Hide() end
        s.wasOnCd = true
    else
        f.time:SetText("")
        f.soon:Stop()
        U.StripOff(f.strip)
        if s.wasOnCd then
            s.wasOnCd = false
            s.flashUntil = now + 3
            s.ticked, s.durKey, s.cdKey = false, nil, nil
            f.cd:Clear()
            ns.PlaySound(ns.Cfg(p.key).sound, nil, p)
            if not ns.Static(p) and ns.Cfg(p.key).look ~= "none" then f.burst.ag:Stop(); f.burst.ag:Play() end
        end
        local flashing = s.flashUntil and now < s.flashUntil
        if (inCombat and Flag(p, "showReady", true)) or flashing then
            ShowCd(f, true)
            f.label:SetText(ns.Opt(p.key, "labels") and "READY" or "")
        else
            f:Hide()
        end
    end
end

-- Test mode: 3 sec of cooldown, the tick at 1 sec, then the ready burst
function St.ShowFakeCd(p, solo)
    local f = St.GetCd(p)
    local now = GetTime()
    if ns.unlocked or not ns.testStart then
        ShowCd(f, true)
        f.label:SetText("READY")
        return
    end
    local z = fake[p.key] or {}
    fake[p.key] = z
    local tickAt = St.TickAt(p)
    local readyAt = ns.testStart + max(3, tickAt + 2)
    if now < readyAt then
        if not z.cd then z.cd = true f.cd:SetCooldown(ns.testStart, readyAt - ns.testStart) end
        if ns.Cfg(p.key).timeStrip then U.StripTime(f.strip, readyAt, readyAt - ns.testStart) else U.StripOff(f.strip) end
        ShowCd(f, false)
        CdNumber(f, p, readyAt - now, tickAt > 0 and readyAt - now <= tickAt)
        f.label:SetText("")
        if readyAt - now <= tickAt and not z.ticked then
            z.ticked = true
            if not ns.Static(p) then f.soon:Play() end
            if solo then ns.PlaySound(ns.Cfg(p.key).tickSound or p.tickSound or "tick", true, p) end
        end
    elseif p.act and ns.Cfg(p.key).activeShow ~= false and now >= readyAt + 1.5 and now < readyAt + 5 then
        -- then a short look at it while active
        ShowActive(f, p, z, readyAt + 5 - now, p.activeStacks and 3 or nil, not z.active)
        z.active = true
    elseif z.active then
        EndActive(f, p, z)
        ShowCd(f, true)
        f.label:SetText("READY")
    else
        if not z.ready then
            z.ready = true
            f.cd:Clear(); f.soon:Stop(); f.time:SetText("")
            if not ns.Static(p) and ns.Cfg(p.key).look ~= "none" then f.burst.ag:Stop(); f.burst.ag:Play() end
            if solo then ns.PlaySound(ns.Cfg(p.key).sound, true, p) end
        end
        ShowCd(f, true)
        f.label:SetText("READY")
    end
end

function St.HideCd(p)
    local f = cds[p.key]
    if f and f.wasActive then EndActive(f, p, cdState[p.key]) end
    if f then f:Hide() end
end
