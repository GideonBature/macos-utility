#!/bin/zsh
set -euo pipefail

ROOT="${0:A:h}"
APP="$ROOT/.build/Android Emulator.app"
IMAGE_REL="system-images/android-37.0/google_apis_playstore/arm64-v8a"

if [[ "$(uname -s)" != "Darwin" || "$(uname -m)" != "arm64" ]]; then
  echo "Android Emulator is packaged for Apple-silicon Macs (arm64)." >&2
  exit 1
fi

# Prefer the standard Android Studio SDK location, then honour an explicit
# Android SDK setting. An Android command-line-only install is not enough
# because it has no emulator or Android 17 Google Play image.
SDK_ROOT=""
for candidate in "$HOME/Library/Android/sdk" "${ANDROID_SDK_ROOT:-}" "${ANDROID_HOME:-}"; do
  if [[ -n "$candidate" \
      && -x "$candidate/emulator/emulator" \
      && -x "$candidate/platform-tools/adb" \
      && -f "$candidate/$IMAGE_REL/system.img" ]]; then
    SDK_ROOT="$candidate"
    break
  fi
done

if [[ -z "$SDK_ROOT" ]]; then
  cat >&2 <<'EOF'
An installed Android SDK is required to assemble this app.

Install these in Android Studio's SDK Manager (or with sdkmanager):
  - Android SDK Platform-Tools
  - Android Emulator
  - Android 17.0 (API 37) Google Play ARM 64 system image

Then rerun build.sh. If the SDK is not at ~/Library/Android/sdk, set
ANDROID_SDK_ROOT to its path.
EOF
  exit 1
fi

if [[ -d "/Applications/Xcode.app/Contents/Developer" ]]; then
  export DEVELOPER_DIR="/Applications/Xcode.app/Contents/Developer"
fi

if ! xcrun --find swiftc >/dev/null 2>&1; then
  echo "Xcode (or its Swift command-line tools) is required to build the launcher." >&2
  exit 1
fi

MACOS_SDK="$(xcrun --sdk macosx --show-sdk-path)"
mkdir -p "$ROOT/.build/module-cache" "$ROOT/.build/clang-module-cache" "$ROOT/.build/tmp"
export TMPDIR="$ROOT/.build/tmp"
export CLANG_MODULE_CACHE_PATH="$ROOT/.build/clang-module-cache"
export SWIFT_MODULECACHE_PATH="$ROOT/.build/module-cache"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources/seed/Android_Emulator.avd"

echo "Building the Android Emulator launcher…"
xcrun swiftc \
  -O \
  -swift-version 5 \
  -sdk "$MACOS_SDK" \
  -target "arm64-apple-macos13.0" \
  -module-cache-path "$ROOT/.build/module-cache" \
  -framework AppKit \
  -framework AVFoundation \
  "$ROOT/Sources/Launcher.swift" \
  -o "$APP/Contents/MacOS/Android Emulator Launcher"

cp "$ROOT/Resources/Info.plist" "$APP/Contents/Info.plist"
printf 'APPL????' > "$APP/Contents/PkgInfo"
cp "$ROOT/Resources/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"
cp "$ROOT/Resources/seed/Android_Emulator.avd/config.ini" \
  "$APP/Contents/Resources/seed/Android_Emulator.avd/config.ini"
cp "$ROOT/Resources/EMULATOR-LICENSE.txt" "$APP/Contents/Resources/EMULATOR-LICENSE.txt"
cp "$ROOT/Resources/EMULATOR-NOTICE.txt" "$APP/Contents/Resources/EMULATOR-NOTICE.txt"

echo "Copying the Android 17 Google Play runtime from: $SDK_ROOT"
mkdir -p "$APP/Contents/Resources/sdk/system-images/android-37.0/google_apis_playstore"
ditto "$SDK_ROOT/emulator" "$APP/Contents/Resources/sdk/emulator"
ditto "$SDK_ROOT/$IMAGE_REL" "$APP/Contents/Resources/sdk/$IMAGE_REL"
ditto "$SDK_ROOT/platform-tools" "$APP/Contents/Resources/sdk/platform-tools"

# These AppleDouble metadata files are stripped by disk images such as DMG,
# which would break the code signature's resource seal. They are not runtime
# files, so omit them from the assembled app.
find "$APP" \( -name '._*' -o -name '.DS_Store' \) -type f -delete
chmod -R u+rwX,go+rX "$APP"

codesign --force --sign - --identifier com.bene.AndroidEmulator "$APP"
codesign --verify --deep --strict "$APP"

echo "Built: $APP"
