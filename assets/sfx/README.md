# Riven Codex — audio pack

Dark-fantasy spell-card combat audio for Fern's Godot 4 2D beat 'em up **Riven Codex**.

The project at `/workspace/riven-codex` had no existing buses or SFX names. Names follow the briefs (snake_case). Feel follows the design docs: ceremonial dark fantasy, **T-rated** (no gore), motion comfort (no jump-scares, no screams, no sirens, no strobe). Not written as a kids' game; the docs' tone wins.

## Format and loudness

- Mono **Ogg Vorbis** (Godot 4 imports Vorbis, not Opus), 48 kHz, libvorbis quality 5
- **SFX** and **voice** (enemy / boss vocalisations): **−20 LUFS** — integrated for beds around a second or longer; **ungated K-weighted active LUFS** for short one-shots
- **Ambience**: **−24 LUFS integrated**
- True peak **at or below −3 dBTP**
- Variations `_01` / `_02` / `_03` — pick uniformly at random

## Licence

Everything here is **CC0 1.0**. Nothing legally requires an in-game credit. Courtesy line:

> Some sounds use [CC0](https://creativecommons.org/publicdomain/zero/1.0/) audio by [Kenney](https://kenney.nl). Original layers by Beans Bot for Riven Codex (CC0).

Upstream Kenney packs (all CC0): [Impact Sounds](https://kenney.nl/assets/impact-sounds), [RPG Audio](https://kenney.nl/assets/rpg-audio), [UI Audio](https://kenney.nl/assets/ui-audio), [Interface Sounds](https://kenney.nl/assets/interface-sounds), [Sci-Fi Sounds](https://kenney.nl/assets/sci-fi-sounds). See `credits.json` for per-file sources and measurements.

## Godot import — loops

The biome beds in `../ambience/` (`ashwood_loop`, `cutstone_loop`, `cutstone_surface_loop`, `menu_loop`, `menu_loop_m18`, `weather_overcast_loop`, `frost_loop`, `frost_cave_loop`) and the short sfx loops (`ice_slide`, `torch_crackle`) are **seamless loops**. Godot 4 does **not** auto-loop Ogg Vorbis. After you drop them in the project, select each `.ogg` in the FileSystem dock and in the **Import** tab set **Loop = On**, then Reimport. If you play them from code, `AudioStreamOggVorbis.loop` must be true. Do not trim or fade the files again or the loop points will click.

## Suggested Godot 4 buses

| Bus | Role |
|---|---|
| **Master** | Output |
| **SFX** | Parent for gameplay one-shots |
| **Combat** | `hit_*`, `enemy_hit`, `parry_*`, `dodge_*`, `jump_dodge`, `tell_*` |
| **Spells** | `card_cast`, `spell_*` |
| **Foley** | `card_draw`, `pickaxe_*`, `block_break`, `item_pickup`, `pack_*`, `torch_place`, `torch_pack`, `candle_place`, `candle_pack`, `backwall_*`, `footstep_ice_*`, `ice_slide`, `ice_form`, `ice_melt`, `ice_break`, `thin_ice_crack`, `torch_crackle` |
| **Voice** | `enemy_*` idle / bark / hurt / death / effort, and boss intro / stagger / death vocals |
| **Boss** | `boss_embercantor_*` (tells, downbeat, phase changes). Child of SFX; can sit a touch dryer than Spells. |
| **Ambience** | `ashwood_loop`, `cutstone_loop`, `cutstone_surface_loop`, `menu_loop`, `weather_overcast_loop`, `frost_loop`, `frost_cave_loop` — target ‑24 LUFS already, so the bus can sit near 0 dB |
| **UI** | `ui_click`, `raid_warning_horn`, `room_valid` (sibling of SFX so combat ducking does not swallow them) |

Telegraph stingers (`tell_parry`, `tell_dodge`, `tell_jump`) should stay readable over combat — do not duck them as hard as foley.

## Downbeat Cue — mapping to `BOSS_01.md`

All timings at **60 fps**. `staff_downbeat` is the parry-answer staff attack.

| Phase | Windup | Gold-bar hint | Active start | Downbeat Cue window |
|---|---|---|---|---|
| 1 Processional | 0.667 s / **40 f** | **Frame 20** of windup = **0.333 s** | Frame 40 = 0.667 s | Spell *resolve* (end of `cast_time` 0.45 s / 27 f) within **±6 f (±0.100 s)** of active start |
| 2 Glass Oratory | 0.567 s / **34 f** | **Frame 17** of windup = **0.283 s** (same 50% mark as phase 1; see note below) | Frame 34 = 0.567 s | Same ±6 f of active start |
| 3 Open Furnace | 34 f (same as phase 2) | **Frame 17** (same as phase 2) | Frame 34 | Same |

**Files and when to play them**

1. Windup start → `boss_embercantor_tell_staff_downbeat.ogg` (rising staff, diamond). One file for all phases.
2. Windup **frame 20** in phase 1, or **frame 17** in phases 2–3 → `boss_embercantor_downbeat_hint.ogg`. This is the gold conductor-bar pulse (`#ffe08a`). A soft tick, not a flinch. The doc calls it a *hint*, not a forced cue. Same file; the earlier tick is play-time only (no file change).
3. Active start → `boss_embercantor_staff_downbeat.ogg`. The attack impact: a **low, short wood-and-bell hit, not a scream** (doc sound note).
4. If the player's spell resolve falls in the ±6 f window → also play `boss_embercantor_downbeat_cue.ogg` and grant **+20 poise damage** and **+1 Charge**. Missed or unused casts keep their live base effect. This is a second, boss-side window — do not auto-succeed the card's own 0.07 s cue unless `Settings.assist_auto_cue` is on.

To land a resolve on active start in phase 1, the player must *begin* a 27 f cast around windup frame 13 (window: start of cast in frames **7–19** of the 40 f windup). The gold tick at f20 is just after that window's end, so it confirms the tempo more than it starts the press. That is how the doc is written; we did not move the tick.

**Phase 2/3 timing (README note, no file change):** play `downbeat_hint` at **windup frame 17** in phases 2–3 (34 f windup) and at **frame 20** in phase 1 (40 f windup). That keeps the hint at the same 50% mark, so the shorter P2/P3 windup is not harsher than phase 1 (17 f / 0.283 s before active, vs 20 f / 0.333 s in phase 1). The doc itself does not retarget the gold bar; this is the recommended play-time. Do not bake the earlier tick into the audio.

**furnace_exhale cone (README note, no file change):** the mid cone itself should reuse the existing `spell_fire_*` set. `boss_embercantor_tell_furnace_exhale` is only the gulp + diamond-crest telegraph; do not ship a second cone one-shot.

Phase transitions (90 f / 1.5 s): `boss_embercantor_phase_change_oratory.ogg` (1→2, shutters rise) and `boss_embercantor_phase_change_furnace.ogg` (2→3, furnace opens). Slow choir swell, not a jump-scare sting.

## Downbeat card — player spell (`CARD_BALANCE.md` §2, `SLICE_GAPS.md` §8.2)

The Embercantor unlock **Downbeat** (`tempo_slam`, arcane, ceremonial gold `#ffe08a`, 16 damage / 20 poise, cost 2) uses the *ordinary* spell cue, not the boss window:

| Event | File | When |
|---|---|---|
| Cast | `spell_downbeat_cast_*.ogg` | Card-cast start (`cast_time` 0.45 s / 27 f). A short wood-and-bell staff fall in the **player spell voice**. Spells bus. |
| Card cue | `spell_downbeat_cue_*.ogg` | The card's own cue succeeds: resolve at 0.45 s within `cue_window` ±0.07 s / ±4 f. Refunds **1 Charge**. |

**How this relates to the boss files.** `boss_embercantor_downbeat_hint` and `boss_embercantor_downbeat_cue` stay on the *boss-side* window (hint at windup f20 / f17; cue if resolve lands within ±6 f of `staff_downbeat` active start, +20 poise and +1 Charge). The player files share the `#ffe08a` gold family but are tighter, wood-forward, and have **no choir swell**, so when both cues land on one cast (which the doc allows) they read as two events, not one doubled sting. Until these shipped, Beans could reuse `spell_arcane`; do that no longer.

## Gale / wind wiring

| Card | Play |
|---|---|
| Gale Lift (`gale_lift` / `wind_launch`) | `spell_gale_cast_*` on begin, `spell_gale_lift_*` as the launch/sustain, `spell_gale_land_*` when the foe (or the player) lands |
| Slip Cut / Rift Step (`blink_behind` / `blink_through`) | `spell_gale_cast_*` or skip straight to `spell_wind_step_*` on the dash. Land puff optional. |

## Telegraph stingers

Shared language from `ENEMY_ROSTER.md`. Play at windup start (or with the silhouette / glyph), on the **Combat** bus, not ducked:

| Answer | File | Contour |
|---|---|---|
| Parry | `tell_parry_*` | Rising fifth, bright |
| Dodge | `tell_dodge_*` | Sideways mid whoosh, flat second |
| Jump | `tell_jump_*` | Falling fourth + low floor tick |

They are deliberately short (~0.2 s) and different in both pitch contour and register.

## Exposed Heart — mapping to `BOSS_01.md` §5 (phase 3)

The first time phase 3 begins, the core flares steady white-gold for **3.0 s / 180 f**. During that window only, Red Hour executes even with 0 Ignite stacks if HP is still ≤35%. After 3 s the live 2-stack rule returns. Soft HUD: "THE HEART IS OPEN" on the first fight only (tips-once, 10 s, or a single 3 s banner). The heart is a single steady core, not a strobing light; it holds white-gold, then eases back.

| Event | File | When to play |
|---|---|---|
| Reveal | `boss_embercantor_heart_reveal.ogg` | As the core flares white-gold at the start of the 3 s window (after or overlapping the tail of `phase_change_furnace`) |
| Banner | `boss_embercantor_heart_banner.ogg` | When the "THE HEART IS OPEN" HUD line appears (first fight only) |
| Vulnerable window | `boss_embercantor_heart_window.ogg` | 3.0 s steady hold under the window. Not a flicker, not a loop. Duck or cut when close fires |
| Hit-on-heart | `boss_embercantor_heart_hit.ogg` | When a hit or Red Hour execute lands on the open heart during the window |
| Closing | `boss_embercantor_heart_close.ogg` | At 3.0 s, as the core eases back to its steady ember and the 2-stack rule returns |

## House raids — mapping to `WORLD_CREATION.md` §3.9, `CHARACTER_CREATOR.md` §6.2, `BIOMES_WORLDGEN.md` §4

Always a **10 s readable warning** (banner + a distant bell, no camera shake, no red full-screen flash). Raiders are reskins of slice enemies (Pitchurn and Cinderhide). Standard = night-time telegraphed; Hard = more frequent / tougher; Relentless = can strike in weather and **can break doors**. The starter house is **plank** (tile 10, flammable, hardness 0.35), door facing east. Docs list no other house-wall material.

| Event | File | Notes |
|---|---|---|
| Warning start | `raid_warning_banner.ogg` + `raid_approach.ogg` (and/or the existing `raid_warning_horn.ogg`) | `raid_approach` is a 10 s distant-to-near one-shot that opens with a distant bell — the docs do not ask for an approach loop |
| Door break (starter house) | `raid_door_break_plank_*.ogg` | Relentless (and any door breach). Plank starter door |
| Wall break (starter house) | `raid_wall_break_plank_*.ogg` | Same plank as the door, heavier debris |
| Door break (upgrade) | `raid_door_break_stone_*.ogg` | Later house-upgrade / cutstone door |
| Wall break (upgrade) | `raid_wall_break_stone_*.ogg` | Later house-upgrade / cutstone wall, heavier debris |
| Raid end (held) | `raid_end.ogg` | Kind relief / victory when the house is held |
| Raid lost | `raid_lost.ogg` | Sombre, not harsh, when the house core or chest is looted. No siren, no jump-scare. Design docs still have no written raid-lost state; this file is per the pack 4 brief |

House-defence pieces (spike trap, ward totem, barricade) are in **House defences** below. Defence rules land in `HOUSE_RAIDS.md` using those event names.

## Later six enemies — `ENEMY_ROSTER.md` (post-slice)

Same structure as pack 2 (idle ×2, bark, hurt ×2, death, effort, windup and impact per attack). Choir-Iron also has `enemy_choiriron_shell_shed_01` for the documented first-stagger plate shed.

| Enemy | Attack | Answer | Windup | Source |
|---|---|---|---|---|
| Sootveil Cinderling (`sootveil`) | mid nip, 7 dmg | Dodge or parry | **0.40 s / 24 f** | specified. No low attack |
| Rime-Bit Fox (`rimefox`) | mid bite, 12 dmg | Parry | 0.50 s / 30 f | **proposed** (docs omit frames) |
| Rime-Bit Fox | low frost ribbon, 9 dmg, leaves a 2 s ice patch | Jump | 0.55 s / 33 f | **proposed** |
| Sulfur Bellwether (`bellwether`) | mid bell-pulse, 8 dmg, nearby +0.15 speed / 4 s | Dodge | 0.55 s / 33 f (bell tilts) | **proposed**. Impact is a low, short chime — no pain-tone siren. Pack 4 shortened `enemy_bellwether_bell_pulse_impact_01` in place to **~0.60 s** with a natural fade (it had been ~1.55 s on the Kenney bell tail) |
| Gleamscar Serpent (`gleamscar`) | mid lash, 18 dmg | Dodge, or parry if you wait | **0.50 s / 30 f** + 50% **0.40 s / 24 f** hold | specified. Windup file is 0.90 s; cut at 0.50 s if the hold does not roll |
| Gleamscar Serpent | low coil, 12 dmg | Jump | 0.60 s / 36 f | **proposed** |
| Lantern-Angler (`lanternangler`) | mid grab, 20 dmg | Parry or dodge | **0.667 s / 40 f** | specified |
| Lantern-Angler | low tail sweep, 10 dmg | Jump | 0.60 s / 36 f | **proposed** |
| Choir-Iron Automata (`choiriron`) | slam, 24 dmg | Parry | 0.80 s / 48 f | **proposed** (brute, Keywarden-like) |
| Choir-Iron Automata | low piston rake, 14 dmg | Jump | 0.60 s / 36 f | **proposed** |
| Choir-Iron Automata | mid bolt volley, 12 dmg | Dodge | 0.55 s / 33 f | **proposed**. Ceremonial iron-and-glass, not a sci-fi laser |

## House defences — pack 4 (Squid art states)

The design docs originally did not specify trap or barricade types; pack 4 followed Chaz’s brief and Squid’s three art states (**intact**, **damaged**, **broken**). Naming: `defence_<piece>_<event>_01.ogg`. **Defence rules now land in `HOUSE_RAIDS.md` using these event names** (arm, trigger, hit_damaged, break — barricade has no trigger).

| Piece | Arm | Trigger / fire | Damaged hit | Break |
|---|---|---|---|---|
| Spike trap | `defence_spike_trap_arm_01` — frame sets, mechanism latches | `defence_spike_trap_trigger_01` — spikes deploy (readable, not a jump-scare) | `defence_spike_trap_hit_damaged_01` | `defence_spike_trap_break_01` |
| Ward totem | `defence_ward_totem_arm_01` — gold ward lights on a ceremonial stone pillar | `defence_ward_totem_trigger_01` — short protective pulse (not a siren) | `defence_ward_totem_hit_damaged_01` | `defence_ward_totem_break_01` |
| Barricade | `defence_barricade_arm_01` — posts planted, plank brace | none (passive block, starter-house plank language) | `defence_barricade_hit_damaged_01` | `defence_barricade_break_01` |

Play **arm** when the piece is placed or re-armed, **trigger** when it fires, **hit_damaged** on a blow that leaves the damaged art state, and **break** when it goes to the broken art state.

## Menu loop

`ambience/menu_loop.ogg` is a calm 60 s seamless bed for the title and character-creator screens (dark fantasy, gentle, no raid urgency). **Use this file at −24 LUFS as the default.** Chaz confirmed the −24 copy is the one to play.

`ambience/menu_loop_m18.ogg` is the same loop at music level (about −18.7 LUFS, true-peak capped). It is the **alternate, not the default** — only use it if a later pass explicitly wants the menu to feel like score. Set **Loop = On** on whichever file you play, then Reimport.

## Shop, bench, and packing — `SLICE_GAPS.md` §2, §6, §7, §8.2

| File | When |
|---|---|
| `shop_open` | Interact with the Ashpack Peddler at the stall. Soft panel open, not a cash register. |
| `shop_buy` / `shop_sell` | On a successful buy or sell. Buy is a rising confirm; sell is a falling, darker confirm. Leave the panel open. `ui_click` is still fine for tab / row navigation. |
| `shop_close` | X, cancel, interact, or tap outside. |
| `craft_succeed` | A recipe is paid at the bench. Short wood knock. Foley bus. |
| `craft_fail` | Recipe cannot be paid (mats, cap, or already-known page). Muted deny, gentle, not a buzzer. Foley bus. |
| `pack_up` / `pack_place` | Default **wood** pair. Play `pack_up` when the 0.8 s hold-interact completes; `pack_place` when the piece is set down. |
| `pack_up_stone` / `pack_place_stone` | Same events for cutstone / stone-upgrade pieces. |

## Ashpack Peddler — `SLICE_GAPS.md` §4

| File | When |
|---|---|
| `trader_bolt` | Soft glass tick, colour `#cfe8ff`, 6 damage, every 4.0 s, 8-tile range. |
| `trader_hurt` | Cloth-and-wood flinch when a raider rectangle overlaps them. Soft voice, no scream. Voice bus, −20 LUFS. |
| `trader_downed` | Kneel at 0 HP. They **cannot die** — no death rattle, no scream. Stop bolting; stand up in 2.0 s when the raid ends. |

The player cannot hit the trader. Raiders never retarget them.

## Clock and Relentless weather — `SLICE_GAPS.md` §3, §5, §8.2

`clock_dusk.ogg` is one soft, distant bell at the start of the 60 s dusk lerp (`clock_s` 660). Play it **once**. Never a siren, never a repeated chime, never on a 1-second tick, never automatically at dawn. The 60 s colour lerp is still the source of truth.

`ambience/weather_overcast_loop.ogg` is the Relentless-only overcast (and ash-haze) bed: 60 s, seamless, −24 LUFS, no thunder, no rain sting, no sudden swell, no rhythmic pulse. It can stay on when `Settings.reduce_motion` is on (hide motes; keep the 20 s colour lerp). Sit it under the biome loop and duck a few dB if the sum feels loud — the doc allows “−24 or lower under the biome loop.” Clear weather adds no extra audio. Set **Loop = On**, then Reimport.

## Cutstone ambience note

`BIOMES_WORLDGEN.md` §2.2 describes Cutstone as **terraced ruined streets / a fallen city, not a cave biome**. Two loops ship:

- `cutstone_loop.ogg` — the pack 2 **masonry-hall / cave-ruin** bed (rumble, drips, echoes, rare far stone ticks, a quiet nave drone) for blob caverns and ruin halls.
- `cutstone_surface_loop.ogg` — a **drier fallen-city-at-dusk** surface bed: terraced ruined streets, dry dusk wind, sparse masonry ticks, a rare far bell-tower, quiet gold-lock air, no cave drips.

## Lights, back walls, housing inspect, and Frost — `ARCHITECTURE.md`

Live `data/sfx.json` does not yet list these events. Prefix buses already include pack / craft / shop / trader / weather / clock. Map the new files as below and set **Loop = On**, then Reimport, on every loop.

### Lights

Torch recipe is 1 wood + 1 ember_ore → 3, hand-crafted. Floor placement is the 1×2 `torch_ground`; a back wall or a cell beside a wall is `torch_wall`. Candle recipe is 1 cutstone + 1 ember_ore → 1 at the bench, set on a floor or on a furniture top (bed / bench / chest). Every light is a static PointLight2D, never animated.

| File | When |
|---|---|
| `torch_place` | A torch is set down. Wood-and-ember tap. Foley bus. |
| `torch_pack` | A placed torch is packed (0.8 s hold-interact). Soft pick-up, wood and a short ember snuff. Pairs with `torch_place`. Level-matched to `pack_up` (active −21.2). Foley bus. Play at pack complete, not during the hold. |
| `candle_place` | A candle is set down. Softer and smaller than the torch (a muted stone/wax tick and a hint of ember). Foley bus. About 2 dB under −20 on purpose. |
| `candle_pack` | A placed candle is packed (0.8 s hold-interact). Soft pick-up, smaller wax-and-stone character with a hint of ember. Pairs with `candle_place`. Level-matched to `pack_up` (active −21.2) even though candle_place sits a little under torch_place. Foley bus. Play at pack complete, not during the hold. |
| `torch_crackle` | **Optional** very quiet seamless ember bed. Play **only** when Comfort / Settings “Flame flicker” (`Settings.light_flicker`) is on. That toggle is default **off** and only swaps a 1 px lean every 0.7 s; light energy never changes. This loop must **not** pulse on that 0.7 s. Mute it when flicker is off. Targeted well under −20 (about −28 LUFS). Foley or a quiet SFX bus. **Loop = On**, then Reimport. |

### Back walls

Back walls are their own non-colliding layer (`World.back_walls`), not in the tile diff, saved as `back_walls`. Wood (`backwall_wood`) and stone (`backwall_stone`). Place with R / PUT; hold F / DIG on a cell with no block takes it down (item back). Never change solids, built, or raid paths.

These files are **about 5 dB under their matching front-wall place / remove counterparts**, not under the louder raid wall-break stingers. Front-wall references: `pack_place` active −20.0 / `pack_place_stone` −20.3; `pack_up` −21.2 / `pack_up_stone` −22.3. Raid wall breaks (`raid_wall_break_plank_*`, `raid_wall_break_stone_*`) sit near −20 integrated and stay combat events. Place files target about **−25 LUFS**; remove files target about **−26.5** (wood) and **−27.3** (stone) so they stay ~5 dB under `pack_up` / `pack_up_stone`.

| File | When |
|---|---|
| `backwall_place_wood` / `backwall_place_stone` | A wood or stone back wall is put up. Quiet panel / masonry set. Foley bus. |
| `backwall_remove_wood` / `backwall_remove_stone` | A wood or stone back wall is taken down (item returns). Quiet lift, not a break. Foley bus. |

### Housing inspect

A room is valid when it is enclosed, 12–150 air tiles, has a 3-wide floor with 2 tiles of headroom, a door, a light inside, and full back-wall coverage. Inspect (I, the bench, or pause “Check room”) queues a valid room and shows one steady HUD line, “Valid room” or “Missing: door / light / …”, re-checked every 0.5 s while the player stays inside.

| File | When |
|---|---|
| `room_valid` | A **very soft single tone** when inspect first finds a valid room. Not a chime fanfare, not a chord, not a sting. Play **once** when the result first becomes “Valid room” — do **not** retrigger on the 0.5 s re-check. UI bus. Targeted at −24 LUFS so it stays quieter than a UI click. |

No `room_invalid` file ships in this pack. The missing-list HUD line is enough.

### Frost and ice

Frost is a live biome (`Biome.FROST`, HUD “Frost reach”). Pond ice is ICE; friction 0.15 from `blocks.json`. Surface ice patches and frozen cave pools; some are partly frozen (thin ice).

| File | When |
|---|---|
| `ambience/frost_loop` | Calm Frost-reach bed: a 60 s seamless **wind hush**, no howl, no pulse, no thunder, no storm, no sudden swell. −24 LUFS. Sit under or in place of the Ashwood bed on Frost columns. **Loop = On**, then Reimport. |
| `ambience/frost_cave_loop` | Frost **cave** bed: a 60 s seamless sparse cave drip over a cold hush. No pulse, no regular drip rhythm (gaps are irregular, including across the loop seam). −24 LUFS. Spectrum is complementary to `frost_loop` — low enclosure and sparse mid-high drips, scooped in the 200 Hz–2 kHz wind band — so it does not mask the surface hush. On entering a Frost cave, **crossfade** with `frost_loop` (cave in, surface out); reverse on exit. **Loop = On**, then Reimport. |
| `footstep_ice_01` … `footstep_ice_04` | Player steps on ICE. Pick uniformly at random. Foley bus. |
| `ice_slide` | Quiet seamless loop while the player slides on ICE. Soft hiss, no howl, no pulse. Lives in `sfx/` (Foley), targeted at −24 LUFS so it sits under the footsteps. Start on slide, fade out when traction returns. **Loop = On**, then Reimport. |
| `thin_ice_crack` | Soft frozen-pond crack when stepping onto thin / partly frozen pond ice. Not a full break, not a jump-scare, not a splash. Play once on first step onto a thin-ice cell. Foley bus. |
| `ice_form` | Rime Wall places its ice tiles (`Spells._ice_wall`). A soft crystallize of the wall rising — **no sparkle shimmer**. The card's own `spell_frost` cast still plays; this sits under it (authored around −22 LUFS). Foley bus. |
| `ice_melt` | Temporary ICE expires (`World._process`, one cue per batch). A gentle drip and hiss. Plays both when the vertical wall collapses into its ledge (~1.6 s) and when that ledge finally melts (12 s, or 20 s on cue). Soft, not a fail sting. Foley bus. |
| `ice_break` | The player mines an ICE tile (Rime Wall or pond ice). A crisp shatter, not harsh, and distinct from `thin_ice_crack`. Fallback was `block_break`. Authored at −20 LUFS; do not expect the +3.5 dB that `block_break` has in sfx.json. Foley bus. |

## File tables

### Combat and UI (pack 1)

| File | What it is | I (LUFS) | max M | active | TP (dBTP) | Dur | Sources |
|---|---|---:|---:|---:|---:|---:|---|
| `hit_light_01.ogg` | Player light melee hit (3-hit string). | -24.80 | -22.00 | -22.30 | -3.20 | 0.43s | [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactPunch_medium_000.ogg` (CC0 1.0); [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactSoft_medium_002.ogg` (CC0 1.0); [RPG Audio (Kenney)](https://kenney.nl/assets/rpg-audio) `cloth1.ogg` (CC0 1.0); Light thump, stick click, short whoosh (original, CC0) |
| `hit_light_02.ogg` | Player light melee hit (3-hit string). | -24.60 | -21.70 | -20.14 | -4.80 | 0.28s | [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactPunch_medium_001.ogg` (CC0 1.0); [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactSoft_medium_003.ogg` (CC0 1.0); [RPG Audio (Kenney)](https://kenney.nl/assets/rpg-audio) `cloth2.ogg` (CC0 1.0); Light thump, stick click, short whoosh (original, CC0) |
| `hit_light_03.ogg` | Player light melee hit (3-hit string). | -24.40 | -21.60 | -20.84 | -3.30 | 0.34s | [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactPunch_medium_002.ogg` (CC0 1.0); [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactSoft_medium_004.ogg` (CC0 1.0); [RPG Audio (Kenney)](https://kenney.nl/assets/rpg-audio) `cloth3.ogg` (CC0 1.0); Light thump, stick click, short whoosh (original, CC0) |
| `hit_heavy_01.ogg` | Player heavy melee hit. | -21.80 | -18.50 | -20.25 | -4.20 | 0.58s | [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactPunch_heavy_000.ogg` (CC0 1.0); [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactSoft_heavy_001.ogg` (CC0 1.0); [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactPlank_medium_003.ogg` (CC0 1.0); Deep dropping thump, sub, transient, swing whoosh, soft clip (original, CC0) |
| `hit_heavy_02.ogg` | Player heavy melee hit. | -22.30 | -18.40 | -20.06 | -3.60 | 0.59s | [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactPunch_heavy_001.ogg` (CC0 1.0); [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactSoft_heavy_002.ogg` (CC0 1.0); [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactPlank_medium_004.ogg` (CC0 1.0); Deep dropping thump, sub, transient, swing whoosh, soft clip (original, CC0) |
| `hit_heavy_03.ogg` | Player heavy melee hit. | -22.10 | -18.10 | -20.03 | -3.40 | 0.62s | [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactPunch_heavy_002.ogg` (CC0 1.0); [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactSoft_heavy_003.ogg` (CC0 1.0); [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactPlank_medium_000.ogg` (CC0 1.0); Deep dropping thump, sub, transient, swing whoosh, soft clip (original, CC0) |
| `enemy_hit_01.ogg` | Enemy connecting a hit on the player. | -22.80 | -22.80 | -20.62 | -3.10 | 0.24s | [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactPunch_medium_003.ogg` (CC0 1.0); [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactSoft_medium_001.ogg` (CC0 1.0); Mid-band wet thwack, smaller thump, short smack (not gory) (original, CC0) |
| `enemy_hit_02.ogg` | Enemy connecting a hit on the player. | -21.80 | -21.80 | -20.11 | -3.00 | 0.27s | [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactPunch_medium_004.ogg` (CC0 1.0); [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactSoft_medium_002.ogg` (CC0 1.0); Mid-band wet thwack, smaller thump, short smack (not gory) (original, CC0) |
| `enemy_hit_03.ogg` | Enemy connecting a hit on the player. | -24.30 | -24.30 | -21.71 | -3.00 | 0.22s | [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactPunch_medium_000.ogg` (CC0 1.0); [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactSoft_medium_003.ogg` (CC0 1.0); Mid-band wet thwack, smaller thump, short smack (not gory) (original, CC0) |
| `parry_success_01.ogg` | Successful parry: crisp metallic ring plus sparkle. | -21.60 | -17.50 | -20.02 | -5.90 | 0.72s | [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactMetal_medium_000.ogg` (CC0 1.0); [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactMetal_light_002.ogg` (CC0 1.0); [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactBell_heavy_001.ogg` (CC0 1.0); [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactGlass_light_000.ogg` (CC0 1.0); Modal metallic ring + high sparkle grains (original, CC0) |
| `parry_success_02.ogg` | Successful parry: crisp metallic ring plus sparkle. | -21.60 | -17.60 | -20.04 | -3.90 | 0.72s | [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactMetal_medium_001.ogg` (CC0 1.0); [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactMetal_light_003.ogg` (CC0 1.0); [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactBell_heavy_002.ogg` (CC0 1.0); [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactGlass_light_001.ogg` (CC0 1.0); Modal metallic ring + high sparkle grains (original, CC0) |
| `parry_fail_01.ogg` | Mistimed parry: dull, short clunk — not harsh. | -25.30 | -25.30 | -21.78 | -3.10 | 0.18s | [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactSoft_medium_000.ogg` (CC0 1.0); [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactMetal_light_004.ogg` (CC0 1.0); [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactTin_medium_002.ogg` (CC0 1.0); Dull short thump and muted air miss (original, CC0) |
| `parry_fail_02.ogg` | Mistimed parry: dull, short clunk — not harsh. | -24.00 | -24.00 | -21.51 | -3.00 | 0.23s | [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactSoft_medium_001.ogg` (CC0 1.0); [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactMetal_light_000.ogg` (CC0 1.0); [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactTin_medium_003.ogg` (CC0 1.0); Dull short thump and muted air miss (original, CC0) |
| `dodge_whoosh_01.ogg` | Ground dodge air whoosh with cloth rustle. | -21.00 | -18.30 | -20.00 | -5.20 | 0.58s | [RPG Audio (Kenney)](https://kenney.nl/assets/rpg-audio) `cloth1.ogg` (CC0 1.0); [RPG Audio (Kenney)](https://kenney.nl/assets/rpg-audio) `clothBelt.ogg` (CC0 1.0); Two-band air whoosh + quiet body thud (original, CC0) |
| `dodge_whoosh_02.ogg` | Ground dodge air whoosh with cloth rustle. | -21.70 | -19.80 | -20.23 | -7.10 | 0.44s | [RPG Audio (Kenney)](https://kenney.nl/assets/rpg-audio) `cloth2.ogg` (CC0 1.0); [RPG Audio (Kenney)](https://kenney.nl/assets/rpg-audio) `clothBelt2.ogg` (CC0 1.0); Two-band air whoosh + quiet body thud (original, CC0) |
| `dodge_whoosh_03.ogg` | Ground dodge air whoosh with cloth rustle. | -21.70 | -18.80 | -20.30 | -5.40 | 0.58s | [RPG Audio (Kenney)](https://kenney.nl/assets/rpg-audio) `cloth3.ogg` (CC0 1.0); [RPG Audio (Kenney)](https://kenney.nl/assets/rpg-audio) `clothBelt.ogg` (CC0 1.0); Two-band air whoosh + quiet body thud (original, CC0) |
| `jump_dodge_01.ogg` | Air / jump-dodge: brighter whoosh with a short lift. | -22.20 | -19.80 | -20.21 | -6.70 | 0.44s | [RPG Audio (Kenney)](https://kenney.nl/assets/rpg-audio) `cloth2.ogg` (CC0 1.0); [RPG Audio (Kenney)](https://kenney.nl/assets/rpg-audio) `clothBelt2.ogg` (CC0 1.0); Higher whoosh, rising lift tone, soft hop thump (original, CC0) |
| `jump_dodge_02.ogg` | Air / jump-dodge: brighter whoosh with a short lift. | -21.20 | -18.80 | -20.28 | -4.20 | 0.57s | [RPG Audio (Kenney)](https://kenney.nl/assets/rpg-audio) `cloth4.ogg` (CC0 1.0); [RPG Audio (Kenney)](https://kenney.nl/assets/rpg-audio) `clothBelt.ogg` (CC0 1.0); Higher whoosh, rising lift tone, soft hop thump (original, CC0) |
| `card_draw_01.ogg` | Drawing a spell card: paper / book flick (var 3 has a quiet arcane tick). | -25.20 | -21.20 | -21.88 | -3.20 | 0.63s | [RPG Audio (Kenney)](https://kenney.nl/assets/rpg-audio) `bookFlip1.ogg` (CC0 1.0); [RPG Audio (Kenney)](https://kenney.nl/assets/rpg-audio) `handleSmallLeather.ogg` (CC0 1.0); Paper flick (filtered noise) (original, CC0) |
| `card_draw_02.ogg` | Drawing a spell card: paper / book flick (var 3 has a quiet arcane tick). | -24.90 | -20.90 | -20.21 | -3.10 | 0.35s | [RPG Audio (Kenney)](https://kenney.nl/assets/rpg-audio) `bookFlip2.ogg` (CC0 1.0); [RPG Audio (Kenney)](https://kenney.nl/assets/rpg-audio) `handleSmallLeather2.ogg` (CC0 1.0); Paper flick (filtered noise) (original, CC0) |
| `card_draw_03.ogg` | Drawing a spell card: paper / book flick (var 3 has a quiet arcane tick). | -24.20 | -21.70 | -19.95 | -5.70 | 0.27s | [RPG Audio (Kenney)](https://kenney.nl/assets/rpg-audio) `bookFlip3.ogg` (CC0 1.0); [RPG Audio (Kenney)](https://kenney.nl/assets/rpg-audio) `dropLeather.ogg` (CC0 1.0); Paper flick + quiet arcane tick (var 3) (original, CC0) |
| `card_cast_01.ogg` | Playing a spell card: paper snap plus a generic magical ignition. | -22.40 | -20.00 | -20.00 | -7.30 | 0.40s | [RPG Audio (Kenney)](https://kenney.nl/assets/rpg-audio) `bookFlip2.ogg` (CC0 1.0); [RPG Audio (Kenney)](https://kenney.nl/assets/rpg-audio) `bookOpen.ogg` (CC0 1.0); Ignition whoosh, low pulse, sparkle, soft triad chime (original, CC0) |
| `card_cast_02.ogg` | Playing a spell card: paper snap plus a generic magical ignition. | -21.90 | -19.00 | -20.44 | -3.10 | 0.55s | [RPG Audio (Kenney)](https://kenney.nl/assets/rpg-audio) `bookFlip1.ogg` (CC0 1.0); [RPG Audio (Kenney)](https://kenney.nl/assets/rpg-audio) `bookOpen.ogg` (CC0 1.0); Ignition whoosh, low pulse, sparkle, soft triad chime (original, CC0) |
| `spell_fire_01.ogg` | Fire spell (Cinder Snap / Flare / Red Hour): ignition, roar, crackle. | -19.90 | -16.20 | -20.76 | -3.90 | 1.45s | [Sci-Fi Sounds (Kenney)](https://kenney.nl/assets/sci-fi-sounds) `explosionCrunch_001.ogg` (CC0 1.0); Ignition whoosh, bandpassed roar, crackle, ember hiss, low boom (original, CC0) |
| `spell_fire_02.ogg` | Fire spell (Cinder Snap / Flare / Red Hour): ignition, roar, crackle. | -20.00 | -18.80 | -21.16 | -5.60 | 1.31s | [Sci-Fi Sounds (Kenney)](https://kenney.nl/assets/sci-fi-sounds) `explosionCrunch_002.ogg` (CC0 1.0); Ignition whoosh, bandpassed roar, crackle, ember hiss, low boom (original, CC0) |
| `spell_arcane_01.ogg` | Arcane spell: mystical chord and shimmer (not a sci-fi laser). | -20.90 | -16.90 | -19.99 | -3.40 | 0.87s | [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactGlass_light_000.ogg` (CC0 1.0); Rising swell, detuned mystical chord, shimmer bed, sparkle, soft body (original, CC0) |
| `spell_arcane_02.ogg` | Arcane spell: mystical chord and shimmer (not a sci-fi laser). | -20.90 | -16.80 | -19.99 | -3.50 | 0.87s | [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactGlass_light_001.ogg` (CC0 1.0); Rising swell, detuned mystical chord, shimmer bed, sparkle, soft body (original, CC0) |
| `spell_frost_01.ogg` | Frost spell (Rime Wall): crystals, ice crack, cold air, freeze lock-in. | -21.00 | -17.40 | -20.05 | -5.90 | 0.76s | [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactGlass_light_000.ogg` (CC0 1.0); [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactGlass_medium_002.ogg` (CC0 1.0); Cold air hiss, crystalline modal cluster, falling whistle, freeze thud, sparkle (original, CC0) |
| `spell_frost_02.ogg` | Frost spell (Rime Wall): crystals, ice crack, cold air, freeze lock-in. | -21.10 | -17.40 | -20.05 | -5.30 | 0.76s | [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactGlass_light_001.ogg` (CC0 1.0); [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactGlass_medium_003.ogg` (CC0 1.0); Cold air hiss, crystalline modal cluster, falling whistle, freeze thud, sparkle (original, CC0) |
| `spell_shadow_01.ogg` | Shadow spell: low void pulse, muted swell, swallow. | -20.20 | -17.40 | -19.93 | -4.70 | 0.77s | [RPG Audio (Kenney)](https://kenney.nl/assets/rpg-audio) `cloth3.ogg` (CC0 1.0); Reverse-like dark swell, void pulse, muffled body, downward swallow (original, CC0) |
| `spell_shadow_02.ogg` | Shadow spell: low void pulse, muted swell, swallow. | -20.40 | -17.40 | -19.94 | -4.10 | 0.76s | [RPG Audio (Kenney)](https://kenney.nl/assets/rpg-audio) `cloth1.ogg` (CC0 1.0); Reverse-like dark swell, void pulse, muffled body, downward swallow (original, CC0) |
| `pickaxe_dirt_01.ogg` | Pickaxe striking dirt / ash soil. | -25.60 | -20.30 | -22.36 | -3.40 | 0.65s | [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactMining_000.ogg` (CC0 1.0); [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `footstep_grass_002.ogg` (CC0 1.0); [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactSoft_medium_001.ogg` (CC0 1.0); Soil grit burst and dull dirt thump (original, CC0) |
| `pickaxe_dirt_02.ogg` | Pickaxe striking dirt / ash soil. | -30.40 | -24.90 | -26.76 | -3.30 | 0.62s | [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactMining_001.ogg` (CC0 1.0); [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `footstep_grass_003.ogg` (CC0 1.0); [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactSoft_medium_002.ogg` (CC0 1.0); Soil grit burst and dull dirt thump (original, CC0) |
| `pickaxe_dirt_03.ogg` | Pickaxe striking dirt / ash soil. | -25.80 | -25.80 | -26.87 | -3.20 | 0.52s | [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactMining_002.ogg` (CC0 1.0); [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `footstep_grass_004.ogg` (CC0 1.0); [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactSoft_medium_003.ogg` (CC0 1.0); Soil grit burst and dull dirt thump (original, CC0) |
| `pickaxe_stone_01.ogg` | Pickaxe striking stone / cutstone / ore. | -28.60 | -25.70 | -26.31 | -4.40 | 0.46s | [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactMining_002.ogg` (CC0 1.0); [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactMetal_light_000.ogg` (CC0 1.0); [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactPlate_light_001.ogg` (CC0 1.0); Sharp tick, bright grit, short chip ring (original, CC0) |
| `pickaxe_stone_02.ogg` | Pickaxe striking stone / cutstone / ore. | -27.00 | -24.10 | -25.17 | -3.20 | 0.51s | [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactMining_003.ogg` (CC0 1.0); [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactMetal_light_001.ogg` (CC0 1.0); [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactPlate_light_002.ogg` (CC0 1.0); Sharp tick, bright grit, short chip ring (original, CC0) |
| `pickaxe_stone_03.ogg` | Pickaxe striking stone / cutstone / ore. | -26.10 | -23.30 | -24.39 | -3.20 | 0.52s | [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactMining_004.ogg` (CC0 1.0); [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactMetal_light_002.ogg` (CC0 1.0); [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactPlate_light_003.ogg` (CC0 1.0); Sharp tick, bright grit, short chip ring (original, CC0) |
| `block_break_01.ogg` | Block breaks and collapses into debris. | -26.80 | -21.80 | -24.88 | -3.00 | 0.87s | [Sci-Fi Sounds (Kenney)](https://kenney.nl/assets/sci-fi-sounds) `explosionCrunch_000.ogg` (CC0 1.0); [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactWood_heavy_000.ogg` (CC0 1.0); [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactMining_004.ogg` (CC0 1.0); [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactSoft_heavy_000.ogg` (CC0 1.0); [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactWood_light_000.ogg` (CC0 1.0); [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactWood_light_002.ogg` (CC0 1.0); [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactWood_light_004.ogg` (CC0 1.0); Collapse thump, grit, falling-air whoosh, delayed debris (original, CC0) |
| `block_break_02.ogg` | Block breaks and collapses into debris. | -27.00 | -22.60 | -26.11 | -3.20 | 1.41s | [Sci-Fi Sounds (Kenney)](https://kenney.nl/assets/sci-fi-sounds) `explosionCrunch_001.ogg` (CC0 1.0); [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactWood_heavy_001.ogg` (CC0 1.0); [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactMining_000.ogg` (CC0 1.0); [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactSoft_heavy_001.ogg` (CC0 1.0); [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactWood_light_001.ogg` (CC0 1.0); [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactWood_light_003.ogg` (CC0 1.0); [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactWood_light_000.ogg` (CC0 1.0); Collapse thump, grit, falling-air whoosh, delayed debris (original, CC0) |
| `item_pickup_01.ogg` | Picking up a dropped item: short rewarding chime. | -23.10 | -19.00 | -19.96 | -5.00 | 0.50s | [RPG Audio (Kenney)](https://kenney.nl/assets/rpg-audio) `handleCoins.ogg` (CC0 1.0); [RPG Audio (Kenney)](https://kenney.nl/assets/rpg-audio) `metalClick.ogg` (CC0 1.0); [Interface Sounds (Kenney)](https://kenney.nl/assets/interface-sounds) `pluck_001.ogg` (CC0 1.0); Soft two-note chime, quiet lower confirmation, tiny sparkle (original, CC0) |
| `item_pickup_02.ogg` | Picking up a dropped item: short rewarding chime. | -23.00 | -19.10 | -20.01 | -6.30 | 0.50s | [RPG Audio (Kenney)](https://kenney.nl/assets/rpg-audio) `handleCoins2.ogg` (CC0 1.0); [RPG Audio (Kenney)](https://kenney.nl/assets/rpg-audio) `metalClick.ogg` (CC0 1.0); [Interface Sounds (Kenney)](https://kenney.nl/assets/interface-sounds) `pluck_002.ogg` (CC0 1.0); Soft two-note chime, quiet lower confirmation, tiny sparkle (original, CC0) |
| `ui_click_01.ogg` | HUD / menu click, slightly darkened for the fantasy UI. | -29.80 | -29.80 | -20.92 | -3.50 | 0.05s | [Interface Sounds (Kenney)](https://kenney.nl/assets/interface-sounds) `click_002.ogg` (CC0 1.0); [UI Audio (Kenney)](https://kenney.nl/assets/ui-audio) `click1.ogg` (CC0 1.0); Quiet low thock so the click sits in a dark HUD (original, CC0) |
| `ui_click_02.ogg` | HUD / menu click, slightly darkened for the fantasy UI. | -28.60 | -28.60 | -21.41 | -3.00 | 0.08s | [Interface Sounds (Kenney)](https://kenney.nl/assets/interface-sounds) `click_003.ogg` (CC0 1.0); [UI Audio (Kenney)](https://kenney.nl/assets/ui-audio) `click2.ogg` (CC0 1.0); Quiet low thock so the click sits in a dark HUD (original, CC0) |
| `ui_click_03.ogg` | HUD / menu click, slightly darkened for the fantasy UI. | -28.50 | -28.50 | -20.92 | -3.10 | 0.07s | [Interface Sounds (Kenney)](https://kenney.nl/assets/interface-sounds) `tick_001.ogg` (CC0 1.0); [UI Audio (Kenney)](https://kenney.nl/assets/ui-audio) `click3.ogg` (CC0 1.0); Quiet low thock so the click sits in a dark HUD (original, CC0) |

### Gale / wind spells

| File | What it is | I (LUFS) | max M | active | TP (dBTP) | Dur | Sources |
|---|---|---:|---:|---:|---:|---:|---|
| `spell_gale_cast_01.ogg` | Gale / wind spell cast: air ignition and a rising lift hint (Gale Lift, wind-step cards). | -22.30 | -20.10 | -20.12 | -7.20 | 0.40s | [RPG Audio (Kenney)](https://kenney.nl/assets/rpg-audio) `cloth1.ogg` (CC0 1.0); Air whooshes, rising tone, light sparkle (original, CC0) |
| `spell_gale_cast_02.ogg` | Gale / wind spell cast: air ignition and a rising lift hint (Gale Lift, wind-step cards). | -23.00 | -20.70 | -20.15 | -7.40 | 0.36s | [RPG Audio (Kenney)](https://kenney.nl/assets/rpg-audio) `cloth3.ogg` (CC0 1.0); Air whooshes, rising tone, light sparkle (original, CC0) |
| `spell_gale_lift_01.ogg` | Gale Lift sustain: rising whoosh that holds while the target is launched (juggle, not a killer). | -20.10 | -18.20 | -20.50 | -7.70 | 1.30s | [RPG Audio (Kenney)](https://kenney.nl/assets/rpg-audio) `clothBelt.ogg` (CC0 1.0); Long rising whoosh, air bed, lift tone (original, CC0) |
| `spell_gale_lift_02.ogg` | Gale Lift sustain: rising whoosh that holds while the target is launched (juggle, not a killer). | -20.10 | -18.30 | -20.49 | -6.60 | 1.30s | [RPG Audio (Kenney)](https://kenney.nl/assets/rpg-audio) `clothBelt2.ogg` (CC0 1.0); Long rising whoosh, air bed, lift tone (original, CC0) |
| `spell_wind_step_01.ogg` | Wind-step dash (Slip Cut / Rift Step): short sharp air cut, tighter than a dodge whoosh. | -23.90 | -22.30 | -19.92 | -3.60 | 0.23s | [RPG Audio (Kenney)](https://kenney.nl/assets/rpg-audio) `cloth2.ogg` (CC0 1.0); Sharp whoosh cut and high tick (original, CC0) |
| `spell_wind_step_02.ogg` | Wind-step dash (Slip Cut / Rift Step): short sharp air cut, tighter than a dodge whoosh. | -24.70 | -23.20 | -20.76 | -3.80 | 0.23s | [RPG Audio (Kenney)](https://kenney.nl/assets/rpg-audio) `cloth4.ogg` (CC0 1.0); Sharp whoosh cut and high tick (original, CC0) |
| `spell_gale_land_01.ogg` | Landing puff after a Gale Lift (self or launched foe): air puff and a soft thud. | -24.20 | -21.60 | -20.00 | -3.10 | 0.25s | [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `footstep_grass_000.ogg` (CC0 1.0); Downward whoosh, dust puff, soft thump (original, CC0) |
| `spell_gale_land_02.ogg` | Landing puff after a Gale Lift (self or launched foe): air puff and a soft thud. | -24.80 | -22.20 | -20.55 | -3.20 | 0.25s | [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `footstep_grass_002.ogg` (CC0 1.0); Downward whoosh, dust puff, soft thump (original, CC0) |

### Downbeat card

| File | What it is | I (LUFS) | max M | active | TP (dBTP) | Dur | Sources |
|---|---|---:|---:|---:|---:|---:|---|
| `spell_downbeat_cast_01.ogg` | Downbeat CAST variation 1: the player's staff-fall slam (CARD_BALANCE §2, element arcane, ceremonial gold #ffe08a, kind tempo_slam, 16 dmg / 20 poise). Wood-and-bell in the player spell voice, quieter and closer than the boss staff. Play at card-cast start (cast_time 0.45 s / 27 f). Not fire, no Ignite. Spells bus. | -17.70 | -16.40 | -19.96 | -3.10 | 0.92s | [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactWood_light_000.ogg` (CC0 1.0); [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactWood_medium_001.ogg` (CC0 1.0); [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactBell_heavy_000.ogg` (CC0 1.0); Staff whoosh, short thump, player gold tick (original, CC0) |
| `spell_downbeat_cast_02.ogg` | Downbeat CAST variation 2: the player's staff-fall slam (CARD_BALANCE §2, element arcane, ceremonial gold #ffe08a, kind tempo_slam, 16 dmg / 20 poise). Wood-and-bell in the player spell voice, quieter and closer than the boss staff. Play at card-cast start (cast_time 0.45 s / 27 f). Not fire, no Ignite. Spells bus. | -18.70 | -16.30 | -20.08 | -3.00 | 0.95s | [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactWood_light_001.ogg` (CC0 1.0); [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactWood_medium_002.ogg` (CC0 1.0); [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactBell_heavy_000.ogg` (CC0 1.0); Staff whoosh, short thump, player gold tick (original, CC0) |
| `spell_downbeat_cue_01.ogg` | Downbeat CARD CUE variation 1: play when the card's own cue succeeds — spell resolve at 0.45 s / 27 f within cue_window ±0.07 s / ±4 f (CARD_BALANCE §2). Refunds 1 Charge. Same #ffe08a gold family as boss_embercantor_downbeat_hint / _cue, but a tighter wood-and-bell tick with no choir, so the player can tell their card from the boss window. Landing both on one cast is allowed. This is not the boss-side Downbeat Cue (±6 f of staff_downbeat active start), which still uses boss_embercantor_downbeat_cue. | -23.30 | -20.60 | -19.93 | -5.20 | 0.34s | [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactWood_light_002.ogg` (CC0 1.0); Tighter player gold tick, no choir (original, CC0) |
| `spell_downbeat_cue_02.ogg` | Downbeat CARD CUE variation 2: play when the card's own cue succeeds — spell resolve at 0.45 s / 27 f within cue_window ±0.07 s / ±4 f (CARD_BALANCE §2). Refunds 1 Charge. Same #ffe08a gold family as boss_embercantor_downbeat_hint / _cue, but a tighter wood-and-bell tick with no choir, so the player can tell their card from the boss window. Landing both on one cast is allowed. This is not the boss-side Downbeat Cue (±6 f of staff_downbeat active start), which still uses boss_embercantor_downbeat_cue. | -23.40 | -20.70 | -20.02 | -3.60 | 0.34s | [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactWood_light_003.ogg` (CC0 1.0); Tighter player gold tick, no choir (original, CC0) |

### Telegraph stingers

| File | What it is | I (LUFS) | max M | active | TP (dBTP) | Dur | Sources |
|---|---|---:|---:|---:|---:|---:|---|
| `tell_parry_01.ogg` | Telegraph: PARRY. Rising fifth + short bright tick (diamond crest). Readable over combat. | -24.90 | -22.60 | -19.90 | -7.90 | 0.22s | [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactMetal_light_001.ogg` (CC0 1.0); Rising fifth interval and modal tick (original, CC0) |
| `tell_parry_02.ogg` | Telegraph: PARRY. Rising fifth + short bright tick (diamond crest). Readable over combat. | -24.90 | -22.60 | -20.33 | -7.70 | 0.22s | [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactMetal_light_003.ogg` (CC0 1.0); Rising fifth interval and modal tick (original, CC0) |
| `tell_dodge_01.ogg` | Telegraph: DODGE. Sideways mid whoosh + flat second (side chevron). Readable over combat. | -25.50 | -23.10 | -19.97 | -5.00 | 0.20s | Horizontal whoosh and a level two-note (original, CC0) |
| `tell_dodge_02.ogg` | Telegraph: DODGE. Sideways mid whoosh + flat second (side chevron). Readable over combat. | -25.50 | -23.10 | -20.00 | -6.00 | 0.20s | Horizontal whoosh and a level two-note (original, CC0) |
| `tell_jump_01.ogg` | Telegraph: JUMP. Falling fourth + a low floor tick (down-chevron + ground line). Readable over combat. | -25.00 | -22.50 | -20.30 | -7.40 | 0.22s | Downward fourth and low floor tick (original, CC0) |
| `tell_jump_02.ogg` | Telegraph: JUMP. Falling fourth + a low floor tick (down-chevron + ground line). Readable over combat. | -25.00 | -22.50 | -20.30 | -7.00 | 0.22s | Downward fourth and low floor tick (original, CC0) |

### Shop, bench, and packing

| File | What it is | I (LUFS) | max M | active | TP (dBTP) | Dur | Sources |
|---|---|---:|---:|---:|---:|---:|---|
| `craft_succeed.ogg` | Craft SUCCEED: a short bench knock when a recipe is paid and added (SLICE_GAPS §8.2). Foley bus. Wood-on-wood, not a UI chime and not a fanfare. | -24.10 | -21.30 | -19.96 | -4.40 | 0.30s | [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactWood_medium_002.ogg` (CC0 1.0); [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactWood_light_000.ogg` (CC0 1.0); Short bench thump (original, CC0) |
| `craft_fail.ogg` | Craft FAIL: a muted deny when a recipe cannot be paid (missing mats, cap, or already known page). Gentle, not punishing — no buzzer, no error sting, no red-flash. Foley bus. | -25.40 | -22.80 | -21.67 | -3.20 | 0.31s | [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactWood_light_003.ogg` (CC0 1.0); [UI Audio (Kenney)](https://kenney.nl/assets/ui-audio) `click5.ogg` (CC0 1.0); Soft downward muted tick (original, CC0) |
| `pack_up.ogg` | Pack UP (wood, default): a lift when a legal plank/wood piece finishes the 0.8 s hold-interact (`SLICE_GAPS.md` §2.1, fill bar #9fe0a0). Foley bus. Play at pack complete, not during the hold. | -23.70 | -20.70 | -21.24 | -3.10 | 0.45s | [RPG Audio (Kenney)](https://kenney.nl/assets/rpg-audio) `cloth3.ogg` (CC0 1.0); [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactWood_light_001.ogg` (CC0 1.0); [RPG Audio (Kenney)](https://kenney.nl/assets/rpg-audio) `bookPlace2.ogg` (CC0 1.0); Rising lift whoosh (original, CC0) |
| `pack_place.ogg` | Pack PLACE (wood, default): a set-down when a packed plank/wood piece is placed on the lot. Foley bus. Heavier than pack_up, not a break. | -21.40 | -20.00 | -19.96 | -3.80 | 0.40s | [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactWood_medium_000.ogg` (CC0 1.0); [RPG Audio (Kenney)](https://kenney.nl/assets/rpg-audio) `bookPlace1.ogg` (CC0 1.0); Downward whoosh and short thump (original, CC0) |
| `pack_up_stone.ogg` | Pack UP (stone): a lift for a cutstone / stone-upgrade piece (stone door, stone wall, ward totem, etc.). Same 0.8 s pack-up rule. Foley bus. | -23.90 | -20.60 | -22.25 | -3.30 | 0.59s | [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactMining_003.ogg` (CC0 1.0); [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactPlate_light_002.ogg` (CC0 1.0); Rising lift whoosh (original, CC0) |
| `pack_place_stone.ogg` | Pack PLACE (stone): a set-down for a cutstone / stone-upgrade piece. Foley bus. Masonry thud, not a wall-break. | -22.40 | -17.60 | -20.33 | -3.10 | 0.77s | [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactMining_001.ogg` (CC0 1.0); [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactPlate_light_000.ogg` (CC0 1.0); Downward whoosh and short thump (original, CC0) |
| `shop_open.ogg` | Shop OPEN: soft panel / stall open when the player interacts with the Ashpack Peddler at the stall (SLICE_GAPS §7.4). A book-and-cloth settle plus a muted click — not a cash register, not a sting. The Peddler plays this once, then shop_loop (animation). UI bus. | -24.20 | -20.70 | -20.00 | -5.30 | 0.35s | [RPG Audio (Kenney)](https://kenney.nl/assets/rpg-audio) `bookOpen.ogg` (CC0 1.0); [UI Audio (Kenney)](https://kenney.nl/assets/ui-audio) `click4.ogg` (CC0 1.0); [RPG Audio (Kenney)](https://kenney.nl/assets/rpg-audio) `cloth2.ogg` (CC0 1.0) |
| `shop_close.ogg` | Shop CLOSE: soft panel close (X, cancel, interact, or tap outside). Darker and shorter than shop_open. Not a sting. UI bus. | -24.00 | -21.80 | -19.99 | -3.00 | 0.27s | [RPG Audio (Kenney)](https://kenney.nl/assets/rpg-audio) `bookClose.ogg` (CC0 1.0); [UI Audio (Kenney)](https://kenney.nl/assets/ui-audio) `click5.ogg` (CC0 1.0) |
| `shop_buy.ogg` | Shop BUY: a soft rising confirm when a buy succeeds (SLICE_GAPS §7.4). Brighter than shop_sell, not a cash-register sting. Leave the panel open. UI bus. ui_click remains fine for tab/row navigation. | -23.90 | -21.70 | -20.29 | -7.00 | 0.27s | [Interface Sounds (Kenney)](https://kenney.nl/assets/interface-sounds) `confirmation_001.ogg` (CC0 1.0); [UI Audio (Kenney)](https://kenney.nl/assets/ui-audio) `click1.ogg` (CC0 1.0); [RPG Audio (Kenney)](https://kenney.nl/assets/rpg-audio) `handleCoins2.ogg` (CC0 1.0); Short rising gold tick (original, CC0) |
| `shop_sell.ogg` | Shop SELL: a soft falling confirm when a sell succeeds. Darker and lower than shop_buy, so the two are clearly different. Still not a cash-register sting. Leave the panel open. UI bus. | -23.50 | -20.90 | -20.25 | -7.80 | 0.34s | [Interface Sounds (Kenney)](https://kenney.nl/assets/interface-sounds) `confirmation_003.ogg` (CC0 1.0); [UI Audio (Kenney)](https://kenney.nl/assets/ui-audio) `click3.ogg` (CC0 1.0); [RPG Audio (Kenney)](https://kenney.nl/assets/rpg-audio) `handleCoins.ogg` (CC0 1.0); Short falling low tick (original, CC0) |

### Ashpack Peddler

| File | What it is | I (LUFS) | max M | active | TP (dBTP) | Dur | Sources |
|---|---|---:|---:|---:|---:|---:|---|
| `trader_bolt.ogg` | Trader BOLT: a soft glass tick when the Ashpack Peddler fires (6 damage, no root, no poise, colour #cfe8ff, every 4.0 s, nearest raider in 8 tiles). Pale glass, not gold, not a laser, not a scream. Voice/Spells-adjacent; keep at −20. | -24.10 | -21.40 | -20.03 | -4.30 | 0.29s | [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactGlass_light_002.ogg` (CC0 1.0); Pale #cfe8ff glass partials and a short whoosh (original, CC0) |
| `trader_hurt.ogg` | Trader HURT: cloth-and-wood flinch when a raider attack rectangle overlaps the Ashpack Peddler (they are never a retarget; the player cannot hit them). Soft voice, no scream. Voice bus, −20 LUFS. | -23.80 | -20.90 | -20.56 | -3.10 | 0.37s | [RPG Audio (Kenney)](https://kenney.nl/assets/rpg-audio) `cloth4.ogg` (CC0 1.0); [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactWood_light_002.ogg` (CC0 1.0); Soft human effort, no scream (original, CC0) |
| `trader_downed.ogg` | Trader DOWNED: a kneel-down when the Ashpack Peddler reaches 0 HP (SLICE_GAPS §4). They cannot die — no death rattle, no scream. They stop bolting, play idle at 0.4×, and stand up in 2.0 s when the raid ends. Voice bus, −20 LUFS. | -21.60 | -18.60 | -21.51 | -3.20 | 0.79s | [RPG Audio (Kenney)](https://kenney.nl/assets/rpg-audio) `clothBelt.ogg` (CC0 1.0); [RPG Audio (Kenney)](https://kenney.nl/assets/rpg-audio) `cloth1.ogg` (CC0 1.0); [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactSoft_medium_002.ogg` (CC0 1.0); Soft kneel effort and a low body settle (original, CC0) |

### Clock

| File | What it is | I (LUFS) | max M | active | TP (dBTP) | Dur | Sources |
|---|---|---:|---:|---:|---:|---:|---|
| `clock_dusk.ogg` | Clock DUSK (optional): one soft, distant bell at the start of the 60 s dusk lerp (SLICE_GAPS §3, §8.2). Play once when dusk begins (`clock_s` 660). Never a siren, never a repeated chime, never on a 1-second tick, never at dawn unless Fern explicitly wants a second file. Gentle enough to ship — the attack is muffled, the body is far, the decay is long and single. Visual lerp is still the source of truth if this is omitted. | -26.60 | -20.60 | -25.19 | -3.00 | 1.65s | [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactBell_heavy_004.ogg` (CC0 1.0); Low distant partial and long hall (original, CC0) |

### Cinderhide Stalker

| File | What it is | I (LUFS) | max M | active | TP (dBTP) | Dur | Sources |
|---|---|---:|---:|---:|---:|---:|---|
| `enemy_cinderhide_idle_01.ogg` | Cinderhide idle: slow ember-breath growl. No strobe, no cute chirp. | -21.30 | -20.00 | -21.21 | -3.20 | 1.14s | Low formant growl and quiet ember hiss (original, CC0) |
| `enemy_cinderhide_idle_02.ogg` | Cinderhide idle: slow ember-breath growl. No strobe, no cute chirp. | -21.80 | -19.80 | -21.87 | -3.20 | 1.09s | Low formant growl and quiet ember hiss (original, CC0) |
| `enemy_cinderhide_bark_01.ogg` | Cinderhide bark: short territorial snap, smoky, not a scream. | -23.10 | -20.20 | -20.01 | -6.60 | 0.38s | Short mid growl and ember burst (original, CC0) |
| `enemy_cinderhide_hurt_01.ogg` | Cinderhide hurt: sharp falter and ember crack. No gore, no scream. | -24.50 | -20.90 | -19.93 | -6.80 | 0.32s | Tight mid yelp-growl and crackle (original, CC0) |
| `enemy_cinderhide_hurt_02.ogg` | Cinderhide hurt: sharp falter and ember crack. No gore, no scream. | -24.40 | -21.00 | -20.02 | -6.50 | 0.32s | Tight mid yelp-growl and crackle (original, CC0) |
| `enemy_cinderhide_death_01.ogg` | Cinderhide death: the growl dies and the body collapses into ash and embers (no gore). | -20.00 | -18.10 | -20.00 | -3.60 | 1.10s | Falling growl, ash bed, ember fizzle, soft collapse (original, CC0) |
| `enemy_cinderhide_effort_01.ogg` | Cinderhide attack effort / grunt (Maul or sweep). | -24.10 | -20.70 | -19.98 | -5.40 | 0.32s | Mid effort growl (original, CC0) |
| `enemy_cinderhide_maul_windup_01.ogg` | Cinderhide Maul windup (0.55 s): rears up, ember mane flares. Play at windup start. Answer: parry. | -22.40 | -20.70 | -21.61 | -3.30 | 0.57s | Rising growl, body whoosh, mane-flare crackle (original, CC0) |
| `enemy_cinderhide_maul_impact_01.ogg` | Cinderhide Maul impact: heavy bite/slam with a short ember burst. | -24.90 | -22.30 | -21.79 | -3.20 | 0.36s | [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactPunch_heavy_001.ogg` (CC0 1.0); Sub thump, short effort, ember (original, CC0) |
| `enemy_cinderhide_tail_sweep_windup_01.ogg` | Cinderhide tail-sweep windup (0.60 s): drops flat, tail coils, ember line on the floor. Answer: jump. | -22.90 | -19.70 | -20.25 | -5.20 | 0.45s | Low whoosh, coil growl, floor scrape (original, CC0) |
| `enemy_cinderhide_tail_sweep_impact_01.ogg` | Cinderhide tail-sweep impact: low whip along the floor. | -23.90 | -21.80 | -23.12 | -3.20 | 0.55s | [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactSoft_heavy_002.ogg` (CC0 1.0); Whip whoosh, grit, ember (original, CC0) |

### Pitchurn Spitter

| File | What it is | I (LUFS) | max M | active | TP (dBTP) | Dur | Sources |
|---|---|---:|---:|---:|---:|---:|---|
| `enemy_pitchurn_idle_01.ogg` | Pitchurn idle: low kiln bubble and a clay-urn creak. Walking kiln, not a slime. | -20.30 | -18.60 | -20.74 | -7.00 | 1.21s | Bubbling pitch, kiln hiss, ceramic creak (original, CC0) |
| `enemy_pitchurn_idle_02.ogg` | Pitchurn idle: low kiln bubble and a clay-urn creak. Walking kiln, not a slime. | -20.00 | -18.20 | -20.43 | -6.00 | 1.23s | Bubbling pitch, kiln hiss, ceramic creak (original, CC0) |
| `enemy_pitchurn_bark_01.ogg` | Pitchurn bark: lid-face cough of pitch and clay. Not a slime squelch. | -24.40 | -21.00 | -19.94 | -6.50 | 0.31s | Fast bubbles, ceramic ping, short hiss (original, CC0) |
| `enemy_pitchurn_hurt_01.ogg` | Pitchurn hurt: cracked-pottery ping and a pitch hiss. | -23.60 | -21.10 | -19.95 | -3.70 | 0.31s | Ceramic crack and hiss (original, CC0) |
| `enemy_pitchurn_hurt_02.ogg` | Pitchurn hurt: cracked-pottery ping and a pitch hiss. | -23.60 | -21.10 | -20.03 | -4.00 | 0.31s | Ceramic crack and hiss (original, CC0) |
| `enemy_pitchurn_death_01.ogg` | Pitchurn death: the urn cracks, pitch light dies, clay shards settle. No gore. | -19.90 | -16.60 | -20.19 | -5.40 | 0.93s | [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactWood_medium_002.ogg` (CC0 1.0); Layered ceramic cracks, dying hiss, shard pings (original, CC0) |
| `enemy_pitchurn_effort_01.ogg` | Pitchurn effort: a kiln grunt before a glob or stomp. | -25.60 | -21.40 | -19.90 | -3.50 | 0.29s | Bubble burst and clay thud (original, CC0) |
| `enemy_pitchurn_pitch_glob_windup_01.ogg` | Pitchurn pitch_glob windup (0.70 s): lid tips back, a bright glob charges in the mouth. Answer: dodge. Not parryable. | -20.70 | -18.50 | -20.14 | -6.50 | 0.68s | Rising bubble charge, lid ping, kiln hiss (original, CC0) |
| `enemy_pitchurn_pitch_glob_spit_01.ogg` | Pitchurn pitch_glob spit / launch: the glob leaves the mouth (use also on hurtbox connect if needed). | -23.30 | -22.00 | -20.01 | -6.80 | 0.23s | Spit whoosh and molten splat (original, CC0) |
| `enemy_pitchurn_kiln_stomp_windup_01.ogg` | Pitchurn kiln_stomp windup (0.50 s): legs bunch, body drops, ember line on the floor. Answer: jump. No camera shake. | -22.40 | -19.80 | -19.94 | -3.60 | 0.41s | Dropping whoosh, low bubble, clay tick (original, CC0) |
| `enemy_pitchurn_kiln_stomp_impact_01.ogg` | Pitchurn kiln_stomp impact: heavy clay thud (hitstop and a floor-line only — no shake). | -25.90 | -23.20 | -22.34 | -3.10 | 0.33s | [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactWood_heavy_002.ogg` (CC0 1.0); Low thump and dirt grit (original, CC0) |

### Keywarden Husk

| File | What it is | I (LUFS) | max M | active | TP (dBTP) | Dur | Sources |
|---|---|---:|---:|---:|---:|---:|---|
| `enemy_keywarden_idle_01.ogg` | Keywarden idle: hollow plate air and a slow lock-tick. Even gait, no sudden pops. | -20.60 | -18.30 | -21.13 | -3.20 | 1.46s | Low hollow bed, plate creak, lock click (original, CC0) |
| `enemy_keywarden_idle_02.ogg` | Keywarden idle: hollow plate air and a slow lock-tick. Even gait, no sudden pops. | -21.00 | -20.20 | -21.65 | -3.00 | 1.46s | Low hollow bed, plate creak, lock click (original, CC0) |
| `enemy_keywarden_bark_01.ogg` | Keywarden bark: the lock-core snaps awake. No robot beep, no human shout. | -23.80 | -19.60 | -19.91 | -4.30 | 0.43s | Lock click and hollow plate chord (original, CC0) |
| `enemy_keywarden_hurt_01.ogg` | Keywarden hurt: muted plate clang and a lock-core sputter. | -24.70 | -21.80 | -20.15 | -3.90 | 0.25s | [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactMetal_medium_001.ogg` (CC0 1.0); Lock click and core sputter (original, CC0) |
| `enemy_keywarden_hurt_02.ogg` | Keywarden hurt: muted plate clang and a lock-core sputter. | -25.10 | -22.30 | -20.24 | -5.40 | 0.25s | [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactMetal_medium_003.ogg` (CC0 1.0); Lock click and core sputter (original, CC0) |
| `enemy_keywarden_death_01.ogg` | Keywarden death: the plate opens, the lock-core light goes out, rubble settles. No gore. | -20.80 | -17.00 | -19.96 | -6.90 | 0.91s | [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactMining_003.ogg` (CC0 1.0); [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactWood_heavy_001.ogg` (CC0 1.0); Dying core tone, lock, debris (original, CC0) |
| `enemy_keywarden_effort_01.ogg` | Keywarden effort: stone-and-lock strain before a swing. | -24.30 | -21.70 | -20.23 | -4.10 | 0.29s | Low strain whoosh and lock click (original, CC0) |
| `enemy_keywarden_lockstep_slam_windup_01.ogg` | Keywarden lockstep_slam windup (0.80 s / 48 f): both arms rise, lock-core flips into a diamond. Long, honest. Answer: parry. | -20.40 | -18.30 | -19.95 | -9.00 | 0.74s | Rising hollow tone, stone whoosh, two lock clicks (original, CC0) |
| `enemy_keywarden_lockstep_slam_impact_01.ogg` | Keywarden lockstep_slam impact: both arms come down (the scariest regular hit in the slice). | -28.20 | -23.90 | -25.28 | -3.30 | 0.55s | [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactMetal_heavy_002.ogg` (CC0 1.0); [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactMining_001.ogg` (CC0 1.0); Deep sub and lock tick (original, CC0) |
| `enemy_keywarden_pavement_cleave_windup_01.ogg` | Keywarden pavement_cleave windup (0.50 s, 40% delay hold): shoulder drops, side-chevron. Answer: dodge (early parry whiffs). The delay hold is silent pose + the shared white-pulse tell. | -22.10 | -20.10 | -20.16 | -4.30 | 0.41s | Horizontal plate whoosh, lock, scrape (original, CC0) |
| `enemy_keywarden_pavement_cleave_impact_01.ogg` | Keywarden pavement_cleave impact: horizontal key-arm swipe. | -25.30 | -22.80 | -20.02 | -5.30 | 0.19s | [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactMetal_medium_004.ogg` (CC0 1.0); Side whoosh and mid thump (original, CC0) |
| `enemy_keywarden_cobble_rake_windup_01.ogg` | Keywarden cobble_rake windup (0.60 s): husk kneels, gauntlet lowers to the cobbles. Answer: jump. | -21.70 | -20.00 | -20.33 | -4.40 | 0.41s | Kneel whoosh and stone grit (original, CC0) |
| `enemy_keywarden_cobble_rake_impact_01.ogg` | Keywarden cobble_rake impact: gauntlet rakes the cobbles (low attack). | -27.00 | -22.60 | -23.68 | -3.30 | 0.52s | [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactMining_000.ogg` (CC0 1.0); Stone rake grit and low whoosh (original, CC0) |

### Glasschoir Moth

| File | What it is | I (LUFS) | max M | active | TP (dBTP) | Dur | Sources |
|---|---|---:|---:|---:|---:|---:|---|
| `enemy_glasschoir_idle_01.ogg` | Glasschoir idle: soft stained-glass flutter and a faint nave harmonic. Wings stay dark; no strobe. | -20.00 | -18.20 | -20.54 | -3.60 | 1.27s | Fluttering air and faint glass partials (original, CC0) |
| `enemy_glasschoir_idle_02.ogg` | Glasschoir idle: soft stained-glass flutter and a faint nave harmonic. Wings stay dark; no strobe. | -20.00 | -18.40 | -20.65 | -6.00 | 1.27s | [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactGlass_light_002.ogg` (CC0 1.0); Fluttering air and faint glass partials (original, CC0) |
| `enemy_glasschoir_bark_01.ogg` | Glasschoir bark: a single bright facet rings (one flash, not a strobe). | -23.60 | -21.40 | -19.99 | -7.80 | 0.29s | Short glass chord and wing flick (original, CC0) |
| `enemy_glasschoir_hurt_01.ogg` | Glasschoir hurt: a facet cracks. Fragile on purpose. | -22.60 | -22.60 | -20.19 | -5.10 | 0.23s | [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactGlass_light_000.ogg` (CC0 1.0); Extra high glass tick (original, CC0) |
| `enemy_glasschoir_hurt_02.ogg` | Glasschoir hurt: a facet cracks. Fragile on purpose. | -22.50 | -22.50 | -20.10 | -3.00 | 0.23s | [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactGlass_light_003.ogg` (CC0 1.0); Extra high glass tick (original, CC0) |
| `enemy_glasschoir_death_01.ogg` | Glasschoir death: it falls into dark came and one dim shard. Harmonic dies. No screen flash. | -20.80 | -16.90 | -19.96 | -6.50 | 0.86s | [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactGlass_medium_001.ogg` (CC0 1.0); Shard scatter, grit, dying partials (original, CC0) |
| `enemy_glasschoir_effort_01.ogg` | Glasschoir effort: wings pin or spread. | -25.50 | -23.50 | -20.28 | -7.40 | 0.19s | Light wing whoosh and glass tick (original, CC0) |
| `enemy_glasschoir_glass_dive_windup_01.ogg` | Glasschoir glass_dive windup (0.45 s / 27 f): wings pin back, body lifts, side-chevron. Answer: dodge. Camera does not chase. | -22.70 | -20.60 | -20.12 | -6.00 | 0.36s | Rising wing whoosh, lift tone, glass tension (original, CC0) |
| `enemy_glasschoir_glass_dive_impact_01.ogg` | Glasschoir glass_dive impact: the scoop connects mid-height. | -26.20 | -23.60 | -20.29 | -6.60 | 0.19s | [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactGlass_light_004.ogg` (CC0 1.0); Dive whoosh and light body (original, CC0) |
| `enemy_glasschoir_shard_fan_windup_01.ogg` | Glasschoir shard_fan windup (0.55 s): lands, wings spread flat, glass line on the floor. Answer: jump. | -21.40 | -19.00 | -20.00 | -7.60 | 0.51s | Landing whoosh and opening glass chord (original, CC0) |
| `enemy_glasschoir_shard_fan_impact_01.ogg` | Glasschoir shard_fan impact: a low fan of shards crawls out along the floor. | -22.50 | -20.90 | -19.95 | -9.30 | 0.32s | [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactGlass_medium_003.ogg` (CC0 1.0); Staggered shard pings (original, CC0) |

### Sootveil Cinderling

| File | What it is | I (LUFS) | max M | active | TP (dBTP) | Dur | Sources |
|---|---|---:|---:|---:|---:|---:|---|
| `enemy_sootveil_idle_01.ogg` | Sootveil idle: tiny dry ash-mite breath and a short skitter. Fodder-sized, not a cute chirp, not gore. | -21.90 | -19.20 | -21.20 | -3.20 | 0.85s | Original creature voice, CC0 (original, CC0) |
| `enemy_sootveil_idle_02.ogg` | Sootveil idle: tiny dry ash-mite breath and a short skitter. Fodder-sized, not a cute chirp, not gore. | -23.60 | -20.10 | -22.35 | -4.30 | 0.85s | Original creature voice, CC0 (original, CC0) |
| `enemy_sootveil_bark_01.ogg` | Sootveil bark: short sooty snap, high and dry. | -24.40 | -21.30 | -20.27 | -7.00 | 0.32s | Original creature voice, CC0 (original, CC0) |
| `enemy_sootveil_hurt_01.ogg` | Sootveil hurt: sharp falter and a puff of ash. No scream, no gore. | -23.20 | -21.30 | -20.06 | -5.90 | 0.30s | Original creature voice, CC0 (original, CC0) |
| `enemy_sootveil_hurt_02.ogg` | Sootveil hurt: sharp falter and a puff of ash. No scream, no gore. | -23.00 | -21.30 | -20.03 | -6.20 | 0.30s | Original creature voice, CC0 (original, CC0) |
| `enemy_sootveil_death_01.ogg` | Sootveil death: the clump collapses into ash (no gore). | -22.40 | -19.50 | -21.72 | -3.00 | 0.78s | Original creature voice, CC0 (original, CC0) |
| `enemy_sootveil_effort_01.ogg` | Sootveil attack effort / grunt on the mid nip. | -23.60 | -21.60 | -19.96 | -5.50 | 0.28s | Original creature voice, CC0 (original, CC0) |
| `enemy_sootveil_nip_windup_01.ogg` | Sootveil nip windup (0.40 s / 24 f, specified): a scurrying lean-in, ember eyes, dry ash. Play at windup start. Answer: dodge or parry. No low attack. | -22.80 | -19.80 | -20.02 | -5.40 | 0.42s | Tiny grit voice, short rising whoosh, ash crackle (original, CC0) |
| `enemy_sootveil_nip_impact_01.ogg` | Sootveil nip impact: a small mid bite, ash puff. Light, fodder-sized. | -24.60 | -21.90 | -21.15 | -3.10 | 0.32s | [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactSoft_medium_001.ogg` (CC0 1.0); Tiny thump, grit voice, ash (original, CC0) |

### Rime-Bit Fox

| File | What it is | I (LUFS) | max M | active | TP (dBTP) | Dur | Sources |
|---|---|---:|---:|---:|---:|---:|---|
| `enemy_rimefox_idle_01.ogg` | Rimefox idle: lean packed-rime breath and a cold crystalline tick. No cute mascot bounce or yip. | -23.10 | -20.20 | -23.30 | -3.30 | 1.04s | Original creature voice, CC0 (original, CC0) |
| `enemy_rimefox_idle_02.ogg` | Rimefox idle: lean packed-rime breath and a cold crystalline tick. No cute mascot bounce or yip. | -22.70 | -19.40 | -22.68 | -3.10 | 1.04s | Original creature voice, CC0 (original, CC0) |
| `enemy_rimefox_bark_01.ogg` | Rimefox bark: a short dry frost snap, not a pet yip. | -23.60 | -20.60 | -20.07 | -6.70 | 0.36s | Original creature voice, CC0 (original, CC0) |
| `enemy_rimefox_hurt_01.ogg` | Rimefox hurt: ice-crust falter and a rime puff. No scream. | -24.00 | -20.80 | -20.07 | -5.00 | 0.34s | Original creature voice, CC0 (original, CC0) |
| `enemy_rimefox_hurt_02.ogg` | Rimefox hurt: ice-crust falter and a rime puff. No scream. | -23.90 | -20.80 | -20.04 | -4.90 | 0.34s | Original creature voice, CC0 (original, CC0) |
| `enemy_rimefox_death_01.ogg` | Rimefox death: the packed rime slumps and the blue-white rib goes out (no gore). | -19.70 | -18.00 | -20.00 | -3.10 | 0.68s | Original creature voice, CC0 (original, CC0) |
| `enemy_rimefox_effort_01.ogg` | Rimefox attack effort / grunt (bite or frost ribbon). | -23.10 | -21.30 | -20.01 | -3.70 | 0.30s | Original creature voice, CC0 (original, CC0) |
| `enemy_rimefox_bite_windup_01.ogg` | Rimefox bite windup (proposed 0.50 s / 30 f — docs give damage and Parry, not the frame count). Lean-in, rime jaw. Play at windup start. Answer: parry. | -21.80 | -19.10 | -20.00 | -6.70 | 0.52s | Cold grit voice, rising whoosh, ice partial (original, CC0) |
| `enemy_rimefox_bite_impact_01.ogg` | Rimefox bite impact: mid packed-rime jaw, ice-crust crunch (not gore). | -22.10 | -19.80 | -20.04 | -3.30 | 0.43s | [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactSoft_heavy_001.ogg` (CC0 1.0); Thump, ice grit, crystalline tick (original, CC0) |
| `enemy_rimefox_frost_ribbon_windup_01.ogg` | Rimefox frost-ribbon windup (proposed 0.55 s / 33 f — docs give damage, Jump, and a 2 s ice patch, not the frame count). Low frost line gathers on the floor. Answer: jump. | -21.40 | -19.00 | -20.01 | -5.80 | 0.57s | Low cold whoosh, frost sweep tone, air ice (original, CC0) |
| `enemy_rimefox_frost_ribbon_impact_01.ogg` | Rimefox frost-ribbon impact: a low frost ribbon along the floor that leaves a 2 s ice patch (`World.set_temp_tile` as Ice). Jump answer. Not a siren, not a scream. | -21.80 | -18.60 | -20.94 | -3.00 | 0.69s | Falling cold whoosh, floor thump, ice-patch ticks (original, CC0) |

### Sulfur Bellwether

| File | What it is | I (LUFS) | max M | active | TP (dBTP) | Dur | Sources |
|---|---|---:|---:|---:|---:|---:|---|
| `enemy_bellwether_idle_01.ogg` | Bellwether idle: hunched hooded breath, a faint cracked-bell settle, sulfur air. No pain-tone siren. | -20.00 | -17.80 | -20.20 | -3.10 | 1.20s | Original creature voice, CC0 (original, CC0) |
| `enemy_bellwether_idle_02.ogg` | Bellwether idle: hunched hooded breath, a faint cracked-bell settle, sulfur air. No pain-tone siren. | -20.30 | -18.90 | -20.34 | -3.90 | 1.20s | Original creature voice, CC0 (original, CC0) |
| `enemy_bellwether_bark_01.ogg` | Bellwether bark: a low short cracked-bell warning (doc: no pain-tone siren; a low, short chime). | -23.50 | -19.70 | -19.91 | -8.10 | 0.42s | Original creature voice, CC0 (original, CC0) |
| `enemy_bellwether_hurt_01.ogg` | Bellwether hurt: dull cracked-bell falter and a sulfur hiss. No scream, no siren. | -24.10 | -20.20 | -19.99 | -7.30 | 0.38s | Original creature voice, CC0 (original, CC0) |
| `enemy_bellwether_hurt_02.ogg` | Bellwether hurt: dull cracked-bell falter and a sulfur hiss. No scream, no siren. | -24.10 | -20.20 | -19.98 | -6.80 | 0.38s | Original creature voice, CC0 (original, CC0) |
| `enemy_bellwether_death_01.ogg` | Bellwether death: the cracked bell goes dull and the hooded body slumps (no gore). | -21.90 | -17.70 | -20.19 | -5.30 | 0.76s | Original creature voice, CC0 (original, CC0) |
| `enemy_bellwether_effort_01.ogg` | Bellwether attack effort / grunt on the bell-pulse. | -24.20 | -21.00 | -19.97 | -5.00 | 0.32s | Original creature voice, CC0 (original, CC0) |
| `enemy_bellwether_bell_pulse_windup_01.ogg` | Bellwether bell-pulse windup (proposed 0.55 s / 33 f — docs describe a mid Dodge pulse and a bell-tilt shape tell, not the frame count). The cracked bell tilts. Answer: dodge. Not a siren. | -22.20 | -18.60 | -19.98 | -6.00 | 0.57s | Tilt creak, low breath, sulfur air, preparatory partial (original, CC0) |
| `enemy_bellwether_bell_pulse_impact_01.ogg` | Bellwether bell-pulse impact: a low, short cracked-bell chime (doc sound note: no pain-tone siren). Mid pulse, 8 dmg, grants nearby foes +0.15 speed for 4 s (proposal). Pack 4: shortened in place to ~0.60 s with a natural fade (was ~1.55 s on the Kenney bell tail). | -22.00 | -18.30 | -19.94 | -6.30 | 0.60s | [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactBell_heavy_001.ogg` (CC0 1.0); Cracked inharmonic chime, short sulfur hiss (original, CC0) |

### Gleamscar Serpent

| File | What it is | I (LUFS) | max M | active | TP (dBTP) | Dur | Sources |
|---|---|---:|---:|---:|---:|---:|---|
| `enemy_gleamscar_idle_01.ogg` | Gleamscar idle: long dark serpent breath on the ground, a faint closed-scar air. No sky wrap, no camera pull. | -20.20 | -18.70 | -20.43 | -6.60 | 1.40s | Original creature voice, CC0 (original, CC0) |
| `enemy_gleamscar_idle_02.ogg` | Gleamscar idle: long dark serpent breath on the ground, a faint closed-scar air. No sky wrap, no camera pull. | -20.10 | -18.90 | -20.41 | -6.80 | 1.40s | Original creature voice, CC0 (original, CC0) |
| `enemy_gleamscar_bark_01.ogg` | Gleamscar bark: a short ground-level hiss; the star-cut scar glints, does not scream. | -22.80 | -20.00 | -19.97 | -5.80 | 0.40s | Original creature voice, CC0 (original, CC0) |
| `enemy_gleamscar_hurt_01.ogg` | Gleamscar hurt: body flinch and a brief scar flare. No scream. | -23.60 | -20.30 | -20.01 | -4.70 | 0.38s | Original creature voice, CC0 (original, CC0) |
| `enemy_gleamscar_hurt_02.ogg` | Gleamscar hurt: body flinch and a brief scar flare. No scream. | -23.50 | -20.30 | -20.00 | -5.50 | 0.38s | Original creature voice, CC0 (original, CC0) |
| `enemy_gleamscar_death_01.ogg` | Gleamscar death: the serpent slumps on the ground and the star-cut scar goes dark (no gore, no vertigo). | -21.30 | -17.80 | -19.99 | -3.70 | 0.70s | Original creature voice, CC0 (original, CC0) |
| `enemy_gleamscar_effort_01.ogg` | Gleamscar attack effort / grunt (lash or coil). | -23.90 | -20.70 | -19.97 | -5.30 | 0.34s | Original creature voice, CC0 (original, CC0) |
| `enemy_gleamscar_lash_windup_01.ogg` | Gleamscar lash windup (specified 30 f / 0.50 s, plus a 50% 24 f / 0.40 s hold). The star-cut scar opens during the tell. File runs 0.90 s so it covers the delayed case; cut or duck at 0.50 s if the hold does not roll. Answer: dodge, or parry if you wait. Body stays on the ground. | -21.60 | -17.60 | -20.49 | -3.30 | 0.92s | Scar-open bloom, serpent breath, rising whoosh, held tension tail (original, CC0) |
| `enemy_gleamscar_lash_impact_01.ogg` | Gleamscar lash impact: a heavy mid lash (18 dmg) along the ground. Not a sky wrap. | -24.00 | -20.10 | -20.99 | -3.10 | 0.49s | [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactPunch_heavy_000.ogg` (CC0 1.0); Sub thump, whip whoosh, brief scar flash (original, CC0) |
| `enemy_gleamscar_coil_windup_01.ogg` | Gleamscar coil windup (proposed 0.60 s / 36 f — docs give a low coil, 12 dmg, Jump, not the frame count). Body coils on the ground. Answer: jump. No camera pull. | -21.00 | -18.80 | -19.99 | -5.60 | 0.62s | Low coil whoosh, scale rustle, serpent breath (original, CC0) |
| `enemy_gleamscar_coil_impact_01.ogg` | Gleamscar coil impact: low constrict along the floor (12 dmg). Jump answer. | -22.00 | -17.90 | -20.11 | -5.20 | 0.64s | [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactSoft_heavy_003.ogg` (CC0 1.0); Low thump and coil whoosh (original, CC0) |

### Lantern-Angler

| File | What it is | I (LUFS) | max M | active | TP (dBTP) | Dur | Sources |
|---|---|---:|---:|---:|---:|---:|---|
| `enemy_lanternangler_idle_01.ogg` | Lantern-Angler idle: bulky still body and a warm lure hum that bobs at ~0.28 Hz (doc cap ≤0.4 Hz). No bloom pulse, no camera pull toward the lure. | -19.90 | -17.10 | -19.69 | -10.60 | 1.60s | Original creature voice, CC0 (original, CC0) |
| `enemy_lanternangler_idle_02.ogg` | Lantern-Angler idle: bulky still body and a warm lure hum that bobs at ~0.28 Hz (doc cap ≤0.4 Hz). No bloom pulse, no camera pull toward the lure. | -20.00 | -19.00 | -20.14 | -13.00 | 1.60s | Original creature voice, CC0 (original, CC0) |
| `enemy_lanternangler_bark_01.ogg` | Lantern-Angler bark: the lure brightens and a low wet warning sounds. Still almost stationary. | -22.40 | -19.50 | -19.93 | -8.80 | 0.45s | Original creature voice, CC0 (original, CC0) |
| `enemy_lanternangler_hurt_01.ogg` | Lantern-Angler hurt: a low wet falter; the lure wavers. No scream. | -23.90 | -20.00 | -20.00 | -5.90 | 0.40s | Original creature voice, CC0 (original, CC0) |
| `enemy_lanternangler_hurt_02.ogg` | Lantern-Angler hurt: a low wet falter; the lure wavers. No scream. | -23.00 | -20.00 | -19.97 | -6.60 | 0.40s | Original creature voice, CC0 (original, CC0) |
| `enemy_lanternangler_death_01.ogg` | Lantern-Angler death: the lure goes out and the bulky body slumps (no gore). | -20.70 | -17.70 | -20.10 | -5.80 | 0.88s | Original creature voice, CC0 (original, CC0) |
| `enemy_lanternangler_effort_01.ogg` | Lantern-Angler attack effort / grunt (grab or tail sweep). | -23.80 | -20.50 | -19.98 | -5.90 | 0.36s | Original creature voice, CC0 (original, CC0) |
| `enemy_lanternangler_grab_windup_01.ogg` | Lantern-Angler grab windup (specified 40 f / 0.667 s): the warm lure brightens and the jaw leans in. Play at windup start. Answer: parry or dodge. Almost stationary; never pulls the camera. | -20.60 | -19.10 | -19.94 | -11.00 | 0.68s | Lure hum (0.28 Hz bob), low wet breath, lean-in whoosh (original, CC0) |
| `enemy_lanternangler_grab_impact_01.ogg` | Lantern-Angler grab impact: a heavy mid clamp (20 dmg). Wet and bulky, not a scream. | -22.60 | -18.90 | -20.31 | -3.00 | 0.56s | [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactPunch_heavy_003.ogg` (CC0 1.0); Sub thump, wet air, short effort (original, CC0) |
| `enemy_lanternangler_tail_sweep_windup_01.ogg` | Lantern-Angler tail-sweep windup (proposed 0.60 s / 36 f — docs give a low tail sweep, 10 dmg, Jump, not the frame count). Low wet coil. Answer: jump. | -21.00 | -19.00 | -20.24 | -5.30 | 0.62s | Low wet whoosh and body breath (original, CC0) |
| `enemy_lanternangler_tail_sweep_impact_01.ogg` | Lantern-Angler tail-sweep impact: a low wet sweep along the floor (10 dmg). Jump answer. | -21.90 | -18.30 | -20.09 | -6.20 | 0.58s | [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactSoft_heavy_000.ogg` (CC0 1.0); Low thump, wet whoosh (original, CC0) |

### Choir-Iron Automata

| File | What it is | I (LUFS) | max M | active | TP (dBTP) | Dur | Sources |
|---|---|---:|---:|---:|---:|---:|---|
| `enemy_choiriron_idle_01.ogg` | Choir-Iron idle: dark-iron plate settles, a faint stained-glass inlay tick, quiet choir air. Taller than a Keywarden, still, not a robot chirp. | -24.50 | -17.30 | -21.89 | -3.20 | 1.25s | [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactMetal_light_000.ogg` (CC0 1.0); Plate modes, glass inlay, low air (original, CC0) |
| `enemy_choiriron_idle_02.ogg` | Choir-Iron idle: dark-iron plate settles, a faint stained-glass inlay tick, quiet choir air. Taller than a Keywarden, still, not a robot chirp. | -23.10 | -16.20 | -20.62 | -3.10 | 1.25s | [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactMetal_light_001.ogg` (CC0 1.0); Plate modes, glass inlay, low air (original, CC0) |
| `enemy_choiriron_bark_01.ogg` | Choir-Iron bark: a short iron-and-glass warning plate. Not a siren, not a scream. | -23.70 | -19.60 | -19.93 | -5.20 | 0.44s | [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactPlate_heavy_001.ogg` (CC0 1.0); Plate modes and glass inlay (original, CC0) |
| `enemy_choiriron_hurt_01.ogg` | Choir-Iron hurt: plate flinch and a glass-inlay tick. No scream. | -23.30 | -20.20 | -19.91 | -6.90 | 0.38s | [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactMetal_medium_000.ogg` (CC0 1.0); Plate modes and glass (original, CC0) |
| `enemy_choiriron_hurt_02.ogg` | Choir-Iron hurt: plate flinch and a glass-inlay tick. No scream. | -23.30 | -20.20 | -19.93 | -5.40 | 0.38s | [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactMetal_medium_001.ogg` (CC0 1.0); Plate modes and glass (original, CC0) |
| `enemy_choiriron_death_01.ogg` | Choir-Iron death (the second stagger / kill, after the shell has already shed): the plate opens and the choir-light goes out. Rubble and glass, not gore. Footfalls in this set use hitstop, not camera shake. | -20.00 | -16.90 | -21.48 | -5.10 | 1.30s | [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactPlate_heavy_000.ogg` (CC0 1.0); [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactMetal_heavy_002.ogg` (CC0 1.0); [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactGlass_medium_002.ogg` (CC0 1.0); Dying choir swell and sub thump (original, CC0) |
| `enemy_choiriron_effort_01.ogg` | Choir-Iron attack effort: iron plate strain (slam, piston rake, or bolt volley). | -23.70 | -20.60 | -19.90 | -7.00 | 0.34s | [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactMetal_light_002.ogg` (CC0 1.0); Plate modes (original, CC0) |
| `enemy_choiriron_shell_shed_01.ogg` | Choir-Iron SHELL SHED: first stagger sheds the outer plate (art swap). Play on that stagger; the death file is the second kill. Iron plate falling away, light glass ticks, not gore, no camera shake. | -19.80 | -15.50 | -19.96 | -4.30 | 1.15s | [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactPlate_heavy_003.ogg` (CC0 1.0); [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactMetal_heavy_000.ogg` (CC0 1.0); [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactGlass_light_001.ogg` (CC0 1.0); [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactMetal_light_000.ogg` (CC0 1.0); Sub thump and falling-plate debris (original, CC0) |
| `enemy_choiriron_slam_windup_01.ogg` | Choir-Iron slam windup (proposed 0.80 s / 48 f — docs give slam 24, Parry, not the frame count). Heavy plate raises. Answer: parry. Use hitstop, not camera shake. | -21.80 | -17.30 | -19.95 | -4.80 | 0.82s | [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactMetal_medium_003.ogg` (CC0 1.0); Plate modes, rising whoosh, low gather tone (original, CC0) |
| `enemy_choiriron_slam_impact_01.ogg` | Choir-Iron slam impact: a heavy iron-plate slam (24 dmg). Hitstop, not camera shake. | -21.60 | -17.60 | -19.96 | -6.90 | 0.73s | [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactPlate_heavy_002.ogg` (CC0 1.0); [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactMetal_heavy_001.ogg` (CC0 1.0); [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactMining_000.ogg` (CC0 1.0); Deep sub thump (original, CC0) |
| `enemy_choiriron_piston_rake_windup_01.ogg` | Choir-Iron piston-rake windup (proposed 0.60 s / 36 f — docs give a low piston rake, 14 dmg, Jump, not the frame count). Low iron piston gathers. Answer: jump. | -21.30 | -19.10 | -20.23 | -5.90 | 0.62s | Iron whoosh, piston hiss, plate, lock tick (original, CC0) |
| `enemy_choiriron_piston_rake_impact_01.ogg` | Choir-Iron piston-rake impact: a low iron rake along the floor (14 dmg). Jump answer. Hitstop, not shake. | -21.50 | -18.00 | -19.94 | -5.70 | 0.63s | [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactMetal_heavy_003.ogg` (CC0 1.0); [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactMining_001.ogg` (CC0 1.0); Thump and rake whoosh (original, CC0) |
| `enemy_choiriron_bolt_volley_windup_01.ogg` | Choir-Iron bolt-volley windup (proposed 0.55 s / 33 f — docs give a mid bolt volley, 12 dmg, Dodge, not the frame count). Stained-glass inlay gathers. Answer: dodge. Ceremonial iron-and-glass, not a sci-fi laser. | -22.90 | -18.60 | -19.92 | -5.60 | 0.57s | Glass-inlay bloom, plate, rising ceremonial charge (original, CC0) |
| `enemy_choiriron_bolt_volley_impact_01.ogg` | Choir-Iron bolt-volley impact: a mid volley of three short iron-and-glass bolts (12 dmg). Dodge answer. Not a sci-fi laser bed. | -22.20 | -19.80 | -20.14 | -5.20 | 0.43s | [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactGlass_medium_000.ogg` (CC0 1.0); [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactMetal_light_000.ogg` (CC0 1.0); Short bolt whooshes (original, CC0) |

### Embercantor

| File | What it is | I (LUFS) | max M | active | TP (dBTP) | Dur | Sources |
|---|---|---:|---:|---:|---:|---:|---|
| `boss_embercantor_intro.ogg` | Embercantor intro: the nave seals. Slow choir, waking furnace, distant masonry. Not a jump-scare. | -20.00 | -16.80 | -20.75 | -5.20 | 3.58s | [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactMining_002.ogg` (CC0 1.0); [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactBell_heavy_000.ogg` (CC0 1.0); Slow choir swell and furnace rumble (original, CC0) |
| `boss_embercantor_tell_staff_downbeat.ogg` | Embercantor tell: staff_downbeat. Staff rises, diamond crest. Play at windup start. Does not include the gold-bar tick — fire boss_embercantor_downbeat_hint at windup frame 20 (0.333 s). | -21.70 | -19.10 | -20.15 | -8.60 | 0.50s | [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactWood_light_002.ogg` (CC0 1.0); Rising hollow whoosh and low tone (original, CC0) |
| `boss_embercantor_downbeat_hint.ogg` | Embercantor Downbeat gold-bar hint. Soft tick, #ffe08a family, no flinch. Play at frame 20 of staff_downbeat windup (0.333 s at 60 fps), every phase. | -26.20 | -23.60 | -19.89 | -7.20 | 0.17s | Soft gold wood-and-bell tick (original, CC0) |
| `boss_embercantor_downbeat_cue.ogg` | Downbeat Cue SUCCESS: the player's spell resolve landed within ±6 frames of staff_downbeat active start. +20 poise and +1 Charge. Same gold family as the hint, fuller, no flinch. | -22.00 | -17.50 | -19.93 | -3.70 | 0.73s | [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactWood_light_000.ogg` (CC0 1.0); [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactBell_heavy_001.ogg` (CC0 1.0); Gold triad, short choir, wood-and-bell (original, CC0) |
| `boss_embercantor_staff_downbeat.ogg` | Embercantor staff_downbeat IMPACT: low, short wood-and-bell hit (doc sound note). Not a scream. Play at active start (with the hint already fired at f20). | -27.70 | -25.10 | -25.41 | -3.20 | 0.43s | [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactWood_heavy_000.ogg` (CC0 1.0); [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactBell_heavy_002.ogg` (CC0 1.0); Low thump and short modal bell (original, CC0) |
| `boss_embercantor_tell_cinder_aisle.ogg` | Embercantor tell: cinder_aisle (0.60 s). Drops the staff butt; ember line crawls outward both ways. Answer: jump. | -25.60 | -22.00 | -23.29 | -3.20 | 0.58s | [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactWood_medium_001.ogg` (CC0 1.0); Low whoosh and ember crawl (original, CC0) |
| `boss_embercantor_tell_choir_reach.ogg` | Embercantor tell: choir_reach (0.50 s, 40% delay). One shutter-wing extends, side-chevron. Answer: dodge. Delayed version holds with a white pulse — early parry whiffs. Delay hold is pose, not a new sound. | -22.30 | -19.60 | -20.11 | -6.40 | 0.45s | [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactGlass_light_001.ogg` (CC0 1.0); Side whoosh, glass tick, short choir (original, CC0) |
| `boss_embercantor_tell_pane_shatter.ogg` | Embercantor tell: pane_shatter (0.70 s). One shutter rings and cracks; side-chevron inward. Shards mid-height from that column only. Answer: dodge. | -22.80 | -18.70 | -19.95 | -4.50 | 0.56s | [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactGlass_heavy_002.ogg` (CC0 1.0); Ringing glass chord then a crack (original, CC0) |
| `boss_embercantor_tell_kneel_sweep.ogg` | Embercantor tell: kneel_sweep (0.80 s). The whole body kneels (huge silhouette change), floor line across the nave. Answer: jump. | -19.40 | -16.40 | -19.94 | -5.70 | 0.98s | [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactMining_004.ogg` (CC0 1.0); Long downward whoosh and low tone (original, CC0) |
| `boss_embercantor_tell_furnace_exhale.ogg` | Embercantor tell: furnace_exhale (0.60 s). Furnace gulps, diamond crest, then a mid cone. Answer: parry. Long recovery is the punish. | -22.90 | -19.80 | -20.15 | -4.10 | 0.43s | Inward gulp, rising furnace tone, ember (original, CC0) |
| `boss_embercantor_tell_collapsing_nave.ogg` | Embercantor tell: collapsing_nave (0.667 s). Both arms drop; ember lines run from the centre to both gates. Answer: jump. | -22.80 | -21.40 | -22.85 | -3.00 | 0.57s | Dropping whoosh, short choir, ember lines both ways (original, CC0) |
| `boss_embercantor_phase_change_oratory.ogg` | Embercantor phase 1→2 (Glass Oratory, 1.5 s): the body stands, two stained-glass shutters rise. Slow choir swell, no roar-shake, no zoom. Super-armour, 0 damage. | -20.00 | -16.60 | -20.66 | -7.00 | 1.90s | [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactGlass_medium_000.ogg` (CC0 1.0); [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactMining_001.ogg` (CC0 1.0); 1.5 s choir swell and shutter rise (original, CC0) |
| `boss_embercantor_phase_change_furnace.ogg` | Embercantor phase 2→3 (Open Furnace, 1.5 s): the chest furnace opens, a standing ember cone appears. Slow choir + furnace, no bloom pulse, no shake. The 3 s Exposed Heart window follows (no extra sting; the core just holds). | -20.00 | -18.10 | -20.86 | -3.50 | 1.88s | Choir swell, opening furnace rumble, steady heart tone (original, CC0) |
| `boss_embercantor_stagger.ogg` | Embercantor stagger (0.9 s): the core sputters, timber slumps. Punish window. | -21.20 | -17.00 | -19.93 | -5.10 | 0.83s | [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactWood_heavy_003.ogg` (CC0 1.0); Slump, core sputter, falling tone (original, CC0) |
| `boss_embercantor_death.ogg` | Embercantor death: light goes out, timber slumps, bricks settle, a small still core remains on the dais. No gore. | -19.90 | -15.20 | -20.58 | -3.50 | 2.97s | [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactWood_heavy_004.ogg` (CC0 1.0); [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactMining_004.ogg` (CC0 1.0); Falling choir, dying tone, masonry settle, dim core (original, CC0) |
| `boss_embercantor_heart_reveal.ogg` | Exposed Heart REVEAL: the core flares to a steady white-gold as the 3.0 s / 180 f window opens (first time phase 3 begins). Not a strobe, not a jump-scare. Play at window start, after or overlapping the tail of phase_change_furnace. | -20.00 | -18.50 | -20.81 | -8.50 | 2.39s | [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactBell_heavy_002.ogg` (CC0 1.0); White-gold choir flare, ember-to-gold lift, soft sparkle (original, CC0) |
| `boss_embercantor_heart_banner.ogg` | Exposed Heart BANNER: soft gold HUD sting for the first-fight-only line "THE HEART IS OPEN" (tips-once, 10 s, or a single 3 s banner). Not a popup slam, no voice-over. | -22.10 | -17.10 | -20.90 | -3.20 | 0.99s | [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactBell_heavy_000.ogg` (CC0 1.0); Soft gold modal tick and short chime (original, CC0) |
| `boss_embercantor_heart_window.ogg` | Exposed Heart WINDOW: 3.0 s / 180 f steady white-gold hold (the vulnerable window). Not flickering, not a loop. Play at window start; duck or cut when heart_close fires at 3.0 s. During this window only, Red Hour executes even with 0 Ignite if HP ≤35%. | -19.90 | -19.00 | -20.30 | -7.50 | 3.00s | Steady white-gold choir hold, slow <0.4 Hz motion, faint high air (original, CC0) |
| `boss_embercantor_heart_hit.ogg` | Exposed Heart HIT: payoff when a hit or Red Hour execute lands on the open heart during the 3 s window. Warm gold-and-core strike, rewarding, not a scream. | -21.30 | -17.40 | -20.91 | -3.20 | 0.95s | [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactPunch_heavy_002.ogg` (CC0 1.0); [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactBell_heavy_003.ogg` (CC0 1.0); Sub thump, white-gold flash, sparkle (original, CC0) |
| `boss_embercantor_heart_close.ogg` | Exposed Heart CLOSING: at 3.0 s the white-gold eases back to the steady ember core; the live 2-stack execute rule returns. Soft settle, not a slam. | -20.00 | -17.80 | -20.89 | -8.00 | 2.00s | Gold choir easing into ember roots, falling partial, short hall (original, CC0) |

### House defences

| File | What it is | I (LUFS) | max M | active | TP (dBTP) | Dur | Sources |
|---|---|---:|---:|---:|---:|---:|---|
| `defence_spike_trap_arm_01.ogg` | Spike-trap ARM (intact): the frame sets and the mechanism latches. Play when the piece is placed or re-armed. Iron latch + wooden frame, not a trigger and not a jump-scare. | -21.50 | -19.20 | -20.03 | -5.30 | 0.49s | [RPG Audio (Kenney)](https://kenney.nl/assets/rpg-audio) `metalLatch.ogg` (CC0 1.0); [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactMetal_light_001.ogg` (CC0 1.0); [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactWood_light_002.ogg` (CC0 1.0); Lock click and short thump (original, CC0) |
| `defence_spike_trap_trigger_01.ogg` | Spike-trap TRIGGER (intact fires): the spikes deploy. A short iron whoosh and clack — readable, not a jump-scare, not gore. Play when the trap actually fires. | -21.20 | -19.70 | -20.19 | -6.70 | 0.46s | [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactMetal_medium_002.ogg` (CC0 1.0); [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactPlate_light_001.ogg` (CC0 1.0); [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactMetal_light_003.ogg` (CC0 1.0); Rising whoosh and short thump (original, CC0) |
| `defence_spike_trap_hit_damaged_01.ogg` | Spike-trap HIT, DAMAGED: a blow that leaves the piece in Squid’s damaged art state (intact → damaged, or a further hit while damaged). Frame cracks, spikes rattle, it still stands. Lighter than break. | -22.90 | -19.00 | -19.97 | -6.00 | 0.50s | [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactWood_medium_001.ogg` (CC0 1.0); [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactMetal_light_000.ogg` (CC0 1.0); [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactMetal_light_002.ogg` (CC0 1.0); Short thump (original, CC0) |
| `defence_spike_trap_break_01.ogg` | Spike-trap BREAK: the frame gives way and the spikes clatter down (Squid’s broken art state). Wood and iron debris, no gore. | -20.60 | -16.50 | -19.97 | -5.20 | 0.90s | [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactWood_heavy_001.ogg` (CC0 1.0); [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactMetal_medium_000.ogg` (CC0 1.0); [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactMetal_light_004.ogg` (CC0 1.0); [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactPlate_light_003.ogg` (CC0 1.0); Thump and splinter grit (original, CC0) |
| `defence_ward_totem_arm_01.ogg` | Ward-totem ARM (intact): the ward lights on a ceremonial stone pillar. Soft gold chime and a stone settle — protective, not a siren. Play when the totem is placed or re-armed. Gold-lock language sits with `ward_key` / later house upgrades. | -21.60 | -17.00 | -20.39 | -3.10 | 0.89s | [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactMining_001.ogg` (CC0 1.0); [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactBell_heavy_000.ogg` (CC0 1.0); Gold ward partials and a short choir lift (original, CC0) |
| `defence_ward_totem_trigger_01.ogg` | Ward-totem TRIGGER (intact fires): a short protective ward pulse when the totem engages a raider. Gold tick and a soft push — not a pain-tone siren, not a jump-scare. | -22.70 | -18.60 | -19.93 | -4.10 | 0.55s | [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactBell_heavy_002.ogg` (CC0 1.0); Gold ward pulse and short whoosh (original, CC0) |
| `defence_ward_totem_hit_damaged_01.ogg` | Ward-totem HIT, DAMAGED: a blow that leaves the totem in Squid’s damaged art state. Stone cracks, the gold ward wavers, it stays lit. Lighter than break. | -22.20 | -18.30 | -19.95 | -3.60 | 0.59s | [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactMining_002.ogg` (CC0 1.0); [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactPlate_light_000.ogg` (CC0 1.0); Thump and wavering gold ward (original, CC0) |
| `defence_ward_totem_break_01.ogg` | Ward-totem BREAK: the pillar splits and the gold ward goes out (Squid’s broken art state). Stone rubble and a falling ward tone, no gore, no siren. | -20.40 | -16.20 | -19.98 | -4.70 | 1.01s | [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactMining_000.ogg` (CC0 1.0); [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactMining_003.ogg` (CC0 1.0); Dying gold ward and falling partial (original, CC0) |
| `defence_barricade_arm_01.ogg` | Barricade ARM (intact): posts are planted and the brace settles. Plank language, same as the starter house. Play when the barricade is placed. Passive defence — there is no trigger/fire event. | -22.00 | -17.60 | -20.00 | -4.80 | 0.70s | [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactWood_heavy_000.ogg` (CC0 1.0); [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactWood_medium_003.ogg` (CC0 1.0); [RPG Audio (Kenney)](https://kenney.nl/assets/rpg-audio) `footstep00.ogg` (CC0 1.0); Planting thump (original, CC0) |
| `defence_barricade_hit_damaged_01.ogg` | Barricade HIT, DAMAGED: a blow that leaves the barricade in Squid’s damaged art state. Heavy plank hit and short splinters; it still holds. Lighter than break. | -22.10 | -18.60 | -19.92 | -5.80 | 0.55s | [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactWood_heavy_003.ogg` (CC0 1.0); [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactWood_light_001.ogg` (CC0 1.0); Thump and splinter grit (original, CC0) |
| `defence_barricade_break_01.ogg` | Barricade BREAK: the plank brace collapses (Squid’s broken art state). Heavier debris than the damaged hit, no gore. | -20.30 | -16.20 | -20.04 | -5.10 | 1.00s | [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactWood_heavy_002.ogg` (CC0 1.0); [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactWood_heavy_004.ogg` (CC0 1.0); [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactWood_medium_000.ogg` (CC0 1.0); [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactWood_light_003.ogg` (CC0 1.0); Deep thump and longer splinter debris (original, CC0) |

### Raid

| File | What it is | I (LUFS) | max M | active | TP (dBTP) | Dur | Sources |
|---|---|---:|---:|---:|---:|---:|---|
| `raid_warning_horn.ogg` | House-raid warning horn. A low two-note call (not a pain-tone siren). Play when a raid is announced on a Classic/frequency>0 world. Raiders are Pitchurn and Cinderhide reskins. | -19.90 | -18.70 | -20.89 | -6.80 | 1.94s | Dark brass-like horn, two falling notes, short hall echo (original, CC0) |
| `raid_approach.ogg` | Raider APPROACH: 10 s distant-to-near build under the readable house-raid warning (WORLD_CREATION §3.9). Opens with a distant bell (the doc pairs the warning banner with a distant bell, not a siren). Footfalls and sparse ember/ceramic of Pitchurn and Cinderhide reskins draw nearer. No loop — the warning is a 10 s one-shot. No camera shake, no alarm. | -22.30 | -14.90 | -22.18 | -3.00 | 10.00s | [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactBell_heavy_001.ogg` (CC0 1.0); [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `footstep_wood_000.ogg` (CC0 1.0); [RPG Audio (Kenney)](https://kenney.nl/assets/rpg-audio) `footstep00.ogg` (CC0 1.0); Night air bed, ember crackle, ceramic ping, time-varying distance filter (original, CC0) |
| `raid_warning_banner.ogg` | Raid WARNING BANNER: soft HUD sting at the start of the 10 s readable warning. Pair with raid_approach (and/or the existing raid_warning_horn). Not a red-flash sting, not a siren. | -21.50 | -16.40 | -19.92 | -4.20 | 0.95s | [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactBell_heavy_004.ogg` (CC0 1.0); Low gold-dark modal triad (original, CC0) |
| `raid_door_break_plank_01.ogg` | Raid DOOR BREAK (plank) variation 1: the starter-house door is plank (tile 10, hardness 0.35). Relentless raids can break doors (`CHARACTER_CREATOR.md` §6.2). Wood slam, latch, short splinters — no stone, no gore. | -18.60 | -16.00 | -20.21 | -5.90 | 1.06s | [RPG Audio (Kenney)](https://kenney.nl/assets/rpg-audio) `doorClose_1.ogg` (CC0 1.0); [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactWood_heavy_000.ogg` (CC0 1.0); [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactWood_medium_001.ogg` (CC0 1.0); [RPG Audio (Kenney)](https://kenney.nl/assets/rpg-audio) `metalLatch.ogg` (CC0 1.0); Sub thump and wood splinter grit (original, CC0) |
| `raid_door_break_plank_02.ogg` | Raid DOOR BREAK (plank) variation 2: the starter-house door is plank (tile 10, hardness 0.35). Relentless raids can break doors (`CHARACTER_CREATOR.md` §6.2). Wood slam, latch, short splinters — no stone, no gore. | -19.30 | -15.80 | -20.03 | -5.10 | 1.06s | [RPG Audio (Kenney)](https://kenney.nl/assets/rpg-audio) `doorClose_2.ogg` (CC0 1.0); [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactWood_heavy_001.ogg` (CC0 1.0); [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactWood_medium_002.ogg` (CC0 1.0); [RPG Audio (Kenney)](https://kenney.nl/assets/rpg-audio) `metalLatch.ogg` (CC0 1.0); Sub thump and wood splinter grit (original, CC0) |
| `raid_wall_break_plank_01.ogg` | Raid WALL BREAK (plank) variation 1: starter-house walls are the same plank as the door (`BIOMES_WORLDGEN.md` §4). Heavier than the door break, longer debris. Docs list no other house-wall material, so no cutstone/stone variant is shipped. | -20.10 | -16.00 | -21.17 | -5.20 | 1.45s | [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactWood_heavy_002.ogg` (CC0 1.0); [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactWood_light_000.ogg` (CC0 1.0); Deeper sub thump and longer splinter debris (original, CC0) |
| `raid_wall_break_plank_02.ogg` | Raid WALL BREAK (plank) variation 2: starter-house walls are the same plank as the door (`BIOMES_WORLDGEN.md` §4). Heavier than the door break, longer debris. Docs list no other house-wall material, so no cutstone/stone variant is shipped. | -20.00 | -16.00 | -21.13 | -5.90 | 1.45s | [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactWood_heavy_003.ogg` (CC0 1.0); [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactWood_light_000.ogg` (CC0 1.0); Deeper sub thump and longer splinter debris (original, CC0) |
| `raid_end.ogg` | Raid END (relief / victory): the house is held and the raid is over. Kind, ceremonial settle — not a martial fanfare, not a jump-scare. No loss / raid-failed variant: the design docs have no raid-lost state. | -20.00 | -17.60 | -20.88 | -7.30 | 2.94s | [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactBell_heavy_002.ogg` (CC0 1.0); [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactBell_heavy_000.ogg` (CC0 1.0); Warm low choir swell, settled bells (original, CC0) |
| `raid_lost.ogg` | Raid LOST: a sombre, not harsh sting when the house core or chest is looted. Falling minor choir, a soft lid, the dim core going out. No siren, no jump-scare, no red-flash sting. Pair as the loss counterpart to raid_end (relief/victory). Design docs still have no written raid-lost state — this file is per the pack 4 brief. | -19.90 | -16.30 | -20.73 | -6.80 | 3.38s | [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactWood_medium_002.ogg` (CC0 1.0); [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactBell_heavy_003.ogg` (CC0 1.0); Low minor choir swell, dim core tone, falling partial (original, CC0) |
| `raid_door_break_stone_01.ogg` | Raid DOOR BREAK (stone) variation 1: a later house-upgrade / cutstone door (not the plank starter door). Masonry slam, stone latch, short rubble. Distinct from raid_door_break_plank_*. | -19.90 | -15.50 | -19.92 | -3.80 | 1.15s | [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactMining_000.ogg` (CC0 1.0); [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactMining_002.ogg` (CC0 1.0); [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactPlate_medium_000.ogg` (CC0 1.0); [RPG Audio (Kenney)](https://kenney.nl/assets/rpg-audio) `metalLatch.ogg` (CC0 1.0); Sub thump and stone grit (original, CC0) |
| `raid_door_break_stone_02.ogg` | Raid DOOR BREAK (stone) variation 2: a later house-upgrade / cutstone door (not the plank starter door). Masonry slam, stone latch, short rubble. Distinct from raid_door_break_plank_*. | -19.90 | -15.00 | -19.48 | -4.20 | 1.16s | [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactMining_001.ogg` (CC0 1.0); [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactMining_003.ogg` (CC0 1.0); [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactPlate_medium_001.ogg` (CC0 1.0); [RPG Audio (Kenney)](https://kenney.nl/assets/rpg-audio) `metalLatch.ogg` (CC0 1.0); Sub thump and stone grit (original, CC0) |
| `raid_wall_break_stone_01.ogg` | Raid WALL BREAK (stone) variation 1: a later house-upgrade / cutstone wall. Heavier than the stone door, longer masonry debris. Distinct from raid_wall_break_plank_*. | -19.90 | -15.60 | -20.77 | -5.90 | 1.45s | [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactMining_001.ogg` (CC0 1.0); [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactPlate_heavy_000.ogg` (CC0 1.0); Deeper sub thump and longer stone debris (original, CC0) |
| `raid_wall_break_stone_02.ogg` | Raid WALL BREAK (stone) variation 2: a later house-upgrade / cutstone wall. Heavier than the stone door, longer masonry debris. Distinct from raid_wall_break_plank_*. | -19.90 | -15.80 | -20.95 | -5.80 | 1.45s | [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactMining_002.ogg` (CC0 1.0); [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactPlate_heavy_001.ogg` (CC0 1.0); Deeper sub thump and longer stone debris (original, CC0) |

### Lights

| File | What it is | I (LUFS) | max M | active | TP (dBTP) | Dur | Sources |
|---|---|---:|---:|---:|---:|---:|---|
| `torch_place.ogg` | Torch PLACE: a wood-and-ember tap when a torch is set on a floor (torch_ground) or a wall (torch_wall). Foley bus. Short, not a fire spell, not a flicker loop. | -24.70 | -21.10 | -20.01 | -5.20 | 0.31s | [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactWood_light_001.ogg` (CC0 1.0); Short ember crackle tap (original, CC0) |
| `candle_place.ogg` | Candle PLACE: a soft set-down when a candle is placed on a floor or on a bed / bench / chest top. Quieter and smaller than torch_place — a muted stone/wax tick and a hint of ember, no flicker. Foley bus. | -24.50 | -24.50 | -21.90 | -5.60 | 0.22s | [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactSoft_medium_001.ogg` (CC0 1.0); [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactPlate_light_004.ogg` (CC0 1.0); Tiny ember tick (original, CC0) |
| `torch_crackle.ogg` | Torch CRACKLE (optional): a very quiet seamless ember bed. Play only when Comfort / Settings "Flame flicker" (`light_flicker`) is on — that toggle is default off and only swaps a 1 px lean every 0.7 s; this loop must not pulse on that 0.7 s. Light energy never changes. Mute if the player turns flicker off. Targeted well under −20 so it sits under torch_place and the room. Foley or a quiet SFX bus. Godot: Loop = On, then Reimport. | -28.20 | -27.40 | -28.19 | -15.30 | 7.30s | Sparse irregular ember ticks on a faint warm hiss, no regular pulse (original, CC0) |
| `torch_pack.ogg` | Torch PACK: a soft pick-up when a placed torch is packed (0.8 s hold-interact, `RaidDirector`). Pairs with `torch_place` (wood and a short ember snuff). Level-matched to `pack_up` (active −21.2). Foley bus. Play at pack complete, not during the hold. | -22.20 | -20.10 | -21.22 | -3.20 | 0.51s | [RPG Audio (Kenney)](https://kenney.nl/assets/rpg-audio) `cloth1.ogg` (CC0 1.0); [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactWood_light_003.ogg` (CC0 1.0); Rising lift whoosh and a short ember snuff (original, CC0) |
| `candle_pack.ogg` | Candle PACK: a soft pick-up when a placed candle is packed (0.8 s hold-interact). Pairs with `candle_place` — smaller, wax-and-stone, a hint of ember. Level-matched to `pack_up` (active −21.2) even though candle_place sits a little under torch_place. Foley bus. Play at pack complete, not during the hold. | -25.20 | -22.70 | -21.47 | -3.20 | 0.30s | [RPG Audio (Kenney)](https://kenney.nl/assets/rpg-audio) `cloth4.ogg` (CC0 1.0); [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactSoft_medium_002.ogg` (CC0 1.0); [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactPlate_light_002.ogg` (CC0 1.0); Rising lift whoosh and a tiny ember snuff (original, CC0) |

### Back walls

| File | What it is | I (LUFS) | max M | active | TP (dBTP) | Dur | Sources |
|---|---|---:|---:|---:|---:|---:|---|
| `backwall_place_wood.ogg` | Back-wall PLACE (wood): a quiet panel set when a wood back wall is put up (R / PUT). No collision — decorative layer only. About 5 dB under pack_place / front-wall place (target −25 LUFS). Foley bus. | -27.90 | -27.90 | -24.97 | -9.70 | 0.21s | [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactWood_light_002.ogg` (CC0 1.0); [RPG Audio (Kenney)](https://kenney.nl/assets/rpg-audio) `bookPlace3.ogg` (CC0 1.0); Light thump (original, CC0) |
| `backwall_place_stone.ogg` | Back-wall PLACE (stone): a quiet masonry set when a stone back wall is put up. About 5 dB under pack_place_stone. Foley bus. | -28.40 | -24.00 | -24.94 | -5.60 | 0.50s | [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactMining_004.ogg` (CC0 1.0); [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactPlate_light_001.ogg` (CC0 1.0); Light thump (original, CC0) |
| `backwall_remove_wood.ogg` | Back-wall REMOVE (wood): a quiet lift when a wood back wall is taken down (hold F / DIG on an empty cell; the item returns). About 5 dB under pack_up. Not a break or a raid hole. Foley bus. | -30.80 | -28.20 | -26.62 | -7.20 | 0.28s | [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactWood_light_000.ogg` (CC0 1.0); [RPG Audio (Kenney)](https://kenney.nl/assets/rpg-audio) `cloth2.ogg` (CC0 1.0); Short lift whoosh (original, CC0) |
| `backwall_remove_stone.ogg` | Back-wall REMOVE (stone): a quiet masonry lift when a stone back wall is taken down (item back). About 5 dB under pack_up_stone. Not a wall-break. Foley bus. | -29.10 | -26.50 | -27.50 | -7.60 | 0.48s | [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactMining_002.ogg` (CC0 1.0); [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactPlate_light_003.ogg` (CC0 1.0); Short lift whoosh (original, CC0) |

### Housing inspect

| File | What it is | I (LUFS) | max M | active | TP (dBTP) | Dur | Sources |
|---|---|---:|---:|---:|---:|---:|---|
| `room_valid.ogg` | Room VALID: a very soft single tone when inspect (I / bench / pause Check room) finds a valid room (`ARCHITECTURE.md` housing). Not a chime fanfare, not a chord, not a sting. Play once when the result first becomes "Valid room" — do not retrigger on the 0.5 s re-check while the player stays inside. UI bus. Targeted softer than a UI click. | -26.60 | -22.70 | -23.90 | -13.50 | 0.55s | Single 392 Hz tone with a soft attack and a quiet octave body (original, CC0) |

### Ice / Frost

| File | What it is | I (LUFS) | max M | active | TP (dBTP) | Dur | Sources |
|---|---|---:|---:|---:|---:|---:|---|
| `footstep_ice_01.ogg` | Ice FOOTSTEP variation 1: a short crisp step on ICE (friction 0.15). Light crust, not a heavy boot, not a glass smash. Foley bus. | -23.60 | -23.60 | -19.96 | -5.00 | 0.18s | [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactSoft_medium_000.ogg` (CC0 1.0); Ice-crust ticks and a light thump (original, CC0) |
| `footstep_ice_02.ogg` | Ice FOOTSTEP variation 2: a short crisp step on ICE (friction 0.15). Light crust, not a heavy boot, not a glass smash. Foley bus. | -23.50 | -23.50 | -19.95 | -5.90 | 0.18s | [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactSoft_medium_001.ogg` (CC0 1.0); Ice-crust ticks and a light thump (original, CC0) |
| `footstep_ice_03.ogg` | Ice FOOTSTEP variation 3: a short crisp step on ICE (friction 0.15). Light crust, not a heavy boot, not a glass smash. Foley bus. | -23.60 | -23.60 | -19.98 | -5.50 | 0.18s | [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactSoft_medium_002.ogg` (CC0 1.0); Ice-crust ticks and a light thump (original, CC0) |
| `footstep_ice_04.ogg` | Ice FOOTSTEP variation 4: a short crisp step on ICE (friction 0.15). Light crust, not a heavy boot, not a glass smash. Foley bus. | -23.50 | -23.50 | -19.95 | -4.90 | 0.18s | [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactSoft_medium_003.ogg` (CC0 1.0); Ice-crust ticks and a light thump (original, CC0) |
| `ice_slide.ogg` | Ice SLIDE: a quiet seamless loop while the player slides on ICE (friction 0.15). Soft hiss and a faint scrape, no howl, no pulse, no sudden swell. Lives in sfx/ (Foley), not the biome folder. Targeted quieter than the footstep one-shots so it sits under gait. Godot: Loop = On, then Reimport. Start on slide, fade out when traction returns. | -24.40 | -23.60 | -24.36 | -12.70 | 6.50s | Smooth pink hiss and a faint mid scrape, no events (original, CC0) |
| `thin_ice_crack.ogg` | Thin-ice CRACK: a soft frozen-pond crack when stepping onto thin pond ice. Not a full break, not a jump-scare, not a splash. Foley bus. Play once on first step onto a thin-ice cell. | -22.70 | -20.70 | -20.14 | -8.60 | 0.35s | A few high ice ticks and a short crust crackle (original, CC0) |
| `ice_form.ogg` | Ice FORM: a soft crystallize when Rime Wall places its ice tiles (`Spells._ice_wall`). The card's own `spell_frost` cast still plays — this is the wall rising, not a second spell sting, and it has no sparkle shimmer. Foley bus (`ice_`). Targeted a couple dB under −20 so it sits under the frost cast. Play when the vertical wall is first set (height 3, freeze 1.6 s, then a ledge). | -23.60 | -21.20 | -22.05 | -8.90 | 0.49s | Rising mid freeze, a soft lock-in thud, and muted mid crystallize ticks — no sparkle (original, CC0) |
| `ice_melt.ogg` | Ice MELT: a gentle drip and hiss when temporary ICE expires (`World._process`, one cue per batch). Plays both when a Rime Wall collapses into its ledge (~1.6 s) and when that ledge finally melts (12 s, or 20 s on cue). Soft, not a fail sting, not a splash. Foley bus. | -21.30 | -20.10 | -21.06 | -11.80 | 0.93s | Soft mid hiss and a few irregular water drips (original, CC0) |
| `ice_break.ogg` | Ice BREAK: a crisp shatter when the player mines an ICE tile (Rime Wall or pond ice). Not harsh, not a jump-scare, and distinct from `thin_ice_crack` (that one is a soft frozen-pond surface crack on a first step). Fallback was `block_break`. Foley bus. Authored at −20 LUFS; do not expect the +3.5 dB that `block_break` has in sfx.json. | -22.40 | -20.60 | -20.00 | -10.20 | 0.35s | [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactGlass_light_002.ogg` (CC0 1.0); [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactSoft_medium_003.ogg` (CC0 1.0); A short ice-block body and a mid-high shard cluster (original, CC0) |

### Ambience

| File | What it is | I (LUFS) | max M | active | TP (dBTP) | Dur | Sources |
|---|---|---:|---:|---:|---:|---:|---|
| `ambience/ashwood_loop.ogg` | Ashwood surface loop: burnt woodland under a violet-to-ember dusk. Dry wind through charred timber, sparse residual-fire ticks, no bright birds. 60 s class, seamless. | -24.20 | -22.50 | -24.18 | -8.00 | 60.00s | Layered wind beds, sparse ember ticks, timber creaks, low dusk drone (original, CC0) |
| `ambience/cutstone_loop.ogg` | Cutstone loop: dark masonry hall / cave-ruin. Low rumble, drips with distant echoes, rare far stone ticks. Built for Cutstone caves and ruin halls (see README for the surface-vs-cave note). | -24.10 | -21.80 | -24.14 | -7.20 | 60.00s | [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactMining_000.ogg` (CC0 1.0); Brown/pink rumble and hall air, synthesized drips with 2-tap echoes, quiet nave drone (original, CC0) |
| `ambience/cutstone_surface_loop.ogg` | Cutstone ruin-SURFACE loop: fallen city at dusk (`BIOMES_WORLDGEN.md` §2.2). Terraced ruined streets, dry dusk wind, sparse masonry ticks, a rare far bell-tower, quiet gold-lock air. Drier than cutstone_loop.ogg (that one stays the masonry-hall / cave-ruin bed with drips). 60 s class, seamless, −24 LUFS. | -24.40 | -22.80 | -24.41 | -9.60 | 60.00s | [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactMining_000.ogg` (CC0 1.0); [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactBell_heavy_004.ogg` (CC0 1.0); Dry dusk wind beds, dust, masonry ticks, quiet dusk drone (original, CC0) |
| `ambience/menu_loop.ogg` | Title and character-creator menu loop: calm dark-fantasy bed, soft and gentle. Slow low pad, quiet choir swells, a rare far bell, light air. No raid urgency, no ember threat, no siren. 60 s class, seamless. Canonical level is −24 LUFS integrated (ambience standard). A music-level −18 LUFS alternate ships as menu_loop_m18.ogg. | -24.10 | -20.00 | -24.11 | -8.00 | 60.00s | [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactBell_heavy_000.ogg` (CC0 1.0); Soft dusk wind, slow D-minor pad, sparse choir swells, faint gold air (original, CC0) |
| `ambience/menu_loop_m18.ogg` | Title and character-creator menu loop, music-level alternate (target −18 LUFS integrated). Same bed as menu_loop.ogg, slightly soft-clipped so the louder gain can land closer to −18 without exceeding −3 dBTP. Prefer this if the menu should feel like music; keep menu_loop.ogg (−24) if it should sit under UI as room tone. | -18.70 | -14.80 | -18.70 | -3.30 | 60.00s | [Impact Sounds (Kenney)](https://kenney.nl/assets/impact-sounds) `impactBell_heavy_000.ogg` (CC0 1.0); Soft dusk wind, slow D-minor pad, sparse choir swells, faint gold air (original, CC0) |
| `ambience/weather_overcast_loop.ogg` | Relentless-tier OVERCAST weather loop (SLICE_GAPS §5): a very quiet grey-air bed under the biome loop. 60 s, seamless, −24 LUFS. No thunder, no rain sting, no sudden swell, no lightning, no siren, no storm alarm. No rhythmic pulse (slow 0.03 Hz breath only), so it can stay on when Settings.reduce_motion is on. The same bed may sit under ash_haze (a barely-there sift is already in the loop). Clear weather uses no extra audio. | -24.30 | -23.30 | -24.33 | -9.60 | 60.00s | Still overcast wind beds and a barely-there high sift, no events (original, CC0) |
| `ambience/frost_loop.ogg` | Frost biome loop: a 60 s seamless wind hush for the Frost reach (`ARCHITECTURE.md`). Calm, cold air, no howl, no pulse, no thunder, no storm, no sudden swell. −24 LUFS. Sit under or in place of the Ashwood bed on Frost columns. Godot: Loop = On, then Reimport. | -24.40 | -23.40 | -24.43 | -10.90 | 60.00s | Still mid-high wind hush and a faint cold sift, no events, no LFO (original, CC0) |
| `ambience/frost_cave_loop.ogg` | Frost cave loop: a 60 s seamless sparse cave drip over a cold hush, for Frost caverns (`ARCHITECTURE.md`). No howl, no pulse, no regular drip rhythm, no sparkle, no thunder. −24 LUFS. Complementary to frost_loop (low enclosure + sparse mid-high drips; scooped in the 200 Hz–2 kHz wind band) so it can sit under a crossfade without masking the surface hush. On entering a Frost cave, crossfade with frost_loop (cave in, surface out); reverse on exit. Godot: Loop = On, then Reimport. | -24.10 | -21.80 | -24.08 | -8.10 | 60.00s | Low cave enclosure, a very quiet high chamber air, and irregular sparse drips with a tight echo — no LFO, no events in the loop crossfade (original, CC0) |


## Preview

- `preview.html` — click-to-play list, grouped
- `preview_all.ogg` — montage of every **sfx** one-shot (not ambience or sfx loops) with 0.40 s gaps
- `preview_cues.txt` — cue list for that montage
- Ambience and sfx loops can be auditioned from `preview.html` (or `../ambience/*.ogg` for the biome beds)

## Processing

Mixed in float at 48 kHz, trimmed and faded (loops are crossfaded instead), gain-staged toward the loudness target, true-peak capped, encoded with ffmpeg `libvorbis -q:a 5`. Loudness checked with ffmpeg `ebur128=peak=true`. Loop seams were tested by concatenating each loop three times and measuring the join.
