#!/bin/bash
# Records the animation at the top of the README, web/demo/index.html, into .github/demo.gif. Needs ffmpeg.
# It draws the page in the background: it never records the screen.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TARGET="${1:-$ROOT/.github/demo.gif}"
FPS=20
command -v ffmpeg > /dev/null || { echo "ffmpeg is missing: brew install ffmpeg" >&2; exit 1; }
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

swift "$ROOT/web/demo/record.swift" "$WORK" "$FPS"
# Flat colors: one palette for the whole animation and no dithering keep it sharp and small.
ffmpeg -v error -y -framerate "$FPS" -i "$WORK/%04d.png" -filter_complex \
  "split[a][b];[a]palettegen=max_colors=128:stats_mode=full[p];[b][p]paletteuse=dither=none:diff_mode=rectangle" "$TARGET"
echo "$TARGET"
