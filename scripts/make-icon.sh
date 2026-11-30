#!/usr/bin/env bash
# Renders App/AppIcon.svg into App/AppIcon.icns. Needs rsvg-convert (brew install librsvg).
set -euo pipefail

cd "$(dirname "$0")/.."
iconset=$(mktemp -d)/AppIcon.iconset
mkdir -p "$iconset"
trap 'rm -rf "$(dirname "$iconset")"' EXIT

for size in 16 32 128 256 512; do
  rsvg-convert -w "$size" -h "$size" App/AppIcon.svg -o "$iconset/icon_${size}x${size}.png"
  double=$((size * 2))
  rsvg-convert -w "$double" -h "$double" App/AppIcon.svg -o "$iconset/icon_${size}x${size}@2x.png"
done
iconutil -c icns "$iconset" -o App/AppIcon.icns
