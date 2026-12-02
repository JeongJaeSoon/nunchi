#!/bin/sh
# Regenerates Resources/AppIcon.icns and docs/icon.png from scripts/make-icon.swift.
set -e
cd "$(dirname "$0")/.."
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
swift scripts/make-icon.swift "$TMP/1024.png" 1024
SET="$TMP/AppIcon.iconset"
mkdir "$SET"
for px in 16 32 128 256 512; do
  sips -z $px $px "$TMP/1024.png" --out "$SET/icon_${px}x${px}.png" >/dev/null
  sips -z $((px * 2)) $((px * 2)) "$TMP/1024.png" --out "$SET/icon_${px}x${px}@2x.png" >/dev/null
done
iconutil -c icns "$SET" -o Resources/AppIcon.icns
sips -z 256 256 "$TMP/1024.png" --out docs/icon.png >/dev/null
