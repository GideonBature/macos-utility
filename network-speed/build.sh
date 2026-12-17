#!/bin/zsh
set -euo pipefail

ROOT="${0:A:h}"
APP="$ROOT/.build/Network Speed.app"
SDK_DEVELOPER_DIR="/Applications/Xcode.app/Contents/Developer"

if [[ ! -d "$SDK_DEVELOPER_DIR" ]]; then
  echo "Xcode is required to build Network Speed." >&2
  exit 1
fi

export DEVELOPER_DIR="$SDK_DEVELOPER_DIR"
SDK="$(xcrun --sdk macosx --show-sdk-path)"
ARCH="$(uname -m)"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" "$ROOT/.build/module-cache"

xcrun swiftc \
  -O \
  -swift-version 5 \
  -sdk "$SDK" \
  -target "${ARCH}-apple-macos13.0" \
  -module-cache-path "$ROOT/.build/module-cache" \
  -framework SwiftUI -framework Charts \
  "$ROOT/Sources/main.swift" \
  "$ROOT/Sources/NetworkUsageHistory.swift" \
  "$ROOT/Sources/NetworkUsageHistoryView.swift" \
  -o "$APP/Contents/MacOS/NetworkSpeed"

cp "$ROOT/Resources/Info.plist" "$APP/Contents/Info.plist"
printf 'APPL????' > "$APP/Contents/PkgInfo"

if [[ -f "$ROOT/Resources/AppIcon.icns" ]]; then
  cp "$ROOT/Resources/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"
fi

codesign --force --sign - "$APP"
echo "Built: $APP"
