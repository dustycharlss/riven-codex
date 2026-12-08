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
