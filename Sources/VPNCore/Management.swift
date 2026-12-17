import Foundation

public enum ManagementEvent: Equatable {
    case hold
    case passwordNeeded(kind: String)
    case passwordFailed(kind: String)
    case state(name: String, detail: String, localIP: String?)
    case byteCount(rx: UInt64, tx: UInt64)
    case fatal(String)
    case other
}

public func parseManagementLine(_ line: String) -> ManagementEvent {
    func body(_ prefix: String) -> String? {
        line.hasPrefix(prefix) ? String(line.dropFirst(prefix.count)) : nil
    }
    if line.hasPrefix(">HOLD:") { return .hold }
    if let rest = body(">PASSWORD:") {
        let kind = rest.split(separator: "'", omittingEmptySubsequences: false).dropFirst().first.map(String.init) ?? ""
        if rest.hasPrefix("Need ") { return .passwordNeeded(kind: kind) }
        if rest.hasPrefix("Verification Failed") { return .passwordFailed(kind: kind) }
        return .other
    }
    if let rest = body(">STATE:") {
        let f = rest.split(separator: ",", omittingEmptySubsequences: false).map(String.init)
        guard f.count >= 2 else { return .other }
        let ip = f.count > 3 && !f[3].isEmpty ? f[3] : nil
        return .state(name: f[1], detail: f.count > 2 ? f[2] : "", localIP: ip)
    }
    if let rest = body(">BYTECOUNT:") {
        let f = rest.split(separator: ",")
        guard f.count == 2, let rx = UInt64(f[0]), let tx = UInt64(f[1]) else { return .other }
        return .byteCount(rx: rx, tx: tx)
    }
    if let rest = body(">FATAL:") { return .fatal(rest) }
    return .other
}

/// Quote an argument for the management interface, which treats backslash and double quote as special.
public func managementQuote(_ value: String) -> String {
    "\"" + value.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"") + "\""
}

public enum VPNPhase: Equatable {
    case disconnected, preparing, connecting, connected, reconnecting, disconnecting, authFailed
    case failed(String)

    public var isActive: Bool {
        switch self {
        case .preparing, .connecting, .connected, .reconnecting, .disconnecting: return true
        default: return false
        }
    }

    public init?(openVPNState name: String) {
        switch name {
        case "CONNECTED": self = .connected
        case "RECONNECTING": self = .reconnecting
        case "CONNECTING", "WAIT", "AUTH", "GET_CONFIG", "ASSIGN_IP", "ADD_ROUTES", "RESOLVE", "TCP_CONNECT": self = .connecting
        default: return nil
        }
    }
}

public let reconnectBackoffSeconds: [Int] = [0, 2, 5, 10, 20, 30, 60]
public let maxAuthFailures = 3

public func backoffDelay(failures: Int) -> Int {
    reconnectBackoffSeconds[min(max(failures, 0), reconnectBackoffSeconds.count - 1)]
}

/// `dnsScript` replaces OpenVPN's default DNS hook. OpenVPN runs it as a single word, so the path must not contain spaces.
public func openVPNArguments(profile: String, socket: String, user: String, host: String, port: String, proto: String, tag: String, dnsScript: String? = nil) -> [String] {
    let dns = dnsScript.map { ["--script-security", "2", "--dns-updown", $0] } ?? []
    return [
        // Relative paths inside the profile (ca ca.crt, tls-auth ta.key) resolve against the profile's folder.
        "--cd", (profile as NSString).deletingLastPathComponent,
        "--config", profile,
        "--management", socket, "unix",
        "--management-client-user", user,
        "--management-query-passwords",
        "--management-hold",
        "--auth-retry", "interact",
        "--proto", proto,
        "--remote", host, port, proto,
        "--ping", "5",
        "--ping-restart", "15",
        "--resolv-retry", "infinite",
        "--persist-key",
        "--persist-tun",
        "--setenv", tag, "1",
        "--verb", "3",
    ] + dns
}

/// `--dns-updown` arrived in OpenVPN 2.7; older builds refuse to start when they are given it.
public func openVPNSupportsDNSUpdown(versionOutput: String) -> Bool {
    let words = versionOutput.split(whereSeparator: \.isWhitespace)
    guard let i = words.firstIndex(of: "OpenVPN"), i + 1 < words.count else { return false }
    return !isNewerVersion("2.7", than: String(words[i + 1]))
}

public func locateOpenVPN(override: String = "") -> String? {
    let candidates = [override, "/opt/homebrew/sbin/openvpn", "/opt/homebrew/bin/openvpn", "/usr/local/sbin/openvpn",
                      "/usr/local/bin/openvpn", "/usr/sbin/openvpn", "/usr/bin/openvpn"]
    return candidates.first { !$0.isEmpty && FileManager.default.isExecutableFile(atPath: $0) }
}

/// Console lines start with "2026-11-29 14:00:00 "; the log view shows its own clock.
public func stripOpenVPNTimestamp(_ line: String) -> String {
    let chars = Array(line)
    guard chars.count > 20, chars[4] == "-", chars[7] == "-", chars[10] == " ", chars[13] == ":", chars[16] == ":", chars[19] == " " else { return line }
    return String(chars[20...])
}
