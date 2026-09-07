#!/bin/zsh
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "$0")" && pwd)"
APP_NAME="Wi-Fi Switcher"
EXECUTABLE_NAME="WiFiSwitcher"
OUTPUT_DMG_PATH="$PROJECT_DIR/dist/WiFi-Switcher-macOS.dmg"
OUTPUT_ZIP_PATH="$PROJECT_DIR/dist/WiFi-Switcher-macOS.zip"
TEMP_BUILD_ROOT="$(/usr/bin/mktemp -d /private/tmp/wifi-switcher.XXXXXX)"
APP_DIR="$TEMP_BUILD_ROOT/$APP_NAME.app"
BUILD_DIR="$TEMP_BUILD_ROOT/build"
DMG_SOURCE_DIR="$TEMP_BUILD_ROOT/dmg-source"
TEMP_DMG_PATH="$TEMP_BUILD_ROOT/WiFi-Switcher-macOS.dmg"
TEMP_ZIP_PATH="$TEMP_BUILD_ROOT/WiFi-Switcher-macOS.zip"
ZIP_VERIFY_DIR="$TEMP_BUILD_ROOT/zip-verify"

cleanup() {
  /bin/rm -rf "$TEMP_BUILD_ROOT"
}
trap cleanup EXIT

if [[ "$APP_DIR" != /private/tmp/wifi-switcher.*/*.app ]]; then
  print -u2 "안전하지 않은 앱 경로입니다: $APP_DIR"
  exit 1
fi

/bin/mkdir -p "$PROJECT_DIR/dist"
/bin/rm -f "$OUTPUT_DMG_PATH" "$OUTPUT_ZIP_PATH"
/bin/mkdir -p "$APP_DIR/Contents/MacOS" "$APP_DIR/Contents/Resources" "$BUILD_DIR"

/usr/bin/clang \
  "$PROJECT_DIR/Sources/main.m" \
  -o "$APP_DIR/Contents/MacOS/$EXECUTABLE_NAME" \
  -fobjc-arc \
  -fmodules-cache-path="$BUILD_DIR/ModuleCache" \
  -framework AppKit \
  -framework CoreWLAN \
  -framework Security \
  -O \
  -Wall \
  -Wextra \
  -mmacosx-version-min=13.0

/bin/cp "$PROJECT_DIR/Resources/Info.plist" "$APP_DIR/Contents/Info.plist"
/usr/bin/xattr -cr "$APP_DIR"
/usr/bin/codesign --force --sign - "$APP_DIR"
/usr/bin/codesign --verify --deep --strict "$APP_DIR"
"$APP_DIR/Contents/MacOS/$EXECUTABLE_NAME" --self-test
/usr/bin/ditto -c -k --norsrc --keepParent "$APP_DIR" "$TEMP_ZIP_PATH"
/bin/mkdir -p "$ZIP_VERIFY_DIR"
/usr/bin/ditto -x -k --norsrc "$TEMP_ZIP_PATH" "$ZIP_VERIFY_DIR"
/usr/bin/codesign --verify --deep --strict "$ZIP_VERIFY_DIR/$APP_NAME.app"
"$ZIP_VERIFY_DIR/$APP_NAME.app/Contents/MacOS/$EXECUTABLE_NAME" --self-test

/bin/mkdir -p "$DMG_SOURCE_DIR"
/usr/bin/ditto --norsrc "$APP_DIR" "$DMG_SOURCE_DIR/$APP_NAME.app"
/bin/ln -s /Applications "$DMG_SOURCE_DIR/Applications"
/usr/bin/hdiutil create \
  -volname "Wi-Fi Switcher" \
  -srcfolder "$DMG_SOURCE_DIR" \
  -ov \
  -format UDZO \
  "$TEMP_DMG_PATH" >/dev/null
/usr/bin/hdiutil verify "$TEMP_DMG_PATH" >/dev/null

/usr/bin/ditto --norsrc "$TEMP_DMG_PATH" "$OUTPUT_DMG_PATH"
/usr/bin/ditto --norsrc "$TEMP_ZIP_PATH" "$OUTPUT_ZIP_PATH"

print "BUILD_OK $APP_NAME.app"
print "DMG_OK $OUTPUT_DMG_PATH"
print "ZIP_OK $OUTPUT_ZIP_PATH"
