#!/usr/bin/env bash
# Batch 10: mining through the layer boundary, per biome, before / after at 1280x720 (both 2x builds).
# before = --gen=11 --no-blend (straight boundary, no overlays / transition art); after = gen 12 + blend (placeholders
# until Squid's art is approved). Writes docs/shots/render/batch10/dig_<biome>_{before,after,compare}.png and
# dig_<biome>_compare_small.jpg (< 450 KB).
set -euo pipefail
cd "$(dirname "$0")/.."
[ "$(git rev-parse --abbrev-ref HEAD)" = "hd-preview" ] || { echo "hd-preview only"; exit 1; }
OUT=docs/shots/render/batch10; TMP=/tmp/b10shots; mkdir -p "$OUT" "$TMP"
BIOMES=${BIOMES:-"ashwood caves cutstone frost palefen"}
shoot() { xvfb-run -a -s "-screen 0 1280x720x24" timeout 150 godot --path . res://scenes/main.tscn --rendering-driver opengl3 -- --seed=4242 --shot="$1" --after-fade --out="$2" ${3:-} 2>&1 | grep "\[dig\]" || echo "shot $1 failed"; }
for b in $BIOMES; do shoot "dig_$b" "$TMP/${b}_before.png" "--gen=11 --no-blend"; shoot "dig_$b" "$TMP/${b}_after.png"; done
python3 - "$OUT" "$TMP" $BIOMES << 'PY'
import sys, os
from PIL import Image
out, tmp, bs = sys.argv[1], sys.argv[2], sys.argv[3:]
for s in bs:
    b1, a2 = f"{tmp}/{s}_before.png", f"{tmp}/{s}_after.png"
    if not (os.path.exists(b1) and os.path.exists(a2)):
        print("missing", s); continue
    b = Image.open(b1).convert("RGB"); a = Image.open(a2).convert("RGB")
    b.save(f"{out}/dig_{s}_before.png"); a.save(f"{out}/dig_{s}_after.png")
    c = Image.new("RGB", (1280, 1448), (18, 12, 24)); c.paste(b, (0, 0)); c.paste(a, (0, 728)); c.save(f"{out}/dig_{s}_compare.png")
    q = 88
    while True:
        c.save(f"{out}/dig_{s}_compare_small.jpg", quality=q, optimize=True)
        if os.path.getsize(f"{out}/dig_{s}_compare_small.jpg") < 450_000 or q <= 40: break
        q -= 6
PY
ls -l "$OUT"
