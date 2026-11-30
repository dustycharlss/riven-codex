#!/usr/bin/env bash
# Headless smoke test. Fails on any FAIL line or any script error.
cd "$(dirname "$0")/.." || exit 1
OUT=$(timeout 240 godot --headless --path . res://tests/smoke.tscn --fixed-fps 60 --quit-after 40000 2>&1)
echo "$OUT" | grep -E "^(PASS|FAIL)|SMOKE RESULT|SCRIPT ERROR|^ERROR|at: res://"
CODE=0
echo "$OUT" | grep -q "SMOKE RESULT: .* 0 failed" || CODE=1
echo "$OUT" | grep -qE "SCRIPT ERROR|^ERROR" && CODE=1
echo "EXIT $CODE"; exit $CODE
