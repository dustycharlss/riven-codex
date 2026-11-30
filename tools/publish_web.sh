#!/usr/bin/env bash
# Export the single-threaded Web build and publish it to the gh-pages branch (GitHub Pages serves it at
# https://dustycharlss.github.io/riven-codex/). Staging lives outside the project in /workspace/riven-web-publish.
set -e
cd "$(dirname "$0")/.."
ROOT=$(pwd)
mkdir -p exports/web && touch exports/.gdignore
rm -f exports/web/*
godot --headless --path . --export-release "Web" exports/web/index.html 2>&1 | grep -E "^ERROR|SCRIPT ERROR" || true
STAGE=/workspace/riven-web-publish
rm -rf "$STAGE" && mkdir -p "$STAGE"
cp exports/web/* "$STAGE/"
touch "$STAGE/.nojekyll"
cd "$STAGE"
git init -q -b gh-pages
git add -A
git -c user.name="Grok Bot" -c user.email="bot@local" commit -qm "Web build $(git -C "$ROOT" rev-parse --short HEAD)"
git push -q -f "$(git -C "$ROOT" remote get-url origin)" gh-pages:gh-pages
echo "published $(git -C "$ROOT" rev-parse --short HEAD)"
