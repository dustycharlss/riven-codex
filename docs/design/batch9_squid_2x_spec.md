# Batch 9 HD slice: the 2x art spec for Squid (branch `hd-preview`, test slice only, not live)

**Engine:** the internal render is now 1280×720 (was 640×360), with the canvas at scale 2. The world stays in the same units:
`World.TILE` is still 32 units, the camera shows the same tiles, and speeds, pivots, hitboxes and `<id>.json` meta are unchanged.
A 2x file is drawn at half size in world units, so every one of its pixels is visible. A 1x file with no 2x version is drawn as now
(nearest-neighbour, so each 1x pixel becomes a 2×2 block).

## Rules for every 2x file
1. **Exactly 2× the pixel size of the 1x file it replaces**, same frame count, same frame order, same strip layout (horizontal strips,
   no margins, no padding). Example: `idle.png` 384×64 (6 frames of 64×64) → 2x `idle.png` 768×128 (6 frames of 128×128).
2. **Same path, under `assets/hd/`**: `assets/<path>.png` → `assets/hd/<path>.png`, e.g.
   `assets/enemies/cinderhide/idle.png` → `assets/hd/enemies/cinderhide/idle.png`. Please deliver the same tree under
   `/workspace/assets-incoming/riven-hd/` (we copy it; we never edit the drop). A README listing the files helps.
3. **No new json.** `<id>.json` (frame_size, pivot, fps, segments, tell_frame) stays in 1x units and is not copied to `hd/`.
   Pivots must land on the same spot: 1x pivot (40, 52) = 2x pixel (80, 104).
4. **Maps at 2x:** `_n` (normal) and `_e` (emissive mask) sit beside the 2x diffuse with the same name rule
   (`idle_n.png`, `idle_e.png`) at the **same 2x size**. `_n` uses the same encoding as now (RGB tangent normal, light top-left);
   `_e` stays 8-bit L, 255 = emissive. If a 2x diffuse has no 2x `_n`, the engine does **not** fall back to the 1x `_n`
   (it would misalign): the sprite is drawn flat. So ship `_n` with every lit 2x strip, or say which ones are meant to be flat.
5. **Hero paper doll:** same index greys as now (the palette swap reads the 4 grey stops of `assets/player/palettes/source`), so
   2x layers must use only those greys plus outline. Body-type subfolders (`compact/`, `tall/`) the same as 1x.
6. **Tiles:** tile is **64×64 px** at 2x (32 at 1x). `riven_tiles_32.png` 256×1664 → `assets/hd/tiles/riven_tiles_32.png`
   512×3328, same atlas coords, plus `_n` / `_e` at the same 2x size. Keep the file name (the json and the TileSet stay 1x).
7. **Backgrounds:** `assets/bg/ashwood_{far,mid,near}.png` 640×360 → 1280×720 each, wrapping horizontally like now.
8. **UI / HUD:** each UI png at 2× its size, same file name, under `assets/hd/ui/`. 9-slice margins double too
   (the engine doubles them from `ui_slices.json`); 40×40 buttons become 80×80 px files (still 40 logical px on screen).
9. **Brightness:** max channel 246 everywhere (diffuse and what `_e` lights). No flashing frames.
10. **Readability (docs/design/READABILITY_STYLE.md):** fewer colours per sprite, large flat shade areas, no dithering or noise on
    tiles, a clear dark 1–2 px outline at 2x (1 px at 2x is the old half pixel; 2 px reads like today's 1 px), backgrounds
    calmer and lower in contrast than the foreground, capped detail density.

## The slice (what to deliver first)
| What | 1x path (source of sizes) | 2x frame |
|---|---|---|
| Hero base: body standard, all 8 clips (idle, run, jump, dodge, light_attack, parry, cast, turn) + default head/face/eyes/hair/top/bottom/boots/cape (the default adept outfit: adept_coat and its matching pieces) | `assets/player/layers/...` 64×64 frames | 128×128 |
| One armor set: Ashiron (helm, body, legs) | `assets/player/layers/{headwear/ashiron_helm,top/ashiron_body,bottom/ashiron_legs}` | 128×128 |
| Forest / Ashwood tiles | `assets/tiles/riven_tiles_32.png` (rows 0–2 forest, plus row 6 ores, row 7 back walls) | 64×64 tile |
| Ashwood background | `assets/bg/ashwood_{far,mid,near}.png` 640×360 | 1280×720 |
| Foe 1: Cinderhide Stalker (all 7 anims) | `assets/enemies/cinderhide/` 80×56 | 160×112 |
| Foe 2: Pitchurn Spitter (all 7 anims) | `assets/enemies/pitchurn/` 64×64 | 128×128 |
| Foe 3: Rillskulk (all 6 anims) | `assets/enemies/rillskulk/` 48×40 | 96×80 |
| Townsperson: Peddler (trader, all 8 anims) | `assets/npc/trader/` 80×72 | 160×144 |
| HUD: hp frame/fill, charge pips, chip frames, hud plate, buttons 40×40 / 96×40, panel 9-slices, row_44 | `assets/ui/hud_*`, `button_*`, `panel_9s_48`, `row_44_*` | 2× each |

Glyphs (`assets/enemies/glyphs/`) and card art can stay 1x for this slice.
