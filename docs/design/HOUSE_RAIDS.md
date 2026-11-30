# House Raids — Riven Codex

Gameplay spec for player-house raids. **The user decided raids happen.** This file is the source of truth for raid flow, defences, win/loss, and audio/art wiring. It extends, and does not silently contradict:

- `WORLD_CREATION.md` §3.9 (slider, `raid_frequency`, 10 s warning, no shake)
- `CHARACTER_CREATOR.md` §6.2 and `data/origins.json` `difficulties.*.raids`
- `BIOMES_WORLDGEN.md` §4 (house lot, do not raid the trader or the nave)
- `ENEMY_ROSTER.md` (raiders use slice enemy ids, not new creatures)
- `BOSS_01.md` (no raid during the Embercantor fight)

Fern implements after acceptance. **Do not edit live code or data in this pass.** A paste-ready data file sits beside this one: `docs/design/defences.proposed.json`.

**Sources (read 2026-11-29, evening CT):** `data/blocks.json`, `scripts/systems/world_settings.gd` (`raids_enabled()`, presets), `scripts/save/saves.gd`, `scripts/frontend/frontend.gd`, `scripts/autoload/sfx.gd`, `docs/design/ENEMY_ROSTER.md`, Squid `/workspace/assets-incoming/riven/defences/` and `house/`, Beans `/workspace/assets-incoming/riven/sfx/README.md` (and the files in `sfx/`). There is still no day/night clock and no stamped player house in `WorldGen`; both are called out as proposals where they matter. House art is **32 px** (the incoming atlas). Numbers marked **(live)** are in code; everything else is a **(proposal)**.

---

## 1. Policy already live

- Raids are a **world** setting, not a character one. Classic / Rich / Harsh set `raid_frequency` to **1.0 / 0.6 / 1.6**. The slider range is 0.0–3.0.
- **`raid_frequency <= 0` is a hard off.** `WorldSettings.raids_enabled()` already returns `raid_frequency > 0.0`. `Saves.world_to_dict` already writes `"raids": {"enabled": false, "next_raid_in_s": -1}` when off (it no longer uses `max(freq, 0.01)`). The creation screen labels the slider **"House raids (0 = off)"**. Keep all three.
- Character difficulty only *modifies* a world that has raids on (`origins.json`: Standard `night_telegraphed`, Hard `more_frequent_tougher`, Relentless `weather_and_door_break`).
- World tier (`Settled` / `Wild` / `Riven`) is fixed at creation and already scales raider HP / damage (`tier_hp_mult` 1.00 / 1.35 / 1.80, `tier_damage_mult` 1.00 / 1.25 / 1.60). Loot taken or dropped by a raid still follows **world tier only**.
- House tiles, chests, and raid state live in the **world** file. The character only stores a house binding. Inventory in the pack travels with the character; chest contents do not.

---

## 2. When a raid can start

A world is **eligible** only if all of these are true:

1. `settings.raids_enabled()` is true (`raid_frequency > 0`).
2. A player house exists in this world (binding + stamped lot). If the house has not been placed yet, the scheduler sleeps.
3. The Embercantor fight is not active (nave sealed, or a `boss_fight` flag).
4. No raid is already in `warning` or `active`.
5. The **grace period** has elapsed: **600 s** after the house is first placed, and **180 s** after the previous raid ends (win or loss).
6. The character-difficulty time-of-day rule passes (§3).

The scheduler uses a single countdown, `next_raid_in_s`, stored on the world save. It ticks only while a character is in that world (paused on the title / creator, paused in the nave fight).

### 2.1 Interval formula (proposal, anchored to the live 900 s)

```
tier_base        = { settled: 900, wild: 600, riven: 420 }   # seconds at frequency 1.0, Standard
difficulty_mult  = { standard: 1.00, hard: 0.75, relentless: 0.55 }
interval         = max(240, tier_base / raid_frequency * difficulty_mult)
```

`900` at Settled / Classic `1.0` / Standard matches today's save default (`900.0 / raid_frequency`). A floor of **240 s** stops Harsh × Riven × Relentless from stacking into a sub-three-minute loop (raw 420 / 1.6 × 0.55 ≈ 144 s). After a raid, wait the interval **plus** the 180 s grace before arming the next one.

| Example | Interval |
|---------|----------|
| Classic 1.0, Settled, Standard | **900 s** (15 min) |
| Classic 1.0, Settled, Hard | 675 s |
| Classic 1.0, Settled, Relentless | 495 s |
| Rich 0.6, Settled, Standard | 1500 s |
| Harsh 1.6, Riven, Relentless | raw 144 s → **240 s** floor, then +180 s grace after a raid |

### 2.2 Day and night (proposal)

There is no world clock yet (the backdrop is a fixed dusk). Add a simple cycle, **720 s day / 360 s night** (12 min / 6 min), with a 60 s dusk at the end of day. Standard and Hard raids only *arm* during dusk or night. Relentless may arm at any hour ("weather" is a later visual; do not wait on a storm system to ship Relentless raids). The 10 s warning still always plays.

If the clock has not shipped when raids first ship, treat the whole day as "night" for Standard/Hard rather than silently skipping raids.

---

## 3. Character difficulty modifiers

Applied only when the world has raids on. They do **not** change world-tier HP / damage (those already come from `WorldSettings`).

| | Standard (`night_telegraphed`) | Hard (`more_frequent_tougher`) | Relentless (`weather_and_door_break`) |
|--|-------------------------------|--------------------------------|----------------------------------------|
| When | Night and dusk only | Night and dusk only | Any time |
| Interval | ×1.00 | ×0.75 | ×0.55 |
| Composition | Table in §5 as written | Table, plus **+1** Cinderhide | Table, plus **+1** Cinderhide and **+1** Pitchurn |
| Plank doors / walls | Can damage and break | Can damage and break | Can damage and break (flammable bonus still applies) |
| Stone doors | Can dent to `damaged`, **cannot break** (HP floor = `damaged_at`) | Can break, slowly (0.75× damage to stone) | Can break at full damage |
| Stone walls | Cannot reduce below `damaged` | Cannot break (floor = `damaged_at`) | Can break, still under the 25% hole cap (§8) |

---

## 4. Warning flow and timings

Always readable. **No camera shake, no zoom, no red full-screen flash, no siren.** Horn and approach live on the **UI** bus (`sfx.json` already routes the `raid_` prefix to UI so combat ducking does not swallow them).

| Time | State | What the player sees | SFX (Beans) | Notes |
|------|-------|----------------------|-------------|-------|
| T−60 s | `omen` (proposal) | A small house pip on the HUD, no takeover banner | none | Skip this step if the interval is so short that T−60 would overlap grace. Relentless still gets it. |
| **T−10.0 s** | `warning` | Banner: "RAID ON YOUR HOUSE" (10 s, closable, same tip rule as other 10 s banners). A house icon pulses slowly (≤0.5 Hz). | `raid_warning_horn` + `raid_warning_banner` start together, then `raid_approach` (a **10 s** distant-to-near one-shot that itself opens with a distant bell) | This is the committed warning `WORLD_CREATION.md` promised. Do not shorten it. |
| T−10 s to 0 | approach | Raiders spawn **6–10 tiles** (192–320 px at 32 px tiles) off the lot, walk toward the door. Totems stay on the idle atlas tile until T−0. | `raid_approach` plays out | If the player is far away, they still have the 60 s omen + 10 s. Do not delay the raid until they arrive. |
| **T−0** | `active` | Banner clears. Totems swap to `ward_totem_active`. Traps are armed. | no extra stinger (approach has landed) | Wave timer **90 s** starts. |
| Win | `ending` | Short "held" line | `raid_end` | See §8. |
| Loss | `ending` | Short "the chest was looted" line, sombre, not a jump-scare | `raid_lost` | See §8. |

`raid_approach` is a one-shot, not a loop. Do not retrigger it. `raid_warning_horn` is the short distant-bell sting at the start of the 10 s; it can overlap the first second of `raid_approach`.

---

## 5. Raider composition

**No new enemy ids.** Raiders are the slice roster in `ENEMY_ROSTER.md`, tagged `raider` for leashing (they do not wander off the house lot) and, optionally, a slightly sootier modulate. They use the same tells, answers, HP, and damage, then world-tier multipliers.

Target priority once `active`: **closed door → barricade in that doorway → (if the door is open or broken) chest / core**. They only start hitting **walls** if (a) every door is still sealed and they have been attacking a door or barricade for 8 s without a path, and (b) the difficulty rule in §3 allows a wall break. They never attack the bed, the crafting bench, the trader, or the nave. Windows are cosmetic: a random intact window may swap to `window/broken` when a wall on that face is hit, with no hole.

| World tier | Wave (before difficulty extras) | Cap on the lot |
|------------|----------------------------------|----------------|
| **Settled** | 2 `cinderhide` + 1 `pitchurn` | 4 |
| **Wild** | 2 `cinderhide` + 1 `pitchurn` + 1 `glasschoir` | 5 |
| **Riven** | 2 `cinderhide` + 1 `pitchurn` + 1 `glasschoir` + 1 `keywarden` | 6 |

Hard / Relentless extras in §3 are added after this table, then clamped to the cap. Later-six enemies (`sootveil` and friends) stay out of the slice. Keywardens on Riven are the "can I break this door" problem; they still use `lockstep_slam` / `pavement_cleave` / `cobble_rake`.

Spawn on the east if the starter door faces east (`BIOMES_WORLDGEN.md` §4), otherwise on the side of the nearest door. Pitchurn prefers 3–5 tiles of range; Cinderhide and Keywarden walk up to the door; Glasschoir may dive the yard but not through a closed door.

---

## 6. What they hit — doors, walls, chest

Starter house art is **plank** (`house_32` walls and door, bark / timber; live block `plank` / id 10, flammable, hardness 0.35, drops `wood`). **Stone** is a cutstone upgrade (`cutstone` / id 4, hardness 0.8). Squid has not drawn a second door/wall set yet: until that art lands, a stone upgrade re-tints the plank door toward the `cut` ramp and can swap wall fills to `block/cut_plain` (tiles atlas id 55) or live cutstone. **SFX already distinguishes plank vs stone.**

Damaged art swaps at **≤60% HP**, broken at **0**, matching Squid's house/defences READMEs. No flash frame, no shake.

| Piece | Max HP | Damaged at (60%) | Broken at | Collision once broken | Break SFX | Notes |
|-------|--------|------------------|-----------|------------------------|-----------|-------|
| Plank door (`door/closed` → `door/damaged` → `door/broken`) | **60** | 36 | 0 | none (passable) | `raid_door_break_plank` (`_01` / `_02`) | Open (`door/open`) is the player's own state, also passable, and is treated as an open path (raiders do not "break" an open door). Flammable: fire hits (Pitchurn glob, Cinderhide maul) deal **1.25×**. |
| Plank wall (`wall/*`) | **90** | 54 | 0 | none (1-wide, 2-tall hole) | `raid_wall_break_plank` | Same flammable bonus. Autotile that cell to air / broken edge after a break. Cap in §8. |
| Stone door (upgrade) | **140** | 84 | 0 | none | `raid_door_break_stone` | Not flammable. Break rights in §3. |
| Stone wall (upgrade) | **200** | 120 | 0 | none (1-wide, 2-tall hole) | `raid_wall_break_stone` | Not flammable. |
| Window | cosmetic | — | `window/broken` | already none | none (the wall SFX is enough) | Never a path. |
| Chest / core | not destroyed | — | stays a chest | — | none on "loot" (the raid_lost sting covers it) | See §8. The chest is the **house core**. A raider who is adjacent and uninterrupted for **2.0 s** loots it and the raid is lost. The bed always remains a spawn point. |

Player melee and spells can hit raiders as usual. The player can repair mid-raid (§7.4) but cannot place a new defence during `active`.

---

## 7. The three defences

Crafted at `furniture/crafting_bench`. Costs use **live** `blocks.json` drop ids only: `wood` (trunk / plank), `stone`, `cutstone`, `ember_ore`. ( `ash_coin` is a drop, not a block, and is not required here.)

Shared rules:

- Place only on the owner's **house lot** (stamped house plus a 4-tile yard). Not on the trader camp, not in the nave, not in a spawn-valley flatten that is not the lot.
- Sit on a floor; bottom row is the contact tile (32 px grid; pivots in Squid's JSON).
- States are atlas swaps: `intact` → `damaged` (≤60% HP) → `broken` (0). No flash, no shake.
- Play **arm** when placed or re-armed / repaired to intact, **trigger** when the piece fires, **hit_damaged** on the blow that first crosses the damaged threshold, **break** when HP hits 0. Barricades have no trigger.
- Max counts are per lot. The player can pack an intact piece (hold interact 0.8 s) for a full refund, or a damaged one for a 50% refund; broken pieces are salvage (25%) or repair in place.
- Friendly: these never damage the player, the trader, or drops.

### 7.1 Spike trap — `spike_trap`

| | |
|--|--|
| Art | 1×1. `spike_trap/intact` (armed, retracted, **dim steady ember seams** — the armed cue, no blink), `/damaged` (fewer, bent spikes), `/broken` (inert). Trigger strip `spike_trap_rise.png`: 4 frames, 32×32, pivot (16, 31), 20 fps, once, **hold frame 3 for ~0.3 s**, play reversed to retract. Damage **only on frames 2–3**. Collision: none (Area2D). |
| Craft | **6 `wood` + 4 `stone` + 1 `ember_ore`** |
| HP | **40** max, damaged at **24**, broken at 0 |
| Effect | **24** damage and a **0.35 s** stagger to each raider whose hurtbox is in the 1-tile Area2D during frames 2–3. Then 2.0 s re-arm after the retract. Does not fire if broken. |
| Place | On a floor cell with no furniture, chest, bed, or other defence. Yard or just inside the threshold, not in the 2×1 bed footprint. **Max 8.** |

SFX: `defence_spike_trap_arm`, `defence_spike_trap_trigger`, `defence_spike_trap_hit_damaged`, `defence_spike_trap_break` (each ships as `_01`).

### 7.2 Ward totem — `ward_totem`

| | |
|--|--|
| Art | 1×2. `/intact` solid, `/damaged` (dim rune, crack) solid, `/broken` toppled, collision none, passable. During `active` only, loop `ward_totem_active.png`: 4 frames, 32×64, pivot (16, 63), **2 fps**, one cycle per 2 s (~0.5 Hz), at most one ramp step brighter. Outside a raid, use the steady atlas tile. |
| Craft | **4 `wood` + 10 `cutstone` + 2 `ember_ore`** |
| HP | **80** max, damaged at **48**, broken at 0 |
| Effect | Every **2.0 s** while `active` and a raider is within **2 tiles**, emit a pulse: **8** damage, **0.70×** move and windup speed for 1.5 s. No player damage, no screen flash. Pulses stop when broken or the raid ends. |
| Place | 1×2 clearance (foot + head), not in a door cell, not blocking the bed. **Max 2.** |

SFX: `defence_ward_totem_arm`, `defence_ward_totem_trigger` (each pulse; set `cooldown_ms` ≈ 1800 so the 2 s cadence does not stack), `defence_ward_totem_hit_damaged`, `defence_ward_totem_break`.

### 7.3 Barricade — `barricade` (passive)

| | |
|--|--|
| Art | 1×2. `/intact` and `/damaged` have **full** collision (blocks a doorway). `/broken` is low splinters, collision none, passable. No trigger strip. |
| Craft | **12 `wood` + 2 `stone`** |
| HP | **70** max, damaged at **42**, broken at 0 |
| Effect | None on a timer. It is a door you can plant. Raiders must attack it. Flammable (1.25× from fire hits), same language as the starter plank house. The player cannot walk through it; pack or break it to pass. |
| Place | A doorway or a 1x2 gap in a wall, foot on the threshold. **Max 4.** Must not soft-lock the bed: if every exit is barricaded, the player can still pack one from inside. |

SFX: `defence_barricade_arm`, `defence_barricade_hit_damaged`, `defence_barricade_break`. **No trigger file** (Beans did not ship one; do not invent a fourth event).

### 7.4 Repair

Interact on a damaged or broken piece (or door / wall) while holding the matching mats, 1.2 s channel for damaged → intact, 2.0 s for broken → intact.

- Damaged → intact: **half** the craft cost, rounded up (spike: 3 wood, 2 stone, 1 ember_ore; totem: 2 wood, 5 cutstone, 1 ember_ore; barricade: 6 wood, 1 stone).
- Broken → intact: **three-quarters**, rounded up (spike: 5 wood, 3 stone, 1 ember_ore; totem: 3 wood, 8 cutstone, 2 ember_ore; barricade: 9 wood, 2 stone).
- Plank door / wall repair: 4 wood / 6 wood from damaged; 6 wood / 9 wood from broken.
- Stone door / wall: 4 cutstone / 6 cutstone from damaged; 8 cutstone / 10 cutstone from broken.

On a successful repair to intact, play that piece's **arm** SFX (doors play nothing extra, or `defence_barricade_arm` as a generic timber set if a door-repair sound is needed — do not reuse a *break* stinger). Allowed during `active`.

---

## 8. Win, loss, and anti-grief

### 8.1 Win — `raid_end`

The raid is won if, before the chest is looted, either (a) every raider is dead, or (b) the 90 s wave timer ends and no raider is in the 2.0 s loot channel. Remaining raiders flee (no extra loot from fleeing). Play `raid_end`. Damaged and broken structures **stay** that way until repaired. The player gets a small **`ash_coin` 4–8** drop (Settled; × world-tier loot 1.00 / 1.25 / 1.50 from `BIOMES_WORLDGEN.md` §6), not cards, not unique items.

### 8.2 Loss — `raid_lost`

A raider finishes a 2.0 s channel on the chest. Play `raid_lost`. Remaining raiders flee. Then apply loot and damage with these **anti-grief caps**:

1. **Never delete the player's carried inventory, deck, or cards.** Pack items are untouched (even on Relentless character death rules — those apply to *player death*, not to a raid).
2. **Only one chest** is looted, the house core. Other chests on the lot are left alone.
3. From that chest, take at most **20% of each stack**, rounded down, and at most **8 stacks** touched. A stack of 1–4 is skipped (nothing leaves a tiny pile empty). Never take the last copy of a key or unique (`ward_key`, cards, quest items).
4. Stolen goods are not deleted: they become a **raid scatter** pile **2 tiles east of the lot**, returning **70%** of what was taken (rounded up per stack, minimum 1 if anything was taken). The chest swaps to `chest/open` until the player closes it.
5. **The bed always works.** It may look dusty; it is never removed and never loses spawn.
6. At most **25% of the house's solid wall tiles** (rounded down, minimum 2 — one 2-tall hole — maximum 6, on the starter 5×3; at most 6 holes per raid, shared with player-built walls) may be broken in a single raid. Further wall hits dent only. Doors and barricades are not in that cap (they are the intended path).
7. The house lot, the binding, and the world file are never deleted.

### 8.3 Rebuild help (on loss only)

Once per loss, a **rebuild crate** drops next to the scatter pile: **10 `wood` + 4 `stone` + 6 `plank` equivalent (as `wood` if plank is not an inventory id — live plank *drops* `wood`, so ship **16 `wood` + 4 `stone`**)**. If a trader helped (§9), they deliver it; otherwise it just appears. This is a cushion, not a full rebuild, and it does not restore stolen chest items beyond the 70% scatter.

---

## 9. Trader NPCs help defend

Traders are never the *target* of a raid (`WORLD_CREATION.md` / `BIOMES_WORLDGEN.md`). They can help **defend the player's house**.

- If a trader camp is within **40 tiles** of the lot, that trader (Squid: **Ashpack Peddler**, clips `idle` / `talk` / `shop_open` / `shop_loop`) leaves the stall at T−10 s and paths to the yard, preferring to stand behind a barricade or just inside a still-closed door.
- During `warning` they play **`talk`** (a call-out). During `active` they play **`idle`** facing the nearest raider. There is **no defend clip yet** — do not fake a slash with `shop_open`. A follow-up ask for Squid is a `defend` or `cast` strip; until then, the help is a simple bolt VFX (Glass Bind colour `#cfe8ff`, no new card id) every **4.0 s** at the nearest raider in 4 tiles: **6** damage, no root.
- The trader has **80 HP**, uses world-tier HP, and is **downed** at 0 (kneels, still `idle` at a low playback rate), then invulnerable. They stand back up when the raid ends. They cannot die and cannot be pickpocketed mid-raid.
- After a win they walk home and return to `shop_loop`. After a loss they drop the rebuild crate, then go home.

If no trader is in range, the raid still runs; the crate in §8.3 still appears on a loss.

---

## 10. Event map — Beans SFX and Squid states

Play with `Sfx.play("<event>")`. Variations `_01` / `_02` are picked by the autoload. Single-file events (horn, approach, end, lost, banner, most defence one-shots) use the bare name.

| Game event | SFX event name | Files under `assets-incoming/riven/sfx/` | Squid state / strip |
|------------|----------------|------------------------------------------|---------------------|
| Omen (T−60) | none | — | HUD pip only |
| Warning start (T−10) | `raid_warning_horn` + `raid_warning_banner` + `raid_approach` | `raid_warning_horn.ogg`, `raid_warning_banner.ogg`, `raid_approach.ogg` (10 s) | Banner; door still `door/closed` or `door/open` |
| Spike placed or repaired to intact | `defence_spike_trap_arm` | `defence_spike_trap_arm_01.ogg` | `spike_trap/intact` |
| Spike fires | `defence_spike_trap_trigger` | `defence_spike_trap_trigger_01.ogg` | play `spike_trap_rise`, hold f3, reverse retract |
| Spike first crosses 60% | `defence_spike_trap_hit_damaged` | `defence_spike_trap_hit_damaged_01.ogg` | swap `spike_trap/damaged` |
| Spike reaches 0 | `defence_spike_trap_break` | `defence_spike_trap_break_01.ogg` | swap `spike_trap/broken` |
| Totem placed or repaired | `defence_ward_totem_arm` | `defence_ward_totem_arm_01.ogg` | `ward_totem/intact` |
| Raid becomes `active` (totem alive) | — (loop the strip) | — | loop `ward_totem_active` |
| Totem pulse | `defence_ward_totem_trigger` | `defence_ward_totem_trigger_01.ogg` | stay on the active strip |
| Totem first crosses 60% | `defence_ward_totem_hit_damaged` | `defence_ward_totem_hit_damaged_01.ogg` | swap `ward_totem/damaged` (keep the strip, dimmer is already in the damaged tile if you swap off the strip — prefer the damaged *tile* plus a slower 2 fps if easy; else damaged tile, no strip) |
| Totem reaches 0 | `defence_ward_totem_break` | `defence_ward_totem_break_01.ogg` | swap `ward_totem/broken`, stop the strip |
| Barricade placed or repaired | `defence_barricade_arm` | `defence_barricade_arm_01.ogg` | `barricade/intact` |
| Barricade first crosses 60% | `defence_barricade_hit_damaged` | `defence_barricade_hit_damaged_01.ogg` | swap `barricade/damaged` |
| Barricade reaches 0 | `defence_barricade_break` | `defence_barricade_break_01.ogg` | swap `barricade/broken` (passable) |
| Plank door reaches 0 | `raid_door_break_plank` | `raid_door_break_plank_01.ogg`, `_02.ogg` | swap `door/broken` |
| Stone door reaches 0 | `raid_door_break_stone` | `raid_door_break_stone_01.ogg`, `_02.ogg` | same door states, stone material flag |
| Plank wall tile reaches 0 | `raid_wall_break_plank` | `raid_wall_break_plank_01.ogg`, `_02.ogg` | punch a hole in `wall/*` |
| Stone wall tile reaches 0 | `raid_wall_break_stone` | `raid_wall_break_stone_01.ogg`, `_02.ogg` | punch a hole |
| Window cracked (cosmetic) | none | — | `window/intact` → `window/broken` |
| Chest looted | `raid_lost` (the loss sting) | `raid_lost.ogg` | `chest/closed` → `chest/open` |
| Raid held | `raid_end` | `raid_end.ogg` | defences stay on whatever state they ended in |
| Raid lost | `raid_lost` | `raid_lost.ogg` | as above, plus scatter pile |

Bus notes (Beans + live `Sfx`): `raid_*` → **UI**. Propose `defence_*` → **Foley** (add a `defence_` prefix in `sfx.json` when the pack is copied in). Do not put defence breaks on UI.

---

## 11. Save shape (proposal, same world file)

Extend the live `raids` bag; do not add a second save layer.

```json
{
  "enabled": true,
  "next_raid_in_s": 900.0,
  "state": "idle",
  "warning_t": 0.0,
  "wave_t": 0.0,
  "last_result": null,
  "rebuild_crate_pending": false
}
```

`state`: `idle` | `omen` | `warning` | `active` | `ending`. Houses and defence placements live under the world's `houses` list (cell, material `plank` or `stone`, HP, item). `defences.proposed.json` is the catalogue, not the instance dump.

---

## 12. Conflicts and gaps

1. **No raid gameplay is wired yet** (CHARACTER_CREATOR §12 still calls it a later milestone). Scheduler fields exist; defences and the warning flow do not.
2. **No stamped house and no day/night clock** in `WorldGen`. Raids need both, or the "night only" rule must temporarily treat all hours as night.
3. **Stone door/wall art is not in `house_32`** (plank only). SFX for stone is ready. Use a tint / cutstone fill until Squid adds a stone set.
4. **Trader has no defend clip** (`idle`, `talk`, `shop_open`, `shop_loop` only).
5. `WORLD_CREATION.md` §3.9 still describes the old `900 / max(freq, 0.01)` bug; live `Saves` and `raids_enabled()` already hard-off at 0. This file follows live code.
6. Incoming tiles are **32 px**; live `World.TILE` is 32. Place defences in *tiles*, not pixels.
7. Suggested Foley prefix for `defence_*` is not in `data/sfx.json` yet (`raid_` → UI already is).

