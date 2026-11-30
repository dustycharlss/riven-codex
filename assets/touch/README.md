# Riven touch controls (Squid)
Plum/brass/cream UI palette (STYLE_RULES §10, ui_slices.json). Ink outline, light from top left. Nothing above 246 (max 241). Steady states only: **pressed = steady brass ring + 1 px glyph drop, no glow, flash or animation.** Draw at ~55% opacity (`modulate.a = 0.55`), nearest filter.
Rebuild: `python3 tools/make_touch.py && python3 tools/preview_touch.py` (run in riven/touch).

| Piece | Size | States | Glyph | Pivot | 9-slice L/T/R/B |
|---|---|---|---|---|---|
| stick_base | 96x96 | normal, pressed | 4 small direction ticks | 48,48 | 46/46/46/46 |
| stick_knob | 40x40 | normal, pressed | centre dot | 20,20 | 18/18/18/18 |
| dpad (optional) | 96x96 | normal, pressed_up/down/left/right | arrows | 48,48 | 32/32/32/32 |
| btn_jump | 64x64 | normal, pressed | up arrow | 32,32 | 30/30/30/30 |
| btn_attack | 52x52 | normal, pressed | sword | 26,26 | 24/24/24/24 |
| btn_cast | 52x52 | normal, pressed | card | 26,26 | 24/24/24/24 |
| btn_use (Use/Mine) | 52x52 | normal, pressed | pick | 26,26 | 24/24/24/24 |
| btn_pause / btn_inventory / btn_craft / btn_inspect | 40x40 | normal, pressed | bars / bag / hammer / magnifier | 20,20 | 18/18/18/18 |

Round frames: margins leave only a 2-4 px centre to stretch, so ship them at native size (or integer scale); the d-pad stretches cleanly on its 32 px arms. Pivot = centre (px from top-left).

Files: `single/<id>.png` (25), `touch_atlas.png` 512x290 + `touch_atlas.json` (region, pivot, nine_slice, size, role per id). `godot/touch_skin.gd` (optional AtlasTexture/TextureButton helper, `class_name TouchSkin`), `godot/touch_check.gd` (headless check).

## Suggested layout (640x360, centres; anchor in brackets)
- stick_base: floating, spawns at first touch in the left 40% of the screen; default rest (84, 276) [bottom-left]. Knob clamps to radius 34.
- dpad alternative: same centre (84, 276).
- jump (584, 300), attack (512, 316), cast (530, 246), use/mine (598, 226) [bottom-right].
- inspect (472, 24), craft (520, 24), inventory (568, 24), pause (616, 24) [top-right]. Keep ~8 px from safe-area edges.
Previews: `../previews/touch/` (gameplay 1x/2x normal|pressed side by side, d-pad variant, biomes at 55%, 3x contact).
