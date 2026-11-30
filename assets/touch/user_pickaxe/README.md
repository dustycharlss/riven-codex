# The user's pickaxe Use / Mine button (2026-11-30 12:27, via Chaz)
`btn_use_normal.png` / `btn_use_pressed.png` (52 px, capped at 246 by the user) are copied byte-for-byte into
`assets/touch/single/` and pasted unchanged into `touch_atlas.png` (regions [54,196] / [108,196]). Not restyled,
recoloured or edited. `src/` keeps the 256 px renders and SVGs as delivered (`.gdignore`: not imported; the
256 px renders reach 255, so they are not used. The largest touch scale (1.15) draws the 52 px art at 60 px).
Squid's previous Use art is kept in `assets/touch/squid_fallback/` and loads if the user's file is missing.
