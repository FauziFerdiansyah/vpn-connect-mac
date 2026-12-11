import AppKit
import Combine
import CryptoKit
import VPNCore

/// Keeps the app on the latest GitHub release. Checks at launch and every six hours, downloads the DMG in the
/// background, verifies GitHub's SHA-256 digest and that the new app carries the same code signature team as this
/// one, then swaps the app bundle in place and relaunches it. A VPN that was up comes back up after the restart.
@MainActor
final class Updater: ObservableObject {
    static let shared = Updater()

    enum State: Equatable {
        case idle, checking, upToDate
        case available(ReleaseInfo)
        case downloading(ReleaseInfo)
        case ready(ReleaseInfo)
        case installing
        case failed(String)
    }

    @Published private(set) var state: State = .idle
    /// Download progress 0...1, or nil while the size is unknown or the step has no measurable progress.
    @Published private(set) var progress: Double?
    @Published private(set) var receivedBytes: Int64 = 0
    @Published private(set) var totalBytes: Int64 = 0
    /// What the updater is doing inside `.downloading`: fetching, a short "done" beat at 100%, then checking the file.
    @Published private(set) var verifying = false
    @Published private(set) var downloadDone = false
    /// Set once after the app starts on a newer version than last time; the panel shows what changed.
    @Published var justUpdated: (version: String, highlights: [String])?
    @Published var autoUpdate: Bool { didSet { UserDefaults.standard.set(autoUpdate, forKey: "autoUpdate") } }

    static let latestURL = URL(string: "https://api.github.com/repos/FauziFerdiansyah/vpn-connect-mac/releases/latest")!
    static let manifestURL = URL(string: "https://github.com/FauziFerdiansyah/vpn-connect-mac/releases/latest/download/latest.json")!
    static func tagManifestURL(_ version: String) -> URL {
        URL(string: "https://github.com/FauziFerdiansyah/vpn-connect-mac/releases/download/v\(version)/latest.json")!
    }

    private func get(_ url: URL) async -> Data? {
        var request = URLRequest(url: url, timeoutInterval: 20)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("VPNConnect-mac/\(currentVersion)", forHTTPHeaderField: "User-Agent")
        guard let (data, response) = try? await URLSession.shared.data(for: request), (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return data
    }

    /// latest.json first (no rate limit); the GitHub API only for releases made before the manifest existed.
    private func fetchLatest() async -> ReleaseInfo? {
        if let data = await get(Self.manifestURL), let release = parseReleaseManifest(data) { return release }
        guard let data = await get(Self.latestURL) else { return nil }
        return parseLatestRelease(data, assetSuffix: ".dmg")
    }
    static let resumeMarker = NSHomeDirectory() + "/Library/Application Support/VPNConnect/resume-after-update"
    private var staged: URL?
    /// The release being installed, kept for the installing screen after the state moves on.
    private(set) var lastRelease: ReleaseInfo?
    private var subscriptions = Set<AnyCancellable>()

    var currentVersion: String { Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0" }

    private init() {
        UserDefaults.standard.register(defaults: ["autoUpdate": true])
        autoUpdate = UserDefaults.standard.bool(forKey: "autoUpdate")
    }

    func start() {
        announceIfUpdated()
        Task {
            try? await Task.sleep(for: .seconds(10))
            await check()
            // `open -a "VPN Connect" --args --update-now` installs straight away; used to test the whole update path.
            if CommandLine.arguments.contains("--update-now") { await updateNow() }
        }
        Timer.scheduledTimer(withTimeInterval: 6 * 3600, repeats: true) { _ in
            Task { @MainActor in await Updater.shared.check() }
        }.tolerance = 600
        // An update that is ready waits for the VPN to be off and for no window to be in use.
        VPNController.shared.$phase.sink { [weak self] _ in
            Task { @MainActor in self?.installIfIdle() }
        }.store(in: &subscriptions)
        NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification).sink { [weak self] _ in
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(2))
                self?.installIfIdle()
            }
        }.store(in: &subscriptions)
    }

    #if DEBUG
    /// Fixed states for the debug snapshot harness.
    func simulate(_ state: State, progress: Double? = nil, received: Int64 = 0, total: Int64 = 0, verifying: Bool = false, done: Bool = false, release: ReleaseInfo? = nil) {
        self.state = state
        downloadDone = done
        self.progress = progress
        receivedBytes = received
        totalBytes = total
        self.verifying = verifying
        lastRelease = release
    }
    #endif

    /// Compares this version with the one that ran last time, so updates installed any way (in-app or by hand)
    /// are announced once, with the release's highlights from GitHub.
    private func announceIfUpdated() {
        let defaults = UserDefaults.standard
        // Versions before 1.0.4 did not record themselves; an existing setup means this is an update too.
        let previous = defaults.string(forKey: "lastRunVersion") ?? (defaults.object(forKey: "host") != nil ? "0" : nil)
        defaults.set(currentVersion, forKey: "lastRunVersion")
        guard let previous, isNewerVersion(currentVersion, than: previous) else { return }
        justUpdated = (currentVersion, [])
        let version = currentVersion
        // Give the menu bar item a moment to appear, then pop up what changed.
        Task {
            try? await Task.sleep(for: .seconds(1.5))
            UpdatedWindow.show()
        }
        Task {
            var body = await get(Self.tagManifestURL(version)).flatMap(parseReleaseManifest)?.notes
            if body == nil, let data = await get(URL(string: "https://api.github.com/repos/FauziFerdiansyah/vpn-connect-mac/releases/tags/v\(version)")!),
               let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                body = json["body"] as? String
            }
            guard let body, justUpdated?.version == version else { return }
            justUpdated = (version, releaseHighlights(body))
        }
    }

    var available: ReleaseInfo? {
        switch state {
        case .available(let r), .downloading(let r), .ready(let r): return r
        default: return nil
        }
    }

    func check() async {
        switch state {
        case .checking, .downloading, .installing, .ready: return
        default: break
        }
        state = .checking
        guard let release = await fetchLatest() else {
            state = .failed(L("Tidak bisa mengecek pembaruan. Periksa koneksi internet lalu coba lagi.", "Could not check for updates. Check the internet connection and try again."))
            return
        }
        guard isNewerVersion(release.version, than: currentVersion) else {
            state = .upToDate
            return
        }
        state = .available(release)
        if autoUpdate { await download(release) }
    }

    /// Clicking "Update now": downloads if needed, then installs right away.
    func updateNow() async {
        if case .available(let release) = state { await download(release) }
        if case .ready = state { install() }
    }

    private func download(_ release: ReleaseInfo) async {
        guard let expected = release.sha256 else {
            state = .failed(L("Rilis \(release.version) tidak punya hash SHA-256, jadi tidak dipasang otomatis.", "Release \(release.version) has no SHA-256 hash, so it is not installed automatically."))
            return
        }
        let current = Bundle.main.bundleURL
        let parent = current.deletingLastPathComponent()
        guard FileManager.default.isWritableFile(atPath: parent.path) else {
            state = .failed(L("Folder \(parent.path) tidak bisa ditulis. Pindahkan VPN Connect ke folder Applications, atau unduh rilisnya manual.",
                              "The folder \(parent.path) is not writable. Move VPN Connect to Applications, or download the release manually."))
            return
        }
        progress = 0
        receivedBytes = 0
        totalBytes = 0
        verifying = false
        downloadDone = false
        state = .downloading(release)
        let work = FileManager.default.temporaryDirectory.appendingPathComponent("vpnconnect-update-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: work) }
        do {
            try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
            let dmg = work.appendingPathComponent(release.assetName)
            try await Downloader.fetch(release.assetURL, to: dmg) { [weak self] received, total in
                Task { @MainActor in
                    guard let self else { return }
                    self.receivedBytes = received
                    self.totalBytes = total
                    self.progress = total > 0 ? min(Double(received) / Double(total), 1) : nil
                }
            }
            // Let the full bar and "100%" register before the checks start.
            progress = 1
            downloadDone = true
            try? await Task.sleep(for: .milliseconds(900))
            downloadDone = false
            progress = nil
            verifying = true
            let digest = SHA256.hash(data: try Data(contentsOf: dmg)).map { String(format: "%02x", $0) }.joined()
            guard digest == expected else { throw UpdateError(L("Hash unduhan tidak cocok dengan rilis di GitHub; tidak dipasang.", "The download's hash does not match the GitHub release; not installed.")) }

            let mount = work.appendingPathComponent("mnt")
            guard await runTool("/usr/bin/hdiutil", ["attach", "-nobrowse", "-readonly", "-noautoopen", "-mountpoint", mount.path, dmg.path], timeout: 60).status == 0 else {
                throw UpdateError(L("DMG tidak bisa dibuka.", "Could not open the DMG."))
            }
            let source = mount.appendingPathComponent(current.lastPathComponent)
            let target = parent.appendingPathComponent(".\(current.deletingPathExtension().lastPathComponent).update.app")
            try? FileManager.default.removeItem(at: target)
            let copied = await runTool("/usr/bin/ditto", [source.path, target.path], timeout: 60).status == 0
            _ = await runTool("/usr/bin/hdiutil", ["detach", mount.path, "-force"], timeout: 30)
            guard copied else { throw UpdateError(L("App baru tidak bisa disalin.", "Could not copy the new app.")) }

            let newInfo = NSDictionary(contentsOf: target.appendingPathComponent("Contents/Info.plist"))
            guard newInfo?["CFBundleIdentifier"] as? String == Bundle.main.bundleIdentifier,
                  newInfo?["CFBundleShortVersionString"] as? String == release.version,
                  await runTool("/usr/bin/codesign", ["--verify", "--deep", "--strict", target.path]).status == 0,
                  await sameSigner(target, current) else {
                try? FileManager.default.removeItem(at: target)
                throw UpdateError(L("Tanda tangan app baru tidak cocok dengan app ini; tidak dipasang.", "The new app's signature does not match this app; not installed."))
            }
            staged = target
            state = .ready(release)
            installIfIdle()
        } catch {
            state = .failed((error as? UpdateError)?.message ?? L("Pembaruan gagal: \(error.localizedDescription)", "Update failed: \(error.localizedDescription)"))
        }
    }

    /// The new app must be signed by the same certificate as this one (or the same Apple team).
    private func sameSigner(_ new: URL, _ current: URL) async -> Bool {
        if let a = await leafCertificate(new), let b = await leafCertificate(current), a == b { return true }
        if let a = await signingTeam(new), a != "not set", a == (await signingTeam(current)) { return true }
        return false
    }

    /// SHA-256 of the signing (leaf) certificate, or nil for ad-hoc signatures.
    private func leafCertificate(_ app: URL) async -> String? {
        let prefix = FileManager.default.temporaryDirectory.appendingPathComponent("vpnconnect-cert-\(UUID().uuidString)-").path
        defer { try? FileManager.default.removeItem(atPath: prefix + "0"); try? FileManager.default.removeItem(atPath: prefix + "1"); try? FileManager.default.removeItem(atPath: prefix + "2") }
        guard await runTool("/usr/bin/codesign", ["-d", "--extract-certificates=\(prefix)", app.path]).status == 0,
              let der = FileManager.default.contents(atPath: prefix + "0") else { return nil }
        return SHA256.hash(data: der).map { String(format: "%02x", $0) }.joined()
    }

    private func signingTeam(_ app: URL) async -> String? {
        let output = await runTool("/usr/bin/codesign", ["-dv", "--verbose=2", app.path]).output
        return output.split(separator: "\n").first { $0.hasPrefix("TeamIdentifier=") }.map { String($0.dropFirst("TeamIdentifier=".count)) }
    }

    private func installIfIdle() {
        guard autoUpdate, case .ready = state, !VPNController.shared.phase.isActive, NSApp.keyWindow == nil else { return }
        install()
    }

    /// Swaps the bundle from a small shell script that waits for this process to exit, then relaunches the app.
    func install() {
        guard case .ready(let release) = state, let staged else { return }
        lastRelease = release
        let current = Bundle.main.bundleURL
        if VPNController.shared.phase.isActive {
            FileManager.default.createFile(atPath: Self.resumeMarker, contents: Data("\(Date().timeIntervalSince1970)".utf8))
        }
        let script = FileManager.default.temporaryDirectory.appendingPathComponent("vpnconnect-swap-\(UUID().uuidString).sh")
        let body = """
        #!/bin/sh
        n=0
        while kill -0 "$1" 2>/dev/null; do
            sleep 0.3
            n=$((n + 1))
            # The app normally quits within seconds; never leave the user stuck on "Installing".
            if [ "$n" -eq 100 ]; then kill "$1" 2>/dev/null; fi
            if [ "$n" -eq 130 ]; then kill -9 "$1" 2>/dev/null; fi
        done
        rm -rf "$2" && mv "$3" "$2" && xattr -dr com.apple.quarantine "$2" 2>/dev/null
        open "$2"
        rm -f "$0"
        """
        do {
            try body.write(to: script, atomically: true, encoding: .utf8)
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/bin/sh")
            p.arguments = [script.path, String(ProcessInfo.processInfo.processIdentifier), current.path, staged.path]
            try p.run()
        } catch {
            state = .failed(L("Pembaruan tidak bisa dipasang: \(error.localizedDescription)", "Could not install the update: \(error.localizedDescription)"))
            return
        }
        state = .installing
        // Through the run loop, not a Task: terminate waits for the VPN to stop, and that notice arrives on the main
        // queue, which a Task running terminate would be holding.
        NSApp.perform(#selector(NSApplication.terminate(_:)), with: nil, afterDelay: NSApp.keyWindow == nil ? 0.2 : 1.6)
    }

    /// After an update that interrupted a session, connect again once.
    static func takeResumeMarker() -> Bool {
        guard let attrs = try? FileManager.default.attributesOfItem(atPath: resumeMarker) else { return false }
        try? FileManager.default.removeItem(atPath: resumeMarker)
        return ((attrs[.modificationDate] as? Date).map { Date().timeIntervalSince($0) < 600 }) ?? false
    }
}

private struct UpdateError: Error {
    let message: String
    init(_ message: String) { self.message = message }
}

/// One download with progress callbacks, bridged to async/await.
private final class Downloader: NSObject, URLSessionDownloadDelegate {
    private let destination: URL
    private let onProgress: (Int64, Int64) -> Void
    private var continuation: CheckedContinuation<Void, Error>?

    private init(destination: URL, onProgress: @escaping (Int64, Int64) -> Void) {
        self.destination = destination
        self.onProgress = onProgress
    }

    static func fetch(_ url: URL, to destination: URL, onProgress: @escaping (Int64, Int64) -> Void) async throws {
        let delegate = Downloader(destination: destination, onProgress: onProgress)
        let session = URLSession(configuration: .ephemeral, delegate: delegate, delegateQueue: nil)
        defer { session.finishTasksAndInvalidate() }
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            delegate.continuation = continuation
            session.downloadTask(with: url).resume()
        }
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64, totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        onProgress(totalBytesWritten, totalBytesExpectedToWrite)
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        let status = (downloadTask.response as? HTTPURLResponse)?.statusCode ?? 0
        do {
            guard status == 200 else { throw UpdateError(L("Unduhan gagal (HTTP \(status)).", "Download failed (HTTP \(status)).")) }
            try FileManager.default.moveItem(at: location, to: destination)
            continuation?.resume()
        } catch {
            continuation?.resume(throwing: error)
        }
        continuation = nil
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        guard let error else { return }
        continuation?.resume(throwing: error)
        continuation = nil
    }
}
