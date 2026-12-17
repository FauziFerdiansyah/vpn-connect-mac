import AppKit
import SwiftUI
import VPNCore

struct SettingsView: View {
    @ObservedObject private var settings = SettingsStore.shared
    @State private var profileNote: String?

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    HStack(spacing: 12) {
                        Image(nsImage: Theme.snail).resizable().frame(width: 42, height: 42).accessibilityHidden(true)
                        Text(L("Pengaturan", "Settings"))
                            .font(.system(size: 24, weight: .bold))
                            .foregroundStyle(Theme.ink)
                        Spacer()
                    }
                    .padding(.bottom, 2)

                    if !settings.missing.isEmpty { setupSection }
                    profileSection
                    SettingsCard(title: L("Bahasa", "Language"), icon: "globe") {
                        SettingsRow(L("Bahasa aplikasi", "App language")) {
                            GlassPicker(options: Array(AppLanguage.allCases), selection: $settings.language) { $0.label }
                        }
                    }
                    serverSection
                    accountSection
                    behaviorSection
                    BackupSection()
                    NetworkSection()
                    SettingsCard(title: L("Tampilan", "Appearance"), icon: "paintpalette.fill") {
                        SettingsRow(L("Tema", "Theme")) {
                            Picker("", selection: $settings.theme) {
                                ForEach(AppTheme.allCases) { Text($0.label).tag($0) }
                            }
                            .labelsHidden()
                            .pickerStyle(.segmented)
                            .frame(maxWidth: 260)
                        }
                        SettingsDivider()
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(spacing: 10) {
                                Text(L("Transparansi aplikasi", "App transparency")).foregroundStyle(Theme.ink)
                                Spacer()
                                Text("0%").font(.caption).foregroundStyle(Theme.inkMuted)
                                Slider(value: Binding(get: { 1 - settings.windowOpacity }, set: { settings.windowOpacity = 1 - $0 }), in: 0...0.7)
                                    .frame(maxWidth: 210)
                                Text("70%").font(.caption).foregroundStyle(Theme.inkMuted)
                            }
                            Text(L("Sekarang \(Int(((1 - settings.windowOpacity) * 100).rounded()))%. Seluruh jendela ini dan panel menu bar ikut tembus pandang, termasuk teks dan tombolnya.",
                                   "Now \(Int(((1 - settings.windowOpacity) * 100).rounded()))%. This whole window and the menu bar panel turn see-through, text and buttons included."))
                                .font(.callout).foregroundStyle(Theme.inkMuted).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    UpdateSection()
                    LogSection().id("log")
                    SettingsCard(title: L("Tutup app", "Close the app"), icon: "power") {
                        HStack(alignment: .center, spacing: 12) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(L("Tutup app", "Close the app")).foregroundStyle(Theme.ink)
                                Text(L("VPN diputus dan ikon di menu bar hilang. Menutup jendela ini saja tidak memutus VPN.", "The VPN disconnects and the menu bar icon goes away. Closing this window alone keeps the VPN up."))
                                    .font(.callout).foregroundStyle(Theme.inkMuted).fixedSize(horizontal: false, vertical: true)
                            }
                            Spacer()
                            Button { NSApp.terminate(nil) } label: { Label(L("Keluar dari VPN Connect", "Quit VPN Connect"), systemImage: "power") }
                        }
                    }
                    HelpSection()
                    ChangelogSection()
                }
                .padding(22)
                .frame(maxWidth: 680)
                .frame(maxWidth: .infinity)
            }
            .scrollContentBackground(.hidden)
            .background(SettingsBackdrop())
            .foregroundStyle(Theme.ink)
            // Sections that keep their own state do not watch the settings; redraw everything when the language changes.
            .id(settings.language)
            .tint(Theme.accentStrong)
            .preferredColorScheme(settings.theme.colorScheme)
            .animation(.easeInOut(duration: 0.25), value: settings.theme)
            .immediateProfileColors()
            .frame(minWidth: 520, minHeight: 480)
            .onChange(of: settings.logRevealRequests, initial: true) { _, requests in
                guard requests > 0 else { return }
                Task {
                    try? await Task.sleep(for: .milliseconds(150))
                    withAnimation { proxy.scrollTo("log", anchor: .top) }
                }
            }
        }
    }

    private var setupSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Image(nsImage: Theme.snail).resizable().frame(width: 40, height: 40).accessibilityHidden(true)
                Text(L("Belum siap tersambung", "Not ready to connect")).font(.title3.weight(.semibold))
            }
            Text(L("Masih kurang: \(settings.missing.joined(separator: ", ")).", "Still missing: \(settings.missing.joined(separator: ", "))."))
            Text(L("Minta berkas profil .ovpn, nama pengguna, kata sandi, dan seed TOTP ke admin VPN, lalu isi di bawah. Kata sandi dan seed TOTP disimpan terenkripsi di Mac ini.", "Ask the VPN admin for the .ovpn profile, username, password, and TOTP seed, then fill them in below. Password and TOTP seed are stored encrypted on this Mac."))
                .foregroundStyle(Theme.inkMuted)
            if !settings.sudoReady, settings.openvpnPath != nil {
                Text(L("OpenVPN perlu berjalan sebagai admin. Pasang izinnya sekali; macOS akan meminta kata sandi admin.", "OpenVPN has to run as admin. Install the permission once; macOS asks for the admin password."))
                    .foregroundStyle(Theme.inkMuted)
                Button(L("Pasang izin OpenVPN", "Install OpenVPN permission")) { Task { await settings.installSudoRule() } }
                    .buttonStyle(AccentButtonStyle())
                if let error = settings.sudoError { Text(error).foregroundStyle(Theme.danger) }
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glass(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var profileSection: some View {
        SettingsCard(title: L("Profil", "Profile"), icon: "person.crop.rectangle.stack.fill") {
            SettingsRow(L("Profil aktif", "Active profile")) {
                GlassPicker(options: settings.profiles.profiles.map(\.id),
                            selection: Binding(get: { settings.profiles.activeID }, set: { settings.profiles.select($0) })) { id in
                    settings.profiles.profiles.first { $0.id == id }?.displayName ?? "VPN"
                }
            }
            SettingsDivider()
            SettingsRow(L("Nama", "Name")) {
                TextField("", text: Binding(get: { settings.profiles.active.name },
                                            set: { name in settings.profiles.update { $0.name = name } }),
                          prompt: Text(L("opsional, misal: Kantor", "optional, e.g. Office")))
                    .textFieldStyle(.roundedBorder)
                    .frame(maxWidth: 260)
            }
            SettingsDivider()
            SettingsRow(L("Warna", "Color")) {
                HStack(spacing: 8) {
                    ForEach(AccentID.allCases, id: \.rawValue) { accent in
                        accentSwatch(accent)
                    }
                }
            }
            SettingsDivider()
            HStack(spacing: 10) {
                Text(L("Kosongkan nama untuk memakai nama pengguna@server. Setiap profil menyimpan server, profil .ovpn, nama pengguna, kata sandi, dan seed TOTP sendiri.",
                       "Leave the name empty to use username@server. Each profile keeps its own server, .ovpn profile, username, password, and TOTP seed."))
                    .font(.callout).foregroundStyle(Theme.inkMuted).fixedSize(horizontal: false, vertical: true)
                Spacer()
                Button { _ = settings.profiles.add() } label: {
                    Label(L("Tambah", "Add"), systemImage: "plus")
                }
                Button(role: .destructive) { settings.profiles.removeActive() } label: {
                    Label(L("Hapus", "Delete"), systemImage: "minus")
                }
                .disabled(settings.profiles.profiles.count <= 1)
            }
        }
    }

    /// One color dot per accent; the gradient previews what the profile will look like.
    private func accentSwatch(_ id: AccentID) -> some View {
        let t = ThemeTokens.tokens(id, dark: false)
        let current = settings.profiles.active.accentID
        let names: [(id: String, en: String)] = [("Oren", "Orange"), ("Biru", "Blue"), ("Ungu", "Purple"), ("Merah", "Red"),
                                                 ("Kuning", "Yellow"), ("Hijau", "Green"), ("Abu", "Gray")]
        return Button {
            settings.profiles.update { $0.accent = id == .orange ? "" : id.rawValue }
        } label: {
            Circle()
                .fill(LinearGradient(colors: [Theme.solid(t.accent), Theme.solid(t.accentEnd)],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: 20, height: 20)
                .overlay(Circle().strokeBorder(Theme.hairline, lineWidth: 1))
                .padding(3)
                .overlay(Circle().strokeBorder(current == id ? Theme.accentStrong : .clear, lineWidth: 2))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(L(names[AccentID.allCases.firstIndex(of: id)!].id, names[AccentID.allCases.firstIndex(of: id)!].en))
        .accessibilityAddTraits(current == id ? .isSelected : [])
    }

    private var serverSection: some View {
        SettingsCard(title: "Server", icon: "server.rack") {
            SettingsRow(L("Alamat server", "Server address")) {
                TextField("", text: $settings.host, prompt: Text(L("vpn.contoh.id", "vpn.example.com")))
                    .textFieldStyle(.roundedBorder)
                    .frame(maxWidth: 260)
            }
            SettingsDivider()
            SettingsRow("Port") {
                TextField("", text: $settings.port, prompt: Text("1194"))
                    .textFieldStyle(.roundedBorder)
                    .frame(maxWidth: 140)
            }
            SettingsDivider()
            SettingsRow(L("Protokol", "Protocol")) {
                GlassPicker(options: ["tcp-client", "udp"], selection: $settings.proto) {
                    $0 == "udp" ? "UDP" : "TCP"
                }
            }
            SettingsDivider()
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(L("Profil .ovpn", ".ovpn profile")).foregroundStyle(Theme.ink)
                    Text(L("Server, port, dan protokol diisi otomatis dari profil.", "Server, port, and protocol are filled in from the profile."))
                        .font(.callout).foregroundStyle(Theme.inkMuted)
                }
                Spacer()
                pathPicker(path: settings.profilePath, empty: L("Belum dipilih", "Not selected")) { path in
                    settings.profilePath = path
                    // The profile knows its server: fill the address, port, and protocol from its first "remote".
                    if let text = try? String(contentsOfFile: path, encoding: .utf8) {
                        let info = parseProfileServer(text)
                        if !info.host.isEmpty {
                            settings.host = info.host
                            settings.port = info.port
                            settings.proto = info.proto
                            profileNote = L("Server \(info.host), port \(info.port), dan protokol \(info.proto == "udp" ? "UDP" : "TCP") diisi dari profil.",
                                            "Server \(info.host), port \(info.port), and protocol \(info.proto == "udp" ? "UDP" : "TCP") filled in from the profile.")
                        }
                    }
                }
            }
            if let profileNote {
                Label(profileNote, systemImage: "checkmark.circle.fill")
                    .font(.callout)
                    .foregroundStyle(Theme.accentStrong)
            }
            SettingsDivider()
            SettingsRow("OpenVPN") {
                if let path = settings.openvpnPath {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(path).foregroundStyle(Theme.inkMuted).textSelection(.enabled)
                        if !settings.openvpnSupportsDNS {
                            Text(L("Versi ini belum bisa memasang DNS VPN, jadi situs khusus VPN tidak terbuka. Perbarui dengan: brew upgrade openvpn",
                                   "This version cannot apply the VPN DNS, so VPN-only sites will not open. Update with: brew upgrade openvpn"))
                                .font(.callout)
                                .foregroundStyle(Theme.danger)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                } else {
                    Text(L("Tidak ditemukan. Pasang dengan: brew install openvpn", "Not found. Install with: brew install openvpn")).foregroundStyle(Theme.danger)
                }
            }
        }
    }

    private var accountSection: some View {
        SettingsCard(title: L("Akun", "Account"), icon: "person.crop.circle.fill") {
            SettingsRow(L("Nama pengguna", "Username")) {
                TextField("", text: $settings.username, prompt: Text(L("nama pengguna VPN", "VPN username")))
                    .textFieldStyle(.roundedBorder)
                    .frame(maxWidth: 260)
            }
            SettingsDivider()
            SettingsRow(L("Kata sandi", "Password")) {
                SecureField("", text: $settings.password)
                    .textFieldStyle(.roundedBorder)
                    .frame(maxWidth: 260)
            }
            SettingsDivider()
            SettingsRow("Seed TOTP") {
                SecureField("", text: $settings.totpSeed, prompt: Text(L("kode base32 dari aplikasi autentikator", "base32 code from your authenticator app")))
                    .textFieldStyle(.roundedBorder)
                    .frame(maxWidth: 260)
            }
            SettingsDivider()
            SettingsRow(L("Kode saat ini", "Current code")) {
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    let now = UInt64(context.date.timeIntervalSince1970)
                    if let code = TOTP.code(seed: settings.totpSeed, at: now) {
                        Text(L("\(code), berganti dalam \(TOTP.secondsRemaining(at: now)) detik", "\(code), changes in \(TOTP.secondsRemaining(at: now)) seconds")).monospacedDigit().foregroundStyle(Theme.ink).textSelection(.enabled)
                    } else {
                        Text(settings.totpSeed.isEmpty ? L("Isi seed TOTP untuk melihat kode", "Enter the TOTP seed to see the code") : L("Seed bukan base32 yang valid", "Seed is not valid base32"))
                            .foregroundStyle(settings.totpSeed.isEmpty ? Theme.inkMuted : Theme.danger)
                    }
                }
            }
        }
    }

    private var behaviorSection: some View {
        SettingsCard(title: L("Perilaku", "Behavior"), icon: "gearshape.fill") {
            SettingsRow(L("Buka saat login", "Open at login")) {
                Toggle("", isOn: Binding(get: { settings.launchAtLogin }, set: settings.setLaunchAtLogin))
                    .labelsHidden().toggleStyle(.switch)
            }
            if let error = settings.launchAtLoginError {
                Text(error).font(.callout).foregroundStyle(Theme.danger)
            }
            SettingsDivider()
            SettingsRow(L("Sambungkan otomatis saat app dibuka", "Connect automatically when the app opens")) {
                Toggle("", isOn: $settings.autoConnect).labelsHidden().toggleStyle(.switch)
            }
            SettingsDivider()
            SettingsRow(L("Sambung ulang otomatis kalau koneksi putus", "Reconnect automatically when the connection drops")) {
                Toggle("", isOn: $settings.autoReconnect).labelsHidden().toggleStyle(.switch)
            }
            SettingsDivider()
            SettingsRow(L("Minta Touch ID atau password sebelum menyambung", "Require Touch ID or your password before connecting")) {
                Toggle("", isOn: $settings.lockToConnect).labelsHidden().toggleStyle(.switch)
            }
        }
    }

    private func pathPicker(path: String, empty: String, assign: @escaping (String) -> Void) -> some View {
        HStack {
            Text(path.isEmpty ? empty : (path as NSString).abbreviatingWithTildeInPath)
                .foregroundStyle(Theme.inkMuted)
                .lineLimit(1)
                .truncationMode(.middle)
                .help(path)
            Button {
                let panel = NSOpenPanel()
                panel.canChooseDirectories = false
                panel.allowsMultipleSelection = false
                panel.allowsOtherFileTypes = true
                if !path.isEmpty { panel.directoryURL = URL(fileURLWithPath: path).deletingLastPathComponent() }
                if panel.runModal() == .OK, let url = panel.url { assign(url.path) }
            } label: {
                Label(L("Pilih", "Choose"), systemImage: "folder")
            }
        }
    }
}

/// Separate view so download progress redraws only this section, not the whole settings form.
private struct UpdateSection: View {
    @ObservedObject private var updater = Updater.shared

    var body: some View {
        SettingsCard(title: L("Pembaruan", "Updates"), icon: "arrow.down.circle.fill") {
            SettingsRow(L("Versi saat ini", "Current version")) {
                Text(updater.currentVersion).foregroundStyle(Theme.inkMuted).monospacedDigit()
            }
            SettingsDivider()
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(L("Perbarui otomatis", "Update automatically")).foregroundStyle(Theme.ink)
                    Text(L("Versi baru diunduh di latar belakang dan dipasang saat VPN tidak tersambung. App dibuka ulang sendiri.", "New versions download in the background and install while the VPN is off. The app restarts by itself."))
                        .font(.callout).foregroundStyle(Theme.inkMuted).fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
                Toggle("", isOn: $updater.autoUpdate).labelsHidden().toggleStyle(.switch)
            }
            if updateBusy {
                SnailTrack(progress: trackProgress, snail: 26).padding(.vertical, 4)
            }
            SettingsDivider()
            HStack(spacing: 8) {
                if updater.downloadDone {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.accentStrong)
                } else if updateBusy || updater.state == .checking {
                    Spinner(size: 14)
                }
                Text(updateStatus).foregroundStyle(isUpdateFailure ? Theme.danger : Theme.inkMuted)
                Spacer()
                if updater.available != nil {
                    Button(L("Perbarui sekarang", "Update now")) { confirmThenUpdate(updater, version: updater.available?.version ?? "") }
                        .disabled({ if case .downloading = updater.state { return true }; return false }())
                } else if updater.state == .idle || updater.state == .upToDate || isUpdateFailure {
                    Button(L("Cek update", "Check for updates")) { Task { await updater.check() } }
                }
            }
        }
    }

    /// Downloading, verifying, or installing: the track shows, full and shimmering when there is no percentage.
    private var updateBusy: Bool {
        switch updater.state {
        case .downloading, .installing: return true
        default: return false
        }
    }

    private var trackProgress: Double? {
        if case .downloading = updater.state, !updater.verifying { return updater.downloadDone ? 1 : updater.progress }
        return nil
    }

    private var isUpdateFailure: Bool {
        if case .failed = updater.state { return true }
        return false
    }

    private var updateStatus: String {
        switch updater.state {
        case .idle: return L("Belum dicek", "Not checked yet")
        case .checking: return L("Mengecek", "Checking")
        case .upToDate: return L("Sudah versi terbaru", "You have the latest version")
        case .available(let r): return L("Versi \(r.version) tersedia", "Version \(r.version) available")
        case .downloading(let r):
            if updater.downloadDone { return L("Unduhan selesai 100%", "Download complete 100%") }
            if updater.verifying { return L("Memeriksa keamanan versi \(r.version)", "Checking version \(r.version)") }
            let percent = updater.progress.map { " (\(Int(($0 * 100).rounded()))%)" } ?? ""
            return L("Mengunduh versi \(r.version)\(percent)", "Downloading version \(r.version)\(percent)")
        case .ready(let r): return L("Versi \(r.version) siap dipasang", "Version \(r.version) is ready to install")
        case .installing: return L("Memasang pembaruan terbaru", "Installing the latest update")
        case .failed(let message): return message
        }
    }

}

/// Separate view so a new log line redraws only the log, not the whole settings form.
private struct LogSection: View {
    @ObservedObject private var logs = LogStore.shared
    @State private var query = ""

    private var shown: [LogLine] {
        let q = query.trimmingCharacters(in: .whitespaces)
        return q.isEmpty ? logs.lines : logs.lines.filter { $0.text.localizedCaseInsensitiveContains(q) }
    }

    var body: some View {
        SettingsCard(title: "Log", icon: "doc.text.fill", trailing: {
            HStack(spacing: 8) {
                Button(L("Bersihkan", "Clear")) {
                    query = ""
                    logs.clear()
                }
                .disabled(logs.lines.isEmpty)
                Button(L("Salin log", "Copy log")) {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(shown.map(\.text).joined(separator: "\n"), forType: .string)
                }
                .disabled(logs.lines.isEmpty)
            }
        }) {
            if logs.lines.isEmpty {
                Text(L("Belum ada log. Baris dari OpenVPN muncul di sini setelah kamu menyambungkan VPN.", "No log yet. OpenVPN lines appear here after you connect the VPN.")).foregroundStyle(Theme.inkMuted)
            } else {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass").foregroundStyle(Theme.inkMuted)
                    TextField(L("Cari di log", "Search the log"), text: $query).textFieldStyle(.plain)
                    if !query.isEmpty {
                        Text(L("\(shown.count) dari \(logs.lines.count)", "\(shown.count) of \(logs.lines.count)")).font(.caption).foregroundStyle(Theme.inkMuted).monospacedDigit()
                        Button { query = "" } label: { Image(systemName: "xmark.circle.fill") }
                            .buttonStyle(.plain).foregroundStyle(Theme.inkMuted)
                            .accessibilityLabel(L("Hapus pencarian", "Clear search"))
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(RoundedRectangle(cornerRadius: 8).fill(Theme.glassBottom))
                .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.hairline, lineWidth: 1))
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 2) {
                            ForEach(shown) { line in
                                Text("\(line.time.formatted(date: .omitted, time: .standard))  \(line.text)")
                                    .font(.system(size: 11, design: .monospaced))
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .id(line.id)
                            }
                            if shown.isEmpty {
                                Text(L("Tidak ada baris yang cocok.", "No matching lines.")).font(.callout).foregroundStyle(Theme.inkMuted)
                            }
                        }
                        .textSelection(.enabled)
                    }
                    .frame(height: 200)
                    .onChange(of: logs.lines.last?.id) { _, id in if let id, query.isEmpty { proxy.scrollTo(id, anchor: .bottom) } }
                }
            }
        }
    }
}

/// Export and import of the whole setup as an encrypted .vpnc file, to move to another Mac, a Windows PC,
/// or (later) an Android phone.
struct BackupSection: View {
    @ObservedObject private var settings = SettingsStore.shared
    @State private var mode: Mode?
    @State private var passphrase = ""
    @State private var working = false
    @State private var succeeded = false
    @State private var message: (ok: Bool, text: String)?
    @State private var pendingFile: Data?

    enum Mode: Identifiable {
        case export, `import`
        var id: Int { self == .export ? 0 : 1 }
    }

    var body: some View {
        SettingsCard(title: L("Cadangan", "Backup"), icon: "externaldrive.fill") {
            Text(L("Pindahkan server, akun, seed TOTP, dan profil .ovpn ke laptop lain. Berkas .vpnc dienkripsi dengan kata sandi yang kamu buat, dan bisa dibuka VPN Connect di Mac, Windows, maupun Android.",
                   "Move the server, account, TOTP seed, and .ovpn profile to another computer. The .vpnc file is encrypted with a passphrase you choose and opens in VPN Connect on Mac, Windows, and Android."))
                .font(.callout).foregroundStyle(Theme.inkMuted).fixedSize(horizontal: false, vertical: true)
            HStack {
                if let message {
                    Image(systemName: message.ok ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                        .foregroundStyle(message.ok ? Theme.accentStrong : Theme.danger)
                    Text(message.text).font(.callout).foregroundStyle(message.ok ? Theme.ink : Theme.danger)
                }
                Spacer()
                Button(action: chooseImport) { Label(L("Impor", "Import"), systemImage: "square.and.arrow.down") }
                Button { reset(); mode = .export } label: { Label(L("Ekspor", "Export"), systemImage: "square.and.arrow.up") }
            }
        }
        .sheet(item: $mode) { mode in sheet(mode) }
        .onChange(of: settings.profiles.activeID) { _ in message = nil }
    }

    private func reset() {
        passphrase = ""
        message = nil
        working = false
        succeeded = false
    }

    /// The shared popup card: badge, close button, title, the passphrase field, and a wide button.
    func sheet(_ mode: Mode) -> some View {
        let export = mode == .export
        let ready = !working && passphrase.count >= (export ? Backup.minPassphrase : 1)
        let busy = working || succeeded
        return PopupCard(badge: L("Cadangan .vpnc", ".vpnc backup"), badgeIcon: export ? "lock.fill" : "tray.and.arrow.down.fill",
                         title: export ? L("Ekspor cadangan", "Export backup") : L("Impor cadangan", "Import backup"),
                         subtitle: export
                            ? L("Kunci server, akun, seed TOTP, dan profil .ovpn dengan kata sandi buatan kamu.", "Lock the server, account, TOTP seed, and .ovpn profile with a passphrase you choose.")
                            : L("Buka berkas .vpnc dari perangkat lain. Profil \"\(settings.profiles.active.displayName)\" akan diganti isinya, tapi namanya dipertahankan.", "Open a .vpnc file from another device. The profile \"\(settings.profiles.active.displayName)\" will be replaced, keeping its name."),
                         close: busy ? nil : { self.mode = nil },
                         primary: busy ? nil : PopupAction(title: export ? L("Ekspor", "Export") : L("Impor", "Import"), enabled: ready) {
                             export ? runExport() : runImport()
                         },
                         inSheet: true) {
            VStack(alignment: .leading, spacing: 10) {
                if busy {
                    BackupProgress(export: export, done: succeeded)
                        .transition(.opacity.combined(with: .scale(scale: 0.96)))
                } else {
                    PassphraseField(text: $passphrase, placeholder: export ? L("Buat kata sandi", "Create a passphrase") : L("Kata sandi berkas", "File passphrase"), submit: {
                        if ready { export ? runExport() : runImport() }
                    })
                    if export {
                        HStack(alignment: .firstTextBaseline, spacing: 7) {
                            Image(systemName: passphrase.count >= Backup.minPassphrase ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(passphrase.count >= Backup.minPassphrase ? Theme.accentStrong : Theme.inkMuted)
                            Text(L("Minimal \(Backup.minPassphrase) karakter. Catat kata sandinya; tanpa itu berkas tidak bisa dibuka.", "At least \(Backup.minPassphrase) characters. Write it down; the file cannot be opened without it."))
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .font(.caption).foregroundStyle(Theme.inkMuted)
                        .animation(.easeOut(duration: 0.2), value: passphrase.count >= Backup.minPassphrase)
                    }
                    if let message, !message.ok {
                        Label(message.text, systemImage: "exclamationmark.triangle.fill")
                            .font(.callout).foregroundStyle(Theme.danger).transition(.opacity)
                    }
                }
            }
        }
        .popupSheet()
        .animation(.easeOut(duration: 0.2), value: message?.text)
        .animation(.spring(response: 0.45, dampingFraction: 0.85), value: working)
        .animation(.spring(response: 0.45, dampingFraction: 0.8), value: succeeded)
    }

    private func runExport() {
        let backup = settings.makeBackup()
        let secret = passphrase
        working = true
        message = nil
        Task {
            // Keep the animation on screen long enough to read, even when encryption is quick.
            async let minimum: Void = Task.sleep(for: .milliseconds(900))
            let file = await Task.detached { try? Backup.encrypt(backup, passphrase: secret) }.value
            try? await minimum
            working = false
            guard let file else {
                message = (false, L("Cadangan tidak bisa dibuat.", "Could not create the backup."))
                return
            }
            succeeded = true
            try? await Task.sleep(for: .milliseconds(900))
            mode = nil
            let panel = NSSavePanel()
            panel.allowedContentTypes = [.init(filenameExtension: Backup.fileExtension) ?? .data]
            panel.nameFieldStringValue = "VPN-Connect-\(Date().formatted(.iso8601.year().month().day())).vpnc"
            guard panel.runModal() == .OK, let url = panel.url else { return }
            do {
                try file.write(to: url, options: .atomic)
                try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
                message = (true, L("Cadangan tersimpan: \(url.lastPathComponent)", "Backup saved: \(url.lastPathComponent)"))
            } catch {
                message = (false, L("Berkas tidak bisa disimpan: \(error.localizedDescription)", "Could not save the file: \(error.localizedDescription)"))
            }
        }
    }

    private func chooseImport() {
        reset()
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.init(filenameExtension: Backup.fileExtension) ?? .data]
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url, let data = try? Data(contentsOf: url) else { return }
        pendingFile = data
        mode = .import
    }

    private func runImport() {
        guard let file = pendingFile else { return }
        let secret = passphrase
        working = true
        message = nil
        Task {
            async let minimum: Void = Task.sleep(for: .milliseconds(900))
            let result = await Task.detached { () -> Result<BackupData, Error> in
                Result { try Backup.decrypt(file, passphrase: secret) }
            }.value
            try? await minimum
            working = false
            switch result {
            case .success(let backup):
                do {
                    try settings.apply(backup)
                    succeeded = true
                    try? await Task.sleep(for: .milliseconds(1100))
                    mode = nil
                    pendingFile = nil
                    let from = ["macos": "Mac", "windows": "Windows", "android": "Android"][backup.exportedFrom] ?? backup.exportedFrom
                    message = (true, L("Cadangan dari \(from) dipasang.", "Backup from \(from) restored."))
                } catch {
                    message = (false, L("Cadangan tidak bisa dipasang: \(error.localizedDescription)", "Could not restore the backup: \(error.localizedDescription)"))
                }
            case .failure(let error):
                switch error as? BackupError {
                case .wrongPassphrase: message = (false, L("Kata sandi salah, atau berkasnya rusak.", "Wrong passphrase, or the file is damaged."))
                case .unsupported: message = (false, L("Berkas ini dibuat versi VPN Connect yang lebih baru. Perbarui app ini dulu.", "This file was made by a newer VPN Connect. Update this app first."))
                default: message = (false, L("Ini bukan berkas cadangan VPN Connect yang valid.", "This is not a valid VPN Connect backup file."))
                }
            }
        }
    }
}

/// Passphrase input: one field, an eye button to show what was typed, accent ring while focused.
private struct PassphraseField: View {
    @Binding var text: String
    let placeholder: String
    let submit: () -> Void
    @State private var visible = false
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "key.fill").foregroundStyle(focused ? Theme.accentStrong : Theme.inkMuted)
            Group {
                if visible {
                    TextField(placeholder, text: $text)
                } else {
                    SecureField(placeholder, text: $text)
                }
            }
            .textFieldStyle(.plain)
            .font(.system(size: 15, design: visible ? .monospaced : .default))
            .focused($focused)
            .onSubmit(submit)
            Button { visible.toggle(); focused = true } label: {
                Image(systemName: visible ? "eye.slash.fill" : "eye.fill").frame(width: 22, height: 22)
            }
            .buttonStyle(.plain)
            .foregroundStyle(Theme.inkMuted)
            .help(visible ? L("Sembunyikan", "Hide") : L("Tampilkan", "Show"))
            .accessibilityLabel(visible ? L("Sembunyikan kata sandi", "Hide passphrase") : L("Tampilkan kata sandi", "Show passphrase"))
        }
        .padding(.horizontal, 14)
        .frame(height: 46)
        .background(RoundedRectangle(cornerRadius: 12).fill(Theme.glassTop))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(focused ? AnyShapeStyle(Theme.accentGradient) : AnyShapeStyle(Theme.hairline), lineWidth: focused ? 2 : 1))
        .animation(.easeOut(duration: 0.15), value: focused)
        .onAppear { focused = true }
    }
}

/// Section title with a prominent accent icon badge next to it.
struct SectionHeader: View {
    let title: String
    let icon: String

    var body: some View {
        HStack(spacing: 9) {
            ZStack {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Theme.accent.opacity(0.18))
                Image(systemName: icon)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Theme.accentStrong)
            }
            .frame(width: 26, height: 26)
            Text(title)
                .font(.system(size: 15.5, weight: .semibold))
                .foregroundStyle(Theme.ink)
        }
    }
}

/// Clearly visible frosted glass card for each Settings section.
private struct SettingsCard<Trailing: View, Content: View>: View {
    let title: String
    let icon: String
    @ViewBuilder let trailing: () -> Trailing
    @ViewBuilder let content: () -> Content

    init(title: String, icon: String, @ViewBuilder trailing: @escaping () -> Trailing, @ViewBuilder content: @escaping () -> Content) {
        self.title = title
        self.icon = icon
        self.trailing = trailing
        self.content = content
    }

    init(title: String, icon: String, @ViewBuilder content: @escaping () -> Content) where Trailing == EmptyView {
        self.init(title: title, icon: icon, trailing: { EmptyView() }, content: content)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                SectionHeader(title: title, icon: icon)
                Spacer()
                trailing()
            }
            .padding(.horizontal, 4)

            VStack(alignment: .leading, spacing: 12) {
                content()
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glass(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .shadow(color: Color.black.opacity(0.08), radius: 10, y: 4)
        }
    }
}

/// The settings backdrop watches the VPN itself so the whole settings tree is not re-evaluated on every
/// traffic tick; drawingGroup flattens the drifting blobs into one GPU texture so scrolling stays light.
private struct SettingsBackdrop: View {
    @ObservedObject private var vpn = VPNController.shared
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Backdrop(glow: vpn.phase == .connected ? 1 : 0.6, moving: vpn.phase == .connected)
            .drawingGroup()
            .id(colorScheme)
            .transition(.opacity)
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.25), value: colorScheme)
            .ignoresSafeArea()
    }
}

/// A themed drop-down so option text stays readable in both light and dark mode.
private struct GlassPicker<Option: Hashable>: View {
    let options: [Option]
    @Binding var selection: Option
    let label: (Option) -> String

    var body: some View {
        Menu {
            ForEach(options, id: \.self) { option in
                Button(label(option)) { selection = option }
            }
        } label: {
            HStack(spacing: 6) {
                Text(label(selection)).foregroundStyle(Theme.ink)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(Theme.accentStrong)
            }
            .padding(.horizontal, 12)
            .frame(height: 28)
            .glass(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .buttonStyle(.plain)
        .fixedSize()
    }
}

private struct SettingsRow<Control: View>: View {
    let label: String
    @ViewBuilder let control: () -> Control

    init(_ label: String, @ViewBuilder control: @escaping () -> Control) {
        self.label = label
        self.control = control
    }

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            Text(label).foregroundStyle(Theme.ink)
            Spacer()
            control()
        }
    }
}

private struct SettingsDivider: View {
    var body: some View {
        Rectangle().fill(Theme.hairline).frame(height: 1)
    }
}

/// While a backup is being locked or opened: the turbo snail racing a shimmering bar; then a check mark.
struct BackupProgress: View {
    let export: Bool
    let done: Bool
    @State private var pop = false

    var body: some View {
        VStack(spacing: 12) {
            if done {
                ZStack {
                    Circle().fill(Theme.accentGradient).frame(width: 54, height: 54)
                        .shadow(color: Theme.accent.opacity(0.45), radius: 12)
                    Image(systemName: "checkmark").font(.system(size: 24, weight: .bold)).foregroundStyle(Theme.onAccent)
                        .shadow(color: .black.opacity(0.25), radius: 1, y: 1)
                }
                .scaleEffect(pop ? 1 : 0.4)
                .onAppear { withAnimation(.spring(response: 0.4, dampingFraction: 0.55)) { pop = true } }
                Text(export ? L("Cadangan terkunci", "Backup locked") : L("Cadangan dipasang", "Backup restored")).font(.callout.weight(.semibold))
            } else {
                SnailTrack(progress: nil, snail: 34).padding(.top, 6)
                HStack(spacing: 8) {
                    Spinner(size: 14)
                    Text(export ? L("Mengenkripsi cadangan", "Encrypting the backup") : L("Membuka dan memeriksa cadangan", "Opening and checking the backup"))
                        .font(.callout.weight(.medium))
                }
                .foregroundStyle(Theme.inkMuted)
            }
        }
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity)
    }
}

/// "Restore internet" for when the internet stops working after disconnecting the VPN.
private struct NetworkSection: View {
    @ObservedObject private var repair = NetworkRepair.shared
    @ObservedObject private var vpn = VPNController.shared
    @ObservedObject private var relay = EmulatorRelay.shared

    var body: some View {
        let active = vpn.phase.isActive
        SettingsCard(title: L("Jaringan", "Network"), icon: "wifi") {
            VStack(alignment: .leading, spacing: 6) {
                Text(L("Internet tidak jalan setelah VPN diputus?", "No internet after disconnecting the VPN?")).font(.body.weight(.medium))
                Text(L("Tombol ini membersihkan sisa sesi VPN: menghentikan OpenVPN yang masih tertinggal, menghapus rute VPN, memperbarui alamat Wi-Fi atau Ethernet (hanya yang memakai DHCP), dan membersihkan cache DNS. macOS akan meminta password admin Mac. Pengaturan VPN kamu tidak diubah.",
                       "This cleans up what a VPN session left behind: stops a leftover OpenVPN, removes VPN routes, renews the Wi-Fi or Ethernet address (only where DHCP is used), and flushes the DNS cache. macOS asks for your Mac admin password. Your VPN settings are not changed."))
                    .font(.callout).foregroundStyle(Theme.inkMuted).fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 8) {
                switch repair.state {
                case .working:
                    Spinner(size: 14)
                    Text(L("Memulihkan koneksi", "Restoring the connection")).font(.callout).foregroundStyle(Theme.inkMuted)
                case .done(let ok, let message):
                    Image(systemName: ok ? "checkmark.circle.fill" : "exclamationmark.triangle.fill").foregroundStyle(ok ? Theme.accentStrong : Theme.danger)
                    Text(message).font(.callout).foregroundStyle(ok ? Theme.ink : Theme.danger).fixedSize(horizontal: false, vertical: true)
                case .idle:
                    if active {
                        Image(systemName: "info.circle").foregroundStyle(Theme.inkMuted)
                        Text(L("Putus VPN dulu untuk memakai ini.", "Disconnect the VPN first to use this.")).font(.callout).foregroundStyle(Theme.inkMuted)
                    }
                }
                Spacer()
                Button { Task { await repair.run() } } label: {
                    Label(L("Pulihkan koneksi", "Restore internet"), systemImage: "arrow.triangle.2.circlepath")
                }
                .disabled(active || repair.state == .working)
            }
            SettingsDivider()
            SettingsRow(L("Bagikan VPN ke emulator", "Share the VPN with emulators")) {
                Toggle("", isOn: $relay.enabled).labelsHidden().toggleStyle(.switch)
            }
            VStack(alignment: .leading, spacing: 6) {
                Text(L("Emulator atau VM yang jaringannya melewati komputer ini tidak ikut masuk VPN. Nyalakan ini, lalu isi proxy HTTP emulator dengan salah satu alamat di bawah, port \(EmulatorRelay.port). Trafik emulator ikut masuk tunnel. Matikan lagi setelah selesai karena siapa pun di jaringan yang sama bisa memakainya.",
                       "An emulator or VM whose network bridges past this computer does not go through the VPN. Turn this on, then set the emulator's HTTP proxy to one of the addresses below, port \(EmulatorRelay.port). Its traffic joins the tunnel. Turn it off again afterwards, since anyone on the same network can use it."))
                    .font(.callout).foregroundStyle(Theme.inkMuted).fixedSize(horizontal: false, vertical: true)
                if relay.enabled {
                    ForEach(EmulatorRelay.localAddresses(), id: \.self) { addr in
                        HStack(spacing: 8) {
                            Text("http://\(addr):\(EmulatorRelay.port)").font(.callout.monospaced()).foregroundStyle(Theme.ink)
                            Button { NSPasteboard.general.clearContents(); NSPasteboard.general.setString("\(addr):\(EmulatorRelay.port)", forType: .string) } label: {
                                Image(systemName: "doc.on.doc")
                            }.buttonStyle(.borderless).help(L("Salin", "Copy"))
                        }
                    }
                    if let error = relay.error {
                        Text(error).font(.callout).foregroundStyle(Theme.danger)
                    }
                }
            }
        }
    }
}

/// The changelog entry point at the very bottom of Settings.
private struct ChangelogSection: View {
    private var version: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "" }

    var body: some View {
        SettingsCard(title: L("Catatan perubahan", "Changelog"), icon: "doc.text.fill") {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(L("Versi \(version)", "Version \(version)")).foregroundStyle(Theme.ink)
                    Text(L("Riwayat perubahan tiap versi, dalam aplikasi.", "What changed in each version, inside the app."))
                        .font(.callout).foregroundStyle(Theme.inkMuted)
                }
                Spacer()
                Button { ChangelogWindow.show() } label: { Label(L("Lihat yang berubah", "View what changed"), systemImage: "sparkles") }
            }
        }
    }
}

/// Links to the site's help pages at the very bottom of Settings.
private struct HelpSection: View {
    private func open(_ page: String) {
        if let url = URL(string: "https://fauzi.is-a.dev/vpn-connect/" + page) { NSWorkspace.shared.open(url) }
    }

    var body: some View {
        SettingsCard(title: L("Bantuan", "Help"), icon: "questionmark.circle") {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(L("FAQ, privasi, dan ketentuan", "FAQ, privacy, and terms")).foregroundStyle(Theme.ink)
                    Text(L("Dibuka di browser. Termasuk jawaban soal emulator dan UDP/TCP.", "Opens in the browser. Includes the emulator and UDP/TCP answers."))
                        .font(.callout).foregroundStyle(Theme.inkMuted).fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
                HStack(spacing: 8) {
                    Button("FAQ") { open("faq.html") }
                    Button(L("Privasi", "Privacy")) { open("privacy.html") }
                    Button(L("Ketentuan", "Terms")) { open("terms.html") }
                }
            }
        }
    }
}
