-- OKS Auras: settings, the engine that decides what shows, events and /oma.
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
    { key = "procalert", name = "Proc alert (game)", kit = 23287 },
    { key = "readycheck", name = "Ready check (game)", kit = 8960 },
    { key = "raid",   name = "Raid warning",   kit = 8959 },
    -- short and distinct
    { key = "blip",   name = "Blip",           file = SOUND_DIR .. "blip.ogg", group = "Short" },
    { key = "coin",   name = "Coin",           file = SOUND_DIR .. "coin.ogg", group = "Short" },
    { key = "laser",  name = "Laser zap",      file = SOUND_DIR .. "laser.ogg", group = "Short" },
    { key = "rise",   name = "Rising sweep",   file = SOUND_DIR .. "rise.ogg", group = "Short" },
    { key = "drum",   name = "Drum",           file = SOUND_DIR .. "drum.ogg", group = "Short" },
    { key = "snap",   name = "Snap",           file = SOUND_DIR .. "snap.ogg", group = "Short" },
    { key = "double", name = "Beep beep",      file = SOUND_DIR .. "double.ogg", group = "Short" },
    { key = "triad",  name = "Quick chord",    file = SOUND_DIR .. "triad.ogg", group = "Short" },
    { key = "gong",   name = "Gong",           file = SOUND_DIR .. "gong.ogg", group = "Short" },
    { key = "pluck",  name = "Pluck",          file = SOUND_DIR .. "pluck.ogg", group = "Short" },
    { key = "whip",   name = "Whip",           file = SOUND_DIR .. "whip.ogg", group = "Short" },
    { key = "alarm",  name = "Alarm",          file = SOUND_DIR .. "alarm.ogg", group = "Short" },
    -- spoken names: our own recordings (Media/Sounds/voice); "Say the spell" picks the alert's
    { key = "say",    name = "Say the spell", say = true },
    { key = "say_ab", name = "Say: Arcane Blast", file = SOUND_DIR .. "voice\\v_ab.ogg", group = "Spoken names" },
    { key = "say_am", name = "Say: Arcane Missiles", file = SOUND_DIR .. "voice\\v_am.ogg", group = "Spoken names" },
    { key = "say_cc", name = "Say: Clearcasting", file = SOUND_DIR .. "voice\\v_cc.ogg", group = "Spoken names" },
    { key = "say_sc", name = "Say: Scorch", file = SOUND_DIR .. "voice\\v_sc.ogg", group = "Spoken names" },
    { key = "say_fb", name = "Say: Fire Blast", file = SOUND_DIR .. "voice\\v_fb.ogg", group = "Spoken names" },
    { key = "say_py", name = "Say: Pyroblast", file = SOUND_DIR .. "voice\\v_py.ogg", group = "Spoken names" },
    { key = "say_il", name = "Say: Ice Lance", file = SOUND_DIR .. "voice\\v_il.ogg", group = "Spoken names" },
    { key = "say_rd", name = "Say: Ready", file = SOUND_DIR .. "voice\\v_rd.ogg", group = "Spoken names" },
    { key = "say_ex", name = "Say: Fading", file = SOUND_DIR .. "voice\\v_ex.ogg", group = "Spoken names" },
    { key = "say_cb", name = "Say: Combustion", file = SOUND_DIR .. "voice\\v_cb.ogg", group = "Spoken names" },
    { key = "say_ap", name = "Say: Arcane Power", file = SOUND_DIR .. "voice\\v_ap.ogg", group = "Spoken names" },
    { key = "say_pm", name = "Say: Presence of Mind", file = SOUND_DIR .. "voice\\v_pm.ogg", group = "Spoken names" },
    { key = "say_cs", name = "Say: Counterspell", file = SOUND_DIR .. "voice\\v_cs.ogg", group = "Spoken names" },
    { key = "say_wc", name = "Say: Winter's Chill", file = SOUND_DIR .. "voice\\v_wc.ogg", group = "Spoken names" },
    { key = "say_ib", name = "Say: Ice Barrier", file = SOUND_DIR .. "voice\\v_ib.ogg", group = "Spoken names" },
    { key = "say_fw", name = "Say: Fire Ward", file = SOUND_DIR .. "voice\\v_fw.ogg", group = "Spoken names" },
    { key = "say_fr", name = "Say: Frost Ward", file = SOUND_DIR .. "voice\\v_fr.ogg", group = "Spoken names" },
    { key = "say_ms", name = "Say: Mana Shield", file = SOUND_DIR .. "voice\\v_ms.ogg", group = "Spoken names" },
    { key = "say_mi", name = "Say: Missing", file = SOUND_DIR .. "voice\\v_mi.ogg", group = "Spoken names" },
    { key = "say_fs", name = "Say: Five stacks", file = SOUND_DIR .. "voice\\v_fs.ogg", group = "Spoken names" },
    { key = "say_hu", name = "Say: Heating up", file = SOUND_DIR .. "voice\\v_hu.ogg", group = "Spoken names" },
    { key = "none",   name = "None" },
}
local SOUND_BY = {}
for _, s in ipairs(ns.SOUNDS) do SOUND_BY[s.key] = s end

local lastSound = {}
-- The words "Say the spell" speaks for an alert: your own, else its spell
local SAY = { heatingUp = "Pyroblast", missileBarrage = "Arcane Missiles", fingersOfFrost = "Ice Lance",
    clearcasting = "Clearcasting", presenceOfMind = "Presence of Mind", scorch = "Scorch",
    wintersChill = "Winter's Chill", arcaneBlast = "Arcane Blast", fireBlast = "Fire Blast",
    cdPresenceOfMind = "Presence of Mind", cdArcanePower = "Arcane Power", cdCombustion = "Combustion",
    cdCounterspell = "Counterspell" }
-- "Say the spell": the alert's own recorded name
local SAY_FILE = { heatingUp = "py", missileBarrage = "am", fingersOfFrost = "il", clearcasting = "cc",
    presenceOfMind = "pm", scorch = "sc", wintersChill = "wc", arcaneBlast = "ab", fireBlast = "fb",
    cdPresenceOfMind = "pm", cdArcanePower = "ap", cdCombustion = "cb", cdCounterspell = "cs",
    shIceBarrier = "ib", shFireWard = "fw", shFrostWard = "fr", shManaShield = "ms" }
function ns.SayFile(p) local k = p and SAY_FILE[p.key] return k and SOUND_BY["say_" .. k] or nil end
function ns.SayText(p)
    if not p then return nil end
    local c = ns.Cfg(p.key)
    if type(c.sayText) == "string" and c.sayText ~= "" then return c.sayText end
    return p.say or SAY[p.key] or (type(p.label) == "string" and p.label) or nil
end

-- The voice: the one picked in General, else the game's text to speech voice, else the first
local function Voice()
    local vs = C_VoiceChat and C_VoiceChat.GetTtsVoices and select(2, pcall(C_VoiceChat.GetTtsVoices))
    if type(vs) ~= "table" or #vs == 0 then return nil end
    local want = ns.db.voice
    if want ~= nil then for _, v in ipairs(vs) do if v.voiceID == want then return want end end end
    if C_TTSSettings and C_TTSSettings.GetVoiceOptionID and Enum and Enum.TtsVoiceType then
        local ok, id = pcall(C_TTSSettings.GetVoiceOptionID, Enum.TtsVoiceType.Standard)
        if ok and type(id) == "number" then for _, v in ipairs(vs) do if v.voiceID == id then return id end end end
    end
    return vs[1].voiceID
end
function ns.Voices()
    local vs = C_VoiceChat and C_VoiceChat.GetTtsVoices and select(2, pcall(C_VoiceChat.GetTtsVoices))
    return type(vs) == "table" and vs or {}
end

local lastSaid = {}
local told
function ns.Speak(text, preview)
    if type(text) ~= "string" or text == "" then return false end
    local now = GetTime()
    if not preview and now - (lastSaid[text] or -10) < 1 then return true end
    local voice = Voice()
    if not (C_VoiceChat and C_VoiceChat.SpeakText) then ns.SpeakProblem("the game has no text to speech here") return false end
    if not voice then ns.SpeakProblem("no voice found (Windows text to speech voices)") return false end
    local rate = ns.db.voiceRate or 0
    local vol = ns.db.voiceVolume or 100
    -- 12.0 shape: (voiceID, text, rate, volume, overlap); older: (voiceID, text, destination, rate, volume)
    local ok, err = pcall(C_VoiceChat.SpeakText, voice, text, rate, vol, true)
    if not ok then
        local dest = (Enum and Enum.VoiceTtsDestination and Enum.VoiceTtsDestination.LocalPlayback) or 1
        local ok2, err2 = pcall(C_VoiceChat.SpeakText, voice, text, dest, rate, vol)
        if ok2 then ok = true else ns.SpeakProblem(tostring(err) .. " / " .. tostring(err2)) end
    end
    if ok then lastSaid[text] = now ns.lastSpokeAt = now end
    return ok
end
-- the game reports how speech went; a failed line of ours gets the bell instead
do
    local ev = CreateFrame("Frame")
    for _, e in ipairs({ "VOICE_CHAT_TTS_PLAYBACK_STARTED", "VOICE_CHAT_TTS_PLAYBACK_FINISHED", "VOICE_CHAT_TTS_PLAYBACK_FAILED" }) do
        pcall(ev.RegisterEvent, ev, e)
    end
    ev:SetScript("OnEvent", function(_, e, ...)
        if not ns.db then return end
        if ns.speakWatch then U.Print("speech: %s %s", e:gsub("VOICE_CHAT_TTS_PLAYBACK_", ""):lower(), tostring((...))) end
        if e == "VOICE_CHAT_TTS_PLAYBACK_FINISHED" then ns.speakWatch = nil end
        if e == "VOICE_CHAT_TTS_PLAYBACK_FAILED" and ns.lastSpokeAt and GetTime() - ns.lastSpokeAt < 3 then
            ns.lastSpokeAt = nil
            ns.speakWatch = nil
            ns.SpeakProblem("the game could not speak (" .. tostring((...)) .. ")")
            ns.PlaySound("chime", true)
        end
    end)
end
function ns.SpeakProblem(why)
    ns.lastSpeakProblem = why
    if told then return end
    told = true
    U.Print("speech did not work: %s. A bell plays instead. /oma say to try again.", why)
end

local warnedOff
function ns.PlaySound(key, force, p)
    if not (ns.db.sound or force) then return end
    local s = SOUND_BY[key or "none"]
    if not s or s.key == "none" then return end
    if not ns.db.sound and not warnedOff then
        warnedOff = true
        U.Print("Sounds are off (General): you hear this test, but real alerts stay silent.")
    end
    if s.say then
        -- our recording of the alert's name; else the game's speech; else a bell
        local rec = ns.SayFile(p)
        if rec then s = rec
        else
            local text = ns.SayText(p)
            if type(text) == "string" and ns.Speak(text, force) then return end
            s = SOUND_BY.chime
        end
    end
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
    snap = true, grid = true,
    edgeGlow = true, gameDraw = true, cdOutOfCombat = false, minimap = true, bigCountdown = true, autoSpec = true,
}

-- A per-alert setting, falling back to the general one (so old settings carry over)
function ns.Opt(key, name)
    local c = ns.Cfg(key)
    local v = c[name]
    if v == nil then v = ns.db[name] end
    return v
end

function ns.Cfg(key)
    local db = ns.db
    db.procs[key] = db.procs[key] or {}
    local c = db.procs[key]
    local p = ns.PROC_BY[key]
    if c.enabled == nil then c.enabled = not p.defaultOff end
    if c.dotsOnly then c.style, c.dotsOnly = "dots", nil end   -- an earlier "Only the stack dots" tick
    if c.x == nil then c.x = p.defaults.x end
    if c.y == nil then c.y = p.defaults.y end
    if c.sound == nil then c.sound = p.sound end
    if c.scale == nil then c.scale = 1 end
    return c
end

----------------------------------------------------------------------
-- Moving: a grid while unlocked, and snapping to the screen centre and to the other
-- alerts' lines (green guide lines show while dragging)
----------------------------------------------------------------------
local SNAP, GRID = 10, 50
local guide

local function Line(parent, vertical, r, g, b, a, thick)
    local t = parent:CreateTexture(nil, "ARTWORK")
    t:SetColorTexture(r, g, b, a)
    if vertical then t:SetWidth(thick) t:SetPoint("TOP") t:SetPoint("BOTTOM")
    else t:SetHeight(thick) t:SetPoint("LEFT") t:SetPoint("RIGHT") end
    return t
end

local function Guides()
    if guide then return guide end
    guide = CreateFrame("Frame", nil, UIParent)
    guide:SetAllPoints(UIParent)
    guide:SetFrameStrata("BACKGROUND")
    guide:Hide()
    guide.grid = CreateFrame("Frame", nil, guide)
    guide.grid:SetAllPoints()
    local w, h = (UIParent:GetWidth() or 1920) / 2, (UIParent:GetHeight() or 1080) / 2
    for i = 0, math.floor(w / GRID) do
        for _, sgn in ipairs(i == 0 and { 1 } or { -1, 1 }) do
            local t = Line(guide.grid, true, 1, 1, 1, i == 0 and 0.35 or 0.07, i == 0 and 2 or 1)
            t:ClearAllPoints(); t:SetPoint("TOP", guide, "TOP", sgn * i * GRID, 0); t:SetPoint("BOTTOM", guide, "BOTTOM", sgn * i * GRID, 0)
            if i == 0 then t:SetColorTexture(1, 0.82, 0, 0.4) end
        end
    end
    for i = 0, math.floor(h / GRID) do
        for _, sgn in ipairs(i == 0 and { 1 } or { -1, 1 }) do
            local t = Line(guide.grid, false, 1, 1, 1, i == 0 and 0.35 or 0.07, i == 0 and 2 or 1)
            t:ClearAllPoints(); t:SetPoint("LEFT", guide, "LEFT", 0, sgn * i * GRID); t:SetPoint("RIGHT", guide, "RIGHT", 0, sgn * i * GRID)
            if i == 0 then t:SetColorTexture(1, 0.82, 0, 0.4) end
        end
    end
    guide.v = Line(guide, true, 0.25, 1, 0.45, 0.9, 2)
    guide.h = Line(guide, false, 0.25, 1, 0.45, 0.9, 2)
    guide.v:Hide(); guide.h:Hide()
    return guide
end

-- Shown with Move; the grid itself can be switched off in General
function ns.ShowGuides(on)
    if not on and not guide then return end
    local g = Guides()
    g:SetShown(on and true or false)
    g.grid:SetShown(ns.db.grid ~= false)
    g.v:Hide(); g.h:Hide()
end

local function FramePos(f)
    local cx, cy = f:GetCenter()
    local ux, uy = UIParent:GetCenter()
    local s = f:GetEffectiveScale() / UIParent:GetEffectiveScale()
    return math.floor(cx * s - ux + 0.5), math.floor(cy * s - uy + 0.5)
end

-- How far above the frame's centre the eye sees an alert's middle (screen units):
-- the stack alerts draw their icon 10 px up, with the time and dots below it
function ns.VisOff(k, axis)
    local p = ns.PROC_BY[k]
    if axis ~= "y" or not p or not (p.kind == "stacks" or (p.pips and p.maxStacks)) then return 0 end
    local cfg = ns.Cfg(k)
    local sc = U.Clamp((ns.db.scale or 1) * (cfg.scale or 1), 0.3, 3)
    -- dots only: the dots are all you see, so line up by their row (Move shows full stacks)
    if p.maxStacks and ns.Fx(p, p.maxStacks).style == "dots" then
        return (p.kind == "stacks" and -36 or -41) * sc
    end
    if p.kind ~= "stacks" then return 0 end
    return 10 * sc
end

-- The nearest line within reach: the centre, the other alerts' middles, the grid.
-- v and the answer are the frame's place; the line is where the alert's middle sits.
local function SnapAxis(key, axis, v)
    local off = ns.VisOff(key, axis)
    local m = v + off
    local best
    local function try(c) if math.abs(m - c) <= SNAP and (not best or math.abs(m - c) < math.abs(m - best)) then best = c end end
    try(0)
    for k in pairs(ns.PROC_BY) do
        local on = ns.db.procs[k] and ns.db.procs[k].enabled and ns.Specced(ns.PROC_BY[k])
        if ns.moveOnly then on = false end   -- moving one alert alone: the others aren't on screen
        if k ~= key and on then
            local c = (ns.Cfg(k)[axis] or 0) + ns.VisOff(k, axis)
            try(c)
            if axis == "x" then try(-c) end   -- the mirrored spot, for left / right pairs
        end
    end
    if not best and ns.db.grid ~= false then try(math.floor(m / GRID + 0.5) * GRID) end
    if not best then return nil end
    return best - off, best
end

-- Returns the frame's place (snapped) and the lines it sits on (nil = none)
function ns.Snap(key, x, y)
    if ns.db.snap == false or (IsShiftKeyDown and IsShiftKeyDown()) then return x, y end
    local fx, lx = SnapAxis(key, "x", x)
    local fy, ly = SnapAxis(key, "y", y)
    return fx or x, fy or y, lx, ly
end

-- Dragging by hand (not StartMoving), so the alert jumps onto a line the moment it
-- catches it: what you see when the line turns green is where it stays
local drag
function ns.DragStart(f)
    if not ns.unlocked then return end
    local key = f.proc and f.proc.key
    local g = Guides()
    if not GetCursorPosition then f:StartMoving() return end
    local us = UIParent:GetEffectiveScale()
    local ux, uy = UIParent:GetCenter()
    local cx, cy = GetCursorPosition()
    local fx, fy = FramePos(f)
    drag = { f = f, key = key, dx = fx - (cx / us - ux), dy = fy - (cy / us - uy), x = fx, y = fy }
    g:SetScript("OnUpdate", function()
        if not drag then g:SetScript("OnUpdate", nil) return end
        -- locked, hidden or a fight started mid-drag: drop it where it is
        if not ns.unlocked or not f:IsShown() or (InCombatLockdown and InCombatLockdown()) then
            ns.DragStop(f, key) return
        end
        local mx, my = GetCursorPosition()
        local x, y = mx / us - ux + drag.dx, my / us - uy + drag.dy
        local nx, ny, sx, sy = ns.Snap(key, x, y)
        drag.x, drag.y = nx, ny
        local ps = f:GetScale() or 1
        f:ClearAllPoints()
        f:SetPoint("CENTER", UIParent, "CENTER", nx / ps, ny / ps)
        g.v:SetShown(sx ~= nil); g.h:SetShown(sy ~= nil)
        if sx then g.v:ClearAllPoints(); g.v:SetPoint("TOP", g, "TOP", sx, 0); g.v:SetPoint("BOTTOM", g, "BOTTOM", sx, 0) end
        if sy then g.h:ClearAllPoints(); g.h:SetPoint("LEFT", g, "LEFT", 0, sy); g.h:SetPoint("RIGHT", g, "RIGHT", 0, sy) end
    end)
end

function ns.DragStop(f, key)
    if guide then guide:SetScript("OnUpdate", nil) guide.v:Hide() guide.h:Hide() end
    if drag and drag.f == f then
        local c = ns.Cfg(key)
        c.x, c.y = math.floor(drag.x + 0.5), math.floor(drag.y + 0.5)
        drag = nil
        ns.ApplyOne(ns.PROC_BY[key])
        return
    end
    f:StopMovingOrSizing()
    ns.SavePosition(key, f)
end

function ns.SavePosition(key, f)
    local x, y = FramePos(f)
    x, y = ns.Snap(key, x, y)
    local c = ns.Cfg(key)
    c.x, c.y = x, y
    ns.ApplyOne(ns.PROC_BY[key])
end

-- Colours: the alert's own pick, a stack's own pick, else the school's
local function Light(c) return { c[1], c[2], c[3], c[1] + (1 - c[1]) * 0.6, c[2] + (1 - c[2]) * 0.6, c[3] + (1 - c[3]) * 0.6 } end
function ns.ColorOf(p, n)
    local cfg = ns.Cfg(p.key)
    local fx = n and cfg.fx and cfg.fx[n]
    local c = (fx and fx.color) or cfg.color
    if c then return Light(c) end
    if p.color then return Light(p.color) end
    return A.COLORS[cfg.tint or p.tint or p.school] or A.COLORS.arcane
end

-- Animation speed 0 = static; brightness of the moving art (fire starts dimmer)
function ns.Static(p) return ns.Cfg(p.key).animSpeed == 0 end
-- Stack marks (dots or bar sections): where mark i sits and how big it is.
-- x, y are offsets from the middle of the row; w, h its size; over = past the goal
-- (drawn in red over the last mark, or over the whole bar); n = how many are drawn.
-- Colour by time left: the colour every stack mark takes with `left` sec to go, and a
-- band name; nil = each stack's own colour. Last seconds start at the "Warn at" time.
local TC_LAST, TC_LOW = { 1, 0.2, 0.15 }, { 1, 0.85, 0.2 }   -- (the same tables each time: callers compare them)
function ns.TimeColor(p, left)
    local cfg = ns.Cfg(p.key)
    if not cfg.timeColor or not left then return nil end
    local last = cfg.lastAt or ns.WarnAt(p) or 0
    local low = cfg.lowAt or 10
    local inLast, inLow = last > 0 and left <= last, low > 0 and left <= low
    -- both reached: the one with fewer seconds counts (so the order you set them in is free)
    if inLast and inLow then if low < last then inLast = false else inLow = false end end
    if inLast then return cfg.lastColor or TC_LAST, "last" end
    if inLow then return cfg.lowColor or TC_LOW, "low" end
    return nil
end

-- stack marks drawn from one of our pictures (the same picture lit and empty)
ns.PIP_ART = { flame = "flamemark", ice = "snowmark", ember = "ember", spark = "spark", snow = "snowflake" }
function ns.Pip(p, i)
    local cfg = ns.Cfg(p.key)
    local max = p.maxStacks or 1
    local n = cfg.goal and math.max(1, math.min(cfg.goal, max)) or max
    local k = cfg.pipSize or 1
    local shape = cfg.pipShape or "dot"
    local dir = cfg.pipDir or "right"
    local idx = math.min(i, n)
    local w, h, step
    if shape == "arc" then
        -- one curved arc beside the icon, cut into n slices from the bottom up
        local W, H = 34 * k, 72 * k
        -- direction: right / left = that side, filling bottom to top; down = right side
        -- filling top to bottom; up = left side filling top to bottom
        local side = (dir == "left" or dir == "up") and -1 or 1
        local down = dir == "down" or dir == "up"
        step = H / n
        local y = (idx - (n + 1) / 2) * step
        -- (the 11th value is which slice of the picture this mark shows, 1 = the bottom)
        return 0, down and -y or y, W, step - 2, i > n, true, n, step, shape, side, down and (n + 1 - idx) or idx, down
    end
    if shape == "bar" then
        w, h = 24 * k, 8 * k
        step = w + 3
    else
        local s = 15 * k * (ns.PIP_ART[shape] and 1.35 or 1)
        if cfg.pipGrow and n > 1 then s = s * (0.7 + 0.6 * (idx - 1) / (n - 1)) end
        w, h = s, s
        step = 19 * k * (cfg.pipGrow and 1.15 or 1) * (ns.PIP_ART[shape] and 1.2 or 1)
    end
    local along = (idx - (n + 1) / 2) * step
    if dir == "left" or dir == "down" then along = -along end
    local vertical = dir == "up" or dir == "down"
    if vertical then
        if shape == "bar" then w, h = h, w end
        return 0, along, w, h, i > n, true, n, step, shape
    end
    return along, 0, w, h, i > n, false, n, step, shape
end

function ns.EdgeBright(p)
    if p.kind == "shield" then return ns.Cfg(p.key).edgeBright or 1 end
    return ns.Cfg(p.key).edgeBright or (p.school == "fire" and 0.6) or 1
end
function ns.Bright(p)
    if p.kind == "shield" then return 1 end
    return ns.Cfg(p.key).bright or (p.school == "fire" and 0.6) or 1
end

-- Shrunk alerts: every layer is additive and squeezes into a small spot, so the thin
-- lines run together into one bright blob. Below 90% size the glow and the inner ring
-- dim (most at 50% and less); the outer ring stays. Returns glow and inner factors.
function ns.SizeDim(p)
    if p.kind == "shield" then return 1, 1 end
    local sc = U.Clamp((ns.db.scale or 1) * (ns.Cfg(p.key).scale or 1), 0.3, 3)
    local t = U.Clamp((sc - 0.5) / 0.4, 0, 1)
    return 0.35 + 0.65 * t, 0.45 + 0.55 * t
end

-- What happens at stack n: sound, screen glow, colour. Saved picks win over the
-- built-in ones (Heating Up 3: fire roar and the screen burning; full stacks: their sound)
function ns.Fx(p, n)
    local cfg = ns.Cfg(p.key)
    local own = cfg.fx and cfg.fx[n] or {}
    local def = {}
    if p.maxStacks and n == p.maxStacks then
        if p.kind == "stacks" then def.sound = cfg.sound else def.sound = cfg.maxSound or p.maxSound end
        def.glow = p.edgeAtMax and ns.Opt(p.key, "edgeGlow") or false
    end
    local out = {}
    out.sound = own.sound
    if out.sound == nil then out.sound = def.sound end
    out.glow = own.glow
    if out.glow == nil then out.glow = def.glow end
    out.color = own.color
    out.hide = own.hide            -- the alert stays hidden at this stack
    out.noIcon = own.noIcon or (cfg.icon == false) or nil   -- the spell icon is hidden (this stack, or the whole alert)
    out.noMarks = own.noMarks or (cfg.marks == false) or nil   -- the stack marks are hidden (this stack, or the whole alert)
    out.noText = own.noText        -- true: no texts at this stack; false: keep them even with "Stacks only"
    if n == 0 and p.maxStacks then
        -- the alert as a whole (what the game-drawn target stacks follow)
        local allM, allT = true, true
        for i = 1, p.maxStacks do
            local fi = cfg.fx and cfg.fx[i]
            if not (fi and fi.noMarks) then allM = false end
            if not (fi and fi.noText) then allT = false end
        end
        out.noMarks, out.noText = (allM or cfg.marks == false) or nil, allT or nil
    end
    -- (stack 0 = the alert's own settings, which every stack starts from)
    if n == 0 and p.maxStacks and not out.noIcon then
        -- the alert as a whole: no icon when no stack shows one
        local all = true
        for i = 1, p.maxStacks do local fi = cfg.fx and cfg.fx[i] if not (fi and fi.noIcon) then all = false break end end
        out.noIcon = all or nil
    end
    out.style = own.style or cfg.style   -- "full" | "calm" | "dots": how much moves at this stack
    out.look = own.look or cfg.look      -- "arcane" | "fire" | "frost" | "gold" | "none": the rings
    -- no icon and no rings: nothing left to glow behind, so only the dots stay
    if out.noIcon and out.look == "none" and (p.pips or p.kind == "stacks") then out.style = "dots" end
    if ns.Static(p) and out.style ~= "dots" then out.style = "calm" end
    -- quiet: label and timer numbers hidden. Picking "Stacks only" yourself means that
    -- (unless Texts is ticked for the stack); a hidden icon alone keeps the texts.
    local picked = (own.style or cfg.style) == "dots"
    out.quiet = out.noText == true or (picked and out.noText == nil) or nil
    return out
end

function ns.SetFx(key, n, field, v)
    local cfg = ns.Cfg(key)
    cfg.fx = cfg.fx or {}
    cfg.fx[n] = cfg.fx[n] or {}
    cfg.fx[n][field] = v
end

-- Running out: seconds before the end (0 = off), its sound and screen glow
function ns.WarnAt(p)
    local v = ns.Cfg(p.key).warnAt
    if v == nil then v = p.warn or 0 end
    return v
end
function ns.WarnSound(p)
    local cfg = ns.Cfg(p.key)
    return cfg.warnSound or p.warnSound or "expire"
end

-- Follow the spec: an alert whose talent you don't have stays hidden, so Fire and
-- Frost each get their own set without ticking anything
function ns.Specced(p)
    if not ns.Opt(p.key, "autoSpec") then return true end
    if p.talent and not U.AnyKnown(p.talent) then return false end
    if p.needs and not U.AnyKnown(p.needs) then return false end
    return true
end

-- Sounds only: the alert draws nothing (no art, texts or screen glow) and keeps every
-- sound. Its frame moves under a hidden holder, so all the show/hide logic and the
-- sounds run as usual; while you move alerts it is shown so it can be found.
-- Layer: which game layer the alerts are drawn on. Low keeps them under the map,
-- bags and every other window. While Move is on they come to the top to be dragged.
ns.STRATA = { "BACKGROUND", "LOW", "MEDIUM", "HIGH" }
function ns.Strata()
    if ns.unlocked then return "HIGH" end
    local v = ns.db and ns.db.strata
    for _, s in ipairs(ns.STRATA) do if s == v then return s end end
    return "LOW"
end
function ns.ApplyStrata()
    local s = ns.Strata()
    local function Set(f) if f and f.SetFrameStrata then pcall(f.SetFrameStrata, f, s) end end
    for _, p in ipairs(ns.PROCS) do
        if p.kind == "stacks" then Set(St.Get(p))
        elseif p.kind == "spellcd" then Set(St.GetCd(p))
        elseif p.kind ~= "shield" then Set(A.Get(p)) end
    end
    for _, d in ipairs(ns.Shields.DEFS) do Set(ns.Shields.Get(d)) end
    if not (InCombatLockdown and InCombatLockdown()) then Set(St.Container and St.Container()) end
end

local parkHolder
function ns.SoundOnly(p) return ns.Cfg(p.key).soundOnly and not ns.unlocked and true or false end
function ns.Park(f, p)
    if not f then return end
    local hide = ns.SoundOnly(p)
    if (f.parked or false) == hide then return end
    f.parked = hide
    if not parkHolder then parkHolder = CreateFrame("Frame", nil, UIParent) parkHolder:SetAllPoints() parkHolder:Hide() end
    local strata = f.GetFrameStrata and f:GetFrameStrata()
    f:SetParent(hide and parkHolder or UIParent)
    if strata then f:SetFrameStrata(strata) end
    if hide then
        A.Edge(p, false)
        -- animations stop under a hidden holder: end a running fade here, so the alert
        -- can't flash up when it comes back
        if f.fade and f.fade.Stop then f.fade:Stop() end
        if p.kind ~= "shield" then f:Hide() f:SetAlpha(1) end
    end
end

function ns.ParkAll()
    for _, p in ipairs(ns.PROCS) do
        if p.kind == "stacks" then ns.Park(St.Get(p), p)
        elseif p.kind == "spellcd" then ns.Park(St.GetCd(p), p)
        elseif p.kind ~= "shield" then ns.Park(A.Get(p), p) end
    end
    for _, d in ipairs(ns.Shields.DEFS) do ns.Park(ns.Shields.Get(d), d) end
    ns.ApplyStrata()
end

-- Which module draws an entry
function ns.ApplyOne(p)
    if p.kind == "shield" then ns.Shields.Apply(p) ns.Park(ns.Shields.Get(p), p)
    elseif p.kind == "stacks" then St.Apply(p) ns.Park(St.Get(p), p)
    elseif p.kind == "spellcd" then St.ApplyCd(p) ns.Park(St.GetCd(p), p)
    else A.Apply(p) ns.Park(A.Get(p), p) end
end

function ns.HideOne(p, instant)
    if p.kind == "stacks" then St.Hide(p, instant)
    elseif p.kind == "spellcd" then St.HideCd(p)
    else A.Hide(p, instant) end
end

local function InitDB()
    -- the addon was called OKS Mage Auras: its settings are taken over once. The old
    -- folder stays as an empty addon that only carries them (its toc lists no files).
    -- (also when OKS Auras already ran once without them: the old settings win, once)
    if type(OKSMageAurasDB) == "table" and not (type(OKSAurasDB) == "table" and OKSAurasDB.adoptedFrom) then
        OKSAurasDB = OKSMageAurasDB
        OKSAurasDB.adoptedFrom = "OKSMageAuras"
    end
    OKSAurasDB = OKSAurasDB or {}
    local db = OKSAurasDB
    for k, v in pairs(DEFAULTS) do if db[k] == nil then db[k] = v end end
    db.procs = db.procs or {}
    ns.db = db
    -- 0.4: the shields have new art and new places; old spots would overlap it
    if not db.v4shields then
        db.v4shields = true
        for _, d in ipairs(ns.Shields.DEFS) do
            local c = db.procs[d.key]
            if c then c.x, c.y = nil, nil end
        end
    end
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
ns.lostLog = {}

----------------------------------------------------------------------
-- Your own alerts, and which of the built-in ones are there
--
-- db.custom  = { { key, kind, spell, stacks, lasts }, ... }: alerts you added, on any
--              class. kind: "proc" (a buff on you), "spellcd" (a spell's cooldown),
--              "stacks" (your debuff on the target), "reminder" (a buff that is missing).
-- db.removed = { [key] = true }: built-in alerts you deleted (back after Restore + /reload)
-- The built-in alerts and shields belong to a class and are only there on that class.
--
-- In a fight a buff of your own alert is seen through the game's Cooldown Manager
-- (Tracked Buffs), as the built-in ones without a trick of their own are.
----------------------------------------------------------------------
ns.CUSTOM_KINDS = { { "proc", "Buff or proc on me" }, { "spellcd", "Spell cooldown" }, { "stacks", "My debuff on the target" }, { "reminder", "Reminder: buff is missing" } }
local function BaseCd(id)
    local ms = GetSpellBaseCooldown and U.Num(U.Call(GetSpellBaseCooldown, id))
    return (ms and ms > 1500) and ms / 1000 or 10
end
function ns.CustomDef(c, n)
    local id = c.spell
    local stacks = (c.stacks and c.stacks > 1) and math.min(c.stacks, 10) or nil
    local lasts = (c.lasts and c.lasts > 0) and c.lasts or nil
    -- (its starting place comes from its own number, so it does not move when another is deleted)
    n = tonumber((c.key or ""):match("(%d+)$")) or n
    local p = { key = c.key, custom = c, kind = c.kind, school = c.school or "arcane", nameId = id, iconIds = { id },
        defaults = { x = -200 + ((n - 1) % 5) * 100, y = -120 - (math.floor((n - 1) / 5) % 3) * 90 } }
    if c.kind == "spellcd" then
        p.small, p.spell, p.baseCd, p.needs = true, { id }, BaseCd(id), { id }
        p.sound, p.tickSound, p.tickAt = "ready", "tick", 1
    elseif c.kind == "stacks" then
        p.unit, p.buffs, p.maxStacks, p.duration = "target", { id }, stacks or 5, lasts or 30
        p.warn, p.sound, p.warnSound = 0, "maxstack", "expire"
        p.label = U.SpellName(id) or "Stacks"
        p.maxLabel = ("%d STACKS"):format(p.maxStacks)
    elseif c.kind == "reminder" then
        p.small, p.buffs, p.castable, p.sound = true, { id }, { { id } }, "none"
        p.label = (U.SpellName(id) or "Buff") .. " missing"
    else
        p.kind = "proc"
        p.buffs, p.duration, p.maxStacks, p.pips = { id }, lasts, stacks, stacks and true or nil
        p.sound, p.label = "chime", U.SpellName(id) or "Proc"
    end
    return p
end
local function DropFromList(list, key)
    for i = #list, 1, -1 do if list[i].key == key then table.remove(list, i) end end
end
local function Forget(key)
    DropFromList(ns.PROCS, key)
    DropFromList(ns.Shields.DEFS, key)
    ns.Shields.BY[key] = nil
    ns.PROC_BY[key] = nil
end
-- at login: only this class's built-in alerts, without the deleted ones, plus your own
function ns.LoadAlerts()
    local db = ns.db
    db.custom, db.removed = db.custom or {}, db.removed or {}
    local _, class = UnitClass("player")
    local gone = {}
    for _, p in ipairs(ns.PROCS) do if (p.class and p.class ~= class) or db.removed[p.key] then gone[#gone + 1] = p.key end end
    for _, d in ipairs(ns.Shields.DEFS) do if (d.class or "MAGE") ~= class or db.removed[d.key] then gone[#gone + 1] = d.key end end
    for _, key in ipairs(gone) do Forget(key) end
    for i, c in ipairs(db.custom) do
        if type(c) == "table" and c.key and c.spell and not ns.PROC_BY[c.key] then
            local p = ns.CustomDef(c, i)
            ns.PROCS[#ns.PROCS + 1] = p
            ns.IndexProc(p)
        end
    end
end
function ns.AddAlert(kind, spell)
    spell = tonumber(spell)
    if not spell or spell <= 0 then return nil end
    local db = ns.db
    db.customSeq = (db.customSeq or 0) + 1
    local c = { key = "custom" .. db.customSeq, kind = kind or "proc", spell = math.floor(spell) }
    db.custom[#db.custom + 1] = c
    local p = ns.CustomDef(c, #db.custom)
    ns.PROCS[#ns.PROCS + 1] = p
    ns.IndexProc(p)
    ns.ApplyOne(p)
    if ns.Tick then ns.Tick() end
    return c.key
end
-- delete an alert: one of yours for good, a built-in one until you restore them
function ns.RemoveAlert(key)
    local p = ns.PROC_BY[key]
    if not p then return false end
    if p.kind == "shield" then
        local f = ns.Shields.Get(p)
        if f then f:Hide() end
    else
        pcall(ns.HideOne, p, true)
        pcall(A.Edge, p, false)
        if p.kind == "stacks" then pcall(St.GameOff, p) end
    end
    mem[key] = nil
    if p.custom then
        for i = #ns.db.custom, 1, -1 do if ns.db.custom[i].key == key then table.remove(ns.db.custom, i) end end
        ns.db.procs[key] = nil
    else
        ns.db.removed[key] = true
    end
    Forget(key)
    return true
end
function ns.RemovedCount()
    local n = 0
    for _ in pairs(ns.db.removed or {}) do n = n + 1 end
    return n
end
-- a spell by its ID, or by its name when you know the spell
function ns.FindSpell(text)
    text = tostring(text or ""):match("^%s*(.-)%s*$")
    if text == "" then return nil end
    local id = tonumber(text)
    local info = C_Spell and C_Spell.GetSpellInfo and U.Call(C_Spell.GetSpellInfo, id or text)
    if type(info) == "table" and U.Num(info.spellID) then return U.Num(info.spellID), U.Str(info.name) end
    if id and id > 0 then return math.floor(id), U.SpellName(id) end
    return nil
end
-- the buffs on you (or your debuffs on the target) right now: to pick one for a new alert
function ns.AurasNow(unit, filter)
    local out = {}
    if not (C_UnitAuras and C_UnitAuras.GetAuraDataByIndex) then return out end
    for i = 1, 40 do
        local ok, a = pcall(C_UnitAuras.GetAuraDataByIndex, unit, i, filter)
        if not ok or type(a) ~= "table" or U.IsSecret(a) then break end
        local id, name = U.Num(a.spellId), U.Str(a.name)
        if id then out[#out + 1] = { id, ("%s (%d)"):format(name or "?", id) } end
    end
    return out
end

local function InLists(lists, id)
    if not lists then return false end
    for _, list in ipairs(lists) do
        for _, v in ipairs(list) do if v == id then return true end end
    end
    return false
end

-- The counted time of a proc whose real time is hidden. It starts at the first
-- sighting, again with every new stack and with every cast that surely refreshes it.
-- When it has run out and the proc is still up, something refreshed it unseen (a crit):
-- the last cast that could have done it is taken, so the time shown is never too short
-- before that point and the strip never goes missing.
local function EstSince(p, m, now)
    local d = p.duration
    if not (d and m.estSince) then return nil end
    if now - m.estSince >= d and m.maybeAt and m.maybeAt > m.estSince then
        m.estSince, m.maybeAt = m.maybeAt, nil
    end
    if now - m.estSince < d then return m.estSince end
    return nil
end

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
    local es = ns.Opt(p.key, "estimate") and EstSince(p, m, now)
    if es then return { start = es, dur = p.duration } end
    return nil
end

local function EvalProc(p, now, inCombat)
    local m = M(p)
    local active, stacks, timer, count
    local aOn, aStacks, aExp, aDur, aInst = D.Aura(p)
    local src, mOn, sOn, gOn
    if aOn ~= nil and not inCombat then
        active, stacks, src = aOn, aStacks, "aura"
        m.realUntil = (aOn and aExp and aExp > 0) and aExp or nil
        local so, ss = D.Side(p)   -- learn the usual costs and cast times before the fight
        -- between pulls: right after a fight the buff can read as gone for a moment
        -- while the spell itself still shows the proc (or the Cooldown Manager still has
        -- it). A proc that was showing stays up then, for as long as it could still last
        if not aOn and m.active then
            local from = m.estSince or m.since
            local could = (m.realUntil0 and now < m.realUntil0) or (from and now - from < (p.duration or 15) + 1)
            if could then
                local mo, mi = D.Manager(p, now)
                if so == true then active, stacks, src = true, ss or m.stacks, "side"
                elseif mo == true then active, stacks, src = true, m.stacks, "manager" aInst = mi end
            end
        end
        if aOn then m.realUntil0 = m.realUntil end
    else
        local mInst, sStacks
        mOn, mInst = D.Manager(p, now)
        sOn, sStacks = D.Side(p)
        gOn = D.Glow(p)
        -- in combat a hidden buff may read as "not there", so only a found buff counts
        if aOn == true then
            active, stacks, src = aOn, aStacks, "aura"
        elseif mOn == false and sOn == true then
            -- the Cooldown Manager drops the buff for a moment when it is refreshed (a
            -- new stack): the spell itself still shows the effect, so that wins
            active, stacks, src = true, sStacks, "side"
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
            -- (until its real end when that was read before the fight, else the usual
            -- length from when it last started again)
            local d = p.duration or 15
            local from = m.estSince or m.since
            if m.active and ((m.realUntil and now < m.realUntil) or (from and now - from < d)) then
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

    -- carried into a fight or out of one (see PLAYER_REGEN_DISABLED / ENABLED)
    if not active and m.active and m.graceUntil and now < m.graceUntil then
        active, stacks, src = true, m.stacks, "carried"
        m.src = src
    end
    -- a short hold so one missed reading doesn't hide and pop it again
    if active then m.seenAt = now
    elseif m.active and m.seenAt and now - m.seenAt < 0.4 then active, stacks = true, m.stacks end
    if not active then
        if m.active then
            -- (between pulls only when it went before its real end: a normal run-out is no news)
            local from0 = m.estSince or m.since
            if inCombat or (m.realUntil0 and now < m.realUntil0 - 1)
                or (not m.realUntil0 and from0 and now - from0 < (p.duration or 15) - 1) then
                -- /oma lost: why an alert went away (in a fight or between pulls)
                local function v(x) if x == nil then return "?" end return x and "yes" or "no" end
                local log = ns.lostLog
                log[#log + 1] = ("%s %s%s: gone after %.1f s (%s stacks). buff %s, Cooldown Manager %s, spell effect %s, glow %s"):format(
                    date("%H:%M:%S"), p.key, inCombat and "" or " (out of combat)", now - (m.since or now), tostring(m.stacks or "-"), v(aOn), v(mOn), v(sOn), v(gOn))
                if #log > 30 then table.remove(log, 1) end
            end
            m.active, m.since, m.stacks, m.durObj, m.durAt, m.estSince, m.maybeAt, m.realUntil, m.graceUntil, m.realUntil0 = false, nil, nil, nil, nil, nil, nil, nil, nil, nil
            A.Hide(p)
        end
        A.Edge(p, false)
        m.warned = nil
        return
    end

    local fresh = not m.active
    if fresh then m.since = now end
    m.active = true
    local prevStacks = m.stacks
    m.stacks = stacks
    -- the counted time starts again with every new stack (it refreshes the buff)
    if fresh or (stacks and prevStacks and stacks > prevStacks) then m.estSince, m.maybeAt = now, nil end
    timer = TimerFor(p, m, now, aExp, aDur, aInst)
    local empowered = p.maxStacks and stacks and stacks >= p.maxStacks and p.maxLabel ~= nil
    local label = empowered and p.maxLabel or p.label
    -- running out (only when the real time left is known)
    local warnLeft
    local wa = ns.WarnAt(p)
    if wa > 0 and timer and timer.start and timer.dur then
        local left = timer.start + timer.dur - now
        if left > 0 and left <= wa then warnLeft = left end
    end
    if warnLeft then
        if not m.warned then m.warned = true ns.PlaySound(ns.WarnSound(p), nil, p) end
    else
        m.warned = nil
    end
    A.Show(p, { stacks = stacks, count = count, label = label, empowered = empowered, timer = timer, warnLeft = warnLeft,
        -- counted time for the strip; once it has run out while the proc is still up
        -- (a refresh nobody could see) there is no honest time left: no strip, not an empty one
        est = EstSince(p, m, now) and { start = m.estSince, dur = p.duration } or nil })
    -- sounds: a stack's own sound when it is reached, else the alert's sound when it shows
    local prev = fresh and 0 or (prevStacks or 0)
    local fx = stacks and ns.Fx(p, stacks) or {}
    if stacks and stacks > prev and fx.sound and fx.sound ~= "none" then
        ns.PlaySound(fx.sound, nil, p)
    elseif fresh then
        ns.PlaySound(ns.Cfg(p.key).sound, nil, p)
    end
    A.Edge(p, (fx.glow or (warnLeft and ns.Cfg(p.key).warnGlow)) and true or false, stacks)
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
    local show = ready and (inCombat or not ns.Opt(p.key, "combatOnlyCooldowns"))
    local flashing = m.flashUntil and now < m.flashUntil
    if show or (ready and flashing) then
        local fresh = not m.active
        m.active = true
        A.Show(p, { label = "Ready", empowered = flashing })
        if fresh and flashing then ns.PlaySound(ns.Cfg(p.key).sound, nil, p) end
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
    local solo = ns.testOnly == p.key
    if p.kind == "stacks" then St.ShowFake(p, solo) return end
    if p.kind == "spellcd" then St.ShowFakeCd(p, solo) return end
    local stacks = p.maxStacks
    local m = M(p)
    if ns.testStacks and stacks then
        stacks = math.min(ns.testStacks, p.maxStacks)
    elseif stacks and ns.testStart and not ns.unlocked then
        -- stacks build up one by one, like in a fight
        stacks = math.min(p.maxStacks, 1 + math.floor((GetTime() - ns.testStart) / 1.2))
    end
    if solo and stacks and stacks > (m.fakeStacks or 0) then
        local fx = ns.Fx(p, stacks)
        if fx.sound and fx.sound ~= "none" then ns.PlaySound(fx.sound, true, p)
        elseif not m.fakeStacks then ns.PlaySound(ns.Cfg(p.key).sound, true, p) end
    end
    m.fakeStacks = stacks
    local fx = stacks and ns.Fx(p, stacks) or {}
    -- the test timer runs 10 sec, so a warning set up to 10 sec shows near its end
    local now = GetTime()
    local start = ns.testStart or now
    local warnLeft
    local wa = ns.WarnAt(p)
    if p.kind == "proc" and wa > 0 and not ns.unlocked then
        local left = start + 10 - now
        if left > 0 and left <= wa then
            warnLeft = left
            if solo and not m.fakeWarned then m.fakeWarned = true ns.PlaySound(ns.WarnSound(p), true, p) end
        end
    end
    A.Edge(p, (fx.glow or (warnLeft and ns.Cfg(p.key).warnGlow)) and true or false, stacks)
    A.Show(p, {
        stacks = stacks, label = (p.maxLabel and stacks == p.maxStacks) and p.maxLabel or p.label or "Ready",
        empowered = p.maxLabel ~= nil and stacks == p.maxStacks,
        timer = p.kind == "proc" and { start = start, dur = 10 } or nil, warnLeft = warnLeft,
    })
end
ns.ShowFake = ShowFake

-- One part failing (an unexpected secret in combat, say) must not stop the others:
-- each runs protected, and its first error is printed once
local reported = {}
local function Safe(name, fn, ...)
    local ok, err = pcall(fn, ...)
    if not ok and not reported[name] then
        reported[name] = true
        U.Print("|cffff6060error in %s|r (other alerts keep working): %s", name, tostring(err))
    end
end

local function Eval(p, now, inCombat)
    if p.kind == "cooldown" then EvalCooldown(p, now, inCombat)
    elseif p.kind == "reminder" then EvalReminder(p, now, inCombat)
    elseif p.kind == "stacks" then St.Eval(p, now, inCombat)
    elseif p.kind == "spellcd" then St.EvalCd(p, now, inCombat)
    else EvalProc(p, now, inCombat) end
end

local function Tick()
    if not ns.db or not ns.ready then return end
    local now = GetTime()
    Safe("shields", ns.Shields.Tick, now, U.InCombat())
    if ns.unlocked or (ns.testUntil and now < ns.testUntil) then
        for _, p in ipairs(ns.PROCS) do
            local show
            if ns.testOnly and not ns.unlocked then show = ns.testOnly == p.key
            elseif ns.moveOnly then show = ns.moveOnly == p.key
            else show = ns.Cfg(p.key).enabled end
            if show then Safe(p.key, ShowFake, p) else ns.HideOne(p, true) A.Edge(p, false) end
        end
        return
    elseif ns.testUntil then
        ns.testUntil, ns.testOnly, ns.testStart, ns.testStacks = nil, nil, nil, nil
        for _, p in ipairs(ns.PROCS) do M(p).fakeStacks = nil M(p).fakeWarned = nil end
        for _, p in ipairs(ns.PROCS) do ns.HideOne(p) M(p).active = false end
        A.EdgeOff()
    end
    local inCombat = U.InCombat()
    for _, p in ipairs(ns.PROCS) do
        if ns.Cfg(p.key).enabled and ns.Specced(p) then
            Safe(p.key, Eval, p, now, inCombat)
        elseif M(p).active or p.kind == "stacks" or p.kind == "spellcd" then
            M(p).active = false
            ns.HideOne(p, true)
            A.Edge(p, false)
        end
    end
end
ns.Tick = Tick

function ns.ApplyAll()
    for _, p in ipairs(ns.PROCS) do ns.ApplyOne(p) end
    A.SetUnlocked(ns.unlocked)
    St.SetUnlocked(ns.unlocked)
    ns.Shields.ApplyAll()
    ns.ApplyStrata()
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
    if ns.db and ns.ready then ns.ApplyAll() end
end

local handlers = {}
function handlers.PLAYER_LOGIN()
    InitDB()
    local _, class = UnitClass("player")
    ns.isMage = class == "MAGE"
    ns.LoadAlerts()
    ns.ready = true
    ns.ApplyAll()
    if ns.Pack then ns.Pack.RegisterMedia() end
    if ns.BuildMinimap then ns.BuildMinimap() end
    U.Print("loaded. Type |cffffd100/oma|r for options, |cffffd100/oma test|r to preview.")
end
handlers.SPELLS_CHANGED = SpellsChanged
handlers.PLAYER_TALENT_UPDATE = SpellsChanged
handlers.CHARACTER_POINTS_CHANGED = SpellsChanged
handlers.ACTIVE_TALENT_GROUP_CHANGED = SpellsChanged
handlers.TRAIT_CONFIG_UPDATED = SpellsChanged
handlers.PLAYER_SPECIALIZATION_CHANGED = SpellsChanged
handlers.PLAYER_LEVEL_UP = SpellsChanged
handlers.LEARNED_SPELL_IN_TAB = SpellsChanged
function handlers.PLAYER_ENTERING_WORLD() D.ClearOverlays() SpellsChanged() end
function handlers.PLAYER_REGEN_DISABLED()
    -- the moment a fight starts the game switches what addons may read, and a proc that
    -- is up can read as gone for an instant: what was showing is kept for a few seconds
    local now = GetTime()
    for _, m in pairs(mem) do
        if m.active then m.graceUntil = now + 3 end
    end
    Tick()
end
function handlers.PLAYER_REGEN_ENABLED()
    -- the same switch as at the start of a fight, the other way: a proc that is up is
    -- kept for a few seconds so it doesn't drop and pop up again (with its sound)
    local now = GetTime()
    for _, m in pairs(mem) do
        if m.active then m.graceUntil = now + 3 end
    end
    St.OnRegenEnabled() ns.ApplyStrata() Tick()
end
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
        -- casts that start the proc's time again while it is up
        local m = mem[p.key]
        if m and m.active and (p.refreshSure or p.refreshMaybe) then
            -- (the spell that uses the proc up ends the carry-over at once)
            if p.detect and p.detect.target and InLists({ p.detect.target }, spellID) then m.graceUntil = nil end
            if InLists(p.refreshSure, spellID) then m.estSince = GetTime()
            elseif InLists(p.refreshMaybe, spellID) then m.maybeAt = GetTime() end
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
-- Move mode: every alert, or only one (key)
function ns.SetUnlocked(on, key)
    ns.unlocked = on
    ns.moveOnly = on and key or nil
    ns.ShowGuides(on)
    A.SetUnlocked(on)
    St.SetUnlocked(on)
    ns.Shields.ApplyAll()
    ns.ParkAll()
    if not on then
        for _, p in ipairs(ns.PROCS) do ns.HideOne(p, true) M(p).active = false end
    end
    Tick()
end

-- Test: every enabled alert, or only one (key) with its sounds
function ns.Test(seconds, key, stack)
    -- a cooldown with an active look: long enough for cooldown, ready and active
    local tp = key and ns.PROC_BY[key]
    if tp and tp.act and seconds and not stack then
        seconds = math.max(seconds, math.max(3, ns.Stacks.TickAt(tp) + 2) + 5.5)
    end
    ns.testUntil = GetTime() + (seconds or 8)
    ns.testOnly, ns.testStart, ns.testStacks = key, GetTime(), stack
    A.EdgeOff()
    for _, p in ipairs(ns.PROCS) do ns.HideOne(p, true) M(p).active = false M(p).fakeStacks = nil M(p).fakeWarned = nil end
    St.ResetFake()
    ns.Shields.HideAll()
    Tick()
    local p = key and ns.PROC_BY[key]
    if not p then
        ns.PlaySound("arcane", true)
    elseif p.kind ~= "stacks" and p.kind ~= "spellcd" and p.kind ~= "shield" and not p.maxStacks then
        ns.PlaySound(ns.Cfg(key).sound, true, ns.PROC_BY[key])
    end
end

-- Preview one stack of an alert: shown at that stack with its own sound and glow
function ns.PreviewStack(key, n)
    ns.Test(4, key, n)
end

-- "/oma test scorch": an alert by key or by the start of its name
local function FindProc(word)
    for _, p in ipairs(ns.PROCS) do if p.key:lower() == word then return p.key end end
    for _, d in ipairs(ns.Shields.DEFS) do if d.key:lower() == word then return d.key end end
    local function try(list)
        for _, p in ipairs(list) do
            local n = (U.SpellName(p.nameId) or ""):lower()
            if n ~= "" and n:sub(1, #word) == word then return p.key end
            if p.key:lower():sub(1, #word) == word then return p.key end
        end
    end
    return try(ns.PROCS) or try(ns.Shields.DEFS)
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

SLASH_OKSAURAS1 = "/oma"
SLASH_OKSAURAS2 = "/oksmage"
SLASH_OKSAURAS3 = "/oksauras"
SLASH_OKSAURAS4 = "/oka"
SlashCmdList.OKSAURAS = function(msg)
    if not ns.db then return end
    msg = (msg or ""):lower():match("^%s*(.-)%s*$")
    if msg == "scorch" or msg == "gametext" then
        local log = ns.gameTextLog or {}
        if #log == 0 then U.Print("nothing set up yet (the target stacks are drawn by the game after a /reload, out of combat)") end
        for i = math.max(1, #log - 15), #log do U.Print(log[i]) end
    elseif msg == "lost" then
        local log = ns.lostLog
        if #log == 0 then U.Print("no proc alert has gone away in a fight since the last /reload") end
        for i = math.max(1, #log - 9), #log do U.Print(log[i]) end
    elseif msg == "active" then
        ns.debugActive = not ns.debugActive
        U.Print("active-look readings in chat: %s", ns.debugActive and "on: a line each time a reading changes (Combustion, Arcane Power, Presence of Mind)" or "off")
        if ns.debugActive then
            local id = 11129
            local info = C_Spell and C_Spell.GetSpellCooldown and U.Tbl(U.Call(C_Spell.GetSpellCooldown, id))
            local function v(x) if U.IsSecret(x) then return "secret" end return tostring(x) end
            if info then U.Print("Combustion now: isEnabled %s, isActive %s, duration %s", v(info.isEnabled), v(info.isActive), v(info.duration)) end
            local cb = ns.PROC_BY.cdCombustion
            if not (cb and cb.act) then U.Print("no Combustion alert here.") return end
            local on = ns.Detect.Aura(ns.PROC_BY.cdCombustion.act)
            U.Print("aura: %s, Cooldown Manager: %s", v(on), v((ns.Detect.Manager(ns.PROC_BY.cdCombustion.act, GetTime()))))
        end
    elseif msg == "say" or msg == "voice" or msg:match("^say ") then
        local text = msg:match("^say%s+(.+)") or "Arcane Blast"
        local vs = ns.Voices()
        U.Print("voices: %d, picked: %s, speech: %s, Sounds switch: %s, speed %s, volume %s", #vs, tostring(ns.db.voice or "game default"),
            (C_VoiceChat and C_VoiceChat.SpeakText) and "yes" or "no", ns.db.sound and "on" or "OFF (alerts stay silent)",
            tostring(ns.db.voiceRate or 0), tostring(ns.db.voiceVolume or 100))
        ns.speakWatch = true
        for _, v in ipairs(vs) do U.Print("  %s = %s", tostring(v.voiceID), tostring(v.name)) end
        told = false
        if ns.Speak(text, true) then U.Print("said: %s", text) end
    elseif msg == "test" then
        ns.Test(8)
    elseif msg:match("^test ") then
        local key = FindProc(msg:sub(6))
        if key then ns.Test(8, key) else U.Print("no alert called '%s'.", msg:sub(6)) end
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
    elseif msg == "old" then
        if ns.OldOptions then ns.OldOptions() end
    elseif msg == "" or msg == "options" or msg == "config" then
        ns.ToggleOptions()
    else
        U.Print("/oma (options), /oma test, /oma test <alert> (e.g. /oma test scorch), /oma unlock, /oma lock, /oma reset, /oma status, /oma fa (ForeverAuras pack)")
    end
end
