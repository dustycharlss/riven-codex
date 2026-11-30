#!/usr/bin/env bash
# Guarded web publish: export the single-threaded Web build, smoke it in headless Chromium (phone landscape, touch:
# title -> character -> world -> in game -> MENU -> BOOK -> hidden-tab autosave -> reload; tools/web_smoke.js), and only then push it to gh-pages.
# After GitHub Pages rebuilds, the same smoke runs against the live URL. Any export error, console/script error or
# step timeout stops the deploy (exit 1). Staging lives outside the project in /workspace/riven-web-publish.
#   SKIP_LIVE=1  skip the post-deploy live smoke      SMOKE_SHOTS=dir  save step screenshots
set -euo pipefail
cd "$(dirname "$0")/.."
ROOT=$(pwd)
LIVE_URL=${LIVE_URL:-https://dustycharlss.github.io/riven-codex/}
SHOTS=${SMOKE_SHOTS:-}
[ -n "$SHOTS" ] && mkdir -p "$SHOTS/local" "$SHOTS/live"
REV=$(git rev-parse --short HEAD)

echo "== export $REV"
mkdir -p exports/web && touch exports/.gdignore
rm -f exports/web/*
EXPORT_LOG=$(godot --headless --path . --export-release "Web" exports/web/index.html 2>&1 || true)
if echo "$EXPORT_LOG" | grep -qE "^ERROR|SCRIPT ERROR"; then
  echo "$EXPORT_LOG" | grep -E "^ERROR|SCRIPT ERROR"
  echo "DEPLOY ABORTED: export errors"; exit 1
fi
for f in index.html index.wasm index.pck index.js; do
  [ -s "exports/web/$f" ] || { echo "DEPLOY ABORTED: missing exports/web/$f"; exit 1; }
done

echo "== local smoke"
PORT=${SMOKE_PORT:-8765}
python3 -m http.server "$PORT" --bind 127.0.0.1 --directory exports/web >/dev/null 2>&1 &
SRV=$!
trap 'kill $SRV 2>/dev/null || true' EXIT
sleep 1
if ! node tools/web_smoke.js "http://127.0.0.1:$PORT/index.html" "${SHOTS:+$SHOTS/local}"; then
  echo "DEPLOY ABORTED: local smoke failed"; exit 1
fi
kill $SRV 2>/dev/null || true

echo "== deploy"
STAGE=/workspace/riven-web-publish
rm -rf "$STAGE" && mkdir -p "$STAGE"
cp exports/web/* "$STAGE/"
touch "$STAGE/.nojekyll"
echo "$REV" > "$STAGE/version.txt"
cd "$STAGE"
git init -q -b gh-pages
git add -A
git -c user.name="Grok Bot" -c user.email="bot@local" commit -qm "Web build $REV"
git push -q -f "$(git -C "$ROOT" remote get-url origin)" gh-pages:gh-pages
cd "$ROOT"
echo "published $REV"

[ "${SKIP_LIVE:-}" = "1" ] && exit 0
echo "== waiting for Pages to serve $REV"
for i in $(seq 1 60); do
  LIVE_REV=$(curl -s "${LIVE_URL}version.txt?t=$(date +%s)" | tr -d '[:space:]' || true)
  [ "$LIVE_REV" = "$REV" ] && break
  sleep 5
done
[ "$LIVE_REV" = "$REV" ] || { echo "LIVE CHECK FAILED: Pages still serves '${LIVE_REV}' after 5 min"; exit 1; }
for f in index.html index.wasm index.pck index.js; do
  code=$(curl -s -o /dev/null -w "%{http_code}" "${LIVE_URL}$f?t=$(date +%s)")
  [ "$code" = "200" ] || { echo "LIVE CHECK FAILED: $f -> $code"; exit 1; }
done
echo "== live smoke"
if ! node tools/web_smoke.js "${LIVE_URL}index.html" "${SHOTS:+$SHOTS/live}"; then
  echo "LIVE SMOKE FAILED (the build is deployed; fix forward or redeploy a good revision)"; exit 1
fi
echo "LIVE OK $REV"
