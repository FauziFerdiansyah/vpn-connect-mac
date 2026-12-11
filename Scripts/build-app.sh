#!/usr/bin/env bash
# Builds build/VPN Connect.app (set APP_DIR to build elsewhere). Pass --install to copy it into /Applications.
set -euo pipefail
cd "$(dirname "$0")/.."

APP="${APP_DIR:-build}/VPN Connect.app"
ICON="Resources/AppIcon.icns"

swift build -c release
BIN="$(swift build -c release --show-bin-path)/VPNConnect"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/VPNConnect"
cp "$ICON" Resources/snail.png Resources/menubar/*.png "$APP/Contents/Resources/"
cp Resources/Info.plist "$APP/Contents/Info.plist"

# A stable signing identity keeps Keychain access from prompting again after every rebuild.
IDENTITY="$(security find-identity -v -p codesigning | awk -F'"' '/Apple Development/ {print $2; exit}')"
codesign --force --sign "${IDENTITY:--}" "$APP"
echo "Built $APP (signed with: ${IDENTITY:-ad-hoc})"

if [[ "${1:-}" == "--install" ]]; then
    rm -rf "/Applications/VPN Connect.app"
    cp -R "$APP" /Applications/
    echo "Installed to /Applications/VPN Connect.app"
fi
