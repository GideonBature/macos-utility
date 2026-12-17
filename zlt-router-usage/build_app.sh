#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
if [ -d /Applications/Xcode.app ]; then
  export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
fi
mkdir -p build
swiftc -parse-as-library -swift-version 5 -O -target arm64-apple-macos13.0 \
  -framework SwiftUI -framework AppKit -framework Charts \
  Sources/Models.swift Sources/RouterClient.swift Sources/UsageStore.swift \
  Sources/Views.swift Sources/ZLTRouterUsageApp.swift -o build/ZLTRouterUsage
APP=build/ZLTRouterUsage.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp build/ZLTRouterUsage "$APP/Contents/MacOS/ZLTRouterUsage"
cp Info.plist "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
printf 'APPL????' > "$APP/Contents/PkgInfo"
codesign --force --deep --sign - "$APP" >/dev/null 2>&1
echo "built $APP"
