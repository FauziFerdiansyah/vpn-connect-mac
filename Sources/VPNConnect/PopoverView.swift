import SwiftUI
import VPNCore

struct AccentButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.semibold))
            .foregroundStyle(Theme.onAccent)
            .padding(.horizontal, 18)
            .padding(.vertical, 8)
            .background(Theme.accentGradient, in: Capsule())
            .opacity(configuration.isPressed ? 0.8 : 1)
            .contentShape(Capsule())
    }
}

struct GlassButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.callout.weight(.medium))
            .foregroundStyle(Theme.ink)
            .padding(.horizontal, 14)
            .frame(minHeight: 34)
            .glass(Capsule())
            .opacity(configuration.isPressed ? 0.7 : 1)
            .contentShape(Capsule())
    }
}

private struct PressScale: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

struct PowerToggle: View {
    let isOn: Bool
    let busy: Bool
    let action: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Button {
            NSHapticFeedbackManager.defaultPerformer.perform(.levelChange, performanceTime: .now)
            action()
        } label: {
            ZStack {
                Capsule().fill(.clear).glass(Capsule())
                Capsule().fill(Theme.accentGradient)
                    .overlay(Capsule().strokeBorder(LinearGradient(colors: [.white.opacity(0.6), .white.opacity(0.1)], startPoint: .top, endPoint: .bottom), lineWidth: 1))
                    .opacity(isOn ? 1 : 0)
                thumb.offset(x: isOn ? 42 : -42)
            }
            .frame(width: 176, height: 92)
            .contentShape(Capsule())
            .opacity(isEnabled ? 1 : 0.5)
        }
        .buttonStyle(PressScale())
        .focusEffectDisabled()
        .animation(reduceMotion ? nil : .spring(response: 0.5, dampingFraction: 0.82), value: isOn)
        .accessibilityLabel(L("Sambungan VPN", "VPN connection"))
        .accessibilityValue(isOn ? L("Menyala", "On") : L("Mati", "Off"))
        .accessibilityAddTraits(.isToggle)
    }

    private var thumb: some View {
        Circle()
            .fill(Theme.knob)
            // The thumb is the one raised element: it is the part you press.
            .shadow(color: .black.opacity(0.28), radius: 6, y: 3)
            .overlay(
                Image(systemName: "power")
                    .font(.system(size: 28, weight: .semibold))
                    .foregroundStyle(isOn ? Theme.accentStrong : Theme.trackOff)
            )
            .overlay {
                if busy {
                    TimelineView(.animation) { context in
                        Circle().trim(from: 0, to: 0.28)
                            .stroke(Theme.accent, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                            .rotationEffect(.degrees(context.date.timeIntervalSinceReferenceDate * 400))
                            .padding(5)
                    }
                }
            }
            .frame(width: 76, height: 76)
    }
}

/// The last minute as a strip that slides left at a steady pace, same design as the Android app:
/// download rises from the baseline, upload hangs below it, and a mild fish-eye lens spreads the middle.
/// Every sample is a bar spanning the time it covers, so bars slide out from under the right edge.
/// A sharp copy carries the middle, a blurred copy fades in at both ends.
struct TrafficChart: View {
    let samples: [RateSample]
    let sweeping: Bool
    @State private var animatedPeak: Double?
    /// The real peak until the first animated change, so the very first frame is already to scale.
    private var displayedPeak: Double { animatedPeak ?? peak }

    private var peak: Double { max(samples.map { max($0.down, $0.up) }.max() ?? 0, 1024) }

    var body: some View {
        let downColor = Theme.downloadTrace
        return VStack(spacing: 6) {
            TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !sweeping)) { context in
                let edge = (sweeping ? context.date : samples.last?.time ?? context.date).addingTimeInterval(-ChartMath.delaySecs)
                ZStack {
                    chartCanvas(edge: edge, downColor: downColor)
                        .mask(LinearGradient(stops: Self.sharpStops, startPoint: .leading, endPoint: .trailing))
                    chartCanvas(edge: edge, downColor: downColor)
                        .blur(radius: 2)
                        .mask(LinearGradient(stops: Self.softStops, startPoint: .leading, endPoint: .trailing))
                }
                .frame(height: 96)
            }
            .id(ProfileStore.shared.appearance.accent)
            HStack {
                Text(L("60 detik terakhir", "Last 60 seconds"))
                Spacer()
                Text(L("puncak \(humanRate(peak))", "peak \(humanRate(peak))")).monospacedDigit()
            }
            .font(.caption)
            .foregroundStyle(Theme.inkMuted)
            .padding(.horizontal, 20)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L("Grafik laju unduh dan unggah 60 detik terakhir, puncak \(humanRate(peak))", "Download and upload rate chart for the last 60 seconds, peak \(humanRate(peak))"))
        .onAppear { animatedPeak = peak }
        .onChange(of: peak) { _, new in withAnimation(.easeInOut(duration: 0.7)) { animatedPeak = new } }
    }

    // Sharp in the middle of the strip, a blurred copy fading in at both ends.
    private static let sharpStops: [Gradient.Stop] = [
        .init(color: .clear, location: 0), .init(color: .clear, location: 0.03),
        .init(color: .black, location: 0.15), .init(color: .black, location: 0.89),
        .init(color: .clear, location: 0.985), .init(color: .clear, location: 1),
    ]
    private static let softStops: [Gradient.Stop] = [
        .init(color: .clear, location: 0), .init(color: .black.opacity(0.75), location: 0.07),
        .init(color: .clear, location: 0.2), .init(color: .clear, location: 0.84),
        .init(color: .black.opacity(0.75), location: 0.95), .init(color: .clear, location: 1),
    ]

    private func chartCanvas(edge: Date, downColor: Color) -> some View {
        Canvas { [upColor = Theme.uploadTrace] ctx, size in
            let width = size.width
            let baseline = (size.height * 0.62).rounded()
            let gap: CGFloat = 1
            let line: CGFloat = 2
            let space: CGFloat = 1.5
            ctx.fill(Path(CGRect(x: 0, y: baseline - 0.5, width: width, height: 1)), with: .color(Theme.hairline))
            guard let first = samples.first, let last = samples.last else { return }
            func xOf(_ fraction: Double) -> CGFloat { width * ChartMath.lens(fraction) }
            // Solid lines along the baseline: an idle tunnel is one unbroken line, only real traffic shows as bars.
            let lineStart = min(max(xOf(ChartMath.position(first.time.addingTimeInterval(-first.period), edge: edge)), 0), width)
            let lineEnd = sweeping ? width : min(max(xOf(ChartMath.position(last.time, edge: edge)), 0), width)
            if lineEnd > lineStart {
                ctx.fill(Path(CGRect(x: lineStart, y: baseline - gap - line, width: lineEnd - lineStart, height: line)), with: .color(downColor))
                ctx.fill(Path(CGRect(x: lineStart, y: baseline + gap, width: lineEnd - lineStart, height: line)), with: .color(upColor))
            }
            let roomDown = baseline - gap - line
            let roomUp = size.height - baseline - gap - line
            // Square-root heights keep ordinary traffic visible next to a single burst.
            func barHeight(_ rate: Double, room: CGFloat, shape: Double) -> CGFloat {
                CGFloat((max(rate, 0) / displayedPeak).squareRoot()) * room * shape
            }
            for sample in samples {
                let f0 = ChartMath.position(sample.time.addingTimeInterval(-sample.period), edge: edge)
                let f1 = ChartMath.position(sample.time, edge: edge)
                if f1 <= 0 || f0 >= 1 { continue }
                let mid = (f0 + f1) / 2
                let shape = ChartMath.envelope(mid) * ChartMath.gain(mid) / ChartMath.maxGain
                let x = xOf(f0)
                let barWidth = max(xOf(f1) - x - space, 1)
                let down = barHeight(sample.down, room: roomDown, shape: shape)
                let up = barHeight(sample.up, room: roomUp, shape: shape)
                if down > 0.5 {
                    ctx.fill(Path(roundedRect: CGRect(x: x, y: baseline - gap - line - down, width: barWidth, height: down + line), cornerRadius: 1.5), with: .color(downColor))
                }
                if up > 0.5 {
                    ctx.fill(Path(roundedRect: CGRect(x: x, y: baseline + gap, width: barWidth, height: up + line), cornerRadius: 1.5), with: .color(upColor))
                }
            }
        }
    }
}

struct PopoverView: View {
    @ObservedObject private var vpn = VPNController.shared
    @ObservedObject private var settings = SettingsStore.shared
    @ObservedObject private var profiles = ProfileStore.shared
    @ObservedObject private var updater = Updater.shared
    @Environment(\.openWindow) private var openWindow
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var isOn: Bool {
        switch vpn.phase {
        case .preparing, .connecting, .connected, .reconnecting: return true
        default: return false
        }
    }

    private var glow: Double { vpn.phase == .connected ? 1 : isOn ? 0.7 : 0.45 }
    private var needsSetup: Bool { !vpn.phase.isActive && !settings.missing.isEmpty }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                HeaderLogo(active: vpn.phase == .connected)
                Text("VPN Connect").font(.title3.weight(.semibold))
                Spacer()
                Button { settings.theme = settings.theme.next } label: {
                    Label(settings.theme.label, systemImage: settings.theme.symbol)
                }
                .accessibilityLabel(L("Tema: \(settings.theme.label)", "Theme: \(settings.theme.label)"))
                .help(L("Ganti tema", "Change theme"))
                Button(action: openSettings) {
                    Image(systemName: "slider.horizontal.3").frame(width: 6)
                }
                .accessibilityLabel(L("Pengaturan", "Settings"))
                .help(L("Pengaturan", "Settings"))
            }
            .buttonStyle(GlassButtonStyle())

            if profiles.profiles.count > 1 {
                profilePicker.padding(.top, 14)
            }

            if let release = updater.available {
                UpdateCard(release: release)
                    .padding(.top, 12)
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
            }

            Text(vpn.phase.title).font(.system(size: 30, weight: .bold)).padding(.top, 26)
                .contentTransition(.opacity)
            // Fixed height so the panel does not jump while the status line changes.
            detail
                .multilineTextAlignment(.center)
                .lineLimit(3)
                .minimumScaleFactor(0.85)
                .frame(maxWidth: .infinity)
                .frame(height: 52)
                .contentTransition(.opacity)
                .padding(.top, 4)

            PowerToggle(isOn: isOn, busy: vpn.phase.isWorking, action: needsSetup ? openSettings : vpn.toggle)
                .disabled(vpn.phase == .disconnecting)
                .padding(.top, 14)
            Text(isOn ? L("Klik untuk memutus", "Click to disconnect") : needsSetup ? L("Klik untuk membuka Pengaturan", "Click to open Settings") : L("Klik untuk menyambung", "Click to connect"))
                .font(.caption).foregroundStyle(Theme.inkMuted)
                .padding(.top, 12)

            traffic
                .padding(.vertical, 14)
                .glass(RoundedRectangle(cornerRadius: Theme.panelRadius))
                .padding(.top, 22)

            VStack(spacing: 0) {
                row("Server", settings.host.isEmpty ? L("Belum diatur", "Not set") : "\(settings.host):\(settings.port)")
                row("IP tunnel", vpn.localIP ?? L("Belum ada", "None yet"))
                row(L("Total unduh", "Total download"), humanBytes(vpn.series.totalDown))
                row(L("Total unggah", "Total upload"), humanBytes(vpn.series.totalUp))
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 6)
            .glass(RoundedRectangle(cornerRadius: Theme.panelRadius))
            .padding(.top, 12)

            Button {
                settings.logRevealRequests += 1
                openSettings()
            } label: {
                Text(L("Log aplikasi", "App log")).font(.callout.weight(.semibold)).frame(maxWidth: .infinity).frame(height: 40)
                    .glass(Capsule()).contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .padding(.top, 12)
        }
        .padding(16)
        .frame(width: 360)
        .foregroundStyle(Theme.ink)
        .tint(Theme.accentStrong)
        .themedBackground(glow: glow, moving: vpn.phase == .connected)
        .overlay {
            if updater.state == .installing {
                InstallingOverlay(version: updater.lastRelease?.version ?? "")
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.35), value: updater.state == .installing)
        .animation(.spring(response: 0.45, dampingFraction: 0.85), value: updater.available)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.3), value: vpn.phase)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.25), value: settings.theme)
        .preferredColorScheme(settings.theme.colorScheme)
        .immediateProfileColors()
        .onExitCommand { NSApp.keyWindow?.close() }
    }

    private var profilePicker: some View {
        Menu {
            ForEach(profiles.profiles) { p in
                Button { vpn.switchProfile(p.id) } label: {
                    HStack {
                        Text(p.displayName)
                        if p.id == profiles.activeID { Image(systemName: "checkmark") }
                    }
                }
            }
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "person.crop.rectangle.stack.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.accentStrong)
                    .frame(width: 22)
                VStack(alignment: .leading, spacing: 1) {
                    Text(profiles.active.displayName).font(.callout.weight(.semibold)).foregroundStyle(Theme.ink)
                    Text(profiles.active.host.isEmpty
                         ? L("Belum diatur", "Not set")
                         : (profiles.active.name.isEmpty ? profiles.active.host : "\(profiles.active.username)@\(profiles.active.host):\(profiles.active.port)"))
                        .font(.caption).foregroundStyle(Theme.inkMuted)
                }
                .lineLimit(1)
                Spacer()
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Theme.accentStrong)
            }
            .padding(.horizontal, 12)
            .frame(height: 44)
            .glass(RoundedRectangle(cornerRadius: Theme.panelRadius))
            .contentShape(RoundedRectangle(cornerRadius: Theme.panelRadius))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(L("Profil VPN", "VPN profile"))
    }

    private func openSettings() {
        openWindow(id: "main")
        NSApp.activate(ignoringOtherApps: true)
    }

    @ViewBuilder private var detail: some View {
        switch vpn.phase {
        case .connected:
            TimelineView(.periodic(from: .now, by: 1)) { context in
                let seconds = Int(context.date.timeIntervalSince(vpn.connectedAt ?? context.date))
                Text(formatClock(seconds)).font(.title2.monospacedDigit()).foregroundStyle(Theme.inkMuted)
                    .accessibilityLabel(L("Durasi \(formatClock(seconds))", "Duration \(formatClock(seconds))"))
            }
        case .disconnected:
            Text(settings.missing.isEmpty
                 ? L("Sakelar menyambungkan ke \(settings.host).", "The switch connects to \(settings.host).")
                 : L("Lengkapi Pengaturan dulu. Masih kurang: \(settings.missing.joined(separator: ", ")).", "Finish Settings first. Still missing: \(settings.missing.joined(separator: ", "))."))
                .font(.callout).foregroundStyle(Theme.inkMuted)
        case .authFailed:
            Text(L("Server menolak login \(maxAuthFailures) kali. Periksa nama pengguna, kata sandi, dan seed TOTP di Pengaturan.", "The server rejected the login \(maxAuthFailures) times. Check username, password, and TOTP seed in Settings."))
                .font(.callout).foregroundStyle(Theme.danger)
        case .failed(let message):
            Text(message).font(.callout).foregroundStyle(Theme.danger).textSelection(.enabled)
        default:
            Text(vpn.lastEvent ?? L("Menyiapkan", "Preparing")).font(.callout).foregroundStyle(Theme.inkMuted)
        }
    }

    private var traffic: some View {
        let last = vpn.phase == .connected ? vpn.series.samples.last : nil
        return VStack(spacing: 12) {
            HStack(spacing: 10) {
                rate(L("Unduh", "Download"), last?.down, tint: Theme.downloadTrace, up: false)
                rate(L("Unggah", "Upload"), last?.up, tint: Theme.uploadTrace, up: true)
            }
            .padding(.horizontal, 14)
            if vpn.series.samples.isEmpty {
                VStack(spacing: 12) {
                    Rectangle().fill(Theme.hairline).frame(height: 1)
                    Text(vpn.phase == .connected ? L("Menunggu data lalu lintas pertama.", "Waiting for the first traffic data.") : L("Grafik lalu lintas terisi setelah VPN tersambung.", "The traffic chart fills in once the VPN is connected."))
                        .font(.caption).foregroundStyle(Theme.inkMuted)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .frame(height: 96)
                .padding(.horizontal, 20)
            } else {
                TrafficChart(samples: vpn.series.samples, sweeping: vpn.phase == .connected || vpn.phase == .reconnecting)
            }
        }
    }

    private func rate(_ name: String, _ value: Double?, tint: Color, up: Bool) -> some View {
        let parts = humanRate(value ?? 0).split(separator: " ")
        return HStack(spacing: 10) {
            ZStack {
                Circle().fill(tint.opacity(0.2))
                arrow(up: up)
                    .stroke(tint, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                    .frame(width: 15, height: 15)
            }
            .frame(width: 34, height: 34)
            VStack(alignment: .leading, spacing: 1) {
                Text(name).font(.caption).foregroundStyle(Theme.inkMuted)
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(String(parts[0])).font(.title3.weight(.semibold).monospacedDigit())
                    Text(String(parts[1])).font(.caption).foregroundStyle(Theme.inkMuted)
                }
                .opacity(value == nil ? 0.45 : 1)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.ink.opacity(0.06), in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Theme.ink.opacity(0.08), lineWidth: 1))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name) \(value.map(humanRate) ?? L("belum ada data", "no data yet"))")
    }

    /// Vertical line with two wings at the tip, same glyph as the Android rate tiles.
    private func arrow(up: Bool) -> Path {
        Path { path in
            let centerX = 7.5
            let tipY = up ? 1.0 : 14.0
            let tailY = up ? 14.0 : 1.0
            let wingY = up ? tipY + 5.1 : tipY - 5.1
            path.move(to: CGPoint(x: centerX, y: tailY))
            path.addLine(to: CGPoint(x: centerX, y: tipY))
            path.move(to: CGPoint(x: centerX - 5.1, y: wingY))
            path.addLine(to: CGPoint(x: centerX, y: tipY))
            path.addLine(to: CGPoint(x: centerX + 5.1, y: wingY))
        }
    }

    private func row(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label).foregroundStyle(Theme.inkMuted)
            Spacer()
            Text(value).fontWeight(.medium).monospacedDigit().textSelection(.enabled)
        }
        .font(.callout)
        .padding(.vertical, 7)
    }
}
