# Readability style (batch 9 HD, draft)

Why: the user finds the current sprites "super busy" and straining, because they pack heavy detail into few pixels. The fix is
more pixels in the engine (1280x720 internal, 2x art) **and** calmer art: the extra pixels go to clean shapes, not more noise.

This page has two halves. **Engine side** (Fern, below) says what the engine does and checks. **Art side** is Squid's to write.

## Shared rules (both sides)
1. **Fewer colours per sprite.** Target: a character or foe uses at most 4 shades per material (shadow, base, light, and one
   accent) plus the outline. Hero paper-doll layers keep the 4 index greys of `assets/player/palettes/source`.
2. **Larger flat shading areas.** Shade in big planes (light from top-left), not per-pixel. No single stray pixels inside a
   plane; a shade area should be at least 3x3 px at 2x.
3. **No dithering or noise on tiles.** Tiles and back walls use flat fills with a few large shapes (cracks, stones, grass tufts).
   No Bayer / ordered dither, no per-pixel noise, no checkerboards.
4. **Clear dark outlines, 1-2 px.** At 2x, characters and foes get a 2 px dark outline (it reads like the old 1 px); interior
   lines 1 px. Outline colour is a dark shade of the local colour, not pure black.
5. **Backgrounds calmer than the foreground.** Parallax layers have lower contrast and saturation than gameplay tiles, fewer
   shapes, and no outlines. The far layer is the calmest.
6. **Capped detail density.** At most about one detail feature (rivet, crack, highlight, rune) per 8x8 px block at 2x on characters,
   per 16x16 on tiles, and fewer on backgrounds.
7. **Brightness and flashing.** The 246 cap and the no-flash rule are optional (Dec 28, 2026): they apply only while the
   player has Reduced Motion / Comfort on.

## Engine side (Fern)
- **Resolution:** internal render 1280x720 (`project.godot` viewport), shown with integer nearest scaling. World and UI are laid
  out in the old 640x360 units; `riven/render/canvas_scale = 2` scales the camera (render scale, not a zoom) and every CanvasLayer.
- **Art scale:** `riven/render/art_scale = 2` loads `assets/hd/<same path>` (exactly 2x pixel size) when present. Missing 2x art
  falls back to the 1x file, nearest-neighbour. The full file spec is `docs/design/batch9_squid_2x_spec.md`.
- **Filtering:** nearest everywhere (`default_texture_filter=0`), no mipmaps, no smoothing. The camera snaps to whole old units, so
  motion and scroll feel the same as at 640x360; sprites keep their old-unit positions (a 2x sprite may land on a half old unit,
  which is a whole 2x pixel). Tile atlases run without texture padding at 2x (padding rebuilds a 2x sheet in 1x coords).
- **Comfort, optional:** by default the camera follows freely and bloom, hit shake and hit flash are on. The Settings toggle
  "Reduced Motion / Comfort" restores camera follow <= 150 old px/s, no shake, no flash, no bloom and the 246 brightness cap.
- **Checks:** highlights, HUD cover and render overhead are reported for information only. Touch targets stay >= 40 old px
  (80 device px at 1280x720).
- **Measurable checks to add once 2x art lands** (planned, tools/style_check.py): colours per sprite frame (<= 16 including
  outline), isolated-pixel ratio inside opaque areas (noise / dither detector), outline coverage on the silhouette edge, background
  vs tile contrast (RMS) ratio < 1, and the 246 cap.

## Art side (Squid)
_To be written by Squid: palettes per material, outline colours, shading recipe, tile shape language, background value ranges,
examples (before / after)._
