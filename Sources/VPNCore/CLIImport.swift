import Foundation

public struct CLIConfig: Equatable {
    public var totpSeed = ""
    public var username = ""
    public var password = ""
    public var host = ""
    public var port = ""
    public var proto = ""
}

/// Reads the plain `KEY="value"` assignments at the top of auto-connect-vpn.sh.
public func parseCLIScript(_ text: String) -> CLIConfig {
    var cfg = CLIConfig()
    let keys: [String: WritableKeyPath<CLIConfig, String>] = [
        "TOTP_SEED": \.totpSeed, "VPN_USERNAME": \.username, "VPN_PASSWORD": \.password,
        "VPN_REMOTE_HOST": \.host, "VPN_REMOTE_PORT": \.port, "VPN_REMOTE_PROTO": \.proto,
    ]
    for rawLine in text.split(whereSeparator: \.isNewline) {
        var line = rawLine.trimmingCharacters(in: .whitespaces)
        if line.hasPrefix("export ") { line = String(line.dropFirst(7)).trimmingCharacters(in: .whitespaces) }
        guard let eq = line.firstIndex(of: "="), let path = keys[String(line[..<eq])] else { continue }
        var value = String(line[line.index(after: eq)...])
        if let quote = value.first, quote == "\"" || quote == "'" {
            value.removeFirst()
            guard let end = value.firstIndex(of: quote) else { continue }
            value = String(value[..<end])
        } else {
            value = value.split(separator: "#").first.map { $0.trimmingCharacters(in: .whitespaces) } ?? ""
        }
        if cfg[keyPath: path].isEmpty { cfg[keyPath: path] = value }
    }
    return cfg
}

/// Server address, port, and protocol from an .ovpn profile's first `remote`, to fill in Settings when one is picked.
public struct ProfileServer: Equatable {
    public var host = "", port = "", proto = ""
    public init(host: String = "", port: String = "", proto: String = "") {
        self.host = host
        self.port = port
        self.proto = proto
    }
}

public func parseProfileServer(_ profile: String) -> ProfileServer {
    func normalize(_ p: String) -> String {
        let l = p.lowercased()
        return l.hasPrefix("tcp") ? "tcp-client" : l.hasPrefix("udp") ? "udp" : ""
    }
    var info = ProfileServer()
    var defaultPort: String?, defaultProto: String?
    for raw in profile.split(whereSeparator: \.isNewline) {
        let t = raw.trimmingCharacters(in: .whitespaces)
        guard let first = t.first, first != "#", first != ";" else { continue }
        let parts = t.split(whereSeparator: { $0 == " " || $0 == "\t" }).map(String.init)
        switch parts[0].lowercased() {
        case "remote" where info.host.isEmpty && parts.count >= 2:
            info.host = parts[1]
            if parts.count > 2, let p = Int(parts[2]), (1...65535).contains(p) { info.port = parts[2] }
            if parts.count > 3 { info.proto = normalize(parts[3]) }
        case "port", "rport":
            if defaultPort == nil, parts.count > 1, let p = Int(parts[1]), (1...65535).contains(p) { defaultPort = parts[1] }
        case "proto":
            if defaultProto == nil, parts.count > 1 { defaultProto = normalize(parts[1]) }
        default: break
        }
    }
    // OpenVPN's own defaults when the profile does not say.
    if info.port.isEmpty { info.port = defaultPort ?? "1194" }
    if info.proto.isEmpty { info.proto = defaultProto ?? "udp" }
    if info.host.range(of: "^[A-Za-z0-9.\\-:]+$", options: .regularExpression) == nil { info.host = "" }
    return info
}
