-- OKS Mage Auras: our media for other addons, and a ready-made ForeverAuras pack.
--
-- 1. Every texture and sound is registered with LibSharedMedia (loaded by ForeverAuras),
--    so they show up in ForeverAuras' texture and sound pickers as "OKS ...".
-- 2. /oma fa opens ForeverAuras' import window with a pack built here: one group per
--    proc (glow, spinning ring, a ring that drains with the real time left, the icon)
--    and cooldown rings. Everything is ordinary ForeverAuras auras afterwards: change
--    textures, colours, sizes, sounds and animations per aura in its editor.
--    The time comes from the game's Cooldown Manager (ForeverAuras' "Blizzard CDM Buff"
--    trigger), so the procs must be in its Tracked Buffs.
local ADDON, ns = ...
local U = ns.U

local Pack = {}
ns.Pack = Pack

local TEX = "Interface\\AddOns\\" .. ADDON .. "\\Media\\Textures\\"
local SND = "Interface\\AddOns\\" .. ADDON .. "\\Media\\Sounds\\"

Pack.TEXTURES = {
    { "OKS Glow", "glow" }, { "OKS Ring", "ring" }, { "OKS Drain Ring", "drainring" },
    { "OKS Runes", "runes" }, { "OKS Sigil", "sigil" }, { "OKS Flames", "flames" },
    { "OKS Flames 2", "flames2" }, { "OKS Snowflake", "snowflake" }, { "OKS Ice Ring", "icering" },
    { "OKS Spark", "spark" }, { "OKS Ember", "ember" }, { "OKS Wing", "wing" },
    { "OKS Arc Right", "arcR" }, { "OKS Arc Left", "arcL" },
    { "OKS Ice Arc Right", "icearcR" }, { "OKS Ice Arc Left", "icearcL" },
    { "OKS Dot", "pip" }, { "OKS Dot Ring", "pipring" }, { "OKS Edge Glow", "edge" }, { "OKS Burst", "burst" },
}
Pack.SOUNDS = {
    { "OKS Arcane", "arcane" }, { "OKS Fire", "fire" }, { "OKS Frost", "frost" },
    { "OKS Bell", "chime" }, { "OKS Pulse", "pulse" }, { "OKS Fire Roar", "hotstreak" },
    { "OKS Full Stacks", "maxstack" }, { "OKS Ready", "ready" }, { "OKS Tick", "tick" }, { "OKS Running Out", "expire" },
}

function Pack.RegisterMedia()
    local LSM = LibStub and LibStub("LibSharedMedia-3.0", true)
    if not LSM then return false end
    for _, t in ipairs(Pack.TEXTURES) do
        pcall(LSM.Register, LSM, "statusbar", t[1], TEX .. t[2])
        pcall(LSM.Register, LSM, "background", t[1], TEX .. t[2])
    end
    for _, s in ipairs(Pack.SOUNDS) do
        pcall(LSM.Register, LSM, "sound", s[1], SND .. s[2] .. ".ogg")
    end
    return true
end

----------------------------------------------------------------------
-- Building the pack
----------------------------------------------------------------------
local chars = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789()"
local function UID()
    local t = {}
    for i = 1, 11 do local r = math.random(1, #chars) t[i] = chars:sub(r, r) end
    return table.concat(t)
end

local function Color(key, inner, a)
    local c = ns.Aura.COLORS[key] or ns.Aura.COLORS.arcane
    if inner then return { c[4], c[5], c[6], a or 1 } end
    return { c[1], c[2], c[3], a or 1 }
end

local function BuffTrigger(spellName, isCooldown)
    return {
        activeTriggerMode = -10,
        {
            trigger = {
                type = "cdm",
                event = isCooldown and "Blizzard Cooldown Manager" or "Blizzard CDM Buff",
                cdmSource = isCooldown and "cooldown" or "buff",
                cdmSelection = "spell",
                cdmSpell = spellName,
                cdmExact = false,
                cdmShow = isCooldown and "always" or nil,
            },
            untrigger = {},
        },
    }
end

local NONE = { type = "none", duration_type = "seconds" }
local function Anim(main, start)
    return {
        start = start or {
            type = "custom", duration_type = "seconds", duration = 0.25, easeType = "easeOut",
            use_alpha = true, alpha = 0, use_scale = true, scalex = 1.6, scaley = 1.6,
        },
        main = main or NONE,
        finish = { type = "custom", duration_type = "seconds", duration = 0.3, use_alpha = true, alpha = 0 },
    }
end

local function Spin(seconds)
    return { type = "custom", duration_type = "seconds", duration = math.abs(seconds),
             use_rotate = true, rotate = seconds > 0 and -360 or 360, rotateType = "straight" }
end
local function Breathe(seconds)
    return { type = "custom", duration_type = "seconds", duration = seconds,
             use_alpha = true, alpha = 0.45, alphaType = "alphaPulse" }
end

local function Base(id, parent, regionType, trig, extra)
    local d = {
        id = id, uid = UID(), parent = parent, regionType = regionType,
        internalVersion = WeakAuras.InternalVersion and WeakAuras.InternalVersion() or 93,
        triggers = trig, load = { use_class = true, class = { single = "MAGE", multi = {} } },
        anchorFrameType = "SCREEN", selfPoint = "CENTER", anchorPoint = "CENTER",
        xOffset = 0, yOffset = 0, frameStrata = 1, conditions = {}, actions = { start = {}, finish = {}, init = {} },
        subRegions = {}, config = {}, authorOptions = {}, information = {},
    }
    for k, v in pairs(extra) do d[k] = v end
    return d
end

local function TextureLayer(id, parent, trig, file, size, color, main, extra)
    local d = Base(id, parent, "texture", trig, {
        texture = TEX .. file, width = size, height = size, color = color, blendMode = "ADD",
        rotate = true, rotation = 0, animation = Anim(main),
    })
    for k, v in pairs(extra or {}) do d[k] = v end
    return d
end

local function DrainLayer(id, parent, trig, file, size, color, orientation)
    return Base(id, parent, "progresstexture", trig, {
        foregroundTexture = TEX .. file, backgroundTexture = TEX .. file, sameTexture = true,
        width = size, height = size, foregroundColor = color, backgroundColor = { color[1], color[2], color[3], 0.15 },
        blendMode = "ADD", orientation = orientation or "ANTICLOCKWISE", inverse = false,
        startAngle = 0, endAngle = 360, crop_x = 0.41, crop_y = 0.41, backgroundOffset = 0,
        progressSource = { -1, "" }, animation = Anim(),
    })
end

local function IconLayer(id, parent, trig, size)
    return Base(id, parent, "icon", trig, {
        width = size, height = size, iconSource = -1, zoom = 0.15, keepAspectRatio = true,
        cooldown = false, cooldownTextDisabled = true, color = { 1, 1, 1, 1 }, animation = Anim(),
        subRegions = { { type = "subbackground" } },
    })
end

local function Group(id, parent, children, x, y)
    return Base(id, parent, "group", { { trigger = { type = "aura2", unit = "player", debuffType = "HELPFUL" }, untrigger = {} } }, {
        controlledChildren = children, xOffset = x or 0, yOffset = y or 0, border = false,
        borderColor = { 0, 0, 0, 1 }, backdropColor = { 1, 1, 1, 0.5 }, animation = Anim(NONE, NONE),
        load = {},
    })
end

-- One proc: glow + spinning outer ring + inner layer + draining ring + icon, all
-- showing while the buff is up
local function ProcGroup(p, parentId, out)
    local name = U.SpellName(p.buffs and p.buffs[1] or p.nameId) or U.SpellName(p.nameId)
    if not name then return nil end
    local look = ns.Aura.LOOKS[p.school] or ns.Aura.LOOKS.arcane
    local tint = p.tint or p.school
    local gid = "OKS " .. (U.SpellName(p.nameId) or name)
    local trig = function() return BuffTrigger(name) end
    local ids = {}
    local function add(d) out[#out + 1] = d ids[#ids + 1] = d.id end
    local group = Group(gid, parentId, ids, ns.Cfg(p.key).x, ns.Cfg(p.key).y)
    out[#out + 1] = group
    add(TextureLayer(gid .. " - glow", gid, trig(), "glow", 190, Color(tint, false, 0.8), Breathe(1.3)))
    add(TextureLayer(gid .. " - ring", gid, trig(), look.outer, 150, Color(tint), Spin(look.rotOuter ~= 0 and look.rotOuter or 30)))
    add(TextureLayer(gid .. " - inner", gid, trig(), look.inner, 116, Color(tint, true, 0.9), Spin(look.rotInner)))
    add(DrainLayer(gid .. " - time", gid, trig(), "drainring", 96, Color(tint, true)))
    add(IconLayer(gid .. " - icon", gid, trig(), 46))
    return gid
end

local function CooldownGroup(p, parentId, out)
    local name = U.SpellName(p.nameId)
    if not name then return nil end
    local tint = p.tint or p.school
    local gid = "OKS " .. name .. " cooldown"
    local trig = function() return BuffTrigger(name, true) end
    local ids = {}
    local function add(d) out[#out + 1] = d ids[#ids + 1] = d.id end
    out[#out + 1] = Group(gid, parentId, ids, ns.Cfg(p.key).x, ns.Cfg(p.key).y)
    add(DrainLayer(gid .. " - ring", gid, trig(), "drainring", 70, Color(tint, true)))
    add(IconLayer(gid .. " - icon", gid, trig(), 38))
    return gid
end

function Pack.Build()
    local top = "OKS Mage Auras"
    local list = {}
    local kids = {}
    local root = Group(top, nil, kids, 0, 0)
    for _, p in ipairs(ns.PROCS) do
        local gid
        if p.kind == "proc" then gid = ProcGroup(p, top, list)
        elseif (p.kind == "cooldown" or (p.kind == "spellcd" and p.defaultOff)) then gid = CooldownGroup(p, top, list) end
        if gid then kids[#kids + 1] = gid end
    end
    return { m = "d", d = root, c = list, v = 2000, s = "OKS 0.2" }
end

function Pack.Import()
    if not (WeakAuras and WeakAuras.Import) then
        U.Print("ForeverAuras isn't loaded. Enable it, /reload, then /oma fa.")
        return
    end
    local ok, err = pcall(WeakAuras.Import, Pack.Build())
    if not ok then U.Print("couldn't open the ForeverAuras import: %s", tostring(err)) end
end
