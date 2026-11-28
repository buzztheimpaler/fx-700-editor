#!/bin/bash
# Builds the FX-700 Editor release: "FX-700 Editor.app" (the standalone editor) and "FX-700 Editor Plugin.app"
# (the Logic Audio Unit), both signed ad hoc (no paid Apple signing, so macOS warns on first open), packed into
# dist/FX-700-Editor-VERSION.dmg. Apple Silicon only. Usage: editor/release/make_release.sh 0.1.0
set -euo pipefail
cd "$(dirname "$0")/.."                     # editor/
VERSION="${1:?usage: make_release.sh VERSION}"
DIST="$(cd .. && pwd)/dist"
STAGE="$DIST/stage"
rm -rf "$STAGE"; mkdir -p "$STAGE"

echo "== standalone app"
swift build -c release --product SX700Editor
BIN="$(swift build -c release --show-bin-path)/SX700Editor"
APP="$STAGE/FX-700 Editor.app"
mkdir -p "$APP/Contents/MacOS"
cp "$BIN" "$APP/Contents/MacOS/FX-700 Editor"
strip -S -x "$APP/Contents/MacOS/FX-700 Editor"      # drop debug symbols (they hold this Mac's build paths)
sed "s/__VERSION__/$VERSION/g" release/App-Info.plist > "$APP/Contents/Info.plist"
codesign --force --sign - --timestamp=none "$APP"

echo "== Logic plugin"
Plugin/build_editor.sh
PAPP="$STAGE/FX-700 Editor Plugin.app"
ditto "Plugin/build/FX-700 Editor Plugin.app" "$PAPP"
PEXT="$PAPP/Contents/PlugIns/SX700EditorExtension.appex"
strip -S -x "$PEXT/Contents/MacOS/"* "$PAPP/Contents/MacOS/"*
codesign --force --sign - --entitlements Plugin/editor.entitlements --timestamp=none "$PEXT"
codesign --force --sign - --entitlements Plugin/sandbox.entitlements --timestamp=none "$PAPP"

echo "== disk image"
ln -s /Applications "$STAGE/Applications"
cp release/HOW-TO-INSTALL.txt "$STAGE/How to install.txt"
DMG="$DIST/FX-700-Editor-$VERSION.dmg"
rm -f "$DMG"
hdiutil create -quiet -volname "FX-700 Editor $VERSION" -srcfolder "$STAGE" -fs HFS+ -format UDZO "$DMG"
rm -rf "$STAGE"
echo "built: $DMG"
shasum -a 256 "$DMG"
