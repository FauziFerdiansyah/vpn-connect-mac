# VPN Connect untuk macOS

<p align="center"><b>Bahasa Indonesia</b> · <a href="README.en.md">English</a></p>

[![CI](https://github.com/FauziFerdiansyah/vpn-connect-mac/actions/workflows/ci.yml/badge.svg)](https://github.com/FauziFerdiansyah/vpn-connect-mac/actions/workflows/ci.yml)
[![Rilis](https://img.shields.io/github/v/release/FauziFerdiansyah/vpn-connect-mac)](https://github.com/FauziFerdiansyah/vpn-connect-mac/releases/latest)
[![Lisensi: GPL v3](https://img.shields.io/badge/lisensi-GPL--3.0-blue)](LICENSE)

Aplikasi VPN satu klik di menu bar Mac untuk server OpenVPN yang meminta password **dan** kode TOTP setiap login. Kode 6 digitnya dihitung sendiri oleh aplikasi, jadi Anda tidak perlu membuka aplikasi authenticator, menyalin kode, lalu menempelkannya sebelum 30 detik habis.

<p>
  <img src="docs/disconnected.png" width="300" alt="Panel menu bar saat terputus, tema terang">
  &nbsp;
  <img src="docs/connected.png" width="300" alt="Panel menu bar saat tersambung, tema gelap, dengan grafik lalu lintas">
</p>

[Unduh DMG terbaru](../../releases/latest) · macOS 14 Sonoma ke atas · Apple Silicon dan Intel

## Versi lain

| Platform | Repo | Unduh |
| --- | --- | --- |
| Android | [vpn-connect-android](https://github.com/FauziFerdiansyah/vpn-connect-android) | [APK](https://github.com/FauziFerdiansyah/vpn-connect-android/releases/latest) |
| macOS | [vpn-connect-mac](https://github.com/FauziFerdiansyah/vpn-connect-mac) (repo ini) | [DMG](https://github.com/FauziFerdiansyah/vpn-connect-mac/releases/latest) |
| Windows | [vpn-connect-win](https://github.com/FauziFerdiansyah/vpn-connect-win) | [Installer .exe](https://github.com/FauziFerdiansyah/vpn-connect-win/releases/latest) |

Ketiganya memakai cara login, perilaku sambung ulang, dan tampilan yang sama.

## Kelebihan

- **Tanpa salin-tempel OTP.** Kode TOTP (RFC 6238) dibuat saat menyambung dan dikirim bersama password dalam format SCRV1 (static challenge OpenVPN).
- **Paham aturan "kode sekali pakai".** Kalau server menolak kode, aplikasi menunggu jendela 30 detik berikutnya lalu mencoba lagi. Setelah 3 kali ditolak, aplikasi berhenti dan memberi tahu alasannya.
- **Sambung ulang otomatis.** Ganti WiFi atau bangun dari sleep langsung memicu sambung ulang lewat jaringan baru, dengan jeda bertahap (0, 2, 5, 10, 20, 30, 60 detik). Saat jaringan hilang, aplikasi menunggu sampai jaringan kembali.
- **Panel menu bar** dengan sakelar sambung dan grafik unduh/unggah 60 detik terakhir yang bergerak mulus. Ikon siput di menu bar menunjukkan status: titik hijau saat tersambung, merah saat terputus.
- **Pembaruan otomatis.** Versi baru di halaman Releases diunduh di latar belakang dan dipasang sendiri saat VPN tidak tersambung, tanpa instal ulang manual. Unduhan diverifikasi dengan hash SHA-256 dari GitHub dan tanda tangan app, dan VPN tersambung lagi setelah app dibuka ulang.
- **Cadangan `.vpnc`.** Ekspor server, akun, seed TOTP, dan profil `.ovpn` ke satu berkas terenkripsi (dikunci kata sandi buatan kamu), lalu impor di laptop baru. Berkasnya bisa dibuka VPN Connect di Mac, Windows, dan Android ([format](docs/vpnc-format.md)).
- **Log aplikasi** yang bisa disalin, berguna saat bertanya ke admin VPN.
- **Bahasa Inggris dan Indonesia**, dipilih dari dropdown di Pengaturan (bawaannya English, atau ikuti bahasa sistem).
- **Tema terang, gelap, dan otomatis**, transparansi jendela bisa diatur.

## Privasi

- Tidak ada akun, analitik, iklan, atau pelacak. Tidak ada dependensi pihak ketiga.
- Password dan TOTP seed disimpan di berkas terenkripsi (AES-GCM) di folder app yang hanya bisa dibaca akun Mac kamu.
- Kredensial dikirim ke OpenVPN lewat socket management lokal, tidak pernah ditulis sebagai file auth.
- DMG di halaman Releases kosong: tidak berisi akun, server, atau sertifikat siapa pun.

Catatan jujur: aturan sudoers yang dipasang tombol "Pasang izin OpenVPN" mengizinkan akun Mac Anda menjalankan `openvpn` sebagai root tanpa password. Program lain yang berjalan di akun yang sama bisa memanfaatkannya untuk mendapat akses root. Kalau itu tidak bisa diterima, hapus `/etc/sudoers.d/vpnconnect` dan jangan pakai app ini.

## Cara pakai

1. Pasang OpenVPN: `brew install openvpn`
2. Unduh DMG dari [Releases](../../releases/latest), buka, lalu seret **VPN Connect** ke **Applications**.
3. App belum dinotarisasi Apple. Saat pertama dibuka, buka **System Settings > Privacy & Security** lalu klik **Open Anyway**.
4. Isi Pengaturan:
   - Alamat server, port, dan protokol (TCP/UDP)
   - File `.ovpn` dari admin VPN
   - Username, password, dan TOTP seed (base32, kunci yang sama dengan yang dipindai Google Authenticator dari QR code)
5. Klik **Pasang izin OpenVPN** sekali (macOS meminta password admin Mac), supaya OpenVPN bisa dijalankan tanpa password setiap kali menyambung.
6. Klik ikon siput di menu bar, lalu nyalakan sakelarnya.

## Kebutuhan

- macOS 14 Sonoma atau lebih baru
- OpenVPN dari Homebrew
- Server OpenVPN yang memakai password + TOTP lewat static challenge (SCRV1)

## Build dari source

Butuh Swift 5.10+ (Xcode 16 atau Command Line Tools).

```bash
swift test                      # unit test
Scripts/build-app.sh            # build/VPN Connect.app
Scripts/make-dmg.sh             # DMG universal (Apple Silicon + Intel)
```

## Cara kerjanya

`VPNController` menjalankan `openvpn` lewat `sudo -n` (diizinkan aturan sudoers khusus untuk binary openvpn) dan mengendalikannya lewat socket management unix di `~/Library/Application Support/VPNConnect`. Aplikasi menjawab permintaan kredensial dengan SCRV1, lalu mengawasi jaringan, sleep, dan batas waktu sambungan; kalau perlu, OpenVPN dimulai ulang dari nol supaya rute lama tidak tertinggal. Logika murninya ada di `Sources/VPNCore` dan diuji unit.

## Berkontribusi

Laporan bug, ide, dan pull request sangat diterima. Baca [CONTRIBUTING.md](CONTRIBUTING.md) untuk cara memulai, dan [Discussions](../../discussions) untuk bertanya. Setiap pull request otomatis diuji CI.

## Dukung proyek ini

Kalau aplikasi ini menghemat waktu Anda, dukungan lewat [Saweria](https://saweria.co/fauzi18) membantu pengembangannya tetap jalan.

## Lisensi

Kode aplikasi ini berlisensi [GNU GPL v3](LICENSE). Anda boleh memakai, mengubah, dan mendistribusikannya, termasuk untuk komersial, dengan syarat mencantumkan hak cipta asli dan merilis source code versi turunan di bawah lisensi yang sama.

OpenVPN tidak dibundel; aplikasi memakai OpenVPN yang Anda pasang sendiri. VPN Connect tidak berafiliasi dengan OpenVPN Inc.

---

Dibuat oleh [fauzi-is-a.dev](https://fauzi-is-a.dev)
