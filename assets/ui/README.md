# Riven: UI frames (shop, bench, HUD parts, creator parts)

**Refine step 4:** one palette and one border language for every UI piece (see `../refine/STYLE_RULES.md` §10 and `../REFINE_STEP4.md`). Colours come from `../tools/ui_lib.py` (also written to `ui_slices.json` → `palette`). Shop and bench now share the same plum/brass frame. Names, sizes and margins of existing pieces are unchanged; the NEW pieces are marked in the table. Nothing above 246.

Original, code-generated (`tools/make_ui.py`), ink `#120c18` outline with a 1 px chamfer, bevel lit from the top left. Built for the **640x360** viewport, integer scale, nearest filter (SLICE_GAPS §6, §7.4). Calm: focus and selection are a steady gold rim. Nothing pulses, flashes or animates.

Rebuild: `cd tools && python3 make_ui.py && python3 preview_ui.py && python3 preview_step_arrows.py && python3 make_readme.py` (`preview_ui.py` also runs the 9-slice QA; `make_ui.py` also writes the step arrows via `make_step_arrows.py`, which can run on its own too).

## How the 9-slice works here

- **Edges have a constant cross-section** (outline, dark, light rim, mid, dark, inner line), so Stretch and Tile look the same. Ornaments sit only inside the 16x16 corners. The centre is one flat colour (alpha 246).
- Godot: `NinePatchRect` with `patch_margin_left/top/right/bottom` = the margins below, `axis_stretch_*` = Stretch (or Tile; both are fine). For a `StyleBoxTexture` use `texture_margin_*` with the same numbers.
- Each panel ships at full size (360x260, the SLICE_GAPS size) and as a compact **48x48** source with the same margins. QA: the compact source sliced to 360x260 matches the full frame pixel for pixel.
- The **content rect** of a panel is (16, 16, 328, 228). The 72x40 tabs sit **on top of** the panel (y = panel_y - 30, so they overlap the top band by 10 px). An active tab has an open bottom that joins the band.

## Pieces and slice margins

| File | Size | Margins L/T/R/B | State | Notes |
|---|---|---|---|---|
| `shop_panel.png` | 360x260 | 16/16/16/16 |  | Edges: Stretch or Tile (constant cross-section). Centre: flat colour, any mode. |
| `shop_panel_9s_48.png` | 48x48 | 16/16/16/16 |  |  |
| `bench_panel.png` | 360x260 | 16/16/16/16 |  | Edges: Stretch or Tile (constant cross-section). Centre: flat colour, any mode. |
| `bench_panel_9s_48.png` | 48x48 | 16/16/16/16 |  |  |
| `panel.png` | 360x260 | 16/16/16/16 |  | neutral name for the same frame: creator panes, spellbook, pause menu. Edges: Stretch or Tile. |
| `panel_9s_48.png` | 48x48 | 16/16/16/16 |  |  |
| `shop_tab_idle.png` | 72x40 | 8/8/8/8 | idle | icon (32x32 tab_* in icons/) centred at x 6..38; label to the right |
| `shop_tab_active.png` | 72x40 | 8/8/8/4 | active | icon (32x32 tab_* in icons/) centred at x 6..38; label to the right |
| `shop_tab_hover.png` | 72x40 | 8/8/8/8 | hover | icon (32x32 tab_* in icons/) centred at x 6..38; label to the right. NEW (step 4): steady hover. |
| `bench_tab_idle.png` | 72x40 | 8/8/8/8 | idle | icon (32x32 tab_* in icons/) centred at x 6..38; label to the right |
| `bench_tab_active.png` | 72x40 | 8/8/8/4 | active | icon (32x32 tab_* in icons/) centred at x 6..38; label to the right |
| `bench_tab_hover.png` | 72x40 | 8/8/8/8 | hover | icon (32x32 tab_* in icons/) centred at x 6..38; label to the right. NEW (step 4): steady hover. |
| `button_96x40_normal.png` | 96x40 | 6/6/6/6 | normal | primary (brass): Confirm, Buy, Craft. Text in ink 120c18. |
| `button_40x40_normal.png` | 40x40 | 6/6/6/6 | normal | secondary (plum): steppers, close, every creator button at any size (9-slice). Text in cream f1e4c4. |
| `button_96x40_pressed.png` | 96x40 | 6/6/6/6 | pressed | primary (brass): Confirm, Buy, Craft. Text in ink 120c18. |
| `button_40x40_pressed.png` | 40x40 | 6/6/6/6 | pressed | secondary (plum): steppers, close, every creator button at any size (9-slice). Text in cream f1e4c4. |
| `button_96x40_disabled.png` | 96x40 | 6/6/6/6 | disabled | primary (brass): Confirm, Buy, Craft. Text in ink 120c18. |
| `button_40x40_disabled.png` | 40x40 | 6/6/6/6 | disabled | secondary (plum): steppers, close, every creator button at any size (9-slice). Text in cream f1e4c4. |
| `button_96x40_hover.png` | 96x40 | 6/6/6/6 | hover | primary (brass): Confirm, Buy, Craft. Text in ink 120c18. NEW (step 4). |
| `button_40x40_hover.png` | 40x40 | 6/6/6/6 | hover | secondary (plum): steppers, close, every creator button at any size (9-slice). Text in cream f1e4c4. NEW (step 4). |
| `button_96x40_selected.png` | 96x40 | 6/6/6/6 | selected | primary (brass): Confirm, Buy, Craft. Text in ink 120c18. NEW (step 4). |
| `button_40x40_selected.png` | 40x40 | 6/6/6/6 | selected | secondary (plum): steppers, close, every creator button at any size (9-slice). Text in cream f1e4c4. NEW (step 4). |
| `row_44_normal.png` | 64x44 | 4/4/4/4 | normal | icon 32x32 at (6, 6); dim rows: also modulate the icon and text to about 0.55 |
| `row_44_selected.png` | 64x44 | 4/4/4/4 | selected | icon 32x32 at (6, 6); dim rows: also modulate the icon and text to about 0.55 |
| `row_44_dim.png` | 64x44 | 4/4/4/4 | dim | icon 32x32 at (6, 6); dim rows: also modulate the icon and text to about 0.55 |
| `row_44_hover.png` | 64x44 | 4/4/4/4 | hover | icon 32x32 at (6, 6); dim rows: also modulate the icon and text to about 0.55. NEW (step 4): steady hover. |
| `focus_ring.png` | 24x24 | 4/4/4/4 |  | gamepad / keyboard focus: draw over any button, row or tab, expanded 2 px. Steady, never pulses. |
| `glyph_x.png` | 16x16 | none (not sliced) |  | centre on a 40x40 button; disabled: modulate 0.5 |
| `glyph_minus.png` | 16x16 | none (not sliced) |  | centre on a 40x40 button; disabled: modulate 0.5 |
| `glyph_plus.png` | 16x16 | none (not sliced) |  | centre on a 40x40 button; disabled: modulate 0.5 |
| `glyph_check.png` | 16x16 | none (not sliced) |  | centre on a 40x40 button; disabled: modulate 0.5 |
| `field_9s_24_normal.png` | 24x24 | 6/6/6/6 | normal | NEW: LineEdit normal / focus / read_only (StyleBoxTexture, content margins 6/4). |
| `field_9s_24_focus.png` | 24x24 | 6/6/6/6 | focus | NEW: LineEdit normal / focus / read_only (StyleBoxTexture, content margins 6/4). |
| `field_9s_24_disabled.png` | 24x24 | 6/6/6/6 | disabled | NEW: LineEdit normal / focus / read_only (StyleBoxTexture, content margins 6/4). |
| `inset_9s_24.png` | 24x24 | 6/6/6/6 |  | NEW: recessed well for the doll pane, option lists, ScrollContainer backgrounds. |
| `checkbox_16_off.png` | 16x16 | none (not sliced) |  | NEW: CheckBox icons (checked / unchecked / *_disabled), e.g. Reduce motion. |
| `checkbox_16_off_disabled.png` | 16x16 | none (not sliced) |  | NEW: CheckBox icons (checked / unchecked / *_disabled), e.g. Reduce motion. |
| `checkbox_16_on.png` | 16x16 | none (not sliced) |  | NEW: CheckBox icons (checked / unchecked / *_disabled), e.g. Reduce motion. |
| `checkbox_16_on_disabled.png` | 16x16 | none (not sliced) |  | NEW: CheckBox icons (checked / unchecked / *_disabled), e.g. Reduce motion. |
| `scroll_track_9s_12x24.png` | 12x24 | 4/6/4/6 |  | NEW: VScrollBar "scroll" stylebox. |
| `scroll_grabber_9s_12x24_normal.png` | 12x24 | 4/6/4/6 | normal | NEW: VScrollBar "grabber" / "grabber_highlight" / "grabber_pressed". |
| `scroll_grabber_9s_12x24_hover.png` | 12x24 | 4/6/4/6 | hover | NEW: VScrollBar "grabber" / "grabber_highlight" / "grabber_pressed". |
| `scroll_grabber_9s_12x24_pressed.png` | 12x24 | 4/6/4/6 | pressed | NEW: VScrollBar "grabber" / "grabber_highlight" / "grabber_pressed". |
| `swatch_frame_40_normal.png` | 40x40 | 3/3/3/3 | normal | NEW: SwatchTile stylebox; selected replaces the 2 px (1, 0.9, 0.6) rect. |
| `swatch_frame_40_hover.png` | 40x40 | 3/3/3/3 | hover | NEW: SwatchTile stylebox; selected replaces the 2 px (1, 0.9, 0.6) rect. |
| `swatch_frame_40_selected.png` | 40x40 | 3/3/3/3 | selected | NEW: SwatchTile stylebox; selected replaces the 2 px (1, 0.9, 0.6) rect. |
| `hud_hp_frame_104x8.png` | 104x8 | 2/2/2/2 |  | HP frame: draw at (8, 8) instead of the 0.6-black rect; the fill goes at (10, 10). |
| `hud_hp_fill_100x4.png` | 100x4 | 0/0/1/0 |  | HP fill: draw at (10, 10) with region width = 100 * hp / max_hp (like cursor_progress). Replaces #d9534f. |
| `hud_charge_full_11.png` | 11x11 | none (not sliced) |  | charge pip: draw at c - (5, 5) (c = the current diamond centre). Partial fill: keep the 2 px bar, colour b3 e2b04a. |
| `hud_charge_empty_11.png` | 11x11 | none (not sliced) |  | charge pip: draw at c - (5, 5) (c = the current diamond centre). Partial fill: keep the 2 px bar, colour b3 e2b04a. |
| `hud_pip_cost_6.png` | 6x6 | none (not sliced) |  | card cost pip on the hand chip: draw at (cw - 9 - k*6, 3) instead of the 4x4 #ffcf5a square. |
| `hud_chip_frame_64x40_normal.png` | 64x40 | 3/3/3/3 |  | hand chip frame, drawn over the chip art (transparent centre). Replaces the 1 px card-colour outline; keep the 4 px element bar. |
| `hud_chip_frame_64x40_dim.png` | 64x40 | 3/3/3/3 |  | cannot afford: use with the 0.45 modulate on the art. |
| `hud_chip_frame_64x40_cue.png` | 64x40 | 3/3/3/3 |  | cue window open: a steady brass ring. Replaces the 2 px Color.WHITE grow(1) rect (white is over the 246 cap). |
| `hud_plate_9s_24.png` | 24x24 | 6/6/6/6 |  | translucent text plate (deck / disc counts, inventory list, room check line): StyleBoxTexture or NinePatchRect. |
| `arrow_left_16_normal.png` | 16x16 | none (not sliced) | normal | step arrow (◀); centre on a 40x40 button at (12, 12).  |
| `arrow_left_16_pressed.png` | 16x16 | none (not sliced) | pressed | step arrow (◀); centre on a 40x40 button at (12, 12). pressed art is already 1 px lower: same offset. |
| `arrow_left_16_disabled.png` | 16x16 | none (not sliced) | disabled | step arrow (◀); centre on a 40x40 button at (12, 12). no glow; do not modulate further. |
| `arrow_left_24_normal.png` | 24x24 | none (not sliced) | normal | step arrow (◀); centre on a 40x40 button at (8, 8).  |
| `arrow_left_24_pressed.png` | 24x24 | none (not sliced) | pressed | step arrow (◀); centre on a 40x40 button at (8, 8). pressed art is already 1 px lower: same offset. |
| `arrow_left_24_disabled.png` | 24x24 | none (not sliced) | disabled | step arrow (◀); centre on a 40x40 button at (8, 8). no glow; do not modulate further. |
| `step_left_40x40_normal.png` | 40x40 | none (not sliced) | normal | button_40x40_normal + arrow_left_24_normal at (8, 8): use directly as a TextureButton texture |
| `step_left_40x40_pressed.png` | 40x40 | none (not sliced) | pressed | button_40x40_pressed + arrow_left_24_pressed at (8, 8): use directly as a TextureButton texture |
| `step_left_40x40_disabled.png` | 40x40 | none (not sliced) | disabled | button_40x40_disabled + arrow_left_24_disabled at (8, 8): use directly as a TextureButton texture |
| `arrow_right_16_normal.png` | 16x16 | none (not sliced) | normal | step arrow (▶); centre on a 40x40 button at (12, 12).  |
| `arrow_right_16_pressed.png` | 16x16 | none (not sliced) | pressed | step arrow (▶); centre on a 40x40 button at (12, 12). pressed art is already 1 px lower: same offset. |
| `arrow_right_16_disabled.png` | 16x16 | none (not sliced) | disabled | step arrow (▶); centre on a 40x40 button at (12, 12). no glow; do not modulate further. |
| `arrow_right_24_normal.png` | 24x24 | none (not sliced) | normal | step arrow (▶); centre on a 40x40 button at (8, 8).  |
| `arrow_right_24_pressed.png` | 24x24 | none (not sliced) | pressed | step arrow (▶); centre on a 40x40 button at (8, 8). pressed art is already 1 px lower: same offset. |
| `arrow_right_24_disabled.png` | 24x24 | none (not sliced) | disabled | step arrow (▶); centre on a 40x40 button at (8, 8). no glow; do not modulate further. |
| `step_right_40x40_normal.png` | 40x40 | none (not sliced) | normal | button_40x40_normal + arrow_right_24_normal at (8, 8): use directly as a TextureButton texture |
| `step_right_40x40_pressed.png` | 40x40 | none (not sliced) | pressed | button_40x40_pressed + arrow_right_24_pressed at (8, 8): use directly as a TextureButton texture |
| `step_right_40x40_disabled.png` | 40x40 | none (not sliced) | disabled | button_40x40_disabled + arrow_right_24_disabled at (8, 8): use directly as a TextureButton texture |
| `cursor_tile_32.png` | 32x32 | none (not sliced) |  | mining target, draw at cell top-left, steady (no pulse). Colour f1e4c4, max 241 |
| `cursor_tile_32_blocked.png` | 32x32 | none (not sliced) |  | target out of reach / not minable; same shape, b5524a |
| `cursor_progress_30x3.png` | 30x3 | 1/0/1/0 |  | mine progress: draw at cell +(1,28), region width = 30*progress |
| `cursor_progress_bg_30x3.png` | 30x3 | none (not sliced) |  | track behind the progress fill |

## Layout used in the mocks (suggested, matches SLICE_GAPS §7.4)

- The panel is centred: (140, 70) on 640x360. The top HUD (coins, hand) stays visible.
- Header: the title at (16, 16) inside the panel and the `ash_coin` icon plus count at the top right.
- Shop tabs: **Buy** (default, `tab_buy` icon) and **Sell** (`tab_sell`). Bench tabs: **Defence**, **House**, **Pages** (`tab_defence`, `tab_house`, `tab_page`), matching the `tab` field in `bench_recipes`.
- Rows are **44 px** tall (`row_44_*`, 2 px gap). Four rows fit under the header; the list scrolls. Each row has the 32x32 icon at (6, 6), the name, the stock or count, and the price with a 16 px `ash_coin`. **Dim rows** (cannot afford or cannot sell) use `row_44_dim` and modulate the icon and text to about 0.55.
- Steppers: `button_40x40_*` plus `glyph_minus` / `glyph_plus`. Confirm: `button_96x40_*` (disabled state when the row is dim). Close: `button_40x40_*` plus `glyph_x` at the panel's top right.
- Focus order for gamepad (tab → row → steppers → Confirm → Close) uses `focus_ring` sliced around the focused control, expanded 2 px.
- All hit targets are 40x40 or larger.

## Step arrows (World Creation > Tuning, added 2026-11-30)

For the ◀ value ▶ steppers. Script: `tools/make_step_arrows.py`. Original stepped-triangle arrows, with the same cream fill, shaded bottom edge and `#09070d` outline as the `glyph_*` pieces. All are static, with no glow.

| File | Size | Offset in a 40x40 button | Use |
|---|---|---|---|
| `arrow_left_24_<state>.png`, `arrow_right_24_<state>.png` | 24x24 | **(8, 8)** | **default** for the Tuning tab steppers in `button_40x40_*` (the Tuning row is a 44 px row, as in the mock) |
| `arrow_left_16_<state>.png`, `arrow_right_16_<state>.png` | 16x16 | **(12, 12)** | compact steppers: smaller controls, or a stepper next to the 16 px `glyph_minus` / `glyph_plus`, which uses the same size and weight |
| `step_left_40x40_<state>.png`, `step_right_40x40_<state>.png` | 40x40 | (already composited) | `button_40x40_<state>` plus the 24 px arrow at (8, 8), ready for a TextureButton |

`<state>` is `normal`, `pressed` or `disabled`:
- **normal** (step 4): cream fill (`#f1e4c4`), shaded bottom edge (`#c8b48e`), ink outline (`#120c18`).
- **pressed**: reads as pushed in. The arrow is **1 px lower inside its own file** and brass (`#f2d27e` fill, `#b07a30` edge). Use the **same offset** as normal; do not add your own shift.
- **disabled**: plum (`#4c3850`, edge `#3c2c44`) on a soft outline (`#2a1e30`), low contrast, no glow. Do **not** also modulate it down; the art is already dimmed.
- Each arrow is horizontally symmetric about its centre (even width), so left and right sit at exactly the same position. Ink box: 24 px arrow x 7-16, y 4-19 (pressed y 5-20); 16 px arrow x 4-11, y 2-13 (pressed y 3-14).

**Godot hints**
- Simplest: a `TextureButton` (40x40, `stretch_mode = KEEP_CENTERED`, `ignore_texture_size` off) with `texture_normal` = `step_left_40x40_normal.png`, `texture_pressed` = `step_left_40x40_pressed.png`, `texture_disabled` = `step_left_40x40_disabled.png` (and `texture_hover` = normal). Add `texture_focused` = nothing, and draw the `focus_ring` around it as elsewhere.
- With a themed `Button`: StyleBoxTexture overrides `normal` / `pressed` / `disabled` = `button_40x40_*` (texture margins 6), `custom_minimum_size = 40x40`, `icon` = `arrow_left_24_normal.png`, `icon_alignment = CENTER`, `expand_icon = false`. A Button has one icon, so swap it to the `_pressed` / `_disabled` file in code (on `button_down` / `button_up`, and when you set `disabled`). Or keep the normal icon and accept the colour change from the stylebox only. Leave `icon_*_color` at white so the art is not tinted twice.
- At the min / max of a value, set `disabled = true` on that side (as the mock row "at minimum" shows). Hold-to-repeat, if any, should step at a steady rate; nothing in the art animates.

- Previews: `previews/step_arrows_4x.png` (every icon bare and on its button state) and `previews/step_arrows_tuning_row_mock_2x.png` (+ `_1x`: a Tuning row in normal, pressed, at-minimum and locked states).

## Previews

- `previews/shop_mock_640x360_2x.png` and `previews/bench_mock_640x360_2x.png` (plus `_1x`): the full UI over the house scene with real icons.
- `previews/panels_2x.png`, `previews/shop_corner_4x.png`, `previews/bench_corner_4x.png`, `previews/ui_pieces_2x.png` (every piece, plus a 200x120 slice test).
- Text in the mocks is the PIL default font, a stand-in only; the game draws its own text.

## Mining cursor (refine step 2)
`cursor_tile_32.png` (warm off-white `f1e4c4`, max 241) and `cursor_tile_32_blocked.png` (`b5524a`) are corner brackets with a 1 px dark backing inside, 32x32, drawn at the target cell top-left. They are **steady: no pulse, no blink**. `cursor_progress_30x3.png` / `cursor_progress_bg_30x3.png` are the mine-progress bar: draw at cell + (1,28) and set the region width to 30 × progress. Replaces `world._draw_overlay` `Color(1,0.95,0.8,0.9)` (near white). Built by `tools/make_cursor.py` (make_ui.py calls `add(SL)`).
