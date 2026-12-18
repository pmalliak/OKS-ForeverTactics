-- OKS Mage Auras: small helpers. Every read of game data goes through here, so that a
-- secret value (Forever hides many values from addons in combat) or a missing API
-- can never break the addon: they simply read as nil ("can't tell").
local ADDON, ns = ...

local U = {}
ns.U = U

local pcall, type, tonumber = pcall, type, tonumber
local issecret = _G.issecretvalue

function U.IsSecret(v)
    if issecret == nil then return false end
    local ok, r = pcall(issecret, v)
    return ok and r == true
end

-- Is there a value (a secret counts)? Checks for a secret first: on Forever even
-- comparing a secret with nil can be an error
function U.Has(v)
    if U.IsSecret(v) then return true end
    return v ~= nil
end

-- v when it is a plain value of the wanted Lua type, else nil
local function plain(v, want)
    if U.IsSecret(v) or v == nil then return nil end
    if want and type(v) ~= want then return nil end
    return v
end
function U.Num(v) return plain(v, "number") end
function U.Str(v) return plain(v, "string") end
function U.Bool(v) return plain(v, "boolean") end
function U.Tbl(v) return plain(v, "table") end

-- Calls fn(...) safely: its first result, or nil if it is missing or errors
function U.Call(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, r = pcall(fn, ...)
    if ok then return r end
    return nil
end

function U.InCombat()
    return (UnitAffectingCombat and UnitAffectingCombat("player") == true) or
           (InCombatLockdown and InCombatLockdown() == true) or false
end

----------------------------------------------------------------------
-- Spells
----------------------------------------------------------------------
local known = {}       -- spell id -> true/false (cleared when spells change)
local resolved = {}    -- rank list -> highest known id, or false

function U.ClearSpellCache()
    wipe(known)
    wipe(resolved)
end

function U.IsKnown(id)
    local k = known[id]
    if k ~= nil then return k end
    local r = U.Bool(U.Call(IsPlayerSpell, id))
    if not r then r = U.Bool(U.Call(IsSpellKnown, id)) end
    if not r and C_SpellBook then
        r = U.Bool(U.Call(C_SpellBook.IsSpellKnown, id))
        if not r then r = U.Bool(U.Call(C_SpellBook.IsSpellInSpellBook, id)) end
    end
    known[id] = r == true
    return known[id]
end

-- The highest known rank of a list of spell ids (lists are ordered low to high)
function U.Resolve(list)
    if type(list) == "number" then return U.IsKnown(list) and list or nil end
    local r = resolved[list]
    if r ~= nil then return r or nil end
    for i = #list, 1, -1 do
        if U.IsKnown(list[i]) then resolved[list] = list[i] return list[i] end
    end
    resolved[list] = false
    return nil
end

function U.AnyKnown(list)
    if not list then return false end
    for i = 1, #list do if U.IsKnown(list[i]) then return true end end
    return false
end

function U.SpellName(id)
    if C_Spell and C_Spell.GetSpellName then return U.Str(U.Call(C_Spell.GetSpellName, id)) end
    return U.Str(U.Call(GetSpellInfo, id))
end

function U.SpellIcon(id)
    if C_Spell and C_Spell.GetSpellTexture then
        local t = U.Call(C_Spell.GetSpellTexture, id)
        if not U.IsSecret(t) and t then return t end
    end
    local t = U.Call(GetSpellTexture, id)
    if not U.IsSecret(t) then return t end
    return nil
end

-- Cast time in ms, or nil when unreadable
function U.CastTime(id)
    if C_Spell and C_Spell.GetSpellInfo then
        local info = U.Tbl(U.Call(C_Spell.GetSpellInfo, id))
        return info and U.Num(info.castTime) or nil
    end
    local ok, _, _, _, ct = pcall(GetSpellInfo, id)
    return ok and U.Num(ct) or nil
end

-- Mana cost, or nil when unreadable. A spell with no cost entry at all reads 0.
local MANA = (Enum and Enum.PowerType and Enum.PowerType.Mana) or 0
function U.ManaCost(id)
    local fn = (C_Spell and C_Spell.GetSpellPowerCost) or GetSpellPowerCost
    local costs = U.Call(fn, id)
    if costs == nil or U.IsSecret(costs) or type(costs) ~= "table" then return nil end
    for i = 1, #costs do
        local c = U.Tbl(costs[i])
        if c then
            local t = U.Num(c.type)
            if t == nil or t == MANA then
                local v = c.cost
                if U.IsSecret(v) then return nil end
                return tonumber(v)
            end
        end
    end
    return 0
end

----------------------------------------------------------------------
-- Output
----------------------------------------------------------------------
local PREFIX = "|cff8a5cffOKS Mage Auras|r: "
function U.Print(fmt, ...)
    local msg = select("#", ...) > 0 and fmt:format(...) or fmt
    DEFAULT_CHAT_FRAME:AddMessage(PREFIX .. msg)
end

function U.Debug(fmt, ...)
    if ns.db and ns.db.debug then U.Print("|cff999999" .. fmt .. "|r", ...) end
end

function U.Clamp(v, lo, hi)
    if v < lo then return lo end
    if v > hi then return hi end
    return v
end

-- Numbers on an icon: centred on the icon itself, with room both sides. Digits sit low
-- in their line (room for letters below the line) and leave a gap on the right, so
-- they move 1 px up and right to look centred.
function U.CenterText(fs, anchor, dy, p, game)
    if not fs or not anchor then return end
    local ox, oy = 0, 0
    if p and ns.Cfg then local c = ns.Cfg(p.key) ox, oy = c.numX or 0, c.numY or 0 end
    fs:ClearAllPoints()
    -- measured in game (Panos's screenshots, his font): small digits sit ~2.4 units left
    -- and ~0.6 high of the middle, big ones ~1.5 left and ~2 high
    local size = 16
    if fs.GetFont then local ok, _, sz = pcall(fs.GetFont, fs) if ok and type(sz) == "number" then size = sz end end
    -- between the two measured sizes (15 and 26) the offset slides along
    local k = math.max(0, math.min(1, (size - 15) / 11))
    local bx, by = 2.4 + (1.5 - 2.4) * k, -0.6 + (-2 + 0.6) * k
    fs:SetPoint("CENTER", anchor, "CENTER", bx + ox, by + (dy or 0) + oy)
    if fs.SetJustifyH then fs:SetJustifyH("CENTER") end
    if fs.SetJustifyV then fs:SetJustifyV("MIDDLE") end
    if fs.SetWordWrap then fs:SetWordWrap(false) end
end

-- A number's font for an alert: its base size times the alert's Number size, and smaller
-- on shrunk alerts (75% at half size or less) with a thinner outline below 80%
function U.NumFont(fs, base, p)
    if not fs then return end
    local mul, outline = 1, "THICKOUTLINE"
    if p and ns.Cfg then
        local c = ns.Cfg(p.key)
        local sc = math.max(0.3, math.min(3, ((ns.db and ns.db.scale) or 1) * (c.scale or 1)))
        if sc < 1 then mul = 0.75 + 0.25 * math.max(0, math.min(1, (sc - 0.5) / 0.5)) end
        if sc < 0.8 then outline = "OUTLINE" end
        mul = mul * (c.numSize or 1)
    end
    local size = math.max(6, math.floor(base * mul + 0.5))
    if fs.omaSize ~= size or fs.omaOutline ~= outline then
        fs.omaSize, fs.omaOutline = size, outline
        fs:SetFont(STANDARD_TEXT_FONT, size, outline)
    end
end

-- A thin time strip: a line that drains with the time left. Fed either with plain
-- numbers (end time and length) or with one of the game's duration objects, which
-- works even when the time itself is hidden from addons.
function U.NewStrip(parent, w, thick)
    local s = CreateFrame("StatusBar", nil, parent)
    s:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
    s:SetSize(w, thick or 2)
    s:SetMinMaxValues(0, 1); s:SetValue(1)
    local bg = s:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(); bg:SetColorTexture(0, 0, 0, 0.5)
    s.bg = bg
    s:SetScript("OnUpdate", function(self)
        if self.endAt then
            local left = math.max(0, self.endAt - GetTime())
            self:SetValue(self.fillUp and (self.len or 0) - left or left)
        end
    end)
    s:Hide()
    return s
end
function U.StripTime(s, endAt, len)
    if U.IsSecret(endAt) or U.IsSecret(len) or not (endAt and len and len > 0) then return U.StripOff(s) end
    -- an armed timer owns the fill: take it back before plain values
    if s.obj ~= nil and s.ClearTimerDuration then pcall(s.ClearTimerDuration, s) end
    s.obj = nil
    if s.endAt ~= endAt or s.len ~= len then
        s.endAt, s.len = endAt, len
        s:SetMinMaxValues(0, len)
    end
    local left = math.max(0, endAt - GetTime())
    s:SetValue(s.fillUp and len - left or left)
    if not s:IsShown() then s:Show() end
end
local function ArmObj(s, obj)
    s.endAt, s.len = nil, nil
    s.objFill = s.fillUp
    local I = Enum.StatusBarInterpolation and Enum.StatusBarInterpolation.Immediate
    local TD = Enum.StatusBarTimerDirection
    local D = TD and ((s.fillUp and TD.ElapsedTime) or TD.RemainingTime)
    s:SetMinMaxValues(0, 1)
    if not (pcall(s.SetTimerDuration, s, obj, I, D) or pcall(s.SetTimerDuration, s, obj)) then return false end
    if s.SetToTargetValue then pcall(s.SetToTargetValue, s) end
    s.obj = obj
    return true
end
function U.StripObj(s, obj)
    if obj == nil or not s.SetTimerDuration then return U.StripOff(s) end
    if s.obj ~= obj or s.objFill ~= s.fillUp then
        if not ArmObj(s, obj) then return U.StripOff(s) end
    end
    if not s:IsShown() then s:Show() end
    return true
end
function U.StripOff(s)
    if s.obj ~= nil and s.ClearTimerDuration then pcall(s.ClearTimerDuration, s) end
    s.endAt, s.len, s.obj = nil, nil, nil
    if s:IsShown() then s:Hide() end
end

-- The time strip's shape, the same choice on every alert: true = a thin line, "bar" =
-- a thick line, "arcL" / "arcR" = a curved arc on that side of the icon that drains
-- from the top down. U.StripArc places the arc and says so; a line is placed by the
-- caller (it depends on the alert), after U.StripPlain.
local ARC_TEX = "Interface\\AddOns\\" .. ADDON .. "\\Media\\Textures\\stackarc"
function U.StripIsArc(v) return v == "arcL" or v == "arcR" or v == "arcBoth" end
-- which side the (first) arc stands on: -1 = left, 1 = right
function U.ArcSide(v) return (v == "arcL" or v == "arcBoth") and -1 or 1 end

-- "arcBoth": an arc on each side of the icon, both draining with the time. With stacks
-- the left arc is the first stack and the right arc the second: below two stacks the
-- right arc is an empty slot (U.StripStacks tells the strip how many stacks there are).
-- The right arc is a twin: a child of the strip that copies its timer, values and
-- colour every frame, so every alert kind drives it without knowing about it.
local function TwinEmpty(self)
    if self.obj ~= nil and self.ClearTimerDuration then pcall(self.ClearTimerDuration, self) end
    self.obj = nil
    self:SetMinMaxValues(0, 1); self:SetValue(0)
end
local function TwinCopy(self, m)
    local lo, hi = m:GetMinMaxValues()
    self:SetMinMaxValues(lo, hi)
    self:SetValue(m:GetValue())
end
local function TwinBody(self)
    local m = self.main
    local r, g, b, a = m:GetStatusBarColor()
    if type(r) == "number" and not U.IsSecret(r) and (r ~= self.cr or g ~= self.cg or b ~= self.cb) then
        self.cr, self.cg, self.cb = r, g, b
        self:SetStatusBarColor(r, g, b, a)
    end
    if m.twinNeed and m.twinNeed < 2 then return TwinEmpty(self) end
    if m.obj ~= nil then
        if (self.obj ~= m.obj or self.objFill ~= self.fillUp) and not ArmObj(self, m.obj) then TwinEmpty(self) end
        return
    end
    if self.obj ~= nil and self.ClearTimerDuration then pcall(self.ClearTimerDuration, self) end
    self.obj = nil
    pcall(TwinCopy, self, m)
end
-- (inside the game's own aura buttons our bars may be off limits in a fight: never an
-- error per frame, and after a few refusals the twin rests until the next layout)
local function TwinUpdate(self)
    if (self.fails or 0) >= 5 then return end
    if pcall(TwinBody, self) then self.fails = 0 else self.fails = (self.fails or 0) + 1 end
end
function U.StripTwin(s)
    if s.twin then return s.twin end
    local t = U.NewStrip(s, 4, 4)
    t:SetValue(0)
    t.main = s
    t:SetScript("OnUpdate", TwinUpdate)
    s.twin = t
    return t
end
-- stacks = how many stacks the alert has now (nil = no stacks to tell: both arcs run)
function U.StripStacks(s, stacks)
    if not s then return end
    if U.IsSecret(stacks) then stacks = nil end
    s.twinNeed = stacks
    if s.twin and s.both and s.twin:IsShown() then TwinUpdate(s.twin) end
end
-- cfg.stripThickK / cfg.stripLenK: the alert's own thickness and length, as a share of
-- the usual size (nil = 1)
-- cfg.stripSide: "right" / "left" = a straight strip standing upright on that side
function U.StripSide(cfg)
    local v = cfg and cfg.stripSide
    return (v == "right" and 1) or (v == "left" and -1) or nil
end
function U.StripK(cfg, name) return U.Clamp(cfg and tonumber(cfg[name]) or 1, 0.25, 4) end
function U.StripThick(v, k, cfg) return math.max(1, (v == "bar" and 6 or 2) * math.max(1, k or 1) * U.StripK(cfg, "stripThickK")) end
function U.StripArc(s, bg, v, anchor, isz, cfg)
    if not U.StripIsArc(v) then return false end
    local side = U.ArcSide(v)
    local h = isz * 1.9 * U.StripK(cfg, "stripLenK")
    local w = isz * 1.9 * 0.47 * U.StripK(cfg, "stripThickK")
    local function Place(b, bbg, sd)
        local tex = ARC_TEX .. (sd < 0 and "L" or "R")
        b:SetStatusBarTexture(tex)
        if bbg then bbg:SetTexture(tex) bbg:SetVertexColor(1, 1, 1, 0.18) end
        b:SetOrientation("VERTICAL")
        if b.SetReverseFill then b:SetReverseFill(false) end
        b:ClearAllPoints()
        b:SetSize(w, h)
        b:SetPoint("CENTER", anchor, "CENTER", sd * (isz / 2 + 4 + w / 2), 0)
    end
    Place(s, bg, side)
    s.arc = true
    if v == "arcBoth" then
        local t = U.StripTwin(s)
        Place(t, t.bg, -side)
        s.bothNext = true   -- (U.StripLook, which ends every layout, takes it over)
    end
    return true
end
function U.StripPlain(s, bg)
    if not s.arc then return end
    s.arc = nil
    s:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
    if bg then bg:SetColorTexture(0, 0, 0, 0.5) end
    if s.SetReverseFill then s:SetReverseFill(false) end
end

-- The look of any time strip, the same choices on every alert (cfg of the alert):
--   stripTex   nil = plain, "soft" = glossy, "stripes" = slanted stripes
--   stripLines nil, or the number of sections (4, 5, 10) marked with dark lines
--   stripRev   empties (or fills) from the other end
--   stripFill  fills up as the time passes instead of draining
-- Called at the end of every strip layout, after its size, orientation and (for an arc)
-- its side are set. arcSide = -1 / 1 for an arc, nil for a straight one; baseRev = the
-- layout's own reverse fill.
local WHITE = "Interface\\Buttons\\WHITE8X8"
local TEXDIR = "Interface\\AddOns\\" .. ADDON .. "\\Media\\Textures\\"
U.STRIP_BAR = { soft = "barsoft", stripes = "barstripes" }
U.STRIP_ARC = { soft = "stackarcsoft", stripes = "stackarcstripes" }
U.STRIP_LINES = { [4] = true, [5] = true, [10] = true }
-- The fill texture: a design, and (lines = 4 / 5 / 10) cut into that many sections by
-- see-through gaps, the way the shield arcs are cut
function U.StripTex(design, arcSide, lines)
    lines = U.STRIP_LINES[lines] and lines or nil
    if arcSide then
        return TEXDIR .. (U.STRIP_ARC[design] or "stackarc") .. (lines or "") .. (arcSide < 0 and "L" or "R")
    end
    if lines then return TEXDIR .. "bar" .. (U.STRIP_BAR[design] and design or "plain") .. lines end
    return U.STRIP_BAR[design] and (TEXDIR .. U.STRIP_BAR[design]) or WHITE
end
function U.StripLook(s, cfg, arcSide, baseRev, vertical)
    if not s then return end
    cfg = cfg or {}
    -- the second arc of "arcs on both sides": same look, mirrored; gone in any other shape
    if s.twin then
        s.both = (s.bothNext and arcSide) and true or nil
        s.bothNext = nil
        if s.both then
            U.StripLook(s.twin, cfg, -arcSide, baseRev)
            s.twin.cr = nil
            s.twin.fails = 0
            s.twin:Show()
        else
            s.twin:Hide()
        end
    end
    s.lookTex = U.StripTex(cfg.stripTex, arcSide, cfg.stripLines)
    -- (a new texture can lose the bar's colour: put it back)
    local r, g, b, al = s:GetStatusBarColor()
    s:SetStatusBarTexture(s.lookTex)
    if type(r) == "number" then s:SetStatusBarColor(r, g, b, al) end
    if not arcSide and s.SetRotatesTexture then pcall(s.SetRotatesTexture, s, vertical and true or false) end
    s.lookRev = ((baseRev and true or false) ~= (cfg.stripRev and true or false))
    if s.SetReverseFill then s:SetReverseFill(s.lookRev) end
    local fill = cfg.stripFill and true or nil
    if s.fillUp ~= fill then
        s.fillUp = fill
        -- a running plain timer shows the new way round at once
        if s.endAt and s.len then
            local left = math.max(0, s.endAt - GetTime())
            s:SetValue(fill and s.len - left or left)
        end
    end
    -- its own length (a straight one; an arc was sized by U.StripArc)
    local lk = U.StripK(cfg, "stripLenK")
    if not arcSide and lk ~= 1 then
        local w, h = s:GetSize()
        if vertical then s:SetSize(w or 0, (h or 0) * lk) else s:SetSize((w or 0) * lk, h or 0) end
    end
    s.lines = U.STRIP_LINES[cfg.stripLines] and cfg.stripLines or nil
    -- the backing takes the same shape, so the gaps between sections stay see-through
    local bg = s.bg
    if bg then
        if arcSide then
            bg:SetTexCoord(0, 1, 0, 1)
            bg:SetTexture(s.lookTex); bg:SetVertexColor(1, 1, 1, 0.18)
        elseif s.lines then
            bg:SetTexture(s.lookTex); bg:SetVertexColor(0, 0, 0, 0.5)
            -- (upright: the picture's length runs from the bottom to the top)
            if vertical then bg:SetTexCoord(1, 0, 0, 0, 1, 1, 0, 1) else bg:SetTexCoord(0, 1, 0, 1) end
        else
            bg:SetTexCoord(0, 1, 0, 1)
            bg:SetColorTexture(0, 0, 0, 0.5)
        end
    end
end
