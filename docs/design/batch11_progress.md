# Batch 11 progress: dense 2x rock + wall darkness (branch `hd-preview`, PREVIEW ONLY)
No live publish, no master, no APK. Publish with tools/publish_preview.sh only. No deletions without asking.
Dustin: likes the OLD underground rock density more than the new look; blending is good for now (soft edges, no outline);
Squid's blend drop stays NOT installed (he wants blending changes first); can't see more than 1-2 layers into walls.
## Status
- [ ] 1) dense 2x stone generator (tools/dense_stone2x.py)
- [ ] 1b) soft, outline-free placeholder blend lips
- [ ] 2) wall darkness (DarkWalls, per-chunk cache, 5x5 local recompute)
- [ ] tests / gates / shots / publish
- [x] 1) `tools/dense_stone2x.py` (run via apply_hd_slice.py end step): 78 stone-family cells (cave/*, fen_stone/*, ore/*, bg/cave_rock_*)
  rebuilt from the OLD 1x cells (calm, <=20 colours/cell, Scale2x, <=246) into assets/hd/tiles/riven_tiles_32(+_n) and palefen_32(+_n).
  Reference = the 1x art the live game draws (mossy grey-green cobble + purple fill_c/d patches); the pre_user_swap sheet is the
  all-purple older version (ask Dustin which he means).
- [x] 1b) placeholder blend lips: no outline, 3 px (6 px at 2x) even-alpha feather, deeper lips (8 px), transition bands 2 soft steps.
- [x] 2) `scripts/systems/dark_walls.gd`: Chebyshev distance to non-solid; level 1 visible / 2 dim (alpha .5) / 3+ dark (opaque
  #08060c); per-chunk TileMapLayer z=1 (below actors z>=2); World.set_tile recomputes 5x5; instant; back walls not solid.
  Tests added (5 + dense rock). `--no-dark` / `--gen` shot args.
- [x] shots: `tools/batch11_shots.sh` -> docs/shots/render/batch11/ (stone_<biome>_{old1x,squid2x,dense2x,compare,closeup}; dark_<biome>_{before,after,compare}
  = a dig into a solid stone mass with `--solid --bright` (the game's own depth tint already blackens deep rock, so the demo holds a daylight tint);
  dark_<biome>_natural_compare = same dig in the real terrain; dark_ashwood_1x_after = 1x build). Every compare has a *_small.jpg < 450 KB.
- [x] tests: 850 passed, 0 failed, run twice (dense-rock check bounds: 6-40 colours, >=12 % seams, >=35 % exact 1x pixels).
- [x] check.sh PASS (HUD cover 87013 <= 88564); check_highlights.sh OK.
- [x] perf (2x mobile tier, llvmpipe, 5-run medians): walk mobile 34.24 ms vs low 28.62 = +19.6 % (limit 35); stress mobile 45.02 vs low 37.38 = +20.4 % (target 25).
  The walk "PERF FAIL" is only the llvmpipe low-tier 16.7 ms rule, as in batches 9 and 10. Logs in docs/perf/batch11/; master perf records restored.
- [x] published via tools/publish_preview.sh (build f3657151): gh-pages 9408eb01. The script was cut off while waiting for Pages; verified by hand: live root files byte-identical to the "before" hashes, preview/hd index.pck + index.html match the export.
