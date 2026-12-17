# AGENTS.md - vpn-connect-mac

## Overview
Native macOS app (SwiftUI, Swift Package, no third-party dependencies) for the OpenVPN SCRV1 + TOTP setup that the `vpn-m1` CLI in `../vpn-connect` drives. Menu bar popover holds the connect switch and live traffic graph; the main window holds settings.

- `Sources/VPNCore`: pure logic (TOTP, management protocol parsing, rate series, CLI script importer, theme tokens). Unit tested.
- `Sources/VPNConnect`: app. `VPNController` runs `sudo -n openvpn` and drives it through the management unix socket in `~/Library/Application Support/VPNConnect/mgmt.sock`.

- `VPNCore/Backup.swift` + `BackupSection` in SettingsView: export/import of the whole setup as an encrypted `.vpnc` file (AES-256-CBC + HMAC-SHA256, PBKDF2-HMAC-SHA256 key). The format is shared with the Windows and Android apps; spec in `docs/vpnc-format.md`, and `Tests/VPNCoreTests/Resources/*.vpnc` must keep opening.

## Commands
- Tests: `swift test`
- Debug build: `swift build`
- App bundle: `Scripts/build-app.sh` (output `build/VPN Connect.app`), add `--install` to copy into /Applications
- Run: `open "build/VPN Connect.app"`
- Release: bump the version in `Resources/Info.plist`, write release notes (first bullets are shown in the app after an update, "English / Indonesian" per line), then `Scripts/release.sh notes.md`. It builds the universal DMG and publishes it with `latest.json`, the manifest the in-app updater reads.

## Security and operational notes
- Password and TOTP seed live in `~/Library/Application Support/VPNConnect/secrets.bin`, AES-GCM encrypted with the key in `secrets.key` next to it (folder 0700, files 0600), see `Secrets` in Keychain.swift. Not the Keychain: the self-signed release certificate has no Team ID, so the Keychain would prompt after every update. Versions before 1.0.8 used the Keychain; `Secrets` migrates and deletes those items once. Never write secrets to logs or UserDefaults. Credentials reach OpenVPN over the management socket, never an auth file.
- Never print or copy secrets from `../vpn-connect/auto-connect-vpn.sh`, `client.ovpn`, or `.auth.*`. Test fixtures use made-up values.
- Connecting relies on a sudoers NOPASSWD rule for the openvpn binary: either the one `../vpn-connect/install.sh` installs, or `/etc/sudoers.d/vpnconnect` written by Settings > "Pasang izin OpenVPN" (`SettingsStore.installSudoRule`, admin prompt, visudo-validated) on Macs without the CLI. The openvpn process is root, so it is stopped with `signal SIGTERM` over the management socket, not `kill`.
- `VPNController.supervise()` mirrors the CLI supervisor: network fingerprint change, wake after 40 s of sleep, no connection within 45 s (20 s after a drop), or an unexpected exit all trigger a full OpenVPN restart with backoff. Only active when auto-reconnect is on.
- DNS: macOS openvpn only applies pushed DNS through a `--dns-updown` hook. The app ships `Resources/dns-updown.sh` (passed with `--script-security 2`, only when `openvpn --version` is 2.7+, since 2.6 refuses the option). It records the network service it changed in `State:/Network/VPNConnect/DnsBackup` and restores exactly that service, unlike OpenVPN's default hook, which restores onto whatever service is primary at disconnect. OpenVPN runs the hook path as one word and rejects spaces, so the app links it from `NSTemporaryDirectory()`. The supervisor fingerprint follows the macOS primary interface, so switching between Wi-Fi and Ethernet rebuilds the tunnel and moves the VPN DNS.
- Before connecting, the app stops a running CLI session with `sudo -n /usr/local/bin/vpn-m1 --down`.
- Visual style mirrors the Android app in `../vpn-connect-apps` (glass cards over a warm orange/yellow backdrop; `Resources/snail.png` is the transparent in-app mark; while connected the panel header shows the animated turbo snail from `Resources/snail-turbo-strip.png`, 48 frames at 41 ms cut from the owner's `siput-turbo-anim-512.webp`, same as Android).
- UI copy is bilingual: every user-facing string goes through `L("indonesia", "english")` (SettingsStore.swift); the language is chosen from a dropdown at the top of Settings (Follow system, Bahasa Indonesia, English, same as Android). English is the default. No em dash characters in UI text. Colors come from `ThemeTokens`; `testThemeContrastMeetsWCAG` must keep passing when they change.
- `Resources/AppIcon.icns` and `Resources/menubar/*.png` are owner-supplied art. Menu bar: black or white snail with green dot when connected (picked from the menu bar's own appearance), gray snail with red dot when disconnected or failed, plain template while working, so the theme override is applied per window and never to the status item.
- `Updater.swift`: checks `releases/latest` on GitHub at launch and every 6 h, downloads the DMG, verifies GitHub's `sha256:` asset digest, `codesign --verify` and the same signing certificate, then a shell script swaps the bundle after the app quits and reopens it. Installs by itself only while the VPN is off and no window is key; a `resume-after-update` marker reconnects a session that was up. `--update-now` (via `open --args`) installs right after the check, for testing. Releases are signed with the self-signed "VPN Connect Release" identity in the login Keychain (`Scripts/build-app.sh` picks it up; no Apple ID, so no email in the signature). The updater only accepts a new version signed by the same leaf certificate (or the same Apple team), so that identity must be backed up and kept; losing it means users reinstall once by hand. Never sign releases with an Apple Development identity: its certificate name carries the Apple ID email.
- Rebuilding into `build/` replaces a running app; use `APP_DIR=build/staged Scripts/build-app.sh` while a VPN session is up.
- App transparency (`windowOpacity`) sets `NSWindow.alphaValue` on the settings window and the menu bar panel, capped at 70% transparent.
