import CommonCrypto
import CryptoKit
import Foundation

/// Everything needed to move VPN Connect to another device. Shared by the macOS, Windows, and Android apps,
/// so a .vpnc file exported on one opens on the others. See docs/vpnc-format.md.
public struct BackupData: Codable, Equatable {
    public struct Server: Codable, Equatable {
        public var host = "", port = "", proto = "tcp-client"
        public init() {}
    }
    public struct Account: Codable, Equatable {
        public var username = "", password = "", totpSeed = ""
        public init() {}
    }
    public struct Profile: Codable, Equatable {
        public var name = "", content = ""
        public init(name: String, content: String) { self.name = name; self.content = content }
    }
    public struct Preferences: Codable, Equatable {
        public var autoConnect = false, autoReconnect = true
        public var theme = "system", language = "en"
        public init() {}
    }

    public var app = "VPN Connect"
    public var exportedFrom = ""
    public var exportedAt = ""
    public var server = Server()
    public var account = Account()
    public var profile: Profile?
    public var preferences = Preferences()
    public init() {}

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        app = try c.decodeIfPresent(String.self, forKey: .app) ?? "VPN Connect"
        exportedFrom = try c.decodeIfPresent(String.self, forKey: .exportedFrom) ?? ""
        exportedAt = try c.decodeIfPresent(String.self, forKey: .exportedAt) ?? ""
        server = try c.decode(Server.self, forKey: .server)
        account = try c.decode(Account.self, forKey: .account)
        profile = try c.decodeIfPresent(Profile.self, forKey: .profile)
        preferences = try c.decodeIfPresent(Preferences.self, forKey: .preferences) ?? Preferences()
    }
}

public enum BackupError: Error, Equatable {
    case notBackup, unsupported, damaged, wrongPassphrase
}

/// The .vpnc file: JSON envelope around the encrypted BackupData JSON. Key = PBKDF2-HMAC-SHA256(passphrase, salt,
/// iterations, 64 bytes); the first half encrypts with AES-256-CBC (PKCS7), the second half authenticates with
/// HMAC-SHA256 over "vpnc1" + salt + iv + ciphertext. Chosen because every platform has these built in.
public enum Backup {
    public static let fileExtension = "vpnc"
    public static let defaultIterations = 150_000
    public static let minPassphrase = 8

    private struct Envelope: Codable {
        struct Kdf: Codable { var name = "PBKDF2-HMAC-SHA256"; var iterations: Int; var salt: String }
        struct Cipher: Codable { var name = "AES-256-CBC+HMAC-SHA256"; var iv: String; var mac: String }
        var format = "vpnc"
        var version = 1
        var kdf: Kdf
        var cipher: Cipher
        var data: String
    }

    public static func encrypt(_ backup: BackupData, passphrase: String, iterations: Int = defaultIterations,
                               salt: Data? = nil, iv: Data? = nil) throws -> Data {
        let salt = salt ?? random(16), iv = iv ?? random(16)
        let key = try pbkdf2SHA256(password: Data(passphrase.utf8), salt: salt, iterations: iterations, length: 64)
        let plain = try JSONEncoder().encode(backup)
        let cipher = try aes(CCOperation(kCCEncrypt), key: key.prefix(32), iv: iv, input: plain)
        let mac = authenticate(key: key.suffix(32), salt: salt, iv: iv, cipher: cipher)
        let envelope = Envelope(kdf: .init(iterations: iterations, salt: salt.base64EncodedString()),
                                cipher: .init(iv: iv.base64EncodedString(), mac: mac.base64EncodedString()),
                                data: cipher.base64EncodedString())
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(envelope)
    }

    public static func decrypt(_ file: Data, passphrase: String) throws -> BackupData {
        guard let envelope = try? JSONDecoder().decode(Envelope.self, from: file), envelope.format == "vpnc" else { throw BackupError.notBackup }
        guard envelope.version == 1, envelope.kdf.name == "PBKDF2-HMAC-SHA256", envelope.cipher.name == "AES-256-CBC+HMAC-SHA256",
              (1000...10_000_000).contains(envelope.kdf.iterations) else { throw BackupError.unsupported }
        guard let salt = Data(base64Encoded: envelope.kdf.salt), let iv = Data(base64Encoded: envelope.cipher.iv),
              let mac = Data(base64Encoded: envelope.cipher.mac), let cipher = Data(base64Encoded: envelope.data),
              iv.count == 16, mac.count == 32, !cipher.isEmpty, cipher.count % 16 == 0 else { throw BackupError.damaged }
        let key = try pbkdf2SHA256(password: Data(passphrase.utf8), salt: salt, iterations: envelope.kdf.iterations, length: 64)
        // Constant-time comparison through CryptoKit.
        guard HMAC<SHA256>.isValidAuthenticationCode(mac, authenticating: Data("vpnc1".utf8) + salt + iv + cipher,
                                                     using: SymmetricKey(data: key.suffix(32))) else { throw BackupError.wrongPassphrase }
        let plain = try aes(CCOperation(kCCDecrypt), key: key.prefix(32), iv: iv, input: cipher)
        guard let backup = try? JSONDecoder().decode(BackupData.self, from: plain) else { throw BackupError.damaged }
        return backup
    }

    public static func pbkdf2SHA256(password: Data, salt: Data, iterations: Int, length: Int) throws -> Data {
        var out = Data(count: length)
        let status = out.withUnsafeMutableBytes { outPtr in
            password.withUnsafeBytes { pw in
                salt.withUnsafeBytes { s in
                    CCKeyDerivationPBKDF(CCPBKDFAlgorithm(kCCPBKDF2), pw.baseAddress?.assumingMemoryBound(to: CChar.self), password.count,
                                         s.baseAddress?.assumingMemoryBound(to: UInt8.self), salt.count,
                                         CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256), UInt32(iterations),
                                         outPtr.baseAddress?.assumingMemoryBound(to: UInt8.self), length)
                }
            }
        }
        guard status == kCCSuccess else { throw BackupError.damaged }
        return out
    }

    private static func authenticate(key: Data, salt: Data, iv: Data, cipher: Data) -> Data {
        Data(HMAC<SHA256>.authenticationCode(for: Data("vpnc1".utf8) + salt + iv + cipher, using: SymmetricKey(data: key)))
    }

    private static func aes(_ operation: CCOperation, key: Data, iv: Data, input: Data) throws -> Data {
        var output = Data(count: input.count + kCCBlockSizeAES128)
        var moved = 0
        let capacity = output.count
        let status = output.withUnsafeMutableBytes { out in
            key.withUnsafeBytes { k in
                iv.withUnsafeBytes { v in
                    input.withUnsafeBytes { i in
                        CCCrypt(operation, CCAlgorithm(kCCAlgorithmAES), CCOptions(kCCOptionPKCS7Padding),
                                k.baseAddress, key.count, v.baseAddress, i.baseAddress, input.count,
                                out.baseAddress, capacity, &moved)
                    }
                }
            }
        }
        guard status == kCCSuccess else { throw operation == CCOperation(kCCDecrypt) ? BackupError.wrongPassphrase : BackupError.damaged }
        return output.prefix(moved)
    }

    private static func random(_ count: Int) -> Data {
        var bytes = [UInt8](repeating: 0, count: count)
        _ = SecRandomCopyBytes(kSecRandomDefault, count, &bytes)
        return Data(bytes)
    }
}
