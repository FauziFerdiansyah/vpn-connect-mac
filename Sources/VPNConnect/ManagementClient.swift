import Foundation
import Network

/// Line-based client for OpenVPN's management interface over a unix socket. Callbacks arrive on the main queue.
final class ManagementClient {
    var onReady: (() -> Void)?
    var onLine: ((String) -> Void)?
    var onClosed: (() -> Void)?

    private let queue = DispatchQueue(label: "vpnconnect.management")
    private var conn: NWConnection?
    private var buffer = Data()
    private var ready = false
    private var closed = false

    func connect(path: String, deadline: Date) {
        queue.async { self.attempt(path, deadline) }
    }

    func send(_ line: String) {
        queue.async { self.conn?.send(content: Data((line + "\n").utf8), completion: .contentProcessed { _ in }) }
    }

    func close() {
        queue.async {
            self.closed = true
            self.conn?.cancel()
            self.conn = nil
        }
    }

    private func attempt(_ path: String, _ deadline: Date) {
        guard !closed else { return }
        let c = NWConnection(to: .unix(path: path), using: .tcp)
        conn = c
        c.stateUpdateHandler = { [weak self] state in
            guard let self, self.conn === c else { return }
            switch state {
            case .ready:
                self.ready = true
                DispatchQueue.main.async { self.onReady?() }
                self.receive(c)
            case .failed, .waiting:
                c.cancel()
                self.conn = nil
                // OpenVPN needs a moment to create the socket, so early failures are retried.
                if !self.ready, Date() < deadline {
                    self.queue.asyncAfter(deadline: .now() + 0.25) { self.attempt(path, deadline) }
                } else {
                    self.finish()
                }
            default: break
            }
        }
        c.start(queue: queue)
    }

    private func receive(_ c: NWConnection) {
        c.receive(minimumIncompleteLength: 1, maximumLength: 65536) { [weak self] data, _, isComplete, error in
            guard let self else { return }
            if let data, !data.isEmpty {
                self.buffer.append(data)
                while let nl = self.buffer.firstIndex(of: 0x0A) {
                    var line = String(decoding: self.buffer[self.buffer.startIndex..<nl], as: UTF8.self)
                    self.buffer.removeSubrange(self.buffer.startIndex...nl)
                    if line.hasSuffix("\r") { line.removeLast() }
                    DispatchQueue.main.async { self.onLine?(line) }
                }
            }
            if isComplete || error != nil { self.finish() } else { self.receive(c) }
        }
    }

    private func finish() {
        guard !closed else { return }
        closed = true
        conn?.cancel()
        conn = nil
        DispatchQueue.main.async { self.onClosed?() }
    }
}
