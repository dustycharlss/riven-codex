# Batch 9 progress: HD preview (branch `hd-preview`, never merged, never live)

Master, the live web root and the v0.2.0-beta-android release stay untouched. Branch commits are pushed after each sub-step.

## 0) Squid spec
- 2x spec written: `docs/design/batch9_squid_2x_spec.md`.
- The executor has no SendToAgent tool, so it could not message Squid. **Parent: send Squid (93db5752-0582-44ce-bc96-d83baab90d45) the spec file text, priority true.**

## 1) Engine resolution: engine side done (fallback art), commit be77685d + gates
- `project.godot`: viewport 1280x720 (was 640x360), stretch `viewport` + integer scale kept (pixel-perfect upscale to the screen).
  New settings `riven/render/canvas_scale=2.0` and `riven/render/art_scale=2`.
- `scripts/render/hd.gd` (`HD`): the camera zoom equals canvas_scale (a render scale: the same tiles on screen, all world units,
  speeds, the 150 px/s follow cap, look-ahead and pixel snap unchanged in old units); the 8 CanvasLayers (backdrop, highlight cap,
  weather, UI, touch, raid / arena UIs) are scaled by it, so every HUD / panel layout keeps its 640x360 numbers and 40 px targets
  (80 device px at 1280x720). Text is drawn at 2x (crisp, oversampled), not upscaled.
- 2x art: `HD.tex(path)` loads `assets/hd/<path>` when present and gives it a size override of the 1x size, so draws, regions,
  9-slices and atlas grids keep 1x numbers and every 2x pixel shows. No 2x file = the 1x file, nearest-neighbour (2x2 blocks).
  A 2x diffuse pairs only with a 2x `_n` / `_e` (else flat / no glow). Hooked in `RenderFX.load_lit` / `load_emissive`.
- Touch input is divided by canvas_scale before the layout checks; web smoke button centres use the canvas transform.
- With fallback art only, the forest shot at 1280x720 is pixel-identical to the 640x360 shot upscaled 2x nearest (0 px differ).
- Tests 837/837 (zoom checks now expect `HD.zoom()`; injected touches / clicks are in viewport px). CHECK PASS.
- New gate limits (docs): HUD cover overview limit 22,141 px -> 88,564 px at 2x (same 9.61 % of the screen; scaled by
  canvas_scale squared in `tools/check_hud_cover.sh`). Measured 86,924 (= 21,729 x 4 within text antialiasing). Touch reported
  200,920 vs 123,692. Highlights OK at 1280x720, max 246. Shots are 1280x720.

