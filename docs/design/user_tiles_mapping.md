# The user's repainted terrain tiles → atlas slots

2026-11-30 13:05 CST (user via Chaz). Sources (read only): `/workspace/assets-incoming/riven/user_tiles/`. Each sheet is Squid's 8×3 slot layout repainted larger and not on a uniform grid: columns are sheet width / 8 (216 px for dirt and cave, 224 px for tan), row bands were measured from the art (slope peaks, feet). Each source rect was fitted to 32×32 with a premultiplied box (area) resize, alpha threshold 0.5, a 40-colour per-set median-cut palette (no dither), max channel capped at 246 (hue kept). The dark sheet background was cleared to transparent only where it is a large dark area (so the cave's dark mortar stays), with a 6 px grow to remove the JPG halo. Nothing else was restyled.

Pre-swap atlas (png, _n, _e, json): `assets/tiles/pre_user_swap/`. Tool: `/workspace/riven-codex-tilework/cut.py` + `apply.py` (outside the repo).

| Sheet | Atlas rows | Ids | Used in game as |
|---|---|---|---|
| riven_dirt_user.jpg (1728×1152) | 0-2 (replaced) | 0-23 `forest/*` | dirt (fill_a/b + extra variants foot_45_r/l), grass (edge_n) |
| riven_cobble_mossy_caves_user.jpg (1728×1152) | 3-5 (replaced) | 24-47 `cave/*` | stone (fill_a/b, foot_45_r/l, edge_n), bedrock (darkened) |
| riven_cobble_tan_ruins_user.jpg (1792×1008) | 37-39 (new) | 296-319 `ruin/*` | Cutstone-biome surface ruins (street crust, ruin walls, pillars): runtime column 17 |

Source rects are `[left, top, right, bottom)` in sheet pixels. Coverage = opaque share of the 32 px cell.

## riven_dirt_user.jpg

| Slot | Id | Atlas (col,row) | Source rect | Scale x / y | Coverage |
|---|---|---|---|---|---|
| fill_a | 0 | (0,0) | [0, 152, 216, 408) | 6.75 / 8.00 | 100% |
| fill_b | 1 | (1,0) | [216, 152, 432, 408) | 6.75 / 8.00 | 100% |
| edge_n | 2 | (2,0) | [432, 126, 648, 408) | 6.75 / 8.81 | 95% |
| edge_s | 3 | (3,0) | [648, 152, 864, 408) | 6.75 / 8.00 | 100% |
| edge_w | 4 | (4,0) | [864, 152, 1080, 408) | 6.75 / 8.00 | 100% |
| edge_e | 5 | (5,0) | [1080, 152, 1296, 408) | 6.75 / 8.00 | 100% |
| outer_nw | 6 | (6,0) | [1296, 126, 1512, 408) | 6.75 / 8.81 | 96% |
| outer_ne | 7 | (7,0) | [1512, 126, 1728, 408) | 6.75 / 8.81 | 94% |
| outer_sw | 8 | (0,1) | [0, 408, 216, 655) | 6.75 / 7.72 | 99% |
| outer_se | 9 | (1,1) | [216, 408, 432, 655) | 6.75 / 7.72 | 75% |
| inner_nw | 10 | (2,1) | [432, 408, 648, 655) | 6.75 / 7.72 | 100% |
| inner_ne | 11 | (3,1) | [648, 408, 864, 655) | 6.75 / 7.72 | 100% |
| inner_sw | 12 | (4,1) | [864, 408, 1080, 655) | 6.75 / 7.72 | 100% |
| inner_se | 13 | (5,1) | [1080, 408, 1296, 655) | 6.75 / 7.72 | 97% |
| slope45_r | 14 | (6,1) | [1296, 408, 1512, 655) | 6.75 / 7.72 | 56% |
| slope45_l | 15 | (7,1) | [1512, 408, 1728, 655) | 6.75 / 7.72 | 55% |
| slope21_r_lo | 16 | (0,2) | [0, 657, 216, 921) | 6.75 / 8.25 | 28% |
| slope21_r_hi | 17 | (1,2) | [216, 657, 432, 921) | 6.75 / 8.25 | 77% |
| slope21_l_hi | 18 | (2,2) | [432, 657, 648, 921) | 6.75 / 8.25 | 79% |
| slope21_l_lo | 19 | (3,2) | [648, 657, 864, 921) | 6.75 / 8.25 | 31% |
| foot_45_r | 20 | (4,2) | [864, 657, 1080, 921) | 6.75 / 8.25 | 100% |
| foot_45_l | 21 | (5,2) | [1080, 657, 1296, 921) | 6.75 / 8.25 | 100% |
| foot_21_r | 22 | (6,2) | [1296, 657, 1512, 921) | 6.75 / 8.25 | 100% |
| foot_21_l | 23 | (7,2) | [1512, 657, 1728, 921) | 6.75 / 8.25 | 100% |

## riven_cobble_mossy_caves_user.jpg

| Slot | Id | Atlas (col,row) | Source rect | Scale x / y | Coverage |
|---|---|---|---|---|---|
| fill_a | 24 | (0,3) | [0, 46, 216, 300) | 6.75 / 7.94 | 100% |
| fill_b | 25 | (1,3) | [216, 46, 432, 300) | 6.75 / 7.94 | 100% |
| edge_n | 26 | (2,3) | [432, 8, 648, 300) | 6.75 / 9.12 | 100% |
| edge_s | 27 | (3,3) | [648, 46, 864, 300) | 6.75 / 7.94 | 100% |
| edge_w | 28 | (4,3) | [864, 46, 1080, 300) | 6.75 / 7.94 | 100% |
| edge_e | 29 | (5,3) | [1080, 46, 1296, 300) | 6.75 / 7.94 | 100% |
| outer_nw | 30 | (6,3) | [1296, 8, 1512, 300) | 6.75 / 9.12 | 99% |
| outer_ne | 31 | (7,3) | [1512, 8, 1728, 300) | 6.75 / 9.12 | 100% |
| outer_sw | 32 | (0,4) | [0, 308, 216, 551) | 6.75 / 7.59 | 99% |
| outer_se | 33 | (1,4) | [216, 308, 432, 551) | 6.75 / 7.59 | 100% |
| inner_nw | 34 | (2,4) | [432, 308, 648, 551) | 6.75 / 7.59 | 100% |
| inner_ne | 35 | (3,4) | [648, 308, 864, 551) | 6.75 / 7.59 | 100% |
| inner_sw | 36 | (4,4) | [864, 308, 1080, 551) | 6.75 / 7.59 | 100% |
| inner_se | 37 | (5,4) | [1080, 308, 1296, 551) | 6.75 / 7.59 | 100% |
| slope45_r | 38 | (6,4) | [1296, 308, 1512, 551) | 6.75 / 7.59 | 56% |
| slope45_l | 39 | (7,4) | [1512, 308, 1728, 551) | 6.75 / 7.59 | 62% |
| slope21_r_lo | 40 | (0,5) | [0, 558, 216, 821) | 6.75 / 8.22 | 25% |
| slope21_r_hi | 41 | (1,5) | [216, 558, 432, 821) | 6.75 / 8.22 | 75% |
| slope21_l_hi | 42 | (2,5) | [432, 558, 648, 821) | 6.75 / 8.22 | 81% |
| slope21_l_lo | 43 | (3,5) | [648, 558, 864, 821) | 6.75 / 8.22 | 32% |
| foot_45_r | 44 | (4,5) | [864, 558, 1080, 821) | 6.75 / 8.22 | 97% |
| foot_45_l | 45 | (5,5) | [1080, 558, 1296, 821) | 6.75 / 8.22 | 100% |
| foot_21_r | 46 | (6,5) | [1296, 558, 1512, 821) | 6.75 / 8.22 | 100% |
| foot_21_l | 47 | (7,5) | [1512, 558, 1728, 821) | 6.75 / 8.22 | 100% |

## riven_cobble_tan_ruins_user.jpg

| Slot | Id | Atlas (col,row) | Source rect | Scale x / y | Coverage |
|---|---|---|---|---|---|
| fill_a | 296 | (0,37) | [0, 118, 224, 370) | 7.00 / 7.88 | 100% |
| fill_b | 297 | (1,37) | [224, 118, 448, 370) | 7.00 / 7.88 | 100% |
| edge_n | 298 | (2,37) | [448, 20, 672, 370) | 7.00 / 10.94 | 97% |
| edge_s | 299 | (3,37) | [672, 118, 896, 370) | 7.00 / 7.88 | 100% |
| edge_w | 300 | (4,37) | [896, 118, 1120, 370) | 7.00 / 7.88 | 100% |
| edge_e | 301 | (5,37) | [1120, 118, 1344, 370) | 7.00 / 7.88 | 100% |
| outer_nw | 302 | (6,37) | [1344, 20, 1568, 370) | 7.00 / 10.94 | 97% |
| outer_ne | 303 | (7,37) | [1568, 20, 1792, 370) | 7.00 / 10.94 | 97% |
| outer_sw | 304 | (0,38) | [0, 378, 224, 605) | 7.00 / 7.09 | 99% |
| outer_se | 305 | (1,38) | [224, 378, 448, 605) | 7.00 / 7.09 | 100% |
| inner_nw | 306 | (2,38) | [448, 378, 672, 605) | 7.00 / 7.09 | 100% |
| inner_ne | 307 | (3,38) | [672, 378, 896, 605) | 7.00 / 7.09 | 100% |
| inner_sw | 308 | (4,38) | [896, 378, 1120, 605) | 7.00 / 7.09 | 100% |
| inner_se | 309 | (5,38) | [1120, 378, 1344, 605) | 7.00 / 7.09 | 100% |
| slope45_r | 310 | (6,38) | [1344, 378, 1568, 605) | 7.00 / 7.09 | 58% |
| slope45_l | 311 | (7,38) | [1568, 378, 1792, 605) | 7.00 / 7.09 | 63% |
| slope21_r_lo | 312 | (0,39) | [0, 610, 224, 858) | 7.00 / 7.75 | 25% |
| slope21_r_hi | 313 | (1,39) | [224, 610, 448, 858) | 7.00 / 7.75 | 77% |
| slope21_l_hi | 314 | (2,39) | [448, 610, 672, 858) | 7.00 / 7.75 | 83% |
| slope21_l_lo | 315 | (3,39) | [672, 610, 896, 858) | 7.00 / 7.75 | 32% |
| foot_45_r | 316 | (4,39) | [896, 610, 1120, 858) | 7.00 / 7.75 | 97% |
| foot_45_l | 317 | (5,39) | [1120, 610, 1344, 858) | 7.00 / 7.75 | 100% |
| foot_21_r | 318 | (6,39) | [1344, 610, 1568, 858) | 7.00 / 7.75 | 100% |
| foot_21_l | 319 | (7,39) | [1568, 610, 1792, 858) | 7.00 / 7.75 | 100% |

## Unmapped / needs review

- **Missing slots: none.** All 24 slots of each sheet were found and mapped; no art was invented.
- **Edges and corners are plain fill in the user's art.** edge_s / edge_w / edge_e and the inner corners (and the feet 20-23) are cut from a continuous painted field, so they carry no edge rim (only edge_n, outer_nw and outer_ne have a cap; dirt inner_nw/ne have small grass tufts; dirt outer_sw / tan outer_sw are rounded). The game renders blocky terrain from fill + edge_n only, so this has no visible effect today; if real edge pieces are wanted, that is a Squid / user follow-up.
- **dirt outer_se (id 9):** the user drew a diagonal transparent chamfer (75% coverage) while the collision is a full square. Kept as drawn; review if that slot ever gets used.
- **Dirt grass tuft above fill_a** sits above the tile frame and was dropped.
- **Grass-capped cells are fitted a little shorter vertically** (cap slots start at the blade tips: dirt 282 src px → 32, scale 8.8 vs 8.0 for plain cells).
- **Moss / grass band across the whole top row of the cave and tan sheets:** only the cap slots keep it; the other row-0 slots start under the band.
- **Guide-line cleanup (approved 2026-11-30 13:24 CST):** two source guide lines were repaired from the neighbouring pixels of the user's art (each line pixel takes the colour of the side that continues the stone / mortar), with the `_n` cells regenerated; nothing else changed (dirt outer_se's diagonal kept). The tan dark bar actually sits on the bottom pixel row of **ruin/edge_s (3,37)** (y 1215, x 98-129; the earlier note said inner_ne (3,38), one row off): 30 px there + 2 px in ruin/edge_w (4,37). The cave light seam is x 129, y 96-128 in **cave/edge_w (4,3)**: 31 px + 1 px in cave/inner_sw (4,4). Normals changed 61 / 5 / 89 / 4 px in those cells. Reference copy of the 10d519d atlas: `assets/tiles/ref_10d519d/`.
- **Guide-line cleanup pass 2 (approved 2026-11-30 13:33 CST):** the remaining three marks, repaired the same way: the dark bar on cave/edge_s (3,3) (y 127, x 98-129; 29 px, plus 2 px in cave/edge_w (4,3)), the dark stroke in cave/inner_nw (2,4) (x 65, y 128-159; 30 px) and the light seam in ruin/edge_w (4,37) (x 130, y 1184-1215; 31 px; it ends at the bar, so row 38 had none). A few line pixels already matched their repair and stay as they were. Totals vs 10d519d (atlas / normals): (3,37) 30/61, (4,37) 33/92, (4,3) 32/89, (4,4) 1/4, (3,3) 29/60, (2,4) 30/92; emissive 0. Close-ups: `docs/shots/render/user_tiles/cleanup_*_atlas8x_*.png`.
- **Unused source art:** below the third row (dirt y 921-977 rim, cave y 821-1151, tan y 858-1007).
- **Variants:** Squid's row-29 refine variants (forest fill_c/d, edge_n_b/c, cave fill_c/d, edge_n_b) no longer feed dirt / grass / stone / bedrock, so his art doesn't mix with the user's; the extra hash variants now point at the user's plain feet slots (foot_45_r/l) and edge_n. Row 29 itself is untouched.
- **Normal maps:** the `_n` cells for rows 0-5 and 37-39 were regenerated from each cell's luminance gradient (gentle, flat 128,128,255 where transparent). `_e` is black there (rows 0-5 had no emissive pixels before).
- **Saves:** ids 0-47 keep their coordinates; ruin cells are still block id 4 (cutstone), only drawn from the new column, so world gen, checksum and saves are unchanged. The Embercantor nave and player-placed cutstone keep Squid's cut stone.
