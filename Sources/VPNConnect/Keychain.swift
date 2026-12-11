import CryptoKit
import Foundation
import Security

/// Password and TOTP seed storage. They live in an AES-GCM encrypted file in the app's support folder, readable only
/// by this macOS account (folder 0700, files 0600). Not in the Keychain: releases are signed with the project's own
/// certificate, which has no Apple Team ID, and the Keychain would ask for the login password after every update.
enum Secrets {
    private static let dir = NSHomeDirectory() + "/Library/Application Support/VPNConnect"
    private static let file = dir + "/secrets.bin"
    private static let keyFile = dir + "/secrets.key"
    private static let legacyService = "com.fauzi.vpnconnect"
    private static var cache: [String: String]?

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
        return load()[account] ?? ""
    }

    static func set(_ value: String, _ account: String) {
        if disabled { return }
        var all = load()
        all[account] = value.isEmpty ? nil : value
        save(all)
    }

    private static func load() -> [String: String] {
        if let cache { return cache }
        var values: [String: String] = [:]
        if let sealed = FileManager.default.contents(atPath: file), let key = readKey(),
           let box = try? AES.GCM.SealedBox(combined: sealed), let plain = try? AES.GCM.open(box, using: key),
           let decoded = try? JSONDecoder().decode([String: String].self, from: plain) {
            values = decoded
        } else if !FileManager.default.fileExists(atPath: file) {
            values = migrateFromKeychain()
            if !values.isEmpty { save(values) }
        }
        cache = values
        return values
    }

    private static func save(_ values: [String: String]) {
        cache = values
        do {
            try FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            let key = readKey() ?? makeKey()
            let sealed = try AES.GCM.seal(try JSONEncoder().encode(values), using: key)
            guard let combined = sealed.combined else { return }
            try combined.write(to: URL(fileURLWithPath: file), options: .atomic)
            try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file)
        } catch {}
    }

    private static func readKey() -> SymmetricKey? {
        guard let data = FileManager.default.contents(atPath: keyFile), data.count == 32 else { return nil }
        return SymmetricKey(data: data)
    }

    private static func makeKey() -> SymmetricKey {
        let key = SymmetricKey(size: .bits256)
        let data = key.withUnsafeBytes { Data($0) }
        FileManager.default.createFile(atPath: keyFile, contents: data, attributes: [.posixPermissions: 0o600])
        return key
    }

    /// Versions before 1.0.8 kept these in the Keychain. Read them once (macOS may ask one last time), then remove them.
    private static func migrateFromKeychain() -> [String: String] {
        var values: [String: String] = [:]
        for account in ["password", "totp-seed"] {
            let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: legacyService,
                                        kSecAttrAccount as String: account, kSecReturnData as String: true]
            var out: AnyObject?
            if SecItemCopyMatching(query as CFDictionary, &out) == errSecSuccess, let data = out as? Data {
                values[account] = String(decoding: data, as: UTF8.self)
            }
        }
        if !values.isEmpty {
            for account in values.keys {
                SecItemDelete([kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: legacyService,
                               kSecAttrAccount as String: account] as CFDictionary)
            }
        }
        return values
    }
}
