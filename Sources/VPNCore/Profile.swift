import Foundation

/// One connectable VPN: server endpoint plus its .ovpn file and username. The password and TOTP seed are not
/// stored here; they live in the encrypted secrets store keyed by `id`.
public struct VPNProfile: Identifiable, Codable, Equatable {
    public var id: String
    /// Optional friendly name. Empty means the display falls back to "username@host".
    public var name = ""
    public var host = ""
    public var port = ""
    public var proto = "tcp-client"
    public var profilePath = ""
    public var username = ""
    /// AccentID raw value; empty means the default orange brand theme.
    public var accent: String?
    public var accentID: AccentID { AccentID(rawValue: accent ?? "") ?? .orange }

    public init(id: String = UUID().uuidString) {
        self.id = id
    }

    public var displayName: String {
        if !name.isEmpty { return name }
        if !username.isEmpty, !host.isEmpty { return "\(username)@\(host)" }
        return host.isEmpty ? "VPN" : host
    }
}
