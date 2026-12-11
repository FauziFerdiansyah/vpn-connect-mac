# Berkontribusi ke VPN Connect

Terima kasih sudah mau ikut membangun aplikasi ini. Laporan bug, ide, terjemahan, perbaikan kode, dan bantuan menjawab pertanyaan orang lain semuanya berarti.

## Cara ikut serta

- **Menemukan bug?** Buka [issue baru](../../issues/new/choose) dengan template "Laporan bug".
- **Punya ide?** Pakai template "Usulan fitur". Untuk ide besar, diskusikan dulu di issue sebelum menulis kode supaya tidak ada kerja yang terbuang.
- **Butuh bantuan memakai aplikasi?** Tanyakan di [Discussions](../../discussions).
- **Menemukan celah keamanan?** Jangan buka issue publik; ikuti [SECURITY.md](SECURITY.md).
- **Ingin mulai dari yang kecil?** Cari issue berlabel `good first issue`.

## Menyiapkan proyek

Butuh Xcode 16 atau Command Line Tools dengan Swift 5.10+, dan macOS 14 ke atas.

```bash
git clone https://github.com/<akun-anda>/vpn-connect-mac.git
cd vpn-connect-mac
swift test
Scripts/build-app.sh
open "build/VPN Connect.app"
```

Build Anda ditandatangani ad-hoc (tanpa sertifikat), dan itu cukup untuk mencoba app. Menyambung butuh `brew install openvpn`.

Rilis resmi ditandatangani maintainer dengan sertifikat proyek "VPN Connect Release". Pembaruan otomatis di app hanya menerima versi baru yang ditandatangani sertifikat yang sama, jadi build ad-hoc Anda tidak akan diperbarui otomatis dari halaman Releases; pasang rilis resminya kalau ingin mencoba alur pembaruan. Jangan menandatangani build dengan identitas Apple Development, karena nama sertifikatnya memuat email Apple ID Anda.

## Alur pull request

1. Fork repo ini dan buat branch dari `main`, misalnya `fix/reconnect-loop` atau `feat/widget`.
2. Buat perubahan sekecil mungkin yang menyelesaikan satu hal.
3. Pastikan `swift test` lolos di lokal.
4. Buka pull request ke `main` dan isi templatenya.

Setiap pull request otomatis dicek CI di macOS: unit test dan build app universal (Apple Silicon + Intel). Pull request digabung setelah CI hijau dan disetujui maintainer.

## Panduan kode

- Swift dengan SwiftUI, tanpa dependensi pihak ketiga.
- Logika murni (TOTP, parser, perhitungan) taruh di `Sources/VPNCore` lalu beri unit test di `Tests/VPNCoreTests`.
- Semua teks UI lewat `L("indonesia", "english")`; bahasa Indonesia jadi bawaan.
- Warna diambil dari `ThemeTokens` supaya tema terang dan gelap tetap konsisten; `testThemeContrastMeetsWCAG` harus tetap lolos.
- Hindari menambah library baru tanpa diskusi. Kalau memang perlu, pilih versi yang sudah rilis minimal 7 hari.

## Data pribadi

Aplikasi ini mengurus kredensial VPN. Jangan pernah memasukkan password, TOTP seed, isi file `.ovpn`, atau alamat server sungguhan ke kode, test, issue, maupun screenshot. Pakai nilai contoh seperti `vpn.example.com` dan seed test RFC 6238.

## Lisensi

Dengan mengirim kontribusi, Anda setuju kontribusi itu dirilis di bawah lisensi [GPL-3.0](LICENSE) yang sama dengan proyek ini.
