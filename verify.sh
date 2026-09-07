#!/bin/zsh
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "$0")" && pwd)"
APP_NAME="Wi-Fi Switcher"
DMG_PATH="$PROJECT_DIR/dist/WiFi-Switcher-macOS.dmg"
ZIP_PATH="$PROJECT_DIR/dist/WiFi-Switcher-macOS.zip"
MOUNT_DIR="$(/usr/bin/mktemp -d /private/tmp/wifi-mount.XXXXXX)"
MOUNTED=0

cleanup() {
  if [[ "$MOUNTED" -eq 1 ]]; then
    /usr/bin/hdiutil detach "$MOUNT_DIR" >/dev/null || true
  fi
  /bin/rmdir "$MOUNT_DIR" 2>/dev/null || true
}
trap cleanup EXIT

/usr/bin/plutil -lint "$PROJECT_DIR/Resources/Info.plist"
/usr/bin/unzip -t "$ZIP_PATH" >/dev/null
/usr/bin/hdiutil verify "$DMG_PATH" >/dev/null
/usr/bin/hdiutil attach -nobrowse -readonly -mountpoint "$MOUNT_DIR" "$DMG_PATH" >/dev/null
MOUNTED=1

/usr/bin/codesign --verify --deep --strict "$MOUNT_DIR/$APP_NAME.app"
"$MOUNT_DIR/$APP_NAME.app/Contents/MacOS/WiFiSwitcher" --self-test

print "VERIFY_OK DMG·ZIP·서명·자체 점검 통과"
