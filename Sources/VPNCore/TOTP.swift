import CryptoKit
import Foundation

public enum Base32 {
    public static func decode(_ input: String) -> Data? {
        let alphabet = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ234567")
        var bits: UInt64 = 0, bitCount = 0
        var out = Data()
        for ch in input.uppercased() where !ch.isWhitespace && ch != "=" {
            guard let v = alphabet.firstIndex(of: ch) else { return nil }
            bits = (bits << 5) | UInt64(v)
            bitCount += 5
            if bitCount >= 8 {
                bitCount -= 8
                out.append(UInt8((bits >> UInt64(bitCount)) & 0xFF))
            }
        }
        return out
    }
}

public enum TOTP {
    public static func code(seed: String, at unixSecs: UInt64 = UInt64(Date().timeIntervalSince1970)) -> String? {
        guard let key = Base32.decode(seed), !key.isEmpty else { return nil }
        let counter = (unixSecs / 30).bigEndian
        let mac = withUnsafeBytes(of: counter) { HMAC<Insecure.SHA1>.authenticationCode(for: $0, using: SymmetricKey(data: key)) }
        let digest = Array(mac)
        let offset = Int(digest[19] & 0x0F)
        let raw = digest[offset..<offset + 4].reduce(UInt32(0)) { ($0 << 8) | UInt32($1) } & 0x7FFF_FFFF
        return String(format: "%06u", raw % 1_000_000)
    }

    public static func secondsRemaining(at unixSecs: UInt64 = UInt64(Date().timeIntervalSince1970)) -> Int {
        30 - Int(unixSecs % 30)
    }
}

/// OpenVPN static-challenge response: the server splits password and OTP back out of this.
public func scrv1Password(password: String, otp: String) -> String {
    "SCRV1:\(Data(password.utf8).base64EncodedString()):\(Data(otp.utf8).base64EncodedString())"
}
