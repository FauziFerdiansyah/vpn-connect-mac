#if DEBUG
import AppKit
import SwiftUI
import VPNCore

@MainActor
enum ThemeSmoke {
    static func run() async {
        let store = ProfileStore.shared
        let first = store.activeID
        store.update { $0.accent = "red" }
        let second = store.add().id
        store.update { $0.accent = "blue" }
        SettingsStore.shared.theme = .dark
        let settings = window(SettingsView(), size: NSSize(width: 580, height: 720))
        let panel = window(PopoverView(), size: NSSize(width: 360, height: 800))
        for phase in [VPNPhase.disconnected, .connected] {
            VPNController.shared.simulate(phase: phase, samples: phase == .connected ? Array(repeating: (85_000, 15_000), count: 50) : [])
            store.select(first)
            store.update { $0.accent = "red" }
            store.select(second)
            store.update { $0.accent = "blue" }
            await verify(first: first, second: second, settings: settings, panel: panel)
            print("Verified \(phase)")
        }
        exit(0)
    }

    private static func verify(first: String, second: String, settings: NSWindow, panel: NSWindow) async {
        let store = ProfileStore.shared
        var worstBurst = Duration.zero
        let targets = [AccentID.blue, .red, .blue, .red, .blue, .red] + [.green] + AccentID.allCases
        for (index, target) in targets.enumerated() {
            if index < 6 {
                store.select(target == .blue ? second : first)
            } else {
                let elapsed = ContinuousClock().measure {
                    for accent in AccentID.allCases { store.update { $0.accent = accent.rawValue } }
                    store.update { $0.accent = target.rawValue }
                }
                worstBurst = max(worstBurst, elapsed)
            }
            try? await Task.sleep(for: .milliseconds(100))
            for (label, window) in [("settings", settings), ("panel", panel)] {
                guard matches(window, target) else {
                    print("Stale or missing \(label) rendering for \(target) at step \(index)")
                    exit(1)
                }
            }
        }
        print("Both mounted windows followed 6 profile selections and all \(AccentID.allCases.count) palettes. Slowest burst: \(worstBurst) (state writes, not frame time).")
    }

    private static func window(_ view: some View, size: NSSize) -> NSWindow {
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless],
                              backing: .buffered, defer: false)
        window.appearance = NSAppearance(named: .darkAqua)
        window.contentView = NSHostingView(rootView: view.frame(width: size.width, height: size.height))
        window.orderBack(nil)
        return window
    }

    // Sample across the panel, not the selected swatch: the swatch alone was already updating.
    private static func matches(_ window: NSWindow, _ accent: AccentID) -> Bool {
        guard let view = window.contentView, let image = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return false }
        view.cacheDisplay(in: view.bounds, to: image)
        var mean = SIMD3<Double>.zero, count = 0
        for x in stride(from: 4, to: image.pixelsWide, by: 32) {
            for y in stride(from: 4, to: image.pixelsHigh, by: 32) {
                guard let pixel = image.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else { continue }
                mean += SIMD3(pixel.redComponent, pixel.greenComponent, pixel.blueComponent)
                count += 1
            }
        }
        guard count > 0 else { return false }
        mean *= 255 / Double(count)
        let (r, g, b) = (mean.x, mean.y, mean.z)
        switch accent {
        case .red: return r > g + 4 && r > b + 4
        case .green: return g > r + 4 && g > b + 4
        case .blue: return b > g + 4 && b > r + 4
        case .purple: return b > r + 4 && r > g + 4
        case .orange, .yellow: return r > g && g > b + 6
        case .gray: return max(r, g, b) - min(r, g, b) < 10
        }
    }
}
#endif
