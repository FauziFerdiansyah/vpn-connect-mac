#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
swift build
tmp=$(mktemp -d "${TMPDIR:-/tmp}/vpn-theme.XXXXXX")
id="dev.vpnconnect.$(uuidgen).snapshot"
trap 'rm -rf "$tmp"; defaults delete "$id" 2>/dev/null || true' EXIT
contents="$tmp/Check.app/Contents"
mkdir -p "$contents/MacOS"
cp Resources/Info.plist "$contents/Info.plist"
plutil -replace CFBundleIdentifier -string "$id" "$contents/Info.plist"
cp "$(swift build --show-bin-path)/VPNConnect" "$contents/MacOS/"
VPN_THEME_SMOKE=1 "$contents/MacOS/VPNConnect"
