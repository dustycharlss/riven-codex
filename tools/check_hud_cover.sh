#!/usr/bin/env bash
# HUD coverage report (informational): render the overview (desktop) and touch shots with --hud-cover (freeze the tree,
# hide the HUD, render the same frame again, count pixels whose RGB |diff| sum > 6). Prints the counts and writes
# docs/shots/render/hud_cover.json. There is no footprint cap; only a shot that fails to render is an error.
cd "$(dirname "$0")/.." || exit 1
# The virtual screen follows the project's viewport (no fixed 1280x720 ceiling).
VW=$(sed -n 's/^window\/size\/viewport_width=//p' project.godot); VH=$(sed -n 's/^window\/size\/viewport_height=//p' project.godot)
SCREEN="${VW:-1280}x${VH:-720}x24"
TMP=$(mktemp -d)
declare -A N
for s in overview overview_hints touch; do
  shot=${s%_hints}; extra="--after-fade"; [ "$s" = overview_hints ] && extra=""
  line=$(xvfb-run -a -s "-screen 0 $SCREEN" timeout 120 godot --path . res://scenes/main.tscn --rendering-driver opengl3 \
    -- --seed=4242 --shot=$shot --out="$TMP/$s.png" --hud-cover $extra 2>&1 | grep "hud cover" | sed "s/hud cover $shot/hud cover $s/")
  n=$(echo "$line" | sed -E 's/.*: ([0-9]+) px.*/\1/')
  [ -n "$n" ] || { echo "no hud cover for $s"; exit 1; }
  N[$s]=$n
  echo "$line"
done
printf '{"overview": %d, "overview_hints_shown": %d, "touch": %d}\n' "${N[overview]}" "${N[overview_hints]}" "${N[touch]}" > docs/shots/render/hud_cover.json
echo "HUD COVER (informational): overview ${N[overview]} px, with hint lines ${N[overview_hints]} px, touch ${N[touch]} px"
