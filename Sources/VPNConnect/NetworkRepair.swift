import Foundation

/// "Restore internet": cleans up what a VPN session can leave behind when the internet stops working after
/// disconnecting. Stops a leftover OpenVPN started by this app, removes VPN routes, renews DHCP on active Wi-Fi and
/// Ethernet (only where DHCP is in use, so a manual IP is never changed), and flushes the DNS cache. Needs admin
/// rights, so macOS asks for the password.
@MainActor
final class NetworkRepair: ObservableObject {
    static let shared = NetworkRepair()

    enum State: Equatable {
        case idle, working
        case done(ok: Bool, message: String)
    }

    @Published private(set) var state: State = .idle

    private static let script = """
    #!/bin/sh
    # 1. A leftover OpenVPN from this app keeps traffic pointed at a dead tunnel.
    if pkill -f '\(VPNController.instanceTag)' 2>/dev/null; then sleep 1; pkill -9 -f '\(VPNController.instanceTag)' 2>/dev/null; fi
    # 2. VPN routes: the two halves of redirect-gateway, the host route to the VPN server, a default route via a tunnel.
    for net in 0.0.0.0/1 128.0.0.0/1; do route -n delete -net "$net" >/dev/null 2>&1; done
    [ -n "$1" ] && route -n delete -host "$1" >/dev/null 2>&1
    case "$(route -n get default 2>/dev/null | awk '/interface:/{print $2}')" in utun*|ipsec*|ppp*) route -n delete default >/dev/null 2>&1;; esac
    # 3. Renew the address on active Wi-Fi and Ethernet, only where it came from DHCP.
    for i in $(ifconfig -l); do
      case "$i" in en*)
        ifconfig "$i" 2>/dev/null | grep -q 'status: active' || continue
        ipconfig getpacket "$i" >/dev/null 2>&1 && ipconfig set "$i" DHCP
      ;; esac
    done
    # 4. Forget DNS answers cached while the VPN was up.
    dscacheutil -flushcache
    killall -HUP mDNSResponder 2>/dev/null
    exit 0
    """

    func run() async {
        guard state != .working else { return }
        state = .working
        let path = FileManager.default.temporaryDirectory.appendingPathComponent("vpnconnect-repair-\(UUID().uuidString).sh").path
        defer { try? FileManager.default.removeItem(atPath: path) }
        do {
            try Self.script.write(toFile: path, atomically: true, encoding: .utf8)
        } catch {
            state = .done(ok: false, message: L("Skrip pemulihan tidak bisa dibuat.", "Could not prepare the repair."))
            return
        }
        let host = SettingsStore.shared.host.trimmingCharacters(in: .whitespaces)
        let serverIP = host.range(of: #"^\d{1,3}(\.\d{1,3}){3}$"#, options: .regularExpression) != nil ? host : ""
        let prompt = L("VPN Connect perlu izin admin untuk membersihkan rute VPN dan memperbarui koneksi internet.",
                       "VPN Connect needs admin rights to clean up VPN routes and renew the internet connection.")
        let command = "/bin/sh \(Self.quote(path)) \(Self.quote(serverIP))"
        let apple = "do shell script \"\(Self.escape(command))\" with administrator privileges with prompt \"\(Self.escape(prompt))\""
        let status = await Self.osascript(apple)
        if status != 0 {
            state = status == 1 ? .done(ok: false, message: L("Dibatalkan. Tidak ada yang diubah.", "Cancelled. Nothing was changed."))
                : .done(ok: false, message: L("Pemulihan gagal dijalankan.", "The repair could not run."))
            return
        }
        // DHCP renewal takes a few seconds before the internet answers again.
        for _ in 0..<6 {
            if await Self.internetReachable() {
                state = .done(ok: true, message: L("Internet kembali normal.", "The internet works again."))
                return
            }
            try? await Task.sleep(for: .seconds(1.5))
        }
        state = .done(ok: false, message: L("Sudah dibersihkan, tapi internet belum terjangkau. Coba matikan lalu nyalakan Wi-Fi, atau pindah jaringan.",
                                            "Cleaned up, but the internet is still unreachable. Try turning Wi-Fi off and on, or switch networks."))
    }

    private static func quote(_ s: String) -> String { "'" + s.replacingOccurrences(of: "'", with: "'\\''") + "'" }
    private static func escape(_ s: String) -> String { s.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"") }

    private static func osascript(_ source: String) async -> Int32 {
        await withCheckedContinuation { continuation in
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
            process.arguments = ["-e", source]
            process.standardOutput = FileHandle.nullDevice
            let errors = Pipe()
            process.standardError = errors
            process.terminationHandler = { p in
                let text = String(decoding: errors.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
                // -128 is "User canceled" in the admin prompt.
                continuation.resume(returning: text.contains("-128") ? 1 : (p.terminationStatus == 0 ? 0 : 2))
            }
            do { try process.run() } catch { continuation.resume(returning: 2) }
        }
    }

    /// Apple's captive-portal check: plain HTTP, answers "Success" when the internet is really there.
    private static func internetReachable() async -> Bool {
        var request = URLRequest(url: URL(string: "http://captive.apple.com/hotspot-detect.html")!, cachePolicy: .reloadIgnoringLocalAndRemoteCacheData, timeoutInterval: 4)
        request.httpMethod = "GET"
        guard let (data, _) = try? await URLSession.shared.data(for: request) else { return false }
        return String(decoding: data, as: UTF8.self).contains("Success")
    }
}
