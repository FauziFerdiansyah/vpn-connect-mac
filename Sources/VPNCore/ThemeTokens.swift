import Foundation

/// The accent palette a profile uses. `orange` is the original brand theme; profiles that pick no accent
/// (empty string in `VPNProfile.accent`) fall back to it.
public enum AccentID: String, CaseIterable, Codable {
    case orange, blue, purple, red, yellow, green, gray

    public func downloadTrace(dark: Bool) -> UInt32 {
        switch self {
        case .orange: return dark ? 0xFF9A3D : 0xAC4600
        case .blue:   return dark ? 0x45B9FF : 0x005FBB
        case .purple: return dark ? 0xCE83FF : 0x7728C6
        case .red:    return dark ? 0xFF7165 : 0xBD2632
        case .yellow: return dark ? 0xFFDB25 : 0x896400
        case .green:  return dark ? 0x39EE81 : 0x00713D
        case .gray:   return dark ? 0xF0F0F0 : 0x343434
        }
    }
}

/// Solid colors shared with the Android app's glass palette. `background` and `surface` are the top and
/// bottom of the backdrop gradient, so text is checked against both ends. `blobs` are the ARGB backdrop
/// glow colors, derived from the accent.
public struct ThemeTokens {
    public let background: UInt32
    public let surface: UInt32
    public let ink: UInt32
    public let inkMuted: UInt32
    public let accent: UInt32
    public let accentEnd: UInt32
    /// Download bars and the lit power glyph: orange dark enough to read on the pale backdrop.
    public let accentStrong: UInt32
    public let onAccent: UInt32
    public let trackOff: UInt32
    public let knob: UInt32
    public let danger: UInt32
    public let blobs: [UInt32]

    public init(background: UInt32, surface: UInt32, ink: UInt32, inkMuted: UInt32, accent: UInt32,
                accentEnd: UInt32, accentStrong: UInt32, onAccent: UInt32, trackOff: UInt32, knob: UInt32,
                danger: UInt32, blobs: [UInt32]) {
        self.background = background; self.surface = surface; self.ink = ink; self.inkMuted = inkMuted
        self.accent = accent; self.accentEnd = accentEnd; self.accentStrong = accentStrong
        self.onAccent = onAccent; self.trackOff = trackOff; self.knob = knob; self.danger = danger
        self.blobs = blobs
    }

    /// The brand default, identical to the original fixed theme.
    public static let light = ThemeTokens(
        background: 0xFFF7E8, surface: 0xFFE6B8, ink: 0x2A1602, inkMuted: 0x5C4426,
        accent: 0xFF7A00, accentEnd: 0xFFC400, accentStrong: 0xD9480F, onAccent: 0x2A1602,
        trackOff: 0x8A8076, knob: 0xFFFFFF, danger: 0xB32222,
        blobs: [0xB3FF_8A1F, 0xCCFF_D23F, 0x80FF_B36B])
    public static let dark = ThemeTokens(
        background: 0x1A0F05, surface: 0x0B0704, ink: 0xFFF4E3, inkMuted: 0xC9BBA6,
        accent: 0xFF7A00, accentEnd: 0xFFC400, accentStrong: 0xFF9A3D, onAccent: 0x2A1602,
        trackOff: 0x8A8076, knob: 0xFFFFFF, danger: 0xFF8787,
        blobs: [0x73FF_7A00, 0x40FF_B300, 0x59C2_410C])

    /// Full palette for one accent. Neutral text, track, and knob stay constant per mode; the backdrop and
    /// accents take the accent's hue. `accentStrong` is chosen to keep 3:1 contrast on the backdrop and
    /// `onAccent` 4.5:1 on both accent ends, per the WCAG test.
    public static func tokens(_ id: AccentID, dark: Bool) -> ThemeTokens {
        switch (id, dark) {
        case (.orange, false): return Self.light
        case (.orange, true): return Self.dark
        case (.blue, false): return ThemeTokens(
            background: 0xEAF3FF, surface: 0xC9DEFF, ink: 0x0E1F3D, inkMuted: 0x3D537A,
            accent: 0x1F6FEB, accentEnd: 0x2A6FDE, accentStrong: 0x0B4DA8, onAccent: 0xFFFFFF,
            trackOff: 0x5F5F66, knob: 0xFFFFFF, danger: 0xB32222,
            blobs: [0xB33D_86FF, 0xCC58_A6FF, 0x801F_6FEB])
        case (.blue, true): return ThemeTokens(
            background: 0x0A1220, surface: 0x060B14, ink: 0xE6F0FF, inkMuted: 0x9FB4D6,
            accent: 0x388BFD, accentEnd: 0x58A6FF, accentStrong: 0x79B8FF, onAccent: 0x08111F,
            trackOff: 0x7C8797, knob: 0xFFFFFF, danger: 0xFF8787,
            blobs: [0x731F_6FEB, 0x4058_A6FF, 0x5912_3A77])
        case (.purple, false): return ThemeTokens(
            background: 0xF4EDFF, surface: 0xE2D2FF, ink: 0x241238, inkMuted: 0x5A4478,
            accent: 0x7C3AED, accentEnd: 0x9333EA, accentStrong: 0x6D28D9, onAccent: 0xFFFFFF,
            trackOff: 0x5F5F66, knob: 0xFFFFFF, danger: 0xB32222,
            blobs: [0xB3A0_78FF, 0xCCC0_84FC, 0x808B_5CF6])
        case (.purple, true): return ThemeTokens(
            background: 0x120A1E, surface: 0x0B0614, ink: 0xF1E8FF, inkMuted: 0xB7A6D6,
            accent: 0xA78BFA, accentEnd: 0xC4B5FD, accentStrong: 0xC4B5FD, onAccent: 0x14092B,
            trackOff: 0x8A8099, knob: 0xFFFFFF, danger: 0xFF8787,
            blobs: [0x738B_5CF6, 0x40A7_8BFA, 0x5941_2096])
        case (.red, false): return ThemeTokens(
            background: 0xFFF0EC, surface: 0xFFD7CC, ink: 0x3D140C, inkMuted: 0x7A4636,
            accent: 0xD32F2F, accentEnd: 0xC94028, accentStrong: 0xC62828, onAccent: 0xFFFFFF,
            trackOff: 0x5F5F66, knob: 0xFFFFFF, danger: 0xB32222,
            blobs: [0xB3FF_8A65, 0xCCFF_9E7A, 0x80E5_484D])
        case (.red, true): return ThemeTokens(
            background: 0x1C0B08, surface: 0x120604, ink: 0xFFE9E4, inkMuted: 0xD6AFA4,
            accent: 0xFF6B62, accentEnd: 0xFF9E7A, accentStrong: 0xFF8A80, onAccent: 0x2B0A06,
            trackOff: 0x9C857C, knob: 0xFFFFFF, danger: 0xFF8787,
            blobs: [0x73E5_484D, 0x40FF_8A65, 0x5970_1F1B])
        case (.yellow, false): return ThemeTokens(
            background: 0xFFF8DF, surface: 0xFFEEB0, ink: 0x33270A, inkMuted: 0x6B5A2E,
            accent: 0xF5B800, accentEnd: 0xFFD84D, accentStrong: 0x8F6A00, onAccent: 0x2A1F02,
            trackOff: 0x5F5F66, knob: 0xFFFFFF, danger: 0xB32222,
            blobs: [0xB3FF_D84D, 0xCCFF_E896, 0x80F5_B800])
        case (.yellow, true): return ThemeTokens(
            background: 0x191204, surface: 0x100B02, ink: 0xFFF6D9, inkMuted: 0xD6C69B,
            accent: 0xFFD84D, accentEnd: 0xFFE896, accentStrong: 0xFFE896, onAccent: 0x241A03,
            trackOff: 0x99907A, knob: 0xFFFFFF, danger: 0xFF8787,
            blobs: [0x73D9_A000, 0x40FF_D84D, 0x5966_4A00])
        case (.green, false): return ThemeTokens(
            background: 0xEDF7EC, surface: 0xCFE9CC, ink: 0x123016, inkMuted: 0x3F5C43,
            accent: 0x1E7A38, accentEnd: 0x2F7A34, accentStrong: 0x1E7A38, onAccent: 0xFFFFFF,
            trackOff: 0x5F5F66, knob: 0xFFFFFF, danger: 0xB32222,
            blobs: [0xB37B_C96F, 0xCC9D_E896, 0x802F_A44F])
        case (.green, true): return ThemeTokens(
            background: 0x0A170C, surface: 0x060F07, ink: 0xE4F5E5, inkMuted: 0xA9C9AC,
            accent: 0x3FB950, accentEnd: 0x7BC96F, accentStrong: 0x7BD88F, onAccent: 0x06170A,
            trackOff: 0x7E9482, knob: 0xFFFFFF, danger: 0xFF8787,
            blobs: [0x732F_A44F, 0x407B_C96F, 0x5917_4A1C])
        case (.gray, false): return ThemeTokens(
            background: 0xF2F2F4, surface: 0xDCDCE0, ink: 0x1D1D22, inkMuted: 0x5A5A64,
            accent: 0x5F5F66, accentEnd: 0x6E6E78, accentStrong: 0x4C4C52, onAccent: 0xFFFFFF,
            trackOff: 0x5F5F66, knob: 0xFFFFFF, danger: 0xB32222,
            blobs: [0xB3AE_AEB6, 0xCCC9_C9D1, 0x807A_7A85])
        case (.gray, true): return ThemeTokens(
            background: 0x141416, surface: 0x0C0C0E, ink: 0xF2F2F4, inkMuted: 0xA8A8B0,
            accent: 0x8A8A94, accentEnd: 0xB9B9C0, accentStrong: 0xC9C9D1, onAccent: 0x101012,
            trackOff: 0x8E8E93, knob: 0xFFFFFF, danger: 0xFF8787,
            blobs: [0x735A_5A66, 0x408A_8A94, 0x5938_3842])
        }
    }
}

public func relativeLuminance(_ hex: UInt32) -> Double {
    func channel(_ v: UInt32) -> Double {
        let c = Double(v & 0xFF) / 255
        return c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
    }
    return 0.2126 * channel(hex >> 16) + 0.7152 * channel(hex >> 8) + 0.0722 * channel(hex)
}

public func contrastRatio(_ a: UInt32, _ b: UInt32) -> Double {
    let la = relativeLuminance(a), lb = relativeLuminance(b)
    return (max(la, lb) + 0.05) / (min(la, lb) + 0.05)
}
