# Live release notes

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
