#!/bin/bash
# Builds the Stage 4 test plugin: SX-700 Test.app containing the SX700TestExtension.appex Audio Unit (AUv3).
# Uses Xcode's toolchain without changing the system's active developer directory. Signs ad hoc ("Sign to Run
# Locally"), which is enough on this Mac. Output: editor/Plugin/build/SX-700 Test.app
set -euo pipefail
cd "$(dirname "$0")"
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
SDK=$(xcrun --sdk macosx --show-sdk-path)
ARCH=$(uname -m)
TARGET="$ARCH-apple-macos13.0"
OUT=build
APP="$OUT/SX-700 Test.app"
EXT="$APP/Contents/PlugIns/SX700TestExtension.appex"
KIT=../Sources/SX700Kit

rm -rf "$OUT"
mkdir -p "$APP/Contents/MacOS" "$EXT/Contents/MacOS"

echo "== extension"
xcrun swiftc -sdk "$SDK" -target "$TARGET" -O -module-name SX700TestExtension -parse-as-library \
  -application-extension -swift-version 5 \
  Extension/PassThroughAU.swift Extension/TestViewController.swift "$KIT/SysEx.swift" "$KIT/Patch.swift" \
  -framework AudioToolbox -framework AVFAudio -framework CoreAudioKit -framework CoreMIDI -framework AppKit \
  -Xlinker -e -Xlinker _NSExtensionMain \
  -o "$EXT/Contents/MacOS/SX700TestExtension"
cp Extension/Info.plist "$EXT/Contents/Info.plist"

echo "== app"
xcrun swiftc -sdk "$SDK" -target "$TARGET" -O -module-name SX700Test -swift-version 5 \
  App/main.swift -framework AppKit -o "$APP/Contents/MacOS/SX700Test"
cp App/Info.plist "$APP/Contents/Info.plist"

echo "== sign (ad hoc)"
codesign --force --sign - --entitlements sandbox.entitlements --timestamp=none "$EXT"
codesign --force --sign - --entitlements sandbox.entitlements --timestamp=none "$APP"
codesign --verify --deep --strict "$APP" && echo "signature OK"
echo "built: $APP"
