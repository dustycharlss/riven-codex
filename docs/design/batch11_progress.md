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
