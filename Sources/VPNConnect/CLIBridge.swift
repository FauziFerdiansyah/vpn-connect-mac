import Foundation

func runTool(_ path: String, _ args: [String], timeout: TimeInterval = 15) async -> (status: Int32, output: String) {
    await withCheckedContinuation { cont in
        DispatchQueue.global().async {
            let p = Process()
            p.executableURL = URL(fileURLWithPath: path)
            p.arguments = args
            let pipe = Pipe()
            p.standardOutput = pipe
            p.standardError = pipe
            p.standardInput = FileHandle.nullDevice
            do { try p.run() } catch {
                cont.resume(returning: (-1, error.localizedDescription))
                return
            }
            let killer = DispatchWorkItem { if p.isRunning { p.terminate() } }
            DispatchQueue.global().asyncAfter(deadline: .now() + timeout, execute: killer)
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            p.waitUntilExit()
            killer.cancel()
            cont.resume(returning: (p.terminationStatus, String(decoding: data, as: UTF8.self)))
        }
    }
}

/// The terminal version (vpn-m1) and this app cannot hold the tunnel at the same time.
enum CLIBridge {
    static let wrapper = "/usr/local/bin/vpn-m1"
    static let instanceTag = "ovpn-autoconnect-vpnconnect"

    static func isRunning(scriptPath: String) async -> Bool {
        let dashboard = URL(fileURLWithPath: scriptPath).deletingLastPathComponent().appendingPathComponent("vpn-dashboard").path
        for pattern in [instanceTag, dashboard] where await runTool("/usr/bin/pgrep", ["-f", pattern]).status == 0 {
            return true
        }
        return false
    }

    static func close(scriptPath: String) async -> Bool {
        let target = FileManager.default.isExecutableFile(atPath: wrapper) ? wrapper : scriptPath
        _ = await runTool("/usr/bin/sudo", ["-n", target, "--down"])
        for _ in 0..<40 {
            if !(await isRunning(scriptPath: scriptPath)) { return true }
            try? await Task.sleep(for: .milliseconds(250))
        }
        return false
    }
}
