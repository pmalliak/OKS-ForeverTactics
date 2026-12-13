-- OKS Mage Auras: how each proc is seen.
--
-- Forever hides the player's buffs from addons in combat and closes the combat log, so
-- a proc is read from several sources, each returning true (up), false (not up) or nil
-- (can't tell right now):
--   Aura      the buff itself (out of combat: real stacks and time left)
--   Manager   the game's Cooldown Manager buff icons (Tracked Buffs). An icon holding
--             an aura keeps its instance ID; in combat it is secret, but its presence
--             still tells the buff is up. Needs the Cooldown Manager switched on.
--   Side      a side effect the client still shows: a spell turning free or instant,
--             or faster (cast time against reference spells, so haste cancels out)
--   Glow      the game's own button glow or proc overlay for the proc
local ADDON, ns = ...
local U = ns.U

local D = {}
ns.Detect = D

local floor, abs, log = math.floor, math.abs, math.log

----------------------------------------------------------------------
-- Aura (out of combat, or whenever the client lets us read it)
----------------------------------------------------------------------
-- Returns active, stacks, expirationTime, duration, auraInstanceID (nil when unreadable)
function D.Aura(p)
    if not (C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID) or not p.buffs then return nil end
    local unreadable = false
    for _, id in ipairs(p.buffs) do
        local ok, a = pcall(C_UnitAuras.GetPlayerAuraBySpellID, id)
        if not ok or U.IsSecret(a) then
            unreadable = true
        elseif type(a) == "table" then
            local stacks = U.Num(a.applications)
            local exp, dur = U.Num(a.expirationTime), U.Num(a.duration)
            local inst = a.auraInstanceID
            return true, (stacks and stacks > 0) and stacks or 1, exp, dur, inst
        end
    end
    if unreadable then return nil end
    return false
end

----------------------------------------------------------------------
-- Cooldown Manager
----------------------------------------------------------------------
local VIEWERS = { "BuffIconCooldownViewer", "BuffBarCooldownViewer" }
local found, scanAt = {}, {}

local function Matches(p, item)
    local info = U.Tbl(rawget(item, "cooldownInfo"))
    if not info then return false end
    local set = p.buffSet
    local function m(v) v = U.Num(v) return v ~= nil and set[v] == true end
    if m(info.spellID) or m(info.overrideSpellID) or m(info.linkedSpellID) or m(info.overrideTooltipSpellID) then
        return true
    end
    local linked = U.Tbl(info.linkedSpellIDs)
    if linked then
        for i = 1, #linked do if m(linked[i]) then return true end end
    end
    return false
end

local function Visible(f)
    if type(f) ~= "table" or type(f.IsVisible) ~= "function" then return false end
    local ok, v = pcall(f.IsVisible, f)
    return ok and v == true
end

local function FindItem(p)
    for _, name in ipairs(VIEWERS) do
        local v = _G[name]
        if type(v) == "table" and type(v.GetItemFrames) == "function" then
            local ok, items = pcall(v.GetItemFrames, v)
            if ok and type(items) == "table" then
                for i = 1, #items do
                    local it = items[i]
                    if type(it) == "table" and Matches(p, it) then return it, v end
                end
            end
        end
    end
end

-- The Cooldown Manager icon for this proc (rescanned at most once a second)
function D.ManagerItem(p, now)
    local f = found[p.key]
    if f and Matches(p, f.item) then return f.item, f.row end
    found[p.key] = nil
    if scanAt[p.key] and now - scanAt[p.key] < 1 then return nil end
    scanAt[p.key] = now
    local item, row = FindItem(p)
    if item then found[p.key] = { item = item, row = row } return item, row end
end

-- true / false / nil, plus the aura instance ID (maybe secret) for the real timer
function D.Manager(p, now)
    local item, row = D.ManagerItem(p, now)
    if not item or not Visible(row) then return nil end
    local inst = rawget(item, "auraInstanceID")
    if U.IsSecret(inst) then return true, inst end
    if inst ~= nil then return true, inst end
    return false
end

-- The stack text the Cooldown Manager icon shows: a number, a secret (only good for
-- FontString:SetText), or nil
function D.ManagerCount(p)
    local f = found[p.key]
    if not f then return nil end
    local item = f.item
    local fs = type(item.GetApplicationsFontString) == "function" and U.Call(item.GetApplicationsFontString, item)
    if type(fs) ~= "table" or type(fs.GetText) ~= "function" then return nil end
    local ok, t = pcall(fs.GetText, fs)
    if not ok then return nil end
    if U.IsSecret(t) then return t end
    if t == nil or t == "" then return 1 end
    return tonumber(t)
end

-- "on" / "off" / nil: whether the Cooldown Manager is switched on
function D.ManagerOn()
    local v = C_CVar and U.Call(C_CVar.GetCVar, "cooldownViewerEnabled")
    if v == "1" then return "on" elseif v == "0" then return "off" end
    return nil
end

function D.ResetManager() wipe(found) wipe(scanAt) end

----------------------------------------------------------------------
-- Glow (button glow and proc overlay events; spell IDs can be secret: then ignored)
----------------------------------------------------------------------
local glowing, overlay = {}, {}
function D.SetGlow(id, on) id = U.Num(id) if id then glowing[id] = on or nil end end
function D.SetOverlay(id, on) id = U.Num(id) if id then overlay[id] = on or nil end end
function D.ClearOverlays() wipe(overlay) end

local function Overlayed(id)
    if glowing[id] then return true end
    local fn = (C_SpellActivationOverlay and C_SpellActivationOverlay.IsSpellOverlayed) or IsSpellOverlayed
    return U.Bool(U.Call(fn, id)) == true
end

function D.Glow(p)
    for id in pairs(overlay) do
        if p.buffSet[id] then return true end
    end
    if not p.glow then return nil end
    if p.glowShared and not U.AnyKnown(p.talent) then return nil end
    local id = U.Resolve(p.glow)
    if not id then return nil end
    if Overlayed(id) then return true end
    -- A shared glow being off is no proof the proc is gone (and vice versa it is a hint
    -- only), so it never says false
    if p.glowShared then return nil end
    return false
end

----------------------------------------------------------------------
-- Side effects
----------------------------------------------------------------------
local side = {}   -- proc key -> memory (usual values seen)
function D.ResetSide() wipe(side) end
local function Mem(p)
    local m = side[p.key]
    if not m then m = { seen = {}, base = {} } side[p.key] = m end
    return m
end

-- Every checked spell reads 0 (after each was seen above 0)
local function AllZero(p, reader)
    local d, m = p.detect, Mem(p)
    local count, zero, positive = 0, 0, false
    for _, list in ipairs(d.spells) do
        local id = U.Resolve(list)
        local v = id and reader(id)
        if v then
            count = count + 1
            if v > 0 then
                m.seen[id] = true
                positive = true
            elseif m.seen[id] then
                zero = zero + 1
            end
        end
    end
    if count == 0 then return nil end
    if positive then return false end
    if zero >= d.need then return true end
    return nil
end

local function zeroCost(p) return AllZero(p, U.ManaCost) end
local function zeroCast(p) return AllZero(p, U.CastTime) end

-- One spell turns free while at least one reference still costs mana
local function freeTarget(p)
    local d, m = p.detect, Mem(p)
    local id = U.Resolve(d.target)
    local v = id and U.ManaCost(id)
    if not v then return nil end
    if v > 0 then m.seen[id] = true return false end
    if not m.seen[id] then return nil end
    for _, list in ipairs(d.refs) do
        local r = U.Resolve(list)
        local rv = r and U.ManaCost(r)
        if rv and rv > 0 then return true end
    end
    return nil   -- every spell free (Clearcasting): can't tell
end

-- Stacks from the ratio "now / usual", each stack taking `step` off. Additive
-- (1 - n*step) and multiplicative ((1-step)^n) stacking are both tried; the closer wins.
function D.StacksFromRatio(rel, step)
    local add = floor((1 - rel) / step + 0.5)
    if rel <= 0 then return add end
    local mul = floor(log(rel) / log(1 - step) + 0.5)
    if abs((1 - step) ^ mul - rel) < abs((1 - add * step) - rel) then return mul end
    return add
end

-- The target spell casts faster than usual compared with reference spells
local function castRatio(p)
    local d, m = p.detect, Mem(p)
    local tid = U.Resolve(d.target)
    local tct = tid and U.CastTime(tid)
    if not tct then return nil end
    if m.target ~= tid then m.target = tid; wipe(m.base) end
    local used, best = 0, nil
    for _, list in ipairs(d.refs) do
        local r = U.Resolve(list)
        local rct = r and U.CastTime(r)
        if rct and rct > 0 then
            used = used + 1
            if tct <= 0 then
                -- instant target while a reference is still slow: all stacks
                if next(m.base) then return true, p.maxStacks end
                return nil
            end
            local ratio = tct / rct
            if not m.base[r] or ratio > m.base[r] then m.base[r] = ratio end
            local rel = ratio / m.base[r]
            if not best or rel > best then best = rel end
        end
    end
    if used == 0 or not best then return nil end   -- everything instant (Presence of Mind)
    if best < d.threshold then
        local n = D.StacksFromRatio(best, d.step)
        return true, U.Clamp(n, 1, p.maxStacks or n)
    end
    return false
end

local SIDE = { zeroCost = zeroCost, zeroCast = zeroCast, freeTarget = freeTarget, castRatio = castRatio }

function D.Side(p)
    local d = p.detect
    if not d then return nil end
    local fn = SIDE[d.type]
    if not fn then return nil end
    local ok, a, b = pcall(fn, p)
    if ok then return a, b end
    return nil
end

----------------------------------------------------------------------
-- Cooldowns: whether a spell is on its cooldown is readable in combat (isActive /
-- isOnGCD); when it ends is readable out of combat only.
----------------------------------------------------------------------
-- Returns known, onCooldown, start, duration (start/duration nil when hidden)
function D.Cooldown(p)
    local id = U.Resolve(p.spell)
    if not id then return false end
    local info = C_Spell and C_Spell.GetSpellCooldown and U.Tbl(U.Call(C_Spell.GetSpellCooldown, id))
    if not info then return true, nil end
    local active, gcd = U.Bool(info.isActive), U.Bool(info.isOnGCD)
    local start, dur = U.Num(info.startTime), U.Num(info.duration)
    if active == nil then
        if not (start and dur) then return true, nil end
        active = start > 0 and dur > 0
        if gcd == nil then gcd = dur <= 1.5 end
    end
    local onCd = active and not gcd
    return true, onCd, start, dur, id
end
