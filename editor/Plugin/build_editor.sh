#!/bin/bash
# Builds the FX-700 Editor Audio Unit (AUv3): "FX-700 Editor Plugin.app" containing SX700EditorExtension.appex.
# The extension compiles the same sources as the standalone app (Sources/SX700Kit + Sources/SX700EditorUI) into
# one module. Uses Xcode's toolchain without changing the active developer directory; signs ad hoc for this Mac.
set -euo pipefail
cd "$(dirname "$0")"
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
SDK=$(xcrun --sdk macosx --show-sdk-path)
TARGET="$(uname -m)-apple-macos13.0"
OUT=build
APP="$OUT/FX-700 Editor Plugin.app"
EXT="$APP/Contents/PlugIns/SX700EditorExtension.appex"

# builds before the FX-700 name were called "SX-700 Editor Plugin.app": unregister and remove that copy, so macOS
# doesn't find the same plugin twice (same bundle IDs, so Logic projects keep working)
OLD="$OUT/SX-700 Editor Plugin.app"
if [ -d "$OLD" ]; then
  pluginkit -r "$OLD/Contents/PlugIns/SX700EditorExtension.appex" 2>/dev/null || true
  /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -u "$OLD" 2>/dev/null || true
  rm -rf "$OLD"
fi

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$EXT/Contents/MacOS"

echo "== extension"
xcrun swiftc -sdk "$SDK" -target "$TARGET" -O -module-name SX700EditorExtension -parse-as-library \
  -application-extension -swift-version 5 \
  EditorExtension/EditorAU.swift EditorExtension/EditorViewController.swift \
  ../Sources/SX700Kit/*.swift ../Sources/SX700EditorUI/*.swift \
  -framework AudioToolbox -framework AVFAudio -framework CoreAudioKit -framework CoreMIDI \
  -framework AppKit -framework SwiftUI -framework CryptoKit \
  -Xlinker -e -Xlinker _NSExtensionMain \
  -o "$EXT/Contents/MacOS/SX700EditorExtension"
cp EditorExtension/Info.plist "$EXT/Contents/Info.plist"

echo "== app"
xcrun swiftc -sdk "$SDK" -target "$TARGET" -O -module-name SX700EditorPlugin -swift-version 5 \
  EditorApp/main.swift -framework AppKit -o "$APP/Contents/MacOS/SX700EditorPlugin"
cp EditorApp/Info.plist "$APP/Contents/Info.plist"

echo "== sign (ad hoc)"
codesign --force --sign - --entitlements editor.entitlements --timestamp=none "$EXT"
codesign --force --sign - --entitlements sandbox.entitlements --timestamp=none "$APP"
codesign --verify --deep --strict "$APP" && echo "signature OK"
echo "built: $APP"

echo "== register with macOS (so Logic and auval can find it)"
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$APP"
pluginkit -a "$EXT"
pluginkit -m -p com.apple.AudioUnit-UI | grep -q pluginapp && echo "registered"
