import Foundation

/// A published release on GitHub, reduced to what the updater needs.
public struct ReleaseInfo: Equatable {
    public let version: String
    public let notes: String
    public let pageURL: URL
    public let assetURL: URL
    public let assetName: String
    /// Lowercase hex SHA-256 from GitHub's asset digest; nil when GitHub did not provide one.
    public let sha256: String?

    public init(version: String, notes: String, pageURL: URL, assetURL: URL, assetName: String, sha256: String?) {
        self.version = version
        self.notes = notes
        self.pageURL = pageURL
        self.assetURL = assetURL
        self.assetName = assetName
        self.sha256 = sha256
    }
}

/// Parses `GET /repos/{owner}/{repo}/releases/latest` and picks the first asset with the given suffix.
public func parseLatestRelease(_ data: Data, assetSuffix: String) -> ReleaseInfo? {
    struct Asset: Decodable { let name: String; let browser_download_url: URL; let digest: String? }
    struct Release: Decodable { let tag_name: String; let body: String?; let html_url: URL; let draft: Bool?; let prerelease: Bool?; let assets: [Asset] }
    guard let release = try? JSONDecoder().decode(Release.self, from: data), release.draft != true, release.prerelease != true,
          let asset = release.assets.first(where: { $0.name.lowercased().hasSuffix(assetSuffix.lowercased()) }) else { return nil }
    var sha: String?
    if let digest = asset.digest?.lowercased(), digest.hasPrefix("sha256:") {
        let hex = String(digest.dropFirst(7))
        if hex.count == 64, hex.allSatisfy(\.isHexDigit) { sha = hex }
    }
    let version = release.tag_name.hasPrefix("v") ? String(release.tag_name.dropFirst()) : release.tag_name
    return ReleaseInfo(version: version, notes: release.body ?? "", pageURL: release.html_url,
                       assetURL: asset.browser_download_url, assetName: asset.name, sha256: sha)
}

/// True when `candidate` is a higher dotted version than `current` ("1.0.10" > "1.0.9"). Anything after a dash is ignored.
public func isNewerVersion(_ candidate: String, than current: String) -> Bool {
    func parts(_ v: String) -> [Int] {
        let core = v.trimmingCharacters(in: .whitespaces).drop(while: { $0 == "v" || $0 == "V" }).split(separator: "-").first ?? ""
        return core.split(separator: ".").map { Int($0) ?? 0 }
    }
    let a = parts(candidate), b = parts(current)
    guard !a.isEmpty else { return false }
    for i in 0..<max(a.count, b.count) {
        let x = i < a.count ? a[i] : 0, y = i < b.count ? b[i] : 0
        if x != y { return x > y }
    }
    return false
}

/// The bullet points of a release body, without Markdown emphasis, for a short "what's new" list.
public func releaseHighlights(_ body: String, limit: Int = 4) -> [String] {
    body.split(whereSeparator: \.isNewline)
        .map { $0.trimmingCharacters(in: .whitespaces) }
        .filter { $0.hasPrefix("- ") || $0.hasPrefix("* ") }
        .map { String($0.dropFirst(2)).replacingOccurrences(of: "**", with: "").replacingOccurrences(of: "`", with: "") }
        .prefix(limit)
        .map { $0 }
}

/// Release notes carry "English / Indonesian" on one line; returns the half for the app's language.
public func localizedHighlight(_ line: String, indonesian: Bool) -> String {
    let parts = line.components(separatedBy: " / ")
    guard parts.count == 2 else { return line }
    return (indonesian ? parts[1] : parts[0]).trimmingCharacters(in: .whitespaces)
}

/// Parses latest.json, the small manifest attached to every release. It is fetched as a release download, which is
/// not subject to the GitHub API's 60-requests-per-hour limit for anonymous clients.
public func parseReleaseManifest(_ data: Data) -> ReleaseInfo? {
    struct Manifest: Decodable { let version: String; let asset: String; let url: URL; let sha256: String?; let notes: String?; let page: URL? }
    guard let m = try? JSONDecoder().decode(Manifest.self, from: data),
          m.url.absoluteString.hasPrefix("https://github.com/FauziFerdiansyah/") else { return nil }
    let sha = m.sha256?.lowercased()
    let valid = sha.map { $0.count == 64 && $0.allSatisfy(\.isHexDigit) } ?? false
    return ReleaseInfo(version: m.version.hasPrefix("v") ? String(m.version.dropFirst()) : m.version, notes: m.notes ?? "",
                       pageURL: m.page ?? m.url, assetURL: m.url, assetName: m.asset, sha256: valid ? sha : nil)
}
