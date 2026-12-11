#!/usr/bin/env bash
# Builds a universal app and packs it into build/VPN-Connect-<version>.dmg with an Applications shortcut.
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION="$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' Resources/Info.plist)"
STAGE="build/dmg"
DMG="build/VPN-Connect-$VERSION.dmg"

rm -rf "$STAGE" "$DMG"
UNIVERSAL=1 APP_DIR="$STAGE" Scripts/build-app.sh
ln -s /Applications "$STAGE/Applications"
hdiutil create -volname "VPN Connect" -srcfolder "$STAGE" -fs HFS+ -format UDZO -ov "$DMG" >/dev/null
rm -rf "$STAGE"
echo "Built $DMG"
