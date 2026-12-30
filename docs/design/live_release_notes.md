# Live release notes

## Dec 30, 2026: digging under trees, liquid physics, mining clarity

- **Digging under trees.** On touch, tapping the empty cell left by a mined block immediately placed the selected block there, which made the dirt appear to respawn. Repeated taps on a freshly dug cell no longer refill it. Mining the ground under a tree fells that tree, dropping wood, some resin and a sapling; the dug cell stays empty across ticks and save/reload.
- **Liquid physics.** Water and lava use conserved tile levels: they fall downward, spread sideways when a pool is opened, and settle. The simulation updates at most 192 active cells per step. Water adds buoyancy, slower movement and splashes; holding jump swims upward. A breath meter appears while submerged, with gradual damage when breath runs out. Lava burns. Liquid levels are saved, and older v11/v12/v13 worlds without saved liquids initialize them from existing frost pools and enclosed fishing basins.
- **Mining clarity.** Ore veins have high-contrast outlined shapes and subtle glints. Mineable blocks show a clear cursor and progressive cracks. Blocks that need a better pick, cannot be broken, or are protected show a red cursor with a lock, no cracks, a clink and sparks, and a short explanation. Splash, glint and spark effects respect Reduced Motion / Comfort.
- Screenshots from emulated Pixel 8 landscape: `docs/shots/render/phone_fixes/`.
- Full test suite run twice: 965 passed, 0 failed each time. `tools/check.sh`: PASS. Pixel 8 landscape capture: 0 console or page errors.

## Dec 28, 2026: mobile UI fixes (touch HUD, phone scaling, skin labels)

Dustin approved fixing the three mobile UI bugs found in the Pixel 8 landscape screenshots and rebuilding the live web build and the Android APK.

- **Touch HUD overlap.** On 20:9 phones the view is wider than 640x360, and the spell cards are centred in that wider view, but the touch buttons were still laid out for 640x360. The right-side sword/attack and jump buttons ended up on top of spell card [5]. The touch layout now uses the real view size, so the right cluster, menu row and smart-cursor toggle stay anchored to the right edge, and the left-handed stick, d-pad and stick zone follow the wider view too. All 5 spell cards and every touch button are separated on phone landscape at the default touch size (1.0x) and at Large (1.15x). New test: no touch button or stick-base rect intersects any spell-card rect (5- and 6-card hands, both hands, stick and d-pad) at 1.0x and 1.15x on 1280x720 and on a 20:9 phone view, and the live buttons use the real view size.
- **Phone letterboxing.** `display/window/stretch/scale_mode` changed from `integer` to `fractional` (aspect stays `expand`, nearest-neighbour filtering stays on). On Pixel 8 landscape (915x412 CSS, 2.625x DPR) the game now fills the full height and width instead of being drawn at 1x inside black borders on all four sides. The web canvas was also 1 CSS px short of the window on the right and bottom because of rounding; the web export now stretches the canvas to the full window (`html/head_include`). Touch targets on Pixel 8 landscape: a 40 px button (menu row, smart cursor) is about 45.8 CSS px (the drawn ring measures about 43.8 CSS px), a 52 px action button about 59.5 CSS px, and the 64 px jump button about 73.2 CSS px, up from about 30.5, 39.7 and 48.8 CSS px. Desktop 1280x720 is unchanged (scale 1).
- **Character Creator skin labels.** Swatch labels were cut to 7 characters and clipped to the 40 px tile, so "Warm beige", "Espresso", "Deep mahogany", "Cool olive" and "Cool rose" showed as "Warm b", "Espress", "Deep m", "Cool ol" and "Cool ro". Swatches now show the full label, and each tile widens to fit its text. New test: all 12 skin-colour labels, and every other palette label, match the full name and fit their swatch width.
- Screenshots re-captured on emulated Pixel 8 landscape: `docs/shots/render/qa_mobile/`. No console or page errors.

## Dec 28, 2026: legacy glow files removed, mobile QA pass

Dustin approved deleting the old legacy files and sending the build to test live (Dec 28, 11:42 AM CT).

- Deleted the four unused 2x glow masks and their `.import` files: `assets/hd/house/house_32_e.png`, `assets/hd/stone/stone_32_e.png`, `assets/hd/defences/defences_32_e.png`, `assets/hd/bg/caves_near_e.png`. Nothing loads them: `HD.STALE` in `scripts/render/hd.gd` already skipped them, and no scene, script or test refers to them. That list stays as a harmless guard. The 1x masks in `assets/house`, `assets/stone`, `assets/defences` and `assets/bg` are still used and were kept.
- Mobile QA on the live web build, emulated Pixel 8 landscape (915x412 CSS, 2.625x, touch):
  - No console errors and no page errors from the title through the character creator, world creation, gameplay, pause, Settings & Comfort, and four save/reload cycles.
  - Touch HUD and smart cursor: no overlap, clipping or off-screen text. The smart-cursor toggle switches its on frame. Tap targets meet the game's 40 px minimum in its 640x360 layout. On this phone the picture is drawn at 1x with black borders because of integer scaling, so the 40 px buttons measure about 30 CSS px; the Large touch size (1.15) is available in Settings.
  - Reduced Motion / Comfort turns on cleanly and greys out the Bloom and Camera shake sliders.
  - Saves survive reloads: the same character and world (same checksum) came back after each of four reloads. JS heap after garbage collection stayed flat at about 9.6 MB.
  - Frame rate was about 4 fps, but only because the QA browser draws with software graphics (SwiftShader). This does not measure phone GPU speed.
  - Progression was checked by the automated suite: character creation, world generation, underground POIs, spell combos, Rootwarden, Embercantor and Lodekeeper, plus v11/v12/v13 save compatibility. All passed.
- No runtime code or runtime asset fixes were needed, so the Android APK was not rebuilt.
- Screenshots: `docs/shots/render/qa_mobile/`.

## Dec 28, 2026: Milestone 2 and Milestone 1 art polish

Shipped to master, the live web build and the Android APK (v0.2.0-beta-android). Details in `docs/design/milestone2_progress.md`.

- **The Rootwarden** (320 HP), an early Ashwood boss. Craft a Roothollow Chime (6 wood, 2 ember resin, 3 Gulth) and use it on the Ashwood surface. Drops Heartsap Amber and a spell page.
- **The Lodekeeper** (700 HP), a deep-cave boss after the Embercantor. Craft a Deepvein Chime (3 ember bars, 4 cutstone, 4 ember ore, 10 Gulth) and use it in the deep caves. Drops Lode Crystal and a rare spell page.
- Boss chimes are listed on the bench's gear tab.
- New art for the utility cards, smart cursor, POI props and the Delver. The spellbook shows the selected card's art.
- Emissive glows on the new art; Reduced Motion / Comfort softens them.
- Existing saves keep working; world generation is unchanged.

## Dec 28, 2026: limits lifted, HD build + Milestone 1 live

Dustin (12:51 AM CT): "Remove all previous limits (visual/comfort, preview-only gate, and engine/perf gates)".

### Shipped to master, the live web build and the Android APK (v0.2.0-beta-android)
- Batch 9 full HD redraw (1280x720, 2x art)
- Batch 10 tile blending
- Batch 11 dense rock and dark walls
- Batch 12 craftable, placeable torches
- Milestone 1: utility cards, elemental combos, exploration spell loot, underground POIs (GEN_VERSION 13), smart cursor

### Limits lifted
- 246 highlight brightness cap (world shader, UI colours, themes, inline colour clamps)
- Bloom off by default: emissive bloom halos now default to 60 %
- No shake / no flash: hits, parries and damage now shake the camera and flash; enemies flash brighter on hit
- 150 px/s camera speed cap: the follow is uncapped and quicker
- Render overhead (35 %) and 16.7 ms perf gates: reported only
- HUD footprint cap (22,141 / 88,564 px): reported only
- Asset brightness ceilings in the smoke tests
- The check scripts size their virtual screen from the project viewport instead of a fixed 1280x720

### Kept as an optional setting: Reduced Motion / Comfort
Pause menu > Settings & Comfort (also on the character creator). Off by default, saved in user settings.
When on: camera follow capped at 150 px/s, no shake, no flash, no bloom, no flame flicker, and the 246 brightness cap.

### Kept
- Stability, crash, gameplay and save-compatibility tests, including older world generations
- The four unused 2x glow masks (HD.STALE) stay on disk
- The phone fallback to the low tier when frames run long
