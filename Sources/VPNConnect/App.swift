import AppKit
import SwiftUI
import VPNCore

@main
struct VPNConnectApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @ObservedObject private var vpn = VPNController.shared
    @ObservedObject private var settings = SettingsStore.shared

    var body: some Scene {
        Window("VPN Connect", id: "main") {
            SettingsView()
        }
        .defaultSize(width: 580, height: 720)

        MenuBarExtra {
            PopoverView()
        } label: {
            Group {
                if let icon = MenuBarIcon.image(for: vpn.phase) {
                    Image(nsImage: icon)
                } else {
                    Image(systemName: vpn.phase.menuSymbol)
                }
            }
            .accessibilityLabel("VPN Connect, \(vpn.phase.title)")
        }
        .menuBarExtraStyle(.window)
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        SettingsStore.shared.applyTheme()
        #if DEBUG
        if ProcessInfo.processInfo.environment["VPN_THEME_SMOKE"] == "1" {
            guard Bundle.main.bundleIdentifier?.hasSuffix(".snapshot") == true else { exit(2) }
            Task { await ThemeSmoke.run() }
            return
        }
        if let dir = ProcessInfo.processInfo.environment["VPN_UPDATE_SNAPSHOT_DIR"] {
            UpdateSnapshots.render(to: dir)
            return
        }
        if let dir = ProcessInfo.processInfo.environment["VPN_PROFILE_SNAPSHOT_DIR"] {
            UpdateSnapshots.renderProfiles(to: dir)
            return
        }
        if let dir = ProcessInfo.processInfo.environment["VPN_PANEL_SNAPSHOT_DIR"] {
            UpdateSnapshots.renderPanels(to: dir)
            return
        }
        #endif
        // Two copies would fight over the same management socket and kill each other's tunnel.
        let twins = NSRunningApplication.runningApplications(withBundleIdentifier: Bundle.main.bundleIdentifier ?? "")
        if let other = twins.first(where: { $0 != .current }) {
            other.activate()
            NSApp.terminate(nil)
            return
        }
        for name in [NSWindow.didBecomeKeyNotification, NSWindow.didBecomeMainNotification] {
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated { SettingsStore.shared.applyTheme() }
            }
        }
        Task {
            await SettingsStore.shared.checkSudo()
            await SettingsStore.shared.checkOpenVPNVersion()
            await VPNController.shared.launch()
        }
        Updater.shared.start()
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard VPNController.shared.hasProcess else { return .terminateNow }
        VPNController.shared.disconnect { sender.reply(toApplicationShouldTerminate: true) }
        return .terminateLater
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

}

#if DEBUG
/// Debug-only: renders the update card states to PNG files, then quits. Never touches the VPN.
@MainActor
enum UpdateSnapshots {
    static func render(to dir: String) {
        FileHandle.standardError.write(Data("rendering to \(dir)\n".utf8))
        let release = ReleaseInfo(version: "1.0.2", notes: "", pageURL: URL(string: "https://example.com")!,
                                  assetURL: URL(string: "https://example.com/a.dmg")!, assetName: "a.dmg", sha256: nil)
        let steps: [(String, Updater.State, Double?, Bool, Bool)] = [
            ("available", .available(release), nil, false, false),
            ("downloading", .downloading(release), 0.63, false, false),
            ("done", .downloading(release), 1, false, true),
            ("verifying", .downloading(release), nil, true, false),
            ("ready", .ready(release), nil, false, false),
        ]
        for dark in [false, true] {
            for (name, state, progress, verifying, done) in steps {
                Updater.shared.simulate(state, progress: progress, received: 15_204_352, total: 24_117_248, verifying: verifying, done: done)
                save(UpdateCard(release: release).padding(16).frame(width: 360).background(Backdrop(glow: 1)), dark: dark, name: "card-\(name)-\(dark ? "dark" : "light")", dir: dir)
            }
            let lines = ["Encrypted .vpnc backup: export your setup and import it on a new computer / Cadangan .vpnc terenkripsi: ekspor pengaturan lalu impor di komputer baru",
                         "After an update, the panel shows what changed / Setelah pembaruan, panel menampilkan apa yang berubah",
                         "Smoother update flow / Alur pembaruan lebih mulus"]
            currentLanguage = dark ? .id : .en
            save(UpdatedPopup(version: "1.0.6", highlights: lines, close: {}).clipShape(RoundedRectangle(cornerRadius: 16)), dark: dark, name: "updated-popup-\(dark ? "dark" : "light")", dir: dir)
            currentLanguage = .en
            save(BackupSection().sheet(.export).clipShape(RoundedRectangle(cornerRadius: 16)), dark: dark, name: "backup-export-\(dark ? "dark" : "light")", dir: dir)
            save(VStack(spacing: 12) { BackupProgress(export: false, done: false); BackupProgress(export: false, done: true) }.padding(20).frame(width: 340).background(Backdrop(glow: 1)), dark: dark, name: "backup-progress-\(dark ? "dark" : "light")", dir: dir)
            save(BackupSection().sheet(.import).clipShape(RoundedRectangle(cornerRadius: 16)), dark: dark, name: "backup-import-\(dark ? "dark" : "light")", dir: dir)
            Updater.shared.simulate(.installing, release: release)
            save(InstallingOverlay(version: "1.0.2").frame(width: 360, height: 420).background(Backdrop(glow: 1)), dark: dark, name: "installing-\(dark ? "dark" : "light")", dir: dir)
        }
        NSApp.terminate(nil)
    }

    /// README screenshots. Refuses to run under the real bundle id, so the user's own settings are never touched.
    static func renderPanels(to dir: String) {
        guard Bundle.main.bundleIdentifier != "com.fauzi.vpnconnect" else { NSApp.terminate(nil); return }
        let settings = SettingsStore.shared
        settings.host = "vpn.contoh.id"
        settings.port = "443"
        settings.username = "pengguna"
        let profile = dir + "/contoh.ovpn"
        FileManager.default.createFile(atPath: profile, contents: Data("client\n".utf8))
        settings.profilePath = profile
        let samples = (0..<58).map { i -> (Double, Double) in
            let wave = sin(Double(i) / 4.3) * 0.5 + sin(Double(i) / 1.9) * 0.5
            let down = max(200_000 + wave * 400_000 + (i == 30 ? 5_000_000 : 0), 20_000)
            return (down, down / 6)
        }
        for lang in [AppLanguage.id, .en] {
            settings.language = lang
            for dark in [false, true] {
                settings.theme = dark ? .dark : .light
                let tag = (dark ? "dark" : "light") + (lang == .en ? "-en" : "")
                VPNController.shared.simulate(phase: .connected, connectedFor: 3725, localIP: "172.27.239.207", samples: samples)
                save(PopoverView(), dark: dark, name: "panel-connected-\(tag)", dir: dir)
                VPNController.shared.simulate(phase: .disconnected)
                save(PopoverView(), dark: dark, name: "panel-disconnected-\(tag)", dir: dir)
            }
        }
        NSApp.terminate(nil)
    }

    /// PoC preview: the multi-profile panel plus the settings profile card.
    static func renderProfiles(to dir: String) {
        let settings = SettingsStore.shared
        settings.host = "vpn.contoh.id"; settings.port = "443"; settings.username = "pengguna"
        settings.profiles.update { $0.name = "Kantor" }
        let second = settings.profiles.add()
        settings.profiles.update { $0.host = "vpn.cadangan.id"; $0.port = "1194"; $0.username = "backup" }
        settings.profiles.select(second.id)
        VPNController.shared.simulate(phase: .connected, connectedFor: 3725, localIP: "172.27.239.207", samples: (0..<58).map { (500_000.0 * (1 + sin(Double($0) / 4)), 80_000.0) })
        save(PopoverView(), dark: true, name: "poc-panel-connected", dir: dir)
        settings.profiles.update { $0.accent = "blue" }
        save(PopoverView(), dark: true, name: "poc-panel-blue", dir: dir)
        settings.profiles.update { $0.accent = "" }
        VPNController.shared.simulate(phase: .disconnected)
        save(PopoverView(), dark: true, name: "poc-panel-disconnected", dir: dir)
        settings.profiles.select(settings.profiles.profiles[0].id)
        save(PopoverView(), dark: true, name: "poc-panel-named", dir: dir)
        NSApp.terminate(nil)
    }

    private static func save(_ view: some View, dark: Bool, name: String, dir: String) {
        let renderer = ImageRenderer(content: view.environment(\.colorScheme, dark ? .dark : .light))
        renderer.scale = 2
        NSApp.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        guard let image = renderer.nsImage, let tiff = image.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff),
              let png = rep.representation(using: .png, properties: [:]) else {
            FileHandle.standardError.write(Data("render failed: \(name)\n".utf8))
            return
        }
        try? png.write(to: URL(fileURLWithPath: dir).appendingPathComponent(name + ".png"))
    }
}
#endif
