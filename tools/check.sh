#!/usr/bin/env bash
# Quick parse/compile + boot check: runs the game headless for N frames and fails on any script error.
cd "$(dirname "$0")/.." || exit 1
FRAMES=${1:-120}
# The game quits itself at FRAMES through Sfx.clean_quit (audio released first); --quit-after is only a backstop.
OUT=$(timeout 120 godot --headless --path . res://scenes/main.tscn --quit-after $((FRAMES + 600)) -- --seed=4242 --quit-frames="$FRAMES" 2>&1)
# The title screen too (main scene = frontend, menu loop playing): it must also quit without leaks.
OUT="$OUT
$(timeout 120 godot --headless --path . --quit-after $((FRAMES + 600)) -- --quit-frames="$FRAMES" 2>&1)"
echo "$OUT" | grep -E "SCRIPT ERROR|ERROR|WARNING|RivenCodex|at: " | head -40
if echo "$OUT" | grep -qE "SCRIPT ERROR|^ERROR"; then echo "CHECK: FAIL"; exit 1; fi
# Chaz's HUD coverage limit (desktop overview after the hint fade <= 22,141 px), back in since the 50d734e review.
if ! tools/check_hud_cover.sh; then echo "CHECK: FAIL (hud cover)"; exit 1; fi
echo "CHECK: PASS"
