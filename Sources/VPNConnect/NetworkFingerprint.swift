import Foundation

/// Identifies the physical network the Mac is on, such as "en0:192.168.1.9". Empty when there is none.
/// A change means the route to the VPN server is stale and the tunnel has to be rebuilt.
func physicalNetworkFingerprint() -> String {
    var head: UnsafeMutablePointer<ifaddrs>?
    guard getifaddrs(&head) == 0 else { return "" }
    defer { freeifaddrs(head) }
    let virtualPrefixes = ["utun", "tun", "tap", "bridge", "awdl", "llw", "ap", "gif", "stf", "anpi", "vmnet", "vnic"]
    var best: (priority: Int, fingerprint: String)?
    var cursor = head
    while let entry = cursor {
        cursor = entry.pointee.ifa_next
        let flags = Int32(entry.pointee.ifa_flags)
        guard flags & IFF_UP != 0, flags & IFF_RUNNING != 0, flags & (IFF_LOOPBACK | IFF_POINTOPOINT) == 0,
              let addr = entry.pointee.ifa_addr, addr.pointee.sa_family == UInt8(AF_INET) else { continue }
        let name = String(cString: entry.pointee.ifa_name)
        guard !virtualPrefixes.contains(where: name.hasPrefix) else { continue }
        var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
        guard getnameinfo(addr, socklen_t(addr.pointee.sa_len), &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST) == 0 else { continue }
        let ip = String(cString: host)
        guard !ip.hasPrefix("169.254."), !ip.hasPrefix("127."), ip != "0.0.0.0" else { continue }
        let priority = name == "en0" ? 0 : name.hasPrefix("en") ? 1 : 2
        if best == nil || priority < best!.priority { best = (priority, "\(name):\(ip)") }
    }
    return best?.fingerprint ?? ""
}
