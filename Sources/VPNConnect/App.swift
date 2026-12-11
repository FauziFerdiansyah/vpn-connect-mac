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
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard VPNController.shared.hasProcess else { return .terminateNow }
        VPNController.shared.disconnect { sender.reply(toApplicationShouldTerminate: true) }
        return .terminateLater
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

}
