# assets/luts/: per-biome colour grading LUTs (refine step 2)

These mirror Fern's path `assets/luts/<biome>.png`. Copy them into the repo at the same path. Made by `tools/make_luts.py`.

| file | grade (gentle, calm) |
|---|---|
| `ashwood.png` | plum shadows, warm highlights, saturation ×1.04 |
| `cutstone.png` | cool violet shadows, a touch of warm in the highlights, saturation ×0.94 |
| `frost.png` | blue shadows, cyan-cream highlights, saturation ×0.92 |
| `caves.png` | indigo shadows, faint green-teal highs (glow moss), contrast ×1.05 |
| `identity.png` | the neutral strip, for tests only. It is the one file that reaches 255. |

**Format: a standard 2D LUT strip, 16x16x16 cube.**
- Size: **256 x 16 px**, RGB PNG, 8 bit.
- Layout: 16 slices of 16x16 side by side, left to right. **Slice index = blue.**
- Inside a slice, **x = red** (left to right) and **y = green** (**top to bottom**). The origin is top-left.
- Pixel (x, y) holds the output colour for input r = (x % 16)/15, g = y/15, b = floor(x/16)/15.
- This is the same "unwrapped cube" strip as the Unity and UE 256x16 LUTs. It is exactly what `RenderFX.biome_lut` and `identity_lut` expect (x = b*16 + r, y = g).
- Sample with bilinear filtering inside a slice and lerp between the two nearest blue slices, as `lut_apply` does.

**Import and limits:**
- Import as Lossless, with no mipmaps and no sRGB conversion tricks.
- Outputs are capped at 246, so a graded white never reaches pure white.
- `RenderFX.BIOME_LUTS` currently lists ashwood, cutstone and frost. `caves.png` is ready if you add a Caves row.
