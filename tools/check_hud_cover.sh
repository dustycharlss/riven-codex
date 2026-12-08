#!/usr/bin/env bash
# Chaz's HUD coverage limit (step 6; gated after the 20 s keyboard-hint fade since the 50d734e review): render the overview (desktop) and touch shots with --hud-cover (freeze the tree,
# hide the HUD, render the same frame again, count pixels whose RGB |diff| sum > 6 at 640x360) and fail if the desktop
# overview covers more than the pre-step-5 HUD did (22,141 px = 9.61 %). Touch is reported against its pre-step-5
# number (30,923 px). Writes docs/shots/render/hud_cover.json. LIMIT / TOUCH_LIMIT override.
cd "$(dirname "$0")/.." || exit 1
# Batch 9 HD (hd-preview): the shots are canvas_scale times larger per side, so the pixel limits scale by its square
# (2x: overview 88,564 px, touch 123,692 px; the same 9.61 % of the screen).
CS=$(sed -n 's/^render\/canvas_scale=//p' project.godot); CS=${CS:-1}
SQ=$(python3 -c "print(int(round(float('$CS')**2)))")
LIMIT=${LIMIT:-$((22141 * SQ))}
TOUCH_LIMIT=${TOUCH_LIMIT:-$((30923 * SQ))}
TMP=$(mktemp -d)
declare -A N
for s in overview overview_hints touch; do
  shot=${s%_hints}; extra="--after-fade"; [ "$s" = overview_hints ] && extra=""
  line=$(xvfb-run -a -s "-screen 0 1280x720x24" timeout 120 godot --path . res://scenes/main.tscn --rendering-driver opengl3 \
    -- --seed=4242 --shot=$shot --out="$TMP/$s.png" --hud-cover $extra 2>&1 | grep "hud cover" | sed "s/hud cover $shot/hud cover $s/")
  n=$(echo "$line" | sed -E 's/.*: ([0-9]+) px.*/\1/')
  [ -n "$n" ] || { echo "no hud cover for $s"; exit 1; }
  N[$s]=$n
  echo "$line"
done
printf '{"overview": %d, "overview_hints_shown": %d, "touch": %d, "limit": %d, "touch_limit": %d}\n' "${N[overview]}" "${N[overview_hints]}" "${N[touch]}" "$LIMIT" "$TOUCH_LIMIT" > docs/shots/render/hud_cover.json
echo "overview with the hint lines (first 20 s) ${N[overview_hints]} px (reported)"
echo "touch ${N[touch]} px vs pre-step-5 $TOUCH_LIMIT px (reported)"
if [ "${N[overview]}" -le "$LIMIT" ]; then
  echo "HUD COVER OK: overview ${N[overview]} <= $LIMIT"
else
  echo "HUD COVER OVER: overview ${N[overview]} > $LIMIT (+$(( N[overview] - LIMIT )) px)"; exit 1
fi
