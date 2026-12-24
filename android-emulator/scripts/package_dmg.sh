#!/bin/zsh
set -euo pipefail

# Build a drag-to-install disk image from the app produced by build.sh.
# Usage: scripts/package_dmg.sh [app-path] [output-dmg]

ROOT="${0:A:h:h}"
APP="${1:-$ROOT/.build/Android Emulator.app}"
OUT="${2:-$ROOT/.build/Android Emulator.dmg}"
README="$ROOT/Resources/Read Me.txt"
STAGE="$ROOT/.build/dmg-stage"

if [[ ! -d "$APP" ]]; then
  echo "App not found at $APP — run build.sh first or pass an app path." >&2
  exit 1
fi

rm -rf "$STAGE"
mkdir -p "$STAGE" "$(dirname "$OUT")"
ditto "$APP" "$STAGE/Android Emulator.app"
cp "$README" "$STAGE/Read Me.txt"
ln -s /Applications "$STAGE/Applications"

hdiutil create \
  -volname "Android Emulator" \
  -srcfolder "$STAGE" \
  -fs APFS \
  -format UDZO \
  -imagekey zlib-level=4 \
  -ov "$OUT"

rm -rf "$STAGE"
echo "Packaged: $OUT"
