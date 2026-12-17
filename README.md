# VPN Connect for macOS

<p align="center"><a href="README.id.md">Bahasa Indonesia</a> · <b>English</b></p>

[![CI](https://github.com/FauziFerdiansyah/vpn-connect-mac/actions/workflows/ci.yml/badge.svg)](https://github.com/FauziFerdiansyah/vpn-connect-mac/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/FauziFerdiansyah/vpn-connect-mac)](https://github.com/FauziFerdiansyah/vpn-connect-mac/releases/latest)
[![License: GPL v3](https://img.shields.io/badge/license-GPL--3.0-blue)](LICENSE)

A one-click VPN app in the Mac menu bar for OpenVPN servers that ask for a password **and** a TOTP code at every login. The app computes the 6-digit code itself, so you never open an authenticator app, copy the code, and paste it before the 30 seconds run out.

<p>
  <img src="docs/disconnected-en.png" width="300" alt="Menu bar panel while disconnected, light theme">
  &nbsp;
  <img src="docs/connected-en.png" width="300" alt="Menu bar panel while connected, dark theme, with the traffic chart">
</p>

[Download the latest DMG](../../releases/latest) · macOS 14 Sonoma and later · Apple Silicon and Intel

## Other versions

| Platform | Repo | Download |
| --- | --- | --- |
| Android | [vpn-connect-android](https://github.com/FauziFerdiansyah/vpn-connect-android) | [APK](https://github.com/FauziFerdiansyah/vpn-connect-android/releases/latest) |
| macOS | [vpn-connect-mac](https://github.com/FauziFerdiansyah/vpn-connect-mac) (this repo) | [DMG](https://github.com/FauziFerdiansyah/vpn-connect-mac/releases/latest) |
| Windows | [vpn-connect-win](https://github.com/FauziFerdiansyah/vpn-connect-win) | [Installer .exe](https://github.com/FauziFerdiansyah/vpn-connect-win/releases/latest) |

All three share the same login method, reconnect behavior, and look.

## Features

- **No OTP copy and paste.** The TOTP code (RFC 6238) is generated when connecting and sent with the password in SCRV1 format (OpenVPN static challenge).
- **Understands one-time codes.** If the server rejects a code, the app waits for the next 30-second window and tries again. After 3 rejections it stops and tells you why.
- **Automatic reconnect.** Switching Wi-Fi or waking from sleep reconnects over the new network right away, with growing pauses between attempts (0, 2, 5, 10, 20, 30, 60 seconds). When the network is gone, the app waits until it comes back.
- **Menu bar panel** with the connect switch and a smoothly moving download/upload chart for the last 60 seconds. The snail icon in the menu bar shows the state: green dot when connected, red when disconnected.
- **Automatic updates.** New versions on the Releases page download in the background and install by themselves while the VPN is off, with no manual reinstall. Downloads are checked against GitHub's SHA-256 hash and the app signature, and the VPN reconnects after the app restarts.
- **`.vpnc` backups.** Export the server, account, TOTP seed, and `.ovpn` profile into one encrypted file (locked with a passphrase you choose), then import it on a new computer. The file opens in VPN Connect on Mac, Windows, and Android ([format](docs/vpnc-format.md)).
- **Copyable app log**, handy when asking the VPN admin for help.
- **English and Indonesian**, chosen from a dropdown in Settings (English by default, or follow the system language).
- **Light, dark, and automatic theme**, with adjustable window transparency.

## Privacy

- No accounts, analytics, ads, or trackers. No third-party dependencies.
- The password and TOTP seed are stored in an encrypted file (AES-GCM) in the app's folder, readable only by your Mac account.
- Credentials reach OpenVPN over a local management socket and are never written to an auth file.
- The DMG on the Releases page is empty: it contains nobody's account, server, or certificates.

Honest note: the sudoers rule installed by the "Install OpenVPN permission" button lets your Mac account run `openvpn` as root without a password. Other programs running under the same account could use it to gain root access. If that is not acceptable, delete `/etc/sudoers.d/vpnconnect` and do not use this app.

## How to use

1. Install [Homebrew](https://brew.sh) if you do not have it, then OpenVPN: `brew install openvpn`. The DMG does not include OpenVPN. Already installed? Make sure it is 2.7 or later (`openvpn --version`, update with `brew upgrade openvpn`); older versions connect but cannot apply the VPN DNS, so VPN-only sites will not open.
2. Download the DMG from [Releases](../../releases/latest), open it, and drag **VPN Connect** to **Applications**.
3. The app is not notarized by Apple. On first launch, open **System Settings > Privacy & Security** and click **Open Anyway**.
4. Fill in Settings:
   - Server address, port, and protocol (TCP/UDP)
   - The `.ovpn` file from the VPN admin
   - Username, password, and TOTP seed (base32, the same key Google Authenticator scans from the QR code)
5. Click **Install OpenVPN permission** once (macOS asks for the Mac admin password), so OpenVPN can start without a password every time.
6. Click the snail icon in the menu bar and turn on the switch.

## Requirements

- macOS 14 Sonoma or later
- OpenVPN 2.7 or later from Homebrew (`brew install openvpn`), installed separately
- An OpenVPN server that uses password + TOTP through static challenge (SCRV1)

## Build from source

Requires Swift 5.10+ (Xcode 16 or Command Line Tools).

```bash
swift test                      # unit tests
Scripts/build-app.sh            # build/VPN Connect.app
Scripts/make-dmg.sh             # universal DMG (Apple Silicon + Intel)
```

## How it works

`VPNController` runs `openvpn` through `sudo -n` (allowed by a sudoers rule just for the openvpn binary) and drives it over a unix management socket in `~/Library/Application Support/VPNConnect`. The app answers the credential prompt with SCRV1, then watches the network, sleep, and connection deadlines; when needed, OpenVPN is restarted from scratch so stale routes do not linger. The pure logic lives in `Sources/VPNCore` and is unit tested.

## Contributing

Bug reports, ideas, and pull requests are very welcome. Read [CONTRIBUTING.md](CONTRIBUTING.md) to get started, and ask questions in [Discussions](../../discussions). Every pull request is tested by CI.

## Support the project

If the app saves you time, support through [Saweria](https://saweria.co/fauzi18) helps keep development going.

## License

The app code is licensed under the [GNU GPL v3](LICENSE). You may use, change, and distribute it, commercially too, as long as you keep the original copyright and release the source of derived versions under the same license.

OpenVPN is not bundled; the app uses the OpenVPN you install yourself. VPN Connect is not affiliated with OpenVPN Inc.

---

Made by [fauzi-is-a.dev](https://fauzi-is-a.dev)
