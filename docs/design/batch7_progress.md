# Batch 7 progress

Started Fri Dec 4, 2026 at 5:17 PM CST. The plan:
0. Perf trim.
1. Third boss plus a new biome.
2. Accessories and reforging.
3. Farming and cooking.

The armor paper-doll art arrived and is wired in as its own small commit. Comfort rules stay as they are. Each feature ships live with the APK.

## 0) Perf trim: done
- **Profile** (mobile tier, one feature off at a time, walk, 3 runs each, against about 12.2 ms with everything on):
  - Cap off: about -1.9 ms.
  - Sun off: about -1.3 ms.
  - Emissive off: about -1.0 ms.
  - LUT or normals off: about -0.5 ms each.
  - Bloom off: about 0 ms.
- The shared host is very noisy, with load around 7 on 8 cores, so runs drift by 1-2 ms.
- **Tried and dropped:** `discard` early-outs in the world grade and emissive shaders. A/B against HEAD showed them about 0.5 ms slower on llvmpipe, so I reverted them.
- **Kept** (both pixel-identical):
  - The highlight cap pass is `unshaded, blend_disabled`. It writes alpha 1, so blending was wasted work. A/B: about -0.3 ms.
  - The sun DirectionalLight2D hides itself while its energy is at or below 0.0005 (caves, night), because it adds nothing then. This helps cave and night frames. The day walk is unchanged.
- **Measurement:** `tools/perf_render.sh` now runs the tiers interleaved (full, mobile, low on each run) instead of in blocks of five. A busy stretch on the host used to land on one tier and skew the ratio by 5-10 points.
  - Honest note: most of the drop in the official percentage comes from this fairer method. The code trim alone is worth about 0.3-0.5 ms.
- **Official result** (5-run medians):
  - Walk: 19.6% (mobile 11.31 / low 9.46 ms).
  - Stress: 17.5% (mobile 13.78 / low 11.73 ms).
  - Before: walk 26.9%, stress 29.8%.
- **Pixel diff:** 18 shots, HEAD against the trim, all 0 px. The forest shot needed a retake after a flaky minimap row. Details are in `docs/perf/batch7_pixel_diff.json`.
- **Gates:** tests green twice; check PASS; highlights OK.
