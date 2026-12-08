#!/usr/bin/env bash
# Batch 12 shots (docs/shots/render/batch12/), 1280x720, seed 4242, hd-preview only.
#  torch_cave_{before,after,compare}: the same dug tunnel (20 rows down, solid rock round it, a stone pillar), without and with the four
#     torch looks. Wall darkness is on in both: the rock more than two layers from the air stays black, torchlight does not lift it.
#  torch_poses.png: the four looks close up (floor, left wall, right wall, back wall; 3x nearest crops of a daylight-tint shot).
#  torch_craft_menu.png: C / pause Craft (no station): Torch, 1 wood + 1 stone -> 4.
#  torch_cave_1x.png: the torch cave on the 1x build (fallback art), upscaled 2x nearest.
# Every compare / sheet also gets a *_small.jpg under 450 KB.
set -euo pipefail
cd "$(dirname "$0")/.."
[ "$(git rev-parse --abbrev-ref HEAD)" = "hd-preview" ] || { echo "hd-preview only"; exit 1; }
OUT=docs/shots/render/batch12; TMP=/tmp/b12shots; mkdir -p "$OUT" "$TMP"
[ -e override.cfg ] && { echo "override.cfg exists; refusing"; exit 1; }
shoot() { xvfb-run -a -s "-screen 0 1280x720x24" timeout 150 godot --path . res://scenes/main.tscn --rendering-driver opengl3 -- --seed=4242 --shot="$1" --after-fade --out="$2" ${3:-} >/dev/null 2>&1 || true; [ -s "$2" ] || echo "shot $1 failed"; }
trap 'rm -f override.cfg' EXIT
shoot dig_ashwood "$TMP/cave_before.png" "--solid --pillar --deep"
shoot dig_ashwood "$TMP/cave_after.png" "--solid --torches --deep"
shoot dig_ashwood "$TMP/poses_src.png" "--solid --torches --bright"
shoot craft_torch "$TMP/craft.png"
# strict light cap: clean shots (no HUD / cursor), NO flame allowance: every displayed pixel <= 246
shoot torch_cave "$TMP/clean_torch_cave.png" "--clean"
shoot torch_room "$TMP/clean_torch_room.png" "--clean"
shoot dig_ashwood "$TMP/clean_cave_poses.png" "--clean --solid --torches --bright"
printf '[display]\n\nwindow/size/viewport_width=640\nwindow/size/viewport_height=360\n\n[riven]\n\nrender/canvas_scale=1.0\nrender/art_scale=1\n' > override.cfg
shoot dig_ashwood "$TMP/cave_1x.png" "--solid --torches --deep"
rm -f override.cfg
python3 - "$OUT" "$TMP" << 'PY'
import sys, os
from PIL import Image, ImageDraw
out, tmp = sys.argv[1], sys.argv[2]
def ld(p):
    im = Image.open(p).convert("RGB")
    return im.resize((1280, 720), Image.NEAREST) if im.size != (1280, 720) else im
def small(c, path):
    q = 88
    while True:
        c.save(path, quality=q, optimize=True)
        if os.path.getsize(path) < 450_000 or q <= 40: break
        q -= 6
def stack(ims):
    c = Image.new("RGB", (1280, 728 * len(ims) - 8), (18, 12, 24))
    for i, im in enumerate(ims): c.paste(im, (0, 728 * i))
    return c
a, b = ld(f"{tmp}/cave_before.png"), ld(f"{tmp}/cave_after.png")
a.save(f"{out}/torch_cave_before.png"); b.save(f"{out}/torch_cave_after.png")
c = stack([a, b]); c.save(f"{out}/torch_cave_compare.png"); small(c, f"{out}/torch_cave_compare_small.jpg")
small(b, f"{out}/torch_cave_after_small.jpg")
ld(f"{tmp}/cave_1x.png").save(f"{out}/torch_cave_1x.png"); small(ld(f"{tmp}/cave_1x.png"), f"{out}/torch_cave_1x_small.jpg")
# poses: crops around the four torches. Camera centre = the player's cell (best+5); 64 px per tile; the tunnel row s+5 is centred at y 308, the floor row s+6 at 372.
src = ld(f"{tmp}/poses_src.png")
panels = [("floor", 512, 340, 160), ("left wall", 896, 308, 128), ("right wall", 768, 308, 128), ("back wall", 576, 308, 128)]
S = 3
W = 128 * S
sheet = Image.new("RGB", (W * 4 + 5 * 8, 160 * S + 40), (18, 12, 24))
dr = ImageDraw.Draw(sheet)
for i, (nm, cx, cy, h) in enumerate(panels):
    crop = src.crop((cx - 64, cy - 80, cx + 64, cy + 80)).resize((W, 160 * S), Image.NEAREST)
    sheet.paste(crop, (8 + i * (W + 8), 32))
    dr.text((14 + i * (W + 8), 10), nm, fill=(235, 225, 200))
sheet.save(f"{out}/torch_poses.png"); small(sheet, f"{out}/torch_poses_small.jpg")
cr = ld(f"{tmp}/craft.png"); cr.save(f"{out}/torch_craft_menu.png"); small(cr, f"{out}/torch_craft_menu_small.jpg")
import json
cap = {}
for nm in ("clean_torch_cave", "clean_torch_room", "clean_cave_poses"):
    im = Image.open(f"{tmp}/{nm}.png").convert("RGB")
    px = im.load()
    W, H = im.size
    mxv = 0; over = 0
    for y in range(H):
        for x in range(W):
            m = max(px[x, y])
            mxv = max(mxv, m); over += m > 246
    cap[nm] = {"max_channel": mxv, "pixels_over_246": over}
cap["ok"] = all(v["pixels_over_246"] == 0 for v in cap.values() if isinstance(v, dict))
json.dump(cap, open(f"{out}/torch_cap.json", "w"), indent=1)
print("light cap (strict, no flame allowance):", cap)
PY
ls -l "$OUT" | awk '{print $5, $9}'
