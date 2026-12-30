# Visual layer reference shots

`tools/visual_layer_shot.sh <output.jpg>` captures the same Ashwood reference scene for every visual layer:
seed 4242, camera (7936, 1344), clock 685 s (golden-hour dusk), 1280x720.
The staging exists only during capture and uses isolated user data.

- `00_baseline_before.jpg`: before Layer 1.
- `01_layer1_after.jpg`: Layer 1 silhouette and tile polish, with normal-mapped surfaces.
- `02_layer2_after.jpg`: Layer 2 parallax clouds and sky, weather, and time-of-day ambient lighting.
- `02_layer2_v2_after.jpg`: Layer 2 refinement with a continuous sky gradient and multi-depth landscape parallax.
- `02_layer2_v3_after.jpg`: Layer 2 cloud refinement with organic billowing clouds and separate distant and closer cloud layers.
- `03_layer3_after.jpg`: Layer 3 layered water with depth shading, animated pixel waves, shoreline foam, caustics, and sky reflections.
- `03_layer3_v2_after.jpg`: Layer 3 water refinement with a smooth depth gradient and a subtle surface rim, without interior lines or bank outlines.
- `04_layer4_after.jpg`: Layer 4 warm local lights from torches, hearths and spells, revealing normal-mapped surface relief.
- `05_layer5_after.jpg`: Layer 5 slanted pixel rain and surface splashes, captured with `--rain`; house interiors and caves remain dry.
- `06_layer6_after.jpg`: Layer 6 far-background depth mist and subtle per-biome colour grade. The locked dry capture keeps Reduced Motion on, which disables bloom, so the soft halos are not in this shot.
- `06_layer6_rain_after.jpg`: Layer 6 with Layer 5 rain, captured with `--rain`. Rain captures turn Reduced Motion off, but this harness still sets bloom to 0.
- `06_layer6_bloom_after.jpg`: Layer 6 with `--bloom`, which turns Reduced Motion off and sets bloom to the default 0.6 so the warm torch and hearth halos and the cool crystal shimmer are visible. Earlier locked dry and rain captures are unchanged.

- `07_underground_before.jpg`: locked underground cavern on `f79d79a0`, captured with `--underground` before Layer 7.
- `07_underground_after.jpg`: the same locked underground camera after Layer 7.
- `07_surface_cave_after.jpg`: the original locked Ashwood camera after Layer 7, showing the cave room beside the house.

`--underground` locks the camera at (7936, 2208) in a staged stone/ore cavern with torches and a small water pool.

Use `--perf` with a `.json` output to measure the mobile tier, or `--light-test` to save additional
comparisons with local lights on/off and normal maps replaced by flat normals.
Add `--rain` to a capture or performance run to enable rain; without it, the default dry capture is unchanged.
Keep the scene settings unchanged for later layers.
