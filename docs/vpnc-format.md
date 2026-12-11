# The .vpnc backup format

VPN Connect for Windows, macOS, and Android export and import the same file, so a setup can move between any of them. Implementations: `src/VPNConnect/Core/Backup.cs` in vpn-connect-win, `Sources/VPNCore/Backup.swift` in vpn-connect-mac. Each one has a test that opens `reference.vpnc`, a file made directly from this spec with Python and OpenSSL, and the files exported by the other apps.

## Envelope

The file is UTF-8 JSON. Nothing in it is secret except `data`, which is encrypted.

```json
{
  "format": "vpnc",
  "version": 1,
  "kdf": { "name": "PBKDF2-HMAC-SHA256", "iterations": 150000, "salt": "<base64, 16 bytes>" },
  "cipher": { "name": "AES-256-CBC+HMAC-SHA256", "iv": "<base64, 16 bytes>", "mac": "<base64, 32 bytes>" },
  "data": "<base64 ciphertext>"
}
```

1. `key = PBKDF2-HMAC-SHA256(UTF-8 passphrase, salt, iterations, 64 bytes)`.
2. `data = AES-256-CBC(key[0..32], iv, PKCS7(payload))`.
3. `mac = HMAC-SHA256(key[32..64], "vpnc1" || salt || iv || ciphertext)`, where `"vpnc1"` is the five ASCII bytes.

To open a file: derive the key, check the MAC in constant time (a mismatch means a wrong passphrase or a changed file), then decrypt. Reject files whose `format` is not `vpnc`, whose `version` is unknown, or whose iterations are outside 1,000 to 10,000,000. Exports use a fresh random salt and IV every time, 150,000 iterations, and a passphrase of at least 8 characters.

## Payload

The decrypted bytes are UTF-8 JSON:

```json
{
  "app": "VPN Connect",
  "exportedFrom": "windows | macos | android",
  "exportedAt": "2026-12-11T10:00:00Z",
  "server": { "host": "vpn.example.com", "port": "443", "proto": "tcp-client | udp" },
  "account": { "username": "...", "password": "...", "totpSeed": "BASE32..." },
  "profile": { "name": "client.ovpn", "content": "<the .ovpn file as text>" },
  "preferences": { "autoConnect": false, "autoReconnect": true, "theme": "system | light | dark", "language": "system | id | en" }
}
```

`profile` may be `null` (Android works without a profile). Readers ignore unknown fields, and fill missing `preferences` with defaults, so later versions can add fields without breaking older apps. A new incompatible layout gets a new `version`.
