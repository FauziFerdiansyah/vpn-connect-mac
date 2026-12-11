import SwiftUI
import VPNCore

/// The animated turbo snail at any size, always running.
struct TurboSnail: View {
    var size: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: Theme.turboFrameSeconds, paused: reduceMotion)) { context in
            let frames = Theme.turboFrames
            if frames.isEmpty {
                Image(nsImage: Theme.snail).resizable()
            } else {
                let index = reduceMotion ? 0 : Int(context.date.timeIntervalSinceReferenceDate / Theme.turboFrameSeconds) % frames.count
                Image(decorative: frames[index], scale: 1).resizable()
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// A progress track the turbo snail races along. Without a progress value the whole track fills and a light
/// band sweeps across it, with the snail running at the finish.
struct SnailTrack: View {
    var progress: Double?
    var snail: CGFloat = 30
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { geo in
            let width = geo.size.width
            let fraction = CGFloat(progress.map { min(max($0, 0), 1) } ?? 1)
            ZStack(alignment: .leading) {
                Capsule().fill(Theme.hairline).frame(height: 8)
                Capsule().fill(Theme.accentGradient)
                    .frame(width: max(8, width * fraction), height: 8)
                    .overlay {
                        if progress == nil {
                            Shimmer(width: width).clipShape(Capsule())
                        }
                    }
                    .shadow(color: Theme.accent.opacity(0.45), radius: 6)
                if snail > 0 {
                    if progress == nil {
                        RunningSnail(size: snail, distance: width - snail)
                            .offset(y: -snail * 0.42)
                    } else {
                        TurboSnail(size: snail)
                            .offset(x: (width - snail) * fraction, y: -snail * 0.42)
                    }
                }
            }
            .frame(height: geo.size.height, alignment: .bottom)
            .animation(.easeOut(duration: 0.3), value: progress)
        }
        .frame(height: max(snail * 0.62, 0) + 8)
    }
}

/// The turbo snail racing laps along the track, for steps without a percentage. It fades in at the start of each
/// lap and out at the finish, so the jump back to the start is not seen.
private struct RunningSnail: View {
    let size: CGFloat
    let distance: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(paused: reduceMotion)) { context in
            let lap = 1.5
            let t = reduceMotion ? 1 : context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: lap) / lap
            let eased = t * t * (3 - 2 * t)
            TurboSnail(size: size)
                .offset(x: distance * eased)
                .opacity(min(1, min(t, 1 - t) * 8))
        }
    }
}

/// A light band sweeping across a filled bar, as a repeating Core Animation.
private struct Shimmer: View {
    let width: CGFloat
    @State private var sweep = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        LinearGradient(colors: [.white.opacity(0), .white.opacity(0.7), .white.opacity(0)], startPoint: .leading, endPoint: .trailing)
            .frame(width: width * 0.35)
            .offset(x: sweep ? width : -width * 0.35)
            .frame(width: width, alignment: .leading)
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(.linear(duration: 1.2).repeatForever(autoreverses: false)) { sweep = true }
            }
    }
}

/// Small spinning arc in the accent color. The rotation is a repeating Core Animation, so it stays smooth at
/// 120 Hz without redrawing the view every frame.
struct Spinner: View {
    var size: CGFloat = 16
    @State private var spinning = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Circle().trim(from: 0.08, to: 0.78)
            .stroke(AngularGradient(colors: [Theme.accent.opacity(0.15), Theme.accent, Theme.accentEnd], center: .center),
                    style: StrokeStyle(lineWidth: max(2, size / 7), lineCap: .round))
            .rotationEffect(.degrees(spinning ? 360 : 0))
            .frame(width: size, height: size)
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(.linear(duration: 0.85).repeatForever(autoreverses: false)) { spinning = true }
            }
            .accessibilityLabel(L("Memuat", "Loading"))
    }
}

/// Panel card for a newer version: offer, live download with percentage, verification, then ready to install.
struct UpdateCard: View {
    @ObservedObject var updater = Updater.shared
    @ObservedObject var vpn = VPNController.shared
    let release: ReleaseInfo

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 10) {
                if !showsTrack {
                    TurboSnail(size: 38).transition(.scale.combined(with: .opacity))
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.callout.weight(.semibold))
                    Text(detail).font(.caption).foregroundStyle(Theme.inkMuted).monospacedDigit()
                        .contentTransition(.numericText())
                }
                Spacer(minLength: 8)
                trailing
            }
            if showsTrack {
                SnailTrack(progress: updater.verifying ? nil : updater.progress)
                    .padding(.top, 4)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .glass(RoundedRectangle(cornerRadius: 18))
        .animation(.spring(response: 0.45, dampingFraction: 0.85), value: showsTrack)
        .accessibilityElement(children: .combine)
    }

    private var showsTrack: Bool {
        if case .downloading = updater.state { return true }
        return false
    }

    private var title: String {
        switch updater.state {
        case .downloading:
            if updater.downloadDone { return L("Unduhan selesai", "Download complete") }
            return updater.verifying ? L("Memeriksa keamanan unduhan", "Checking the download") : L("Mengunduh versi \(release.version)", "Downloading version \(release.version)")
        case .ready: return L("Versi \(release.version) siap dipasang", "Version \(release.version) is ready")
        default: return L("Versi \(release.version) tersedia", "Version \(release.version) available")
        }
    }

    private var detail: String {
        switch updater.state {
        case .downloading:
            if updater.downloadDone { return "\(humanBytes(UInt64(max(updater.totalBytes, updater.receivedBytes))))" }
            if updater.verifying { return L("Hash SHA-256 dan tanda tangan app", "SHA-256 hash and app signature") }
            guard updater.totalBytes > 0 else { return humanBytes(UInt64(max(updater.receivedBytes, 0))) }
            return "\(humanBytes(UInt64(updater.receivedBytes))) / \(humanBytes(UInt64(updater.totalBytes)))"
        case .ready:
            return vpn.phase.isActive ? L("App dibuka ulang sebentar, lalu VPN tersambung lagi.", "The app restarts briefly, then the VPN reconnects.") : L("Dipasang otomatis saat app tidak dipakai.", "Installs by itself when the app is not in use.")
        default: return L("Tanpa instal ulang manual", "No manual reinstall needed")
        }
    }

    @ViewBuilder private var trailing: some View {
        switch updater.state {
        case .downloading:
            if updater.downloadDone {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 24, weight: .semibold))
                    .foregroundStyle(Theme.accentStrong)
                    .transition(.scale.combined(with: .opacity))
            } else if let progress = updater.progress, !updater.verifying {
                Text("\(Int((progress * 100).rounded()))%")
                    .font(.system(size: 22, weight: .bold, design: .rounded)).monospacedDigit()
                    .foregroundStyle(Theme.accentStrong)
                    .contentTransition(.numericText(value: progress))
                    .animation(.easeOut(duration: 0.2), value: progress)
            } else {
                Spinner(size: 22)
            }
        case .ready:
            Button(L("Pasang", "Install")) { updater.install() }.buttonStyle(AccentButtonStyle())
        default:
            Button(L("Perbarui", "Update")) { Task { await updater.updateNow() } }.buttonStyle(AccentButtonStyle())
        }
    }
}

/// Covers the panel for the moment between "Install" and the restart.
struct InstallingOverlay: View {
    let version: String
    @State private var appeared = false

    var body: some View {
        ZStack {
            Rectangle().fill(.ultraThinMaterial)
            VStack(spacing: 14) {
                TurboSnail(size: 110)
                    .scaleEffect(appeared ? 1 : 0.6)
                    .shadow(color: Theme.accent.opacity(0.35), radius: 18)
                Text(L("Memasang pembaruan terbaru", "Installing the latest update")).font(.title3.weight(.bold))
                Text(L("Versi \(version)", "Version \(version)")).font(.callout.weight(.medium)).foregroundStyle(Theme.inkMuted)
                HStack(spacing: 10) {
                    Spinner(size: 16)
                    SnailTrack(progress: nil, snail: 0).frame(width: 200)
                }
                Text(L("App dibuka ulang otomatis. VPN tersambung lagi.", "The app restarts by itself. The VPN reconnects."))
                    .font(.callout).foregroundStyle(Theme.inkMuted).multilineTextAlignment(.center)
            }
            .padding(24)
            .opacity(appeared ? 1 : 0)
        }
        .onAppear { withAnimation(.spring(response: 0.5, dampingFraction: 0.7)) { appeared = true } }
        .accessibilityElement(children: .combine)
    }
}

/// Shown once after the app starts on a newer version: a popup with what changed.
struct UpdatedPopup: View {
    let version: String
    let highlights: [String]
    let close: () -> Void
    @State private var appeared = false

    var body: some View {
        VStack(spacing: 14) {
            TurboSnail(size: 96)
                .scaleEffect(appeared ? 1 : 0.6)
                .shadow(color: Theme.accent.opacity(0.35), radius: 16)
            VStack(spacing: 4) {
                Text(L("Berhasil diperbarui", "Update complete")).font(.title2.weight(.bold))
                Text(L("Versi \(version)", "Version \(version)")).font(.callout.weight(.medium)).foregroundStyle(Theme.inkMuted)
            }
            if !highlights.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text(L("Yang baru", "What's new")).font(.caption.weight(.semibold)).foregroundStyle(Theme.inkMuted)
                    ForEach(Array(highlights.enumerated()), id: \.offset) { _, line in
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Circle().fill(Theme.accentStrong).frame(width: 6, height: 6)
                            Text(localizedHighlight(line, indonesian: currentLanguage.showsIndonesian))
                                .font(.callout).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .glass(RoundedRectangle(cornerRadius: 16))
                .transition(.opacity)
            } else {
                Spinner(size: 18).padding(.vertical, 6)
            }
            Text(L("Pengaturan dan akun kamu tetap seperti sebelumnya.", "Your settings and account are unchanged."))
                .font(.caption).foregroundStyle(Theme.inkMuted).multilineTextAlignment(.center)
            Button(L("Oke", "OK"), action: close)
                .buttonStyle(AccentButtonStyle())
                .keyboardShortcut(.defaultAction)
        }
        .padding(24)
        .frame(width: 340)
        .foregroundStyle(Theme.ink)
        .background(Backdrop(glow: 1).ignoresSafeArea())
        .opacity(appeared ? 1 : 0)
        .animation(.easeOut(duration: 0.3), value: highlights)
        .onAppear { withAnimation(.spring(response: 0.5, dampingFraction: 0.75)) { appeared = true } }
    }
}

/// A floating window for the popup, shown right after the restart even when the menu bar panel is closed.
@MainActor
enum UpdatedWindow {
    private static var panel: NSPanel?

    static func show() {
        guard panel == nil, let updated = Updater.shared.justUpdated else { return }
        let host = NSHostingController(rootView: UpdatedHost())
        let window = NSPanel(contentRect: .zero, styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: false)
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isMovableByWindowBackground = true
        window.level = .floating
        window.contentViewController = host
        window.title = L("Berhasil diperbarui ke versi \(updated.version)", "Updated to version \(updated.version)")
        window.isReleasedWhenClosed = false
        window.center()
        window.appearance = SettingsStore.shared.theme.appearance
        panel = window
        NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: window, queue: .main) { _ in
            MainActor.assumeIsolated {
                Updater.shared.justUpdated = nil
                panel = nil
            }
        }
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    static func close() { panel?.close() }

    private struct UpdatedHost: View {
        @ObservedObject var updater = Updater.shared
        var body: some View {
            if let updated = updater.justUpdated {
                UpdatedPopup(version: updated.version, highlights: updated.highlights) { UpdatedWindow.close() }
            }
        }
    }
}
