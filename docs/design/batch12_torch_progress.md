# Batch 12 progress: craftable placeable torches (branch `hd-preview`, PREVIEW ONLY)
No live publish, no master merge, no APK, no deletions. Publish only with tools/publish_preview.sh, then verify live root hashes.
Dustin (via Chaz): "We need placeable torches that are easy to craft with materials".
## Findings (before any change)
- The game already has torches: item "torch" (data/slice.json hand recipe: 1 wood + 1 ember_ore -> 3, ember_ore needs pick power 80 = NOT early),
  RaidDirector.torch_variant (floor -> torch_ground, else wall/back wall -> torch_wall), place_light, pack_up (hold E), Lights.DEFS,
  RaidPiece art from the house sheet (2-frame flame lean), saved as room pieces.
- So this batch EXTENDS that code: new recipe, side-left/side-right poses, support checks + drops, mining returns it, Squid's art + light, tests, perf.
## Plan
1. tools/torch_assets.py: copy Squid's torch drop (copy only) to assets/hd/torch + 1x downscaled fallback in assets/torch; icon assets/(hd/)icons/torch.png.
2. Recipe: 1 wood + 1 stone -> 4 torches, hand craft, stack 99.
3. Poses: torch_ground (floor), torch_wall_left, torch_wall_right, torch_wall (= back wall). torch_variant order floor, side wall, back wall.
4. Support loss drops the item; pickaxe mining returns it; hotbar torch placed with the normal place button.
5. Light: Squid's glow, (246,214,160), energy 1.3, ADD, no shadows, static, no halo; dark walls unchanged (see decisions).
6. Tests, shots (docs/shots/render/batch12/), perf (60 torches), gates, publish.
## Status
- [x] 1 assets: tools/torch_assets.py (copy only; 1x = 2x2 box average); icon assets/(hd/)icons/torch.png; ICON_ALIAS torch->torch_wall removed.
- [x] 2 recipe (data/slice.json): 1 wood + 1 stone -> 4, hand, no unlock. CHOICE: stone, not ember_ore. Wood = any tree (bare hands);
  stone = the first block under the grass, a Splinter Pick (the starting pick, power 35) breaks it in ~0.6 s. ember_ore needs pick power 80, so it was NOT early.
  (Dirt is even easier to get but makes no sense as torch fuel; a one-word change in the recipe if Dustin prefers it.) Pack.cap("torch") = 99.
- [x] 3 poses: torch_ground (floor, 1x2), torch_wall_left / torch_wall_right (new), torch_wall (= back wall). RaidDirector.torch_variant order:
  floor (solid below, 2 high air) -> solid left (also when both) -> solid right -> back wall (player/house back wall OR the cave's own rock below the surface, World.back_support).
  Old saves' "torch_wall" beside a wall load as the side look (torch_migrate). Hotbar torch + place button: Torches.try_use -> RaidDirector.place_kit (G still works).
- [x] 4 support: RaidDirector listens to World.tile_changed + new World.back_wall_changed; a torch whose floor / wall / back wall goes (or a block put in its cell)
  drops as a "torch" item. The pick lifts a torch straight back (Torches.mine, 0.2 s, keyboard: the cell one step ahead only). Hold E pack-up still works.
- [x] 5 light: Lights.DEFS torch kinds -> Squid's 512 glow (1x file 256), energy 1.3 (x0.9 SCALE = 1.17, under CAP 2.0), colour (246,214,160), ADD, no shadow, no halo.
  Pieces do no per-frame work (set_process(false) in _ready), poses are not in FLAME_KINDS, so the flicker toggle never touches them.
- DECISION dark walls: torchlight does NOT lift the wall darkness. DarkWalls is a tile-distance rule on an opaque overlay (z 1, under the torch pieces at z 2),
  the 2D light only adds to the overlay's own near-black, so rock 3+ tiles from air stays black next to a torch. A torch lights the air, the floor and the first layers.
- [x] 6 tests (_batch12_torch): recipe, placement order, hotbar placement, art, light + cap + steady, dark walls, support drops, cave rock, mining, save/load (+ legacy).
- [x] 7 craft list: a long cost goes on the info line (bench_panel rows) because list rows overflowed past ~12 chars of price.
- [x] 8 shots: tools/batch12_shots.sh -> docs/shots/render/batch12/ (cave before/after/compare, poses, craft menu, 1x), strict cap json (no flame allowance).
- [x] 9 perf scenario "torches" (tools/perf_director.gd + perf_render.sh): 60 torches on screen, 2x mobile.

## Status: gates done (preview only)
- tests: 861 passed, 0 failed, twice. check.sh PASS (HUD cover 87,013 <= 88,564). check_highlights OK. Strict torch cap (clean shots, no flame allowance): max channel 246, 0 pixels over (docs/shots/render/batch12/torch_cap.json).
- perf (5-run medians, llvmpipe, logs docs/perf/batch12/): 60 torches, 39 lights on: mobile 56.24 ms vs low 46.54 ms = +20.8 % (limit 35 %, stress target 25 %: met).
  walk +21.3 %, stress +23.1 % (regression ok). The walk "PERF FAIL" is the known 16.7 ms low-tier absolute rule on llvmpipe.

## Follow-up (Dec 8, 4:34 PM CT): raise torch energy
- Sweep (clean shots, full + low tier): full tier max 246 / 0 over at 1.3, 1.8 and the 2.0 cap. So the strongest allowed = the 2.0 cap (DEFS 3.0 x SCALE 0.9 -> clamped by CAP).
- Low tier skips the highlight-cap shader (pre-existing): player / rock pixels read 255 already at 1.3 (810 px in clean_torch_cave).
- FINAL: torch light energy = 2.0 (the cap). Strict torch_cap (clean, no flame allowance): max 246, 0 over, all 3 scenes. Tests 861/0 twice. check.sh PASS (87,026). Highlights OK.
  Lift vs no-torch cave (same measure, before -> now): full frame mean +3.16 -> +5.12; tunnel y150-560 +5.51 -> +8.93; tunnel y220-480 +7.81 -> +12.58 (x1.61).
  60-torch perf: mobile 47.03 vs low 38.36 = +22.6 % (log docs/perf/batch12/perf_render_energy.log).

## Low-tier highlight-cap gap (Dec 8, 4:49 PM CT)
- Fix: RenderFX.features() "cap" is now true on every tier (was rich = not low). The existing soft-knee screen pass (blend_disabled, one screen read) runs on low too.
- Strict clean shots (torch cave, torch room, daylight cave, forest) + weather (storm/snow/dusk/overcast) + 8 HUD shots, x full/mobile/low: all max 246, 0 over.
  Before: low tier max 255 (low_daylight_cave 7145 px over, low_forest 3088, low_torch_cave 2054, low_torch_room 1112; snow 5078, overcast 1968).
- check_highlights.sh: new TIERS (default full mobile low) section, strict, writes res["tiers"] into highlights.json; smoke test checks the cap is on for all 3 tiers + the tier record.
- Perf 5-run medians, low tier, cap off -> on: walk 24.91 -> 26.39 ms (+1.5), stress 32.37 -> 34.64 (+2.3), torches 37.00 -> 38.52 (+1.5). full/mobile unchanged (noise: walk full 31.12/31.98).

### LIVE hotfix shipped (Dustin: "Send it", Dec 8, 7:18 PM CT)
- master eb09e344 (from 8390b212), pushed to origin main + master. Contents: the one-line RenderFX.features() "cap": true, the shader comment, check_highlights.sh all-tier strict section, its smoke test. No HD / blend / dense rock / dark walls / torch work.
  check_highlights tier scenes on master = torch_room, cave, frost_cave, forest (torch_cave / dig_ashwood are preview-only scenes).
- Tests 838/0 twice. check.sh PASS (HUD cover 21,729 <= 22,141). check_highlights: all tiers (full/mobile/low) strict max 246, 0 over, clean + HUD.
- Pixel diff vs master 8390b212 (clean): full 0 px changed in forest/cave/frost_cave/torch_room/overview; low changed only pixels at/above the soft knee (e.g. low_torch_room 4502 changed, max 255 -> 246, over246 3262 -> 0). docs/perf/lowcap_master/pixel_diff.json
- Perf 5-run medians: walk mobile 10.78 / low 9.38 = +14.9 %; stress mobile 13.66 / low 12.38 = +10.3 % (stress target 25 %, gate 35 %). Committed master before: walk +20.6 %, stress +20.1 %.
- publish_web.sh: LIVE OK eb09e344 (live smoke pass; one later re-run timed out on the reload step, the next re-run passed). gh-pages right after it: f791ac6f (preview/ wiped).
- APK built (apksigner Verifies) and uploaded --clobber to v0.2.0-beta-android (sha256 74ddb544...).
- publish_preview.sh from hd-preview 751bca90 restored preview/hd: gh-pages cbeab03f, preview smoke pass, live root unchanged.
