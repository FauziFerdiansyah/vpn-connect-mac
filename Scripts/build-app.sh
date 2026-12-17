#!/usr/bin/env bash
# Builds build/VPN Connect.app (set APP_DIR to build elsewhere). Pass --install to copy it into /Applications.
# UNIVERSAL=1 builds for both Apple Silicon and Intel, as the release DMG does.
set -euo pipefail
cd "$(dirname "$0")/.."

APP="${APP_DIR:-build}/VPN Connect.app"
ICON="Resources/AppIcon.icns"

ARCHS=()
[[ "${UNIVERSAL:-0}" == 1 ]] && ARCHS=(--arch arm64 --arch x86_64)
swift build -c release ${ARCHS[@]+"${ARCHS[@]}"}
BIN="$(swift build -c release ${ARCHS[@]+"${ARCHS[@]}"} --show-bin-path)/VPNConnect"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/VPNConnect"
cp "$ICON" Resources/snail.png Resources/snail-turbo-strip.png Resources/menubar/*.png "$APP/Contents/Resources/"
cp Resources/Info.plist "$APP/Contents/Info.plist"
install -m 755 Resources/dns-updown.sh "$APP/Contents/Resources/"

# Releases are signed with the project's own "VPN Connect Release" certificate (no Apple ID, no email in the
# signature). A stable identity keeps Keychain access from prompting after every update, and the in-app updater
# only accepts a new version signed with the same certificate. Without it, the build is ad-hoc signed.
IDENTITY="${SIGN_IDENTITY:-}"
if [[ -z "$IDENTITY" ]] && security find-identity -p codesigning | grep -q '"VPN Connect Release"'; then
    IDENTITY="VPN Connect Release"
fi
codesign --force --sign "${IDENTITY:--}" "$APP"
echo "Built $APP (signed with: ${IDENTITY:-ad-hoc})"

if [[ "${1:-}" == "--install" ]]; then
    rm -rf "/Applications/VPN Connect.app"
    cp -R "$APP" /Applications/
    echo "Installed to /Applications/VPN Connect.app"
fi
