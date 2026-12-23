# Changelog

## 0.8.1

- The handover of your OKS Mage Auras settings also works when OKS Auras was started once without them.

## 0.8.0

- The addon is now called OKS Auras (folder OKSAuras). Your settings from OKS Mage Auras are taken over the first time you log in: for that, the old OKSMageAuras folder stays for now as an empty addon that only carries them. /oma still opens the options; /oksauras and /oka work too.
- Deleting a target stacks alert (Scorch, Winter's Chill, or one of yours) also stops the game drawing it.
- The Art of an alert of your own lists the four real choices.
- Fixed an error in /oma active on other classes.

## 0.7.0

The addon now works on every class, with alerts of your own.

- General has a new section, "Your own alerts": pick a kind (a buff or proc on you, a spell cooldown, your debuff on the target, a reminder for a missing buff), give the spell, and Add. For a buff you can pick it from the buffs you have right now instead of typing its ID.
- An alert of your own has every card the built-in ones have, plus its spell, how many stacks it has, how long it lasts and its art. Those four need a /reload after a change.
- Every alert can be deleted. One of yours is gone for good; a built-in one comes back with "Restore" in General and a /reload.
- The mage alerts and shields are only there on a mage. Other classes start empty and add their own.
- The list of alerts on the left scrolls with the mouse wheel.
- In a fight the game hides buffs from addons. A buff of your own alert is seen there only when its spell is in the game's Cooldown Manager under Tracked Buffs. Cooldowns and target debuffs have no such limit.
- Rings switch off also clears a stack's own ring art. /oma lost lists procs that went early between pulls.

## 0.6.1

- Card switches follow what really shows: a part that every stack has hidden reads as off, and turning it on clears those per-stack hides (before, Icon or Rings could say on with nothing to see).
- Turning Icon or Rings on for an alert that was "Stacks only" no longer brings the texts back at the low stacks.
- "Texts show from stack" reads what is really shown.
- The reason a card is greyed out is in its title's tooltip.
- Preset "Icon only" also turns the stack marks and the time bar off.
- What shows: room for three rows; the sound is listed by its name.

## 0.6.0

The options of every alert are rebuilt around the parts you see, so one thing is set in one place. Nothing was removed and your saved settings carry over.

- "What shows" line at the top of each alert page: only the parts that are on (for example Marks (Flames), Time bar (Arc, left), Sound). Click one to jump to it.
- One card per part, each with its own on/off switch: Icon, Rings and animation, Stack marks, Time bar, Running out, Colour by time left, While active, Missing. A part that is off is folded shut. Click a card's title to fold or open it; that is remembered and is the same on every alert.
- "Shows from stack" inside Icon, Rings, Stack marks, Texts and Screen glow, and "Show alert" for the whole alert (for example Heating Up only at 3). The full per-stack table is still there as Each stack (advanced), folded at the bottom.
- Preset dropdown: Minimal (marks and a time bar), Icon only, Full, Sounds only.
- The old style "Stacks only" is now simply Icon off and Rings off.
- New: Stack marks can be switched off for a whole alert.
- Fixed: "Show it while active" could not be switched off.
- /oma lost also lists procs that went away between pulls.

## 0.5.5

- Procs stay up between pulls. When a fight ends the game changes what addons can read, and a proc could read as gone for a moment, drop, and then pop up again as if new. A proc that is showing is now kept through the end of the fight, and stays for as long as the spell itself still shows it (for example Pyroblast still casting faster), up to the proc's own length.

## 0.5.4

- Procs with stack marks (Fingers of Frost, Heating Up) set to "Stacks only": when the game hides the stack number in a fight, the first mark is now lit instead of the alert showing nothing at all.
- Arcs, both sides: when the stack number is hidden, only the left arc runs. Safer on the game-drawn Scorch and Winter's Chill marks (no repeated errors if the game refuses the second arc).

## 0.5.3

- Time bar has a new shape, "Arcs, both sides": one arc on the left and one on the right of the icon, both draining with the time left. On alerts with stacks (Fingers of Frost, Heating Up, Arcane Blast) the left arc is the first stack and the right arc the second; the right one stays an empty outline until you have two.
- Shields: new "Shield art" dropdown under Look. Every shield can now use any of the shield pictures (crystal, arc, round ward) on either side, instead of each shield having its own fixed one.
- The layer of the game-drawn target stacks is put right again after a fight.

## 0.5.2

- Alerts are now drawn on a low layer, so they no longer show on top of the map, bags or other windows. General has a new "Layer" dropdown (Lowest, Low, Same as windows, Above windows) if you want it different. While Move is on, alerts still come to the top so you can drag them.

## 0.5.1

- Time bar sections are now real sections with gaps between them, like the shield arcs, instead of thin dark lines drawn over the bar. Works on lines, bars and arcs, in every design.
- Time bar "Position": Under (lying), or upright on the right or left side of the alert. On every alert, in the Time bar section.
- New art files: needs a full restart of the game.

## 0.5.0

- A new options window (/oma), drawn in the flat dark style of EllesmereUI's options: the alerts listed on the left in groups (Procs, Stacks, Cooldowns, Shields, Reminders), and each page as sections with two settings to a row.
- The same sections in the same order on every alert: General, Position, Look, Stack marks, Texts and icon, Running out (or Before it is ready), Time bar, Colour by time left, Each stack, While active, Missing, Copy.
- Every list is a dropdown, every number is a slider with a box you can type in, on/off is a switch. Test and Move are always in the top right corner.
- Each stack: one "Stack" picker with that stack's settings under it, instead of the wide grid.
- An option that cannot work right now is greyed out and its tooltip says why (for example everything visual while Sounds only is on).
- With EllesmereUI loaded the window takes its accent colour and font. The older window is still there as /oma old.

## 0.4.60

- A proc that is showing when a fight starts (Heating Up kept from the last pull) no longer disappears at that moment: it is carried through the first seconds of the fight, and held until its real end when that was read before the fight.

## 0.4.59

- More ways to shape the time line, bar and arc, in the same "Time: ..." menu on every alert: Length and Thickness (50% to 300% of the usual size), Design (Plain, Soft, Stripes), Section lines (none, 4, 5 or 10 sections, like the cuts on the shield arcs), Other way round (empties from the other end), and Fill up instead of drain.
- Bar and arc stack marks take the same design as the time strip.
- New art files: this one needs a full restart of the game, not only a /reload. On the target (Scorch, Winter's Chill) a change needs a /reload.

## 0.4.58

- Heating Up: the time line, bar or arc keeps going after a refresh in a fight. A Fire Blast starts the 20 seconds again at once (every Fire Blast hit refreshes it). A Fireball, Scorch or Frostfire Bolt only refreshes it on a crit, which can't be seen in a fight: if the counted time runs out and the proc is still up, the bar goes on from the last of those casts instead of disappearing.
- For the exact time in fights, add Heating Up to the game's Cooldown Manager (tracked buffs): the alert then uses the game's own timer.

## 0.4.57

- The time line, bar or arc of a proc no longer sits empty while the proc is still up. When the time is counted (in a fight, where the real time is hidden), it now starts again with every new stack, and if it runs out while the proc is still there it hides instead of staying empty.

## 0.4.56

- A proc alert (Heating Up and the others) no longer goes away for a moment when the Cooldown Manager drops the buff while it is refreshed: as long as the spell itself still shows the effect (Pyroblast casting faster), the alert stays.
- `/oma lost` lists the proc alerts that went away in a fight, with what each reading said at that moment.

## 0.4.55

- Scorch and Winter's Chill on your target: with "Time left" unticked the game no longer draws the seconds or the sweep. Since 0.4.47 a hidden icon kept its texts, and these two ignored the tick. Needs a /reload after changing it. The big red countdown has its own tick.
- Procs without a readable time in a fight (Clearcasting is seen from spell costs): the time line, bar or arc now counts the usual length from when the proc was seen, so it always appears.
- "Bigger each" is now "Bigger" so it fits inside the page.

## 0.4.54
- Options fixes: "Sounds only" moved to the top row next to On (it sat on top of the Ready sound list), the Time strip list no longer runs past the edge of the page, and the Each stack row is narrower so Preview stays inside.
- Colour by time left is on every alert with a time now: procs without stacks (Clearcasting, Missile Barrage), cooldowns and shields too. It colours the stack marks, the time strip (line, bar or arc) and, on stacks, cooldowns and shields, the time number.
- The two colour changes can be set in any order: the one with fewer seconds left always wins.
- Procs use their full time left whenever the game lets it be read, not only the last seconds.

## 0.4.53
- Colour by time left: you set the seconds for both colour changes. "First" (seconds and colour) and "Then" (seconds and colour), on every alert with stack marks. "Then" starts at your Warn at time until you change it; set either to off to skip that change.

## 0.4.52
- Display has an Icon tick on every alert with an icon (procs without stacks like Clearcasting, stacks, cooldowns, reminders). Untick it to keep only the effects, marks, texts and the time arc.
- Arc stack marks with the time arc on the same side: still one arc, the time is the thin line inside it. On the other side it is its own arc.
- Display ticks sit three to a row.

## 0.4.51
- The time strip has shapes now, the same list on every alert that has a time (procs like Clearcasting and Missile Barrage, stacks, cooldowns, shields): no strip, line, bar (a thicker line), arc left, arc right. The arc is a curved arc beside the icon that drains as the time runs out, like the shield arcs. It sits where the Time strip tick was: at the end of the Running out row (cooldowns: Before it is ready).

## 0.4.50
- The time strip follows the marks: it is as long as the row of marks really is (Flames, Size, Bigger each all count) and gets thicker with Size. Upright marks have it beside the column, away from the icon.
- Texts stay clear: the label moves down past the marks and the strip, the full-stacks text sits below them, and with "Stacks only" (no icon) the time number sits next to the marks instead of on them.

## 0.4.49
- Sounds only: a tick at the top of every alert's page. The alert draws nothing (no icon, rings, marks, texts, screen glow) and keeps all its sounds. It is shown while you move alerts so you can find it.
- Arc stack marks: one arc only. The Time strip no longer adds a second arc; it is a thin line just inside the same arc. Grow picks the arc's side and fill: Right or Left of the icon, filling up or down.

## 0.4.48
- Every alert's page has its sections in the same order now: look, stack marks, Display, Running out (cooldowns: Before it is ready), Each stack, While active, Missing. Running out moved above Each stack so it sits in the same spot on every page.

## 0.4.47
- Each stack has three separate ticks now: Icon, Marks and Texts. Hiding the icon no longer hides the label and numbers; untick Texts for that. Untick Marks to show only the icon and the texts at that stack (for example stacks 1 and 2 without dots, stack 3 with them). A stack you had set to no icon and no rings gets its label and numbers back: untick Texts there if you don't want them.
- Picking Style "Stacks only" still hides the label and timer numbers, unless Texts is ticked for the stack.
- Same names on every page: "Label" and "Time left" (cooldowns said "READY label" and "Seconds left").
- Scorch and Winter's Chill in a fight follow Marks and Texts only when every stack is unticked, after a /reload.

## 0.4.46
- Scorch colour by time left in a fight: the glow behind each mark changes colour too, and /oma scorch now says whether the game let the colour change in a fight ("colour by time, in a fight: ok/refused").

## 0.4.44
- Colour by time left is now on Scorch (Fire Vulnerability) and Winter's Chill too, with the same settings as the other stack alerts. In a fight the game hides the time on the target, so for Scorch it is counted from your own Scorch casts (30 sec from the last one). Winter's Chill can't be counted that way (it comes by chance), so its colours only change out of a fight.
- Options window a little taller to fit the extra row.

## 0.4.43
- Time strip on procs: safer hand-over between the game's hidden timer in a fight and plain numbers out of it, so the line can't freeze or jump.

## 0.4.42
- Time strip is now the same switch on every alert that has a time. Procs (Clearcasting, Missile Barrage, Heating Up, Fingers of Frost...) get a line under the icon or under the stack marks that drains with the buff. Cooldowns (Fire Blast, Combustion, Arcane Power, Presence of Mind, Counterspell) get a line under the icon that drains until the spell is ready. Shields have it with the arc art too, not only with the Bar look. The switch sits in the same place on each page: at the end of the Running out row (cooldowns: Before it is ready).

## 0.4.41
- Colour by time left (under Running out): all stack marks and the time strip change colour together as the time runs out. Own colour while there is plenty, a Low colour from the seconds you pick (yellow), and a Last seconds colour from the Warn at time (red). Both colours can be changed. Arcane Blast has all of it; Heating Up and other procs only know their time near the end, so they get the Last seconds colour. Not on Scorch and Winter's Chill: in a fight the game draws those and hides the time.

## 0.4.40
- Stack marks: Arc. The stacks show as one curved arc beside the icon, like the shield arcs, cut into one slice per stack and filling from the bottom up. Grow direction left or right picks the side. With Time strip on, a second arc on the other side drains with the time left. Goal works: past it the whole arc turns red with "+1". Style "Stacks only" leaves just the arc(s). New picture files: needs a full game restart.
- Shields (Ice Barrier, Mana Shield, wards): a Look choice, Shield art or a plain Bar (lying or upright) with Length, Thick and a Time strip.

## 0.4.39
- Stack marks: Flames, Ice, Embers, Sparks and Snowflakes, next to Dots, Squares, Diamonds and Bar. Empty marks show faint, lit ones in the stack's colour. They follow direction, size, "Bigger each" and Goal like the others. No new files, /reload is enough.

## 0.4.38
- Minimal stacks. Each stack alert has new choices on its page: Stack marks (Dots, Squares, Diamonds, Bar), Grow direction (right, left, up, down), Size, and "Bigger each" (every mark a bit bigger than the one before, so you read the count at a glance).
- Bar: one section per stack, sections fill as stacks come. With Style "Stacks only" that is all you see.
- Goal: say how many stacks you want (Arcane Blast: 1). Only that many sections are drawn. A stack past it shows as a red mark with "+1" and plays the "Over it" sound.
- Time strip: a thin line next to the marks that drains with the time left (Scorch, Winter's Chill, Arcane Blast). For Scorch and Winter's Chill it needs /reload; /oma scorch says if the game accepted it.
- "Dots only" is now called "Stacks only".

## 0.4.37
- Scorch / Winter's Chill on the target: the big red countdown no longer shows "12s". The white time and the red countdown now hide and show by their number format (no colour fade), so the game can't fall back to its own "s" style. If the game refuses the red one, the white time stays to the end. /oma scorch shows what the game accepted. Needs /reload.

## 0.4.36
- Combustion active: stacks read on the "on hold" path too, and hidden stack counts handled safely. /oma active prints every reading (aura, Cooldown Manager, on hold, cooldown) each time one changes.

## 0.4.35
- Combustion active: also read from the spell being "on hold" (its cooldown only starts when the buff ends), and it ends the moment the cooldown starts. Unknown readings in a fight hold the active look instead of a gone one. /oma active prints the readings in chat.

## 0.4.34
- While active (Combustion): no more flicker. When the buff reading drops out for a moment in a fight, the active look holds (1 sec on a "gone" reading, longer when nothing can tell) instead of switching off and on.

## 0.4.33
- 12 new short, distinct sounds (Short submenu): Blip, Coin, Laser zap, Rising sweep, Drum, Snap, Beep beep, Quick chord, Gong, Pluck, Whip, Alarm.
- Spoken names are now our own recordings (Spoken names submenu, 21 names), so they work without the game's speech. Say the spell plays the alert's own name. Needs a full WoW restart (new files).

## 0.4.32
- No "s" after the seconds anywhere: shield times, and the Scorch / Winter's Chill time the game draws (whole seconds, rounded up; /reload). Shields keep a full screen glow by default.

## 0.4.31
- The per-stack Glow column is now called Screen (it is the screen edge glow, and works with the icon hidden). New Screen glow strength per alert, apart from Brightness (fire starts at 60%).

## 0.4.30
- While active: in a fight a hidden buff no longer counts as gone (the Cooldown Manager and Arcane Power's cast timer still get their turn); the normal look always comes back after a test, a spec change or hiding; the Cooldown Manager icon is also matched by the spell.

## 0.4.29
- While active (Combustion, Arcane Power, Presence of Mind): the cooldown alert shows while the buff is up with its own look: Rings, Style, Colour, Screen glow, a sound when it starts and when it ends. Combustion shows its stacks, Arcane Power the time left. Read from the buff, else the Cooldown Manager icon (track the buff there for fights), else Arcane Power from your cast + 15 sec. Test shows cooldown, ready, then active.

## 0.4.28
- Stack alerts with Rings None: no glow, no full-stacks glow and no burst either, just the icon and dots (target stacks: /reload).

## 0.4.27
- Icon only: Rings None now also removes the glow, embers and movement on procs, and cooldown alerts (Fire Blast, Combustion...) get a Rings dropdown too (another school's art, or None = just the icon, no burst).

## 0.4.26
- Numbers on shrunk alerts get smaller on their own (75% at half size) with a thinner outline below 80%. New per alert: Numbers Size (50-150%). The red countdown on stack alerts starts smaller (22). Number centring now slides between the two measured sizes. Target stacks need a /reload.

## 0.4.25
- With Sounds off, the options window shows a red line with a Turn on button, and the first test sound says so in chat.

## 0.4.24
- Fire roar remade without the bell notes: a deep boom and a longer roar (restart WoW).
- Speech: tries the older text to speech call too, and says in chat once why it failed. /oma voice (or /oma say [words]) lists your voices, the Sounds switch, speed and volume, tries to speak and reports started / finished / failed. "Game default" falls back to the first voice when the game's choice is not in the list. A failed line plays the bell.

## 0.4.23
- Numbers on icons use offsets measured in game: small numbers 2.4 right and 0.6 down, big ones 1.5 right and 2 down (game-drawn too). The cooldown number re-centres when it grows.

## 0.4.22
- Scorch / Winter's Chill on the target: the time and the red countdown sat about 3 px left and a little high; now centred (needs /reload).

## 0.4.21
- Voice picks: a voice numbered 0 can be chosen; previews always speak; with no voice the bell always plays.

## 0.4.20
- Spoken alerts: every sound list has "Say the spell" (Heating Up says Pyroblast, Missile Barrage Arcane Missiles...) and fixed words (Say: Arcane Blast, Scorch, Fire Blast, Pyroblast, Clearcasting, Ice Lance, Ready, Fading). Uses the game's text to speech with your Windows voices; General has Voice, Volume and Speed. If no voice is available, a bell plays instead.

## 0.4.19
- Cooldown alerts (Fire Blast, Combustion...): from Warn at until ready the number turns bigger and green, and shows even with Seconds left off. Pick its colour per spell (Number, in Before it is ready).

## 0.4.18
- Small alerts (under 90% size) no longer turn into a bright blob: the glow and the inner ring dim, and the side wings go below 75%.
- Countdown numbers (the time, the red countdown and the game's own numbers) are centred on the icon, 1 px up and right for how digits sit in the font.
- New per alert: Numbers X / Y nudge the numbers on the icon (-10 to 10), for fonts that draw digits off the middle. Scorch and Winter's Chill on the target need a /reload.

## 0.4.17
- Dots-only alerts snap by their row of dots, not by the hidden icon.

## 0.4.16
- Moving: the alert jumps onto a line while you drag, so where the line turns green is where it stays. Stack alerts line up by their icon's middle.
- A drag ends by itself when you lock, the alert hides or a fight starts.
- With the icon and the rings both off, the glow goes too: only the dots remain (Scorch and Winter's Chill: tick Icon off on every stack, then /reload).

## 0.4.15
- Snapping only uses alerts that are on screen (not ones outside your spec, or the others while one alert is moved alone).

## 0.4.14
- Alerts not at 100% size no longer jump after you drop them (places are now kept in screen units). An alert you had resized may sit a little off once; drag it back.
- Snapping also catches the mirrored spot of another alert (left / right pairs).

## 0.4.13
- Moving alerts: a faint grid with the centre lines shows while Move is on, and alerts snap to the screen centre, to the other alerts' lines and to the grid. Green guide lines show while you drag. Hold Shift to place freely. Both can be switched off in General.
- Arcane Blast casts are counted only from the spell you cast (not its debuff ID).

## 0.4.12
- Arcane Blast: Forever's Arcane Blast spell (400574 and its four higher ranks) is now recognised, so it no longer says "not in this spec", and its mana cost and casts are read from the right spell.
- Game-drawn red countdown sits above the icon and time.

## 0.4.11
- Running out: the red countdown now sits centred on the icon and takes the place of the normal time (stacks, game-drawn stacks and procs), instead of a second number beside it.

## 0.4.10
- Animation speed can go to 0 ("static"): rings, glow, embers, flashes and blinks stand still.
- New sounds from the game: Proc alert and Ready check.
- Brightness per alert (10% to 100%) for the rings, glow, embers and screen glow; the icon, texts and dots stay clear. Fire alerts start at 60%.

## 0.4.9
- Game-drawn Scorch and Winter's Chill also follow the whole-alert Rings (including None) and Calm (after a /reload).
- Rings None also hides the full-stack ring and the warning ring.

## 0.4.8
- Style "Dots only" for the whole alert also works on the game-drawn Scorch and Winter's Chill (after a /reload): only the dots and the time, no emblem and no full-stack art.
- Dots only also hides the timer ring, the label, the warning ring and the full-stack burst.

## 0.4.7
- Rings and Style for the whole alert (next to Animation speed): Rings can be None (only the icon and the dots), Style Full, Calm or Dots only. Each stack starts from these and can still pick its own.
- Each stack's Rings list also has None.

## 0.4.6
- Embers no longer start a few seconds late on a stack set to Calm or Dots only.

## 0.4.5
- Nothing grows or shrinks any more: alerts fade in at their normal size, full stacks brighten and dim instead of swelling, flashes and warnings blink.
- Each stack's Show is a dropdown: Full, Calm (art stands still), Dots only (just the dots), Hidden (sounds still play).
- Sounds and ring looks are picked from dropdown lists (the sound plays when picked).
- Animation speed goes down to 10% and now also works for cooldowns (Fire Blast etc.); Fire Blast's ready rings turn slower.
- An alert no longer flickers off and on (with a new pop) when one in-combat reading is missed.

## 0.4.4
- Game-drawn Scorch / Winter's Chill with the first stacks hidden: their dots no longer show early on their own.

## 0.4.3
- Each stack row now also has: Show (untick to keep the alert hidden at that stack, e.g. Heating Up only at 3), Icon (hide the spell icon at that stack) and Look (Default, Arcane, Fire, Frost or Gold rings).
- Game-drawn Scorch / Winter's Chill: hiding the first stacks makes the game show nothing until the first shown stack (after a /reload).
- Move a single alert: a Move button on its page shows only that alert to drag (Lock when done), with X / Y buttons and Reset place.
- Fire Ward's mark is now a real flame (it looked like a drop).
- Animation speed also reaches the game-drawn Scorch and Winter's Chill (after a /reload), and has its own row.

## 0.4.2
- Heating Up and the other fire alerts animate much more calmly (flicker, wobble, spin, embers, the 3-stack pulse, the screen glow).
- Texts (label, stack number, countdown) no longer grow and shrink with the pulse.
- Animation speed per alert (procs and stacks): 25% to 200% on its page in /oma.

## 0.4.1
- Shields in combat: no longer compare a hidden (secret) absorb amount, which could stop the addon on Forever.
- Each alert and the shields now run protected: if one fails, the others keep working and the error is printed once in chat.
- "Copy display settings to all alerts" also copies the settings you never changed on that page.

## 0.4.0
- New /oma window: every alert and shield has its own page (list on the left). The old general switches (labels, time left, wings, estimate, countdown, game drawing, out of combat, Follow my talents) are now per alert, with "Copy display settings to all alerts". General keeps sound on/off, minimap, size of all, Test all, Move, Reset.
- Colour per alert (click the square, right click for the default) and per stack.
- Each stack: its own sound when reached, screen-edge glow while at it, its own colour, and a Preview button.
- Running out: warn N seconds before the end with a sound and optional screen glow, for procs (when the real time left is known), stacks and shields.
- Cooldowns (Presence of Mind, Arcane Power, Combustion, Counterspell, Fire Blast): a warning N seconds before ready with its own sound, a burst when ready; show while on cooldown / while ready are switches.
- Missing: shields show empty and dim in combat when down and ready to cast; Scorch and Winter's Chill show "missing" in combat when your target has none. Off by default.
- New shield art: Ice Barrier as a column of ice crystals, Mana Shield as an arcane arc, Fire and Frost Ward as shields with a flame or snowflake. They drain as they absorb, vanish the moment they break, show the amount and the time left. Their places are reset once to the new defaults.
- Several alerts can light the screen edges at once.

## 0.3.3
- Options: "not in this spec" now sits after the alert's name instead of under the sound button; the window is wider.

## 0.3.2
- Follow my talents (on by default): every alert shows only when you have its talent, so Fire (raids) and Frost (dungeons) switch by themselves. /oma marks alerts that are "not in this spec". Talent changes are picked up at once.

## 0.3.1
- A Test button next to every alert and shield in /oma (and /oma test <name>, e.g. /oma test scorch): shows only that one, with its stacks building up and its own sounds (fire roar, full stacks, running out, Fire Blast tick and ready).

## 0.3.0
- Scorch stacks (Fire Vulnerability) and Winter's Chill stacks on your target: a dot per stack, time left, a big glow and sound at 5, a red countdown and sound before they run out. In combat the game draws the real values with our art.
- Arcane Blast stacks (4, 18 sec), read from its mana cost and your casts, with the same full-stack and running-out effects.
- Fire Blast: cooldown ring, a tick sound 1 sec before it is ready, a burst and sparkle when it is ready.
- Heating Up: dots for its 3 stacks, a fire roar at the 3rd, screen-edge glow, updated for Forever (20 sec, Pyroblast 25% faster per stack).
- Missile Barrage and Fingers of Frost buff IDs checked for Forever.
- New sounds: fire roar, full stacks, ready sparkle, tick tick, running out.
- Small round minimap button like the other OKS addons.

## 0.2.0
- ForeverAuras pack (/oma fa) and our media in LibSharedMedia.

## 0.1.0
- First version: procs, cooldowns, shield arcs, reminders.
