#!/usr/bin/env bash
# Batch 9 full: per-biome (+ extra scene) before/after at 1280x720. before = this commit at 1x (override.cfg: 640x360,
# canvas_scale 1, art_scale 1) upscaled 2x nearest; after = the 2x build. Writes docs/shots/render/batch9/full/
# <scene>_before.png, <scene>_after.png, <scene>_compare.png (before over after, 1280x1448) and <scene>_compare_small.jpg (< 450 KB).
set -euo pipefail
cd "$(dirname "$0")/.."
[ "$(git rev-parse --abbrev-ref HEAD)" = "hd-preview" ] || { echo "hd-preview only"; exit 1; }
OUT=docs/shots/render/batch9/full; TMP=/tmp/b9full; mkdir -p "$OUT" "$TMP"
SCENES=${SCENES:-"forest cave cutstone frost_surface palefen overview boss pets mount furniture armor_worn lineup town_rooms"}
shoot() { xvfb-run -a -s "-screen 0 1280x720x24" timeout 150 godot --path . res://scenes/main.tscn --rendering-driver opengl3 -- --seed=4242 --shot="$1" --after-fade --out="$2" >/dev/null 2>&1 || echo "shot $1 failed"; }
[ -e override.cfg ] && { echo "override.cfg exists; refusing"; exit 1; }
printf '[display]\n\nwindow/size/viewport_width=640\nwindow/size/viewport_height=360\n\n[riven]\n\nrender/canvas_scale=1.0\nrender/art_scale=1\n' > override.cfg
trap 'rm -f override.cfg' EXIT
for s in $SCENES; do shoot "$s" "$TMP/${s}_1x.png"; done
rm -f override.cfg
for s in $SCENES; do shoot "$s" "$TMP/${s}_2x.png"; done
python3 - "$OUT" "$TMP" $SCENES << 'PY'
import sys, os
from PIL import Image
out, tmp, scenes = sys.argv[1], sys.argv[2], sys.argv[3:]
for s in scenes:
    b1, a2 = f"{tmp}/{s}_1x.png", f"{tmp}/{s}_2x.png"
    if not (os.path.exists(b1) and os.path.exists(a2)):
        print("missing", s); continue
    b = Image.open(b1).convert("RGB").resize((1280, 720), Image.NEAREST); a = Image.open(a2).convert("RGB")
    b.save(f"{out}/{s}_before.png"); a.save(f"{out}/{s}_after.png")
    c = Image.new("RGB", (1280, 1448), (18, 12, 24)); c.paste(b, (0, 0)); c.paste(a, (0, 728)); c.save(f"{out}/{s}_compare.png")
    q = 88
    while True:
        c.save(f"{out}/{s}_compare_small.jpg", quality=q, optimize=True)
        if os.path.getsize(f"{out}/{s}_compare_small.jpg") < 450_000 or q <= 40: break
        q -= 6
PY
ls -l "$OUT"
