# OKS Mage Auras

Animated mage alerts for WoW: Forever, with our own art and sounds. Made for One Knight Stands.

**Procs**
- Clearcasting and Missile Barrage (arcane shimmer sound)
- Heating Up: a dot per stack, Pyroblast label, and at 3 stacks a fire roar sound, a faster pulse and the screen edges glowing
- Fingers of Frost (dots), Presence of Mind

**Stacks** (dots, time left, big glow and sound at full stacks, red countdown and sound before they run out)
- Scorch (Fire Vulnerability on your target, 5 stacks, 30 sec)
- Winter's Chill (on your target, 5 stacks, 15 sec)
- Arcane Blast (on you, 4 stacks, 18 sec from the first cast)

**Fire Blast**: the cooldown sweeping round the icon, a tick 1 sec before it is ready, a burst and sparkle sound when it is.

**Shields**: Ice Barrier (ice crystals), Mana Shield (arcane arc), Fire Ward and Frost Ward: they drain as they absorb, vanish when broken, and show the amount and time left. Optional: shown empty in combat when down and ready to cast.

**Cooldowns** (Presence of Mind, Arcane Power, Combustion, Counterspell, off by default): a warning sound before ready, a burst when ready.

**Reminders** out of combat: missing armor, missing Arcane Intellect.

**Per alert settings** (/oma, one page per alert): on/off, size, colour, sound, what each stack does (sound, screen glow, colour, preview), running-out warning (seconds, sound, glow), cooldown warning, missing alerts, display switches, Test, and Copy to all.

Each aura shows only when you have its talent or spell, so Fire (raids) and Frost (dungeons) each get their own set.

## How it reads things on Forever

Forever hides your buffs, your target's debuffs and some cooldown numbers from addons in combat.

- Procs: the Cooldown Manager's Tracked Buffs (turn it on in Options > Gameplay Enhancements) and side effects the client still shows (a spell turning free, Pyroblast casting faster).
- Scorch and Winter's Chill: the game's own aura container draws the real dots and time with our art. The 5th-stack and running-out sounds for Scorch come from counting your own Scorch casts (every hit adds a stack on Forever), so a missed Scorch can make them early.
- Arcane Blast: from Arcane Blast's mana cost (+100% per stack) and your casts.
- Fire Blast: the cooldown length is learned out of combat (8 sec, 6 with Improved Fire Blast until then).

## Commands

`/oma` options, `/oma test` preview, `/oma unlock` / `/oma lock` to move, `/oma reset`,
`/oma status` (what the client lets the addon see). The minimap button: left click options, right click test.

All art and sounds are original, made by the scripts in tools/.
