#!/usr/bin/env bash
# Builds the DMG and publishes a GitHub release with it and latest.json (the manifest the in-app updater reads,
# which avoids the GitHub API's anonymous rate limit). Usage: Scripts/release.sh notes.md
set -euo pipefail
cd "$(dirname "$0")/.."
NOTES="${1:?usage: Scripts/release.sh notes.md}"
VERSION="$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' Resources/Info.plist)"
DMG="build/VPN-Connect-$VERSION.dmg"
REPO="https://github.com/FauziFerdiansyah/vpn-connect-mac"

Scripts/make-dmg.sh
python3 - "$VERSION" "$DMG" "$NOTES" "$REPO" > build/latest.json <<'PY'
import hashlib, json, os, sys
version, dmg, notes, repo = sys.argv[1:]
name = os.path.basename(dmg)
print(json.dumps({
    "version": version,
    "asset": name,
    "url": f"{repo}/releases/download/v{version}/{name}",
    "sha256": hashlib.sha256(open(dmg, "rb").read()).hexdigest(),
    "notes": open(notes).read(),
    "page": f"{repo}/releases/tag/v{version}",
}, indent=2))
PY
gh release create "v$VERSION" "$DMG" build/latest.json --title "VPN Connect $VERSION for macOS" --notes-file "$NOTES"
