import XCTest
@testable import VPNCore

final class VPNCoreTests: XCTestCase {
    func testTOTPMatchesRFC6238Vectors() {
        let seed = "GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ"
        XCTAssertEqual(TOTP.code(seed: seed, at: 59), "287082")
        XCTAssertEqual(TOTP.code(seed: seed, at: 1_111_111_109), "081804")
        XCTAssertEqual(TOTP.code(seed: seed, at: 1_234_567_890), "005924")
        XCTAssertEqual(TOTP.code(seed: seed, at: 2_000_000_000), "279037")
    }

    func testTOTPRejectsBadSeeds() {
        XCTAssertNil(TOTP.code(seed: "", at: 59))
        XCTAssertNil(TOTP.code(seed: "not base32!", at: 59))
        XCTAssertEqual(TOTP.code(seed: "gezd gnbv gy3t qojq gezd gnbv gy3t qojq", at: 59), "287082")
        XCTAssertEqual(TOTP.secondsRemaining(at: 60), 30)
        XCTAssertEqual(TOTP.secondsRemaining(at: 89), 1)
    }

    func testBase32() {
        XCTAssertEqual(Base32.decode("MZXW6YTBOI======"), Data("foobar".utf8))
        XCTAssertNil(Base32.decode("1"))
    }

    func testSCRV1() {
        XCTAssertEqual(scrv1Password(password: "pass", otp: "123456"), "SCRV1:cGFzcw==:MTIzNDU2")
    }

    func testManagementParsing() {
        XCTAssertEqual(parseManagementLine(">HOLD:Waiting for hold release:0"), .hold)
        XCTAssertEqual(parseManagementLine(">PASSWORD:Need 'Auth' username/password"), .passwordNeeded(kind: "Auth"))
        XCTAssertEqual(parseManagementLine(">PASSWORD:Need 'Auth' username/password SC:1,Enter code"), .passwordNeeded(kind: "Auth"))
        XCTAssertEqual(parseManagementLine(">PASSWORD:Need 'Private Key' password"), .passwordNeeded(kind: "Private Key"))
        XCTAssertEqual(parseManagementLine(">PASSWORD:Verification Failed: 'Auth'"), .passwordFailed(kind: "Auth"))
        XCTAssertEqual(parseManagementLine(">PASSWORD:Auth-Token:abc"), .other)
        XCTAssertEqual(parseManagementLine(">STATE:1700000000,CONNECTED,SUCCESS,10.8.0.6,203.0.113.9,9443,,"),
                       .state(name: "CONNECTED", detail: "SUCCESS", localIP: "10.8.0.6"))
        XCTAssertEqual(parseManagementLine(">STATE:1700000000,RECONNECTING,ping-restart,,,,,"),
                       .state(name: "RECONNECTING", detail: "ping-restart", localIP: nil))
        XCTAssertEqual(parseManagementLine(">BYTECOUNT:1024,2048"), .byteCount(rx: 1024, tx: 2048))
        XCTAssertEqual(parseManagementLine(">BYTECOUNT:x,1"), .other)
        XCTAssertEqual(parseManagementLine(">FATAL:cannot open tun"), .fatal("cannot open tun"))
        XCTAssertEqual(parseManagementLine("SUCCESS: hold release succeeded"), .other)
    }

    func testManagementQuote() {
        XCTAssertEqual(managementQuote(#"a"b\c"#), #""a\"b\\c""#)
    }

    func testPhaseMapping() {
        XCTAssertEqual(VPNPhase(openVPNState: "CONNECTED"), .connected)
        XCTAssertEqual(VPNPhase(openVPNState: "GET_CONFIG"), .connecting)
        XCTAssertEqual(VPNPhase(openVPNState: "RECONNECTING"), .reconnecting)
        XCTAssertNil(VPNPhase(openVPNState: "EXITING"))
        XCTAssertTrue(VPNPhase.connected.isActive)
        XCTAssertFalse(VPNPhase.failed("x").isActive)
    }

    func testBackoff() {
        XCTAssertEqual(backoffDelay(failures: 0), 0)
        XCTAssertEqual(backoffDelay(failures: 2), 5)
        XCTAssertEqual(backoffDelay(failures: 99), 60)
    }

    func testRateSeries() {
        var s = RateSeries(capacity: 3)
        let t0 = Date(timeIntervalSince1970: 1000)
        s.record(rx: 1000, tx: 500, at: t0)
        XCTAssertTrue(s.samples.isEmpty)
        s.record(rx: 3000, tx: 600, at: t0 + 1)
        XCTAssertEqual(s.samples.last, RateSample(time: t0 + 1, down: 2000, up: 100))
        s.record(rx: 3000, tx: 600, at: t0 + 3)
        XCTAssertEqual(s.samples.last?.down, 0)
        s.record(rx: 10, tx: 10, at: t0 + 4)
        XCTAssertEqual(s.samples.count, 2, "a counter reset is a new baseline, not a sample")
        s.record(rx: 110, tx: 10, at: t0 + 5)
        s.record(rx: 210, tx: 10, at: t0 + 6)
        XCTAssertEqual(s.samples.count, 3)
        XCTAssertEqual(s.totalDown, 2200)
        XCTAssertEqual(s.totalUp, 100)
        s.reset()
        XCTAssertTrue(s.samples.isEmpty)
        XCTAssertEqual(s.totalDown, 0)
    }

    func testFormatting() {
        XCTAssertEqual(humanBytes(512), "512 B")
        XCTAssertEqual(humanBytes(1536), "1.5 KB")
        XCTAssertEqual(humanBytes(200 * 1024 * 1024), "200 MB")
        XCTAssertEqual(humanRate(2048), "2.0 KB/s")
        XCTAssertEqual(formatClock(3725), "01:02:05")
    }

    func testCLIImport() {
        let script = """
        #!/usr/bin/env bash
        TOTP_SEED="FAKESEEDFAKESEED"
        VPN_USERNAME='someone'
        VPN_PASSWORD="p@ss=word#1"
        VPN_REMOTE_HOST=203.0.113.9 # trailing comment
        export VPN_REMOTE_PORT="9443"
        VPN_REMOTE_PROTO="tcp-client"
          VPN_USERNAME="shadowed-later-assignment"
        OTHER="ignored"
        """
        XCTAssertEqual(parseCLIScript(script), CLIConfig(totpSeed: "FAKESEEDFAKESEED", username: "someone", password: "p@ss=word#1",
                                                         host: "203.0.113.9", port: "9443", proto: "tcp-client"))
    }

    func testOpenVPNArguments() {
        let args = openVPNArguments(profile: "/p/c.ovpn", socket: "/s/m.sock", user: "u", host: "h", port: "1", proto: "udp", tag: "t")
        XCTAssertEqual(Array(args.dropFirst(2).prefix(5)), ["--config", "/p/c.ovpn", "--management", "/s/m.sock", "unix"])
        XCTAssertTrue(args.contains("--management-query-passwords"))
        XCTAssertEqual(Array(args.prefix(2)), ["--cd", "/p"])
        XCTAssertFalse(args.contains("--auth-user-pass"), "credentials go over the management socket, never a file")
    }

    func testProfileDisplayNameFallsBack() {
        var p = VPNProfile(id: "1")
        p.host = "vpn.example.com"
        XCTAssertEqual(p.displayName, "vpn.example.com")
        p.username = "someone"
        XCTAssertEqual(p.displayName, "someone@vpn.example.com")
        p.name = "Office"
        XCTAssertEqual(p.displayName, "Office")
        p.name = ""
        XCTAssertEqual(p.displayName, "someone@vpn.example.com")
        let empty = VPNProfile(id: "2")
        XCTAssertEqual(empty.displayName, "VPN")
    }

    func testProfileRoundTripsThroughJSON() throws {
        var p = VPNProfile(id: "a")
        p.host = "h"; p.port = "1"; p.proto = "udp"; p.profilePath = "/x.ovpn"; p.username = "u"; p.name = "n"
        p.accent = "blue"
        let decoded = try JSONDecoder().decode(VPNProfile.self, from: JSONEncoder().encode(p))
        XCTAssertEqual(decoded, p)
    }

    func testProfileSavedBeforeColorSelectionKeepsItsIdentity() throws {
        let data = Data(#"{"id":"a","name":"Office","host":"vpn.example.org","port":"1194","proto":"udp","profilePath":"","username":"tester"}"#.utf8)
        let profile = try JSONDecoder().decode(VPNProfile.self, from: data)
        XCTAssertEqual(profile.id, "a")
        XCTAssertEqual(profile.name, "Office")
        XCTAssertEqual(profile.accentID, .orange)
    }

    func testDNSHookNeedsOpenVPN27() {
        XCTAssertTrue(openVPNSupportsDNSUpdown(versionOutput: "OpenVPN 2.7.8 aarch64-apple-darwin27.0.0 [SSL (OpenSSL)]\nlibrary versions: OpenSSL 4.1.0"))
        XCTAssertTrue(openVPNSupportsDNSUpdown(versionOutput: "OpenVPN 2.8.0 x86_64-apple-darwin"))
        XCTAssertFalse(openVPNSupportsDNSUpdown(versionOutput: "OpenVPN 2.6.14 aarch64-apple-darwin24.0.0"))
        XCTAssertFalse(openVPNSupportsDNSUpdown(versionOutput: "sudo: a password is required"))
    }

    func testOpenVPNArgumentsPassTheDNSHook() {
        let plain = openVPNArguments(profile: "/p/c.ovpn", socket: "/s/m.sock", user: "u", host: "h", port: "1", proto: "udp", tag: "t")
        XCTAssertFalse(plain.contains("--dns-updown"), "without a bundled hook OpenVPN keeps its default")
        let args = openVPNArguments(profile: "/p/c.ovpn", socket: "/s/m.sock", user: "u", host: "h", port: "1", proto: "udp", tag: "t",
                                    dnsScript: "/var/folders/xy/T/vpnconnect-dns-updown.sh")
        XCTAssertEqual(Array(args.suffix(4)), ["--script-security", "2", "--dns-updown", "/var/folders/xy/T/vpnconnect-dns-updown.sh"])
    }

    func testVersionComparison() {
        XCTAssertTrue(isNewerVersion("1.0.2", than: "1.0.1"))
        XCTAssertTrue(isNewerVersion("v1.0.10", than: "1.0.9"))
        XCTAssertTrue(isNewerVersion("1.1", than: "1.0.9"))
        XCTAssertFalse(isNewerVersion("1.0.1", than: "1.0.1"))
        XCTAssertFalse(isNewerVersion("1.0", than: "1.0.0"))
        XCTAssertFalse(isNewerVersion("1.0.0", than: "1.0.1"))
        XCTAssertFalse(isNewerVersion("", than: "1.0.0"))
        XCTAssertFalse(isNewerVersion("1.0.1-beta", than: "1.0.1"))
    }

    func testParsesLatestRelease() {
        let json = """
        {"tag_name":"v1.0.2","body":"Notes","html_url":"https://github.com/o/r/releases/tag/v1.0.2","draft":false,"prerelease":false,
         "assets":[{"name":"notes.txt","browser_download_url":"https://example.com/notes.txt","digest":null},
                   {"name":"VPN-Connect-1.0.2.dmg","browser_download_url":"https://example.com/a.dmg",
                    "digest":"sha256:957AFC53D439C20080BDBA837E3247589D7E470AB5EDAB52E2738E6759A31A5A"}]}
        """
        let release = parseLatestRelease(Data(json.utf8), assetSuffix: ".dmg")
        XCTAssertEqual(release?.version, "1.0.2")
        XCTAssertEqual(release?.assetName, "VPN-Connect-1.0.2.dmg")
        XCTAssertEqual(release?.sha256, "957afc53d439c20080bdba837e3247589d7e470ab5edab52e2738e6759a31a5a")
        XCTAssertNil(parseLatestRelease(Data(json.utf8), assetSuffix: ".exe"))
        XCTAssertNil(parseLatestRelease(Data(json.replacingOccurrences(of: "\"prerelease\":false", with: "\"prerelease\":true").utf8), assetSuffix: ".dmg"))
        XCTAssertNil(parseLatestRelease(Data("not json".utf8), assetSuffix: ".dmg"))
    }

    func testParsesReleaseManifest() {
        let json = """
        {"version":"1.0.9","asset":"VPN-Connect-1.0.9.dmg","url":"https://github.com/FauziFerdiansyah/vpn-connect-mac/releases/download/v1.0.9/VPN-Connect-1.0.9.dmg",
         "sha256":"957AFC53D439C20080BDBA837E3247589D7E470AB5EDAB52E2738E6759A31A5A","notes":"- a / b","page":"https://github.com/FauziFerdiansyah/vpn-connect-mac/releases/tag/v1.0.9"}
        """
        let r = parseReleaseManifest(Data(json.utf8))
        XCTAssertEqual(r?.version, "1.0.9")
        XCTAssertEqual(r?.sha256, "957afc53d439c20080bdba837e3247589d7e470ab5edab52e2738e6759a31a5a")
        XCTAssertEqual(r?.notes, "- a / b")
        XCTAssertNil(parseReleaseManifest(Data(json.replacingOccurrences(of: "https://github.com/FauziFerdiansyah/", with: "https://evil.example/").utf8)))
    }

    func testReadsServerFromProfile() {
        XCTAssertEqual(parseProfileServer("client\ndev tun\n# remote commented 1\nremote vpn.example.com 9443 tcp\nremote b 1 udp\n"),
                       ProfileServer(host: "vpn.example.com", port: "9443", proto: "tcp-client"))
        XCTAssertEqual(parseProfileServer("proto tcp-client\nport 443\nremote 203.0.113.9\n"), ProfileServer(host: "203.0.113.9", port: "443", proto: "tcp-client"))
        XCTAssertEqual(parseProfileServer("<connection>\nremote 10.0.0.1 1195 udp6\n</connection>\n").proto, "udp")
        XCTAssertEqual(parseProfileServer("client\n"), ProfileServer(host: "", port: "1194", proto: "udp"))
    }

    func testReleaseHighlights() {
        let body = "## What's new\n- **Faster** updates\n* Fixed `bug`\nplain line\n- third\n- fourth\n- fifth"
        XCTAssertEqual(releaseHighlights(body), ["Faster updates", "Fixed bug", "third", "fourth"])
        XCTAssertEqual(releaseHighlights(""), [])
        XCTAssertEqual(localizedHighlight("Faster updates / Pembaruan lebih cepat", indonesian: true), "Pembaruan lebih cepat")
        XCTAssertEqual(localizedHighlight("Faster updates / Pembaruan lebih cepat", indonesian: false), "Faster updates")
        XCTAssertEqual(localizedHighlight("Only one language", indonesian: true), "Only one language")
    }

    private func fixture(_ name: String) throws -> Data {
        try Data(contentsOf: XCTUnwrap(Bundle.module.url(forResource: "Resources/\(name)", withExtension: nil)))
    }

    func testPBKDF2MatchesPublishedVectors() throws {
        let hex = { (d: Data) in d.map { String(format: "%02x", $0) }.joined() }
        XCTAssertEqual(hex(try Backup.pbkdf2SHA256(password: Data("password".utf8), salt: Data("salt".utf8), iterations: 1, length: 32)),
                       "120fb6cffcf8b32c43e7225256c4f837a86548c92ccc35480805987cb70be17b")
        XCTAssertEqual(hex(try Backup.pbkdf2SHA256(password: Data("password".utf8), salt: Data("salt".utf8), iterations: 4096, length: 32)),
                       "c5e478d59288c841aa530db6845c4c8d962893a001ce4e11a4963873aa98134a")
    }

    func testOpensReferenceAndWindowsVpncFiles() throws {
        // reference.vpnc comes from Python + OpenSSL following the spec; windows.vpnc from the Windows app's code.
        let reference = try Backup.decrypt(fixture("reference.vpnc"), passphrase: "correct horse battery staple")
        XCTAssertEqual(reference.server.host, "vpn.example.com")
        XCTAssertEqual(reference.account.password, "p@ss=word#1")
        XCTAssertEqual(reference.profile?.name, "client.ovpn")
        XCTAssertTrue(reference.preferences.autoConnect)
        let windows = try Backup.decrypt(fixture("windows.vpnc"), passphrase: "correct horse battery staple")
        XCTAssertEqual(windows.exportedFrom, "windows")
        XCTAssertEqual(windows.server.proto, "udp")
        XCTAssertEqual(windows.account.username, "from-windows")
        XCTAssertNil(windows.profile)
        XCTAssertEqual(windows.preferences.language, "id")
        XCTAssertThrowsError(try Backup.decrypt(fixture("reference.vpnc"), passphrase: "wrong passphrase!")) {
            XCTAssertEqual($0 as? BackupError, .wrongPassphrase)
        }
    }

    func testBackupRoundTripsAndDetectsTampering() throws {
        var data = BackupData()
        data.exportedFrom = "macos"
        data.server.host = "vpn.example.com"
        data.account.password = "secret \"quoted\" ü"
        data.profile = .init(name: "a.ovpn", content: "client\n")
        let file = try Backup.encrypt(data, passphrase: "long enough pass", iterations: 1000)
        let text = String(decoding: file, as: UTF8.self)
        XCTAssertFalse(text.contains("secret"))
        XCTAssertFalse(text.contains("vpn.example.com"))
        XCTAssertEqual(try Backup.decrypt(file, passphrase: "long enough pass"), data)
        let tampered = Data(text.replacingOccurrences(of: "\"data\" : \"", with: "\"data\" : \"AAAA").utf8)
        XCTAssertThrowsError(try Backup.decrypt(tampered, passphrase: "long enough pass"))
        XCTAssertThrowsError(try Backup.decrypt(Data("{}".utf8), passphrase: "x")) { XCTAssertEqual($0 as? BackupError, .notBackup) }
    }

    func testChartMath() {
        XCTAssertEqual(ChartMath.lens(0), 0, accuracy: 1e-9)
        XCTAssertEqual(ChartMath.lens(1), 1, accuracy: 1e-9)
        XCTAssertEqual(ChartMath.lens(0.5), 0.5, accuracy: 1e-9)
        XCTAssertTrue(stride(from: 0.01, through: 0.99, by: 0.01).allSatisfy { ChartMath.lens($0) >= 0 && ChartMath.lens($0) <= 1 })
        XCTAssertEqual(ChartMath.gain(0.5), ChartMath.maxGain, accuracy: 1e-6)
        XCTAssertEqual(ChartMath.gain(0), 1, accuracy: 1e-6)
        XCTAssertEqual(ChartMath.smooth(0), 0)
        XCTAssertEqual(ChartMath.smooth(1), 1)
        XCTAssertEqual(ChartMath.envelope(0), 0)
        XCTAssertEqual(ChartMath.envelope(1), 0)
        XCTAssertGreaterThan(ChartMath.envelope(0.5), 0.9)
        let edge = Date(timeIntervalSince1970: 1060)
        XCTAssertEqual(ChartMath.position(edge, edge: edge), 1, accuracy: 1e-9)
        XCTAssertEqual(ChartMath.position(Date(timeIntervalSince1970: 1000), edge: edge), 0, accuracy: 1e-9)
    }

    func testStripTimestamp() {
        XCTAssertEqual(stripOpenVPNTimestamp("2026-11-29 14:00:00 Initialization Sequence Completed"), "Initialization Sequence Completed")
        XCTAssertEqual(stripOpenVPNTimestamp("sudo: a password is required"), "sudo: a password is required")
    }

    func testThemeContrastMeetsWCAG() {
        for accent in AccentID.allCases {
            for dark in [false, true] {
                let t = ThemeTokens.tokens(accent, dark: dark)
                let name = "\(accent.rawValue) \(dark ? "dark" : "light")"
                checkContrast(t, name: name)
                for bg in [t.background, t.surface] {
                    XCTAssertGreaterThanOrEqual(contrastRatio(accent.downloadTrace(dark: dark), bg), 4.5, "\(name) download bars")
                }
            }
        }
    }

    private func checkContrast(_ t: ThemeTokens, name: String) {
        for (bgName, bg) in [("background", t.background), ("surface", t.surface)] {
            XCTAssertGreaterThanOrEqual(contrastRatio(t.ink, bg), 4.5, "\(name) ink on \(bgName)")
            XCTAssertGreaterThanOrEqual(contrastRatio(t.inkMuted, bg), 4.5, "\(name) inkMuted on \(bgName)")
            XCTAssertGreaterThanOrEqual(contrastRatio(t.danger, bg), 4.5, "\(name) danger on \(bgName)")
            XCTAssertGreaterThanOrEqual(contrastRatio(t.trackOff, bg), 3, "\(name) off track on \(bgName)")
            XCTAssertGreaterThanOrEqual(contrastRatio(t.accentStrong, bg), 3, "\(name) download trace on \(bgName)")
        }
        XCTAssertGreaterThanOrEqual(contrastRatio(t.onAccent, t.accent), 4.5, "\(name) text on accent")
        XCTAssertGreaterThanOrEqual(contrastRatio(t.onAccent, t.accentEnd), 4.5, "\(name) text on accent gradient end")
        XCTAssertGreaterThanOrEqual(contrastRatio(t.knob, t.trackOff), 3, "\(name) knob on off track")
    }
}
