import AppKit
import SwiftUI
import VPNCore

struct SettingsView: View {
    @ObservedObject private var settings = SettingsStore.shared

    var body: some View {
        ScrollViewReader { proxy in
        Form {
            if !settings.missing.isEmpty { setupSection }
            Section(L("Bahasa", "Language")) {
                Picker(L("Bahasa aplikasi", "App language"), selection: $settings.language) {
                    ForEach(AppLanguage.allCases) { Text($0.label).tag($0) }
                }
                .pickerStyle(.menu)
            }
            serverSection
            accountSection
            behaviorSection
            Section(L("Tampilan", "Appearance")) {
                Picker(L("Tema", "Theme"), selection: $settings.theme) {
                    ForEach(AppTheme.allCases) { Text($0.label).tag($0) }
                }
                .pickerStyle(.segmented)
                Slider(value: Binding(get: { 1 - settings.windowOpacity }, set: { settings.windowOpacity = 1 - $0 }), in: 0...0.7) {
                    Text(L("Transparansi aplikasi", "App transparency"))
                } minimumValueLabel: {
                    Text("0%")
                } maximumValueLabel: {
                    Text("70%")
                }
                Text(L("Sekarang \(Int(((1 - settings.windowOpacity) * 100).rounded()))%. Seluruh jendela ini dan panel menu bar ikut tembus pandang, termasuk teks dan tombolnya.",
                       "Now \(Int(((1 - settings.windowOpacity) * 100).rounded()))%. This whole window and the menu bar panel turn see-through, text and buttons included."))
                    .font(.callout).foregroundStyle(Theme.inkMuted)
            }
            UpdateSection()
            LogSection().id("log")
            Section {
                LabeledContent {
                    Button(L("Keluar dari VPN Connect", "Quit VPN Connect")) { NSApp.terminate(nil) }
                } label: {
                    Text(L("Tutup app", "Close the app"))
                    Text(L("VPN diputus dan ikon di menu bar hilang. Menutup jendela ini saja tidak memutus VPN.", "The VPN disconnects and the menu bar icon goes away. Closing this window alone keeps the VPN up."))
                }
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .stillBackground(glow: 0.6)
        .tint(Theme.accentStrong)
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
        Section {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    Image(nsImage: Theme.snail).resizable().frame(width: 40, height: 40).accessibilityHidden(true)
                    Text(L("Belum siap tersambung", "Not ready to connect")).font(.title3.weight(.semibold))
                }
                Text(L("Masih kurang: \(settings.missing.joined(separator: ", ")).", "Still missing: \(settings.missing.joined(separator: ", "))."))
                Text(L("Minta berkas profil .ovpn, nama pengguna, kata sandi, dan seed TOTP ke admin VPN, lalu isi di bawah. Kata sandi dan seed TOTP disimpan di Keychain.", "Ask the VPN admin for the .ovpn profile, username, password, and TOTP seed, then fill them in below. Password and TOTP seed are stored in the Keychain."))
                    .foregroundStyle(Theme.inkMuted)
                if !settings.sudoReady, settings.openvpnPath != nil {
                    Text(L("OpenVPN perlu berjalan sebagai admin. Pasang izinnya sekali; macOS akan meminta kata sandi admin.", "OpenVPN has to run as admin. Install the permission once; macOS asks for the admin password."))
                        .foregroundStyle(Theme.inkMuted)
                    Button(L("Pasang izin OpenVPN", "Install OpenVPN permission")) { Task { await settings.installSudoRule() } }
                        .buttonStyle(AccentButtonStyle())
                    if let error = settings.sudoError { Text(error).foregroundStyle(Theme.danger) }
                }
            }
            .padding(.vertical, 6)
        }
    }

    private var serverSection: some View {
        Section("Server") {
            TextField(L("Alamat server", "Server address"), text: $settings.host, prompt: Text(L("vpn.contoh.id", "vpn.example.com")))
            TextField("Port", text: $settings.port, prompt: Text("1194"))
            Picker(L("Protokol", "Protocol"), selection: $settings.proto) {
                Text("TCP").tag("tcp-client")
                Text("UDP").tag("udp")
            }
            LabeledContent(L("Profil .ovpn", ".ovpn profile")) {
                pathPicker(path: settings.profilePath, empty: L("Belum dipilih", "Not selected")) { settings.profilePath = $0 }
            }
            LabeledContent("OpenVPN") {
                if let path = settings.openvpnPath {
                    Text(path).foregroundStyle(Theme.inkMuted).textSelection(.enabled)
                } else {
                    Text(L("Tidak ditemukan. Pasang dengan: brew install openvpn", "Not found. Install with: brew install openvpn")).foregroundStyle(Theme.danger)
                }
            }
        }
    }

    private var accountSection: some View {
        Section(L("Akun", "Account")) {
            TextField(L("Nama pengguna", "Username"), text: $settings.username, prompt: Text(L("nama pengguna VPN", "VPN username")))
            SecureField(L("Kata sandi", "Password"), text: $settings.password)
            SecureField("Seed TOTP", text: $settings.totpSeed, prompt: Text(L("kode base32 dari aplikasi autentikator", "base32 code from your authenticator app")))
            LabeledContent(L("Kode saat ini", "Current code")) {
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
        Section(L("Perilaku", "Behavior")) {
            Toggle(L("Buka saat login", "Open at login"), isOn: Binding(get: { settings.launchAtLogin }, set: settings.setLaunchAtLogin))
            if let error = settings.launchAtLoginError {
                Text(error).font(.callout).foregroundStyle(Theme.danger)
            }
            Toggle(L("Sambungkan otomatis saat app dibuka", "Connect automatically when the app opens"), isOn: $settings.autoConnect)
            Toggle(L("Sambung ulang otomatis kalau koneksi putus", "Reconnect automatically when the connection drops"), isOn: $settings.autoReconnect)
        }
    }

    private func pathPicker(path: String, empty: String, assign: @escaping (String) -> Void) -> some View {
        HStack {
            Text(path.isEmpty ? empty : (path as NSString).abbreviatingWithTildeInPath)
                .foregroundStyle(Theme.inkMuted)
                .lineLimit(1)
                .truncationMode(.middle)
                .help(path)
            Button(L("Pilih…", "Choose…")) {
                let panel = NSOpenPanel()
                panel.canChooseDirectories = false
                panel.allowsMultipleSelection = false
                panel.allowsOtherFileTypes = true
                if !path.isEmpty { panel.directoryURL = URL(fileURLWithPath: path).deletingLastPathComponent() }
                if panel.runModal() == .OK, let url = panel.url { assign(url.path) }
            }
        }
    }
}

/// Separate view so download progress redraws only this section, not the whole settings form.
private struct UpdateSection: View {
    @ObservedObject private var updater = Updater.shared

    var body: some View {
        Section(L("Pembaruan", "Updates")) {
            LabeledContent(L("Versi saat ini", "Current version"), value: updater.currentVersion)
            Toggle(isOn: $updater.autoUpdate) {
                Text(L("Perbarui otomatis", "Update automatically"))
                Text(L("Versi baru diunduh di latar belakang dan dipasang saat VPN tidak tersambung. App dibuka ulang sendiri.", "New versions download in the background and install while the VPN is off. The app restarts by itself."))
            }
            if updateBusy {
                SnailTrack(progress: trackProgress, snail: 26).padding(.vertical, 4)
            }
            HStack(spacing: 8) {
                if updater.downloadDone {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.accentStrong)
                } else if updateBusy || updater.state == .checking {
                    Spinner(size: 14)
                }
                Text(updateStatus).foregroundStyle(isUpdateFailure ? Theme.danger : Theme.inkMuted)
                Spacer()
                if updater.available != nil {
                    Button(L("Perbarui sekarang", "Update now")) { Task { await updater.updateNow() } }
                        .disabled({ if case .downloading = updater.state { return true }; return false }())
                }
                Button(L("Cek update", "Check for updates")) { Task { await updater.check() } }
                    .disabled(updater.state == .checking || updater.state == .installing)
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
        case .checking: return L("Mengecek…", "Checking…")
        case .upToDate: return L("Sudah versi terbaru", "You have the latest version")
        case .available(let r): return L("Versi \(r.version) tersedia", "Version \(r.version) available")
        case .downloading(let r):
            if updater.downloadDone { return L("Unduhan selesai 100%", "Download complete 100%") }
            if updater.verifying { return L("Memeriksa keamanan versi \(r.version)…", "Checking version \(r.version)…") }
            let percent = updater.progress.map { " \(Int(($0 * 100).rounded()))%" } ?? ""
            return L("Mengunduh versi \(r.version)…\(percent)", "Downloading version \(r.version)…\(percent)")
        case .ready(let r): return L("Versi \(r.version) siap dipasang", "Version \(r.version) is ready to install")
        case .installing: return L("Memasang pembaruan terbaru…", "Installing the latest update…")
        case .failed(let message): return message
        }
    }

}

/// Separate view so a new log line redraws only the log, not the whole settings form.
private struct LogSection: View {
    @ObservedObject private var logs = LogStore.shared

    var body: some View {
        Section {
            if logs.lines.isEmpty {
                Text(L("Belum ada log. Baris dari OpenVPN muncul di sini setelah kamu menyambungkan VPN.", "No log yet. OpenVPN lines appear here after you connect the VPN.")).foregroundStyle(Theme.inkMuted)
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 2) {
                            ForEach(logs.lines) { line in
                                Text("\(line.time.formatted(date: .omitted, time: .standard))  \(line.text)")
                                    .font(.system(size: 11, design: .monospaced))
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .id(line.id)
                            }
                        }
                        .textSelection(.enabled)
                    }
                    .frame(height: 200)
                    .onChange(of: logs.lines.last?.id) { _, id in if let id { proxy.scrollTo(id, anchor: .bottom) } }
                }
            }
        } header: {
            HStack {
                Text("Log")
                Spacer()
                Button(L("Salin log", "Copy log")) {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(logs.lines.map(\.text).joined(separator: "\n"), forType: .string)
                }
                .disabled(logs.lines.isEmpty)
            }
        }
    }

}
