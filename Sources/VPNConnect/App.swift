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
        if let dir = ProcessInfo.processInfo.environment["VPN_UPDATE_SNAPSHOT_DIR"] {
            UpdateSnapshots.render(to: dir)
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
            Updater.shared.simulate(.installing, release: release)
            save(InstallingOverlay(version: "1.0.2").frame(width: 360, height: 420).background(Backdrop(glow: 1)), dark: dark, name: "installing-\(dark ? "dark" : "light")", dir: dir)
        }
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
