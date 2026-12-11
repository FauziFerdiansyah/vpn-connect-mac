import AppKit
import ServiceManagement
import VPNCore

enum AppLanguage: String, CaseIterable, Identifiable {
    case id, en
    var id: String { rawValue }
    var label: String { self == .id ? "Indonesia" : "English" }
}

/// Read by `L` from any context; SettingsStore keeps it in sync with the saved choice.
var currentLanguage = AppLanguage(rawValue: UserDefaults.standard.string(forKey: "language") ?? "") ?? .id

func L(_ id: String, _ en: String) -> String { currentLanguage == .en ? en : id }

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
}

@MainActor
final class SettingsStore: ObservableObject {
    static let shared = SettingsStore()
    static let defaultCLIScript = NSHomeDirectory() + "/Documents/oprek/vpn-connect/auto-connect-vpn.sh"
    private let d = UserDefaults.standard

    @Published var host: String { didSet { d.set(host, forKey: "host") } }
    @Published var port: String { didSet { d.set(port, forKey: "port") } }
    @Published var proto: String { didSet { d.set(proto, forKey: "proto") } }
    @Published var profilePath: String { didSet { d.set(profilePath, forKey: "profilePath") } }
    @Published var openvpnOverride: String { didSet { d.set(openvpnOverride, forKey: "openvpnOverride") } }
    @Published var username: String { didSet { d.set(username, forKey: "username") } }
    @Published var cliScriptPath: String { didSet { d.set(cliScriptPath, forKey: "cliScriptPath") } }
    @Published var autoConnect: Bool { didSet { d.set(autoConnect, forKey: "autoConnect") } }
    @Published var autoReconnect: Bool { didSet { d.set(autoReconnect, forKey: "autoReconnect") } }
    @Published var closeCLI: Bool { didSet { d.set(closeCLI, forKey: "closeCLI") } }
    @Published var theme: AppTheme { didSet { d.set(theme.rawValue, forKey: "theme"); applyTheme() } }
    @Published var windowOpacity: Double { didSet { d.set(windowOpacity, forKey: "windowOpacity"); applyTheme() } }
    @Published var language: AppLanguage {
        willSet { currentLanguage = newValue }
        didSet { d.set(language.rawValue, forKey: "language") }
    }
    @Published var password: String { didSet { Keychain.set(password, "password") } }
    @Published var totpSeed: String { didSet { Keychain.set(totpSeed, "totp-seed") } }
    @Published var launchAtLogin: Bool
    /// Bumped by the menu bar panel's log button so the settings window scrolls to the log.
    @Published var logRevealRequests = 0
    @Published var launchAtLoginError: String?

    private init() {
        d.register(defaults: ["proto": "tcp-client", "autoReconnect": true, "closeCLI": true, "windowOpacity": 1.0, "cliScriptPath": Self.defaultCLIScript])
        host = d.string(forKey: "host") ?? ""
        port = d.string(forKey: "port") ?? ""
        proto = d.string(forKey: "proto") ?? "tcp-client"
        profilePath = d.string(forKey: "profilePath") ?? ""
        openvpnOverride = d.string(forKey: "openvpnOverride") ?? ""
        username = d.string(forKey: "username") ?? ""
        cliScriptPath = d.string(forKey: "cliScriptPath") ?? Self.defaultCLIScript
        autoConnect = d.bool(forKey: "autoConnect")
        autoReconnect = d.bool(forKey: "autoReconnect")
        closeCLI = d.bool(forKey: "closeCLI")
        theme = AppTheme(rawValue: d.string(forKey: "theme") ?? "") ?? .system
        windowOpacity = min(max(d.double(forKey: "windowOpacity"), 0.3), 1)
        language = currentLanguage
        password = Keychain.get("password")
        totpSeed = Keychain.get("totp-seed")
        launchAtLogin = SMAppService.mainApp.status == .enabled
    }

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
        return out
    }

    /// Theme and whole-window opacity. Set per window, not on NSApp: the status item must keep following the menu bar so its icon stays legible.
    func applyTheme() {
        for window in NSApp?.windows ?? [] where !window.className.contains("StatusBar") {
            window.appearance = theme.appearance
            window.alphaValue = windowOpacity
        }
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

    /// Returns a sentence describing the outcome for the settings screen.
    func importFromCLI() -> (ok: Bool, message: String) {
        guard let text = try? String(contentsOfFile: cliScriptPath, encoding: .utf8) else {
            return (false, L("Skrip tidak terbaca di \(cliScriptPath). Pilih berkas auto-connect-vpn.sh yang benar.", "Could not read the script at \(cliScriptPath). Choose the right auto-connect-vpn.sh file."))
        }
        let cfg = parseCLIScript(text)
        var imported: [String] = []
        func take(_ value: String, _ name: String, _ assign: (String) -> Void) {
            if !value.isEmpty { assign(value); imported.append(name) }
        }
        take(cfg.host, L("alamat server", "server address")) { host = $0 }
        take(cfg.port, "port") { port = $0 }
        take(cfg.proto, L("protokol", "protocol")) { proto = $0.hasPrefix("udp") ? "udp" : "tcp-client" }
        take(cfg.username, L("nama pengguna", "username")) { username = $0 }
        take(cfg.password, L("kata sandi", "password")) { password = $0 }
        take(cfg.totpSeed, "seed TOTP") { totpSeed = $0 }
        let profile = URL(fileURLWithPath: cliScriptPath).deletingLastPathComponent().appendingPathComponent("client.ovpn").path
        if FileManager.default.fileExists(atPath: profile) { profilePath = profile; imported.append(L("profil .ovpn", ".ovpn profile")) }
        guard !imported.isEmpty else { return (false, L("Tidak ada pengaturan yang dikenali di skrip itu.", "No recognizable settings in that script.")) }
        return (true, L("Diimpor: " + imported.joined(separator: ", ") + ".", "Imported: " + imported.joined(separator: ", ") + "."))
    }
}
