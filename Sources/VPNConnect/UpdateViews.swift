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

/// A progress track the turbo snail races along. With no progress value it shows a sweeping shimmer instead.
struct SnailTrack: View {
    var progress: Double?
    var snail: CGFloat = 30
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { geo in
            let width = geo.size.width
            let fraction = CGFloat(min(max(progress ?? 0, 0), 1))
            ZStack(alignment: .leading) {
                Capsule().fill(Theme.hairline).frame(height: 8)
                if progress != nil {
                    Capsule().fill(Theme.accentGradient)
                        .frame(width: max(8, width * fraction), height: 8)
                        .shadow(color: Theme.accent.opacity(0.45), radius: 6)
                } else {
                    TimelineView(.animation(paused: reduceMotion)) { context in
                        let t = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1.4) / 1.4
                        Capsule().fill(Theme.accentGradient)
                            .frame(width: width * 0.32, height: 8)
                            .offset(x: (width * 1.32) * CGFloat(t) - width * 0.32)
                    }
                    .clipShape(Capsule())
                    .frame(height: 8)
                }
                TurboSnail(size: snail)
                    .offset(x: progress == nil ? (width - snail) / 2 : (width - snail) * fraction, y: -snail * 0.42)
            }
            .frame(height: geo.size.height, alignment: .bottom)
            .animation(.easeOut(duration: 0.3), value: progress)
        }
        .frame(height: snail * 0.62 + 8)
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
        case .downloading: return updater.verifying ? L("Memeriksa keamanan unduhan", "Checking the download") : L("Mengunduh versi \(release.version)", "Downloading version \(release.version)")
        case .ready: return L("Versi \(release.version) siap dipasang", "Version \(release.version) is ready")
        default: return L("Versi \(release.version) tersedia", "Version \(release.version) available")
        }
    }

    private var detail: String {
        switch updater.state {
        case .downloading:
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
            if let progress = updater.progress, !updater.verifying {
                Text("\(Int((progress * 100).rounded()))%")
                    .font(.system(size: 22, weight: .bold, design: .rounded)).monospacedDigit()
                    .foregroundStyle(Theme.accentStrong)
                    .contentTransition(.numericText(value: progress))
                    .animation(.easeOut(duration: 0.2), value: progress)
            } else {
                Image(systemName: "checkmark.shield.fill")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(Theme.accentStrong)
                    .symbolEffect(.pulse, options: .repeating)
                    .accessibilityHidden(true)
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
                Text(L("Memasang versi \(version)", "Installing version \(version)")).font(.title3.weight(.bold))
                SnailTrack(progress: nil, snail: 0).frame(width: 200)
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
