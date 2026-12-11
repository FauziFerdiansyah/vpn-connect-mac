import Foundation
import Security

enum Keychain {
    private static let service = "com.fauzi.vpnconnect"

    /// Debug snapshot builds run under a separate bundle id and must never read or write the real credentials.
    private static var disabled: Bool {
        #if DEBUG
        return Bundle.main.bundleIdentifier?.hasSuffix(".snapshot") == true
        #else
        return false
        #endif
    }

    static func get(_ account: String) -> String {
        // Made-up values (the RFC 6238 test seed), so snapshots show a complete setup.
        if disabled { return account == "totp-seed" ? "GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ" : "contoh" }
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
                                    kSecAttrAccount as String: account, kSecReturnData as String: true]
        var out: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &out) == errSecSuccess, let data = out as? Data else { return "" }
        return String(decoding: data, as: UTF8.self)
    }

    static func set(_ value: String, _ account: String) {
        if disabled { return }
        let base: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
                                   kSecAttrAccount as String: account]
        guard !value.isEmpty else { SecItemDelete(base as CFDictionary); return }
        let data = Data(value.utf8)
        if SecItemUpdate(base as CFDictionary, [kSecValueData as String: data] as CFDictionary) == errSecItemNotFound {
            SecItemAdd(base.merging([kSecValueData as String: data]) { $1 } as CFDictionary, nil)
        }
    }
}
