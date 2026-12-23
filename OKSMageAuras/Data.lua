-- OKS Mage Auras: the Mage effects it knows, as data.
--
-- Spell IDs: Classic ranks plus the Forever/Season-style IDs seen on Wowhead Forever
-- (Nov 2026). Forever-only IDs are UNVERIFIED in game: /oma status shows what the
-- client knows.
--
-- Fields
--   key       settings key
--   school    "arcane" | "fire" | "frost" | "gold": the look of the alert (Aura.lua)
--   kind      "proc" (comes and goes by itself) | "cooldown" (a spell's cooldown is ready)
--   nameId    the spell whose name labels the alert
--   iconIds   the spell whose icon sits in the middle (highest known rank)
--   buffs     the buff IDs on the player (read out of combat, and by the Cooldown Manager)
--   talent    the talent IDs (used for the Cooldown Manager match and for status)
--   detect    the in-combat reading of a side effect (Detect.lua)
--   glow      action spells whose button glow means this proc (when not shared)
--   glowShared the glow also lights for other reasons: used only with the talent known
--   duration  documented duration (only used for the optional estimated timer)
--   maxStacks stacking procs
--   sound     default sound key (Core.lua SOUNDS)
--   label     a short call to action shown under the alert
local ADDON, ns = ...

local S = {
    FIREBALL         = { 133, 143, 145, 3140, 8400, 8401, 8402, 10148, 10149, 10150, 10151, 25306 },
    FROSTBOLT        = { 116, 205, 837, 7322, 8406, 8407, 8408, 10179, 10180, 10181, 25304 },
    PYROBLAST        = { 11366, 12505, 12522, 12523, 12524, 12525, 12526, 18809 },
    ARCANE_MISSILES  = { 5143, 5144, 5145, 8416, 8417, 10211, 10212, 25345 },
    ARCANE_EXPLOSION = { 1449, 8437, 8438, 8439, 10201, 10202 },
    FIRE_BLAST       = { 2136, 2137, 2138, 8412, 8413, 10197, 10199 },
    SCORCH           = { 2948, 8444, 8445, 8446, 10205, 10206, 10207 },
    POLYMORPH        = { 118, 12824, 12825, 12826 },
    ICE_LANCE        = { 400640, 1312002 },
    FROSTFIRE_BOLT   = { 401502 },
    ARCANE_BLAST     = { 400574, 1239696, 1239697, 1239699, 1239700 },   -- the spell you cast (Forever); its debuff is 400573
    PRESENCE_OF_MIND = { 12043 },
    ARCANE_POWER     = { 12042 },
    COUNTERSPELL     = { 2139 },
    COMBUSTION       = { 11129 },
    ICE_BLOCK        = { 11958 },
    COLD_SNAP        = { 12472 },
    FROST_ARMOR      = { 168, 7300, 7301 },
    ICE_ARMOR        = { 7302, 7320, 10219, 10220 },
    MAGE_ARMOR       = { 6117, 22782, 22783 },
    MOLTEN_ARMOR     = { 428741 },
    ARCANE_INTELLECT = { 1459, 1460, 1461, 10156, 10157 },
    ARCANE_BRILLIANCE = { 23028 },
}
local function concat(...)
    local out = {}
    for _, l in ipairs({ ... }) do for _, v in ipairs(l) do out[#out + 1] = v end end
    return out
end
ns.S = S

ns.PROCS = {
    {
        key = "heatingUp", school = "fire", kind = "proc",
        nameId = 400624, iconIds = S.PYROBLAST,
        buffs = { 400625, 48108 }, talent = { 400624 },
        -- Forever (1.60.1): crits with Fireball, Frostfire Bolt, Fire Blast and Scorch (and
        -- every Fire Blast hit) give a stack, each taking 25% off Pyroblast's cast time,
        -- up to 3, for 20 sec. Fireball and Frostbolt are the references so haste never
        -- counts.
        detect = { type = "castRatio", target = S.PYROBLAST, refs = { S.FIREBALL, S.FROSTBOLT }, step = 0.25, threshold = 0.9 },
        glow = S.PYROBLAST,
        duration = 20, maxStacks = 3, pips = true,
        -- what starts its 20 sec again: every Fire Blast hit for sure, the others only
        -- when they crit (a crit can't be seen in a fight)
        refreshSure = { S.FIRE_BLAST }, refreshMaybe = { S.FIREBALL, S.SCORCH, S.FROSTFIRE_BOLT },
        sound = "fire", maxSound = "hotstreak", edgeAtMax = true, label = "Pyroblast",
        maxLabel = "PYROBLAST NOW!",
        defaults = { x = 0, y = 180 },
    },
    {
        key = "clearcasting", school = "arcane", kind = "proc",
        nameId = 12536, iconIds = { 12536 },
        buffs = { 12536 }, talent = { 11213, 12574, 12575, 12576, 12577 },
        -- Every damage spell turns free
        detect = { type = "zeroCost", spells = { S.FIREBALL, S.FROSTBOLT, S.FIRE_BLAST, S.ARCANE_EXPLOSION, S.SCORCH }, need = 2 },
        duration = 15,
        sound = "arcane", label = "Free spell",
        defaults = { x = -200, y = 110 },
    },
    {
        key = "missileBarrage", school = "arcane", kind = "proc", tint = "arcaneBlue",
        nameId = 400588, iconIds = S.ARCANE_MISSILES,
        buffs = { 400589, 1326083 }, talent = { 400588, 1326083 },
        -- Arcane Missiles turns free while the other spells still cost mana
        detect = { type = "freeTarget", target = S.ARCANE_MISSILES, refs = { S.FIREBALL, S.FROSTBOLT, S.FIRE_BLAST, S.ARCANE_EXPLOSION } },
        glow = S.ARCANE_MISSILES,
        duration = 15,
        sound = "arcane", label = "Arcane Missiles",
        defaults = { x = 200, y = 110 },
    },
    {
        key = "fingersOfFrost", school = "frost", kind = "proc",
        nameId = 400647, iconIds = S.ICE_LANCE,
        buffs = { 400670, 44544, 74396 }, talent = { 400647 },
        -- No known readable side effect: the Cooldown Manager and the game's own proc
        -- overlay are the in-combat sources. Ice Lance also glows on frozen targets.
        glow = S.ICE_LANCE, glowShared = true,
        duration = 15, maxStacks = 2, pips = true,
        sound = "frost", label = "Ice Lance",
        defaults = { x = 0, y = 180 },
    },
    {
        key = "presenceOfMind", school = "gold", kind = "proc",
        nameId = 12043, iconIds = S.PRESENCE_OF_MIND,
        buffs = { 12043 }, talent = { 12043 },
        -- Every spell with a cast time turns instant
        detect = { type = "zeroCast", spells = { S.FROSTBOLT, S.FIREBALL, S.POLYMORPH, S.PYROBLAST }, need = 1 },
        castStarts = S.PRESENCE_OF_MIND,
        sound = "chime", label = "Next cast instant",
        defaults = { x = 0, y = 290 },
    },
    -- Stacks: a row of dots, the time left, a big glow at full stacks and a warning
    -- before they run out (Stacks.lua)
    {
        key = "scorch", school = "fire", kind = "stacks", unit = "target",
        nameId = 22959, iconIds = S.SCORCH, spells = S.SCORCH,
        buffs = { 22959 }, talent = { 11095 },
        -- Forever: Improved Scorch is one rank, every Scorch hit adds a stack (3% Fire
        -- damage taken from you, up to 5, 30 sec, yours only)
        maxStacks = 5, duration = 30, warn = 5, refresh = true,
        sound = "maxstack", warnSound = "expire", label = "Scorch", maxLabel = "5 STACKS",
        defaults = { x = -170, y = 20 },
    },
    {
        key = "wintersChill", school = "frost", kind = "stacks", unit = "target",
        nameId = 12579, iconIds = { 12579 },
        buffs = { 12579 }, talent = { 11180 },
        -- From Frostbolt / empowered Ice Lance by chance, so only the game can tell
        maxStacks = 5, duration = 15, warn = 4,
        sound = "maxstack", warnSound = "none", label = "Winter's Chill", maxLabel = "5 STACKS",
        defaults = { x = -170, y = 20 },
    },
    {
        key = "arcaneBlast", school = "arcane", kind = "stacks", unit = "player",
        nameId = 400573, iconIds = S.ARCANE_BLAST, spells = S.ARCANE_BLAST,
        buffs = { 400573 }, talent = S.ARCANE_BLAST,
        -- Forever: a debuff on you, +100% Arcane Blast mana cost per stack, up to 4,
        -- 18 sec from the first cast (later casts don't move the end). Always hidden from
        -- addons, so it is read from Arcane Blast's mana cost and your own casts.
        maxStacks = 4, duration = 18, warn = 4,
        costRefs = { S.ARCANE_EXPLOSION, S.FIREBALL, S.FROSTBOLT, S.FIRE_BLAST, S.SCORCH },
        sound = "maxstack", warnSound = "expire", label = "Arcane Blast", maxLabel = "4 STACKS",
        defaults = { x = 170, y = 20 },
    },
    -- Fire Blast: the cooldown sweeping round, a tick 1 sec before it is ready and a
    -- burst when it is
    {
        key = "fireBlast", school = "fire", kind = "spellcd", small = true,
        nameId = 2136, iconIds = S.FIRE_BLAST, spell = S.FIRE_BLAST,
        -- Forever: 8 sec, Improved Fire Blast (one rank) takes 2 sec off
        baseCd = 8, cdTalent = { 11078 }, cdTalentCut = 2,
        needs = { 400624, 11078, 11095 },   -- shown for Fire builds
        sound = "ready", tickSound = "tick", tickAt = 1,
        defaults = { x = 0, y = -60 },
    },
    -- Cooldowns: hidden while on cooldown except the last seconds (a tick sound), a
    -- burst when ready, then shown while ready in combat. All per alert in /oma.
    {
        key = "cdPresenceOfMind", school = "gold", kind = "spellcd", small = true,
        -- while active (the buff is up): its own look; ids from raid logs
        activeBuffs = { 12043 }, activeSound = "none",
        nameId = 12043, iconIds = S.PRESENCE_OF_MIND, spell = S.PRESENCE_OF_MIND,
        baseCd = 180, showOnCd = false, tickAt = 5, tickSound = "tick",
        sound = "ready", defaultOff = true,
        defaults = { x = -120, y = -110 },
    },
    {
        key = "cdArcanePower", school = "arcane", kind = "spellcd", small = true,
        -- while active (the buff is up): its own look; ids from raid logs
        activeBuffs = { 12042 }, activeFor = 15, activeSound = "none",
        nameId = 12042, iconIds = S.ARCANE_POWER, spell = S.ARCANE_POWER,
        baseCd = 180, showOnCd = false, tickAt = 5, tickSound = "tick",
        sound = "ready", defaultOff = true,
        defaults = { x = -40, y = -110 },
    },
    {
        key = "cdCombustion", school = "fire", kind = "spellcd", small = true,
        -- while active (the buff is up): its own look; ids from raid logs
        activeBuffs = { 28682 }, activeStacks = true, cdHold = true, activeSound = "none",
        nameId = 11129, iconIds = S.COMBUSTION, spell = S.COMBUSTION,
        baseCd = 180, showOnCd = false, tickAt = 5, tickSound = "tick",
        sound = "ready", defaultOff = true,
        defaults = { x = 40, y = -110 },
    },
    {
        key = "cdCounterspell", school = "arcane", kind = "spellcd", small = true, tint = "arcaneBlue",
        nameId = 2139, iconIds = S.COUNTERSPELL, spell = S.COUNTERSPELL,
        baseCd = 30, showOnCd = false, tickAt = 3, tickSound = "tick",
        sound = "ready", defaultOff = true,
        defaults = { x = 120, y = -110 },
    },
    -- Reminders: out of combat, when the buff is missing and you know the spell
    {
        key = "remArmor", school = "gold", kind = "reminder", small = true,
        nameId = 6117, iconIds = S.MAGE_ARMOR,
        buffs = concat(S.MAGE_ARMOR, S.ICE_ARMOR, S.FROST_ARMOR, S.MOLTEN_ARMOR),
        castable = { S.MOLTEN_ARMOR, S.MAGE_ARMOR, S.ICE_ARMOR, S.FROST_ARMOR },
        label = "Armor missing", sound = "none",
        defaults = { x = -45, y = -190 },
    },
    {
        key = "remIntellect", school = "arcane", kind = "reminder", small = true, tint = "arcaneBlue",
        nameId = 1459, iconIds = S.ARCANE_INTELLECT,
        buffs = concat(S.ARCANE_INTELLECT, S.ARCANE_BRILLIANCE),
        castable = { S.ARCANE_BRILLIANCE, S.ARCANE_INTELLECT },
        label = "Intellect missing", sound = "none",
        defaults = { x = 45, y = -190 },
    },
}

ns.PROC_BY = {}
-- (also used for the alerts you add yourself: Core.lua, "Your own alerts")
function ns.IndexProc(p)
    ns.PROC_BY[p.key] = p
    -- quick look-up sets
    p.buffSet = {}
    for _, id in ipairs(p.buffs or {}) do p.buffSet[id] = true end
    for _, id in ipairs(p.talent or {}) do p.buffSet[id] = true end
    if p.activeBuffs then
        -- a shadow entry for reading the active buff (aura or Cooldown Manager icon)
        p.act = { key = p.key .. "#active", buffs = p.activeBuffs, buffSet = {} }
        for _, id in ipairs(p.activeBuffs) do p.act.buffSet[id] = true end
        for _, id in ipairs(p.spell or {}) do p.act.buffSet[id] = true end   -- the Manager may list it by the spell
    end
    if p.glow then
        p.glowSet = {}
        for _, id in ipairs(p.glow) do p.glowSet[id] = true end
    end
end
for _, p in ipairs(ns.PROCS) do p.class = "MAGE" ns.IndexProc(p) end

ns.FALLBACK_ICON = "Interface\\Icons\\INV_Misc_QuestionMark"
