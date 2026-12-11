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
