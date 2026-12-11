# Kebijakan keamanan

Aplikasi ini menyimpan password VPN dan TOTP seed, jadi laporan keamanan sangat kami hargai.

## Cara melapor

Jangan buka issue publik. Laporkan secara privat lewat
[GitHub Security Advisories](https://github.com/FauziFerdiansyah/vpn-connect-mac/security/advisories/new)
atau email ke fetruzie2@gmail.com.

Sertakan versi aplikasi, langkah untuk mengulang, dan dampak yang Anda lihat. Laporan akan dibalas dalam 7 hari.

## Versi yang didukung

Hanya rilis terbaru di halaman [Releases](https://github.com/FauziFerdiansyah/vpn-connect-mac/releases/latest) yang menerima perbaikan keamanan.

## Yang termasuk cakupan

- Kebocoran kredensial (password, TOTP seed, isi file .ovpn) keluar dari penyimpanan aman app (Keychain di Mac, DPAPI di Windows)
- Lalu lintas yang lolos di luar tunnel saat VPN tersambung
- Cara aplikasi lain atau situs web memicu atau mengendalikan sambungan VPN

Celah di OpenVPN sendiri sebaiknya dilaporkan ke [proyek OpenVPN](https://github.com/OpenVPN/openvpn/security).
