-- OKS Mage Auras: settings, the engine that decides what shows, events and /oma.
local ADDON, ns = ...
local U, D, A, St = ns.U, ns.Detect, ns.Aura, ns.Stacks

local GetTime = GetTime

----------------------------------------------------------------------
-- Sounds (our own, Media/Sounds, made by tools/make_sounds.py; plus one of the game's)
----------------------------------------------------------------------
local SOUND_DIR = "Interface\\AddOns\\" .. ADDON .. "\\Media\\Sounds\\"
ns.SOUNDS = {
    { key = "arcane", name = "Arcane shimmer", file = SOUND_DIR .. "arcane.ogg" },
    { key = "fire",   name = "Fire whoosh",    file = SOUND_DIR .. "fire.ogg" },
    { key = "frost",  name = "Frost chimes",   file = SOUND_DIR .. "frost.ogg" },
    { key = "chime",  name = "Bell",           file = SOUND_DIR .. "chime.ogg" },
    { key = "pulse",  name = "Pulse",          file = SOUND_DIR .. "pulse.ogg" },
    { key = "hotstreak", name = "Fire roar",   file = SOUND_DIR .. "hotstreak.ogg" },
    { key = "maxstack", name = "Full stacks",  file = SOUND_DIR .. "maxstack.ogg" },
    { key = "ready",  name = "Ready sparkle",  file = SOUND_DIR .. "ready.ogg" },
    { key = "tick",   name = "Tick tick",      file = SOUND_DIR .. "tick.ogg" },
    { key = "expire", name = "Running out",    file = SOUND_DIR .. "expire.ogg" },
    { key = "raid",   name = "Raid warning",   kit = 8959 },
    { key = "none",   name = "None" },
}
local SOUND_BY = {}
for _, s in ipairs(ns.SOUNDS) do SOUND_BY[s.key] = s end

local lastSound = {}
function ns.PlaySound(key, force)
    if not (ns.db.sound or force) then return end
    local s = SOUND_BY[key or "none"]
    if not s or s.key == "none" then return end
    local now = GetTime()
    if not force and now - (lastSound[s.key] or -10) < 0.4 then return end
    lastSound[s.key] = now
    if s.file then
        pcall(PlaySoundFile, s.file, ns.db.channel or "Master")
    elseif s.kit then
        pcall(PlaySound, s.kit, ns.db.channel or "Master")
    end
end

----------------------------------------------------------------------
-- Settings
----------------------------------------------------------------------
local DEFAULTS = {
    scale = 1, sound = true, channel = "Master", labels = true, timers = true,
    wings = true, estimate = false, timerNumbers = false, combatOnlyCooldowns = true, debug = false,
    edgeGlow = true, gameDraw = true, cdOutOfCombat = false, minimap = true, bigCountdown = true,
}

function ns.Cfg(key)
    local db = ns.db
    db.procs[key] = db.procs[key] or {}
    local c = db.procs[key]
    local p = ns.PROC_BY[key]
    if c.enabled == nil then c.enabled = not p.defaultOff end
    if c.x == nil then c.x = p.defaults.x end
    if c.y == nil then c.y = p.defaults.y end
    if c.sound == nil then c.sound = p.sound end
    if c.scale == nil then c.scale = 1 end
    return c
end

function ns.SavePosition(key, f)
    local cx, cy = f:GetCenter()
    local ux, uy = UIParent:GetCenter()
    local s = f:GetEffectiveScale() / UIParent:GetEffectiveScale()
    local c = ns.Cfg(key)
    c.x = math.floor(cx * s - ux + 0.5)
    c.y = math.floor(cy * s - uy + 0.5)
    ns.ApplyOne(ns.PROC_BY[key])
end

-- Which module draws an entry
function ns.ApplyOne(p)
    if p.kind == "shield" then ns.Shields.Apply(p)
    elseif p.kind == "stacks" then St.Apply(p)
    elseif p.kind == "spellcd" then St.ApplyCd(p)
    else A.Apply(p) end
end

function ns.HideOne(p, instant)
    if p.kind == "stacks" then St.Hide(p, instant)
    elseif p.kind == "spellcd" then St.HideCd(p)
    else A.Hide(p, instant) end
end

local function InitDB()
    OKSMageAurasDB = OKSMageAurasDB or {}
    local db = OKSMageAurasDB
    for k, v in pairs(DEFAULTS) do if db[k] == nil then db[k] = v end end
    db.procs = db.procs or {}
    ns.db = db
end

----------------------------------------------------------------------
-- Engine
----------------------------------------------------------------------
local mem = {}   -- proc key -> runtime state
local function M(p)
    local m = mem[p.key]
    if not m then m = {} mem[p.key] = m end
    return m
end
ns.mem = mem

local function TimerFor(p, m, now, aExp, aDur, inst)
    if aExp and aDur and aDur > 0 and aExp > 0 then
        return { start = aExp - aDur, dur = aDur }
    end
    if inst ~= nil and C_UnitAuras and C_UnitAuras.GetAuraDuration then
        if not m.durAt or now - m.durAt > 1 then
            m.durAt = now
            local ok, obj = pcall(C_UnitAuras.GetAuraDuration, "player", inst)
            m.durObj = ok and obj or nil
        end
        if m.durObj ~= nil then return { durationObject = m.durObj } end
    end
    if ns.db.estimate and p.duration and m.since then
        return { start = m.since, dur = p.duration }
    end
    return nil
end

local function EvalProc(p, now, inCombat)
    local m = M(p)
    local active, stacks, timer, count
    local aOn, aStacks, aExp, aDur, aInst = D.Aura(p)
    local src
    if aOn ~= nil and not inCombat then
        active, stacks, src = aOn, aStacks, "aura"
        D.Side(p)   -- learn the usual costs and cast times before the fight
    else
        local mOn, mInst = D.Manager(p, now)
        local sOn, sStacks = D.Side(p)
        local gOn = D.Glow(p)
        -- in combat a hidden buff may read as "not there", so only a found buff counts
        if aOn == true then
            active, stacks, src = aOn, aStacks, "aura"
        elseif mOn ~= nil then
            active, src = mOn, "manager"
            aInst = mInst
            if mOn then
                stacks = sStacks
                if not stacks then
                    local c = D.ManagerCount(p)
                    if U.IsSecret(c) then count = c else stacks = c end
                end
            end
        elseif sOn ~= nil then
            active, stacks, src = sOn, sStacks, "side"
        elseif gOn ~= nil then
            active, src = gOn, "glow"
        else
            -- nothing can tell right now (e.g. every spell instant): keep the last answer
            -- for a while
            if m.active and m.since and now - m.since < (p.duration or 15) then
                active, stacks, src = true, m.stacks, "hold"
            else
                active = false
            end
        end
        -- a glow that turns on is a strong hint even when the main source missed it
        if not active and gOn == true and src ~= "manager" and not p.glowShared then
            active, src = true, "glow"
        end
    end
    -- just cast (Presence of Mind): up at once, the other sources catch up
    if m.forcedUntil and now < m.forcedUntil then
        if not active then active, src = true, "cast" end
    end
    m.src = src

    if not active then
        if m.active then
            m.active, m.since, m.stacks, m.durObj, m.durAt = false, nil, nil, nil, nil
            A.Hide(p)
        end
        if p.edgeAtMax then A.Edge(p, false) end
        return
    end

    local fresh = not m.active
    if fresh then m.since = now end
    m.active = true
    local prevStacks = m.stacks
    m.stacks = stacks
    timer = TimerFor(p, m, now, aExp, aDur, aInst)
    local empowered = p.maxStacks and stacks and stacks >= p.maxStacks and p.maxLabel ~= nil
    local label = empowered and p.maxLabel or p.label
    A.Show(p, { stacks = stacks, count = count, label = label, empowered = empowered, timer = timer })
    local reachedMax = empowered and (not prevStacks or prevStacks < p.maxStacks)
    if reachedMax and p.maxSound then
        ns.PlaySound(ns.Cfg(p.key).maxSound or p.maxSound)
    elseif fresh or reachedMax then
        ns.PlaySound(ns.Cfg(p.key).sound)
    end
    if p.edgeAtMax then A.Edge(p, empowered and ns.db.edgeGlow) end
end

local function EvalCooldown(p, now, inCombat)
    local m = M(p)
    local known, onCd, start, dur, id = D.Cooldown(p)
    if not known or onCd == nil then
        if m.active then m.active = false A.Hide(p) end
        return
    end
    local ready = not onCd
    if m.wasOnCd and ready then m.flashUntil = now + 3 end
    m.wasOnCd = onCd
    local show = ready and (inCombat or not ns.db.combatOnlyCooldowns)
    local flashing = m.flashUntil and now < m.flashUntil
    if show or (ready and flashing) then
        local fresh = not m.active
        m.active = true
        A.Show(p, { label = "Ready", empowered = flashing })
        if fresh and flashing then ns.PlaySound(ns.Cfg(p.key).sound) end
    elseif m.active then
        m.active = false
        A.Hide(p)
    end
end

local function EvalReminder(p, now, inCombat)
    local m = M(p)
    local show = false
    if not inCombat and not UnitIsDeadOrGhost("player") and not (IsMounted and IsMounted())
        and not (UnitOnTaxi and UnitOnTaxi("player")) then
        local spell
        for _, list in ipairs(p.castable) do spell = spell or U.Resolve(list) end
        if spell then
            local has = D.Aura(p)
            show = has == false
            if show and m.icon ~= spell then
                m.icon = spell
                local f = A.Get(p)
                f.icon:SetTexture(U.SpellIcon(spell) or ns.FALLBACK_ICON)
            end
        end
    end
    if show then
        m.active = true
        A.Show(p, { label = p.label, empowered = true })
    elseif m.active then
        m.active = false
        A.Hide(p)
    end
end

-- Test / placing mode: every enabled alert with made-up values
local function ShowFake(p)
    if p.kind == "stacks" then St.ShowFake(p) return end
    if p.kind == "spellcd" then St.ShowFakeCd(p) return end
    local stacks = p.maxStacks
    if p.edgeAtMax then A.Edge(p, ns.db.edgeGlow) end
    A.Show(p, {
        stacks = stacks, label = (p.maxLabel and stacks == p.maxStacks) and p.maxLabel or p.label or "Ready",
        empowered = p.maxLabel ~= nil,
        timer = p.kind == "proc" and { start = GetTime(), dur = 10 } or nil,
    })
end
ns.ShowFake = ShowFake

local function Tick()
    if not ns.db or not ns.isMage then return end
    local now = GetTime()
    ns.Shields.Tick(now, U.InCombat())
    if ns.unlocked or (ns.testUntil and now < ns.testUntil) then
        for _, p in ipairs(ns.PROCS) do
            if ns.Cfg(p.key).enabled then ShowFake(p) else ns.HideOne(p, true) end
        end
        return
    elseif ns.testUntil then
        ns.testUntil = nil
        for _, p in ipairs(ns.PROCS) do ns.HideOne(p) M(p).active = false end
        A.EdgeOff()
    end
    local inCombat = U.InCombat()
    for _, p in ipairs(ns.PROCS) do
        if ns.Cfg(p.key).enabled then
            if p.kind == "cooldown" then EvalCooldown(p, now, inCombat)
            elseif p.kind == "reminder" then EvalReminder(p, now, inCombat)
            elseif p.kind == "stacks" then St.Eval(p, now, inCombat)
            elseif p.kind == "spellcd" then St.EvalCd(p, now, inCombat)
            else EvalProc(p, now, inCombat) end
        elseif M(p).active or p.kind == "stacks" or p.kind == "spellcd" then
            M(p).active = false
            ns.HideOne(p, true)
            if p.edgeAtMax then A.Edge(p, false) end
        end
    end
end
ns.Tick = Tick

function ns.ApplyAll()
    for _, p in ipairs(ns.PROCS) do ns.ApplyOne(p) end
    A.SetUnlocked(ns.unlocked)
    St.SetUnlocked(ns.unlocked)
    ns.Shields.ApplyAll()
end

----------------------------------------------------------------------
-- Events
----------------------------------------------------------------------
local ev = CreateFrame("Frame")
local acc = 0
ev:SetScript("OnUpdate", function(_, elapsed)
    acc = acc + elapsed
    local every = U.InCombat() and 0.1 or 0.25
    if acc >= every then acc = 0 Tick() end
end)

local function SpellsChanged()
    U.ClearSpellCache()
    D.ResetSide()
    D.ResetManager()
    if ns.db and ns.isMage then ns.ApplyAll() end
end

local handlers = {}
function handlers.PLAYER_LOGIN()
    InitDB()
    local _, class = UnitClass("player")
    ns.isMage = class == "MAGE"
    if not ns.isMage then return end
    ns.ApplyAll()
    if ns.Pack then ns.Pack.RegisterMedia() end
    if ns.BuildMinimap then ns.BuildMinimap() end
    U.Print("loaded. Type |cffffd100/oma|r for options, |cffffd100/oma test|r to preview.")
end
handlers.SPELLS_CHANGED = SpellsChanged
handlers.PLAYER_TALENT_UPDATE = SpellsChanged
handlers.PLAYER_LEVEL_UP = SpellsChanged
handlers.LEARNED_SPELL_IN_TAB = SpellsChanged
function handlers.PLAYER_ENTERING_WORLD() D.ClearOverlays() SpellsChanged() end
function handlers.PLAYER_REGEN_DISABLED() Tick() end
function handlers.PLAYER_REGEN_ENABLED() St.OnRegenEnabled() Tick() end
function handlers.PLAYER_TARGET_CHANGED() St.OnTargetChanged() Tick() end
function handlers.SPELL_UPDATE_COOLDOWN() Tick() end
function handlers.UNIT_AURA(unit) if unit == "player" then Tick() end end
function handlers.UNIT_ABSORB_AMOUNT_CHANGED(unit) if unit == "player" then Tick() end end
function handlers.SPELL_ACTIVATION_OVERLAY_GLOW_SHOW(id) D.SetGlow(id, true) Tick() end
function handlers.SPELL_ACTIVATION_OVERLAY_GLOW_HIDE(id) D.SetGlow(id, false) Tick() end
function handlers.SPELL_ACTIVATION_OVERLAY_SHOW(id) D.SetOverlay(id, true) Tick() end
function handlers.SPELL_ACTIVATION_OVERLAY_HIDE(id)
    if id == nil then D.ClearOverlays() else D.SetOverlay(id, false) end
    Tick()
end
function handlers.UNIT_SPELLCAST_SUCCEEDED(unit, _, spellID)
    if unit ~= "player" then return end
    spellID = U.Num(spellID)
    if not spellID then return end
    ns.Shields.OnCast(spellID)
    St.OnCast(spellID)
    St.OnCdCast(spellID)
    for _, p in ipairs(ns.PROCS) do
        if p.castStarts then
            for _, id in ipairs(p.castStarts) do
                if id == spellID then M(p).forcedUntil = GetTime() + 1.5 end
            end
        end
    end
    Tick()
end

for e in pairs(handlers) do pcall(ev.RegisterEvent, ev, e) end
ev:SetScript("OnEvent", function(_, e, ...)
    local fn = handlers[e]
    if fn and (e == "PLAYER_LOGIN" or ns.db) then fn(...) end
end)

----------------------------------------------------------------------
-- Commands
----------------------------------------------------------------------
function ns.SetUnlocked(on)
    ns.unlocked = on
    A.SetUnlocked(on)
    St.SetUnlocked(on)
    ns.Shields.ApplyAll()
    if not on then
        for _, p in ipairs(ns.PROCS) do ns.HideOne(p, true) M(p).active = false end
    end
    Tick()
end

function ns.Test(seconds)
    ns.testUntil = GetTime() + (seconds or 8)
    for _, p in ipairs(ns.PROCS) do ns.HideOne(p, true) M(p).active = false end
    Tick()
    ns.PlaySound("arcane", true)
end

local function yn(v) if v == nil then return "|cff999999?|r" end return v and "|cff40ff40yes|r" or "|cffff6060no|r" end

local function Status()
    U.Print("status (in combat: %s)", yn(U.InCombat()))
    local on = D.ManagerOn()
    U.Print("Cooldown Manager: %s  (turn it on in Options > Gameplay Enhancements, and keep your procs in its Tracked Buffs, for the best in-combat detection)",
        on == "on" and "|cff40ff40on|r" or on == "off" and "|cffff6060off|r" or "|cff999999unknown|r")
    local now = GetTime()
    for _, p in ipairs(ns.PROCS) do
        local cfg = ns.Cfg(p.key)
        local name = U.SpellName(p.nameId) or p.key
        if p.kind == "stacks" then
            U.Print("%s: enabled %s, talent %s, drawn by the game %s, reading now: %s",
                name, yn(cfg.enabled), yn(p.talent == nil or U.AnyKnown(p.talent)), yn(St.UsesGame(p)), St.Source(p) or "-")
        elseif p.kind == "spellcd" then
            local s = St.cdState[p.key] or {}
            U.Print("%s: enabled %s, known %s, cooldown length %s", name, yn(cfg.enabled),
                yn(U.Resolve(p.spell) ~= nil), tostring((ns.db.cdLength and ns.db.cdLength[p.key]) or "default"))
        elseif p.kind == "cooldown" then
            local known, onCd = D.Cooldown(p)
            U.Print("%s cooldown: enabled %s, known %s, on cooldown %s", name, yn(cfg.enabled), yn(known), yn(onCd))
        else
            local aOn = D.Aura(p)
            local item = D.ManagerItem(p, now + 10)
            local sOn, sSt = D.Side(p)
            U.Print("%s: enabled %s, talent %s, buff %s, in Cooldown Manager %s, side effect %s%s, glow %s, source now: %s",
                name, yn(cfg.enabled), p.talent and yn(U.AnyKnown(p.talent)) or "-", yn(aOn), yn(item ~= nil),
                p.detect and yn(sOn) or "-", sSt and (" x" .. sSt) or "", p.glow and yn(D.Glow(p)) or "-",
                M(p).src or "-")
        end
    end
end

SLASH_OKSMAGEAURAS1 = "/oma"
SLASH_OKSMAGEAURAS2 = "/oksmage"
SlashCmdList.OKSMAGEAURAS = function(msg)
    if not ns.db then return end
    msg = (msg or ""):lower():match("^%s*(.-)%s*$")
    if not ns.isMage then U.Print("this addon is for Mages.") return end
    if msg == "test" then
        ns.Test(8)
    elseif msg == "unlock" or msg == "move" then
        ns.SetUnlocked(true)
        U.Print("drag the alerts to place them, then |cffffd100/oma lock|r.")
    elseif msg == "lock" then
        ns.SetUnlocked(false)
    elseif msg == "reset" then
        for _, p in pairs(ns.PROC_BY) do
            local c = ns.Cfg(p.key)
            c.x, c.y, c.scale = p.defaults.x, p.defaults.y, 1
        end
        ns.db.scale = 1
        ns.ApplyAll()
        U.Print("positions and sizes reset.")
    elseif msg == "fa" or msg == "foreverauras" then
        ns.Pack.Import()
    elseif msg == "status" then
        Status()
    elseif msg == "debug" then
        ns.db.debug = not ns.db.debug
        U.Print("debug %s", ns.db.debug and "on" or "off")
    elseif msg == "" or msg == "options" or msg == "config" then
        ns.ToggleOptions()
    else
        U.Print("/oma (options), /oma test, /oma unlock, /oma lock, /oma reset, /oma status, /oma fa (ForeverAuras pack)")
    end
end
