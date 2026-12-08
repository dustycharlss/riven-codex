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
