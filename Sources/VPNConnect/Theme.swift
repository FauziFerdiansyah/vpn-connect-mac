import AppKit
import SwiftUI
import VPNCore

enum Theme {
    private static func ns(_ argb: UInt32) -> NSColor {
        NSColor(srgbRed: CGFloat(argb >> 16 & 0xFF) / 255, green: CGFloat(argb >> 8 & 0xFF) / 255, blue: CGFloat(argb & 0xFF) / 255,
                alpha: CGFloat(argb >> 24) / 255)
    }
    private static func argb(_ light: UInt32, _ dark: UInt32) -> Color {
        let l = ns(light), d = ns(dark)
        return Color(nsColor: NSColor(name: nil) { $0.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? d : l })
    }
    private static func token(_ path: KeyPath<ThemeTokens, UInt32>) -> Color {
        argb(0xFF00_0000 | ThemeTokens.light[keyPath: path], 0xFF00_0000 | ThemeTokens.dark[keyPath: path])
    }

    static let backgroundTop = token(\.background)
    static let backgroundBottom = token(\.surface)
    static let ink = token(\.ink)
    static let inkMuted = token(\.inkMuted)
    static let accent = token(\.accent)
    static let accentEnd = token(\.accentEnd)
    static let accentStrong = token(\.accentStrong)
    static let onAccent = token(\.onAccent)
    static let trackOff = token(\.trackOff)
    static let knob = token(\.knob)
    static let danger = token(\.danger)

    // Translucent layers, shared across Mac, Windows, and Android (ARGB).
    static let hairline = argb(0x282A_1602, 0x2AFF_F4E3)
    static let glassTop = argb(0xD9FF_FFFF, 0x32FF_FFFF)
    static let glassBottom = argb(0xA6FF_FFFF, 0x16FF_FFFF)
    static let edgeHigh = argb(0xFFFF_FFFF, 0x66FF_E8C8)
    static let edgeLow = argb(0x66C9_7A2B, 0x24FF_E8C8)
    static let blobs = [argb(0xB3FF_8A1F, 0x73FF_7A00), argb(0xCCFF_D23F, 0x40FF_B300), argb(0x80FF_B36B, 0x59C2_410C)]
    static let lightBlobs = [Color(nsColor: ns(0xB3FF_8A1F)), Color(nsColor: ns(0xCCFF_D23F)), Color(nsColor: ns(0x80FF_B36B))]
    static let darkBlobs = [Color(nsColor: ns(0x73FF_7A00)), Color(nsColor: ns(0x40FF_B300)), Color(nsColor: ns(0x59C2_410C))]
    static func solid(_ rgb: UInt32) -> Color { Color(nsColor: ns(0xFF00_0000 | rgb)) }
    static let accentGradient = LinearGradient(colors: [accent, accentEnd], startPoint: .leading, endPoint: .trailing)

    static let controlRadius: CGFloat = 12
    static let panelRadius: CGFloat = 22

    static var snail: NSImage { Bundle.main.image(forResource: "snail") ?? NSApp.applicationIconImage }

    /// Frames of the animated turbo snail (owner-supplied, same framing as `snail`), cut from one horizontal strip.
    static let turboFrames: [CGImage] = {
        guard let url = Bundle.main.url(forResource: "snail-turbo-strip", withExtension: "png"),
              let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let strip = CGImageSourceCreateImageAtIndex(source, 0, nil), strip.height > 0 else { return [] }
        let side = strip.height
        return (0..<strip.width / side).compactMap { strip.cropping(to: CGRect(x: $0 * side, y: 0, width: side, height: side)) }
    }()
    static let turboFrameSeconds = 0.041
}

/// The snail logo; while the VPN is up it swaps to the animated turbo snail, like the Android app.
struct HeaderLogo: View {
    let active: Bool
    var size: CGFloat = 42
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            Image(nsImage: Theme.snail).resizable().opacity(active && !Theme.turboFrames.isEmpty ? 0 : 1)
            if active, !Theme.turboFrames.isEmpty {
                TimelineView(.animation(minimumInterval: Theme.turboFrameSeconds, paused: reduceMotion)) { context in
                    let frames = Theme.turboFrames
                    let index = reduceMotion ? 0 : Int(context.date.timeIntervalSinceReferenceDate / Theme.turboFrameSeconds) % frames.count
                    Image(decorative: frames[index], scale: 1).resizable()
                }
                .transition(.opacity)
            }
        }
        .frame(width: size, height: size)
        .animation(.easeInOut(duration: 0.4), value: active)
        .accessibilityHidden(true)
    }
}

/// Seconds of drift so far. Speed ramps up when the blobs start moving and coasts down when they stop.
private final class DriftClock {
    let seeds = (0..<21).map { _ in Double.random(in: 0..<(2 * .pi)) }
    private(set) var speed = 0.0
    private var phase = 0.0
    private var last: Date?

    func advance(to now: Date, moving: Bool) -> Double {
        // A long gap (panel was closed) must not show up as a jump.
        let dt = min(last.map { now.timeIntervalSince($0) } ?? 0, 0.05)
        last = now
        let target = moving ? 1.0 : 0.0
        speed += max(min(target - speed, dt / 1.5), -dt / 1.5)
        phase += dt * speed
        return phase
    }
}

/// Warm blobs behind the glass, same motion as the Android app. While `moving` each one wanders on its own
/// path (two sine waves per axis with random phases, so it never visibly repeats); otherwise they hold still.
struct Backdrop: View {
    var glow: Double
    var moving = false
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var clock = DriftClock()
    @State private var coasting = false

    private static let homes: [(x: Double, y: Double)] = [(0.85, 0.10), (0.08, 0.42), (0.80, 0.88), (0.25, 0.70)]

    var body: some View {
        let drift = moving && !reduceMotion
        let dark = colorScheme == .dark
        let tokens = dark ? ThemeTokens.dark : ThemeTokens.light
        let blobColors = dark ? Theme.darkBlobs : Theme.lightBlobs
        ZStack {
            LinearGradient(colors: [Theme.solid(tokens.background), Theme.solid(tokens.surface)], startPoint: .top, endPoint: .bottom)
            // The drift is slow, so 30 fps is plenty and keeps scrolling cheap.
            TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !(drift || coasting))) { context in
                Canvas { ctx, size in
                    let t = clock.advance(to: context.date, moving: drift)
                    let seeds = clock.seeds
                    func wander(_ i: Int, _ speed: Double) -> Double {
                        (sin(t * speed + seeds[i]) + 0.45 * sin(t * speed * 1.63 + seeds[i + 1])) / 1.45
                    }
                    for (i, home) in Self.homes.enumerated() {
                        let k = Double(i)
                        let center = CGPoint(x: size.width * (home.x + 0.34 * wander(i * 5, 0.36 + 0.06 * k)),
                                             y: size.height * (home.y + 0.20 * wander(i * 5 + 2, 0.31 + 0.05 * k)))
                        let radius = size.width * (0.80 + 0.14 * wander(i * 5 + 4, 0.27))
                        let circle = Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
                        ctx.fill(circle, with: .radialGradient(Gradient(colors: [blobColors[i % blobColors.count], .clear]),
                                                               center: center, startRadius: 0, endRadius: radius))
                    }
                }
            }
            .id(dark)
            .opacity(glow)
        }
        .clipped()
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.7), value: glow)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.28), value: dark)
        .onChange(of: drift) { _, isMoving in
            guard !isMoving else { return }
            coasting = true
            Task {
                try? await Task.sleep(for: .seconds(1.6))
                coasting = false
            }
        }
    }
}

extension View {
    func glass(_ shape: some InsettableShape) -> some View {
        background(LinearGradient(colors: [Theme.glassTop, Theme.glassBottom], startPoint: .top, endPoint: .bottom), in: shape)
            .overlay(shape.strokeBorder(LinearGradient(colors: [Theme.edgeHigh, Theme.edgeLow], startPoint: .top, endPoint: .bottom), lineWidth: 1))
    }
}

extension VPNPhase {
    var title: String {
        switch self {
        case .disconnected: return L("Terputus", "Disconnected")
        case .preparing: return L("Menyiapkan", "Preparing")
        case .connecting: return L("Menyambungkan", "Connecting")
        case .connected: return L("Tersambung", "Connected")
        case .reconnecting: return L("Menyambung ulang", "Reconnecting")
        case .disconnecting: return L("Memutuskan", "Disconnecting")
        case .authFailed: return L("Login ditolak", "Login rejected")
        case .failed: return L("Gagal tersambung", "Connection failed")
        }
    }

    var menuSymbol: String {
        switch self {
        case .connected: return "checkmark.shield.fill"
        case .preparing, .connecting, .reconnecting, .disconnecting: return "shield.lefthalf.filled"
        case .authFailed, .failed: return "exclamationmark.shield"
        case .disconnected: return "shield.slash"
        }
    }

    var isWorking: Bool {
        switch self {
        case .preparing, .connecting, .reconnecting, .disconnecting: return true
        default: return false
        }
    }
}

private struct StillBackdrop: View {
    let glow: Double
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Backdrop(glow: glow, moving: false)
            .drawingGroup()
            .id(colorScheme)
            .transition(.opacity)
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.25), value: colorScheme)
            .ignoresSafeArea()
    }
}

extension View {
    func themedBackground(glow: Double, moving: Bool = false) -> some View {
        background(Backdrop(glow: glow, moving: moving).ignoresSafeArea())
    }

    /// For the settings window: the backdrop never moves there, so it is flattened into one bitmap per color scheme
    /// and re-rendered immediately with a smooth crossfade when switching themes.
    func stillBackground(glow: Double) -> some View {
        background(StillBackdrop(glow: glow))
    }
}

/// Owner-supplied snail glyphs. The status dot is colored, so these cannot be template images;
/// the black or white snail is chosen at draw time from the menu bar's appearance instead.
@MainActor
enum MenuBarIcon {
    private static var cache: [String: NSImage] = [:]

    static func image(for phase: VPNPhase) -> NSImage? {
        let suffix: String
        switch phase {
        case .connected: suffix = "-connected"
        case .disconnected, .authFailed, .failed: suffix = "-disconnected"
        default: suffix = ""
        }
        if let cached = cache[suffix] { return cached }
        let icon: NSImage
        switch suffix {
        case "-connected":
            guard let black = Bundle.main.image(forResource: "menubar-template-connected"),
                  let white = Bundle.main.image(forResource: "menubar-white-connected") else { return nil }
            icon = NSImage(size: NSSize(width: 22, height: 22), flipped: false) { rect in
                let dark = NSAppearance.currentDrawing().bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                (dark ? white : black).draw(in: rect)
                return true
            }
        case "-disconnected":
            // Gray snail reads on both light and dark menu bars and looks switched off.
            guard let gray = Bundle.main.image(forResource: "menubar-gray-disconnected") else { return nil }
            icon = gray
        default:
            guard let plain = Bundle.main.image(forResource: "menubar-template") else { return nil }
            plain.isTemplate = true
            icon = plain
        }
        cache[suffix] = icon
        return icon
    }
}
