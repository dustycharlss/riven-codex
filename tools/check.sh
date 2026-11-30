#!/usr/bin/env bash
# Quick parse/compile + boot check: runs the game headless for N frames and fails on any script error.
cd "$(dirname "$0")/.." || exit 1
FRAMES=${1:-120}
OUT=$(timeout 120 godot --headless --path . res://scenes/main.tscn --quit-after "$FRAMES" -- --seed=4242 2>&1)
echo "$OUT" | grep -E "SCRIPT ERROR|ERROR|WARNING|RivenCodex|at: " | head -40
if echo "$OUT" | grep -qE "SCRIPT ERROR|^ERROR"; then echo "CHECK: FAIL"; exit 1; fi
echo "CHECK: PASS"
