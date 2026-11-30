#!/usr/bin/env bash
# Renders the scripted screenshots into docs/shots/ (needs xvfb; uses llvmpipe software GL).
cd "$(dirname "$0")/.." || exit 1
SEED=${SEED:-4242}
SHOTS=${SHOTS:-"overview combat telegraph ice cave touch roster cast nave boss boss_p2 boss_p3 hit_tint trader raid raid_active dusk night weather_overcast weather_haze shop bench breach breach_west raid_arrow downbeat"}
for s in $SHOTS; do
  extra=""; [ "$s" = touch ] && extra="--touch"
  timeout 120 xvfb-run -a -s "-screen 0 1280x720x24" godot --path . res://scenes/main.tscn --rendering-driver opengl3 -- --seed=$SEED --shot=$s --out=docs/shots/$s.png $extra 2>&1 | grep -E "\[shot\]|SCRIPT ERROR|^ERROR"
done
python3 - <<'PY'
from PIL import Image
import glob
for f in glob.glob('docs/shots/*.png'):
    if f.endswith('@2x.png'): continue
    im = Image.open(f); im.resize((im.width*2, im.height*2), Image.NEAREST).save(f[:-4] + '@2x.png')
PY
