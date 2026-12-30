#!/usr/bin/env bash
# Locked reference capture shared by visual Layers 1-6.
# tools/visual_layer_shot.sh OUTPUT.jpg [--perf | --light-test] [--rain] [--bloom] [--underground]
# --rain enables rain weather for both captures and performance measurements.
# --bloom turns Reduced Motion off and sets bloom to the default 0.6 so soft halos are visible. Default captures stay unchanged.
# --perf writes timing/draw-call JSON to OUTPUT. Isolated user data keeps captures independent of local saves.
set -euo pipefail
cd "$(dirname "$0")/.."
OUT=${1:?usage: tools/visual_layer_shot.sh OUTPUT [--perf|--light-test]}
shift || true
mkdir -p "$(dirname "$OUT")"
OUT="$(cd "$(dirname "$OUT")" && pwd)/$(basename "$OUT")"
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
rm -f "$OUT"
# Keep the capture's performance flag separate from the main game's --perf director.
ARGS=()
for arg in "$@"; do
  if [[ "$arg" == "--perf" ]]; then ARGS+=(--visual-perf); elif [[ "$arg" == "--rain" ]]; then ARGS+=(--visual-rain); elif [[ "$arg" == "--bloom" ]]; then ARGS+=(--visual-bloom); elif [[ "$arg" == "--underground" ]]; then ARGS+=(--visual-underground); else ARGS+=("$arg"); fi
done
XDG_DATA_HOME="$TMP/data" XDG_CONFIG_HOME="$TMP/config" xvfb-run -a -s "-screen 0 1280x720x24" \
  timeout 120 godot --path . res://tools/visual_layer_shot.tscn --rendering-driver opengl3 \
  --resolution 1280x720 --fixed-fps 60 -- --seed=4242 --out="$OUT" "${ARGS[@]}" > "$TMP/log" 2>&1 || {
    cat "$TMP/log"; exit 1;
  }
grep -E '\[visual-layer\]|SCRIPT ERROR|^ERROR' "$TMP/log" || true
if grep -E 'SCRIPT ERROR|^ERROR:' "$TMP/log" | grep -qvE '^ERROR: 1 resources still in use at exit \(run with --verbose for details\)\.$'; then cat "$TMP/log"; exit 1; fi
test -s "$OUT"
