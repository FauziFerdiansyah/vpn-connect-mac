import AppKit
import SwiftUI

/// The shared popup look: a soft rounded card, a small badge top left, a round close button top right, a left-aligned
/// title and description, optional content, and a wide white button with an arrow.
struct PopupCard<Content: View>: View {
    var badge: String?
    var badgeIcon: String?
    let title: String
    var subtitle: String?
    var close: (() -> Void)?
    var primary: PopupAction?
    /// In a sheet, macOS draws the window shape; the card only fills it (see `popupSheet()`).
    var inSheet = false
    @ViewBuilder var content: () -> Content
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top) {
                if let badge {
                    HStack(spacing: 5) {
                        if let badgeIcon { Image(systemName: badgeIcon).font(.system(size: 11, weight: .semibold)) }
                        Text(badge).font(.system(size: 13, weight: .medium))
                    }
                    .padding(.horizontal, 11)
                    .padding(.vertical, 5)
                    .foregroundStyle(scheme == .dark ? Color(red: 1, green: 0.85, blue: 0.55) : Color(red: 0.42, green: 0.22, blue: 0.02))
                    .background(Capsule().fill(scheme == .dark ? Theme.accent.opacity(0.22) : Color(red: 1, green: 0.88, blue: 0.62)))
                }
                Spacer(minLength: 12)
                if let close {
                    Button(action: close) {
                        Image(systemName: "xmark")
                            .font(.system(size: 13, weight: .semibold))
                            .frame(width: 36, height: 36)
                            .background(Circle().fill(scheme == .dark ? Color.white.opacity(0.12) : Color.white))
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(Theme.ink.opacity(0.75))
                    .keyboardShortcut(.cancelAction)
                    .accessibilityLabel(L("Tutup", "Close"))
                }
            }
            .frame(minHeight: 36)
            Text(title)
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(Theme.ink)
                .padding(.top, 14)
            if let subtitle {
                Text(subtitle)
                    .font(.system(size: 14.5))
                    .foregroundStyle(Theme.inkMuted)
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 8)
            }
            content()
                .padding(.top, 16)
            if let primary {
                Button(action: primary.action) {
                    HStack(spacing: 10) {
                        if primary.busy { Spinner(size: 16) }
                        Text(primary.title)
                        if !primary.busy, let icon = primary.icon { Image(systemName: icon).font(.system(size: 15, weight: .semibold)) }
                    }
                }
                .buttonStyle(PopupButtonStyle())
                .keyboardShortcut(.defaultAction)
                .disabled(!primary.enabled)
                .padding(.top, 18)
            }
        }
        .padding(22)
        .frame(width: 340, alignment: .leading)
        .modifier(CardChrome(enabled: !inSheet))
    }
}

extension PopupCard where Content == EmptyView {
    init(badge: String? = nil, badgeIcon: String? = nil, title: String, subtitle: String? = nil, close: (() -> Void)? = nil, primary: PopupAction? = nil) {
        self.init(badge: badge, badgeIcon: badgeIcon, title: title, subtitle: subtitle, close: close, primary: primary) { EmptyView() }
    }
}

/// The card's own rounded shape, border, and shadow; skipped inside a sheet, whose window already has a shape.
private struct CardChrome: ViewModifier {
    let enabled: Bool
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        if enabled {
            content
                .background(PopupBackground())
                .clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 30, style: .continuous).strokeBorder(Color.white.opacity(scheme == .dark ? 0.10 : 0.7), lineWidth: 1))
                .shadow(color: .black.opacity(scheme == .dark ? 0.45 : 0.16), radius: 24, y: 10)
        } else {
            content
        }
    }
}

extension View {
    /// Shows a `PopupCard(inSheet: true)` as a sheet: the card's warm wash fills the sheet window edge to edge.
    func popupSheet() -> some View {
        presentationBackground { PopupBackground() }
    }
}

struct PopupAction {
    let title: String
    var icon: String? = "arrow.right"
    var enabled = true
    var busy = false
    let action: () -> Void
}

/// Soft warm wash behind the card: cream to pale yellow in light mode, deep brown in dark mode.
struct PopupBackground: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        ZStack {
            LinearGradient(colors: scheme == .dark
                           ? [Color(red: 0.24, green: 0.16, blue: 0.10), Color(red: 0.15, green: 0.10, blue: 0.07)]
                           : [Color(red: 0.99, green: 0.97, blue: 0.94), Color(red: 0.97, green: 0.94, blue: 0.88)],
                           startPoint: .topTrailing, endPoint: .bottomLeading)
            RadialGradient(colors: [Theme.accentEnd.opacity(scheme == .dark ? 0.22 : 0.30), .clear], center: .bottomLeading, startRadius: 0, endRadius: 260)
            RadialGradient(colors: [Theme.accent.opacity(scheme == .dark ? 0.16 : 0.12), .clear], center: .topTrailing, startRadius: 0, endRadius: 220)
        }
    }
}

/// Wide white pill with dark text, like the reference design; a soft glass pill in dark mode.
struct PopupButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    @Environment(\.colorScheme) private var scheme

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 16, weight: .medium))
            .foregroundStyle(scheme == .dark ? Color.white : Color(red: 0.12, green: 0.08, blue: 0.04))
            .frame(maxWidth: .infinity)
            .frame(height: 50)
            .background(Capsule().fill(scheme == .dark ? Color.white.opacity(configuration.isPressed ? 0.20 : 0.14) : Color.white.opacity(configuration.isPressed ? 0.8 : 1)))
            .shadow(color: .black.opacity(scheme == .dark ? 0 : 0.06), radius: 6, y: 2)
            .opacity(enabled ? 1 : 0.5)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

/// Borderless floating window for popups shown outside the settings window (after an update, for example).
final class PopupPanel: NSPanel {
    override var canBecomeKey: Bool { true }

    static func make<V: View>(_ view: V) -> PopupPanel {
        let host = NSHostingView(rootView: view.padding(30))
        host.layoutSubtreeIfNeeded()
        let panel = PopupPanel(contentRect: NSRect(origin: .zero, size: host.fittingSize), styleMask: [.borderless], backing: .buffered, defer: false)
        panel.contentView = host
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.isMovableByWindowBackground = true
        panel.level = .floating
        panel.isReleasedWhenClosed = false
        panel.appearance = SettingsStore.shared.theme.appearance
        panel.center()
        return panel
    }
}
