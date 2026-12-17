import AppKit
import LocalAuthentication
import VPNCore

struct LogLine: Identifiable {
    let id: Int
    let time: Date
    let text: String
}

/// The app log, kept apart from VPNController so views showing it do not redraw on every traffic sample.
@MainActor
final class LogStore: ObservableObject {
    static let shared = LogStore()
    @Published private(set) var lines: [LogLine] = []
    private var counter = 0

    func append(_ texts: [String]) {
        guard !texts.isEmpty else { return }
        var next = lines
        for text in texts {
            counter += 1
            next.append(LogLine(id: counter, time: Date(), text: text))
        }
        if next.count > 500 { next.removeFirst(next.count - 500) }
        lines = next
    }

    func clear() { lines = [] }
}

@MainActor
final class VPNController: ObservableObject {
    static let shared = VPNController()
    static let instanceTag = "ovpn-vpnconnect-mac"

    @Published private(set) var phase: VPNPhase = .disconnected
    @Published private(set) var series = RateSeries(capacity: 120)
    @Published private(set) var connectedAt: Date?
    @Published private(set) var localIP: String?
    @Published private(set) var lastEvent: String?

    private let settings = SettingsStore.shared
    private var process: Process?
    private var mgmt: ManagementClient?
    private var wantsUp = false
    private var authFailures = 0
    private var restarts = 0
    private var authRejected = false
    private var lastFatal: String?
    private var exitWaiters: [() -> Void] = []
    private var generation = 0

    // Supervisor state, modeled on the CLI: a network change, a wake from sleep, a stalled attempt, or an
    // unexpected exit all end in a full OpenVPN restart, because stale routes survive its internal restart.
    private var haltMessage: String?
    private var pendingRestart: (reason: String, delay: Int)?
    private var failures = 0
    private var everConnected = false
    private var stableSince: Date?
    private var deadline: Date?
    private var netFingerprint = ""
    private var netDown = false
    private var sleptAt: Date?

    private static let connectTimeout: TimeInterval = 45
    private static let softRestartGrace: TimeInterval = 20
    private static let longSleep: TimeInterval = 40

    private init() {
        Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.supervise() }
        }
        let workspace = NSWorkspace.shared.notificationCenter
        workspace.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.sleptAt = Date() }
        }
        workspace.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.didWake() }
        }
    }

    private var supportDir: String { NSHomeDirectory() + "/Library/Application Support/VPNConnect" }
    private var socketPath: String { supportDir + "/mgmt.sock" }

    var hasProcess: Bool { process != nil }

    #if DEBUG
    /// Debug snapshot harness only: shows a fixed session without starting OpenVPN.
    func simulate(phase: VPNPhase, connectedFor: TimeInterval = 0, localIP: String? = nil, samples: [(Double, Double)] = []) {
        self.phase = phase
        connectedAt = phase == .connected ? Date().addingTimeInterval(-connectedFor) : nil
        self.localIP = localIP
        series.reset()
        var rx: UInt64 = 734_003_200, tx: UInt64 = 52_428_800
        let start = Date().addingTimeInterval(-Double(samples.count))
        series.record(rx: rx, tx: tx, at: start)
        for (i, sample) in samples.enumerated() {
            rx += UInt64(sample.0)
            tx += UInt64(sample.1)
            series.record(rx: rx, tx: tx, at: start.addingTimeInterval(Double(i + 1)))
        }
    }
    #endif

    func launch() async {
        await terminateStale()
        let resume = Updater.takeResumeMarker()
        if resume { note(L("Diperbarui ke versi \(Updater.shared.currentVersion), menyambung lagi", "Updated to version \(Updater.shared.currentVersion), reconnecting")) }
        if settings.autoConnect || resume, settings.missing.isEmpty { connect() }
    }

    func toggle() {
        if phase == .disconnecting { return }
        if phase.isActive { disconnect() } else { requestConnect() }
    }

    /// Picks another saved profile. While a session is running, it is taken down first and the new profile
    /// goes through the same manual-connect gate (the connect lock can ask for Touch ID).
    func switchProfile(_ id: String) {
        guard id != settings.profiles.activeID, settings.profiles.profiles.contains(where: { $0.id == id }) else { return }
        settings.profiles.select(id)
        guard phase.isActive else { return }
        disconnect { self.requestConnect() }
    }

    /// A manual connect can ask for Touch ID or the login password first; automatic starts
    /// (app launch, supervisor restarts) skip it so reconnects never stall on a prompt.
    private func requestConnect() {
        guard settings.lockToConnect else { connect(); return }
        LAContext().evaluatePolicy(.deviceOwnerAuthentication, localizedReason: L("Konfirmasi untuk menyambungkan VPN Connect", "Confirm to connect VPN Connect")) { ok, _ in
            Task { @MainActor in
                if ok {
                    self.connect()
                } else {
                    self.note(L("Sambungan dibatalkan: verifikasi tidak lolos", "Connection cancelled: verification failed"))
                }
            }
        }
    }

    func connect() {
        guard !phase.isActive else { return }
        let missing = settings.missing
        guard missing.isEmpty else {
            phase = .failed(L("Pengaturan belum lengkap: " + missing.joined(separator: ", ") + ".", "Settings are incomplete: " + missing.joined(separator: ", ") + "."))
            return
        }
        wantsUp = true
        authFailures = 0
        restarts = 0
        authRejected = false
        lastFatal = nil
        haltMessage = nil
        pendingRestart = nil
        failures = 0
        everConnected = false
        netFingerprint = physicalNetworkFingerprint()
        netDown = false
        series.reset()
        connectedAt = nil
        localIP = nil
        phase = .preparing
        generation += 1
        let gen = generation
        Task { await start(gen) }
    }

    func disconnect(_ done: (() -> Void)? = nil) {
        wantsUp = false
        guard process != nil else {
            if phase.isActive { phase = .disconnected }
            done?()
            return
        }
        phase = .disconnecting
        if let done { exitWaiters.append(done) }
        mgmt?.send("signal SIGTERM")
        let gen = generation
        Task {
            try? await Task.sleep(for: .seconds(8))
            guard gen == generation, process != nil else { return }
            phase = .failed(L("OpenVPN tidak merespons perintah berhenti. Hentikan lewat Terminal: sudo pkill -f \(Self.instanceTag)", "OpenVPN did not respond to the stop command. Stop it from Terminal: sudo pkill -f \(Self.instanceTag)"))
            flushWaiters()
        }
    }

    private func start(_ gen: Int) async {
        await terminateStale()
        guard gen == generation, wantsUp else { return }
        if settings.closeCLI, await CLIBridge.isRunning(scriptPath: settings.cliScriptPath) {
            note(L("CLI vpn-m1 masih berjalan, menutupnya dulu", "The vpn-m1 CLI is running, closing it first"))
            guard await CLIBridge.close(scriptPath: settings.cliScriptPath) else {
                fail(L("CLI vpn-m1 masih berjalan dan tidak bisa ditutup otomatis. Jalankan vpn-m1 --down di Terminal, lalu sambungkan lagi.", "The vpn-m1 CLI is still running and could not be closed automatically. Run vpn-m1 --down in Terminal, then connect again."), gen)
                return
            }
            note(L("CLI vpn-m1 ditutup", "vpn-m1 CLI closed"))
        }
        guard gen == generation, wantsUp else { return }
        guard let bin = settings.openvpnPath else {
            fail(L("openvpn tidak ditemukan. Pasang dengan: brew install openvpn", "openvpn not found. Install with: brew install openvpn"), gen)
            return
        }
        guard socketPath.utf8.count < 100 else {
            fail(L("Path soket manajemen terlalu panjang untuk akun ini (\(socketPath.utf8.count) karakter).", "The management socket path is too long for this account (\(socketPath.utf8.count) characters)."), gen)
            return
        }
        do {
            try FileManager.default.createDirectory(atPath: supportDir, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: supportDir)
        } catch {
            fail(L("Folder data app tidak bisa dibuat: \(error.localizedDescription)", "Could not create the app data folder: \(error.localizedDescription)"), gen)
            return
        }

        await settings.checkOpenVPNVersion()
        let dnsHook = settings.openvpnSupportsDNS ? dnsHookLink() : nil
        if !settings.openvpnSupportsDNS {
            note(L("OpenVPN di bawah 2.7 tidak bisa memasang DNS VPN. Perbarui dengan: brew upgrade openvpn", "OpenVPN older than 2.7 cannot apply the VPN DNS. Update with: brew upgrade openvpn"))
        }
        guard gen == generation, wantsUp else { return }

        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/sudo")
        p.arguments = ["-n", bin] + openVPNArguments(
            profile: settings.profilePath, socket: socketPath, user: NSUserName(),
            host: settings.host.trimmingCharacters(in: .whitespaces), port: settings.port, proto: settings.proto, tag: Self.instanceTag,
            dnsScript: dnsHook)
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = pipe
        p.standardInput = FileHandle.nullDevice
        pipe.fileHandleForReading.readabilityHandler = { handle in
            let data = handle.availableData
            guard !data.isEmpty else { handle.readabilityHandler = nil; return }
            let text = String(decoding: data, as: UTF8.self)
            Task { @MainActor in self.ingestConsole(text, gen) }
        }
        p.terminationHandler = { proc in
            let status = proc.terminationStatus
            Task { @MainActor in self.processExited(status, gen) }
        }
        do { try p.run() } catch {
            fail(L("sudo tidak bisa dijalankan: \(error.localizedDescription)", "Could not run sudo: \(error.localizedDescription)"), gen)
            return
        }
        process = p
        restarts = 0
        phase = .connecting
        deadline = Date().addingTimeInterval(Self.connectTimeout)
        note(L("Memulai OpenVPN ke \(settings.host):\(settings.port)", "Starting OpenVPN to \(settings.host):\(settings.port)"))

        let client = ManagementClient()
        mgmt = client
        client.onReady = { [weak self] in
            guard let self, gen == self.generation else { return }
            client.send("state on")
            client.send("bytecount 1")
            if !self.wantsUp || self.pendingRestart != nil { client.send("signal SIGTERM") }
        }
        client.onLine = { [weak self] line in self?.handle(line, gen) }
        client.onClosed = { [weak self] in
            guard let self, gen == self.generation, self.process != nil, self.mgmt === client else { return }
            self.lastFatal = self.lastFatal ?? L("Sambungan ke soket manajemen OpenVPN terputus.", "Lost the connection to the OpenVPN management socket.")
        }
        client.connect(path: socketPath, deadline: Date().addingTimeInterval(10))
    }

    /// OpenVPN rejects a DNS hook path with spaces, and the app bundle path always has one, so the bundled
    /// hook is reached through a link in the user's private temporary folder. Nil keeps OpenVPN's own hook.
    private func dnsHookLink() -> String? {
        guard let script = Bundle.main.path(forResource: "dns-updown", ofType: "sh") else { return nil }
        let link = NSTemporaryDirectory() + "vpnconnect-dns-updown.sh"
        guard !link.contains(" ") else { return nil }
        try? FileManager.default.removeItem(atPath: link)
        return (try? FileManager.default.createSymbolicLink(atPath: link, withDestinationPath: script)) != nil ? link : nil
    }

    private func handle(_ line: String, _ gen: Int) {
        guard gen == generation, let mgmt else { return }
        switch parseManagementLine(line) {
        case .hold:
            guard wantsUp else { mgmt.send("signal SIGTERM"); return }
            if restarts == 0 && authFailures == 0 {
                restarts = 1
                mgmt.send("hold release")
                return
            }
            guard settings.autoReconnect || authFailures > 0 else {
                haltMessage = L("Koneksi terputus dan sambung ulang otomatis dimatikan.", "The connection dropped and automatic reconnect is off.")
                mgmt.send("signal SIGTERM")
                return
            }
            // A rejected code is retried in the next TOTP window, since servers refuse a code they have already seen.
            let delay = authFailures > 0 ? TOTP.secondsRemaining() + 1 : backoffDelay(failures: restarts)
            restarts += 1
            phase = .reconnecting
            note(delay > 0 ? L("Menyambung ulang dalam \(delay) detik", "Reconnecting in \(delay) seconds") : L("Menyambung ulang", "Reconnecting"))
            Task {
                try? await Task.sleep(for: .seconds(delay))
                guard gen == self.generation, self.wantsUp else { return }
                mgmt.send("hold release")
            }
        case .passwordNeeded(let kind):
            guard kind == "Auth", let otp = TOTP.code(seed: settings.totpSeed) else {
                haltMessage = L("OpenVPN meminta kredensial '\(kind)' yang tidak didukung app ini.", "OpenVPN asked for '\(kind)' credentials, which this app does not support.")
                mgmt.send("signal SIGTERM")
                return
            }
            mgmt.send("username \"Auth\" \(managementQuote(settings.username))")
            mgmt.send("password \"Auth\" \(managementQuote(scrv1Password(password: settings.password, otp: otp)))")
        case .passwordFailed:
            authFailures += 1
            if authFailures >= maxAuthFailures {
                authRejected = true
                mgmt.send("signal SIGTERM")
            } else {
                note(L("Server menolak login (\(authFailures) dari \(maxAuthFailures)), mencoba dengan kode baru", "Server rejected the login (\(authFailures) of \(maxAuthFailures)), retrying with a new code"))
            }
        case .state(let name, let detail, let ip):
            guard let next = VPNPhase(openVPNState: name), wantsUp else { return }
            if next == .connected {
                authFailures = 0
                restarts = 1
                connectedAt = connectedAt ?? Date()
                everConnected = true
                stableSince = Date()
                deadline = nil
                localIP = ip
                if phase != .connected { note(L("Tersambung, IP tunnel \(ip ?? "tidak diketahui")", "Connected, tunnel IP \(ip ?? "unknown")")) }
            } else if phase == .connected {
                stableSince = nil
                deadline = Date().addingTimeInterval(Self.softRestartGrace)
                note(L("Koneksi terputus (\(detail)), menyambung ulang", "Connection dropped (\(detail)), reconnecting"))
            }
            phase = next
        case .byteCount(let rx, let tx):
            series.record(rx: rx, tx: tx, at: Date())
        case .fatal(let message):
            lastFatal = message
        case .other:
            break
        }
    }

    private func ingestConsole(_ text: String, _ gen: Int) {
        guard gen == generation else { return }
        var lines: [String] = []
        for raw in text.split(whereSeparator: \.isNewline) {
            let line = stripOpenVPNTimestamp(String(raw))
            if line.hasPrefix("sudo:") {
                haltMessage = L("sudo menolak menjalankan openvpn tanpa kata sandi. Buka Pengaturan lalu klik Pasang izin OpenVPN.", "sudo refused to run openvpn without a password. Open Settings and click Install OpenVPN permission.")
                Task { await settings.checkSudo() }
            }
            lines.append(line)
        }
        LogStore.shared.append(lines)
    }

    private func processExited(_ status: Int32, _ gen: Int) {
        guard gen == generation else { return }
        mgmt?.close()
        mgmt = nil
        process = nil
        try? FileManager.default.removeItem(atPath: socketPath)
        connectedAt = nil
        localIP = nil
        stableSince = nil
        deadline = nil
        if authRejected {
            phase = .authFailed
            note(L("Login ditolak \(maxAuthFailures) kali, berhenti mencoba", "Login rejected \(maxAuthFailures) times, giving up"))
        } else if let haltMessage {
            phase = .failed(haltMessage)
        } else if wantsUp, pendingRestart != nil || (settings.autoReconnect && everConnected) {
            let delay: Int
            if let pending = pendingRestart {
                delay = pending.delay
            } else {
                delay = backoffDelay(failures: failures)
                failures += 1
                note(L("OpenVPN berhenti (kode \(status)), memulai ulang dalam \(delay) detik", "OpenVPN exited (code \(status)), restarting in \(delay) seconds"))
            }
            pendingRestart = nil
            phase = .reconnecting
            generation += 1
            let next = generation
            Task {
                try? await Task.sleep(for: .seconds(delay))
                while next == generation, wantsUp, physicalNetworkFingerprint().isEmpty {
                    try? await Task.sleep(for: .seconds(1))
                }
                guard next == generation, wantsUp else { return }
                await start(next)
            }
            return
        } else if wantsUp {
            phase = .failed(lastFatal ?? L("OpenVPN berhenti dengan kode \(status). Buka Log di Pengaturan untuk detailnya.", "OpenVPN exited with code \(status). Open the Log in Settings for details."))
        } else {
            phase = .disconnected
            note(L("Terputus", "Disconnected"))
        }
        wantsUp = false
        flushWaiters()
    }

    /// Runs every two seconds while the app is alive.
    private func supervise() {
        guard wantsUp, settings.autoReconnect else { return }
        let fingerprint = physicalNetworkFingerprint()
        if fingerprint.isEmpty {
            if !netDown {
                netDown = true
                note(L("Jaringan terputus, menunggu jaringan kembali", "Network is down, waiting for it to come back"))
            }
            return
        }
        netDown = false
        if !netFingerprint.isEmpty, fingerprint != netFingerprint {
            netFingerprint = fingerprint
            restart(L("Jaringan berubah", "Network changed"), delay: 0)
            return
        }
        netFingerprint = fingerprint
        if let stableSince, Date().timeIntervalSince(stableSince) >= 30 { failures = 0 }
        if let deadline, Date() > deadline, phase != .connected {
            let delay = backoffDelay(failures: failures)
            failures += 1
            restart(L("Belum tersambung setelah batas waktu", "Still not connected after the time limit"), delay: delay)
        }
    }

    private func didWake() {
        let slept = sleptAt.map { Date().timeIntervalSince($0) } ?? 0
        sleptAt = nil
        guard wantsUp, settings.autoReconnect, slept >= Self.longSleep || phase != .connected else { return }
        restart(L("Mac bangun dari tidur", "Mac woke from sleep"), delay: 0)
    }

    private func restart(_ reason: String, delay: Int) {
        guard wantsUp, process != nil, pendingRestart == nil, !authRejected, haltMessage == nil else { return }
        pendingRestart = (reason, delay)
        deadline = nil
        phase = .reconnecting
        note(L("\(reason), memulai ulang OpenVPN", "\(reason), restarting OpenVPN"))
        mgmt?.send("signal SIGTERM")
        let gen = generation
        Task {
            try? await Task.sleep(for: .seconds(8))
            guard gen == generation, process != nil, pendingRestart != nil else { return }
            pendingRestart = nil
            wantsUp = false
            phase = .failed(L("OpenVPN tidak merespons perintah berhenti. Hentikan lewat Terminal: sudo pkill -f \(Self.instanceTag)", "OpenVPN did not respond to the stop command. Stop it from Terminal: sudo pkill -f \(Self.instanceTag)"))
        }
    }

    private func fail(_ message: String, _ gen: Int) {
        guard gen == generation else { return }
        wantsUp = false
        phase = .failed(message)
    }

    private func flushWaiters() {
        let waiters = exitWaiters
        exitWaiters = []
        waiters.forEach { $0() }
    }

    private func note(_ text: String) {
        lastEvent = text
        LogStore.shared.append(["[app] " + text])
    }

    /// A crash can leave a root openvpn behind; its socket is the only handle we have on it.
    private func terminateStale() async {
        let path = socketPath
        guard process == nil, FileManager.default.fileExists(atPath: path) else { return }
        let client = ManagementClient()
        let found = await withCheckedContinuation { (cont: CheckedContinuation<Bool, Never>) in
            var resumed = false
            client.onReady = {
                guard !resumed else { return }
                resumed = true
                client.send("signal SIGTERM")
                cont.resume(returning: true)
            }
            client.onClosed = {
                guard !resumed else { return }
                resumed = true
                cont.resume(returning: false)
            }
            client.connect(path: path, deadline: Date().addingTimeInterval(1))
        }
        if found {
            note(L("Sesi OpenVPN lama dari app ini dihentikan", "Stopped a leftover OpenVPN session from this app"))
            try? await Task.sleep(for: .seconds(1.5))
        }
        client.close()
        try? FileManager.default.removeItem(atPath: path)
    }
}
