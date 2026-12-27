#!/bin/bash
# Generate macOS AppIcon.icns from a PNG icon using macOS built-in sips + iconutil.
set -euo pipefail

SRC_PNG="${1:?Usage: make-icns.sh <source.png> <output.icns>}"
OUT_ICNS="${2:?Usage: make-icns.sh <source.png> <output.icns>}"

TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT
ICONSET="$TMP_DIR/AppIcon.iconset"
mkdir -p "$ICONSET"

for sz in 16 32 64 128 256 512; do
  /usr/bin/sips -z "$sz" "$sz" "$SRC_PNG" --out "$ICONSET/icon_${sz}x${sz}.png" >/dev/null
  sz2=$((sz * 2))
  /usr/bin/sips -z "$sz2" "$sz2" "$SRC_PNG" --out "$ICONSET/icon_${sz}x${sz}@2x.png" >/dev/null
done

mkdir -p "$(dirname "$OUT_ICNS")"
/usr/bin/iconutil -c icns "$ICONSET" -o "$OUT_ICNS"
echo "[make-icns] Generated $OUT_ICNS"
