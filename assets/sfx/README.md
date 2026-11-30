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

The two biome beds in `../ambience/` are **seamless loops**. Godot 4 does **not** auto-loop Ogg Vorbis. After you drop them in the project, select each `.ogg` in the FileSystem dock and in the **Import** tab set **Loop = On**, then Reimport. If you play them from code, `AudioStreamOggVorbis.loop` must be true. Do not trim or fade the files again or the loop points will click.

## Suggested Godot 4 buses

| Bus | Role |
|---|---|
| **Master** | Output |
| **SFX** | Parent for gameplay one-shots |
| **Combat** | `hit_*`, `enemy_hit`, `parry_*`, `dodge_*`, `jump_dodge`, `tell_*` |
| **Spells** | `card_cast`, `spell_*` |
| **Foley** | `card_draw`, `pickaxe_*`, `block_break`, `item_pickup` |
| **Voice** | `enemy_*` idle / bark / hurt / death / effort, and boss intro / stagger / death vocals |
| **Boss** | `boss_embercantor_*` (tells, downbeat, phase changes). Child of SFX; can sit a touch dryer than Spells. |
| **Ambience** | `ashwood_loop`, `cutstone_loop` — target ‑24 LUFS already, so the bus can sit near 0 dB |
| **UI** | `ui_click`, `raid_warning_horn` (sibling of SFX so combat ducking does not swallow them) |

Telegraph stingers (`tell_parry`, `tell_dodge`, `tell_jump`) should stay readable over combat — do not duck them as hard as foley.

## Downbeat Cue — mapping to `BOSS_01.md`

All timings at **60 fps**. `staff_downbeat` is the parry-answer staff attack.

| Phase | Windup | Gold-bar hint | Active start | Downbeat Cue window |
|---|---|---|---|---|
| 1 Processional | 0.667 s / **40 f** | **Frame 20** of windup = **0.333 s** | Frame 40 = 0.667 s | Spell *resolve* (end of `cast_time` 0.45 s / 27 f) within **±6 f (±0.100 s)** of active start |
| 2 Glass Oratory | 0.567 s / **34 f** | Still **frame 20** of windup = **0.333 s** (see ambiguity below) | Frame 34 = 0.567 s | Same ±6 f of active start |
| 3 Open Furnace | 34 f (same as phase 2) | Same as phase 2 | Frame 34 | Same |

**Files and when to play them**

1. Windup start → `boss_embercantor_tell_staff_downbeat.ogg` (rising staff, diamond). One file for all phases.
2. Windup **frame 20** → `boss_embercantor_downbeat_hint.ogg`. This is the gold conductor-bar pulse (`#ffe08a`). A soft tick, not a flinch. The doc calls it a *hint*, not a forced cue.
3. Active start → `boss_embercantor_staff_downbeat.ogg`. The attack impact: a **low, short wood-and-bell hit, not a scream** (doc sound note).
4. If the player's spell resolve falls in the ±6 f window → also play `boss_embercantor_downbeat_cue.ogg` and grant **+20 poise damage** and **+1 Charge**. Missed or unused casts keep their live base effect. This is a second, boss-side window — do not auto-succeed the card's own 0.07 s cue unless `Settings.assist_auto_cue` is on.

To land a resolve on active start in phase 1, the player must *begin* a 27 f cast around windup frame 13 (window: start of cast in frames **7–19** of the 40 f windup). The gold tick at f20 is just after that window's end, so it confirms the tempo more than it starts the press. That is how the doc is written; we did not move the tick.

**Ambiguity (phase 2/3):** the doc says phase 2 downbeat is "same as phase 1, slightly faster" and does not retarget the gold bar. We kept the hint at **frame 20 of windup** (still 0.333 s), which in a 34 f windup is closer to the hit (14 f / 0.233 s before active, vs 20 f / 0.333 s in phase 1). If Fern prefers a scaled tick (f17 of 34 f, same 50% mark), play the same hint file at that frame instead — do not bake it into the tell.

Phase transitions (90 f / 1.5 s): `boss_embercantor_phase_change_oratory.ogg` (1→2, shutters rise) and `boss_embercantor_phase_change_furnace.ogg` (2→3, furnace opens). Slow choir swell, not a jump-scare sting.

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

## Cutstone ambience note

`BIOMES_WORLDGEN.md` §2.2 describes Cutstone as **terraced ruined streets / a fallen city, not a cave biome**. The audio brief asked for a Cutstone loop of **dark cave: drips, low rumble, distant echoes**. `cutstone_loop.ogg` is a **masonry-hall / cave-ruin** bed (rumble, drips, echoes, rare far stone ticks, a quiet nave drone) so it works in Cutstone blob caverns and ruin halls. It is a little wetter than a dry street at dusk. If a dry surface bed is wanted later, that would be a second loop.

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


## Preview

- `preview.html` — click-to-play list, grouped
- `preview_all.ogg` — montage of every **sfx** one-shot (not the long ambience loops) with 0.40 s gaps
- `preview_cues.txt` — cue list for that montage
- Ambience loops can be auditioned from `preview.html` or directly as `../ambience/*.ogg`

## Processing

Mixed in float at 48 kHz, trimmed and faded (loops are crossfaded instead), gain-staged toward the loudness target, true-peak capped, encoded with ffmpeg `libvorbis -q:a 5`. Loudness checked with ffmpeg `ebur128=peak=true`. Loop seams were tested by concatenating each loop three times and measuring the join.
