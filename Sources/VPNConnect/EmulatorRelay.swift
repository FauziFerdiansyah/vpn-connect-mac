import Foundation
import Network

/// A tiny HTTP CONNECT proxy that lets an emulator or VM borrow this Mac's network (and therefore the VPN).
/// Emulators on a virtual switch or a bridged adapter bypass the host routing table, so a TUN VPN cannot see
/// their traffic; pointing the emulator at this proxy makes its connections leave through the host instead.
/// Bound to every interface while enabled, so both NAT-style emulators (via the host alias) and bridged ones
/// (via this Mac's LAN address) can reach it.
@MainActor
final class EmulatorRelay: ObservableObject {
    static let shared = EmulatorRelay()
    static let port: UInt16 = 8866

    @Published private(set) var running = false
    @Published private(set) var error: String?

    private var listener: NWListener?
    private var connections: [ObjectIdentifier: NWConnection] = [:]

    @Published var enabled: Bool {
        didSet {
            UserDefaults.standard.set(enabled, forKey: "emulatorRelay")
            enabled ? start() : stop()
        }
    }

    private init() {
        enabled = UserDefaults.standard.bool(forKey: "emulatorRelay")
        if enabled { start() }
    }

    func start() {
        guard listener == nil else { return }
        do {
            let params = NWParameters.tcp   // no requiredInterfaceType: accept on every interface, LAN and loopback
            let listener = try NWListener(using: params, on: NWEndpoint.Port(rawValue: Self.port)!)
            listener.newConnectionHandler = { conn in Task { @MainActor in self.serve(conn) } }
            listener.stateUpdateHandler = { state in
                Task { @MainActor in
                    switch state {
                    case .ready: self.running = true; self.error = nil
                    case .failed(let e): self.running = false; self.error = e.localizedDescription
                    default: break
                    }
                }
            }
            listener.start(queue: .global(qos: .userInitiated))
            self.listener = listener
        } catch {
            self.error = error.localizedDescription
        }
    }

    func stop() {
        listener?.cancel(); listener = nil
        connections.values.forEach { $0.cancel() }
        connections.removeAll()
        running = false
    }

    /// Accepts one proxy client: read the request head, open the target, then pump bytes both ways.
    private func serve(_ inbound: NWConnection) {
        let id = ObjectIdentifier(inbound)
        connections[id] = inbound
        let drop = { [weak self] in
            inbound.cancel()
            Task { @MainActor in self?.connections.removeValue(forKey: id) }
        }
        inbound.stateUpdateHandler = { state in if case .failed = state { drop() } }
        inbound.start(queue: .global(qos: .userInitiated))
        readHead(inbound, into: Data(), drop: drop)
    }

    private nonisolated func readHead(_ conn: NWConnection, into buffer: Data, drop: @escaping () -> Void) {
        if buffer.count > 16384 { drop(); return }
        conn.receive(minimumIncompleteLength: 1, maximumLength: 8192) { [weak self] data, _, isComplete, recvError in
            guard let self else { drop(); return }
            var buffer = buffer
            if let data { buffer.append(data) }
            if let range = buffer.range(of: Data("\r\n\r\n".utf8)) {
                self.dial(conn, head: buffer.subdata(in: 0..<range.lowerBound), rest: buffer.subdata(in: range.upperBound..<buffer.count), drop: drop)
                return
            }
            if recvError != nil || isComplete { drop(); return }
            self.readHead(conn, into: buffer, drop: drop)
        }
    }

    /// Two request shapes: `CONNECT host:port` for TLS, or an absolute-URI request like `GET http://h/p` for plain HTTP.
    private nonisolated func dial(_ client: NWConnection, head: Data, rest: Data, drop: @escaping () -> Void) {
        guard let text = String(data: head, encoding: .utf8),
              let requestLine = text.components(separatedBy: "\r\n").first else { drop(); return }
        let parts = requestLine.split(separator: " ")
        var target: NWEndpoint?
        var forward: Data?   // what to send upstream right after connecting
        if parts.count >= 2, parts[0].uppercased() == "CONNECT" {
            target = Self.hostPort(String(parts[1]), defaultPort: 443)
            forward = nil
        } else if parts.count >= 3, parts[1].lowercased().hasPrefix("http://") {
            var path = "/"   // rewrite "GET http://h:8080/x" into "GET /x" for the origin server
            var authority = String(parts[1].dropFirst("http://".count))
            if let slash = authority.firstIndex(of: "/") { path = String(authority[slash...]); authority = String(authority[..<slash]) }
            target = Self.hostPort(authority, defaultPort: 80)
            var lines = text.components(separatedBy: "\r\n")
            lines[0] = "\(parts[0]) \(path) \(parts[2])"
            forward = Data(lines.joined(separator: "\r\n").utf8) + Data("\r\n".utf8) + rest
        }
        guard let target else { drop(); return }

        let upstream = NWConnection(to: target, using: .tcp)
        upstream.stateUpdateHandler = { state in
            switch state {
            case .ready:
                if forward == nil {
                    client.send(content: Data("HTTP/1.1 200 Connection Established\r\n\r\n".utf8), completion: .contentProcessed { _ in
                        pump(client, to: upstream); pump(upstream, to: client)
                    })
                    if !rest.isEmpty { upstream.send(content: rest, completion: .idempotent) }
                } else {
                    upstream.send(content: forward, completion: .contentProcessed { _ in })
                    pump(client, to: upstream); pump(upstream, to: client)
                }
            case .failed, .cancelled: drop()
            default: break
            }
        }
        upstream.start(queue: .global(qos: .userInitiated))
    }

    private nonisolated static func hostPort(_ authority: String, defaultPort: UInt16) -> NWEndpoint? {
        let trimmed = authority.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return nil }
        var host = trimmed, port = defaultPort
        if trimmed.hasPrefix("["), let end = trimmed.firstIndex(of: "]") {   // [v6]:port
            host = String(trimmed[trimmed.index(after: trimmed.startIndex)..<end])
            let tail = trimmed[trimmed.index(after: end)...]
            if tail.hasPrefix(":"), let p = UInt16(tail.dropFirst()) { port = p }
        } else if let colon = trimmed.lastIndex(of: ":"), let p = UInt16(trimmed[trimmed.index(after: colon)...]) {
            host = String(trimmed[..<colon]); port = p
        }
        guard let p = NWEndpoint.Port(rawValue: port) else { return nil }
        return .hostPort(host: NWEndpoint.Host(host), port: p)
    }

    /// IPv4 addresses an emulator on this network can reach: LAN and host-only interfaces, no loopback/link-local/tunnel.
    static func localAddresses() -> [String] {
        var out: [String] = []
        var ifaddr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddr) == 0, let first = ifaddr else { return out }
        defer { freeifaddrs(ifaddr) }
        for ptr in sequence(first: first, next: { $0.pointee.ifa_next }) {
            let i = ptr.pointee
            guard let sa = i.ifa_addr, sa.pointee.sa_family == UInt8(AF_INET), let name = String(validatingUTF8: i.ifa_name) else { continue }
            if name.hasPrefix("lo") || name.hasPrefix("utun") || name.hasPrefix("ipsec") || name.hasPrefix("ppp") { continue }
            var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            guard getnameinfo(sa, socklen_t(sa.pointee.sa_len), &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST) == 0 else { continue }
            let addr = String(cString: host)
            if !addr.hasPrefix("169.254.") { out.append(addr) }
        }
        return out
    }
}

/// Copies bytes from `from` to `to` until either side fails; both directions then share one lifetime.
private func pump(_ from: NWConnection, to: NWConnection) {
    from.receive(minimumIncompleteLength: 1, maximumLength: 65536) { data, _, isComplete, error in
        if let data, !data.isEmpty, error == nil {
            to.send(content: data, isComplete: isComplete, completion: .contentProcessed { _ in
                if isComplete { to.cancel() }
            })
            if !isComplete { pump(from, to: to) }
        } else {
            from.cancel(); to.cancel()
        }
    }
}
