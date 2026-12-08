#!/usr/bin/env bash
# Batch 11 shots (docs/shots/render/batch11/), 1280x720, seed 4242, hd-preview only.
#  stone_<biome>_{old1x,squid2x,dense2x}.png + stone_<biome>_compare.png (three stacked) + stone_closeup.png:
#     the same dug wall with the old 1x cobbles (1x build, upscaled 2x nearest), Squid's flat 2x stone (the sheets of commit
#     $SQUID_REF swapped in for the shot, restored after) and the new dense 2x stone. Darkness and blend lips are off so
#     only the rock differs.
#  dark_<biome>_{before,after,compare}.png: digging into a solid stone mass (--solid), dark_<biome>_natural_compare: the same dig in the real terrain; wall darkness wall darkness off vs on (dense stone, blend on; --bright = daylight tint so the darkness reads on its own).
#  dark_ashwood_1x_after.png: the same with the 1x build (upscaled), darkness on.
# Every compare also gets a *_small.jpg under 450 KB.
set -euo pipefail
cd "$(dirname "$0")/.."
[ "$(git rev-parse --abbrev-ref HEAD)" = "hd-preview" ] || { echo "hd-preview only"; exit 1; }
SQUID_REF=${SQUID_REF:-29433125}
OUT=docs/shots/render/batch11; TMP=/tmp/b11shots; mkdir -p "$OUT" "$TMP"
BIOMES=${BIOMES:-"ashwood caves cutstone frost palefen"}
STONE_BIOMES=${STONE_BIOMES:-"ashwood caves frost palefen"}
SHEETS="assets/hd/tiles/riven_tiles_32.png assets/hd/tiles/riven_tiles_32_n.png assets/hd/tiles/palefen_32.png assets/hd/tiles/palefen_32_n.png"
[ -e override.cfg ] && { echo "override.cfg exists; refusing"; exit 1; }
shoot() { xvfb-run -a -s "-screen 0 1280x720x24" timeout 150 godot --path . res://scenes/main.tscn --rendering-driver opengl3 -- --seed=4242 --shot="$1" --after-fade --out="$2" ${3:-} 2>&1 | grep "\[dig\]" >/dev/null || echo "shot $1 failed"; }
mkdir -p "$TMP/keep"; for f in $SHEETS; do cp "$f" "$TMP/keep/$(basename "$f")"; done
restore() { rm -f override.cfg; for f in $SHEETS; do cp "$TMP/keep/$(basename "$f")" "$f"; done; godot --headless --path . --import >/dev/null 2>&1 || true; }
trap restore EXIT
# --- dark walls: before / after
for b in $BIOMES; do
  shoot "dig_$b" "$TMP/dark_${b}_before.png" "--no-dark --bright --solid"; shoot "dig_$b" "$TMP/dark_${b}_after.png" "--bright --solid"
  shoot "dig_$b" "$TMP/dark_${b}_natural_before.png" "--no-dark --bright"; shoot "dig_$b" "$TMP/dark_${b}_natural_after.png" "--bright"
done
# --- stone: dense 2x (current sheets), Squid's flat 2x (old sheets), old 1x
for b in $STONE_BIOMES; do shoot "dig_$b" "$TMP/stone_${b}_dense2x.png" "--no-dark --no-blend"; done
for f in $SHEETS; do git show "$SQUID_REF:$f" > "$f"; done
godot --headless --path . --import >/dev/null 2>&1 || true
for b in $STONE_BIOMES; do shoot "dig_$b" "$TMP/stone_${b}_squid2x.png" "--no-dark --no-blend"; done
for f in $SHEETS; do cp "$TMP/keep/$(basename "$f")" "$f"; done
godot --headless --path . --import >/dev/null 2>&1 || true
printf '[display]\n\nwindow/size/viewport_width=640\nwindow/size/viewport_height=360\n\n[riven]\n\nrender/canvas_scale=1.0\nrender/art_scale=1\n' > override.cfg
for b in $STONE_BIOMES; do shoot "dig_$b" "$TMP/stone_${b}_old1x.png" "--no-dark --no-blend"; done
shoot dig_ashwood "$TMP/dark_ashwood_1x_after.png" "--bright --solid"
rm -f override.cfg
python3 - "$OUT" "$TMP" "$BIOMES" "$STONE_BIOMES" << 'PY'
import sys, os
from PIL import Image
out, tmp, bio, sbio = sys.argv[1], sys.argv[2], sys.argv[3].split(), sys.argv[4].split()
def ld(p):
    if not os.path.exists(p): return None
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
for b in bio:
    a, d = ld(f"{tmp}/dark_{b}_before.png"), ld(f"{tmp}/dark_{b}_after.png")
    if a is None or d is None: print("missing dark", b); continue
    a.save(f"{out}/dark_{b}_before.png"); d.save(f"{out}/dark_{b}_after.png")
    c = stack([a, d]); c.save(f"{out}/dark_{b}_compare.png"); small(c, f"{out}/dark_{b}_compare_small.jpg")
    na, nd = ld(f"{tmp}/dark_{b}_natural_before.png"), ld(f"{tmp}/dark_{b}_natural_after.png")
    if na is not None and nd is not None:
        c = stack([na, nd]); c.save(f"{out}/dark_{b}_natural_compare.png"); small(c, f"{out}/dark_{b}_natural_compare_small.jpg")
x = ld(f"{tmp}/dark_ashwood_1x_after.png")
if x is not None: x.save(f"{out}/dark_ashwood_1x_after.png")
crops = []
for b in sbio:
    ims = [ld(f"{tmp}/stone_{b}_{k}.png") for k in ("old1x", "squid2x", "dense2x")]
    if any(i is None for i in ims): print("missing stone", b); continue
    for k, i in zip(("old1x", "squid2x", "dense2x"), ims): i.save(f"{out}/stone_{b}_{k}.png")
    c = stack(ims); c.save(f"{out}/stone_{b}_compare.png"); small(c, f"{out}/stone_{b}_compare_small.jpg")
    # closeup: the same 320x180 window (left of the hero, the wall) at 3x, three side by side
    box = (80, 330, 400, 510)
    cl = Image.new("RGB", (960 * 3 + 20, 540), (18, 12, 24))
    for j, i in enumerate(ims): cl.paste(i.crop(box).resize((960, 540), Image.NEAREST), (j * 970, 0))
    cl.save(f"{out}/stone_{b}_closeup.png"); small(cl.resize((1440, 270), Image.NEAREST), f"{out}/stone_{b}_closeup_small.jpg")
PY
ls -l "$OUT"
