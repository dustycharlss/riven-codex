# Batch 10 progress: tile blending (branch `hd-preview`, PREVIEW ONLY)

No live publish, no master, no APK. Publish with tools/publish_preview.sh only. No deletions without asking.

## Plan
1. Edge blending: per-chunk `bl` TileMapLayer above fg (no collision), overlay atlas `blend_32.png` (1x) /
   `assets/hd/tiles/blend_32.png` (2x). Receiving cell picks the highest-priority neighbour material above its own,
   8-neighbour mask -> 47 blob pieces. Painted in `_load_chunk` and `_repaint` (set_tile already repaints 8 neighbours).
   Priority: grass 7 > dirt/soil/peat 6 > ice/snow 5 > (clay 4, none) > stone 3 > cutstone 2 > ores 1.
2. Mixed tiles: new ids 21 dirt_stone (dirt), 22 stone_dirt (stone), 23 peat_stone (peat), 24 stone_peat (stone).
   fg draws the dominant terrain set; `bm` layer draws minority blobs. Drop = dominant item.
3. Gen v12: `_blend_layers` post-pass (own stream "blend"), soil/stone boundary perturbed by 2D noise + mixed band.
   Gated on gen_version >= 12 so v11 saves keep their terrain.

## Status
- [ ] v11 checksums recorded (old-save test)
- [x] v11 checksums before any change (Classic, settings.gen_version 11): 4242 Medium d1 `1d778ce6414e5713febb76a75f3b8c60`,
  777 Large d1 `84395ec705cf0a9d29ea3c964dbec97c`, 42 Small d2 `4e81288395be4f7a1e3cac723d3df42c`
- [x] Gen 12 (`_blend_layers`, streams blend_edge / blend_band): ragged soil/stone boundary (amp 4 tiles) + mixed band.
  New checksums (Classic): 4242 Medium d1 `3252ce6ff66ff03e0421cff70004d7f3`, 777 Large d1 `560d4178340178747618f19b7d851ba5`,
  42 Small d2 `d941df04c83b134364bb2c5de33314f0`. v11 worlds unchanged (test).
- [x] Mixed ids 21-24 in blocks.json (drop / hardness / min_pick = dominant). base_of() in chart, hammer, cinderblight, base_build, raids, sfx.
- [x] `scripts/systems/blend_tiles.gd`: overlays in Squid's layout (12 pieces x 3 variants), composed into 46 masks (+ empty);
  2 collision-free layers per chunk; drawn lowest-priority first / highest last; equal rank no overlay; ores never overlay,
  host rock never lips its ore; vertical overlays skipped on a transition pair seam; transitions are their own atlas
  sources (20+), not terrain_set_0, picked by host piece base coord, variant a/b per column.
- [x] `tools/blend_placeholders.py`: placeholder overlays (1x + 2x) and transitions (Squid's manifest layout read-only, ids 1000+/2000+).
- Steering 09:31: Squid's blend drop (NOTES-blend.md present) is NOT to be swapped in until Dustin OKs it. Placeholders only.
  apply_hd_slice.py does not map blend/ (nothing copied).
- [x] Tests 844/844 (run 1).
- [x] Shots: `tools/batch10_blend_shots.sh` (before = `--gen=11 --no-blend`, after = gen 12 + placeholder blend), seed 4242,
  docs/shots/render/batch10/dig_<biome>_{before,after,compare}.png + _compare_small.jpg. Pixel diff docs/perf/batch10/pixel_diff.json.
- [x] Gates: tests 844/844 twice; CHECK PASS (HUD cover 87,091 <= 88,564); HIGHLIGHTS OK (max 246);
  perf (docs/perf/batch10/): walk mobile 38.03 / low 30.74 ms -> 23.7 % (< 35 %; the 16.7 ms low-tier line fails on llvmpipe
  at 2x, as in batch 9); stress mobile 50.21 / low 43.83 ms -> 14.6 % (< 25 %). Master perf records restored.
- [x] Swap path ready, not run: `tools/apply_hd_slice.py <codex> --blend-approved` (copy only) + godot --import + gates.
- [x] Preview published de1f607c (gh-pages ad52fa4d); root byte-identical.
