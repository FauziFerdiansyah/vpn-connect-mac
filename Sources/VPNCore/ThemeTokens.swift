import Foundation

/// Solid colors shared with the Android app's glass palette. `background` and `surface` are the top and
/// bottom of the backdrop gradient, so text is checked against both ends.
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

    public static let light = ThemeTokens(
        background: 0xFFF7E8, surface: 0xFFE6B8, ink: 0x2A1602, inkMuted: 0x5C4426,
        accent: 0xFF7A00, accentEnd: 0xFFC400, accentStrong: 0xD9480F, onAccent: 0x2A1602,
        trackOff: 0x8A8076, knob: 0xFFFFFF, danger: 0xB32222)
    public static let dark = ThemeTokens(
        background: 0x1A0F05, surface: 0x0B0704, ink: 0xFFF4E3, inkMuted: 0xC9BBA6,
        accent: 0xFF7A00, accentEnd: 0xFFC400, accentStrong: 0xFF9A3D, onAccent: 0x2A1602,
        trackOff: 0x8A8076, knob: 0xFFFFFF, danger: 0xFF8787)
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
