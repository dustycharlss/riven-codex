# bg/: per-biome parallax (refine step 2)

Made by `bg/tools/make_parallax.py`, which also writes `bg.json` and the previews in `previews/<biome>_parallax_2x.png`.

| biome | far (0.08) | mid (0.20) | near (0.40, suggested) |
|---|---|---|---|
| ashwood | `ashwood_far.png`: two broad dusk ridges, plus 3 distant giant trunks (tapered 14→~36 px, far palette, low contrast) | `ashwood_mid.png`: plum hills and clumped ash-tree silhouettes | `ashwood_near.png`: low ink bushes only (nothing reaches into the sky) |
| cutstone | `cutstone_far.png`: stepped mesas and 4 spires | `cutstone_mid.png`: ruined arches | `cutstone_near.png`: rubble blocks |
| frost | `frost_far.png`: 5 broad peaks with snow on the lit (left) faces | `frost_mid.png`: ice spires with snow tips | `frost_near.png`: drifts with a lit rim |
| caves | `caves_far.png` (opaque): hourglass pillars, dark ceiling and floor | `caves_mid.png`: stalactites and stalagmites | `caves_near.png` + **`caves_near_e.png`** (glow-moss emissive) |

**Format.** Every layer is 640x360 RGBA. It is **seamless horizontally** (repeat every 640 px) and transparent above its silhouette. The caves far layer is opaque.

**Setup in Godot 4** (Parallax2D):
- `repeat_size = Vector2(640, 0)`, `scroll_scale.x` = 0.08 for far and 0.2 for mid, and `texture_filter = nearest`.
- The bottom edges are at y = 360, so anchor each layer to the bottom of the view. Snap the offsets to whole pixels; your backdrop already does.

**Comfort rules (STYLE_RULES §4):**
- Speeds are fixed at far 0.08 and mid 0.20. Near is not fixed by the brief: 0.40 is a suggestion, and anything ≤ 0.5 keeps it calm.
- **No baked haze or blur.** Draw the haze in code behind the user's Haze toggle. The colours are already chosen to sit back: far uses the Atmosphere set, mid uses the biome's darkest steps, near is near-ink.
- The far art is broad, flat shapes: 2-3 values and a 1 px lit rim only on slopes facing the top-left light. There is no fine detail, so it can't shimmer at a slow scroll.
- Nothing animates. Max channel is 246.

**Cost.** Each layer is about 0.9 MB as RGBA8 in VRAM, so 2.7 MB per biome. Load only the current biome.
