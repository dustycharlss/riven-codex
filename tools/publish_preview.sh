#!/usr/bin/env bash
# Batch 9: publish the HD test slice to <Pages>/preview/hd/ WITHOUT touching the live root.
# Unlike tools/publish_web.sh (which force-pushes a fresh gh-pages holding only the live build), this clones the current
# gh-pages, adds or replaces preview/hd/ only, refuses to run if any file outside preview/ would change, pushes without
# --force, and checks that the live root files are byte-identical (sha256 over HTTP) before and after.
# Only from the hd-preview branch. NOTE: the next tools/publish_web.sh run force-pushes gh-pages and drops preview/;
# re-run this script after a live publish to bring the preview back.
set -euo pipefail
export SMOKE_SYNC_MS=${SMOKE_SYNC_MS:-8000}   # the 2x build's save sync lands later on software GL
cd "$(dirname "$0")/.."
ROOT=$(pwd)
BR=$(git rev-parse --abbrev-ref HEAD)
[ "$BR" = "hd-preview" ] || { echo "PREVIEW ABORTED: run from the hd-preview branch (on $BR)"; exit 1; }
LIVE_URL=${LIVE_URL:-https://dustycharlss.github.io/riven-codex/}
PREV_URL="${LIVE_URL}preview/hd/"
REV=$(git rev-parse --short HEAD)
ROOT_FILES="index.html index.wasm index.pck index.js version.txt"
hash_live() { for f in $ROOT_FILES; do echo "$f $(curl -s "${LIVE_URL}$f?t=$(date +%s%N)" | sha256sum | cut -c1-64)"; done; }

echo "== live root hashes (before)"
BEFORE=$(hash_live); echo "$BEFORE"

echo "== export $REV"
OUT=exports/preview-hd
mkdir -p "$OUT" && touch exports/.gdignore
rm -f "$OUT"/*
LOG=$(godot --headless --path . --export-release "Web" "$OUT/index.html" 2>&1 || true)
if echo "$LOG" | grep -qE "^ERROR|SCRIPT ERROR"; then echo "$LOG" | grep -E "^ERROR|SCRIPT ERROR"; echo "PREVIEW ABORTED: export errors"; exit 1; fi
for f in index.html index.wasm index.pck index.js; do [ -s "$OUT/$f" ] || { echo "PREVIEW ABORTED: missing $OUT/$f"; exit 1; }; done

echo "== local smoke"
PORT=${SMOKE_PORT:-8766}
python3 -m http.server "$PORT" --bind 127.0.0.1 --directory "$OUT" >/dev/null 2>&1 &
SRV=$!
trap 'kill $SRV 2>/dev/null || true' EXIT
sleep 1
node tools/web_smoke.js "http://127.0.0.1:$PORT/index.html" || { echo "PREVIEW ABORTED: local smoke failed"; exit 1; }
kill $SRV 2>/dev/null || true

echo "== stage (clone gh-pages, replace preview/hd only)"
STAGE=/workspace/riven-preview-publish
rm -rf "$STAGE"
git clone -q --depth 1 --branch gh-pages "$(git remote get-url origin)" "$STAGE"
rm -rf "$STAGE/preview/hd" && mkdir -p "$STAGE/preview/hd"
cp "$OUT"/* "$STAGE/preview/hd/"
echo "$REV hd-preview (test slice, not live)" > "$STAGE/preview/hd/version.txt"
cd "$STAGE"
git add -A
OUTSIDE=$(git diff --cached --name-only | grep -v '^preview/' || true)
[ -z "$OUTSIDE" ] || { echo "PREVIEW ABORTED: files outside preview/ would change: $OUTSIDE"; exit 1; }
if git diff --cached --quiet; then echo "nothing new to publish"; else
  git -c user.name="Grok Bot" -c user.email="bot@local" commit -qm "HD preview $REV (preview/hd only)"
  git push -q origin gh-pages:gh-pages   # no --force: fails if gh-pages moved meanwhile
fi
cd "$ROOT"

echo "== waiting for Pages to serve the preview"
for i in $(seq 1 60); do
  PR=$(curl -s "${PREV_URL}version.txt?t=$(date +%s)" | cut -d' ' -f1 | tr -d '[:space:]' || true)
  [ "$PR" = "$REV" ] && break
  sleep 5
done
[ "$PR" = "$REV" ] || { echo "PREVIEW CHECK FAILED: still '${PR}'"; exit 1; }
node tools/web_smoke.js "${PREV_URL}index.html" || { echo "PREVIEW LIVE SMOKE FAILED"; exit 1; }

echo "== live root hashes (after)"
AFTER=$(hash_live); echo "$AFTER"
[ "$BEFORE" = "$AFTER" ] || { echo "ROOT CHANGED (should never happen)"; exit 1; }
echo "ROOT UNTOUCHED (byte-identical)"
echo "PREVIEW OK $REV $PREV_URL"
