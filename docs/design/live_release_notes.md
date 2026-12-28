# Live release notes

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
