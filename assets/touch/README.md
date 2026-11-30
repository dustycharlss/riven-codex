# Riven touch controls (Squid)
Plum/brass/cream UI palette (STYLE_RULES §10, ui_slices.json). Ink outline, light from top left. Nothing above 246 (max 242, brass highlight `f2d27e`). Steady states only: **pressed = steady brass ring + 1 px glyph drop, no glow, flash or animation.** Draw at ~55% opacity (`modulate.a = 0.55`), nearest filter.

Shipped regions are locked (live in Riven commit 50d734e). Do not run `tools/make_touch.py` as a packer — it would move them. New combat buttons were appended under the original 512x290 atlas by `tools/append_combat_buttons.py`. Rebuild those three (idempotent, will not touch shipped pixels):

```
python3 tools/append_combat_buttons.py && python3 tools/preview_touch.py
```

(run in `riven/touch`). The pre-append atlas is in `_pre_combat3_backup/`.

| Piece | Size | States | Glyph | Pivot | 9-slice L/T/R/B |
|---|---|---|---|---|---|
| stick_base | 96x96 | normal, pressed | 4 small direction ticks | 48,48 | 46/46/46/46 |
| stick_knob | 40x40 | normal, pressed | centre dot | 20,20 | 18/18/18/18 |
| dpad (optional) | 96x96 | normal, pressed_up/down/left/right | arrows | 48,48 | 32/32/32/32 |
| btn_jump | 64x64 | normal, pressed | up arrow | 32,32 | 30/30/30/30 |
| btn_attack | 52x52 | normal, pressed | sword | 26,26 | 24/24/24/24 |
| btn_cast | 52x52 | normal, pressed | card | 26,26 | 24/24/24/24 |
| btn_use (Use/Mine) | 52x52 | normal, pressed | pick | 26,26 | 24/24/24/24 |
| btn_dodge | 52x52 | normal, pressed | double chevron (dash / sidestep) | 26,26 | 24/24/24/24 |
| btn_parry | 52x52 | normal, pressed | heater shield + chevron | 26,26 | 24/24/24/24 |
| btn_heavy (HVY) | 52x52 | normal, pressed | downward two-handed greatsword + weight fuller | 26,26 | 24/24/24/24 |
| btn_pause / btn_inventory / btn_craft / btn_inspect | 40x40 | normal, pressed | bars / bag / hammer / magnifier | 20,20 | 18/18/18/18 |

Round frames: margins leave only a 2-4 px centre to stretch, so ship them at native size (or integer scale); the d-pad stretches cleanly on its 32 px arms. Pivot = centre (px from top-left).

Files: `single/<id>.png` (31), `touch_atlas.png` 512x344 + `touch_atlas.json` (region, pivot, nine_slice, size, role per id). `godot/touch_skin.gd` (optional AtlasTexture/TextureButton helper, `class_name TouchSkin`), `godot/touch_check.gd` (headless check).

## Suggested layout (640x360, centres; anchor in brackets)
- stick_base: floating, spawns at first touch in the left 40% of the screen; default rest (84, 276) [bottom-left]. Knob clamps to radius 34.
- dpad alternative: same centre (84, 276).
- jump (584, 300), attack (512, 316), cast (530, 246), use/mine (598, 226) [bottom-right]. Unchanged.
- dodge (444, 300), parry (466, 236), heavy (514, 188) sit on the left/upper side of that cluster (centres at least ~60 px apart). Nudge if they fight the hand or the card bar.
- inspect (472, 24), craft (520, 24), inventory (568, 24), pause (616, 24) [top-right]. Keep ~8 px from safe-area edges.

Previews: `../previews/touch/` (gameplay 1x/2x normal|pressed side by side, d-pad variant, biomes at 55%, 3x contact, and `touch_actions7_*` for all 7 action buttons).
