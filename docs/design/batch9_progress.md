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


## 2) Style guide: engine side drafted (8d97e838)
- `docs/design/READABILITY_STYLE.md`: the 7 shared rules, the engine side (resolution, art scale, filtering, comfort, checks,
  planned measurable style checks), and an empty "Art side (Squid)" section for Squid.

## 3) Slice art from Squid: partial drop found
- `/workspace/assets-incoming/riven-2x/` appeared at 21:40-21:41 CST (no README yet): foes cinderhide / pitchurn / rillskulk,
  townsfolk trader, hero layers (body standard, head oval, face soft, eyes almond, hair windswept, buckle_boots, Ashiron helm /
  body / legs), all 8 clips with `_n`. 206 png, every one exactly 2x its 1x twin; palettes identical to ours; json timings
  identical (2x frame / pivot). Not in the drop yet: forest / ashwood tiles, the ashwood background, the HUD.
- `tools/apply_hd_slice.py <codex>` copies the drop into `assets/hd/` (only exact-2x png; refuses any branch but hd-preview;
  never writes to the drop).
- Loaders now going through `HD.tex`: creature / NPC / hero strips (`RenderFX.load_lit` / `load_emissive`), backdrop layers and
  sky, HUD textures and chips, list panels (UI 9-slices). Tiles: `TilesetBuilder` composes the atlas from images, so 2x tiles need
  a builder change when they arrive (not done yet).
- `CreatureArt.max_art_height` and the shot lineup stage measure art in 1x units for 2x strips.

### 3b) Full slice installed (315123f3)
- Drop now complete: + tiles (`riven_tiles_64_ashwood.png` 512x832, 97 cells with live_atlas_coords), bg 1280x720, HUD
  (ui / icons / cards), NOTES-FOR-FERN.md, STYLE-GUIDE.md, VALIDATION-2x.json (0 errors). 237 files copied to `assets/hd/`.
- Skipped (no 1x twin): `hud_gulth_24`, `hud_slot_80_*`. Only the standard body type exists at 2x (other body types use the
  1x fallback, upscaled nearest).
- Tiles: `apply_hd_slice.py` upscales the 1x sheet 2x nearest and pastes Squid's cells at live_atlas_coords x 64 into
  `assets/hd/tiles/riven_tiles_32[_n].png`; `TilesetBuilder.atlas_texture()` composes the 2x atlas (size override = 1x size).
  Bug found + fixed: TileSetAtlasSource texture padding rebuilt the 2x sheet in 1x region coords (each tile a magnified
  quarter of the wrong cell); padding is off for HD sources. No shader change needed.
- Squid's notes suggest doubling the world (TILE 64, hitboxes x2): not needed, our units stay 1x (size override).
- Tests 837/837 twice (smoke step-6 HUD cover check now accepts the canvas_scale-scaled limit); check PASS; highlights OK;
  HUD cover overview 86,746 <= 88,564.

### Shots (cb118920), docs/shots/render/batch9/, all 1280x720 (phone size); compare = before over after, 1280x1448
- before = the same commit with override.cfg (640x360, canvas_scale 1, art_scale 1), upscaled 2x nearest.
- forest_walk, hero (+ hero_close 4x crop), foes, townsperson, hud: `_before.png`, `_after.png`, `_compare.png`.

### 3c) Squid's clean re-drop (22:18 CST steering) installed
- 180 png in the drop had changed since the first copy (hero layers, cinderhide, pitchurn, trader: the "clean" pass with
  4-connected outlines, ink #120c18). Re-ran `tools/apply_hd_slice.py`: 237 copied, 0 files left differing. Slope45 2x cells
  (no stray top line) come in through the tile remap. Squid's `patches/apply_2x_preview.py` not used: our layout keeps 1x units
  (size override), so none of the x2 constants (TILE 64, hitboxes, reach, anchors, slopes, HUD positions) change.
- Hold outlines already steady: `Enemy.hold_alpha()` returns 1.0 (boss uses it too).
- After shots re-taken with this art; tests 837/837 twice, check PASS, highlights OK, max channel 246.

## 5) Perf at 2x with Squid's art (docs/perf/batch9/perf_2x_hd.log; master records restored)
- walk: full 26.75, mobile 26.36, low 20.38 ms; mobile overhead vs low 29.3 % (budget 35 %) OK. The script prints PERF FAIL
  only because low > 16.7 ms on llvmpipe software rendering (same at 2x fallback: 22.94 ms).
- stress: full 35.29, mobile 35.28, low 28.44 ms; overhead 24.1 % OK (PERF OK).
- Measured on the first slice copy; the re-drop has identical sizes and clip tables.
- New 2x limits: overhead budget unchanged 35 %; HUD cover limit = 22,141 x canvas_scale^2 = 88,564 px; shots 1280x720.

## 4) Preview publish: script written (`tools/publish_preview.sh`)
- `publish_web.sh` force-pushes a fresh gh-pages with only the live build. The preview script instead clones gh-pages, replaces
  `preview/hd/` only, aborts if anything outside `preview/` would change, pushes without force, and compares sha256 of the live
  root files over HTTP before and after. Caveat: the next live `publish_web.sh` drops `preview/` (re-run the preview script).

### 4b) Preview published (16d26f1e), 22:5x CST
- https://dustycharlss.github.io/riven-codex/preview/hd/ serves `16d26f1e hd-preview (test slice, not live)`; local + live web
  smoke PASS. gh-pages commit 9fb81c56 touches only preview/hd/ (10 files).
- Live root sha256 (index.html / .wasm / .pck / .js / version.txt) byte-identical before and after; live version.txt still
  6f0bd2b7; master still 8390b212; v0.2.0-beta-android APK untouched (78,024,689 bytes, uploaded 21:27 CST before batch 9).
  No preview APK (skipped).
- Found by the web smoke: the frontend and character creator (root Controls, no CanvasLayer) drew at 640x360 in the top-left
  quarter. Fixed with `HD.root_ui()` (old-unit layout, scale 2); the touch-target test reads scaled roots in old units.
- The 2x build's IndexedDB save sync lands later on software GL: `web_smoke.js` takes SMOKE_SYNC_MS (default 1500, preview 8000).
- Caveat: the next live `tools/publish_web.sh` force-pushes gh-pages and drops preview/; re-run `tools/publish_preview.sh`.

## Still waiting on Squid
- 2x for other body types (only `standard` exists; others fall back to 1x upscaled nearest).
- `hud_gulth_24`, `hud_slot_80_*` have no 1x twin in the live HUD (not used); tell us where they go or drop them.
- Art outside the slice (other biomes' tiles, stone/plank walls, other foes / townsfolk / armor) is the 1x fallback.

# Batch 9 FULL: whole-game 2x clean redraw (Dec 8, 06:32 CST brief; preview path only, never live)
Dustin approved the HD look ("Yes, redraw everything in this style", plain redraw: foes stay at Squid's current level).
Scope: every biome's tiles + bg, all body types, NPCs, foes, bosses, items / icons, armor, pets, mounts, furniture, HUD / UI.
No publish_web.sh, no master merge, no APK. Squid's drops win over ours (apply_hd_slice.py after every redraw run).

## F0) Plan (06:45 CST)
- No new Squid drop yet (riven-2x unchanged since 22:08 CST). So: `tools/redraw2x.py` (original code, venv
  /workspace/riven-tools-venv for scipy) redraws every 1x png into assets/hd/ by rule: calm pass (merge sub-minimum colour
  regions = no dither / noise), colour merge (fewer colours), Scale2x edge rule (more pixels, same shapes), 1 px dark outline on
  creature / item silhouettes, max channel 246. _n / _e companions follow the diffuse's Scale2x choices so they stay aligned.
  Hero layers are palette-index greys: calm only, no colour merge, no outline (layers stack).
- Skips Squid's files (assets/hd/SQUID_FILES.txt written by apply_hd_slice.py).
- Wire every remaining texture load through HD.tex (ui_skin, swatches, touch, weather, raids, chests, lights, gulth, cursors,
  base_build, glyphs, halos) and the house / palefen cells of the composed terrain atlas.

## F1) Redraw chunk 1 (a3059122, 07:3x CST)
- Squid steering 06:36: full redraw coming in 5 drops (NOTES-hero-npc-hud / -foes-bosses / -armor / -tiles-bg /
  -minions-pets-mounts-furniture). apply_hd_slice.py now maps armor/hero/layers, bosses, minions too, gated on each NOTES
  file; writes assets/hd/SQUID_FILES.txt (3,0xx files so far: hero all body types, foes, trader, HUD, ashwood tiles + bg).
- tools/redraw2x.py redrew the remaining 853 pngs (+ _n / _e companions); manifest assets/hd/REDRAW_MANIFEST.json.
  Kept 1x on purpose: light gradients (house/lights), sky bands, the user's own pickaxe Use button, palettes, LUTs.
- HUD: hud_gulth_24 = 2x of gulth/hud/hud_gulth_12 (same 1x spot = 2x (728,92)); hud_slot_80_* drawn on the selected
  slot and on filled slots (empty slots keep the thin ring: all 8 frames put the cover at 88,799 > 88,564; now 87,139).
- HD.tex textures carry resource_path = the assets/hd file (tests that check art file names still pass).
- Tests 837/837 twice; check PASS (cover 87,139); highlights OK.
- NEXT: before/after shots per biome (forest/ashwood, cutstone, cave, frost_surface, palefen) -> docs/shots/render/batch9/full/,
  perf, publish, re-apply each Squid drop when its NOTES lands.

## F2) All 5 Squid drops installed (2630ec66, 07:10 CST)
- apply_hd_slice.py: tiles/riven_tiles_64[_n] + palefen_64[_n] (full live layout x2), bg for every biome (palefen 2x only),
  armor/hero/layers, bosses/, minions/, furniture/ -> assets/hd/<path>, pets/ + mounts/ (no 1x twin, json copied), icons/,
  hud/hd/ -> assets/hd/<path>; NOTES-gated; hud/not-shipped and packed review sheets ignored. 4,300 Squid files.
- Palettes: assets/hd/player/palettes_2x.json (Squid's palette_patch_2x + armor gear swatches, ink at index 0), used by
  HeroLayers.stops4 / Gear.overlays at art scale 2 only. creator_options.json untouched, so the ivory assertion still passes.
- HeroColourCap (copied from patches/code) wired in PaperDoll (apply + set_gear; rune / gear glow twins get the same stops).
- Pets / mounts draw Squid's strips (rects stay as fallback, and at 1x); rider lift 13 / 16 px + per-frame bob from the json.
- data/summons.json body / mark = Squid's spark colours. enemies.json untouched (no hitbox doubling).
- No glow on 2x art: load_emissive drops a 1x mask under 2x art; emissive tile layer off; caves moss halo off. The 4 stale
  2x masks are kept on disk (HD.STALE, never loaded): assets/hd/{house/house_32,stone/stone_32,defences/defences_32,bg/caves_near}_e.png
  -> candidates for deletion (needs the user's OK).
- Light2D textures: 2x nearest + cap 246 (assets/hd/house/lights). Lights test compares the file name.
- Self-drawn (tools/redraw2x.py) and still in use: 17 files (enemy glyphs x4, weather x4, fx/gear x3, light textures x3,
  sun / moon discs, gulth chests_32). Everything else is Squid's. 0 displayed 1x pngs lack a 2x twin.
- Squid's validate.py (run on a /tmp copy: it writes VALIDATION-2x.json into its own folder): 0 errors, 0 warnings.
- Tests 837/837 twice (3 emissive / rune-glow checks made HD-aware), check PASS (cover 87,091), highlights OK.

## F3) Shots (tools/batch9_full_shots.sh) docs/shots/render/batch9/full/: <scene>_{before,after,compare}.png + _compare_small.jpg
- Biomes: forest (Ashwood), cave, cutstone, frost_surface, palefen; extras: overview, boss, pets, mount, furniture, armor_worn,
  lineup, town_rooms. Pixel diff: docs/perf/batch9_full_pixel_diff.json (max channel 246 in every after shot).

## F4) Perf, 2x full art (docs/perf/batch9/perf_2x_full.log; 5-run medians; master records restored)
- walk: full 33.69, mobile 34.77, low 27.78 ms -> mobile overhead 25.2 % (< 35 %). "PERF FAIL" line = only the llvmpipe
  low-tier 16.7 ms rule (software GL; same at every 2x run).
- stress: full 48.52, mobile 48.43, low 41.41 ms -> overhead 17.0 % (< 25 % target). PERF OK.
- Absolute ms are up vs the slice run (walk mobile 26.36) on a shared box; the tier ratio is the gate.

## F5) Preview published (d156eb7d), 07:4x CST
- https://dustycharlss.github.io/riven-codex/preview/hd/ ; local + live smoke PASS; live root sha256 byte-identical
  before/after; master untouched; no publish_web.sh, no APK.
