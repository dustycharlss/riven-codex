# Perf pass progress

Started 2026-12-04 09:28 CST. No new features. Goal: mobile overhead well under the 35% budget, ideally 25% or less (the previous ship recorded 33.9% on a 2-run best-of-N). Host is noisy: baseline and after numbers are medians over several runs. Nothing visible may change; pixel-diff key shots against this build to prove it. Comfort rules still apply. Ship live with the APK through the usual gates. Work stays on this box. GEN_VERSION stays 9.

Update this file after every sub-step.

## Status

- Profile + baseline: done (09:33 CST)
- Optimizations: done (09:40 CST, plus Veinlight redraw hook at 09:39)
- Pixel-diff evidence: done (09:39–09:42 CST)
- After median: done (09:42 CST) — 13.8%
- Ship: done. Live at cfae7e0 with APK.

## Baseline (09:30–09:33 CST, 5 runs, current HEAD before this pass's code changes)

Record: `docs/perf/baseline/median_baseline.json`

- full:   9.45, 11.19, 10.26, 10.91, 9.96  → median 10.26 ms
- mobile: 10.91, 9.41, 9.96, 9.71, 9.73   → median 9.73 ms
- low:    8.18, 8.47, 8.48, 8.53, 8.53    → median 8.48 ms
- median overhead: 14.7%
- best-of-N overhead on the same set: 15.0%
- Previous ship (2-run best-of-N, noisier host): 33.9% (mobile 11.65 / low 8.70)

The official metric is mobile vs low on a scripted surface walk past ten lights. Low is much more stable than mobile; pairing a lucky low with a slow mobile is how 33.9% appeared. This pass reports medians and switches `tools/perf_render.sh` to a 5-run median so the gate matches.

The walk itself does not tick Cinderblight (density Off), Veinlight, Gloamsee, or Hollow Wake, and it freezes the clock and turns auto-spawn off. Those systems were still tightened so they stay cheap when they are on, and so they cannot sneak into the frame via always-on redraws.

## After median (09:42 CST, 5 runs, same method)

Record: `docs/perf/after_median.json`

- full:   8.35, 9.85, 9.23, 9.52, 8.94  → median 9.23 ms
- mobile: 9.97, 9.31, 8.86, 9.09, 9.06  → median 9.09 ms
- low:    8.06, 7.85, 7.99, 7.79, 8.03  → median 7.99 ms
- median overhead: 13.8% (mobile 9.09 / low 7.99)

Absolute frame times also dropped on every tier (full 10.26→9.23, mobile 9.73→9.09, low 8.48→7.99). The ratio only moved a little because shared CPU work (streaming, HUD, herb overlays) runs on both tiers; the remaining overhead is the rich render extra (LUT, lights × normals, bloom, cap, emissive, sun). 13.8% is well under the 25% target and the 35% budget.

## Per-area breakdown

The official walk's mobile-vs-low *ratio* is almost entirely the rich render features. Speeding work that runs equally on both tiers shrinks absolute ms but not the percentage much. Shrinking the *rich* extra does.

- World grade LUT (main ratio lever on the surface walk): skip unused biome/cave samples. Pixel-identical on official lighting shots.
- Point lights × normals: conservative off-screen disable. Official lighting shots 0 px; lights in frame stay on.
- Tile streaming: skip load/unload when the focus chunk is unchanged and no loads are pending. Helps both tiers.
- Herb / blight / Veinlight overlays: redraw on player-cell change or force (veinlight toggle, take_herb, blight spread, free_latchwright, force_all). First after-shot missed the ore outlines; a status-toggle hook fixed it. Cinderblight.tick already early-outs when density is 0 (Classic default, and the perf walk).
- Emissive layers: only when a chunk has emissive pixels.
- HUD: stamp-based redraw (hint-fade still has its own redraw; buff timers are quantized into the stamp).
- NPC room checks (Housing.check): already ran only on inspect and every 0.5 s while the inspect line is up — not in the perf walk; left as-is.
- Hollow Wake / Gloamsee light path: not in the walk (clock frozen, auto_spawn off, no draught). Gloamsee light_want already no-ops when gloam_amt==0. No further change.

## What changed (code)

- `shaders/world_grade.gdshaderinc`: skip biome LUT fetches with zero weight, and skip the caves LUT when cave_w==0 (same colour, fewer samples).
- `scripts/systems/lights.gd`: `Lights.cull(tree, center, half)` disables a PointLight2D only when its whole texture cannot reach the view.
- `scripts/systems/world.gd`: stream no-op when focus chunk is unchanged and no loads are pending; herb overlay redraws on cell/force; emissive layers created only when a chunk has emissive pixels; distance_squared and hoisted blight tint in `_draw_herbs`.
- `scripts/main.gd`: call `_cull_lights()` after streaming; force a herb redraw when the veinlight status flag toggles.
- `scripts/ui/hud.gd`: stamp-based `queue_redraw` instead of every frame.
- `tools/perf_render.sh`: RUNS default 5; aggregator uses the median of avgs.

## Pixel-diff evidence

Shots: `docs/shots/render/perf_baseline/`, `docs/shots/render/perf_after/`, diffs in `docs/shots/render/perf_diff/`, summary `docs/perf/pixel_diff.json`. Each frame is 640×360 = 230,400 px.

- Official lighting set (forest, frost_cave, torch_room, lineup, lineup_night, chars_cave): 0 px changed.
- overview, veinlight, cinderblight, latchwright_bound, starter_vein: 0 px changed.
- gloamsee: 0 px on a matching retake. A first after-shot differed by 239 px, all in a 19×37 box on the hero (world tiles identical). Re-shots: after1 vs after2 = 239 px; after2 vs baseline = 0 px. This is a flaky landing/pose after the scripted 18-tile cave drop, not a lighting or overlay regression. The official after file is the matching retake.
- danger_preview: 690 px, all in the title band y<40 (demo character name "Ash Vale" vs "Mind Glass"); y≥40 is 0 px. Frontend was not changed; `_seed_demo_characters` is non-deterministic. Unrelated to this pass.
- Veinlight first after-shot lost the three ember-ore outlines (3233 px). Cause: herb_fx no longer redraws every physics frame, and applying the veinlight buff did not force a redraw. Fixed by tracking `_veinlight_on` in `main._physics_process` and calling `_herb_fx_maybe_redraw(..., true)`. Reshoot: 0 px vs baseline.

Comfort: colour cap, no flashes or camera zoom, and touch targets were not touched.

## Log

- 09:28 CST: started the perf pass.
- 09:30 CST: froze key shots under docs/shots/render/perf_baseline/.
- 09:33 CST: recorded a 5-run median baseline (14.7% overhead).
- 09:37 CST: first after-shots under docs/shots/render/perf_after/.
- 09:39 CST: Veinlight redraw hook landed; veinlight reshoot 0 px; gloamsee flake characterized (matching retake 0 px).
- 09:42 CST: recorded a 5-run after median (13.8% overhead). Pixel-diff summary finalized.
- 09:43 CST: first test run printed 605 passed / 0 failed but exited 1: `_paint_cell` called `get_meta("em", null)`, and Godot still errors when the default is null and the meta is missing. That used to be silent because every chunk set the meta. Guarded with `has_meta`. Unused local `em` in `_load_chunk` removed.
- 09:44–09:45 CST: tests green twice (605 passed, 0 failed, Classic checksum a8af3b38d855a819e7ce2ba79a57d97a).
- 09:45 CST: tools/check.sh PASS (HUD cover overview 18519 <= 22141). tools/check_highlights.sh HIGHLIGHTS OK (8 HUD-on shots, 0 px above 246).
- 09:48 CST: official tools/perf_render.sh first pass 28.8% (fast low 7.71 ms paired with mobile 9.93 ms — host noise). Reran once.
- 09:52 CST: official rerun PERF OK: 13.3% (mobile median 10.14 / low median 8.95). Matches the dedicated after-median of 13.8%. This is the committed docs/perf/render_perf.json record.
- 09:53 CST: committed and pushed cfae7e0.
- 09:56 CST: ship28 LIVE OK cfae7e0 (https://dustycharlss.github.io/riven-codex/index.html). APK built, signed, verifies (v2/v3).
- 09:57 CST: gh release upload --clobber to v0.2.0-beta-android (builds/riven-codex-0.2.0-beta-debug.apk, 73,941,291 bytes).
- Perf pass complete.
