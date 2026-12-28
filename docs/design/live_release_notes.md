# Live release notes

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
