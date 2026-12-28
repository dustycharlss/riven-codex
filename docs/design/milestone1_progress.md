# Milestone 1 progress (hd-preview only)

Dec 28, 2026. Dustin (via Chaz): "Get it going, those are good ideas." Preview only on `/preview/hd/`; master and the live root are untouched.

## 1. Spell deckbuilding x exploration

### Utility cards (`data/cards.json`, `scripts/systems/utility_spells.gd`, `scripts/systems/milestone_fx.gd`)
- [x] **Ore Pulse** (`ore_pulse`, arcane, cost 1): marks ember ore and palegleam within 6 tiles (8 cued) for 6 s (9 s cued).
  Steady dim brass outline (176,146,92) and a 22 % fill. `MilestoneFx` is unshaded at z 3, above DarkWalls (z 1), so buried ore reads and cave tint / torchlight never change it. No pulse, no fade; it redraws only on change.
- [x] **Stone Bridge** (`stone_bridge`, arcane, cost 2): 4 temporary stone tiles (5 cued; clamped 3-5) on the row under the feet, starting at the first gap ahead. Crumbles after 12 s (18 s cued). Mining one crumbles it with no drop; the prior edit record is restored.
  Never overwrites a block and refuses the house lot and raid lanes (lot +/- raider spawn distance), house cells, built rooms, arenas, pools, fixtures, plots, herbs, raid pieces, chests, POI props, foes and traders.
- [x] **Short Blink** (`short_blink`, gale, cost 1): 64 px step (80 cued) along the held direction or facing, 1.5 s cooldown.
  Walks the path in 2 px steps and stops before any solid cell, blocking raid piece or world edge. No camera calls: the rig keeps its <= 150 px/s follow, zoom 1, no shake, no flash.

### Combos (`scripts/systems/spell_combos.gd`)
Play the opener, then the finisher within 3.0 s. Buffs and utility cards never take part.
- [x] **Shatter** frost -> arcane: 12 x scale bonus damage on the nearest foe ahead.
- [x] **Gust** fire -> gale: wider push over every foe ahead, spreads Burn.
- [x] **Chain** shadow -> frost: hits the nearest foe, then chains to nearby foes (110 px jumps).
- Scale = 0.5 + 1.0 x focus x size weight. Focus = 2 x min(opener cards, finisher cards) / deck size. Size weight is 1.0 at 15-25 cards and falls to 0.25 at 100. A focused 20-card deck gets 1.5x; a 100-card pile about 0.6x.

### Exploration loot (`scripts/systems/spell_loot.gd`)
- [x] Pages are one of the 3 utility cards or a rare card (guard_breaker, rift_step, flare_thrust, red_hour, vein_draw, star_fall), preferring unknown pages.
- Odds: cave chest 25 %, deep chest 45 %, cabin 60 %, vault 100 %, shrine 100 %, fishing 3 % (6 % bait, 10 % lode), Embercantor 100 %.
- Chest pages roll when opened; fishing pages come on top of the catch; the Embercantor leaves a page pickup on the nave floor that persists in the save.

## 2. Underground points of interest (`scripts/systems/pois.gd`, `scripts/entities/poi_prop.gd`)
- [x] **Ruined cabin**: plank shell, broken roof, crate and a loot chest (25-45 gulth, wood, torches).
- [x] **Spell shrine**: cutstone shell, shrine with a guaranteed spell page.
- [x] **Trapped vault**: cutstone shell, two spike plates with a steady telegraph. Stepping on one fills a bar over 1.0 s, then it fires once (8 damage). Chest: 90-130 gulth, ember bars and ore, a recipe, a guaranteed page.
- [x] **Townsfolk chamber**: the caged Delver. Freeing them adds `delver` to the town roster; they move into a valid room at dawn like the other townsfolk.
- Safety: rooms only carve into natural ground beside an existing cave floor; existing cave air is never filled; the footprint plus a 2-column margin stays in one biome band; the house lot, spawn, arenas, water, props and chests are avoided. Room floors are kept dry (no still-water basin) and cabin / shrine / vault get a look-only backdrop.
- State lives in `World.opened_chests` (`poi:<kind>:<x,y>`, `page:<id>:<x,y>`), so saves need no new field.
- [x] `GEN_VERSION` 12 -> 13 (own `pois` stream). Seed 4242 Medium Classic (Settled, tier 0): `b258fe856eab525062b04ce715b39aa8` (v12 was `d947c588ee32504d694fc06a5bcda10f`).
  Also 4242 Medium tier 1 `30c217c62d36fa664ee8db040cd7bdb9`, 777 Large tier 1 `2667c52fad3a8404408d1157647968e9`, 42 Small tier 2 `b4361b78b3cb1f83f6155cbf4b453547`.
  v11 and v12 worlds keep their terrain and get no rooms.

## 3. Smart-cursor touch mode (`scripts/systems/smart_cursor.gd`)
- [x] 40x40 touch toggle under LOOK (centre 472,72), also in the pause menu's touch page. Saved as `Settings.smart_cursor`, off by default.
- Mining: the next diggable block along the movement / aim direction within reach (a 2-tall tunnel sideways, the column above or below vertically). Keeps a block already started.
- Torches: the nearest valid dark slot within reach by RaidDirector's torch rules (dark = no light within 4 tiles), preferring beside the hero.
- USE digs or places at the smart target. Mouse aim keeps the normal cursor.

## Screenshots
`docs/shots/render/milestone1/` (960x540 JPEG). Scenes in `tools/shot_director.gd`: `m1_poi --poi=cabin|shrine|vault|rescue [--arm]`, `m1_smart [--torch]`, `m1_utility --card=ore_pulse|stone_bridge`.

## Squid art list: Milestone 1 polish
Placeholders come from `tools/milestone1_placeholders.py`. Replace in place: 2x under `assets/hd/`, 1x twin under `assets/`. Every channel <= 246, steady, no `_e`.

| ID | 2x path | 2x px | 1x px |
|---|---|---|---|
| ore_pulse chip | assets/hd/cards/chips/chip_ore_pulse.png | 128x80 | 64x40 |
| ore_pulse art | assets/hd/cards/art/art_ore_pulse.png | 136x104 | 68x52 |
| ore_pulse icon | assets/hd/icons/ore_pulse.png | 64x64 | 32x32 |
| stone_bridge chip | assets/hd/cards/chips/chip_stone_bridge.png | 128x80 | 64x40 |
| stone_bridge art | assets/hd/cards/art/art_stone_bridge.png | 136x104 | 68x52 |
| stone_bridge icon | assets/hd/icons/stone_bridge.png | 64x64 | 32x32 |
| short_blink chip | assets/hd/cards/chips/chip_short_blink.png | 128x80 | 64x40 |
| short_blink art | assets/hd/cards/art/art_short_blink.png | 136x104 | 68x52 |
| short_blink icon | assets/hd/icons/short_blink.png | 64x64 | 32x32 |
| smart toggle off | assets/hd/touch/single/btn_smart_normal.png, btn_smart_pressed.png | 80x80 | 40x40 |
| smart toggle on | assets/hd/touch/single/btn_smart_on_normal.png, btn_smart_on_pressed.png | 80x80 | 40x40 |
| smart reticle (mine) | assets/hd/ui/cursor_smart_mine_32.png | 64x64 | 32x32 |
| smart reticle (torch) | assets/hd/ui/cursor_smart_torch_32.png | 64x64 | 32x32 |
| shrine | assets/hd/poi/shrine.png | 64x128 | 32x64 |
| shrine_used | assets/hd/poi/shrine_used.png | 64x128 | 32x64 |
| trap_telegraph | assets/hd/poi/trap_telegraph.png | 64x64 | 32x32 |
| trap_armed | assets/hd/poi/trap_armed.png | 64x64 | 32x32 |
| cabin_crate | assets/hd/poi/cabin_crate.png | 64x64 | 32x32 |
| rescue_cage | assets/hd/poi/rescue_cage.png | 64x128 | 32x64 |
| card_pickup | assets/hd/poi/card_pickup.png | 64x64 | 32x32 |

- Chips: keep the top 24-26 px (2x) clear for the title plate, like the live chips. Frames reuse `frame_arcane` / `frame_gale`.
- Props are bottom-anchored on the floor cell. rescue_cage is drawn over the Delver, so leave gaps between the bars.
- Toggle: round touch-button family (btn_inspect frame); the on state is a steady brass rim and filled centre.
- Optional: the Delver's own strips at `assets/hd/npc/delver/` matching wortstill (160x144 frames at 2x, pivot 80,128; idle 6, talk 6, shop_open 5, shop_loop 4, defend 4, cast 6, kneel_down 6, downed 4, each with `_n`). Today it is the tinted Wortstill.
- Optional: a Stone Bridge tile look (64x64 at 2x). Today it is the stone tile with a code-drawn tint. Ore Pulse marks are code-drawn.

## Squid art list: Milestone 2 (proposal)
Two new milestone bosses around the Embercantor (540 HP, poise 80; beating it opens the third trinket slot and the Cantor Pick). Rimelock (frost cistern, 500) and Veilwick (Palefen stillvault, 520) already exist, so these take the open slots: one before the Embercantor in Ashwood, one after it in the deep caves.

1. **The Rootwarden** (`rootwarden`), before the Embercantor. An Ashwood root-and-bark warden in a reserved root hollow. About 320 HP, poise 50. Body #3a2a2a, accent #c88042 (bark and leaf ramps).
   Attacks: `bough_slam` (parry), `root_snare` (jump), `seed_volley` (dodge).
2. **The Lodekeeper** (`lodekeeper`), after the Embercantor. A deep-cave keeper of ore and dark stone, behind Emberlock / Cantor mining. About 700 HP, poise 100. Body #2e2a36, accent #d0a060 (ore brass).
   Attacks: `pick_fall` (parry), `vein_quake` (jump), `shard_sweep` (dodge).

Format follows the newest bosses (rimelock, veilwick) and Squid's 2x foe/boss pipeline:
- Paths `assets/hd/boss/<id>/<clip>.png` + `<clip>_n.png`, with 1x twins in `assets/boss/<id>/` and `assets/boss/<id>/<id>.json` in 1x units.
- Frame 192x176 at 1x = **384x352 at 2x**; pivot (96,170) = 2x (192,340); facing right; horizontal strips, no padding. Body about 120 px tall at 1x (240 at 2x).

| Clip | Frames | 2x strip | Playback |
|---|---|---|---|
| idle | 6 | 2304x352 | 6 fps loop |
| move | 8 | 3072x352 | 6 fps loop |
| parry attack | 9 | 3456x352 | W 0-3 / A 4-5 / R 6-8, tell 3 |
| jump attack | 8 | 3072x352 | W 0-2 / A 3-4 / R 5-7, tell 2 |
| dodge attack | 9 | 3456x352 | W 0-3 / A 4-5 / R 6-8, tell 3 |
| hurt | 3 | 1152x352 | 10 fps |
| stagger | 4 | 1536x352 | 4 fps loop |
| transition | 8 | 3072x352 | 5 fps |
| heart_open | 3 | 1152x352 | 5 fps |
| death | 10 | 3840x352 | 6 fps, hold last |

- Per attack `<clip>_hold_outline.png` 384x352 (steady). Jump attack `<clip>_floorline.png` 4 frames, 12 px tall at 2x (288x12 like reed_lance, or 1024x12 for a long reach).
- FX: `fx_<jump attack>.png` 5 frames of 64x128 (320x128), `fx_<dodge attack>.png` 4 frames of 192x96 (768x96). Glyphs reuse `assets/enemies/glyphs/`.
- Extras: summon chime icon `assets/hd/icons/<arena>_chime.png` and a drop material icon, 64x64; an optional reward card chip 128x80 + art 136x104 + icon 64x64.
- Style: 8-16 colours per frame, 3 flat tones per part, light top-left, 1-2 px outline (ink #120c18 bottom/right, plum #2a1e30 top/left), no dither, no `_e`, max channel 246 (live bosses keep glows <= 236), no flashing or pulsing. Tells read by shape: raised diamond for parry, dropped silhouette + floor line for jump, sideways reach for dodge.

## Gates
- Tests (`tools/test.sh`): run 1 889 passed, 0 failed; run 2 889 passed, 0 failed. 27 of them are Milestone 1 checks (`_milestone1`). Also fixed a leaked `RaidPiece.new()` in the batch 12 torch test that made test.sh exit 1.
- `check.sh`: PASS. HUD cover 87,028 <= 88,564. Touch cover (reported only) 205,856.
- `check_highlights.sh`: OK. Strict max 246 on full, mobile and low, 0 pixels over, 18 scenes per tier including m1_shrine, m1_vault, m1_rescue, m1_bridge, hud_m1_smart and hud_m1_ore.
- `tools/perf_render.sh` (5-run medians, llvmpipe, logs in `docs/perf/milestone1/`):
  - walk: full 31.80 ms, mobile 32.11 ms, low 27.78 ms = +15.6 %. The walk "PERF FAIL" is the known 16.7 ms low-tier absolute rule on llvmpipe.
  - stress: full 43.11 ms, mobile 44.89 ms, low 40.30 ms = +11.4 % (target 25 %, gate 35 %).

## Dec 28, 2026: live release
Dustin lifted the previous limits. hd-preview (HD redraw, blending, dense rock / dark walls, torches, Milestone 1) was
merged with master and released live on the web and the Android APK. Details: docs/design/live_release_notes.md.
