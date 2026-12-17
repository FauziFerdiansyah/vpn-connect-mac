import Combine
import AppKit
import ServiceManagement
import SwiftUI
import VPNCore

/// Same choices as the Android app. English is the default; "system" follows the Mac's preferred language.
enum AppLanguage: String, CaseIterable, Identifiable {
    case system, id, en
    var id: String { rawValue }
    var label: String {
        switch self {
        case .system: return L("Ikuti sistem", "Follow system")
        case .id: return "Bahasa Indonesia"
        case .en: return "English"
        }
    }
    var showsIndonesian: Bool {
        switch self {
        case .id: return true
        case .en: return false
        case .system: return Locale.preferredLanguages.first.map { $0.hasPrefix("id") || $0.hasPrefix("in") } ?? false
        }
    }
}

/// Read by `L` from any context; SettingsStore keeps it in sync with the saved choice.
var currentLanguage = AppLanguage(rawValue: UserDefaults.standard.string(forKey: "language") ?? "") ?? .en

func L(_ id: String, _ en: String) -> String { currentLanguage.showsIndonesian ? id : en }

enum AppTheme: String, CaseIterable, Identifiable {
    case system, light, dark
    var id: String { rawValue }
    var label: String {
        switch self {
        case .system: return "Auto"
        case .light: return L("Terang", "Light")
        case .dark: return L("Gelap", "Dark")
        }
    }
    var symbol: String {
        switch self {
        case .system: return "circle.lefthalf.filled"
        case .light: return "sun.max.fill"
        case .dark: return "moon.fill"
        }
    }
    var next: AppTheme { Self.allCases[(Self.allCases.firstIndex(of: self)! + 1) % Self.allCases.count] }
    var appearance: NSAppearance? {
        switch self {
        case .system: return nil
        case .light: return NSAppearance(named: .aqua)
        case .dark: return NSAppearance(named: .darkAqua)
        }
    }
    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

@MainActor
final class SettingsStore: ObservableObject {
    static let shared = SettingsStore()
    static let defaultCLIScript = NSHomeDirectory() + "/Documents/oprek/vpn-connect/auto-connect-vpn.sh"
    private let d = UserDefaults.standard

    @Published var openvpnOverride: String { didSet { d.set(openvpnOverride, forKey: "openvpnOverride") } }
    @Published var cliScriptPath: String { didSet { d.set(cliScriptPath, forKey: "cliScriptPath") } }
    @Published var autoConnect: Bool { didSet { d.set(autoConnect, forKey: "autoConnect") } }
    @Published var autoReconnect: Bool { didSet { d.set(autoReconnect, forKey: "autoReconnect") } }
    @Published var closeCLI: Bool { didSet { d.set(closeCLI, forKey: "closeCLI") } }
    @Published var lockToConnect: Bool { didSet { d.set(lockToConnect, forKey: "lockToConnect") } }
    @Published var theme: AppTheme { didSet { d.set(theme.rawValue, forKey: "theme"); applyTheme() } }
    @Published var windowOpacity: Double { didSet { d.set(windowOpacity, forKey: "windowOpacity"); applyTheme() } }
    @Published var language: AppLanguage {
        willSet { currentLanguage = newValue }
        didSet { d.set(language.rawValue, forKey: "language") }
    }
    @Published var launchAtLogin: Bool
    /// Bumped by the menu bar panel's log button so the settings window scrolls to the log.
    @Published var logRevealRequests = 0
    @Published var launchAtLoginError: String?
    /// Whether `sudo -n` may start openvpn. Assumed true until the first check so the setup card does not flash.
    @Published var sudoReady = true
    @Published var sudoError: String?
    /// Whether the installed openvpn can apply the VPN's DNS (2.7+). Assumed true until checked.
    @Published var openvpnSupportsDNS = true

    private init() {
        d.register(defaults: ["autoReconnect": true, "closeCLI": true, "windowOpacity": 1.0, "cliScriptPath": Self.defaultCLIScript])
        openvpnOverride = d.string(forKey: "openvpnOverride") ?? ""
        cliScriptPath = d.string(forKey: "cliScriptPath") ?? Self.defaultCLIScript
        autoConnect = d.bool(forKey: "autoConnect")
        autoReconnect = d.bool(forKey: "autoReconnect")
        closeCLI = d.bool(forKey: "closeCLI")
        lockToConnect = d.bool(forKey: "lockToConnect")
        theme = AppTheme(rawValue: d.string(forKey: "theme") ?? "") ?? .system
        windowOpacity = min(max(d.double(forKey: "windowOpacity"), 0.3), 1)
        language = currentLanguage
        launchAtLogin = SMAppService.mainApp.status == .enabled
        // Edits and profile switches both flow through the same publisher so every view redraws.
        profiles.objectWillChange.sink { [weak self] _ in self?.objectWillChange.send() }.store(in: &cancellables)
    }

    // MARK: Active profile
    // These all read and write the active profile in ProfileStore; the names stay so the rest of the app is unchanged.
    let profiles = ProfileStore.shared
    private var cancellables = Set<AnyCancellable>()

    var host: String { get { profiles.active.host } set { profiles.update { $0.host = newValue } } }
    var port: String { get { profiles.active.port } set { profiles.update { $0.port = newValue } } }
    var proto: String { get { profiles.active.proto } set { profiles.update { $0.proto = newValue } } }
    var profilePath: String { get { profiles.active.profilePath } set { profiles.update { $0.profilePath = newValue } } }
    var username: String { get { profiles.active.username } set { profiles.update { $0.username = newValue } } }
    var password: String { get { profiles.secret("password") } set { profiles.setSecret("password", newValue) } }
    var totpSeed: String { get { profiles.secret("totp-seed") } set { profiles.setSecret("totp-seed", newValue) } }

    var openvpnPath: String? { locateOpenVPN(override: openvpnOverride) }

    var missing: [String] {
        var out: [String] = []
        if host.trimmingCharacters(in: .whitespaces).isEmpty { out.append(L("alamat server", "server address")) }
        if !(1...65535).contains(Int(port) ?? 0) { out.append("port") }
        if !FileManager.default.fileExists(atPath: profilePath) { out.append(L("berkas profil .ovpn", ".ovpn profile file")) }
        if username.isEmpty { out.append(L("nama pengguna", "username")) }
        if password.isEmpty { out.append(L("kata sandi", "password")) }
        if TOTP.code(seed: totpSeed) == nil { out.append("seed TOTP") }
        if openvpnPath == nil { out.append(L("openvpn (pasang dengan brew install openvpn)", "openvpn (install with brew install openvpn)")) }
        else if !sudoReady { out.append(L("izin menjalankan OpenVPN", "permission to run OpenVPN")) }
        return out
    }

    /// Theme and whole-window opacity. Set per window, not on NSApp: the status item must keep following the menu bar so its icon stays legible.
    // MARK: Backup (.vpnc)

    /// Everything a new Mac, Windows PC, or Android phone needs, ready to be encrypted into a .vpnc file.
    func makeBackup() -> BackupData {
        var backup = BackupData()
        backup.exportedFrom = "macos"
        backup.exportedAt = ISO8601DateFormatter().string(from: Date())
        backup.server.host = host.trimmingCharacters(in: .whitespaces)
        backup.server.port = port
        backup.server.proto = proto
        backup.account.username = username
        backup.account.password = password
        backup.account.totpSeed = totpSeed
        if let content = try? String(contentsOfFile: profilePath, encoding: .utf8) {
            backup.profile = .init(name: (profilePath as NSString).lastPathComponent, content: content)
        }
        backup.preferences.autoConnect = autoConnect
        backup.preferences.autoReconnect = autoReconnect
        backup.preferences.theme = theme.rawValue
        backup.preferences.language = language.rawValue
        return backup
    }

    /// Replaces the current setup with a backup. The profile is written to this app's own folder, readable only by you.
    func apply(_ backup: BackupData) throws {
        if let profile = backup.profile, !profile.content.isEmpty {
            let dir = NSHomeDirectory() + "/Library/Application Support/VPNConnect/profiles"
            try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            let safe = (profile.name as NSString).lastPathComponent.filter { $0.isLetter || $0.isNumber || "._- ".contains($0) }
            let name = safe.isEmpty || safe.hasPrefix(".") ? "profile.ovpn" : safe
            let path = dir + "/" + name
            try Data(profile.content.utf8).write(to: URL(fileURLWithPath: path), options: .atomic)
            try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: path)
            profilePath = path
        }
        host = backup.server.host
        port = backup.server.port
        proto = ["tcp-client", "udp"].contains(backup.server.proto) ? backup.server.proto : "tcp-client"
        username = backup.account.username
        password = backup.account.password
        totpSeed = backup.account.totpSeed
        autoConnect = backup.preferences.autoConnect
        autoReconnect = backup.preferences.autoReconnect
        if let theme = AppTheme(rawValue: backup.preferences.theme) { self.theme = theme }
        if let language = AppLanguage(rawValue: backup.preferences.language) { self.language = language }
    }

    func applyTheme() {
        for window in NSApp?.windows ?? [] where !window.className.contains("StatusBar") {
            window.appearance = theme.appearance
            window.alphaValue = windowOpacity
            window.contentView?.needsDisplay = true
            window.invalidateShadow()
        }
    }

    func checkOpenVPNVersion() async {
        guard let bin = openvpnPath else { return }
        openvpnSupportsDNS = openVPNSupportsDNSUpdown(versionOutput: await runTool(bin, ["--version"], timeout: 5).output)
    }

    func checkSudo() async {
        guard let bin = openvpnPath else { return }
        sudoReady = await runTool("/usr/bin/sudo", ["-n", "-l", bin]).status == 0
    }

    /// One-time setup for Macs without the vpn-m1 CLI: a sudoers rule that lets this user start openvpn without a
    /// password, validated with visudo before it is installed. macOS asks for the admin password.
    func installSudoRule() async {
        guard let bin = openvpnPath else { return }
        let user = NSUserName()
        guard user.range(of: "^[A-Za-z0-9._-]+$", options: .regularExpression) != nil,
              bin.range(of: "^[A-Za-z0-9/._-]+$", options: .regularExpression) != nil else {
            sudoError = L("Nama pengguna atau lokasi openvpn berisi karakter yang tidak didukung.", "The user name or openvpn location contains unsupported characters.")
            return
        }
        let script = "set -e; t=$(mktemp); printf '%s ALL=(root) NOPASSWD: %s\\n' \(user) \(bin) > \"$t\"; "
            + "/usr/sbin/visudo -cf \"$t\" >/dev/null; mkdir -p /etc/sudoers.d; "
            + "install -m 0440 -o root -g wheel \"$t\" /etc/sudoers.d/vpnconnect; rm -f \"$t\""
        let result = await runTool("/usr/bin/osascript", ["-e", "do shell script \"\(script.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\""))\" with administrator privileges"], timeout: 120)
        await checkSudo()
        sudoError = sudoReady ? nil : result.output.contains("-128")
            ? L("Dibatalkan.", "Cancelled.")
            : L("Izin belum terpasang: \(result.output.trimmingCharacters(in: .whitespacesAndNewlines))", "Permission not installed: \(result.output.trimmingCharacters(in: .whitespacesAndNewlines))")
    }

    func setLaunchAtLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            launchAtLoginError = nil
        } catch {
            launchAtLoginError = L("Tidak bisa mengubah buka saat login: \(error.localizedDescription). Pindahkan app ke /Applications lalu coba lagi.", "Could not change open at login: \(error.localizedDescription). Move the app to /Applications and try again.")
        }
        launchAtLogin = SMAppService.mainApp.status == .enabled
    }

}
