import Foundation

/// One release in the changelog: version plus its highlights in both app languages.
struct ChangelogEntry {
    let version: String
    let english: [String]
    let indonesian: [String]

    var lines: [String] { currentLanguage.showsIndonesian ? indonesian : english }
}

/// The app's own release history, embedded so it works offline. Newest first; add an entry at the top on each release.
enum Changelog {
    static let entries: [ChangelogEntry] = [
        ChangelogEntry(version: "1.1.0", english: [
            "Multiple VPN profiles: add servers in Settings > Profile, give each an optional name, and switch between them from the menu bar panel or Settings",
            "Each profile can pick its own color theme (orange, blue, purple, red, yellow, green, gray) that the whole app follows, and switching applies instantly",
            "Switching profiles while connected disconnects and reconnects to the chosen profile",
        ], indonesian: [
            "Multi profil VPN: tambah server di Pengaturan > Profil, beri nama opsional, dan pindah antar profil dari panel menu bar atau Pengaturan",
            "Setiap profil bisa memilih warna tema sendiri (oren, biru, ungu, merah, kuning, hijau, abu) yang diikuti seluruh aplikasi, dan perubahannya langsung terlihat",
            "Pindah profil saat tersambung akan memutus lalu menyambung ke profil yang dipilih",
        ]),
        ChangelogEntry(version: "1.0.19", english: [
            "Settings and the log warn when the installed OpenVPN is older than 2.7, which cannot apply the VPN DNS, and show the command to update it",
        ], indonesian: [
            "Pengaturan dan log memberi peringatan bila OpenVPN yang terpasang di bawah 2.7, yang belum bisa memasang DNS VPN, lengkap dengan perintah untuk memperbaruinya",
        ]),
        ChangelogEntry(version: "1.0.18", english: [
            "Fixed VPN-only sites not opening while connected after switching between Wi-Fi and Ethernet: the VPN DNS now follows the network macOS is using",
            "Disconnecting puts back the original DNS on the exact network it was taken from, so Wi-Fi no longer keeps the VPN DNS afterwards",
        ], indonesian: [
            "Situs khusus VPN kini tetap terbuka setelah pindah antara Wi-Fi dan Ethernet: DNS VPN ikut jaringan yang sedang dipakai macOS",
            "Saat VPN diputus, DNS asli dikembalikan tepat ke jaringan asalnya, jadi Wi-Fi tidak lagi tertinggal memakai DNS VPN",
        ]),
        ChangelogEntry(version: "1.0.17", english: [
            "Optional Touch ID or password check before the VPN connects, from Settings > Behavior",
        ], indonesian: [
            "Opsi verifikasi Touch ID atau password sebelum VPN tersambung, di Pengaturan > Perilaku",
        ]),
        ChangelogEntry(version: "1.0.16", english: [
            "Settings scrolls smoothly again while the VPN is connected; the ambient drift now runs at a lighter frame rate",
            "The update controls no longer leave a stale button while a download or install is running",
        ], indonesian: [
            "Pengaturan kembali gulir halus saat VPN tersambung; animasi latar kini berjalan lebih ringan",
            "Kontrol pembaruan tidak lagi menyisakan tombol lama saat unduhan atau pemasangan berjalan",
        ]),
        ChangelogEntry(version: "1.0.15", english: [
            "Language and Protocol pickers in Settings now keep readable text on the light theme",
            "The Settings backdrop animates like the main panel while the VPN is connected",
            "When an update is available, only \"Update now\" is shown; \"Check for updates\" comes back after it is installed or a newer release appears",
        ], indonesian: [
            "Pilih Bahasa dan Protokol di Pengaturan kini selalu terbaca di tema terang",
            "Latar Pengaturan ikut bergerak seperti panel utama saat VPN tersambung",
            "Saat ada versi baru hanya \"Perbarui sekarang\" yang tampil; \"Cek update\" kembali setelah terpasang atau ada rilis lebih baru",
        ]),
        ChangelogEntry(version: "1.0.14", english: [
            "Switching themes in Settings now applies smoothly right away without needing to leave the window",
            "Settings section cards are now clearly visible glass panels with larger titles and icons",
        ], indonesian: [
            "Ganti tema di Pengaturan kini langsung berubah mulus tanpa perlu pindah jendela dulu",
            "Kartu setiap bagian Pengaturan kini terlihat jelas sebagai panel kaca dengan judul dan ikon lebih besar",
        ]),
        ChangelogEntry(version: "1.0.13", english: [
            "Settings > Network > \"Share the VPN with emulators\" runs a local HTTP proxy so an emulator's traffic can ride the tunnel",
            "Downloading an update now asks for confirmation first",
            "Settings > Help opens the FAQ, privacy policy, and terms in your browser",
        ], indonesian: [
            "Pengaturan > Jaringan > \"Bagikan VPN ke emulator\" menjalankan proxy HTTP lokal agar trafik emulator ikut tunnel",
            "Mengunduh pembaruan kini meminta konfirmasi dulu",
            "Pengaturan > Bantuan membuka FAQ, kebijakan privasi, dan ketentuan di browser",
        ]),
        ChangelogEntry(version: "1.0.12", english: [
            "A Changelog section at the bottom of Settings opens this history as a popup",
        ], indonesian: [
            "Bagian Catatan perubahan di paling bawah Pengaturan membuka riwayat ini sebagai popup",
        ]),
        ChangelogEntry(version: "1.0.11", english: [
            "Backup, update, and post-update popups share one card style",
            "Settings > Network > \"Restore internet\" cleans up the connection after a VPN drop",
            "Every Settings section now follows the language change right away",
            "The main README is now in English",
        ], indonesian: [
            "Popup cadangan, pembaruan, dan selesai diperbarui memakai satu gaya kartu",
            "Pengaturan > Jaringan > \"Pulihkan koneksi\" membersihkan koneksi setelah VPN terputus",
            "Semua bagian Pengaturan kini langsung mengikuti pergantian bahasa",
            "README utama sekarang bahasa Inggris",
        ]),
        ChangelogEntry(version: "1.0.10", english: [
            "Choosing an .ovpn profile fills the server, port, and protocol automatically",
            "OpenVPN now starts from the profile folder, so profiles that reference files next to them work",
            "The app no longer asks for the Keychain password when it opens",
        ], indonesian: [
            "Memilih profil .ovpn mengisi server, port, dan protokol otomatis",
            "OpenVPN kini dijalankan dari folder profil, jadi profil yang merujuk berkas di sebelahnya ikut terbaca",
            "App tidak lagi meminta password Keychain saat dibuka",
        ]),
        ChangelogEntry(version: "1.0.9", english: [
            "Section titles and buttons have icons; no more text symbols or trailing dots",
            "The update check now reads latest.json from the release, so it no longer hits GitHub's rate limit",
            "Backup popup matches the update popup and animates while working",
        ], indonesian: [
            "Judul bagian dan tombol punya ikon; tidak ada lagi simbol teks atau titik-titik",
            "Pengecekan update kini membaca latest.json dari rilis, jadi tidak kena batas GitHub",
            "Popup cadangan menyamai popup update dan beranimasi saat bekerja",
        ]),
        ChangelogEntry(version: "1.0.8", english: [
            "Text checkmarks replaced with drawn icons",
            "Backup and update popups restyled",
        ], indonesian: [
            "Tanda centang teks diganti ikon gambar",
            "Popup cadangan dan update diperbarui gayanya",
        ]),
        ChangelogEntry(version: "1.0.7", english: [
            "The \"Update complete\" popup now appears in the middle of the screen after an update, even when the panel is closed",
            "Log search: matching lines are counted; the Copy button copies only the results",
            "Backup passphrase is a single field with a show button",
        ], indonesian: [
            "Popup \"Berhasil diperbarui\" kini muncul di tengah layar setelah update, meski panel tertutup",
            "Cari di log: baris yang cocok dihitung; tombol Salin hanya menyalin hasilnya",
            "Kata sandi cadangan satu kolom dengan tombol tampilkan",
        ]),
        ChangelogEntry(version: "1.0.6", english: [
            "Encrypted .vpnc backups: export the whole setup to move Macs, and import it on Windows too",
            "Password and TOTP seed moved out of the Keychain, so the app no longer asks for the login password",
        ], indonesian: [
            "Cadangan terenkripsi .vpnc: ekspor seluruh pengaturan untuk pindah Mac, dan impor juga di Windows",
            "Password dan seed TOTP pindah dari Keychain, jadi app tidak lagi meminta password login",
        ]),
        ChangelogEntry(version: "1.0.5", english: [
            "Releases are now signed with the \"VPN Connect Release\" certificate, with no email address in it",
        ], indonesian: [
            "Rilis kini ditandatangani sertifikat \"VPN Connect Release\", tanpa alamat email di dalamnya",
        ]),
        ChangelogEntry(version: "1.0.4", english: [
            "After an update the app shows what changed, in the app's language",
        ], indonesian: [
            "Setelah update app menampilkan yang berubah, dalam bahasa aplikasi",
        ]),
        ChangelogEntry(version: "1.0.3", english: [
            "In-app updates: check, download, verify, and install without leaving the app; the VPN reconnects afterwards",
            "Update progress bar with percentage, verification, and install states",
            "Settings scrolls smoothly at high refresh rates",
        ], indonesian: [
            "Pembaruan dari dalam app: cek, unduh, periksa, dan pasang tanpa keluar app; VPN tersambung lagi setelahnya",
            "Bar progres update dengan persentase, pemeriksaan, dan status pemasangan",
            "Pengaturan menggulir mulus di layar refresh tinggi",
        ]),
    ]
}
